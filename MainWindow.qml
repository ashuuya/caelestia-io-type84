// SPDX-License-Identifier: GPL-3.0-or-later
//
// Main window: identity rail on the left, physical deck on top of the active
// page. The rail stays narrower than the settings area, like Caelestia Nexus.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Blobs
import Caelestia.Config
import "i18n"
import "js/design.js" as Design

FloatingWindow {
    id: win

    readonly property var palette: Colours
    readonly property var status: DaemonClient.status
    readonly property bool live: win.status.connected === true
    readonly property bool sleeping: win.status.sleeping === true
    // The rail is a navigation column, not a details pane: it stays around a
    // fifth of the window, while the deck and settings share one reading width.
    readonly property int railWidth: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(win.width / 3))
    readonly property int contentMax: Tokens.sizes.nexus.maxContentWidth
    readonly property color blobColour: Colours.layer(Colours.colours.surfaceContainerLow, 1)

    readonly property var navItems: {
        return [
            { id: "switches", icon: "speed", label: I18n.t("nav.switches"), description: I18n.t("nav.switches.desc") },
            { id: "advanced", icon: "tune", label: I18n.t("nav.advanced"), description: I18n.t("nav.advanced.desc") },
            { id: "keys", icon: "keyboard", label: I18n.t("nav.keys"), description: I18n.t("nav.keys.desc") },
            { id: "macros", icon: "bolt", label: I18n.t("nav.macros"), description: I18n.t("nav.macros.desc") },
            { id: "lighting", icon: "lightbulb", label: I18n.t("nav.lighting"), description: I18n.t("nav.lighting.desc") },
            { id: "settings", icon: "settings", label: I18n.t("nav.settings"), description: I18n.t("nav.settings.desc") }
        ];
    }

    signal quitRequested()

    title: "IO Type 84"
    Config.screen: win.screen ? win.screen.name : ""
    Tokens.screen: win.screen ? win.screen.name : ""
    readonly property int naturalHeight: Math.round((win.screen ? win.screen.height : 1440) * Tokens.sizes.nexus.heightMult)
    readonly property int naturalWidth: Math.round(win.naturalHeight * Tokens.sizes.nexus.ratio)
    implicitWidth: win.naturalWidth
    implicitHeight: win.naturalHeight
    minimumSize: Qt.size(Tokens.sizes.nexus.minWidth, Tokens.sizes.nexus.minHeight)
    color: {
        if (!win.palette.ready)
            return "transparent";
        const surface = Colours.layer(Colours.colours.surface, 0);
        // Like a terminal app: fullscreen drops the translucent shell alpha.
        return win.fullscreen ? Qt.alpha(surface, 1) : surface;
    }
    surfaceFormat.opaque: false
    visible: true

    function hideWindow(): void {
        win.visible = false;
    }

    function selectSlot(slot, additive) {
        let selection = AppSettings.selection.slice();
        if (additive) {
            selection = selection.indexOf(slot) !== -1 ? selection.filter(s => s !== slot) : selection.concat([slot]);
        } else {
            selection = [slot];
        }
        AppSettings.selection = selection;
    }

    function transportLabel() {
        if (win.status.transport === "usb")
            return I18n.t("status.usb");
        if (win.status.transport === "bluetooth")
            return I18n.t("status.bluetooth");
        if (win.status.transport === "2.4g")
            return I18n.t("status.wireless");
        return "";
    }

    function statusText() {
        if (!win.live)
            return I18n.t("status.disconnected");
        if (win.sleeping)
            return I18n.t("status.sleeping");
        const device = win.status.device || ({});
        let text = win.transportLabel();
        if (device.battery !== undefined)
            text += ` · ${device.battery}%`;
        if (device.charging)
            text += ` · ${I18n.t("status.charging")}`;
        return text;
    }

    readonly property var statusTooltipLines: {
        if (!win.live)
            return [I18n.t("status.disconnected")];
        const device = win.status.device || ({});
        const game = win.status.game || ({});
        const lines = [];
        if (device.battery !== undefined)
            lines.push(`${device.battery}%${device.charging ? ` · ${I18n.t("status.charging")}` : ""}`);
        const link = win.transportLabel();
        const rate = game.reportRateHz ? `${game.reportRateHz} ${I18n.t("settings.hz")}` : "";
        const second = [link, rate].filter(part => part !== "").join(" · ");
        if (second !== "")
            lines.push(second);
        if (device.firmware)
            lines.push(`${I18n.t("settings.about.firmware")} v${device.firmware}`);
        const path = String(win.status.path || "");
        if (path !== "") {
            const node = path.split("/").pop();
            lines.push(`${node} · PID ${win.status.pid ?? "—"}`);
        }
        return lines;
    }

    onClosed: win.hideWindow()

    Shortcut {
        sequences: ["Ctrl+Q"]
        onActivated: win.quitRequested()
    }

    BlobGroup {
        id: blobGroup

        Tokens.screen: win.screen ? win.screen.name : ""
        smoothing: Tokens.rounding.medium
        color: win.blobColour
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: win.blobColour.a
        radius: Tokens.rounding.large
        // Mirrors Caelestia Nexus: the cutout follows the nav rail's real
        // geometry, including its margins.
        borderLeft: navRail.width + navRail.anchors.margins * 2
        borderRight: Tokens.padding.medium
        borderTop: Tokens.padding.medium
        borderBottom: Tokens.padding.medium
    }

    NavRail {
        id: navRail

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        width: win.railWidth
        current: AppSettings.page
        items: win.navItems
        onSelected: id => AppSettings.page = id
    }

    BlobRect {
        id: closeBlob

        anchors.right: parent.right
        anchors.top: parent.top
        group: blobGroup
        opacity: win.blobColour.a
        radius: Tokens.rounding.medium
        implicitWidth: closeButton.implicitWidth + Tokens.padding.extraSmall * 2
        implicitHeight: closeButton.implicitHeight + Tokens.padding.extraSmall
    }

    Item {
        id: closeButton

        anchors.centerIn: closeBlob
        // Caelestia Nexus window button: IconButton geometry (label height +
        // extraSmall padding) with the icon-button medium glyph.
        implicitWidth: closeIcon.implicitHeight + Tokens.padding.extraSmall
        implicitHeight: implicitWidth
        scale: closeLayer.pressed ? Design.closePressScale : 1
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: I18n.t("common.close")
        Accessible.focusable: true
        Accessible.onPressAction: win.hideWindow()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                win.hideWindow();
                event.accepted = true;
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        CsStateLayer {
            id: closeLayer

            anchors.fill: parent
            color: closeLayer.containsMouse ? Colours.colours.error : Colours.colours.onSurfaceVariant
            stateOpacity: 0
            onPressed: closeButton.forceActiveFocus()
            onClicked: win.hideWindow()
        }

        CsIcon {
            id: closeIcon

            anchors.centerIn: parent
            text: "close"
            fill: 0
            fontStyle: Tokens.font.icon.medium
            color: closeLayer.containsMouse ? Colours.colours.error : Colours.colours.onSurfaceVariant
        }
    }

    ColumnLayout {
        anchors.left: navRail.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // Same layout as Nexus Pages: the left inset is the nav rail margin
        // plus the pane margin, so the title keeps the same distance from the
        // cutout edge for any token values.
        anchors.leftMargin: navRail.anchors.margins + anchors.margins
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium

        // The header spans the whole details pane: the title sits at its left
        // edge, like Caelestia Nexus, while the deck and page stay centred.
        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: closeBlob.implicitWidth + Tokens.padding.small
            spacing: Tokens.spacing.medium
            z: 20

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("nav." + AppSettings.page)
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.large
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("nav." + AppSettings.page + ".desc")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                id: statusPill

                implicitWidth: pill.implicitWidth + Tokens.padding.medium * 2
                implicitHeight: pill.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.full
                color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

                HoverHandler {
                    id: statusHover
                }

                RowLayout {
                    id: pill

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: Tokens.padding.extraSmall
                        implicitHeight: implicitWidth
                        radius: Tokens.rounding.full
                        color: win.live ? win.sleeping ? Colours.colours.outline : Colours.colours.primary : Colours.colours.error
                    }

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: win.statusText()
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.medium
                    }
                }

                Rectangle {
                    id: statusTooltip

                    visible: statusHover.hovered
                    x: statusPill.width - width
                    y: statusPill.height + Tokens.spacing.small
                    width: tooltipColumn.implicitWidth + Tokens.padding.medium * 2
                    height: tooltipColumn.implicitHeight + Tokens.padding.medium * 2
                    radius: Tokens.rounding.medium
                    color: Qt.alpha(Colours.layer(Colours.colours.surfaceContainerHigh, 2), 1)
                    border.width: Design.strokeThin
                    border.color: Colours.colours.outlineVariant
                    z: 100

                    Column {
                        id: tooltipColumn

                        x: Tokens.padding.medium
                        y: Tokens.padding.medium
                        spacing: Tokens.spacing.extraSmall

                        Repeater {
                            model: win.statusTooltipLines

                            Text {
                                required property var modelData

                                text: String(modelData)
                                textFormat: Text.PlainText
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                            }
                        }
                    }
                }
            }
        }

        KeyDeck {
            Layout.fillWidth: true
            Layout.maximumWidth: win.contentMax
            Layout.alignment: Qt.AlignHCenter
            selectedSlots: AppSettings.selection
            calibrationStatus: DaemonClient.calibration.active ? (DaemonClient.calibration.statuses || ({})) : ({})
            // qmllint disable missing-property
            subLabels: pageLoader.item && pageLoader.item.deckSubLabels ? pageLoader.item.deckSubLabels : ({})
            subTones: pageLoader.item && pageLoader.item.deckSubTones ? pageLoader.item.deckSubTones : ({})
            keyColors: pageLoader.item && pageLoader.item.deckColors ? pageLoader.item.deckColors : ({})
            // qmllint enable missing-property
            onActivationRequested: (slot, additive) => win.selectSlot(slot, additive)
            onPresetRequested: slots => AppSettings.selection = slots.slice()
        }

        Connections {
            target: ProfileStore

            function onApplied(index) {
                if (index !== -2)
                    AppSettings.reloadToken++;
            }
        }

        Loader {
            id: pageLoader

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            sourceComponent: {
                if (AppSettings.reloadToken < 0)
                    return switchesPage;
                return AppSettings.page === "advanced" ? advancedPage : AppSettings.page === "keys" ? keysPage : AppSettings.page === "macros" ? macrosPage : AppSettings.page === "lighting" ? lightingPage : AppSettings.page === "settings" ? settingsPage : switchesPage;
            }
        }
    }

    Component {
        id: switchesPage

        PageSwitches { selection: AppSettings.selection }
    }

    Component {
        id: keysPage

        PageKeys {
            selection: AppSettings.selection
            fnLayer: AppSettings.fnLayer
        }
    }

    Component {
        id: lightingPage

        PageLighting {}
    }

    Component {
        id: advancedPage

        PageAdvanced { selection: AppSettings.selection }
    }

    Component {
        id: macrosPage

        PageMacros {
            selection: AppSettings.selection
        }
    }

    Component {
        id: settingsPage

        PageSettings {}
    }
}
