// A call's sound, for Miscord on Sailfish ("miscord/call", JSON codec).
//
// Sailfish's sound policy sorts every stream into a group, and Miscord's
// own matches none of its rules, so a call played as other media does:
// not as a call, other apps' sound over it. The way an app says it's in
// a call is a resource set from the resource manager (ohm), which then
// tells the policy to put our stream named "Call" (core/…/audio_devices.rs)
// in that class's group, and our microphone with it. Its rules
// (policy-settings-common's resource_classes.pl) have "call", kept for the
// phone's own calls by the Cellular credential, and "aliencall", for
// other apps' voice calls: earpiece routing, other sound held down. No
// "ipcall", whatever pulse's xpolicy.conf says. "started" asks for it,
// "ended" lets it go.
//
// The same rules put an aliencall on the loudspeaker while it also holds
// video playback (audio_route_rules.pl: earpieceforalien is no choice
// then), so that's the loudspeaker in the call's output picker: the
// runner tells Dart "outputs" (earpiece, loudspeaker) as Android does,
// and "chooseOutput" adds or drops the video resource.
#pragma once

#include <QByteArray>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QtGlobal>

#include <policy/audio-resource.h>
#include <policy/resource-set.h>

#include <unistd.h>

#include <functional>
#include <utility>

class CallAudio : public QObject {
 public:
  explicit CallAudio(std::function<void(const QByteArray&)> toDart) : toDart_(std::move(toDart)) {}

  QByteArray onMessage(const QJsonObject& call) {
    const QString method = call["method"].toString();
    if (method == "started") {
      qInfo("call sound: in a call, asking for it to be routed as one");
      acquire();
      tellOutputs();
      return success();
    }
    if (method == "ended") {
      release();
      return success();
    }
    if (method == "chooseOutput") {
      const bool speaker = call["args"].toString() == "speaker";
      if (speaker != speaker_) {
        speaker_ = speaker;
        qInfo("call sound: to the %s", speaker ? "loudspeaker" : "earpiece");
        if (set_) {
          if (speaker) {
            set_->addResource(ResourcePolicy::VideoPlaybackType);
          } else {
            set_->deleteResource(ResourcePolicy::VideoPlaybackType);
          }
          set_->update();
        }
      }
      tellOutputs();
      return success();
    }
    // Ringing has the core's own ringtone; the rest is Android's.
    if (method == "ring" || method == "show" || method == "pictureInPicture") return success();
    return QByteArray();
  }

  ~CallAudio() override {
    // The engine's gone by now.
    toDart_ = nullptr;
    release();
  }

 private:
  static QByteArray success() {
    QJsonArray a;
    a.append(QJsonValue::Null);
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
  }

  void tellOutputs() {
    QJsonArray outputs;
    for (const char* kind : {"earpiece", "speaker"}) {
      const bool on = (qstrcmp(kind, "speaker") == 0) == speaker_;
      outputs.append(QJsonObject{{"id", kind}, {"kind", kind}, {"playing", on}, {"chosen", on && speaker_}});
    }
    toDart_(QJsonDocument(QJsonObject{{"method", "outputs"}, {"args", outputs}}).toJson(QJsonDocument::Compact));
  }

  void acquire() {
    if (set_) return;
    set_ = new ResourcePolicy::ResourceSet(kClass, this);
    // Else a refusal is never told.
    set_->setAlwaysReply();
    auto* playing = new ResourcePolicy::AudioResource(kClass);
    playing->setProcessID(static_cast<quint32>(getpid()));
    playing->setStreamTag("media.name", "Call");
    set_->addResourceObject(playing);
    set_->addResource(ResourcePolicy::AudioRecorderType);
    if (speaker_) set_->addResource(ResourcePolicy::VideoPlaybackType);
    QObject::connect(set_, &ResourcePolicy::ResourceSet::resourcesGranted, this,
                     [] { qInfo("call sound: the policy has it as a call"); });
    QObject::connect(set_, &ResourcePolicy::ResourceSet::resourcesDenied, this,
                     [] { qWarning("call sound: the policy said no"); });
    QObject::connect(set_, &ResourcePolicy::ResourceSet::lostResources, this,
                     [] { qWarning("call sound: taken by something else"); });
    QObject::connect(set_, &ResourcePolicy::ResourceSet::managerIsUp, this,
                     [] { qInfo("call sound: the resource manager is there"); });
    QObject::connect(set_, &ResourcePolicy::ResourceSet::errorCallback, this,
                     [](quint32 code, const char* message) {
                       qWarning("call sound: resource error %u: %s", code, message ? message : "");
                     });
    const bool asked = set_->acquire();
    qInfo("call sound: asked the resource manager (%s)", asked ? "sent" : "couldn't send");
  }

  void release() {
    if (!set_) return;
    set_->release();
    set_->deleteLater();
    set_ = nullptr;
    // Each call starts at the earpiece.
    speaker_ = false;
    if (toDart_) {
      toDart_(QJsonDocument(QJsonObject{{"method", "outputs"}, {"args", QJsonArray()}}).toJson(QJsonDocument::Compact));
    }
  }

  static constexpr const char* kClass = "aliencall";
  ResourcePolicy::ResourceSet* set_ = nullptr;
  bool speaker_ = false;
  std::function<void(const QByteArray&)> toDart_;
};
