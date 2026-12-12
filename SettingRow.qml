// SPDX-License-Identifier: GPL-3.0-or-later
//
// One connected settings row: label and description on the left, control on the
// right. Rows stack with a one-pixel gap and share rounded corners at the ends.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    default property alias control: slot.data
    property string label: ""
    property string description: ""
    property bool first: false
    property bool last: false
    property bool interactive: false

    Layout.fillWidth: true
    implicitHeight: Math.max(text.implicitHeight, slot.implicitHeight) + Tokens.padding.medium * 2
    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
    topLeftRadius: stateLayer.pressed ? Tokens.rounding.large : (root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)
    topRightRadius: root.topLeftRadius
    bottomLeftRadius: stateLayer.pressed ? Tokens.rounding.large : (root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall)
    bottomRightRadius: root.bottomLeftRadius

    Behavior on topLeftRadius {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveFastEffects
            easing: Tokens.anim.standard
        }
    }

    Behavior on bottomLeftRadius {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveFastEffects
            easing: Tokens.anim.standard
        }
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

    signal clicked()

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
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
                color: Colours.colours.onSurface
                font: Tokens.font.body.medium
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.description !== ""
                text: root.description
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
