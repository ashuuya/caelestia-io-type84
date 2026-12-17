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
#include <QSaveFile>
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

    const QString configDir = temp.path() + QStringLiteral("/config/caelestia-io-type84");
    QDir().mkpath(configDir);
    const auto writeLanguage = [&configDir](const QByteArray &language) {
        QSaveFile file(configDir + QStringLiteral("/ui.json"));
        if (!file.open(QIODevice::WriteOnly))
            return false;
        file.write(language);
        return file.commit();
    };
    if (!writeLanguage("{\"language\":\"en\"}\n"))
        return 2;

    QCoreApplication app(argc, argv);
    Daemon daemon(temp.path());
    TrayService tray(&daemon);
    if (!tray.start()) {
        std::fprintf(stderr, "tray: cannot start on session bus\n");
        return 1;
    }

    const QString outItem = temp.path() + QStringLiteral("/item.txt");
    const QString outLayout = temp.path() + QStringLiteral("/layout.txt");
    const QString outLayoutRu = temp.path() + QStringLiteral("/layout-ru.txt");
    const QString script = QStringLiteral(
        "sleep 0.4; "
        "busctl --user --json=short call ru.io.Type84.Tray /StatusNotifierItem org.freedesktop.DBus.Properties GetAll s org.kde.StatusNotifierItem > %1 2>&1; "
        "busctl --user --json=short call ru.io.Type84.Tray /MenuBar com.canonical.dbusmenu GetLayout iias 0 2 0 > %2 2>&1")
        .arg(outItem, outLayout);
    QProcess::startDetached(QStringLiteral("sh"), {QStringLiteral("-c"), script});
    const QString scriptRu = QStringLiteral(
        "sleep 1.1; "
        "busctl --user --json=short call ru.io.Type84.Tray /MenuBar com.canonical.dbusmenu GetLayout iias 0 2 0 > %1 2>&1")
        .arg(outLayoutRu);
    QProcess::startDetached(QStringLiteral("sh"), {QStringLiteral("-c"), scriptRu});
    QTimer::singleShot(700, &app, [&] { writeLanguage("{\"language\":\"ru\"}\n"); });

    QTimer::singleShot(1600, &app, [&] {
        QFile item(outItem);
        QFile layout(outLayout);
        QFile layoutRu(outLayoutRu);
        if (!item.open(QIODevice::ReadOnly) || !layout.open(QIODevice::ReadOnly) || !layoutRu.open(QIODevice::ReadOnly)) {
            std::fprintf(stderr, "tray: busctl output missing\n");
            app.exit(1);
            return;
        }
        const QString itemText = QString::fromUtf8(item.readAll());
        const QString layoutText = QString::fromUtf8(layout.readAll());
        const QString layoutRuText = QString::fromUtf8(layoutRu.readAll());
        std::printf("ITEM: %s\nLAYOUT: %s\nLAYOUT RU: %s\n", qPrintable(itemText), qPrintable(layoutText), qPrintable(layoutRuText));
        const bool itemOk = itemText.contains(QStringLiteral("caelestia-io-type84"))
            && itemText.contains(QStringLiteral("/MenuBar"))
            && itemText.contains(QStringLiteral("ToolTip"))
            && itemText.contains(QStringLiteral("Receiver not connected"));
        const bool layoutOk = layoutText.contains(QStringLiteral("children-display"))
            && layoutText.contains(QStringLiteral("0/5"))
            && layoutText.contains(QStringLiteral("8000"))
            && layoutText.contains(QStringLiteral("Report rate (USB)"))
            && layoutText.contains(QStringLiteral("Open IO Type 84 app"));
        const bool layoutRuOk = layoutRuText.contains(QStringLiteral("Частота опроса (USB)"))
            && layoutRuText.contains(QStringLiteral("Открыть софт IO Type 84"));
        app.exit(itemOk && layoutOk && layoutRuOk ? 0 : 1);
    });
    return app.exec();
}
