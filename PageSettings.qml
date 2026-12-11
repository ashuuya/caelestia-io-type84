// SPDX-License-Identifier: GPL-3.0-or-later
//
// Application settings: language, daemon link, paths. Device profiles are not
// here; they belong to the keyboard and to the daemon.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "i18n"

PageScroll {
    id: root

    readonly property string dash: I18n.t("common.notAvailable")
    readonly property bool live: DaemonClient.status.connected === true
    readonly property var specs: {
        I18n.language;
        return [
            { k: I18n.t("settings.device.switches"), v: I18n.t("settings.device.switches.value") },
            { k: I18n.t("settings.device.layout"), v: I18n.t("settings.device.layout.value") },
            { k: I18n.t("settings.device.actuation"), v: I18n.t("settings.device.actuation.value") },
            { k: I18n.t("settings.device.polling"), v: I18n.t("settings.device.polling.value") },
            { k: I18n.t("settings.device.connection"), v: I18n.t("settings.device.connection.value") },
            { k: I18n.t("settings.device.macros"), v: I18n.t("settings.device.macros.value") },
            { k: I18n.t("settings.device.lighting"), v: I18n.t("settings.device.lighting.value") }
        ];
    }

    SectionHeader {
        text: I18n.t("settings.title")
        first: true
    }

    SettingRow {
        label: I18n.t("settings.language")
        description: I18n.t("settings.language.desc")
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

        RowLayout {
            spacing: Tokens.spacing.small

            Rectangle {
                implicitWidth: Tokens.padding.small
                implicitHeight: implicitWidth
                radius: Tokens.rounding.full
                color: root.live ? Colours.colours.primary : Colours.colours.error
            }

            Text {
                text: root.live ? I18n.t("status.connected") : I18n.t("status.disconnected")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }
    }

    SettingRow {
        label: I18n.t("settings.version")

        Text {
            text: DaemonClient.status.version || root.dash
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SettingRow {
        label: I18n.t("settings.socket")
        last: true

        Text {
            text: DaemonClient.socketPath
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
        }
    }

    SectionHeader {
        text: I18n.t("settings.device")
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: spec.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        ColumnLayout {
            id: spec

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: I18n.t("settings.device.model")
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
            }

            Repeater {
                model: root.specs

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    Text {
                        text: modelData.k
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.body.small
                        Layout.preferredWidth: Tokens.font.body.medium.pointSize * 10
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.v
                        color: Colours.colours.onSurface
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small
                text: I18n.t("settings.device.note")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: Text.WordWrap
            }
        }
    }

    SectionHeader {
        text: I18n.t("settings.about")
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: about.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

        ColumnLayout {
            id: about

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: I18n.t("app.name")
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("settings.aboutText")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small
                text: AppSettings.configPath
                color: Colours.colours.outline
                font: Tokens.font.label.small
                elide: Text.ElideMiddle
            }
        }
    }
}
