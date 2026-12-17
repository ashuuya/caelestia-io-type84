// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 state layer: hover tint and a press ripple that follows the parent's
// rounded shape. Behaviour mirrors Caelestia's components/StateLayer.qml.

import QtQuick
import QtQuick.Shapes
import Caelestia.Config
import "js/design.js" as Design

MouseArea {
    id: root

    readonly property var theme: Colours

    property color color: root.theme.colours.onSurface
    // qmllint disable missing-property
    property real radius: parent && parent.radius !== undefined ? parent.radius : 0
    // qmllint enable missing-property
    // Split and connected shapes need corners that differ, like Caelestia's StateLayer.
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomLeftRadius: root.radius
    property real bottomRightRadius: root.radius
    property bool shapeMorph: false
    property bool highlighted: false
    property real stateOpacity: (containsMouse || root.highlighted) && enabled ? Design.stateHover : 0

    property real pressX: width / 2
    property real pressY: height / 2
    property real circleRadius
    readonly property real endRadius: {
        const d1 = distSq(0, 0);
        const d2 = distSq(width, 0);
        const d3 = distSq(0, height);
        const d4 = distSq(width, height);
        return (Math.sqrt(Math.max(d1, d2, d3, d4)) + (root.shapeMorph ? Design.shapeMorphExpansion : 0)) * Design.rippleEndFactor;
    }
    property real endRadiusAtPress

    function distSq(x: real, y: real): real {
        return (root.pressX - x) ** 2 + (root.pressY - y) ** 2;
    }

    function clamp(r: real): real {
        return Math.max(0, Math.min(r, width / 2, height / 2));
    }

    function press(x: real, y: real): void {
        root.pressX = x;
        root.pressY = y;
        fadeAnim.complete();
        root.circleRadius = 0;
        circle.opacity = Design.statePress;
        rippleAnim.restart();
        root.endRadiusAtPress = root.endRadius;
    }

    anchors.fill: parent
    hoverEnabled: true
    cursorShape: enabled ? Qt.PointingHandCursor : undefined
    onPressed: e => root.press(e.x, e.y)

    onPressedChanged: {
        if (!pressed && !rippleAnim.running && circle.opacity > 0)
            fadeAnim.start();
    }

    onCircleRadiusChanged: {
        if (!pressed && root.circleRadius > root.endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    NumberAnimation {
        id: rippleAnim

        alwaysRunToEnd: true
        target: root
        property: "circleRadius"
        to: root.endRadius
        easing: Tokens.anim.standard
        duration: Tokens.anim.durations.expressiveSlowEffects * 2
    }

    NumberAnimation {
        id: fadeAnim

        target: circle
        property: "opacity"
        to: 0
        duration: Tokens.anim.durations.expressiveSlowEffects
        easing: Tokens.anim.expressiveSlowEffects
    }

    Rectangle {
        id: base

        anchors.fill: parent
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        color: root.color
        opacity: root.stateOpacity
    }

    Shape {
        id: circle

        anchors.fill: parent
        opacity: 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillGradient: RadialGradient {
                centerX: root.pressX
                centerY: root.pressY
                centerRadius: root.circleRadius
                focalX: centerX
                focalY: centerY

                GradientStop {
                    position: 0
                    color: Qt.alpha(root.color, 1)
                }
                GradientStop {
                    position: Math.max(0.01, Math.min(0.99, 1 - 0.2 * root.endRadius / Math.max(root.circleRadius, 1)))
                    color: Qt.alpha(root.color, 1)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(root.color, Math.max(0, Math.min(1, (root.circleRadius / Math.max(root.endRadius, 1) - 0.9) / 0.1)))
                }
            }

            startX: root.clamp(root.topLeftRadius)
            startY: 0

            PathLine {
                x: root.width - root.clamp(root.topRightRadius)
                y: 0
            }
            PathArc {
                relativeX: root.clamp(root.topRightRadius)
                relativeY: root.clamp(root.topRightRadius)
                radiusX: root.clamp(root.topRightRadius)
                radiusY: root.clamp(root.topRightRadius)
            }
            PathLine {
                x: root.width
                y: root.height - root.clamp(root.bottomRightRadius)
            }
            PathArc {
                relativeX: -root.clamp(root.bottomRightRadius)
                relativeY: root.clamp(root.bottomRightRadius)
                radiusX: root.clamp(root.bottomRightRadius)
                radiusY: root.clamp(root.bottomRightRadius)
            }
            PathLine {
                x: root.clamp(root.bottomLeftRadius)
                y: root.height
            }
            PathArc {
                relativeX: -root.clamp(root.bottomLeftRadius)
                relativeY: -root.clamp(root.bottomLeftRadius)
                radiusX: root.clamp(root.bottomLeftRadius)
                radiusY: root.clamp(root.bottomLeftRadius)
            }
            PathLine {
                x: 0
                y: root.clamp(root.topLeftRadius)
            }
            PathArc {
                x: root.clamp(root.topLeftRadius)
                y: 0
                radiusX: root.clamp(root.topLeftRadius)
                radiusY: root.clamp(root.topLeftRadius)
            }
        }
    }
}
