// SPDX-License-Identifier: GPL-3.0-or-later
//
// One connected settings row from Caelestia Nexus: label and description on the
// left, control on the right. Rows stack with a one-pixel gap and share rounded
// corners at the ends through CsConnectedRect.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

CsConnectedRect {
    id: root

    default property alias control: slot.data
    property string label: ""
    property string description: ""
    property bool interactive: false
    // Divided list row inside SettingGroup: no own card, thin separator below.
    property bool divided: false
    signal clicked()

    color: root.divided ? "transparent" : Colours.layer(Colours.colours.surfaceContainerLow, 1)
    topLeftRadius: root.divided ? 0 : (root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)
    topRightRadius: root.divided ? 0 : (root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)
    bottomLeftRadius: root.divided ? 0 : (root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)
    bottomRightRadius: root.divided ? 0 : (root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)

    Layout.fillWidth: true
    implicitHeight: Math.max(text.implicitHeight, slot.implicitHeight) + Tokens.padding.medium * 2

    Rectangle {
        visible: root.divided && !root.last
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        anchors.bottom: parent.bottom
        height: 1
        color: Colours.colours.outlineVariant
    }

    CsStateLayer {
        id: stateLayer

        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        enabled: root.interactive
        visible: root.interactive
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        anchors.topMargin: Tokens.padding.medium
        anchors.bottomMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        ColumnLayout {
            id: text

            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: root.label
                textFormat: Text.PlainText
                color: Colours.colours.onSurface
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.description !== ""
                text: root.description
                textFormat: Text.PlainText
                color: Colours.colours.outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        Item {
            id: slot

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
