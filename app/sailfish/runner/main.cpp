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
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QDebug>
#include <QDateTime>
#include <MGConfItem>
#include <QDesktopServices>
#include <QRegularExpression>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QElapsedTimer>
#include <QEvent>
#include <QGuiApplication>
#include <QImage>
#include <QMimeData>
#include <QInputMethod>
#include <QInputMethodEvent>
#include <QInputMethodQueryEvent>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeyEvent>
#include <QLocale>
#include <QOpenGLContext>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QScreen>
#include <QSocketNotifier>
#include <QThread>
#include <QTimer>
#include <QTouchEvent>
#include <QUrl>
#include <QWindow>

#include <EGL/egl.h>
#include <dlfcn.h>
#include <keepalive/backgroundactivity.h>
#include <execinfo.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <unistd.h>

#include <atomic>
#include <chrono>
#include <thread>

#include <cerrno>
#include <clocale>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <string>
#include <vector>

#include "call_audio.h"
#include "call_video.h"
#include "camera.h"
#include "cover.h"
#include "positions.h"
#include "video.h"
#include "flutter_embedder.h"

namespace {

// Laid out as Flutter's Linux bundles are, which the Linux plugins expect
// beside the executable: data/flutter_assets, data/icudtl.dat, lib/. The
// executable is /usr/share/<name>/<name>, and /usr/bin/<name> links to it.
QString bundleDir() {
  const QByteArray env = qgetenv("MISCORD_BUNDLE");
  if (!env.isEmpty()) return QString::fromLocal8Bit(env);
  return QCoreApplication::applicationDirPath();
}

// The runner's D-Bus name: a tapped notification calls it, which starts
// Miscord first when it's closed (the package's D-Bus service file).
QString busName() {
  return "app.miscord." + QCoreApplication::applicationName().replace('-', '_');
}

// A D-Bus value as plain Qt values: a{sv}, arrays and variants come to a
// virtual object as QDBusArguments to read.
QVariant plainDBus(const QVariant& v) {
  if (v.userType() == qMetaTypeId<QDBusVariant>()) return plainDBus(v.value<QDBusVariant>().variant());
  if (v.userType() != qMetaTypeId<QDBusArgument>()) return v;
  const QDBusArgument arg = v.value<QDBusArgument>();
  switch (arg.currentType()) {
    case QDBusArgument::MapType: {
      QVariantMap map;
      arg.beginMap();
      while (!arg.atEnd()) {
        arg.beginMapEntry();
        const QVariant key = plainDBus(arg.asVariant());
        const QVariant value = plainDBus(arg.asVariant());
        arg.endMapEntry();
        map.insert(key.toString(), value);
      }
      arg.endMap();
      return map;
    }
    case QDBusArgument::ArrayType: {
      QVariantList list;
      arg.beginArray();
      while (!arg.atEnd()) list << plainDBus(arg.asVariant());
      arg.endArray();
      return list;
    }
    case QDBusArgument::StructureType: {
      QVariantList list;
      arg.beginStructure();
      while (!arg.atEnd()) list << plainDBus(arg.asVariant());
      arg.endStructure();
      return list;
    }
    default:
      return plainDBus(arg.asVariant());
  }
}

// The runner on D-Bus, without moc, under busName():
// - at /, app.miscord.Notifications: open(action, payload), which a tapped
//   notification calls (lib/src/sailfish.dart writes the call into it), and
//   show(), which a second start of Miscord calls before leaving;
// - at /share/<method>, org.sailfishos.share: share(a{sv}), which
//   Sailfish's share menu calls when something's shared to Miscord (the
//   desktop file's X-Share Method, named for the app's Sailjail ids).
// The package's D-Bus service file starts Miscord first when it's closed.
class RunnerBus : public QDBusVirtualObject {
 public:
  RunnerBus(std::function<void(const QString&, const QString&)> open, std::function<void()> show,
            std::function<void(const QVariantMap&)> share)
      : open_(std::move(open)), show_(std::move(show)), share_(std::move(share)) {}

  QString introspect(const QString& path) const override {
    if (path.startsWith(QLatin1String("/share/")))
      return QStringLiteral(
          "<interface name=\"org.sailfishos.share\"><method name=\"share\">"
          "<arg name=\"shareConfiguration\" type=\"a{sv}\" direction=\"in\"/></method></interface>");
    if (path == QLatin1String("/"))
      return QStringLiteral(
          "<interface name=\"app.miscord.Notifications\"><method name=\"open\">"
          "<arg name=\"action\" type=\"s\" direction=\"in\"/><arg name=\"payload\" type=\"s\" direction=\"in\"/>"
          "</method><method name=\"show\"/></interface><node name=\"share\"/>");
    return QString();
  }

