#include "push_to_talk.h"

#include <flutter/standard_method_codec.h>

namespace {

// The one listening, for the hook's callback, which has no other way in.
PushToTalk* listening = nullptr;

}  // namespace

PushToTalk::PushToTalk(flutter::FlutterEngine* engine) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "miscord/talk",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const flutter::EncodableValue* args = call.arguments();
        if (call.method_name() == "listen" && args != nullptr &&
            std::holds_alternative<int32_t>(*args)) {
          Listen(static_cast<DWORD>(std::get<int32_t>(*args)));
          if (hook_ == nullptr) {
            result->Error("hook", "Windows didn't let Miscord hear the key");
            return;
          }
          result->Success();
        } else if (call.method_name() == "stop") {
          Stop();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}

PushToTalk::~PushToTalk() {
  Stop();
  channel_->SetMethodCallHandler(nullptr);
}

void PushToTalk::Listen(DWORD key) {
  key_ = key;
  if (hook_ == nullptr) {
    hook_ = SetWindowsHookExW(WH_KEYBOARD_LL, Hook, GetModuleHandleW(nullptr), 0);
  }
  if (hook_ != nullptr) listening = this;
}

void PushToTalk::Stop() {
  if (hook_ != nullptr) {
    UnhookWindowsHookEx(hook_);
    hook_ = nullptr;
  }
  if (listening == this) listening = nullptr;
  // Let go of a key held as it stopped.
  if (down_) Tell(false);
  key_ = 0;
}

void PushToTalk::Tell(bool down) {
  down_ = down;
  channel_->InvokeMethod("talk", std::make_unique<flutter::EncodableValue>(down));
}

LRESULT CALLBACK PushToTalk::Hook(int code, WPARAM wparam, LPARAM lparam) {
  if (code == HC_ACTION && listening != nullptr) {
    const auto* key = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lparam);
    if (key->vkCode == listening->key_) {
      bool down = wparam == WM_KEYDOWN || wparam == WM_SYSKEYDOWN;
      bool up = wparam == WM_KEYUP || wparam == WM_SYSKEYUP;
      // Held, Windows repeats the key going down: told once.
      if (down && !listening->down_) listening->Tell(true);
      if (up && listening->down_) listening->Tell(false);
    }
  }
  // Never kept from the app it's typed in.
  return CallNextHookEx(nullptr, code, wparam, lparam);
}
