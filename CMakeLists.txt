# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.21)

project(caelestia-io-type84 VERSION 0.22.20 LANGUAGES CXX)

include(GNUInstallDirs)
include(CTest)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Network DBus)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

set(DAEMON_CORE_SOURCES
    daemon/Daemon.cpp
    daemon/HidDiscovery.cpp
    daemon/HidTransport.cpp
    daemon/IpcServer.cpp
    daemon/MusicRenderer.cpp
    daemon/ProtocolIds.cpp
    daemon/ProfileFormat.cpp
    daemon/TrayService.cpp
)
set(DAEMON_SOURCES ${DAEMON_CORE_SOURCES} daemon/main.cpp)

add_executable(caelestia-io-type84d ${DAEMON_SOURCES})
target_include_directories(caelestia-io-type84d PRIVATE daemon)
target_link_libraries(caelestia-io-type84d PRIVATE Qt6::Core Qt6::Network Qt6::DBus)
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

# cmake --install does not delete files removed from the source tree; clean up
# the pre-0.20 QML pages that older installs left behind.
install(CODE "
    foreach(f CsFadeListView.qml CsScrollField.qml PagePerformance.qml)
        file(REMOVE \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${CMAKE_INSTALL_DATADIR}/caelestia-io-type84/\${f}\")
    endforeach()
")

if(BUILD_TESTING)
    add_executable(caelestia-io-type84-music-test tests/music_test.cpp daemon/MusicRenderer.cpp)
    target_include_directories(caelestia-io-type84-music-test PRIVATE daemon)
    target_link_libraries(caelestia-io-type84-music-test PRIVATE Qt6::Core)
    add_test(NAME music COMMAND caelestia-io-type84-music-test)

    find_program(NODE_EXECUTABLE node)
    if(NODE_EXECUTABLE)
        add_test(NAME profile_format COMMAND ${NODE_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tests/profile_format_test.js)
    endif()

    add_executable(caelestia-io-type84-profile-test tests/profile_cpp_test.cpp daemon/ProfileFormat.cpp)
    target_include_directories(caelestia-io-type84-profile-test PRIVATE daemon)
    target_link_libraries(caelestia-io-type84-profile-test PRIVATE Qt6::Core)
    add_test(NAME profile_cpp COMMAND caelestia-io-type84-profile-test)

    find_program(DBUS_RUN_SESSION_EXECUTABLE dbus-run-session)
    if(DBUS_RUN_SESSION_EXECUTABLE)
        add_executable(caelestia-io-type84-tray-test tests/tray_test.cpp ${DAEMON_CORE_SOURCES})
        target_include_directories(caelestia-io-type84-tray-test PRIVATE daemon)
        target_link_libraries(caelestia-io-type84-tray-test PRIVATE Qt6::Core Qt6::Network Qt6::DBus)
        target_compile_definitions(caelestia-io-type84-tray-test PRIVATE CAELESTIA_IO_TYPE84_VERSION="${PROJECT_VERSION}")
        add_test(NAME tray COMMAND ${DBUS_RUN_SESSION_EXECUTABLE} -- $<TARGET_FILE:caelestia-io-type84-tray-test>)
    endif()
endif()
