// SPDX-License-Identifier: GPL-3.0-or-later

#include "TrayService.h"
#include "Daemon.h"
#include "ProfileFormat.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QProcessEnvironment>
#include <QCoreApplication>
#include <QHash>

#include <functional>

#include <algorithm>
#include <cmath>

namespace {

const QString ItemPath = QStringLiteral("/StatusNotifierItem");
const QString MenuPath = QStringLiteral("/MenuBar");
const QString ItemIface = QStringLiteral("org.kde.StatusNotifierItem");
const QString MenuIface = QStringLiteral("com.canonical.dbusmenu");
const QString WatcherService = QStringLiteral("org.kde.StatusNotifierWatcher");

struct SniIcon {
    int width = 0;
    int height = 0;
    QByteArray data;
};

QDBusArgument &operator<<(QDBusArgument &arg, const SniIcon &icon)
{
    arg.beginStructure();
    arg << icon.width << icon.height << icon.data;
    arg.endStructure();
    return arg;
}

QDBusArgument const &operator>>(QDBusArgument const &arg, SniIcon &icon)
{
    arg.beginStructure();
    arg >> icon.width >> icon.height >> icon.data;
    arg.endStructure();
    return arg;
}

struct SniToolTip {
    QString iconName;
    QList<SniIcon> pixmaps;
    QString title;
    QString description;
};

QDBusArgument &operator<<(QDBusArgument &arg, const SniToolTip &tip)
{
    arg.beginStructure();
    arg << tip.iconName << tip.pixmaps << tip.title << tip.description;
    arg.endStructure();
    return arg;
}

QDBusArgument const &operator>>(QDBusArgument const &arg, SniToolTip &tip)
{
    arg.beginStructure();
    arg >> tip.iconName >> tip.pixmaps >> tip.title >> tip.description;
    arg.endStructure();
    return arg;
}

struct MenuNodeDb {
    int id = 0;
    QVariantMap props;
    QVariantList children;
};

QDBusArgument &operator<<(QDBusArgument &arg, const MenuNodeDb &node)
{
    arg.beginStructure();
    arg << node.id << node.props << node.children;
    arg.endStructure();
    return arg;
}

QDBusArgument const &operator>>(QDBusArgument const &arg, MenuNodeDb &node)
{
    arg.beginStructure();
    arg >> node.id >> node.props >> node.children;
    arg.endStructure();
    return arg;
}

struct MenuProperty {
    int id = 0;
    QVariantMap props;
};

QDBusArgument &operator<<(QDBusArgument &arg, const MenuProperty &item)
{
    arg.beginStructure();
    arg << item.id << item.props;
    arg.endStructure();
    return arg;
}

QDBusArgument const &operator>>(QDBusArgument const &arg, MenuProperty &item)
{
    arg.beginStructure();
    arg >> item.id >> item.props;
    arg.endStructure();
    return arg;
}

const QString ItemXml = QStringLiteral(R"XML(<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="WindowId" type="i" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconThemePath" type="s" access="read"/>
    <property name="IconPixmap" type="a(iiay)" access="read"/>
    <property name="OverlayIconName" type="s" access="read"/>
    <property name="OverlayIconPixmap" type="a(iiay)" access="read"/>
    <property name="AttentionIconName" type="s" access="read"/>
    <property name="AttentionIconPixmap" type="a(iiay)" access="read"/>
    <property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <method name="ContextMenu"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="Activate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="Scroll"><arg name="delta" type="i" direction="in"/><arg name="orientation" type="s" direction="in"/></method>
    <signal name="NewTitle"/><signal name="NewIcon"/><signal name="NewAttentionIcon"/><signal name="NewOverlayIcon"/>
    <signal name="NewToolTip"/><signal name="NewStatus"><arg name="status" type="s"/></signal>
  </interface>
  <interface name="org.freedesktop.DBus.Properties">
    <method name="Get"><arg name="interface" type="s" direction="in"/><arg name="name" type="s" direction="in"/><arg name="value" type="v" direction="out"/></method>
    <method name="GetAll"><arg name="interface" type="s" direction="in"/><arg name="values" type="a{sv}" direction="out"/></method>
    <method name="Set"><arg name="interface" type="s" direction="in"/><arg name="name" type="s" direction="in"/><arg name="value" type="v" direction="in"/></method>
    <signal name="PropertiesChanged"><arg name="interface" type="s"/><arg name="changed" type="a{sv}"/><arg name="invalidated" type="as"/></signal>
  </interface>
</node>)XML");

const QString MenuXml = QStringLiteral(R"XML(<node>
  <interface name="com.canonical.dbusmenu">
    <property name="Version" type="u" access="read"/>
    <property name="TextDirection" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="IconThemePath" type="as" access="read"/>
    <method name="GetLayout"><arg name="parentId" type="i" direction="in"/><arg name="recursionDepth" type="i" direction="in"/><arg name="propertyNames" type="as" direction="in"/><arg name="revision" type="u" direction="out"/><arg name="layout" type="(ia{sv}av)" direction="out"/></method>
    <method name="GetGroupProperties"><arg name="ids" type="ai" direction="in"/><arg name="propertyNames" type="as" direction="in"/><arg name="properties" type="a(ia{sv})" direction="out"/></method>
    <method name="GetProperty"><arg name="id" type="i" direction="in"/><arg name="name" type="s" direction="in"/><arg name="value" type="v" direction="out"/></method>
    <method name="Event"><arg name="id" type="i" direction="in"/><arg name="eventId" type="s" direction="in"/><arg name="data" type="v" direction="in"/><arg name="timestamp" type="u" direction="in"/></method>
    <method name="EventGroup"><arg name="events" type="a(isvu)" direction="in"/><arg name="idErrors" type="ai" direction="out"/></method>
    <method name="AboutToShow"><arg name="id" type="i" direction="in"/><arg name="needUpdate" type="b" direction="out"/></method>
    <method name="AboutToShowGroup"><arg name="ids" type="ai" direction="in"/><arg name="updateErrors" type="ai" direction="out"/><arg name="idErrors" type="ai" direction="out"/></method>
    <signal name="ItemsPropertiesUpdated"><arg type="a(ia{sv})"/><arg type="a(ias)"/></signal>
    <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
    <signal name="ItemActivationRequested"><arg type="i"/><arg type="u"/></signal>
  </interface>
  <interface name="org.freedesktop.DBus.Properties">
    <method name="Get"><arg name="interface" type="s" direction="in"/><arg name="name" type="s" direction="in"/><arg name="value" type="v" direction="out"/></method>
    <method name="GetAll"><arg name="interface" type="s" direction="in"/><arg name="values" type="a{sv}" direction="out"/></method>
    <method name="Set"><arg name="interface" type="s" direction="in"/><arg name="name" type="s" direction="in"/><arg name="value" type="v" direction="in"/></method>
    <signal name="PropertiesChanged"><arg name="interface" type="s"/><arg name="changed" type="a{sv}"/><arg name="invalidated" type="as"/></signal>
  </interface>
</node>)XML");

QList<int> intList(const QVariant &value)
{
    QList<int> out;
    if (value.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = value.value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            int item = 0;
            arg >> item;
            out.append(item);
        }
        arg.endArray();
        return out;
    }
    if (value.userType() == QMetaType::QVariantList) {
        for (const QVariant &item : value.toList())
            out.append(item.toInt());
        return out;
    }
    for (const QVariant &item : value.toList())
        out.append(item.toInt());
    return out;
}

