// Host - the Nextpad++ (macOS) plugin API as the port uses it.
#pragma once

#include "Scintilla.h"
#include "NppPluginInterfaceMac.h"

#include "ConfigIO.hpp"

#include <functional>

#undef SendMessage

extern NppData nppData;
ConfigIO& config();

intptr_t npp(uint32_t msg, uintptr_t wParam = 0, intptr_t lParam = 0);

// GetCurrentScintilla(): the focused editor's view handle (main / sub; with
// "Route plugin messages to split view editors" both address their pane).
NppHandle currentScintillaHandle();
NppHandle otherScintillaHandle();
intptr_t sciSend(NppHandle h, uint32_t msg, uintptr_t wParam = 0, intptr_t lParam = 0);
// The editor behind a view handle, addressed through Scintilla's direct
// function for one synchronous operation.
Sci sciFor(NppHandle h);
Sci currentSci();
bool splitViewActive();

intptr_t currentBufferId();
string currentFullPath();
// Upstream keys per-document state by the full path (GETFULLCURRENTPATH).
// Untitled tabs report an empty path on this host (Windows: "new 1"), so they
// are keyed by their buffer id instead.
wstring currentFileKey();

int editorDefaultBack();
int editorDefaultFore();
bool hostDarkMode();

string pluginHomeDir();       // .../plugins/NestedDSV
string pluginsConfigDir();    // .../plugins/Config

// Runs fn once ready() holds, polling on the main queue (NPPM_DOOPEN and
// NPPM_MENUCOMMAND complete asynchronously on this host).
void afterAsyncHost(std::function<bool()> ready, std::function<void()> fn, int tries = 40);

// NESTEDDSV_SELFTEST=<log>: alerts and URL opens are logged, not shown.
const char* selftestLog();
void logLine(const string& text);

// Plugin menu (FuncItem index -> host command id / NSMenuItem)
int menuCmdId(int menuIndex);
void checkMenuItem(int menuIndex, bool check);
void enableMenuItem(int menuIndex, bool enable);
