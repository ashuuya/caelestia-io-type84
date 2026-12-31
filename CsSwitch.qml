// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 switch aligned with Caelestia's StyledSwitch: track/knob colours,
// pressed knob width, hover/press overlay, morphing cross/check mark, disabled
// palette, keyboard toggle and accessible Switch semantics.

import QtQuick
import QtQuick.Shapes
import Caelestia.Config
import "js/design.js" as Design

Item {
    id: root

    property string accessibleName: ""
    property bool checked: false
    property bool shown: false
    property bool animate: false
    readonly property bool hovered: area.containsMouse
    readonly property bool pressed: area.pressed
    signal toggled(bool value)

    readonly property var theme: Colours

    implicitWidth: track.implicitWidth
    implicitHeight: track.implicitHeight
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Switch
    Accessible.name: root.accessibleName
    Accessible.checkable: true
    Accessible.checked: root.shown
    Accessible.focusable: true
    Accessible.onPressAction: root.toggle()
    Accessible.onToggleAction: root.toggle()

    onCheckedChanged: {
        if (root.animate)
            root.shown = root.checked;
    }
    Component.onCompleted: {
        // Every page starts switches off and animates to the loaded value.
        root.shown = false;
        root.animate = true;
        Qt.callLater(() => root.shown = root.checked);
    }
    onEnabledChanged: if (!root.enabled) root.focus = false

    function toggle(): void {
        if (!root.enabled)
            return;
        root.shown = !root.shown;
        root.toggled(root.shown);
    }

    Rectangle {
        id: track

        anchors.fill: parent
        readonly property real knobSize: root.height - Tokens.padding.extraSmall

        implicitWidth: implicitHeight * 1.7
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2

        radius: Tokens.rounding.full
        color: {
            if (!root.enabled)
                return root.shown ? Qt.alpha(Colours.colours.onSurface, Design.disabledContainer)
                    : Qt.alpha(Colours.colours.surfaceContainerHighest, Design.disabledContent);
            return root.shown ? Colours.colours.primary : Colours.layer(Colours.colours.surfaceContainerHighest, 1);
        }

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Rectangle {
            id: knob

            readonly property real baseWidth: root.pressed ? track.knobSize * 1.2 : track.knobSize

            x: root.shown ? track.width - width - Tokens.padding.extraSmall / 2 : Tokens.padding.extraSmall / 2
            width: baseWidth
            height: track.knobSize
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.rounding.full
            color: {
                if (!root.enabled)
                    return root.shown ? Colours.colours.surface : Qt.alpha(Colours.colours.onSurface, Design.disabledContainer);
                return root.shown ? Colours.colours.onPrimary : Colours.layer(Colours.colours.outline, 2);
            }

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastEffects
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: root.shown ? Colours.colours.primary : Colours.colours.onSurface
                opacity: root.pressed ? Design.statePress : root.hovered ? Design.stateHover : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                        easing: Tokens.anim.expressiveDefaultEffects
                    }
                }
            }

            Shape {
                id: icon

                property point start1: {
                    if (root.pressed)
                        return Qt.point(width * 0.2, height / 2);
                    if (root.shown)
                        return Qt.point(width * 0.15, height / 2);
                    return Qt.point(width * 0.15, height * 0.15);
                }
                property point end1: {
                    if (root.pressed) {
                        if (root.shown)
                            return Qt.point(width * 0.4, height / 2);
                        return Qt.point(width * 0.8, height / 2);
                    }
                    if (root.shown)
                        return Qt.point(width * 0.4, height * 0.7);
                    return Qt.point(width * 0.85, height * 0.85);
                }
                property point start2: {
                    if (root.pressed) {
                        if (root.shown)
                            return Qt.point(width * 0.4, height / 2);
                        return Qt.point(width * 0.2, height / 2);
                    }
                    if (root.shown)
                        return Qt.point(width * 0.4, height * 0.7);
                    return Qt.point(width * 0.15, height * 0.85);
                }
                property point end2: {
                    if (root.pressed)
                        return Qt.point(width * 0.8, height / 2);
                    if (root.shown)
                        return Qt.point(width * 0.85, height * 0.2);
                    return Qt.point(width * 0.85, height * 0.15);
                }

                anchors.centerIn: parent
                width: height
                height: parent.height - Tokens.padding.medium
                readonly property bool roundCap: Tokens.rounding.scale !== 0
                preferredRendererType: Shape.CurveRenderer
                asynchronous: true

                ShapePath {
                    strokeWidth: Tokens.font.body.large.pointSize * 0.15
                    strokeColor: {
                        if (!root.enabled)
                            return root.shown ? Colours.colours.outline : Colours.colours.surfaceContainer;
                        return root.shown ? Colours.colours.primary : Colours.colours.surfaceContainerHighest;
                    }
                    fillColor: "transparent"
                    capStyle: icon.roundCap ? ShapePath.RoundCap : ShapePath.SquareCap

                    startX: icon.start1.x
                    startY: icon.start1.y

                    PathLine {
                        x: icon.end1.x
                        y: icon.end1.y
                    }
                    PathMove {
                        x: icon.start2.x
                        y: icon.start2.y
                    }
                    PathLine {
                        x: icon.end2.x
                        y: icon.end2.y
                    }

                    Behavior on strokeColor {
                        ColorAnimation {
                            duration: Tokens.anim.durations.expressiveFastEffects
                            easing: Tokens.anim.expressiveFastEffects
                        }
                    }
                }

                Behavior on start1 {
                    PropertyAnimation {
                        duration: Tokens.anim.durations.expressiveFastSpatial
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }
                Behavior on end1 {
                    PropertyAnimation {
                        duration: Tokens.anim.durations.expressiveFastSpatial
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }
                Behavior on start2 {
                    PropertyAnimation {
                        duration: Tokens.anim.durations.expressiveFastSpatial
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }
                Behavior on end2 {
                    PropertyAnimation {
                        duration: Tokens.anim.durations.expressiveFastSpatial
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }
            }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : undefined
        onPressed: root.forceActiveFocus()
        onClicked: root.toggle()
    }

    Keys.onPressed: event => {
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggle();
            event.accepted = true;
        }
    }
}
