# SPDX-License-Identifier: GPL-3.0-or-later

cmake_minimum_required(VERSION 3.16)
project(caelestia-palette VERSION 1.0.0 LANGUAGES NONE)

# Path is relative to CMAKE_INSTALL_PREFIX and must match the module URI:
# Caelestia/Palette == Caelestia.Palette.
install(FILES
    qmldir
    CaelestiaPalette.qml
    PaletteMath.qml
    DESTINATION lib/qt6/qml/Caelestia/Palette
)

install(FILES README.md CONTRACT.md CHANGELOG.md
    DESTINATION share/doc/caelestia-palette
)

install(FILES LICENSE
    DESTINATION share/licenses/caelestia-palette
)
