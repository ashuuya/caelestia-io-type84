// SPDX-License-Identifier: GPL-3.0-or-later
//
// Navigation rail, modelled on the Caelestia settings window: identity on top,
// one scrolling segment per section, Settings among them.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/design.js" as Design

Item {
    id: root

    property string current: ""
    property var items: []
    signal selected(string id)

    RowLayout {
        id: header

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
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

    Flickable {
        id: scroller

        property bool doneFakeFlick: false

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: Tokens.padding.large
        clip: true
        contentWidth: width
        contentHeight: list.implicitHeight
        bottomMargin: Tokens.padding.large
        maximumFlickVelocity: 3000
        flickableDirection: Flickable.VerticalFlick

        // Same rebound as the page body, like Caelestia's StyledFlickable.
        rebound: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: Tokens.anim.durations.expressiveDefaultSpatial
                easing: Tokens.anim.expressiveDefaultSpatial
            }

            onRunningChanged: {
                if (!running && !scroller.doneFakeFlick) {
                    scroller.doneFakeFlick = true;
                    scroller.flick(1, 1);
                    scroller.flick(-1, -1);
                    Qt.callLater(() => scroller.cancelFlick());
                }
            }
        }

        TapHandler {
            onTapped: scroller.focus = true
        }

        Timer {
            running: scroller.doneFakeFlick
            interval: Design.fakeFlickInterval
            onTriggered: scroller.doneFakeFlick = false
        }

        layer.enabled: true
        layer.effect: CsFadeMask {
            flickable: scroller
        }

        ColumnLayout {
            id: list

            width: scroller.width
            spacing: Tokens.spacing.extraSmall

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
    }

    component NavItem: Rectangle {
        id: item

        required property var modelData
        required property int index
        property string icon: ""
        property string label: ""
        property string description: ""
        property bool current: false
        property bool first: false
        property bool last: false
        signal clicked()

        activeFocusOnTab: item.enabled
        Accessible.role: Accessible.Button
        Accessible.name: item.label
        Accessible.description: item.description
        Accessible.focusable: true
        Accessible.onPressAction: item.clicked()

        onEnabledChanged: if (!item.enabled) item.focus = false

        Keys.onPressed: event => {
            if (!item.enabled)
                return;
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                item.clicked();
                event.accepted = true;
            }
        }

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
            onPressed: item.forceActiveFocus()
            onClicked: item.clicked()
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -Design.strokeThick
            visible: item.activeFocus && item.enabled
            radius: Tokens.rounding.large
            color: "transparent"
            border.width: Design.strokeThick
            border.color: Colours.colours.primary
            z: 2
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
