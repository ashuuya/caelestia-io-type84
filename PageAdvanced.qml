// SPDX-License-Identifier: GPL-3.0-or-later
//
// Advanced page: dead zones, stability, key delay and special bindings are
// written straight to the device. Calibration V2 starts and stops explicitly.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

PageScroll {
    id: root

    property var selection: []
    property var rtEntries: []
    property bool rtLoading: false
    property var dksEntries: []
    property var keyBindings: []
    property int action1Hid: 0
    property int action2Hid: 0
    property var stages: [["hold", "off", "off", "off"], ["off", "hold", "hold", "off"], ["off", "off", "off", "off"], ["off", "off", "off", "off"]]

    readonly property var game: DaemonClient.status.game || ({})
    readonly property var device: DaemonClient.status.device || ({})
    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property var axis: root.first && root.rtEntries[root.first.slot] ? root.rtEntries[root.first.slot] : null
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property var calibration: DaemonClient.calibration || ({ active: false })
    readonly property bool calibrating: root.calibration.active === true
    readonly property bool simulating: root.calibration.simulation === true
    readonly property int calibrationDone: root.calibration.done || 0
    readonly property int calibrationTotal: root.calibration.total || 0
    readonly property int calibrationInProgress: root.calibration.inProgress || 0
    readonly property int calibrationWaiting: root.calibration.waiting || 0
    readonly property int calibrationSamples: root.calibration.samples || 0
    property string requestError: ""
    readonly property string calibrationError: root.calibration.error || root.requestError
    readonly property string dash: I18n.t("common.notAvailable")
    readonly property var zoneStops: [0, 1]
    readonly property int dksIndex: {
        const binding = root.first ? root.keyBindings[root.first.slot] : null;
        return binding && binding[0] === 8 ? binding[1] : root.first ? root.first.slot % 64 : 0;
    }
    readonly property var actionOptions: Keymap.all.map(key => ({ value: `key:${key.hid}`, text: key.label }))
    readonly property var stageOptions: [
        { value: "off", text: I18n.t("adv.dksOff") },
        { value: "tap", text: I18n.t("adv.dksTap") },
        { value: "hold", text: I18n.t("adv.dksHold") }
    ]
    readonly property var stageLabels: [
        I18n.t("adv.dksStage1"), I18n.t("adv.dksStage2"),
        I18n.t("adv.dksStage3"), I18n.t("adv.dksStage4")
    ]

    readonly property var specialTypeOptions: {
        I18n.language;
        return [
            { value: "0", text: I18n.t("adv.specialNone") },
            { value: "11", text: "SOCD" },
            { value: "12", text: "Rapid Snap" },
            { value: "9", text: "Tap-hold" },
            { value: "10", text: "Toggle" }
        ];
    }

    readonly property var socdModeOptions: [
        { value: "1", text: I18n.t("adv.specialSocdLast") },
        { value: "2", text: I18n.t("adv.specialSocdKey1") },
        { value: "3", text: I18n.t("adv.specialSocdKey2") },
        { value: "4", text: I18n.t("adv.specialSocdNeutral") }
    ]

    readonly property var specialHoldOptions: {
        I18n.language;
        return [100, 200, 300, 400, 500, 600, 700, 800, 900, 1000].map(ms => ({ value: String(ms), text: `${ms} ${I18n.t("unit.ms")}` }));
    }

    property int specialType: 0
    property int specialHid1: 0
    property int specialHid2: 0
    property int specialSocdMode: 1
    property int specialHoldMs: 200

    readonly property var specialKeyOptions: {
        const hids = [4, 7, 26, 22, 44, 224, 225, 226, 227, 228, 229, 230, 43, 40, 41, 80, 81, 82, 79, 30, 31, 32, 33];
        return hids.map(hid => {
            const key = Keymap.all.find(item => item.hid === hid);
            return { value: `key:${hid}`, text: key ? key.label : `HID ${hid}` };
        });
    }

    property real pendingTop: 0
    property real pendingBottom: 0
    property real pendingTrigger: 0
    property real pendingPressRt: 0
    property real pendingReleaseRt: 0

    function percent(value) {
        return value === undefined ? root.dash : `${Math.round(value * 100)} ${I18n.t("unit.percent")}`;
    }

    function loadRt(): void {
        root.rtLoading = true;
        DaemonClient.request("rt.get", {}, result => {
            root.rtLoading = false;
            if (result && result.entries)
                root.rtEntries = result.entries;
        });
    }

    function writeRt(patch, control, previous): void {
        if (!root.first)
            return;
        const request = { slot: root.first.slot };
        for (const key in patch)
            request[key] = patch[key];
        DaemonClient.request("rt.set", request, result => {
            if (result && result.entries)
                root.rtEntries = result.entries;
            else if (control) {
                if (control.checked !== undefined)
                    control.checked = previous;
                else
                    control.value = previous;
            }
        });
    }

    function defaultStages(): var {
        return [["hold", "off", "off", "off"], ["off", "hold", "hold", "off"], ["off", "off", "off", "off"], ["off", "off", "off", "off"]];
    }

    function loadDks(): void {
        DaemonClient.request("keys.get", { fn: false }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            }
        });
        DaemonClient.request("dks.get", {}, result => {
            if (result && result.entries) {
                root.dksEntries = result.entries;
                root.syncDks();
            }
        });
    }

    function syncDks(): void {
        root.syncSpecial();
        if (!root.first)
            return;
        const binding = root.keyBindings[root.first.slot];
        const entry = binding && binding[0] === 8 ? root.dksEntries[binding[1]] : null;
        if (!entry) {
            root.action1Hid = 0;
            root.action2Hid = 0;
            root.stages = root.defaultStages();
            return;
        }
        root.action1Hid = entry.actions[0] || 0;
        root.action2Hid = entry.actions[1] || 0;
        root.stages = entry.stages.map(row => row.slice());
    }

    function setStage(stage, action, value): void {
        const copy = root.stages.map(row => row.slice());
        copy[stage][action] = value;
        root.stages = copy;
    }

    function assignDks(): void {
        if (!root.first || !root.action1Hid)
            return;
        const entry = {
            make1: 0.8,
            make2: 2.6,
            break1: 2.6,
            break2: 0.8,
            actions: [root.action1Hid, root.action2Hid, 0, 0],
            stages: root.stages
        };
        DaemonClient.request("dks.set", { slot: root.dksIndex, entry: entry }, result => {
            if (!result || !result.entries)
                return;
            root.dksEntries = result.entries;
            DaemonClient.request("keys.set", { slot: root.first.slot, binding: [8, root.dksIndex, 0, 0] }, answer => {
                if (answer && answer.bindings) {
                    root.keyBindings = answer.bindings;
                    root.syncDks();
                }
            });
        });
    }

    function clearDks(): void {
        if (!root.first)
            return;
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: [0, 0, 0, 0] }, answer => {
            if (answer && answer.bindings) {
                root.keyBindings = answer.bindings;
                root.syncDks();
            }
        });
    }

    function writeZone(name, value, control): void {
        const patch = {};
        patch[name] = value;
        DaemonClient.request("game.set", patch, result => {
            if (!result)
                control.value = root.game[name];
        });
    }

    function syncSpecial(): void {
        if (!root.first) {
            root.specialType = 0;
            return;
        }
        const binding = root.keyBindings[root.first.slot];
        if (!binding) {
            root.specialType = 0;
            return;
        }
        if (binding[0] === 11) {
            root.specialType = 11;
            root.specialSocdMode = binding[1];
            root.specialHid1 = binding[2];
            root.specialHid2 = binding[3];
        } else if (binding[0] === 12) {
            root.specialType = 12;
            root.specialHid1 = binding[2];
            root.specialHid2 = binding[3];
        } else if (binding[0] === 9) {
            root.specialType = 9;
            root.specialHid1 = binding[1];
            root.specialHid2 = binding[2];
            root.specialHoldMs = binding[3] > 0 ? binding[3] * 10 : 200;
        } else if (binding[0] === 10) {
            root.specialType = 10;
            root.specialHid1 = binding[1];
        } else {
            root.specialType = 0;
        }
    }

    function assignSpecial(): void {
        if (!root.first || !root.specialHid1)
            return;
        let binding = [0, 0, 0, 0];
        if (root.specialType === 11) {
            binding = [11, root.specialSocdMode, root.specialHid1, root.specialHid2];
        } else if (root.specialType === 12) {
            binding = [12, 0, root.specialHid1, root.specialHid2];
        } else if (root.specialType === 9) {
            const ticks = Math.max(5, Math.min(250, Math.round(root.specialHoldMs / 10)));
            binding = [9, root.specialHid1, root.specialHid2, ticks];
        } else if (root.specialType === 10) {
            binding = [10, root.specialHid1, 0, 0];
        } else {
            return;
        }
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: binding }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            }
        });
    }

    function clearSpecial(): void {
        if (!root.first)
            return;
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: [0, 0, 0, 0] }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            }
        });
    }

    function toggleCalibration(): void {
        if (!root.live)
            return;
        root.requestError = "";
        const method = root.calibrating ? "calibration.cancel" : "calibration.start";
        DaemonClient.request(method, {}, result => {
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

        interval: 250
        onTriggered: root.writeZone("topDeadzone", root.pendingTop, topSlider)
    }

    Timer {
        id: bottomTimer

        interval: 250
        onTriggered: root.writeZone("bottomDeadzone", root.pendingBottom, bottomSlider)
    }

    Timer {
        id: triggerTimer

        interval: 250
        onTriggered: root.writeRt({ trigger: root.pendingTrigger })
    }

    Timer {
        id: pressTimer

        interval: 250
        onTriggered: root.writeRt({ pressRt: root.pendingPressRt })
    }

    Timer {
        id: releaseTimer

        interval: 250
        onTriggered: root.writeRt({ releaseRt: root.pendingReleaseRt })
    }

    Component.onCompleted: {
        root.loadRt();
        root.loadDks();
    }

    onFirstChanged: root.syncDks()

    SectionHeader {
        text: I18n.t("adv.title")
        first: true
    }

    SettingRow {
        label: I18n.t("adv.topDeadzone")
        description: I18n.t("adv.topDeadzone.desc")
        first: true

        CsSlider {
            id: topSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: root.zoneStops
            value: root.game.topDeadzone ?? 0
            integerStops: false
            valueText: `${Math.round(value * 100)}`
            enabled: root.live
            onMoved: value => {
                root.pendingTop = value;
                topTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.bottomDeadzone")
        description: I18n.t("adv.bottomDeadzone.desc")

        CsSlider {
            id: bottomSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: root.zoneStops
            value: root.game.bottomDeadzone ?? 0
            integerStops: false
            valueText: `${Math.round(value * 100)}`
            enabled: root.live
            onMoved: value => {
                root.pendingBottom = value;
                bottomTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.stability")
        description: I18n.t("adv.stability.desc")

        CsSwitch {
            id: stabilitySwitch

            checked: root.game.stability !== undefined && root.game.stability !== 0
            enabled: root.live
            onToggled: {
                const previous = !checked;
                DaemonClient.request("game.set", { stability: checked }, result => {
                    if (!result)
                        stabilitySwitch.checked = previous;
                });
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.keyDelay")
        description: I18n.t("adv.keyDelay.desc")

        CsComboBox {
            id: delayBox

            options: Array.from({ length: 21 }, (_, ms) => ({ value: String(ms), text: `${ms} ${I18n.t("unit.ms")}` }))
            value: String(root.game.keyDelay ?? "")
            enabled: root.live
            onSelected: value => {
                const previous = String(root.game.keyDelay ?? "");
                DaemonClient.request("game.set", { keyDelay: Number(value) }, result => {
                    if (!result)
                        delayBox.value = previous;
                });
            }
        }
    }

    SectionHeader {
        text: I18n.t("adv.rtTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    SettingRow {
        label: I18n.t("adv.trigger")
        description: root.rtLoading ? I18n.t("keys.loading") : I18n.t("adv.trigger.desc")
        first: true

        CsSlider {
            id: triggerSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: [0, 4]
            integerStops: false
            value: root.axis ? root.axis.trigger : 0
            valueText: Number(value).toFixed(2)
            enabled: root.live && root.first !== null
            onMoved: value => {
                root.pendingTrigger = value;
                triggerTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.pressRt")
        description: I18n.t("adv.pressRt.desc")

        CsSlider {
            id: pressSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: [0, 4]
            integerStops: false
            value: root.axis ? root.axis.pressRt : 0
            valueText: Number(value).toFixed(2)
            enabled: root.live && root.first !== null
            onMoved: value => {
                root.pendingPressRt = value;
                pressTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.releaseRt")
        description: I18n.t("adv.releaseRt.desc")

        CsSlider {
            id: releaseSlider

            implicitWidth: Tokens.font.body.medium.pointSize * 14
            stops: [0, 4]
            integerStops: false
            value: root.axis ? root.axis.releaseRt : 0
            valueText: Number(value).toFixed(2)
            enabled: root.live && root.first !== null
            onMoved: value => {
                root.pendingReleaseRt = value;
                releaseTimer.restart();
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.wholeFast")
        description: I18n.t("adv.wholeFast.desc")

        CsSwitch {
            id: wholeFastSwitch

            checked: root.axis ? root.axis.wholeFast : false
            enabled: root.live && root.first !== null
            onToggled: {
                const previous = !checked;
                root.writeRt({ wholeFast: checked }, wholeFastSwitch, previous);
            }
        }
    }

    SettingRow {
        label: I18n.t("adv.rampage")
        description: I18n.t("adv.rampage.desc")
        last: true

        CsSwitch {
            id: rampageSwitch

            checked: root.axis ? root.axis.rampage : false
            enabled: root.live && root.first !== null
            onToggled: {
                const previous = !checked;
                root.writeRt({ rampage: checked }, rampageSwitch, previous);
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.medium
        text: root.first ? I18n.t("adv.rtNote") : I18n.t("adv.rtNoKey")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SectionHeader {
        text: I18n.t("adv.dksTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    SettingRow {
        label: I18n.t("adv.dksAction1")
        description: I18n.t("adv.dksAction1.desc")
        first: true

        CsComboBox {
            id: action1Box

            options: root.actionOptions
            value: root.action1Hid ? `key:${root.action1Hid}` : ""
            placeholder: root.dash
            enabled: root.live && root.first !== null
            onSelected: value => root.action1Hid = Number(value.slice(4))
        }
    }

    SettingRow {
        label: I18n.t("adv.dksAction2")
        description: I18n.t("adv.dksAction2.desc")

        CsComboBox {
            id: action2Box

            options: root.actionOptions
            value: root.action2Hid ? `key:${root.action2Hid}` : ""
            placeholder: root.dash
            enabled: root.live && root.first !== null
            onSelected: value => root.action2Hid = Number(value.slice(4))
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: stageColumn.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        ColumnLayout {
            id: stageColumn

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.preferredWidth: Tokens.font.body.medium.pointSize * 9
                    text: I18n.t("adv.dksStage")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("adv.dksAction1")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("adv.dksAction2")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }

            Repeater {
                model: 4

                RowLayout {
                    required property int index

                    Layout.fillWidth: true

                    Text {
                        Layout.preferredWidth: Tokens.font.body.medium.pointSize * 9
                        text: root.stageLabels[index]
                        color: Colours.colours.onSurface
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    CsComboBox {
                        Layout.fillWidth: true
                        options: root.stageOptions
                        value: root.stages[index][0]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(index, 0, value)
                    }

                    CsComboBox {
                        Layout.fillWidth: true
                        options: root.stageOptions
                        value: root.stages[index][1]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(index, 1, value)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small

                CsButton {
                    text: I18n.t("adv.dksAssign")
                    primary: true
                    enabled: root.live && root.first !== null && root.action1Hid !== 0
                    onClicked: root.assignDks()
                }

                CsButton {
                    text: I18n.t("adv.dksClear")
                    flat: true
                    enabled: root.live && root.first !== null
                    onClicked: root.clearDks()
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.medium
        text: root.first ? I18n.t("adv.dksNote") : I18n.t("adv.dksNoKey")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SectionHeader {
        text: I18n.t("adv.specialTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    SettingRow {
        label: I18n.t("adv.specialType")
        description: I18n.t("adv.specialType.desc")
        first: true

        CsSegmentedButtons {
            options: root.specialTypeOptions
            value: String(root.specialType)
            enabled: root.live && root.first !== null
            onSelected: value => root.specialType = Number(value)
        }
    }

    SettingRow {
        visible: root.specialType !== 0
        label: I18n.t("adv.specialKey1")
        description: I18n.t("adv.specialKey1.desc")

        CsComboBox {
            options: root.specialKeyOptions
            value: root.specialHid1 ? `key:${root.specialHid1}` : ""
            enabled: root.live
            onSelected: value => root.specialHid1 = Number(value.slice(4))
        }
    }

    SettingRow {
        visible: [9, 11, 12].indexOf(root.specialType) !== -1
        label: root.specialType === 9 ? I18n.t("adv.specialHoldKey") : I18n.t("adv.specialKey2")
        description: I18n.t("adv.specialKey2.desc")

        CsComboBox {
            options: root.specialKeyOptions
            value: root.specialHid2 ? `key:${root.specialHid2}` : ""
            enabled: root.live
            onSelected: value => root.specialHid2 = Number(value.slice(4))
        }
    }

    SettingRow {
        visible: root.specialType === 11
        label: I18n.t("adv.specialSocdMode")
        description: I18n.t("adv.specialSocdMode.desc")

        CsComboBox {
            options: root.socdModeOptions
            value: String(root.specialSocdMode)
            enabled: root.live
            onSelected: value => root.specialSocdMode = Number(value)
        }
    }

    SettingRow {
        visible: root.specialType === 9
        label: I18n.t("adv.specialHold")
        description: I18n.t("adv.specialHold.desc")

        CsComboBox {
            options: root.specialHoldOptions
            value: String(root.specialHoldMs)
            enabled: root.live
            onSelected: value => root.specialHoldMs = Number(value)
        }
    }

    Rectangle {
        visible: root.specialType !== 0
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        implicitHeight: buttons.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        RowLayout {
            id: buttons

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("adv.specialAssign")
                primary: true
                enabled: root.live && root.first !== null && root.specialHid1 !== 0 && (root.specialType === 10 || root.specialHid2 !== 0)
                onClicked: root.assignSpecial()
            }

            CsButton {
                text: I18n.t("adv.specialClear")
                tonal: true
                enabled: root.live && root.first !== null
                onClicked: root.clearSpecial()
            }

            Item {
                Layout.fillWidth: true
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.medium
        text: root.first ? I18n.t("adv.specialNote") : I18n.t("adv.specialNoKey")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    SettingRow {
        label: I18n.t("adv.axisInfo")
        description: I18n.t("perf.readOnlyNote")

        Text {
            text: root.device.axisInfo !== undefined ? String(root.device.axisInfo) : root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SettingRow {
        label: I18n.t("adv.rtPrecision")
        description: I18n.t("adv.unavailable")

        Text {
            text: root.device.rtPrecision !== undefined ? String(root.device.rtPrecision) : root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SettingRow {
        label: I18n.t("adv.calibration")
        description: root.calibrating ? I18n.t("adv.calibration.progress").arg(root.calibrationDone).arg(root.calibrationTotal) : I18n.t("adv.calibration.desc")
        last: true

        RowLayout {
            spacing: Tokens.spacing.medium

            ColumnLayout {
                visible: root.calibrating
                Layout.preferredWidth: 340
                spacing: Tokens.spacing.extraSmall

                CsProgressBar {
                    Layout.fillWidth: true
                    value: root.calibrationTotal > 0 ? root.calibrationDone / root.calibrationTotal : 0
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("adv.calibration.counts").arg(root.calibrationInProgress).arg(root.calibrationWaiting).arg(root.calibrationSamples)
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            CsButton {
                text: root.calibrating ? I18n.t("adv.calibration.stop") : I18n.t("adv.calibration.start")
                primary: !root.calibrating
                tonal: root.calibrating
                enabled: root.live
                onClicked: root.toggleCalibration()
            }

            CsButton {
                text: root.simulating ? I18n.t("adv.calibration.simStop") : I18n.t("adv.calibration.simStart")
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
                text: root.calibrationError !== "" ? `${I18n.t("adv.calibration.failed")}: ${root.calibrationError}`
                                                   : root.simulating ? I18n.t("adv.calibration.simHint")
                                                                     : root.calibrating ? I18n.t("adv.calibration.press")
                                                                                        : I18n.t("adv.calibration.warning")
                color: root.calibrationError !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
