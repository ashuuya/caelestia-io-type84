// SPDX-License-Identifier: GPL-3.0-or-later
//
// Locates the keyboard's hidraw nodes by walking sysfs, the same way the
// reference implementation does: vendor check, usage pages, then one group per
// physical device.

#pragma once

#include <QString>
#include <QStringList>

struct HidNodes {
    QString ctrlPath;
    QString streamPath;
    QStringList inputPaths;
    quint16 pid = 0;
    QString name;
    QString phys;
    QString transport;
    bool dongle = false;
    int ctrlPad = 32;

    bool valid() const { return !ctrlPath.isEmpty(); }
};

class HidDiscovery
{
public:
    // Read-only. Returns false and fills error when no supported keyboard is
    // present or sysfs cannot be read.
    static bool discover(HidNodes &out, QString *error);
};
