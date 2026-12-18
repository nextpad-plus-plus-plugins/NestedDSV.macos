// CoreTests - checks for the portable core over the upstream sample files and
// default configuration (args: <resources dir> <scratch dir>).
//
// Goldens come from upstream's own screenshot where one exists
// (images/plugin_panel.png: Cursor Position Data on an Apollo mission line);
// field positions are checked against an independent splitter, fold levels
// against the record hierarchy each sample's fold structure describes.

#include "ConfigIO.hpp"
#include "ConfigModels.hpp"
#include "FakeSci.hpp"
#include "Ini.hpp"
#include "VizEngine.hpp"

#include <chrono>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <sstream>

namespace fs = std::filesystem;

static int g_checks{}, g_failures{};

#define CHECK(cond)                                                                        \
   do {                                                                                    \
      ++g_checks;                                                                          \
      if (!(cond)) {                                                                       \
         ++g_failures;                                                                     \
         std::cerr << "FAIL " << __FILE__ << ":" << __LINE__ << ": " << #cond << "\n";     \
      }                                                                                    \
   } while (0)

#define CHECK_EQ(a, b)                                                                     \
   do {                                                                                    \
      ++g_checks;                                                                          \
      auto _va = (a);                                                                      \
      auto _vb = (b);                                                                      \
      if (!(_va == _vb)) {                                                                 \
         ++g_failures;                                                                     \
         std::cerr << "FAIL " << __FILE__ << ":" << __LINE__ << ": " << #a << " == " << #b \
                   << "\n   got: [" << show(_va) << "]\n  want: [" << show(_vb) << "]\n";   \
      }                                                                                    \
   } while (0)

static string show(const string& s) { return s; }
static string show(const wstring& s) { return Utils::WideToNarrow(s); }
template <typename T> static string show(const T& v) { return std::to_string(v); }

static string readFile(const fs::path& p) {
   std::ifstream in(p, std::ios::binary);
   std::stringstream ss;
   ss << in.rdbuf();
   return ss.str();
}

static void writeFile(const fs::path& p, const string& data) {
   std::ofstream out(p, std::ios::binary | std::ios::trunc);
   out.write(data.data(), static_cast<std::streamsize>(data.size()));
}

static fs::path g_res, g_tmp;

// The shipped default files carry extra trailing blank lines.
static string rtrimEol(string s) {
   while (!s.empty() && (s.back() == '\r' || s.back() == '\n')) s.pop_back();
   return s;
}

// ─────────────────────────────────────────────────────────────────────────────
// Ini: the private-profile semantics upstream relies on
// ─────────────────────────────────────────────────────────────────────────────
static void testIni() {
   fs::path f{ g_tmp / "ini_test.ini" };
   const string original{
      "; comment line\r\n"
      "[Base]\r\n"
      "Themes = Rainbow,Spectrum \r\n"
      "Quoted=\"  spaced  \"\r\n"
      "\r\n"
      "[Second]\r\n"
      "Key=one\r\n"
      "key=two\r\n"
      "\r\n" };
   writeFile(f, original);
   const string F{ f.string() };

   CHECK_EQ(ini::get(F, "base", "THEMES"), string{ "Rainbow,Spectrum" });
   CHECK_EQ(ini::get(F, "Base", "Quoted"), string{ "  spaced  " });
   CHECK_EQ(ini::get(F, "Second", "KEY"), string{ "one" });  // first match wins
   CHECK_EQ(ini::get(F, "Missing", "x", "dflt "), string{ "dflt" });
   CHECK_EQ(ini::get(F, "Base", "missing", "d"), string{ "d" });
   CHECK_EQ(ini::sections(F).size(), size_t{ 2 });
   CHECK_EQ(ini::keys(F, "Second").size(), size_t{ 2 });

   // Replace in place: everything else byte-for-byte.
   CHECK(ini::set(F, "Base", "Themes", "Lunar"));
   string after{ readFile(f) };
   string expected{ original };
   expected.replace(expected.find("Themes = Rainbow,Spectrum "), string{ "Themes = Rainbow,Spectrum " }.size(), "Themes=Lunar");
   CHECK_EQ(after, expected);

   // New key goes after the section's last non-blank line.
   CHECK(ini::set(F, "Base", "Added", "1"));
   CHECK(readFile(f).find("Quoted=\"  spaced  \"\r\nAdded=1\r\n\r\n[Second]") != string::npos);

   // New section appended with the file's line endings.
   CHECK(ini::set(F, "Third", "K", "V"));
   CHECK(readFile(f).find("\r\n[Third]\r\nK=V\r\n") != string::npos);
   CHECK_EQ(ini::get(F, "third", "k"), string{ "V" });

   CHECK(ini::deleteKey(F, "Second", "Key"));
   CHECK_EQ(ini::get(F, "Second", "Key"), string{ "two" });
   CHECK(ini::deleteSection(F, "Second"));
   CHECK_EQ(ini::get(F, "Second", "Key", "gone"), string{ "gone" });
   CHECK_EQ(ini::get(F, "Third", "K"), string{ "V" });

   // A new file is created with CRLF; LF files keep LF.
   fs::path g{ g_tmp / "ini_new.ini" };
   fs::remove(g);
   CHECK(ini::set(g.string(), "S", "A", "1"));
   CHECK_EQ(readFile(g), string{ "[S]\r\nA=1\r\n" });
   writeFile(g, "[S]\nA=1");
   CHECK(ini::set(g.string(), "S", "B", "2"));
   CHECK_EQ(readFile(g), string{ "[S]\nA=1\nB=2\n" });

   // The cache notices an external rewrite.
   writeFile(g, "[S]\nA=changed-by-someone-else\n");
   CHECK_EQ(ini::get(g.string(), "S", "A"), string{ "changed-by-someone-else" });
}

