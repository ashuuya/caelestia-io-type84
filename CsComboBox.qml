// SPDX-License-Identifier: GPL-3.0-or-later
//
// Select control, ported from Caelestia's SplitButton.qml: a tonal value
// segment and a chevron segment that opens CsMenu.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config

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
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.1)

            CsStateLayer {
                id: stateLayer

                anchors.fill: parent
                radius: leftButton.radius
                topRightRadius: leftButton.topRightRadius
                bottomRightRadius: leftButton.bottomRightRadius
                enabled: root.enabled
                color: Colours.colours.onSecondaryContainer
                onClicked: menu.expanded = !menu.expanded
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
                    color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.38)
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
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.1)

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
                color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.38)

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
                onClicked: menu.expanded = !menu.expanded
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
        onSelected: value => root.selected(value)
    }

    // Menu drops up when it would cross the bottom of the window.
    readonly property bool menuOnTop: {
        if (!QsWindow.contentItem)
            return false;
        const p = expandBtn.mapToItem(QsWindow.contentItem, 0, expandBtn.height);
        return p.y + menu.implicitHeight + Tokens.spacing.small > QsWindow.contentItem.height - Tokens.padding.large;
    }
}
