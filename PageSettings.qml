// SPDX-License-Identifier: GPL-3.0-or-later
//
// System parameters live on the keyboard, profiles and backups live here on
// the PC, and the hardware reset is the one destructive action in the app.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"
import "js/keymap.js" as Keymap

Item {
    id: page

    property var game: DaemonClient.status.game || ({})
    readonly property var device: DaemonClient.status.device || ({})
    readonly property bool live: DaemonClient.status.connected === true
    readonly property string dash: I18n.t("common.notAvailable")
    property int profileIndex: ProfileStore.active
    property int resetIndex: 0
    property string notice: ""
    property bool resetOpen: false

    readonly property var reportOptions: Keymap.reportRates.map((hz, code) => ({ value: String(code), text: `${hz} ${I18n.t("settings.hz")}` }))
    readonly property var sleepOptions: Keymap.sleepPresets.map(minutes => ({ value: String(minutes), text: minutes === 0 ? I18n.t("settings.sleep.never") : I18n.t("settings.minutes", minutes) }))
    readonly property var systemOptions: [{ value: "0", text: I18n.t("settings.system.windows") }, { value: "1", text: I18n.t("settings.system.macos") }]
    readonly property var profileOptions: {
        return [0, 1, 2, 3].map(i => ({ value: String(i), text: ProfileStore.name(i) }));
    }
    readonly property var backupOptions: ProfileStore.backups.map(name => ({ value: name, text: name }))
    readonly property var resetOptions: [
        { value: "1", text: I18n.t("settings.reset.key") },
        { value: "2", text: I18n.t("settings.reset.light") },
        { value: "4", text: I18n.t("settings.reset.macros") },
        { value: "5", text: I18n.t("settings.reset.calibration") },
        { value: "255", text: I18n.t("settings.reset.all") }
    ]

    function write(patch) {
        page.notice = "";
        DaemonClient.request("game.set", patch, result => {
            if (!result)
                page.notice = DaemonClient.lastError;
        });
    }

    onProfileIndexChanged: nameField.text = ProfileStore.names[page.profileIndex] || ""
    Component.onCompleted: nameField.text = ProfileStore.names[page.profileIndex] || ""

    Connections {
        target: ProfileStore

        function onApplied(index) {
            if (index === -2)
                page.notice = I18n.t("settings.backup.saved");
            else if (index === -1)
                page.notice = I18n.t("settings.backup.applied");
            else {
                page.profileIndex = index;
                page.notice = I18n.t("settings.profile.applied", ProfileStore.name(index));
            }
            nameField.text = ProfileStore.names[page.profileIndex] || "";
            DaemonClient.refresh();
        }
    }

    PageScroll {
        anchors.fill: parent

        SectionHeader {
            text: I18n.t("settings.systemTitle")
            first: true
        }

        SettingRow {
            label: I18n.t("settings.gameMode")
            description: I18n.t("settings.gameMode.desc")
            first: true

            CsSwitch {
                checked: page.game.gameMode === true
                enabled: page.live
                onToggled: value => page.write({ gameMode: value })
            }
        }

        SettingRow {
            label: I18n.t("settings.fnSwitch")
            description: I18n.t("settings.fnSwitch.desc")

            CsSwitch {
                checked: page.game.fnSwitch === true
                enabled: page.live
                onToggled: value => page.write({ fnSwitch: value })
            }
        }

        SettingRow {
            label: I18n.t("settings.reportRate")
            description: I18n.t("settings.reportRate.desc")

            CsComboBox {
                options: page.reportOptions
                value: String(page.game.reportRateCode ?? 0)
                enabled: page.live
                onSelected: value => page.write({ reportRateCode: Number(value) })
            }
        }

        SettingRow {
            label: I18n.t("settings.sleep")
            description: I18n.t("settings.sleep.desc")

            CsComboBox {
                options: page.sleepOptions
                value: String(page.game.sleepMinutes ?? 0)
                enabled: page.live
                onSelected: value => page.write({ sleepMinutes: Number(value) })
            }
        }

        SettingRow {
            label: I18n.t("settings.systemMode")
            description: I18n.t("settings.systemMode.desc")

            CsSegmentedButtons {
                options: page.systemOptions
                value: String(page.game.systemMode ?? 0)
                enabled: page.live
                onSelected: value => page.write({ systemMode: Number(value) })
            }
        }

        SettingRow {
            label: I18n.t("settings.autoCalibration")
            description: I18n.t("settings.autoCalibration.desc")

            CsSwitch {
                checked: page.game.autoCalibration === true
                enabled: page.live
                onToggled: value => page.write({ autoCalibration: value })
            }
        }

        SettingRow {
            label: I18n.t("settings.singleWake")
            description: I18n.t("settings.singleWake.desc")

            CsSwitch {
                checked: page.game.singleKeyWakeup === true
                enabled: page.live
                onToggled: value => page.write({ singleKeyWakeup: value })
            }
        }

        SettingRow {
            label: I18n.t("settings.stability")
            description: I18n.t("settings.stability.desc")

            CsSwitch {
                checked: page.game.stability === true || page.game.stability > 0
                enabled: page.live
                onToggled: value => page.write({ stability: value })
            }
        }

        SliderRow {
            label: I18n.t("settings.keyDelay")
            description: I18n.t("settings.keyDelay.desc")
            last: true
            stops: Array.from({ length: 21 }, (_, i) => i)
            value: page.game.keyDelay ?? 0
            valueText: String(page.game.keyDelay ?? 0)
            enabled: page.live
            onMoved: value => page.write({ keyDelay: Math.round(value) })
        }

        SectionHeader {
            text: I18n.t("settings.profileTitle")
        }

        SettingRow {
            label: I18n.t("settings.profile.control")
            description: I18n.t("settings.profile.hint")
            first: true

            RowLayout {
                spacing: Tokens.spacing.small

                CsComboBox {
                    options: page.profileOptions
                    value: String(page.profileIndex)
                    onSelected: value => page.profileIndex = Number(value)
                }

                CsTextField {
                    id: nameField

                    implicitWidth: Tokens.font.body.medium.pointSize * 14
                    placeholder: ProfileStore.name(page.profileIndex)
                    onAccepted: ProfileStore.setName(page.profileIndex, text.trim())
                }
            }
        }

        SettingRow {
            label: nameField.text || ProfileStore.name(page.profileIndex)
            description: ProfileStore.slots[page.profileIndex] ? I18n.t("settings.profile.filled", ProfileStore.slots[page.profileIndex].savedAt) : I18n.t("settings.profile.empty")
            last: true

            RowLayout {
                spacing: Tokens.spacing.small

                CsButton {
                    text: I18n.t("settings.profile.save")
                    enabled: page.live && !ProfileStore.busy
                    onClicked: {
                        ProfileStore.setName(page.profileIndex, nameField.text.trim());
                        ProfileStore.saveSlot(page.profileIndex);
                    }
                }

                CsButton {
                    text: I18n.t("settings.profile.load")
                    primary: true
                    enabled: page.live && !ProfileStore.busy && ProfileStore.slots[page.profileIndex] !== null
                    onClicked: ProfileStore.loadSlot(page.profileIndex)
                }
            }
        }

        SectionHeader {
            text: I18n.t("settings.backupTitle")
        }

        SettingRow {
            label: I18n.t("settings.backup.control")
            description: ProfileStore.backupDir
            first: true

            CsComboBox {
                options: page.backupOptions
                value: ProfileStore.selectedBackup
                placeholder: I18n.t("settings.backup.none")
                onSelected: value => ProfileStore.selectedBackup = value
            }
        }

        SettingRow {
            label: I18n.t("settings.backup.hint")
            last: true

            RowLayout {
                spacing: Tokens.spacing.small

                CsButton {
                    text: I18n.t("settings.backup.create")
                    enabled: page.live && !ProfileStore.busy
                    onClicked: ProfileStore.exportBackup()
                }

                CsButton {
                    text: I18n.t("settings.backup.restore")
                    tonal: true
                    enabled: page.live && !ProfileStore.busy && ProfileStore.selectedBackup !== ""
                    onClicked: ProfileStore.importBackup()
                }
            }
        }

        SectionHeader {
            text: I18n.t("settings.resetTitle")
        }

        SettingRow {
            label: I18n.t("settings.reset.scope")
            description: I18n.t("settings.reset.hint")
            first: true

            CsComboBox {
                options: page.resetOptions
                value: String(page.resetOptions[page.resetIndex].value)
                onSelected: value => page.resetIndex = Number(value)
            }
        }

        SettingRow {
            label: I18n.t("settings.reset.action")
            last: true

            CsButton {
                text: I18n.t("settings.reset.run")
                danger: true
                enabled: page.live
                onClicked: page.resetOpen = true
            }
        }

        SectionHeader {
            text: I18n.t("settings.device")
        }

        SettingGroup {
        SettingRow {
            label: I18n.t("settings.about.firmware")
            divided: true
            first: true

            Text {
                text: page.device.firmware ? `v${page.device.firmware}` : page.dash
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        SettingRow {
            label: I18n.t("settings.about.link")
            divided: true

            Text {
                text: page.live ? `${DaemonClient.status.transport || page.dash} · ${DaemonClient.status.path || page.dash}` : page.dash
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        SettingRow {
            label: I18n.t("settings.about.ids")
            divided: true

            Text {
                text: page.device.pidHex ? `0c45:${page.device.pidHex} · ${I18n.t("settings.about.profile", (page.device.profile ?? 0) + 1)} · work ${page.device.workMode}` : page.dash
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        SettingRow {
            label: I18n.t("settings.about.power")
            divided: true
            last: true

            Text {
                text: page.device.battery !== undefined ? `${page.device.battery}%${page.device.charging ? ` · ${I18n.t("status.charging")}` : ""} · ${I18n.t("settings.minutes", page.game.sleepMinutes ?? 0)} · ${page.game.reportRateHz ?? 0} ${I18n.t("settings.hz")}` : page.dash
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
        }

        SectionHeader {
            text: I18n.t("settings.app")
        }

        SettingGroup {
        SettingRow {
            label: I18n.t("settings.language")
            description: I18n.t("settings.language.desc")
            divided: true
            first: true

            CsSegmentedButtons {
                options: I18n.languages
                value: AppSettings.language
                onSelected: value => {
                    AppSettings.language = value;
                    I18n.setLanguage(value);
                }
            }
        }

        SettingRow {
            label: I18n.t("settings.daemon")
            description: I18n.t("settings.daemon.desc")
            divided: true

            RowLayout {
                spacing: Tokens.spacing.small

                Rectangle {
                    implicitWidth: Tokens.padding.small
                    implicitHeight: implicitWidth
                    radius: Tokens.rounding.full
                    color: page.live ? Colours.colours.primary : Colours.colours.error
                }

                Text {
                    text: page.live ? I18n.t("status.connected") : I18n.t("status.disconnected")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.medium
                }
            }
        }

        SettingRow {
            label: I18n.t("settings.version")
            divided: true

            Text {
                text: !page.live || !DaemonClient.status.version || DaemonClient.status.version === Version.version ? Version.version : `${Version.version} · ${I18n.t("settings.version.daemon", DaemonClient.status.version)}`
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        SettingRow {
            label: I18n.t("settings.socket")
            divided: true

            Text {
                text: DaemonClient.socketPath
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }

        SettingRow {
            label: I18n.t("settings.config")
            divided: true
            last: true

            Text {
                text: AppSettings.configPath
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }
        }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            implicitHeight: note.implicitHeight + Tokens.padding.large * 2
            radius: Tokens.rounding.extraLarge
            color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

            Text {
                id: note

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                text: ProfileStore.error || page.notice || ProfileStore.notice || I18n.t("settings.aboutText")
                color: ProfileStore.error || page.notice ? Colours.colours.error : Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }
        }
    }

    CsDialog {
        id: resetDialog

        open: page.resetOpen
        title: I18n.t("settings.reset.confirmTitle")
        onClosed: page.resetOpen = false

        Text {
            width: parent.width
            text: I18n.t("settings.reset.confirmBody", page.resetOptions[page.resetIndex].text)
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.WordWrap
        }

        Row {
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("common.cancel")
                onClicked: page.resetOpen = false
            }

            CsButton {
                text: I18n.t("settings.reset.confirm")
                danger: true
                onClicked: {
                    page.resetOpen = false;
                    page.notice = "";
                    DaemonClient.request("device.reset", { scope: Number(page.resetOptions[page.resetIndex].value) }, result => {
                        page.notice = result ? I18n.t("settings.reset.done") : (DaemonClient.lastError || I18n.t("settings.reset.failed"));
                        DaemonClient.refresh();
                    });
                }
            }
        }
    }
}
