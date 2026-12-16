// SPDX-License-Identifier: GPL-3.0-or-later

#include "ProfileFormat.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>

#include <cmath>

namespace {

bool hexBytes(const QJsonValue &value, int expectedBytes, const QString &field,
              QByteArray *out, QString *error)
{
    const QString text = value.toString().trimmed();
    static const QRegularExpression valid(QStringLiteral("^[0-9a-fA-F]*$"));
    if (!value.isString() || text.size() != expectedBytes * 2 || !valid.match(text).hasMatch()) {
        if (error)
            *error = QStringLiteral("%1: expected %2 hex digits").arg(field).arg(expectedBytes * 2);
        return false;
    }
    *out = QByteArray::fromHex(text.toLatin1());
    return true;
}

double round3(double value)
{
    return std::round(value * 1000.0) / 1000.0;
}

QJsonArray decodeCustomLed(const QByteArray &bytes)
{
    QVector<QJsonArray> colors(128, QJsonArray {0, 0, 0});
    for (int i = 0; i < 128; ++i) {
        const int off = i * 4;
        const int ledId = static_cast<quint8>(bytes[off]);
        const int idx = (ledId < 128 && (ledId != 0 || i == 0)) ? ledId : i;
        colors[idx] = QJsonArray {static_cast<quint8>(bytes[off + 1]),
                                  static_cast<quint8>(bytes[off + 2]),
                                  static_cast<quint8>(bytes[off + 3])};
    }
    QJsonArray out;
    for (const QJsonArray &color : colors)
        out.append(color);
    return out;
}

QJsonArray decodeKeyMatrix(const QByteArray &bytes)
{
    QJsonArray rows;
    for (int slot = 0; slot < 128; ++slot) {
        const int off = slot * 4;
        rows.append(QJsonArray {static_cast<quint8>(bytes[off]),
                                static_cast<quint8>(bytes[off + 1]),
                                static_cast<quint8>(bytes[off + 2]),
                                static_cast<quint8>(bytes[off + 3])});
    }
    return rows;
}

QJsonArray decodeAxisRt(const QByteArray &bytes, int precision)
{
    const double rtScale = precision > 0 ? 1000.0 : 100.0;
    const double trigScale = precision == 2 ? 1000.0 : 100.0;
    QJsonArray entries;
    for (int slot = 0; slot < 128; ++slot) {
        const int off = slot * 8;
        const int flags = static_cast<quint8>(bytes[off + 1]);
        const int trigRaw = static_cast<quint8>(bytes[off + 2]) | (static_cast<quint8>(bytes[off + 3]) << 8);
        const int pressRaw = static_cast<quint8>(bytes[off + 4]) | (static_cast<quint8>(bytes[off + 5]) << 8);
        const int releaseRaw = static_cast<quint8>(bytes[off + 6]) | (static_cast<quint8>(bytes[off + 7]) << 8);
        entries.append(QJsonObject {
            {QStringLiteral("axisType"), static_cast<quint8>(bytes[off])},
            {QStringLiteral("wholeFast"), (flags & 0x01) != 0},
            {QStringLiteral("rampage"), (flags & 0x02) != 0},
            {QStringLiteral("trigger"), round3(trigRaw / trigScale)},
            {QStringLiteral("pressRt"), round3(pressRaw / rtScale)},
            {QStringLiteral("releaseRt"), round3(releaseRaw / rtScale)},
        });
    }
    return entries;
}

QJsonArray decodeDksTable(const QByteArray &bytes)
{
    QJsonArray entries;
    for (int slot = 0; slot < 64; ++slot) {
        const int off = slot * 16;
        QJsonArray actions;
        for (int i = 0; i < 4; ++i)
            actions.append(static_cast<quint8>(bytes[off + 5 + i * 2]));
        QJsonArray stages;
        for (int st = 0; st < 4; ++st) {
            const int bits = static_cast<quint8>(bytes[off + 12 + st]);
            QJsonArray row;
            for (int act = 0; act < 4; ++act) {
                const bool tap = (bits & (1 << act)) != 0;
                const bool hold = (bits & (1 << (act + 4))) != 0;
                row.append(hold ? QStringLiteral("hold") : tap ? QStringLiteral("tap") : QStringLiteral("off"));
            }
            stages.append(row);
        }
        const auto byte = [&bytes, off](int index) { return static_cast<quint8>(bytes[off + index]); };
        entries.append(QJsonObject {
            {QStringLiteral("make1"), byte(0) ? byte(0) / 10.0 : 0.8},
            {QStringLiteral("make2"), byte(1) ? byte(1) / 10.0 : 2.6},
            {QStringLiteral("break1"), byte(2) ? byte(2) / 10.0 : 2.6},
            {QStringLiteral("break2"), byte(3) ? byte(3) / 10.0 : 0.8},
            {QStringLiteral("actions"), actions},
            {QStringLiteral("stages"), stages},
        });
    }
    return entries;
}

QJsonObject convertGame(const QJsonObject &old)
{
    QByteArray raw;
    QString error;
    if (old.value(QStringLiteral("raw_hex")).isString())
        hexBytes(old.value(QStringLiteral("raw_hex")), 56, QStringLiteral("game_mode.raw_hex"), &raw, &error);
    const auto rawByte = [&raw](int index) {
        return raw.size() == 56 ? static_cast<quint8>(raw[index]) : 0;
    };
    return QJsonObject {
        {QStringLiteral("gameMode"), old.value(QStringLiteral("win_lock")).toBool()},
        {QStringLiteral("fnSwitch"), old.value(QStringLiteral("fn_switch")).toBool()},
        {QStringLiteral("sleepMinutes"), old.value(QStringLiteral("sleep_minutes")).toInt()},
        {QStringLiteral("keyDelay"), raw.size() == 56 ? rawByte(4) : old.value(QStringLiteral("key_delay")).toInt()},
        {QStringLiteral("reportRateCode"), old.value(QStringLiteral("report_rate_code")).toInt()},
        {QStringLiteral("systemMode"), old.value(QStringLiteral("mac_mode")).toBool() ? 1 : 0},
        {QStringLiteral("tftDisplayTime"), raw.size() == 56 ? rawByte(7) : 0},
        {QStringLiteral("topDeadzone"), old.value(QStringLiteral("top_deadzone_mm")).toDouble()},
        {QStringLiteral("bottomDeadzone"), old.value(QStringLiteral("bottom_deadzone_mm")).toDouble()},
        {QStringLiteral("stability"), old.value(QStringLiteral("stability_mode")).toBool() ? 1 : 0},
        {QStringLiteral("autoCalibration"), old.value(QStringLiteral("auto_calibration")).toBool()},
        {QStringLiteral("singleKeyWakeup"), old.value(QStringLiteral("single_key_wakeup")).toBool()},
        {QStringLiteral("pushButtonMode"), raw.size() == 56 ? rawByte(16) : 0},
    };
}

QJsonObject convertLed(const QJsonObject &old)
{
    const auto triplet = [&old](const char *key) {
        QJsonArray array = old.value(QLatin1String(key)).toArray();
        while (array.size() < 3)
            array.append(0);
        return QJsonArray {array.at(0).toInt(), array.at(1).toInt(), array.at(2).toInt()};
    };
    return QJsonObject {
        {QStringLiteral("mode"), old.value(QStringLiteral("mode")).toInt()},
        {QStringLiteral("rgb"), triplet("rgb")},
        {QStringLiteral("rgb2"), triplet("rgb2")},
        {QStringLiteral("colorMode"), old.value(QStringLiteral("color_mode")).toInt()},
        {QStringLiteral("brightness"), old.value(QStringLiteral("brightness")).toInt()},
        {QStringLiteral("speed"), old.value(QStringLiteral("speed")).toInt()},
        {QStringLiteral("direction"), old.value(QStringLiteral("direction")).toInt()},
        {QStringLiteral("effectModeType"), old.value(QStringLiteral("effect_mode_type")).toInt()},
    };
}

QJsonArray convertMacros(const QJsonArray &old, const QJsonObject &macroNames)
{
    QJsonArray out;
    for (const QJsonValue &value : old) {
        const QJsonObject item = value.toObject();
        const int id = item.contains(QStringLiteral("macro_id"))
            ? item.value(QStringLiteral("macro_id")).toInt()
            : item.value(QStringLiteral("id")).toInt();
        QString name = item.value(QStringLiteral("name")).toString();
        if (name.isEmpty())
            name = macroNames.value(QString::number(id)).toString();
        QJsonArray steps;
        for (const QJsonValue &stepValue : item.value(QStringLiteral("steps")).toArray()) {
            const QJsonObject step = stepValue.toObject();
            steps.append(QJsonObject {
                {QStringLiteral("code"), step.contains(QStringLiteral("key_code")) ? step.value(QStringLiteral("key_code")).toInt() : step.value(QStringLiteral("code")).toInt()},
                {QStringLiteral("press"), step.contains(QStringLiteral("is_press")) ? step.value(QStringLiteral("is_press")).toBool() : step.value(QStringLiteral("press")).toBool(true)},
                {QStringLiteral("mouse"), step.contains(QStringLiteral("is_mouse")) ? step.value(QStringLiteral("is_mouse")).toBool() : step.value(QStringLiteral("mouse")).toBool()},
                {QStringLiteral("delay"), step.contains(QStringLiteral("delay_ms")) ? step.value(QStringLiteral("delay_ms")).toInt() : step.value(QStringLiteral("delay")).toInt()},
            });
        }
        out.append(QJsonObject {
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), name},
            {QStringLiteral("steps"), steps},
        });
    }
    return out;
}