QStringList stringList(const QVariant &value)
{
    if (value.userType() == QMetaType::QStringList)
        return value.toStringList();
    QStringList out;
    for (const QVariant &item : value.toList())
        out.append(item.toString());
    return out;
}

QString launcherPath()
{
    const QString sibling = QCoreApplication::applicationDirPath() + QStringLiteral("/caelestia-io-type84");
    if (QFileInfo(sibling).isExecutable())
        return sibling;
    return QStandardPaths::findExecutable(QStringLiteral("caelestia-io-type84"));
}

void launchWindow()
{
    const QString launcher = launcherPath();
    if (!launcher.isEmpty())
        QProcess::startDetached(launcher, {});
}

} // namespace

Q_DECLARE_METATYPE(SniIcon)
Q_DECLARE_METATYPE(QList<SniIcon>)
Q_DECLARE_METATYPE(SniToolTip)
Q_DECLARE_METATYPE(MenuNodeDb)
Q_DECLARE_METATYPE(MenuProperty)

class TrayNode : public QDBusVirtualObject {
public:
    enum Kind { Item, Menu };

    TrayNode(TrayServicePrivate *priv, Kind kind) : m_priv(priv), m_kind(kind) {}
    QString introspect(const QString &path) const override;
    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override;

private:
    TrayServicePrivate *m_priv;
    Kind m_kind;
};

class TrayServicePrivate : public QObject {
    Q_OBJECT

public:
    struct Entry {
        int id = 0;
        QString label;
        bool enabled = true;
        bool separator = false;
        QString action;
        QList<Entry *> children;
    };

    explicit TrayServicePrivate(Daemon *daemon, TrayService *owner) : m_daemon(daemon), m_owner(owner) {}
    ~TrayServicePrivate() override { clearMenu(); }

    bool start()
    {
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (!bus.isConnected())
            return false;
        qDBusRegisterMetaType<SniIcon>();
        qDBusRegisterMetaType<QList<SniIcon>>();
        qDBusRegisterMetaType<SniToolTip>();
        qDBusRegisterMetaType<MenuNodeDb>();
        qDBusRegisterMetaType<MenuProperty>();

        m_itemNode = new TrayNode(this, TrayNode::Item);
        m_menuNode = new TrayNode(this, TrayNode::Menu);
        if (!bus.registerVirtualObject(ItemPath, m_itemNode, QDBusConnection::SingleNode)
            || !bus.registerVirtualObject(MenuPath, m_menuNode, QDBusConnection::SingleNode))
            return false;
        bus.registerService(QStringLiteral("ru.io.Type84.Tray"));

        m_watcher = new QDBusServiceWatcher(WatcherService, bus,
                                            QDBusServiceWatcher::WatchForRegistration, this);
        connect(m_watcher, &QDBusServiceWatcher::serviceRegistered, this, [this] { registerWithWatcher(); });
        if (bus.interface() && bus.interface()->isServiceRegistered(WatcherService))
            registerWithWatcher();

        connect(m_daemon, &Daemon::event, this, [this](const QString &name, const QJsonObject &) {
            if (name == QLatin1String("device"))
                update();
        });
        m_languageWatcher = new QFileSystemWatcher(this);
        connect(m_languageWatcher, &QFileSystemWatcher::fileChanged, this, [this] {
            syncLanguageWatch();
            reloadLanguage();
        });
        connect(m_languageWatcher, &QFileSystemWatcher::directoryChanged, this, [this] {
            syncLanguageWatch();
            reloadLanguage();
        });
        loadLanguage();
        syncLanguageWatch();
        update();
        return true;
    }

