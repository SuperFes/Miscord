// Miscord's Flutter runner for Sailfish OS.
//
// Flutter draws everything itself; this gives it a Qt 5.6 window to draw in
// (Wayland + EGL through Qt), the phone's touch and keyboard (Maliit through
// Qt's input method), and the handful of platform channels the framework
// itself needs: text input, the clipboard, lifecycle and quitting.
//
// The engine's platform and raster work share Qt's main thread, so every GL
// call happens on the thread Qt's GL context belongs to.

#include <QClipboard>
#include <QCoreApplication>
#include <QDebug>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QElapsedTimer>
#include <QEvent>
#include <QGuiApplication>
#include <QInputMethod>
#include <QInputMethodEvent>
#include <QInputMethodQueryEvent>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeyEvent>
#include <QLocale>
#include <QOpenGLContext>
#include <QScreen>
#include <QThread>
#include <QTimer>
#include <QTouchEvent>
#include <QUrl>
#include <QWindow>

#include <dlfcn.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include "cover.h"
#include "flutter_embedder.h"

namespace {

QString bundleDir() {
  const QByteArray env = qgetenv("MISCORD_BUNDLE");
  if (!env.isEmpty()) return QString::fromLocal8Bit(env);
  return QCoreApplication::applicationDirPath() + "/../share/" + QCoreApplication::applicationName();
}

// Flutter's JSON method codec: {"method": ..., "args": ...} in, [result] out.
QByteArray jsonSuccess(const QJsonValue& result) {
  QJsonArray envelope;
  envelope.append(result);
  return QJsonDocument(envelope).toJson(QJsonDocument::Compact);
}

// Everything the runner says goes to stderr and to
// ~/.cache/<app>/runner.log, as apps started from the home screen have no
// terminal to read.
QFile* logFile = nullptr;

void logLine(QtMsgType, const QMessageLogContext&, const QString& msg) {
  const QByteArray line = (QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss.zzz ")) + msg + '\n').toUtf8();
  fwrite(line.constData(), 1, static_cast<size_t>(line.size()), stderr);
  if (logFile) {
    logFile->write(line);
    logFile->flush();
  }
}

void startLog() {
  const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/" +
                      QCoreApplication::applicationName();
  QDir().mkpath(dir);
  logFile = new QFile(dir + "/runner.log");
  if (!logFile->open(QIODevice::WriteOnly | QIODevice::Truncate)) {
    delete logFile;
    logFile = nullptr;
  }
  qInstallMessageHandler(logLine);
}

}  // namespace

// Posted to the main thread for each engine task.
class TaskEvent : public QEvent {
 public:
  static QEvent::Type kind() {
    static const int type = QEvent::registerEventType();
    return static_cast<QEvent::Type>(type);
  }
  TaskEvent(FlutterTask task, uint64_t target) : QEvent(kind()), task(task), target(target) {}
  FlutterTask task;
  uint64_t target;
};

// What Flutter's text field holds, kept here so the keyboard can be told
// the text around the cursor and its edits sent back in Flutter's terms.
// Offsets are UTF-16, as both Qt and Flutter count them.
struct EditingState {
  QString text;
  int base = 0;
  int extent = 0;
  int composeStart = -1;
  int composeEnd = -1;

  int selStart() const { return qMax(0, qMin(base, extent)); }
  int selEnd() const { return qMin(text.size(), qMax(base, extent)); }

  QJsonObject toJson() const {
    QJsonObject o;
    o["text"] = text;
    o["selectionBase"] = base;
    o["selectionExtent"] = extent;
    o["selectionAffinity"] = QStringLiteral("TextAffinity.downstream");
    o["selectionIsDirectional"] = false;
    o["composingBase"] = composeStart;
    o["composingExtent"] = composeEnd;
    return o;
  }

  void fromJson(const QJsonObject& o) {
    text = o["text"].toString();
    base = qBound(0, o["selectionBase"].toInt(), text.size());
    extent = qBound(0, o["selectionExtent"].toInt(), text.size());
    composeStart = o["composingBase"].toInt(-1);
    composeEnd = o["composingExtent"].toInt(-1);
    if (composeStart < 0 || composeEnd < composeStart || composeEnd > text.size()) composeStart = composeEnd = -1;
  }

