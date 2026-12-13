// SPDX-License-Identifier: GPL-3.0-or-later
//
// Section label above a group of settings rows, like Caelestia Nexus.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Text {
    property bool first: false

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : Tokens.spacing.large - (root.parent && root.parent.spacing !== undefined ? root.parent.spacing : 0)
    Layout.bottomMargin: Tokens.spacing.extraSmall
    Layout.leftMargin: Tokens.padding.small

    color: Colours.colours.onSurfaceVariant
    font: Tokens.font.label.medium
    elide: Text.ElideRight
}
