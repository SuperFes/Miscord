#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shobjidl.h>

#include <optional>
#include <string>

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
        } else if (name == "setBadge") {
          SetBadge(args == nullptr
                       ? nullptr
                       : std::get_if<flutter::EncodableMap>(args));
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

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

void FlutterWindow::OnDestroy() {
  // Before the engine: the tray's channel goes with it.
  tray_ = nullptr;
  incoming_ = nullptr;
  if (badge_ != nullptr) {
    DestroyIcon(badge_);
    badge_ = nullptr;
  }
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
