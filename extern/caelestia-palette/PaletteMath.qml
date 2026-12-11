// SPDX-License-Identifier: GPL-3.0-or-later
//
// Colour maths ported from Caelestia shell services/Colours.qml.
// Kept as a separate object so the formulas can be unit-tested with
// explicit light/transparency/wall-luminance inputs.

import QtQuick

QtObject {
    id: root

    property bool light: false
    property bool enabled: false
    property real base: 1
    property real layers: 1
    property real wallLuminance: 0

    function getLuminance(c: color): real {
        if (c.r == 0 && c.g == 0 && c.b == 0)
            return 0;
        return Math.sqrt(0.299 * (c.r ** 2) + 0.587 * (c.g ** 2) + 0.114 * (c.b ** 2));
    }

    function alterColour(c: color, a: real, layer: int): color {
        const luminance = getLuminance(c);

        const offset = (!root.light || layer == 1 ? 1 : -layer / 2) * (root.light ? 0.2 : 0.3) * (1 - root.base) * (1 + root.wallLuminance * (root.light ? (layer == 1 ? 3 : 1) : 2.5));
        const scale = (luminance + offset) / luminance;
        const r = Math.max(0, Math.min(1, c.r * scale));
        const g = Math.max(0, Math.min(1, c.g * scale));
        const b = Math.max(0, Math.min(1, c.b * scale));

        return Qt.rgba(r, g, b, a);
    }

    function layer(c: color, layer: var): color {
        if (!root.enabled)
            return c;

        return layer === 0 ? Qt.alpha(c, root.base) : alterColour(c, root.layers, layer ?? 1);
    }

    function on(c: color): color {
        if (c.hslLightness < 0.5)
            return Qt.hsla(c.hslHue, c.hslSaturation, 0.9, 1);
        return Qt.hsla(c.hslHue, c.hslSaturation, 0.1, 1);
    }
}
