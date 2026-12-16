// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 connected button group with single-select: shared row, outer pills,
// square inner corners, selected pill, keyboard arrows/Enter/Space, focus ring
// and accessible RadioButton semantics per segment.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "js/design.js" as Design

Row {
    id: root

    readonly property var theme: Colours
    readonly property bool ready: root.theme.ready
    readonly property real gap: Tokens.padding.extraSmall / 2
    readonly property int duration: Tokens.anim.durations.expressiveFastEffects
    readonly property int count: Math.max(1, root.options.length)
    readonly property int currentIndex: {
        for (let i = 0; i < root.options.length; ++i) {
            if (root.options[i].value === root.value)
                return i;
        }
        return 0;
    }

    // [{ value, text, icon }]
    property var options: []
    property string value: ""
    property string accessibleName: ""

    signal selected(string value)

    height: Tokens.padding.extraLarge + Tokens.padding.medium
    spacing: root.gap
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Grouping
    Accessible.name: root.accessibleName
    Accessible.focusable: true

    onEnabledChanged: if (!root.enabled) root.focus = false

    function choose(index) {
        if (!root.enabled || index < 0 || index >= root.options.length)
            return;
        root.selected(root.options[index].value);
    }

    function step(delta) {
        const next = Math.max(0, Math.min(root.options.length - 1, root.currentIndex + delta));
        if (next !== root.currentIndex)
            root.choose(next);
    }

    Keys.onPressed: event => {
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            root.step(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            root.step(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.choose(0);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.choose(root.options.length - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.choose(root.currentIndex);
            event.accepted = true;
        }
    }

    Repeater {
        model: root.options

        delegate: Rectangle {
            id: segment

            required property var modelData
            required property int index

            readonly property bool current: root.value === segment.modelData.value
            readonly property bool first: segment.index === 0
            readonly property bool last: segment.index === root.count - 1
            readonly property real outer: segment.height / 2
            readonly property real inner: Tokens.rounding.small
            property real corner: segment.current ? segment.outer : segment.inner
            readonly property color content: {
                if (!root.ready)
                    return "transparent";
                if (!segment.enabled)
                    return Qt.alpha(root.theme.colours.onSurface, Design.disabledContent);
                return segment.current ? root.theme.colours.onSecondaryContainer : root.theme.colours.onSurfaceVariant;
            }

            width: labelRow.implicitWidth + Tokens.padding.medium * 2
            height: root.height
            radius: segment.corner
            topLeftRadius: segment.first ? segment.outer : segment.corner
            topRightRadius: segment.last ? segment.outer : segment.corner
            bottomLeftRadius: segment.first ? segment.outer : segment.corner
            bottomRightRadius: segment.last ? segment.outer : segment.corner
            color: {
                if (!root.ready)
                    return "transparent";
                if (!segment.enabled)
                    return Qt.alpha(root.theme.colours.onSurface, Design.disabledContainer);
                return segment.current ? root.theme.colours.secondaryContainer : root.theme.layer(root.theme.colours.surfaceContainerHigh, 1);
            }

            Accessible.role: Accessible.RadioButton
            Accessible.name: segment.modelData.text
            Accessible.checkable: true
            Accessible.checked: segment.current
            Accessible.focusable: true
            Accessible.onPressAction: root.choose(segment.index)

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

            Rectangle {
                anchors.fill: parent
                anchors.margins: -Design.strokeThick
                visible: root.activeFocus && root.enabled && segment.current
                radius: segment.corner + Design.strokeThick
                color: "transparent"
                border.width: Design.strokeThick
                border.color: root.theme.colours.primary
                z: 2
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
                enabled: root.enabled
                onPressed: root.forceActiveFocus()
                onClicked: root.choose(segment.index)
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
                    textFormat: Text.PlainText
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
