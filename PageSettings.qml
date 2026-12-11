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
