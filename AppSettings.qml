// SPDX-License-Identifier: GPL-3.0-or-later
//
// UI state only. Device profiles stay in ~/.config/io-type84 and are owned by
// the daemon, not by the window.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "js/keymap.js" as Keymap

Singleton {
    id: root

    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia-io-type84`
    readonly property string configPath: `${root.configDir}/ui.json`

    property string language: "ru"
    property string page: "performance"
    property bool fnLayer: false
    property var selection: Keymap.wasd.slice()
    property bool loaded: false
    property bool loading: false

    function load(text) {
        root.loading = true;
        try {
            const data = JSON.parse(text);
            if (data.language === "ru" || data.language === "en")
                root.language = data.language;
            if (typeof data.page === "string")
                root.page = data.page;
            if (typeof data.fnLayer === "boolean")
                root.fnLayer = data.fnLayer;
            if (Array.isArray(data.selection))
                root.selection = data.selection.filter(s => typeof s === "number");
        } catch (e) {
            console.warn("ui.json:", e);
        }
        root.loading = false;
        root.loaded = true;
    }

    function save() {
        if (!root.loaded || root.loading)
            return;
        file.setText(JSON.stringify({
            language: root.language,
            page: root.page,
            fnLayer: root.fnLayer,
            selection: root.selection
        }, null, 2) + "\n");
    }

    onLanguageChanged: root.save()
    onPageChanged: root.save()
    onFnLayerChanged: root.save()
    onSelectionChanged: root.save()

    FileView {
        id: file

        path: root.configPath
        atomicWrites: true
        onLoaded: root.load(text())
        onLoadFailed: root.loaded = true
    }

    Process {
        command: ["mkdir", "-p", root.configDir]
        running: true
        onExited: file.reload()
    }
}
