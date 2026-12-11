// SPDX-License-Identifier: GPL-3.0-or-later
//
// Newline-delimited JSON over a private Unix socket. One request per line,
// one response per line, events pushed as {"event":"...","data":{...}}.

#pragma once

#include <QHash>
#include <QJsonObject>
#include <QLocalServer>
#include <QSet>

class Daemon;

class IpcServer : public QObject
{
    Q_OBJECT

public:
    explicit IpcServer(Daemon *daemon, QObject *parent = nullptr);

    bool listen(const QString &path, QString *error);

private:
    void acceptConnection();
    void readClient(QLocalSocket *client);
    void dispatch(QLocalSocket *client, const QJsonObject &request);
    void send(QLocalSocket *client, const QJsonObject &message);

    Daemon *m_daemon;
    QLocalServer m_server;
    QHash<QLocalSocket *, QByteArray> m_buffers;
    QSet<QLocalSocket *> m_subscribers;
};
