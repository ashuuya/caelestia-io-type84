// SPDX-License-Identifier: GPL-3.0-or-later
//
// Dropdown menu, ported from Caelestia's Menu.qml: a full-window click catcher,
// an elevated surface attached to its button, scale-in from the anchor edge.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Caelestia.Config
import "js/design.js" as Design

MouseArea {
    id: root

    enum Side {
        Top,
        Bottom,
        Left,
        Right
    }

    required property Item attachTo
    property int attachSideX: CsMenu.Right
    property int attachSideY: CsMenu.Bottom
    property int thisSideX: CsMenu.Right
    property int thisSideY: CsMenu.Top
    property real marginX
    property real marginY

    property var options: []
    property var activeValue
    property bool expanded
    property bool openedOnce: false
    property int highlightIndex: 0
    property Item focusOwner: null

    signal selected(var value)

    readonly property var shadow: Design.elevation(2)

    anchors.fill: parent

    // The window pointer only exists once the item is in the scene, and a menu
    // created while the window is still hidden would keep a null parent forever.
    // Reparent to the window overlay on open instead of at creation.
    function attachToOverlay(): void {
        const overlay = root.attachTo ? root.attachTo.QsWindow.contentItem : null;
        if (overlay && root.parent !== overlay)
            root.parent = overlay;
    }

    onExpandedChanged: {
        if (expanded) {
            root.openedOnce = true;
            root.attachToOverlay();
            let index = 0;
            for (let i = 0; i < root.options.length; ++i) {
                if (root.options[i].value === root.activeValue) {
                    index = i;
                    break;
                }
            }
            root.highlightIndex = index;
            Qt.callLater(() => root.forceActiveFocus());
        } else if (root.focusOwner && root.focusOwner.visible) {
            root.focusOwner.forceActiveFocus();
        }
    }

    function chooseIndex(index): void {
        if (index < 0 || index >= root.options.length)
            return;
        root.highlightIndex = index;
        root.selected(root.options[index].value);
        root.expanded = false;
    }

    Keys.onPressed: event => {
        if (!root.expanded)
            return;
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
            root.highlightIndex = Math.min(root.options.length - 1, root.highlightIndex + 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
            root.highlightIndex = Math.max(0, root.highlightIndex - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.highlightIndex = 0;
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.highlightIndex = Math.max(0, root.options.length - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.chooseIndex(root.highlightIndex);
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.expanded = false;
            event.accepted = true;
        }
    }

    // The page scrolls by moving the Flickable's content item, which does not
    // notify TransformWatcher; the anchor points depend on its offset so they
    // follow the button while the list scrolls.
    readonly property var scroller: {
        let p = root.attachTo ? root.attachTo.parent : null;
        while (p && !(p instanceof Flickable))
            p = p.parent;
        return p;
    }
    readonly property point anchorTopLeft: {
        const offset = root.scroller ? root.scroller.contentX + root.scroller.contentY : -1;
        return offset >= 0 && root.attachTo ? root.attachTo.mapToItem(root.parent, 0, 0) : Qt.point(0, 0);
    }
    readonly property point anchorBottomRight: {
        const offset = root.scroller ? root.scroller.contentX + root.scroller.contentY : -1;
        return offset >= 0 && root.attachTo ? root.attachTo.mapToItem(root.parent, root.attachTo.width, root.attachTo.height) : Qt.point(0, 0);
    }

    enabled: expanded
    hoverEnabled: expanded
    cursorShape: expanded ? Qt.ArrowCursor : undefined
    onClicked: expanded = false

    opacity: expanded ? 1 : 0
    // Layer only while fading; 20 closed menus would otherwise each hold a full-window texture.
    layer.enabled: opacity > 0 && opacity < 1

    Behavior on opacity {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveDefaultEffects
            easing: Tokens.anim.expressiveDefaultEffects
        }
    }

    TransformWatcher {
        a: root.parent
        b: root.attachTo
    }
    // TransformWatcher above forces these bindings to re-evaluate on moves.

    Rectangle {
        id: menu

        x: {
            const side = root.attachSideX === CsMenu.Left ? root.anchorTopLeft : root.anchorBottomRight;
            return side.x - (root.thisSideX === CsMenu.Right ? width : 0) + root.marginX;
        }
        y: {
            const side = root.attachSideY === CsMenu.Top ? root.anchorTopLeft : root.anchorBottomRight;
            return side.y - (root.thisSideY === CsMenu.Bottom ? height : 0) + root.marginY;
        }

        visible: root.expanded || root.opacity > 0
        radius: Tokens.rounding.large
        color: Colours.colours.surfaceContainerLow
        // The closing surface still animates its scale for a moment; without this
        // it keeps swallowing clicks on whatever lies under it.
        enabled: root.expanded

        implicitWidth: Math.max(root.attachTo.width, column.implicitWidth + column.anchors.margins * 2)
        implicitHeight: column.implicitHeight + column.anchors.margins * 2

        RectangularShadow {
            anchors.fill: menu
            radius: menu.radius
            blur: root.shadow.blur
            spread: root.shadow.spread
            offset: Qt.vector2d(0, root.shadow.offsetY)
            color: Qt.alpha(Colours.colours.shadow, Design.elevationShadowOpacity)
        }

        transform: Scale {
            yScale: root.expanded ? 1 : 0.1
            origin.y: root.thisSideY === CsMenu.Bottom ? menu.height : 0

            Behavior on yScale {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveDefaultSpatial
                    easing: Tokens.anim.expressiveDefaultSpatial
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: e => e.accepted = true
        }

        ColumnLayout {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall
            spacing: 0

            Repeater {
                id: repeater

                // Large option lists (key pickers) are built only when opened.
                model: root.openedOnce ? root.options : []

                Rectangle {
                    id: item

                    required property int index
                    required property var modelData
                    readonly property bool active: modelData.value === root.activeValue
                    readonly property bool highlighted: item.index === root.highlightIndex

                    Layout.fillWidth: true
                    implicitWidth: row.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: row.implicitHeight + Tokens.padding.medium * 2

                    radius: active ? Tokens.rounding.medium : Tokens.rounding.extraSmall
                    topLeftRadius: index === 0 ? Tokens.rounding.medium : radius
                    topRightRadius: index === 0 ? Tokens.rounding.medium : radius
                    bottomLeftRadius: index === repeater.count - 1 ? Tokens.rounding.medium : radius
                    bottomRightRadius: index === repeater.count - 1 ? Tokens.rounding.medium : radius

                    color: Qt.alpha(Colours.colours.tertiaryContainer, item.active || item.highlighted ? 1 : 0)

                    Behavior on radius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveDefaultSpatial
                            easing: Tokens.anim.expressiveDefaultSpatial
                        }
                    }

                    CsStateLayer {
                        anchors.fill: parent
                        radius: item.radius
                        topLeftRadius: item.topLeftRadius
                        topRightRadius: item.topRightRadius
                        bottomLeftRadius: item.bottomLeftRadius
                        bottomRightRadius: item.bottomRightRadius
                        color: item.active || item.highlighted ? Colours.colours.onTertiaryContainer : Colours.colours.onSurface
                        enabled: root.expanded
                        onEntered: root.highlightIndex = item.index
                        onClicked: root.chooseIndex(item.index)
                    }

                    RowLayout {
                        id: row

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.small

                        CsIcon {
                            Layout.alignment: Qt.AlignVCenter
                            visible: !!item.modelData.icon
                            text: item.modelData.icon ?? ""
                            color: item.active || item.highlighted ? Colours.colours.onTertiaryContainer : Colours.colours.onSurfaceVariant
                        }

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            text: item.modelData.text ?? ""
                            color: item.active || item.highlighted ? Colours.colours.onTertiaryContainer : Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
