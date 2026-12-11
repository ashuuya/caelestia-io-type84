// SPDX-License-Identifier: GPL-3.0-or-later
//
// Caelestia Palette — shared palette adapter for QML applications running
// outside the Caelestia shell. Reads ~/.local/state/caelestia/scheme.json and
// exposes the same colour helpers as the shell's services/Colours.qml.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Images

Singleton {
    id: root

    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/caelestia`
    // Test hook: point the module at a fixture instead of the live palette.
    readonly property string schemePath: Quickshell.env("CAELESTIA_PALETTE_SCHEME") || `${root.stateDir}/scheme.json`
    // Test hook: same idea for the wallpaper path.
    readonly property string wallpaperPath: Quickshell.env("CAELESTIA_PALETTE_WALLPAPER") || `${root.stateDir}/wallpaper/path.txt`

    property bool ready: false
    property string error: ""
    property var colours: ({})
    property string mode: ""

    readonly property alias wallLuminance: analyser.luminance

    signal changed()

    property bool _loadedOnce: false

    function layer(c: color, layer: var): color {
        return math.layer(c, layer);
    }

    function alterColour(c: color, alter: var, layer: var): color {
        // Shell form: alterColour(colour, alpha, layer).
        // SPEC form: alterColour(colour, alpha) defaults to layer 1.
        if (layer === undefined)
            return math.alterColour(c, alter ?? 1, 1);
        return math.alterColour(c, alter, layer);
    }

    function on(c: color): color {
        return math.on(c);
    }

    PaletteMath {
        id: math

        light: root.mode === "light"
        enabled: Tokens.transparency.enabled
        base: Math.max(0, Math.min(1, Tokens.transparency.base - (root.mode === "light" ? 0.1 : 0)))
        layers: Math.max(0, Math.min(1, Tokens.transparency.layers))
        wallLuminance: root.wallLuminance
    }

    FileView {
        id: schemeFile

        path: root.schemePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.load()
        onLoadFailed: error => root.fail(`cannot read ${root.schemePath}: ${FileViewError.toString(error)}`)

        JsonAdapter {
            id: scheme

            property var colours
            property string mode
        }
    }

    FileView {
        id: wallpaperFile

        path: root.wallpaperPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: analyser.source = text().trim()
        onLoadFailed: analyser.source = ""
    }

    ImageAnalyser {
        id: analyser
    }

    function fail(reason: string): void {
        root.ready = false;
        root.error = reason;
        root.colours = ({});
        root.mode = "";
    }

    function load(): void {
        try {
            JSON.parse(schemeFile.text());
        } catch (e) {
            root.fail(`invalid JSON in ${root.schemePath}: ${e.message}`);
            return;
        }

        if (!scheme.colours || typeof scheme.colours !== "object") {
            root.fail(`${root.schemePath} has no colours object`);
            return;
        }

        if (scheme.mode !== "dark" && scheme.mode !== "light") {
            root.fail(`${root.schemePath} has unsupported mode "${scheme.mode}"`);
            return;
        }

        const out = {};
        for (const [name, colour] of Object.entries(scheme.colours)) {
            const hex = typeof colour === "string" ? colour.replace(/^#/, "").toLowerCase() : "";
            if (!/^[0-9a-f]{6}$/.test(hex)) {
                root.fail(`invalid colour "${name}" in ${root.schemePath}: "${colour}"`);
                return;
            }
            out[name] = `#${hex}`;
        }

        root.colours = out;
        root.mode = scheme.mode;
        root.error = "";
        root.ready = true;

        if (root._loadedOnce)
            root.changed();
        root._loadedOnce = true;
    }
}
