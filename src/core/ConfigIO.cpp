#include "ConfigIO.hpp"
#include "Ini.hpp"

#include <stdlib.h>
#include <time.h>
#include <unistd.h>

#include <filesystem>
#include <fstream>
#include <regex>
#include <sstream>

namespace fs = std::filesystem;

namespace {

bool fileExists(const string& path) {
   std::error_code ec;
   return fs::is_regular_file(fs::u8path(path), ec);
}

void ensureDir(const string& path) {
   std::error_code ec;
   if (!fs::is_directory(fs::u8path(path), ec)) fs::create_directories(fs::u8path(path), ec);
}

string joinPath(const string& dir, const string& name) {
   return (fs::u8path(dir) / fs::u8path(name)).u8string();
}

string W2N(const wstring& w) { return Utils::WideToNarrow(w); }
wstring N2W(const string& s) { return Utils::NarrowToWide(s); }

}  // namespace

void ConfigIO::init(const string& pluginDir, const string& pluginsConfigDir) {
   // If no existing config path, create it
   ensureDir(pluginsConfigDir);

   // If no existing config folder for this plugin, create it
   pluginConfigDir = joinPath(pluginsConfigDir, "NestedDSV");
   ensureDir(pluginConfigDir);

   // If no existing config backup folder for this plugin, create it
   pluginConfigBackupDir = joinPath(pluginConfigDir, "Backup");
   ensureDir(pluginConfigBackupDir);

   // Reconcile config files
   const wstring sDefaultPrefix{ L"default_" };

   // Rename any existing Themes.dat file to Themes.ini
   string sThemeDatFile{ joinPath(pluginConfigDir, "Themes.dat") };
   string sThemeIniFile{ joinPath(pluginConfigDir, "Themes.ini") };
   if (fileExists(sThemeDatFile) && !fileExists(sThemeIniFile)) {
      std::error_code ec;
      fs::rename(fs::u8path(sThemeDatFile), fs::u8path(sThemeIniFile), ec);
   }

   // If config files are missing, copy them from the plugins folder
   for (int i{}; i < CONFIG_FILE_COUNT; ++i) {
      string sConfigFile{ joinPath(pluginConfigDir, W2N(CONFIG_FILES[i])) };
      WCONFIG_FILE_PATHS[i] = N2W(sConfigFile);
      CONFIG_FILE_PATHS[i] = sConfigFile;

      if (!fileExists(sConfigFile)) {
         string sDefaultsFile{ joinPath(pluginDir, W2N(sDefaultPrefix + CONFIG_FILES[i])) };
         std::error_code ec;
         fs::copy_file(fs::u8path(sDefaultsFile), fs::u8path(sConfigFile), fs::copy_options::skip_existing, ec);
      }
   }

   // initialize instance variables
   userVizConfig();
   defaultConfigFile = N2W(joinPath(pluginDir, W2N(sDefaultPrefix + CONFIG_FILES[CONFIG_VIZ])));
   defaultThemeFile = N2W(joinPath(pluginDir, W2N(sDefaultPrefix + CONFIG_FILES[CONFIG_THEMES])));
   defaultFoldStructFile = N2W(joinPath(pluginDir, W2N(sDefaultPrefix + CONFIG_FILES[CONFIG_FOLDSTRUCTS])));
}

int ConfigIO::setVizConfig(const string& docFileType) {
   int sectionCount{};
   string sectionList{};

   if (docFileType.empty()) {
      userVizConfig();
      return 0;
   }

   sectionCount = getConfigAllSections(sectionList, CONFIG_FILE_PATHS[CONFIG_VIZ]);
   if (sectionCount > 0 && sectionList.find(docFileType) != string::npos) {
      userVizConfig();
      return 1;
   }

   sectionCount = getConfigAllSections(sectionList, W2N(defaultConfigFile));
   if (sectionCount > 0 && sectionList.find(docFileType) != string::npos) {
      defaultVizConfig();
      return 2;
   }

   userVizConfig();
   return -1;
}

void ConfigIO::userVizConfig() {
   wCurrentConfigFile = WCONFIG_FILE_PATHS[CONFIG_VIZ];
   currentConfigFile = CONFIG_FILE_PATHS[CONFIG_VIZ];

   wCurrentThemeFile = WCONFIG_FILE_PATHS[CONFIG_THEMES];
   wCurrentFoldStructFile = WCONFIG_FILE_PATHS[CONFIG_FOLDSTRUCTS];
}

