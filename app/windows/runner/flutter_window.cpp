#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <dwmapi.h>
#include <shobjidl.h>

#include <optional>
#include <string>
#include <utility>

#include "app_icon.h"
#include "utils.h"

#include "flutter/generated_plugin_registrant.h"
#include "video_texture.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  VideoTexturesRegister(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  incoming_ = std::make_unique<Incoming>(flutter_controller_->engine());
  for (const std::string& arg : GetCommandLineArguments()) {
    if (arg == "--hidden") start_hidden_ = true;
    incoming_->Link(arg);
  }
  HWND window = GetHandle();
  tray_ = std::make_unique<TrayIcon>(
      flutter_controller_->engine(), window, [this]() { ShowWindowRaised(); },
      [window]() { DestroyWindow(window); });
  push_to_talk_ = std::make_unique<PushToTalk>(flutter_controller_->engine());
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "miscord/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this, window](
          const flutter::MethodCall<flutter::EncodableValue>& call,
          std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
              result) {
        const std::string& name = call.method_name();
        const flutter::EncodableValue* args = call.arguments();
        if (name == "show") {
          ShowWindowRaised();
          result->Success();
        } else if (name == "hide") {
          ::ShowWindow(window, SW_HIDE);
          result->Success();
        } else if (name == "visible") {
          result->Success(flutter::EncodableValue(IsWindowVisible(window) != FALSE));
        } else if (name == "quit") {
          result->Success();
          DestroyWindow(window);
        } else if (name == "setCloseToTray" && args != nullptr &&
                   std::holds_alternative<bool>(*args)) {
          close_to_tray_ = std::get<bool>(*args);
          result->Success();
        } else if (name == "startedHidden") {
          result->Success(flutter::EncodableValue(start_hidden_));
        } else if (name == "setTitle" && args != nullptr &&
                   std::holds_alternative<std::string>(*args)) {
          const std::string& title = std::get<std::string>(*args);
          int length = MultiByteToWideChar(CP_UTF8, 0, title.data(),
                                           static_cast<int>(title.size()),
                                           nullptr, 0);
          std::wstring wide(length, L'\0');
          MultiByteToWideChar(CP_UTF8, 0, title.data(),
                              static_cast<int>(title.size()), wide.data(),
                              length);
          SetWindowTextW(window, wide.c_str());
          result->Success();
        } else if (name == "setThumbButtons") {
          SetThumbButtons(args == nullptr
                              ? nullptr
                              : std::get_if<flutter::EncodableList>(args));
          result->Success();
        } else if (name == "setTitleBar") {
          SetTitleBar(args == nullptr
                          ? nullptr
                          : std::get_if<flutter::EncodableMap>(args));
          result->Success();
        } else if (name == "setAppIcon" && args != nullptr &&
                   std::holds_alternative<flutter::EncodableMap>(*args)) {
          const auto& map = std::get<flutter::EncodableMap>(*args);
          auto png = map.find(flutter::EncodableValue("png"));
          auto id = map.find(flutter::EncodableValue("id"));
          const std::vector<uint8_t>* bytes =
              png == map.end() ? nullptr
                               : std::get_if<std::vector<uint8_t>>(&png->second);
          const std::string* name_of =
              id == map.end() ? nullptr : std::get_if<std::string>(&id->second);
          std::string error = SetAppIcon(window, bytes,
                                         name_of ? *name_of : std::string("icon"),
                                         &app_icon_big_, &app_icon_small_);
          if (error.empty()) {
            result->Success();
          } else {
            result->Error("app_icon", error);
          }
        } else if (name == "setBadge") {
          SetBadge(args == nullptr
                       ? nullptr
                       : std::get_if<flutter::EncodableMap>(args));
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  taskbar_created_ = RegisterWindowMessageW(L"TaskbarButtonCreated");

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::ShowWindowRaised() {
  start_hidden_ = false;
  HWND window = GetHandle();
  ::ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window);
}

void FlutterWindow::SetTitleBar(const flutter::EncodableMap* paint) {
  if (paint == nullptr) return;
  // Redefined for Windows SDKs older than Windows 11's.
  constexpr DWORD kDarkMode = 20;     // DWMWA_USE_IMMERSIVE_DARK_MODE
  constexpr DWORD kBorderColor = 34;  // DWMWA_BORDER_COLOR
  constexpr DWORD kCaptionColor = 35; // DWMWA_CAPTION_COLOR
  constexpr DWORD kTextColor = 36;    // DWMWA_TEXT_COLOR
  HWND window = GetHandle();
  auto find = [paint](const char* key) -> const flutter::EncodableValue* {
    auto at = paint->find(flutter::EncodableValue(key));
    return at == paint->end() ? nullptr : &at->second;
  };
  if (const auto* dark = find("dark")) {
    if (const auto* is = std::get_if<bool>(dark)) {
      BOOL value = *is ? TRUE : FALSE;
      DwmSetWindowAttribute(window, kDarkMode, &value, sizeof(value));
      theme_from_app_ = true;
    }
  }
  // Windows 10 has none of these and says so; its caption stays dark or
  // light as above.
  const std::pair<const char*, DWORD> colours[] = {
      {"caption", kCaptionColor}, {"text", kTextColor}, {"border", kBorderColor}};
  for (const auto& [key, attribute] : colours) {
    const auto* value = find(key);
    if (value == nullptr) continue;
    std::optional<int64_t> colour;
    if (const auto* narrow = std::get_if<int32_t>(value)) colour = *narrow;
    if (const auto* wide = std::get_if<int64_t>(value)) colour = *wide;
    if (!colour) continue;
    COLORREF ref = static_cast<COLORREF>(*colour & 0xffffff);
    DwmSetWindowAttribute(window, attribute, &ref, sizeof(ref));
  }
  // Windows 10 repaints the caption only when asked.
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                   SWP_FRAMECHANGED);
}