    void registerWithWatcher()
    {
        QDBusConnection bus = QDBusConnection::sessionBus();
        QDBusMessage call = QDBusMessage::createMethodCall(WatcherService, QStringLiteral("/StatusNotifierWatcher"),
                                                           WatcherService, QStringLiteral("RegisterStatusNotifierItem"));
        call << bus.baseService();
        bus.asyncCall(call);
    }

    QJsonObject invoke(const QString &method, const QJsonObject &params = {})
    {
        return m_daemon->handle(method, params, nullptr, nullptr);
    }

    QString text(const QString &ru, const QString &en) const
    {
        return m_language == QLatin1String("en") ? en : ru;
    }

    static QString readLanguage(const QString &path)
    {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            return {};
        const QJsonObject data = QJsonDocument::fromJson(file.readAll()).object();
        const QString language = data.value(QStringLiteral("language")).toString();
        return language == QLatin1String("ru") || language == QLatin1String("en") ? language : QString();
    }

    void loadLanguage()
    {
        const QString root = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        QString language = readLanguage(profiles::configDir() + QStringLiteral("/ui.json"));
        if (language.isEmpty())
            language = readLanguage(root + QStringLiteral("/io-type84/settings.json"));
        m_language = language.isEmpty() ? QStringLiteral("ru") : language;
    }

    void syncLanguageWatch()
    {
        if (!m_languageWatcher)
            return;
        const QString root = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
        const QStringList dirs { root, profiles::configDir(), root + QStringLiteral("/io-type84") };
        for (const QString &dir : dirs) {
            if (QFileInfo::exists(dir) && !m_languageWatcher->directories().contains(dir))
                m_languageWatcher->addPath(dir);
        }
        const QStringList files {
            profiles::configDir() + QStringLiteral("/ui.json"),
            root + QStringLiteral("/io-type84/settings.json"),
        };
        for (const QString &file : files) {
            if (QFileInfo::exists(file) && !m_languageWatcher->files().contains(file))
                m_languageWatcher->addPath(file);
        }
    }

    void reloadLanguage()
    {
        const QString previous = m_language;
        loadLanguage();
        if (m_language != previous)
            update();
    }

    void update()
    {
        const QJsonObject status = invoke(QStringLiteral("status"));
        updateVisual(status);
        rebuildMenu(status);
    }

    void updateVisual(const QJsonObject &status)
    {
        const bool connected = status.value(QStringLiteral("connected")).toBool();
        const bool sleeping = status.value(QStringLiteral("sleeping")).toBool();
        const QJsonObject device = status.value(QStringLiteral("device")).toObject();
        const QJsonObject game = status.value(QStringLiteral("game")).toObject();
        const QJsonObject music = status.value(QStringLiteral("music")).toObject();
        const QString link = transportLabel(status);
        const bool hasDevice = device.contains(QStringLiteral("battery"));
        const QString battery = hasDevice ? QString::number(device.value(QStringLiteral("battery")).toInt()) : QStringLiteral("—");
        QString title = QStringLiteral("IO Type 84");
        QString body;
        if (!connected) {
            body = text(QStringLiteral("Ресивер не подключён"), QStringLiteral("Receiver not connected"));
        } else if (sleeping) {
            title = hasDevice ? text(QStringLiteral("IO Type 84 · Сон 2.4G (%1%)").arg(battery),
                                     QStringLiteral("IO Type 84 · 2.4G sleep (%1%)").arg(battery))
                              : text(QStringLiteral("IO Type 84 · Сон 2.4G"),
                                     QStringLiteral("IO Type 84 · 2.4G sleep"));
            const QString sleepText = game.contains(QStringLiteral("sleepMinutes"))
                ? QString::number(game.value(QStringLiteral("sleepMinutes")).toInt()) : QStringLiteral("—");
            body = text(QStringLiteral("Опрос паузирован · таймер %1 мин").arg(sleepText),
                        QStringLiteral("Polling paused · timer %1 min").arg(sleepText));
        } else {
            const bool charging = device.value(QStringLiteral("charging")).toBool();
            title = QStringLiteral("IO Type 84 · %1 · %2%%3").arg(link, battery,
                charging ? QStringLiteral(" ⚡") : QString());
            body = text(QStringLiteral("%1 Гц · сон %2 мин · FW v%3%4"),
                        QStringLiteral("%1 Hz · sleep %2 min · FW v%3%4"))
                .arg(game.value(QStringLiteral("reportRateHz")).toInt())
                .arg(game.value(QStringLiteral("sleepMinutes")).toInt())
                .arg(device.value(QStringLiteral("firmware")).toString())
                .arg(music.value(QStringLiteral("enabled")).toBool() ? QStringLiteral(" · ♪ PipeWire") : QString());
        }
        const QString statusValue = connected ? QStringLiteral("Active") : QStringLiteral("Passive");
        const bool statusChanged = m_status != statusValue;
        const bool tipChanged = m_tipTitle != title || m_tipBody != body;
        m_status = statusValue;
        m_tipTitle = title;
        m_tipBody = body;

        QDBusConnection bus = QDBusConnection::sessionBus();
        if (statusChanged || tipChanged) {
            QVariantMap changed;
            if (statusChanged)
                changed.insert(QStringLiteral("Status"), m_status);
            if (tipChanged)
                changed.insert(QStringLiteral("ToolTip"), QVariant::fromValue(toolTip()));
            QDBusMessage signal = QDBusMessage::createSignal(ItemPath, QStringLiteral("org.freedesktop.DBus.Properties"),
                                                            QStringLiteral("PropertiesChanged"));
            signal << ItemIface << changed << QStringList {};
            bus.send(signal);
            if (statusChanged) {
                QDBusMessage newStatus = QDBusMessage::createSignal(ItemPath, ItemIface, QStringLiteral("NewStatus"));
                newStatus << m_status;
                bus.send(newStatus);
            }
            if (tipChanged)
                bus.send(QDBusMessage::createSignal(ItemPath, ItemIface, QStringLiteral("NewToolTip")));
        }
    }

