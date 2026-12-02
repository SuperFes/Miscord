#ifndef RUNNER_INCOMING_H_
#define RUNNER_INCOMING_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>
#include <vector>

// "miscord/incoming", as on Linux: Matrix links Miscord was opened with or
// handed later, kept until Dart asks for them ("take"), then sent as they
// come ("link").
class Incoming {
 public:
  explicit Incoming(flutter::FlutterEngine* engine);

  // A link from the command line or another launch.
  void Link(const std::string& link);

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::vector<std::string> pending_;
  bool dart_ready_ = false;
};

// Whether `arg` is a Matrix link: matrix: URIs and matrix.to.
bool IsMatrixLink(const std::string& arg);

// Hands this launch's arguments to Miscord running already, if it is, and
// says whether it did; this launch then quits. Otherwise this one becomes
// the one running.
bool HandToRunning(const std::vector<std::string>& args);

// Marks `window` as the one other launches hand their links to.
void MarkAsRunning(HWND window);

// The message other launches send: WM_COPYDATA with this as its dwData,
// and a link (or nothing) as UTF-8.
constexpr ULONG_PTR kLinkData = 0x4D697363;  // "Misc"

// Makes matrix: links open Miscord, for this user, unless another app
// handles them already.
void RegisterMatrixScheme();

#endif  // RUNNER_INCOMING_H_