void ConfigIO::defaultVizConfig() {
   wCurrentConfigFile = defaultConfigFile;
   currentConfigFile = W2N(defaultConfigFile);

   wCurrentThemeFile = defaultThemeFile;
   wCurrentFoldStructFile = defaultFoldStructFile;
}

wstring ConfigIO::getConfigFile(CF_TYPES cfType) {
   if (cfType < 0 || cfType >= CONFIG_FILE_COUNT) return L"";

   return WCONFIG_FILE_PATHS[cfType];
}

wstring ConfigIO::getActiveConfigFile(CF_TYPES cfType) {
   switch (cfType) {
   case CONFIG_VIZ:
      return wCurrentConfigFile;
   case CONFIG_THEMES:
      return wCurrentThemeFile;
   case CONFIG_FOLDSTRUCTS:
      return wCurrentFoldStructFile;
   default:
      return WCONFIG_FILE_PATHS[cfType];
   }
}

string ConfigIO::getConfigStringA(const string& section, const string& key, const string& defaultVal, string file) const {
   if (file.empty()) file = currentConfigFile;

   return ini::get(file, section, key, defaultVal);
}

string ConfigIO::getConfigStringA(const wstring& section, const string& key, const string& defaultVal, wstring file) const {
   return getConfigStringA(W2N(section), key, defaultVal, W2N(file));
}

wstring ConfigIO::getConfigWideChar(const string& section, const string& key, const string& defaultVal, string file) const {
   return N2W(getConfigStringA(section, key, defaultVal, file));
}

wstring ConfigIO::getConfigWideChar(const wstring& section, const string& key, const string& defaultVal, wstring file) const {
   return N2W(getConfigStringA(section, key, defaultVal, file));
}

void ConfigIO::setConfigStringA(const string& section, const string& key, const string& value, string file) const {
   if (file.empty()) file = currentConfigFile;

   ini::set(file, section, key, value);
}

void ConfigIO::setConfigMultiByte(const string& section, const string& key, const wstring& value, string file) const {
   setConfigStringA(section, key, W2N(value), file);
}

int ConfigIO::getConfigInt(const string& section, const string& key, const int& defaultVal, string file) const {
   string defVal{ to_string(defaultVal) };
   return Utils::StringtoInt(getConfigStringA(section, key, defVal, file));
}

int ConfigIO::getConfigInt(const wstring& section, const string& key, const int& defaultVal, wstring file) const {
   string defVal{ to_string(defaultVal) };
   return Utils::StringtoInt(getConfigStringA(section, key, defVal, file));
}

string ConfigIO::getFileDelim(const string& section, const bool rawVal, string file) const {
   string delim{ getConfigStringA(section, "Delimiter", "", file) };

   if (rawVal) {
      if (delim == "<TAB>")
         delim = "\x09";
      else if (delim == "<US>")
         delim = "\x1F";
   }

   return delim;
}

wstring ConfigIO::getStyleValue(const wstring& theme, const string& styleName, wstring file) const {
   return getConfigWideChar(theme, styleName, "", (file.empty()) ? wCurrentThemeFile : file);
}

void ConfigIO::getFullStyle(const wstring& theme, const string& styleName, StyleInfo& style, wstring file) const {
   wstring val = getStyleValue(theme, styleName, file);

   if (val.length() < 16) {
      style.backColor = editorDefaultBack();
      style.foreColor = editorDefaultFore();
      style.bold = 1;
      style.italics = 1;
      return;
   }

   style.backColor = Utils::StringtoInt(val.substr(0, 6), 16);
   style.foreColor = Utils::StringtoInt(val.substr(7, 6), 16);
   style.bold = Utils::StringtoInt(val.substr(14, 1));
   style.italics = Utils::StringtoInt(val.substr(15, 1));
}

string ConfigIO::getFieldStyleText(const wstring& fieldName) const {
   return getConfigStringA("Styles", W2N(fieldName), "", CONFIG_FILE_PATHS[CONFIG_FIELD_TYPES]);
}

void ConfigIO::parseFieldStyle(const string& styleText, StyleInfo& style) {
   if (styleText.length() != 16) return;

   style.backColor = Utils::StringtoInt(styleText.substr(0, 6), 16);
   style.foreColor = Utils::StringtoInt(styleText.substr(7, 6), 16);
   style.bold = Utils::StringtoInt(styleText.substr(14, 1));
   style.italics = Utils::StringtoInt(styleText.substr(15, 1));
}

