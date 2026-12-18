#import <Cocoa/Cocoa.h>

#include "Host.hpp"
#include "PluginDefinition.hpp"

#include <cstdlib>
#include <filesystem>
#include <fstream>

namespace fs = std::filesystem;

NppData nppData;

ConfigIO& config() {
   static ConfigIO io;
   return io;
}

intptr_t npp(uint32_t msg, uintptr_t wParam, intptr_t lParam) {
   if (!nppData._sendMessage) return 0;
   return nppData._sendMessage(nppData._nppHandle, msg, wParam, lParam);
}

NppHandle currentScintillaHandle() {
   return npp(NPPM_GETCURRENTVIEW) ? nppData._scintillaSecondHandle : nppData._scintillaMainHandle;
}

NppHandle otherScintillaHandle() {
   return npp(NPPM_GETCURRENTVIEW) ? nppData._scintillaMainHandle : nppData._scintillaSecondHandle;
}

intptr_t sciSend(NppHandle h, uint32_t msg, uintptr_t wParam, intptr_t lParam) {
   if (!nppData._sendMessage || !h) return 0;
   return nppData._sendMessage(h, msg, wParam, lParam);
}

Sci sciFor(NppHandle h) {
   Sci s{};
   s.fn = reinterpret_cast<SciFnDirect>(sciSend(h, SCI_GETDIRECTFUNCTION));
   s.ptr = static_cast<sptr_t>(sciSend(h, SCI_GETDIRECTPOINTER));
   if (!s.ptr) s.fn = nullptr;
   return s;
}

Sci currentSci() { return sciFor(currentScintillaHandle()); }

// Two panes are shown when the other view's editor is a different Scintilla
// (with routing off, both handles reach the same current editor).
bool splitViewActive() {
   intptr_t a{ sciSend(nppData._scintillaMainHandle, SCI_GETDIRECTPOINTER) };
   intptr_t b{ sciSend(nppData._scintillaSecondHandle, SCI_GETDIRECTPOINTER) };
   return a && b && a != b;
}

intptr_t currentBufferId() { return npp(NPPM_GETCURRENTBUFFERID); }

string currentFullPath() {
   char buf[4096]{};
   npp(NPPM_GETFULLCURRENTPATH, sizeof(buf), reinterpret_cast<intptr_t>(buf));
   return string{ buf };
}

wstring currentFileKey() {
   string path{ currentFullPath() };
   if (!path.empty()) return Utils::NarrowToWide(path);

   char key[64];
   snprintf(key, sizeof(key), "<untitled:%lx>", static_cast<unsigned long>(currentBufferId()));
   return Utils::NarrowToWide(key);
}

int editorDefaultBack() {
   NppHandle h{ currentScintillaHandle() };
   return h ? static_cast<int>(sciSend(h, SCI_STYLEGETBACK, STYLE_DEFAULT)) : 0xFFFFFF;
}

int editorDefaultFore() {
   NppHandle h{ currentScintillaHandle() };
   return h ? static_cast<int>(sciSend(h, SCI_STYLEGETFORE, STYLE_DEFAULT)) : 0x000000;
}

bool hostDarkMode() { return npp(NPPM_ISDARKMODEENABLED) != 0; }

string pluginHomeDir() {
   char buf[4096]{};
   npp(NPPM_GETPLUGINHOMEPATH, sizeof(buf), reinterpret_cast<intptr_t>(buf));
   return (fs::u8path(buf) / PLUGIN_FOLDER_NAME).u8string();
}

string pluginsConfigDir() {
   char buf[4096]{};
   npp(NPPM_GETPLUGINSCONFIGDIR, sizeof(buf), reinterpret_cast<intptr_t>(buf));
   return string{ buf };
}

void afterAsyncHost(std::function<bool()> ready, std::function<void()> fn, int tries) {
   if (ready()) {
      fn();
      return;
   }
   if (tries <= 0) {
      logLine("afterAsyncHost: gave up waiting for the host");
      return;
   }
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW, static_cast<int64_t>(50 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
      afterAsyncHost(ready, fn, tries - 1);
   });
}

const char* selftestLog() {
   const char* p{ getenv("NESTEDDSV_SELFTEST") };
   return (p && *p) ? p : nullptr;
}

void logLine(const string& text) {
   if (const char* log{ selftestLog() }) {
      std::ofstream o(fs::u8path(log), std::ios::binary | std::ios::app);
      o << text << "\n";
   }
}

int menuCmdId(int menuIndex) {
   if (menuIndex < 0 || menuIndex >= MI_COUNT) return 0;
   return pluginMenuItems[menuIndex]._cmdID;
}

void checkMenuItem(int menuIndex, bool check) {
   int id{ menuCmdId(menuIndex) };
   if (id) npp(NPPM_SETMENUITEMCHECK, static_cast<uintptr_t>(id), check);
}

void enableMenuItem(int menuIndex, bool enable) {
   NSMenuItem* item{ pluginMenuItem(menuIndex) };
   if (!item) return;
   item.menu.autoenablesItems = NO;
   item.enabled = enable;
}
