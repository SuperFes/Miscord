// "miscord/web": pages drawn off screen (web_page.h: WPE WebKit, or Qt
// WebEngine) into Flutter textures, for the players of the sites that only
// allow their own. "available" says whether this system has either engine;
// without, the cards open on the site as before.
//
// Dart calls:
//   create {html, base, width, height, scale} -> {id, texture}
//   resize {id, width, height, scale}
//   pointer {id, kind (move, down, up, enter, leave), x, y, button, buttons, modifiers}
//   scroll {id, x, y, dx, dy, precise, modifiers}
//   key {id, down, keyval, modifiers}
//   focus {id, on}, leaveFullscreen {id}, dispose {id}
// and is told, by "event" {id, kind, ...}: cursor {name}, fullscreen {on},
// open {url}, crashed.

#include <flutter_linux/flutter_linux.h>

#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <vector>

#include "web_page.h"

namespace {

struct Frame {
  std::mutex lock;
  std::vector<uint8_t> rgba;
  uint32_t width = 0;
  uint32_t height = 0;
};

}  // namespace

G_DECLARE_FINAL_TYPE(MiscordWebTexture, miscord_web_texture, MISCORD, WEB_TEXTURE, FlPixelBufferTexture)

struct _MiscordWebTexture {
  FlPixelBufferTexture parent_instance;
  Frame* frame;
  // What copy_pixels hands Flutter: the frame as it was when asked, so the
  // next one can land meanwhile.
  std::vector<uint8_t>* shown;
};

G_DEFINE_TYPE(MiscordWebTexture, miscord_web_texture, fl_pixel_buffer_texture_get_type())

// On Flutter's raster thread.
static gboolean miscord_web_texture_copy_pixels(FlPixelBufferTexture* texture, const uint8_t** buffer,
                                                uint32_t* width, uint32_t* height, GError**) {
  auto* self = MISCORD_WEB_TEXTURE(texture);
  {
    std::lock_guard<std::mutex> guard(self->frame->lock);
    if (self->frame->width > 0) {
      self->shown->assign(self->frame->rgba.begin(), self->frame->rgba.end());
      *width = self->frame->width;
      *height = self->frame->height;
    }
  }
  if (self->shown->empty()) {
    // Nothing drawn yet: one clear pixel.
    static const uint8_t clear[4] = {0, 0, 0, 0};
    *buffer = clear;
    *width = 1;
    *height = 1;
    return TRUE;
  }
  *buffer = self->shown->data();
  return TRUE;
}

static void miscord_web_texture_finalize(GObject* object) {
  auto* self = MISCORD_WEB_TEXTURE(object);
  delete self->frame;
  delete self->shown;
  G_OBJECT_CLASS(miscord_web_texture_parent_class)->finalize(object);
}

static void miscord_web_texture_class_init(MiscordWebTextureClass* klass) {
  G_OBJECT_CLASS(klass)->finalize = miscord_web_texture_finalize;
  FL_PIXEL_BUFFER_TEXTURE_CLASS(klass)->copy_pixels = miscord_web_texture_copy_pixels;
}

static void miscord_web_texture_init(MiscordWebTexture* self) {
  self->frame = new Frame();
  self->shown = new std::vector<uint8_t>();
}

namespace {

FlTextureRegistrar* registrar = nullptr;
FlMethodChannel* channel = nullptr;

void Tell(int64_t id, const char* kind, const char* key = nullptr, FlValue* value = nullptr) {
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "id", fl_value_new_int(id));
  fl_value_set_string_take(args, "kind", fl_value_new_string(kind));
  if (key != nullptr) fl_value_set_string_take(args, key, value);
  fl_method_channel_invoke_method(channel, "event", args, nullptr, nullptr, nullptr);
}

// One page on one texture.
class Embed : public web::Delegate {
 public:
  Embed(int64_t id, const char* html, const char* base, int width, int height, double scale) : id_(id) {
    texture_ = MISCORD_WEB_TEXTURE(g_object_new(miscord_web_texture_get_type(), nullptr));
    fl_texture_registrar_register_texture(registrar, FL_TEXTURE(texture_));
    page_ = web::NewPage(this, html, base, width, height, scale);
  }

  bool ok() const { return page_ != nullptr; }

  ~Embed() override {
    // The page first, so no frame comes for a texture that's gone.
    page_.reset();
    fl_texture_registrar_unregister_texture(registrar, FL_TEXTURE(texture_));
    g_object_unref(texture_);
  }

  int64_t texture_id() { return fl_texture_get_id(FL_TEXTURE(texture_)); }
  web::Page& page() { return *page_; }

  void Frame(const uint8_t* rgba, int width, int height) override {
    {
      std::lock_guard<std::mutex> guard(texture_->frame->lock);
      texture_->frame->rgba.assign(rgba, rgba + static_cast<size_t>(width) * height * 4);
      texture_->frame->width = width;
      texture_->frame->height = height;
    }
    fl_texture_registrar_mark_texture_frame_available(registrar, FL_TEXTURE(texture_));
  }
  void Cursor(const char* name) override { Tell(id_, "cursor", "name", fl_value_new_string(name)); }
  void Fullscreen(bool on) override { Tell(id_, "fullscreen", "on", fl_value_new_bool(on)); }
  void Open(const char* url) override { Tell(id_, "open", "url", fl_value_new_string(url)); }
  void Crashed() override { Tell(id_, "crashed"); }

