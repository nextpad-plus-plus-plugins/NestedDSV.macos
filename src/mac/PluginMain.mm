// NestedDSV - Nextpad++ (macOS) port of shriprem/NestedDSV v1.1.0.1
// (89608e3): Nested DSV Viewer. Upstream src/PluginDefinition.cpp,
// src/NestedDSVMain.cpp and src/SubmenuManager.cpp translated to the macOS
// plugin API.
//
// Port notes (deliberate differences from the Windows build):
//  * Default shortcuts. The host only wires chords that carry Command or
//    Control (an Option-only chord would shadow typed characters), so the
//    Windows Alt chords move to Control+Option:
//      Show panel      Ctrl+F9       -> ⌃⌥N  (F-keys need fn on Mac keyboards; pairs with FWDataViz ⌃⌥V)
//      Jump to Field   Ctrl+Alt+Left -> ⌃⌥J
//      Hop left/right  Alt+Left/Right-> ⌃⌥← / ⌃⌥→
//      Field Copy/Paste Alt+, / Alt+.-> ⌃⌥, / ⌃⌥.
//    The host's key-code map turns VK_RIGHT (39) into "'" and '.' (46) into
//    forward-delete; those two items are repaired in place after the menus
//    exist (fixupShortcuts), only while they still carry the host's
//    mis-mapping of our default (a user remap or a collision is left alone).
//    The field chords are upstream's, the same as FWDataViz's: with both
//    plugins installed the host keeps them for the one that loads first and
//    leaves the other's menu-only (Windows resolves the clash the same way).
//  * The "Sample Data Files" submenu is attached to the plugin's own menu
//    item (NPPM_GETMENUHANDLE returns no HMENU here).
//  * NPPM_DOOPEN / NPPM_MENUCOMMAND complete asynchronously on this host:
//    opening a sample and Data Extraction's new tab wait for the switch.
//  * Per-document state is also keyed by buffer id (NPPN_FILECLOSED; the
//    host sends no NPPN_FILEBEFORECLOSE) and Scintilla document pointer
//    (the other split-view pane).

#import <Cocoa/Cocoa.h>

#include "PluginDefinition.hpp"
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

#include <cstring>

FuncItem pluginMenuItems[MI_COUNT];

void startSelfTest();

static ShortcutKey skPanel{ true, true, false, false, 'N' };   // ⌃⌥N
static ShortcutKey skJump{ true, true, false, false, 'J' };    // ⌃⌥J
static ShortcutKey skLeft{ true, true, false, false, 37 };     // ⌃⌥←  (VK_LEFT)
static ShortcutKey skRight{ true, true, false, false, 39 };    // ⌃⌥→  (VK_RIGHT, repaired below)
static ShortcutKey skCopy{ true, true, false, false, ',' };    // ⌃⌥,
static ShortcutKey skPaste{ true, true, false, false, '.' };   // ⌃⌥.  (repaired below)

// ── Menu ───────────────────────────────────────────────────────────────────

static void SamplesSubmenu() {}  // the item opens its submenu

static bool setCommand(size_t index, const wstring& cmdName, PFUNCPLUGINCMD pFunc, ShortcutKey* sk = nullptr, bool checkOnInit = false) {
   if (index >= MI_COUNT) return false;
   if (!pFunc) return false;

   string name{ U(NS(cmdName)) };
   strlcpy(pluginMenuItems[index]._itemName, name.c_str(), NPP_MENU_ITEM_SIZE);
   pluginMenuItems[index]._pFunc = pFunc;
   pluginMenuItems[index]._pShKey = sk;
   pluginMenuItems[index]._init2Check = checkOnInit;

   return true;
}

