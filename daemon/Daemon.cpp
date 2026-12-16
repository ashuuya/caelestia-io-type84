// SPDX-License-Identifier: GPL-3.0-or-later

#include <QJsonArray>
#include <QThread>
#include <QVector>
#include "Daemon.h"

#include "HidDiscovery.h"
#include "ProfileFormat.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>

#include <algorithm>
#include <cmath>

namespace {

// The prototype polls every 300 s while awake so HID traffic does not keep
// the 2.4G keyboard from entering firmware sleep (default 3 min).
constexpr int PollIntervalMs = 300000;

const QVector<int> MusicSlots {
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 99, 104, 107,
    16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 92, 103, 105,
    32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 60, 106, 108,
    48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 76,
    64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 90,
    80, 81, 82, 83, 84, 85, 87, 88, 89, 91,
};


void applyMusicConfig(MusicConfig *config, const QJsonObject &params)
{
    static const QVector<int> modes { 4, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 101 };
    static const QVector<int> backgrounds { 0, 1, 2, 4, 5, 6, 7, 8, 9, 10, 11 };
    const auto integer = [&params](const char *key) {
        return params.value(QLatin1String(key)).toVariant().toInt();
    };
    if (params.contains(QStringLiteral("mode"))) {
        const int mode = integer("mode");
        if (modes.contains(mode))
            config->mode = mode;
    }
    // Old profiles and ~/.config/io-type84/music.json use snake_case.
    const QJsonObject normalized {
        {QStringLiteral("bgMode"), params.contains(QStringLiteral("bgMode")) ? params.value(QStringLiteral("bgMode")) : params.value(QStringLiteral("bg_mode"))},
        {QStringLiteral("bgBrightness"), params.contains(QStringLiteral("bgBrightness")) ? params.value(QStringLiteral("bgBrightness")) : params.value(QStringLiteral("bg_brightness"))},
    };
    if (!normalized.value(QStringLiteral("bgMode")).isUndefined()) {
        const int bg = normalized.value(QStringLiteral("bgMode")).toVariant().toInt();
        if (backgrounds.contains(bg))
            config->bgMode = bg;
    }
    if (params.contains(QStringLiteral("sensitivity")))
        config->sensitivity = std::clamp(integer("sensitivity"), 1, 100);
    if (!normalized.value(QStringLiteral("bgBrightness")).isUndefined())
        config->bgBrightness = std::clamp(normalized.value(QStringLiteral("bgBrightness")).toVariant().toInt(), 0, 100);
    if (params.contains(QStringLiteral("autostart")))
        config->autostart = params.value(QStringLiteral("autostart")).toBool();
    if (params.contains(QStringLiteral("app")))
        config->app = params.value(QStringLiteral("app")).toString();
}

bool isMusicCapture(const QJsonObject &props)
{
    const QString marker = QStringLiteral("caelestia-io-type84-music");
    return props.value(QStringLiteral("node.name")).toString() == marker
        || props.value(QStringLiteral("application.name")).toString() == marker;
}

QJsonArray pwDump()
{
    QProcess process;
    process.start(QStringLiteral("pw-dump"), {});
    if (!process.waitForFinished(2000))
        return {};
    return QJsonDocument::fromJson(process.readAllStandardOutput()).array();
}

// Real layout slots; slot 85 (Fn) is not calibrated by the firmware.
const QVector<int> CalibrationSlots {
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
    16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28,
    32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44,
    48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60,
    64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76,
    80, 81, 82, 83, 84, 87, 88, 89, 90, 91, 92,
    99, 103, 104, 105, 106, 107, 108,
};

constexpr int MacroSlots = 16;
constexpr int MacroBytes = 512;

QJsonArray macroStepsJson(const QByteArray &block)
{
    QJsonArray steps;
    if (block.size() < 4)
        return steps;
    const int words = static_cast<quint8>(block[0]) | (static_cast<quint8>(block[1]) << 8);
    const int count = words / 2;
    for (int i = 0; i < count; ++i) {
        const int off = 4 + i * 4;
        if (off + 4 > block.size())
            break;
        const int delay = static_cast<quint8>(block[off]) | (static_cast<quint8>(block[off + 1]) << 8);
        const int code = static_cast<quint8>(block[off + 2]);
        const int flags = static_cast<quint8>(block[off + 3]);
        steps.append(QJsonObject {
            {QStringLiteral("code"), code},
            {QStringLiteral("press"), (flags & 0x80) != 0},
            {QStringLiteral("mouse"), (flags & 0x70) == 0x10},
            {QStringLiteral("delay"), delay},
        });
    }
    return steps;
}

QByteArray encodeMacroBlock(const QJsonArray &steps)
{
    if (steps.isEmpty())
        return {};
    const int n = steps.size();
    QByteArray out(4 + n * 4, '\0');
    const int words = n * 2;
    out[0] = static_cast<char>(words & 0xFF);
    out[1] = static_cast<char>((words >> 8) & 0xFF);
    for (int i = 0; i < n; ++i) {
        const QJsonObject step = steps.at(i).toObject();
        const int delay = qBound(0, step.value(QStringLiteral("delay")).toInt(20), 65535);
        const int code = qBound(0, step.value(QStringLiteral("code")).toInt(0), 255);
        const bool press = step.value(QStringLiteral("press")).toBool(true);
        const bool mouse = step.value(QStringLiteral("mouse")).toBool(false);
        const int off = 4 + i * 4;
        out[off] = static_cast<char>(delay & 0xFF);
        out[off + 1] = static_cast<char>((delay >> 8) & 0xFF);
        out[off + 2] = static_cast<char>(code);
        out[off + 3] = static_cast<char>(mouse ? (press ? 0x90 : 0x10) : (press ? 0xB0 : 0x30));
    }
    return out;
}

} // namespace
QJsonObject Daemon::calibrationJson() const
{
    QJsonObject statuses;
    QJsonObject strokes;
    int done = 0;
    int inProgress = 0;
    int waiting = 0;
    for (auto it = m_calibrationStatus.cbegin(); it != m_calibrationStatus.cend(); ++it) {
        statuses.insert(QString::number(it.key()), it.value());
        strokes.insert(QString::number(it.key()), m_calibrationStroke.value(it.key()));
        if (it.value() == 2)
            ++done;
        else if (it.value() == 1)
            ++inProgress;
        else
            ++waiting;
    }
    return {
        {QStringLiteral("active"), m_calibrating},
        {QStringLiteral("simulation"), m_simulating},
        {QStringLiteral("total"), CalibrationSlots.size()},
        {QStringLiteral("done"), done},
        {QStringLiteral("inProgress"), inProgress},
        {QStringLiteral("waiting"), waiting},
        {QStringLiteral("samples"), m_calibrationSamples},
        {QStringLiteral("lastSlot"), m_calibrationLastSlot},
        {QStringLiteral("lastStatus"), m_calibrationLastStatus},
        {QStringLiteral("error"), m_calibrationError},
        {QStringLiteral("statuses"), statuses},
        {QStringLiteral("strokes"), strokes},
    };
}

QJsonObject Daemon::status() const
{
    QJsonObject out {
        {QStringLiteral("version"), QStringLiteral(CAELESTIA_IO_TYPE84_VERSION)},
        {QStringLiteral("connected"), m_transport.isOpen()},
        {QStringLiteral("transport"), m_transportName},
        {QStringLiteral("pid"), m_pid},
        {QStringLiteral("pidHex"), QStringLiteral("%1").arg(m_pid, 4, 16, QLatin1Char('0'))},
        {QStringLiteral("name"), m_name},
        {QStringLiteral("path"), m_path},
        {QStringLiteral("sleeping"), m_sleeping},
        {QStringLiteral("calibrating"), m_calibrating},
        {QStringLiteral("simulating"), m_simulating},
        {QStringLiteral("calibration"), calibrationJson()},
        {QStringLiteral("music"), musicJson()},
        {QStringLiteral("error"), m_error},
        {QStringLiteral("device"), m_hasInfo ? proto::toJson(m_info) : QJsonValue(QJsonValue::Null)},
        {QStringLiteral("game"), m_hasGame ? proto::toJson(m_game) : QJsonValue(QJsonValue::Null)},
    };
    return out;
}

Daemon::Daemon(QString runtimeDir, QObject *parent)
    : QObject(parent)
    , m_transport(std::move(runtimeDir), this)
{
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &Daemon::tick);
    m_infoPollTimer.setInterval(5000);
    connect(&m_infoPollTimer, &QTimer::timeout, this, &Daemon::pollDeviceInfo);
    m_presenceTimer.setInterval(1000);
    connect(&m_presenceTimer, &QTimer::timeout, this, &Daemon::checkDevicePresence);
    m_calibrationTimer.setSingleShot(true);
    connect(&m_calibrationTimer, &QTimer::timeout, this, &Daemon::pollCalibration);
    connect(&m_transport, &HidTransport::sleepChanged, this, [this](bool sleeping) {
        const bool wasSleeping = m_sleeping;
        m_sleeping = sleeping;
        m_error = sleeping ? QStringLiteral("sleeping") : QString();
        if (sleeping) {
            m_timer.stop();
            std::fill(m_musicBands.begin(), m_musicBands.end(), 0.0);
            m_musicLevel = 0;
            m_musicPreview = {};
        } else if (wasSleeping) {
            m_musicWakeGate.start();
            m_musicWakePending = true;
            if (!m_calibrating)
                m_timer.start(1500);
        }
        publish();
    });
    m_musicTimer.setInterval(50);
    connect(&m_musicTimer, &QTimer::timeout, this, &Daemon::sendMusicTick);

    // The renderer works on the physical 6x16 matrix; MusicSlots lists the same
    // 84 keys in ALL_KEYS order, so colours are addressed by index, not by slot.
    const int rowLengths[] = { 16, 16, 16, 13, 13, 10 };
    const QMap<int, int> columnOffsets { { 65, 1 }, { 83, 3 }, { 84, 3 } };
    QVector<QPoint> coords;
    int index = 0;
    for (int row = 0; row < 6; ++row) {
        int shift = 0;
        for (int col = 0; col < rowLengths[row]; ++col) {
            const int slot = MusicSlots.value(index++);
            shift += columnOffsets.value(slot, 0);
            coords.append(QPoint(std::min(15, col + shift), row));
        }
    }
    m_musicRenderer.setCoords(coords);
    m_musicRenderer.reset();
    m_musicBands = QVector<double>(MusicBandCount, 0.0);
    loadMusicConfig();
}

