// miscord-web-qt: one web page drawn off screen by Qt WebEngine, for
// Miscord (linux/web/web_pages.cc), where the system has Qt WebEngine and
// no WPE WebKit.
//
//   miscord-web-qt --fd N --width W --height H     (QT_SCALE_FACTOR: scale)
//   miscord-web-qt --check                         (exits 0 if it can run)
//
// Talks over the SOCK_SEQPACKET socket N, one message a packet, its words
// split by spaces (the last may hold spaces):
//   in:  load <base>\n<html>; resize W H; pointer KIND X Y BUTTON BUTTONS
//        MODS; scroll X Y DX DY PRECISE MODS; key DOWN KEYVAL MODS;
//        focus ON; leave; ack
//   out: frame W H, with a memfd when the buffer is new (RGBA, premultiplied,
//        W*4 a row), and no other frame until "ack"; cursor NAME;
//        fullscreen ON; open URL; crashed
// It goes when the socket closes.

#include <QCursor>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSocketNotifier>
#include <QTimer>
#include <QWheelEvent>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>

#include <sys/mman.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>

namespace {

const char* kPage = R"QML(
import QtQuick
import QtWebEngine

WebEngineView {
  id: web
  // Its own profile, with no storage name: kept in memory only, so nothing
  // carries from one play to the next.
  profile: WebEngineProfile {}
  settings.playbackRequiresUserGesture: false
  settings.fullScreenSupportEnabled: true
  settings.showScrollBars: false
  onFullScreenRequested: (request) => { request.accept(); bridge.fullscreen(request.toggleOn) }
  onNewWindowRequested: (request) => bridge.open(request.requestedUrl.toString())
  onRenderProcessTerminated: (status, code) => bridge.crashed()
  onContextMenuRequested: (request) => { request.accepted = true }
  function show(html, base) { web.loadHtml(html, base) }
  function leave() { web.triggerWebAction(WebEngineView.ExitFullScreen) }
}
)QML";

int sock = -1;

void Send(const QByteArray& message, int fd = -1) {
  iovec iov{const_cast<char*>(message.constData()), static_cast<size_t>(message.size())};
  msghdr msg{};
  msg.msg_iov = &iov;
  msg.msg_iovlen = 1;
  alignas(cmsghdr) char control[CMSG_SPACE(sizeof(int))];
  if (fd >= 0) {
    msg.msg_control = control;
    msg.msg_controllen = sizeof(control);
    cmsghdr* c = CMSG_FIRSTHDR(&msg);
    c->cmsg_level = SOL_SOCKET;
    c->cmsg_type = SCM_RIGHTS;
    c->cmsg_len = CMSG_LEN(sizeof(int));
    memcpy(CMSG_DATA(c), &fd, sizeof(int));
  }
  if (sendmsg(sock, &msg, MSG_NOSIGNAL) < 0) QCoreApplication::exit(0);
}

}  // namespace

// What the page in QML tells us.
class Bridge : public QObject {
  Q_OBJECT
 public:
  Q_INVOKABLE void fullscreen(bool on) { Send(on ? "fullscreen 1" : "fullscreen 0"); }
  Q_INVOKABLE void open(const QString& url) {
    if (url.startsWith("https://")) Send("open " + url.toUtf8());
  }
  Q_INVOKABLE void crashed() { Send("crashed"); }
};

namespace {

// The page's window, and its frames into shared memory.
struct Host {
  QQuickWindow* window = nullptr;
  QObject* page = nullptr;
  int memfd = -1;
  uint8_t* pixels = nullptr;
  size_t size = 0;
  bool waiting = false;  // for "ack"
  bool dirty = false;
  bool grabbing = false;
  bool scheduled = false;
  qint64 last = 0;
  QElapsedTimer clock;
  QString cursor;

  void Schedule() {
    dirty = true;
    if (waiting || scheduled) return;
    scheduled = true;
    // About 60 a second at most.
    const qint64 wait = std::max<qint64>(0, last + 16 - clock.elapsed());
    QTimer::singleShot(static_cast<int>(wait), [this] {
      scheduled = false;
      Grab();
    });
  }

