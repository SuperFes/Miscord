// A call's sound, for Miscord on Sailfish ("miscord/call", JSON codec).
//
// Sailfish's sound policy sorts every stream into a group, and Miscord's
// own matches none of its rules, so a call played as other media does:
// not as a call, other apps' sound over it. The way an app says it's in
// a call is a resource set of the "ipcall" class from the resource
// manager, which then tells the policy to put our streams named "Call"
// (core/…/audio_devices.rs) in the ipcall group, and our microphone with
// them. "started" asks for it, "ended" lets it go.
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
    set_ = new ResourcePolicy::ResourceSet("ipcall", this);
    auto* playing = new ResourcePolicy::AudioResource("ipcall");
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
    set_->acquire();
  }

  void release() {
    if (!set_) return;
    set_->release();
    set_->deleteLater();
    set_ = nullptr;
  }

  ResourcePolicy::ResourceSet* set_ = nullptr;
};
