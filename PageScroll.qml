// SPDX-License-Identifier: GPL-3.0-or-later
//
// Scrollable page body, capped to the same reading width as Caelestia Nexus.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Flickable {
    id: root

    default property alias content: column.data

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: width
    contentHeight: column.implicitHeight + root.bottomMargin
    bottomMargin: Tokens.padding.extraLarge

    ColumnLayout {
        id: column

        x: Math.max(0, (root.width - Math.min(root.width, Math.round(Tokens.sizes.nexus.maxContentWidth * 8 / 5))) / 2)
        width: Math.min(root.width, Math.round(Tokens.sizes.nexus.maxContentWidth * 8 / 5))
        spacing: 1
    }
}
