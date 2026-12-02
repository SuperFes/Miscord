#include "incoming.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cwctype>

namespace {

constexpr wchar_t kMutexName[] = L"Local\\app.miscord.miscord";
constexpr wchar_t kWindowProperty[] = L"app.miscord.miscord";

bool StartsWithNoCase(const std::string& text, const char* prefix) {
  size_t n = strlen(prefix);
  if (text.size() < n) return false;
  for (size_t i = 0; i < n; i++) {
    if (tolower(static_cast<unsigned char>(text[i])) != prefix[i]) return false;
  }
  return true;
}

BOOL CALLBACK FindMarked(HWND window, LPARAM found) {
  if (GetPropW(window, kWindowProperty) != nullptr) {
    *reinterpret_cast<HWND*>(found) = window;
    return FALSE;
  }
  return TRUE;
}

std::wstring Executable() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    DWORD length = GetModuleFileNameW(nullptr, path.data(),
                                      static_cast<DWORD>(path.size()));
    if (length < path.size()) {
      path.resize(length);
      return path;
    }
    path.resize(path.size() * 2);
  }
}

std::wstring ReadValue(HKEY root, const wchar_t* key, const wchar_t* name) {
  DWORD size = 0;
  if (RegGetValueW(root, key, name, RRF_RT_REG_SZ, nullptr, nullptr, &size) !=
          ERROR_SUCCESS ||
      size == 0) {
    return std::wstring();
  }
  std::wstring value(size / sizeof(wchar_t), L'\0');
  if (RegGetValueW(root, key, name, RRF_RT_REG_SZ, nullptr, value.data(),
                   &size) != ERROR_SUCCESS) {
    return std::wstring();
  }
  value.resize(wcsnlen(value.c_str(), value.size()));
  return value;
}

bool SetValue(const wchar_t* key, const wchar_t* name,
              const std::wstring& value) {
  return RegSetKeyValueW(HKEY_CURRENT_USER, key, name, REG_SZ, value.c_str(),
                         static_cast<DWORD>((value.size() + 1) *
                                            sizeof(wchar_t))) == ERROR_SUCCESS;
}

std::wstring Lower(std::wstring text) {
  std::transform(text.begin(), text.end(), text.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(towlower(c)); });
  return text;
}

}  // namespace

bool IsMatrixLink(const std::string& arg) {
  return StartsWithNoCase(arg, "matrix:") ||
         StartsWithNoCase(arg, "https://matrix.to/");
}

Incoming::Incoming(flutter::FlutterEngine* engine) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "miscord/incoming",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "take") {
          result->NotImplemented();
          return;
        }
        flutter::EncodableList list;
        for (const std::string& link : pending_) {
          list.push_back(flutter::EncodableValue(flutter::EncodableMap{
              {flutter::EncodableValue("kind"), flutter::EncodableValue("link")},
              {flutter::EncodableValue("value"), flutter::EncodableValue(link)},
          }));
        }
        pending_.clear();
        dart_ready_ = true;
        result->Success(flutter::EncodableValue(list));
      });
}

void Incoming::Link(const std::string& link) {
  if (!IsMatrixLink(link)) return;
  if (dart_ready_) {
    channel_->InvokeMethod(
        "link", std::make_unique<flutter::EncodableValue>(link));
  } else {
    pending_.push_back(link);
  }
}

bool HandToRunning(const std::vector<std::string>& args) {
  // Held for as long as this launch runs; the system lets go as it exits.
  CreateMutexW(nullptr, FALSE, kMutexName);
  if (GetLastError() != ERROR_ALREADY_EXISTS) return false;
  HWND running = nullptr;
  // It may still be starting: a moment to find its window.
  for (int tries = 0; tries < 50 && running == nullptr; tries++) {
    EnumWindows(FindMarked, reinterpret_cast<LPARAM>(&running));
    if (running == nullptr) Sleep(100);
  }
  if (running == nullptr) return false;
  std::string link;
  for (const std::string& arg : args) {
    if (IsMatrixLink(arg)) link = arg;
  }
  // Lets it take the focus as it shows itself.
  DWORD process = 0;
  GetWindowThreadProcessId(running, &process);
  AllowSetForegroundWindow(process);
  COPYDATASTRUCT data{};
  data.dwData = kLinkData;
  data.cbData = static_cast<DWORD>(link.size());
  data.lpData = link.empty() ? nullptr : link.data();
  SendMessageW(running, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data));
  return true;
}

void MarkAsRunning(HWND window) {
  SetPropW(window, kWindowProperty, reinterpret_cast<HANDLE>(1));
}

void RegisterMatrixScheme() {
  const wchar_t* key = L"Software\\Classes\\matrix";
  const wchar_t* command_key = L"Software\\Classes\\matrix\\shell\\open\\command";
  std::wstring command = L"\"" + Executable() + L"\" \"%1\"";
  // Another app's already (Element, say): left as the person set it up.
  std::wstring existing = ReadValue(HKEY_CLASSES_ROOT, L"matrix\\shell\\open\\command", nullptr);
  if (!existing.empty() && Lower(existing).find(L"miscord") == std::wstring::npos) {
    return;
  }
  if (existing == command) return;
  SetValue(key, nullptr, L"URL:Matrix");
  SetValue(key, L"URL Protocol", L"");
  SetValue(command_key, nullptr, command);
}
