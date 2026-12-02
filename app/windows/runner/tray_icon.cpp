#include "tray_icon.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <cstdint>
#include <string>
#include <vector>

namespace {

// The icon's messages to the window.
constexpr UINT kTrayMessage = WM_APP + 41;
constexpr UINT kIconId = 1;

enum MenuItem : UINT {
  kOpen = 1,
  kBusy = 2,
  kMute = 3,
  kDeafen = 4,
  kQuit = 5,
};

std::wstring Wide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int length = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                   static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      wide.data(), length);
  return wide;
}

}  // namespace

// An icon from square RGBA pixels, with their transparency.
HICON IconFrom(const std::vector<uint8_t>& rgba, int size) {
  if (size <= 0 || rgba.size() < static_cast<size_t>(size * size * 4)) {
    return nullptr;
  }
  BITMAPV5HEADER header{};
  header.bV5Size = sizeof(header);
  header.bV5Width = size;
  header.bV5Height = -size;  // Top-down, as the pixels come.
  header.bV5Planes = 1;
  header.bV5BitCount = 32;
  header.bV5Compression = BI_BITFIELDS;
  header.bV5RedMask = 0x00FF0000;
  header.bV5GreenMask = 0x0000FF00;
  header.bV5BlueMask = 0x000000FF;
  header.bV5AlphaMask = 0xFF000000;
  HDC screen = GetDC(nullptr);
  void* bits = nullptr;
  HBITMAP colour = CreateDIBSection(
      screen, reinterpret_cast<BITMAPINFO*>(&header), DIB_RGB_COLORS, &bits,
      nullptr, 0);
  ReleaseDC(nullptr, screen);
  if (colour == nullptr || bits == nullptr) return nullptr;
  // BGRA, premultiplied as Windows draws icons with an alpha channel.
  auto* out = static_cast<uint8_t*>(bits);
  for (int i = 0; i < size * size; i++) {
    uint8_t a = rgba[i * 4 + 3];
    out[i * 4 + 0] = static_cast<uint8_t>(rgba[i * 4 + 2] * a / 255);
    out[i * 4 + 1] = static_cast<uint8_t>(rgba[i * 4 + 1] * a / 255);
    out[i * 4 + 2] = static_cast<uint8_t>(rgba[i * 4 + 0] * a / 255);
    out[i * 4 + 3] = a;
  }
  HBITMAP mask = CreateBitmap(size, size, 1, 1, nullptr);
  ICONINFO info{};
  info.fIcon = TRUE;
  info.hbmColor = colour;
  info.hbmMask = mask;
  HICON icon = CreateIconIndirect(&info);
  DeleteObject(colour);
  DeleteObject(mask);
  return icon;
}

namespace {

std::optional<bool> OptionalBool(const flutter::EncodableMap& map,
                                 const char* key) {
  auto found = map.find(flutter::EncodableValue(key));
  if (found == map.end()) return std::nullopt;
  if (const auto* value = std::get_if<bool>(&found->second)) return *value;
  return std::nullopt;
}

}  // namespace

TrayIcon::TrayIcon(flutter::FlutterEngine* engine, HWND window,
                   std::function<void()> on_open,
                   std::function<void()> on_quit)
    : window_(window),
      on_open_(std::move(on_open)),
      on_quit_(std::move(on_quit)) {
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "miscord/tray",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "show") {
          const auto* state =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (state == nullptr) {
            result->Error("bad", "show takes a map");
            return;
          }
          Show(*state);
          result->Success(flutter::EncodableValue(added_));
        } else {
          result->NotImplemented();
        }
      });
}

TrayIcon::~TrayIcon() {
  if (added_) {
    NOTIFYICONDATAW data{};
    data.cbSize = sizeof(data);
    data.hWnd = window_;
    data.uID = kIconId;
    Shell_NotifyIconW(NIM_DELETE, &data);
  }
  if (icon_ != nullptr) DestroyIcon(icon_);
}

