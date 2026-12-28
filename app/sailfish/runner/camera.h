// The phone's cameras for Miscord on Sailfish ("miscord/camera", JSON codec):
// Sailfish has no V4L2 cameras, so they're filmed here through GStreamer's
// droidcamsrc (gst-droid, what Jolla's own camera app uses), and each frame
// goes to the core as Android's do: miscord_camera_frame() in the bridge
// library, which feeds calls and the QR reader alike.
//
// "list" gives [{id, name}]; "start" (an id, or null for the front camera)
// films, or errors with why not; "stop" stops.
#pragma once

#include <dlfcn.h>
#include <gst/app/gstappsink.h>
#include <gst/gst.h>
#include <gst/video/video.h>

#include <QByteArray>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QString>
#include <QtGlobal>

#include <atomic>
#include <mutex>

class Cameras {
 public:
  // The bridge library the app loaded, for its miscord_camera_frame().
  explicit Cameras(const QByteArray& bridgeLibrary) : library_(bridgeLibrary) {}
  ~Cameras() { stop(); }

  // A method call's JSON reply: [result], or [code, message, details].
  QByteArray onMessage(const QJsonObject& call) {
    const QString method = call["method"].toString();
    if (method == "list") {
      QJsonArray list;
      // droidcamsrc's camera-device: 0 is the back camera, 1 the front, on
      // every Sailfish phone; a third, if any, isn't offered.
      list.append(QJsonObject{{"id", "1"}, {"name", "Front camera"}});
      list.append(QJsonObject{{"id", "0"}, {"name", "Back camera"}});
      return reply(list);
    }
    if (method == "start") {
      const QJsonValue id = call["args"];
      const QString why = start(id.isString() ? id.toString().toInt() : 1);
      if (!why.isEmpty()) return error("none", why);
      return reply(QJsonValue::Null);
    }
    if (method == "stop") {
      stop();
      return reply(QJsonValue::Null);
    }
    return QByteArray();
  }

 private:
  using Push = void (*)(uint32_t width, uint32_t height, const uint8_t* y, size_t yLen, size_t yStride,
                        const uint8_t* u, size_t uLen, const uint8_t* v, size_t vLen, size_t uvStride,
                        size_t uvPixelStride, uint32_t rotation);

  static QByteArray reply(const QJsonValue& v) {
    QJsonArray a;
    a.append(v);
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
  }

  static QByteArray error(const QString& code, const QString& message) {
    QJsonArray a{code, message, QJsonValue::Null};
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
  }

  QString start(int device) {
    stop();
    if (!push_) {
      void* lib = dlopen(library_.constData(), RTLD_NOW | RTLD_NOLOAD);
      if (!lib) lib = dlopen(library_.constData(), RTLD_NOW);
      if (lib) push_ = reinterpret_cast<Push>(dlsym(lib, "miscord_camera_frame"));
      if (!push_) {
        qWarning("camera: no miscord_camera_frame in %s", library_.constData());
        return QStringLiteral("This Miscord can't hand its camera to calls");
      }
    }
    if (!gst_is_initialized()) gst_init(nullptr, nullptr);
    if (!gst_element_factory_find("droidcamsrc")) {
      qWarning("camera: no droidcamsrc (gstreamer1.0-droid)");
      return QStringLiteral("The phone's camera isn't there for apps (gstreamer1.0-droid)");
    }
    // Video mode (2) at a call's size. The phone's own preview format comes
    // first (NV21 on most), then what a converter makes of it.
    const char* tries[] = {
        "droidcamsrc name=src camera-device=%d mode=2 ! video/x-raw,format=NV21,width=1280,height=720 ! "
        "appsink name=sink max-buffers=2 drop=true sync=false",
        "droidcamsrc name=src camera-device=%d mode=2 ! video/x-raw,format=NV21 ! "
        "appsink name=sink max-buffers=2 drop=true sync=false",
        "droidcamsrc name=src camera-device=%d mode=2 ! video/x-raw,format=YV12 ! "
        "appsink name=sink max-buffers=2 drop=true sync=false",
        "droidcamsrc name=src camera-device=%d mode=2 ! videoconvert ! video/x-raw,format=I420 ! "
        "appsink name=sink max-buffers=2 drop=true sync=false",
    };
    for (const char* pattern : tries) {
      const QByteArray description = QString::asprintf(pattern, device).toUtf8();
      GError* err = nullptr;
      GstElement* pipeline = gst_parse_launch(description.constData(), &err);
      if (!pipeline || err) {
        qWarning("camera: %s: %s", description.constData(), err ? err->message : "no pipeline");
        if (err) g_error_free(err);
        if (pipeline) gst_object_unref(pipeline);
        continue;
      }
      GstElement* sink = gst_bin_get_by_name(GST_BIN(pipeline), "sink");
      GstAppSinkCallbacks callbacks{};
      callbacks.new_sample = &Cameras::onSample;
      gst_app_sink_set_callbacks(GST_APP_SINK(sink), &callbacks, this, nullptr);
      gst_object_unref(sink);
      rotation_ = sensorOrientation(pipeline, device);
      frames_ = 0;
      if (gst_element_set_state(pipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE ||
          gst_element_get_state(pipeline, nullptr, nullptr, 5 * GST_SECOND) == GST_STATE_CHANGE_FAILURE) {
        qWarning("camera: %s wouldn't play", description.constData());
        gst_element_set_state(pipeline, GST_STATE_NULL);
        gst_object_unref(pipeline);
        continue;
      }
      qWarning("camera: filming with %s, turned %u degrees", description.constData(), rotation_.load());
      std::lock_guard<std::mutex> lock(mutex_);
      pipeline_ = pipeline;
      return QString();
    }
    return QStringLiteral("The camera wouldn't start");
  }

  void stop() {
    GstElement* pipeline;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      pipeline = pipeline_;
      pipeline_ = nullptr;
    }
    if (!pipeline) return;
    gst_element_set_state(pipeline, GST_STATE_NULL);
    gst_object_unref(pipeline);
    qWarning("camera: stopped after %u frames", frames_.load());
  }