void FlutterWindow::SetBadge(const flutter::EncodableMap* badge) {
  HICON made = nullptr;
  std::wstring label;
  if (badge != nullptr) {
    auto pixels = badge->find(flutter::EncodableValue("rgba"));
    auto size = badge->find(flutter::EncodableValue("size"));
    auto text = badge->find(flutter::EncodableValue("label"));
    if (pixels != badge->end() && size != badge->end()) {
      const auto* rgba = std::get_if<std::vector<uint8_t>>(&pixels->second);
      const auto* side = std::get_if<int32_t>(&size->second);
      if (rgba != nullptr && side != nullptr) made = IconFrom(*rgba, *side);
    }
    if (text != badge->end()) {
      if (const auto* s = std::get_if<std::string>(&text->second)) {
        int length = MultiByteToWideChar(CP_UTF8, 0, s->data(),
                                         static_cast<int>(s->size()), nullptr,
                                         0);
        label.assign(length, L'\0');
        MultiByteToWideChar(CP_UTF8, 0, s->data(), static_cast<int>(s->size()),
                            label.data(), length);
      }
    }
  }
  ITaskbarList3* taskbar = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr,
                                 CLSCTX_INPROC_SERVER,
                                 IID_PPV_ARGS(&taskbar)))) {
    if (SUCCEEDED(taskbar->HrInit())) {
      taskbar->SetOverlayIcon(GetHandle(), made,
                              label.empty() ? nullptr : label.c_str());
    }
    taskbar->Release();
  }
  // Windows keeps its own copy.
  if (badge_ != nullptr) DestroyIcon(badge_);
  badge_ = made;
}