  void Grab() {
    if (!dirty || waiting) return;
    dirty = false;
    grabbing = true;
    QImage image = window->grabWindow().convertToFormat(QImage::Format_RGBA8888_Premultiplied);
    grabbing = false;
    if (image.isNull()) return;
    const int w = image.width();
    const int h = image.height();
    const size_t need = static_cast<size_t>(w) * h * 4;
    int fresh = -1;
    if (need != size) {
      if (pixels != nullptr) munmap(pixels, size);
      if (memfd >= 0) close(memfd);
      memfd = memfd_create("miscord-web-frame", MFD_CLOEXEC);
      if (memfd < 0 || ftruncate(memfd, static_cast<off_t>(need)) != 0) QCoreApplication::exit(1);
      pixels = static_cast<uint8_t*>(mmap(nullptr, need, PROT_READ | PROT_WRITE, MAP_SHARED, memfd, 0));
      if (pixels == MAP_FAILED) QCoreApplication::exit(1);
      size = need;
      fresh = memfd;
    }
    for (int row = 0; row < h; row++) memcpy(pixels + static_cast<size_t>(row) * w * 4, image.constScanLine(row), w * 4);
    waiting = true;
    last = clock.elapsed();
    Send(QByteArray("frame ") + QByteArray::number(w) + ' ' + QByteArray::number(h), fresh);
  }

  void CheckCursor() {
    const QString name = CssName(window->cursor().shape());
    if (name == cursor) return;
    cursor = name;
    Send("cursor " + name.toUtf8());
  }

  static QString CssName(Qt::CursorShape shape) {
    switch (shape) {
      case Qt::PointingHandCursor:
        return "pointer";
      case Qt::IBeamCursor:
        return "text";
      case Qt::SizeAllCursor:
        return "move";
      case Qt::OpenHandCursor:
        return "grab";
      case Qt::ClosedHandCursor:
        return "grabbing";
      case Qt::ForbiddenCursor:
        return "not-allowed";
      case Qt::WaitCursor:
      case Qt::BusyCursor:
        return "wait";
      case Qt::SizeHorCursor:
        return "ew-resize";
      case Qt::SizeVerCursor:
        return "ns-resize";
      case Qt::BlankCursor:
        return "none";
      default:
        return "default";
    }
  }
};

Qt::KeyboardModifiers Modifiers(unsigned m) {
  Qt::KeyboardModifiers out;
  if (m & 1) out |= Qt::ControlModifier;
  if (m & 2) out |= Qt::ShiftModifier;
  if (m & 4) out |= Qt::AltModifier;
  if (m & 8) out |= Qt::MetaModifier;
  return out;
}

Qt::MouseButton Button(int b) {
  switch (b) {
    case 1:
      return Qt::LeftButton;
    case 2:
      return Qt::MiddleButton;
    case 3:
      return Qt::RightButton;
    default:
      return Qt::NoButton;
  }
}

Qt::MouseButtons Buttons(unsigned held) {
  Qt::MouseButtons out;
  if (held & 1) out |= Qt::LeftButton;
  if (held & 2) out |= Qt::MiddleButton;
  if (held & 4) out |= Qt::RightButton;
  return out;
}

// An X keysym as Qt's key and the text it types.
std::pair<int, QString> QtKey(unsigned keyval) {
  switch (keyval) {
    case 0xff0d:
    case 0xff8d:
      return {Qt::Key_Return, "\r"};
    case 0xff1b:
      return {Qt::Key_Escape, {}};
    case 0xff08:
      return {Qt::Key_Backspace, {}};
    case 0xff09:
      return {Qt::Key_Tab, "\t"};
    case 0xffff:
      return {Qt::Key_Delete, {}};
    case 0xff50:
      return {Qt::Key_Home, {}};
    case 0xff51:
      return {Qt::Key_Left, {}};
    case 0xff52:
      return {Qt::Key_Up, {}};
    case 0xff53:
      return {Qt::Key_Right, {}};
    case 0xff54:
      return {Qt::Key_Down, {}};
    case 0xff55:
      return {Qt::Key_PageUp, {}};
    case 0xff56:
      return {Qt::Key_PageDown, {}};
    case 0xff57:
      return {Qt::Key_End, {}};
    case 0xffe1:
    case 0xffe2:
      return {Qt::Key_Shift, {}};
    case 0xffe3:
    case 0xffe4:
      return {Qt::Key_Control, {}};
    case 0xffe9:
    case 0xffea:
      return {Qt::Key_Alt, {}};
    case 0xffeb:
    case 0xffec:
      return {Qt::Key_Meta, {}};
    default:
      break;
  }
  if (keyval >= 0xffbe && keyval <= 0xffc9) return {Qt::Key_F1 + static_cast<int>(keyval - 0xffbe), {}};
  const char32_t code = keyval >= 0x01000000 ? keyval - 0x01000000 : keyval;
  if (code < 0x20) return {0, {}};
  const QString text = QString::fromUcs4(&code, 1);
  // Qt's keys for letters are the capitals.
  return {static_cast<int>(text.toUpper().at(0).unicode()), text};
}

}  // namespace

