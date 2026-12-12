// SPDX-License-Identifier: GPL-3.0-or-later
//
// Navigation rail, modelled on the Caelestia settings window: identity on top,
// one line per section, settings pinned to the bottom.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"

Item {
    id: root

    property string current: ""
    property var items: []
    signal selected(string id)

    ColumnLayout {
        id: top

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.medium

            Rectangle {
                implicitWidth: Tokens.font.body.medium.pointSize * 2.4
                implicitHeight: implicitWidth
                radius: Tokens.rounding.full
                color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

                CsIcon {
                    anchors.centerIn: parent
                    text: "keyboard"
                    color: Colours.colours.primary
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("app.name")
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.small
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("app.subtitle")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }
        }

        Repeater {
            model: root.items

            NavItem {
                Layout.fillWidth: true
                first: index === 0
                last: index === root.items.length - 1
                icon: modelData.icon
                label: modelData.label
                description: modelData.description
                current: root.current === modelData.id
                onClicked: root.selected(modelData.id)
            }
        }
    }

    NavItem {
        id: settingsItem

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        first: true
        last: true

        icon: "settings"
        label: I18n.t("nav.settings")
        description: I18n.t("nav.settings.desc")
        current: root.current === "settings"
        onClicked: root.selected("settings")
    }

    component NavItem: Rectangle {
        id: item

        property string icon: ""
        property string label: ""
        property string description: ""
        property bool current: false
        property bool first: false
        property bool last: false
        signal clicked()

        readonly property int topRadius: item.current || item.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
        readonly property int bottomRadius: item.current || item.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall

        implicitHeight: layout.implicitHeight + Tokens.padding.large * 2
        topLeftRadius: stateLayer.pressed ? Tokens.rounding.large : item.topRadius
        topRightRadius: item.topLeftRadius
        bottomLeftRadius: stateLayer.pressed ? Tokens.rounding.large : item.bottomRadius
        bottomRightRadius: item.bottomLeftRadius
        color: item.current ? Colours.colours.secondaryContainer : Colours.layer(Colours.colours.surfaceContainerHigh, 2)

        Behavior on topLeftRadius {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        Behavior on bottomLeftRadius {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        CsStateLayer {
            id: stateLayer

            anchors.fill: parent
            topLeftRadius: item.topLeftRadius
            topRightRadius: item.topRightRadius
            bottomLeftRadius: item.bottomLeftRadius
            bottomRightRadius: item.bottomRightRadius
            onClicked: item.clicked()
        }

        RowLayout {
            id: layout

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            Rectangle {
                Layout.fillHeight: true
                implicitWidth: height
                radius: Tokens.rounding.full
                color: item.current ? Colours.colours.primary : Colours.colours.secondaryContainer

                CsIcon {
                    anchors.centerIn: parent
                    text: item.icon
                    color: item.current ? Colours.colours.onPrimary : Colours.colours.onSecondaryContainer
                    fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: item.label
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: item.description
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }
        }
    }
}
