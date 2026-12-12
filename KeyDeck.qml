// SPDX-License-Identifier: GPL-3.0-or-later
//
// The physical 84-key deck. One slot per real key, 17.25u wide, so the model on
// screen matches the case instead of a generic keyboard picture.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

Rectangle {
    id: root

    property var selectedSlots: []
    property var calibrationStatus: ({})
    property bool fnLayer: false
    property var subLabels: ({})
    property var subTones: ({})
    property var keyColors: ({})

    signal activationRequested(int slot, bool additive)
    signal presetRequested(var slots)

    readonly property real padding: Tokens.padding.medium
    readonly property real deckWidth: width - root.padding * 2
    readonly property real u: root.deckWidth / Keymap.rowWidthUnits
    readonly property real keyHeight: root.u * 0.78
    readonly property real rowGap: root.u * 0.08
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
        return value === undefined ? "" : String(value);
    }

    readonly property var presets: {
        I18n.language;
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
                readonly property int calState: root.calibrationState(keycap.modelData.slot)
                readonly property var tint: root.keyTint(keycap.modelData.slot)
                readonly property string sub: root.subLabel(keycap.modelData.slot)
                readonly property string tone: root.subTone(keycap.modelData.slot)
                readonly property real labelSize: Math.max(7, Math.min(Tokens.font.label.small.pointSize, root.keyHeight * 0.26))
                readonly property real subSize: Math.max(6, keycap.labelSize * 0.72)

                x: keycap.modelData.x * root.u
                y: keycap.modelData.row * (root.keyHeight + root.rowGap)
                width: keycap.modelData.width * root.u - root.u * 0.06
                height: root.keyHeight

                radius: Tokens.rounding.small
                color: keycap.selected ? Colours.colours.primaryContainer : keycap.tint ? Qt.rgba(keycap.tint.r, keycap.tint.g, keycap.tint.b, 0.32) : hover.containsMouse ? Colours.layer(Colours.colours.surfaceContainerHigh, 2) : Colours.layer(Colours.colours.surfaceContainerHigh, 1)
                border.width: keycap.calState === 1 || keycap.calState === 2 ? 2 : 1
                border.color: keycap.calState === 2 ? Colours.colours.primary : keycap.calState === 1 ? Colours.colours.tertiary : keycap.selected ? Colours.colours.primary : Colours.colours.outlineVariant
                scale: hover.containsPress ? 0.96 : 1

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
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    spacing: 0

                    Text {
                        width: parent.width
                        height: keycap.sub ? parent.height * 0.58 : parent.height
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: keycap.modelData.label
                        color: keycap.selected ? Colours.colours.onPrimaryContainer : Colours.colours.onSurfaceVariant
                        font.family: Tokens.font.label.small.family
                        font.weight: Tokens.font.label.small.weight
                        font.pointSize: Math.min(keycap.labelSize, keycap.sub ? keycap.labelSize * 0.86 : keycap.labelSize)
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: keycap.sub !== ""
                        width: parent.width
                        height: parent.height * 0.42
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: keycap.sub
                        color: keycap.selected ? Colours.colours.onPrimaryContainer
                            : keycap.tone === "rt" ? Colours.colours.tertiary
                            : keycap.tone === "live" ? Colours.colours.primary
                            : keycap.tone === "adv" ? Colours.colours.primary
                            : keycap.tone === "remap" ? Colours.colours.tertiary
                            : Colours.colours.onSurfaceVariant
                        opacity: keycap.tone === "muted" ? 0.7 : 1
                        font.family: Tokens.font.label.small.family
                        font.weight: Tokens.font.label.small.weight
                        font.pointSize: Math.min(keycap.subSize, 10)
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: hover

                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => root.activationRequested(keycap.modelData.slot, mouse.button === Qt.RightButton || (mouse.modifiers & Qt.ControlModifier) !== 0)
                }
            }
        }

        Text {
            x: 15.28 * root.u
            y: 3 * (root.keyHeight + root.rowGap)
            width: 1.9 * root.u
            height: root.keyHeight
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: "IO · 84"
            color: Colours.colours.onSurfaceVariant
            font.family: Tokens.font.label.small.family
            font.weight: Tokens.font.label.small.weight
            font.pointSize: Tokens.font.label.small.pointSize
            font.letterSpacing: 0.5
            opacity: 0.8
        }
    }

    component PresetChip: Rectangle {
        id: chip

        property string text: ""
        signal clicked()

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

        Text {
            id: chipText

            anchors.centerIn: parent
            text: chip.text
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
        }

        CsStateLayer {
            id: stateLayer

            anchors.fill: parent
            radius: chip.radius
            shapeMorph: true
            onClicked: chip.clicked()
        }
    }
}
