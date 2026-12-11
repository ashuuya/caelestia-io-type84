// SPDX-License-Identifier: GPL-3.0-or-later
//
// Performance page: game mode, polling, sleep and system layout. Every control
// writes through the daemon and is re-read from the device afterwards.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

PageScroll {
    id: root

    readonly property var game: DaemonClient.status.game || ({})
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true
    readonly property string dash: I18n.t("common.notAvailable")

    readonly property var reportOptions: {
        I18n.language;
        return Keymap.reportRates.map((hz, code) => ({ value: String(code), text: `${hz} Hz` }));
    }

    readonly property var sleepOptions: {
        I18n.language;
        return Keymap.sleepPresets.map(minutes => ({
            value: String(minutes),
            text: minutes === 0 ? I18n.t("perf.sleep.never") : `${minutes} ${I18n.t("unit.min")}`
        }));
    }

    readonly property var systemOptions: [
        { value: "0", text: I18n.t("perf.system.windows") },
        { value: "1", text: I18n.t("perf.system.macos") }
    ]

    function write(patch, control, previous): void {
        DaemonClient.request("game.set", patch, result => {
            if (!result && control) {
                if (control.checked !== undefined)
                    control.checked = previous;
                else
                    control.value = previous;
            }
        });
    }

    SectionHeader {
        text: I18n.t("perf.title")
        first: true
    }

    SettingRow {
        label: I18n.t("perf.gameMode")
        description: I18n.t("perf.gameMode.desc")
        first: true

        CsSwitch {
            id: gameSwitch

            checked: root.game.gameMode === true
            enabled: root.live
            onToggled: {
                const previous = !checked;
                root.write({ gameMode: checked }, gameSwitch, previous);
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.fnSwitch")
        description: I18n.t("perf.fnSwitch.desc")

        CsSwitch {
            id: fnSwitch

            checked: root.game.fnSwitch === true
            enabled: root.live
            onToggled: {
                const previous = !checked;
                root.write({ fnSwitch: checked }, fnSwitch, previous);
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.reportRate")
        description: I18n.t("perf.reportRate.desc")

        CsComboBox {
            id: rateBox

            options: root.reportOptions
            value: String(root.game.reportRateCode ?? "")
            enabled: root.live
            onSelected: value => {
                const previous = String(root.game.reportRateCode ?? "");
                DaemonClient.request("game.set", { reportRateCode: Number(value) }, result => {
                    if (!result)
                        rateBox.value = previous;
                });
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.sleep")
        description: I18n.t("perf.sleep.desc")

        CsComboBox {
            id: sleepBox

            options: root.sleepOptions
            value: String(root.game.sleepMinutes ?? "")
            enabled: root.live
            onSelected: value => {
                const previous = String(root.game.sleepMinutes ?? "");
                DaemonClient.request("game.set", { sleepMinutes: Number(value) }, result => {
                    if (!result)
                        sleepBox.value = previous;
                });
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.systemMode")
        description: I18n.t("perf.systemMode.desc")

        CsComboBox {
            id: systemBox

            options: root.systemOptions
            value: String(root.game.systemMode ?? "")
            enabled: root.live
            onSelected: value => {
                const previous = String(root.game.systemMode ?? "");
                DaemonClient.request("game.set", { systemMode: Number(value) }, result => {
                    if (!result)
                        systemBox.value = previous;
                });
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.autoCalibration")
        description: I18n.t("perf.autoCalibration.desc")

        CsSwitch {
            id: autoSwitch

            checked: root.game.autoCalibration === true
            enabled: root.live
            onToggled: {
                const previous = !checked;
                root.write({ autoCalibration: checked }, autoSwitch, previous);
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.singleWake")
        description: I18n.t("perf.singleWake.desc")

        CsSwitch {
            id: wakeSwitch

            checked: root.game.singleKeyWakeup === true
            enabled: root.live
            onToggled: {
                const previous = !checked;
                root.write({ singleKeyWakeup: checked }, wakeSwitch, previous);
            }
        }
    }

    SettingRow {
        label: I18n.t("perf.pushButton")
        description: I18n.t("perf.pushButton.desc")
        last: true

        Text {
            text: root.game.pushButtonMode !== undefined ? String(root.game.pushButtonMode) : root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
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
                text: "info"
                color: Colours.colours.primary
                fontStyle: Tokens.font.icon.small
                Layout.alignment: Qt.AlignTop
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("perf.writeNote")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }
}