// ─────────────────────────────────────────────────────────────────────────────
// ConfigIO
// ─────────────────────────────────────────────────────────────────────────────
static string g_cfgDir;

static void initConfig(ConfigIO& io) {
   io.init(g_res.string(), g_cfgDir);
}

static fs::path cfgDir() { return fs::path(g_cfgDir) / "NestedDSV"; }

static void testConfigIO() {
   ConfigIO io;
   initConfig(io);

   fs::path dir{ cfgDir() };
   CHECK(fs::is_directory(dir / "Backup"));
   for (const char* f : { "Viewer.ini", "Themes.ini", "Preferences.ini", "FieldTypes.ini", "FoldStructs.ini" })
      CHECK(fs::is_regular_file(dir / f));
   // The release ships no default_Extracts.ini: upstream's copy fails silently
   // and the file appears with the first saved template.
   CHECK(!fs::exists(dir / "Extracts.ini"));
   CHECK_EQ(readFile(dir / "Viewer.ini"), readFile(g_res / "default_Viewer.ini"));

   vector<wstring> themes;
   CHECK_EQ(io.getThemesList(themes), 8);
   CHECK_EQ(themes[1], wstring{ L"Spectrum" });

   // Preferences round-trip.
   CHECK(io.getPreferenceBool(PREF_ADFT));                       // default Y
   CHECK(!io.getPreferenceBool(PREF_HOP_RT_NEXT_LEFT, false));
   CHECK_EQ(Utils::WideToNarrow(io.getPreference(PREF_FOLDLINE_COLOR)), string{ "008080" });
   CHECK(!io.getPreferenceBool(PREF_SHOW_CALLTIP, false));
   io.setPreferenceBool(PREF_SHOW_CALLTIP, true);
   CHECK(io.getPreferenceBool(PREF_SHOW_CALLTIP, false));
   io.setPreferenceBool(PREF_SHOW_CALLTIP, false);
   io.setPreferenceInt(PREF_CARET_FLASH, 3);
   CHECK_EQ(io.getPreferenceInt(PREF_CARET_FLASH, 5), 3);
   io.setPreferenceInt(PREF_CARET_FLASH, 1);

   // Delimiters: raw INI value vs. the character the engine splits on.
   io.userVizConfig();
   CHECK_EQ(io.getFileDelim("FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)", true), string{ "|" });
   CHECK_EQ(io.getFileDelim("FT004_PLANETS_&_MOONS_(US)", false), string{ "<US>" });
   CHECK_EQ(io.getFileDelim("FT004_PLANETS_&_MOONS_(US)", true), string{ "\x1F" });
   CHECK_EQ(io.getFileDelim("FT006_GEOLOGICAL_REGIONS_(2_COLONS)", true), string{ "::" });
   fs::path tabIni{ g_tmp / "tab.ini" };
   writeFile(tabIni, "[T]\r\nDelimiter=<TAB>\r\n");
   CHECK_EQ(io.getFileDelim("T", true, tabIni.string()), string{ "\t" });
   CHECK_EQ(io.getFileDelim("NO_SUCH_TYPE", true), string{});

   // setVizConfig: user file first, then the default file.
   CHECK_EQ(io.setVizConfig("FT005_GEOLOGICAL_REGIONS_(COMMA)"), 1);
   CHECK_EQ(io.setVizConfig("NO_SUCH_TYPE"), -1);

   // UTF-8 BOM and UTF-16 config files are rewritten as UTF-8 (with backup).
   fs::path bomFile{ g_tmp / "bom.ini" };
   writeFile(bomFile, "\xEF\xBB\xBF[Base]\r\nThemes=X\r\n");
   CHECK(io.fixIfNotUTF8File(Utils::NarrowToWide(bomFile.string())));
   CHECK_EQ(readFile(bomFile), string{ "[Base]\r\nThemes=X\r\n" });

   fs::path u16{ g_tmp / "utf16.ini" };
   const string ascii{ "[Base]\r\nThemes=\xE2\x98\x80 Sun\r\n" };  // "☀ Sun"
   wstring w{ Utils::NarrowToWide(ascii) };
   string le{ "\xFF\xFE" };
   for (wchar_t c : w) { le.push_back(static_cast<char>(c & 0xFF)); le.push_back(static_cast<char>((c >> 8) & 0xFF)); }
   writeFile(u16, le);
   CHECK(io.fixIfNotUTF8File(Utils::NarrowToWide(u16.string())));
   CHECK_EQ(readFile(u16), ascii);

   // Backup naming: <stem>_YYYYmmdd_HHMMSS<ext>
   size_t backups{};
   for (auto& e : fs::directory_iterator(dir / "Backup"))
      if (e.path().filename().string().rfind("bom_", 0) == 0 && e.path().extension() == ".ini") ++backups;
   CHECK(backups >= 1);

   wstring tmp;
   CHECK_EQ(io.getBackupTempFileName(tmp), 0);
   CHECK(fs::is_regular_file(Utils::WideToNarrow(tmp)));
   fs::remove(Utils::WideToNarrow(tmp));
}

