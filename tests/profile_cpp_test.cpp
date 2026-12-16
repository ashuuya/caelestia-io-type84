// SPDX-License-Identifier: GPL-3.0-or-later
//
// C++ profile store converter used by the CLI and tray.

#include "ProfileFormat.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>

#include <cstdio>

namespace {

QString hex(const QByteArray &bytes)
{
    return QString::fromLatin1(bytes.toHex());
}

QByteArray block(int size, const QList<QPair<int, int>> &writes)
{
    QByteArray out(size, '\0');
    for (const auto &item : writes)
        out[item.first] = static_cast<char>(item.second);
    return out;
}

} // namespace

int main(int argc, char *argv[])
{
    QTemporaryDir temp;
    if (!temp.isValid())
        return 2;
    qputenv("HOME", temp.path().toUtf8());
    qputenv("XDG_CONFIG_HOME", (temp.path() + QStringLiteral("/config")).toUtf8());
    QCoreApplication app(argc, argv);

    const QString legacyDir = temp.path() + QStringLiteral("/config/io-type84");
    QDir().mkpath(legacyDir);
    QByteArray raw(56, '\0');
    raw[1] = 1; raw[2] = 1; raw[3] = 5; raw[4] = 7; raw[5] = 4; raw[6] = 1;
    raw[8] = 12; raw[9] = 34; raw[11] = 2; raw[14] = 1; raw[16] = 3;
    const QJsonObject oldGame {
        {QStringLiteral("raw_hex"), hex(raw)},
        {QStringLiteral("win_lock"), true},
        {QStringLiteral("fn_switch"), true},
        {QStringLiteral("sleep_minutes"), 5},
        {QStringLiteral("report_rate_code"), 4},
        {QStringLiteral("mac_mode"), true},
        {QStringLiteral("top_deadzone_mm"), 0.12},
        {QStringLiteral("bottom_deadzone_mm"), 0.34},
        {QStringLiteral("stability_mode"), true},
        {QStringLiteral("auto_calibration"), true},
        {QStringLiteral("single_key_wakeup"), false},
    };
    const QJsonObject oldLed {
        {QStringLiteral("mode"), 11}, {QStringLiteral("rgb"), QJsonArray {1, 2, 3}},
        {QStringLiteral("rgb2"), QJsonArray {4, 5, 6}}, {QStringLiteral("color_mode"), 1},
        {QStringLiteral("brightness"), 5}, {QStringLiteral("speed"), 4},
        {QStringLiteral("direction"), 1}, {QStringLiteral("effect_mode_type"), 2},
    };
    QByteArray custom(512, '\0');
    custom[3 * 4] = 3; custom[3 * 4 + 1] = 10; custom[3 * 4 + 2] = 20; custom[3 * 4 + 3] = 30;
    QByteArray keys(512, '\0');
    keys[4] = 2; keys[6] = 41;
    QByteArray rt(1024, '\0');
    rt[0] = 1; rt[1] = 3; rt[2] = 0x10; rt[3] = 0x27; rt[4] = 0xe8; rt[5] = 0x03; rt[6] = 0xf4; rt[7] = 0x01;
    QByteArray dks(1024, '\0');
    dks[0] = 8; dks[1] = 26; dks[2] = 26; dks[3] = 8;
    dks[5] = 4; dks[7] = 5; dks[9] = 6; dks[11] = 7;
    dks[28] = 0x21; // slot 1 stage 0: action0 tap, action1 hold
    const QJsonObject snapshot {
        {QStringLiteral("schema"), QStringLiteral("io-type84-profile-v1")},
        {QStringLiteral("saved_at"), QStringLiteral("2026-11-05T18:21:44")},
        {QStringLiteral("fw_version"), QStringLiteral("1.15")},
        {QStringLiteral("rt_precision"), 2},
        {QStringLiteral("game_mode"), oldGame},
        {QStringLiteral("led_effect"), oldLed},
        {QStringLiteral("custom_led_hex"), hex(custom)},
        {QStringLiteral("keys_base_hex"), hex(keys)},
        {QStringLiteral("keys_fn_hex"), hex(keys)},
        {QStringLiteral("axis_rt_hex"), hex(rt)},
        {QStringLiteral("dks_hex"), hex(dks)},
        {QStringLiteral("macros"), QJsonArray {QJsonObject {
            {QStringLiteral("macro_id"), 2}, {QStringLiteral("name"), QStringLiteral("Combo")},
            {QStringLiteral("steps"), QJsonArray {QJsonObject {
                {QStringLiteral("key_code"), 4}, {QStringLiteral("is_press"), true},
                {QStringLiteral("is_mouse"), false}, {QStringLiteral("delay_ms"), 30},
            }}},
        }}},
    };
    const QJsonObject oldStore {
        {QStringLiteral("active_profile"), 1},
        {QStringLiteral("profile_names"), QJsonArray {QStringLiteral("Apex"), QStringLiteral("Profile 2"), QString(), QString()}},
        {QStringLiteral("macro_names"), QJsonObject {{QStringLiteral("2"), QStringLiteral("Combo")}}},
        {QStringLiteral("profiles"), QJsonArray {snapshot, QJsonValue(QJsonValue::Null), QJsonValue(QJsonValue::Null), QJsonValue(QJsonValue::Null)}},
    };
    QFile legacy(legacyDir + QStringLiteral("/profiles.json"));
    if (!legacy.open(QIODevice::WriteOnly))
        return 2;
    legacy.write(QJsonDocument(oldStore).toJson());
    legacy.close();

    QJsonObject store;
    QString error;
    if (!profiles::loadStore(&store, &error)) {
        std::fprintf(stderr, "loadStore: %s\n", qPrintable(error));
        return 1;
    }
    const QJsonArray profiles = store.value(QStringLiteral("profiles")).toArray();
    const QJsonObject slot = profiles.at(0).toObject();
    const QJsonObject game = slot.value(QStringLiteral("game")).toObject();
    const QJsonObject led = slot.value(QStringLiteral("led")).toObject();
    const QJsonObject rt0 = slot.value(QStringLiteral("rt")).toArray().at(0).toObject();
    const QJsonObject dks1 = slot.value(QStringLiteral("dks")).toArray().at(1).toObject();
    const QJsonObject macro = slot.value(QStringLiteral("macros")).toArray().at(0).toObject();
    bool ok = store.value(QStringLiteral("active")).toInt() == 1
        && store.value(QStringLiteral("names")).toArray().at(0).toString() == QStringLiteral("Apex")
        && store.value(QStringLiteral("macroNames")).toObject().value(QStringLiteral("2")).toString() == QStringLiteral("Combo")
        && slot.value(QStringLiteral("schema")).toString() == profiles::newSchema()
        && game.value(QStringLiteral("keyDelay")).toInt() == 7
        && game.value(QStringLiteral("tftDisplayTime")).toInt() == 0
        && game.value(QStringLiteral("pushButtonMode")).toInt() == 3
        && led.value(QStringLiteral("colorMode")).toInt() == 1
        && slot.value(QStringLiteral("customLed")).toArray().at(3).toArray().at(0).toInt() == 10
        && slot.value(QStringLiteral("keysBase")).toArray().at(1).toArray().at(2).toInt() == 41
        && rt0.value(QStringLiteral("trigger")).toDouble() == 10.0
        && rt0.value(QStringLiteral("pressRt")).toDouble() == 1.0
        && rt0.value(QStringLiteral("releaseRt")).toDouble() == 0.5
        && dks1.value(QStringLiteral("stages")).toArray().at(0).toArray().at(0).toString() == QStringLiteral("tap")
        && dks1.value(QStringLiteral("stages")).toArray().at(0).toArray().at(1).toString() == QStringLiteral("hold")
        && macro.value(QStringLiteral("steps")).toArray().at(0).toObject().value(QStringLiteral("delay")).toInt() == 30;
    // New profiles.json was written and reads back cleanly.
    QJsonObject again;
    if (!ok || !profiles::loadStore(&again, &error)
        || again.value(QStringLiteral("profiles")).toArray().at(0).toObject().value(QStringLiteral("schema")).toString() != profiles::newSchema()) {
        std::fprintf(stderr, "profile C++ conversion failed %s\n", qPrintable(error));
        return 1;
    }
    if (argc > 1 && QString::fromLocal8Bit(argv[1]) == QLatin1String("--json"))
        std::printf("%s", QJsonDocument(store).toJson(QJsonDocument::Compact).constData());
    else
        std::printf("profile cpp tests: ok\n");
    return 0;
}