QJsonObject convertOldSnapshot(const QJsonObject &old, const QJsonObject &macroNames, QString *error)
{
    QJsonObject snapshot {
        {QStringLiteral("schema"), QStringLiteral("caelestia-io-type84-snapshot-v1")},
        {QStringLiteral("savedAt"), old.value(QStringLiteral("saved_at")).toString()},
        {QStringLiteral("fwVersion"), old.value(QStringLiteral("fw_version")).toString()},
        {QStringLiteral("rtPrecision"), old.value(QStringLiteral("rt_precision")).toInt()},
    };
    if (old.contains(QStringLiteral("game_mode")))
        snapshot.insert(QStringLiteral("game"), convertGame(old.value(QStringLiteral("game_mode")).toObject()));
    if (old.contains(QStringLiteral("led_effect")))
        snapshot.insert(QStringLiteral("led"), convertLed(old.value(QStringLiteral("led_effect")).toObject()));
    QByteArray bytes;
    const auto decode = [&](const char *field, int size, auto &&assign) {
        if (!old.contains(QLatin1String(field)))
            return true;
        if (!hexBytes(old.value(QLatin1String(field)), size, QLatin1String(field), &bytes, error))
            return false;
        assign(bytes);
        return true;
    };
    if (!decode("custom_led_hex", 512, [&snapshot](const QByteArray &b) { snapshot.insert(QStringLiteral("customLed"), decodeCustomLed(b)); }))
        return {};
    if (!decode("keys_base_hex", 512, [&snapshot](const QByteArray &b) { snapshot.insert(QStringLiteral("keysBase"), decodeKeyMatrix(b)); }))
        return {};
    if (!decode("keys_fn_hex", 512, [&snapshot](const QByteArray &b) { snapshot.insert(QStringLiteral("keysFn"), decodeKeyMatrix(b)); }))
        return {};
    if (!decode("axis_rt_hex", 1024, [&snapshot, &old](const QByteArray &b) {
            snapshot.insert(QStringLiteral("rt"), decodeAxisRt(b, old.value(QStringLiteral("rt_precision")).toInt()));
        }))
        return {};
    if (!decode("dks_hex", 1024, [&snapshot](const QByteArray &b) { snapshot.insert(QStringLiteral("dks"), decodeDksTable(b)); }))
        return {};
    if (old.contains(QStringLiteral("macros")))
        snapshot.insert(QStringLiteral("macros"), convertMacros(old.value(QStringLiteral("macros")).toArray(), macroNames));
    return snapshot;
}

} // namespace

