// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 determinate linear progress indicator: a constant 4 dp active indicator
// that fills from 0 % to 100 %, 4 dp track after a 4 dp gap, and a stop
// indicator at the end. The shape never changes with the transfer.
// Reference: m3.material.io/components/progress-indicators/specs

import QtQuick
import Caelestia.Components
import Caelestia.Config
import "js/design.js" as Design

Item {
    id: root

    readonly property var theme: Colours
    readonly property bool ready: root.theme.ready
    readonly property real clamped: Math.max(0, Math.min(1, root.value))
    readonly property real lineWidth: Tokens.padding.extraSmall
    readonly property real gap: Tokens.spacing.extraSmall
    readonly property real activeWidth: root.clamped * root.width

    property real value: 0
    property bool wavy: false
    // A download waves shorter and faster than seeding, so the two are
    // distinguishable at a glance.
    property bool downloading: false

    implicitHeight: Tokens.padding.small
    implicitWidth: Tokens.font.body.medium.pointSize * 20

    // The wave draws itself up to the current value with the pen's round cap;
    // its length is tied to the full track so the wavelength stays constant.
    WavyLine {
        id: wave

        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        implicitHeight: root.lineWidth * wave.amplitudeMultiplier * 2 + root.lineWidth
        lineWidth: root.lineWidth
        frequency: root.downloading ? 18 : 6
        startX: 0
        fullLength: root.width
        value: root.clamped
        visible: root.clamped > 0
        amplitudeMultiplier: root.wavy ? 0.5 : 0
        color: root.ready ? root.theme.colours.primary : "transparent"

        Behavior on value {
            NumberAnimation {
                duration: Tokens.anim.durations.normal
                easing: Tokens.anim.standard
            }
        }

        Behavior on amplitudeMultiplier {
            NumberAnimation {
                // Slow enough that finishing a download does not snap the wave flat.
                duration: Tokens.anim.durations.expressiveSlowEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        NumberAnimation on waveProgress {
            running: root.wavy || wave.amplitudeMultiplier > 0.01
            from: 0
            to: 1
            duration: Design.progressWaveDuration
            loops: Animation.Infinite
            easing.type: Easing.Linear
        }
    }
}