  // Replaces the selection (or what's being composed) with s.
  void insert(const QString& s) {
    int a = selStart(), b = selEnd();
    if (composeStart >= 0) {
      a = composeStart;
      b = composeEnd;
    }
    text.replace(a, b - a, s);
    base = extent = a + s.size();
    composeStart = composeEnd = -1;
  }

  void backspace() {
    if (composeStart >= 0) {
      insert(QString());
      return;
    }
    int a = selStart(), b = selEnd();
    if (a == b && a > 0) {
      a -= 1;
      if (a > 0 && text.at(a).isLowSurrogate() && text.at(a - 1).isHighSurrogate()) a -= 1;
    }
    text.remove(a, b - a);
    base = extent = a;
  }
};

class FlutterWindow;

// The object Qt's input method talks to while a Flutter text field has focus.
class TextInputClient : public QObject {
 public:
  explicit TextInputClient(FlutterWindow* window) : window_(window) {}
  bool event(QEvent* e) override;

 private:
  FlutterWindow* window_;
};

class FlutterWindow : public QWindow {
 public:
  FlutterWindow() : textClient_(this) {
    setSurfaceType(QSurface::OpenGLSurface);
    QSurfaceFormat fmt;
    fmt.setRenderableType(QSurfaceFormat::OpenGLES);
    fmt.setRedBufferSize(8);
    fmt.setGreenBufferSize(8);
    fmt.setBlueBufferSize(8);
    fmt.setAlphaBufferSize(8);
    fmt.setStencilBufferSize(8);
    setFormat(fmt);

    // Which of these Sailfish's compositor actually drives is what the log
    // is for; any of them can say the app went to its tile and back.
    connect(qApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState s) {
      qInfo("application state %d", static_cast<int>(s));
      updateLifecycle();
    });
    connect(this, &QWindow::activeChanged, this, [this] {
      qInfo("window active %d", isActive());
      updateLifecycle();
    });
    connect(this, &QWindow::visibilityChanged, this, [this](QWindow::Visibility v) {
      qInfo("window visibility %d", static_cast<int>(v));
      updateLifecycle();
    });
    connect(this, &QWindow::windowStateChanged, this, [](Qt::WindowState s) { qInfo("window state %d", static_cast<int>(s)); });
    connect(QGuiApplication::inputMethod(), &QInputMethod::keyboardRectangleChanged, this, [this] { sendMetrics(); });
    connect(QGuiApplication::inputMethod(), &QInputMethod::visibleChanged, this, [this] { sendMetrics(); });
  }

  ~FlutterWindow() override {
    if (engine_) FlutterEngineShutdown(engine_);
  }

  QObject* focusObject() const override {
    if (clientId_ >= 0) return const_cast<TextInputClient*>(&textClient_);
    return const_cast<FlutterWindow*>(this);
  }

  // ---- the text field, for TextInputClient ----
  EditingState& editing() { return editing_; }
  Qt::InputMethodHints hints() const { return hints_; }
  void editingChanged() {
    QJsonArray args;
    args.append(clientId_);
    args.append(editing_.toJson());
    callTextClient("TextInputClient.updateEditingState", args);
    QGuiApplication::inputMethod()->update(Qt::ImQueryInput);
  }
  void performAction() {
    if (multiline_) {
      editing_.insert("\n");
      editingChanged();
      return;
    }
    QJsonArray args;
    args.append(clientId_);
    args.append(inputAction_);
    callTextClient("TextInputClient.performAction", args);
  }
  QRectF cursorRect() const { return caretRect_; }

 protected:
  void exposeEvent(QExposeEvent*) override {
    qInfo("exposed %d", isExposed());
    if (!isExposed()) return;
    if (!engine_) startEngine();
    sendMetrics();
    if (engine_) FlutterEngineScheduleFrame(engine_);
  }

  void resizeEvent(QResizeEvent*) override { sendMetrics(); }

  bool event(QEvent* e) override {
    // Closing the app's tile in the switcher closes this window; the cover
    // would otherwise keep the app running.
    if (e->type() == QEvent::Close) {
      qInfo("window closed by the home screen");
      QTimer::singleShot(0, qApp, &QCoreApplication::quit);
    }
    if (e->type() == TaskEvent::kind()) {
      auto* t = static_cast<TaskEvent*>(e);
      const uint64_t now = FlutterEngineGetCurrentTime();
      if (t->target <= now) {
        FlutterEngineRunTask(engine_, &t->task);
      } else {
        const FlutterTask task = t->task;
        const int ms = static_cast<int>((t->target - now + 999999) / 1000000);
        QTimer::singleShot(ms, Qt::PreciseTimer, this, [this, task] { FlutterEngineRunTask(engine_, &task); });
      }
      return true;
    }
    return QWindow::event(e);
  }