Daemon::~Daemon()
{
    m_calibrationTimer.stop();
    if (m_calibrating && m_transport.isOpen())
        m_transport.sendOneWay(proto::CalibrationV2Off);
    if (m_simulating && m_transport.isOpen())
        m_transport.sendOneWay(proto::SimulationOff);
    m_musicTimer.stop();
    for (const MusicCapture &capture : m_musicCaptures) {
        if (capture.process->state() != QProcess::NotRunning) {
            capture.process->kill();
            capture.process->waitForFinished(300);
        }
    }
    m_musicCaptures.clear();
    if (m_musicEnabled && m_transport.isOpen() && !m_sleeping)
        m_transport.clearLedData();
}

void Daemon::start()
{
    tick();
    m_infoPollTimer.start();
    m_presenceTimer.start();
}

void Daemon::pollDeviceInfo()
{
    if (!m_transport.isOpen() || m_sleeping || m_calibrating)
        return;
    const HidReply infoReply = m_transport.transact(proto::GetInfo, 48);
    if (!infoReply.ok() || infoReply.sleeping)
        return;
    proto::DeviceInfo info;
    if (!proto::parseDeviceInfo(infoReply.data, info))
        return;
    const bool changed = !m_hasInfo
        || info.battery != m_info.battery
        || info.charging != m_info.charging
        || info.workMode != m_info.workMode
        || info.profile != m_info.profile
        || info.firmware != m_info.firmware;
    if (!changed)
        return;
    m_info = info;
    m_hasInfo = true;
    m_error.clear();
    publish();
}

bool Daemon::connectDevice(QString *error)
{
    HidNodes nodes;
    QString discoveryError;
    if (!HidDiscovery::discover(nodes, &discoveryError)) {
        if (error)
            *error = discoveryError;
        return false;
    }

    QString openError;
    if (!m_transport.open(nodes, &openError)) {
        if (error)
            *error = openError;
        return false;
    }

    m_name = nodes.name;
    m_transportName = nodes.transport;
    m_path = nodes.ctrlPath;
    m_pid = nodes.pid;
    m_sleeping = m_transport.isSleeping();

    QString refreshError;
    if (!refresh(&refreshError)) {
        if (refreshError != QStringLiteral("sleeping")) {
            m_transport.close();
            if (error)
                *error = refreshError;
            return false;
        }
    }

    m_error = m_sleeping ? QStringLiteral("sleeping") : QString();
    publish();
    return true;
}

bool Daemon::refresh(QString *error)
{
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }
    const HidReply infoReply = m_transport.transact(proto::GetInfo, 48);
    if (!infoReply.ok()) {
        m_sleeping = infoReply.sleeping;
        if (error)
            *error = infoReply.error;
        if (m_sleeping) {
            m_error = QStringLiteral("sleeping");
            publish();
        }
        return false;
    }

    proto::DeviceInfo info;
    if (!proto::parseDeviceInfo(infoReply.data, info)) {
        if (error)
            *error = QStringLiteral("protocol");
        return false;
    }

    m_info = info;
    m_hasInfo = true;
    m_sleeping = false;
    m_error.clear();

    const HidReply gameReply = m_transport.transact(proto::GetGame, 56);
    if (gameReply.ok()) {
        proto::GameMode game;
        if (proto::parseGameMode(gameReply.data, game)) {
            m_game = game;
            m_hasGame = true;
        }
    } else if (gameReply.sleeping) {
        m_sleeping = true;
        m_error = QStringLiteral("sleeping");
    } else if (error) {
        *error = gameReply.error;
    }

    if (m_publishedConnected)
        emit event(QStringLiteral("device"), status());
    maybeAutostartMusic();
    return true;
}

void Daemon::disconnectDevice()
{
    m_musicTimer.stop();
    stopMusic(true);
    m_calibrationTimer.stop();
    if (m_calibrating && m_transport.isOpen())
        m_transport.sendOneWay(proto::CalibrationV2Off);
    stopSimulation();
    m_calibrating = false;
    m_calibrationSamples = 0;
    m_calibrationLastSlot = -1;
    m_calibrationLastStatus = -1;
    m_calibrationStatus.clear();
    m_calibrationError.clear();
    m_transport.close();
    m_hasInfo = false;
    m_hasGame = false;
    m_sleeping = false;
    m_publishedConnected = false;
    m_musicAutostartTried = false;
}

void Daemon::publish()
{
    emit event(QStringLiteral("device"), status());
    m_publishedConnected = m_transport.isOpen();
}

HidReply Daemon::calibrationCommand(quint8 command, int timeoutMs)
{
    // V2 calibration uses a zeroed header instead of the usual length/address
    // fields, and the device answers on its own schedule (up to 2 s).
    QByteArray header(8, '\0');
    header[0] = static_cast<char>(0xAA);
    header[1] = static_cast<char>(command);
    return m_transport.transact(command, 24, {}, header, timeoutMs);
}

void Daemon::stopSimulation()
{
    if (!m_simulating)
        return;
    if (m_transport.isOpen())
        m_transport.sendOneWay(proto::SimulationOff);
    m_simulating = false;
}

void Daemon::publishCalibration()
{
    emit event(QStringLiteral("calibration"), calibrationJson());
}

QJsonObject Daemon::musicJson() const
{
    QJsonArray bands;
    for (double band : m_musicBands)
        bands.append(band);
    return {
        {QStringLiteral("enabled"), m_musicEnabled},
        {QStringLiteral("nodeId"), m_musicNodeId},
        {QStringLiteral("app"), m_musicApp},
        {QStringLiteral("media"), m_musicMedia},
        {QStringLiteral("level"), m_musicLevel},
        {QStringLiteral("frames"), m_musicFrames},
        {QStringLiteral("error"), m_musicError},
        {QStringLiteral("bands"), bands},
        {QStringLiteral("preview"), m_musicPreview},
        {QStringLiteral("mode"), m_musicConfig.mode},
        {QStringLiteral("bgMode"), m_musicConfig.bgMode},
        {QStringLiteral("sensitivity"), m_musicConfig.sensitivity},
        {QStringLiteral("bgBrightness"), m_musicConfig.bgBrightness},
        {QStringLiteral("autostart"), m_musicConfig.autostart},
    };
}

QString Daemon::musicConfigPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
        + QStringLiteral("/caelestia-io-type84/music.json");
}

void Daemon::loadMusicConfig()
{
    QFile file(musicConfigPath());
    const bool current = file.open(QIODevice::ReadOnly);
    if (!current) {
        // First run of the port: seed from the Python app's config, read-only.
        file.setFileName(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                         + QStringLiteral("/io-type84/music.json"));
        if (!file.open(QIODevice::ReadOnly))
            return;
    }
    const QJsonObject data = QJsonDocument::fromJson(file.readAll()).object();
    if (!data.isEmpty()) {
        applyMusicConfig(&m_musicConfig, data);
        if (!current)
            saveMusicConfig();
    }
}

void Daemon::saveMusicConfig() const
{
    const QString path = musicConfigPath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return;
    const QJsonObject data {
        {QStringLiteral("mode"), m_musicConfig.mode},
        {QStringLiteral("bgMode"), m_musicConfig.bgMode},
        {QStringLiteral("sensitivity"), m_musicConfig.sensitivity},
        {QStringLiteral("bgBrightness"), m_musicConfig.bgBrightness},
        {QStringLiteral("autostart"), m_musicConfig.autostart},
        {QStringLiteral("app"), m_musicConfig.app},
    };
    file.write(QJsonDocument(data).toJson(QJsonDocument::Indented));
    file.commit();
}

void Daemon::maybeAutostartMusic()
{
    if (m_musicAutostartTried || m_musicEnabled || m_sleeping || m_calibrating || !m_transport.isOpen())
        return;
    if (!m_musicConfig.autostart || m_musicConfig.app.isEmpty())
        return;
    m_musicAutostartTried = true;
    QJsonArray sources;
    QString error;
    if (!musicSources(&sources, &error))
        return;
    for (const QJsonValue &value : sources) {
        const QJsonObject source = value.toObject();
        if (source.value(QStringLiteral("app")).toString() != m_musicConfig.app)
            continue;
        if (!source.value(QStringLiteral("running")).toBool())
            continue;
        startMusic(source.value(QStringLiteral("nodeId")).toVariant().toInt(),
                   m_musicConfig.app,
                   source.value(QStringLiteral("media")).toString(),
                   &error);
        return;
    }
}

