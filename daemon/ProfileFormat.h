// SPDX-License-Identifier: GPL-3.0-or-later
//
// Profile and backup storage for the daemon-side CLI/tray. The same on-disk
// format as QML ProfileStore; old Python snapshots are converted on read.

#pragma once

#include <QJsonObject>
#include <QString>

namespace profiles {

QString configDir();
QString newSchema();
QString oldSchema();

bool normalizeSnapshot(const QJsonObject &data, const QJsonObject &macroNames,
                       QJsonObject *out, QString *error);
bool convertProfileStore(const QJsonObject &data, QJsonObject *out, QString *error, bool *wasOld = nullptr);
bool loadStore(QJsonObject *store, QString *error);
bool saveStore(const QJsonObject &store, QString *error);

} // namespace profiles
