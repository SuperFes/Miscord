// Video on Sailfish: the native half of media_kit_video, which on the Linux
// desktop is a GTK plugin. Dart plays with libmpv (shipped in lib/, built by
// build-mpv.sh) and asks here, over com.alexmercerind/media_kit_video, for a
// texture each player's frames are drawn into; the engine shows it.
//
// As media_kit's Linux plugin does, mpv draws in a context of its own on the
// drawing thread, inside the engine's request for the frame. That context
// shares the window's, so mpv's texture is the one the engine draws.
#pragma once

#include <EGL/egl.h>
#include <GLES2/gl2.h>
#include <dlfcn.h>

#include <QByteArray>
#include <QHash>
#include <QString>
#include <QTimer>
#include <QVariant>
#include <QtGlobal>
#include <atomic>
#include <cstring>
#include <functional>

#include "flutter_embedder.h"
#include "mpv/render_gl.h"

// Flutter's standard message codec, as much of it as media_kit_video uses:
// maps of strings, numbers and booleans.
class StandardReader {
 public:
  explicit StandardReader(const QByteArray& b) : b_(b) {}
  bool atEnd() const { return pos_ >= b_.size(); }

  QVariant read() {
    if (pos_ >= b_.size()) return QVariant();
    const uchar type = static_cast<uchar>(b_[pos_++]);
    switch (type) {
      case 0: return QVariant();
      case 1: return true;
      case 2: return false;
      case 3: return static_cast<qint64>(static_cast<qint32>(fixed(4)));
      case 4: return static_cast<qint64>(fixed(8));
      case 6: {
        align(8);
        const quint64 bits = fixed(8);
        double d;
        std::memcpy(&d, &bits, sizeof d);
        return d;
      }
      case 7: {
        const int n = static_cast<int>(size());
        const QString s = QString::fromUtf8(b_.mid(pos_, n));
        pos_ += n;
        return s;
      }
      case 12: {
        QVariantList list;
        for (quint32 n = size(); n > 0 && !atEnd(); n--) list << read();
        return list;
      }
      case 13: {
        QVariantMap map;
        for (quint32 n = size(); n > 0 && !atEnd(); n--) {
          const QString key = read().toString();
          map.insert(key, read());
        }
        return map;
      }
      default:  // Nothing media_kit sends; give up on the rest.
        pos_ = b_.size();
        return QVariant();
    }
  }

 private:
  uchar at(int i) const { return i < b_.size() ? static_cast<uchar>(b_.at(i)) : 0; }
  quint64 fixed(int bytes) {
    quint64 v = 0;
    for (int i = bytes - 1; i >= 0; i--) v = v << 8 | at(pos_ + i);
    pos_ += bytes;
    return v;
  }
  quint32 size() {
    const uchar first = at(pos_++);
    if (first < 254) return first;
    return static_cast<quint32>(fixed(first == 254 ? 2 : 4));
  }
  void align(int to) {
    while (pos_ % to) pos_++;
  }
  const QByteArray& b_;
  int pos_ = 0;
};

class StandardWriter {
 public:
  void write(const QVariant& v) {
    switch (static_cast<int>(v.type())) {
      case QVariant::Invalid: out_.append('\0'); break;
      case QVariant::Bool: out_.append(v.toBool() ? '\1' : '\2'); break;
      case QVariant::Int:
      case QVariant::LongLong:
        out_.append('\4');
        fixed(static_cast<quint64>(v.toLongLong()), 8);
        break;
      case QVariant::Map: {
        const QVariantMap map = v.toMap();
        out_.append('\x0d');
        size(static_cast<quint32>(map.size()));
        for (auto i = map.constBegin(); i != map.constEnd(); ++i) {
          write(i.key());
          write(i.value());
        }
        break;
      }
      default: {
        const QByteArray s = v.toString().toUtf8();
        out_.append('\7');
        size(static_cast<quint32>(s.size()));
        out_.append(s);
      }
    }
  }
  QByteArray bytes() const { return out_; }

 private:
  void fixed(quint64 v, int bytes) {
    for (int i = 0; i < bytes; i++) out_.append(static_cast<char>(v >> (8 * i) & 0xff));
  }
  void size(quint32 n) {
    if (n < 254) {
      out_.append(static_cast<char>(n));
    } else if (n <= 0xffff) {
      out_.append(static_cast<char>(254));
      fixed(n, 2);
    } else {
      out_.append(static_cast<char>(255));
      fixed(n, 4);
    }
  }
  QByteArray out_;
};

