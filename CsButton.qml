// SPDX-License-Identifier: GPL-3.0-or-later
//
// Small MD3-styled button: text, icon or both. Mirrors Caelestia ButtonBase
// geometry, disabled colours, pressed radius morph and keyboard activation.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "js/design.js" as Design

Rectangle {
    id: root

    readonly property var theme: Colours
    readonly property bool ready: root.theme.ready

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
    readonly property color containerColor: {
        if (!root.enabled)
            return Qt.alpha(root.theme.colours.onSurface, Design.disabledContainer);
        if (root.primary)
            return root.theme.colours.primary;
        if (root.danger)
            return root.theme.colours.error;
        if (root.tonal)
            return root.theme.layer(root.theme.colours.secondaryContainer, 0);
        return root.theme.layer(root.theme.colours.surfaceContainerHigh, 0);
    }
    readonly property color contentColor: {
        if (!root.enabled)
            return Qt.alpha(root.theme.colours.onSurface, Design.disabledContent);
        if (root.foreground.a > 0)
            return root.foreground;
        if (root.primary)
            return root.theme.colours.onPrimary;
        if (root.danger)
            return root.theme.colours.onError;
        if (root.tonal)
            return root.theme.colours.onSecondaryContainer;
        return root.theme.colours.onSurface;
    }
    // Even height and square footprint for icon-only, like Caelestia's IconButton.
    implicitHeight: {
        const h = row.implicitHeight + Tokens.padding.small * 2;
        return h % 2 !== 0 ? h + 1 : h;
    }
    implicitWidth: root.iconOnly ? root.implicitHeight : row.implicitWidth + Tokens.padding.medium * 2
    // Shell ButtonBase: pills morph to the small radius while held.
    radius: root.radiusMorph && stateLayer.pressed ? Tokens.rounding.small : Tokens.rounding.full
    color: !root.ready || root.flat ? "transparent" : root.containerColor
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Button
    Accessible.name: root.text !== "" ? root.text : root.icon
    Accessible.focusable: true
    Accessible.onPressAction: if (root.enabled) root.clicked()

    onEnabledChanged: if (!root.enabled) root.focus = false

    Keys.onPressed: event => {
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.clicked();
            event.accepted = true;
        }
    }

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

    Rectangle {
        anchors.fill: parent
        anchors.margins: -Design.strokeThick
        visible: root.activeFocus && root.enabled
        radius: root.radius + Design.strokeThick
        color: "transparent"
        border.width: Design.strokeThick
        border.color: root.theme.colours.primary
        z: 2
    }

    CsStateLayer {
        id: stateLayer

        anchors.fill: parent
        enabled: root.enabled
        opacity: root.stateLayerOpacity
        color: root.contentColor
        shapeMorph: root.radiusMorph
        onPressed: root.forceActiveFocus()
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
            textFormat: Text.PlainText
            font: Tokens.font.label.medium
            color: root.contentColor
        }
    }
}