 private:
  int64_t id_;
  MiscordWebTexture* texture_ = nullptr;
  std::unique_ptr<web::Page> page_;
};

std::map<int64_t, std::unique_ptr<Embed>> embeds;
int64_t next_id = 0;

FlValue* Arg(FlValue* args, const char* key) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) return nullptr;
  return fl_value_lookup_string(args, key);
}

int64_t Int(FlValue* args, const char* key) {
  FlValue* v = Arg(args, key);
  if (v == nullptr) return 0;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) return fl_value_get_int(v);
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) return static_cast<int64_t>(fl_value_get_float(v));
  return 0;
}

double Double(FlValue* args, const char* key) {
  FlValue* v = Arg(args, key);
  if (v == nullptr) return 0;
  if (fl_value_get_type(v) == FL_VALUE_TYPE_FLOAT) return fl_value_get_float(v);
  if (fl_value_get_type(v) == FL_VALUE_TYPE_INT) return static_cast<double>(fl_value_get_int(v));
  return 0;
}

bool Bool(FlValue* args, const char* key) {
  FlValue* v = Arg(args, key);
  return v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_BOOL && fl_value_get_bool(v);
}

const char* String(FlValue* args, const char* key) {
  FlValue* v = Arg(args, key);
  return v != nullptr && fl_value_get_type(v) == FL_VALUE_TYPE_STRING ? fl_value_get_string(v) : nullptr;
}

void MethodCall(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* name = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(name, "available") == 0) {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(fl_value_new_bool(web::Available() != web::Engine::kNone)));
  } else if (strcmp(name, "create") == 0) {
    const char* html = String(args, "html");
    const char* base = String(args, "base");
    if (html == nullptr || base == nullptr) {
      response = FL_METHOD_RESPONSE(fl_method_error_response_new("args", "html and base wanted", nullptr));
    } else {
      const int64_t id = ++next_id;
      double scale = Double(args, "scale");
      auto embed = std::make_unique<Embed>(id, html, base, static_cast<int>(Int(args, "width")),
                                           static_cast<int>(Int(args, "height")), scale > 0 ? scale : 1);
      if (!embed->ok()) {
        response = FL_METHOD_RESPONSE(fl_method_error_response_new("unavailable", "no web engine", nullptr));
        fl_method_call_respond(call, response, nullptr);
        return;
      }
      g_autoptr(FlValue) result = fl_value_new_map();
      fl_value_set_string_take(result, "id", fl_value_new_int(id));
      fl_value_set_string_take(result, "texture", fl_value_new_int(embed->texture_id()));
      embeds[id] = std::move(embed);
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
    }
  } else if (strcmp(name, "dispose") == 0) {
    embeds.erase(Int(args, "id"));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    auto found = embeds.find(Int(args, "id"));
    if (found == embeds.end()) {
      // Gone already: a late event from Dart is nothing to worry about.
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
    } else {
      web::Page& page = found->second->page();
      const auto modifiers = static_cast<unsigned>(Int(args, "modifiers"));
      bool known = true;
      if (strcmp(name, "resize") == 0) {
        const double scale = Double(args, "scale");
        page.Resize(static_cast<int>(Int(args, "width")), static_cast<int>(Int(args, "height")),
                    scale > 0 ? scale : 1);
      } else if (strcmp(name, "pointer") == 0) {
        const int64_t kind = Int(args, "kind");
        if (kind >= 0 && kind <= static_cast<int64_t>(web::Pointer::kLeave)) {
          page.PointerEvent(static_cast<web::Pointer>(kind), Double(args, "x"), Double(args, "y"),
                            static_cast<int>(Int(args, "button")), static_cast<unsigned>(Int(args, "buttons")),
                            modifiers);
        }
      } else if (strcmp(name, "scroll") == 0) {
        page.Scroll(Double(args, "x"), Double(args, "y"), Double(args, "dx"), Double(args, "dy"),
                    Bool(args, "precise"), modifiers);
      } else if (strcmp(name, "key") == 0) {
        page.Key(Bool(args, "down"), static_cast<unsigned>(Int(args, "keyval")), modifiers);
      } else if (strcmp(name, "focus") == 0) {
        page.Focus(Bool(args, "on"));
      } else if (strcmp(name, "leaveFullscreen") == 0) {
        page.LeaveFullscreen();
      } else {
        known = false;
      }
      response = known ? FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr))
                       : FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
    }
  }
  fl_method_call_respond(call, response, nullptr);
}

}  // namespace

extern "C" __attribute__((visibility("default"))) void miscord_web_register(FlPluginRegistry* registry) {
  g_autoptr(FlPluginRegistrar) plugin = fl_plugin_registry_get_registrar_for_plugin(registry, "MiscordWeb");
  registrar = fl_plugin_registrar_get_texture_registrar(plugin);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  // Lives as long as the app.
  channel = fl_method_channel_new(fl_plugin_registrar_get_messenger(plugin), "miscord/web", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, MethodCall, nullptr, nullptr);
}