    SniToolTip toolTip() const
    {
        return SniToolTip { QStringLiteral("caelestia-io-type84"), {}, m_tipTitle, m_tipBody };
    }

    QString transportLabel(const QJsonObject &status) const
    {
        const QString transport = status.value(QStringLiteral("transport")).toString();
        if (transport == QLatin1String("usb"))
            return QStringLiteral("USB");
        if (transport == QLatin1String("2.4g"))
            return QStringLiteral("2.4G");
        if (transport == QLatin1String("bluetooth"))
            return QStringLiteral("Bluetooth");
        return transport.isEmpty() ? QStringLiteral("—") : transport;
    }

    QVariant propertyValue(bool item, const QString &name) const
    {
        if (item) {
            if (name == QLatin1String("Category")) return QStringLiteral("ApplicationStatus");
            if (name == QLatin1String("Id")) return QStringLiteral("caelestia-io-type84");
            if (name == QLatin1String("Title")) return QStringLiteral("IO Type 84");
            if (name == QLatin1String("Status")) return m_status;
            if (name == QLatin1String("WindowId")) return 0;
            if (name == QLatin1String("IconName")) return QStringLiteral("caelestia-io-type84");
            if (name == QLatin1String("IconThemePath")) return QString();
            if (name == QLatin1String("IconPixmap") || name == QLatin1String("OverlayIconPixmap")
                || name == QLatin1String("AttentionIconPixmap"))
                return QVariant::fromValue(QList<SniIcon> {});
            if (name == QLatin1String("OverlayIconName") || name == QLatin1String("AttentionIconName"))
                return QString();
            if (name == QLatin1String("ToolTip")) return QVariant::fromValue(toolTip());
            if (name == QLatin1String("ItemIsMenu")) return false;
            if (name == QLatin1String("Menu")) return QVariant::fromValue(QDBusObjectPath(MenuPath));
            return {};
        }
        if (name == QLatin1String("Version")) return 3u;
        if (name == QLatin1String("TextDirection")) return QStringLiteral("ltr");
        if (name == QLatin1String("Status")) return QStringLiteral("normal");
        if (name == QLatin1String("IconThemePath")) return QStringList {};
        return {};
    }

    QVariantMap allProperties(bool item) const
    {
        static const QStringList itemNames {
            QStringLiteral("Category"), QStringLiteral("Id"), QStringLiteral("Title"),
            QStringLiteral("Status"), QStringLiteral("WindowId"), QStringLiteral("IconName"),
            QStringLiteral("IconThemePath"), QStringLiteral("IconPixmap"), QStringLiteral("OverlayIconName"),
            QStringLiteral("OverlayIconPixmap"), QStringLiteral("AttentionIconName"),
            QStringLiteral("AttentionIconPixmap"), QStringLiteral("ToolTip"),
            QStringLiteral("ItemIsMenu"), QStringLiteral("Menu")
        };
        static const QStringList menuNames {
            QStringLiteral("Version"), QStringLiteral("TextDirection"),
            QStringLiteral("Status"), QStringLiteral("IconThemePath")
        };
        QVariantMap out;
        for (const QString &name : item ? itemNames : menuNames)
            out.insert(name, propertyValue(item, name));
        return out;
    }

    void clearMenu()
    {
        std::function<void(Entry *)> remove = [&remove](Entry *entry) {
            if (!entry)
                return;
            for (Entry *child : entry->children)
                remove(child);
            delete entry;
        };
        for (Entry *child : m_root.children)
            remove(child);
        m_root.children.clear();
        m_lookup.clear();
    }