  void touchEvent(QTouchEvent* e) override {
    e->accept();
    for (const QTouchEvent::TouchPoint& p : e->touchPoints()) {
      FlutterPointerPhase phase;
      switch (p.state()) {
        case Qt::TouchPointPressed:
          phase = kDown;
          break;
        case Qt::TouchPointReleased:
          phase = kUp;
          break;
        case Qt::TouchPointMoved:
          phase = kMove;
          break;
        default:
          continue;
      }
      sendPointer(phase, p.pos(), p.id() + 1, kFlutterPointerDeviceKindTouch, phase == kUp ? 0 : kFlutterPointerButtonMousePrimary);
    }
    if (e->type() == QEvent::TouchCancel) {
      for (const QTouchEvent::TouchPoint& p : e->touchPoints()) sendPointer(kCancel, p.pos(), p.id() + 1, kFlutterPointerDeviceKindTouch, 0);
    }
  }

  // A real mouse (the emulator, or a phone with one plugged in); touches
  // Qt turns into mouse events are already handled above.
  void mousePressEvent(QMouseEvent* e) override { mouse(e, kDown); }
  void mouseMoveEvent(QMouseEvent* e) override { mouse(e, e->buttons() ? kMove : kHover); }
  void mouseReleaseEvent(QMouseEvent* e) override { mouse(e, kUp); }

  void keyPressEvent(QKeyEvent* e) override {
    if (clientId_ < 0) return;
    switch (e->key()) {
      case Qt::Key_Backspace:
        editing_.backspace();
        editingChanged();
        return;
      case Qt::Key_Return:
      case Qt::Key_Enter:
        performAction();
        return;
      case Qt::Key_Left:
      case Qt::Key_Right: {
        const int d = e->key() == Qt::Key_Left ? -1 : 1;
        const int at = qBound(0, (d < 0 ? editing_.selStart() : editing_.selEnd()) + (editing_.base == editing_.extent ? d : 0),
                              editing_.text.size());
        editing_.base = editing_.extent = at;
        editing_.composeStart = editing_.composeEnd = -1;
        editingChanged();
        return;
      }
      default:
        break;
    }
    const QString t = e->text();
    if (!t.isEmpty() && t.at(0).isPrint()) {
      editing_.insert(t);
      editingChanged();
    }
  }