  // Clockwise degrees the sensor is turned from the phone held upright: from
  // droidcamsrc where it says, else the usual (front 270, back 90).
  static unsigned sensorOrientation(GstElement* pipeline, int device) {
    unsigned degrees = device == 1 ? 270 : 90;
    GstElement* src = gst_bin_get_by_name(GST_BIN(pipeline), "src");
    if (!src) return degrees;
    if (g_object_class_find_property(G_OBJECT_GET_CLASS(src), "sensor-orientation")) {
      gint value = -1;
      g_object_get(src, "sensor-orientation", &value, nullptr);
      if (value >= 0) degrees = static_cast<unsigned>(value) % 360;
    }
    gst_object_unref(src);
    return degrees;
  }

  // On GStreamer's streaming thread: a frame, to the core.
  static GstFlowReturn onSample(GstAppSink* sink, gpointer data) {
    auto* self = static_cast<Cameras*>(data);
    GstSample* sample = gst_app_sink_pull_sample(sink);
    if (!sample) return GST_FLOW_OK;
    GstVideoInfo info;
    GstBuffer* buffer = gst_sample_get_buffer(sample);
    GstVideoFrame frame;
    if (buffer && gst_video_info_from_caps(&info, gst_sample_get_caps(sample)) &&
        gst_video_frame_map(&frame, &info, buffer, GST_MAP_READ)) {
      self->send(frame);
      gst_video_frame_unmap(&frame);
    }
    gst_sample_unref(sample);
    return GST_FLOW_OK;
  }

  void send(const GstVideoFrame& f) {
    const GstVideoFormat format = GST_VIDEO_FRAME_FORMAT(&f);
    const uint32_t w = GST_VIDEO_FRAME_WIDTH(&f), h = GST_VIDEO_FRAME_HEIGHT(&f);
    const auto* y = static_cast<const uint8_t*>(GST_VIDEO_FRAME_PLANE_DATA(&f, 0));
    const size_t yStride = GST_VIDEO_FRAME_PLANE_STRIDE(&f, 0);
    const size_t yLen = yStride * h;
    const size_t ch = (h + 1) / 2;
    if (frames_++ == 0) qWarning("camera: first frame %ux%u %s", w, h, gst_video_format_to_string(format));
    if (format == GST_VIDEO_FORMAT_NV21 || format == GST_VIDEO_FORMAT_NV12) {
      // One plane of interleaved chroma: V then U in NV21, U then V in NV12.
      const auto* uv = static_cast<const uint8_t*>(GST_VIDEO_FRAME_PLANE_DATA(&f, 1));
      const size_t stride = GST_VIDEO_FRAME_PLANE_STRIDE(&f, 1);
      const size_t len = stride * ch;
      const bool vFirst = format == GST_VIDEO_FORMAT_NV21;
      const uint8_t* u = vFirst ? uv + 1 : uv;
      const uint8_t* v = vFirst ? uv : uv + 1;
      push_(w, h, y, yLen, yStride, u, len - 1, v, len - 1, stride, 2, rotation_);
    } else if (format == GST_VIDEO_FORMAT_I420 || format == GST_VIDEO_FORMAT_YV12) {
      // GstVideoFrame's planes are Y, U, V for both.
      const auto* u = static_cast<const uint8_t*>(GST_VIDEO_FRAME_PLANE_DATA(&f, 1));
      const auto* v = static_cast<const uint8_t*>(GST_VIDEO_FRAME_PLANE_DATA(&f, 2));
      const size_t stride = GST_VIDEO_FRAME_PLANE_STRIDE(&f, 1);
      push_(w, h, y, yLen, yStride, u, stride * ch, v, stride * ch, stride, 1, rotation_);
    }
  }

  const QByteArray library_;
  Push push_ = nullptr;
  std::mutex mutex_;
  GstElement* pipeline_ = nullptr;
  std::atomic<unsigned> rotation_{0};
  std::atomic<unsigned> frames_{0};
};
