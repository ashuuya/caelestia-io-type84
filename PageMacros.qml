// SPDX-License-Identifier: GPL-3.0-or-later
//
// Macros page: 16 hardware macro slots, step recording in the focused window
// and explicit save. Steps are read and written through the daemon.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/hid.js" as Hid

PageScroll {
    id: root

    property var macros: []
    property int selected: 0
    property var steps: []
    property var selection: []
    property bool recording: false
    property bool dirty: false
    property bool loading: false
    property bool saving: false
    property string error: ""
    property string message: ""
    property real lastEventMs: 0
    property int addKeyIndex: 0
    property string delayText: "25"
    property int playbackMode: 0

    readonly property int recordedCount: root.macros.filter(item => item.steps && item.steps.length > 0).length
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property var keyOptions: {
        const seen = {};
        const list = [];
        for (const key of Keymap.all) {
            if (seen[key.hid])
                continue;
            seen[key.hid] = true;
            list.push({ value: String(list.length), text: key.label, hid: key.hid });
        }
        return list;
    }
    readonly property var playbackOptions: [
        { value: "0", text: I18n.t("macro.playback.once") },
        { value: "1", text: I18n.t("macro.playback.hold") },
        { value: "2", text: I18n.t("macro.playback.toggle") }
    ]
    readonly property int memoryUsed: {
        let used = 0;
        for (let i = 0; i < 16; ++i)
            used += sizeOf(i === root.selected ? root.steps : (root.macros[i] && root.macros[i].steps ? root.macros[i].steps : []));
        return used;
    }

    function sizeOf(list): int {
        return list && list.length > 0 ? 4 + list.length * 4 : 0;
    }

    function addClick(): void {
        const delay = Math.max(1, Math.min(5000, parseInt(root.delayText) || 25));
        const code = Number(root.keyOptions[root.addKeyIndex].hid);
        root.steps = root.steps.concat([{ code: code, press: true, mouse: false, delay: delay }, { code: code, press: false, mouse: false, delay: delay }]);
        root.dirty = true;
    }

    function bindToKey(): void {
        root.message = "";
        if (root.steps.length === 0) {
            root.message = I18n.t("macro.emptyStep");
            return;
        }
        const slots = root.selection.filter(slot => slot !== 85);
        if (slots.length === 0) {
            root.message = I18n.t("macro.noSelection");
            return;
        }
        const p2 = root.playbackMode === 1 ? 254 : root.playbackMode === 2 ? 255 : 1;
        const binding = [6, root.selected, p2, root.playbackMode];
        const fn = AppSettings.fnLayer === true;
        root.save(() => {
            let left = slots.length;
            let failed = false;
            for (const slot of slots)
                DaemonClient.request("keys.set", { slot: slot, binding: binding, fn: fn }, result => {
                    if (!result || !result.bindings)
                        failed = true;
                    if (--left === 0)
                        root.message = failed ? (DaemonClient.lastError || I18n.t("macro.failed"))
                                              : I18n.t("macro.bound", root.selected + 1);
                });
        });
    }

    function load(): void {
        root.loading = true;
        root.error = "";
        DaemonClient.request("macro.get", {}, result => {
            root.loading = false;
            if (result && result.macros) {
                root.macros = result.macros;
                const entry = result.macros[root.selected];
                root.steps = entry && entry.steps ? entry.steps.slice() : [];
                root.dirty = false;
            } else {
                root.error = DaemonClient.lastError !== "" ? DaemonClient.lastError : I18n.t("macro.failed");
            }
        });
    }

    function save(after): void {
        if (root.recording)
            root.recording = false;
        root.saving = true;
        root.error = "";
        const list = [];
        for (let i = 0; i < 16; ++i) {
            const entry = root.macros[i] || { id: i, steps: [] };
            list.push({ id: i, steps: i === root.selected ? root.steps : (entry.steps || []) });
        }
        DaemonClient.request("macro.set", { macros: list }, result => {
            root.saving = false;
            if (result && result.ok === true) {
                root.macros = root.macros.map((entry, i) => i === root.selected ? { id: i, steps: root.steps.slice() } : entry);
                root.dirty = false;
                if (after)
                    after();
            } else {
                root.error = DaemonClient.lastError !== "" ? DaemonClient.lastError : I18n.t("macro.failed");
            }
        });
    }

    function selectSlot(id): void {
        if (id === root.selected || root.loading)
            return;
        const go = () => {
            root.recording = false;
            root.selected = id;
            const entry = root.macros[id];
            root.steps = entry && entry.steps ? entry.steps.slice() : [];
            root.dirty = false;
        };
        if (root.dirty)
            root.save(go);
        else
            go();
    }

    function toggleRecord(): void {
        if (root.recording) {
            root.recording = false;
            return;
        }
        root.error = "";
        root.lastEventMs = Date.now();
        root.recording = true;
        root.dirty = true;
        recorder.forceActiveFocus();
    }

    function capture(event, pressed): void {
        if (!root.recording)
            return;
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        const code = Hid.hidForQtKey(event.key, event.text);
        if (code < 0) {
            root.error = I18n.t("macro.unsupported");
            return;
        }
        const now = Date.now();
        const delay = Math.max(1, Math.min(65535, now - root.lastEventMs));
        root.lastEventMs = now;
        root.steps = root.steps.concat([{ code: code, press: pressed, mouse: false, delay: delay }]);
        root.dirty = true;
    }

    function removeStep(index): void {
        root.steps = root.steps.filter((step, i) => i !== index);
        root.dirty = true;
    }

    function keyLabel(step): string {
        if (step.mouse)
            return I18n.t("macro.mouse", step.code);
        const key = Keymap.all.find(item => item.hid === step.code);
        return key ? key.label : `HID ${step.code}`;
    }

    Component.onCompleted: root.load()

    Item {
        id: recorder

        width: 0
        height: 0
        focus: root.recording

        Keys.onPressed: event => root.capture(event, true)
        Keys.onReleased: event => root.capture(event, false)

        onActiveFocusChanged: {
            if (!activeFocus && root.recording)
                root.recording = false;
        }
    }

    SectionHeader {
        text: I18n.t("macro.title")
        first: true
    }

    SettingRow {
        label: I18n.t("macro.slots")
        description: I18n.t("macro.desc")
        first: true

        RowLayout {
            spacing: Tokens.spacing.small

            Text {
                text: I18n.t("macro.recordedCount", root.recordedCount)
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }

            Text {
                text: I18n.t("macro.memory", root.memoryUsed, 512)
                color: root.memoryUsed > 512 ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: chips.height + Tokens.padding.medium * 2

        Rectangle {
            anchors.fill: parent
            topLeftRadius: Tokens.rounding.extraSmall
            topRightRadius: Tokens.rounding.extraSmall
            bottomLeftRadius: Tokens.rounding.extraLarge
            bottomRightRadius: Tokens.rounding.extraLarge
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
                model: root.macros

                Rectangle {
                    id: chip

                    required property var modelData
                    required property int index

                    readonly property bool current: index === root.selected
                    readonly property int stepCount: modelData.steps ? modelData.steps.length : 0

                    width: Math.max(chipLabel.implicitWidth, chipCount.implicitWidth) + Tokens.padding.medium * 2
                    height: chipColumn.implicitHeight + Tokens.padding.small * 2
                    radius: stateLayer.pressed ? Tokens.rounding.medium : Tokens.rounding.large
                    color: chip.current ? Colours.colours.secondaryContainer : Colours.layer(Colours.colours.surfaceContainerHigh, 1)

                    Behavior on radius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveFastEffects
                            easing: Tokens.anim.standard
                        }
                    }

                    ColumnLayout {
                        id: chipColumn

                        anchors.centerIn: parent
                        spacing: 0

                        Text {
                            id: chipLabel

                            Layout.alignment: Qt.AlignHCenter
                            text: String(chip.index + 1)
                            color: chip.current ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        Text {
                            id: chipCount

                            Layout.alignment: Qt.AlignHCenter
                            text: chip.stepCount > 0 ? String(chip.stepCount) : I18n.t("macro.chipEmpty")
                            color: chip.current ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                        }
                    }

                    CsStateLayer {
                        id: stateLayer

                        radius: parent.radius
                        enabled: !root.loading
                        onClicked: root.selectSlot(chip.index)
                    }
                }
            }
        }
    }

    SettingRow {
        label: I18n.t("macro.addTitle")
        description: I18n.t("macro.addDesc")
        first: true

        RowLayout {
            spacing: Tokens.spacing.small

            CsComboBox {
                options: root.keyOptions
                value: String(root.addKeyIndex)
                enabled: root.live && !root.recording
                onSelected: value => root.addKeyIndex = Number(value)
            }

            CsTextField {
                implicitWidth: Tokens.font.body.medium.pointSize * 6
                placeholder: I18n.t("macro.delayLabel")
                text: root.delayText
                readOnly: root.recording
                onTextChanged: root.delayText = text
            }

            CsButton {
                text: I18n.t("macro.addClick")
                tonal: true
                enabled: root.live && !root.recording
                onClicked: root.addClick()
            }

            CsButton {
                text: I18n.t("macro.clearSlot")
                flat: true
                enabled: root.steps.length > 0 && !root.recording
                onClicked: {
                    root.steps = [];
                    root.dirty = true;
                }
            }
        }
    }

    SettingRow {
        label: I18n.t("macro.slot", root.selected + 1)
        description: root.steps.length > 0 ? I18n.t("macro.stepCount", root.steps.length) : (root.recording ? I18n.t("macro.recording") : I18n.t("macro.empty"))
        first: true
        last: root.steps.length === 0

        RowLayout {
            spacing: Tokens.spacing.small

            CsButton {
                text: root.recording ? I18n.t("macro.stop") : I18n.t("macro.record")
                primary: !root.recording
                tonal: root.recording
                enabled: root.live && !root.loading
                onClicked: root.toggleRecord()
            }

            CsButton {
                text: I18n.t("macro.save")
                tonal: true
                enabled: root.dirty && !root.recording && !root.saving
                onClicked: root.save()
            }
        }
    }

    SettingRow {
        label: I18n.t("macro.playbackTitle")
        description: root.message !== "" ? root.message : I18n.t("macro.playback.desc")

        RowLayout {
            spacing: Tokens.spacing.small

            CsComboBox {
                options: root.playbackOptions
                value: String(root.playbackMode)
                onSelected: value => root.playbackMode = Number(value)
            }

            CsButton {
                text: I18n.t("macro.bind")
                primary: true
                enabled: root.live && !root.loading && !root.saving
                onClicked: root.bindToKey()
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        visible: root.steps.length > 0
        implicitHeight: stepList.implicitHeight + Tokens.padding.small * 2
        topLeftRadius: Tokens.rounding.extraSmall
        topRightRadius: Tokens.rounding.extraSmall
        bottomLeftRadius: Tokens.rounding.extraLarge
        bottomRightRadius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        ColumnLayout {
            id: stepList

            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: 1

            Repeater {
                model: root.steps

                Rectangle {
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    implicitHeight: stepRow.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.small
                    color: index % 2 === 0 ? Colours.layer(Colours.colours.surfaceContainerHigh, 1) : "transparent"

                    RowLayout {
                        id: stepRow

                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.medium
                        anchors.rightMargin: Tokens.padding.small
                        spacing: Tokens.spacing.medium

                        Text {
                            Layout.preferredWidth: Tokens.padding.extraExtraLarge
                            text: String(index + 1)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                        }

                        Text {
                            Layout.preferredWidth: Tokens.padding.extraExtraLarge * 2
                            text: modelData.press ? I18n.t("macro.press") : I18n.t("macro.release")
                            color: modelData.press ? Colours.colours.primary : Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.keyLabel(modelData)
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        Text {
                            text: I18n.t("macro.delay", modelData.delay)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                        }

                        CsButton {
                            icon: "close"
                            flat: true
                            enabled: !root.recording
                            onClicked: root.removeStep(index)
                        }
                    }
                }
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
                text: root.error !== "" ? "error" : "bolt"
                color: root.error !== "" ? Colours.colours.error : Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: root.error !== "" ? `${I18n.t("macro.failed")}: ${root.error}`
                                        : root.recording ? I18n.t("macro.recording")
                                                         : I18n.t("macro.hint")
                color: root.error !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
