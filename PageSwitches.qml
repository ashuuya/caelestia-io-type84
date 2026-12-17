// SPDX-License-Identifier: GPL-3.0-or-later
//
// Switches page: actuation point, rapid trigger, dead zones and Hall
// calibration. Rapid trigger settings apply to every selected key at once.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/design.js" as Design

PageScroll {
    id: root

    property var selection: []
    property var rtEntries: []
    property bool rtLoading: false

    readonly property real defaultTrigger: 1.2
    readonly property var game: DaemonClient.status.game || ({})
    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property var axis: root.first && root.rtEntries[root.first.slot] ? root.rtEntries[root.first.slot] : null
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property var calibration: DaemonClient.calibration || ({ active: false })
    readonly property bool calibrating: root.calibration.active === true
    readonly property bool simulating: root.calibration.simulation === true
    readonly property var strokes: root.calibration.strokes || ({})
    readonly property int calibrationDone: root.calibration.done || 0
    readonly property int calibrationTotal: root.calibration.total || 0
    readonly property int calibrationInProgress: root.calibration.inProgress || 0
    readonly property int calibrationWaiting: root.calibration.waiting || 0
    readonly property int calibrationSamples: root.calibration.samples || 0
    readonly property string calibrationError: root.calibration.error || ""
    readonly property string dash: I18n.t("common.notAvailable")
    readonly property int applyCount: root.selection.filter(slot => slot !== 85).length
    readonly property real travelMax: {
        let max = 0;
        for (const slot in root.strokes) {
            const value = Number(root.strokes[slot]);
            if (value > max)
                max = value;
        }
        return max;
    }
    readonly property var deckSubLabels: {
        const labels = {};
        for (let i = 0; i < Keymap.all.length; ++i) {
            const slot = Keymap.all[i].slot;
            const stroke = Number(root.strokes[slot] || 0);
            if ((root.simulating || root.calibrating) && stroke > 0.02) {
                labels[slot] = `${stroke.toFixed(2)}`;
                continue;
            }
            const entry = root.rtEntries[slot];
            if (!entry)
                continue;
            if (slot === 85) {
                labels[slot] = I18n.t("switches.layer");
                continue;
            }
            const trigger = entry.trigger >= 0.05 ? entry.trigger : root.defaultTrigger;
            labels[slot] = `${trigger.toFixed(2)}`;
        }
        return labels;
    }
    readonly property var deckSubTones: {
        const tones = {};
        for (let i = 0; i < Keymap.all.length; ++i) {
            const slot = Keymap.all[i].slot;
            const stroke = Number(root.strokes[slot] || 0);
            if ((root.simulating || root.calibrating) && stroke > 0.02)
                tones[slot] = "live";
            else if (root.rtEntries[slot] && root.rtEntries[slot].wholeFast)
                tones[slot] = "rt";
        }
        return tones;
    }

    property bool rtEnabled: false
    property bool rtWhole: false
    property bool rtRampage: false
    property real rtPress: 0.15
    property real rtRelease: 0.15
    property real pendingTrigger: root.defaultTrigger
    property real pendingTop: 0
    property real pendingBottom: 0
    property string requestError: ""
    property bool applied: false
    property bool edited: false

    function round2(value): real {
        return Math.round(Number(value) * 100) / 100;
    }

    function proposal(): var {
        return {
            trigger: root.round2(root.pendingTrigger),
            wholeFast: root.rtEnabled && root.rtWhole,
            rampage: root.rtEnabled && root.rtRampage,
            pressRt: root.rtEnabled ? root.round2(root.rtPress) : 0,
            releaseRt: root.rtEnabled ? root.round2(root.rtRelease) : 0
        };
    }

    function baseline(entry): var {
        if (!entry) {
            return {
                trigger: root.round2(root.defaultTrigger),
                wholeFast: false,
                rampage: false,
                pressRt: 0,
                releaseRt: 0
            };
        }
        const enabled = entry.wholeFast || entry.pressRt > 0 || entry.releaseRt > 0;
        return {
            trigger: root.round2(entry.trigger >= 0.05 ? entry.trigger : root.defaultTrigger),
            wholeFast: enabled && entry.wholeFast,
            rampage: enabled && entry.rampage,
            pressRt: enabled ? root.round2(entry.pressRt > 0 ? entry.pressRt : 0.15) : 0,
            releaseRt: enabled ? root.round2(entry.releaseRt > 0 ? entry.releaseRt : 0.15) : 0
        };
    }

    function proposalChangesSelection(): bool {
        const next = root.proposal();
        for (let i = 0; i < root.selection.length; ++i) {
            const slot = root.selection[i];
            if (slot === 85)
                continue;
            const base = root.baseline(root.rtEntries[slot]);
            if (next.trigger !== base.trigger
                || next.wholeFast !== base.wholeFast
                || next.rampage !== base.rampage
                || next.pressRt !== base.pressRt
                || next.releaseRt !== base.releaseRt)
                return true;
        }
        return false;
    }

    readonly property bool dirty: root.edited && root.proposalChangesSelection()

    function syncFromSelection(): void {
        root.edited = false;
        if (!root.first || !root.axis)
            return;
        root.pendingTrigger = root.axis.trigger >= 0.05 ? root.axis.trigger : root.defaultTrigger;
        root.rtEnabled = root.axis.wholeFast || root.axis.pressRt > 0 || root.axis.releaseRt > 0;
        root.rtWhole = root.axis.wholeFast;
        root.rtRampage = root.axis.rampage;
        root.rtPress = root.axis.pressRt > 0 ? root.axis.pressRt : 0.15;
        root.rtRelease = root.axis.releaseRt > 0 ? root.axis.releaseRt : 0.15;
    }

    function loadRt(): void {
        root.rtLoading = true;
        DaemonClient.request("rt.get", {}, result => {
            if (!root)
                return;
            root.rtLoading = false;
            if (result && result.entries)
                root.rtEntries = result.entries;
        });
    }

    function applyRt(): void {
        if (!root.live)
            return;
        const slots = root.selection.filter(slot => slot !== 85);
        if (slots.length === 0) {
            root.requestError = I18n.t("switches.noSelection");
            return;
        }
        root.requestError = "";
        root.applied = false;
        const request = {
            slots: slots,
            trigger: Math.round(root.pendingTrigger * 100) / 100,
            wholeFast: root.rtEnabled && root.rtWhole,
            rampage: root.rtEnabled && root.rtRampage,
            pressRt: root.rtEnabled ? Math.round(root.rtPress * 100) / 100 : 0,
            releaseRt: root.rtEnabled ? Math.round(root.rtRelease * 100) / 100 : 0
        };
        DaemonClient.request("rt.set", request, result => {
            if (result && result.entries) {
                root.rtEntries = result.entries;
                root.applied = true;
                root.syncFromSelection();
            } else {
                root.requestError = DaemonClient.lastError;
            }
        });
    }

    function writeZone(name, value, control): void {
        DaemonClient.request("game.set", { [name]: value }, result => {
            if (!result)
                control.value = root.game[name];
        });
    }

    function toggleCalibration(): void {
        if (!root.live)
            return;
        root.requestError = "";
        DaemonClient.request(root.calibrating ? "calibration.cancel" : "calibration.start", {}, result => {
            if (!result)
                root.requestError = DaemonClient.lastError;
        });
    }

    function toggleSimulation(): void {
        if (!root.live)
            return;
        root.requestError = "";
        DaemonClient.request("calibration.simulation", { enabled: !root.simulating }, result => {
            if (!result)
                root.requestError = DaemonClient.lastError;
        });
    }

    Timer {
        id: topTimer

        interval: Design.sliderDebounce
        onTriggered: root.writeZone("topDeadzone", root.pendingTop, topSlider)
    }

    Timer {
        id: bottomTimer

        interval: Design.sliderDebounce
        onTriggered: root.writeZone("bottomDeadzone", root.pendingBottom, bottomSlider)
    }

    Component.onCompleted: root.loadRt()
    onSelectionChanged: {
        root.applied = false;
        root.syncFromSelection();
    }
    onAxisChanged: root.syncFromSelection()

    SectionHeader {
        text: I18n.t("switches.rtTitle")
        first: true
    }

    Text {
        Layout.fillWidth: true
        text: I18n.t("switches.rtHint")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SliderRow {
        label: I18n.t("switches.trigger")
        description: root.rtLoading ? I18n.t("keys.loading") : I18n.t("switches.trigger.desc")
        first: true
        stops: [0.1, 3.3]
        integerStops: false
        value: root.pendingTrigger
        valueText: Number(value).toFixed(2)
        enabled: root.live
        onMoved: value => {
            root.pendingTrigger = value;
            root.edited = true;
        }
    }

    SettingRow {
        label: I18n.t("switches.rtEnable")
        description: I18n.t("switches.rtEnable.desc")

        CsSwitch {
            checked: root.rtEnabled
            enabled: root.live
            onToggled: value => {
                root.rtEnabled = value;
                root.edited = true;
            }
        }
    }

    SettingRow {
        label: I18n.t("switches.rtWhole")
        description: I18n.t("switches.rtWhole.desc")

        CsSwitch {
            checked: root.rtWhole
            enabled: root.live && root.rtEnabled
            onToggled: value => {
                root.rtWhole = value;
                root.edited = true;
            }
        }
    }

    SliderRow {
        label: I18n.t("switches.rtPress")
        description: I18n.t("switches.rtPress.desc")
        stops: [0.01, 2.5]
        integerStops: false
        value: root.rtPress
        valueText: Number(value).toFixed(2)
        enabled: root.live && root.rtEnabled
        onMoved: value => {
            root.rtPress = value;
            root.edited = true;
        }
    }

    SliderRow {
        label: I18n.t("switches.rtRelease")
        description: I18n.t("switches.rtRelease.desc")
        stops: [0.01, 2.5]
        integerStops: false
        value: root.rtRelease
        valueText: Number(value).toFixed(2)
        enabled: root.live && root.rtEnabled
        onMoved: value => {
            root.rtRelease = value;
            root.edited = true;
        }
    }

    SettingRow {
        label: I18n.t("switches.rampage")
        description: I18n.t("switches.rampage.desc")
        last: true

        CsSwitch {
            checked: root.rtRampage
            enabled: root.live && root.rtEnabled
            onToggled: value => {
                root.rtRampage = value;
                root.edited = true;
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        spacing: Tokens.spacing.medium

        CsButton {
            text: I18n.t("switches.apply", root.applyCount)
            primary: true
            enabled: root.live && root.applyCount > 0 && root.dirty
            onClicked: root.applyRt()
        }

        Text {
            Layout.fillWidth: true
            text: root.requestError !== "" ? root.requestError
                : root.applied && !root.dirty ? I18n.t("switches.applied", root.applyCount)
                : I18n.t("switches.applyHint")
            color: root.requestError !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }
    }

    SectionHeader {
        text: I18n.t("switches.deadzoneTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    Text {
        Layout.fillWidth: true
        text: I18n.t("switches.deadzoneHint")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SliderRow {
        id: topSlider

        label: I18n.t("switches.deadzoneTop")
        description: I18n.t("switches.deadzoneTop.desc")
        first: true
        stops: [0, 1]
        integerStops: false
        value: root.game.topDeadzone ?? 0
        valueText: `${Math.round(value * 100)}`
        enabled: root.live
        onMoved: value => {
            root.pendingTop = value;
            topTimer.restart();
        }
    }

    SliderRow {
        id: bottomSlider

        label: I18n.t("switches.deadzoneBottom")
        description: I18n.t("switches.deadzoneBottom.desc")
        last: true
        stops: [0, 1]
        integerStops: false
        value: root.game.bottomDeadzone ?? 0
        valueText: `${Math.round(value * 100)}`
        enabled: root.live
        onMoved: value => {
            root.pendingBottom = value;
            bottomTimer.restart();
        }
    }

    SectionHeader {
        text: I18n.t("switches.calibrationTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    Text {
        Layout.fillWidth: true
        text: I18n.t("switches.calibrationHint")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SettingRow {
        label: root.calibrating ? I18n.t("switches.calibration.progress", root.calibrationDone, root.calibrationTotal)
                                : root.simulating ? I18n.t("switches.calibration.testing") : I18n.t("switches.calibration")
        description: I18n.t("switches.calibration.desc")
        first: true
        last: true

        RowLayout {
            spacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.preferredWidth: 320
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    CsProgressBar {
                        Layout.fillWidth: true
                        value: root.calibrationTotal > 0 ? Math.min(1, root.travelMax / 3.4) : 0
                    }

                    Text {
                        text: `${root.travelMax.toFixed(2)} ${I18n.t("unit.mm")}`
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }
                }

                Text {
                    visible: root.calibrating
                    Layout.fillWidth: true
                    text: I18n.t("switches.calibration.counts", root.calibrationInProgress, root.calibrationWaiting, root.calibrationSamples)
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            CsButton {
                text: root.calibrating ? I18n.t("switches.calibration.stop") : I18n.t("switches.calibration.start")
                primary: !root.calibrating
                tonal: root.calibrating
                enabled: root.live
                onClicked: root.toggleCalibration()
            }

            CsButton {
                text: root.simulating ? I18n.t("switches.calibration.simStop") : I18n.t("switches.calibration.simStart")
                tonal: true
                enabled: root.live
                onClicked: root.toggleSimulation()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.large
        implicitHeight: note.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        RowLayout {
            id: note

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            CsIcon {
                text: "science"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: root.calibrationError !== "" ? `${I18n.t("switches.calibration.failed")}: ${root.calibrationError}`
                                                   : root.simulating ? I18n.t("switches.calibration.simHint")
                                                                     : root.calibrating ? I18n.t("switches.calibration.press")
                                                                                        : I18n.t("switches.calibration.warning")
                color: root.calibrationError !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
