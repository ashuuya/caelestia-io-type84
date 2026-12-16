// SPDX-License-Identifier: GPL-3.0-or-later
//
// caelestia-io-type84ctl — query the daemon over its Unix socket. Supports the
// old human-friendly commands (status/battery/sleep/rate/actuation/rt/
// deadzone/led/music/profile/backup/restore/reset) plus raw method [json].

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QTextStream>

#include <unistd.h>

#include <algorithm>
#include <cmath>

namespace {

QString defaultSocketPath()
{
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!runtime.isEmpty())
        return runtime + QStringLiteral("/caelestia-io-type84/daemon.sock");
    return QStringLiteral("/tmp/caelestia-io-type84-%1/daemon.sock").arg(::getuid());
}

class Client {
public:
    explicit Client(QString socketPath) : m_path(std::move(socketPath)) {}

    bool request(const QString &method, const QJsonObject &params, QJsonObject *result, QString *error)
    {
        if (m_socket.state() != QLocalSocket::ConnectedState) {
            m_socket.connectToServer(m_path);
            if (!m_socket.waitForConnected(1500)) {
                *error = QStringLiteral("daemon is not running at %1").arg(m_path);
                return false;
            }
        }
        const int id = ++m_nextId;
        const QJsonObject body {
            {QStringLiteral("id"), id},
            {QStringLiteral("method"), method},
            {QStringLiteral("params"), params},
        };
        m_socket.write(QJsonDocument(body).toJson(QJsonDocument::Compact) + '\n');
        m_socket.flush();
        QByteArray line;
        QElapsedTimer timer;
        timer.start();
        while (!line.endsWith('\n') && timer.elapsed() < 5000) {
            if (!m_socket.waitForReadyRead(500))
                continue;
            line.append(m_socket.readLine());
            if (line.size() > 1024 * 1024) {
                *error = QStringLiteral("daemon response too large");
                return false;
            }
        }
        if (line.trimmed().isEmpty()) {
            *error = QStringLiteral("no response from daemon");
            return false;
        }
        while (!line.endsWith('\n') && m_socket.canReadLine())
            line.append(m_socket.readLine());
        const QJsonDocument document = QJsonDocument::fromJson(line.trimmed());
        if (!document.isObject()) {
            *error = QStringLiteral("malformed daemon response");
            return false;
        }
        const QJsonObject object = document.object();
        if (object.contains(QStringLiteral("error"))) {
            const QJsonObject e = object.value(QStringLiteral("error")).toObject();
            *error = e.value(QStringLiteral("message")).toString(e.value(QStringLiteral("code")).toString());
            return false;
        }
        *result = object.value(QStringLiteral("result")).toObject();
        return true;
    }

private:
    QString m_path;
    QLocalSocket m_socket;
    int m_nextId = 0;
};

void usage()
{
    QTextStream out(stdout);
    out << "Usage: caelestia-io-type84ctl [options] [command [args...]]\n"
        << "  status [--json] | battery | sleep [minutes] | rate [hz]\n"
        << "  actuation <mm> [--wasd] [--slots 1,2]\n"
        << "  rt on|off [--press mm] [--release mm] [--wasd] [--slots 1,2]\n"
        << "  deadzone <top> <bottom>\n"
        << "  led [--list-modes] [--mode n] [--brightness 0..5] [--speed 0..5] [--rgb R,G,B] [--rainbow 0|1]\n"
        << "  music [status|on|off|list] [--mode n] [--bg n] [--sensitivity 1..100] [--bg-brightness 0..100] [--autostart 0|1]\n"
        << "  profile [1..4] [--save] [--name text]\n"
        << "  backup <path> | restore <path>\n"
        << "  reset keys|light|macros|calibration|all --yes\n"
        << "  <method> [json]   raw daemon call (default method: status --json)\n"
        << "Options: -s, --socket <path>; -h, --help; -V, --version\n";
}