// ─────────────────────────────────────────────────────────────────────────────
// ConfigModels: the shipped defaults round-trip byte-for-byte
// ─────────────────────────────────────────────────────────────────────────────
static void testModels() {
   ConfigIO io;
   initConfig(io);
   io.userVizConfig();

   const string vizText{ readFile(g_res / "default_Viewer.ini") };
   vector<FileTypeModel::FileType> fts{ FileTypeModel::loadAll(io, Utils::NarrowToWide((g_res / "default_Viewer.ini").string())) };
   CHECK_EQ(fts.size(), size_t{ 8 });
   CHECK_EQ(fts[0].delim, string{ "|" });
   CHECK_EQ(fts[3].delim, string{ "<US>" });   // kept as the token, as written back
   CHECK_EQ(fts[5].delim, string{ "::" });
   CHECK_EQ(fts[6].vRecTypes.size(), size_t{ 8 });
   wstring data, error;
   CHECK(FileTypeModel::toFile(fts, data, error));
   // Saving regenerates the codes from the labels: the hand-written
   // "..._(PIPE)" of the shipped file becomes "..._PIPE"; all else is identical.
   string expectViz{ vizText };
   for (const char* paren : { "(PIPE)", "(CARET)", "(US)", "(COMMA)", "(2_COLONS)", "(TILDE)" }) {
      string bare{ string{ paren }.substr(1, strlen(paren) - 2) };
      for (size_t at{}; (at = expectViz.find(paren, at)) != string::npos;) {
         // only inside codes: "[FT...]" headers and the FileTypes= list
         size_t lineStart{ expectViz.rfind('\n', at) + 1 };
         bool inCode{ expectViz.compare(lineStart, 3, "[FT") == 0 || expectViz.compare(lineStart, 10, "FileTypes=") == 0 };
         if (inCode) expectViz.replace(at, strlen(paren), bare);
         else at += strlen(paren);
      }
   }
   CHECK_EQ(rtrimEol(Utils::WideToNarrow(data)), rtrimEol(expectViz));
   CHECK(Utils::WideToNarrow(data).find("[FT001_APOLLO_MISSIONS_-_CREWED_PIPE]\r\nFileLabel=Apollo Missions - Crewed (Pipe)\r\n") != string::npos);

   const string themeText{ readFile(g_res / "default_Themes.ini") };
   auto themes{ ThemeModel::loadAll(io, Utils::NarrowToWide((g_res / "default_Themes.ini").string())) };
   CHECK_EQ(themes.size(), size_t{ 8 });
   CHECK_EQ(rtrimEol(Utils::WideToNarrow(ThemeModel::toFile(themes))), rtrimEol(themeText));

   const string foldText{ readFile(g_res / "default_FoldStructs.ini") };
   auto folds{ FoldModel::loadAll(io, Utils::NarrowToWide((g_res / "default_FoldStructs.ini").string())) };
   CHECK_EQ(folds.size(), size_t{ 8 });
   CHECK_EQ(rtrimEol(Utils::WideToNarrow(FoldModel::toFile(folds))), rtrimEol(foldText));
   CHECK_EQ(folds[6].vBlocks.size(), size_t{ 7 });
   CHECK_EQ(folds[6].vBlocks[1].hdrRec.label, wstring{ L"Kingdom Rank Record" });

   // File type code generation: non-ASCII dropped, punctuation -> spaces,
   // spaces collapsed to '_', upper-cased, FTnnn_ prefix; Delimiter follows
   // FileLabel.
   FileTypeModel::FileType ft{ FileTypeModel::newFileType() };
   ft.label = L"  ☀ Weird (Name).with  spaces  ";
   ft.delim = "<TAB>";
   wstring code, cfg;
   CHECK(FileTypeModel::toConfig(ft, 41, false, code, cfg, error));
   CHECK_EQ(code, wstring{ L"FT042_WEIRD_NAME_WITH_SPACES" });
   CHECK(cfg.find(L"[FT042_WEIRD_NAME_WITH_SPACES]\nFileLabel=  ☀ Weird (Name).with  spaces  \nDelimiter=<TAB>\nFileTheme=Spectrum\n") == 0);
   CHECK(cfg.find(L"REC001_FieldLabels=\n") != wstring::npos);
   CHECK(cfg.find(L"FieldWidths") == wstring::npos);

   FileTypeModel::FileType cl{ FileTypeModel::cloneFileType(fts[5]) };
   CHECK_EQ(cl.delim, string{ "::" });
   CHECK_EQ(cl.label, wstring{ L"Geological Regions (2 colons)_clone" });

   ft.vRecTypes[0].marker = L"^(unclosed";
   CHECK(!FileTypeModel::toConfig(ft, 0, false, code, cfg, error));
   CHECK(error.find(L"Record Type - Regex Key:") != wstring::npos);

   // Starts With <-> Regex Key
   CHECK_EQ(FileTypeModel::startsWithToRegex(L"H"), wstring{ L"^H" });
   CHECK_EQ(FileTypeModel::startsWithToRegex(L"A.B-C"), wstring{ L"^A\\.B\\-C" });
   CHECK_EQ(FileTypeModel::startsWithToRegex(L""), wstring{ L"." });
   CHECK_EQ(FileTypeModel::getOnlyStartsWith(L"^M"), wstring{ L"M" });
   CHECK_EQ(FileTypeModel::getOnlyStartsWith(L"^H\\|"), wstring{ L"" });

   CHECK_EQ(ThemeModel::styleConfig(3, StyleInfo{ 0x79F6FC, 0x385F0A, 1, 0 }), wstring{ L"BFBI_03=79F6FC 385F0A 10" });

   CHECK_EQ(FileTypeModel::codeKey("FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)"), string{ "APOLLO_MISSIONS_-_CREWED_PIPE" });
   CHECK_EQ(FileTypeModel::codeKey("FT009_APOLLO_MISSIONS_-_CREWED_PIPE"), string{ "APOLLO_MISSIONS_-_CREWED_PIPE" });
   CHECK_EQ(FileTypeModel::codeKey("FT004_PLANETS_&_MOONS_(US)"), string{ "PLANETS_&_MOONS_US" });
   CHECK(FileTypeModel::codeKey("FT006_GEOLOGICAL_REGIONS_(2_COLONS)") != FileTypeModel::codeKey("FT005_GEOLOGICAL_REGIONS_(COMMA)"));

   // After a File Type save the fold structures follow the regenerated codes
   // (upstream's regex match leaves them on the old "(PIPE)" codes).
   fs::path dir{ cfgDir() };
   fs::path savedViz{ g_tmp / "resync_viz.ini" }, savedFS{ g_tmp / "resync_fs.ini" };
   fs::copy_file(dir / "Viewer.ini", savedViz, fs::copy_options::overwrite_existing);
   fs::copy_file(dir / "FoldStructs.ini", savedFS, fs::copy_options::overwrite_existing);
   writeFile(dir / "Viewer.ini", Utils::WideToNarrow(data));
   ini::flush();
   io.userVizConfig();
   FoldModel::resyncFileTypes(io);
   CHECK_EQ(io.getFoldStructValueA("FS001", "FileType"), string{ "FT001_APOLLO_MISSIONS_-_CREWED_PIPE" });
   CHECK_EQ(io.getFoldStructValueA("FS004", "FileType"), string{ "FT004_PLANETS_&_MOONS_US" });
   CHECK_EQ(io.getFoldStructValueA("FS006", "FileType"), string{ "FT006_GEOLOGICAL_REGIONS_2_COLONS" });
   CHECK_EQ(io.getFoldStructValueA("FS008", "FileType"), string{ "FT008_LINNAEUS_TAXONOMY_TILDE" });
   // Renumbered type (moved to position 1): FT002_... -> FT001_...
   std::swap(fts[0], fts[1]);
   CHECK(FileTypeModel::toFile(fts, data, error));
   writeFile(dir / "Viewer.ini", Utils::WideToNarrow(data));
   ini::flush();
   FoldModel::resyncFileTypes(io);
   CHECK_EQ(io.getFoldStructValueA("FS002", "FileType"), string{ "FT001_APOLLO_MISSIONS_-_CREWED_CARET" });
   CHECK_EQ(io.getFoldStructValueA("FS001", "FileType"), string{ "FT002_APOLLO_MISSIONS_-_CREWED_PIPE" });
   fs::copy_file(savedViz, dir / "Viewer.ini", fs::copy_options::overwrite_existing);
   fs::copy_file(savedFS, dir / "FoldStructs.ini", fs::copy_options::overwrite_existing);
   ini::flush();
}

