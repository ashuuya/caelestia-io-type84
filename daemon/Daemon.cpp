// SPDX-License-Identifier: GPL-3.0-or-later

#include <QJsonArray>
#include <QThread>
#include <QVector>
#include "Daemon.h"

#include "HidDiscovery.h"

#include <QJsonDocument>
#include <QProcess>

#include <algorithm>
#include <cmath>

namespace {

const QVector<int> MusicSlots {
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 99, 104, 107,
    16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 92, 103, 105,
    32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 60, 106, 108,
    48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 76,
    64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 90,
    80, 81, 82, 83, 84, 85, 87, 88, 89, 91,
};

const QVector<double> MusicBands { 60, 120, 250, 400, 700, 1000, 1600, 2500, 4000, 6300, 9000, 12000 };

QJsonArray pwDump()
{
    QProcess process;
    process.start(QStringLiteral("pw-dump"), {});
    if (!process.waitForFinished(2000))
        return {};
    return QJsonDocument::fromJson(process.readAllStandardOutput()).array();
}

struct Rgb {
    int r;
    int g;
    int b;
};

Rgb hsvColor(double hue, double saturation, double value)
{
    const double h = hue * 6.0;
    const int sector = static_cast<int>(h) % 6;
    const double f = h - static_cast<int>(h);
    const double p = value * (1.0 - saturation);
    const double q = value * (1.0 - saturation * f);
    const double t = value * (1.0 - saturation * (1.0 - f));
    double r = 0;
    double g = 0;
    double b = 0;
    switch (sector) {
    case 0: r = value; g = t; b = p; break;
    case 1: r = q; g = value; b = p; break;
    case 2: r = p; g = value; b = t; break;
    case 3: r = p; g = q; b = value; break;
    case 4: r = t; g = p; b = value; break;
    default: r = value; g = p; b = q; break;
    }
    return {static_cast<int>(r * 255), static_cast<int>(g * 255), static_cast<int>(b * 255)};
}

double goertzel(const QVector<double> &samples, double freq, double rate)
{
    const int n = samples.size();
    if (n == 0)
        return 0;
    const double coeff = 2.0 * std::cos(2.0 * M_PI * freq / rate);
    double q1 = 0;
    double q2 = 0;
    for (double sample : samples) {
        const double q0 = coeff * q1 - q2 + sample;
        q2 = q1;
        q1 = q0;
    }
    return std::sqrt(std::max(0.0, q1 * q1 + q2 * q2 - q1 * q2 * coeff)) / n;
}

int findRecordNode()
{
    const QJsonArray dump = pwDump();
    for (const QJsonValue &value : dump) {
        const QJsonObject object = value.toObject();
        const QJsonObject props = object.value(QStringLiteral("info")).toObject().value(QStringLiteral("props")).toObject();
        if (props.value(QStringLiteral("node.name")).toString() == QStringLiteral("caelestia-io-type84-music"))
            return object.value(QStringLiteral("id")).toVariant().toInt();
    }
    return 0;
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
    int done = 0;
    int inProgress = 0;
    int waiting = 0;
    for (auto it = m_calibrationStatus.cbegin(); it != m_calibrationStatus.cend(); ++it) {
        statuses.insert(QString::number(it.key()), it.value());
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
    m_calibrationTimer.setSingleShot(true);
    connect(&m_calibrationTimer, &QTimer::timeout, this, &Daemon::pollCalibration);
    connect(&m_transport, &HidTransport::sleepChanged, this, [this](bool sleeping) {
        m_sleeping = sleeping;
        m_error = sleeping ? QStringLiteral("sleeping") : QString();
        publish();
    });
    m_musicTimer.setInterval(50);
    connect(&m_musicTimer, &QTimer::timeout, this, &Daemon::sendMusicTick);
    connect(&m_musicRecord, &QProcess::readyReadStandardOutput, this, &Daemon::readMusicAudio);
}

Daemon::~Daemon()
{
    m_calibrationTimer.stop();
    if (m_calibrating && m_transport.isOpen())
        m_transport.sendOneWay(proto::CalibrationV2Off);
    if (m_simulating && m_transport.isOpen())
        m_transport.sendOneWay(proto::SimulationOff);
    m_musicTimer.stop();
    if (m_musicRecord.state() != QProcess::NotRunning) {
        m_musicRecord.kill();
        m_musicRecord.waitForFinished(300);
    }
    if (m_musicEnabled && m_transport.isOpen())
        m_transport.clearLedData();
}

void Daemon::start()
{
    tick();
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
    };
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
        if (node == QStringLiteral("caelestia-io-type84-music"))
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

    // A restarted player leaves its old node behind; keep the newest one by serial,
    // because node ids are reused while serials only grow.
    QJsonArray deduped;
    for (int i = 0; i < out.size(); ++i) {
        const QJsonObject candidate = out.at(i).toObject();
        bool superseded = false;
        for (int j = 0; j < out.size(); ++j) {
            if (i == j)
                continue;
            const QJsonObject other = out.at(j).toObject();
            if (other.value(QStringLiteral("app")) == candidate.value(QStringLiteral("app"))
                && other.value(QStringLiteral("media")) == candidate.value(QStringLiteral("media"))
                && other.value(QStringLiteral("serial")).toVariant().toLongLong() > candidate.value(QStringLiteral("serial")).toVariant().toLongLong()) {
                superseded = true;
                break;
            }
        }
        if (!superseded)
            deduped.append(candidate);
    }

    if (sources)
        *sources = deduped;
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

    m_musicPcm.clear();
    m_musicBands = QVector<double>(MusicBands.size(), 0.0);
    m_musicQuietTicks = 0;
    m_musicLevel = 0;
    m_musicFrames = 0;
    m_musicError.clear();
    m_musicNodeId = nodeId;
    m_musicApp = app;
    m_musicMedia = media;

    m_musicRecord.setProcessChannelMode(QProcess::SeparateChannels);
    m_musicRecord.start(QStringLiteral("pw-record"), {
        QStringLiteral("-P"), QStringLiteral("node.autoconnect=false node.name=caelestia-io-type84-music"),
        QStringLiteral("--format"), QStringLiteral("s16"),
        QStringLiteral("--rate"), QStringLiteral("48000"),
        QStringLiteral("--channels"), QStringLiteral("2"),
        QStringLiteral("-"),
    });
    if (!m_musicRecord.waitForStarted(2000)) {
        m_musicError = QStringLiteral("pw-record failed");
        if (error)
            *error = m_musicError;
        m_musicRecord.kill();
        return;
    }

    int recordNode = 0;
    for (int attempt = 0; attempt < 25 && recordNode == 0; ++attempt) {
        QThread::msleep(80);
        recordNode = findRecordNode();
    }
    if (recordNode == 0) {
        m_musicError = QStringLiteral("capture node not ready");
        if (error)
            *error = m_musicError;
        m_musicRecord.kill();
        m_musicRecord.waitForFinished(300);
        return;
    }
    m_musicRecNodeId = recordNode;

    QProcess link;
    link.start(QStringLiteral("pw-link"), {QString::number(nodeId), QString::number(recordNode)});
    if (!link.waitForFinished(2000) || link.exitCode() != 0) {
        m_musicError = QStringLiteral("pw-link failed: %1").arg(QString::fromLocal8Bit(link.readAllStandardError()).trimmed());
        if (error)
            *error = m_musicError;
        m_musicRecord.kill();
        m_musicRecord.waitForFinished(300);
        return;
    }

    m_musicEnabled = true;
    m_musicTimer.start();
    publish();
}

void Daemon::stopMusic(bool sendClear, const QString &reason)
{
    m_musicTimer.stop();
    if (m_musicRecord.state() != QProcess::NotRunning) {
        m_musicRecord.kill();
        m_musicRecord.waitForFinished(300);
    }
    m_musicRecord.close();

    if (sendClear && m_transport.isOpen())
        m_transport.clearLedData();

    const bool wasEnabled = m_musicEnabled;
    m_musicEnabled = false;
    m_musicNodeId = 0;
    m_musicRecNodeId = 0;
    m_musicPcm.clear();
    m_musicBands = QVector<double>(MusicBands.size(), 0.0);
    m_musicLevel = 0;
    m_musicQuietTicks = 0;
    m_musicApp.clear();
    m_musicMedia.clear();
    m_musicError = reason;
    if (wasEnabled)
        publish();
}

void Daemon::readMusicAudio()
{
    m_musicPcm.append(m_musicRecord.readAllStandardOutput());
    constexpr int Keep = 48000 * 4 / 2;
    if (m_musicPcm.size() > Keep)
        m_musicPcm.remove(0, m_musicPcm.size() - Keep);
}

void Daemon::sendMusicTick()
{
    if (!m_musicEnabled)
        return;
    if (!m_transport.isOpen()) {
        stopMusic(false, QStringLiteral("no_device"));
        return;
    }
    if (m_musicPcm.size() < 4096)
        return;

    const QByteArray window = m_musicPcm.right(4096);
    m_musicPcm.clear();

    const auto *samples = reinterpret_cast<const qint16 *>(window.constData());
    constexpr int Frames = 1024;
    QVector<double> mono(Frames);
    double energy = 0;
    for (int i = 0; i < Frames; ++i) {
        const double left = samples[i * 2];
        const double right = samples[i * 2 + 1];
        mono[i] = (left + right) / 65536.0;
        energy += mono[i] * mono[i];
    }
    const double rms = std::sqrt(energy / Frames);

    for (int i = 0; i < MusicBands.size(); ++i) {
        const double magnitude = goertzel(mono, MusicBands.at(i), 48000.0);
        const double db = 20.0 * std::log10(magnitude + 1e-9);
        const double value = std::clamp((db + 55.0) / 55.0, 0.0, 1.0);
        m_musicBands[i] = std::max(value, m_musicBands.at(i) * 0.82);
    }
    m_musicLevel = std::min(1.0, rms * 12.0);

    if (rms < 0.0025)
        ++m_musicQuietTicks;
    else
        m_musicQuietTicks = 0;
    if (m_musicQuietTicks >= 50) {
        stopMusic(true, QStringLiteral("silence"));
        return;
    }

    QByteArray frame;
    if (m_transport.isDongle()) {
        frame.resize(MusicSlots.size() * 2);
    } else {
        frame.resize(MusicSlots.size() * 4);
    }
    for (int i = 0; i < MusicSlots.size(); ++i) {
        const double value = 0.06 + 0.94 * m_musicBands.at(i % m_musicBands.size());
        const Rgb color = hsvColor(static_cast<double>(i % m_musicBands.size()) / m_musicBands.size(), 0.9, value);
        const int r = color.r;
        const int g = color.g;
        const int b = color.b;
        const int slot = MusicSlots.at(i);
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

    QString error;
    if (!m_transport.sendMusicFrame(frame, &error)) {
        if (error == QStringLiteral("sleeping"))
            stopMusic(false, error);
        return;
    }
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
    m_timer.start(reply.ok() ? (m_sleeping ? 5000 : 30000) : 3000);
    return reply;
}

void Daemon::tick()
{
    if (m_calibrating) {
        m_timer.start(5000);
        return;
    }
    if (!m_transport.isOpen()) {
        QString error;
        if (connectDevice(&error)) {
            m_error.clear();
            m_timer.start(30000);
        } else {
            m_error = error;
            m_timer.start(3000);
        }
        return;
    }

    QString error;
    const bool refreshed = refresh(&error);
    if (!refreshed && error != QStringLiteral("sleeping") && error != QStringLiteral("timeout")) {
        m_error = error;
        disconnectDevice();
        m_timer.start(3000);
        return;
    }
    m_timer.start(m_sleeping ? 5000 : 30000);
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

    if (method == QStringLiteral("keys.get") || method == QStringLiteral("keys.set")) {
        const bool fn = params.value(QStringLiteral("fn")).toBool();
        const quint8 getCommand = fn ? proto::GetFn : proto::GetKey;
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
                {QStringLiteral("colorMode"), static_cast<quint8>(raw[8])},
                {QStringLiteral("brightness"), static_cast<quint8>(raw[9])},
                {QStringLiteral("speed"), static_cast<quint8>(raw[10])},
                {QStringLiteral("direction"), static_cast<quint8>(raw[11])},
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
            const int slot = params.value(QStringLiteral("slot")).toInt(-1);
            if (slot < 0 || slot >= 128) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("slot 0..127 is required");
                return {};
            }
            const int off = slot * 8;
            if (params.contains(QStringLiteral("axisType")))
                rt[off] = static_cast<char>(qBound(0, params.value(QStringLiteral("axisType")).toInt(), 255));
            quint8 flags = static_cast<quint8>(rt[off + 1]);
            if (params.contains(QStringLiteral("wholeFast")))
                flags = params.value(QStringLiteral("wholeFast")).toBool() ? (flags | 0x01) : (flags & ~0x01);
            if (params.contains(QStringLiteral("rampage")))
                flags = params.value(QStringLiteral("rampage")).toBool() ? (flags | 0x02) : (flags & ~0x02);
            rt[off + 1] = static_cast<char>(flags);
            auto putU16 = [&rt, off](int byteOffset, double value, double scale) {
                const int raw = qBound(0, qRound(value * scale), 65535);
                rt[off + byteOffset] = static_cast<char>(raw & 0xFF);
                rt[off + byteOffset + 1] = static_cast<char>((raw >> 8) & 0xFF);
            };
            if (params.contains(QStringLiteral("trigger")))
                putU16(2, params.value(QStringLiteral("trigger")).toDouble(), triggerScale);
            if (params.contains(QStringLiteral("pressRt")))
                putU16(4, params.value(QStringLiteral("pressRt")).toDouble(), rtScale);
            if (params.contains(QStringLiteral("releaseRt")))
                putU16(6, params.value(QStringLiteral("releaseRt")).toDouble(), rtScale);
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
            const int slot = params.value(QStringLiteral("slot")).toInt(-1);
            const QJsonObject entry = params.value(QStringLiteral("entry")).toObject();
            if (slot < 0 || slot >= 64) {
                if (errorCode)
                    *errorCode = QStringLiteral("invalid_params");
                if (errorMessage)
                    *errorMessage = QStringLiteral("DKS slot 0..63 is required");
                return {};
            }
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
            m_timer.start(m_sleeping ? 5000 : 30000);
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
        m_timer.start(30000);
        return {{QStringLiteral("ok"), true}, {QStringLiteral("bytes"), blocks.size()}};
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

    if (errorCode)
        *errorCode = QStringLiteral("unknown_method");
    if (errorMessage)
        *errorMessage = QStringLiteral("unknown method: %1").arg(method);
    return {};
}