  bool handleMessage(const QDBusMessage& m, const QDBusConnection& bus) override {
    const QList<QVariant> args = m.arguments();
    if (m.interface() == QLatin1String("app.miscord.Notifications") && m.member() == QLatin1String("open")) {
      open_(args.value(0).toString(), args.value(1).toString());
    } else if (m.interface() == QLatin1String("app.miscord.Notifications") && m.member() == QLatin1String("show")) {
      show_();
    } else if (m.path().startsWith(QLatin1String("/share/")) && m.member() == QLatin1String("share")) {
      share_(plainDBus(args.value(0)).toMap());
    } else {
      return false;
    }
    bus.send(m.createReply());
    return true;
  }

 private:
  std::function<void(const QString&, const QString&)> open_;
  std::function<void()> show_;
  std::function<void(const QVariantMap&)> share_;
};

// Flutter's standard method codec, as much as miscord/window needs: a
// method's name in (its argument isn't needed here), null or a bool out.
QString standardMethodName(const QByteArray& b) {
  if (b.size() < 2 || b[0] != 7) return QString();
  int pos = 1;
  quint32 size = static_cast<uchar>(b[pos++]);
  if (size == 254 && b.size() >= pos + 2) {
    size = static_cast<uchar>(b[pos]) | static_cast<uchar>(b[pos + 1]) << 8;
    pos += 2;
  } else if (size == 255 && b.size() >= pos + 4) {
    size = 0;
    for (int i = 3; i >= 0; i--) size = size << 8 | static_cast<uchar>(b[pos + i]);
    pos += 4;
  }
  return QString::fromUtf8(b.mid(pos, static_cast<int>(size)));
}

QByteArray standardSuccess() { return QByteArray("\x00\x00", 2); }
QByteArray standardSuccess(bool value) { return QByteArray(value ? "\x00\x01" : "\x00\x02", 2); }

// Flutter's JSON method codec: {"method": ..., "args": ...} in, [result] out.
QByteArray jsonSuccess(const QJsonValue& result) {
  QJsonArray envelope;
  envelope.append(result);
  return QJsonDocument(envelope).toJson(QJsonDocument::Compact);
}

// Everything the runner says goes to stderr and to
// ~/.cache/<app>/runner.log, as apps started from the home screen have no
// terminal to read.

// The log is the process's stderr, so what the engine, the Dart VM and the
// Rust core print there (panics, fatal errors) lands in it too.
void logLine(QtMsgType, const QMessageLogContext&, const QString& msg) {
  const QByteArray line = (QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss.zzz ")) + msg + '\n').toUtf8();
  if (write(STDERR_FILENO, line.constData(), static_cast<size_t>(line.size())) < 0) return;
}

void writeRaw(const char* text) {
  if (write(STDERR_FILENO, text, strlen(text)) < 0) return;
}

// The package was updated: its %post sends SIGHUP, which wakes the main
// thread through this pipe (a handler can only write) to start again as the
// new version.
int hangUpPipe[2] = {-1, -1};

void onHangUp(int) {
  const char c = 1;
  if (write(hangUpPipe[1], &c, 1) < 0) return;
}

// A crash writes where it happened before the process goes (async-signal-safe
// calls only), then dies of the same signal.
void onCrash(int sig) {
  writeRaw(sig == SIGUSR2 ? "--- main thread's stack:\n" : "--- crashed with signal ");
  if (sig != SIGUSR2) {
    char n[8];
    int i = 0;
    for (int v = sig; v > 0 && i < 6; v /= 10) n[i++] = static_cast<char>('0' + v % 10);
    while (i > 0) {
      const char c = n[--i];
      if (write(STDERR_FILENO, &c, 1) < 0) break;
    }
    writeRaw(" ---\n");
  }
  void* frames[64];
  backtrace_symbols_fd(frames, backtrace(frames, 64), STDERR_FILENO);
  if (sig == SIGUSR2) return;
  signal(sig, SIG_DFL);
  raise(sig);
}

void catchCrashes() {
  void* warm[1];
  backtrace(warm, 1);  // loads libgcc's unwinder now, not inside the handler
  static char altStack[64 * 1024];
  stack_t ss{};
  ss.ss_sp = altStack;
  ss.ss_size = sizeof altStack;
  sigaltstack(&ss, nullptr);
  struct sigaction sa{};
  sa.sa_handler = onCrash;
  sa.sa_flags = SA_ONSTACK;
  sigemptyset(&sa.sa_mask);
  for (int sig : {SIGSEGV, SIGBUS, SIGILL, SIGABRT, SIGFPE, SIGTRAP, SIGUSR2}) sigaction(sig, &sa, nullptr);
}

// If Qt's main thread (which also runs the engine's platform and raster work)
// stops for 5 s, log its stack once per stall.
// Timed on CLOCK_MONOTONIC, which stops while the phone sleeps: the wall
// clock would call every wake-up a stall.
std::atomic<qint64> mainBeat{0};
qint64 monotonicMs() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
void watchMainThread() {
  const pthread_t main = pthread_self();
  auto* beat = new QTimer();
  QObject::connect(beat, &QTimer::timeout, [] { mainBeat = monotonicMs(); });
  beat->start(500);
  mainBeat = monotonicMs();
  std::thread([main] {
    qint64 reported = 0;
    for (;;) {
      std::this_thread::sleep_for(std::chrono::seconds(1));
      const qint64 last = mainBeat.load();
      if (monotonicMs() - last > 5000 && reported != last) {
        reported = last;
        qWarning("main thread has been stuck for over 5 s");
        pthread_kill(main, SIGUSR2);
      }
    }
  }).detach();
}

void startLog() {
  const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/" +
                      QCoreApplication::applicationName();
  QDir().mkpath(dir);
  const int fd = open(QFile::encodeName(dir + "/runner.log").constData(), O_WRONLY | O_CREAT | O_TRUNC | O_APPEND, 0600);
  if (fd >= 0) {
    dup2(fd, STDOUT_FILENO);
    dup2(fd, STDERR_FILENO);
    close(fd);
  }
  setvbuf(stdout, nullptr, _IONBF, 0);
  qInstallMessageHandler(logLine);
  catchCrashes();
}

// Numbers in a dconf value however it's shaped: a list of lists, a list, or text.
void collectNumbers(const QVariant& v, QList<int>* out) {
  if (v.type() == QVariant::List) {
    for (const QVariant& item : v.toList()) collectNumbers(item, out);
  } else if (v.type() == QVariant::String) {
    auto it = QRegularExpression(QStringLiteral("-?\\d+")).globalMatch(v.toString());
    while (it.hasNext()) out->append(it.next().captured().toInt());
  } else if (v.canConvert<int>()) {
    out->append(v.toInt());
  }
}

// The camera's notch at the top in the screen's pixels, as Silica learns it
// (Screen.topCutout): the first rectangle (x, y, width, height) of
// /desktop/sailfish/silica/cutouts, which each phone's adaptation sets.
QRect topCutout() {
  const QVariant v = MGConfItem(QStringLiteral("/desktop/sailfish/silica/cutouts")).value();
  QList<int> n;
  collectNumbers(v, &n);
  qInfo("cutouts setting: %s (%d numbers)", qPrintable(v.toString()), n.size());
  if (n.size() < 4 || n[2] <= 0 || n[3] <= 0) return QRect();
  return QRect(n[0], n[1], n[2], n[3]);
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
    callVideos_.clearEngine();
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
      closed("window");
      return true;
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
    // Out of sight in the background, there's no window to draw into.
    renderer.open_gl.make_current = [](void* w) { return self(w)->handle() && self(w)->context_->makeCurrent(self(w)); };
    renderer.open_gl.clear_current = [](void* w) {
      self(w)->context_->doneCurrent();
      return true;
    };
    renderer.open_gl.present = [](void* w) {
      if (!self(w)->handle()) return false;
      self(w)->context_->swapBuffers(self(w));
      return true;
    };
    renderer.open_gl.fbo_callback = [](void* w) -> uint32_t { return self(w)->context_->defaultFramebufferObject(); };
    // Images are uploaded on the engine's IO thread, with a context of its
    // own that shares the window's.
    makeResourceContext();
    // Video: mpv draws into textures the engine asks for frame by frame.
    video_ = new VideoOutputs(
        QDir(bundleDir()).filePath("lib/libmpv.so.2").toLocal8Bit(),
        [this](const QByteArray& message) { send("com.alexmercerind/media_kit_video", message); },
        [this](const char* name) { return glProc(name); });
    video_->setShare(eglGetCurrentDisplay(), eglGetCurrentContext());
    renderer.open_gl.gl_external_texture_frame_callback = [](void* w, int64_t id, size_t, size_t,
                                                             FlutterOpenGLTexture* texture) {
      if (CallVideos::owns(id)) return self(w)->callVideos_.frame(id, texture);
      return self(w)->video_->frame(id, texture);
    };
    renderer.open_gl.make_resource_current = [](void* w) {
      FlutterWindow* me = self(w);
      if (me->resourceContext_ == EGL_NO_CONTEXT) return false;
      return eglMakeCurrent(me->eglDisplay_, me->resourceSurface_, me->resourceSurface_, me->resourceContext_) == EGL_TRUE;
    };
    renderer.open_gl.gl_proc_resolver = [](void* w, const char* name) { return self(w)->glProc(name); };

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
    assets_ = QDir(dir).filePath("data/flutter_assets").toLocal8Bit();
    icu_ = QDir(dir).filePath("data/icudtl.dat").toLocal8Bit();

    FlutterProjectArgs args{};
    args.struct_size = sizeof(FlutterProjectArgs);
    args.assets_path = assets_.constData();
    args.icu_data_path = icu_.constData();
    args.custom_task_runners = &runners_;
    args.platform_message_callback = [](const FlutterPlatformMessage* m, void* w) { self(w)->onMessage(m); };
    args.log_message_callback = [](const char* tag, const char* message, void*) { qInfo("%s: %s", tag, message); };
    args.shutdown_dart_vm_when_done = true;

    if (FlutterEngineRunsAOTCompiledDartCode()) {
      elf_ = QDir(dir).filePath("lib/libapp.so").toLocal8Bit();
      FlutterEngineAOTDataSource source{};
      source.type = kFlutterEngineAOTDataSourceTypeElfPath;
      source.elf_path = elf_.constData();
      if (FlutterEngineCreateAOTData(&source, &aot_) != kSuccess) qFatal("Couldn't load %s", elf_.constData());
      args.aot_data = aot_;
    }

    qInfo("starting the engine (%s)", aot_ ? "release" : "debug");
    const FlutterEngineResult r = FlutterEngineRun(FLUTTER_ENGINE_VERSION, &renderer, &args, this, &engine_);
    if (r != kSuccess || !engine_) qFatal("The Flutter engine didn't start (%d) from %s", r, dir.toLocal8Bit().constData());

    qInfo("engine running");
    video_->setEngine(engine_);
    callVideos_.setEngine(engine_);
    sendLocales();
    sendSettings();
    sendLifecycle("AppLifecycleState.resumed");
  }

  static FlutterWindow* self(void* w) { return static_cast<FlutterWindow*>(w); }

  // GL's functions: Android's GLES library has them all, where EGL may not
  // give out the core ones.
  void* glProc(const char* name) {
    if (glesLib_) {
      if (void* p = dlsym(glesLib_, name)) return p;
    }
    return reinterpret_cast<void*>(context_->getProcAddress(name));
  }

  // A second EGL context sharing the window's (current now), for the
  // engine's IO thread: without one, Flutter uploads every image on the
  // drawing thread. Surfaceless where the driver allows, else a 1x1 pbuffer.
  void makeResourceContext() {
    eglDisplay_ = eglGetCurrentDisplay();
    const EGLContext main = eglGetCurrentContext();
    if (eglDisplay_ == EGL_NO_DISPLAY || main == EGL_NO_CONTEXT) {
      qWarning("resource context: no current EGL context to share");
      return;
    }
    EGLint configId = 0, version = 2;
    eglQueryContext(eglDisplay_, main, EGL_CONFIG_ID, &configId);
    eglQueryContext(eglDisplay_, main, EGL_CONTEXT_CLIENT_VERSION, &version);
    const EGLint want[] = {EGL_CONFIG_ID, configId, EGL_NONE};
    EGLConfig config = nullptr;
    EGLint found = 0;
    if (!eglChooseConfig(eglDisplay_, want, &config, 1, &found) || found != 1) {
      qWarning("resource context: no config %d", configId);
      return;
    }
    const EGLint attrs[] = {EGL_CONTEXT_CLIENT_VERSION, version, EGL_NONE};
    resourceContext_ = eglCreateContext(eglDisplay_, config, main, attrs);
    if (resourceContext_ == EGL_NO_CONTEXT) {
      qWarning("resource context: eglCreateContext failed (0x%x)", eglGetError());
      return;
    }
    const char* extensions = eglQueryString(eglDisplay_, EGL_EXTENSIONS);
    const bool surfaceless = extensions && std::strstr(extensions, "EGL_KHR_surfaceless_context");
    if (!surfaceless) {
      const EGLint size[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
      resourceSurface_ = eglCreatePbufferSurface(eglDisplay_, config, size);
      if (resourceSurface_ == EGL_NO_SURFACE) {
        qWarning("resource context: no pbuffer (0x%x)", eglGetError());
        eglDestroyContext(eglDisplay_, resourceContext_);
        resourceContext_ = EGL_NO_CONTEXT;
        return;
      }
    }
    qInfo("resource context made (%s, GLES %d)", surfaceless ? "surfaceless" : "pbuffer", version);
  }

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
    } else if (channel == "miscord/window") {
      reply = onWindow(standardMethodName(body));
    } else if (channel == "miscord/location") {
      // Answered once there's a position, perhaps much later.
      const FlutterPlatformMessageResponseHandle* handle = m->response_handle;
      positions_.onMessage(QJsonDocument::fromJson(body).object(), [this, handle](const QByteArray& r) {
        if (handle) {
          FlutterEngineSendPlatformMessageResponse(engine_, handle, reinterpret_cast<const uint8_t*>(r.constData()),
                                                   static_cast<size_t>(r.size()));
        }
      });
      return;
    } else if (channel == "miscord/camera") {
      reply = cameras_.onMessage(QJsonDocument::fromJson(body).object());
    } else if (channel == "miscord/video") {
      reply = callVideos_.onMessage(body);
    } else if (channel == "miscord/call") {
      reply = callAudio_.onMessage(QJsonDocument::fromJson(body).object());
    } else if (channel == "com.alexmercerind/media_kit_video") {
      reply = video_->onMessage(body);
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
    if (method == "clipboardFiles") return jsonSuccess(clipboardFiles());
    if (method == "share") return jsonSuccess(share(args.toObject()));
    if (method == "copyImage") {
      // A picture copied from the viewer, as a picture (Flutter's clipboard
      // is text only): read from the file the app wrote.
      const QImage image(args.toString());
      if (!image.isNull()) QGuiApplication::clipboard()->setImage(image);
      return jsonSuccess(!image.isNull());
    }
    if (method == "background") {
      setBackground(args.toObject()["every"].toInt());
      return jsonSuccess(QJsonValue::Null);
    }
    if (method == "listen") {
      // The app's ready for tapped notifications; any from before it was
      // (the tap that started it) go now.
      listening_ = true;
      const QList<QJsonObject> waiting = tapped_;
      tapped_.clear();
      for (const QJsonObject& tap : waiting) sendTap(tap);
      const QList<QJsonObject> shares = shared_;
      shared_.clear();
      for (const QJsonObject& share : shares) sendCall("share", share);
      return jsonSuccess(QJsonValue::Null);
    }
    return QByteArray();
  }

 public:
  // A notification tapped, over D-Bus: Miscord comes forward, and the app
  // hears which and what for.
  // Something shared to Miscord from another app's share menu: Miscord
  // comes forward and the app asks where to send it. The menu hands it as
  // ShareAction's configuration, which ShareAction itself reads; the
  // browser's links come as {type: text/x-url, status: the address,
  // linkTitle}, which ShareProvider can't read, so they're read here.
  void sharedToUs(const QVariantMap& config) {
    {
      QString seen = QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(config)).toJson(QJsonDocument::Compact));
      if (seen.size() > 600) seen = seen.left(600) + "…";
      qInfo("shared to us: %s", qPrintable(seen));
    }
    QVariantList resources;
    if (!qml_) qml_ = new QQmlEngine(this);
    QQmlComponent component(qml_);
    component.setData("import Sailfish.Share 1.0\nShareAction {}\n", QUrl());
    if (QObject* action = component.create()) {
      if (QMetaObject::invokeMethod(action, "loadConfiguration", Q_ARG(QVariantMap, config)) ||
          QMetaObject::invokeMethod(action, "loadConfiguration", Q_ARG(QVariant, QVariant(config))))
        resources = plainDBus(action->property("resources")).toList();
      delete action;
    } else {
      qWarning("shared to us: %s", qPrintable(component.errorString()));
    }
    if (resources.isEmpty()) resources = config.value("resources").toList();

