// SPDX-License-Identifier: GPL-3.0-or-later
//
// Wire constants and payload layouts for the IO Type 84 Magnetic Pro.
// Mirrors docs/reference/io-type84/io_type84/protocol.py; the daemon is the
// only component that talks to the device.

#pragma once

#include <QByteArray>
#include <QJsonObject>
#include <QString>
#include <QtGlobal>

namespace proto {

constexpr quint16 VendorId = 0x0C45;
constexpr quint16 PidDongle = 0xFEFE;
constexpr quint16 PidWiredA = 0x80D6;
constexpr quint16 PidWiredB = 0x80D9;

constexpr int ChunkSize = 24;
constexpr int PacketSize = 32;
constexpr int TransactionTimeoutMs = 650;

enum Cmd : quint8 {
    Reset = 0x0F,
    GetInfo = 0x10,
    GetGame = 0x11,
    GetKey = 0x12,
    GetLed = 0x13,
    GetCustomLed = 0x14,
    GetMacro = 0x15,
    GetFn = 0x16,
    GetRt = 0x17,
    GetDks = 0x18,
    GetDefaultFn = 0x1C,
    GetDefaultKey = 0x1F,
    SetGame = 0x21,
    SetKey = 0x22,
    SetLed = 0x23,
    SetCustomLed = 0x24,
    SetMacro = 0x25,
    SetFn = 0x26,
    SetRt = 0x27,
    SetDks = 0x28,
    SetLedSyncUsb = 0x32,
    SendMusicData = 0x35,
    ClearLedData = 0x36,
    CalibrationOn = 0x64,
    CalibrationOff = 0x65,
    SimulationOn = 0x66,
    SimulationOff = 0x67,
    CalibrationV2On = 0x69,
    CalibrationV2Off = 0x6A,
    Notification = 0xFC,
};

struct DeviceInfo {
    quint16 vid = 0;
    quint16 pid = 0;
    QString firmware;
    quint16 manufacturer = 0;
    quint16 product = 0;
    int workMode = 0;
    int battery = -1;
    int profile = 0;
    int rtPrecision = 0;
    bool charging = false;
    quint16 axisInfo = 0;
    int frameVersion = 0;
    int lightingVersion = 0;
};

bool parseDeviceInfo(const QByteArray &payload, DeviceInfo &out);
QJsonObject toJson(const DeviceInfo &info);

struct GameMode {
    QByteArray raw;
    bool gameMode = false;
    bool fnSwitch = false;
    int sleepMinutes = 0;
    int keyDelay = 0;
    int reportRateCode = 0;
    int systemMode = 0;
    int tftDisplayTime = 0;
    double topDeadzone = 0.0;
    double bottomDeadzone = 0.0;
    int stability = 0;
    bool autoCalibration = false;
    bool singleKeyWakeup = false;
    int pushButtonMode = 0;
};

bool parseGameMode(const QByteArray &payload, GameMode &out);
bool applyGamePatch(const QJsonObject &patch, GameMode &game, QString *error);
QJsonObject toJson(const GameMode &game);
int reportRateHz(int code);

} // namespace proto