// ─────────────────────────────────────────────────────────────────────────────
// Engine helpers
// ─────────────────────────────────────────────────────────────────────────────
static string sample(const char* name) { return readFile(g_res / "Samples" / name); }

struct Rig {
   ConfigIO io;
   VizEngine eng{ io };
   FakeSci doc;
   string fileType;
   string delim;
   wstring theme;

   Rig(const string& text, const string& ft) : doc(text), fileType(ft) {
      initConfig(io);
      io.userVizConfig();
      io.setVizConfig(fileType);
      delim = io.getFileDelim(fileType, true);
      theme = io.getConfigWideChar(fileType, "FileTheme");
      eng.loadUsedThemes(doc.sci(), fileType, theme);
      eng.loadLexer(doc.sci(), fileType);
   }
   void render(intptr_t start, intptr_t end) { eng.applyLexer(doc.sci(), fileType, delim, theme, start, end); }
   VizEngine::CaretInfo info(intptr_t pos, bool calltip = false) {
      doc.caret = pos;
      intptr_t line{ doc.lineFromPos(pos) };
      render(line, line + 1);
      return eng.caretFieldInfo(doc.sci(), fileType, delim, line, line, calltip);
   }
   string lineText(intptr_t l) const { return doc.text().substr(doc.lineStart(l), doc.lineEnd(l) - doc.lineStart(l)); }
};

static intptr_t findLine(const FakeSci& d, const std::function<bool(const string&)>& pred) {
   for (intptr_t l{}; l < d.lineCount(); ++l)
      if (pred(d.text().substr(d.lineStart(l), d.lineEnd(l) - d.lineStart(l)))) return l;
   return -1;
}

// An independent field splitter for the goldens: [start, end) of each field.
static vector<std::pair<size_t, size_t>> splitRef(const string& line, const string& delim) {
   vector<std::pair<size_t, size_t>> out;
   size_t from{};
   while (true) {
      size_t at{ line.find(delim, from) };
      if (at == string::npos) {
         out.emplace_back(from, line.size());
         break;
      }
      out.emplace_back(from, at);
      from = at + delim.size();
   }
   return out;
}

// ─────────────────────────────────────────────────────────────────────────────
// Auto-detect File Type over all shipped samples
// ─────────────────────────────────────────────────────────────────────────────
static void testDetection() {
   const std::pair<const char*, const char*> expect[]{
      { "ApolloMissions-pipe.dsv", "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)" },
      { "ApolloMissions-caret.dsv", "FT002_APOLLO_MISSIONS_-_CREWED_(CARET)" },
      { "PlanetsMoons-pipe.dsv", "FT003_PLANETS_&_MOONS_(PIPE)" },
      { "PlanetsMoons-us.dsv", "FT004_PLANETS_&_MOONS_(US)" },
      { "GeoRegions-comma.dsv", "FT005_GEOLOGICAL_REGIONS_(COMMA)" },
      { "GeoRegions-dcolon.dsv", "FT006_GEOLOGICAL_REGIONS_(2_COLONS)" },
      { "Linaeus-pipe.dsv", "FT007_LINNAEUS_TAXONOMY_(PIPE)" },
      { "Linaeus-tilde.dsv", "FT008_LINNAEUS_TAXONOMY_(TILDE)" },
   };
   ConfigIO io;
   initConfig(io);
   for (const auto& e : expect) {
      FakeSci d{ sample(e.first) };
      VizEngine eng{ io };
      CHECK_EQ(eng.detectFileTypeByVizConfig(d.sci(), false), string{ e.second });
   }
   // A plain text document matches nothing.
   FakeSci plain{ "hello|world\r\n" };
   VizEngine eng{ io };
   CHECK_EQ(eng.detectFileTypeByVizConfig(plain.sci(), false), string{});
   CHECK_EQ(eng.detectFileTypeByVizConfig(plain.sci(), true), string{});
}

