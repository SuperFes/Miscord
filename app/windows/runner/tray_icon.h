#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <vector>

// An icon from square RGBA pixels, with their transparency; null when they
// don't make one. The caller destroys it.
HICON IconFrom(const std::vector<uint8_t>& rgba, int size);

// "miscord/tray": Miscord in the notification area, as Linux's
// StatusNotifierItem (lib/src/tray.dart). Dart sends what to show: the
// icon's pixels (RGBA, square), the tooltip, and Do Not Disturb, mute and
// deafen (each null when not offered). Clicking it opens Miscord; its
// menu opens, sets Do Not Disturb, mutes and deafens in a call, or quits,
// telling Dart through "menu" for what Dart keeps.
class TrayIcon {
 public:
  TrayIcon(flutter::FlutterEngine* engine, HWND window,
           std::function<void()> on_open, std::function<void()> on_quit);
  ~TrayIcon();

  // The window's messages the icon sends, and Explorer coming back.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void Show(const flutter::EncodableMap& state);
  void Add();
  void ShowMenu();
  void Tell(const char* item, bool on);

  HWND window_;
  std::function<void()> on_open_;
  std::function<void()> on_quit_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HICON icon_ = nullptr;
  std::wstring tooltip_ = L"Miscord";
  std::optional<bool> busy_;
  std::optional<bool> muted_;
  std::optional<bool> deafened_;
  bool added_ = false;
  UINT taskbar_created_ = 0;
};

#endif  // RUNNER_TRAY_ICON_H_
