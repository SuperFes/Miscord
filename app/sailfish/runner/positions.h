// Where the phone is, for Miscord on Sailfish ("miscord/location", JSON
// codec), from Qt Positioning (Sailfish's GPS and network positioning, as
// the user has them turned on in Settings → Location).
//
// "current" answers {latitude, longitude, accuracy} once, or errors;
// "watch" sends Dart "position" with each new one until "unwatch". The
// runner keeps running out of sight, so a live share goes on.
#pragma once

#include <QByteArray>
#include <QGeoPositionInfo>
#include <QGeoPositionInfoSource>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>

#include <functional>
#include <vector>

class Positions : public QObject {
 public:
  using Reply = std::function<void(const QByteArray&)>;

  // `toDart`: sends a JSON method call over miscord/location.
  explicit Positions(std::function<void(const QByteArray&)> toDart) : toDart_(std::move(toDart)) {}

  // A method call; answers through `reply`, now or once there's a position.
  void onMessage(const QJsonObject& call, const Reply& reply) {
    const QString method = call["method"].toString();
    if (method == "current") {
      if (!source()) return reply(error("off", "Location is turned off. Turn it on in Settings → Location."));
      waiting_.push_back(reply);
      if (waiting_.size() == 1) source_->requestUpdate(30000);
    } else if (method == "watch") {
      if (!source()) return reply(error("off", "Location is turned off. Turn it on in Settings → Location."));
      watching_ = true;
      source_->setUpdateInterval(10000);
      source_->startUpdates();
      reply(success(QJsonValue::Null));
    } else if (method == "unwatch") {
      watching_ = false;
      if (source_) source_->stopUpdates();
      reply(success(QJsonValue::Null));
    } else {
      reply(QByteArray());
    }
  }

 private:
  static QByteArray success(const QJsonValue& v) {
    QJsonArray a;
    a.append(v);
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
  }

  static QByteArray error(const QString& code, const QString& message) {
    QJsonArray a{code, message, QJsonValue::Null};
    return QJsonDocument(a).toJson(QJsonDocument::Compact);
  }

  static QJsonObject of(const QGeoPositionInfo& info) {
    const QGeoCoordinate c = info.coordinate();
    QJsonObject o{{"latitude", c.latitude()}, {"longitude", c.longitude()}};
    o["accuracy"] = info.hasAttribute(QGeoPositionInfo::HorizontalAccuracy)
                        ? QJsonValue(info.attribute(QGeoPositionInfo::HorizontalAccuracy))
                        : QJsonValue::Null;
    return o;
  }

  QGeoPositionInfoSource* source() {
    if (source_) return source_;
    source_ = QGeoPositionInfoSource::createDefaultSource(this);
    if (!source_) {
      qWarning("location: no position source");
      return nullptr;
    }
    qWarning("location: %s", qPrintable(source_->sourceName()));
    connect(source_, &QGeoPositionInfoSource::positionUpdated, this, [this](const QGeoPositionInfo& info) {
      if (!info.isValid()) return;
      const QJsonObject at = of(info);
      for (const Reply& r : waiting_) r(success(at));
      waiting_.clear();
      if (watching_) toDart_(QJsonDocument(QJsonObject{{"method", "position"}, {"args", at}}).toJson(QJsonDocument::Compact));
    });
    connect(source_, &QGeoPositionInfoSource::updateTimeout, this, [this] {
      for (const Reply& r : waiting_) {
        r(error("none", "The phone couldn't tell where it is. Try again outside or by a window."));
      }
      waiting_.clear();
    });
    connect(source_, static_cast<void (QGeoPositionInfoSource::*)(QGeoPositionInfoSource::Error)>(
                         &QGeoPositionInfoSource::error),
            this, [this](QGeoPositionInfoSource::Error e) {
              qWarning("location: error %d", static_cast<int>(e));
              const QString why = e == QGeoPositionInfoSource::AccessError
                                      ? QStringLiteral("Miscord isn't allowed to know where you are.")
                                      : QStringLiteral("Location is turned off. Turn it on in Settings → Location.");
              for (const Reply& r : waiting_) r(error("denied", why));
              waiting_.clear();
            });
    return source_;
  }

  std::function<void(const QByteArray&)> toDart_;
  QGeoPositionInfoSource* source_ = nullptr;
  std::vector<Reply> waiting_;
  bool watching_ = false;
};