    Entry *add(Entry *parent, const QString &label, const QString &action = {}, bool enabled = true, bool separator = false)
    {
        auto *entry = new Entry;
        entry->label = label;
        entry->action = action;
        entry->enabled = enabled;
        entry->separator = separator;
        parent->children.append(entry);
        return entry;
    }

    void assignIds(Entry *entry, int *next)
    {
        entry->id = (*next)++;
        m_lookup.insert(entry->id, entry);
        for (Entry *child : entry->children)
            assignIds(child, next);
    }

    Entry *findEntry(int id) const
    {
        return m_lookup.value(id, nullptr);
    }

    void rebuildMenu(const QJsonObject &status)
    {
        clearMenu();
        const bool connected = status.value(QStringLiteral("connected")).toBool();
        const bool sleeping = status.value(QStringLiteral("sleeping")).toBool();
        const QJsonObject device = status.value(QStringLiteral("device")).toObject();
        const QJsonObject game = status.value(QStringLiteral("game")).toObject();
        const QJsonObject music = status.value(QStringLiteral("music")).toObject();
        const bool awake = connected && !sleeping;

        QString head1 = text(QStringLiteral("IO Type 84 · Не подключена"), QStringLiteral("IO Type 84 · Not connected"));
        QString head2 = text(QStringLiteral("Ожидание 2.4G-ресивера / USB…"), QStringLiteral("Waiting for 2.4G receiver / USB…"));
        if (connected && sleeping) {
            head1 = device.contains(QStringLiteral("battery"))
                ? text(QStringLiteral("Сон 2.4G · %1%").arg(device.value(QStringLiteral("battery")).toInt()),
                       QStringLiteral("2.4G sleep · %1%").arg(device.value(QStringLiteral("battery")).toInt()))
                : text(QStringLiteral("Сон 2.4G"), QStringLiteral("2.4G sleep"));
            head2 = text(QStringLiteral("Нажмите любую клавишу"), QStringLiteral("Press any key"));
        } else if (connected) {
            const bool charging = device.value(QStringLiteral("charging")).toBool();
            head1 = text(QStringLiteral("%1 · %2%%3 · %4 Гц"), QStringLiteral("%1 · %2%%3 · %4 Hz"))
                .arg(transportLabel(status))
                .arg(device.value(QStringLiteral("battery")).toInt())
                .arg(charging ? QStringLiteral(" ⚡") : QString())
                .arg(game.value(QStringLiteral("reportRateHz")).toInt());
            head2 = text(QStringLiteral("Сон %1 мин · режим %2"), QStringLiteral("Sleep %1 min · mode %2"))
                .arg(game.value(QStringLiteral("sleepMinutes")).toInt())
                .arg(game.value(QStringLiteral("systemMode")).toInt() == 1 ? QStringLiteral("macOS") : QStringLiteral("Windows"));
        }
        add(&m_root, head1, {}, false);
        add(&m_root, head2, {}, false);
        add(&m_root, QString(), {}, false, true);

        const QJsonObject store = invoke(QStringLiteral("profile.list"));
        const QJsonArray names = store.value(QStringLiteral("names")).toArray();
        const int active = store.value(QStringLiteral("active")).toInt();
        Entry *profiles = add(&m_root, text(QStringLiteral("Профиль"), QStringLiteral("Profile")), {}, connected);
        for (int i = 0; i < 4; ++i) {
            QString name = names.at(i).toString();
            if (name.isEmpty())
                name = text(QStringLiteral("Профиль %1"), QStringLiteral("Profile %1")).arg(i + 1);
            add(profiles, (i == active ? QStringLiteral("● ") : QStringLiteral("○ ")) + name,
                QStringLiteral("profile:%1").arg(i), awake);
        }

        Entry *sleep = add(&m_root, text(QStringLiteral("Таймер сна 2.4G"), QStringLiteral("2.4G sleep timer")), {}, connected);
        for (int minutes : {1, 3, 5, 10, 15, 30, 0}) {
            const QString label = minutes == 0 ? text(QStringLiteral("Никогда"), QStringLiteral("Never"))
                                                : text(QStringLiteral("%1 мин"), QStringLiteral("%1 min")).arg(minutes);
            add(sleep, (game.value(QStringLiteral("sleepMinutes")).toInt() == minutes ? QStringLiteral("● ") : QStringLiteral("○ ")) + label,
                QStringLiteral("sleep:%1").arg(minutes), awake);
        }

        Entry *rate = add(&m_root, text(QStringLiteral("Частота опроса (USB)"), QStringLiteral("Report rate (USB)")), {}, connected);
        const QList<int> rates {125, 250, 500, 1000, 2000, 4000, 8000};
        for (int code = 0; code < rates.size(); ++code) {
            add(rate, (game.value(QStringLiteral("reportRateCode")).toInt() == code ? QStringLiteral("● ") : QStringLiteral("○ "))
                + text(QStringLiteral("%1 Гц"), QStringLiteral("%1 Hz")).arg(rates.at(code)), QStringLiteral("rate:%1").arg(code), awake);
        }

        Entry *light = add(&m_root, text(QStringLiteral("Яркость подсветки"), QStringLiteral("Backlight brightness")), {}, connected);
        for (int level = 0; level <= 5; ++level)
            add(light, QStringLiteral("%1/5").arg(level), QStringLiteral("brightness:%1").arg(level), awake);

        Entry *musicMenu = add(&m_root, text(QStringLiteral("Музыкальная подсветка (PipeWire)"), QStringLiteral("Music lighting (PipeWire)")));
        const bool musicOn = music.value(QStringLiteral("enabled")).toBool();
        add(musicMenu, (musicOn ? QStringLiteral("● ") : QStringLiteral("○ ")) + text(QStringLiteral("Включена (PipeWire)"), QStringLiteral("On (PipeWire)")),
            QStringLiteral("music_toggle:1"));
        add(musicMenu, (musicOn ? QStringLiteral("○ ") : QStringLiteral("● ")) + text(QStringLiteral("Выключена (0% нагрузки)"), QStringLiteral("Off (0% load)")),
            QStringLiteral("music_toggle:0"));
        add(musicMenu, QString(), {}, false, true);
        for (int code : {13, 101, 22, 14, 15, 16, 18, 19, 17, 20, 21, 4}) {
            add(musicMenu, (music.value(QStringLiteral("mode")).toInt() == code ? QStringLiteral("● ") : QStringLiteral("○ "))
                + musicModeLabel(code), QStringLiteral("music_mode:%1").arg(code));
        }
        add(&m_root, QString(), {}, false, true);
        add(&m_root, text(QStringLiteral("Открыть софт IO Type 84"), QStringLiteral("Open IO Type 84 app")), QStringLiteral("open"));
        add(&m_root, text(QStringLiteral("Завершить службу"), QStringLiteral("Quit service")), QStringLiteral("quit"));

        int next = 1;
        m_root.id = 0;
        m_lookup.clear();
        m_lookup.insert(0, &m_root);
        for (Entry *child : m_root.children)
            assignIds(child, &next);
        ++m_revision;
        QDBusMessage signal = QDBusMessage::createSignal(MenuPath, MenuIface, QStringLiteral("LayoutUpdated"));
        signal << m_revision << 0;
        QDBusConnection::sessionBus().send(signal);
    }

