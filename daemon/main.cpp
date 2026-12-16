// SPDX-License-Identifier: GPL-3.0-or-later
//
// caelestia-io-type84d — sole owner of the keyboard's hidraw nodes.

#include "Daemon.h"
#include "IpcServer.h"
#include "TrayService.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLoggingCategory>

#include <sys/stat.h>
#include <unistd.h>

namespace {

QString defaultRuntimeDir()
{
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!runtime.isEmpty())
        return runtime + QStringLiteral("/caelestia-io-type84");
    return QStringLiteral("/tmp/caelestia-io-type84-%1").arg(::getuid());
}

bool ensurePrivateDir(const QString &path)
{
    if (::mkdir(qPrintable(path), 0700) != 0 && errno != EEXIST)
        return false;
    return ::chmod(qPrintable(path), 0700) == 0;
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("caelestia-io-type84d"));
    QCoreApplication::setApplicationVersion(QStringLiteral(CAELESTIA_IO_TYPE84_VERSION));
    QLoggingCategory::setFilterRules(QStringLiteral("caelestia.io-type84.*=true"));

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("IO Type 84 Magnetic Pro device daemon"));
    parser.addHelpOption();
    parser.addVersionOption();
    QCommandLineOption socketOption({QStringLiteral("s"), QStringLiteral("socket")},
                                    QStringLiteral("Unix socket path"),
                                    QStringLiteral("path"));
    parser.addOption(socketOption);
    QCommandLineOption noTrayOption(QStringLiteral("no-tray"), QStringLiteral("Do not export the tray StatusNotifierItem"));
    parser.addOption(noTrayOption);
    parser.process(app);

    const QString runtimeDir = defaultRuntimeDir();
    const QString socketPath = parser.isSet(socketOption)
        ? parser.value(socketOption)
        : runtimeDir + QStringLiteral("/daemon.sock");
    const QString socketDir = QFileInfo(socketPath).absolutePath();

    if (!ensurePrivateDir(socketDir)) {
        qCritical("cannot create %s", qPrintable(socketDir));
        return 1;
    }

    Daemon daemon(socketDir);
    IpcServer server(&daemon);
    QString error;
    if (!server.listen(socketPath, &error)) {
        qCritical("%s", qPrintable(error));
        return 1;
    }

    QObject::connect(&app, &QCoreApplication::aboutToQuit, [&socketPath] {
        QFile::remove(socketPath);
    });

    TrayService tray(&daemon);
    if (!parser.isSet(noTrayOption) && !qEnvironmentVariableIsSet("CAELESTIA_IO_TYPE84_NO_TRAY"))
        tray.start();

    daemon.start();
    qInfo("listening on %s", qPrintable(socketPath));
    return app.exec();
}
