// SPDX-License-Identifier: GPL-3.0-or-later
//
// caelestia-io-type84ctl — query the daemon over its Unix socket.

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QTextStream>

#include <unistd.h>

namespace {

QString defaultSocketPath()
{
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!runtime.isEmpty())
        return runtime + QStringLiteral("/caelestia-io-type84/daemon.sock");
    return QStringLiteral("/tmp/caelestia-io-type84-%1/daemon.sock").arg(::getuid());
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("caelestia-io-type84ctl"));
    QCoreApplication::setApplicationVersion(QStringLiteral(CAELESTIA_IO_TYPE84_VERSION));

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("Query the IO Type 84 daemon"));
    parser.addHelpOption();
    parser.addVersionOption();
    QCommandLineOption socketOption({QStringLiteral("s"), QStringLiteral("socket")},
                                    QStringLiteral("Unix socket path"),
                                    QStringLiteral("path"));
    parser.addOption(socketOption);
    parser.addPositionalArgument(QStringLiteral("method"), QStringLiteral("Method (default: status)"));
    parser.addPositionalArgument(QStringLiteral("params"), QStringLiteral("Optional JSON object"));
    parser.process(app);

    const QString socketPath = parser.isSet(socketOption) ? parser.value(socketOption) : defaultSocketPath();
    const QStringList positional = parser.positionalArguments();
    const QString method = positional.isEmpty() ? QStringLiteral("status") : positional.at(0);
    const QString paramsText = positional.size() > 1 ? positional.at(1) : QStringLiteral("{}");

    QJsonParseError parseError;
    const QJsonDocument paramsDocument = QJsonDocument::fromJson(paramsText.toUtf8(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !paramsDocument.isObject()) {
        QTextStream(stderr) << "invalid params JSON: " << parseError.errorString() << '\n';
        return 2;
    }

    QLocalSocket socket;
    socket.connectToServer(socketPath);
    if (!socket.waitForConnected(1500)) {
        QTextStream(stderr) << "daemon is not running at " << socketPath << '\n';
        return 1;
    }

    const QJsonObject request {
        {QStringLiteral("id"), 1},
        {QStringLiteral("method"), method},
        {QStringLiteral("params"), paramsDocument.object()},
    };
    socket.write(QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n');
    socket.flush();

    if (!socket.waitForReadyRead(3000)) {
        QTextStream(stderr) << "no response from daemon\n";
        return 1;
    }

    const QJsonDocument response = QJsonDocument::fromJson(socket.readLine().trimmed());
    if (!response.isObject()) {
        QTextStream(stderr) << "malformed daemon response\n";
        return 1;
    }

    const QJsonObject object = response.object();
    if (object.contains(QStringLiteral("error"))) {
        const QJsonObject error = object.value(QStringLiteral("error")).toObject();
        QTextStream(stderr) << error.value(QStringLiteral("code")).toString() << ": "
                            << error.value(QStringLiteral("message")).toString() << '\n';
        return 1;
    }

    QTextStream(stdout) << QJsonDocument(object.value(QStringLiteral("result")).toObject()).toJson(QJsonDocument::Indented);
    return 0;
}
