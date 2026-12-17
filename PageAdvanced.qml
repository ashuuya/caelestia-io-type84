// SPDX-License-Identifier: GPL-3.0-or-later
//
// Advanced page: dynamic keystroke (DKS) and special bindings — SOCD,
// Rapid Snap, tap-hold and toggle — written straight to the device.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/assign.js" as Assign

PageScroll {
    id: root

    property var selection: []
    property var dksEntries: []
    property var keyBindings: []
    property int action1Hid: 0
    property int action2Hid: 0
    property int action3Hid: 0
    property int action4Hid: 0
    property real dksMake1: 0.8
    property real dksMake2: 2.6
    property real dksBreak1: 2.6
    property real dksBreak2: 0.8
    property var stages: [["hold", "off", "off", "off"], ["off", "hold", "hold", "off"], ["off", "off", "off", "off"], ["off", "off", "off", "off"]]

    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property string dash: I18n.t("common.notAvailable")
    readonly property int dksIndex: {
        if (!root.first)
            return -1;
        const binding = root.keyBindings[root.first.slot];
        if (binding && binding[0] === 8)
            return binding[1];
        const used = {};
        for (let slot = 0; slot < 128; ++slot) {
            const item = root.keyBindings[slot];
            if (item && item[0] === 8)
                used[item[1]] = true;
        }
        const preferred = root.first.slot % 64;
        if (!used[preferred])
            return preferred;
        for (let index = 0; index < 64; ++index) {
            if (!used[index])
                return index;
        }
        return -1;
    }
    readonly property var actionOptions: Object.keys(Assign.hidNames)
        .map(code => Number(code))
        .filter(code => code > 0)
        .sort((a, b) => a - b)
        .map(code => ({ value: `key:${code}`, text: Assign.hidNames[code] }))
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
        const values = [];
        for (let ms = 50; ms <= 1000; ms += 10)
            values.push(ms);
        const current = Math.round(root.specialHoldMs);
        if (values.indexOf(current) < 0 && current > 0)
            values.push(current);
        values.sort((a, b) => a - b);
        return values.map(ms => ({ value: String(ms), text: `${ms} ${I18n.t("unit.ms")}` }));
    }

    property int specialType: 0
    property int specialHid1: 0
    property int specialHid2: 0
    property int specialSocdMode: 1
    property int specialHoldMs: 200
    property string requestError: ""

    readonly property var specialKeyOptions: {
        const hids = Object.keys(Assign.hidNames).map(Number).filter(code => code > 0).sort((a, b) => a - b);
        return hids.map(hid => ({ value: `key:${hid}`, text: Assign.hidNames[hid] }));
    }
    readonly property var activeSpecials: {
        const out = [];
        const seen = {};
        for (let slot = 0; slot < 128; ++slot) {
            const b = root.keyBindings[slot];
            if (!b || [11, 12, 8, 9, 10].indexOf(b[0]) < 0)
                continue;
            if (b[0] === 11 || b[0] === 12) {
                const signature = `${b[0]}:${b[2]}:${b[3]}`;
                if (seen[signature])
                    continue;
                seen[signature] = true;
            }
            const key = Keymap.bySlot[slot];
            out.push({ slot: slot, label: key ? key.label : String(slot), binding: b });
        }
        return out;
    }

    function defaultStages(): var {
        return [["hold", "off", "off", "off"], ["off", "hold", "hold", "off"], ["off", "off", "off", "off"], ["off", "off", "off", "off"]];
    }

    function loadDks(): void {
        DaemonClient.request("keys.get", { fn: false }, result => {
            if (!root)
                return;
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            }
        });
        DaemonClient.request("dks.get", {}, result => {
            if (!root)
                return;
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
            root.action3Hid = 0;
            root.action4Hid = 0;
            root.dksMake1 = 0.8;
            root.dksMake2 = 2.6;
            root.dksBreak1 = 2.6;
            root.dksBreak2 = 0.8;
            root.stages = root.defaultStages();
            return;
        }
        root.action1Hid = entry.actions[0] || 0;
        root.action2Hid = entry.actions[1] || 0;
        root.action3Hid = entry.actions[2] || 0;
        root.action4Hid = entry.actions[3] || 0;
        root.dksMake1 = entry.make1 ?? 0.8;
        root.dksMake2 = entry.make2 ?? 2.6;
        root.dksBreak1 = entry.break1 ?? 2.6;
        root.dksBreak2 = entry.break2 ?? 0.8;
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
        if (root.dksIndex < 0) {
            root.requestError = I18n.t("adv.dksNoSlot");
            return;
        }
        root.requestError = "";
        const entry = {
            make1: root.dksMake1,
            make2: root.dksMake2,
            break1: root.dksBreak1,
            break2: root.dksBreak2,
            actions: [root.action1Hid, root.action2Hid, root.action3Hid, root.action4Hid],
            stages: root.stages
        };
        DaemonClient.request("dks.set", { slot: root.dksIndex, entry: entry }, result => {
            if (!result || !result.entries) {
                root.requestError = DaemonClient.lastError;
                return;
            }
            root.dksEntries = result.entries;
            DaemonClient.request("keys.set", { slot: root.first.slot, binding: [8, root.dksIndex, 0, 0] }, answer => {
                if (answer && answer.bindings) {
                    root.keyBindings = answer.bindings;
                    root.syncDks();
                } else {
                    root.requestError = DaemonClient.lastError;
                }
            });
        });
    }

    function clearDks(): void {
        if (!root.first)
            return;
        root.requestError = "";
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: [0, 0, 0, 0] }, answer => {
            if (answer && answer.bindings) {
                root.keyBindings = answer.bindings;
                root.syncDks();
            } else {
                root.requestError = DaemonClient.lastError;
            }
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

    function assignBinding(binding): void {
        if (!root.first)
            return;
        root.requestError = "";
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: binding }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            } else {
                root.requestError = DaemonClient.lastError;
            }
        });
    }

    function assignSpecial(): void {
        if (!root.first || !root.specialHid1)
            return;
        if (root.specialType === 11)
            root.assignBinding([11, root.specialSocdMode, root.specialHid1, root.specialHid2]);
        else if (root.specialType === 12)
            root.assignBinding([12, 0, root.specialHid1, root.specialHid2]);
        else if (root.specialType === 9)
            root.assignBinding([9, root.specialHid1, root.specialHid2, Math.max(5, Math.min(100, Math.round(root.specialHoldMs / 10)))]);
        else if (root.specialType === 10)
            root.assignBinding([10, root.specialHid1, 0, 0]);
    }

    function clearSpecialAt(slot): void {
        const current = root.keyBindings[slot];
        if (!current)
            return;
        root.requestError = "";
        const bindings = root.keyBindings.slice();
        if (current[0] === 11 || current[0] === 12) {
            for (let index = 0; index < bindings.length; ++index) {
                const other = bindings[index];
                if (other && other[0] === current[0] && other[2] === current[2] && other[3] === current[3])
                    bindings[index] = [0, 0, 0, 0];
            }
        } else {
            bindings[slot] = [0, 0, 0, 0];
        }
        DaemonClient.request("keys.set", { bindings: bindings, fn: false }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            } else {
                root.requestError = DaemonClient.lastError;
            }
        });
    }

    function clearSpecial(): void {
        if (!root.first)
            return;
        root.clearSpecialAt(root.first.slot);
    }

    // SOCD and Rapid Snap link a pair: both keys point at each other.
    function linkPair(type): void {
        if (root.selection.length !== 2)
            return;
        const a = Keymap.bySlot[root.selection[0]];
        const b = Keymap.bySlot[root.selection[1]];
        if (!a || !b)
            return;
        root.requestError = "";
        const first = type === 11 ? [11, root.specialSocdMode, b.hid, a.hid] : [12, 0, b.hid, a.hid];
        const second = type === 11 ? [11, root.specialSocdMode, a.hid, b.hid] : [12, 0, a.hid, b.hid];
        const bindings = root.keyBindings.length >= 128 ? root.keyBindings.slice() : null;
        if (!bindings) {
            root.requestError = I18n.t("keys.failed");
            return;
        }
        bindings[a.slot] = first;
        bindings[b.slot] = second;
        DaemonClient.request("keys.set", { bindings: bindings, fn: false }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
            } else {
                root.requestError = DaemonClient.lastError;
            }
        });
    }

    function describeSpecial(binding): string {
        if (!binding)
            return "";
        const hid = code => Assign.hidNames[code] || `HID ${code}`;
        if (binding[0] === 8)
            return I18n.t("keys.binding.dks", binding[1] + 1);
        if (binding[0] === 9)
            return I18n.t("keys.binding.mt", hid(binding[1]), hid(binding[2]), binding[3] * 10);
        if (binding[0] === 10)
            return I18n.t("keys.binding.tgl", hid(binding[1]));
        if (binding[0] === 11)
            return I18n.t("keys.binding.socd", binding[1], hid(binding[2]), hid(binding[3]));
        if (binding[0] === 12)
            return I18n.t("keys.binding.rs", hid(binding[2]), hid(binding[3]));
        return "";
    }

    Component.onCompleted: root.loadDks()
    onFirstChanged: root.syncDks()

    SectionHeader {
        text: I18n.t("adv.dksTitle")
        first: true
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

    SettingRow {
        label: I18n.t("adv.dksAction3")
        description: I18n.t("adv.dksAction3.desc")

        CsComboBox {
            options: root.actionOptions
            value: root.action3Hid ? `key:${root.action3Hid}` : ""
            placeholder: root.dash
            enabled: root.live && root.first !== null
            onSelected: value => root.action3Hid = Number(value.slice(4))
        }
    }

    SettingRow {
        label: I18n.t("adv.dksAction4")
        description: I18n.t("adv.dksAction4.desc")
        last: true

        CsComboBox {
            options: root.actionOptions
            value: root.action4Hid ? `key:${root.action4Hid}` : ""
            placeholder: root.dash
            enabled: root.live && root.first !== null
            onSelected: value => root.action4Hid = Number(value.slice(4))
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

            readonly property real labelWidth: Tokens.font.body.medium.pointSize * 9
            readonly property real actionWidth: Math.max(0, (width - labelWidth - spacing * 4) / 4)

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.preferredWidth: stageColumn.labelWidth
                    Layout.maximumWidth: stageColumn.labelWidth
                    text: I18n.t("adv.dksStage")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.preferredWidth: stageColumn.actionWidth
                    Layout.maximumWidth: stageColumn.actionWidth
                    text: I18n.t("adv.dksAction1")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.preferredWidth: stageColumn.actionWidth
                    Layout.maximumWidth: stageColumn.actionWidth
                    text: I18n.t("adv.dksAction2")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.preferredWidth: stageColumn.actionWidth
                    Layout.maximumWidth: stageColumn.actionWidth
                    text: I18n.t("adv.dksAction3")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Text {
                    Layout.preferredWidth: stageColumn.actionWidth
                    Layout.maximumWidth: stageColumn.actionWidth
                    text: I18n.t("adv.dksAction4")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }

            Repeater {
                model: 4

                RowLayout {
                    id: stageRow

                    required property int index

                    Layout.fillWidth: true

                    Text {
                        Layout.preferredWidth: stageColumn.labelWidth
                        Layout.maximumWidth: stageColumn.labelWidth
                        text: root.stageLabels[stageRow.index]
                        color: Colours.colours.onSurface
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    CsComboBox {
                        Layout.preferredWidth: stageColumn.actionWidth
                        Layout.maximumWidth: stageColumn.actionWidth
                        options: root.stageOptions
                        value: root.stages[stageRow.index][0]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(stageRow.index, 0, value)
                    }

                    CsComboBox {
                        Layout.preferredWidth: stageColumn.actionWidth
                        Layout.maximumWidth: stageColumn.actionWidth
                        options: root.stageOptions
                        value: root.stages[stageRow.index][1]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(stageRow.index, 1, value)
                    }

                    CsComboBox {
                        Layout.preferredWidth: stageColumn.actionWidth
                        Layout.maximumWidth: stageColumn.actionWidth
                        options: root.stageOptions
                        value: root.stages[stageRow.index][2]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(stageRow.index, 2, value)
                    }

                    CsComboBox {
                        Layout.preferredWidth: stageColumn.actionWidth
                        Layout.maximumWidth: stageColumn.actionWidth
                        options: root.stageOptions
                        value: root.stages[stageRow.index][3]
                        enabled: root.live && root.first !== null
                        onSelected: value => root.setStage(stageRow.index, 3, value)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small

                CsButton {
                    text: I18n.t("adv.dksAssign")
                    primary: true
                    enabled: root.live && root.first !== null && root.action1Hid !== 0 && root.dksIndex >= 0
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
        last: root.specialType === 0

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
        last: root.specialType !== 9 && root.specialType !== 11 && root.specialType !== 12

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
        last: root.specialType === 12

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
        last: true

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
        last: true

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

    SectionHeader {
        text: I18n.t("adv.pairTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: pairColumn.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        ColumnLayout {
            id: pairColumn

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: I18n.t("adv.pairHint", root.selection.length)
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }

            CsComboBox {
                Layout.fillWidth: true
                visible: root.selection.length === 2
                options: root.socdModeOptions
                value: String(root.specialSocdMode)
                enabled: root.live
                onSelected: value => root.specialSocdMode = Number(value)
            }

            RowLayout {
                Layout.fillWidth: true

                CsButton {
                    text: I18n.t("adv.pairSocd")
                    primary: true
                    enabled: root.live && root.selection.length === 2
                    onClicked: root.linkPair(11)
                }

                CsButton {
                    text: I18n.t("adv.pairSnap")
                    tonal: true
                    enabled: root.live && root.selection.length === 2
                    onClicked: root.linkPair(12)
                }
            }
        }
    }

    SectionHeader {
        text: I18n.t("adv.activeTitle")
        Layout.topMargin: Tokens.spacing.large
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: activeColumn.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        ColumnLayout {
            id: activeColumn

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                visible: root.activeSpecials.length === 0
                text: I18n.t("adv.activeEmpty")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.activeSpecials

                RowLayout {
                    id: activeRow

                    required property var modelData

                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Text {
                        Layout.fillWidth: true
                        text: `${activeRow.modelData.label} — ${root.describeSpecial(activeRow.modelData.binding)}`
                        color: Colours.colours.onSurface
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    CsButton {
                        text: I18n.t("adv.activeClear")
                        flat: true
                        onClicked: root.clearSpecialAt(activeRow.modelData.slot)
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.medium
        text: root.requestError
        visible: root.requestError !== ""
        color: Colours.colours.error
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }
}