bool Daemon::musicSources(QJsonArray *sources, QString *error)
{
    const QJsonArray dump = pwDump();
    if (dump.isEmpty()) {
        if (error)
            *error = QStringLiteral("pw-dump failed");
        return false;
    }

    QJsonArray out;
    for (const QJsonValue &value : dump) {
        const QJsonObject object = value.toObject();
        const QJsonObject info = object.value(QStringLiteral("info")).toObject();
        const QJsonObject props = info.value(QStringLiteral("props")).toObject();
        if (props.value(QStringLiteral("media.class")).toString() != QStringLiteral("Stream/Output/Audio"))
            continue;

        const QString node = props.value(QStringLiteral("node.name")).toString();
        if (isMusicCapture(props))
            continue;

        out.append(QJsonObject {
            {QStringLiteral("nodeId"), object.value(QStringLiteral("id")).toVariant().toInt()},
            {QStringLiteral("serial"), props.value(QStringLiteral("object.serial")).toVariant().toLongLong()},
            {QStringLiteral("app"), props.value(QStringLiteral("application.name")).toString(node)},
            {QStringLiteral("binary"), props.value(QStringLiteral("application.process.binary")).toString()},
            {QStringLiteral("media"), props.value(QStringLiteral("media.name")).toString()},
            {QStringLiteral("pid"), props.value(QStringLiteral("application.process.id")).toVariant().toInt()},
            {QStringLiteral("running"), info.value(QStringLiteral("state")).toString() == QStringLiteral("running")},
        });
    }

    // A restarted player leaves its old node behind: of two nodes with the same app
    // and media keep the running one, then the newest by serial. Serial alone is not
    // enough, because an idle leftover can have a higher serial than the live node.
    QJsonArray deduped;
    for (int i = 0; i < out.size(); ++i) {
        const QJsonObject candidate = out.at(i).toObject();
        const bool candidateRunning = candidate.value(QStringLiteral("running")).toBool();
        const qint64 candidateSerial = candidate.value(QStringLiteral("serial")).toVariant().toLongLong();
        bool superseded = false;
        for (int j = 0; j < out.size(); ++j) {
            if (i == j)
                continue;
            const QJsonObject other = out.at(j).toObject();
            if (other.value(QStringLiteral("app")) != candidate.value(QStringLiteral("app"))
                || other.value(QStringLiteral("media")) != candidate.value(QStringLiteral("media")))
                continue;
            const bool otherRunning = other.value(QStringLiteral("running")).toBool();
            const qint64 otherSerial = other.value(QStringLiteral("serial")).toVariant().toLongLong();
            if ((otherRunning && !candidateRunning)
                || (otherRunning == candidateRunning && otherSerial > candidateSerial)) {
                superseded = true;
                break;
            }
        }
        if (!superseded)
            deduped.append(candidate);
    }

    // The UI selects an application, not a tab: one entry per app, with every
    // distinct stream of that app captured and summed together.
    QVector<QJsonObject> groups;
    QMap<QString, int> groupIndex;
    for (const QJsonValue &value : deduped) {
        const QJsonObject stream = value.toObject();
        const QString app = stream.value(QStringLiteral("app")).toString();
        int index = groupIndex.value(app, -1);
        if (index < 0) {
            index = groups.size();
            groupIndex.insert(app, index);
            groups.append(QJsonObject {
                {QStringLiteral("app"), app},
                {QStringLiteral("binary"), stream.value(QStringLiteral("binary"))},
                {QStringLiteral("nodeId"), stream.value(QStringLiteral("nodeId"))},
                {QStringLiteral("nodes"), QJsonArray()},
                {QStringLiteral("running"), false},
                {QStringLiteral("count"), 0},
            });
        }
        QJsonObject group = groups.at(index);
        QJsonArray nodes = group.value(QStringLiteral("nodes")).toArray();
        nodes.append(stream.value(QStringLiteral("nodeId")));
        group[QStringLiteral("nodes")] = nodes;
        group[QStringLiteral("count")] = nodes.size();
        if (stream.value(QStringLiteral("running")).toBool())
            group[QStringLiteral("running")] = true;
        groups[index] = group;
    }

    QJsonArray grouped;
    for (const QJsonObject &group : groups)
        grouped.append(group);

    if (sources)
        *sources = grouped;
    return true;
}

void Daemon::startMusic(int nodeId, const QString &app, const QString &media, QString *error)
{
    if (m_calibrating) {
        if (error)
            *error = QStringLiteral("device_busy");
        return;
    }
    stopMusic(false);

    m_musicBands = QVector<double>(MusicBandCount, 0.0);
    m_musicQuietTicks = 0;
    m_musicLevel = 0;
    m_musicFrames = 0;
    m_musicError.clear();
    m_musicPreview = {};
    m_musicWakePending = false;
    m_musicMedia = media;
    m_musicRenderer.reset();

    const QJsonArray dump = pwDump();
    QString targetApp = app;
    if (targetApp.isEmpty()) {
        for (const QJsonValue &value : dump) {
            const QJsonObject object = value.toObject();
            if (object.value(QStringLiteral("id")).toVariant().toInt() != nodeId)
                continue;
            const QJsonObject props = object.value(QStringLiteral("info")).toObject().value(QStringLiteral("props")).toObject();
            targetApp = props.value(QStringLiteral("application.name")).toString(props.value(QStringLiteral("node.name")).toString());
            break;
        }
    }
    if (targetApp.isEmpty()) {
        if (error)
            *error = QStringLiteral("no_source");
        return;
    }

    struct Stream {
        int id;
        QString media;
        qint64 serial;
        bool running;
    };
    QVector<Stream> streams;
    for (const QJsonValue &value : dump) {
        const QJsonObject object = value.toObject();
        const QJsonObject info = object.value(QStringLiteral("info")).toObject();
        const QJsonObject props = info.value(QStringLiteral("props")).toObject();
        if (props.value(QStringLiteral("media.class")).toString() != QStringLiteral("Stream/Output/Audio"))
            continue;
        if (isMusicCapture(props))
            continue;
        const QString streamApp = props.value(QStringLiteral("application.name")).toString(props.value(QStringLiteral("node.name")).toString());
        if (streamApp != targetApp)
            continue;
        streams.append(Stream {
            object.value(QStringLiteral("id")).toVariant().toInt(),
            props.value(QStringLiteral("media.name")).toString(),
            props.value(QStringLiteral("object.serial")).toVariant().toLongLong(),
            info.value(QStringLiteral("state")).toString() == QStringLiteral("running"),
        });
    }

    // Same media name means the player restarted and left its old node behind:
    // keep the running one, then the newest serial.
    QVector<int> nodes;
    for (int i = 0; i < streams.size(); ++i) {
        bool superseded = false;
        for (int j = 0; j < streams.size() && !superseded; ++j) {
            if (i == j || streams.at(j).media != streams.at(i).media)
                continue;
            const Stream &other = streams.at(j);
            const Stream &candidate = streams.at(i);
            if ((other.running && !candidate.running)
                || (other.running == candidate.running && other.serial > candidate.serial))
                superseded = true;
        }
        if (!superseded && streams.at(i).running)
            nodes.append(streams.at(i).id);
    }
    if (nodes.isEmpty()) {
        if (error)
            *error = QStringLiteral("no_source");
        return;
    }

    m_musicApp = targetApp;
    m_musicNodeId = nodes.first();
    for (int id : nodes) {
        auto *process = new QProcess(this);
        process->setProcessChannelMode(QProcess::SeparateChannels);
        process->start(QStringLiteral("pw-cat"), {
            QStringLiteral("--record"),
            QStringLiteral("--raw"),
            QStringLiteral("--target"),
            QString::number(id),
            QStringLiteral("-P"),
            QStringLiteral("stream.capture.sink=true node.passive=true media.role=DSP node.name=caelestia-io-type84-music application.name=caelestia-io-type84-music"),
            QStringLiteral("--latency=50ms"),
            QStringLiteral("--format"),
            QStringLiteral("s16"),
            QStringLiteral("--rate"),
            QStringLiteral("16000"),
            QStringLiteral("--channels"),
            QStringLiteral("2"),
            QStringLiteral("-"),
        });
        if (!process->waitForStarted(2000)) {
            process->deleteLater();
            continue;
        }
        connect(process, &QProcess::readyReadStandardOutput, this, &Daemon::readMusicAudio);
        m_musicCaptures.append(MusicCapture { process, {} });
    }
    if (m_musicCaptures.isEmpty()) {
        m_musicError = QStringLiteral("pw-cat failed");
        if (error)
            *error = m_musicError;
        return;
    }

    m_musicEnabled = true;
    m_musicConfig.app = targetApp;
    m_musicAutostartTried = true;
    saveMusicConfig();
    m_musicTimer.start();
    publish();
}

void Daemon::stopMusic(bool sendClear, const QString &reason)
{
    m_musicTimer.stop();
    for (const MusicCapture &capture : m_musicCaptures) {
        if (capture.process->state() != QProcess::NotRunning) {
            capture.process->kill();
            capture.process->waitForFinished(300);
        }
        capture.process->deleteLater();
    }
    m_musicCaptures.clear();

    if (sendClear && m_transport.isOpen() && !m_sleeping)
        m_transport.clearLedData();

    const bool wasEnabled = m_musicEnabled;
    m_musicEnabled = false;
    m_musicNodeId = 0;
    m_musicBands = QVector<double>(MusicBandCount, 0.0);
    m_musicLevel = 0;
    m_musicPreview = {};
    m_musicQuietTicks = 0;
    m_musicApp.clear();
    m_musicMedia.clear();
    m_musicError = reason;
    if (wasEnabled)
        publish();
}

void Daemon::readMusicAudio()
{
    auto *process = qobject_cast<QProcess *>(sender());
    for (MusicCapture &capture : m_musicCaptures) {
        if (capture.process != process)
            continue;
        capture.pcm.append(process->readAllStandardOutput());
        constexpr int Keep = 32000; // 0.5 s of 16 kHz stereo s16
        if (capture.pcm.size() > Keep)
            capture.pcm.remove(0, capture.pcm.size() - Keep);
        return;
    }
}

