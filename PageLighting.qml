// SPDX-License-Identifier: GPL-3.0-or-later
//
// Lighting page: effect, brightness, speed and colour mode are real device
// values. Colour and direction are shown but not edited yet.

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

PageScroll {
    id: root

    property var led: ({})
    property bool loading: false
    property real pendingBrightness: 0
    property real pendingSpeed: 0
    property var music: DaemonClient.status.music || ({ enabled: false })
    property var sources: []
    property int selectedNode: 0
    property string musicError: ""
    property bool autostartAttempted: false

    readonly property var musicModes: [
        { value: 13, ru: "Танцевать под музыку (столбцы с пиками)", en: "Dance to the music (bars with peaks)" },
        { value: 101, ru: "Спектр PipeWire (16 частотных полос)", en: "PipeWire spectrum (16 frequency bands)" },
        { value: 22, ru: "Танец двух сердец", en: "Dance of two hearts" },
        { value: 14, ru: "Световая спираль с пылью", en: "Light spiral with dust" },
        { value: 15, ru: "Спящий вулкан", en: "Sleeping volcano" },
        { value: 16, ru: "Пронзающая световая стрела", en: "Piercing light arrow" },
        { value: 18, ru: "Резонанс светового кокона", en: "Light cocoon resonance" },
        { value: 19, ru: "Вибрация камертона", en: "Tuning fork vibration" },
        { value: 17, ru: "След светлячков", en: "Firefly trail" },
        { value: 20, ru: "Забытая криволинейная трасса", en: "Forgotten curved track" },
        { value: 21, ru: "Ритм строчной волны", en: "Row wave rhythm" },
        { value: 4, ru: "Частотные ступени кривизны", en: "Frequency curvature steps" }
    ]
    readonly property var musicBackgrounds: [
        { value: 0, ru: "Нет (чёрный фон)", en: "None (black)" },
        { value: 2, ru: "Радуга", en: "Rainbow" },
        { value: 4, ru: "Цветовой спектр", en: "Colour spectrum" },
        { value: 5, ru: "Цикл спектра", en: "Spectrum cycle" },
        { value: 1, ru: "Зелёный / Жёлтый / Красный", en: "Green / Yellow / Red" },
        { value: 10, ru: "Голубой", en: "Cyan" },
        { value: 11, ru: "Синий", en: "Blue" },
        { value: 9, ru: "Зелёный", en: "Green" },
        { value: 8, ru: "Жёлтый", en: "Yellow" },
        { value: 7, ru: "Оранжевый", en: "Orange" },
        { value: 6, ru: "Красный", en: "Red" }
    ]
    readonly property var modeOptions: root.musicModes.map(mode => ({ value: String(mode.value), text: I18n.language === "en" ? mode.en : mode.ru }))
    readonly property var backgroundOptions: root.musicBackgrounds.map(background => ({ value: String(background.value), text: I18n.language === "en" ? background.en : background.ru }))

    readonly property var playingNames: {
        const names = [];
        for (const player of Mpris.players.values) {
            if (!player.isPlaying)
                continue;
            names.push(String(player.identity || "").toLowerCase());
            names.push(String(player.desktopEntry || "").toLowerCase());
        }
        return names;
    }
    readonly property var musicOptions: root.sources.map(source => {
        const app = String(source.app || "");
        const binary = String(source.binary || "");
        const media = String(source.media || "");
        const playing = root.playingNames.indexOf(app.toLowerCase()) >= 0
            || (binary !== "" && root.playingNames.indexOf(binary.toLowerCase()) >= 0);
        return {
            value: String(source.nodeId),
            text: `${playing ? "▶ " : ""}${app}${media ? " · " + media.split("/").pop() : ""}`
        };
    })

    readonly property string dash: I18n.t("common.notAvailable")
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property var modes: {
        I18n.language;
        return Keymap.lightingModes.map(mode => ({ value: String(mode.code), text: I18n.language === "en" ? (mode.nameEn || mode.name) : mode.name }));
    }
    readonly property var levels: [0, 1, 2, 3, 4, 5]

    function load(): void {
        root.loading = true;
        DaemonClient.request("led.get", {}, result => {
            root.loading = false;
            if (result)
                root.led = result;
        });
    }

    function write(patch, control, previous): void {
        DaemonClient.request("led.set", patch, result => {
            if (result)
                root.led = result;
            else if (control)
                control.value = previous;
        });
    }

    function loadMusic(): void {
        root.musicError = "";
        DaemonClient.request("music.sources", {}, result => {
            if (!result) {
                root.musicError = DaemonClient.lastError;
                return;
            }
            root.sources = result.sources || [];
            if (root.selectedNode === 0) {
                const playing = root.sources.find(source => root.playingNames.indexOf(String(source.app || "").toLowerCase()) >= 0);
                const running = root.sources.find(source => source.running === true);
                const pick = playing || running || root.sources[0];
                if (pick)
                    root.selectedNode = pick.nodeId;
            }
            if (!root.autostartAttempted) {
                root.autostartAttempted = true;
                if (AppSettings.musicAutostart && !root.music.enabled) {
                    const saved = root.sources.find(source => String(source.app || "") === AppSettings.musicApp);
                    const running = root.sources.find(source => source.running === true);
                    const pick = saved || running;
                    if (pick) {
                        root.selectedNode = pick.nodeId;
                        root.toggleMusic();
                    }
                }
            }
        });
    }

    function toggleMusic(): void {
        if (!root.live)
            return;
        root.musicError = "";
        const starting = !root.music.enabled;
        const method = starting ? "music.start" : "music.stop";
        const params = starting ? {
            nodeId: root.selectedNode,
            mode: AppSettings.musicMode,
            bgMode: AppSettings.musicBgMode,
            sensitivity: AppSettings.musicSensitivity,
            bgBrightness: AppSettings.musicBgBrightness
        } : {};
        if (starting && root.selectedNode <= 0)
            return;
        DaemonClient.request(method, params, result => {
            if (!result) {
                root.musicError = DaemonClient.lastError;
                return;
            }
            if (starting && result.app)
                AppSettings.musicApp = String(result.app);
        });
    }

    function configureMusic(patch): void {
        for (const key in patch)
            AppSettings["music" + key.charAt(0).toUpperCase() + key.slice(1)] = patch[key];
        if (root.music.enabled)
            DaemonClient.request("music.configure", patch);
    }

    Component.onCompleted: {
        if (root.music.enabled) {
            AppSettings.musicMode = root.music.mode ?? 13;
            AppSettings.musicBgMode = root.music.bgMode ?? 0;
            AppSettings.musicSensitivity = root.music.sensitivity ?? 65;
            AppSettings.musicBgBrightness = root.music.bgBrightness ?? 25;
        }
        root.load();
        root.loadMusic();
    }

    Timer {
        id: brightnessTimer

        interval: 250
        onTriggered: root.write({ brightness: root.pendingBrightness }, null, 0)
    }

    Timer {
        id: speedTimer

        interval: 250
        onTriggered: root.write({ speed: root.pendingSpeed }, null, 0)
    }

    Timer {
        id: sensitivityTimer

        interval: 250
        onTriggered: root.configureMusic({ sensitivity: AppSettings.musicSensitivity })
    }

    Timer {
        id: backgroundBrightnessTimer

        interval: 250
        onTriggered: root.configureMusic({ bgBrightness: AppSettings.musicBgBrightness })
    }

    SectionHeader {
        text: I18n.t("light.title")
        first: true
    }

    SettingRow {
        label: I18n.t("light.mode")
        description: root.loading ? I18n.t("light.loading") : I18n.t("light.desc")
        first: true

        CsComboBox {
            id: modeBox

            options: root.modes
            value: String(root.led.mode ?? "")
            enabled: root.live && !root.loading
            onSelected: value => {
                const previous = String(root.led.mode ?? "");
                DaemonClient.request("led.set", { mode: Number(value) }, result => {
                    if (result)
                        root.led = result;
                    else
                        modeBox.value = previous;
                });
            }
        }
    }

    SettingRow {
        label: I18n.t("light.brightness")
        description: I18n.t("light.brightness.desc")

        CsSlider {
            id: brightnessSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: root.levels
            value: root.led.brightness ?? 0
            valueText: String(Math.round(value))
            enabled: root.live
            onMoved: value => {
                root.pendingBrightness = value;
                brightnessTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("light.speed")
        description: I18n.t("light.speed.desc")

        CsSlider {
            id: speedSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: root.levels
            value: root.led.speed ?? 0
            valueText: String(Math.round(value))
            enabled: root.live
            onMoved: value => {
                root.pendingSpeed = value;
                speedTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("light.colorMode")
        description: I18n.t("light.colorMode.desc")

        CsSwitch {
            id: colorSwitch

            checked: root.led.colorMode === 0
            enabled: root.live
            onToggled: value => DaemonClient.request("led.set", { colorMode: value ? 0 : 1 }, result => {
                if (result)
                    root.led = result;
                else
                    colorSwitch.shown = !value;
            })
        }
    }

    SettingRow {
        label: I18n.t("light.color")
        description: I18n.t("adv.unavailable")
        last: true

        Rectangle {
            implicitWidth: Tokens.padding.extraLarge
            implicitHeight: implicitWidth
            radius: Tokens.rounding.full
            color: root.led.rgb ? Qt.rgba(root.led.rgb[0] / 255, root.led.rgb[1] / 255, root.led.rgb[2] / 255, 1) : Colours.colours.outlineVariant
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.large
        implicitHeight: note.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        RowLayout {
            id: note

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            CsIcon {
                text: "lightbulb"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("light.writeNote")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }

    SectionHeader {
        text: I18n.t("light.music")
    }

    SettingRow {
        label: I18n.t("light.music.source")
        description: root.music.enabled ? I18n.t("light.music.running").arg(root.music.app || "") : I18n.t("light.music.desc")

        RowLayout {
            spacing: Tokens.spacing.small

            CsComboBox {
                id: musicBox

                options: root.musicOptions
                value: String(root.selectedNode)
                placeholder: root.sources.length > 0 ? I18n.t("light.music.pick") : I18n.t("light.music.none")
                enabled: root.live && !root.music.enabled && root.sources.length > 0
                onSelected: value => root.selectedNode = Number(value)
            }

            CsButton {
                icon: "refresh"
                flat: true
                enabled: root.live && !root.music.enabled
                onClicked: root.loadMusic()
            }

            CsButton {
                text: root.music.enabled ? I18n.t("light.music.stop") : I18n.t("light.music.start")
                primary: !root.music.enabled
                tonal: root.music.enabled
                enabled: root.live && (root.music.enabled || root.selectedNode > 0)
                onClicked: root.toggleMusic()
            }
        }
    }

    SettingRow {
        label: I18n.t("light.music.mode")
        description: I18n.t("light.music.mode.desc")

        CsComboBox {
            id: musicModeBox

            options: root.modeOptions
            value: String(AppSettings.musicMode)
            enabled: root.live
            onSelected: value => root.configureMusic({ mode: Number(value) })
        }
    }

    SettingRow {
        label: I18n.t("light.music.background")
        description: I18n.t("light.music.background.desc")

        CsComboBox {
            id: musicBackgroundBox

            options: root.backgroundOptions
            value: String(AppSettings.musicBgMode)
            enabled: root.live
            onSelected: value => root.configureMusic({ bgMode: Number(value) })
        }
    }

    SettingRow {
        label: I18n.t("light.music.sensitivity")
        description: I18n.t("light.music.sensitivity.desc")

        CsSlider {
            id: musicSensitivitySlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: [0, 100]
            value: AppSettings.musicSensitivity
            valueText: String(Math.round(value))
            enabled: root.live
            onMoved: value => {
                AppSettings.musicSensitivity = Math.round(value);
                sensitivityTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("light.music.bgBrightness")
        description: I18n.t("light.music.bgBrightness.desc")

        CsSlider {
            id: musicBackgroundBrightnessSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: [0, 100]
            value: AppSettings.musicBgBrightness
            valueText: String(Math.round(value))
            enabled: root.live
            onMoved: value => {
                AppSettings.musicBgBrightness = Math.round(value);
                backgroundBrightnessTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("light.music.autostart")
        description: I18n.t("light.music.autostart.desc")
        last: true

        CsSwitch {
            id: musicAutostartSwitch

            checked: AppSettings.musicAutostart
            enabled: root.live
            onToggled: value => AppSettings.musicAutostart = value
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.large
        implicitHeight: musicNote.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        RowLayout {
            id: musicNote

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            CsIcon {
                text: "graphic_eq"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: root.musicError !== "" ? `${I18n.t("light.music.failed")}: ${root.musicError}`
                                             : root.music.error === "silence" ? I18n.t("light.music.silence")
                                                                              : I18n.t("light.music.hint")
                color: root.musicError !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
