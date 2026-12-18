// PluginDefinition - upstream src/PluginDefinition.h for the macOS plugin.
#pragma once

#import <Cocoa/Cocoa.h>

#include "Host.hpp"

#define PLUGIN_FOLDER_NAME "NestedDSV"

enum MenuIndex {
   MI_NDVIZ_PANEL,
   MI_CONFIG_DIALOG,
   MI_CONFIG_THEMES,
   MI_SEPARATOR_1,
   MI_FIELD_JUMP,
   MI_FIELD_LEFT,
   MI_FIELD_RIGHT,
   MI_FIELD_COPY,
   MI_FIELD_PASTE,
   MI_DATA_EXTRACTION,
   MI_SEPARATOR_2,
   MI_DEMO_SAMPLE_DATA_FILES,
   MI_SEPARATOR_3,
   MI_ABOUT_DIALOG,
   MI_COUNT
};

extern FuncItem pluginMenuItems[MI_COUNT];

// The host-built NSMenuItem of a FuncItem (nil before the menus exist).
NSMenuItem* pluginMenuItem(int menuIndex);

void ShowNestedDSVPanel(bool show);
void ToggleNestedDSVPanel();
void RefreshNestedDSVPanel();

void ShowConfigDialog();
void ShowThemeDialog();

void ShowJumpDialog();
void FieldLeft();
void FieldRight();
void FieldCopy();
void FieldPaste();
void ShowDataExtractDialog();
void ShowAboutDialog();