 private:
  // ---- engine ----
  void startEngine() {
    context_ = new QOpenGLContext(this);
    context_->setFormat(requestedFormat());
    if (!context_->create()) qFatal("Couldn't make a GL context");
    if (!context_->makeCurrent(this)) qFatal("Couldn't use the GL context");

    glesLib_ = dlopen("libGLESv2.so.2", RTLD_NOW | RTLD_GLOBAL);

    FlutterRendererConfig renderer{};
    renderer.type = kOpenGL;
    renderer.open_gl.struct_size = sizeof(FlutterOpenGLRendererConfig);
    renderer.open_gl.make_current = [](void* w) { return self(w)->context_->makeCurrent(self(w)); };
    renderer.open_gl.clear_current = [](void* w) {
      self(w)->context_->doneCurrent();
      return true;
    };
    renderer.open_gl.present = [](void* w) {
      self(w)->context_->swapBuffers(self(w));
      return true;
    };
    renderer.open_gl.fbo_callback = [](void* w) -> uint32_t { return self(w)->context_->defaultFramebufferObject(); };
    renderer.open_gl.make_resource_current = [](void*) { return false; };
    renderer.open_gl.gl_proc_resolver = [](void* w, const char* name) -> void* {
      FlutterWindow* me = self(w);
      if (me->glesLib_) {
        if (void* p = dlsym(me->glesLib_, name)) return p;
      }
      return reinterpret_cast<void*>(me->context_->getProcAddress(name));
    };

    taskRunner_.struct_size = sizeof(FlutterTaskRunnerDescription);
    taskRunner_.user_data = this;
    taskRunner_.identifier = 1;
    taskRunner_.runs_task_on_current_thread_callback = [](void*) { return QThread::currentThread() == qApp->thread(); };
    taskRunner_.post_task_callback = [](FlutterTask task, uint64_t target, void* w) {
      QCoreApplication::postEvent(self(w), new TaskEvent(task, target));
    };
    runners_.struct_size = sizeof(FlutterCustomTaskRunners);
    runners_.platform_task_runner = &taskRunner_;
    runners_.render_task_runner = &taskRunner_;

    const QString dir = bundleDir();
    assets_ = QDir(dir).filePath("flutter_assets").toLocal8Bit();
    icu_ = QDir(dir).filePath("icudtl.dat").toLocal8Bit();

    FlutterProjectArgs args{};
    args.struct_size = sizeof(FlutterProjectArgs);
    args.assets_path = assets_.constData();
    args.icu_data_path = icu_.constData();
    args.custom_task_runners = &runners_;
    args.platform_message_callback = [](const FlutterPlatformMessage* m, void* w) { self(w)->onMessage(m); };
    args.log_message_callback = [](const char* tag, const char* message, void*) { qInfo("%s: %s", tag, message); };
    args.shutdown_dart_vm_when_done = true;

    if (FlutterEngineRunsAOTCompiledDartCode()) {
      elf_ = QDir(dir).filePath("app.so").toLocal8Bit();
      FlutterEngineAOTDataSource source{};
      source.type = kFlutterEngineAOTDataSourceTypeElfPath;
      source.elf_path = elf_.constData();
      if (FlutterEngineCreateAOTData(&source, &aot_) != kSuccess) qFatal("Couldn't load %s", elf_.constData());
      args.aot_data = aot_;
    }

    const FlutterEngineResult r = FlutterEngineRun(FLUTTER_ENGINE_VERSION, &renderer, &args, this, &engine_);
    if (r != kSuccess || !engine_) qFatal("The Flutter engine didn't start (%d) from %s", r, dir.toLocal8Bit().constData());

    sendLocales();
    sendSettings();
    sendLifecycle("AppLifecycleState.resumed");
  }

  static FlutterWindow* self(void* w) { return static_cast<FlutterWindow*>(w); }

  // Sailfish's Qt reports a device pixel ratio of 1, leaving the scale to
  // Silica; Flutter's logical pixel is Android's, 1/160 of an inch.
  double pixelRatio() const {
    bool ok = false;
    const double env = QString::fromLocal8Bit(qgetenv("MISCORD_SCALE")).toDouble(&ok);
    if (ok && env > 0) return env;
    const double dpi = screen() ? screen()->physicalDotsPerInch() : 160;
    const double r = std::round(dpi / 160.0 * 4) / 4;
    return qBound(1.0, r, 4.0) * devicePixelRatio();
  }

  void sendMetrics() {
    if (!engine_) return;
    FlutterWindowMetricsEvent m{};
    m.struct_size = sizeof(m);
    m.width = static_cast<size_t>(width() * devicePixelRatio());
    m.height = static_cast<size_t>(height() * devicePixelRatio());
    m.pixel_ratio = pixelRatio();
    QInputMethod* im = QGuiApplication::inputMethod();
    if (im->isVisible()) {
      const QRectF kb = im->keyboardRectangle();
      m.physical_view_inset_bottom = qMax(0.0, kb.height()) * devicePixelRatio();
    }
    FlutterEngineSendWindowMetricsEvent(engine_, &m);
  }

  void sendPointer(FlutterPointerPhase phase, QPointF at, int32_t device, FlutterPointerDeviceKind kind, int64_t buttons) {
    if (!engine_) return;
    FlutterPointerEvent p{};
    p.struct_size = sizeof(p);
    p.phase = phase;
    p.timestamp = static_cast<size_t>(FlutterEngineGetCurrentTime() / 1000);
    p.x = at.x() * devicePixelRatio();
    p.y = at.y() * devicePixelRatio();
    p.device = device;
    p.device_kind = kind;
    p.buttons = buttons;
    FlutterEngineSendPointerEvent(engine_, &p, 1);
  }

