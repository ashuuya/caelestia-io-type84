// SPDX-License-Identifier: GPL-3.0-or-later
//
// Advanced page: dynamic keystroke (DKS) and special bindings — SOCD,
// Rapid Snap, tap-hold and toggle — written straight to the device.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

PageScroll {
    id: root

    property var selection: []
    property var dksEntries: []
    property var keyBindings: []
    property int action1Hid: 0
    property int action2Hid: 0
    property var stages: [["hold", "off", "off", "off"], ["off", "hold", "hold", "off"], ["off", "off", "off", "off"], ["off", "off", "off", "off"]]

    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property string dash: I18n.t("common.notAvailable")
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
    property string requestError: ""

    readonly property var specialKeyOptions: {
        const hids = [4, 7, 26, 22, 44, 224, 225, 226, 227, 228, 229, 230, 43, 40, 41, 80, 81, 82, 79, 30, 31, 32, 33];
        return hids.map(hid => {
            const key = Keymap.all.find(item => item.hid === hid);
            return { value: `key:${hid}`, text: key ? key.label : `HID ${hid}` };
        });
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
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: binding }, result => {
            if (result && result.bindings) {
                root.keyBindings = result.bindings;
                root.syncDks();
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
            root.assignBinding([9, root.specialHid1, root.specialHid2, Math.max(5, Math.min(250, Math.round(root.specialHoldMs / 10)))]);
        else if (root.specialType === 10)
            root.assignBinding([10, root.specialHid1, 0, 0]);
    }

    function clearSpecial(): void {
        root.assignBinding([0, 0, 0, 0]);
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
        DaemonClient.request("keys.set", { slot: a.slot, binding: first }, result => {
            if (!result || !result.bindings) {
                root.requestError = DaemonClient.lastError;
                return;
            }
            DaemonClient.request("keys.set", { slot: b.slot, binding: second }, answer => {
                if (!answer || !answer.bindings) {
                    root.requestError = DaemonClient.lastError;
                    return;
                }
                root.keyBindings = answer.bindings;
                root.syncDks();
            });
        });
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
