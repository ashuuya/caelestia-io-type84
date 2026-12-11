// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive slider, XS size: two 16 dp track segments with 8 dp corners
// split by a 6 dp gap around the 4 × 44 dp pill handle, stop indicators on the
// track and a value indicator shown above the handle while dragging. The value
// grows exponentially between neighbouring stops.
// Reference: m3.material.io/components/sliders/specs

import QtQuick
import Caelestia.Config

Item {
    id: root

    readonly property var palette: Colours
    readonly property bool ready: root.palette.ready
    readonly property real trackHeight: Tokens.padding.large
    readonly property real trackShape: Tokens.padding.small
    readonly property real handleWidth: Tokens.padding.extraSmall
    readonly property real handleHeight: Tokens.padding.extraLarge + Tokens.padding.large
    // The track parts stop short of the handle: 6 dp on each side.
    readonly property real gap: Tokens.padding.extraSmall + Tokens.padding.extraSmall / 2
    readonly property real stopSize: Tokens.padding.extraSmall + Tokens.padding.extraSmall / 2
    // Stops and the handle keep clear of the rounded ends.
    readonly property real inset: Tokens.padding.large
    readonly property real trackWidth: Math.max(0, root.width - root.inset * 2)
    readonly property real fraction: root.fractionOf(root.shownValue)
    readonly property real handleX: root.inset + Math.max(0, Math.min(root.trackWidth - root.handleWidth, root.fraction * (root.trackWidth - root.handleWidth)))
    readonly property real activeEnd: Math.max(root.inset, root.handleX - root.gap)
    readonly property real inactiveStart: Math.min(root.width - root.inset, root.handleX + root.handleWidth + root.gap)

    // Ascending stops; the first one may be 0 (no limit).
    property var stops: []
    // Model value owned by the page; the handle follows `shownValue` so drag
    // feedback never breaks the page binding.
    property real value: 0
    property real shownValue: value
    property bool animate: false
    // Value shown in the bubble above the handle; numbers only, no unit.
    property string valueText: ""
    // Discrete controls (rates, counts) round to whole stops; continuous ones
    // (dead zones) keep the interpolated fraction.
    property bool integerStops: true
    property bool showStops: true

    signal moved(real value)

    implicitHeight: root.handleHeight
    width: implicitWidth
    height: implicitHeight

    onValueChanged: root.shownValue = root.value
    Component.onCompleted: Qt.callLater(() => root.animate = true)

    function valueAt(f) {
        const n = root.stops.length;
        if (n < 2)
            return 0;
        const pos = Math.max(0, Math.min(1, f)) * (n - 1);
        const i = Math.min(n - 2, Math.floor(pos));
        const t = pos - i;
        const a = root.stops[i];
        const b = root.stops[i + 1];
        const value = a <= 0 ? b * t : a * Math.pow(b / a, t);
        return root.integerStops ? Math.round(value) : value;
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
        return (i + Math.max(0, Math.min(1, t))) / (n - 1);
    }

    Rectangle {
        id: activeTrack

        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.activeEnd - root.inset)
        height: root.trackHeight
        radius: root.trackShape
        color: root.ready ? root.palette.colours.primary : "transparent"

        Behavior on width {
            enabled: !dragArea.pressed && root.animate
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }
    }

    Rectangle {
        id: inactiveTrack

        x: root.inactiveStart
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.width - root.inset - x)
        height: root.trackHeight
        radius: root.trackShape
        color: root.ready ? root.palette.colours.secondaryContainer : "transparent"

        Behavior on x {
            enabled: !dragArea.pressed && root.animate
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Behavior on width {
            enabled: !dragArea.pressed && root.animate
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }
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
            readonly property real center: root.inset + stop.f * Math.max(0, root.trackWidth - width) + width / 2

            x: stop.center - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: root.stopSize
            height: width
            radius: Tokens.rounding.full
            visible: root.showStops && stop.index > 0 && stop.index < root.stops.length - 1 && (stop.center <= root.activeEnd - root.stopSize / 2 || stop.center >= root.inactiveStart + root.stopSize / 2)
            color: stop.center <= root.handleX ? root.palette.colours.onPrimary : root.palette.colours.onSecondaryContainer
        }
    }

    Rectangle {
        id: handle

        x: root.handleX
        anchors.verticalCenter: parent.verticalCenter
        width: root.handleWidth
        height: root.handleHeight
        radius: Tokens.rounding.full
        color: root.ready ? root.palette.colours.primary : "transparent"

        Behavior on x {
            enabled: !dragArea.pressed && root.animate
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }
    }

    Rectangle {
        id: indicator

        readonly property real bubbleWidth: Math.max(Tokens.padding.extraExtraLarge - Tokens.padding.extraSmall, indicatorText.implicitWidth + Tokens.padding.large * 2)

        x: Math.max(0, Math.min(parent.width - width, root.handleX + root.handleWidth / 2 - width / 2))
        y: -height - Tokens.padding.extraSmall
        width: indicator.bubbleWidth
        height: root.handleHeight
        radius: Tokens.rounding.full
        color: root.ready ? root.palette.colours.inverseSurface : "transparent"
        opacity: dragArea.pressed ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
            }
        }

        Text {
            id: indicatorText

            anchors.centerIn: parent
            text: root.valueText
            color: root.palette.colours.inverseOnSurface
            font: Tokens.font.label.medium
        }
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
            root.shownValue = root.valueAt((mouse.x - root.inset - root.handleWidth / 2) / Math.max(1, root.trackWidth - root.handleWidth));
            root.moved(root.shownValue);
        }
        onPositionChanged: (mouse) => {
            if (pressed) {
                root.shownValue = root.valueAt((mouse.x - root.inset - root.handleWidth / 2) / Math.max(1, root.trackWidth - root.handleWidth));
                root.moved(root.shownValue);
            }
        }
    }
}