  void mouse(QMouseEvent* e, FlutterPointerPhase phase) {
    if (e->source() != Qt::MouseEventNotSynthesized) return;
    if (!mouseAdded_) {
      sendPointer(kAdd, e->localPos(), 0, kFlutterPointerDeviceKindMouse, 0);
      mouseAdded_ = true;
    }
    int64_t buttons = 0;
    if (e->buttons() & Qt::LeftButton) buttons |= kFlutterPointerButtonMousePrimary;
    if (e->buttons() & Qt::RightButton) buttons |= kFlutterPointerButtonMouseSecondary;
    if (phase == kUp && buttons) phase = kMove;
    if (phase == kDown && (buttons & ~(e->button() == Qt::LeftButton ? kFlutterPointerButtonMousePrimary : kFlutterPointerButtonMouseSecondary)))
      phase = kMove;
    sendPointer(phase, e->localPos(), 0, kFlutterPointerDeviceKindMouse, buttons);
  }

  void send(const char* channel, const QByteArray& data) {
    if (!engine_) return;
    FlutterPlatformMessage m{};
    m.struct_size = sizeof(m);
    m.channel = channel;
    m.message = reinterpret_cast<const uint8_t*>(data.constData());
    m.message_size = static_cast<size_t>(data.size());
    FlutterEngineSendPlatformMessage(engine_, &m);
  }

  void sendLifecycle(const char* state) { send("flutter/lifecycle", QByteArray(state)); }

  // Resumed in front; inactive while in the switcher with its window still
  // drawn as the tile; paused once the home screen hides the window (it does
  // when the app has a cover), so Flutter stops drawing frames no one sees.
  void updateLifecycle() {
    const char* state = "AppLifecycleState.inactive";
    if (isActive() || QGuiApplication::applicationState() == Qt::ApplicationActive)
      state = "AppLifecycleState.resumed";
    else if (visibility() == QWindow::Hidden)
      state = "AppLifecycleState.paused";
    if (lifecycle_ == state) return;
    lifecycle_ = state;
    qInfo("lifecycle: %s", state);
    sendLifecycle(state);
  }

  void sendSettings() {
    QJsonObject o;
    o["textScaleFactor"] = 1.0;
    o["alwaysUse24HourFormat"] = !QLocale::system().timeFormat(QLocale::ShortFormat).contains("AP", Qt::CaseInsensitive);
    o["platformBrightness"] = QStringLiteral("dark");
    send("flutter/settings", QJsonDocument(o).toJson(QJsonDocument::Compact));
  }

  void sendLocales() {
    const QLocale l = QLocale::system();
    const QStringList parts = l.name().split('_');
    QByteArray lang = parts.value(0).toLatin1(), country = parts.value(1).toLatin1();
    FlutterLocale locale{};
    locale.struct_size = sizeof(locale);
    locale.language_code = lang.constData();
    locale.country_code = country.isEmpty() ? nullptr : country.constData();
    const FlutterLocale* list[] = {&locale};
    FlutterEngineUpdateLocales(engine_, list, 1);
  }

  void callTextClient(const char* method, const QJsonArray& args) {
    QJsonObject o;
    o["method"] = QString::fromLatin1(method);
    o["args"] = args;
    send("flutter/textinput", QJsonDocument(o).toJson(QJsonDocument::Compact));
  }

  void respond(const FlutterPlatformMessage* m, const QByteArray& data) {
    FlutterEngineSendPlatformMessageResponse(engine_, m->response_handle, reinterpret_cast<const uint8_t*>(data.constData()),
                                             static_cast<size_t>(data.size()));
  }

  void onMessage(const FlutterPlatformMessage* m) {
    const QByteArray channel(m->channel);
    const QByteArray body(reinterpret_cast<const char*>(m->message), static_cast<int>(m->message_size));
    QByteArray reply;
    if (channel == "flutter/platform") {
      reply = onPlatform(QJsonDocument::fromJson(body).object());
    } else if (channel == "flutter/textinput") {
      reply = onTextInput(QJsonDocument::fromJson(body).object());
    } else if (channel == "miscord/sailfish") {
      reply = onSailfish(QJsonDocument::fromJson(body).object());
    } else if (channel == "miscord/cover") {
      const QJsonObject call = QJsonDocument::fromJson(body).object();
      if (cover_ && call["method"].toString() == "Cover.set") {
        const QJsonObject a = call["args"].toObject();
        QStringList lines;
        for (const QJsonValue& v : a["lines"].toArray()) lines << v.toString();
        cover_->setContent(a["title"].toString(), lines, a["count"].toInt());
      }
      reply = jsonSuccess(QJsonValue::Null);
    }
    // Anything else answers empty, which Dart reads as "not implemented here".
    if (m->response_handle) respond(m, reply);
  }

