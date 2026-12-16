// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 expressive search bar: one fixed width, no focus morph. The search glyph
// sits on the leading edge, clear on the trail.

import QtQuick
import Caelestia.Config
import "js/design.js" as Design

Rectangle {
    id: root

    readonly property var theme: Colours

    property alias text: input.text
    property string placeholder: ""
    property real maxWidth: Tokens.font.body.medium.pointSize * 20
    property bool error: false

    signal accepted()

    // Fixed line height: TextInput.implicitHeight follows per-script fallback
    // fonts, so Cyrillic text used to grow the bar by 2 px.
    implicitHeight: Math.ceil(inputMetrics.height + Tokens.padding.large * 2)
    implicitWidth: root.maxWidth
    radius: Tokens.rounding.full
    // Same material as Caelestia's settings search: the lowest container on a
    // fixed 1 dp outlineVariant border, so focus changes colour only.
    color: root.theme.ready ? root.theme.colours.surfaceContainerLowest : "transparent"
    border.width: input.activeFocus ? Design.strokeThick : Design.strokeThin
    border.color: !root.theme.ready ? "transparent"
        : root.error ? root.theme.colours.error
        : input.activeFocus ? root.theme.colours.primary
        : root.theme.colours.outlineVariant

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
        onClicked: input.forceActiveFocus()
    }

    CsIcon {
        id: leading

        anchors.left: parent.left
        anchors.leftMargin: Tokens.padding.large
        anchors.verticalCenter: parent.verticalCenter
        text: "search"
        color: root.theme.colours.onSurfaceVariant
    }

    CsButton {
        id: clearButton

        anchors.right: parent.right
        anchors.rightMargin: Tokens.padding.large
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: Tokens.font.icon.medium.pointSize + Tokens.padding.medium + Tokens.padding.small
        visible: root.text !== ""
        icon: "close"
        radiusMorph: false
        // The circular container appears only while the pointer is over it.
        flat: !clearButton.hovered
        onClicked: input.text = ""
    }

    FontMetrics {
        id: inputMetrics

        font: input.font
    }

    TextInput {
        id: input

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large + leading.implicitWidth + Tokens.spacing.medium
        anchors.rightMargin: Tokens.padding.large + (clearButton.visible ? clearButton.width + Tokens.spacing.small : 0)
        verticalAlignment: TextInput.AlignVCenter
        color: root.theme.colours.onSurface
        selectionColor: root.theme.colours.primary
        selectedTextColor: root.theme.colours.onPrimary
        font: Tokens.font.body.large
        clip: true
        activeFocusOnTab: true
        Accessible.name: root.placeholder
        onAccepted: root.accepted()
        onTextEdited: root.error = false
        Keys.onEscapePressed: event => {
            if (input.text !== "") {
                input.text = "";
                event.accepted = true;
            } else {
                input.focus = false;
                event.accepted = true;
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: root.placeholder
            color: root.theme.colours.onSurfaceVariant
            font: input.font
        }
    }
}
