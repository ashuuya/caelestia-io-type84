// SPDX-License-Identifier: GPL-3.0-or-later
//
// Modal card used by the add and settings dialogs.

import QtQuick
import Caelestia.Config

Item {
    id: root

    readonly property var palette: Colours

    default property alias content: body.data
    property string title: ""
    property bool open: false
    // Dialogs that carry a connected list sit on the page surface; alerts keep
    // the raised surface.
    property color cardColor: root.palette.ready ? root.palette.layer(root.palette.colours.surfaceContainerHigh, 0) : "transparent"
    signal closed()

    visible: open
    anchors.fill: parent
    z: 100

    // Every dialog closes through this signal; keep `open` in sync so the
    // backdrop click and the close button actually dismiss the modal.
    onClosed: root.open = false

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.palette.colours.scrim, 0.45)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        // MD3 basic dialog: up to 560 dp wide.
        width: Math.min(Tokens.font.body.medium.pointSize * 40, parent.width - Tokens.padding.extraLarge * 4)
        height: column.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: root.cardColor

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.medium

            Row {
                width: parent.width
                spacing: Tokens.spacing.small

                Text {
                    width: parent.width - closeButton.width - Tokens.spacing.small
                    text: root.title
                    color: root.palette.colours.onSurface
                    font: Tokens.font.title.medium
                    elide: Text.ElideRight
                }

                CsButton {
                    id: closeButton
                    flat: true
                    icon: "close"
                    iconFill: 0
                    implicitWidth: implicitHeight
                    onClicked: root.closed()
                }
            }

            Column {
                id: body

                width: parent.width
                spacing: Tokens.spacing.medium
            }
        }
    }
}
