// SPDX-License-Identifier: GPL-3.0-or-later
//
// Select control: one tonal button with a trailing icon and an MD3 menu.

import QtQuick
import QtQuick.Controls
import Caelestia.Config

Rectangle {
    id: root

    property var options: []
    property string value: ""
    property string placeholder: ""
    readonly property var current: root.options.find(o => o.value === root.value)
    readonly property string label: root.current ? root.current.text : root.placeholder
    signal selected(string value)

    readonly property string widestOption: {
        let text = "";
        for (const option of root.options) {
            if (option.text && option.text.length > text.length)
                text = option.text;
        }
        return text;
    }

    Text {
        id: optionProbe

        visible: false
        font: Tokens.font.body.medium
        text: root.widestOption
    }

    implicitWidth: Math.max(Tokens.font.body.medium.pointSize * 7,
        labelText.implicitWidth + arrowIcon.implicitWidth + Tokens.spacing.small + Tokens.padding.medium * 2)
    implicitHeight: Math.max(labelText.implicitHeight, arrowIcon.implicitHeight) + Tokens.padding.small * 2
    radius: stateLayer.pressed ? Tokens.rounding.large : Tokens.rounding.full
    color: root.enabled ? Colours.layer(Colours.colours.surfaceContainerHigh, 0) : Qt.alpha(Colours.colours.onSurface, 0.12)
    Behavior on radius {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveFastEffects
            easing: Tokens.anim.standard
        }
    }

    Behavior on color {
        ColorAnimation {
            duration: Tokens.anim.durations.small
            easing: Tokens.anim.standard
        }
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        Text {
            id: labelText

            width: Math.max(0, root.width - arrowIcon.width - content.spacing - Tokens.padding.medium * 2)
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.enabled
                ? (root.current ? Colours.colours.onSurface : Colours.colours.onSurfaceVariant)
                : Qt.alpha(Colours.colours.onSurface, 0.38)
            font: Tokens.font.label.medium
            elide: Text.ElideRight
        }

        CsIcon {
            id: arrowIcon

            text: "unfold_more"
            color: root.enabled ? Colours.colours.onSurfaceVariant : Qt.alpha(Colours.colours.onSurface, 0.38)
        }
    }

    CsStateLayer {
        id: stateLayer

        anchors.fill: parent
        enabled: root.enabled
        color: Colours.colours.onSurface
        onClicked: popup.visible ? popup.close() : popup.open()
    }

    Popup {
        id: popup

        x: root.width - width
        y: root.height + Tokens.padding.extraSmall
        width: Math.max(root.width, optionProbe.implicitWidth + Tokens.padding.medium * 2 + Tokens.padding.extraSmall * 2)
        padding: Tokens.padding.extraSmall
        closePolicy: Popup.CloseOnPressOutside | Popup.CloseOnEscape

        background: Rectangle {
            radius: Tokens.rounding.large
            color: Colours.colours.surfaceContainerLow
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
                height: itemLabel.implicitHeight + Tokens.padding.medium * 2
                radius: stateLayer.pressed ? Tokens.rounding.medium : (modelData.value === root.value ? Tokens.rounding.medium : Tokens.rounding.extraSmall)
                color: modelData.value === root.value ? Colours.colours.secondaryContainer : "transparent"

                Behavior on radius {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveFastEffects
                        easing: Tokens.anim.standard
                    }
                }

                Text {
                    id: itemLabel

                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    verticalAlignment: Text.AlignVCenter
                    text: item.modelData.text
                    color: item.modelData.value === root.value ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
                    font: Tokens.font.body.medium
                    elide: Text.ElideRight
                }

                CsStateLayer {
                    id: stateLayer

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
