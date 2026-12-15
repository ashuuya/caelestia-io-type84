// SPDX-License-Identifier: GPL-3.0-or-later
//
// Synchronous hidraw transport for the 0xAA/0x55 packet protocol.

#pragma once

#include "HidDiscovery.h"

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QVector>

class QSocketNotifier;

struct HidReply {
    QByteArray data;
    QString error;
    bool sleeping = false;

    bool ok() const { return error.isEmpty(); }
};

struct CalibrationSample {
    int slot = 0;
    int status = 0;
    int adc = 0;
    double strokeMm = 0;
    double maxStrokeMm = 0;
};

class HidTransport : public QObject
{
    Q_OBJECT

public:
    explicit HidTransport(QString runtimeDir, QObject *parent = nullptr);
    ~HidTransport() override;

    bool open(const HidNodes &nodes, QString *error);
    void close();
    bool isOpen() const { return m_fd >= 0; }
    bool isSleeping() const { return m_sleeping; }
    const HidNodes &nodes() const { return m_nodes; }

    // contentSize is the full payload length the command expects; the payload
    // is split into 24-byte chunks with increasing addresses. A non-empty
    // header overrides the standard 8-byte packet header (calibration V2).
    // addressStart selects the first device address (macros live at 400+).
    HidReply transact(quint8 command, int contentSize, const QByteArray &content = {},
                      const QByteArray &header = {}, int timeoutMs = 650,
                      int addressStart = 0, bool needLastFlag = true);

    // Fire-and-forget command used when the device does not echo an ack.
    bool sendOneWay(quint8 command, QString *error = nullptr);
    // Factory reset carries the scope in the first payload byte.
    bool factoryReset(quint8 scope, QString *error = nullptr);

    // Non-blocking drain of 0xFB calibration telemetry. Returns false only on
    // an I/O error; an empty sample list just means no key changed yet.
    bool readCalibrationSamples(QVector<CalibrationSample> *samples, int rtPrecision, QString *error);

    // RGB music overlay: 336 bytes [slot, R, G, B] * 84 on USB, or the packed
    // 168-byte big-endian RGB565 buffer on the 2.4G dongle.
    bool sendMusicFrame(const QByteArray &rgb, QString *error);
    bool clearLedData(QString *error = nullptr);
    bool isDongle() const { return m_nodes.dongle; }

signals:
    void sleepChanged(bool sleeping);

private:
    bool lock(QString *error);
    void unlock();
    void drain();
    void drainStream();
    void notePacket(const QByteArray &packet);
    void setSleeping(bool sleeping);
    void armWakeWatchers();
    void disarmWakeWatchers();
    void handleWakeInput();
    bool writeAll(const QByteArray &data, QString *error);
    bool readPacket(QByteArray &packet, int timeoutMs, QString *error);
    bool isSleepNotification(const QByteArray &packet) const;

    QString m_runtimeDir;
    HidNodes m_nodes;
    int m_fd = -1;
    int m_streamFd = -1;
    int m_lockFd = -1;
    QSocketNotifier *m_streamNotifier = nullptr;
    QVector<int> m_wakeFds;
    QVector<QSocketNotifier *> m_wakeNotifiers;
    bool m_sleeping = false;
};
