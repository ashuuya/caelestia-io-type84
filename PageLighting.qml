// SPDX-License-Identifier: GPL-3.0-or-later
//
// Lighting page: hardware effects (mode, palette, brightness, speed,
// direction), per-key custom RGB map and PipeWire music sync.
//
// LED allowlist: the numeric RGB triples below are lighting data, not UI
// colours (white/Caelestia presets, brush colour and #000000 extinguish), and
// the hex strings are their wire/display form. Everything else uses Colours.

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/design.js" as Design

PageScroll {
    id: root

    property var led: ({})
    property var custom: []
    property bool loading: false
    property bool rainbow: false
    property bool reverse: false
    property string primaryHex: root.hex([235, 240, 255])
    property string accentHex: root.hex([235, 240, 255])
    property string brushHex: root.hex([122, 162, 247])
    property string effectMessage: ""
    property string customMessage: ""
    property real pendingBrightness: -1
    property real pendingSpeed: -1
    property var musicState: ({ enabled: false })
    readonly property var music: root.musicState
    property var sources: []
    property int selectedNode: 0
    property string musicError: ""
    property bool configSynced: false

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
        return Keymap.lightingModes.map(mode => ({ value: String(mode.code), text: I18n.language === "en" ? (mode.nameEn || mode.name) : mode.name }));
    }
    readonly property var levels: [0, 1, 2, 3, 4, 5]
    readonly property var deckColors: {
        const map = {};
        const preview = root.music && root.music.enabled ? root.music.preview : null;
        if (preview && typeof preview === "object") {
            for (const key in preview) {
                const color = preview[key];
                if (Array.isArray(color))
                    map[key] = Qt.rgba(color[0] / 255, color[1] / 255, color[2] / 255, 1);
            }
            if (Object.keys(map).length > 0)
                return map;
        }
        if (!root.custom || root.custom.length < 128)
            return map;
        for (let slot = 0; slot < 128; ++slot) {
            const color = root.custom[slot];
            if (!color)
                continue;
            if (color[0] || color[1] || color[2])
                map[slot] = Qt.rgba(color[0] / 255, color[1] / 255, color[2] / 255, 1);
        }
        return map;
    }

    function hex(rgb): string {
        const color = rgb && rgb.length >= 3 ? rgb : [0, 0, 0];
        const part = value => Math.max(0, Math.min(255, Math.round(value))).toString(16).padStart(2, "0");
        return `#${part(color[0])}${part(color[1])}${part(color[2])}`;
    }

    function effectiveBrightness(): int {
        return root.pendingBrightness >= 0 ? Math.round(root.pendingBrightness) : Math.round(root.led.brightness ?? 0);
    }

    function effectiveSpeed(): int {
        return root.pendingSpeed >= 0 ? Math.round(root.pendingSpeed) : Math.round(root.led.speed ?? 0);
    }

    function stopMusicIfNeeded(done, fail): void {
        if (root.music && root.music.enabled) {
            DaemonClient.request("music.stop", {}, result => {
                if (result)
                    root.musicState = result;
                if (!result) {
                    fail(DaemonClient.lastError || I18n.t("light.music.failed"));
                    return;
                }
                done();
            });
            return;
        }
        done();
    }

    function parseHex(text): var {
        const match = String(text).trim().match(/^#?([0-9a-fA-F]{6})$/);
        if (!match)
            return null;
        const value = parseInt(match[1], 16);
        return [(value >> 16) & 255, (value >> 8) & 255, value & 255];
    }

    function syncFromLed(): void {
        root.primaryHex = root.hex(root.led.rgb);
        root.accentHex = root.hex(root.led.rgb2);
        root.rainbow = (root.led.colorMode ?? 0) === 1;
        root.reverse = (root.led.direction ?? 0) === 1;
    }

    function applyEffect(): void {
        if (!root.live)
            return;
        const primary = root.parseHex(root.primaryHex);
        const accent = root.parseHex(root.accentHex);
        if (!primary || !accent) {
            root.effectMessage = I18n.t("light.invalidColor");
            return;
        }
        const patch = {
            mode: root.led.mode ?? 1,
            rgb: primary,
            rgb2: accent,
            colorMode: root.rainbow ? 1 : 0,
            brightness: root.effectiveBrightness(),
            speed: root.effectiveSpeed(),
            direction: root.reverse ? 1 : 0
        };
        if (patch.mode === 0)
            patch.brightness = 0;
        root.effectMessage = "";
        root.stopMusicIfNeeded(() => DaemonClient.request("led.set", patch, result => {
            if (result) {
                root.led = result;
                root.pendingBrightness = -1;
                root.pendingSpeed = -1;
                root.effectMessage = I18n.t("light.applied", root.modeName(patch.mode));
            } else {
                root.effectMessage = DaemonClient.lastError || I18n.t("light.failed");
            }
        }), error => root.effectMessage = error);
    }

    function modeName(code): string {
        const mode = Keymap.lightingModes.find(item => item.code === code);
        if (!mode)
            return String(code);
        return I18n.language === "en" ? (mode.nameEn || mode.name) : mode.name;
    }

    function loadCustom(): void {
        DaemonClient.request("led.custom.get", {}, result => {
            if (result && result.colors)
                root.custom = result.colors;
        });
    }

    function selectedSlots(): var {
        return (AppSettings.selection || []).filter(slot => slot >= 0 && slot < 128);
    }

    function paintSelected(color): void {
        const slots = root.selectedSlots();
        if (slots.length === 0) {
            root.customMessage = I18n.t("light.noSelection");
            return;
        }
        const colors = root.custom.slice();
        for (const slot of slots)
            colors[slot] = color;
        root.custom = colors;
        root.customMessage = I18n.t("light.painted", slots.length);
    }

    function paintBrush(): void {
        const color = root.parseHex(root.brushHex);
        if (!color) {
            root.customMessage = I18n.t("light.invalidColor");
            return;
        }
        root.paintSelected(color);
    }

    function presetWhite(): void {
        const colors = [];
        for (let slot = 0; slot < 128; ++slot)
            colors.push([235, 240, 255]);
        root.custom = colors;
        root.customMessage = I18n.t("light.presetApplied");
    }

    function presetCaelestia(): void {
        const colors = [];
        for (let slot = 0; slot < 128; ++slot)
            colors.push([90, 130, 225]);
        for (const slot of Keymap.wasd)
            colors[slot] = [243, 139, 168];
        for (const slot of [0, 76, 83])
            colors[slot] = [166, 227, 161];
        root.custom = colors;
        root.customMessage = I18n.t("light.presetApplied");
    }

    function saveCustom(): void {
        if (!root.live || root.custom.length < 128) {
            root.customMessage = I18n.t("light.failed");
            return;
        }
        root.customMessage = "";
        root.stopMusicIfNeeded(() => DaemonClient.request("led.custom.set", { colors: root.custom }, result => {
            if (!result) {
                root.customMessage = DaemonClient.lastError || I18n.t("light.failed");
                return;
            }
            let brightness = root.effectiveBrightness();
            if (brightness === 0)
                brightness = 4;
            const patch = {
                mode: 128,
                brightness: brightness,
                speed: root.effectiveSpeed(),
                colorMode: root.rainbow ? 1 : 0,
                direction: root.reverse ? 1 : 0,
                rgb: root.parseHex(root.primaryHex) || [255, 255, 255],
                rgb2: root.parseHex(root.accentHex) || [255, 255, 255]
            };
            DaemonClient.request("led.set", patch, second => {
                if (second) {
                    root.led = second;
                    root.pendingBrightness = -1;
                    root.pendingSpeed = -1;
                    root.customMessage = I18n.t("light.customSaved");
                } else {
                    root.customMessage = DaemonClient.lastError || I18n.t("light.failed");
                }
            });
        }), error => root.customMessage = error);
    }

    function load(): void {
        root.loading = true;
        DaemonClient.request("led.get", {}, result => {
            root.loading = false;
            if (result) {
                root.led = result;
                root.syncFromLed();
            }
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
            bgBrightness: AppSettings.musicBgBrightness,
            autostart: AppSettings.musicAutostart
        } : {};
        if (starting && root.selectedNode <= 0)
            return;
        DaemonClient.request(method, params, result => {
            if (!result) {
                root.musicError = DaemonClient.lastError;
                return;
            }
            root.musicState = result;
            if (starting && result.app)
                AppSettings.musicApp = String(result.app);
        });
    }

    function configureMusic(patch): void {
        root.musicError = "";
        for (const key in patch)
            AppSettings["music" + key.charAt(0).toUpperCase() + key.slice(1)] = patch[key];
        DaemonClient.request("music.configure", patch, result => {
            if (result) {
                root.musicState = result;
            } else {
                root.musicError = DaemonClient.lastError || I18n.t("light.music.failed");
            }
        });
    }

    function syncStatusMusic(): void {
        if (DaemonClient.status && DaemonClient.status.music) {
            root.musicState = DaemonClient.status.music;
            root.applyConfigFromDaemon();
        }
    }

    function applyConfigFromDaemon(): void {
        if (root.configSynced || root.music.mode === undefined)
            return;
        root.configSynced = true;
        if (typeof root.music.autostart === "boolean")
            AppSettings.musicAutostart = root.music.autostart;
        AppSettings.musicMode = root.music.mode ?? 13;
        AppSettings.musicBgMode = root.music.bgMode ?? 0;
        AppSettings.musicSensitivity = root.music.sensitivity ?? 65;
        AppSettings.musicBgBrightness = root.music.bgBrightness ?? 25;
    }

    Connections {
        target: DaemonClient

        function onStatusChanged() {
            root.syncStatusMusic();
        }
    }

    Timer {
        interval: Design.musicPollInterval
        running: root.live && root.music.enabled
        repeat: true
        onTriggered: DaemonClient.request("music.get", {}, result => {
            if (result)
                root.musicState = result;
        })
    }

    Component.onCompleted: {
        root.syncStatusMusic();
        root.applyConfigFromDaemon();
        root.load();
        root.loadCustom();
        root.loadMusic();
    }

    Timer {
        id: sensitivityTimer

        interval: Design.sliderDebounce
        onTriggered: root.configureMusic({ sensitivity: AppSettings.musicSensitivity })
    }

    Timer {
        id: backgroundBrightnessTimer

        interval: Design.sliderDebounce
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
            onSelected: value => root.led = Object.assign({}, root.led, { mode: Number(value) })
        }
    }

    SettingRow {
        label: I18n.t("light.palette")
        description: I18n.t("light.palette.desc")
        stacked: true

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                CsTextField {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Tokens.font.body.medium.pointSize * 10
                    placeholder: I18n.t("light.primary")
                    text: root.primaryHex
                    enabled: root.live
                    onEdited: root.primaryHex = text
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: Tokens.padding.extraLarge
                    implicitHeight: implicitWidth
                    radius: Tokens.rounding.full
                    color: root.parseHex(root.primaryHex) ? root.primaryHex : Colours.colours.outlineVariant
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                CsTextField {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Tokens.font.body.medium.pointSize * 10
                    placeholder: I18n.t("light.accent")
                    text: root.accentHex
                    enabled: root.live
                    onEdited: root.accentHex = text
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: Tokens.padding.extraLarge
                    implicitHeight: implicitWidth
                    radius: Tokens.rounding.full
                    color: root.parseHex(root.accentHex) ? root.accentHex : Colours.colours.outlineVariant
                }
            }
        }
    }

    SettingRow {
        label: I18n.t("light.rainbow")
        description: I18n.t("light.rainbow.desc")

        CsSwitch {
            checked: root.rainbow
            enabled: root.live
            onToggled: value => root.rainbow = value
        }
    }

    SliderRow {
        label: I18n.t("light.brightness")
        description: I18n.t("light.brightness.desc")
        showStops: true
        stops: root.levels
        value: root.pendingBrightness >= 0 ? root.pendingBrightness : (root.led.brightness ?? 0)
        valueText: String(Math.round(value))
        enabled: root.live
        onMoved: value => root.pendingBrightness = value
    }

    SliderRow {
        label: I18n.t("light.speed")
        description: I18n.t("light.speed.desc")
        showStops: true
        stops: root.levels
        value: root.pendingSpeed >= 0 ? root.pendingSpeed : (root.led.speed ?? 0)
        valueText: String(Math.round(value))
        enabled: root.live
        onMoved: value => root.pendingSpeed = value
    }

    SettingRow {
        label: I18n.t("light.direction")
        description: I18n.t("light.direction.desc")
        last: true

        CsSwitch {
            checked: root.reverse
            enabled: root.live
            onToggled: value => root.reverse = value
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        spacing: Tokens.spacing.medium

        Text {
            Layout.fillWidth: true
            visible: root.effectMessage !== ""
            text: root.effectMessage
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        Item {
            Layout.fillWidth: true
            visible: root.effectMessage === ""
        }

        CsButton {
            text: I18n.t("light.apply")
            primary: true
            enabled: root.live && !root.loading
            onClicked: root.applyEffect()
        }
    }

    SectionHeader {
        text: I18n.t("light.customTitle")
    }

    SettingRow {
        label: I18n.t("light.brush")
        description: I18n.t("light.customHint")
        first: true
        stacked: true

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsTextField {
                Layout.fillWidth: true
                Layout.minimumWidth: Tokens.font.body.medium.pointSize * 10
                placeholder: I18n.t("light.brush")
                text: root.brushHex
                enabled: root.live
                onEdited: root.brushHex = text
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Tokens.padding.extraLarge
                implicitHeight: implicitWidth
                radius: Tokens.rounding.full
                color: root.parseHex(root.brushHex) ? root.brushHex : Colours.colours.outlineVariant
            }

            CsButton {
                text: I18n.t("light.paint")
                tonal: true
                enabled: root.live
                onClicked: root.paintBrush()
            }

            CsButton {
                text: I18n.t("light.extinguish")
                flat: true
                enabled: root.live
                onClicked: root.paintSelected([0, 0, 0])
            }
        }
    }

    SettingRow {
        label: I18n.t("light.customPresets")
        description: I18n.t("light.customWrite")
        last: true

        RowLayout {
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("light.presetWhite")
                tonal: true
                enabled: root.live
                onClicked: root.presetWhite()
            }

            CsButton {
                text: I18n.t("light.presetCaelestia")
                tonal: true
                enabled: root.live
                onClicked: root.presetCaelestia()
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        spacing: Tokens.spacing.small

        Item {
            Layout.fillWidth: true
        }

        CsButton {
            text: I18n.t("light.saveCustom")
            primary: true
            enabled: root.live && !root.loading
            onClicked: root.saveCustom()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.large
        implicitHeight: customNote.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        RowLayout {
            id: customNote

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            CsIcon {
                text: "palette"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: root.customMessage !== "" ? root.customMessage : I18n.t("light.customHint")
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
        description: root.music.enabled ? I18n.t("light.music.running", root.music.app || "") : I18n.t("light.music.desc")
        first: true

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

    SliderRow {
        label: I18n.t("light.music.sensitivity")
        description: I18n.t("light.music.sensitivity.desc")
        stops: [0, 100]
        value: AppSettings.musicSensitivity
        valueText: String(Math.round(value))
        enabled: root.live
        onMoved: value => {
            AppSettings.musicSensitivity = Math.round(value);
            sensitivityTimer.restart();
        }
    }

    SliderRow {
        label: I18n.t("light.music.bgBrightness")
        description: I18n.t("light.music.bgBrightness.desc")
        stops: [0, 100]
        value: AppSettings.musicBgBrightness
        valueText: String(Math.round(value))
        enabled: root.live
        onMoved: value => {
            AppSettings.musicBgBrightness = Math.round(value);
            backgroundBrightnessTimer.restart();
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
            onToggled: value => {
                AppSettings.musicAutostart = value;
                root.configureMusic({ autostart: value });
            }
        }
    }

    Rectangle {
        visible: root.music.enabled
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.large
        implicitHeight: previewColumn.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        ColumnLayout {
            id: previewColumn

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            Text {
                text: I18n.t("light.music.level")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
            }

            CsProgressBar {
                Layout.fillWidth: true
                value: root.music.level ?? 0
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: Tokens.padding.extraLarge * 4
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: root.music.bands && root.music.bands.length > 0 ? root.music.bands : [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

                    Item {
                        required property var modelData

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: parent.height * Math.max(0.05, Math.min(1, Number(parent.modelData) || 0))
                            radius: Tokens.rounding.extraSmall
                            color: Colours.colours.primary
                        }
                    }
                }
            }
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
                                             : DaemonClient.status.sleeping && root.music.enabled ? I18n.t("light.music.sleeping")
                                             : root.music.error === "silence" ? I18n.t("light.music.silence")
                                             : root.music.error && root.music.error !== "" ? `${I18n.t("light.music.failed")}: ${root.music.error}`
                                                                              : I18n.t("light.music.hint")
                color: root.musicError !== "" || (root.music.error && root.music.error !== "silence") ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
