// SPDX-License-Identifier: GPL-3.0-or-later
//
// Modal card used by the settings dialogs: scrim, Escape/Tab handling, focus
// trap and focus restore to the opener.

import QtQuick
import Caelestia.Config
import "js/design.js" as Design

FocusScope {
    id: root

    readonly property var theme: Colours

    default property alias content: body.data
    property string title: ""
    property bool open: false
    // Dialogs that carry a connected list sit on the page surface; alerts keep
    // the raised surface.
    property color cardColor: root.theme.ready ? root.theme.layer(root.theme.colours.surfaceContainerHigh, 0) : "transparent"
    property Item previousFocus: null
    signal closed()

    visible: open
    anchors.fill: parent
    z: 100

    Accessible.role: Accessible.Dialog
    Accessible.name: root.title
    Accessible.focusable: true

    function focusables() {
        const out = [];
        const walk = item => {
            if (!item || item.visible === false)
                return;
            if (item.activeFocusOnTab && item.enabled)
                out.push(item);
            const children = item.children || [];
            for (let i = 0; i < children.length; ++i)
                walk(children[i]);
        };
        walk(root);
        return out;
    }

    function focusFirst() {
        const items = root.focusables();
        if (items.length > 0)
            items[0].forceActiveFocus();
    }

    function dismiss(): void {
        root.closed();
    }

    onOpenChanged: {
        if (open) {
            root.previousFocus = root.Window.activeFocusItem;
            Qt.callLater(root.focusFirst);
        } else if (root.previousFocus && root.previousFocus.visible) {
            root.previousFocus.forceActiveFocus();
        }
    }

    function cycleFocus(back) {
        if (!root.open)
            return;
        const items = root.focusables();
        if (items.length === 0)
            return;
        const current = root.Window.activeFocusItem;
        let index = items.indexOf(current);
        const step = back ? -1 : 1;
        index = index < 0 ? (step > 0 ? 0 : items.length - 1) : (index + step + items.length) % items.length;
        items[index].forceActiveFocus();
    }

    Shortcut {
        sequence: "Tab"
        context: Qt.WindowShortcut
        enabled: root.open
        autoRepeat: true
        onActivated: root.cycleFocus(false)
    }

    Shortcut {
        sequence: "Shift+Tab"
        context: Qt.WindowShortcut
        enabled: root.open
        autoRepeat: true
        onActivated: root.cycleFocus(true)
    }

    Keys.onTabPressed: event => {
        root.cycleFocus(false);
        event.accepted = true;
    }
    Keys.onBacktabPressed: event => {
        root.cycleFocus(true);
        event.accepted = true;
    }

    Keys.onPressed: event => {
        if (!root.open)
            return;
        if (event.key === Qt.Key_Escape) {
            root.dismiss();
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.theme.light ? root.theme.colours.onSurface : root.theme.colours.surfaceContainerLowest, Design.scrimOpacity)

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: Math.min(Tokens.sizes.nexus.maxDialogWidth, parent.width - Tokens.padding.extraLarge * 4)
        height: column.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: root.cardColor

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: column

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.medium

            Row {
                width: parent.width
                spacing: Tokens.spacing.small

                Text {
                    width: parent.width - closeButton.width - Tokens.spacing.small
                    text: root.title
                    textFormat: Text.PlainText
                    color: root.theme.colours.onSurface
                    font: Tokens.font.title.medium
                    elide: Text.ElideRight
                }

                CsButton {
                    id: closeButton
                    flat: true
                    icon: "close"
                    iconFill: 0
                    implicitWidth: implicitHeight
                    onClicked: root.dismiss()
                }
            }

            Column {
                id: body

                width: parent.width
                spacing: Tokens.spacing.medium
            }
        }
    }
}