namespace profiles {

QString configDir()
{
    return QStringLiteral("%1/caelestia-io-type84").arg(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
}

QString newSchema()
{
    return QStringLiteral("caelestia-io-type84-snapshot-v1");
}

QString oldSchema()
{
    return QStringLiteral("io-type84-profile-v1");
}

bool normalizeSnapshot(const QJsonObject &data, const QJsonObject &macroNames,
                       QJsonObject *out, QString *error)
{
    if (data.value(QStringLiteral("schema")).toString() == oldSchema()) {
        const QJsonObject converted = convertOldSnapshot(data, macroNames, error);
        if (converted.isEmpty())
            return false;
        *out = converted;
        return true;
    }
    if (data.value(QStringLiteral("schema")).toString() != newSchema()) {
        if (error)
            *error = QStringLiteral("unsupported schema: %1").arg(data.value(QStringLiteral("schema")).toString());
        return false;
    }
    *out = data;
    return true;
}

bool convertProfileStore(const QJsonObject &data, QJsonObject *out, QString *error, bool *wasOld)
{
    if (!data.isEmpty() && data.value(QStringLiteral("schema")).isString()
        && data.value(QStringLiteral("schema")).toString() != QStringLiteral("caelestia-io-type84-profiles-v1")
        && !data.contains(QStringLiteral("profiles"))) {
        if (error)
            *error = QStringLiteral("profile file is not an object");
        return false;
    }
    bool oldFound = data.contains(QStringLiteral("active_profile"));
    QJsonObject macroNames;
    const QJsonObject sourceMacros = data.contains(QStringLiteral("macro_names"))
        ? data.value(QStringLiteral("macro_names")).toObject()
        : data.value(QStringLiteral("macroNames")).toObject();
    for (auto it = sourceMacros.constBegin(); it != sourceMacros.constEnd(); ++it) {
        bool ok = false;
        const int id = it.key().toInt(&ok);
        macroNames.insert(ok ? QString::number(id) : it.key(), it.value().toString());
    }
    QJsonArray namesArray;
    const QJsonArray sourceNames = data.contains(QStringLiteral("profile_names"))
        ? data.value(QStringLiteral("profile_names")).toArray()
        : data.value(QStringLiteral("names")).toArray();
    for (int i = 0; i < 4; ++i)
        namesArray.append(i < sourceNames.size() ? sourceNames.at(i).toString() : QString());
    const QJsonArray sourceProfiles = data.value(QStringLiteral("profiles")).toArray();
    QJsonArray profilesArray;
    for (int i = 0; i < 4; ++i) {
        if (i >= sourceProfiles.size() || sourceProfiles.at(i).isNull()) {
            profilesArray.append(QJsonValue(QJsonValue::Null));
            continue;
        }
        const QJsonObject item = sourceProfiles.at(i).toObject();
        if (item.value(QStringLiteral("schema")).toString() == oldSchema())
            oldFound = true;
        QJsonObject normalized;
        if (!normalizeSnapshot(item, macroNames, &normalized, error))
            return false;
        profilesArray.append(normalized);
    }
    int active = data.contains(QStringLiteral("active_profile"))
        ? data.value(QStringLiteral("active_profile")).toInt()
        : data.value(QStringLiteral("active")).toInt();
    active = std::max(0, std::min(3, active));
    *out = QJsonObject {
        {QStringLiteral("schema"), QStringLiteral("caelestia-io-type84-profiles-v1")},
        {QStringLiteral("active"), active},
        {QStringLiteral("names"), namesArray},
        {QStringLiteral("macroNames"), macroNames},
        {QStringLiteral("profiles"), profilesArray},
    };
    if (wasOld)
        *wasOld = oldFound;
    return true;
}

bool saveStore(const QJsonObject &store, QString *error)
{
    const QString path = configDir() + QStringLiteral("/profiles.json");
    if (!QDir().mkpath(QFileInfo(path).absolutePath())) {
        if (error)
            *error = QStringLiteral("cannot create config directory");
        return false;
    }
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) {
        if (error)
            *error = QStringLiteral("cannot write %1").arg(path);
        return false;
    }
    file.write(QJsonDocument(store).toJson(QJsonDocument::Indented));
    if (!file.commit()) {
        if (error)
            *error = QStringLiteral("cannot commit %1").arg(path);
        return false;
    }
    return true;
}

bool loadStore(QJsonObject *store, QString *error)
{
    const QString path = configDir() + QStringLiteral("/profiles.json");
    const auto readFile = [](const QString &filePath, QJsonObject *data) {
        QFile file(filePath);
        if (!file.open(QIODevice::ReadOnly))
            return false;
        const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
        if (!document.isObject())
            return false;
        *data = document.object();
        return true;
    };
    QJsonObject data;
    bool needsSave = false;
    if (readFile(path, &data)) {
        bool wasOld = false;
        if (!convertProfileStore(data, store, error, &wasOld))
            return false;
        needsSave = wasOld;
    } else {
        const QString legacy = QStringLiteral("%1/io-type84/profiles.json")
            .arg(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
        if (readFile(legacy, &data)) {
            if (!convertProfileStore(data, store, error))
                return false;
            needsSave = true;
        } else {
            QJsonArray names;
            for (int i = 0; i < 4; ++i)
                names.append(QString());
            *store = QJsonObject {
                {QStringLiteral("schema"), QStringLiteral("caelestia-io-type84-profiles-v1")},
                {QStringLiteral("active"), 0},
                {QStringLiteral("names"), names},
                {QStringLiteral("macroNames"), QJsonObject {}},
                {QStringLiteral("profiles"), QJsonArray {QJsonValue(QJsonValue::Null), QJsonValue(QJsonValue::Null), QJsonValue(QJsonValue::Null), QJsonValue(QJsonValue::Null)}},
            };
        }
    }
    if (needsSave) {
        QString saveError;
        if (!saveStore(*store, &saveError) && error)
            *error = saveError;
    }
    return true;
}

} // namespace profiles
