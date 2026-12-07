cmake_minimum_required(VERSION 3.16)
project(plasma-drag-systemtray VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(ECM 6.0.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQtDeclareLoggingCategory)
include(ECMQmlModule)
include(ECMAddTests)

# Note: intentionally NO Qt::GuiPrivate so the binary stays ABI-compatible across Qt 6.x minor updates.
find_package(Qt6 6.8.0 REQUIRED COMPONENTS Core DBus Gui Quick Widgets Test)
find_package(KF6 6.0.0 REQUIRED COMPONENTS
    Config
    IconThemes
    I18n
    KIO
    JobWidgets
    Service
    ItemModels
    WindowSystem
    XmlGui
    StatusNotifierItem
)
find_package(Plasma 6.0.0 REQUIRED)
find_package(PlasmaQuick 6.0.0 REQUIRED)

add_subdirectory(third_party/libdbusmenuqt)

# Reuse KDE systemtray translations
add_definitions(-DTRANSLATION_DOMAIN=\"plasma_applet_org.kde.plasma.systemtray\")

set(systemtray_SRCS
    src/dbusserviceobserver.cpp src/dbusserviceobserver.h
    src/plasmoidregistry.cpp src/plasmoidregistry.h
    src/statusnotifieritemhost.cpp src/statusnotifieritemhost.h
    src/statusnotifieritemsource.cpp src/statusnotifieritemsource.h
    src/systemtraysettings.cpp src/systemtraysettings.h
    src/systemtraytypes.cpp src/systemtraytypes.h
    src/systemtraymodel.cpp src/systemtraymodel.h
    src/sortedsystemtraymodel.cpp src/sortedsystemtraymodel.h
)

qt_add_dbus_interface(systemtray_SRCS ${KSTATUSNOTIFIERITEM_DBUS_INTERFACES_DIR}/kf6_org.kde.StatusNotifierWatcher.xml statusnotifierwatcher_interface)
qt_add_dbus_interface(systemtray_SRCS src/dbus/org.freedesktop.DBus.Properties.xml dbusproperties)

set(statusnotifieritem_xml ${KSTATUSNOTIFIERITEM_DBUS_INTERFACES_DIR}/kf6_org.kde.StatusNotifierItem.xml)
set_source_files_properties(${statusnotifieritem_xml} PROPERTIES
    NO_NAMESPACE false
    INCLUDE "systemtraytypes.h"
    CLASSNAME OrgKdeStatusNotifierItem
)
qt_add_dbus_interface(systemtray_SRCS ${statusnotifieritem_xml} statusnotifieritem_interface)

ecm_qt_declare_logging_category(systemtray_SRCS
    HEADER debug.h
    IDENTIFIER SYSTEM_TRAY
    CATEGORY_NAME kde.dragtray
    DEFAULT_SEVERITY Info
    DESCRIPTION "standalone draggable systemtray"
)

add_library(dragtray_static STATIC ${systemtray_SRCS})
target_include_directories(dragtray_static PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(dragtray_static
    PUBLIC
        Qt::DBus
        Qt::Gui
        Qt::Quick
        KF6::ConfigCore
        KF6::IconThemes
        KF6::I18n
        KF6::KIOGui
        KF6::JobWidgets
        KF6::Service
        KF6::ItemModels
        KF6::WindowSystem
        KF6::XmlGui
        Plasma::Plasma
        Plasma::PlasmaQuick
        dbusmenuqt
)
set_property(TARGET dragtray_static PROPERTY POSITION_INDEPENDENT_CODE ON)

set_source_files_properties(src/qml/ReorderGeometry.js PROPERTIES QT_QML_SKIP_QMLDIR_ENTRY TRUE)

plasma_add_applet(io.github.dragtray.systemtray
    CPP_SOURCES
        src/systemtray.cpp
    QML_SOURCES
        src/qml/AbstractItem.qml
        src/qml/BackgroundAppItem.qml
        src/qml/ConfigGeneral.qml
        src/qml/CurrentItemHighLight.qml
        src/qml/ExpanderArrow.qml
        src/qml/ItemLoader.qml
        src/qml/PlasmoidItem.qml
        src/qml/PulseAnimation.qml
        src/qml/SystemTrayState.qml
        src/qml/CompactApplet.qml
        src/qml/config.qml
        src/qml/ExpandedRepresentation.qml
        src/qml/HiddenItemsView.qml
        src/qml/main.qml
        src/qml/PlasmoidPopupsContainer.qml
        src/qml/StatusNotifierItem.qml
        src/qml/ReorderGeometry.js
        src/qml/TrayReorder.qml
    RESOURCES
        src/main.xml
)
target_link_libraries(io.github.dragtray.systemtray PRIVATE dragtray_static)

if(BUILD_TESTING)
    enable_testing()
    add_subdirectory(autotests)
endif()