static void commandMenuInit() {
   setCommand(MI_NDVIZ_PANEL, MENU_SHOW_PANEL, ToggleNestedDSVPanel, &skPanel, false);
   setCommand(MI_CONFIG_DIALOG, MENU_CONFIG_FILE_TYPES, ShowConfigDialog);
   setCommand(MI_CONFIG_THEMES, MENU_CONFIG_THEMES, ShowThemeDialog);
   setCommand(MI_SEPARATOR_1, L"-", nullptr);
   setCommand(MI_FIELD_JUMP, MENU_FIELD_JUMP, ShowJumpDialog, &skJump);
   setCommand(MI_FIELD_LEFT, MENU_FIELD_LEFT, FieldLeft, &skLeft);
   setCommand(MI_FIELD_RIGHT, MENU_FIELD_RIGHT, FieldRight, &skRight);
   setCommand(MI_FIELD_COPY, MENU_FIELD_COPY, FieldCopy, &skCopy);
   setCommand(MI_FIELD_PASTE, MENU_FIELD_PASTE, FieldPaste, &skPaste);
   setCommand(MI_DATA_EXTRACTION, MENU_DATA_EXTRACTION, ShowDataExtractDialog);
   setCommand(MI_SEPARATOR_2, L"-", nullptr);
   setCommand(MI_DEMO_SAMPLE_DATA_FILES, MENU_DEMO_SAMPLE_DATA_FILES, SamplesSubmenu);
   setCommand(MI_SEPARATOR_3, L"-", nullptr);
   setCommand(MI_ABOUT_DIALOG, MENU_ABOUT, ShowAboutDialog);
}

static NSMenuItem* findItem(NSMenu* menu, NSInteger tag, SEL action) {
   for (NSMenuItem* it in menu.itemArray) {
      if (it.tag == tag && it.action == action) return it;
      if (it.submenu)
         if (NSMenuItem* f{ findItem(it.submenu, tag, action) }) return f;
   }
   return nil;
}

NSMenuItem* pluginMenuItem(int menuIndex) {
   int id{ menuCmdId(menuIndex) };
   if (!id) return nil;
   return findItem(NSApp.mainMenu, id, NSSelectorFromString(@"pluginMenuAction:"));
}

static bool menuClaims(NSMenu* menu, NSString* key, NSEventModifierFlags mods, NSMenuItem* except) {
   const NSEventModifierFlags mask{ NSEventModifierFlagCommand | NSEventModifierFlagControl |
                                    NSEventModifierFlagOption | NSEventModifierFlagShift };
   for (NSMenuItem* it in menu.itemArray) {
      if (it != except && it.keyEquivalent.length && [it.keyEquivalent.lowercaseString isEqualToString:key] &&
          (it.keyEquivalentModifierMask & mask) == (mods & mask))
         return true;
      if (it.submenu && menuClaims(it.submenu, key, mods, except)) return true;
   }
   return false;
}

// Repair one item whose default chord the host mis-mapped (see the notes at
// the top of this file).
static void repairChord(int menuIndex, NSString* hostKey, NSString* wantKey) {
   NSMenuItem* it{ pluginMenuItem(menuIndex) };
   if (!it) return;

   const NSEventModifierFlags ctrlOpt{ NSEventModifierFlagControl | NSEventModifierFlagOption };
   if (![it.keyEquivalent isEqualToString:hostKey] || (it.keyEquivalentModifierMask & ~NSEventModifierFlagFunction) != ctrlOpt) return;

   if (menuClaims(NSApp.mainMenu, wantKey, ctrlOpt, it)) {
      it.keyEquivalent = @"";
      it.keyEquivalentModifierMask = 0;
      logLine("shortcut " + U(wantKey) + " already taken: menu-only");
      return;
   }
   it.keyEquivalent = wantKey;
   it.keyEquivalentModifierMask = ctrlOpt;
}

