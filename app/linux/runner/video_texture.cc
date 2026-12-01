#include "video_texture.h"

#include <dlfcn.h>

#include <cstdint>
#include <cstring>
#include <map>
#include <mutex>
#include <set>

namespace {

// libmiscord_bridge's side (core/crates/miscord-bridge/src/video.rs).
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
    void* lib = dlopen("libmiscord_bridge.so", RTLD_NOW);
    if (lib == nullptr) {
      g_warning("video: %s", dlerror());
      return b;
    }
    b.view_new = reinterpret_cast<decltype(b.view_new)>(
        dlsym(lib, "miscord_video_view_new"));
    b.view_frame = reinterpret_cast<decltype(b.view_frame)>(
        dlsym(lib, "miscord_video_view_frame"));
    b.view_free = reinterpret_cast<decltype(b.view_free)>(
        dlsym(lib, "miscord_video_view_free"));
    return b;
  }();
  return found.view_new && found.view_frame && found.view_free ? &found
                                                                : nullptr;
}

}  // namespace

G_DECLARE_FINAL_TYPE(MiscordVideoTexture, miscord_video_texture, MISCORD,
                     VIDEO_TEXTURE, FlPixelBufferTexture)

struct _MiscordVideoTexture {
  FlPixelBufferTexture parent_instance;
  uint64_t view;
};

G_DEFINE_TYPE(MiscordVideoTexture, miscord_video_texture,
              fl_pixel_buffer_texture_get_type())

static gboolean miscord_video_texture_copy_pixels(
    FlPixelBufferTexture* texture, const uint8_t** buffer, uint32_t* width,
    uint32_t* height, GError** error) {
  MiscordVideoTexture* self = MISCORD_VIDEO_TEXTURE(texture);
  const Bridge* b = bridge();
  if (b != nullptr && b->view_frame(self->view, buffer, width, height)) {
    return TRUE;
  }
  // Nothing yet: one clear pixel.
  static const uint8_t clear[4] = {0, 0, 0, 0};
  *buffer = clear;
  *width = 1;
  *height = 1;
  return TRUE;
}

// Frees the view with the texture, however it goes.
static void miscord_video_texture_dispose(GObject* object) {
  MiscordVideoTexture* self = MISCORD_VIDEO_TEXTURE(object);
  const Bridge* b = bridge();
  if (b != nullptr && self->view != 0) b->view_free(self->view);
  self->view = 0;
  G_OBJECT_CLASS(miscord_video_texture_parent_class)->dispose(object);
}

static void miscord_video_texture_class_init(MiscordVideoTextureClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = miscord_video_texture_dispose;
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels =
      miscord_video_texture_copy_pixels;
}

static void miscord_video_texture_init(MiscordVideoTexture* self) {}

namespace {

FlTextureRegistrar* registrar = nullptr;

// Textures by our key for them, on the main thread only. The key, not a
// pointer, is what Rust hands back when a frame is ready.
std::map<uint64_t, MiscordVideoTexture*> textures;

// Keys told of a frame and not yet marked, from Rust's threads.
std::mutex pending_lock;
std::set<uint64_t> pending;

gboolean mark_frame(gpointer data) {
  uint64_t key = GPOINTER_TO_SIZE(data);
  {
    std::lock_guard<std::mutex> guard(pending_lock);
    pending.erase(key);
  }
  // Gone meanwhile: nothing to mark.
  auto found = textures.find(key);
  if (found != textures.end()) {
    fl_texture_registrar_mark_texture_frame_available(
        registrar, FL_TEXTURE(found->second));
  }
  return G_SOURCE_REMOVE;
}

// From whichever thread decoded the frame. Only the key crosses threads,
// so a frame that lands as its texture goes finds nothing.
void frame_ready(void* data) {
  uint64_t key = GPOINTER_TO_SIZE(data);
  {
    std::lock_guard<std::mutex> guard(pending_lock);
    if (!pending.insert(key).second) return;
  }
  g_idle_add(mark_frame, data);
}

uint64_t next_key = 0;

void method_cb(FlMethodChannel* channel, FlMethodCall* call, gpointer) {
  const gchar* name = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  const Bridge* b = bridge();
  if (b == nullptr) {
    response = FL_METHOD_RESPONSE(fl_method_error_response_new(
        "unavailable", "Miscord's library has no video", nullptr));
  } else if (strcmp(name, "create") == 0) {
    // Dart shows video on Rust's view, and disposes of it by our key.
    uint64_t key = ++next_key;
    uint64_t view = b->view_new(frame_ready, GSIZE_TO_POINTER(key));
    MiscordVideoTexture* texture = MISCORD_VIDEO_TEXTURE(
        g_object_new(miscord_video_texture_get_type(), nullptr));
    texture->view = view;
    fl_texture_registrar_register_texture(registrar, FL_TEXTURE(texture));
    textures[key] = texture;
    g_autoptr(FlValue) result = fl_value_new_map();
    fl_value_set_string_take(
        result, "texture",
        fl_value_new_int(fl_texture_get_id(FL_TEXTURE(texture))));
    fl_value_set_string_take(result, "view", fl_value_new_int(view));
    fl_value_set_string_take(result, "key", fl_value_new_int(key));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (strcmp(name, "dispose") == 0 &&
             fl_value_get_type(args) == FL_VALUE_TYPE_INT) {
    uint64_t key = fl_value_get_int(args);
    auto found = textures.find(key);
    if (found != textures.end()) {
      MiscordVideoTexture* texture = found->second;
      textures.erase(found);
      fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(texture));
      g_object_unref(texture);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

}  // namespace

void video_textures_register(FlView* view) {
  g_autoptr(FlPluginRegistrar) plugin = fl_plugin_registry_get_registrar_for_plugin(
      FL_PLUGIN_REGISTRY(view), "MiscordVideo");
  registrar = fl_plugin_registrar_get_texture_registrar(plugin);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(plugin), "miscord/video",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, method_cb, nullptr,
                                            nullptr);
  // Lives as long as the app.
  (void)channel;
}