    QJsonArray files;
    QStringList texts;
    QString subject;
    auto addFile = [&](const QString& path, const QString& name) {
      QJsonObject f;
      f["path"] = path;
      if (!name.isEmpty()) f["name"] = name;
      files << f;
    };
    for (const QVariant& r : resources) {
      const QVariant v = plainDBus(r);
      if (v.type() == QVariant::Map) {
        const QVariantMap m = v.toMap();
        if (!m.value("filePath").toString().isEmpty()) {
          addFile(m.value("filePath").toString(), m.value("name").toString());
        } else if (m.contains("status")) {
          texts << m.value("status").toString();
          subject = m.value("linkTitle").toString();
        } else if (!m.value("data").toString().isEmpty()) {
          texts << m.value("data").toString();
          if (subject.isEmpty()) subject = m.value("name").toString();
        }
      } else if (v.type() == QVariant::Url) {
        const QUrl url = v.toUrl();
        if (url.isLocalFile()) addFile(url.toLocalFile(), QString());
        else texts << url.toString();
      } else {
        const QString text = v.toString();
        const QString path = text.startsWith("file://") ? QUrl(text).toLocalFile() : text;
        if (!path.isEmpty() && QFileInfo(path).isFile()) addFile(path, QString());
        else if (!text.isEmpty()) texts << text;
      }
    }
    QJsonObject share;
    if (!texts.isEmpty()) share["text"] = texts.join("\n");
    if (!subject.isEmpty()) share["subject"] = subject;
    share["files"] = files;
    qInfo("shared to us: %d file(s), %d text(s)", files.size(), texts.size());
    bringForward();
    if (listening_)
      sendCall("share", share);
    else
      shared_ << share;
  }

  void notificationTapped(const QString& action, const QString& payload) {
    qInfo("notification tapped: %s", qPrintable(action));
    bringForward();
    QJsonObject tap;
    tap["action"] = action;
    tap["payload"] = payload;
    if (listening_)
      sendTap(tap);
    else
      tapped_ << tap;
  }

 private:

  // What's on the clipboard to attach: copied files as their paths, or a
  // copied image saved as a PNG for the app to send (Flutter's clipboard is
  // text only). Pastes from earlier than a day ago are cleared away.
  QJsonObject clipboardFiles() {
    QJsonObject out;
    QJsonArray files;
    const QMimeData* data = QGuiApplication::clipboard()->mimeData();
    if (data) {
      for (const QUrl& url : data->urls())
        if (url.isLocalFile()) files << url.toLocalFile();
      if (files.isEmpty() && data->hasImage()) {
        const QImage image = qvariant_cast<QImage>(data->imageData());
        const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/pasted";
        QDir pasted(dir);
        pasted.mkpath(".");
        const QDateTime dayAgo = QDateTime::currentDateTime().addDays(-1);
        for (const QFileInfo& old : pasted.entryInfoList(QDir::Files))
          if (old.lastModified() < dayAgo) QFile::remove(old.absoluteFilePath());
        const QString path = dir + "/image-" + QString::number(QDateTime::currentMSecsSinceEpoch()) + ".png";
        if (!image.isNull() && image.save(path, "PNG")) out["image"] = path;
      }
    }
    out["files"] = files;
    return out;
  }

  // Opens Sailfish's share menu (Sailfish.Share's ShareAction, the one
  // Silica apps use) with files by their paths, or text as a named piece of
  // content. False if the share module isn't there.
  bool share(const QJsonObject& what) {
    if (!qml_) qml_ = new QQmlEngine(this);
    QQmlComponent component(qml_);
    component.setData("import Sailfish.Share 1.0\nShareAction {}\n", QUrl());
    QObject* action = component.create();
    if (!action) {
      qWarning("share: %s", qPrintable(component.errorString()));
      return false;
    }
    QVariantList resources;
    if (what.contains("files")) {
      for (const QJsonValue& file : what["files"].toArray()) resources << file.toString();
    } else {
      QVariantMap content;
      content["name"] = what["name"].toString();
      content["data"] = what["text"].toString();
      content["type"] = what["mimeType"].toString();
      resources << content;
    }
    action->setProperty("resources", resources);
    action->setProperty("mimeType", what["mimeType"].toString());
    if (what.contains("title")) action->setProperty("title", what["title"].toString());
    const bool triggered = QMetaObject::invokeMethod(action, "trigger");
    // The menu's its own app; the action's done once it's asked for it.
    action->deleteLater();
    return triggered;
  }

  void sendTap(const QJsonObject& tap) { sendCall("notification", tap); }

  // A call to the app over miscord/sailfish (lib/src/sailfish.dart).
  void sendCall(const char* method, const QJsonValue& args) {
    QJsonObject call;
    call["method"] = QString::fromLatin1(method);
    call["args"] = args;
    send("miscord/sailfish", QJsonDocument(call).toJson(QJsonDocument::Compact));
  }

 public:
  // ---- out of sight ----
  // Closing Miscord (its window, or its tile) quits, unless the app's
  // "when Miscord is closed" choice checks every so often: then the
  // windows go, the process stays, and a Nemo keepalive wakes the phone
  // every [every] seconds for the app's sync to catch up and notify.
  void closed(const char* what) {
    if (backgroundEvery_ <= 0) {
      qInfo("%s closed by the home screen", what);
      QTimer::singleShot(0, qApp, &QCoreApplication::quit);
      return;
    }
    if (hidden_) return;
    qInfo("%s closed by the home screen: carrying on out of sight", what);
    hidden_ = true;
    lifecycle_ = "AppLifecycleState.paused";
    sendLifecycle("AppLifecycleState.paused");
    QTimer::singleShot(0, this, [this] {
      if (cover_) cover_->stop();
      if (context_) context_->doneCurrent();
      destroy();
    });
  }

  // Started again by an update while out of sight: out of sight again once
  // the app has said whether it checks in the background (or quit, if not).
  void setStartHidden() { startHidden_ = true; }
  bool outOfSight() const { return hidden_; }

  void setBackground(int every) {
    backgroundEvery_ = every;
    if (startHidden_) {
      startHidden_ = false;
      QTimer::singleShot(0, this, [this] { closed("update"); });
    }
    if (every <= 0) {
      if (activity_) activity_->stop();
      qInfo("background: off");
      return;
    }
    if (!activity_) {
      activity_ = new BackgroundActivity(this);
      QObject::connect(activity_, &BackgroundActivity::running, this, [this] { woke(); });
    }
    // A range rather than a time, so the phone wakes for us together with
    // other apps' wake-ups.
    activity_->wait(every * 3 / 4, every);
    qInfo("background: checking every %d s", every);
  }

  // Woken: while out of sight or in the switcher (not when in use, when
  // sync's running anyway), the app's sync asks the server afresh, and
  // again once the network's surely back; the phone stays up for 30 s.
  void woke() {
    if (lifecycle_ != "AppLifecycleState.resumed") {
      qInfo("woken to check");
      sendCall("wake", QJsonValue::Null);
      QTimer::singleShot(12000, this, [this] { sendCall("wake", QJsonValue::Null); });
    }
    QTimer::singleShot(30000, this, [this] {
      if (!activity_) return;
      if (backgroundEvery_ > 0)
        activity_->wait();
      else
        activity_->stop();
    });
  }

  void bringForward() {
    const bool wasHidden = hidden_;
    hidden_ = false;
    showFullScreen();
    raise();
    requestActivate();
    // Out of sight, the cover went with the window; it names the window
    // again, now it's a new one.
    if (wasHidden && cover_) cover_->start();
  }

  // Miscord's window channel (lib/src/tray.dart), which the desktop runner
  // also answers: shown when a notification's opened, and quitting.
  QByteArray onWindow(const QString& method) {
    if (method == "show") {
      bringForward();
      return standardSuccess();
    }
    if (method == "visible") return standardSuccess(lifecycle_ == "AppLifecycleState.resumed");
    if (method == "hide") return standardSuccess();
    if (method == "quit") {
      QTimer::singleShot(0, qApp, &QCoreApplication::quit);
      return standardSuccess();
    }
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
  QQmlEngine* qml_ = nullptr;
  bool listening_ = false;
  QList<QJsonObject> tapped_;
  QList<QJsonObject> shared_;
  int backgroundEvery_ = 0;
  bool hidden_ = false;
  bool startHidden_ = false;
  BackgroundActivity* activity_ = nullptr;
  EGLDisplay eglDisplay_ = EGL_NO_DISPLAY;
  EGLContext resourceContext_ = EGL_NO_CONTEXT;
  EGLSurface resourceSurface_ = EGL_NO_SURFACE;
  QByteArray lifecycle_ = "AppLifecycleState.resumed";

  FlutterEngine engine_ = nullptr;
  FlutterEngineAOTData aot_ = nullptr;
  QOpenGLContext* context_ = nullptr;
  VideoOutputs* video_ = nullptr;
  // The core the app loads (lib/src/rust/frb_generated.dart), whose
  // miscord_camera_frame() takes the camera's frames.
  Positions positions_{[this](const QByteArray& call) { send("miscord/location", call); }};
  CallAudio callAudio_{[this](const QByteArray& call) { send("miscord/call", call); }};
  Cameras cameras_{QDir(bundleDir()).filePath("lib/libmiscord_bridge.so").toLocal8Bit()};
  // Call video the core draws (call_video.h), from the same library.
  CallVideos callVideos_{QDir(bundleDir()).filePath("lib/libmiscord_bridge.so").toLocal8Bit()};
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
  // mpv reads numbers as C does, and won't start under a locale that doesn't;
  // Qt has set the phone's. Qt's own number formatting doesn't use it.
  setlocale(LC_NUMERIC, "C");
  if (const char* name = std::getenv("MISCORD_APP_NAME")) QCoreApplication::setApplicationName(QString::fromLocal8Bit(name));
  // Miscord already running, maybe out of sight after being closed: bring
  // that one forward, and leave (before the log, which is that one's).
  {
    QDBusConnection session = QDBusConnection::sessionBus();
    if (session.interface() && session.interface()->isServiceRegistered(busName())) {
      const QDBusMessage reply = session.call(
          QDBusMessage::createMethodCall(busName(), "/", "app.miscord.Notifications", "show"), QDBus::Block, 5000);
      if (reply.type() == QDBusMessage::ReplyMessage) return 0;
    }
  }
  app.setQuitOnLastWindowClosed(false);
  startLog();
  watchMainThread();
  qInfo("%s starting", qPrintable(QCoreApplication::applicationName()));
  // For the app: it's on Sailfish (lib/src/sailfish.dart), and where its
  // Rust core is (flutter_rust_bridge reads this before dlopen's own search).
  qputenv("MISCORD_SAILFISH", "1");
  qputenv("MISCORD_DBUS_NAME", busName().toLocal8Bit());
  // Where the camera's notch ends, in the screen's pixels: the embedder API
  // has no padding to say it with, so the app adds it (lib/src/sailfish.dart).
  const QRect cutout = topCutout();
  if (!cutout.isNull() && cutout.top() < 200) qputenv("MISCORD_CUTOUT_BOTTOM", QByteArray::number(cutout.bottom() + 1));
  // media_kit's libmpv, from the package (build-mpv.sh).
  qputenv("LIBMPV_LIBRARY_PATH", QDir(bundleDir()).filePath("lib/libmpv.so.2").toLocal8Bit());
  qputenv("FRB_DART_LOAD_EXTERNAL_LIBRARY_NATIVE_LIB_DIR", QDir(bundleDir()).filePath("lib/").toLocal8Bit());
  FlutterWindow window;
  window.setTitle(QCoreApplication::applicationName());
  if (app.arguments().contains(QStringLiteral("--hidden"))) window.setStartHidden();
  window.showFullScreen();
  CoverWindow cover(&window, [](const QString& line) { qInfo("%s", qPrintable(line)); });
  cover.setOnClose([&window] { window.closed("cover"); });
  window.setCover(&cover);
  RunnerBus bus([&window](const QString& action, const QString& payload) { window.notificationTapped(action, payload); },
                [&window] { window.bringForward(); }, [&window](const QVariantMap& config) { window.sharedToUs(config); });
  QDBusConnection session = QDBusConnection::sessionBus();
  if (!session.registerVirtualObject("/", &bus, QDBusConnection::SubPath) || !session.registerService(busName()))
    qWarning("couldn't take %s on D-Bus: %s", qPrintable(busName()), qPrintable(session.lastError().message()));
  cover.start();
  // Updated: quit, so the next start is the new version. Starting again in
  // place (execv) left a process that never drew and kept the launcher from
  // starting another until it was killed. Told by the package's %post
  // (SIGHUP), or seen from our own file being replaced (an update whose %post
  // couldn't reach us), checked each minute and whenever we're brought up.
  auto quitForUpdate = [](const char* how) {
    qInfo("updated (%s): quitting, so the next start is the new version", how);
    QTimer::singleShot(0, qApp, &QCoreApplication::quit);
  };
  if (pipe2(hangUpPipe, O_CLOEXEC) == 0) {
    struct sigaction sa{};
    sa.sa_handler = onHangUp;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGHUP, &sa, nullptr);
    auto* updated = new QSocketNotifier(hangUpPipe[0], QSocketNotifier::Read, &app);
    QObject::connect(updated, &QSocketNotifier::activated, [quitForUpdate] {
      char c;
      if (read(hangUpPipe[0], &c, 1) < 0) return;
      quitForUpdate("told by the package");
    });
  }
  auto checkReplaced = [quitForUpdate] {
    char path[4096];
    const ssize_t n = readlink("/proc/self/exe", path, sizeof path - 1);
    if (n <= 0) return;
    path[n] = 0;
    if (strstr(path, " (deleted)")) quitForUpdate("our file was replaced");
  };
  auto* replacedCheck = new QTimer(&app);
  QObject::connect(replacedCheck, &QTimer::timeout, checkReplaced);
  replacedCheck->start(60 * 1000);
  QObject::connect(&app, &QGuiApplication::applicationStateChanged, [checkReplaced](Qt::ApplicationState s) {
    if (s == Qt::ApplicationActive) checkReplaced();
  });
  const int rc = app.exec();
  // Leaving without shutting the engine down: its raster work runs on this
  // thread's event loop, which has stopped, so FlutterEngineShutdown would
  // wait forever and leave the process (and its tile) behind. Ending the
  // process closes its Wayland connection, which takes both windows away.
  qInfo("quitting");
  std::_Exit(rc);
}
