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
            Qt.callLater(() => {
                root.forceActiveFocus();
                root.ensureHighlightVisible();
            });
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
    TransformWatcher {
        id: watcher

        a: root.parent
        b: root.attachTo
    }

    readonly property point anchorTopLeft: {
        const transform = watcher.transform; // mapToItem is not reactive
        const scrollerOffset = root.scroller ? root.scroller.contentX + root.scroller.contentY : -1;
        const overlayWidth = root.parent ? root.parent.width : 0;
        const overlayHeight = root.parent ? root.parent.height : 0;
        return transform !== undefined && scrollerOffset >= 0 && root.attachTo && overlayWidth >= 0 && overlayHeight >= 0
            ? root.attachTo.mapToItem(root.parent, 0, 0) : Qt.point(0, 0);
    }
    readonly property point anchorBottomRight: {
        const transform = watcher.transform; // mapToItem is not reactive
        const scrollerOffset = root.scroller ? root.scroller.contentX + root.scroller.contentY : -1;
        const overlayWidth = root.parent ? root.parent.width : 0;
        const overlayHeight = root.parent ? root.parent.height : 0;
        return transform !== undefined && scrollerOffset >= 0 && root.attachTo && overlayWidth >= 0 && overlayHeight >= 0
            ? root.attachTo.mapToItem(root.parent, root.attachTo.width, root.attachTo.height) : Qt.point(0, 0);
    }

    function ensureHighlightVisible(): void {
        const entry = repeater.itemAt(root.highlightIndex);
        if (!entry || !flick)
            return;
        const top = entry.y;
        const bottom = entry.y + entry.height;
        if (top < flick.contentY) {
            flick.contentY = Math.max(0, top);
        } else if (bottom > flick.contentY + flick.height) {
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom - flick.height);
        }
    }

    onHighlightIndexChanged: root.ensureHighlightVisible()

    enabled: expanded
    hoverEnabled: expanded
    cursorShape: expanded ? Qt.ArrowCursor : undefined
    onClicked: expanded = false
    onWheel: wheel => wheel.accepted = true

    opacity: expanded ? 1 : 0
    // Layer only while fading; 20 closed menus would otherwise each hold a full-window texture.
    layer.enabled: opacity > 0 && opacity < 1

    Behavior on opacity {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveDefaultEffects
            easing: Tokens.anim.expressiveDefaultEffects
        }
    }

    Rectangle {
        id: menu

        readonly property real edgeMargin: Tokens.padding.small
        readonly property real naturalWidth: Math.max(root.attachTo ? root.attachTo.width : 0,
            column.implicitWidth + Tokens.padding.extraSmall * 2)
        readonly property real naturalHeight: column.implicitHeight + Tokens.padding.extraSmall * 2
        readonly property real maxMenuWidth: root.parent ? Math.max(0, root.parent.width - edgeMargin * 2) : 0
        readonly property real maxMenuHeight: root.parent ? Math.max(0, root.parent.height - edgeMargin * 2) : 0

        x: {
            const transform = watcher.transform;
            const side = root.attachSideX === CsMenu.Left ? root.anchorTopLeft : root.anchorBottomRight;
            const overlayWidth = root.parent ? root.parent.width : 0;
            let value = side.x - (root.thisSideX === CsMenu.Right ? width : 0) + root.marginX;
            if (transform !== undefined && overlayWidth > 0) {
                value = Math.min(Math.max(value, edgeMargin), Math.max(edgeMargin, overlayWidth - edgeMargin - width));
            }
            return value;
        }
        y: {
            const transform = watcher.transform;
            const overlayHeight = root.parent ? root.parent.height : 0;
            const top = edgeMargin;
            const bottom = overlayHeight - edgeMargin;
            const gap = root.marginY;
            const belowY = root.anchorBottomRight.y + gap;
            const aboveY = root.anchorTopLeft.y - height - gap;
            const preferAbove = root.attachSideY === CsMenu.Top;
            let value = preferAbove ? aboveY : belowY;
            if (transform !== undefined && overlayHeight > 0) {
                const fitsBelow = belowY + height <= bottom;
                const fitsAbove = aboveY >= top;
                if (!preferAbove) {
                    if (fitsBelow)
                        value = belowY;
                    else if (fitsAbove)
                        value = aboveY;
                    else
                        value = Math.min(Math.max(belowY, top), Math.max(top, bottom - height));
                } else {
                    if (fitsAbove)
                        value = aboveY;
                    else if (fitsBelow)
                        value = belowY;
                    else
                        value = Math.min(Math.max(aboveY, top), Math.max(top, bottom - height));
                }
            }
            return value;
        }

        visible: root.expanded || root.opacity > 0
        radius: Tokens.rounding.large
        color: Colours.colours.surfaceContainerLow
        // The closing surface still animates its scale for a moment; without this
        // it keeps swallowing clicks on whatever lies under it.
        enabled: root.expanded

        implicitWidth: maxMenuWidth > 0 ? Math.min(naturalWidth, maxMenuWidth) : naturalWidth
        implicitHeight: maxMenuHeight > 0 ? Math.min(naturalHeight, maxMenuHeight) : naturalHeight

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
            origin.y: menu.y + menu.height <= root.anchorTopLeft.y + 0.5 ? menu.height : 0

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

        Flickable {
            id: flick

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall
            clip: true
            contentWidth: width
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height

        ColumnLayout {
            id: column

            width: flick.width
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
}