int ConfigIO::getFoldStructCount(wstring file) const {
   if (file.empty()) file = wCurrentFoldStructFile;

   return Utils::StringtoInt(getConfigStringA(L"Base", "FoldStructCount", "0", file));
}

string ConfigIO::getFoldStructValueA(string foldStructType, string key, wstring file) const {
   if (file.empty()) file = wCurrentFoldStructFile;

   return getConfigStringA(foldStructType, key, "", W2N(file));
}

string ConfigIO::getFoldStructValue(wstring foldStructType, string key, wstring file) const {
   if (file.empty()) file = wCurrentFoldStructFile;

   return getConfigStringA(foldStructType, key, "", file);
}

void ConfigIO::getFoldStructFoldingInfo(wstring foldStructType, vector<FoldingInfo>& vFoldInfo, wstring file) {
   if (file.empty()) file = wCurrentFoldStructFile;

   string headerRecs{ getFoldStructValue(foldStructType, "HeaderRecords", file) };
   vector<string> headerRecList{};
   int headerCount{ Tokenize(headerRecs, headerRecList) };

   vFoldInfo.clear();
   vFoldInfo.resize(headerCount);

   for (int i{}; i < headerCount; ++i) {
      int recTypeIndex{ Utils::StringtoInt(headerRecList[i].substr(3)) };

      vFoldInfo[i].recTypeIndex = recTypeIndex;
      vFoldInfo[i].priority = getConfigInt(foldStructType, headerRecList[i] + "_Priority", 0, file);
      vFoldInfo[i].recursive = (getConfigStringA(foldStructType, headerRecList[i] + "_Recursive", "N", file) == "Y");
      vFoldInfo[i].endRecords = getConfigWideChar(foldStructType, headerRecList[i] + "_EndRecords", "", file);
   }
}

wstring ConfigIO::getPreference(const string key, const string defaultVal) const {
   return getConfigWideChar("Preferences", key, defaultVal, CONFIG_FILE_PATHS[CONFIG_PREFS]);
}

void ConfigIO::setPreference(const string key, const wstring value) const {
   setConfigStringA("Preferences", key, W2N(value), CONFIG_FILE_PATHS[CONFIG_PREFS]);
}

bool ConfigIO::getPreferenceBool(const string key, const bool defaultVal) const {
   return getConfigStringA("Preferences", key, defaultVal ? "Y" : "N", CONFIG_FILE_PATHS[CONFIG_PREFS]) == "Y";
}

void ConfigIO::setPreferenceBool(const string key, const bool value) const {
   setConfigStringA("Preferences", key, value ? "Y" : "N", CONFIG_FILE_PATHS[CONFIG_PREFS]);
}

int ConfigIO::getPreferenceInt(const string key, const int defaultVal) const {
   return getConfigInt("Preferences", key, defaultVal, CONFIG_FILE_PATHS[CONFIG_PREFS]);
}

void ConfigIO::setPreferenceInt(const string key, const int value) const {
   setConfigStringA("Preferences", key, to_string(value), CONFIG_FILE_PATHS[CONFIG_PREFS]);
}

// Upstream returns the section names joined with commas (plus a trailing
// comma) and their count; callers substring-search or tokenize the list.
int ConfigIO::getConfigAllSections(string& sections, string file) {
   vector<string> list{ ini::sections(file) };
   if (list.empty()) return 0;

   sections.clear();
   for (const string& s : list) sections += s + ",";
   return static_cast<int>(list.size());
}

int ConfigIO::getConfigAllSectionsList(vector<string>& sectionsList, string file) {
   string sections{};

   int sectionCount{ getConfigAllSections(sections, file) };
   if (sectionCount < 1) return 0;

   return Tokenize(sections, sectionsList);
}

int ConfigIO::getConfigAllSectionsList(vector<wstring>& sectionsList, wstring file) {
   string sections{};

   int sectionCount{ getConfigAllSections(sections, W2N(file)) };
   if (sectionCount < 1) return 0;

   return Tokenize(N2W(sections), sectionsList);
}

int ConfigIO::getConfigAllKeys(const string& section, string& keys, const string file) {
   vector<string> list{ ini::keys(file, section) };
   if (list.empty()) return 0;

   keys.clear();
   for (const string& k : list) keys += k + ",";
   return static_cast<int>(list.size());
}

int ConfigIO::getConfigAllKeysList(const string& section, vector<string>& keysList, const string file) {
   string keys{};

   int keyCount{ getConfigAllKeys(section, keys, file) };
   if (keyCount < 1) return 0;

   return Tokenize(keys, keysList);
}

