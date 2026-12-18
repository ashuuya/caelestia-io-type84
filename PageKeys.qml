// SPDX-License-Identifier: GPL-3.0-or-later
//
// Keys page: the deck selection, the physical slot and the current assignment.
// Edits keyboard, media, mouse, function and macro bindings through keys.set.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/assign.js" as Assign
import "js/design.js" as Design

PageScroll {
    id: root

    property var selection: []
    property bool fnLayer: false
    property var bindings: []
    property var defaults: []
    property var macros: []
    property bool loading: false
    property int keyHid: 4
    property int modMask: 0
    property string mediaValue: ""
    property string mouseValue: ""
    property string funcValue: ""
    property string macroValue: ""
    property string message: ""

    readonly property var first: root.selection.length === 1 ? Keymap.bySlot[root.selection[0]] : null
    readonly property var binding: root.first && root.bindings[root.first.slot] ? root.bindings[root.first.slot] : null
    readonly property string dash: I18n.t("common.notAvailable")
    readonly property bool hasSelection: root.selection.length > 0

    readonly property var deckSubLabels: {
        const out = {};
        if (root.bindings.length === 0)
            return out;
        for (let i = 0; i < Keymap.all.length; ++i) {
            const key = Keymap.all[i];
            if (root.fnLayer && key.fn) {
                out[key.slot] = I18n.t("keys.locked");
                continue;
            }
            if (root.isFactory(root.bindings[key.slot], key))
                continue;
            const short = Assign.badge(root.bindings[key.slot], I18n.language);
            if (short !== "")
                out[key.slot] = short;
        }
        return out;
    }

    readonly property var deckSubTones: {
        const out = {};
        for (let i = 0; i < Keymap.all.length; ++i) {
            const key = Keymap.all[i];
            if (root.fnLayer && key.fn)
                out[key.slot] = "muted";
            else if (!root.isFactory(root.bindings[key.slot], key))
                out[key.slot] = "remap";
        }
        return out;
    }

    readonly property var hidOptions: {
        return Assign.hidOptions(I18n.language);
    }
    readonly property var consumerOptions: Assign.consumerOptions(I18n.language)
    readonly property var mouseOptions: Assign.mouseOptions(I18n.language)
    readonly property var funcOptions: Assign.funcOptions(I18n.language)
    readonly property var macroOptions: {
        const options = [];
        for (const macro of root.macros) {
            if (macro.steps && macro.steps.length > 0)
                options.push({ value: String(macro.id), text: I18n.t("keys.binding.macro", macro.id + 1) });
        }
        return options;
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
        const hid = code => Assign.hidNames[code] || `HID ${code}`;
        if (binding[0] === 2) {
            if (binding[1] === 0 && binding[2] === 0)
                return I18n.t("keys.binding.disabled");
            const mods = Assign.modifierBits.filter(bit => binding[1] & bit.mask).map(bit => bit.label);
            const key = binding[2] === 0 ? "" : hid(binding[2]);
            if (key === "")
                return mods.join(" + ");
            return mods.length > 0 ? `${mods.join(" + ")} + ${key}` : key;
        }
        if (binding[0] === 3) {
            const usage = binding[1] | (binding[2] << 8);
            return I18n.t("keys.binding.media", Assign.consumerLabel(usage, I18n.language));
        }
        if (binding[0] === 1)
            return I18n.t("keys.binding.mouse", Assign.mouseLabel(binding[1], binding[2], I18n.language));
        if (binding[0] === 6) {
            const mode = binding[2] === 254 ? I18n.t("keys.binding.macroHeld")
                : binding[2] === 255 ? I18n.t("keys.binding.macroToggle")
                : I18n.t("keys.binding.macroRepeat", Math.max(1, binding[2]));
            return I18n.t("keys.binding.macroFull", binding[1] + 1, mode);
        }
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
        if (binding[0] === 13) {
            const id = (binding[1] << 16) | (binding[2] << 8) | binding[3];
            return I18n.t("keys.binding.func", Assign.funcLabel(id, I18n.language));
        }
        return I18n.t("keys.binding.special");
    }

    function syncFromBinding(): void {
        const b = root.binding;
        root.keyHid = 4;
        root.modMask = 0;
        root.mediaValue = "";
        root.mouseValue = "";
        root.funcValue = "";
        root.macroValue = "";
        if (!b)
            return;
        if (b[0] === 2) {
            root.keyHid = b[2];
            root.modMask = b[1];
        } else if (b[0] === 3) {
            root.mediaValue = String(b[1] | (b[2] << 8));
        } else if (b[0] === 1) {
            root.mouseValue = `${b[1]}:${b[2]}`;
        } else if (b[0] === 13) {
            root.funcValue = String((b[1] << 16) | (b[2] << 8) | b[3]);
        } else if (b[0] === 6) {
            root.macroValue = String(b[1]);
        }
    }

    function toggleMod(mask): void {
        root.modMask = root.modMask & mask ? root.modMask & ~mask : root.modMask | mask;
    }

    function isFactory(binding, key): bool {
        if (Assign.isDefault(binding))
            return true;
        const factory = root.defaults[key.slot];
        if (factory)
            return binding[0] === factory[0] && binding[1] === factory[1] && binding[2] === factory[2] && binding[3] === factory[3];
        return binding[0] === 2 && binding[1] === 0 && binding[2] === key.hid;
    }

    function applyBinding(value): void {
        if (!root.hasSelection)
            return;
        if (root.bindings.length === 0) {
            root.load();
            return;
        }
        const bindings = root.bindings.slice();
        let changed = 0;
        for (let i = 0; i < root.selection.length; ++i) {
            const slot = root.selection[i];
            const key = Keymap.bySlot[slot];
            if (slot === 85)
                continue;
            if (root.fnLayer && key && key.fn)
                continue;
            bindings[slot] = value;
            ++changed;
        }
        if (changed === 0) {
            root.message = I18n.t("keys.protected");
            return;
        }
        root.message = "";
        DaemonClient.request("keys.set", { bindings: bindings, fn: root.fnLayer }, result => {
            if (result && result.bindings) {
                root.bindings = result.bindings;
                root.message = "";
            } else {
                root.message = DaemonClient.lastError || I18n.t("keys.failed");
            }
        });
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
        // Base factory matrix (0x1F) не отвечает на прошивке 1.15; заводские значения берём из Keymap.
        if (root.fnLayer) {
            DaemonClient.request("keys.default", { fn: true }, result => {
                if (result && result.bindings)
                    root.defaults = result.bindings;
            });
        } else {
            root.defaults = {};
        }
    }

    function assign(value): void {
        root.applyBinding(value);
    }

    onBindingChanged: root.syncFromBinding()
    Component.onCompleted: root.load()
    onFnLayerChanged: root.load()

    SectionHeader {
        text: I18n.t("keys.selectedTitle")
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

    Text {
        Layout.fillWidth: true
        visible: root.message !== ""
        text: root.message
        color: Colours.colours.error
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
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
        label: I18n.t("keys.assign.keyboard")
        description: root.first ? (root.binding ? root.describe(root.binding) : root.dash) : root.selection.length > 1 ? I18n.t("keys.multiple") : I18n.t("keys.assign.keyboard.desc")
        stacked: true

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                CsComboBox {
                    Layout.fillWidth: true
                    Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
                    options: root.hidOptions
                    value: String(root.keyHid)
                    enabled: root.hasSelection && !root.loading && DaemonClient.status.connected === true
                    onSelected: value => root.keyHid = Number(value)
                }

                CsButton {
                    text: I18n.t("keys.assign")
                    primary: true
                    enabled: root.hasSelection && !root.loading && DaemonClient.status.connected === true
                    onClicked: root.applyBinding(Assign.keyboardBinding(root.keyHid, root.modMask))
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("keys.modifiers")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    Repeater {
                        model: Assign.modifierBits

                        ModChip {
                            label: modelData.label
                            active: (root.modMask & modelData.mask) !== 0
                            onClicked: root.toggleMod(modelData.mask)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Item {
                    Layout.fillWidth: true
                }

                CsButton {
                    text: I18n.t("keys.binding.default")
                    tonal: true
                    enabled: root.hasSelection && DaemonClient.status.connected === true
                    onClicked: root.applyBinding([0, 0, 0, 0])
                }

                CsButton {
                    text: I18n.t("keys.disable")
                    tonal: true
                    enabled: root.hasSelection && DaemonClient.status.connected === true
                    onClicked: root.applyBinding(Assign.keyboardBinding(0, 0))
                }
            }
        }
    }

    SettingRow {
        label: I18n.t("keys.assign.media")
        description: I18n.t("keys.assign.media.desc")
        stacked: true

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
                options: root.consumerOptions
                placeholder: I18n.t("keys.choose")
                value: root.mediaValue
                enabled: root.hasSelection && DaemonClient.status.connected === true
                onSelected: value => root.mediaValue = value
            }

            CsButton {
                text: I18n.t("keys.assign")
                enabled: root.hasSelection && root.mediaValue !== "" && DaemonClient.status.connected === true
                onClicked: root.applyBinding(Assign.consumerBinding(Number(root.mediaValue)))
            }
        }
    }

    SettingRow {
        label: I18n.t("keys.assign.mouse")
        description: I18n.t("keys.assign.mouse.desc")
        stacked: true

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
                options: root.mouseOptions
                placeholder: I18n.t("keys.choose")
                value: root.mouseValue
                enabled: root.hasSelection && DaemonClient.status.connected === true
                onSelected: value => root.mouseValue = value
            }

            CsButton {
                text: I18n.t("keys.assign")
                enabled: root.hasSelection && root.mouseValue !== "" && DaemonClient.status.connected === true
                onClicked: {
                    const parts = root.mouseValue.split(":");
                    root.applyBinding(Assign.mouseBinding(Number(parts[0]), Number(parts[1])));
                }
            }
        }
    }

    SettingRow {
        label: I18n.t("keys.assign.func")
        description: I18n.t("keys.assign.func.desc")
        stacked: true

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
                options: root.funcOptions
                placeholder: I18n.t("keys.choose")
                value: root.funcValue
                enabled: root.hasSelection && DaemonClient.status.connected === true
                onSelected: value => root.funcValue = value
            }

            CsButton {
                text: I18n.t("keys.assign")
                enabled: root.hasSelection && root.funcValue !== "" && DaemonClient.status.connected === true
                onClicked: root.applyBinding(Assign.funcBinding(Number(root.funcValue)))
            }
        }
    }

    SettingRow {
        label: I18n.t("keys.assign.macro")
        description: root.macroOptions.length > 0 ? I18n.t("keys.assign.macro.desc") : I18n.t("keys.assign.macro.empty")
        stacked: true

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsComboBox {
                Layout.fillWidth: true
                Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
                options: root.macroOptions
                value: root.macroValue
                enabled: root.hasSelection && root.macroOptions.length > 0 && DaemonClient.status.connected === true
                onSelected: value => root.macroValue = value
            }

            CsButton {
                text: I18n.t("keys.assign")
                enabled: root.hasSelection && root.macroValue !== "" && DaemonClient.status.connected === true
                onClicked: root.applyBinding([6, Number(root.macroValue), 1, 0])
            }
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
            onToggled: value => AppSettings.fnLayer = value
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

    component ModChip: Rectangle {
        id: modChip

        required property var modelData

        property string label: ""
        property bool active: false
        signal clicked()

        implicitWidth: chipText.implicitWidth + Tokens.padding.large * 2
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2
        radius: stateLayer.pressed ? Tokens.rounding.large : Tokens.rounding.full
        color: modChip.active ? Colours.colours.secondaryContainer : Colours.layer(Colours.colours.surfaceContainerHigh, 1)
        border.width: modChip.active ? 0 : 1
        border.color: Colours.colours.outlineVariant
        activeFocusOnTab: modChip.enabled

        Accessible.role: Accessible.CheckBox
        Accessible.name: modChip.label
        Accessible.checkable: true
        Accessible.checked: modChip.active
        Accessible.focusable: true
        Accessible.onPressAction: modChip.clicked()
        onEnabledChanged: if (!modChip.enabled) modChip.focus = false

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                modChip.clicked();
                event.accepted = true;
            }
        }

        Behavior on radius {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        Text {
            id: chipText

            anchors.centerIn: parent
            text: modChip.label
            color: modChip.active ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
        }

        CsStateLayer {
            id: stateLayer

            anchors.fill: parent
            radius: modChip.radius
            shapeMorph: true
            onPressed: modChip.forceActiveFocus()
            onClicked: modChip.clicked()
        }
    }
}