namespace {

// The thumbnail buttons there are room for: mute, deafen, leave.
constexpr UINT kThumbButtons = 3;

std::wstring Wide(const std::string& s) {
  int length = MultiByteToWideChar(CP_UTF8, 0, s.data(),
                                   static_cast<int>(s.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                      wide.data(), length);
  return wide;
}

}  // namespace

void FlutterWindow::SetThumbButtons(const flutter::EncodableList* buttons) {
  std::vector<ThumbButton> made;
  if (buttons != nullptr) {
    for (const auto& value : *buttons) {
      const auto* button = std::get_if<flutter::EncodableMap>(&value);
      if (button == nullptr || made.size() == kThumbButtons) continue;
      ThumbButton out;
      auto pixels = button->find(flutter::EncodableValue("rgba"));
      auto size = button->find(flutter::EncodableValue("size"));
      auto tip = button->find(flutter::EncodableValue("tooltip"));
      if (pixels != button->end() && size != button->end()) {
        const auto* rgba = std::get_if<std::vector<uint8_t>>(&pixels->second);
        const auto* side = std::get_if<int32_t>(&size->second);
        if (rgba != nullptr && side != nullptr) out.icon = IconFrom(*rgba, *side);
      }
      if (tip != button->end()) {
        if (const auto* text = std::get_if<std::string>(&tip->second)) {
          out.tooltip = Wide(*text);
        }
      }
      made.push_back(std::move(out));
    }
  }
  for (ThumbButton& old : thumb_buttons_) {
    if (old.icon != nullptr) DestroyIcon(old.icon);
  }
  thumb_buttons_ = std::move(made);
  ApplyThumbButtons();
}

void FlutterWindow::ApplyThumbButtons() {
  if (!thumb_added_ && thumb_buttons_.empty()) return;
  THUMBBUTTON buttons[kThumbButtons] = {};
  for (UINT i = 0; i < kThumbButtons; i++) {
    buttons[i].iId = i;
    buttons[i].dwMask = THB_FLAGS;
    if (i < thumb_buttons_.size()) {
      buttons[i].dwMask = static_cast<THUMBBUTTONMASK>(THB_ICON | THB_TOOLTIP | THB_FLAGS);
      buttons[i].hIcon = thumb_buttons_[i].icon;
      wcsncpy_s(buttons[i].szTip, thumb_buttons_[i].tooltip.c_str(), _TRUNCATE);
      buttons[i].dwFlags = THBF_ENABLED;
    } else {
      buttons[i].dwFlags = THBF_HIDDEN;
    }
  }
  ITaskbarList3* taskbar = nullptr;
  if (FAILED(CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&taskbar)))) {
    return;
  }
  if (SUCCEEDED(taskbar->HrInit())) {
    // Added once; changed after. Before the taskbar button's there, this
    // fails, and TaskbarButtonCreated tries again.
    if (thumb_added_) {
      taskbar->ThumbBarUpdateButtons(GetHandle(), kThumbButtons, buttons);
    } else if (SUCCEEDED(taskbar->ThumbBarAddButtons(GetHandle(), kThumbButtons,
                                                      buttons))) {
      thumb_added_ = true;
    }
  }
  taskbar->Release();
}

void FlutterWindow::OnDestroy() {
  // Before the engine: the tray's channel goes with it.
  tray_ = nullptr;
  incoming_ = nullptr;
  push_to_talk_ = nullptr;
  if (badge_ != nullptr) {
    DestroyIcon(badge_);
    badge_ = nullptr;
  }
  for (ThumbButton& button : thumb_buttons_) {
    if (button.icon != nullptr) DestroyIcon(button.icon);
  }
  thumb_buttons_.clear();
  window_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  if (tray_) {
    if (std::optional<LRESULT> handled =
            tray_->HandleMessage(message, wparam, lparam)) {
      return *handled;
    }
  }
  // Another launch: show the window, and open its link if it had one.
  if (message == WM_COPYDATA) {
    const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (data != nullptr && data->dwData == kLinkData) {
      ShowWindowRaised();
      if (incoming_ && data->cbData > 0 && data->lpData != nullptr) {
        incoming_->Link(std::string(static_cast<const char*>(data->lpData),
                                    data->cbData));
      }
      return TRUE;
    }
  }
  // The taskbar button was made, or made again: its buttons with it.
  if (taskbar_created_ != 0 && message == taskbar_created_) {
    thumb_added_ = false;
    ApplyThumbButtons();
  }
  // A taskbar preview button was pressed.
  if (message == WM_COMMAND && HIWORD(wparam) == THBN_CLICKED &&
      window_channel_) {
    window_channel_->InvokeMethod(
        "thumbButton", std::make_unique<flutter::EncodableValue>(
                           static_cast<int32_t>(LOWORD(wparam))));
    return 0;
  }
  // Closing the window while the tray has Miscord only hides it.
  if (message == WM_CLOSE && close_to_tray_) {
    ::ShowWindow(hwnd, SW_HIDE);
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