// libmpv's render API, from the copy Dart has loaded already: opening it by
// the same path gives the same library.
struct MpvApi {
  decltype(&mpv_render_context_create) create = nullptr;
  decltype(&mpv_render_context_free) free = nullptr;
  decltype(&mpv_render_context_render) render = nullptr;
  decltype(&mpv_render_context_set_update_callback) setUpdateCallback = nullptr;
  decltype(&mpv_get_property) getProperty = nullptr;
  decltype(&mpv_free_node_contents) freeNode = nullptr;
  decltype(&mpv_set_option_string) setOptionString = nullptr;

  bool load(const QByteArray& path) {
    if (create) return true;
    void* lib = dlopen(path.constData(), RTLD_NOW | RTLD_GLOBAL);
    if (!lib) {
      qWarning("video: no libmpv at %s: %s", path.constData(), dlerror());
      return false;
    }
    create = reinterpret_cast<decltype(create)>(dlsym(lib, "mpv_render_context_create"));
    free = reinterpret_cast<decltype(free)>(dlsym(lib, "mpv_render_context_free"));
    render = reinterpret_cast<decltype(render)>(dlsym(lib, "mpv_render_context_render"));
    setUpdateCallback =
        reinterpret_cast<decltype(setUpdateCallback)>(dlsym(lib, "mpv_render_context_set_update_callback"));
    getProperty = reinterpret_cast<decltype(getProperty)>(dlsym(lib, "mpv_get_property"));
    freeNode = reinterpret_cast<decltype(freeNode)>(dlsym(lib, "mpv_free_node_contents"));
    setOptionString = reinterpret_cast<decltype(setOptionString)>(dlsym(lib, "mpv_set_option_string"));
    if (create && free && render && setUpdateCallback && getProperty && freeNode && setOptionString) return true;
    qWarning("video: libmpv lacks the render API");
    create = nullptr;
    return false;
  }
};

class VideoOutputs {
 public:
  // [send] says something to Dart on the channel; [glProc] finds GL's
  // functions as the engine's resolver does.
  VideoOutputs(QByteArray libmpv, std::function<void(const QByteArray&)> send,
               std::function<void*(const char*)> glProc)
      : libmpv_(std::move(libmpv)), send_(std::move(send)), glProc_(std::move(glProc)) {}

  // The window's context, current now, which mpv's contexts share.
  void setShare(EGLDisplay display, EGLContext context) {
    display_ = display;
    share_ = context;
  }
  void setEngine(FlutterEngine engine) { engine_ = engine; }

  // A method call from media_kit_video; the reply, in the standard codec.
  QByteArray onMessage(const QByteArray& body) {
    StandardReader r(body);
    const QString method = r.read().toString();
    const QVariantMap args = r.read().toMap();
    const qint64 handle = args.value("handle").toString().toLongLong();
    if (method == "VideoOutputManager.Create") {
      const QVariantMap config = args.value("configuration").toMap();
      create(handle, dimension(config.value("width")), dimension(config.value("height")));
    } else if (method == "VideoOutputManager.SetSize") {
      if (Output* o = outputs_.value(handle)) {
        o->wantWidth = dimension(args.value("width"));
        o->wantHeight = dimension(args.value("height"));
        if (engine_) FlutterEngineMarkExternalTextureFrameAvailable(engine_, o->id);
      }
    } else if (method == "VideoOutputManager.Dispose") {
      dispose(handle);
    } else if (method.startsWith("Utils.")) {
      // Native full screen: the window always fills the phone's screen.
    } else {
      return QByteArray();  // Not implemented here.
    }
    return QByteArray("\x00\x00", 2);
  }

