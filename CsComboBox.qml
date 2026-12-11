// SPDX-License-Identifier: GPL-3.0-or-later
//
// Select control: a tonal button that opens a short MD3 menu.

import QtQuick
import QtQuick.Controls
import Caelestia.Config

Item {
    id: root

    property var options: []
    property string value: ""
    property string placeholder: ""
    signal selected(string value)

    readonly property var current: root.options.find(o => o.value === root.value)
    implicitWidth: Math.max(Tokens.font.body.medium.pointSize * 8, button.implicitWidth)
    implicitHeight: button.implicitHeight

    Row {
        id: split

        width: root.width
        height: root.height
        spacing: 1

        CsButton {
            id: button

            width: split.width - arrow.width - split.spacing
            height: split.height
            text: root.current ? root.current.text : root.placeholder
            enabled: root.enabled
            onClicked: popup.visible ? popup.close() : popup.open()
        }

        CsButton {
            id: arrow

            width: Tokens.font.body.medium.pointSize * 2.2
            height: split.height
            icon: "unfold_more"
            enabled: root.enabled
            onClicked: popup.visible ? popup.close() : popup.open()
        }
    }

    Popup {
        id: popup

        y: split.height + Tokens.padding.extraSmall
        width: Math.max(split.width, Tokens.font.body.medium.pointSize * 10)
        padding: Tokens.padding.extraSmall
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        background: Rectangle {
            radius: Tokens.rounding.large
            color: Colours.colours.surfaceContainerHighest
            border.width: 1
            border.color: Colours.colours.outlineVariant
        }

        contentItem: ListView {
            implicitHeight: Math.min(contentHeight, Tokens.font.body.medium.pointSize * 18)
            clip: true
            model: root.options
            spacing: 1

            delegate: Rectangle {
                id: item

                required property var modelData

                width: ListView.view.width
                height: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
                radius: Tokens.rounding.small
                color: item.modelData.value === root.value ? Colours.colours.secondaryContainer : "transparent"

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    verticalAlignment: Text.AlignVCenter
                    text: item.modelData.text
                    color: item.modelData.value === root.value ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                }

                CsStateLayer {
                    anchors.fill: parent
                    radius: parent.radius
                    onClicked: {
                        root.value = item.modelData.value;
                        root.selected(item.modelData.value);
                        popup.close();
                    }
                }
            }
        }
    }
}
