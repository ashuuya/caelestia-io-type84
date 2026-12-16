// SPDX-License-Identifier: GPL-3.0-or-later
//
// Smoke test for the daemon's SNI/DBusMenu tray export. Runs without opening
// hidraw: Daemon::start() is not called, only TrayService is exported.

#include "Daemon.h"
#include "TrayService.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>

#include <cstdio>

int main(int argc, char *argv[])
{
    QTemporaryDir temp;
    if (!temp.isValid())
        return 2;
    qputenv("HOME", temp.path().toUtf8());
    qputenv("XDG_CONFIG_HOME", (temp.path() + QStringLiteral("/config")).toUtf8());
    qputenv("XDG_RUNTIME_DIR", temp.path().toUtf8());

    QCoreApplication app(argc, argv);
    Daemon daemon(temp.path());
    TrayService tray(&daemon);
    if (!tray.start()) {
        std::fprintf(stderr, "tray: cannot start on session bus\n");
        return 1;
    }

    const QString outItem = temp.path() + QStringLiteral("/item.txt");
    const QString outLayout = temp.path() + QStringLiteral("/layout.txt");
    const QString script = QStringLiteral(
        "sleep 0.4; "
        "busctl --user call ru.io.Type84.Tray /StatusNotifierItem org.freedesktop.DBus.Properties GetAll s org.kde.StatusNotifierItem > %1 2>&1; "
        "busctl --user call ru.io.Type84.Tray /MenuBar com.canonical.dbusmenu GetLayout iias 0 2 0 > %2 2>&1")
        .arg(outItem, outLayout);
    QProcess::startDetached(QStringLiteral("sh"), {QStringLiteral("-c"), script});

    QTimer::singleShot(1300, &app, [&] {
        QFile item(outItem);
        QFile layout(outLayout);
        if (!item.open(QIODevice::ReadOnly) || !layout.open(QIODevice::ReadOnly)) {
            std::fprintf(stderr, "tray: busctl output missing\n");
            app.exit(1);
            return;
        }
        const QString itemText = QString::fromUtf8(item.readAll());
        const QString layoutText = QString::fromUtf8(layout.readAll());
        std::printf("ITEM: %s\nLAYOUT: %s\n", qPrintable(itemText), qPrintable(layoutText));
        const bool itemOk = itemText.contains(QStringLiteral("caelestia-io-type84"))
            && itemText.contains(QStringLiteral("/MenuBar"))
            && itemText.contains(QStringLiteral("ToolTip"));
        const bool layoutOk = layoutText.contains(QStringLiteral("children-display"))
            && layoutText.contains(QStringLiteral("0/5"))
            && layoutText.contains(QStringLiteral("8000"));
        app.exit(itemOk && layoutOk ? 0 : 1);
    });
    return app.exec();
}
