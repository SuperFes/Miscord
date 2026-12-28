// Video in calls on Sailfish: the "miscord/video" channel the desktop's
// Linux runner has (linux/runner/video_texture.cc). Dart asks for a
// texture; the core draws a camera, a screen or someone's video into the
// view that comes with it (core/crates/miscord-bridge/src/video.rs), and
// says when there's a new frame; the engine asks here for it, and its
// pixels go up into the texture then.
#pragma once

#include <GLES2/gl2.h>
#include <dlfcn.h>

#include <QByteArray>
#include <QHash>
#include <QVariant>
#include <QVector>
#include <QtGlobal>
#include <atomic>
#include <cstdint>

#include "flutter_embedder.h"
#include "video.h"  // StandardReader, StandardWriter

class CallVideos {
 public:
  explicit CallVideos(QByteArray bridgeLibrary) : library_(std::move(bridgeLibrary)) {}

  void setEngine(FlutterEngine engine) { engine_.store(engine); }
  // Before the engine goes: frames the core finishes after don't reach it.
  void clearEngine() { engine_.store(nullptr); }

  // Texture ids these are, set well apart from mpv's (VideoOutputs).
  static bool owns(int64_t id) { return id >= kFirstId; }

  // A method call in the standard codec; the reply in it.
  QByteArray onMessage(const QByteArray& body) {
    StandardReader r(body);
    const QString method = r.read().toString();
    const QVariant args = r.read();
    if (method == "create") {
      if (!load() || !engine_.load()) return error("unavailable", "Miscord's library has no video");
      const int64_t id = nextId_++;
      Texture t;
      t.view = viewNew_(&CallVideos::ready, reinterpret_cast<void*>(static_cast<intptr_t>(id)));
      textures_.insert(id, t);
      FlutterEngineRegisterExternalTexture(engine_.load(), id);
      QVariantMap made;
      made["texture"] = static_cast<qint64>(id);
      made["view"] = static_cast<qint64>(t.view);
      made["key"] = static_cast<qint64>(id);
      return success(made);
    }
    if (method == "dispose") {
      const int64_t id = args.toLongLong();
      if (textures_.contains(id)) {
        const Texture t = textures_.take(id);
        if (FlutterEngine engine = engine_.load()) FlutterEngineUnregisterExternalTexture(engine, id);
        // Nothing calls ready() for it after this.
        viewFree_(t.view);
        // Deleted with the window's context current, at the next frame.
        if (t.name) unused_.append(t.name);
      }
      return success(QVariant());
    }
    // "resize" is Android's; the texture takes each frame's size here.
    return QByteArray();
  }

  // The engine wants texture [id]'s frame, on the drawing thread with the
  // window's context current.
  bool frame(int64_t id, FlutterOpenGLTexture* out) {
    if (!unused_.isEmpty()) {
      glDeleteTextures(unused_.size(), unused_.constData());
      unused_.clear();
    }
    auto found = textures_.find(id);
    if (found == textures_.end()) return false;
    Texture& t = found.value();
    const uint8_t* rgba = nullptr;
    uint32_t width = 0, height = 0;
    const bool fresh = viewFrame_(t.view, &rgba, &width, &height);
    if (!fresh && !t.name) return false;  // Nothing yet.
    if (fresh && rgba && width && height) {
      if (!t.name) {
        glGenTextures(1, &t.name);
        glBindTexture(GL_TEXTURE_2D, t.name);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
      } else {
        glBindTexture(GL_TEXTURE_2D, t.name);
      }
      glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
      if (int(width) != t.width || int(height) != t.height) {
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, width, height, 0, GL_RGBA, GL_UNSIGNED_BYTE, rgba);
        t.width = int(width);
        t.height = int(height);
      } else {
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, width, height, GL_RGBA, GL_UNSIGNED_BYTE, rgba);
      }
      glBindTexture(GL_TEXTURE_2D, 0);
    }
    out->target = GL_TEXTURE_2D;
    out->name = t.name;
    out->format = 0x8058;  // GL_RGBA8
    out->user_data = nullptr;
    out->destruction_callback = [](void*) {};
    out->width = static_cast<size_t>(t.width);
    out->height = static_cast<size_t>(t.height);
    return true;
  }

 private:
  static constexpr int64_t kFirstId = int64_t(1) << 40;

  struct Texture {
    uint64_t view = 0;
    GLuint name = 0;
    int width = 0, height = 0;
  };

  // From whichever thread made the frame: only the id crosses, and the
  // engine ignores one that's gone.
  static void ready(void* data) {
    if (FlutterEngine engine = engine_.load())
      FlutterEngineMarkExternalTextureFrameAvailable(engine, static_cast<int64_t>(reinterpret_cast<intptr_t>(data)));
  }

  bool load() {
    if (viewNew_) return true;
    // The copy Dart loaded: the same file, so the same library.
    void* lib = dlopen(library_.constData(), RTLD_NOW | RTLD_NOLOAD);
    if (!lib) lib = dlopen(library_.constData(), RTLD_NOW);
    if (!lib) {
      qWarning("call video: %s", dlerror());
      return false;
    }
    viewNew_ = reinterpret_cast<decltype(viewNew_)>(dlsym(lib, "miscord_video_view_new"));
    viewFrame_ = reinterpret_cast<decltype(viewFrame_)>(dlsym(lib, "miscord_video_view_frame"));
    viewFree_ = reinterpret_cast<decltype(viewFree_)>(dlsym(lib, "miscord_video_view_free"));
    if (viewNew_ && viewFrame_ && viewFree_) return true;
    qWarning("call video: no miscord_video_view_* in %s", library_.constData());
    viewNew_ = nullptr;
    return false;
  }

  static QByteArray success(const QVariant& v) {
    StandardWriter w;
    w.write(v);
    return QByteArray(1, '\0') + w.bytes();
  }

  static QByteArray error(const QString& code, const QString& message) {
    StandardWriter w;
    w.write(code);
    w.write(message);
    w.write(QVariant());
    return QByteArray(1, '\1') + w.bytes();
  }

  const QByteArray library_;
  uint64_t (*viewNew_)(void (*)(void*), void*) = nullptr;
  bool (*viewFrame_)(uint64_t, const uint8_t**, uint32_t*, uint32_t*) = nullptr;
  void (*viewFree_)(uint64_t) = nullptr;
  QHash<int64_t, Texture> textures_;
  QVector<GLuint> unused_;
  int64_t nextId_ = kFirstId;
  static inline std::atomic<FlutterEngine> engine_{nullptr};
};
