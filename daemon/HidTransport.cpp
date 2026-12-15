// SPDX-License-Identifier: GPL-3.0-or-later

#include "HidTransport.h"

#include "ProtocolIds.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QSocketNotifier>

#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <poll.h>
#include <sys/file.h>
#include <unistd.h>

namespace {

quint8 at(const QByteArray &data, int index)
{
    return index < data.size() ? static_cast<quint8>(data[index]) : 0;
}

QByteArray normalizedPacket(QByteArray packet)
{
    // Some hubs prepend a zero report id to a 32-byte report.
    if (packet.size() == 33 && at(packet, 0) == 0)
        packet.remove(0, 1);
    return packet;
}

} // namespace

HidTransport::HidTransport(QString runtimeDir, QObject *parent)
    : QObject(parent)
    , m_runtimeDir(std::move(runtimeDir))
{
}

HidTransport::~HidTransport()
{
    close();
}

bool HidTransport::open(const HidNodes &nodes, QString *error)
{
    close();
    m_nodes = nodes;

    m_fd = ::open(qPrintable(nodes.ctrlPath), O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("cannot open %1: %2").arg(nodes.ctrlPath, QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }

    // The dongle's 0xFF59 stream node must stay open and drained: its FIFO
    // accumulates sleep notifications and otherwise stalls the device.
    if (!nodes.streamPath.isEmpty() && nodes.streamPath != nodes.ctrlPath) {
        m_streamFd = ::open(qPrintable(nodes.streamPath), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (m_streamFd < 0) {
            if (error)
                *error = QStringLiteral("cannot open %1: %2").arg(nodes.streamPath, QString::fromLocal8Bit(std::strerror(errno)));
            close();
            return false;
        }
        m_streamNotifier = new QSocketNotifier(m_streamFd, QSocketNotifier::Read, this);
        connect(m_streamNotifier, &QSocketNotifier::activated, this, [this] { drainStream(); });
    }

    m_sleeping = false;
    return true;
}

void HidTransport::close()
{
    disarmWakeWatchers();
    if (m_streamNotifier) {
        m_streamNotifier->setEnabled(false);
        delete m_streamNotifier;
        m_streamNotifier = nullptr;
    }
    if (m_streamFd >= 0) {
        ::close(m_streamFd);
        m_streamFd = -1;
    }
    if (m_fd >= 0) {
        ::close(m_fd);
        m_fd = -1;
    }
    unlock();
}

void HidTransport::setSleeping(bool sleeping)
{
    if (m_sleeping == sleeping)
        return;
    m_sleeping = sleeping;
    if (sleeping)
        armWakeWatchers();
    else
        disarmWakeWatchers();
    emit sleepChanged(sleeping);
}

void HidTransport::notePacket(const QByteArray &packet)
{
    if (isSleepNotification(packet)) {
        setSleeping(true);
        return;
    }
    // Dongle wake notification.
    if (packet.size() >= 3 && at(packet, 0) == 0xA6 && at(packet, 1) == 0xFF && at(packet, 2) == 0x01)
        setSleeping(false);
}

void HidTransport::armWakeWatchers()
{
    disarmWakeWatchers();
    for (const QString &path : m_nodes.inputPaths) {
        const int fd = ::open(qPrintable(path), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0)
            continue;
        auto *notifier = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(notifier, &QSocketNotifier::activated, this, [this] { handleWakeInput(); });
        m_wakeFds.append(fd);
        m_wakeNotifiers.append(notifier);
    }
}

void HidTransport::disarmWakeWatchers()
{
    for (QSocketNotifier *notifier : m_wakeNotifiers) {
        notifier->setEnabled(false);
        delete notifier;
    }
    m_wakeNotifiers.clear();
    for (int fd : m_wakeFds)
        ::close(fd);
    m_wakeFds.clear();
}

void HidTransport::handleWakeInput()
{
    // Any input activity means the keyboard woke up; do not consume the event.
    disarmWakeWatchers();
    setSleeping(false);
}

void HidTransport::drainStream()
{
    if (m_streamFd < 0)
        return;
    char buffer[128];
    for (;;) {
        const ssize_t got = ::read(m_streamFd, buffer, sizeof(buffer));
        if (got > 0) {
            notePacket(normalizedPacket(QByteArray(buffer, static_cast<int>(got))));
            continue;
        }
        if (got < 0 && errno == EINTR)
            continue;
        if (got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
            return;
        // Disconnected stream node: stop the notifier until reconnect.
        if (m_streamNotifier)
            m_streamNotifier->setEnabled(false);
        return;
    }
}

bool HidTransport::lock(QString *error)
{
    if (m_runtimeDir.isEmpty())
        return true;
    if (!QDir().mkpath(m_runtimeDir)) {
        if (error)
            *error = QStringLiteral("cannot create %1").arg(m_runtimeDir);
        return false;
    }
    const QString path = m_runtimeDir + QStringLiteral("/hid.lock");
    m_lockFd = ::open(qPrintable(path), O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (m_lockFd < 0) {
        if (error)
            *error = QStringLiteral("cannot open %1: %2").arg(path, QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }
    if (::flock(m_lockFd, LOCK_EX) != 0) {
        if (error)
            *error = QStringLiteral("cannot lock %1: %2").arg(path, QString::fromLocal8Bit(std::strerror(errno)));
        ::close(m_lockFd);
        m_lockFd = -1;
        return false;
    }
    return true;
}

void HidTransport::unlock()
{
    if (m_lockFd >= 0) {
        ::flock(m_lockFd, LOCK_UN);
        ::close(m_lockFd);
        m_lockFd = -1;
    }
}

void HidTransport::drain()
{
    if (m_fd < 0)
        return;

    char buffer[64];
    for (;;) {
        pollfd pfd {m_fd, POLLIN, 0};
        const int ready = ::poll(&pfd, 1, 0);
        if (ready <= 0)
            return;
        const ssize_t got = ::read(m_fd, buffer, sizeof(buffer));
        if (got <= 0)
            return;
        notePacket(normalizedPacket(QByteArray(buffer, static_cast<int>(got))));
    }
}

bool HidTransport::writeAll(const QByteArray &data, QString *error)
{
    qsizetype written = 0;
    while (written < data.size()) {
        const ssize_t sent = ::write(m_fd, data.constData() + written, static_cast<size_t>(data.size() - written));
        if (sent > 0) {
            written += sent;
            continue;
        }
        if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            pollfd pfd {m_fd, POLLOUT, 0};
            if (::poll(&pfd, 1, proto::TransactionTimeoutMs) <= 0) {
                if (error)
                    *error = QStringLiteral("write timeout");
                return false;
            }
            continue;
        }
        if (error)
            *error = QStringLiteral("write failed: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }
    return true;
}

bool HidTransport::isSleepNotification(const QByteArray &packet) const
{
    if (packet.size() < 3 || at(packet, 0) != 0x55 || at(packet, 1) != proto::Notification)
        return false;
    const quint8 code = at(packet, 2);
    return code == 4 || code == 6;
}

bool HidTransport::readPacket(QByteArray &packet, int timeoutMs, QString *error)
{
    pollfd pfd {m_fd, POLLIN, 0};
    const int ready = ::poll(&pfd, 1, timeoutMs);
    if (ready == 0) {
        if (error)
            *error = QStringLiteral("timeout");
        return false;
    }
    if (ready < 0) {
        if (error)
            *error = QStringLiteral("poll failed: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }

    char buffer[64];
    const ssize_t got = ::read(m_fd, buffer, sizeof(buffer));
    if (got < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK)
            return readPacket(packet, timeoutMs, error);
        if (error)
            *error = QStringLiteral("read failed: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
        return false;
    }
    if (got == 0) {
        if (error)
            *error = QStringLiteral("device disconnected");
        return false;
    }

    packet = normalizedPacket(QByteArray(buffer, static_cast<int>(got)));
    return true;
}

bool HidTransport::sendOneWay(quint8 command, QString *error)
{
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("io");
        return false;
    }
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }

    QString lockError;
    if (!lock(&lockError)) {
        if (error)
            *error = lockError;
        return false;
    }

    drain();
    if (m_sleeping) {
        unlock();
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }
    QByteArray packet(std::max(proto::PacketSize, m_nodes.ctrlPad), '\0');
    packet[0] = static_cast<char>(0xAA);
    packet[1] = static_cast<char>(command);

    QString writeError;
    const bool ok = writeAll(packet, &writeError);
    unlock();
    if (!ok && error)
        *error = writeError;
    return ok;
}

bool HidTransport::factoryReset(quint8 scope, QString *error)
{
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("io");
        return false;
    }
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }

    QString lockError;
    if (!lock(&lockError)) {
        if (error)
            *error = lockError;
        return false;
    }

    drain();
    if (m_sleeping) {
        unlock();
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }
    QByteArray packet(std::max(proto::PacketSize, m_nodes.ctrlPad), '\0');
    packet[0] = static_cast<char>(0xAA);
    packet[1] = static_cast<char>(proto::Reset);
    packet[2] = static_cast<char>(scope);

    QString writeError;
    const bool ok = writeAll(packet, &writeError);
    unlock();
    if (!ok && error)
        *error = writeError;
    return ok;
}

bool HidTransport::readCalibrationSamples(QVector<CalibrationSample> *samples, int rtPrecision, QString *error)
{
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("io");
        return false;
    }
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }

    QString lockError;
    if (!lock(&lockError)) {
        if (error)
            *error = lockError;
        return false;
    }

    const double scale = rtPrecision > 0 ? 1000.0 : 100.0;
    bool ok = true;
    for (;;) {
        pollfd pfd {m_fd, POLLIN, 0};
        const int ready = ::poll(&pfd, 1, 0);
        if (ready == 0)
            break;
        if (ready < 0) {
            if (error)
                *error = QStringLiteral("poll failed: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
            ok = false;
            break;
        }

        char buffer[64];
        const ssize_t got = ::read(m_fd, buffer, sizeof(buffer));
        if (got < 0) {
            if (errno == EAGAIN || errno == EWOULDBLOCK)
                break;
            if (error)
                *error = QStringLiteral("read failed: %1").arg(QString::fromLocal8Bit(std::strerror(errno)));
            ok = false;
            break;
        }
        if (got == 0) {
            if (error)
                *error = QStringLiteral("device disconnected");
            ok = false;
            break;
        }

        const QByteArray packet = normalizedPacket(QByteArray(buffer, static_cast<int>(got)));
        notePacket(packet);
        if (m_sleeping)
            continue;

        if (packet.size() < 14 || at(packet, 0) != 0x55 || at(packet, 1) != 0xFB)
            continue;

        CalibrationSample sample;
        sample.slot = at(packet, 2);
        sample.status = at(packet, 3);
        sample.adc = at(packet, 4) | (at(packet, 5) << 8);
        sample.strokeMm = (at(packet, 10) | (at(packet, 11) << 8)) / scale;
        sample.maxStrokeMm = (at(packet, 12) | (at(packet, 13) << 8)) / scale;
        samples->append(sample);
    }

    unlock();
    return ok;
}

HidReply HidTransport::transact(quint8 command, int contentSize, const QByteArray &content,
                                const QByteArray &header, int timeoutMs,
                                int addressStart, bool needLastFlag)
{
    HidReply reply;
    if (m_fd < 0) {
        reply.error = QStringLiteral("io");
        return reply;
    }
    if (contentSize < 0 || contentSize > 4096) {
        reply.error = QStringLiteral("protocol");
        return reply;
    }
    if (m_sleeping) {
        reply.error = QStringLiteral("sleeping");
        reply.sleeping = true;
        return reply;
    }

    QString lockError;
    if (!lock(&lockError)) {
        reply.error = QStringLiteral("io");
        return reply;
    }

    drain();
    if (m_sleeping) {
        reply.error = QStringLiteral("sleeping");
        reply.sleeping = true;
        unlock();
        return reply;
    }

    QByteArray payload(contentSize, '\0');
    if (!content.isEmpty())
        std::memcpy(payload.data(), content.constData(), std::min(content.size(), payload.size()));

    reply.data.resize(contentSize);
    const int packetSize = std::max(proto::PacketSize, m_nodes.ctrlPad);
    int offset = 0;
    bool more = true;

    while (more) {
        const int length = contentSize == 0 ? 0 : std::min(proto::ChunkSize, contentSize - offset);
        const bool last = contentSize == 0 || offset + length >= contentSize;
        const int address = addressStart + offset;

        QByteArray packet(packetSize, '\0');
        if (header.isEmpty()) {
            packet[0] = static_cast<char>(0xAA);
            packet[1] = static_cast<char>(command);
            packet[2] = static_cast<char>(length);
            packet[3] = static_cast<char>(address & 0xFF);
            packet[4] = static_cast<char>((address >> 8) & 0xFF);
            // packet[5] is reserved
            packet[6] = static_cast<char>(needLastFlag && last ? 1 : 0);
            // packet[7] is reserved
        } else {
            std::memcpy(packet.data(), header.constData(), std::min<qsizetype>(8, header.size()));
        }
        if (length > 0)
            std::memcpy(packet.data() + 8, payload.constData() + offset, static_cast<size_t>(length));

        QString writeError;
        if (!writeAll(packet, &writeError)) {
            reply.error = QStringLiteral("io");
            unlock();
            return reply;
        }

        QByteArray response;
        QElapsedTimer timer;
        timer.start();
        bool matched = false;
        while (timer.elapsed() < timeoutMs) {
            QString readError;
            const int remaining = static_cast<int>(timeoutMs - timer.elapsed());
            if (!readPacket(response, std::max(1, remaining), &readError)) {
                if (readError != QStringLiteral("timeout")) {
                    reply.error = QStringLiteral("io");
                    unlock();
                    return reply;
                }
                break;
            }

            if (isSleepNotification(response)) {
                reply.error = QStringLiteral("sleeping");
                reply.sleeping = true;
                setSleeping(true);
                unlock();
                return reply;
            }

            if (response.size() >= 8 && at(response, 0) == 0x55 && at(response, 1) == command) {
                matched = true;
                break;
            }
        }

        if (!matched) {
            unlock();
            if (m_nodes.dongle) {
                reply.error = QStringLiteral("sleeping");
                reply.sleeping = true;
                setSleeping(true);
            } else {
                reply.error = QStringLiteral("timeout");
            }
            return reply;
        }

        if (length > 0)
            std::memcpy(reply.data.data() + offset, response.constData() + 8, static_cast<size_t>(length));
        offset += length;
        more = !last;
    }

    reply.data.truncate(contentSize);
    unlock();
    setSleeping(false);
    return reply;
}

bool HidTransport::sendMusicFrame(const QByteArray &rgb, QString *error)
{
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("io");
        return false;
    }
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }

    QString lockError;
    if (!lock(&lockError)) {
        if (error)
            *error = lockError;
        return false;
    }

    drain();
    if (m_sleeping) {
        unlock();
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }
    const int packetSize = std::max(proto::PacketSize, m_nodes.ctrlPad);
    bool ok = true;

    if (!m_nodes.dongle) {
        for (int off = 0; off < rgb.size(); off += proto::ChunkSize) {
            const int length = std::min(proto::ChunkSize, static_cast<int>(rgb.size()) - off);
            QByteArray packet(packetSize, '\0');
            packet[0] = static_cast<char>(0xAA);
            packet[1] = static_cast<char>(proto::SetLedSyncUsb);
            packet[2] = static_cast<char>(length);
            packet[3] = static_cast<char>(off & 0xFF);
            packet[4] = static_cast<char>((off >> 8) & 0xFF);
            std::memcpy(packet.data() + 8, rgb.constData() + off, static_cast<size_t>(length));

            QString writeError;
            if (!writeAll(packet, &writeError)) {
                ok = false;
                if (error)
                    *error = writeError;
                break;
            }

            // The frame is lossy: a missed ack costs one chunk, not the stream.
            QByteArray ack;
            if (readPacket(ack, 8, nullptr))
                notePacket(ack);
            if (m_sleeping) {
                ok = false;
                if (error)
                    *error = QStringLiteral("sleeping");
                break;
            }
        }
    } else {
        for (int index = 0; index < 6; ++index) {
            QByteArray packet(packetSize, '\0');
            packet[0] = static_cast<char>(0xAA);
            packet[1] = static_cast<char>(proto::SendMusicData);
            packet[2] = static_cast<char>(index);
            const int off = index * 28;
            const int length = std::min(28, static_cast<int>(rgb.size()) - off);
            if (length > 0)
                std::memcpy(packet.data() + 4, rgb.constData() + off, static_cast<size_t>(length));

            QString writeError;
            if (!writeAll(packet, &writeError)) {
                ok = false;
                if (error)
                    *error = writeError;
                break;
            }

            QByteArray ack;
            if (readPacket(ack, 5, nullptr))
                notePacket(ack);
            if (m_sleeping) {
                ok = false;
                if (error)
                    *error = QStringLiteral("sleeping");
                break;
            }
        }
    }

    unlock();
    return ok;
}

bool HidTransport::clearLedData(QString *error)
{
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("io");
        return false;
    }
    if (m_sleeping) {
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }

    QString lockError;
    if (!lock(&lockError)) {
        if (error)
            *error = lockError;
        return false;
    }

    drain();
    if (m_sleeping) {
        unlock();
        if (error)
            *error = QStringLiteral("sleeping");
        return false;
    }
    const int packetSize = std::max(proto::PacketSize, m_nodes.ctrlPad);
    QByteArray packet(packetSize, '\0');
    packet[0] = static_cast<char>(0xAA);
    packet[1] = static_cast<char>(proto::ClearLedData);
    packet[2] = static_cast<char>(0x18);
    packet[6] = 1;

    QString writeError;
    const bool ok = writeAll(packet, &writeError);
    if (ok) {
        QByteArray ack;
        if (readPacket(ack, 120, nullptr))
            notePacket(ack);
    }
    unlock();
    if (!ok && error)
        *error = writeError;
    return ok;
}