int main(int argc, char** argv) {
  int width = 640, height = 360;
  bool check = false;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "--check")) check = true;
    if (!strcmp(argv[i], "--fd") && i + 1 < argc) sock = atoi(argv[++i]);
    if (!strcmp(argv[i], "--width") && i + 1 < argc) width = atoi(argv[++i]);
    if (!strcmp(argv[i], "--height") && i + 1 < argc) height = atoi(argv[++i]);
  }
  // Drawn by the CPU into a window nobody sees; Chromium with no GPU, as
  // the offscreen platform has none to give it.
  qputenv("QT_QPA_PLATFORM", "offscreen");
  qputenv("QT_QUICK_BACKEND", "software");
  // The pages' console messages are theirs, not ours to print.
  if (qgetenv("MISCORD_WEB_DEBUG").isEmpty()) qputenv("QT_LOGGING_RULES", "js=false;qt.webenginecontext=false");
  QByteArray flags = qgetenv("QTWEBENGINE_CHROMIUM_FLAGS");
  if (qgetenv("MISCORD_WEB_DEBUG").isEmpty()) flags += " --log-level=3";
  qputenv("QTWEBENGINE_CHROMIUM_FLAGS", flags + " --disable-gpu --autoplay-policy=no-user-gesture-required");
  if (sock < 0 && !check) {
    fprintf(stderr, "miscord-web-qt: --fd wanted\n");
    return 2;
  }
  QtWebEngineQuick::initialize();
  QGuiApplication app(argc, argv);
  app.setApplicationName("Miscord");

  if (check) {
    // Linked, started, and its QML module there: pages can be had.
    QQmlEngine engine;
    QQmlComponent probe(&engine);
    probe.setData("import QtQuick\nimport QtWebEngine\nItem {}", QUrl());
    std::unique_ptr<QObject> made(probe.create());
    if (made == nullptr) fprintf(stderr, "miscord-web-qt: %s\n", qPrintable(probe.errorString()));
    return made != nullptr ? 0 : 1;
  }

  Bridge bridge;
  QQmlEngine engine;
  engine.rootContext()->setContextProperty("bridge", &bridge);
  QQmlComponent component(&engine);
  component.setData(kPage, QUrl());
  std::unique_ptr<QQuickItem> item(qobject_cast<QQuickItem*>(component.create()));
  if (item == nullptr) {
    fprintf(stderr, "miscord-web-qt: %s\n", qPrintable(component.errorString()));
    return 1;
  }
  QQuickWindow window;
  window.resize(width, height);
  item->setParentItem(window.contentItem());
  item->setSize(QSizeF(width, height));
  window.show();
  item->forceActiveFocus();

  Host host;
  host.window = &window;
  host.page = item.get();
  host.clock.start();
  QObject::connect(&window, &QQuickWindow::frameSwapped, [&] {
    if (!host.grabbing) host.Schedule();
  });

  QPointF at;
  QSocketNotifier notifier(sock, QSocketNotifier::Read);
  QObject::connect(&notifier, &QSocketNotifier::activated, [&] {
    QByteArray buffer(1 << 20, Qt::Uninitialized);
    const ssize_t got = recv(sock, buffer.data(), buffer.size(), 0);
    if (got <= 0) {
      app.exit(0);
      return;
    }
    buffer.truncate(got);
    if (buffer.startsWith("load ")) {
      const int newline = buffer.indexOf('\n');
      if (newline < 0) return;
      const QString base = QString::fromUtf8(buffer.mid(5, newline - 5));
      const QString html = QString::fromUtf8(buffer.mid(newline + 1));
      QMetaObject::invokeMethod(item.get(), "show", Q_ARG(QVariant, html), Q_ARG(QVariant, QUrl(base)));
      return;
    }
    const QList<QByteArray> w = buffer.split(' ');
    const QByteArray& what = w[0];
    auto num = [&](int i) { return i < w.size() ? w[i].toDouble() : 0.0; };
    if (what == "ack") {
      host.waiting = false;
      if (host.dirty) host.Schedule();
    } else if (what == "resize" && w.size() >= 3) {
      const int nw = std::max(1, static_cast<int>(num(1)));
      const int nh = std::max(1, static_cast<int>(num(2)));
      window.resize(nw, nh);
      item->setSize(QSizeF(nw, nh));
    } else if (what == "pointer" && w.size() >= 7) {
      const int kind = static_cast<int>(num(1));
      at = QPointF(num(2), num(3));
      const Qt::MouseButton button = Button(static_cast<int>(num(4)));
      const Qt::MouseButtons held = Buttons(static_cast<unsigned>(num(5)));
      const Qt::KeyboardModifiers mods = Modifiers(static_cast<unsigned>(num(6)));
      const QPointF global = window.mapToGlobal(at);
      switch (kind) {
        case 0: {
          QMouseEvent e(QEvent::MouseMove, at, at, global, Qt::NoButton, held, mods);
          QCoreApplication::sendEvent(&window, &e);
          break;
        }
        case 1:
        case 2: {
          QMouseEvent e(kind == 1 ? QEvent::MouseButtonPress : QEvent::MouseButtonRelease, at, at, global, button,
                        held, mods);
          QCoreApplication::sendEvent(&window, &e);
          break;
        }
        case 3: {
          QEnterEvent e(at, at, global);
          QCoreApplication::sendEvent(&window, &e);
          break;
        }
        case 4: {
          QEvent e(QEvent::Leave);
          QCoreApplication::sendEvent(&window, &e);
          break;
        }
        default:
          break;
      }
      host.CheckCursor();
    } else if (what == "scroll" && w.size() >= 7) {
      const QPointF pos(num(1), num(2));
      // Qt's deltas run up and left, Flutter's down and right; a wheel's
      // notch is 120 eighths of a degree, about 50 pixels.
      const QPoint pixels(static_cast<int>(-num(3)), static_cast<int>(-num(4)));
      const QPoint angle(pixels.x() * 120 / 50, pixels.y() * 120 / 50);
      QWheelEvent e(pos, window.mapToGlobal(pos), pixels, angle, Qt::NoButton,
                    Modifiers(static_cast<unsigned>(num(6))), Qt::NoScrollPhase, false);
      QCoreApplication::sendEvent(&window, &e);
    } else if (what == "key" && w.size() >= 4) {
      const auto [key, text] = QtKey(static_cast<unsigned>(num(2)));
      if (key != 0) {
        QKeyEvent e(num(1) != 0 ? QEvent::KeyPress : QEvent::KeyRelease, key,
                    Modifiers(static_cast<unsigned>(num(3))), text);
        QCoreApplication::sendEvent(&window, &e);
      }
    } else if (what == "focus" && w.size() >= 2) {
      if (num(1) != 0) {
        window.requestActivate();
        item->forceActiveFocus();
      } else {
        item->setFocus(false);
      }
    } else if (what == "leave") {
      QMetaObject::invokeMethod(item.get(), "leave");
    }
  });

  return app.exec();
}

#include "miscord_web_qt.moc"