QString modeName(int code)
{
    static const QHash<int, QString> names {
        {0, QStringLiteral("Выключено")}, {1, QStringLiteral("Статический")},
        {2, QStringLiteral("Одиночная вспышка")}, {3, QStringLiteral("Затухание")},
        {4, QStringLiteral("Звёзды")}, {5, QStringLiteral("Снег")},
        {6, QStringLiteral("Цветение")}, {7, QStringLiteral("Дыхание")},
        {8, QStringLiteral("Спектральный цикл")}, {9, QStringLiteral("Волна")},
        {10, QStringLiteral("Линии")}, {11, QStringLiteral("Плыть")},
        {12, QStringLiteral("Вихрь")}, {13, QStringLiteral("Готовность")},
        {14, QStringLiteral("Импульс")}, {15, QStringLiteral("Круги")},
        {16, QStringLiteral("Поток")}, {17, QStringLiteral("Хребты")},
        {18, QStringLiteral("Дождь")}, {19, QStringLiteral("Маятник")},
        {128, QStringLiteral("Пользовательский")},
    };
    return names.value(code, QStringLiteral("Режим #%1").arg(code));
}

QString musicModeName(int code)
{
    static const QHash<int, QString> names {
        {13, QStringLiteral("Танцевать под музыку")}, {101, QStringLiteral("Спектр PipeWire (16 полос)")},
        {22, QStringLiteral("Танец двух сердец")}, {14, QStringLiteral("Световая спираль с пылью")},
        {15, QStringLiteral("Спящий вулкан")}, {16, QStringLiteral("Пронзающая световая стрела")},
        {18, QStringLiteral("Резонанс светового кокона")}, {19, QStringLiteral("Вибрация камертона")},
        {17, QStringLiteral("След светлячков")}, {20, QStringLiteral("Забытая криволинейная трасса")},
        {21, QStringLiteral("Ритм строчной волны")}, {4, QStringLiteral("Частотные ступени кривизны")},
    };
    return names.value(code, QStringLiteral("Режим #%1").arg(code));
}

QString musicBgName(int code)
{
    static const QHash<int, QString> names {
        {0, QStringLiteral("Нет (чёрный фон)")}, {1, QStringLiteral("Зелёный / Жёлтый / Красный")},
        {2, QStringLiteral("Радуга")}, {4, QStringLiteral("Цветовой спектр")},
        {5, QStringLiteral("Цикл спектра")}, {6, QStringLiteral("Красный")},
        {7, QStringLiteral("Оранжевый")}, {8, QStringLiteral("Жёлтый")},
        {9, QStringLiteral("Зелёный")}, {10, QStringLiteral("Голубой")},
        {11, QStringLiteral("Синий")},
    };
    return names.value(code, QStringLiteral("Фон #%1").arg(code));
}

QList<int> parseSlots(const QString &value)
{
    QList<int> slotList;
    for (const QString &part : value.split(',')) {
        bool ok = false;
        const int slot = part.trimmed().toInt(&ok);
        if (ok && slot >= 0 && slot < 128)
            slotList.append(slot);
    }
    return slotList;
}