    QString musicModeLabel(int code)
    {
        switch (code) {
        case 13: return text(QStringLiteral("Танцевать под музыку (столбцы с пиками)"), QStringLiteral("Dance to the music (bars with peaks)"));
        case 101: return text(QStringLiteral("Спектр PipeWire (16 частотных полос)"), QStringLiteral("PipeWire spectrum (16 frequency bands)"));
        case 22: return text(QStringLiteral("Танец двух сердец"), QStringLiteral("Dance of two hearts"));
        case 14: return text(QStringLiteral("Световая спираль с пылью"), QStringLiteral("Light spiral with dust"));
        case 15: return text(QStringLiteral("Спящий вулкан"), QStringLiteral("Sleeping volcano"));
        case 16: return text(QStringLiteral("Пронзающая световая стрела"), QStringLiteral("Piercing light arrow"));
        case 18: return text(QStringLiteral("Резонанс светового кокона"), QStringLiteral("Light cocoon resonance"));
        case 19: return text(QStringLiteral("Вибрация камертона"), QStringLiteral("Tuning fork vibration"));
        case 17: return text(QStringLiteral("След светлячков"), QStringLiteral("Firefly trail"));
        case 20: return text(QStringLiteral("Забытая криволинейная трасса"), QStringLiteral("Forgotten curved track"));
        case 21: return text(QStringLiteral("Ритм строчной волны"), QStringLiteral("Row wave rhythm"));
        case 4: return text(QStringLiteral("Частотные ступени кривизны"), QStringLiteral("Frequency curvature steps"));
        default: return text(QStringLiteral("Режим %1"), QStringLiteral("Mode %1")).arg(code);
        }
    }