  QByteArray onPlatform(const QJsonObject& call) {
    const QString method = call["method"].toString();
    const QJsonValue args = call["args"];
    if (method == "Clipboard.setData") {
      QGuiApplication::clipboard()->setText(args.toObject()["text"].toString());
      return jsonSuccess(QJsonValue::Null);
    }
    if (method == "Clipboard.getData") {
      const QString text = QGuiApplication::clipboard()->text();
      if (text.isNull()) return jsonSuccess(QJsonValue::Null);
      QJsonObject o;
      o["text"] = text;
      return jsonSuccess(o);
    }
    if (method == "Clipboard.hasStrings") {
      QJsonObject o;
      o["value"] = !QGuiApplication::clipboard()->text().isEmpty();
      return jsonSuccess(o);
    }
    if (method == "SystemNavigator.pop") {
      QTimer::singleShot(0, qApp, &QCoreApplication::quit);
      return jsonSuccess(QJsonValue::Null);
    }
    // Haptics, system chrome, sounds: nothing to do, but not an error.
    return jsonSuccess(QJsonValue::Null);
  }

  // What the app's Sailfish stand-ins (app/lib/src/sailfish.dart) ask of the phone.
  QByteArray onSailfish(const QJsonObject& call) {
    const QString method = call["method"].toString();
    const QJsonValue args = call["args"];
    if (method == "openUrl") return jsonSuccess(QDesktopServices::openUrl(QUrl(args.toString())));
    return QByteArray();
  }

  QByteArray onTextInput(const QJsonObject& call) {
    const QString method = call["method"].toString();
    const QJsonValue args = call["args"];
    QInputMethod* im = QGuiApplication::inputMethod();
    if (method == "TextInput.setClient") {
      const QJsonArray a = args.toArray();
      clientId_ = a.at(0).toInt();
      const QJsonObject config = a.at(1).toObject();
      const QString type = config["inputType"].toObject()["name"].toString();
      inputAction_ = config["inputAction"].toString(QStringLiteral("TextInputAction.done"));
      multiline_ = type == "TextInputType.multiline" && inputAction_ == "TextInputAction.newline";
      Qt::InputMethodHints h = Qt::ImhNone;
      if (type == "TextInputType.number" || type == "TextInputType.phone") h |= Qt::ImhDigitsOnly;
      if (type == "TextInputType.emailAddress") h |= Qt::ImhEmailCharactersOnly;
      if (type == "TextInputType.url") h |= Qt::ImhUrlCharactersOnly;
      if (config["obscureText"].toBool()) h |= Qt::ImhHiddenText | Qt::ImhSensitiveData | Qt::ImhNoPredictiveText;
      if (!config["autocorrect"].toBool(true)) h |= Qt::ImhNoPredictiveText;
      hints_ = h;
      emit focusObjectChanged(focusObject());
      im->update(Qt::ImQueryAll);
    } else if (method == "TextInput.clearClient") {
      clientId_ = -1;
      emit focusObjectChanged(focusObject());
      im->hide();
    } else if (method == "TextInput.setEditingState") {
      editing_.fromJson(args.toObject());
      im->update(Qt::ImQueryInput);
    } else if (method == "TextInput.show") {
      if (clientId_ >= 0) {
        requestActivate();
        im->show();
      }
    } else if (method == "TextInput.hide") {
      im->hide();
    } else if (method == "TextInput.setCaretRect" || method == "TextInput.setMarkedTextRect") {
      const QJsonObject r = args.toObject();
      caretRect_ = QRectF(r["x"].toDouble(), r["y"].toDouble(), r["width"].toDouble(), r["height"].toDouble());
    }
    return jsonSuccess(QJsonValue::Null);
  }

  friend class TextInputClient;

 public:
  void setCover(CoverWindow* cover) { cover_ = cover; }

 private:
  CoverWindow* cover_ = nullptr;
  QByteArray lifecycle_ = "AppLifecycleState.resumed";

  FlutterEngine engine_ = nullptr;
  FlutterEngineAOTData aot_ = nullptr;
  QOpenGLContext* context_ = nullptr;
  void* glesLib_ = nullptr;
  FlutterTaskRunnerDescription taskRunner_{};
  FlutterCustomTaskRunners runners_{};
  QByteArray assets_, icu_, elf_;
  bool mouseAdded_ = false;

