// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 outlined text field: 56 dp, 1 dp outline that turns 2 dp primary on
// focus, error state, optional clear action and a floating notch label.
// The notch colour is configurable so the field can sit on a row or a dialog.

import QtQuick
import Caelestia.Config
import "js/design.js" as Design

Item {
    id: root

    readonly property var theme: Colours
    readonly property bool floating: input.activeFocus || input.text !== ""
    readonly property real fieldHeight: Tokens.padding.extraLarge * 2
    readonly property bool showError: root.error && root.errorText !== ""

    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    property bool readOnly: false
    property bool error: false
    property string errorText: ""
    property bool clearable: false
    property color notch: root.theme.ready ? root.theme.layer(root.theme.colours.surfaceContainerLow, 1) : "transparent"
    signal accepted()
    signal edited()

    implicitHeight: root.fieldHeight + (root.showError ? errorLabel.implicitHeight + Tokens.spacing.extraSmall : 0)
    implicitWidth: Tokens.font.body.medium.pointSize * 24

    Rectangle {
        id: field

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.fieldHeight
        radius: Tokens.rounding.small
        color: "transparent"
        border.width: input.activeFocus ? Design.strokeThick : Design.strokeThin
        border.color: root.error ? root.theme.colours.error
            : input.activeFocus ? root.theme.colours.primary
            : root.theme.colours.outline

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
            anchors.rightMargin: clearButton.visible ? clearButton.width + Tokens.spacing.small + Tokens.padding.small : Tokens.padding.large
            verticalAlignment: TextInput.AlignVCenter
            color: root.theme.colours.onSurface
            selectionColor: root.theme.colours.primary
            selectedTextColor: root.theme.colours.onPrimary
            font: Tokens.font.body.medium
            readOnly: root.readOnly
            activeFocusOnTab: !root.readOnly
            echoMode: root.password ? TextInput.Password : TextInput.Normal
            clip: true
            Accessible.name: root.placeholder
            Accessible.description: root.errorText
            onAccepted: root.accepted()
            onTextEdited: {
                root.error = false;
                root.edited();
            }
            Keys.onEscapePressed: event => {
                input.focus = false;
                event.accepted = true;
            }
        }

        Rectangle {
            visible: root.floating && root.theme.ready && root.notch.a > 0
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
            textFormat: Text.PlainText
            color: root.error ? root.theme.colours.error
                : input.activeFocus ? root.theme.colours.primary
                : root.theme.colours.onSurfaceVariant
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

        CsButton {
            id: clearButton

            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.small
            anchors.verticalCenter: parent.verticalCenter
            visible: root.clearable && input.text !== ""
            enabled: visible
            flat: true
            icon: "close"
            iconFill: 0
            implicitWidth: implicitHeight
            onClicked: {
                input.text = "";
                root.edited();
                input.forceActiveFocus();
            }
        }
    }

    Text {
        id: errorLabel

        anchors.top: field.bottom
        anchors.topMargin: Tokens.spacing.extraSmall
        anchors.left: parent.left
        anchors.leftMargin: Tokens.padding.large
        width: parent.width - Tokens.padding.large * 2
        visible: root.showError
        text: root.errorText
        textFormat: Text.PlainText
        color: root.theme.colours.error
        font: Tokens.font.label.small
        elide: Text.ElideRight
    }
}