void Daemon::sendMusicTick()
{
    if (!m_musicEnabled)
        return;
    if (!m_transport.isOpen()) {
        stopMusic(false, QStringLiteral("no_device"));
        return;
    }
    if (m_sleeping) {
        for (MusicCapture &capture : m_musicCaptures)
            capture.pcm.clear();
        m_musicLevel = 0;
        std::fill(m_musicBands.begin(), m_musicBands.end(), 0.0);
        m_musicPreview = {};
        return;
    }
    if (m_musicWakePending) {
        if (m_musicWakeGate.elapsed() < 350) {
            for (MusicCapture &capture : m_musicCaptures)
                capture.pcm.clear();
            return;
        }
        m_musicWakePending = false;
    }
    constexpr int Bytes = 2048; // 512 stereo frames = 32 ms at 16 kHz
    QVector<QByteArray> streams;
    streams.reserve(m_musicCaptures.size());
    for (const MusicCapture &capture : m_musicCaptures)
        streams.append(capture.pcm);
    const QByteArray window = mixMusicTick(&streams, Bytes);
    for (int i = 0; i < m_musicCaptures.size(); ++i)
        m_musicCaptures[i].pcm = streams.at(i);
    if (window.isEmpty()) {
        if (++m_musicQuietTicks >= 50)
            stopMusic(true, QStringLiteral("silence"));
        return;
    }

    const MusicAnalysis analysis = analyzeMusicFrame(window, m_musicConfig.sensitivity);
    m_musicBands = analysis.bands;
    m_musicLevel = analysis.level;

    if (analysis.rawRms < 38.0)
        ++m_musicQuietTicks;
    else
        m_musicQuietTicks = 0;
    if (m_musicQuietTicks >= 50) {
        stopMusic(true, QStringLiteral("silence"));
        return;
    }

    const QVector<LedColor> colors = m_musicRenderer.render(analysis.level, m_musicBands, m_musicConfig);
    QByteArray frame;
    if (m_transport.isDongle()) {
        frame.resize(MusicSlots.size() * 2);
    } else {
        frame.resize(MusicSlots.size() * 4);
    }
    QJsonObject preview;
    for (int i = 0; i < MusicSlots.size(); ++i) {
        const LedColor color = colors.value(i, {0, 0, 0});
        const int r = color.r;
        const int g = color.g;
        const int b = color.b;
        const int slot = MusicSlots.at(i);
        preview.insert(QString::number(slot), QJsonArray {r, g, b});
        if (m_transport.isDongle()) {
            const quint16 rgb565 = static_cast<quint16>(((r & 0xF8) << 8) | ((g & 0xFC) << 3) | ((b & 0xF8) >> 3));
            frame[i * 2] = static_cast<char>((rgb565 >> 8) & 0xFF);
            frame[i * 2 + 1] = static_cast<char>(rgb565 & 0xFF);
        } else {
            frame[i * 4] = static_cast<char>(slot);
            frame[i * 4 + 1] = static_cast<char>(r);
            frame[i * 4 + 2] = static_cast<char>(g);
            frame[i * 4 + 3] = static_cast<char>(b);
        }
    }
    m_musicPreview = preview;

    QString error;
    if (!m_transport.sendMusicFrame(frame, &error))
        return;
    ++m_musicFrames;
}

void Daemon::finishCalibration(const QString &error)
{
    m_calibrationTimer.stop();
    if (m_calibrating && m_transport.isOpen())
        m_transport.sendOneWay(proto::CalibrationV2Off);
    stopSimulation();
    m_calibrating = false;
    m_calibrationError = error;
    if (!m_sleeping)
        m_timer.start(3000);
    publishCalibration();
    publish();
}

void Daemon::pollCalibration()
{
    if (!m_calibrating)
        return;
    if (!m_transport.isOpen()) {
        finishCalibration(QStringLiteral("no_device"));
        return;
    }

    QVector<CalibrationSample> samples;
    QString error;
    if (!m_transport.readCalibrationSamples(&samples, m_hasInfo ? m_info.rtPrecision : 0, &error)) {
        finishCalibration(error);
        return;
    }

    if (!samples.isEmpty()) {
        m_calibrationSamples += samples.size();
        for (const CalibrationSample &sample : samples) {
            if (!m_calibrationStatus.contains(sample.slot))
                continue;
            m_calibrationStatus[sample.slot] = sample.status;
            m_calibrationStroke[sample.slot] = sample.strokeMm;
            m_calibrationLastSlot = sample.slot;
            m_calibrationLastStatus = sample.status;
        }
        publishCalibration();
    }

    m_calibrationTimer.start(50);
}

HidReply Daemon::writeWithRetry(quint8 command, int contentSize, const QByteArray &content)
{
    HidReply reply = m_transport.transact(command, contentSize, content);
    // A wired keyboard may re-enumerate after a report-rate change. Wait for
    // the new hidraw node instead of surfacing a transient I/O error.
    for (int attempt = 0; !reply.ok() && !reply.sleeping && attempt < 8; ++attempt) {
        disconnectDevice();
        QThread::msleep(250);
        QString reconnectError;
        if (!connectDevice(&reconnectError))
            continue;
        reply = m_transport.transact(command, contentSize, content);
    }
    if (!m_sleeping)
        m_timer.start(reply.ok() ? PollIntervalMs : 3000);
    return reply;
}

void Daemon::checkDevicePresence()
{
    if (m_calibrating)
        return;

    HidNodes nodes;
    QString discoveryError;
    const bool found = HidDiscovery::discover(nodes, &discoveryError);

    if (!m_transport.isOpen()) {
        if (!found)
            return;
        QString error;
        if (!connectDevice(&error)) {
            m_error = error;
            m_timer.start(3000);
            return;
        }
        if (m_sleeping)
            m_error = QStringLiteral("sleeping");
        else {
            m_error.clear();
            m_timer.start(PollIntervalMs);
        }
        return;
    }

    if (found && nodes.ctrlPath == m_path && nodes.transport == m_transportName)
        return;

    if (!found) {
        // Discovery can fail transiently while sysfs settles; only drop the
        // current device once its hidraw node is really gone.
        const QString sysPath = QStringLiteral("/sys/class/hidraw/") + QFileInfo(m_path).fileName();
        if (QFileInfo::exists(sysPath))
            return;
    }

    disconnectDevice();
    if (found) {
        QString error;
        if (connectDevice(&error)) {
            if (m_sleeping)
                m_error = QStringLiteral("sleeping");
            else {
                m_error.clear();
                m_timer.start(PollIntervalMs);
            }
            return;
        }
        m_error = error;
    } else {
        m_error = discoveryError;
    }
    m_timer.start(3000);
    publish();
}

void Daemon::tick()
{
    if (m_calibrating) {
        if (!m_sleeping)
            m_timer.start(5000);
        return;
    }
    if (!m_transport.isOpen()) {
        QString error;
        if (connectDevice(&error)) {
            if (m_sleeping) {
                m_error = QStringLiteral("sleeping");
            } else {
                m_error.clear();
                m_timer.start(PollIntervalMs);
            }
        } else {
            m_error = error;
            m_timer.start(3000);
        }
        return;
    }
    if (m_sleeping)
        return;

    QString error;
    const bool refreshed = refresh(&error);
    if (!refreshed && error != QStringLiteral("sleeping") && error != QStringLiteral("timeout")) {
        m_error = error;
        disconnectDevice();
        m_timer.start(3000);
        return;
    }
    if (!m_sleeping)
        m_timer.start(PollIntervalMs);
}