// ─────────────────────────────────────────────────────────────────────────────
// Styling and Cursor Position Data (images/plugin_panel.png)
// ─────────────────────────────────────────────────────────────────────────────
static void testApollo() {
   Rig r{ sample("ApolloMissions-pipe.dsv"), "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)" };

   CHECK_EQ(r.eng.recordInfo().size(), size_t{ 3 });
   CHECK_EQ(r.eng.themes().size(), size_t{ 1 });
   CHECK_EQ(r.eng.themes()[0].rangeStartIndex, FW_STYLE_THEMES_START_INDEX + 1);
   CHECK_EQ(r.eng.recordInfo()[1].fieldLabels.size(), size_t{ 16 });

   // The screenshot: caret on the 'i' of "USS Princeton".
   intptr_t line{ findLine(r.doc, [](const string& t) { return t.find("|USS Princeton|") != string::npos; }) };
   CHECK(line >= 0);
   intptr_t start{ r.doc.lineStart(line) };
   size_t ship{ r.lineText(line).find("USS Princeton") };
   auto ci{ r.info(start + static_cast<intptr_t>(ship) + 6) };
   CHECK(ci.shown);
   CHECK_EQ(ci.text, wstring{
      L"  Record Type: Mission Record\n"
      L"Record Field#: 12/16 [Cursor/Defined]\n"
      L"  Field Label: Splashdown Recovery Ship\n"
      L"  Field Start: 82\n"
      L"  Field Width: 13\n"
      L" Field Column: 7\n"
      L"    ANSI Byte: 0x69 [105]" });
   CHECK_EQ(r.eng.caretFieldIndex, 11);

   // Every field of the line in its theme slot, rotated per record type;
   // the delimiters keep the default style.
   const auto& th{ r.eng.themes()[0] };
   int shift{ (th.styleCount < 5) ? 1 : ((th.styleCount + 1) >> 1) - 1 };
   auto fields{ splitRef(r.lineText(line), "|") };
   CHECK_EQ(fields.size(), size_t{ 16 });
   bool styledOK{ true }, delimOK{ true };
   for (size_t i{}; i < fields.size(); ++i) {
      int want{ th.rangeStartIndex + static_cast<int>((i + shift) % th.styleCount) };
      styledOK &= r.doc.allStyled(start + fields[i].first, start + fields[i].second, want);
      if (i + 1 < fields.size()) delimOK &= r.doc.allStyled(start + fields[i].second, start + fields[i].second + 1, 0);
   }
   CHECK(styledOK);
   CHECK(delimOK);

   // The header line (first record type) uses no rotation.
   r.info(r.doc.lineStart(0));
   CHECK(r.doc.allStyled(0, 1, th.rangeStartIndex));

   // Caret on the delimiter after the field: still that field, marked ">>".
   intptr_t delimPos{ start + static_cast<intptr_t>(fields[11].second) };
   ci = r.info(delimPos);
   CHECK(ci.text.find(L"  Field Label: >>Splashdown Recovery Ship\n") != wstring::npos);
   CHECK(ci.text.find(L" Field Column: 14\n") != wstring::npos);
   CHECK(ci.text.find(L"ANSI Byte: 0x7C [124]") != wstring::npos);

   // Caret at the line end: the last field, past its end.
   ci = r.info(r.doc.lineEnd(line));
   CHECK(ci.text.find(L"Record Field#: 16/16 [Cursor/Defined]") != wstring::npos);
   CHECK(ci.text.find(L"Field Label: >>Lunar Sample Mass (kg) Acquired") != wstring::npos);
   CHECK(ci.text.find(L"ANSI Byte: 0xD [13]") != wstring::npos);

   // Calltip text carries the same data.
   ci = r.info(start + static_cast<intptr_t>(ship) + 6, true);
   CHECK(ci.calltipText.find("Field Label: Splashdown Recovery Ship") != string::npos);

   // Field Copy
   r.info(start + static_cast<intptr_t>(ship) + 2);
   r.eng.fieldCopy(r.doc.sci());
   CHECK_EQ(r.doc.clipboard, string{ "USS Princeton" });

   // Hop right: to the field's right edge, then the next field's right edge.
   r.info(start + static_cast<intptr_t>(ship) + 2);
   CHECK(r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex, false, true));
   CHECK_EQ(r.doc.caret, start + static_cast<intptr_t>(fields[11].second) - 1);
   r.info(r.doc.caret);
   CHECK(r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex, false, true));
   CHECK_EQ(r.doc.caret, start + static_cast<intptr_t>(fields[12].second) - 1);
   // Hop right with "next field's left edge" (Preferences): index + 1, left edge.
   r.info(start + static_cast<intptr_t>(ship) + 2);
   CHECK(r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex + 1, false, false));
   CHECK_EQ(r.doc.caret, start + static_cast<intptr_t>(fields[12].first));
   // Hop left from a field's left edge goes to the previous field's left edge.
   r.info(start + static_cast<intptr_t>(fields[11].first));
   CHECK(r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex, false, false));
   CHECK_EQ(r.doc.caret, start + static_cast<intptr_t>(fields[10].first));
   // Jump to Field 2 (Mission Name).
   CHECK(r.eng.moveToFieldEdge(r.doc.sci(), 1, true, false));
   CHECK_EQ(r.doc.caret, start + 2);
   // Hop right off the last field does nothing.
   r.info(r.doc.lineEnd(line) - 1);
   intptr_t before{ r.doc.caret };
   CHECK(!r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex, false, true));
   CHECK_EQ(r.doc.caret, before);
}

