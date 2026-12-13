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

    layer.enabled: true
    layer.effect: CsFadeMask {
        flickable: root
    }

    ColumnLayout {
        id: column

        x: Math.max(0, (root.width - Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)) / 2)
        width: Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)
        spacing: 1
    }
}