QJsonObject Daemon::handle(const QString &method, const QJsonObject &params, QString *errorCode, QString *errorMessage)
{
    Q_UNUSED(params)

    if (method == QStringLiteral("ping"))
        return {{QStringLiteral("pong"), true}};

    if (method == QStringLiteral("status"))
        return status();

    if (method == QStringLiteral("game.set")) {
        if (!m_transport.isOpen() || !m_hasGame) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("device is not connected");
            return {};
        }
        proto::GameMode next = m_game;
        QString patchError;
        if (!proto::applyGamePatch(params, next, &patchError)) {
            if (errorCode)
                *errorCode = QStringLiteral("invalid_params");
            if (errorMessage)
                *errorMessage = patchError;
            return {};
        }
        const HidReply reply = writeWithRetry(proto::SetGame, 56, next.raw);
        if (!reply.ok()) {
            if (errorCode)
                *errorCode = reply.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = reply.error;
            return {};
        }
        QString refreshError;
        if (!refresh(&refreshError)) {
            disconnectDevice();
            QString reconnectError;
            if (connectDevice(&reconnectError))
                refresh(&refreshError);
        }
        publish();
        return status();
    }

    if (method == QStringLiteral("keys.get") || method == QStringLiteral("keys.set") || method == QStringLiteral("keys.default")) {
        const bool fn = params.value(QStringLiteral("fn")).toBool();
        const bool defaults = method == QStringLiteral("keys.default");
        const quint8 getCommand = defaults ? (fn ? proto::GetDefaultFn : proto::GetDefaultKey) : (fn ? proto::GetFn : proto::GetKey);
        const quint8 setCommand = fn ? proto::SetFn : proto::SetKey;
        HidReply read;
        if (m_transport.isOpen())
            read = m_transport.transact(getCommand, 512);
        else
            read.error = QStringLiteral("io");
        if (!read.ok() && !m_transport.isOpen()) {
            QString reconnectError;
            if (connectDevice(&reconnectError))
                read = m_transport.transact(getCommand, 512);
        }
        if (!read.ok()) {
            if (errorCode)
                *errorCode = read.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = read.error;
            return {};
        }
        QByteArray matrix = read.data.left(512);
        matrix.resize(512);

        if (method == QStringLiteral("keys.set")) {
            const QJsonArray matrixRows = params.value(QStringLiteral("bindings")).toArray();
            if (!matrixRows.isEmpty()) {
                if (matrixRows.size() != 128) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("bindings must contain 128 rows");
                    return {};
                }
                for (int slot = 0; slot < 128; ++slot) {
                    const QJsonArray row = matrixRows.at(slot).toArray();
                    if (row.size() != 4) {
                        if (errorCode)
                            *errorCode = QStringLiteral("invalid_params");
                        if (errorMessage)
                            *errorMessage = QStringLiteral("each bindings row needs four bytes");
                        return {};
                    }
                    for (int i = 0; i < 4; ++i)
                        matrix[slot * 4 + i] = static_cast<char>(qBound(0, row.at(i).toInt(), 255));
                }
                const HidReply write = writeWithRetry(setCommand, 512, matrix);
                if (!write.ok()) {
                    if (errorCode)
                        *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                    if (errorMessage)
                        *errorMessage = write.error;
                    return {};
                }
            } else {
                const int slot = params.value(QStringLiteral("slot")).toInt(-1);
                const QJsonArray binding = params.value(QStringLiteral("binding")).toArray();
                if (slot < 0 || slot >= 128 || binding.size() != 4) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("slot 0..127 and four binding bytes are required");
                    return {};
                }
                for (int i = 0; i < 4; ++i)
                    matrix[slot * 4 + i] = static_cast<char>(qBound(0, binding.at(i).toInt(), 255));
                const HidReply write = writeWithRetry(setCommand, 512, matrix);
                if (!write.ok()) {
                    if (errorCode)
                        *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                    if (errorMessage)
                        *errorMessage = write.error;
                    return {};
                }
            }
        }

        QJsonArray rows;
        for (int slot = 0; slot < 128; ++slot) {
            QJsonArray entry;
            for (int i = 0; i < 4; ++i)
                entry.append(static_cast<quint8>(matrix[slot * 4 + i]));
            rows.append(entry);
        }
        return {{QStringLiteral("fn"), fn}, {QStringLiteral("bindings"), rows}};
    }

    if (method == QStringLiteral("led.get") || method == QStringLiteral("led.set")) {
        HidReply read;
        if (m_transport.isOpen())
            read = m_transport.transact(proto::GetLed, 16);
        else
            read.error = QStringLiteral("io");
        if (!read.ok()) {
            if (errorCode)
                *errorCode = read.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = read.error;
            return {};
        }
        QByteArray led = read.data.left(16);
        led.resize(16);

        auto toJson = [](const QByteArray &raw) {
            return QJsonObject {
                {QStringLiteral("mode"), static_cast<quint8>(raw[0])},
                {QStringLiteral("rgb"), QJsonArray {static_cast<quint8>(raw[1]), static_cast<quint8>(raw[2]), static_cast<quint8>(raw[3])}},
                {QStringLiteral("rgb2"), QJsonArray {static_cast<quint8>(raw[5]), static_cast<quint8>(raw[6]), static_cast<quint8>(raw[7])}},
                {QStringLiteral("colorMode"), static_cast<quint8>(raw[8])},
                {QStringLiteral("brightness"), static_cast<quint8>(raw[9])},
                {QStringLiteral("speed"), static_cast<quint8>(raw[10])},
                {QStringLiteral("direction"), static_cast<quint8>(raw[11])},
                {QStringLiteral("effectModeType"), static_cast<quint8>(raw[12])},
            };
        };

        if (method == QStringLiteral("led.set")) {
            if (params.contains(QStringLiteral("mode")))
                led[0] = static_cast<char>(qBound(0, params.value(QStringLiteral("mode")).toInt(), 255));
            if (params.contains(QStringLiteral("brightness")))
                led[9] = static_cast<char>(qBound(0, params.value(QStringLiteral("brightness")).toInt(), 5));
            if (params.contains(QStringLiteral("speed")))
                led[10] = static_cast<char>(qBound(0, params.value(QStringLiteral("speed")).toInt(), 5));
            if (params.contains(QStringLiteral("colorMode")))
                led[8] = static_cast<char>(qBound(0, params.value(QStringLiteral("colorMode")).toInt(), 1));
            if (params.contains(QStringLiteral("direction")))
                led[11] = static_cast<char>(qBound(0, params.value(QStringLiteral("direction")).toInt(), 255));
            const QJsonArray rgb = params.value(QStringLiteral("rgb")).toArray();
            if (rgb.size() == 3) {
                led[1] = static_cast<char>(qBound(0, rgb.at(0).toInt(), 255));
                led[2] = static_cast<char>(qBound(0, rgb.at(1).toInt(), 255));
                led[3] = static_cast<char>(qBound(0, rgb.at(2).toInt(), 255));
            }
            const QJsonArray rgb2 = params.value(QStringLiteral("rgb2")).toArray();
            if (rgb2.size() == 3) {
                led[5] = static_cast<char>(qBound(0, rgb2.at(0).toInt(), 255));
                led[6] = static_cast<char>(qBound(0, rgb2.at(1).toInt(), 255));
                led[7] = static_cast<char>(qBound(0, rgb2.at(2).toInt(), 255));
            }
            if (params.contains(QStringLiteral("effectModeType")))
                led[12] = static_cast<char>(qBound(0, params.value(QStringLiteral("effectModeType")).toInt(), 255));
            led[4] = static_cast<char>(0xFF);
            led[13] = 0;
            led[14] = static_cast<char>(0xAA);
            led[15] = static_cast<char>(0x55);
            const HidReply write = writeWithRetry(proto::SetLed, 16, led);
            if (!write.ok()) {
                if (errorCode)
                    *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = write.error;
                return {};
            }
        }
        return toJson(led);
    }

    if (method == QStringLiteral("led.custom.get") || method == QStringLiteral("led.custom.set")) {
        HidReply read;
        if (m_transport.isOpen())
            read = m_transport.transact(proto::GetCustomLed, 512);
        else
            read.error = QStringLiteral("io");
        if (!read.ok()) {
            if (errorCode)
                *errorCode = read.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = read.error;
            return {};
        }
        QByteArray custom = read.data.left(512);
        custom.resize(512);

        auto decode = [](const QByteArray &raw) {
            QVector<QJsonArray> colors(128, QJsonArray {0, 0, 0});
            for (int i = 0; i < 128; ++i) {
                const int off = i * 4;
                const int ledId = static_cast<quint8>(raw[off]);
                const int idx = (ledId < 128 && (ledId != 0 || i == 0)) ? ledId : i;
                colors[idx] = QJsonArray {static_cast<quint8>(raw[off + 1]),
                                          static_cast<quint8>(raw[off + 2]),
                                          static_cast<quint8>(raw[off + 3])};
            }
            QJsonArray result;
            for (const QJsonArray &color : colors)
                result.append(color);
            return result;
        };

        if (method == QStringLiteral("led.custom.set")) {
            const QJsonArray colors = params.value(QStringLiteral("colors")).toArray();
            if (colors.size() != 128) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("colors must contain 128 rgb triplets");
                return {};
            }
            for (int i = 0; i < 128; ++i) {
                const QJsonArray color = colors.at(i).toArray();
                const int off = i * 4;
                custom[off] = static_cast<char>(i);
                custom[off + 1] = static_cast<char>(qBound(0, color.at(0).toInt(), 255));
                custom[off + 2] = static_cast<char>(qBound(0, color.at(1).toInt(), 255));
                custom[off + 3] = static_cast<char>(qBound(0, color.at(2).toInt(), 255));
            }
            const HidReply write = writeWithRetry(proto::SetCustomLed, 512, custom);
            if (!write.ok()) {
                if (errorCode)
                    *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = write.error;
                return {};
            }
        }
        return {{QStringLiteral("colors"), decode(custom)}};
    }

    if (method == QStringLiteral("rt.get") || method == QStringLiteral("rt.set")) {
        HidReply read;
        if (m_transport.isOpen())
            read = m_transport.transact(proto::GetRt, 1024);
        else
            read.error = QStringLiteral("io");
        if (!read.ok()) {
            if (errorCode)
                *errorCode = read.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = read.error;
            return {};
        }
        QByteArray rt = read.data.left(1024);
        rt.resize(1024);
        const int precision = m_hasInfo ? m_info.rtPrecision : 0;
        const double triggerScale = precision == 2 ? 1000.0 : 100.0;
        const double rtScale = precision > 0 ? 1000.0 : 100.0;

        auto entriesJson = [&rt, triggerScale, rtScale]() {
            QJsonArray entries;
            for (int slot = 0; slot < 128; ++slot) {
                const int off = slot * 8;
                const quint8 axis = static_cast<quint8>(rt[off]);
                const quint8 flags = static_cast<quint8>(rt[off + 1]);
                const int triggerRaw = static_cast<quint8>(rt[off + 2]) | (static_cast<quint8>(rt[off + 3]) << 8);
                const int pressRaw = static_cast<quint8>(rt[off + 4]) | (static_cast<quint8>(rt[off + 5]) << 8);
                const int releaseRaw = static_cast<quint8>(rt[off + 6]) | (static_cast<quint8>(rt[off + 7]) << 8);
                entries.append(QJsonObject {
                    {QStringLiteral("axisType"), axis},
                    {QStringLiteral("wholeFast"), (flags & 0x01) != 0},
                    {QStringLiteral("rampage"), (flags & 0x02) != 0},
                    {QStringLiteral("trigger"), triggerRaw / triggerScale},
                    {QStringLiteral("pressRt"), pressRaw / rtScale},
                    {QStringLiteral("releaseRt"), releaseRaw / rtScale},
                });
            }
            return entries;
        };

        if (method == QStringLiteral("rt.set")) {
            const QJsonArray entries = params.value(QStringLiteral("entries")).toArray();
            if (!entries.isEmpty()) {
                if (entries.size() != 128) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("entries must contain 128 objects");
                    return {};
                }
                auto putEntryU16 = [&rt](int spot, int byteOffset, double value, double scale) {
                    const int raw = qBound(0, qRound(value * scale), 65535);
                    rt[spot + byteOffset] = static_cast<char>(raw & 0xFF);
                    rt[spot + byteOffset + 1] = static_cast<char>((raw >> 8) & 0xFF);
                };
                for (int slot = 0; slot < 128; ++slot) {
                    const QJsonObject entry = entries.at(slot).toObject();
                    const int off = slot * 8;
                    rt[off] = static_cast<char>(qBound(0, entry.value(QStringLiteral("axisType")).toInt(), 255));
                    quint8 flags = 0;
                    if (entry.value(QStringLiteral("wholeFast")).toBool())
                        flags |= 0x01;
                    if (entry.value(QStringLiteral("rampage")).toBool())
                        flags |= 0x02;
                    rt[off + 1] = static_cast<char>(flags);
                    putEntryU16(off, 2, entry.value(QStringLiteral("trigger")).toDouble(), triggerScale);
                    putEntryU16(off, 4, entry.value(QStringLiteral("pressRt")).toDouble(), rtScale);
                    putEntryU16(off, 6, entry.value(QStringLiteral("releaseRt")).toDouble(), rtScale);
                }
                const HidReply write = writeWithRetry(proto::SetRt, 1024, rt);
                if (!write.ok()) {
                    if (errorCode)
                        *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                    if (errorMessage)
                        *errorMessage = write.error;
                    return {};
                }
                return {{QStringLiteral("rtPrecision"), precision}, {QStringLiteral("entries"), entriesJson()}};
            }
            QVector<int> targetSlots;
            const QJsonArray slotList = params.value(QStringLiteral("slots")).toArray();
            for (const QJsonValue &value : slotList) {
                const int slot = value.toInt(-1);
                if (slot < 0 || slot >= 128) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("slots must be 0..127");
                    return {};
                }
                targetSlots.append(slot);
            }
            if (targetSlots.isEmpty()) {
                const int slot = params.value(QStringLiteral("slot")).toInt(-1);
                if (slot < 0 || slot >= 128) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("slot 0..127 is required");
                    return {};
                }
                targetSlots.append(slot);
            }
            auto putU16 = [&rt](int spot, int byteOffset, double value, double scale) {
                const int raw = qBound(0, qRound(value * scale), 65535);
                rt[spot + byteOffset] = static_cast<char>(raw & 0xFF);
                rt[spot + byteOffset + 1] = static_cast<char>((raw >> 8) & 0xFF);
            };
            for (int slot : targetSlots) {
                const int off = slot * 8;
                if (params.contains(QStringLiteral("axisType")))
                    rt[off] = static_cast<char>(qBound(0, params.value(QStringLiteral("axisType")).toInt(), 255));
                quint8 flags = static_cast<quint8>(rt[off + 1]);
                if (params.contains(QStringLiteral("wholeFast")))
                    flags = params.value(QStringLiteral("wholeFast")).toBool() ? (flags | 0x01) : (flags & ~0x01);
                if (params.contains(QStringLiteral("rampage")))
                    flags = params.value(QStringLiteral("rampage")).toBool() ? (flags | 0x02) : (flags & ~0x02);
                rt[off + 1] = static_cast<char>(flags);
                if (params.contains(QStringLiteral("trigger")))
                    putU16(off, 2, params.value(QStringLiteral("trigger")).toDouble(), triggerScale);
                if (params.contains(QStringLiteral("pressRt")))
                    putU16(off, 4, params.value(QStringLiteral("pressRt")).toDouble(), rtScale);
                if (params.contains(QStringLiteral("releaseRt")))
                    putU16(off, 6, params.value(QStringLiteral("releaseRt")).toDouble(), rtScale);
            }
            const HidReply write = writeWithRetry(proto::SetRt, 1024, rt);
            if (!write.ok()) {
                if (errorCode)
                    *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = write.error;
                return {};
            }
        }
        return {{QStringLiteral("rtPrecision"), precision}, {QStringLiteral("entries"), entriesJson()}};
    }

    if (method == QStringLiteral("dks.get") || method == QStringLiteral("dks.set")) {
        HidReply read;
        if (m_transport.isOpen())
            read = m_transport.transact(proto::GetDks, 1024);
        else
            read.error = QStringLiteral("io");
        if (!read.ok()) {
            if (errorCode)
                *errorCode = read.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = read.error;
            return {};
        }
        QByteArray dks = read.data.left(1024);
        dks.resize(1024);

        auto entriesJson = [&dks]() {
            QJsonArray entries;
            for (int slot = 0; slot < 64; ++slot) {
                const int off = slot * 16;
                QJsonArray actions;
                for (int i = 0; i < 4; ++i)
                    actions.append(static_cast<quint8>(dks[off + 5 + i * 2]));
                QJsonArray stages;
                for (int st = 0; st < 4; ++st) {
                    const quint8 bits = static_cast<quint8>(dks[off + 12 + st]);
                    QJsonArray row;
                    for (int act = 0; act < 4; ++act) {
                        const bool tap = (bits & (1 << act)) != 0;
                        const bool hold = (bits & (1 << (act + 4))) != 0;
                        row.append(hold ? QStringLiteral("hold") : tap ? QStringLiteral("tap") : QStringLiteral("off"));
                    }
                    stages.append(row);
                }
                entries.append(QJsonObject {
                    {QStringLiteral("make1"), (static_cast<quint8>(dks[off]) ? static_cast<quint8>(dks[off]) / 10.0 : 0.8)},
                    {QStringLiteral("make2"), (static_cast<quint8>(dks[off + 1]) ? static_cast<quint8>(dks[off + 1]) / 10.0 : 2.6)},
                    {QStringLiteral("break1"), (static_cast<quint8>(dks[off + 2]) ? static_cast<quint8>(dks[off + 2]) / 10.0 : 2.6)},
                    {QStringLiteral("break2"), (static_cast<quint8>(dks[off + 3]) ? static_cast<quint8>(dks[off + 3]) / 10.0 : 0.8)},
                    {QStringLiteral("actions"), actions},
                    {QStringLiteral("stages"), stages},
                });
            }
            return entries;
        };

        if (method == QStringLiteral("dks.set")) {
            auto writeEntry = [&dks](int slot, const QJsonObject &entry) {
                const int off = slot * 16;
                auto putMm = [&dks, off](int byte, const QJsonObject &object, const char *key, double fallback) {
                    const double value = object.contains(QLatin1String(key)) ? object.value(QLatin1String(key)).toDouble() : fallback;
                    dks[off + byte] = static_cast<char>(qBound(1, qRound(value * 10.0), 36));
                };
                putMm(0, entry, "make1", 0.8);
                putMm(1, entry, "make2", 2.6);
                putMm(2, entry, "break1", 2.6);
                putMm(3, entry, "break2", 0.8);
                const QJsonArray actions = entry.value(QStringLiteral("actions")).toArray();
                for (int i = 0; i < 4; ++i) {
                    dks[off + 4 + i * 2] = 0;
                    dks[off + 5 + i * 2] = static_cast<char>(qBound(0, i < actions.size() ? actions.at(i).toInt() : 0, 255));
                }
                const QJsonArray stages = entry.value(QStringLiteral("stages")).toArray();
                for (int st = 0; st < 4; ++st) {
                    const QJsonArray row = st < stages.size() ? stages.at(st).toArray() : QJsonArray {};
                    quint8 bits = 0;
                    for (int act = 0; act < 4; ++act) {
                        const QString mode = act < row.size() ? row.at(act).toString() : QStringLiteral("off");
                        if (mode == QStringLiteral("tap"))
                            bits |= (1 << act);
                        else if (mode == QStringLiteral("hold"))
                            bits |= (1 << (act + 4));
                    }
                    dks[off + 12 + st] = static_cast<char>(bits);
                }
            };

            const QJsonArray table = params.value(QStringLiteral("entries")).toArray();
            if (!table.isEmpty()) {
                if (table.size() != 64) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("entries must contain 64 objects");
                    return {};
                }
                for (int slot = 0; slot < 64; ++slot)
                    writeEntry(slot, table.at(slot).toObject());
            } else {
                const int slot = params.value(QStringLiteral("slot")).toInt(-1);
                if (slot < 0 || slot >= 64) {
                    if (errorCode)
                        *errorCode = QStringLiteral("invalid_params");
                    if (errorMessage)
                        *errorMessage = QStringLiteral("DKS slot 0..63 is required");
                    return {};
                }
                writeEntry(slot, params.value(QStringLiteral("entry")).toObject());
            }
            const HidReply write = writeWithRetry(proto::SetDks, 1024, dks);
            if (!write.ok()) {
                if (errorCode)
                    *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = write.error;
                return {};
            }
        }
        return {{QStringLiteral("entries"), entriesJson()}};
    }

    if (method == QStringLiteral("calibration.start")) {
        if (m_musicEnabled) {
            if (errorCode)
                *errorCode = QStringLiteral("device_busy");
            if (errorMessage)
                *errorMessage = QStringLiteral("music capture is running");
            return {};
        }
        if (!m_transport.isOpen()) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("keyboard is not connected");
            return {};
        }
        if (m_calibrating)
            return {{QStringLiteral("active"), true}};

        const HidReply reply = calibrationCommand(proto::CalibrationV2On);
        if (!reply.ok()) {
            // The start may have reached the device even if the ack was lost.
            m_transport.sendOneWay(proto::CalibrationV2Off);
            if (errorCode)
                *errorCode = reply.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = reply.error;
            return {};
        }
        m_calibrating = true;
        m_calibrationSamples = 0;
        m_calibrationLastSlot = -1;
        m_calibrationLastStatus = -1;
        m_calibrationError.clear();
        m_calibrationStatus.clear();
        for (const int slot : CalibrationSlots)
            m_calibrationStatus.insert(slot, 0);
        m_calibrationTimer.start(50);
        if (!m_sleeping)
            m_timer.start(5000);
        publish();
        publishCalibration();
        return {{QStringLiteral("active"), true}};
    }

    if (method == QStringLiteral("calibration.cancel")) {
        if (!m_transport.isOpen()) {
            m_calibrationTimer.stop();
            stopSimulation();
            m_calibrating = false;
            m_calibrationSamples = 0;
            m_calibrationLastSlot = -1;
            m_calibrationLastStatus = -1;
            m_calibrationStatus.clear();
            m_calibrationError.clear();
            publishCalibration();
            return {{QStringLiteral("active"), false}};
        }

        const HidReply reply = calibrationCommand(proto::CalibrationV2Off);
        if (!reply.ok()) {
            // The stop command is sometimes not acknowledged; a one-way
            // report still ends the calibration stream.
            QString fallbackError;
            if (!m_transport.sendOneWay(proto::CalibrationV2Off, &fallbackError)) {
                if (errorCode)
                    *errorCode = QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = fallbackError;
                return {};
            }
        }
        m_calibrationTimer.stop();
        stopSimulation();
        m_calibrating = false;
        m_calibrationSamples = 0;
        m_calibrationLastSlot = -1;
        m_calibrationLastStatus = -1;
        m_calibrationStatus.clear();
        m_calibrationError.clear();
        if (!m_sleeping)
            m_timer.start(3000);
        publish();
        publishCalibration();
        return {{QStringLiteral("active"), false}};
    }

    if (method == QStringLiteral("calibration.simulation")) {
        const bool enabled = params.value(QStringLiteral("enabled")).toBool(false);
        if (!enabled) {
            stopSimulation();
            publish();
            publishCalibration();
            return {{QStringLiteral("simulating"), false}};
        }
        if (!m_transport.isOpen()) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("keyboard is not connected");
            return {};
        }
        if (m_simulating)
            return {{QStringLiteral("simulating"), true}};

        const HidReply reply = calibrationCommand(proto::SimulationOn, 1200);
        if (!reply.ok()) {
            m_transport.sendOneWay(proto::SimulationOff);
            if (errorCode)
                *errorCode = reply.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = reply.error;
            return {};
        }
        m_simulating = true;
        publish();
        publishCalibration();
        return {{QStringLiteral("simulating"), true}};
    }

    if (method == QStringLiteral("music.sources")) {
        QJsonArray sources;
        QString error;
        if (!musicSources(&sources, &error)) {
            if (errorCode)
                *errorCode = QStringLiteral("pipewire_unavailable");
            if (errorMessage)
                *errorMessage = error;
            return {};
        }
        return {{QStringLiteral("sources"), sources}};
    }

    if (method == QStringLiteral("music.get"))
        return musicJson();

    if (method == QStringLiteral("music.configure")) {
        applyMusicConfig(&m_musicConfig, params);
        m_musicAutostartTried = false;
        saveMusicConfig();
        maybeAutostartMusic();
        publish();
        return musicJson();
    }

    if (method == QStringLiteral("music.stop")) {
        stopMusic(true);
        return musicJson();
    }

    if (method == QStringLiteral("music.start")) {
        if (!m_transport.isOpen()) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("keyboard is not connected");
            return {};
        }
        const int nodeId = params.value(QStringLiteral("nodeId")).toVariant().toInt();
        if (nodeId <= 0) {
            if (errorCode)
                *errorCode = QStringLiteral("invalid_params");
            if (errorMessage)
                *errorMessage = QStringLiteral("nodeId is required");
            return {};
        }

        QJsonArray sources;
        QString listError;
        QString app;
        QString media;
        if (musicSources(&sources, &listError)) {
            for (const QJsonValue &value : sources) {
                const QJsonObject source = value.toObject();
                if (source.value(QStringLiteral("nodeId")).toVariant().toInt() == nodeId) {
                    app = source.value(QStringLiteral("app")).toString();
                    media = source.value(QStringLiteral("media")).toString();
                    break;
                }
            }
        }

        QString error;
        applyMusicConfig(&m_musicConfig, params);
        saveMusicConfig();
        startMusic(nodeId, app, media, &error);
        if (!m_musicEnabled) {
            if (errorCode)
                *errorCode = QStringLiteral("music_failed");
            if (errorMessage)
                *errorMessage = error.isEmpty() ? QStringLiteral("could not start capture") : error;
            return {};
        }
        return musicJson();
    }

    if (method == QStringLiteral("macro.get") || method == QStringLiteral("macro.set")) {
        if (!m_transport.isOpen()) {
            QString reconnectError;
            connectDevice(&reconnectError);
        }
        if (!m_transport.isOpen()) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("keyboard is not connected");
            return {};
        }

        if (method == QStringLiteral("macro.get")) {
            const HidReply table = m_transport.transact(proto::GetMacro, MacroSlots * 4);
            if (!table.ok()) {
                if (errorCode)
                    *errorCode = table.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
                if (errorMessage)
                    *errorMessage = table.error;
                return {};
            }

            QJsonArray macros;
            for (int slot = 0; slot < MacroSlots; ++slot) {
                const int off = slot * 4;
                quint32 address = 0;
                if (table.data.size() >= off + 4) {
                    address = static_cast<quint8>(table.data[off])
                              | (static_cast<quint8>(table.data[off + 1]) << 8)
                              | (static_cast<quint8>(table.data[off + 2]) << 16)
                              | (static_cast<quint8>(table.data[off + 3]) << 24);
                }

                QJsonArray steps;
                int bytes = 0;
                if (address != 0 && address < 65535) {
                    const HidReply first = m_transport.transact(proto::GetMacro, 24, {}, {}, 650,
                                                                static_cast<int>(address));
                    if (first.ok() && first.data.size() >= 4) {
                        const int words = static_cast<quint8>(first.data[0])
                                          | (static_cast<quint8>(first.data[1]) << 8);
                        const int byteLen = 4 + words * 2;
                        if (byteLen > 4 && byteLen <= MacroBytes + 4) {
                            QByteArray block = first.data.left(qMin(24, byteLen));
                            if (byteLen > 24) {
                                const HidReply rest = m_transport.transact(proto::GetMacro, byteLen - 24, {}, {},
                                                                           650, static_cast<int>(address) + 24);
                                if (rest.ok())
                                    block.append(rest.data.left(byteLen - 24));
                            }
                            steps = macroStepsJson(block);
                            bytes = block.size();
                        }
                    }
                }
                macros.append(QJsonObject {
                    {QStringLiteral("id"), slot},
                    {QStringLiteral("address"), static_cast<double>(address)},
                    {QStringLiteral("bytes"), bytes},
                    {QStringLiteral("steps"), steps},
                });
            }
            if (!m_sleeping)
                m_timer.start(PollIntervalMs);
            return {{QStringLiteral("macros"), macros}, {QStringLiteral("limit"), MacroBytes}};
        }

        const QJsonArray macros = params.value(QStringLiteral("macros")).toArray();
        QByteArray pointers(MacroSlots * 4, '\0');
        QByteArray blocks;
        for (const QJsonValue &value : macros) {
            const QJsonObject entry = value.toObject();
            const int id = entry.value(QStringLiteral("id")).toInt(-1);
            if (id < 0 || id >= MacroSlots)
                continue;
            const QByteArray block = encodeMacroBlock(entry.value(QStringLiteral("steps")).toArray());
            if (block.isEmpty())
                continue;
            if (blocks.size() + block.size() > MacroBytes) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("macro memory limit is %1 bytes").arg(MacroBytes);
                return {};
            }
            const quint32 address = 400 + static_cast<quint32>(blocks.size());
            pointers[id * 4] = static_cast<char>(address & 0xFF);
            pointers[id * 4 + 1] = static_cast<char>((address >> 8) & 0xFF);
            pointers[id * 4 + 2] = static_cast<char>((address >> 16) & 0xFF);
            pointers[id * 4 + 3] = static_cast<char>((address >> 24) & 0xFF);
            blocks.append(block);
        }

        HidReply write = m_transport.transact(proto::SetMacro, MacroSlots * 4, pointers, {}, 650, 0,
                                             blocks.isEmpty());
        if (write.ok() && !blocks.isEmpty())
            write = m_transport.transact(proto::SetMacro, blocks.size(), blocks, {}, 650, 400, true);
        if (!write.ok()) {
            if (errorCode)
                *errorCode = write.sleeping ? QStringLiteral("sleeping") : QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = write.error;
            return {};
        }
        if (!m_sleeping)
            m_timer.start(PollIntervalMs);
        return {{QStringLiteral("ok"), true}, {QStringLiteral("bytes"), blocks.size()}};
    }

    if (method == QStringLiteral("device.reset")) {
        const int scope = params.value(QStringLiteral("scope")).toInt(255);
        if (scope != 1 && scope != 2 && scope != 4 && scope != 5 && scope != 255) {
            if (errorCode)
                *errorCode = QStringLiteral("invalid_params");
            if (errorMessage)
                *errorMessage = QStringLiteral("scope must be 1, 2, 4, 5 or 255");
            return {};
        }
        if (!m_transport.isOpen()) {
            if (errorCode)
                *errorCode = QStringLiteral("no_device");
            if (errorMessage)
                *errorMessage = QStringLiteral("device is not connected");
            return {};
        }
        QString error;
        if (!m_transport.factoryReset(static_cast<quint8>(scope), &error)) {
            if (errorCode)
                *errorCode = QStringLiteral("device_error");
            if (errorMessage)
                *errorMessage = error;
            return {};
        }
        return {{QStringLiteral("ok"), true}, {QStringLiteral("scope"), scope}};
    }

    if (method == QStringLiteral("device.refresh")) {
        if (!m_transport.isOpen()) {
            QString error;
            if (!connectDevice(&error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("no_device");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
        } else {
            QString error;
            refresh(&error);
        }
        return status();
    }


    if (method == QStringLiteral("profile.list") || method == QStringLiteral("profile.save")
        || method == QStringLiteral("profile.load") || method == QStringLiteral("backup.export")
        || method == QStringLiteral("backup.restore")) {
        auto invoke = [this](const QString &name, const QJsonObject &args, QString *err) -> QJsonObject {
            QString ec;
            QString em;
            const QJsonObject result = handle(name, args, &ec, &em);
            if (!result.isEmpty())
                return result;
            if (err)
                *err = em.isEmpty() ? ec : em;
            return {};
        };
        QJsonObject store;
        QString storeError;
        if (!profiles::loadStore(&store, &storeError)) {
            if (errorCode)
                *errorCode = QStringLiteral("profile_io");
            if (errorMessage)
                *errorMessage = storeError;
            return {};
        }
        const QJsonObject macroNames = store.value(QStringLiteral("macroNames")).toObject();
        auto capture = [&](QJsonObject *snap, QString *err) -> bool {
            const QJsonObject status = invoke(QStringLiteral("device.refresh"), {}, err);
            if (status.isEmpty())
                return false;
            if (!status.value(QStringLiteral("game")).isObject()) {
                if (err)
                    *err = QStringLiteral("game mode unavailable");
                return false;
            }
            const QJsonObject led = invoke(QStringLiteral("led.get"), {}, err);
            if (led.isEmpty())
                return false;
            const QJsonObject custom = invoke(QStringLiteral("led.custom.get"), {}, err);
            if (custom.isEmpty())
                return false;
            const QJsonObject base = invoke(QStringLiteral("keys.get"), {{QStringLiteral("fn"), false}}, err);
            if (base.isEmpty())
                return false;
            const QJsonObject fn = invoke(QStringLiteral("keys.get"), {{QStringLiteral("fn"), true}}, err);
            if (fn.isEmpty())
                return false;
            const QJsonObject rt = invoke(QStringLiteral("rt.get"), {}, err);
            if (rt.isEmpty())
                return false;
            const QJsonObject dks = invoke(QStringLiteral("dks.get"), {}, err);
            if (dks.isEmpty())
                return false;
            const QJsonObject macros = invoke(QStringLiteral("macro.get"), {}, err);
            if (macros.isEmpty())
                return false;
            QJsonArray macroList;
            for (const QJsonValue &value : macros.value(QStringLiteral("macros")).toArray()) {
                const QJsonObject item = value.toObject();
                const int id = item.value(QStringLiteral("id")).toInt();
                QString name = macroNames.value(QString::number(id)).toString();
                if (name.isEmpty())
                    name = item.value(QStringLiteral("name")).toString();
                macroList.append(QJsonObject {
                    {QStringLiteral("id"), id},
                    {QStringLiteral("name"), name},
                    {QStringLiteral("steps"), item.value(QStringLiteral("steps")).toArray()},
                });
            }
            const QJsonObject device = status.value(QStringLiteral("device")).toObject();
            *snap = QJsonObject {
                {QStringLiteral("schema"), profiles::newSchema()},
                {QStringLiteral("savedAt"), QDateTime::currentDateTimeUtc().toString(QStringLiteral("yyyy-MM-ddTHH:mm:ss"))},
                {QStringLiteral("fwVersion"), device.value(QStringLiteral("firmware")).toString()},
                {QStringLiteral("rtPrecision"), rt.value(QStringLiteral("rtPrecision")).toInt()},
                {QStringLiteral("game"), status.value(QStringLiteral("game")).toObject()},
                {QStringLiteral("led"), led},
                {QStringLiteral("customLed"), custom.value(QStringLiteral("colors")).toArray()},
                {QStringLiteral("keysBase"), base.value(QStringLiteral("bindings")).toArray()},
                {QStringLiteral("keysFn"), fn.value(QStringLiteral("bindings")).toArray()},
                {QStringLiteral("rt"), rt.value(QStringLiteral("entries")).toArray()},
                {QStringLiteral("dks"), dks.value(QStringLiteral("entries")).toArray()},
                {QStringLiteral("macros"), macroList},
            };
            return true;
        };
        auto apply = [&](const QJsonObject &snapshot, QString *err) -> bool {
            QJsonObject normalized;
            if (!profiles::normalizeSnapshot(snapshot, macroNames, &normalized, err))
                return false;
            const auto step = [&](const char *name, const QJsonObject &args) {
                return !invoke(QLatin1String(name), args, err).isEmpty();
            };
            if (normalized.value(QStringLiteral("game")).isObject()
                && !step("game.set", normalized.value(QStringLiteral("game")).toObject()))
                return false;
            if (normalized.value(QStringLiteral("led")).isObject()
                && !step("led.set", normalized.value(QStringLiteral("led")).toObject()))
                return false;
            if (normalized.value(QStringLiteral("customLed")).isArray()
                && !step("led.custom.set", {{QStringLiteral("colors"), normalized.value(QStringLiteral("customLed"))}}))
                return false;
            if (normalized.value(QStringLiteral("keysBase")).isArray()
                && !step("keys.set", {{QStringLiteral("fn"), false}, {QStringLiteral("bindings"), normalized.value(QStringLiteral("keysBase"))}}))
                return false;
            if (normalized.value(QStringLiteral("keysFn")).isArray()
                && !step("keys.set", {{QStringLiteral("fn"), true}, {QStringLiteral("bindings"), normalized.value(QStringLiteral("keysFn"))}}))
                return false;
            if (normalized.value(QStringLiteral("rt")).isArray()
                && !step("rt.set", {{QStringLiteral("entries"), normalized.value(QStringLiteral("rt"))}}))
                return false;
            if (normalized.value(QStringLiteral("dks")).isArray()
                && !step("dks.set", {{QStringLiteral("entries"), normalized.value(QStringLiteral("dks"))}}))
                return false;
            if (normalized.value(QStringLiteral("macros")).isArray()) {
                QJsonArray macros;
                for (const QJsonValue &value : normalized.value(QStringLiteral("macros")).toArray()) {
                    const QJsonObject item = value.toObject();
                    macros.append(QJsonObject {
                        {QStringLiteral("id"), item.value(QStringLiteral("id")).toInt()},
                        {QStringLiteral("steps"), item.value(QStringLiteral("steps")).toArray()},
                    });
                }
                if (!step("macro.set", {{QStringLiteral("macros"), macros}}))
                    return false;
            }
            return true;
        };

        if (method == QStringLiteral("profile.list")) {
            return store;
        }
        QString error;
        if (method == QStringLiteral("profile.save")) {
            const int slot = params.value(QStringLiteral("slot")).toInt(-1);
            if (slot < 0 || slot >= 4) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("slot must be 0..3");
                return {};
            }
            QJsonObject snapshot;
            if (!capture(&snapshot, &error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("capture_failed");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
            QJsonArray profiles = store.value(QStringLiteral("profiles")).toArray();
            while (profiles.size() < 4)
                profiles.append(QJsonValue(QJsonValue::Null));
            profiles[slot] = snapshot;
            store[QStringLiteral("profiles")] = profiles;
            store[QStringLiteral("active")] = slot;
            if (params.contains(QStringLiteral("name"))) {
                QJsonArray names = store.value(QStringLiteral("names")).toArray();
                while (names.size() < 4)
                    names.append(QString());
                names[slot] = params.value(QStringLiteral("name")).toString();
                store[QStringLiteral("names")] = names;
            }
            if (!profiles::saveStore(store, &error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("profile_io");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
            return store;
        }
        if (method == QStringLiteral("profile.load")) {
            const int slot = params.value(QStringLiteral("slot")).toInt(-1);
            if (slot < 0 || slot >= 4) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("slot must be 0..3");
                return {};
            }
            const QJsonArray profiles = store.value(QStringLiteral("profiles")).toArray();
            if (slot >= profiles.size() || profiles.at(slot).isNull()) {
                if (errorCode)
                    *errorCode = QStringLiteral("empty_profile");
                if (errorMessage)
                    *errorMessage = QStringLiteral("profile slot is empty");
                return {};
            }
            if (!apply(profiles.at(slot).toObject(), &error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("apply_failed");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
            store[QStringLiteral("active")] = slot;
            profiles::saveStore(store, &error);
            return store;
        }
        if (method == QStringLiteral("backup.export")) {
            QJsonObject snapshot;
            if (!capture(&snapshot, &error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("capture_failed");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
            QString target = params.value(QStringLiteral("path")).toString();
            if (target.isEmpty()) {
                const QString stamp = snapshot.value(QStringLiteral("savedAt")).toString().replace(QLatin1Char(':'), QLatin1Char('-')).replace(QLatin1Char('T'), QLatin1Char('-'));
                target = profiles::configDir() + QStringLiteral("/backups/io-type84-backup-%1.json").arg(stamp);
            } else if (target.startsWith(QStringLiteral("~/"))) {
                target = QDir::homePath() + target.mid(1);
            }
            target = QDir::cleanPath(target);
            if (!QDir().mkpath(QFileInfo(target).absolutePath())) {
                if (errorCode)
                    *errorCode = QStringLiteral("profile_io");
                if (errorMessage)
                    *errorMessage = QStringLiteral("cannot create backup directory");
                return {};
            }
            QSaveFile file(target);
            if (!file.open(QIODevice::WriteOnly)
                || file.write(QJsonDocument(snapshot).toJson(QJsonDocument::Indented)) < 0
                || !file.commit()) {
                if (errorCode)
                    *errorCode = QStringLiteral("profile_io");
                if (errorMessage)
                    *errorMessage = QStringLiteral("cannot write %1").arg(target);
                return {};
            }
            return {{QStringLiteral("ok"), true}, {QStringLiteral("path"), target}};
        }
        if (method == QStringLiteral("backup.restore")) {
            QString target = params.value(QStringLiteral("path")).toString();
            if (target.startsWith(QStringLiteral("~/")))
                target = QDir::homePath() + target.mid(1);
            QFile file(QDir::cleanPath(target));
            if (!file.open(QIODevice::ReadOnly)) {
                if (errorCode)
                    *errorCode = QStringLiteral("profile_io");
                if (errorMessage)
                    *errorMessage = QStringLiteral("cannot read %1").arg(target);
                return {};
            }
            const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
            if (!document.isObject()) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("invalid JSON");
                return {};
            }
            if (!apply(document.object(), &error)) {
                if (errorCode)
                    *errorCode = QStringLiteral("apply_failed");
                if (errorMessage)
                    *errorMessage = error;
                return {};
            }
            return {{QStringLiteral("ok"), true}, {QStringLiteral("path"), QDir::cleanPath(target)}};
        }
    }

    if (errorCode)
        *errorCode = QStringLiteral("unknown_method");
    if (errorMessage)
        *errorMessage = QStringLiteral("unknown method: %1").arg(method);
    return {};
}
