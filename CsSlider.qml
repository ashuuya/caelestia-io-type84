// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive slider, sized like Caelestia's StyledSlider: a 24 dp track
// (padding.medium * 2) with 8 dp outer corners and 2 dp inner corners, a 4 dp
// handle that grows on press, and a 4 dp end cap. The value grows exponentially
// between neighbouring stops; stop dots are drawn only where stops are real
// levels.
// Reference: /etc/xdg/quickshell/caelestia/components/controls/StyledSlider.qml
//            and modules/nexus/common/SliderRow.qml

pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import "js/design.js" as Design

Item {
    id: root

    readonly property var theme: Colours
    readonly property bool ready: root.theme.ready
    readonly property real trackHeight: Tokens.padding.medium * 2
    readonly property real trackShape: Tokens.rounding.small
    // The track ends facing the handle are nearly square, like the reference.
    readonly property real innerShape: Tokens.rounding.extraSmall / 2
    readonly property real handleWidth: Tokens.padding.extraSmall
    readonly property real edgeGap: Tokens.spacing.extraSmall
    readonly property real stopSize: Tokens.padding.extraSmall + Tokens.padding.extraSmall / 2
    // The handle travels between the edge gaps; the track itself spans the
    // whole width.
    readonly property real travel: Math.max(0, root.width - root.handleWidth - root.edgeGap * 2)
    // The only animated value: the track and handle are plain bindings of it.
    property real shownFraction: root.fractionOf(root.shownValue)
    readonly property real handleX: root.edgeGap + root.shownFraction * root.travel
    readonly property real activeEnd: Math.max(0, root.handleX - root.edgeGap)
    readonly property real inactiveStart: Math.min(root.width, root.handleX + root.handleWidth + root.edgeGap)
    // Reference handle: 1.65x the track at rest, 2x while pressed.
    readonly property real grow: Math.max(0, Math.min(1, (root.height - Tokens.padding.medium) / Tokens.padding.large))
    readonly property real handleFactor: dragArea.pressed ? 3.5 + (1.5 - 3.5) * root.grow : 3 + (1.2 - 3) * root.grow
    readonly property real handleHeight: root.height * root.handleFactor

    // Ascending stops; the first one may be 0 (no limit).
    property var stops: []
    // Model value owned by the page; the handle follows `shownValue` so drag
    // feedback never breaks the page binding.
    property real value: 0
    property real shownValue: value
    property bool animate: false
    // Discrete controls (rates, counts) round to whole stops; continuous ones
    // (dead zones) keep the interpolated fraction.
    property bool integerStops: true
    // Stop dots are only meaningful where stops are real levels; continuous
    // sliders leave them off.
    property bool showStops: false
    property string accessibleName: ""

    signal moved(real value)

    implicitHeight: root.trackHeight
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.stepBy(1)
    Accessible.onDecreaseAction: root.stepBy(-1)
    Accessible.onPressAction: root.forceActiveFocus()

    onEnabledChanged: if (!root.enabled) root.focus = false

    onValueChanged: root.shownValue = root.value
    Component.onCompleted: Qt.callLater(() => root.animate = true)

    // One animation fills the value; the handle and the remaining track follow
    // it, so the track ends never move.
    Behavior on shownFraction {
        enabled: !dragArea.pressed && root.animate
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveFastEffects
            easing: Tokens.anim.expressiveFastEffects
        }
    }

    function clamp01(f) {
        return Math.max(0, Math.min(1, f));
    }

    function xOfFraction(f) {
        return root.edgeGap + root.clamp01(f) * root.travel;
    }

    function fractionAt(x) {
        return root.clamp01((x - root.edgeGap - root.handleWidth / 2) / Math.max(1, root.travel));
    }

    function valueAt(f) {
        const n = root.stops.length;
        if (n < 2)
            return 0;
        const pos = root.clamp01(f) * (n - 1);
        const i = Math.min(n - 2, Math.floor(pos));
        const t = pos - i;
        const a = root.stops[i];
        const b = root.stops[i + 1];
        const value = a <= 0 ? b * t : a * Math.pow(b / a, t);
        return root.integerStops ? Math.round(value) : value;
    }

    function stepBy(direction) {
        if (!root.enabled)
            return;
        const n = root.stops.length;
        let step = 0.02;
        if (n > 2)
            step = 1 / (n - 1);
        else if (n === 2 && root.integerStops)
            step = 1 / Math.max(1, Math.abs(root.stops[1] - root.stops[0]));
        const next = root.valueAt(root.clamp01(root.fractionOf(root.shownValue) + direction * step));
        root.shownValue = next;
        root.moved(next);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            root.stepBy(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            root.stepBy(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.shownValue = root.valueAt(0);
            root.moved(root.shownValue);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.shownValue = root.valueAt(1);
            root.moved(root.shownValue);
            event.accepted = true;
        }
    }

    function fractionOf(v) {
        const n = root.stops.length;
        if (n < 2)
            return 0;
        let i = 0;
        while (i < n - 2 && v > root.stops[i + 1])
            i++;
        const a = root.stops[i];
        const b = root.stops[i + 1];
        const t = a <= 0 ? Math.max(0, v) / b : Math.log(Math.max(a, v) / a) / Math.log(b / a);
        return (i + root.clamp01(t)) / (n - 1);
    }

    Rectangle {
        id: activeTrack

        anchors.verticalCenter: parent.verticalCenter
        width: root.activeEnd
        height: root.trackHeight
        color: root.ready ? root.theme.colours.primary : "transparent"
        radius: root.trackShape
        topRightRadius: root.innerShape
        bottomRightRadius: root.innerShape
    }

    Rectangle {
        id: inactiveTrack

        readonly property real capOpacity: Math.min(width, Tokens.padding.medium) / Tokens.padding.medium

        x: root.inactiveStart
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.width - x)
        height: root.trackHeight * Math.min(capOpacity * 2, 1)
        color: root.ready ? root.theme.colours.secondaryContainer : "transparent"
        radius: root.trackShape
        topLeftRadius: root.innerShape
        bottomLeftRadius: root.innerShape
    }

    // End cap, like the reference's 4 dp dot that shrinks with the track end.
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: Tokens.padding.extraSmall * inactiveTrack.capOpacity
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: implicitHeight
        implicitHeight: Tokens.padding.extraSmall * inactiveTrack.capOpacity
        opacity: inactiveTrack.capOpacity
        radius: Tokens.rounding.full
        color: root.ready ? root.theme.colours.primary : "transparent"
    }

    // Stop indicators sit on either track part. The first and last stops land on
    // the rounded track ends, so they are not drawn, like Compose tick marks; a
    // stop hidden under the handle gap is skipped too, exactly like the spec
    // animation.
    Repeater {
        visible: root.showStops
        model: root.stops.length

        delegate: Rectangle {
            id: stop

            required property int index

            readonly property real f: root.stops.length > 1 ? stop.index / (root.stops.length - 1) : 0
            readonly property real center: root.xOfFraction(stop.f) + root.handleWidth / 2

            x: stop.center - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: root.stopSize
            height: width
            radius: Tokens.rounding.full
            visible: root.showStops && stop.index > 0 && stop.index < root.stops.length - 1 && (stop.center <= root.activeEnd - root.stopSize / 2 || stop.center >= root.inactiveStart + root.stopSize / 2)
            color: stop.center <= root.handleX ? root.theme.colours.onPrimary : root.theme.colours.onSecondaryContainer
        }
    }

    Rectangle {
        id: handle

        x: root.handleX
        anchors.verticalCenter: parent.verticalCenter
        width: root.handleWidth
        height: root.handleHeight
        radius: Tokens.rounding.full
        color: root.ready ? root.theme.colours.primary : "transparent"

        Behavior on height {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastSpatial
                easing: Tokens.anim.expressiveFastSpatial
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -Design.strokeThick
        visible: root.activeFocus && root.enabled
        radius: root.trackShape + Design.strokeThick
        color: "transparent"
        border.width: Design.strokeThick
        border.color: root.theme.colours.primary
        z: 2
    }

    MouseArea {
        id: dragArea

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.handleHeight
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: (mouse) => {
            root.forceActiveFocus();
            root.shownValue = root.valueAt(root.fractionAt(mouse.x));
            root.moved(root.shownValue);
        }
        onWheel: wheel => {
            wheel.accepted = true;
            root.stepBy(wheel.angleDelta.y > 0 ? 1 : -1);
        }
        onPositionChanged: (mouse) => {
            if (pressed) {
                root.shownValue = root.valueAt(root.fractionAt(mouse.x));
                root.moved(root.shownValue);
            }
        }
    }
}
