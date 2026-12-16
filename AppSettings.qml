// SPDX-License-Identifier: GPL-3.0-or-later
//
// UI state only. Local profiles, backups and their legacy importer live in
// ProfileStore (~/.config/caelestia-io-type84); the keyboard keeps the active
// configuration and the daemon owns the HID link.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "js/keymap.js" as Keymap

Singleton {
    id: root

    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia-io-type84`
    readonly property string configPath: `${root.configDir}/ui.json`
    readonly property string legacySettingsPath: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/io-type84/settings.json`

    property string language: "ru"
    property string page: "switches"
    property bool fnLayer: false
    property var selection: Keymap.wasd.slice()
    property int musicMode: 13
    property int musicBgMode: 0
    property int musicSensitivity: 65
    property int musicBgBrightness: 25
    property bool musicAutostart: false
    property string musicApp: ""
    property bool loaded: false
    property bool loading: false
    property bool _legacyTried: false
    property int reloadToken: 0

    function tryLegacySettings() {
        if (root._legacyTried)
            return;
        root._legacyTried = true;
        legacySettings.path = root.legacySettingsPath;
        legacySettings.reload();
    }

    function loadLegacySettings(text) {
        try {
            const data = JSON.parse(text);
            if (data.language === "ru" || data.language === "en")
                root.language = data.language;
        } catch (e) {
            console.warn("legacy settings.json:", e);
        }
    }

    function load(text) {
        root.loading = true;
        let hasLanguage = false;
        try {
            const data = JSON.parse(text);
            if (data.language === "ru" || data.language === "en") {
                root.language = data.language;
                hasLanguage = true;
            }
            if (typeof data.page === "string")
                root.page = data.page === "performance" ? "switches" : data.page;
            if (typeof data.fnLayer === "boolean")
                root.fnLayer = data.fnLayer;
            if (Array.isArray(data.selection))
                root.selection = data.selection.filter(s => typeof s === "number");
            if (typeof data.musicMode === "number")
                root.musicMode = data.musicMode;
            if (typeof data.musicBgMode === "number")
                root.musicBgMode = data.musicBgMode;
            if (typeof data.musicSensitivity === "number")
                root.musicSensitivity = data.musicSensitivity;
            if (typeof data.musicBgBrightness === "number")
                root.musicBgBrightness = data.musicBgBrightness;
            if (typeof data.musicAutostart === "boolean")
                root.musicAutostart = data.musicAutostart;
            if (typeof data.musicApp === "string")
                root.musicApp = data.musicApp;
        } catch (e) {
            console.warn("ui.json:", e);
        }
        root.loading = false;
        root.loaded = true;
        if (!hasLanguage)
            root.tryLegacySettings();
    }

    function save() {
        if (!root.loaded || root.loading)
            return;
        file.setText(JSON.stringify({
            language: root.language,
            page: root.page,
            fnLayer: root.fnLayer,
            selection: root.selection,
            musicMode: root.musicMode,
            musicBgMode: root.musicBgMode,
            musicSensitivity: root.musicSensitivity,
            musicBgBrightness: root.musicBgBrightness,
            musicAutostart: root.musicAutostart,
            musicApp: root.musicApp
        }, null, 2) + "\n");
    }

    onLanguageChanged: root.save()
    onPageChanged: root.save()
    onFnLayerChanged: root.save()
    onSelectionChanged: root.save()
    onMusicModeChanged: root.save()
    onMusicBgModeChanged: root.save()
    onMusicSensitivityChanged: root.save()
    onMusicBgBrightnessChanged: root.save()
    onMusicAutostartChanged: root.save()
    onMusicAppChanged: root.save()

    FileView {
        id: file

        path: root.configPath
        atomicWrites: true
        onLoaded: root.load(text())
        onLoadFailed: {
            root.loaded = true;
            root.tryLegacySettings();
        }
    }

    FileView {
        id: legacySettings

        path: ""
        onLoaded: root.loadLegacySettings(text())
    }

    Process {
        command: ["mkdir", "-p", root.configDir]
        running: true
        onExited: file.reload()
    }
}
