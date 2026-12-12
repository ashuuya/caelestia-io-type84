// SPDX-License-Identifier: GPL-3.0-or-later
//
// Small MD3-styled button: text, icon or both.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    readonly property var palette: Colours
    readonly property bool ready: root.palette.ready

    property string text: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    property bool tonal: false
    property bool radiusMorph: true
    property bool flat: false
    property real iconFill: 1
    // Overrides the derived content colour; transparent means "use the role".
    property color foreground: "transparent"
    property real stateLayerOpacity: 1
    readonly property bool hovered: stateLayer.containsMouse
    signal clicked()

    readonly property bool iconOnly: root.text === "" && root.icon !== ""
    // MD3: disabled container is onSurface at 12%, label at 38%; the whole
    // button keeps full opacity so the label stays readable.
    readonly property color containerColor: {
        if (!root.enabled)
            return Qt.alpha(root.palette.colours.onSurface, 0.12);
        if (root.primary)
            return root.palette.colours.primary;
        if (root.danger)
            return root.palette.colours.error;
        if (root.tonal)
            return root.palette.layer(root.palette.colours.secondaryContainer, 0);
        return root.palette.layer(root.palette.colours.surfaceContainerHigh, 0);
    }
    readonly property color contentColor: {
        if (!root.enabled)
            return Qt.alpha(root.palette.colours.onSurface, 0.38);
        if (root.foreground.a > 0)
            return root.foreground;
        if (root.primary)
            return root.palette.colours.onPrimary;
        if (root.danger)
            return root.palette.colours.onError;
        if (root.tonal)
            return root.palette.colours.onSecondaryContainer;
        return root.palette.colours.onSurface;
    }
    // Even height and square footprint for icon-only, like Caelestia's IconButton.
    implicitHeight: {
        const h = row.implicitHeight + Tokens.padding.small * 2;
        return h % 2 !== 0 ? h + 1 : h;
    }
    implicitWidth: root.iconOnly ? root.implicitHeight : row.implicitWidth + Tokens.padding.medium * 2
    // MD3 Expressive: round at rest, square while held.
    radius: root.radiusMorph && stateLayer.pressed ? Tokens.rounding.large : Tokens.rounding.full
    color: !root.ready || root.flat ? "transparent" : root.containerColor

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

    CsStateLayer {
        id: stateLayer

        anchors.fill: parent
        enabled: root.enabled
        opacity: root.stateLayerOpacity
        color: root.contentColor
        shapeMorph: root.radiusMorph
        onClicked: root.clicked()
    }

    RowLayout {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        CsIcon {
            Layout.alignment: Qt.AlignVCenter
            visible: root.icon !== ""
            text: root.icon
            fill: root.iconFill
            color: root.contentColor
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            visible: root.text !== ""
            text: root.text
            font: Tokens.font.label.medium
            color: root.contentColor
        }
    }
}