    void runAction(const QString &action)
    {
        if (action.startsWith(QStringLiteral("profile:"))) {
            const int slot = action.mid(8).toInt();
            QString code;
            QString message;
            QJsonObject result = m_daemon->handle(QStringLiteral("profile.load"), {{QStringLiteral("slot"), slot}}, &code, &message);
            if (result.isEmpty() && code == QLatin1String("empty_profile"))
                result = m_daemon->handle(QStringLiteral("profile.save"), {{QStringLiteral("slot"), slot}}, &code, &message);
            update();
            return;
        }
        if (action.startsWith(QStringLiteral("sleep:"))) {
            invoke(QStringLiteral("game.set"), {{QStringLiteral("sleepMinutes"), action.mid(6).toInt()}});
        } else if (action.startsWith(QStringLiteral("rate:"))) {
            invoke(QStringLiteral("game.set"), {{QStringLiteral("reportRateCode"), action.mid(5).toInt()}});
        } else if (action.startsWith(QStringLiteral("brightness:"))) {
            invoke(QStringLiteral("led.set"), {{QStringLiteral("brightness"), action.mid(11).toInt()}});
        } else if (action == QLatin1String("music_toggle:1") || action == QLatin1String("music_toggle:0")) {
            const bool enable = action.endsWith(QLatin1Char('1'));
            if (!enable) {
                invoke(QStringLiteral("music.stop"));
            } else {
                const QJsonObject status = invoke(QStringLiteral("status"));
                const QJsonObject music = status.value(QStringLiteral("music")).toObject();
                if (!music.value(QStringLiteral("enabled")).toBool()) {
                    const QJsonObject sources = invoke(QStringLiteral("music.sources"));
                    int nodeId = 0;
                    for (const QJsonValue &value : sources.value(QStringLiteral("sources")).toArray()) {
                        const QJsonObject source = value.toObject();
                        if (source.value(QStringLiteral("running")).toBool()) {
                            nodeId = source.value(QStringLiteral("nodeId")).toVariant().toInt();
                            break;
                        }
                    }
                    if (nodeId == 0) {
                        for (const QJsonValue &value : sources.value(QStringLiteral("sources")).toArray()) {
                            nodeId = value.toObject().value(QStringLiteral("nodeId")).toVariant().toInt();
                            if (nodeId > 0)
                                break;
                        }
                    }
                    if (nodeId > 0)
                        invoke(QStringLiteral("music.start"), {{QStringLiteral("nodeId"), nodeId}});
                }
            }
        } else if (action.startsWith(QStringLiteral("music_mode:"))) {
            const int mode = action.mid(11).toInt();
            invoke(QStringLiteral("music.configure"), {{QStringLiteral("mode"), mode}});
            const QJsonObject status = invoke(QStringLiteral("status"));
            if (!status.value(QStringLiteral("music")).toObject().value(QStringLiteral("enabled")).toBool()) {
                const QJsonObject sources = invoke(QStringLiteral("music.sources"));
                int nodeId = 0;
                for (const QJsonValue &value : sources.value(QStringLiteral("sources")).toArray()) {
                    const QJsonObject source = value.toObject();
                    if (source.value(QStringLiteral("running")).toBool()) {
                        nodeId = source.value(QStringLiteral("nodeId")).toVariant().toInt();
                        break;
                    }
                }
                if (nodeId > 0)
                    invoke(QStringLiteral("music.start"), {{QStringLiteral("nodeId"), nodeId}});
            }
        } else if (action == QLatin1String("open")) {
            launchWindow();
        } else if (action == QLatin1String("quit")) {
            QCoreApplication::quit();
        }
        update();
    }

    MenuNodeDb nodeDb(const Entry *entry, int depth, const QStringList &names) const
    {
        const auto keep = [&names](const QString &name) {
            return names.isEmpty() || names.contains(name);
        };
        QVariantMap props;
        if (entry->id == 0) {
            if (keep(QStringLiteral("children-display")))
                props.insert(QStringLiteral("children-display"), QStringLiteral("submenu"));
        } else if (entry->separator) {
            if (keep(QStringLiteral("type")))
                props.insert(QStringLiteral("type"), QStringLiteral("separator"));
        } else {
            if (keep(QStringLiteral("label")))
                props.insert(QStringLiteral("label"), QString(entry->label).replace(QLatin1Char('_'), QStringLiteral("__")));
            if (!entry->enabled && keep(QStringLiteral("enabled")))
                props.insert(QStringLiteral("enabled"), false);
            if (!entry->children.isEmpty() && keep(QStringLiteral("children-display")))
                props.insert(QStringLiteral("children-display"), QStringLiteral("submenu"));
        }
        QVariantList children;
        if (depth != 0) {
            for (Entry *child : entry->children)
                children.append(QVariant::fromValue(nodeDb(child, depth - 1, names)));
        }
        return MenuNodeDb { entry->id, props, children };
    }

    struct MenuEntryLookup {
        const Entry *entry = nullptr;
        bool found = false;
    };

    MenuEntryLookup findNode(int id) const
    {
        if (id == 0)
            return { &m_root, true };
        Entry *entry = findEntry(id);
        return { entry, entry != nullptr };
    }

    Daemon *m_daemon;
    TrayService *m_owner;
    TrayNode *m_itemNode = nullptr;
    TrayNode *m_menuNode = nullptr;
    QDBusServiceWatcher *m_watcher = nullptr;
    QFileSystemWatcher *m_languageWatcher = nullptr;
    QString m_language = QStringLiteral("ru");
    Entry m_root;
    QHash<int, Entry *> m_lookup;
    uint m_revision = 0;
    QString m_status = QStringLiteral("Passive");
    QString m_tipTitle = QStringLiteral("IO Type 84");
    QString m_tipBody = QStringLiteral("Ожидание подключения клавиатуры…");
};

namespace {

QString widgetError(const QDBusMessage &message, const QString &text)
{
    return text;
}

} // namespace

QString TrayNode::introspect(const QString &) const
{
    return m_kind == Item ? ItemXml : MenuXml;
}

