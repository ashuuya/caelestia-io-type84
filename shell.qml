// SPDX-License-Identifier: GPL-3.0-or-later
//
// Entry point. The window exists only when the Caelestia palette is readable;
// otherwise the app says why instead of inventing colours.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import "i18n"

ShellRoot {
    id: root

    readonly property var palette: Colours
    property bool _quitting: false

    Connections {
        target: AppSettings

        function onLanguageChanged(): void {
            I18n.setLanguage(AppSettings.language);
        }
    }

    Component.onCompleted: I18n.setLanguage(AppSettings.language)

    Loader {
        id: windowLoader

        active: root.palette.ready
        sourceComponent: windowComponent
    }

    Loader {
        active: !root.palette.ready
        sourceComponent: paletteError
    }

    Component {
        id: windowComponent

        MainWindow {
            onQuitRequested: root.quitApp()
        }
    }

    Component {
        id: paletteError

        FloatingWindow {
            id: errorWindow

            title: "IO Type 84"
            implicitWidth: Tokens.sizes.nexus.minWidth
            implicitHeight: Tokens.sizes.nexus.minHeight
            visible: true

            SystemPalette {
                id: systemPalette
            }

            Rectangle {
                anchors.fill: parent
                color: systemPalette.window

                Column {
                    anchors.centerIn: parent
                    width: parent.width - Tokens.padding.extraLarge * 2
                    spacing: Tokens.spacing.medium

                    Text {
                        width: parent.width
                        text: "IO Type 84"
                        color: systemPalette.windowText
                        font.pointSize: Tokens.font.title.large.pointSize
                        font.bold: true
                    }

                    Text {
                        width: parent.width
                        text: root.palette.error
                        color: systemPalette.windowText
                        font.pointSize: Tokens.font.body.medium.pointSize
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "caelestia-io-type84"

        function show(): void {
            root.showWindow();
        }

        function hide(): void {
            const win = windowLoader.item as MainWindow;
            if (win)
                win.hideWindow();
        }

        function toggle(): void {
            if (root._quitting)
                return;
            const win = windowLoader.item as MainWindow;
            if (root.windowVisible && win)
                win.hideWindow();
            else
                root.showWindow();
        }

        function quit(): void {
            root.quitApp();
        }
    }

    readonly property bool windowVisible: (windowLoader.item as MainWindow) !== null && (windowLoader.item as MainWindow).visible

    // The compositor keeps the last surface size, so a window object that was
    // resized once stays that size forever. Rebuilding it makes it map at the
    // size derived from the screen again.
    function showWindow(): void {
        if (!windowLoader.item)
            return;
        if (root.windowVisible)
            return;
        windowLoader.sourceComponent = null;
        Qt.callLater(() => windowLoader.sourceComponent = windowComponent);
    }

    function quitApp() {
        if (root._quitting)
            return;
        root._quitting = true;
        const win = windowLoader.item as MainWindow;
        if (win)
            win.hideWindow();
        Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)]);
    }
}
