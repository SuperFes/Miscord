#ifndef RUNNER_PUSH_TO_TALK_H_
#define RUNNER_PUSH_TO_TALK_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// "miscord/talk": push to talk's key heard in any app, as Discord's is
// (lib/src/any_app_key.dart). Dart says "listen" with a virtual-key code,
// or "stop"; a low-level keyboard hook then tells it "talk", true as the
// key goes down and false as it comes up. The key still reaches the app
// it's typed in. The hook runs on the window's thread, as it must.
class PushToTalk {
 public:
  explicit PushToTalk(flutter::FlutterEngine* engine);
  ~PushToTalk();

 private:
  static LRESULT CALLBACK Hook(int code, WPARAM wparam, LPARAM lparam);
  void Listen(DWORD key);
  void Stop();
  void Tell(bool down);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HHOOK hook_ = nullptr;
  DWORD key_ = 0;
  bool down_ = false;
};

#endif  // RUNNER_PUSH_TO_TALK_H_