int ConfigIO::getConfigAllKeysList(const string& section, vector<wstring>& keysList, const string file) {
   string keys{};

   int keyCount{ getConfigAllKeys(section, keys, file) };
   if (keyCount < 1) return 0;

   return Tokenize(N2W(keys), keysList);
}

int ConfigIO::getConfigValueList(vector<string>& valList, const string& section, const string& key,
   const string& defaultVal, string file) {
   return Tokenize(getConfigStringA(section, key, defaultVal, file), valList);
}

int ConfigIO::getThemesList(vector<wstring>& valList, wstring file) {
   if (file.empty()) file = wCurrentThemeFile;

   return Tokenize(getConfigWideChar(L"Base", "Themes", "", file), valList);
}

int ConfigIO::Tokenize(const string& text, vector<string>& results, const string& delim) {
   std::size_t nStart{}, nEnd;

   results.clear();
   if (text.empty()) return 0;

   while ((nEnd = text.find(delim, nStart)) != string::npos) {
      if (nEnd > nStart)
         results.emplace_back(text.substr(nStart, nEnd - nStart));

      nStart = nEnd + 1;
   }

   if (nStart < text.length())
      results.emplace_back(text.substr(nStart));

   return static_cast<int>(results.size());
}

int ConfigIO::Tokenize(const wstring& text, vector<wstring>& results, const wstring& delim) {
   std::size_t nStart{}, nEnd;

   results.clear();
   if (text.empty()) return 0;

   while ((nEnd = text.find(delim, nStart)) != wstring::npos) {
      if (nEnd > nStart)
         results.emplace_back(text.substr(nStart, nEnd - nStart));

      nStart = nEnd + 1;
   }

   if (nStart < text.length())
      results.emplace_back(text.substr(nStart));

   return static_cast<int>(results.size());
}

int ConfigIO::Tokenize(const string& text, vector<int>& results, const string& delim) {
   vector<string> interims;

   results.clear();
   if (text.empty()) return 0;

   Tokenize(text, interims, delim);

   for (const string& istr : interims)
      results.emplace_back(Utils::StringtoInt(istr));

   return static_cast<int>(results.size());
}

void ConfigIO::ActivateNewLineTabs(wstring& str) {
   str = std::regex_replace(str, std::wregex(L"\\\\n"), L"\n");
   str = std::regex_replace(str, std::wregex(L"\\\\t"), L"\t");
}

void ConfigIO::deleteKey(const string& section, const string& key, string file) const {
   if (file.empty()) file = currentConfigFile;

   ini::deleteKey(file, section, key);
}

void ConfigIO::deleteKey(const wstring& section, const wstring& key, wstring file) const {
   if (file.empty()) file = wCurrentConfigFile;

   ini::deleteKey(W2N(file), W2N(section), W2N(key));
}

void ConfigIO::deleteSection(const string& section, string file) {
   ini::deleteSection(file, section);
}

string ConfigIO::readConfigFile(wstring file) const {
   if (file.empty()) file = wCurrentConfigFile;

   std::ifstream ifs(fs::u8path(W2N(file)), std::ios::binary);
   if (!ifs) return "";

   std::stringstream ss;
   ss << ifs.rdbuf();
   return ss.str();
}

bool ConfigIO::queryConfigFileName(bool bOpen, bool backupFolder, wstring& backupConfigFile) const {
   return fileDialog(bOpen, backupFolder, backupConfigFile);
}

void ConfigIO::saveConfigFile(const wstring& fileData, wstring file) {
   if (std::ofstream ofs{ fs::u8path(W2N(file)), std::ios::out | std::ios::binary | std::ios::trunc }) {
      string mbFileData{ W2N(fileData) };
      ofs.write(mbFileData.data(), static_cast<std::streamsize>(mbFileData.length()));
   }

   flushConfigFile();
}

int ConfigIO::getBackupTempFileName(wstring& tempFileName) const {
   string tmpl{ joinPath(pluginConfigBackupDir, "FWViz_XXXXXX.tmp") };
   vector<char> buf(tmpl.begin(), tmpl.end());
   buf.push_back('\0');

   int fd{ mkstemps(buf.data(), 4) };
   if (fd < 0) {
      tempFileName = L"";
      return -1;
   }

   close(fd);
   tempFileName = N2W(string{ buf.data() });
   return 0;
}