  // The engine wants texture [id]'s frame, on the drawing thread with the
  // window's context current.
  bool frame(int64_t id, FlutterOpenGLTexture* out) {
    Output* o = byId_.value(id);
    if (!o || !o->render) return false;
    int width = o->wantWidth, height = o->wantHeight;
    if (width <= 0 || height <= 0) videoSize(o, &width, &height);
    if (width <= 0 || height <= 0) return false;

    const Current was = current();
    if (!eglMakeCurrent(display_, o->surface, o->surface, o->context)) return false;
    if (width != o->width || height != o->height || !o->texture) {
      if (o->texture) glDeleteTextures(1, &o->texture);
      if (o->fbo) glDeleteFramebuffers(1, &o->fbo);
      glGenTextures(1, &o->texture);
      glBindTexture(GL_TEXTURE_2D, o->texture);
      glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
      glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
      glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
      glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
      glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, width, height, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
      glBindTexture(GL_TEXTURE_2D, 0);
      glGenFramebuffers(1, &o->fbo);
      glBindFramebuffer(GL_FRAMEBUFFER, o->fbo);
      glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, o->texture, 0);
      o->width = width;
      o->height = height;
      resized(o);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, o->fbo);
    mpv_opengl_fbo fbo{static_cast<int>(o->fbo), width, height, 0};
    int flip = 0;
    mpv_render_param params[] = {
        {MPV_RENDER_PARAM_OPENGL_FBO, &fbo},
        {MPV_RENDER_PARAM_FLIP_Y, &flip},
        {MPV_RENDER_PARAM_INVALID, nullptr},
    };
    mpv_.render(o->render, params);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    // The window's context reads what this one drew: only a finished frame
    // is certain to be there.
    glFinish();
    restore(was);

