// SPDX-License-Identifier: GPL-3.0-or-later
//
// One shared platform for a divided settings list: rounded like a connected
// group, rows inside are separated by thin lines instead of separate cards.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    default property alias content: column.data

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: Tokens.rounding.extraLarge
    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

    ColumnLayout {
        id: column

        x: 0
        y: 0
        width: parent.width
        spacing: 0
    }
}
