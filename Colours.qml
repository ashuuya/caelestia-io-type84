// SPDX-License-Identifier: GPL-3.0-or-later
//
// The live Caelestia palette. No fallback: when the palette is not readable the
// app shows the error instead of inventing colours.

pragma Singleton

import QtQuick
import Quickshell
import "extern/caelestia-palette"

Singleton {
    id: root

    readonly property bool ready: CaelestiaPalette.ready
    readonly property var colours: CaelestiaPalette.colours
    readonly property string mode: CaelestiaPalette.mode
    readonly property string error: CaelestiaPalette.error
    readonly property bool light: root.mode === "light"

    function layer(c: color, layer: var): color {
        return CaelestiaPalette.layer(c, layer);
    }

    function alterColour(c: color, alter: var, layer: var): color {
        return CaelestiaPalette.alterColour(c, alter, layer);
    }

    function on(c: color): color {
        return CaelestiaPalette.on(c);
    }
}
