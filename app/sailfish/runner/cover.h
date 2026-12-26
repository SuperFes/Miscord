// The app's tile in Sailfish's home screen (its "cover").
//
// Sailfish shows a minimised app as a tile, which can be a second, small
// window the home screen never shows by itself. It's marked CATEGORY=cover
// and given an id of the app's choosing in WINID, which the main window's
// SAILFISH_COVER_WINDOW names as "__winref:<id>" (lipstick's
// compositor/windowproperty.cpp). Not "silica-cover": the switcher lists
// those as tiles of their own, for Silica apps whose main window it leaves
// out (marked CATEGORY=silica); ours has no category, so it's the tile and
// the cover is drawn in it. TRANSPARENT asks for the home screen's own
// backdrop behind the cover.
//
// What it shows comes from Dart over the miscord/cover channel, as a title,
// up to a few lines and a count, drawn here with QPainter.
#pragma once

#include <QFont>
#include <QGuiApplication>
#include <QPainter>
#include <QRasterWindow>
#include <QScreen>
#include <QStringList>
#include <QTimer>
#include <QVariant>
#include <QWindow>
#include <qpa/qplatformnativeinterface.h>
#include <qpa/qplatformwindow.h>

#include <functional>

class CoverWindow : public QRasterWindow {
 public:
  // log: where the cover says what the compositor told it.
  CoverWindow(QWindow* app, std::function<void(const QString&)> log) : app_(app), log_(std::move(log)) {
    QSurfaceFormat fmt = format();
    fmt.setAlphaBufferSize(8);
    setFormat(fmt);
    const QSize screen = QGuiApplication::primaryScreen()->size();
    const int w = static_cast<int>(qMin(screen.width(), screen.height()) * 0.45);
    resize(w, static_cast<int>(w * 1.6));
    setTitle(app->title() + " cover");

    QPlatformNativeInterface* native = QGuiApplication::platformNativeInterface();
    QObject::connect(native, &QPlatformNativeInterface::windowPropertyChanged, this,
                     [this, native](QPlatformWindow* w, const QString& name) {
                       const QVariant value = native->windowProperty(w, name);
                       const bool mine = handle() && w == handle();
                       log_(QStringLiteral("window property %1 = %2 on %3")
                                .arg(name, value.toString(), mine ? QStringLiteral("cover") : QStringLiteral("app")));
                     });
  }

  void start() {
    // Qt 5.6's Wayland windows pass properties to the compositor from
    // create() on, and the home screen sorts a window by them when its first
    // frame arrives. The app names its own cover: the cover's WINID is a
    // number we pick, and the main window's SAILFISH_COVER_WINDOW points at
    // it as "__winref:<number>", resolved among the same process's windows.
    // The main window says so before the cover appears, or the switcher
    // lists the cover as an app of its own for a while.
    create();
    QPlatformNativeInterface* native = QGuiApplication::platformNativeInterface();
    const uint id = static_cast<uint>(winId());
    if (app_->handle()) {
      native->setWindowProperty(app_->handle(), QStringLiteral("SAILFISH_HAVE_COVER"), true);
      native->setWindowProperty(app_->handle(), QStringLiteral("SAILFISH_COVER_WINDOW"), QStringLiteral("__winref:%1").arg(id));
    }
    native->setWindowProperty(handle(), QStringLiteral("CATEGORY"), QStringLiteral("cover"));
    native->setWindowProperty(handle(), QStringLiteral("TRANSPARENT"), true);
    native->setWindowProperty(handle(), QStringLiteral("WINID"), id);
    show();
    log_(QStringLiteral("cover is window %1").arg(id));
  }

  void setOnClose(std::function<void()> onClose) { onClose_ = std::move(onClose); }

  // Gone with the app's window, while it's out of sight; start() again
  // brings it back.
  void stop() { destroy(); }

  void setContent(const QString& title, const QStringList& lines, int count) {
    title_ = title;
    lines_ = lines;
    count_ = count;
    update();
  }

 protected:
  // Should the home screen close the cover, the app's told (it quits, or
  // carries on out of sight); quits if no one's listening.
  bool event(QEvent* e) override {
    if (e->type() == QEvent::Close) {
      log_(QStringLiteral("cover closed by the home screen"));
      if (onClose_) {
        onClose_();
        return true;
      }
      QTimer::singleShot(0, qApp, &QCoreApplication::quit);
    }
    return QRasterWindow::event(e);
  }

  void paintEvent(QPaintEvent*) override {
    QPainter p(this);
    p.setCompositionMode(QPainter::CompositionMode_Source);
    p.fillRect(QRect(QPoint(0, 0), size()), Qt::transparent);
    p.setCompositionMode(QPainter::CompositionMode_SourceOver);
    p.setRenderHint(QPainter::Antialiasing);
    p.setRenderHint(QPainter::TextAntialiasing);

    const int pad = width() / 12;
    QFont f = p.font();

    int y = pad;
    if (count_ > 0) {
      f.setPixelSize(height() / 5);
      f.setWeight(QFont::Light);
      p.setFont(f);
      p.setPen(QColor(255, 255, 255));
      const QRect r(pad, y, width() - 2 * pad, height() / 4);
      p.drawText(r, Qt::AlignLeft | Qt::AlignTop, QString::number(count_));
      y += r.height();
    }

    f.setPixelSize(height() / 14);
    f.setWeight(QFont::Normal);
    p.setFont(f);
    p.setPen(QColor(255, 255, 255));
    const QRect title(pad, y, width() - 2 * pad, height() / 9);
    p.drawText(title, Qt::AlignLeft | Qt::AlignVCenter, p.fontMetrics().elidedText(title_, Qt::ElideRight, title.width()));
    y += title.height() + pad / 3;

    f.setPixelSize(height() / 18);
    p.setFont(f);
    p.setPen(QColor(255, 255, 255, 170));
    for (const QString& line : lines_) {
      if (y + height() / 14 > height() - pad) break;
      const QRect r(pad, y, width() - 2 * pad, height() / 14);
      p.drawText(r, Qt::AlignLeft | Qt::AlignVCenter, p.fontMetrics().elidedText(line, Qt::ElideRight, r.width()));
      y += r.height();
    }
  }

 private:
  QWindow* app_;
  std::function<void(const QString&)> log_;
  std::function<void()> onClose_;
  QString title_ = QStringLiteral("Miscord");
  QStringList lines_;
  int count_ = 0;
};
