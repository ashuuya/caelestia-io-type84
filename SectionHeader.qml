// SPDX-License-Identifier: GPL-3.0-or-later
//
// Section label above a group of settings rows, like Caelestia Nexus.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Text {
    id: root

    property bool first: false
    // qmllint disable missing-property
    readonly property real parentSpacing: root.parent && root.parent.spacing !== undefined ? root.parent.spacing : 0
    // qmllint enable missing-property

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : Tokens.spacing.largeIncreased - root.parentSpacing
    Layout.bottomMargin: Tokens.spacing.extraSmall
    Layout.leftMargin: Tokens.padding.small

    textFormat: Text.PlainText
    color: Colours.colours.onSurfaceVariant
    font: Tokens.font.label.medium
    elide: Text.ElideRight
}
