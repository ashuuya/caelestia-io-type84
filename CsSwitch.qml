// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 switch on the Caelestia palette. Uses the Qt Quick template so keyboard
// focus, checked state and toggled() behave like a real control.

import QtQuick
import QtQuick.Templates as T
import Caelestia.Config

T.Switch {
    id: root

    readonly property var palette: Colours

    implicitWidth: indicator.implicitWidth
    implicitHeight: indicator.implicitHeight
    width: implicitWidth
    height: implicitHeight
    opacity: root.enabled ? 1 : 0.38

    indicator: Rectangle {
        id: track

        readonly property real knobSize: root.height - Tokens.padding.extraSmall
        readonly property real knobWidth: root.pressed ? knobSize * 1.2 : knobSize

        implicitWidth: implicitHeight * 1.7
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2

        radius: Tokens.rounding.full
        color: root.checked ? Colours.colours.primary : Colours.layer(Colours.colours.surfaceContainerHighest, 1)

        Rectangle {
            id: knob

            x: root.checked ? track.width - width - Tokens.padding.extraSmall / 2 : Tokens.padding.extraSmall / 2
            width: track.knobWidth
            height: track.knobSize
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.rounding.full
            color: root.checked ? Colours.colours.onPrimary : Colours.layer(Colours.colours.outline, 2)

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }
        }

        CsIcon {
            anchors.centerIn: knob
            visible: root.checked
            text: "check"
            color: Colours.colours.primary
            fontStyle: Tokens.font.icon.small
        }
    }

    contentItem: Item {}
}
