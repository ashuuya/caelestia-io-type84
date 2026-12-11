// SPDX-License-Identifier: GPL-3.0-or-later

#include "HidDiscovery.h"

#include "ProtocolIds.h"

#include <QDir>
#include <QFile>
#include <QMap>
#include <QSet>

namespace {

constexpr int UsagePageCtrl = 0xFF60;
constexpr int UsagePageCtrlUsb = 0xFF68;
constexpr int UsagePageStream = 0xFF59;
constexpr int UsagePageConsumer = 0x0C;

struct Node {
    QString hidraw;
    QString path;
    QString name;
    QString phys;
    quint16 vid = 0;
    quint16 pid = 0;
    QSet<int> pages;
};

struct Group {
    quint16 pid = 0;
    QString name;
    QString phys;
    QString ctrl;
    QString ctrlUsb;
    QString stream;
    QStringList inputs;
};

QString readTextFile(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(file.readAll());
}

QSet<int> usagePages(const QByteArray &descriptor)
{
    QSet<int> pages;
    int i = 0;
    while (i < descriptor.size()) {
        const quint8 prefix = static_cast<quint8>(descriptor[i]);
        if (prefix == 0xFE) { // long item
            if (i + 2 >= descriptor.size())
                break;
            i += 3 + static_cast<quint8>(descriptor[i + 1]);
            continue;
        }

        int size = prefix & 0x03;
        if (size == 3)
            size = 4;
        const quint8 tag = prefix & 0xFC;
        if (i + 1 + size > descriptor.size())
            break;

        if (tag == 0x04) { // Usage Page
            int value = 0;
            for (int b = 0; b < size; ++b)
                value |= static_cast<quint8>(descriptor[i + 1 + b]) << (8 * b);
            pages.insert(value);
        }
        i += 1 + size;
    }
    return pages;
}

bool parseNode(const QString &hidraw, Node &node, QString *error)
{
    const QString deviceDir = QStringLiteral("/sys/class/hidraw/%1/device").arg(hidraw);
    const QString uevent = readTextFile(deviceDir + QStringLiteral("/uevent"));
    if (uevent.isEmpty()) {
        if (error)
            *error = QStringLiteral("cannot read %1/uevent").arg(deviceDir);
        return false;
    }

    bool haveVid = false;
    bool havePid = false;
    for (const QString &line : uevent.split(QLatin1Char('\n'))) {
        if (line.startsWith(QStringLiteral("HID_ID="))) {
            const QStringList parts = line.mid(7).split(QLatin1Char(':'));
            if (parts.size() >= 3) {
                node.vid = static_cast<quint16>(parts[1].toUInt(&haveVid, 16));
                node.pid = static_cast<quint16>(parts[2].toUInt(&havePid, 16));
            }
        } else if (line.startsWith(QStringLiteral("HID_NAME="))) {
            node.name = line.mid(9).trimmed();
        } else if (line.startsWith(QStringLiteral("HID_PHYS="))) {
            node.phys = line.mid(9).trimmed();
        }
    }

    if (!haveVid || !havePid || node.vid != proto::VendorId)
        return false;

    node.hidraw = hidraw;
    node.path = QStringLiteral("/dev/") + hidraw;

    QFile descriptor(deviceDir + QStringLiteral("/report_descriptor"));
    if (descriptor.open(QIODevice::ReadOnly))
        node.pages = usagePages(descriptor.readAll());
    return true;
}

} // namespace

bool HidDiscovery::discover(HidNodes &out, QString *error)
{
    const QDir dir(QStringLiteral("/sys/class/hidraw"));
    if (!dir.exists()) {
        if (error)
            *error = QStringLiteral("hidraw is not available");
        return false;
    }

    const QStringList entries = dir.entryList({QStringLiteral("hidraw*")}, QDir::Dirs | QDir::NoDotAndDotDot);
    if (entries.isEmpty()) {
        if (error)
            *error = QStringLiteral("no hidraw devices");
        return false;
    }

    QMap<QString, Group> groups;
    QString lastError;
    for (const QString &entry : entries) {
        Node node;
        if (!parseNode(entry, node, &lastError))
            continue;

        QString physBase = node.phys;
        const int input = physBase.indexOf(QStringLiteral("/input"));
        if (input >= 0)
            physBase.truncate(input);
        const QString key = QStringLiteral("%1:%2").arg(node.pid).arg(physBase);

        Group &group = groups[key];
        group.pid = node.pid;
        if (!node.name.isEmpty())
            group.name = node.name;
        if (!node.phys.isEmpty())
            group.phys = node.phys;

        if (node.pages.contains(UsagePageCtrlUsb))
            group.ctrlUsb = node.path;
        else if (node.pages.contains(UsagePageCtrl))
            group.ctrl = node.path;
        if (node.pages.contains(UsagePageStream))
            group.stream = node.path;
        if (node.pages.contains(UsagePageConsumer) || node.pages.contains(1) || node.pages.contains(9))
            group.inputs.append(node.path);
    }

    Group best;
    int bestScore = 0;
    for (const Group &group : groups) {
        const int score = !group.ctrlUsb.isEmpty() ? 2 : !group.ctrl.isEmpty() ? 1 : 0;
        if (score > bestScore) {
            best = group;
            bestScore = score;
        }
    }

    if (bestScore == 0) {
        if (error)
            *error = lastError.isEmpty() ? QStringLiteral("keyboard not found") : lastError;
        return false;
    }

    out = {};
    out.pid = best.pid;
    out.name = best.name;
    out.phys = best.phys;
    out.dongle = best.pid == proto::PidDongle;
    out.transport = best.phys.startsWith(QStringLiteral("bluetooth")) ? QStringLiteral("bt")
        : out.dongle                                                  ? QStringLiteral("2.4g")
                                                                      : QStringLiteral("usb");
    if (!best.ctrlUsb.isEmpty()) {
        out.ctrlPath = best.ctrlUsb;
        out.ctrlPad = 64;
    } else {
        out.ctrlPath = best.ctrl;
        out.ctrlPad = 32;
    }
    out.streamPath = best.stream;
    out.inputPaths = best.inputs;
    return true;
}
