// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 switch on the Caelestia palette. `checked` is the model owned by the
// page; the thumb follows `shown` so a click never breaks the model binding.

import QtQuick
import Caelestia.Config

Item {
    id: root

    property bool checked: false
    property bool shown: checked
    property bool enabled: true
    signal toggled(bool value)

    readonly property bool pressed: area.pressed
    readonly property var palette: Colours

    implicitWidth: track.implicitWidth
    implicitHeight: track.implicitHeight
    width: implicitWidth
    height: implicitHeight
    opacity: root.enabled ? 1 : 0.38
    activeFocusOnTab: true

    onCheckedChanged: root.shown = root.checked

    function toggle(): void {
        if (!root.enabled)
            return;
        root.shown = !root.shown;
        root.toggled(root.shown);
    }

    Rectangle {
        id: track

        anchors.fill: parent
        readonly property real knobSize: root.height - Tokens.padding.extraSmall

        implicitWidth: implicitHeight * 1.7
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2

        radius: Tokens.rounding.full
        color: root.shown ? Colours.colours.primary : Colours.layer(Colours.colours.surfaceContainerHighest, 1)

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Rectangle {
            id: knob

            x: root.shown ? track.width - width - Tokens.padding.extraSmall / 2 : Tokens.padding.extraSmall / 2
            width: track.knobSize
            height: track.knobSize
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.rounding.full
            color: root.shown ? Colours.colours.onPrimary : Colours.layer(Colours.colours.outline, 2)

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastEffects
                }
            }
        }

        CsIcon {
            anchors.centerIn: knob
            visible: root.shown
            text: "check"
            color: Colours.colours.primary
            fontStyle: Tokens.font.icon.small
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggle();
            event.accepted = true;
        }
    }
}
