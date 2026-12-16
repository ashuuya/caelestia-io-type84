// SPDX-License-Identifier: GPL-3.0-or-later
//
// Device owner: discovery, polling and the JSON command surface used by the
// QML client and the CLI.

#pragma once

#include "HidTransport.h"
#include "MusicRenderer.h"
#include "ProtocolIds.h"

#include <QElapsedTimer>
#include <QJsonObject>
#include <QMap>
#include <QObject>
#include <QProcess>
#include <QTimer>

class Daemon : public QObject
{
    Q_OBJECT

public:
    explicit Daemon(QString runtimeDir, QObject *parent = nullptr);
    ~Daemon() override;

    void start();
    QJsonObject handle(const QString &method, const QJsonObject &params, QString *errorCode, QString *errorMessage);

signals:
    void event(const QString &name, const QJsonObject &data);

private:
    void tick();
    void pollDeviceInfo();
    void checkDevicePresence();
    void pollCalibration();
    void publishCalibration();
    void finishCalibration(const QString &error);
    void readMusicAudio();
    void sendMusicTick();
    void startMusic(int nodeId, const QString &app, const QString &media, QString *error);
    void stopMusic(bool sendClear, const QString &reason = {});
    bool musicSources(QJsonArray *sources, QString *error);
    QJsonObject musicJson() const;
    void loadMusicConfig();
    void saveMusicConfig() const;
    QString musicConfigPath() const;
    void maybeAutostartMusic();
    bool connectDevice(QString *error);
    bool refresh(QString *error);
    HidReply writeWithRetry(quint8 command, int contentSize, const QByteArray &content);
    HidReply calibrationCommand(quint8 command, int timeoutMs = 2000);
    void stopSimulation();
    void disconnectDevice();
    QJsonObject status() const;
    QJsonObject calibrationJson() const;
    void publish();
    HidTransport m_transport;
    QTimer m_timer;
    QTimer m_infoPollTimer;
    QTimer m_presenceTimer;
    QTimer m_calibrationTimer;
    proto::DeviceInfo m_info;
    proto::GameMode m_game;
    bool m_hasInfo = false;
    bool m_hasGame = false;
    bool m_sleeping = false;
    bool m_calibrating = false;
    bool m_simulating = false;
    int m_calibrationSamples = 0;
    int m_calibrationLastSlot = -1;
    int m_calibrationLastStatus = -1;
    QMap<int, int> m_calibrationStatus;
    QMap<int, double> m_calibrationStroke;
    QString m_calibrationError;
    bool m_publishedConnected = false;
    QString m_error;
    QString m_name;
    QString m_transportName;
    QString m_path;
    quint16 m_pid = 0;

    struct MusicCapture {
        QProcess *process = nullptr;
        QByteArray pcm;
    };
    QVector<MusicCapture> m_musicCaptures;
    MusicRenderer m_musicRenderer;
    MusicConfig m_musicConfig;
    QTimer m_musicTimer;
    QVector<double> m_musicBands;
    QJsonObject m_musicPreview;
    bool m_musicEnabled = false;
    int m_musicNodeId = 0;
    int m_musicQuietTicks = 0;
    double m_musicLevel = 0;
    qint64 m_musicFrames = 0;
    QString m_musicApp;
    QString m_musicMedia;
    QString m_musicError;
    QElapsedTimer m_musicWakeGate;
    bool m_musicWakePending = false;
    bool m_musicAutostartTried = false;
};
