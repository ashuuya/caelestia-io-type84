// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive scroll field: a horizontal snapping list where the centred
// value is the selection. Used for long numeric lists such as key delay.

import QtQuick
import Caelestia.Config

Item {
    id: root

    property var options: []
    property string value: ""
    signal selected(string value)

    readonly property int itemWidth: Tokens.padding.extraLarge * 2
    readonly property int currentIndex: {
        const index = root.options.findIndex(option => option.value === root.value);
        return index < 0 ? 0 : index;
    }

    implicitWidth: root.itemWidth * 7
    implicitHeight: Tokens.padding.extraLarge * 1.6

    onValueChanged: {
        if (list) {
            list.currentIndex = root.currentIndex;
            list.positionViewAtIndex(root.currentIndex, ListView.Center);
        }
    }
    Component.onCompleted: {
        list.currentIndex = root.currentIndex;
        list.positionViewAtIndex(root.currentIndex, ListView.Center);
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)
        clip: true

        ListView {
            id: list

            anchors.fill: parent
            orientation: ListView.Horizontal
            model: root.options
            currentIndex: -1
            snapMode: ListView.SnapToItem
            boundsBehavior: Flickable.StopAtBounds
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - root.itemWidth) / 2
            preferredHighlightEnd: (width + root.itemWidth) / 2
            highlightMoveDuration: 0

            delegate: Item {
                id: cell

                required property var modelData
                required property int index

                width: root.itemWidth
                height: list.height

                Text {
                    anchors.centerIn: parent
                    text: cell.modelData.text
                    color: cell.modelData.value === root.value ? Colours.colours.primary : Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.medium
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        list.currentIndex = cell.index;
                        root.selected(cell.modelData.value);
                        list.positionViewAtIndex(cell.index, ListView.Center);
                    }
                }
            }
        }
    }
}
