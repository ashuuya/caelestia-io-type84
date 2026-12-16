// SPDX-License-Identifier: GPL-3.0-or-later
//
// Connected list row from Caelestia Nexus (modules/nexus/common/ConnectedRect.qml):
// first and last rows round outward, inner corners stay small.

import QtQuick
import Caelestia.Config

Rectangle {
    id: root

    property bool first
    property bool last

    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
    topLeftRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    topRightRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomLeftRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomRightRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
}
