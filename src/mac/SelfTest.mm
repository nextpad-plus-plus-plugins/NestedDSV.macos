// SelfTest - an in-process script runner for end-to-end checks in the real
// editor. Inert unless NESTEDDSV_SELFTEST_SCRIPT names a script file; results
// go to the NESTEDDSV_SELFTEST log. One command per line:
//   wait <ms>                 sample <index>            goto <line> <col>
//   info                      styles <line> <from> <to> folds <from> <to>
//   cmd <name>                clip                       doc
//   pref <key> <value>        log <text>                 extract <template>
//   pick <file type label>    setclip <text>             line <n>
#import <Cocoa/Cocoa.h>

#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "PluginDefinition.hpp"
#include "NestedDSVPanel.hpp"

#include <fstream>
#include <sstream>

static vector<string> g_lines;
static size_t g_next{};

static void runNext();

static void step(int delayMs) {
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW, static_cast<int64_t>(delayMs) * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ runNext(); });
}

static intptr_t cur(uint32_t msg, uintptr_t w = 0, intptr_t l = 0) { return sciSend(currentScintillaHandle(), msg, w, l); }

static void runCommand(const string& name) {
   NestedDSVPanel& p{ dsvPanel() };
   if (name == "panel") ToggleNestedDSVPanel();
   else if (name == "left") FieldLeft();
   else if (name == "right") FieldRight();
   else if (name == "copy") FieldCopy();
   else if (name == "paste") FieldPaste();
   else if (name == "jump") ShowJumpDialog();
   else if (name == "extract") ShowDataExtractDialog();
   else if (name == "config") ShowConfigDialog();
   else if (name == "themes") ShowThemeDialog();
   else if (name == "folds") p.onFoldDefine();
   else if (name == "fieldtypes") [[NDFieldTypeDialog shared] show];
   else if (name == "prefs") p.onPreferences();
   else if (name == "about") ShowAboutDialog();
   else if (name == "apply") p.onFoldApply();
   else if (name == "remove") p.onFoldRemove();
   else if (name == "toggle") p.onFoldToggle();
   else if (name == "foldall") p.foldLevelChosen(true, MAXBYTE_LEVEL);
   else if (name == "unfoldall") p.foldLevelChosen(false, MAXBYTE_LEVEL);
   else if (name == "clear") p.onClear();
   else if (name == "render") p.renderCurrentPage();
   else if (name == "visualize") p.visualizeFile("", true, true, true);
   else if (name == "hideall") hideAllDialogs();
   else if (name == "undo") cur(SCI_UNDO);
   else logLine("selftest: unknown cmd " + name);
}

