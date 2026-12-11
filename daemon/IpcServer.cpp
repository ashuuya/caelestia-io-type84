// SPDX-License-Identifier: GPL-3.0-or-later

#include "IpcServer.h"

#include "Daemon.h"

#include <QFile>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(lcIpc, "caelestia.io-type84.ipc")

IpcServer::IpcServer(Daemon *daemon, QObject *parent)
    : QObject(parent)
    , m_daemon(daemon)
{
    connect(&m_server, &QLocalServer::newConnection, this, &IpcServer::acceptConnection);
    connect(m_daemon, &Daemon::event, this, [this](const QString &name, const QJsonObject &data) {
        const QJsonObject message {
            {QStringLiteral("event"), name},
            {QStringLiteral("data"), data},
        };
        for (QLocalSocket *client : std::as_const(m_subscribers))
            send(client, message);
    });
}

bool IpcServer::listen(const QString &path, QString *error)
{
    QLocalServer::removeServer(path);
    if (!m_server.listen(path)) {
        if (error)
            *error = QStringLiteral("cannot listen on %1: %2").arg(path, m_server.errorString());
        return false;
    }
    // The socket directory is 0700, this is a second lock on the same door.
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    return true;
}

void IpcServer::acceptConnection()
{
    while (QLocalSocket *client = m_server.nextPendingConnection()) {
        m_buffers.insert(client, {});
        connect(client, &QLocalSocket::readyRead, this, [this, client] { readClient(client); });
        connect(client, &QLocalSocket::disconnected, this, [this, client] {
            m_subscribers.remove(client);
            m_buffers.remove(client);
            client->deleteLater();
        });
    }
}

void IpcServer::readClient(QLocalSocket *client)
{
    QByteArray &buffer = m_buffers[client];
    buffer.append(client->readAll());

    for (;;) {
        const int newline = buffer.indexOf('\n');
        if (newline < 0)
            return;
        const QByteArray line = buffer.left(newline).trimmed();
        buffer.remove(0, newline + 1);
        if (line.isEmpty())
            continue;

        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(line, &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
            send(client, {
                {QStringLiteral("id"), QJsonValue::Null},
                {QStringLiteral("error"), QJsonObject {
                    {QStringLiteral("code"), QStringLiteral("bad_request")},
                    {QStringLiteral("message"), QStringLiteral("invalid JSON line")},
                }},
            });
            continue;
        }
        dispatch(client, document.object());
    }
}

void IpcServer::dispatch(QLocalSocket *client, const QJsonObject &request)
{
    const QJsonValue id = request.value(QStringLiteral("id"));
    const QString method = request.value(QStringLiteral("method")).toString();
    const QJsonObject params = request.value(QStringLiteral("params")).toObject();

    if (method.isEmpty()) {
        send(client, {
            {QStringLiteral("id"), id},
            {QStringLiteral("error"), QJsonObject {
                {QStringLiteral("code"), QStringLiteral("bad_request")},
                {QStringLiteral("message"), QStringLiteral("missing method")},
            }},
        });
        return;
    }

    if (method == QStringLiteral("subscribe")) {
        m_subscribers.insert(client);
        send(client, {
            {QStringLiteral("id"), id},
            {QStringLiteral("result"), QJsonObject {{QStringLiteral("subscribed"), true}}},
        });
        return;
    }

    QString errorCode;
    QString errorMessage;
    const QJsonObject result = m_daemon->handle(method, params, &errorCode, &errorMessage);
    if (!errorCode.isEmpty()) {
        send(client, {
            {QStringLiteral("id"), id},
            {QStringLiteral("error"), QJsonObject {
                {QStringLiteral("code"), errorCode},
                {QStringLiteral("message"), errorMessage},
            }},
        });
        return;
    }

    send(client, {
        {QStringLiteral("id"), id},
        {QStringLiteral("result"), result},
    });
}

void IpcServer::send(QLocalSocket *client, const QJsonObject &message)
{
    if (!client || client->state() != QLocalSocket::ConnectedState)
        return;
    client->write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n');
    client->flush();
}
