// SPDX-License-Identifier: GPL-3.0-or-later
//
// Scrollable page body, capped to the same reading width as Caelestia Nexus.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "js/design.js" as Design

Flickable {
    id: root

    default property alias content: column.data

    property bool doneFakeFlick: false

    clip: true
    contentWidth: width
    contentHeight: column.implicitHeight
    bottomMargin: Tokens.padding.extraLarge
    maximumFlickVelocity: 3000
    flickableDirection: Flickable.VerticalFlick

    // Same rebound as Caelestia's StyledFlickable: one extra fling makes the
    // spring settle with the system motion instead of snapping back.
    rebound: Transition {
        NumberAnimation {
            properties: "x,y"
            duration: Tokens.anim.durations.expressiveDefaultSpatial
            easing: Tokens.anim.expressiveDefaultSpatial
        }

        onRunningChanged: {
            if (!running && !root.doneFakeFlick) {
                root.doneFakeFlick = true;
                root.flick(1, 1);
                root.flick(-1, -1);
                Qt.callLater(() => root.cancelFlick());
            }
        }
    }

    TapHandler {
        onTapped: root.focus = true
    }

    Timer {
        running: root.doneFakeFlick
        interval: Design.fakeFlickInterval
        onTriggered: root.doneFakeFlick = false
    }

    layer.enabled: true
    layer.effect: CsFadeMask {
        flickable: root
    }

    ColumnLayout {
        id: column

        x: Math.max(0, (root.width - Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)) / 2)
        width: Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)
        spacing: Tokens.spacing.extraSmall / 2
    }
}
