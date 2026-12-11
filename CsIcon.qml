// SPDX-License-Identifier: GPL-3.0-or-later
//
// Material Symbols icon, built the way Caelestia's MaterialIcon does it.

import QtQuick
import Caelestia.Config

Text {
    id: root

    readonly property var palette: Colours
    property font fontStyle: Tokens.font.icon.medium
    property real fill: 1
    // Shell drops the grade in dark themes; -25 keeps the glyphs readable on dark surfaces.
    property int grade: root.palette.mode === "light" ? 0 : -25

    font: Tokens.font.icon.size(fontStyle.pointSize).weight(fontStyle.weight).vaxes(fontStyle.variableAxes).fill(root.fill.toFixed(1)).grade(root.grade).build()
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    // Shell renders icons natively; without this the FILL axis is ignored and glyphs stay outlined.
    renderType: Text.NativeRendering

    // Glyphs sit high in the em box; shell nudges them down one pixel.
    transform: Translate {
        y: 1
    }
}
