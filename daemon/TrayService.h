// SPDX-License-Identifier: GPL-3.0-or-later
//
// StatusNotifierItem + DBusMenu tray for the Caelestia panel. Runs inside the
// daemon so the menu sees the same live device state as the window.

#pragma once

#include <QObject>

class Daemon;
class TrayServicePrivate;

class TrayService : public QObject {
    Q_OBJECT

public:
    explicit TrayService(Daemon *daemon, QObject *parent = nullptr);
    ~TrayService() override;

    bool start();

private:
    TrayServicePrivate *d = nullptr;
};
