#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "incoming.h"
#include "tray_icon.h"

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // "miscord/window", as on Linux: show, hide, visible, quit,
  // setCloseToTray, startedHidden and setTitle; and setBadge, the count
  // on the taskbar button.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;
  std::unique_ptr<TrayIcon> tray_;
  std::unique_ptr<Incoming> incoming_;

  // Closing the window hides it, while the tray has Miscord.
  bool close_to_tray_ = false;

  // Launched with --hidden (at login): the window stays hidden until Dart
  // shows it, which it does when there's no tray to bring it back from.
  bool start_hidden_ = false;

  // Shows the window, raised.
  void ShowWindowRaised();

  // The count on the taskbar button, from Dart's pixels; none when empty.
  void SetBadge(const flutter::EncodableMap* badge);
  HICON badge_ = nullptr;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