static void runNext() {
   if (g_next >= g_lines.size()) {
      logLine("selftest: done");
      return;
   }
   string line{ g_lines[g_next++] };
   std::istringstream in(line);
   string op;
   in >> op;

   if (op.empty() || op[0] == '#') return runNext();

   if (op == "wait") {
      int ms{};
      in >> ms;
      return step(ms);
   }

   if (op == "sample") {
      size_t i{};
      in >> i;
      dsvPanel().loadSampleFile(i);
   }
   else if (op == "goto") {
      intptr_t l{}, c{};
      in >> l >> c;
      cur(SCI_GOTOPOS, cur(SCI_POSITIONFROMLINE, l) + c);
      cur(SCI_SCROLLCARET);
      dsvPanel().renderCurrentPage();
   }
   else if (op == "info") {
      logLine("info: " + U([dsvPanel().debugFieldInfo() stringByReplacingOccurrencesOfString:@"\n" withString:@" | "]));
   }
   else if (op == "styles") {
      intptr_t l{}, a{}, b{};
      in >> l >> a >> b;
      intptr_t s{ cur(SCI_POSITIONFROMLINE, l) };
      string out{ "styles " + std::to_string(l) + ":" };
      int last{ -1 };
      for (intptr_t c{ a }; c < b; ++c) {
         int st{ static_cast<int>(cur(SCI_GETSTYLEAT, s + c)) };
         if (st != last) out += " " + std::to_string(c) + "=" + std::to_string(st);
         last = st;
      }
      logLine(out);
   }
   else if (op == "folds") {
      intptr_t a{}, b{};
      in >> a >> b;
      char dp[64];
      snprintf(dp, sizeof(dp), "folds doc=%lx:", (long)cur(SCI_GETDOCPOINTER));
      string out{ dp };
      for (intptr_t l{ a }; l <= b; ++l) {
         int f{ static_cast<int>(cur(SCI_GETFOLDLEVEL, l)) };
         out += " " + std::to_string((f & SC_FOLDLEVELNUMBERMASK) - SC_FOLDLEVELBASE) + ((f & SC_FOLDLEVELHEADERFLAG) ? "H" : "");
         out += cur(SCI_GETLINEVISIBLE, l) ? "" : "~";
      }
      logLine(out);
   }
   else if (op == "setfold") {
      intptr_t l{};
      string hex;
      in >> l >> hex;
      intptr_t want{ static_cast<intptr_t>(std::stol(hex, nullptr, 16)) };
      intptr_t prev{ cur(SCI_SETFOLDLEVEL, static_cast<uintptr_t>(l), want) };
      intptr_t now{ cur(SCI_GETFOLDLEVEL, static_cast<uintptr_t>(l)) };
      Sci d{ currentSci() };
      d(SCI_SETFOLDLEVEL, static_cast<uintptr_t>(l), want);
      intptr_t nowDirect{ d(SCI_GETFOLDLEVEL, static_cast<uintptr_t>(l)) };
      char buf[160];
      snprintf(buf, sizeof(buf), "setfold %ld want=%lx prev=%lx now=%lx direct-now=%lx lexer=%ld", (long)l, (long)want, (long)prev,
               (long)now, (long)nowDirect, (long)cur(SCI_GETLEXER));
      logLine(buf);
   }
   else if (op == "lang") {
      int lang{};
      in >> lang;
      npp(NPPM_SETBUFFERLANGTYPE, static_cast<uintptr_t>(currentBufferId()), lang);
   }
   else if (op == "getlang") {
      logLine("lang=" + std::to_string(npp(NPPM_GETBUFFERLANGTYPE, static_cast<uintptr_t>(currentBufferId()))) +
              " lexer=" + std::to_string(cur(SCI_GETLEXER)));
   }
   else if (op == "cmd") {
      string name;
      in >> name;
      runCommand(name);
   }
   else if (op == "clip") {
      logLine("clip: [" + U([[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] ?: @"") + "]");
   }
   else if (op == "setclip") {
      string rest;
      std::getline(in, rest);
      if (!rest.empty() && rest[0] == ' ') rest.erase(0, 1);
      [[NSPasteboard generalPasteboard] clearContents];
      [[NSPasteboard generalPasteboard] setString:NSU(rest) forType:NSPasteboardTypeString];
   }
   else if (op == "doc") {
      intptr_t len{ cur(SCI_GETLENGTH) };
      string head(static_cast<size_t>(std::min<intptr_t>(len, 160)) + 1, '\0');
      Sci_TextRangeFull tr{ { 0, std::min<intptr_t>(len, 160) }, head.data() };
      cur(SCI_GETTEXTRANGEFULL, 0, reinterpret_cast<intptr_t>(&tr));
      string h{ head.c_str() };
      for (char& ch : h)
         if (ch == '\n') ch = '|';
         else if (ch == '\r') ch = '<';
         else if (ch == '\t') ch = '>';
      logLine("doc: path=[" + currentFullPath() + "] len=" + std::to_string(len) + " eol=" + std::to_string(cur(SCI_GETEOLMODE)) +
              " head=[" + h + "]");
   }
   else if (op == "line") {
      intptr_t l{};
      in >> l;
      intptr_t a{ cur(SCI_POSITIONFROMLINE, l) }, b{ cur(SCI_GETLINEENDPOSITION, l) };
      string t(static_cast<size_t>(b - a) + 1, '\0');
      Sci_TextRangeFull tr{ { a, b }, t.data() };
      cur(SCI_GETTEXTRANGEFULL, 0, reinterpret_cast<intptr_t>(&tr));
      logLine("line " + std::to_string(l) + ": [" + string{ t.c_str() } + "]");
   }
   else if (op == "pref") {
      string key, value;
      in >> key >> value;
      config().setPreference(key, Utils::NarrowToWide(value));
   }
   else if (op == "log") {
      string rest;
      std::getline(in, rest);
      logLine("---" + rest);
   }
   else if (op == "pick") {
      string rest;
      std::getline(in, rest);
      if (!rest.empty() && rest[0] == ' ') rest.erase(0, 1);
      logLine("pick [" + rest + "] " + (dsvPanel().debugPickFileType(NSU(rest)) ? "ok" : "NOT FOUND"));
   }
   else if (op == "extract") {
      string rest;
      std::getline(in, rest);
      if (!rest.empty() && rest[0] == ' ') rest.erase(0, 1);
      [[NDDataExtractDialog shared] selfTestRunTemplate:rest];
   }
   else {
      logLine("selftest: unknown op " + op);
   }

   step(150);
}

void startSelfTest() {
   const char* path{ getenv("NESTEDDSV_SELFTEST_SCRIPT") };
   if (!path || !*path) return;

   std::ifstream in(path);
   string line;
   while (std::getline(in, line)) g_lines.push_back(line);
   logLine("selftest: " + std::to_string(g_lines.size()) + " lines");
   step(1500);
}