static void fixupShortcuts(int attempts = 10) {
   if (!pluginMenuItem(MI_FIELD_RIGHT)) {
      if (attempts > 0)
         dispatch_after(dispatch_time(DISPATCH_TIME_NOW, static_cast<int64_t>(300 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            fixupShortcuts(attempts - 1);
         });
      return;
   }

   unichar right{ NSRightArrowFunctionKey }, del{ NSDeleteCharacter };
   repairChord(MI_FIELD_RIGHT, @"'", [NSString stringWithCharacters:&right length:1]);
   repairChord(MI_FIELD_PASTE, [NSString stringWithCharacters:&del length:1], @".");

   dsvPanel().listSampleFiles();
}

// ── Commands ───────────────────────────────────────────────────────────────

void ShowNestedDSVPanel(bool show) { dsvPanel().display(show); }

void ToggleNestedDSVPanel() { ShowNestedDSVPanel(!dsvPanel().isVisible()); }

// After the editors save: reload the lists and re-render the current document
// with the new definitions (upstream only reloads the two lists).
void RefreshNestedDSVPanel() {
   dsvPanel().remapDocFileTypes();
   if (dsvPanel().isPanelMounted()) dsvPanel().visualizeFile("", true, true, true);
}

void ShowConfigDialog() { dsvPanel().showConfigDialog(); }
void ShowThemeDialog() { dsvPanel().showThemeDialog(); }
void ShowJumpDialog() { dsvPanel().showJumpDialog(); }
void FieldLeft() { dsvPanel().fieldLeft(); }
void FieldRight() { dsvPanel().fieldRight(); }
void FieldCopy() { dsvPanel().fieldCopy(); }
void FieldPaste() { dsvPanel().fieldPaste(); }
void ShowDataExtractDialog() { dsvPanel().showExtractDialog(); }
void ShowAboutDialog() { dsvPanel().showAboutDialog(); }

// ── Exports ────────────────────────────────────────────────────────────────

#define ND_EXPORT extern "C" __attribute__((visibility("default")))

ND_EXPORT void setInfo(NppData notpadPlusData) {
   nppData = notpadPlusData;

   ConfigIO& io{ config() };
   io.editorDefaultBack = [] { return editorDefaultBack(); };
   io.editorDefaultFore = [] { return editorDefaultFore(); };
   io.fileDialog = [](bool bOpen, bool backupFolder, wstring& path) {
      return fwFileDialog(bOpen, backupFolder, NS(bOpen ? NDVIZ_OPEN_BKUP_CONFIG_DLG : NDVIZ_SAVE_BKUP_CONFIG_DLG),
                          config().backupFolder(), path);
   };
   io.revealFolder = [](const string& path) { fwRevealFolder(path); };
   io.init(pluginHomeDir(), pluginsConfigDir());

   commandMenuInit();
}

ND_EXPORT const char* getName() {
   static string name{ Utils::WideToNarrow(MENU_PANEL_NAME) };
   return name.c_str();
}

ND_EXPORT FuncItem* getFuncsArray(int* nbF) {
   *nbF = MI_COUNT;
   return pluginMenuItems;
}

ND_EXPORT void beNotified(SCNotification* notifyCode) {
   switch (notifyCode->nmhdr.code) {
      case NPPN_READY:
         fixupShortcuts();
         startSelfTest();
         break;

      case NPPN_BUFFERACTIVATED:
         dsvPanel().onBufferActivate();
         break;

      case NPPN_TBMODIFICATION:
         npp(NPPM_ADDTOOLBARICON_FORDARKMODE, static_cast<uintptr_t>(menuCmdId(MI_NDVIZ_PANEL)),
             reinterpret_cast<intptr_t>("nesteddsv.png"));
         break;

      case SCN_UPDATEUI:
         if (notifyCode->updated & SC_UPDATE_V_SCROLL)
            dsvPanel().renderScrolledPage();
         else if (notifyCode->updated & (SC_UPDATE_CONTENT | SC_UPDATE_SELECTION))
            dsvPanel().renderCurrentPage();
         break;

      case SCN_PAINTED:
         dsvPanel().checkThemeStyles();
         break;

      case NPPN_WORDSTYLESUPDATED:
         // Host 1.1.5+ emits this right after a theme / Style Configurator
         // change wipes the style slots - reload field styles immediately
         // instead of waiting for the next paint. The SCN_PAINTED sentinel
         // check above stays as the old-host (<= 1.1.4) path; the handler
         // is guarded and idempotent, so both paths may fire.
         dsvPanel().checkThemeStyles();
         break;

      case NPPN_FILECLOSED:
         dsvPanel().delDocInfo(static_cast<intptr_t>(notifyCode->nmhdr.idFrom));
         break;

      default:
         return;
   }
}

ND_EXPORT intptr_t messageProc(uint32_t, uintptr_t, intptr_t) { return 1; }