bool TrayNode::handleMessage(const QDBusMessage &message, const QDBusConnection &connection)
{
    const bool item = m_kind == Item;
    const QString iface = message.interface();

    const auto sendReply = [&](const QList<QVariant> &args) {
        QDBusMessage reply = message.createReply();
        reply.setArguments(args);
        connection.send(reply);
    };
    const auto sendVoid = [&]() {
        connection.send(message.createReply());
    };
    const auto sendError = [&](const QString &name, const QString &text) {
        connection.send(message.createErrorReply(name, text));
    };

    if (iface == QLatin1String("org.freedesktop.DBus.Properties")) {
        const QString member = message.member();
        if (member == QLatin1String("Get")) {
            const QString propIface = message.arguments().value(0).toString();
            const QString name = message.arguments().value(1).toString();
            const bool targetItem = propIface == ItemIface || (!propIface.isEmpty() && item);
            if (propIface != ItemIface && propIface != MenuIface) {
                sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownInterface"), propIface);
                return true;
            }
            const QVariant value = m_priv->propertyValue(propIface == ItemIface, name);
            if (!value.isValid()) {
                sendError(QStringLiteral("org.freedesktop.DBus.Error.InvalidArgs"), QStringLiteral("Unknown property %1").arg(name));
                return true;
            }
            Q_UNUSED(targetItem);
            sendReply({QVariant::fromValue(QDBusVariant(value))});
            return true;
        }
        if (member == QLatin1String("GetAll")) {
            const QString propIface = message.arguments().value(0).toString();
            if (propIface != ItemIface && propIface != MenuIface) {
                sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownInterface"), propIface);
                return true;
            }
            sendReply({QVariant::fromValue(m_priv->allProperties(propIface == ItemIface))});
            return true;
        }
        if (member == QLatin1String("Set")) {
            sendVoid();
            return true;
        }
        sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod"), message.member());
        return true;
    }

    if (item && iface == ItemIface) {
        if (message.member() == QLatin1String("Activate")) {
            sendVoid();
            launchWindow();
            return true;
        }
        if (message.member() == QLatin1String("ContextMenu")
            || message.member() == QLatin1String("SecondaryActivate")) {
            sendVoid();
            m_priv->invoke(QStringLiteral("device.refresh"));
            m_priv->update();
            return true;
        }
        if (message.member() == QLatin1String("Scroll")) {
            sendVoid();
            return true;
        }
        sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod"), message.member());
        return true;
    }

    if (!item && iface == MenuIface) {
        const QString member = message.member();
        const QList<QVariant> args = message.arguments();
        if (member == QLatin1String("GetLayout")) {
            const int parentId = args.value(0).toInt();
            const int depth = args.value(1).toInt();
            const QStringList names = stringList(args.value(2));
            const auto lookup = m_priv->findNode(parentId);
            const MenuNodeDb node = m_priv->nodeDb(lookup.found ? lookup.entry : &m_priv->m_root, depth, names);
            sendReply({QVariant::fromValue(m_priv->m_revision), QVariant::fromValue(node)});
            return true;
        }
        if (member == QLatin1String("GetGroupProperties")) {
            const QList<int> ids = intList(args.value(0));
            const QStringList names = stringList(args.value(1));
            QList<MenuProperty> out;
            for (int id : ids) {
                const auto lookup = m_priv->findNode(id);
                if (!lookup.found)
                    continue;
                const MenuNodeDb node = m_priv->nodeDb(lookup.entry, 0, names);
                out.append(MenuProperty { id, node.props });
            }
            sendReply({QVariant::fromValue(out)});
            return true;
        }
        if (member == QLatin1String("GetProperty")) {
            const int id = args.value(0).toInt();
            const QString name = args.value(1).toString();
            const auto lookup = m_priv->findNode(id);
            if (!lookup.found) {
                sendError(QStringLiteral("com.canonical.dbusmenu.Error.UnknownProperty"),
                          QStringLiteral("Unknown node %1").arg(id));
                return true;
            }
            const MenuNodeDb node = m_priv->nodeDb(lookup.entry, 0, {});
            const QVariantMap props = node.props;
            if (!props.contains(name)) {
                sendError(QStringLiteral("com.canonical.dbusmenu.Error.UnknownProperty"),
                          QStringLiteral("Unknown property %1 on %2").arg(name).arg(id));
                return true;
            }
            sendReply({QVariant::fromValue(QDBusVariant(props.value(name)))});
            return true;
        }
        if (member == QLatin1String("Event")) {
            const int id = args.value(0).toInt();
            const QString eventId = args.value(1).toString();
            sendVoid();
            if (eventId == QLatin1String("clicked")) {
                if (const auto lookup = m_priv->findNode(id); lookup.found && !lookup.entry->action.isEmpty())
                    m_priv->runAction(lookup.entry->action);
            }
            return true;
        }
        if (member == QLatin1String("EventGroup")) {
            sendReply({QVariant::fromValue(QList<int> {})});
            return true;
        }
        if (member == QLatin1String("AboutToShow")) {
            const int id = args.value(0).toInt();
            if (id == 0)
                m_priv->update();
            sendReply({QVariant::fromValue(false)});
            return true;
        }
        if (member == QLatin1String("AboutToShowGroup")) {
            sendReply({QVariant::fromValue(QList<int> {}), QVariant::fromValue(QList<int> {})});
            return true;
        }
        sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownMethod"), member);
        return true;
    }

    sendError(QStringLiteral("org.freedesktop.DBus.Error.UnknownInterface"), iface);
    return true;
}

TrayService::TrayService(Daemon *daemon, QObject *parent)
    : QObject(parent), d(new TrayServicePrivate(daemon, this))
{
}

TrayService::~TrayService()
{
    delete d;
}

bool TrayService::start()
{
    return d->start();
}

#include "TrayService.moc"