// Multi-character and control-character delimiters.
static void testDelimiters() {
   {
      Rig r{ sample("GeoRegions-dcolon.dsv"), "FT006_GEOLOGICAL_REGIONS_(2_COLONS)" };
      CHECK_EQ(r.delim, string{ "::" });
      intptr_t line{ findLine(r.doc, [](const string& t) { return t.rfind("N::North America::United States::", 0) == 0; }) };
      CHECK(line >= 0);
      intptr_t start{ r.doc.lineStart(line) };
      auto fields{ splitRef(r.lineText(line), "::") };
      CHECK_EQ(fields.size(), size_t{ 13 });
      // Caret on the second ':' of the delimiter after "United States".
      auto ci{ r.info(start + static_cast<intptr_t>(fields[2].second) + 1) };
      CHECK(ci.text.find(L"Record Type: Nation Record\n") != wstring::npos);
      CHECK(ci.text.find(L"Record Field#: 3/13 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"Field Label: >>Country Name") != wstring::npos);
      CHECK(ci.text.find(L"  Field Start: " + to_wstring(fields[2].first + 1) + L"\n") != wstring::npos);
      CHECK(ci.text.find(L"  Field Width: 13\n") != wstring::npos);
      // Both delimiter bytes unstyled, the fields styled.
      CHECK(r.doc.allStyled(start + fields[2].second, start + fields[2].second + 2, 0));
      CHECK(!r.doc.allStyled(start + fields[3].first, start + fields[3].second, 0));
      r.info(start + static_cast<intptr_t>(fields[3].first) + 1);
      r.eng.fieldCopy(r.doc.sci());
      CHECK_EQ(r.doc.clipboard, string{ "US" });
   }
   {
      Rig r{ sample("PlanetsMoons-us.dsv"), "FT004_PLANETS_&_MOONS_(US)" };
      CHECK_EQ(r.delim, string{ "\x1F" });
      intptr_t line{ findLine(r.doc, [](const string& t) { return t.rfind("P\x1F" "Earth\x1F", 0) == 0; }) };
      CHECK(line >= 0);
      intptr_t start{ r.doc.lineStart(line) };
      auto ci{ r.info(start + 2) };
      CHECK(ci.text.find(L"Record Type: Planet Record\n") != wstring::npos);
      CHECK(ci.text.find(L"Record Field#: 2/7 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"Field Label: Planet Name\n") != wstring::npos);
      CHECK(ci.text.find(L"Field Width: 5\n") != wstring::npos);
      ci = r.info(start + 1);
      CHECK(ci.text.find(L"ANSI Byte: 0x1F [31]") != wstring::npos);
      CHECK(ci.text.find(L"Field Label: >>Record Type\n") != wstring::npos);
   }
}

// Field edge cases on a purpose-built file type.
static void withViewerIni(const string& ini, const std::function<void()>& body) {
   fs::path dir{ cfgDir() };
   fs::path saved{ g_tmp / "viewer_saved.ini" };
   fs::copy_file(dir / "Viewer.ini", saved, fs::copy_options::overwrite_existing);
   writeFile(dir / "Viewer.ini", ini);
   ini::flush();
   body();
   fs::copy_file(saved, dir / "Viewer.ini", fs::copy_options::overwrite_existing);
   ini::flush();
}

static void testEdgeCases() {
   const string ini{
      "[Base]\r\nFileTypes=FT001_E\r\n\r\n[FT001_E]\r\nFileLabel=E\r\nDelimiter=|\r\nFileTheme=Spectrum\r\n"
      "RecordTypes=REC001,REC002\r\n"
      "REC001_Label=Any\r\nREC001_Marker=^[^#]\r\nREC001_FieldLabels=A,B,C,D\r\n"
      "REC002_Label=Bare\r\nREC002_Marker=^#\r\nREC002_FieldLabels=\r\n" };

   withViewerIni(ini, [] {
      const string text{
         "|x|y|z\r\n"          // 0: empty first field at the document start
         "R1||c|d\r\n"         // 1: empty middle field
         "R2|b|\r\n"           // 2: empty last field, D missing
         "R3|b|c|d|e|f\r\n"    // 3: two fields more than defined
         "\r\n"                // 4: blank
         "#bare\r\n" };        // 5: record type without fields
      Rig r{ text, "FT001_E" };
      CHECK_EQ(r.delim, string{ "|" });
      r.render(0, r.doc.lineCount());

      // 0: the empty first field is field 1 with width 0 (upstream's wrap).
      auto ci{ r.info(0) };
      CHECK(ci.text.find(L"Record Field#: 1/4 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"Field Label: >>A\n") != wstring::npos);
      CHECK(ci.text.find(L"Field Width: 0\n") != wstring::npos);
      CHECK_EQ(r.eng.caretFieldStartPositions[0], 0);
      CHECK_EQ(r.eng.caretFieldEndPositions[0], -1);
      CHECK_EQ(r.eng.caretFieldStartPositions[1], 1);
      r.doc.clipboard = "unchanged";
      r.eng.fieldCopy(r.doc.sci());
      CHECK_EQ(r.doc.clipboard, string{ "unchanged" });

      // 1: the empty middle field, then pasting into it (one undo step).
      intptr_t s1{ r.doc.lineStart(1) };
      ci = r.info(s1 + 3);
      CHECK(ci.text.find(L"Record Field#: 2/4 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"Field Width: 0\n") != wstring::npos);
      r.eng.fieldPaste(r.doc.sci(), L"QQ");
      CHECK_EQ(r.lineText(1), string{ "R1|QQ|c|d" });
      CHECK_EQ(r.doc.undoDepth, 0);
      // Paste over a non-empty field replaces it whole (no padding).
      r.info(s1 + 7);
      CHECK_EQ(r.eng.caretFieldIndex, 2);
      r.eng.fieldPaste(r.doc.sci(), L"longer");
      CHECK_EQ(r.lineText(1), string{ "R1|QQ|longer|d" });

      // 2: D is not on the line: no edges, no hop there, not extracted.
      intptr_t s2{ r.doc.lineStart(2) };
      ci = r.info(s2 + 3);
      CHECK_EQ(r.eng.caretFieldsReached, 3);
      intptr_t lp{}, w{};
      CHECK_EQ(r.eng.getFieldEdges(3, lp, w), -1);
      CHECK_EQ(r.eng.getFieldEdges(2, lp, w), 0);
      CHECK_EQ(lp, s2 + 5);
      CHECK_EQ(w, intptr_t{ 0 });
      ci = r.info(s2 + 5);    // the line end = the empty field C
      CHECK(ci.text.find(L"Record Field#: 3/4 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"Field Label: >>C\n") != wstring::npos);
      CHECK(r.eng.moveToFieldEdge(r.doc.sci(), 2, false, true));   // already at C's (only) edge
      CHECK_EQ(r.doc.caret, s2 + 5);

      // 3: data past the defined fields takes the EOL style.
      intptr_t s3{ r.doc.lineStart(3) };
      r.info(s3);
      int eolStyle{ r.eng.themes()[0].rangeStartIndex - 1 };
      CHECK(r.doc.allStyled(s3 + 10, s3 + 13, eolStyle));   // "e|f"
      CHECK(!r.doc.allStyled(s3 + 7, s3 + 8, eolStyle));    // "d"
      ci = r.info(s3 + 11);
      CHECK(ci.text.find(L"Record Field#: _/4 [Cursor/Defined]") != wstring::npos);
      CHECK(ci.text.find(L"<Overflow>") != wstring::npos || ci.text.find(L"Overflow") != wstring::npos);
      CHECK_EQ(r.eng.caretFieldIndex, -1);

      // 4: blank line: no record, hops do not move the caret.
      intptr_t s4{ r.doc.lineStart(4) };
      ci = r.info(s4);
      CHECK_EQ(ci.text.substr(0, 12), wstring{ L"<Blank Line>" });
      CHECK(!r.eng.moveToFieldEdge(r.doc.sci(), r.eng.caretFieldIndex, false, true));
      CHECK_EQ(r.doc.caret, s4);

      // 5: a record type with no fields is matched but not styled.
      intptr_t s5{ r.doc.lineStart(5) };
      ci = r.info(s5 + 1);
      CHECK(ci.text.find(L"Record Type: Bare\n") != wstring::npos);
      CHECK(ci.text.find(L"Record Field#: _/0") != wstring::npos);
      CHECK(r.doc.allStyled(s5, s5 + 5, 0));

      // Extraction over the same lines.
      const auto& RI{ r.eng.recordInfo() };
      vector<VizEngine::LineItemInfo> items{ { L"[", 0, 0, L"]" }, { L"<", 0, 3, L">" } };
      wstring out{ r.eng.extractData(r.doc.sci(), r.delim, RI, items, false) };
      CHECK_EQ(out, wstring{ L"[]<z>\n[R1]<d>\n[R2]\n[R3]<d>\n" });
      items = { { L"", 0, 2, L";" } };
      out = r.eng.extractData(r.doc.sci(), r.delim, RI, items, false);
      CHECK_EQ(out, wstring{ L"y;\nlonger;\n;\nc;\n" });
   });
}

// ─────────────────────────────────────────────────────────────────────────────
// Folding
// ─────────────────────────────────────────────────────────────────────────────
static int lvl(const FakeSci& d, intptr_t line) { return (d.foldLevels[line] & SC_FOLDLEVELNUMBERMASK) - SC_FOLDLEVELBASE; }
static bool hdr(const FakeSci& d, intptr_t line) { return (d.foldLevels[line] & SC_FOLDLEVELHEADERFLAG) != 0; }

// Every line's (header, level) from its first character.
static bool foldsByMarker(Rig& r, const std::map<char, std::pair<bool, int>>& want) {
   bool ok{ true };
   const string& t{ r.doc.text() };
   for (intptr_t l{}; l < r.doc.lineCount(); ++l) {
      if (r.doc.lineEnd(l) == r.doc.lineStart(l)) continue;
      auto it{ want.find(t[r.doc.lineStart(l)]) };
      if (it == want.end()) continue;
      bool good{ hdr(r.doc, l) == it->second.first && lvl(r.doc, l) == it->second.second };
      if (!good) std::cerr << "  fold mismatch line " << l + 1 << " '" << t[r.doc.lineStart(l)] << "' hdr " << hdr(r.doc, l)
                           << " lvl " << lvl(r.doc, l) << "\n";
      ok &= good;
   }
   return ok;
}

static void testFolding() {
   {
      Rig r{ sample("ApolloMissions-pipe.dsv"), "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)" };
      vector<FoldingInfo> fi;
      r.io.getFoldStructFoldingInfo(L"FS001", fi);
      CHECK_EQ(fi.size(), size_t{ 2 });
      CHECK(r.eng.applyFolding(r.doc.sci(), fi));
      CHECK(foldsByMarker(r, { { 'H', { true, 0 } }, { 'M', { true, 1 } }, { 'C', { false, 2 } } }));

      // Fold level 1 (the missions), then unfold all.
      VizEngine::expandFoldLevel(r.doc.sci(), false, 1);
      intptr_t m{ findLine(r.doc, [](const string& s) { return !s.empty() && s[0] == 'M'; }) };
      CHECK(!r.doc.foldExpanded[m]);
      CHECK(r.doc.foldExpanded[0]);
      VizEngine::expandFoldLevel(r.doc.sci(), true, MAXBYTE_LEVEL);
      CHECK(r.doc.foldExpanded[m]);
      // Toggle Line on a crew line folds its mission.
      r.doc.caret = r.doc.lineStart(m + 1) + 3;
      CHECK(VizEngine::toggleFolding(r.doc.sci()));
      CHECK(!r.doc.foldExpanded[m]);
      VizEngine::removeFolding(r.doc.sci());
      CHECK(r.doc.foldExpanded[m]);
      CHECK_EQ(r.doc.foldLevels[m], static_cast<int>(SC_FOLDLEVELBASE));
   }
   {
      Rig r{ sample("GeoRegions-dcolon.dsv"), "FT006_GEOLOGICAL_REGIONS_(2_COLONS)" };
      vector<FoldingInfo> fi;
      r.io.getFoldStructFoldingInfo(L"FS006", fi);
      CHECK(r.eng.applyFolding(r.doc.sci(), fi));
      CHECK(foldsByMarker(r, { { 'H', { true, 0 } }, { 'C', { true, 1 } }, { 'N', { true, 2 } }, { 'S', { false, 3 } } }));
   }
   {
      Rig r{ sample("Linaeus-tilde.dsv"), "FT008_LINNAEUS_TAXONOMY_(TILDE)" };
      vector<FoldingInfo> fi;
      r.io.getFoldStructFoldingInfo(L"FS008", fi);
      CHECK_EQ(fi.size(), size_t{ 7 });
      CHECK(r.eng.applyFolding(r.doc.sci(), fi));
      CHECK(foldsByMarker(r, { { 'H', { true, 0 } }, { 'K', { true, 1 } }, { 'P', { true, 2 } }, { 'C', { true, 3 } },
                               { 'O', { true, 4 } }, { 'F', { true, 5 } }, { 'G', { true, 6 } }, { 'S', { false, 7 } } }));
   }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data Extraction
// ─────────────────────────────────────────────────────────────────────────────
static int fieldIndex(const VizEngine::RecordInfo& RI, const wstring& label) {
   for (size_t i{}; i < RI.fieldLabels.size(); ++i)
      if (RI.fieldLabels[i] == label) return static_cast<int>(i);
   return -1;
}

static void testExtraction() {
   Rig r{ sample("ApolloMissions-caret.dsv"), "FT002_APOLLO_MISSIONS_-_CREWED_(CARET)" };
   const auto& RI{ r.eng.recordInfo() };
   CHECK_EQ(RI[1].label, wstring{ L"Mission Record" });
   CHECK_EQ(RI[2].label, wstring{ L"Crew Record" });

   vector<VizEngine::LineItemInfo> items{
      { L"\n", 1, fieldIndex(RI[1], L"Mission Name"), L": " },
      { L"", 1, fieldIndex(RI[1], L"Splashdown Recovery Ship"), L"" },
      { L"  ", 2, fieldIndex(RI[2], L"Full Name"), L" (" },
      { L"", 2, fieldIndex(RI[2], L"Mission Role"), L")" },
   };
   for (auto& it : items) CHECK(it.fieldType >= 0);

   wstring out{ r.eng.extractData(r.doc.sci(), r.delim, RI, items, true) };
   CHECK(out.rfind(L"\nApollo 7: USS Essex\n"
                   L"  Walter M. Schirra (Commander)\n"
                   L"  Donn F. Eisele (Command Module Pilot)\n"
                   L"  R. Walter Cunningham (Lunar Module Pilot)\n"
                   L"\nApollo 8: USS Yorktown\n", 0) == 0);
   // 11 missions + 33 crew lines, as the header record says.
   size_t lines{};
   for (wchar_t c : out) lines += (c == L'\n');
   CHECK_EQ(lines, size_t{ 11 * 2 + 33 });
}

// ─────────────────────────────────────────────────────────────────────────────
// Robustness / performance
// ─────────────────────────────────────────────────────────────────────────────
static void testLimits() {
   // A record line at the 32767-byte limit with thousands of fields.
   string longLine{ "M" };
   while (longLine.size() + 8 < static_cast<size_t>(FW_LINE_MAX_LENGTH - 2)) longLine += "|abcdefg";
   Rig r{ longLine + "\r\n", "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)" };
   auto t0{ std::chrono::steady_clock::now() };
   r.render(0, 1);
   auto ms{ std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0).count() };
   CHECK(r.doc.styles[0] != 0);
   CHECK(r.doc.styles[longLine.size() - 1] != 0);   // past the 16 fields: EOL style
   std::cout << "  32K-byte record line styled in " << ms << " ms\n";

   // Folding ~60k lines (the taxonomy sample repeated).
   string tax{ sample("Linaeus-pipe.dsv") };
   string body{ tax.substr(tax.find('\n') + 1) };
   string big{ tax.substr(0, tax.find('\n') + 1) };
   while (big.size() < 2'500'000) big += body;
   Rig bigRig{ big, "FT007_LINNAEUS_TAXONOMY_(PIPE)" };
   vector<FoldingInfo> fi;
   bigRig.io.getFoldStructFoldingInfo(L"FS007", fi);
   t0 = std::chrono::steady_clock::now();
   CHECK(bigRig.eng.applyFolding(bigRig.doc.sci(), fi));
   ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0).count();
   std::cout << "  applyFolding over " << bigRig.doc.lineCount() << " lines: " << ms << " ms\n";
   CHECK(ms < 5000);
}

int main(int argc, char** argv) {
   if (argc < 3) {
      std::cerr << "usage: ndsv_core_tests <resources dir> <scratch dir>\n";
      return 2;
   }
   g_res = argv[1];
   g_tmp = argv[2];
   fs::remove_all(g_tmp / "cfg");
   fs::create_directories(g_tmp / "cfg");
   g_cfgDir = (g_tmp / "cfg").string();

   testIni();
   testConfigIO();
   testModels();
   testDetection();
   testApollo();
   testDelimiters();
   testEdgeCases();
   testFolding();
   testExtraction();
   testLimits();

   std::cout << g_checks << " checks, " << g_failures << " failures\n";
   return g_failures == 0 ? 0 : 1;
}
