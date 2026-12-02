#include "video_texture.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_plugin_registrar.h>
#include <flutter_texture_registrar.h>
#include <windows.h>

#include <cstdint>
#include <map>
#include <memory>
#include <mutex>

namespace {

// miscord_bridge.dll's side (core/crates/miscord-bridge/src/video.rs).
struct Bridge {
  uint64_t (*view_new)(void (*ready)(void*), void* user_data);
  bool (*view_frame)(uint64_t view, const uint8_t** rgba, uint32_t* width,
                     uint32_t* height);
  void (*view_free)(uint64_t view);
};

const Bridge* bridge() {
  static Bridge found = [] {
    Bridge b{};
    // The copy Dart loaded: the same file, so the same library.
    HMODULE lib = LoadLibraryW(L"miscord_bridge.dll");
    if (lib == nullptr) return b;
    b.view_new = reinterpret_cast<decltype(b.view_new)>(
        GetProcAddress(lib, "miscord_video_view_new"));
    b.view_frame = reinterpret_cast<decltype(b.view_frame)>(
        GetProcAddress(lib, "miscord_video_view_frame"));
    b.view_free = reinterpret_cast<decltype(b.view_free)>(
        GetProcAddress(lib, "miscord_video_view_free"));
    return b;
  }();
  return found.view_new && found.view_frame && found.view_free ? &found
                                                                : nullptr;
}

FlutterDesktopTextureRegistrarRef registrar = nullptr;

// One texture: the core's view, and the buffer handed to Flutter, which
// must stay as it is until Flutter asks for the next.
struct Texture {
  uint64_t view = 0;
  int64_t id = -1;
  FlutterDesktopPixelBuffer buffer{};
  std::mutex lock;
};

// Textures by our key for them. The key, not a pointer, is what the core
// hands back when a frame is ready, from whichever thread decoded it.
std::mutex textures_lock;
std::map<uint64_t, std::shared_ptr<Texture>> textures;
uint64_t next_key = 0;

// From the raster thread: the newest frame, or one clear pixel.
const FlutterDesktopPixelBuffer* copy_pixels(size_t, size_t, void* data) {
  auto* texture = static_cast<Texture*>(data);
  std::lock_guard<std::mutex> guard(texture->lock);
  const uint8_t* rgba = nullptr;
  uint32_t width = 0;
  uint32_t height = 0;
  const Bridge* b = bridge();
  if (b != nullptr && texture->view != 0 &&
      b->view_frame(texture->view, &rgba, &width, &height)) {
    texture->buffer.buffer = rgba;
    texture->buffer.width = width;
    texture->buffer.height = height;
  } else {
    static const uint8_t clear[4] = {0, 0, 0, 0};
    texture->buffer.buffer = clear;
    texture->buffer.width = 1;
    texture->buffer.height = 1;
  }
  return &texture->buffer;
}

// From whichever thread decoded the frame. Only the key crosses threads,
// so a frame that lands as its texture goes finds nothing.
void frame_ready(void* data) {
  uint64_t key = reinterpret_cast<uintptr_t>(data);
  int64_t id = -1;
  {
    std::lock_guard<std::mutex> guard(textures_lock);
    auto found = textures.find(key);
    if (found == textures.end()) return;
    id = found->second->id;
  }
  FlutterDesktopTextureRegistrarMarkExternalTextureFrameAvailable(registrar,
                                                                  id);
}

// Once Flutter has let go of the texture: the view, and its last frame,
// can go too.
void unregistered(void* data) {
  auto* holder = static_cast<std::shared_ptr<Texture>*>(data);
  const Bridge* b = bridge();
  {
    std::lock_guard<std::mutex> guard((*holder)->lock);
    if (b != nullptr && (*holder)->view != 0) b->view_free((*holder)->view);
    (*holder)->view = 0;
  }
  delete holder;
}

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel;

void on_call(const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
  const Bridge* b = bridge();
  if (b == nullptr || registrar == nullptr) {
    result->Error("unavailable", "Miscord's library has no video");
    return;
  }
  if (call.method_name() == "create") {
    // Dart shows video on the core's view, and disposes of it by our key.
    auto texture = std::make_shared<Texture>();
    texture->buffer.release_callback = nullptr;
    texture->buffer.release_context = nullptr;
    uint64_t key;
    {
      std::lock_guard<std::mutex> guard(textures_lock);
      key = ++next_key;
    }
    FlutterDesktopTextureInfo info{};
    info.type = kFlutterDesktopPixelBufferTexture;
    info.pixel_buffer_config.callback = copy_pixels;
    info.pixel_buffer_config.user_data = texture.get();
    texture->id =
        FlutterDesktopTextureRegistrarRegisterExternalTexture(registrar, &info);
    {
      std::lock_guard<std::mutex> guard(textures_lock);
      textures[key] = texture;
    }
    // Made last, so a frame that's ready at once finds its texture.
    {
      std::lock_guard<std::mutex> guard(texture->lock);
      texture->view =
          b->view_new(frame_ready, reinterpret_cast<void*>(
                                       static_cast<uintptr_t>(key)));
    }
    flutter::EncodableMap made{
        {flutter::EncodableValue("texture"), flutter::EncodableValue(texture->id)},
        {flutter::EncodableValue("view"),
         flutter::EncodableValue(static_cast<int64_t>(texture->view))},
        {flutter::EncodableValue("key"),
         flutter::EncodableValue(static_cast<int64_t>(key))},
    };
    result->Success(flutter::EncodableValue(made));
  } else if (call.method_name() == "dispose") {
    const auto* arg = call.arguments();
    int64_t key = -1;
    if (arg != nullptr) {
      if (const auto* narrow = std::get_if<int32_t>(arg)) key = *narrow;
      if (const auto* wide = std::get_if<int64_t>(arg)) key = *wide;
    }
    std::shared_ptr<Texture> texture;
    {
      std::lock_guard<std::mutex> guard(textures_lock);
      auto found = textures.find(static_cast<uint64_t>(key));
      if (found != textures.end()) {
        texture = found->second;
        textures.erase(found);
      }
    }
    if (texture) {
      FlutterDesktopTextureRegistrarUnregisterExternalTexture(
          registrar, texture->id, unregistered,
          new std::shared_ptr<Texture>(texture));
    }
    result->Success();
  } else {
    result->NotImplemented();
  }
}

}  // namespace

void VideoTexturesRegister(flutter::FlutterEngine* engine) {
  registrar = FlutterDesktopRegistrarGetTextureRegistrar(
      engine->GetRegistrarForPlugin("MiscordVideo"));
  channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "miscord/video",
      &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(on_call);
}
