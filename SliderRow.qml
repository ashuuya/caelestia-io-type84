// SPDX-License-Identifier: GPL-3.0-or-later
//
// Connected settings row with a slider, modelled on Caelestia Nexus
// modules/nexus/common/SliderRow.qml: optional icon, label and value, then a
// 24 dp slider with mouse wheel support.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

CsConnectedRect {
    id: root

    property string icon: ""
    property string label: ""
    property string description: ""
    property string valueText: ""
    // CsSlider pass-through.
    property var stops: []
    property real value: 0
    property bool integerStops: true
    property bool showStops: false

    signal moved(real value)

    Layout.fillWidth: true
    implicitHeight: rowLayout.implicitHeight + Tokens.padding.largeIncreased + Tokens.padding.large

    RowLayout {
        id: rowLayout

        anchors.fill: parent
        anchors.margins: Tokens.padding.largeIncreased
        anchors.topMargin: Tokens.padding.large
        spacing: Tokens.spacing.medium

        CsIcon {
            visible: root.icon !== ""
            text: root.icon
            color: Colours.colours.onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    Layout.fillWidth: true
                    text: root.label
                    textFormat: Text.PlainText
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                }

                Text {
                    text: root.valueText
                    textFormat: Text.PlainText
                    color: Colours.colours.outline
                    font: Tokens.font.body.small
                    visible: text !== ""
                }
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

            CsSlider {
                Layout.fillWidth: true
                stops: root.stops
                integerStops: root.integerStops
                showStops: root.showStops
                value: root.value
                accessibleName: root.label
                onMoved: value => root.moved(value)
            }
        }
    }
}
