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

class CallAudio : public QObject {
 public:
  QByteArray onMessage(const QJsonObject& call) {
    const QString method = call["method"].toString();
    if (method == "started") {
      qInfo("call sound: in a call, asking for it to be routed as one");
      acquire();
      return success();
    }
    if (method == "ended") {
      release();
      return success();
    }
    // Ringing has the core's own ringtone; the rest is Android's.
    if (method == "ring" || method == "show" || method == "pictureInPicture") return success();
    return QByteArray();
  }

  ~CallAudio() override { release(); }

 private:
  static QByteArray success() {
    QJsonArray a;
    a.append(QJsonValue::Null);
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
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
  }

  static constexpr const char* kClass = "aliencall";
  ResourcePolicy::ResourceSet* set_ = nullptr;
};
