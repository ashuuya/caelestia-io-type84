// SPDX-License-Identifier: GPL-3.0-or-later

#include "ProtocolIds.h"

namespace proto {
namespace {

quint16 le16(const QByteArray &data, int offset)
{
    return static_cast<quint16>(static_cast<quint8>(data[offset]))
        | static_cast<quint16>(static_cast<quint8>(data[offset + 1])) << 8;
}

int byteAt(const QByteArray &data, int offset)
{
    return static_cast<quint8>(data[offset]);
}

} // namespace

bool parseDeviceInfo(const QByteArray &payload, DeviceInfo &out)
{
    if (payload.size() < 48)
        return false;

    out.vid = le16(payload, 4);
    out.pid = le16(payload, 6);
    // Minor is packed BCD in byte 8, major is a plain byte in byte 9.
    const int minor = (byteAt(payload, 8) & 0x0F) + ((byteAt(payload, 8) >> 4) & 0x0F) * 10;
    out.firmware = QStringLiteral("%1.%2").arg(byteAt(payload, 9)).arg(minor, 2, 10, QLatin1Char('0'));
    out.manufacturer = le16(payload, 12);
    out.product = le16(payload, 14);
    out.workMode = byteAt(payload, 16);
    out.battery = qBound(0, byteAt(payload, 17), 100);
    out.charging = byteAt(payload, 18) != 0;
    out.profile = byteAt(payload, 19);
    out.axisInfo = le16(payload, 20);
    out.rtPrecision = byteAt(payload, 29);
    out.frameVersion = byteAt(payload, 30);
    out.lightingVersion = byteAt(payload, 31);
    return true;
}

QJsonObject toJson(const DeviceInfo &info)
{
    return {
        {QStringLiteral("vid"), info.vid},
        {QStringLiteral("pid"), info.pid},
        {QStringLiteral("pidHex"), QStringLiteral("%1").arg(info.pid, 4, 16, QLatin1Char('0'))},
        {QStringLiteral("firmware"), info.firmware},
        {QStringLiteral("manufacturer"), info.manufacturer},
        {QStringLiteral("product"), info.product},
        {QStringLiteral("workMode"), info.workMode},
        {QStringLiteral("battery"), info.battery},
        {QStringLiteral("charging"), info.charging},
        {QStringLiteral("profile"), info.profile},
        {QStringLiteral("axisInfo"), info.axisInfo},
        {QStringLiteral("rtPrecision"), info.rtPrecision},
        {QStringLiteral("frameVersion"), info.frameVersion},
        {QStringLiteral("lightingVersion"), info.lightingVersion},
    };
}

bool parseGameMode(const QByteArray &payload, GameMode &out)
{
    if (payload.size() < 56)
        return false;

    out.raw = payload;
    out.gameMode = byteAt(payload, 1) != 0;
    out.fnSwitch = byteAt(payload, 2) != 0;
    out.sleepMinutes = qBound(0, byteAt(payload, 3), 60);
    out.keyDelay = qBound(0, byteAt(payload, 4), 20);
    out.reportRateCode = qBound(0, byteAt(payload, 5), 6);
    out.systemMode = byteAt(payload, 6) == 1 ? 1 : 0;
    out.tftDisplayTime = byteAt(payload, 7);
    out.topDeadzone = qBound(0.0, byteAt(payload, 8) / 100.0, 1.0);
    out.bottomDeadzone = qBound(0.0, byteAt(payload, 9) / 100.0, 1.0);
    out.stability = byteAt(payload, 11);
    out.autoCalibration = byteAt(payload, 14) != 0;
    out.singleKeyWakeup = byteAt(payload, 15) != 0;
    out.pushButtonMode = byteAt(payload, 16);
    return true;
}

bool applyGamePatch(const QJsonObject &patch, GameMode &game, QString *error)
{
    if (game.raw.size() < 56)
        game.raw = QByteArray(56, '\0');

    auto setByte = [&game](int offset, int value) {
        game.raw[offset] = static_cast<char>(qBound(0, value, 255));
    };
    auto boolean = [&patch, &setByte](const char *key, int offset) {
        if (!patch.contains(QLatin1String(key)))
            return;
        setByte(offset, patch.value(QLatin1String(key)).toBool() ? 1 : 0);
    };
    auto bounded = [&patch, &setByte](const char *key, int offset, int low, int high) {
        if (!patch.contains(QLatin1String(key)))
            return;
        setByte(offset, qBound(low, patch.value(QLatin1String(key)).toInt(), high));
    };

    boolean("gameMode", 1);
    boolean("fnSwitch", 2);
    bounded("sleepMinutes", 3, 0, 60);
    bounded("keyDelay", 4, 0, 20);
    bounded("reportRateCode", 5, 0, 6);
    bounded("systemMode", 6, 0, 1);
    bounded("tftDisplayTime", 7, 0, 255);
    if (patch.contains(QStringLiteral("topDeadzone"))) {
        const double value = qBound(0.0, patch.value(QStringLiteral("topDeadzone")).toDouble(), 1.0);
        setByte(8, qRound(value * 100.0));
    }
    if (patch.contains(QStringLiteral("bottomDeadzone"))) {
        const double value = qBound(0.0, patch.value(QStringLiteral("bottomDeadzone")).toDouble(), 1.0);
        setByte(9, qRound(value * 100.0));
    }
    if (patch.contains(QStringLiteral("stability"))) {
        const QJsonValue value = patch.value(QStringLiteral("stability"));
        setByte(11, value.isBool() ? (value.toBool() ? 1 : 0) : qBound(0, value.toInt(), 255));
    }
    boolean("autoCalibration", 14);
    boolean("singleKeyWakeup", 15);
    bounded("pushButtonMode", 16, 0, 255);

    GameMode parsed;
    if (!parseGameMode(game.raw, parsed)) {
        if (error)
            *error = QStringLiteral("invalid game mode payload");
        return false;
    }
    parsed.raw = game.raw;
    game = parsed;
    return true;
}

QJsonObject toJson(const GameMode &game)
{
    return {
        {QStringLiteral("gameMode"), game.gameMode},
        {QStringLiteral("fnSwitch"), game.fnSwitch},
        {QStringLiteral("sleepMinutes"), game.sleepMinutes},
        {QStringLiteral("keyDelay"), game.keyDelay},
        {QStringLiteral("reportRateCode"), game.reportRateCode},
        {QStringLiteral("reportRateHz"), reportRateHz(game.reportRateCode)},
        {QStringLiteral("systemMode"), game.systemMode},
        {QStringLiteral("tftDisplayTime"), game.tftDisplayTime},
        {QStringLiteral("topDeadzone"), game.topDeadzone},
        {QStringLiteral("bottomDeadzone"), game.bottomDeadzone},
        {QStringLiteral("stability"), game.stability},
        {QStringLiteral("autoCalibration"), game.autoCalibration},
        {QStringLiteral("singleKeyWakeup"), game.singleKeyWakeup},
        {QStringLiteral("pushButtonMode"), game.pushButtonMode},
    };
}

int reportRateHz(int code)
{
    static const int rates[] = {125, 250, 500, 1000, 2000, 4000, 8000};
    if (code < 0 || code >= static_cast<int>(sizeof(rates) / sizeof(rates[0])))
        return 0;
    return rates[code];
}

} // namespace proto