    out->target = GL_TEXTURE_2D;
    out->name = o->texture;
    out->format = 0x8058;  // GL_RGBA8
    out->user_data = nullptr;
    out->destruction_callback = [](void*) {};
    out->width = static_cast<size_t>(width);
    out->height = static_cast<size_t>(height);
    return true;
  }

 private:
  struct Output {
    qint64 handle = 0;
    int64_t id = 0;
    mpv_render_context* render = nullptr;
    EGLContext context = EGL_NO_CONTEXT;
    EGLSurface surface = EGL_NO_SURFACE;
    GLuint texture = 0, fbo = 0;
    int width = 0, height = 0;
    // What Dart asked for; 0 for the video's own size.
    int wantWidth = 0, wantHeight = 0;
    FlutterEngine engine = nullptr;
  };
  struct Current {
    EGLDisplay display;
    EGLContext context;
    EGLSurface draw, read;
  };

  static int dimension(const QVariant& v) {
    bool ok = false;
    const int n = v.toString().toInt(&ok);
    return ok ? n : 0;
  }

  static Current current() {
    return {eglGetCurrentDisplay(), eglGetCurrentContext(), eglGetCurrentSurface(EGL_DRAW),
            eglGetCurrentSurface(EGL_READ)};
  }
  void restore(const Current& c) {
    if (c.context == EGL_NO_CONTEXT) {
      eglMakeCurrent(display_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    } else {
      eglMakeCurrent(c.display, c.draw, c.read, c.context);
    }
  }

  void create(qint64 handle, int width, int height) {
    if (outputs_.contains(handle) || !engine_ || display_ == EGL_NO_DISPLAY || !mpv_.load(libmpv_)) return;
    auto* o = new Output;
    o->handle = handle;
    o->id = nextId_++;
    o->wantWidth = width;
    o->wantHeight = height;
    o->engine = engine_;
    if (!makeContext(o)) {
      delete o;
      return;
    }
    auto* mpv = reinterpret_cast<mpv_handle*>(handle);
    mpv_.setOptionString(mpv, "video-sync", "audio");
    const Current was = current();
    eglMakeCurrent(display_, o->surface, o->surface, o->context);
    mpv_opengl_init_params gl{[](void* me, const char* name) { return static_cast<VideoOutputs*>(me)->glProc_(name); },
                              this};
    mpv_render_param params[] = {
        {MPV_RENDER_PARAM_API_TYPE, const_cast<char*>(MPV_RENDER_API_TYPE_OPENGL)},
        {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &gl},
        {MPV_RENDER_PARAM_INVALID, nullptr},
    };
    const int r = mpv_.create(&o->render, mpv, params);
    restore(was);
    if (r < 0) {
      qWarning("video: mpv's render context wasn't made (%d)", r);
      destroyContext(o);
      delete o;
      return;
    }
    mpv_.setUpdateCallback(
        o->render,
        [](void* data) {
          auto* o = static_cast<Output*>(data);
          FlutterEngineMarkExternalTextureFrameAvailable(o->engine, o->id);
        },
        o);
    FlutterEngineRegisterExternalTexture(engine_, o->id);
    outputs_.insert(handle, o);
    byId_.insert(o->id, o);
    qInfo("video: output %lld for player %llx", static_cast<long long>(o->id), static_cast<unsigned long long>(handle));
    resized(o);
  }

  bool makeContext(Output* o) {
    EGLint configId = 0, version = 2;
    eglQueryContext(display_, share_, EGL_CONFIG_ID, &configId);
    eglQueryContext(display_, share_, EGL_CONTEXT_CLIENT_VERSION, &version);
    const EGLint want[] = {EGL_CONFIG_ID, configId, EGL_NONE};
    EGLConfig config = nullptr;
    EGLint found = 0;
    if (!eglChooseConfig(display_, want, &config, 1, &found) || found != 1) return false;
    const EGLint attrs[] = {EGL_CONTEXT_CLIENT_VERSION, version, EGL_NONE};
    o->context = eglCreateContext(display_, config, share_, attrs);
    if (o->context == EGL_NO_CONTEXT) {
      qWarning("video: no context (0x%x)", eglGetError());
      return false;
    }
    const char* extensions = eglQueryString(display_, EGL_EXTENSIONS);
    if (!(extensions && std::strstr(extensions, "EGL_KHR_surfaceless_context"))) {
      const EGLint size[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
      o->surface = eglCreatePbufferSurface(display_, config, size);
      if (o->surface == EGL_NO_SURFACE) {
        qWarning("video: no pbuffer (0x%x)", eglGetError());
        eglDestroyContext(display_, o->context);
        o->context = EGL_NO_CONTEXT;
        return false;
      }
    }
    return true;
  }

  void destroyContext(Output* o) {
    if (o->surface != EGL_NO_SURFACE) eglDestroySurface(display_, o->surface);
    if (o->context != EGL_NO_CONTEXT) eglDestroyContext(display_, o->context);
    o->surface = EGL_NO_SURFACE;
    o->context = EGL_NO_CONTEXT;
  }

  void dispose(qint64 handle) {
    Output* o = outputs_.take(handle);
    if (!o) return;
    byId_.remove(o->id);
    if (engine_) FlutterEngineUnregisterExternalTexture(engine_, o->id);
    mpv_.setUpdateCallback(o->render, nullptr, nullptr);
    const Current was = current();
    eglMakeCurrent(display_, o->surface, o->surface, o->context);
    mpv_.free(o->render);
    if (o->texture) glDeleteTextures(1, &o->texture);
    if (o->fbo) glDeleteFramebuffers(1, &o->fbo);
    restore(was);
    destroyContext(o);
    delete o;
  }

  // The size mpv's video comes out at, turned as it plays.
  void videoSize(Output* o, int* width, int* height) {
    mpv_node node;
    if (mpv_.getProperty(reinterpret_cast<mpv_handle*>(o->handle), "video-out-params", MPV_FORMAT_NODE, &node) < 0)
      return;
    qint64 dw = 0, dh = 0, rotate = 0;
    if (node.format == MPV_FORMAT_NODE_MAP) {
      for (int i = 0; i < node.u.list->num; i++) {
        const char* key = node.u.list->keys[i];
        const mpv_node& v = node.u.list->values[i];
        if (v.format != MPV_FORMAT_INT64) continue;
        if (!std::strcmp(key, "dw")) dw = v.u.int64;
        if (!std::strcmp(key, "dh")) dh = v.u.int64;
        if (!std::strcmp(key, "rotate")) rotate = v.u.int64;
      }
    }
    mpv_.freeNode(&node);
    const bool turned = rotate == 90 || rotate == 270;
    *width = static_cast<int>(turned ? dh : dw);
    *height = static_cast<int>(turned ? dw : dh);
  }

  // Tells Dart the texture and its size, after the frame being drawn.
  void resized(Output* o) {
    QVariantMap rect;
    rect["left"] = 0;
    rect["top"] = 0;
    rect["width"] = qMax(o->width, 1);
    rect["height"] = qMax(o->height, 1);
    QVariantMap args;
    args["handle"] = o->handle;
    args["id"] = static_cast<qint64>(o->id);
    args["rect"] = rect;
    StandardWriter w;
    w.write(QStringLiteral("VideoOutput.Resize"));
    w.write(args);
    const QByteArray message = w.bytes();
    auto send = send_;
    QTimer::singleShot(0, [send, message] { send(message); });
  }

  QByteArray libmpv_;
  std::function<void(const QByteArray&)> send_;
  std::function<void*(const char*)> glProc_;
  MpvApi mpv_;
  FlutterEngine engine_ = nullptr;
  EGLDisplay display_ = EGL_NO_DISPLAY;
  EGLContext share_ = EGL_NO_CONTEXT;
  QHash<qint64, Output*> outputs_;
  QHash<int64_t, Output*> byId_;
  int64_t nextId_ = 1;
};
