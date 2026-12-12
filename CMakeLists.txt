# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.21)

project(caelestia-io-type84 VERSION 0.16.1 LANGUAGES CXX)

include(GNUInstallDirs)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Network)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

set(DAEMON_SOURCES
    daemon/Daemon.cpp
    daemon/HidDiscovery.cpp
    daemon/HidTransport.cpp
    daemon/IpcServer.cpp
    daemon/MusicRenderer.cpp
    daemon/ProtocolIds.cpp
    daemon/main.cpp
)

add_executable(caelestia-io-type84d ${DAEMON_SOURCES})
target_include_directories(caelestia-io-type84d PRIVATE daemon)
target_link_libraries(caelestia-io-type84d PRIVATE Qt6::Core Qt6::Network)
target_compile_definitions(caelestia-io-type84d PRIVATE CAELESTIA_IO_TYPE84_VERSION="${PROJECT_VERSION}")

add_executable(caelestia-io-type84ctl daemon/ctl.cpp)
target_link_libraries(caelestia-io-type84ctl PRIVATE Qt6::Core Qt6::Network)
target_compile_definitions(caelestia-io-type84ctl PRIVATE CAELESTIA_IO_TYPE84_VERSION="${PROJECT_VERSION}")

install(TARGETS caelestia-io-type84d caelestia-io-type84ctl DESTINATION ${CMAKE_INSTALL_BINDIR})

file(GLOB APP_QML CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/*.qml")
configure_file(Version.qml.in ${CMAKE_CURRENT_BINARY_DIR}/Version.qml @ONLY)
install(FILES ${APP_QML} ${CMAKE_CURRENT_BINARY_DIR}/Version.qml README.md LICENSE qmldir DESTINATION share/caelestia-io-type84)
install(DIRECTORY js DESTINATION share/caelestia-io-type84)
install(DIRECTORY i18n DESTINATION share/caelestia-io-type84)
install(FILES
    extern/caelestia-palette/qmldir
    extern/caelestia-palette/CaelestiaPalette.qml
    extern/caelestia-palette/PaletteMath.qml
    DESTINATION share/caelestia-io-type84/extern/caelestia-palette)

configure_file(bin/caelestia-io-type84.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84 @ONLY)
install(PROGRAMS ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84 DESTINATION ${CMAKE_INSTALL_BINDIR})

configure_file(data/caelestia-io-type84.desktop.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84.desktop @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84.desktop DESTINATION share/applications)

configure_file(data/caelestia-io-type84.service.in ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/caelestia-io-type84.service DESTINATION share/systemd/user)

install(FILES data/icons/hicolor/scalable/apps/caelestia-io-type84.svg
    DESTINATION share/icons/hicolor/scalable/apps)
