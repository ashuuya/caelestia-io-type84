// SPDX-License-Identifier: GPL-3.0-or-later
//
// Soft edge fade for a scrollable list, the same effect as Caelestia's
// VerticalFadeFlickable: content dissolves at the edge only while something is
// still hidden behind it.

import QtQuick
import QtQuick.Effects
import Caelestia.Config

MultiEffect {
    id: root

    property Flickable flickable: null
    property real fadeAmount: 0.2

    readonly property bool canScroll: root.flickable !== null && root.flickable.contentHeight > root.flickable.height + 1
    property real topFade: root.canScroll && root.flickable.contentY > 1 ? 1 : 0
    property real bottomFade: root.canScroll && root.flickable.contentY < root.flickable.contentHeight - root.flickable.height - 1 ? 1 : 0
    readonly property real topEdge: Math.max(0.0001, root.topFade * root.fadeAmount)
    readonly property real bottomEdge: 1 - Math.max(0.0001, root.bottomFade * root.fadeAmount)

    maskEnabled: root.canScroll
    maskSpreadAtMin: 1
    maskThresholdMin: 0.5
    maskSource: mask

    Behavior on topFade {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveSlowEffects
            easing: Tokens.anim.expressiveSlowEffects
        }
    }

    Behavior on bottomFade {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveSlowEffects
            easing: Tokens.anim.expressiveSlowEffects
        }
    }

    Rectangle {
        id: mask

        anchors.fill: parent
        visible: false
        layer.enabled: true

        gradient: Gradient {
            orientation: Gradient.Vertical

            GradientStop {
                position: 0
                color: Qt.rgba(0, 0, 0, root.topFade > 0 ? 0 : 1)
            }
            GradientStop {
                position: root.topEdge
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: root.bottomEdge
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(0, 0, 0, root.bottomFade > 0 ? 0 : 1)
            }
        }
    }
}
