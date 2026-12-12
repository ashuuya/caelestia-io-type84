// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 connected button group with single-select: the segments share one row
// with a 2 dp gap, the outer ends are pills and the inner corners stay square
// (m3.material.io/components/button-groups). The selected segment morphs into
// a pill; the group hugs its labels.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Row {
    id: root

    readonly property var palette: Colours
    readonly property bool ready: root.palette.ready
    readonly property real gap: Tokens.padding.extraSmall / 2
    readonly property int duration: Tokens.anim.durations.expressiveFastEffects
    readonly property int count: Math.max(1, root.options.length)

    // [{ value, text, icon }]
    property var options: []
    property string value: ""

    signal selected(string value)

    height: Tokens.padding.extraLarge + Tokens.padding.medium
    spacing: root.gap

    Repeater {
        model: root.options

        delegate: Rectangle {
            id: segment

            required property var modelData
            required property int index

            readonly property bool current: root.value === segment.modelData.value
            readonly property bool first: segment.index === 0
            readonly property bool last: segment.index === root.count - 1
            // Connected groups keep the outer ends round and the inner corners
            // square; only the selected segment becomes a full pill.
            readonly property real outer: segment.height / 2
            readonly property real inner: Tokens.rounding.small
            property real corner: segment.current ? segment.outer : segment.inner
            readonly property color content: !root.ready ? "transparent" : segment.current ? root.palette.colours.onSecondaryContainer : root.palette.colours.onSurfaceVariant

            width: labelRow.implicitWidth + Tokens.padding.medium * 2
            height: root.height
            radius: segment.corner
            topLeftRadius: segment.first ? segment.outer : segment.corner
            topRightRadius: segment.last ? segment.outer : segment.corner
            bottomLeftRadius: segment.first ? segment.outer : segment.corner
            bottomRightRadius: segment.last ? segment.outer : segment.corner
            color: !root.ready ? "transparent" : segment.current ? root.palette.colours.secondaryContainer : root.palette.layer(root.palette.colours.surfaceContainerHigh, 1)

            Behavior on corner {
                NumberAnimation {
                    duration: root.duration
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: root.duration
                    easing: Tokens.anim.standard
                }
            }

            CsStateLayer {
                id: stateLayer

                anchors.fill: parent
                radius: segment.corner
                topLeftRadius: segment.topLeftRadius
                topRightRadius: segment.topRightRadius
                bottomLeftRadius: segment.bottomLeftRadius
                bottomRightRadius: segment.bottomRightRadius
                color: segment.content
                onClicked: root.selected(segment.modelData.value)
            }

            RowLayout {
                id: labelRow

                anchors.centerIn: parent
                spacing: Tokens.spacing.small

                CsIcon {
                    Layout.alignment: Qt.AlignVCenter
                    visible: segment.modelData.icon !== undefined && segment.modelData.icon !== ""
                    text: segment.modelData.icon ?? ""
                    color: segment.content

                    Behavior on color {
                        ColorAnimation {
                            duration: root.duration
                            easing: Tokens.anim.standard
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: segment.modelData.text
                    font: Tokens.font.label.medium
                    color: segment.content

                    Behavior on color {
                        ColorAnimation {
                            duration: root.duration
                            easing: Tokens.anim.standard
                        }
                    }
                }
            }
        }
    }
}
