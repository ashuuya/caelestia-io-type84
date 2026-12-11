// SPDX-License-Identifier: GPL-3.0-or-later
//
// Minimal Caelestia Palette consumer: shows the live palette, the layer()
// surfaces and the on() text colour, and repaints when scheme.json changes.

import QtQuick
import Quickshell
import Caelestia.Palette

ShellRoot {
    id: shell

    readonly property var palette: CaelestiaPalette
    property int repaints: 0

    Connections {
        target: shell.palette
        function onChanged(): void {
            shell.repaints++;
        }
    }

    FloatingWindow {
        id: window

        title: "Caelestia Palette example"
        implicitWidth: 760
        implicitHeight: 560
        visible: true
        color: shell.palette.ready ? shell.palette.layer(shell.palette.colours.surface, 0) : Qt.rgba(0, 0, 0, 0.85)

        Text {
            anchors.fill: parent
            anchors.margins: 24
            visible: !shell.palette.ready
            wrapMode: Text.Wrap
            color: Qt.rgba(1, 1, 1, 1)
            font.pixelSize: 18
            text: shell.palette.error !== "" ? `Caelestia Palette error: ${shell.palette.error}` : "Waiting for scheme.json…"
        }

        Loader {
            anchors.fill: parent
            active: shell.palette.ready
            sourceComponent: readyView
        }

        Component {
            id: readyView

            Column {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                Text {
                    color: shell.palette.on(shell.palette.colours.surface)
                    font.pixelSize: 22
                    font.bold: true
                    text: `Caelestia Palette — ${shell.palette.mode}`
                }

                Text {
                    color: shell.palette.on(shell.palette.colours.surface)
                    font.pixelSize: 14
                    text: `primary ${shell.palette.colours.primary} · wall luminance ${shell.palette.wallLuminance.toFixed(3)} · scheme reloads ${shell.repaints}`
                }

                Row {
                    spacing: 8

                    Repeater {
                        model: [0, 1, 2, 3]

                        Rectangle {
                            id: swatch

                            required property int modelData
                            width: 120
                            height: 72
                            radius: 8
                            color: shell.palette.layer(shell.palette.colours.surfaceContainer, swatch.modelData)

                            Text {
                                anchors.centerIn: parent
                                color: shell.palette.on(swatch.color)
                                font.pixelSize: 12
                                text: `layer ${swatch.modelData}`
                            }
                        }
                    }
                }

                Row {
                    spacing: 8

                    Repeater {
                        model: ["primary", "secondary", "tertiary", "error", "success"]

                        Rectangle {
                            id: role

                            required property string modelData
                            width: 120
                            height: 72
                            radius: 8
                            color: shell.palette.colours[role.modelData]

                            Text {
                                anchors.centerIn: parent
                                color: shell.palette.on(role.color)
                                font.pixelSize: 12
                                text: role.modelData
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: shell.palette.on(shell.palette.colours.surface)
                    font.pixelSize: 13
                    text: "Change ~/.local/state/caelestia/scheme.json (or the wallpaper) and this window repaints without a restart."
                }
            }
        }
    }
}