void TrayIcon::Show(const flutter::EncodableMap& state) {
  auto pixels = state.find(flutter::EncodableValue("rgba"));
  auto size = state.find(flutter::EncodableValue("size"));
  if (pixels != state.end() && size != state.end()) {
    const auto* rgba = std::get_if<std::vector<uint8_t>>(&pixels->second);
    const auto* side = std::get_if<int32_t>(&size->second);
    if (rgba != nullptr && side != nullptr) {
      HICON made = IconFrom(*rgba, *side);
      if (made != nullptr) {
        if (icon_ != nullptr) DestroyIcon(icon_);
        icon_ = made;
      }
    }
  }
  auto tip = state.find(flutter::EncodableValue("tooltip"));
  if (tip != state.end()) {
    if (const auto* text = std::get_if<std::string>(&tip->second)) {
      tooltip_ = Wide(*text);
    }
  }
  busy_ = OptionalBool(state, "busy");
  muted_ = OptionalBool(state, "muted");
  deafened_ = OptionalBool(state, "deafened");
  Add();
}

// Puts the icon in the notification area, or updates it there.
void TrayIcon::Add() {
  if (icon_ == nullptr) return;
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kIconId;
  data.uFlags = NIF_ICON | NIF_TIP | NIF_MESSAGE | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = icon_;
  wcsncpy_s(data.szTip, tooltip_.c_str(), _TRUNCATE);
  if (added_ && Shell_NotifyIconW(NIM_MODIFY, &data)) return;
  added_ = Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
  if (added_) {
    // The newer messages: a click's position in wparam, the event in lparam.
    data.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &data);
  }
}

void TrayIcon::ShowMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kOpen, L"Open Miscord");
  if (busy_.has_value()) {
    AppendMenuW(menu, MF_STRING | (*busy_ ? MF_CHECKED : MF_UNCHECKED), kBusy,
                L"Do Not Disturb");
  }
  if (muted_.has_value() && deafened_.has_value()) {
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING | (*muted_ ? MF_CHECKED : MF_UNCHECKED), kMute,
                L"Mute");
    AppendMenuW(menu,
                MF_STRING | (*deafened_ ? MF_CHECKED : MF_UNCHECKED), kDeafen,
                L"Deafen");
  }
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, L"Quit Miscord");
  SetMenuDefaultItem(menu, kOpen, FALSE);
  POINT at;
  GetCursorPos(&at);
  // Without this the menu doesn't go when clicked away from.
  SetForegroundWindow(window_);
  UINT chosen = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON |
                                         TPM_BOTTOMALIGN | TPM_RIGHTALIGN,
                               at.x, at.y, 0, window_, nullptr);
  DestroyMenu(menu);
  switch (chosen) {
    case kOpen:
      on_open_();
      break;
    case kBusy:
      Tell("busy", !busy_.value_or(false));
      break;
    case kMute:
      Tell("mute", !muted_.value_or(false));
      break;
    case kDeafen:
      Tell("deafen", !deafened_.value_or(false));
      break;
    case kQuit:
      on_quit_();
      break;
    default:
      break;
  }
}

void TrayIcon::Tell(const char* item, bool on) {
  flutter::EncodableMap args{
      {flutter::EncodableValue("item"), flutter::EncodableValue(item)},
      {flutter::EncodableValue("on"), flutter::EncodableValue(on)},
  };
  channel_->InvokeMethod("menu", std::make_unique<flutter::EncodableValue>(
                                     flutter::EncodableValue(args)));
}

std::optional<LRESULT> TrayIcon::HandleMessage(UINT message, WPARAM wparam,
                                               LPARAM lparam) {
  if (message == taskbar_created_ && taskbar_created_ != 0) {
    // Explorer restarted: the icon has to be put back.
    added_ = false;
    Add();
    return 0;
  }
  if (message != kTrayMessage) return std::nullopt;
  switch (LOWORD(lparam)) {
    // One message each, as version 4 sends them.
    case NIN_SELECT:
    case NIN_KEYSELECT:
      on_open_();
      break;
    case WM_CONTEXTMENU:
      ShowMenu();
      break;
    default:
      break;
  }
  return 0;
}
