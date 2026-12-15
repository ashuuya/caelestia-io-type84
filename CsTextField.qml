// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 outlined text field: 56 dp, 1 dp outline that turns 2 dp primary on
// focus, and a label that floats into a notch cut in the top border.
// The notch is painted with the dialog surface colour, so the field must sit
// on a CsDialog card.

import QtQuick
import Caelestia.Config

Rectangle {
    id: root

    readonly property var palette: Colours
    readonly property bool floating: input.activeFocus || input.text !== ""

    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    property bool readOnly: false
    property color notch: root.palette.ready ? root.palette.layer(root.palette.colours.surfaceContainerLow, 1) : "transparent"
    signal accepted()
    signal edited()

    implicitHeight: Tokens.padding.extraLarge * 2
    implicitWidth: Tokens.font.body.medium.pointSize * 24
    radius: Tokens.rounding.small
    color: "transparent"
    border.width: input.activeFocus ? 2 : 1
    border.color: input.activeFocus ? root.palette.colours.primary : root.palette.colours.outline

    Behavior on border.width {
        NumberAnimation {
            duration: Tokens.anim.durations.normal
            easing: Tokens.anim.standard
        }
    }

    Behavior on border.color {
        ColorAnimation {
            duration: Tokens.anim.durations.normal
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: if (!root.readOnly) input.forceActiveFocus()
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        verticalAlignment: TextInput.AlignVCenter
        color: root.palette.colours.onSurface
        selectionColor: root.palette.colours.primary
        selectedTextColor: root.palette.colours.onPrimary
        font: Tokens.font.body.medium
        readOnly: root.readOnly
        echoMode: root.password ? TextInput.Password : TextInput.Normal
        clip: true
        onAccepted: root.accepted()
        onTextEdited: root.edited()
    }

    Rectangle {
        visible: root.floating && root.notch.a > 0
        x: label.x - Tokens.padding.extraSmall
        y: -height / 2
        width: label.implicitWidth + Tokens.padding.extraSmall * 2
        height: label.implicitHeight + Tokens.padding.extraSmall / 2
        color: root.notch
    }

    Text {
        id: label

        x: Tokens.padding.large
        y: root.floating ? -implicitHeight / 2 : (parent.height - implicitHeight) / 2
        text: root.placeholder
        color: input.activeFocus ? root.palette.colours.primary : root.palette.colours.onSurfaceVariant
        font: root.floating ? Tokens.font.label.small : Tokens.font.body.medium

        Behavior on y {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.normal
            }
        }
    }
}
