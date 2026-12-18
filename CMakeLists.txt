cmake_minimum_required(VERSION 3.20)
project(NestedDSV VERSION 1.0.0 LANGUAGES C CXX OBJCXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_OBJCXX_STANDARD 17)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0")
set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64")
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

# Host plugin interface + Scintilla headers (read-only; NO host changes).
set(NPP_MACOS_DIR      "${CMAKE_SOURCE_DIR}/../../notepad-plus-plus-macos")
set(NPP_PLUGIN_INCLUDE "${NPP_MACOS_DIR}/src")
set(SCINTILLA_INCLUDE  "${NPP_MACOS_DIR}/scintilla/include")

# ── Portable core (upstream engine + config, no AppKit) ──────────────────
add_library(ndsv_core STATIC
    src/core/Ini.cpp
    src/core/Utils.cpp
    src/core/ConfigIO.cpp
    src/core/ConfigModels.cpp
    src/core/VizEngine.cpp)
target_include_directories(ndsv_core PUBLIC src/core ${SCINTILLA_INCLUDE})
target_compile_options(ndsv_core PRIVATE -Wall -Wextra -Wno-unused-parameter -fvisibility=hidden)
set_target_properties(ndsv_core PROPERTIES POSITION_INDEPENDENT_CODE ON)

# ── The plugin ────────────────────────────────────────────────────────────
add_library(NestedDSV SHARED
    src/mac/PluginMain.mm
    src/mac/Host.mm
    src/mac/MacUI.mm
    src/mac/Dialogs.mm
    src/mac/NestedDSVPanel.mm
    src/mac/StyleDefComponent.mm
    src/mac/ConfigureDialog.mm
    src/mac/ThemeDialog.mm
    src/mac/FoldStructDialog.mm
    src/mac/FieldTypeDialog.mm
    src/mac/EximFileTypeDialog.mm
    src/mac/DataExtractDialog.mm
    src/mac/JumpToField.mm
    src/mac/PreferencesDialog.mm
    src/mac/AboutDialog.mm
    src/mac/SelfTest.mm)
target_include_directories(NestedDSV PRIVATE src/mac ${NPP_PLUGIN_INCLUDE})
target_link_libraries(NestedDSV PRIVATE ndsv_core "-framework Cocoa")
target_compile_options(NestedDSV PRIVATE
    -Wall -Wno-unused-parameter -fvisibility=hidden
    $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)
target_compile_definitions(NestedDSV PRIVATE NDSV_PORT_VERSION="${PROJECT_VERSION}")
set_target_properties(NestedDSV PROPERTIES PREFIX "" SUFFIX ".dylib")
target_link_options(NestedDSV PRIVATE "-Wl,-current_version,${PROJECT_VERSION}")

# ── Tests ─────────────────────────────────────────────────────────────────
enable_testing()
add_executable(ndsv_core_tests tests/CoreTests.cpp tests/FakeSci.cpp)
target_include_directories(ndsv_core_tests PRIVATE tests)
target_link_libraries(ndsv_core_tests PRIVATE ndsv_core)
add_test(NAME ndsv_core_tests
         COMMAND ndsv_core_tests "${CMAKE_SOURCE_DIR}/resources" "${CMAKE_CURRENT_BINARY_DIR}/testdata")

# ── Install layout (loader rule: <folder>/<folder>.dylib) ─────────────────
set(PLUGIN_INSTALL_DIR "$ENV{HOME}/Library/Application Support/Nextpad++/plugins/NestedDSV"
    CACHE PATH "Install folder of the plugin")
install(TARGETS NestedDSV DESTINATION "${PLUGIN_INSTALL_DIR}")
install(FILES
    "${CMAKE_SOURCE_DIR}/LICENSE"
    "${CMAKE_SOURCE_DIR}/resources/default_FieldTypes.ini"
    "${CMAKE_SOURCE_DIR}/resources/default_FoldStructs.ini"
    "${CMAKE_SOURCE_DIR}/resources/default_Preferences.ini"
    "${CMAKE_SOURCE_DIR}/resources/default_Themes.ini"
    "${CMAKE_SOURCE_DIR}/resources/default_Viewer.ini"
    "${CMAKE_SOURCE_DIR}/resources/nesteddsv.png"
    "${CMAKE_SOURCE_DIR}/resources/nesteddsv_dark.png"
    DESTINATION "${PLUGIN_INSTALL_DIR}")
install(DIRECTORY "${CMAKE_SOURCE_DIR}/resources/Samples" DESTINATION "${PLUGIN_INSTALL_DIR}")
