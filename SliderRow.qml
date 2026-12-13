// SPDX-License-Identifier: GPL-3.0-or-later
//
// Connected settings row with a full-width slider under the label, modelled on
// Caelestia Nexus: label on the left, static value on the right, slider below.
// Rows stack with a one-pixel gap and share rounded corners at the ends.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    property string label: ""
    property string description: ""
    property string valueText: ""
    property bool first: false
    property bool last: false

    // CsSlider pass-through.
    property var stops: []
    property real value: 0
    property bool integerStops: true
    property bool showStops: false

    signal moved(real value)

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2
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
        enabled: false
        visible: false
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        anchors.topMargin: Tokens.padding.medium
        anchors.bottomMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: root.label
                color: Colours.colours.onSurface
                font: Tokens.font.body.medium
                elide: Text.ElideRight
            }

            Text {
                text: root.valueText
                color: Colours.colours.outline
                font: Tokens.font.body.small
                visible: text !== ""
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.description !== ""
            text: root.description
            color: Colours.colours.outline
            font: Tokens.font.label.small
            elide: Text.ElideRight
        }

        CsSlider {
            Layout.fillWidth: true
            stops: root.stops
            integerStops: root.integerStops
            showStops: root.showStops
            value: root.value
            onMoved: value => root.moved(value)
        }
    }
}