double stateDouble(const QJsonValue &value)
{
    return value.toDouble();
}

} // namespace

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("caelestia-io-type84ctl"));
    QCoreApplication::setApplicationVersion(QStringLiteral(CAELESTIA_IO_TYPE84_VERSION));

    QString socketPath = defaultSocketPath();
    QStringList args;
    const QStringList rawArgs = app.arguments().mid(1);
    for (int i = 0; i < rawArgs.size(); ++i) {
        const QString &arg = rawArgs.at(i);
        if (arg == QLatin1String("--help") || arg == QLatin1String("-h")) {
            usage();
            return 0;
        }
        if (arg == QLatin1String("--version") || arg == QLatin1String("-V")) {
            QTextStream(stdout) << QCoreApplication::applicationVersion() << '\n';
            return 0;
        }
        if (arg == QLatin1String("-s") || arg == QLatin1String("--socket")) {
            if (i + 1 >= rawArgs.size()) {
                QTextStream(stderr) << "missing socket path\n";
                return 2;
            }
            socketPath = rawArgs.at(++i);
            continue;
        }
        if (arg.startsWith(QLatin1String("--socket="))) {
            socketPath = arg.mid(9);
            continue;
        }
        args.append(arg);
    }

    Client client(socketPath);
    const auto fail = [](const QString &message) {
        QTextStream(stderr) << message << '\n';
        return 1;
    };
    const auto request = [&](const QString &method, const QJsonObject &params, QJsonObject *result) {
        QString error;
        if (client.request(method, params, result, &error)) {
            return true;
        }
        QTextStream(stderr) << error << '\n';
        return false;
    };
    const auto printJson = [](const QJsonObject &object) {
        QTextStream(stdout) << QJsonDocument(object).toJson(QJsonDocument::Indented);
    };

    if (args.isEmpty()) {
        QJsonObject result;
        if (!request(QStringLiteral("status"), {}, &result))
            return 1;
        printJson(result);
        return 0;
    }

    const QString command = args.takeFirst();
    const QStringList remaining = args;
    const auto hasFlag = [&](const QString &flag) { return remaining.contains(flag); };
    const auto optionValue = [&](const QString &name, bool *found = nullptr) -> QString {
        for (int i = 0; i < remaining.size(); ++i) {
            if (remaining.at(i) == name) {
                if (found)
                    *found = true;
                return i + 1 < remaining.size() ? remaining.at(i + 1) : QString();
            }
            if (remaining.at(i).startsWith(name + QStringLiteral("="))) {
                if (found)
                    *found = true;
                return remaining.at(i).mid(name.size() + 1);
            }
        }
        if (found)
            *found = false;
        return {};
    };
    const auto positional = [&]() {
        QStringList out;
        for (int i = 0; i < remaining.size(); ++i) {
            const QString &arg = remaining.at(i);
            if (arg.startsWith(QLatin1Char('-'))) {
                if (arg == QLatin1String("--slots") || arg == QLatin1String("--name")
                    || arg == QLatin1String("--mode") || arg == QLatin1String("--brightness")
                    || arg == QLatin1String("--speed") || arg == QLatin1String("--rgb")
                    || arg == QLatin1String("--rainbow") || arg == QLatin1String("--bg")
                    || arg == QLatin1String("--sensitivity") || arg == QLatin1String("--bg-brightness")
                    || arg == QLatin1String("--autostart") || arg == QLatin1String("--press")
                    || arg == QLatin1String("--release"))
                    ++i;
                continue;
            }
            out.append(arg);
        }
        return out;
    };

    if (command == QLatin1String("status")) {
        QJsonObject status;
        if (!request(QStringLiteral("status"), {}, &status))
            return 1;
        if (hasFlag(QStringLiteral("--json"))) {
            printJson(status);
            return 0;
        }
        const QJsonObject device = status.value(QStringLiteral("device")).toObject();
        const QJsonObject game = status.value(QStringLiteral("game")).toObject();
        const QJsonObject music = status.value(QStringLiteral("music")).toObject();
        QTextStream out(stdout);
        out << "Подключение:      " << (status.value(QStringLiteral("connected")).toBool() ? "да" : "нет")
            << " · транспорт " << status.value(QStringLiteral("transport")).toString()
            << " · прошивка v" << device.value(QStringLiteral("firmware")).toString() << '\n';
        if (status.value(QStringLiteral("sleeping")).toBool())
            out << "Состояние:        сон 2.4G\n";
        out << "Батарея:          " << device.value(QStringLiteral("battery")).toInt() << "%"
            << (device.value(QStringLiteral("charging")).toBool() ? " (заряжается)" : "") << '\n';
        out << "Таймер сна:       " << game.value(QStringLiteral("sleepMinutes")).toInt()
            << " мин · частота USB " << game.value(QStringLiteral("reportRateHz")).toInt() << " Гц\n";
        out << "Мёртвые зоны:     верх " << game.value(QStringLiteral("topDeadzone")).toDouble()
            << " · низ " << game.value(QStringLiteral("bottomDeadzone")).toDouble() << '\n';
        out << "Музыка:           " << (music.value(QStringLiteral("enabled")).toBool() ? "вкл" : "выкл")
            << " · режим " << music.value(QStringLiteral("mode")).toInt()
            << " · источник " << music.value(QStringLiteral("app")).toString() << '\n';
        return 0;
    }

    if (command == QLatin1String("battery")) {
        QJsonObject status;
        if (!request(QStringLiteral("status"), {}, &status))
            return 1;
        const QJsonObject device = status.value(QStringLiteral("device")).toObject();
        QTextStream(stdout) << device.value(QStringLiteral("battery")).toInt() << "%"
                            << (device.value(QStringLiteral("charging")).toBool() ? " (заряжается)" : "")
                            << " [" << status.value(QStringLiteral("transport")).toString() << "]\n";
        return 0;
    }

    if (command == QLatin1String("sleep")) {
        QJsonObject status;
        if (!request(QStringLiteral("status"), {}, &status))
            return 1;
        QJsonObject game = status.value(QStringLiteral("game")).toObject();
        const QStringList pos = positional();
        if (!pos.isEmpty()) {
            const int minutes = pos.first().toInt();
            if (minutes < 0 || minutes > 60)
                return fail(QStringLiteral("sleep minutes must be 0..60"));
            QJsonObject result;
            if (!request(QStringLiteral("game.set"), {{QStringLiteral("sleepMinutes"), minutes}}, &result))
                return 1;
            game = result.value(QStringLiteral("game")).toObject();
        }
        QTextStream(stdout) << "Таймер сна 2.4G: " << game.value(QStringLiteral("sleepMinutes")).toInt() << " мин\n";
        return 0;
    }

    if (command == QLatin1String("rate")) {
        QJsonObject status;
        if (!request(QStringLiteral("status"), {}, &status))
            return 1;
        QJsonObject game = status.value(QStringLiteral("game")).toObject();
        const QStringList pos = positional();
        if (!pos.isEmpty()) {
            const int hz = pos.first().toInt();
            const QList<int> rates {125, 250, 500, 1000, 2000, 4000, 8000};
            const int code = rates.indexOf(hz);
            if (code < 0)
                return fail(QStringLiteral("allowed rates: 125, 250, 500, 1000, 2000, 4000, 8000"));
            QJsonObject result;
            if (!request(QStringLiteral("game.set"), {{QStringLiteral("reportRateCode"), code}}, &result))
                return 1;
            game = result.value(QStringLiteral("game")).toObject();
        }
        QTextStream(stdout) << "Частота опроса (USB): " << game.value(QStringLiteral("reportRateHz")).toInt() << " Гц\n";
        return 0;
    }

    if (command == QLatin1String("deadzone")) {
        const QStringList pos = positional();
        if (pos.size() < 2)
            return fail(QStringLiteral("usage: deadzone <top> <bottom>"));
        const double top = std::clamp(pos.at(0).toDouble(), 0.0, 1.0);
        const double bottom = std::clamp(pos.at(1).toDouble(), 0.0, 1.0);
        QJsonObject result;
        if (!request(QStringLiteral("game.set"), {{QStringLiteral("topDeadzone"), top}, {QStringLiteral("bottomDeadzone"), bottom}}, &result))
            return 1;
        QTextStream(stdout) << "Мёртвые зоны: верх " << top << ", низ " << bottom << "\n";
        return 0;
    }

    if (command == QLatin1String("actuation") || command == QLatin1String("rt")) {
        QJsonObject rt;
        if (!request(QStringLiteral("rt.get"), {}, &rt))
            return 1;
        QJsonArray entries = rt.value(QStringLiteral("entries")).toArray();
        QList<int> slotList;
        if (hasFlag(QStringLiteral("--wasd")))
            slotList = {34, 49, 50, 51};
        else if (!optionValue(QStringLiteral("--slots")).isEmpty())
            slotList = parseSlots(optionValue(QStringLiteral("--slots")));
        else
            for (int slot = 0; slot < 128; ++slot)
                slotList.append(slot);
        if (slotList.isEmpty())
            return fail(QStringLiteral("no valid slots"));

        if (command == QLatin1String("actuation")) {
            const QStringList pos = positional();
            if (pos.isEmpty())
                return fail(QStringLiteral("usage: actuation <mm> [--wasd] [--slots 1,2]"));
            const double mm = std::round(pos.first().toDouble() * 100.0) / 100.0;
            if (mm < 0.10 || mm > 3.30)
                return fail(QStringLiteral("actuation point must be 0.10..3.30 mm"));
            for (int slot : slotList) {
                QJsonObject entry = entries.at(slot).toObject();
                entry[QStringLiteral("trigger")] = mm;
                entries[slot] = entry;
            }
            QJsonObject result;
            if (!request(QStringLiteral("rt.set"), {{QStringLiteral("entries"), entries}}, &result))
                return 1;
            QTextStream(stdout) << "Точка срабатывания " << mm << " мм применена к " << slotList.size() << " клавишам.\n";
            return 0;
        }
        const QStringList pos = positional();
        const QString state = pos.isEmpty() ? QStringLiteral("off") : pos.first();
        if (state != QLatin1String("on") && state != QLatin1String("off"))
            return fail(QStringLiteral("usage: rt on|off [--press mm] [--release mm] [--wasd] [--slots 1,2]"));
        const bool enable = state == QLatin1String("on");
        const double press = std::round(optionValue(QStringLiteral("--press"), nullptr).isEmpty() ? 0.15 : optionValue(QStringLiteral("--press")).toDouble() * 100.0) / 100.0;
        const double release = std::round(optionValue(QStringLiteral("--release"), nullptr).isEmpty() ? 0.15 : optionValue(QStringLiteral("--release")).toDouble() * 100.0) / 100.0;
        if (enable && (press < 0.01 || press > 2.50 || release < 0.01 || release > 2.50))
            return fail(QStringLiteral("RT sensitivity must be 0.01..2.50 mm"));
        for (int slot : slotList) {
            QJsonObject entry = entries.at(slot).toObject();
            if (enable) {
                if (entry.value(QStringLiteral("trigger")).toDouble() < 0.05)
                    entry[QStringLiteral("trigger")] = 1.20;
                entry[QStringLiteral("wholeFast")] = true;
                entry[QStringLiteral("pressRt")] = press;
                entry[QStringLiteral("releaseRt")] = release;
            } else {
                entry[QStringLiteral("wholeFast")] = false;
                entry[QStringLiteral("rampage")] = false;
                entry[QStringLiteral("pressRt")] = 0.0;
                entry[QStringLiteral("releaseRt")] = 0.0;
            }
            entries[slot] = entry;
        }
        QJsonObject result;
        if (!request(QStringLiteral("rt.set"), {{QStringLiteral("entries"), entries}}, &result))
            return 1;
        QTextStream(stdout) << "Rapid Trigger " << (enable ? "ВКЛ" : "ВЫКЛ") << " применён к " << slotList.size() << " клавишам.\n";
        return 0;
    }

    if (command == QLatin1String("led")) {
        if (hasFlag(QStringLiteral("--list-modes"))) {
            QTextStream out(stdout);
            out << "Режимы подсветки:\n";
            for (int code : {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 128})
                out << "  " << code << "  " << modeName(code) << '\n';
            return 0;
        }
        QJsonObject led;
        if (!request(QStringLiteral("led.get"), {}, &led))
            return 1;
        bool found = false;
        const QString mode = optionValue(QStringLiteral("--mode"), &found);
        if (found)
            led[QStringLiteral("mode")] = mode.toInt();
        const QString brightness = optionValue(QStringLiteral("--brightness"), &found);
        if (found)
            led[QStringLiteral("brightness")] = std::clamp(brightness.toInt(), 0, 5);
        const QString speed = optionValue(QStringLiteral("--speed"), &found);
        if (found)
            led[QStringLiteral("speed")] = std::clamp(speed.toInt(), 0, 5);
        const QString rainbow = optionValue(QStringLiteral("--rainbow"), &found);
        if (found)
            led[QStringLiteral("colorMode")] = rainbow.toInt() == 1 ? 1 : 0;
        const QString rgb = optionValue(QStringLiteral("--rgb"), &found);
        if (found) {
            const QStringList parts = rgb.split(',');
            if (parts.size() != 3)
                return fail(QStringLiteral("rgb must be R,G,B"));
            QJsonArray values;
            for (const QString &part : parts)
                values.append(std::clamp(part.trimmed().toInt(), 0, 255));
            led[QStringLiteral("rgb")] = values;
        }
        QJsonObject result;
        if (!request(QStringLiteral("led.set"), led, &result))
            return 1;
        QTextStream(stdout) << "Подсветка: [" << result.value(QStringLiteral("mode")).toInt() << "] "
                            << modeName(result.value(QStringLiteral("mode")).toInt())
                            << " · яркость " << result.value(QStringLiteral("brightness")).toInt()
                            << "/5 · скорость " << result.value(QStringLiteral("speed")).toInt() << "/5\n";
        return 0;
    }

    if (command == QLatin1String("music")) {
        QJsonObject status;
        if (!request(QStringLiteral("status"), {}, &status))
            return 1;
        QJsonObject music = status.value(QStringLiteral("music")).toObject();
        const QStringList pos = positional();
        const QString action = pos.isEmpty() ? QStringLiteral("status") : pos.first();
        if (action == QLatin1String("list")) {
            QTextStream out(stdout);
            out << "Музыкальные режимы:\n";
            for (int code : {13, 101, 22, 14, 15, 16, 18, 19, 17, 20, 21, 4})
                out << "  " << code << "  " << musicModeName(code) << '\n';
            out << "\nФоновые подложки:\n";
            for (int code : {0, 2, 4, 5, 1, 10, 11, 9, 8, 7, 6})
                out << "  " << code << "  " << musicBgName(code) << '\n';
            return 0;
        }
        QJsonObject patch;
        bool found = false;
        const QString mode = optionValue(QStringLiteral("--mode"), &found);
        if (found)
            patch[QStringLiteral("mode")] = mode.toInt();
        const QString bg = optionValue(QStringLiteral("--bg"), &found);
        if (found)
            patch[QStringLiteral("bgMode")] = bg.toInt();
        const QString sensitivity = optionValue(QStringLiteral("--sensitivity"), &found);
        if (found)
            patch[QStringLiteral("sensitivity")] = std::clamp(sensitivity.toInt(), 1, 100);
        const QString bgBrightness = optionValue(QStringLiteral("--bg-brightness"), &found);
        if (found)
            patch[QStringLiteral("bgBrightness")] = std::clamp(bgBrightness.toInt(), 0, 100);
        const QString autostart = optionValue(QStringLiteral("--autostart"), &found);
        if (found)
            patch[QStringLiteral("autostart")] = autostart.toInt() != 0;

        if (action == QLatin1String("on")) {
            if (!music.value(QStringLiteral("enabled")).toBool()) {
                QJsonObject sources;
                if (!request(QStringLiteral("music.sources"), {}, &sources))
                    return 1;
                const QJsonArray list = sources.value(QStringLiteral("sources")).toArray();
                int nodeId = 0;
                for (const QJsonValue &value : list) {
                    const QJsonObject source = value.toObject();
                    if (source.value(QStringLiteral("running")).toBool()) {
                        nodeId = source.value(QStringLiteral("nodeId")).toVariant().toInt();
                        break;
                    }
                }
                if (nodeId == 0) {
                    for (const QJsonValue &value : list) {
                        nodeId = value.toObject().value(QStringLiteral("nodeId")).toVariant().toInt();
                        if (nodeId > 0)
                            break;
                    }
                }
                if (nodeId == 0)
                    return fail(QStringLiteral("no active PipeWire output streams"));
                patch[QStringLiteral("nodeId")] = nodeId;
                if (!patch.contains(QStringLiteral("mode")))
                    patch[QStringLiteral("mode")] = music.value(QStringLiteral("mode")).toInt(13);
                if (!patch.contains(QStringLiteral("bgMode")))
                    patch[QStringLiteral("bgMode")] = music.value(QStringLiteral("bgMode")).toInt(0);
                if (!patch.contains(QStringLiteral("sensitivity")))
                    patch[QStringLiteral("sensitivity")] = music.value(QStringLiteral("sensitivity")).toInt(65);
                if (!patch.contains(QStringLiteral("bgBrightness")))
                    patch[QStringLiteral("bgBrightness")] = music.value(QStringLiteral("bgBrightness")).toInt(25);
                if (!patch.contains(QStringLiteral("autostart")))
                    patch[QStringLiteral("autostart")] = music.value(QStringLiteral("autostart")).toBool();
                QJsonObject result;
                if (!request(QStringLiteral("music.start"), patch, &result))
                    return 1;
                music = result;
            } else if (!patch.isEmpty()) {
                QJsonObject result;
                if (!request(QStringLiteral("music.configure"), patch, &result))
                    return 1;
                music = result;
            }
        } else if (action == QLatin1String("off")) {
            QJsonObject result;
            if (!request(QStringLiteral("music.stop"), {}, &result))
                return 1;
            music = result;
        } else if (action == QLatin1String("status")) {
            if (!patch.isEmpty()) {
                QJsonObject result;
                if (!request(QStringLiteral("music.configure"), patch, &result))
                    return 1;
                music = result;
            }
        } else {
            return fail(QStringLiteral("usage: music [status|on|off|list] ..."));
        }
        QTextStream(stdout) << "Музыка: " << (music.value(QStringLiteral("enabled")).toBool() ? "вкл" : "выкл")
                            << " · режим " << music.value(QStringLiteral("mode")).toInt()
                            << " · фон " << music.value(QStringLiteral("bgMode")).toInt()
                            << " · чувствительность " << music.value(QStringLiteral("sensitivity")).toInt()
                            << " · яркость фона " << music.value(QStringLiteral("bgBrightness")).toInt()
                            << " · autostart " << (music.value(QStringLiteral("autostart")).toBool() ? "вкл" : "выкл")
                            << " · " << (music.value(QStringLiteral("app")).toString().isEmpty() ? "—" : music.value(QStringLiteral("app")).toString())
                            << '\n';
        return 0;
    }

    if (command == QLatin1String("profile")) {
        const QStringList pos = positional();
        QJsonObject params;
        if (!pos.isEmpty()) {
            const int slot = pos.first().toInt() - 1;
            if (slot < 0 || slot >= 4)
                return fail(QStringLiteral("profile slot must be 1..4"));
            params[QStringLiteral("slot")] = slot;
            const QString name = optionValue(QStringLiteral("--name"));
            if (!name.isEmpty())
                params[QStringLiteral("name")] = name;
        }
        QJsonObject result;
        if (pos.isEmpty() || hasFlag(QStringLiteral("--save"))) {
            if (!request(pos.isEmpty() ? QStringLiteral("profile.list") : QStringLiteral("profile.save"), params, &result))
                return 1;
        } else {
            if (!request(QStringLiteral("profile.load"), params, &result))
                return 1;
        }
        const QJsonArray names = result.value(QStringLiteral("names")).toArray();
        const QJsonArray profiles = result.value(QStringLiteral("profiles")).toArray();
        const int active = result.value(QStringLiteral("active")).toInt();
        QTextStream out(stdout);
        for (int i = 0; i < 4; ++i) {
            QString name = names.at(i).toString();
            if (name.isEmpty())
                name = QStringLiteral("Профиль %1").arg(i + 1);
            out << (i == active ? "* " : "  ") << "Профиль " << (i + 1) << ": " << name
                << (i < profiles.size() && !profiles.at(i).isNull() ? " [сохранён]" : " [пуст]") << '\n';
        }
        return 0;
    }

    if (command == QLatin1String("backup")) {
        const QStringList pos = positional();
        if (pos.isEmpty())
            return fail(QStringLiteral("usage: backup <path>"));
        QJsonObject result;
        if (!request(QStringLiteral("backup.export"), {{QStringLiteral("path"), pos.first()}}, &result))
            return 1;
        QTextStream(stdout) << "Бэкап сохранён: " << result.value(QStringLiteral("path")).toString() << '\n';
        return 0;
    }

    if (command == QLatin1String("restore")) {
        const QStringList pos = positional();
        if (pos.isEmpty())
            return fail(QStringLiteral("usage: restore <path>"));
        QJsonObject result;
        if (!request(QStringLiteral("backup.restore"), {{QStringLiteral("path"), pos.first()}}, &result))
            return 1;
        QTextStream(stdout) << "Настройки восстановлены из " << result.value(QStringLiteral("path")).toString() << '\n';
        return 0;
    }

    if (command == QLatin1String("reset")) {
        if (!hasFlag(QStringLiteral("--yes")))
            return fail(QStringLiteral("add --yes to confirm hardware reset"));
        const QStringList pos = positional();
        if (pos.isEmpty())
            return fail(QStringLiteral("usage: reset keys|light|macros|calibration|all --yes"));
        const QHash<QString, int> scopes {
            {QStringLiteral("keys"), 1}, {QStringLiteral("light"), 2},
            {QStringLiteral("macros"), 4}, {QStringLiteral("calibration"), 5},
            {QStringLiteral("all"), 255},
        };
        if (!scopes.contains(pos.first()))
            return fail(QStringLiteral("unknown reset scope"));
        QJsonObject result;
        if (!request(QStringLiteral("device.reset"), {{QStringLiteral("scope"), scopes.value(pos.first())}}, &result))
            return 1;
        QTextStream(stdout) << "Аппаратный сброс выполнен.\n";
        return 0;
    }

    // Raw method fallback, compatible with the previous ctl interface.
    const QString method = command;
    const QString paramsText = remaining.isEmpty() ? QStringLiteral("{}") : remaining.first();
    const QJsonDocument paramsDocument = QJsonDocument::fromJson(paramsText.toUtf8());
    if (!paramsDocument.isObject()) {
        return fail(QStringLiteral("invalid params JSON"));
    }
    QJsonObject result;
    if (!request(method, paramsDocument.object(), &result))
        return 1;
    printJson(result);
    return 0;
}
