// SPDX-License-Identifier: GPL-3.0-or-later
//
// The physical 84-key deck. One slot per real key, 17.25u wide, so the model on
// screen matches the case instead of a generic keyboard picture. Keyboard users
// can Tab into the deck, move with arrows and activate with Space/Enter.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap
import "js/design.js" as Design

Rectangle {
    id: root

    property var selectedSlots: []
    property var calibrationStatus: ({})
    property bool fnLayer: false
    property var subLabels: ({})
    property var subTones: ({})
    property var keyColors: ({})
    property int focusSlot: 0

    signal activationRequested(int slot, bool additive)
    signal presetRequested(var slots)

    readonly property real padding: Tokens.padding.medium
    readonly property real deckWidth: width - root.padding * 2
    readonly property real u: root.deckWidth / Keymap.rowWidthUnits
    readonly property real keyHeight: root.u * Design.deckKeyHeight
    readonly property real rowGap: root.u * Design.deckRowGap
    readonly property real deckHeight: 6 * root.keyHeight + 5 * root.rowGap
    readonly property var keys: {
        const out = [];
        for (let r = 0; r < Keymap.rows.length; r++) {
            let x = 0;
            for (const key of Keymap.rows[r]) {
                x += key.gap;
                out.push({
                    slot: key.slot,
                    label: key.label,
                    row: r,
                    x: x,
                    width: key.width
                });
                x += key.width;
            }
        }
        return out;
    }

    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Grouping
    Accessible.name: root.selectionSummary()
    Accessible.focusable: true
    Accessible.onPressAction: root.activationRequested(root.focusSlot, false)

    onEnabledChanged: if (!root.enabled) root.focus = false
    onSelectedSlotsChanged: {
        if (root.selectedSlots.length > 0 && root.selectedSlots.indexOf(root.focusSlot) < 0)
            root.focusSlot = root.selectedSlots[root.selectedSlots.length - 1];
    }
    Component.onCompleted: {
        if (root.selectedSlots.length > 0)
            root.focusSlot = root.selectedSlots[root.selectedSlots.length - 1];
    }

    implicitHeight: root.padding * 2 + headerHeight + Tokens.spacing.medium + root.deckHeight
    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
    radius: Tokens.rounding.extraLarge

    readonly property real headerHeight: headerRow.implicitHeight

    function selectionSummary() {
        if (root.selectedSlots.length === 0)
            return I18n.t("keys.none");
        const labels = Keymap.labels(root.selectedSlots);
        if (labels.length > 10)
            return I18n.t("keys.selected", String(root.selectedSlots.length));
        return I18n.t("keys.selected", labels.join(", "));
    }

    function isSelected(slot) {
        return root.selectedSlots.indexOf(slot) !== -1;
    }

    function calibrationState(slot) {
        const value = root.calibrationStatus[slot];
        return value === undefined ? -1 : Number(value);
    }

    function subLabel(slot) {
        const value = root.subLabels[slot];
        return value === undefined ? "" : String(value);
    }

    function subTone(slot) {
        return root.subTones[slot] || "muted";
    }

    function keyTint(slot) {
        const value = root.keyColors[slot];
        return value === undefined ? "" : value;
    }

    function keyForSlot(slot) {
        return root.keys.find(key => key.slot === slot) || null;
    }

    function moveFocus(dx, dy) {
        const current = root.keyForSlot(root.focusSlot) || root.keys[0];
        if (!current)
            return;
        let best = null;
        let bestDist = Infinity;
        for (const key of root.keys) {
            if (dx !== 0) {
                if (key.row !== current.row)
                    continue;
                const delta = key.x - current.x;
                if (dx > 0 && delta <= 0 || dx < 0 && delta >= 0)
                    continue;
                const dist = Math.abs(delta);
                if (dist < bestDist) {
                    best = key;
                    bestDist = dist;
                }
            } else {
                if (key.row !== current.row + dy)
                    continue;
                const dist = Math.abs((key.x + key.width / 2) - (current.x + current.width / 2));
                if (dist < bestDist) {
                    best = key;
                    bestDist = dist;
                }
            }
        }
        if (best) {
            root.focusSlot = best.slot;
            root.activationRequested(best.slot, false);
        }
    }

    Keys.onPressed: event => {
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Left) {
            root.moveFocus(-1, 0);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            root.moveFocus(1, 0);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            root.moveFocus(0, -1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            root.moveFocus(0, 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activationRequested(root.focusSlot, false);
            event.accepted = true;
        }
    }

    onActivationRequested: (slot, additive) => {
        root.focusSlot = slot;
    }

    readonly property var presets: {
        return [
            { text: I18n.t("deck.all"), slots: Keymap.allSlots },
            { text: I18n.t("deck.wasd"), slots: Keymap.wasd },
            { text: I18n.t("deck.digits"), slots: Keymap.numbers },
            { text: I18n.t("deck.frow"), slots: Keymap.fRow },
            { text: I18n.t("deck.modifiers"), slots: Keymap.modifiers },
            { text: I18n.t("deck.clear"), slots: [] }
        ];
    }

    RowLayout {
        id: headerRow

        x: root.padding
        y: root.padding
        width: root.deckWidth
        spacing: Tokens.spacing.extraSmall

        Text {
            Layout.fillWidth: true
            text: root.selectionSummary()
            textFormat: Text.PlainText
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
            elide: Text.ElideRight
        }

        Repeater {
            model: root.presets

            PresetChip {
                required property var modelData

                text: modelData.text
                onClicked: root.presetRequested(modelData.slots)
            }
        }
    }

    Item {
        id: deck

        x: root.padding
        y: root.padding + root.headerHeight + Tokens.spacing.medium
        width: root.deckWidth
        height: root.deckHeight

        Repeater {
            model: root.keys

            Rectangle {
                id: keycap

                required property var modelData

                readonly property bool selected: root.isSelected(keycap.modelData.slot)
                readonly property bool focused: root.activeFocus && keycap.modelData.slot === root.focusSlot
                readonly property int calState: root.calibrationState(keycap.modelData.slot)
                readonly property var tint: root.keyTint(keycap.modelData.slot)
                readonly property string sub: root.subLabel(keycap.modelData.slot)
                readonly property string tone: root.subTone(keycap.modelData.slot)
                readonly property real labelSize: Math.max(Design.deckLabelMin, Math.min(Tokens.font.label.small.pointSize, root.keyHeight * Design.deckLabelFactor))
                readonly property real subSize: Math.max(Design.deckSubMin, keycap.labelSize * Design.deckSubFactor)

                x: keycap.modelData.x * root.u
                y: keycap.modelData.row * (root.keyHeight + root.rowGap)
                width: keycap.modelData.width * root.u - root.u * Design.deckInset
                height: root.keyHeight

                radius: Tokens.rounding.small
                color: keycap.selected ? Colours.colours.primaryContainer : keycap.tint ? Qt.rgba(keycap.tint.r, keycap.tint.g, keycap.tint.b, 0.32) : hover.containsMouse ? Colours.layer(Colours.colours.surfaceContainerHigh, 2) : Colours.layer(Colours.colours.surfaceContainerHigh, 1)
                border.width: keycap.focused || keycap.calState === 1 || keycap.calState === 2 ? Design.strokeThick : Design.strokeThin
                border.color: keycap.focused ? Colours.colours.primary : keycap.calState === 2 ? Colours.colours.primary : keycap.calState === 1 ? Colours.colours.tertiary : keycap.selected ? Colours.colours.primary : Colours.colours.outlineVariant
                scale: hover.containsPress ? Design.deckPressScale : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Tokens.anim.durations.small
                        easing: Tokens.anim.standard
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Tokens.anim.durations.small
                        easing: Tokens.anim.standard
                    }
                }

                Column {
                    anchors.fill: parent
                    anchors.leftMargin: Design.deckMargin
                    anchors.rightMargin: Design.deckMargin
                    spacing: 0

                    Text {
                        width: parent.width
                        height: keycap.sub ? parent.height * Design.deckTopShare : parent.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: keycap.modelData.label
                        textFormat: Text.PlainText
                        color: keycap.selected ? Colours.colours.onPrimaryContainer : Colours.colours.onSurfaceVariant
                        font.family: Tokens.font.label.small.family
                        font.weight: Tokens.font.label.small.weight
                        font.pointSize: Math.min(keycap.labelSize, keycap.sub ? keycap.labelSize * Design.deckLabelWithSub : keycap.labelSize)
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: keycap.sub !== ""
                        width: parent.width
                        height: parent.height * Design.deckSubShare
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: keycap.sub
                        textFormat: Text.PlainText
                        color: keycap.selected ? Colours.colours.onPrimaryContainer
                            : keycap.tone === "rt" ? Colours.colours.tertiary
                            : keycap.tone === "live" ? Colours.colours.primary
                            : keycap.tone === "adv" ? Colours.colours.primary
                            : keycap.tone === "remap" ? Colours.colours.tertiary
                            : Colours.colours.onSurfaceVariant
                        opacity: keycap.tone === "muted" ? Design.deckMutedOpacity : 1
                        font.family: Tokens.font.label.small.family
                        font.weight: Tokens.font.label.small.weight
                        font.pointSize: Math.min(keycap.subSize, Design.deckSubMax)
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: hover

                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: {
                        root.forceActiveFocus();
                        root.focusSlot = keycap.modelData.slot;
                    }
                    onClicked: mouse => root.activationRequested(keycap.modelData.slot, mouse.button === Qt.RightButton || (mouse.modifiers & Qt.ControlModifier) !== 0)
                }
            }
        }

        Text {
            x: Design.deckPlateX * root.u
            y: 3 * (root.keyHeight + root.rowGap)
            width: Design.deckPlateWidth * root.u
            height: root.keyHeight
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: "Type 84"
            textFormat: Text.PlainText
            color: Colours.colours.onSurfaceVariant
            font.family: Tokens.font.label.small.family
            font.weight: Tokens.font.label.small.weight
            font.pointSize: Tokens.font.label.small.pointSize
            font.letterSpacing: Design.deckPlateLetterSpacing
            opacity: Design.deckPlateOpacity
        }
    }

    component PresetChip: Rectangle {
        id: chip

        property string text: ""
        signal clicked()

        activeFocusOnTab: chip.enabled
        Accessible.role: Accessible.Button
        Accessible.name: chip.text
        Accessible.focusable: true
        Accessible.onPressAction: chip.clicked()
        onEnabledChanged: if (!chip.enabled) chip.focus = false

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                chip.clicked();
                event.accepted = true;
            }
        }

        implicitWidth: chipText.implicitWidth + Tokens.padding.medium
        implicitHeight: chipText.implicitHeight + Tokens.padding.extraSmall * 2
        radius: stateLayer.pressed ? Tokens.rounding.large : Tokens.rounding.full
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        Behavior on radius {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.standard
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -Design.strokeThick
            visible: chip.activeFocus && chip.enabled
            radius: chip.radius + Design.strokeThick
            color: "transparent"
            border.width: Design.strokeThick
            border.color: Colours.colours.primary
            z: 2
        }

        Text {
            id: chipText

            anchors.centerIn: parent
            text: chip.text
            textFormat: Text.PlainText
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
        }

        CsStateLayer {
            id: stateLayer

            anchors.fill: parent
            radius: chip.radius
            shapeMorph: true
            onPressed: chip.forceActiveFocus()
            onClicked: chip.clicked()
        }
    }
}
