// SPDX-License-Identifier: GPL-3.0-or-later
//
// List with soft fading edges, following Caelestia's VerticalFadeListView
// (installed 2.5.0). The effect is an opacity mask, not a blur: a gradient
// alpha mask on the list's layer. An edge fades only when there is content
// hidden behind it, as in Caelestia.

import QtQuick
import QtQuick.Effects
import Caelestia.Config

ListView {
    id: root

    // Fade height in pixels; converted to gradient positions.
    property real fadePx: Tokens.padding.extraExtraLarge

    readonly property real fadeRatio: Math.min(0.5, root.fadePx / Math.max(1, root.height))
    readonly property bool canScroll: root.contentHeight > root.height + 1
    readonly property real topFade: root.canScroll && root.contentY > 1 ? root.fadeRatio : 0
    readonly property real bottomFade: root.canScroll && root.contentY < root.contentHeight - root.height - 1 ? root.fadeRatio : 0
    // Non-zero gaps keep the gradient strictly increasing.
    readonly property real topEdge: Math.max(0.0001, root.topFade)
    readonly property real bottomEdge: 1 - Math.max(0.0001, root.bottomFade)

    maximumFlickVelocity: 3000
    flickableDirection: Flickable.VerticalFlick
    orientation: ListView.Vertical
    clip: true

    layer.enabled: true
    layer.effect: MultiEffect {
        maskEnabled: root.canScroll
        maskSpreadAtMin: 1
        maskThresholdMin: 0.5
        maskSource: mask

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
}