  TextInputClient textClient_;
  int clientId_ = -1;
  EditingState editing_;
  Qt::InputMethodHints hints_ = Qt::ImhNone;
  QString inputAction_;
  bool multiline_ = false;
  QRectF caretRect_;
};

bool TextInputClient::event(QEvent* e) {
  EditingState& st = window_->editing();
  if (e->type() == QEvent::InputMethodQuery) {
    auto* q = static_cast<QInputMethodQueryEvent*>(e);
    const Qt::InputMethodQueries queries = q->queries();
    // The text around the cursor, without what's being composed.
    QString around = st.text;
    int cursor = st.extent;
    if (st.composeStart >= 0) {
      around.remove(st.composeStart, st.composeEnd - st.composeStart);
      cursor = st.composeStart;
    }
    if (queries & Qt::ImEnabled) q->setValue(Qt::ImEnabled, true);
    if (queries & Qt::ImHints) q->setValue(Qt::ImHints, static_cast<int>(window_->hints()));
    if (queries & Qt::ImSurroundingText) q->setValue(Qt::ImSurroundingText, around);
    if (queries & Qt::ImCursorPosition) q->setValue(Qt::ImCursorPosition, cursor);
    if (queries & Qt::ImAnchorPosition) q->setValue(Qt::ImAnchorPosition, st.composeStart >= 0 ? cursor : st.base);
    if (queries & Qt::ImCurrentSelection)
      q->setValue(Qt::ImCurrentSelection, around.mid(st.selStart(), st.selEnd() - st.selStart()));
    if (queries & Qt::ImCursorRectangle) q->setValue(Qt::ImCursorRectangle, window_->cursorRect());
    q->accept();
    return true;
  }
  if (e->type() == QEvent::InputMethod) {
    auto* ime = static_cast<QInputMethodEvent*>(e);
    // Drop what was being composed; the event says what it becomes.
    if (st.composeStart >= 0) {
      st.text.remove(st.composeStart, st.composeEnd - st.composeStart);
      st.base = st.extent = st.composeStart;
      st.composeStart = st.composeEnd = -1;
    }
    if (ime->replacementLength() > 0 || ime->replacementStart() != 0) {
      const int cursor = st.extent;
      const int from = qBound(0, cursor + ime->replacementStart(), st.text.size());
      const int to = qBound(from, from + ime->replacementLength(), st.text.size());
      st.text.remove(from, to - from);
      st.base = st.extent = from;
    }
    if (!ime->commitString().isEmpty()) st.insert(ime->commitString());
    const QString pre = ime->preeditString();
    if (!pre.isEmpty()) {
      const int at = st.selStart();
      st.text.replace(at, st.selEnd() - at, pre);
      st.composeStart = at;
      st.composeEnd = at + pre.size();
      st.base = st.extent = st.composeEnd;
    }
    window_->editingChanged();
    ime->accept();
    return true;
  }
  if (e->type() == QEvent::KeyPress) {
    QCoreApplication::sendEvent(window_, e);
    return true;
  }
  return QObject::event(e);
}

int main(int argc, char** argv) {
  QGuiApplication app(argc, argv);
  if (const char* name = std::getenv("MISCORD_APP_NAME")) QCoreApplication::setApplicationName(QString::fromLocal8Bit(name));
  startLog();
  // For the app: it's on Sailfish (lib/src/sailfish.dart), and where its
  // Rust core is (flutter_rust_bridge reads this before dlopen's own search).
  qputenv("MISCORD_SAILFISH", "1");
  qputenv("FRB_DART_LOAD_EXTERNAL_LIBRARY_NATIVE_LIB_DIR", QDir(bundleDir()).filePath("lib/").toLocal8Bit());
  FlutterWindow window;
  window.setTitle(QCoreApplication::applicationName());
  window.showFullScreen();
  CoverWindow cover(&window, [](const QString& line) { qInfo("%s", qPrintable(line)); });
  window.setCover(&cover);
  cover.start();
  const int rc = app.exec();
  // Leaving without shutting the engine down: its raster work runs on this
  // thread's event loop, which has stopped, so FlutterEngineShutdown would
  // wait forever and leave the process (and its tile) behind. Ending the
  // process closes its Wayland connection, which takes both windows away.
  qInfo("quitting");
  std::_Exit(rc);
}