void ConfigIO::backupConfigFile(wstring file) const {
   fs::path src{ fs::u8path(W2N(file)) };

   wstring backupTemplate{ N2W(src.stem().u8string()).substr(0, 30) };
   backupTemplate += L"_%Y%m%d_%H%M%S" + N2W(src.extension().u8string());

   time_t rawTime;
   time(&rawTime);
   struct tm timeInfo {};
   localtime_r(&rawTime, &timeInfo);

   char backupFile[1024]{};
   strftime(backupFile, sizeof(backupFile), W2N(backupTemplate).c_str(), &timeInfo);

   std::error_code ec;
   fs::copy_file(src, fs::u8path(joinPath(pluginConfigBackupDir, backupFile)),
      fs::copy_options::overwrite_existing, ec);
}

void ConfigIO::viewBackupFolder() const {
   revealFolder(pluginConfigBackupDir);
}

bool ConfigIO::checkConfigFilesforUTF8() {
   bool status{ true };

   if (!fixIfNotUTF8File(WCONFIG_FILE_PATHS[CONFIG_VIZ]))
      status = false;

   if (!fixIfNotUTF8File(WCONFIG_FILE_PATHS[CONFIG_THEMES]))
      status = false;

   if (!fixIfNotUTF8File(WCONFIG_FILE_PATHS[CONFIG_FOLDSTRUCTS]))
      status = false;

   return status;
}

bool ConfigIO::fixIfNotUTF8File(CF_TYPES cfType) {
   if (cfType < 0 || cfType >= CONFIG_FILE_COUNT) return false;

   return fixIfNotUTF8File(WCONFIG_FILE_PATHS[cfType]);
}

ConfigIO::ENC_TYPE ConfigIO::getBOM(wstring file) {
   std::ifstream ifs(fs::u8path(W2N(file)), std::ios::binary);
   if (ifs) {
      unsigned char bom[3]{};
      ifs.read(reinterpret_cast<char*>(bom), 3);
      std::streamsize got{ ifs.gcount() };

      if (got >= 2 && bom[0] == 0xFF && bom[1] == 0xFE)
         return UCS16_LE;
      else if (got >= 2 && bom[0] == 0xFE && bom[1] == 0xFF)
         return UCS16_BE;
      else if (got >= 3 && bom[0] == 0xEF && bom[1] == 0xBB && bom[2] == 0xBF)
         return UTF8_BOM;
   }

   return UTF8;
}

// Rewrites a UTF-8-with-BOM or UTF-16 (LE/BE, with BOM) config file as plain
// UTF-8, keeping a timestamped backup, as upstream does.
bool ConfigIO::fixIfNotUTF8File(wstring file) {
   ENC_TYPE encoding{ getBOM(file) };
   if (encoding == UTF8) return true;

   backupConfigFile(file);

   string raw{ readConfigFile(file) };
   string mbData{};

   switch (encoding)
   {
   case UTF8_BOM:
      mbData = raw.substr(3);
      break;

   case UCS16_BE:
   case UCS16_LE:
   {
      const bool le{ encoding == UCS16_LE };
      wstring wstr{};
      for (size_t i{ 2 }; i + 1 < raw.size(); i += 2) {
         auto b0{ static_cast<unsigned char>(raw[i]) }, b1{ static_cast<unsigned char>(raw[i + 1]) };
         uint32_t u{ le ? static_cast<uint32_t>(b0 | (b1 << 8)) : static_cast<uint32_t>((b0 << 8) | b1) };

         if (u >= 0xD800 && u <= 0xDBFF && i + 3 < raw.size()) {
            auto c0{ static_cast<unsigned char>(raw[i + 2]) }, c1{ static_cast<unsigned char>(raw[i + 3]) };
            uint32_t lo{ le ? static_cast<uint32_t>(c0 | (c1 << 8)) : static_cast<uint32_t>((c0 << 8) | c1) };
            if (lo >= 0xDC00 && lo <= 0xDFFF) {
               u = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00);
               i += 2;
            }
         }
         wstr.push_back(static_cast<wchar_t>(u));
      }
      mbData = W2N(wstr);
      break;
   }

   default:
      break;
   }

   if (std::ofstream ofs{ fs::u8path(W2N(file)), std::ios::out | std::ios::binary | std::ios::trunc }) {
      ofs.write(mbData.c_str(), static_cast<std::streamsize>(mbData.length()));
   }
   ini::flush();

   return (getBOM(file) == UTF8);
}

void ConfigIO::flushConfigFile() {
   ini::flush();
}
