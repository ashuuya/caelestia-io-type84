// SPDX-License-Identifier: GPL-3.0-or-later
//
// Keys page: the deck selection, the physical slot and the current assignment.
// Stage 2 edits keyboard-to-keyboard remaps and reset; other binding types are
// visible but stay untouched until their editors arrive.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

PageScroll {
    id: root

    property var selection: []
    property bool fnLayer: false
    property var bindings: []
    property var macros: []
    property bool loading: false

    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property var binding: root.first && root.bindings[root.first.slot] ? root.bindings[root.first.slot] : null
    readonly property string dash: I18n.t("common.notAvailable")

    readonly property var targetOptions: {
        I18n.language;
        const options = [{ value: "default", text: I18n.t("keys.binding.default") }];
        for (const macro of root.macros) {
            if (macro.steps && macro.steps.length > 0)
                options.push({ value: `macro:${macro.id}`, text: I18n.t("keys.binding.macro").arg(macro.id + 1) });
        }
        for (const key of Keymap.all)
            options.push({ value: `key:${key.hid}`, text: key.label });
        return options;
    }

    readonly property string currentTarget: {
        const b = root.binding;
        if (!b || (b[0] === 0 && b[1] === 0 && b[2] === 0 && b[3] === 0))
            return "default";
        if (b[0] === 2 && b[1] === 0) {
            const key = Keymap.all.find(item => item.hid === b[2]);
            return key ? `key:${b[2]}` : "";
        }
        if (b[0] === 6)
            return `macro:${b[1]}`;
        return "";
    }

    function pageName(code): string {
        if (code === 1)
            return I18n.t("keys.page.mouse");
        if (code === 2)
            return I18n.t("keys.page.keyboard");
        if (code === 3)
            return I18n.t("keys.page.consumer");
        if (code === 6)
            return I18n.t("keys.page.macro");
        if (code === 8)
            return I18n.t("keys.page.dks");
        if (code === 9)
            return I18n.t("keys.page.mt");
        if (code === 10)
            return I18n.t("keys.page.tgl");
        if (code === 11)
            return I18n.t("keys.page.socd");
        if (code === 12)
            return I18n.t("keys.page.rs");
        if (code === 13)
            return I18n.t("keys.page.func");
        return root.dash;
    }

    function describe(binding): string {
        if (!binding)
            return root.dash;
        if (binding[0] === 0 && binding[1] === 0 && binding[2] === 0 && binding[3] === 0)
            return I18n.t("keys.binding.default");
        if (binding[0] === 2 && binding[1] === 0) {
            const key = Keymap.all.find(item => item.hid === binding[2]);
            return key ? I18n.t("keys.binding.key", key.label) : `HID ${binding[2]}`;
        }
        if (binding[0] === 6)
            return I18n.t("keys.binding.macro").arg(binding[1] + 1);
        return I18n.t("keys.binding.special");
    }

    function load(): void {
        root.loading = true;
        DaemonClient.request("keys.get", { fn: root.fnLayer }, result => {
            root.loading = false;
            if (result && result.bindings)
                root.bindings = result.bindings;
        });
        DaemonClient.request("macro.get", {}, result => {
            if (result && result.macros)
                root.macros = result.macros;
        });
    }

    function assign(value): void {
        if (!root.first)
            return;
        let binding = [0, 0, 0, 0];
        if (value.startsWith("key:"))
            binding = [2, 0, Number(value.slice(4)), 0];
        else if (value.startsWith("macro:"))
            binding = [6, Number(value.slice(6)), 1, 0];
        DaemonClient.request("keys.set", { slot: root.first.slot, binding: binding, fn: root.fnLayer }, result => {
            if (result && result.bindings)
                root.bindings = result.bindings;
        });
    }

    Component.onCompleted: root.load()
    onFnLayerChanged: root.load()

    SectionHeader {
        text: I18n.t("keys.title")
        first: true
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: chips.height + Tokens.padding.medium * 2

        Rectangle {
            anchors.fill: parent
            radius: Tokens.rounding.extraLarge
            color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
        }

        Flow {
            id: chips

            x: Tokens.padding.medium
            y: Tokens.padding.medium
            width: parent.width - Tokens.padding.medium * 2
            height: childrenRect.height
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.selection

                Rectangle {
                    id: chip

                    required property var modelData

                    readonly property var key: Keymap.bySlot[chip.modelData]

                    width: label.implicitWidth + Tokens.padding.medium * 2
                    height: Math.max(Tokens.padding.extraLarge, label.implicitHeight + Tokens.padding.small * 2)
                    radius: Tokens.rounding.full
                    color: Colours.colours.secondaryContainer

                    Text {
                        id: label

                        anchors.centerIn: parent
                        text: chip.key ? chip.key.label : String(chip.modelData)
                        color: Colours.colours.onSecondaryContainer
                        font: Tokens.font.label.medium
                    }
                }
            }

            Text {
                visible: root.selection.length === 0
                text: I18n.t("keys.none")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }
    }

    SettingRow {
        label: I18n.t("keys.slot")
        description: I18n.t("keys.desc")
        first: true

        Text {
            text: root.first ? String(root.first.slot) : root.selection.length > 1 ? I18n.t("keys.multiple") : root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SettingRow {
        label: I18n.t("keys.hid")
        description: I18n.t("keys.hid.desc")

        Text {
            text: root.first ? String(root.first.hid) : root.selection.length > 1 ? I18n.t("keys.multiple") : root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SettingRow {
        label: I18n.t("keys.binding")
        description: root.loading ? I18n.t("keys.loading") : I18n.t("keys.binding.desc")

        CsComboBox {
            options: root.targetOptions
            value: root.first ? root.currentTarget : ""
            placeholder: root.first ? (root.binding ? root.describe(root.binding) : root.dash) : root.selection.length > 1 ? I18n.t("keys.multiple") : root.dash
            enabled: root.first !== null && !root.loading && DaemonClient.status.connected === true
            onSelected: value => root.assign(value)
        }
    }

    SettingRow {
        label: I18n.t("keys.fnLayer")
        description: I18n.t("keys.fnLayer.desc")
        last: true

        CsSwitch {
            id: fnSwitch

            checked: root.fnLayer
            enabled: DaemonClient.status.connected === true
            onToggled: AppSettings.fnLayer = checked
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
                text: "touch_app"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("keys.editorNote")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
