// SPDX-License-Identifier: GPL-3.0-or-later
//
// Select control, ported from Caelestia's SplitButton.qml: a tonal value
// segment and a chevron segment that opens CsMenu.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import "js/design.js" as Design

Item {
    id: root

    property var options: []
    property string value: ""
    property string placeholder: ""
    readonly property var current: root.options.find(o => o.value === root.value)
    readonly property string label: root.current ? root.current.text : root.placeholder
    signal selected(string value)

    implicitWidth: buttons.implicitWidth
    implicitHeight: expandBtn.implicitHeight
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.ComboBox
    Accessible.name: root.label
    Accessible.expandable: true
    Accessible.expanded: menu.expanded
    Accessible.focusable: true
    Accessible.onPressAction: root.toggleMenu()

    onEnabledChanged: if (!root.enabled) root.focus = false

    function toggleMenu(): void {
        if (root.enabled)
            menu.expanded = !menu.expanded;
    }

    function step(delta): void {
        if (!root.enabled || root.options.length === 0)
            return;
        let current = root.options.findIndex(o => o.value === root.value);
        if (current < 0)
            current = 0;
        const next = Math.max(0, Math.min(root.options.length - 1, current + delta));
        if (next !== current)
            root.selected(root.options[next].value);
    }

    Keys.onPressed: event => {
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Down) {
            menu.expanded = true;
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            menu.expanded = true;
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            root.step(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            root.step(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            menu.expanded = false;
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.fill: buttons
        anchors.margins: -Design.strokeThick
        visible: root.activeFocus && root.enabled && !menu.expanded
        radius: buttons.height / 2 + Design.strokeThick
        color: "transparent"
        border.width: Design.strokeThick
        border.color: Colours.colours.primary
        z: 2
    }

    Row {
        id: buttons

        anchors.fill: parent
        spacing: Math.floor(Tokens.spacing.extraSmall / 2)

        Rectangle {
            id: leftButton

            implicitWidth: Math.max(0, textRow.implicitWidth + Tokens.padding.medium * 2)
            implicitHeight: expandBtn.implicitHeight
            height: buttons.height
            radius: implicitHeight / 2
            topRightRadius: Tokens.rounding.medium / 2
            bottomRightRadius: Tokens.rounding.medium / 2
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, Design.disabledContainer)

            CsStateLayer {
                id: stateLayer

                anchors.fill: parent
                radius: leftButton.radius
                topRightRadius: leftButton.topRightRadius
                bottomRightRadius: leftButton.bottomRightRadius
                enabled: root.enabled
                color: Colours.colours.onSecondaryContainer
                onPressed: root.forceActiveFocus()
                onClicked: root.toggleMenu()
            }

            RowLayout {
                id: textRow

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: Math.floor(Tokens.padding.small / 4)
                spacing: Tokens.spacing.small

                Text {
                    id: labelText

                    Layout.alignment: Qt.AlignVCenter
                    text: root.label
                    color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, Design.disabledContent)
                    font: Tokens.font.label.medium
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            id: expandBtn

            property real rad: menu.expanded ? implicitHeight / 2 : Tokens.rounding.medium / 2

            implicitWidth: implicitHeight
            implicitHeight: expandIcon.implicitHeight + Tokens.padding.small * 2
            height: buttons.height
            radius: implicitHeight / 2
            topLeftRadius: rad
            bottomLeftRadius: rad
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, Design.disabledContainer)

            Behavior on rad {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveDefaultSpatial
                    easing: Tokens.anim.expressiveDefaultSpatial
                }
            }

            CsIcon {
                id: expandIcon

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: menu.expanded ? 0 : -Math.floor(Tokens.padding.small / 4)
                text: "expand_more"
                rotation: menu.expanded ? 180 : 0
                color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, Design.disabledContent)

                Behavior on rotation {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultSpatial
                        easing: Tokens.anim.expressiveDefaultSpatial
                    }
                }

                Behavior on anchors.horizontalCenterOffset {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultSpatial
                        easing: Tokens.anim.expressiveDefaultSpatial
                    }
                }
            }

            CsStateLayer {
                anchors.fill: parent
                radius: expandBtn.radius
                topLeftRadius: expandBtn.topLeftRadius
                bottomLeftRadius: expandBtn.bottomLeftRadius
                enabled: root.enabled
                color: Colours.colours.onSecondaryContainer
                onPressed: root.forceActiveFocus()
                onClicked: root.toggleMenu()
            }
        }
    }

    CsMenu {
        id: menu

        attachTo: expandBtn
        attachSideY: root.menuOnTop ? CsMenu.Top : CsMenu.Bottom
        thisSideY: root.menuOnTop ? CsMenu.Bottom : CsMenu.Top
        marginY: Tokens.spacing.small * (root.menuOnTop ? -1 : 1)
        options: root.options
        activeValue: root.value
        focusOwner: root
        onSelected: value => root.selected(value)
    }

    // Conservative row estimate avoids a binding loop through menu.implicitHeight.
    readonly property real menuEstimatedHeight: root.options.length
        * (Tokens.font.body.medium.pointSize * 1.4 + Tokens.padding.medium * 2)
        + Tokens.padding.extraSmall * 2

    // Menu drops up when it would cross the bottom of the window.
    readonly property bool menuOnTop: {
        if (!QsWindow.contentItem)
            return false;
        const p = expandBtn.mapToItem(QsWindow.contentItem, 0, expandBtn.height);
        return p.y + root.menuEstimatedHeight + Tokens.spacing.small > QsWindow.contentItem.height - Tokens.padding.large;
    }
}
