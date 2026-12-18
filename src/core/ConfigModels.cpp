#include "ConfigModels.hpp"
#include "Ini.hpp"
#include "Strings.hpp"

#include <algorithm>
#include <cstdio>
#include <regex>

using std::wregex;
using std::regex_replace;

const wstring REGEX_META_CHARS{ L"\\^\\$\\\\(\\)\\{\\}\\[\\]\\<\\>\\.\\?\\*\\+\\,\\-\\|\\!\\:\\=" };

namespace {
string W2N(const wstring& w) { return Utils::WideToNarrow(w); }
wstring N2W(const string& s) { return Utils::NarrowToWide(s); }

// Utils::isInvalidRegex(expr, hWnd, context): the message upstream shows.
bool regexFails(const wstring& expr, const wstring& context, wstring& error) {
   string what{ Utils::regexError(expr) };
   if (what.empty()) return false;

   error = context + ((!context.empty()) ? L"\n" : L"") + N2W(what);
   return true;
}
}  // namespace

// ═══════════════════════════════════════════════════════════════════════════
// File Type Metadata
// ═══════════════════════════════════════════════════════════════════════════

FileTypeModel::RecordType FileTypeModel::newRec() {
   RecordType newRec;

   newRec.label = L"";
   newRec.marker = L"";
   newRec.fieldLabels = L"";
   newRec.theme = L"";
   return newRec;
}

FileTypeModel::FileType FileTypeModel::newFileType() {
   FileType newFile;

   newFile.theme = L"Spectrum";
   newFile.vRecTypes = vector<RecordType>{ newRec() };

   return newFile;
}

FileTypeModel::FileType FileTypeModel::cloneFileType(const FileType& FT) {
   FileType NF{};

   NF.label = FT.label + L"_clone";
   NF.delim = FT.delim;
   NF.theme = FT.theme;

   // ADFT Info
   for (int i{}; i < ADFT_MAX; ++i) {
      NF.lineNums[i] = FT.lineNums[i];
      NF.regExprs[i] = FT.regExprs[i];
   }

   // Rec Info
   size_t recCount = FT.vRecTypes.size();
   NF.vRecTypes.resize(recCount);

   for (size_t i{}; i < recCount; ++i) {
      NF.vRecTypes[i].label = FT.vRecTypes[i].label;
      NF.vRecTypes[i].marker = FT.vRecTypes[i].marker;
      NF.vRecTypes[i].fieldLabels = FT.vRecTypes[i].fieldLabels;
   }

   return NF;
}

vector<FileTypeModel::FileType> FileTypeModel::loadAll(ConfigIO& io, const wstring& configFile) {
   vector<string> fileTypeList;
   int fileTypeCount{ io.getConfigValueList(fileTypeList, "Base", "FileTypes", "", W2N(configFile)) };

   vector<FileType> vFileTypes(fileTypeCount);

   for (int i{}; i < fileTypeCount; ++i) {
      loadFileType(io, vFileTypes[i], fileTypeList[i], configFile);
   }

   return vFileTypes;
}

void FileTypeModel::loadFileType(ConfigIO& io, FileType& FT, const string& fileType, const wstring& wConfigFile) {
   string sConfigFile{ W2N(wConfigFile) };

   FT.label = io.getConfigWideChar(fileType, "FileLabel", "", sConfigFile);
   FT.delim = io.getFileDelim(fileType, false, sConfigFile);
   FT.theme = io.getConfigWideChar(fileType, "FileTheme", "", sConfigFile);

   // Load ADFT data
   for (int i{}; i < ADFT_MAX; ++i) {
      char idx[5];
      snprintf(idx, 5, "%02d", i + 1);

      FT.lineNums[i] = io.getConfigInt(fileType, "ADFT_Line_" + string{ idx }, 0, sConfigFile);
      FT.regExprs[i] = io.getConfigWideChar(fileType, "ADFT_Regex_" + string{ idx }, "", sConfigFile);
   }

   // Load Record Type data
   vector<string> recTypesList;
   int recTypeCount{ io.getConfigValueList(recTypesList, fileType, "RecordTypes", "", sConfigFile) };

   FT.vRecTypes.clear();
   FT.vRecTypes.resize(recTypeCount);

   for (int j{}; j < recTypeCount; ++j) {
      string& recType{ recTypesList[j] };
      RecordType& RT{ FT.vRecTypes[j] };

      RT.label = io.getConfigWideChar(fileType, (recType + "_Label"), "", sConfigFile);
      RT.marker = io.getConfigWideChar(fileType, (recType + "_Marker"), "", sConfigFile);
      RT.theme = io.getConfigWideChar(fileType, (recType + "_Theme"), "", sConfigFile);
      RT.fieldLabels = io.getConfigWideChar(fileType, (recType + "_FieldLabels"), "", sConfigFile);
   }
}

bool FileTypeModel::toConfig(const FileType& FT, size_t idxFT, bool cr_lf, wstring& ftCode, wstring& ftConfig, wstring& error) {
   size_t recTypeCount;
   wchar_t fileTypeCode[60], recTypeCode[10];
   wstring new_line, rawCode, adft{}, recTypes{}, rtConfig{}, recTypePrefix;

   new_line = cr_lf ? L"\r\n" : L"\n";

   string utf8Code{ W2N(FT.label) };
   utf8Code = regex_replace(utf8Code, std::regex("[^\x20-\x7F]"), "");
   rawCode = N2W(regex_replace(utf8Code, std::regex("[\\\\^$.,*+?=()\\[\\]{}|]"), " "));
   rawCode = regex_replace(rawCode, wregex(L"(^( )+)|(( )+$)"), L"");
   rawCode = regex_replace(rawCode, wregex(L"( ){2,}"), L" ");
   rawCode = regex_replace(rawCode, wregex(L" "), L"_").substr(0, 50);

   swprintf(fileTypeCode, 60, L"FT%03d_%ls", static_cast<int>(idxFT + 1), rawCode.c_str());
   wstring upperCode{ Utils::ToUpper(fileTypeCode) };

   // ADFT Info
   for (int i{}; i < ADFT_MAX; ++i) {
      if (regexFails(FT.regExprs[i],
         wstring(NDVIZ_DEF_FILE_DESC_LABEL) + L" " + FT.label + new_line +
         NDVIZ_DEF_ADFT_GROUP_LABEL + L" - " + NDVIZ_DEF_ADFT_LINE_LABEL + L" " + to_wstring(i + 1), error))
         return false;

      wchar_t idx[5];
      swprintf(idx, 5, L"%02d", i + 1);

      wstring lineNum{ (FT.lineNums[i] == 0) ? L"" : to_wstring(FT.lineNums[i]) };

      adft +=
         L"ADFT_Line_" + wstring{ idx } + L"=" + lineNum + new_line +
         L"ADFT_Regex_" + wstring{ idx } + L"=" + FT.regExprs[i] + new_line;
   }

   // Rec Info
   recTypeCount = (FT.vRecTypes.size() > 999) ? 999 : FT.vRecTypes.size();

   for (size_t j{}; j < recTypeCount; ++j) {
      const RecordType& RT{ FT.vRecTypes[j] };

      if (regexFails(RT.marker,
         wstring(NDVIZ_DEF_FILE_DESC_LABEL) + L" " + FT.label + new_line +
         NDVIZ_DEF_REC_DESC_LABEL + L" " + RT.label + new_line +
         NDVIZ_DEF_REC_REGEX_LABEL, error))
         return false;

      swprintf(recTypeCode, 10, L"REC%03d", static_cast<int>(j + 1));
      recTypePrefix = wstring{ recTypeCode };
      recTypes += (j == 0 ? L"RecordTypes=" : L",") + recTypePrefix;

      rtConfig +=
         recTypePrefix + L"_Label=" + RT.label + new_line +
         recTypePrefix + L"_Marker=" + RT.marker + new_line +
         recTypePrefix + L"_FieldLabels=" + RT.fieldLabels + new_line;

      if ((RT.theme != L"") && (RT.theme != NDVIZ_DEF_REC_THEME_FROM_FT) && (RT.theme != FT.theme))
         rtConfig += recTypePrefix + L"_Theme=" + RT.theme + new_line;
   }

   // Output
   ftCode = upperCode;
   ftConfig = L"[" + ftCode + L"]" + new_line +
      L"FileLabel=" + FT.label + new_line +
      L"Delimiter=" + N2W(FT.delim) + new_line +
      L"FileTheme=" + FT.theme + new_line +
      adft + recTypes + new_line + rtConfig;

   return true;
}

bool FileTypeModel::toFile(const vector<FileType>& vFileTypes, wstring& fileData, wstring& error) {
   size_t fileTypeCount;
   wstring fileTypes{}, ftCode{}, ftConfig{};

   fileData.clear();
   fileTypeCount = (vFileTypes.size() > 999) ? 999 : vFileTypes.size();

   for (size_t i{}; i < fileTypeCount; ++i) {
      if (!toConfig(vFileTypes[i], i, true, ftCode, ftConfig, error)) return false;
      fileTypes += (i == 0 ? L"" : L",") + ftCode;
      fileData += ftConfig + L"\r\n";
   }

   fileData = L"[Base]\r\nFileTypes=" + fileTypes + L"\r\n\r\n" + fileData;
   return true;
}

wstring FileTypeModel::startsWithToRegex(const wstring& startText) {
   wstring startReg{ L"." };
   if (!startText.empty())
      startReg = L"^" + regex_replace(startText, std::wregex(L"[" + REGEX_META_CHARS + L"]"), L"\\$&");

   return startReg;
}

wstring FileTypeModel::getOnlyStartsWith(const wstring& expr) {
   return wstring{ (!expr.empty() && regex_match(expr, std::wregex(L"^\\^[^" + REGEX_META_CHARS + L"]+"))) ? expr.substr(1) : L"" };
}

// ═══════════════════════════════════════════════════════════════════════════
// Visualizer Themes
// ═══════════════════════════════════════════════════════════════════════════

StyleInfo ThemeModel::newStyle(const ConfigIO& io) {
   StyleInfo newStyle{};

   newStyle.backColor = io.editorDefaultBack();
   newStyle.foreColor = io.editorDefaultFore();
   newStyle.bold = 0;
   newStyle.italics = 0;

   return newStyle;
}

ThemeModel::ThemeType ThemeModel::newTheme(const ConfigIO& io) {
   ThemeType newTheme;

   newTheme.label = L"";
   newTheme.vStyleInfo = vector<StyleInfo>{ newStyle(io) };

   return newTheme;
}

vector<ThemeModel::ThemeType> ThemeModel::loadAll(ConfigIO& io, const wstring& themeFile) {
   vector<wstring> themesList;
   int themesCount{ io.getThemesList(themesList, themeFile) };

   vector<ThemeType> vThemeTypes(themesCount);

   for (int i{}; i < themesCount; ++i) {
      loadTheme(io, vThemeTypes[i], themesList[i], themeFile);
   }

   return vThemeTypes;
}

void ThemeModel::loadTheme(ConfigIO& io, ThemeType& TT, const wstring& themeType, const wstring& sThemeFile) {
   TT.label = themeType;
   io.getFullStyle(themeType, "EOL", TT.eolStyle, sThemeFile);

   char buf[10];
   int styleCount{ Utils::StringtoInt(io.getStyleValue(themeType, "Count", sThemeFile)) };

   TT.vStyleInfo.clear();
   TT.vStyleInfo.resize(styleCount > 0 ? styleCount : 0);

   for (int i{}; i < styleCount; ++i) {
      snprintf(buf, 8, "BFBI_%02i", i);
      io.getFullStyle(themeType, buf, TT.vStyleInfo[i], sThemeFile);
   }
}

wstring ThemeModel::styleConfig(int idx, const StyleInfo& style) {
   wchar_t styleDef[25];

   swprintf(styleDef, 25, L"BFBI_%02i=%06X %06X ", idx, style.backColor, style.foreColor);
   return wstring{ styleDef } + (style.bold ? L"1" : L"0") + (style.italics ? L"1" : L"0");
}

void ThemeModel::toConfig(const ThemeType& TT, bool cr_lf, wstring& themeLabel, wstring& ttConfig) {
   wstring new_line = cr_lf ? L"\r\n" : L"\n";
   size_t styleCount = (TT.vStyleInfo.size() > 99) ? 99 : TT.vStyleInfo.size();

   // (Upstream first runs a replace on the incoming themeLabel whose result is
   // overwritten by the next line; only the trim + space collapse take effect.)
   themeLabel = regex_replace(TT.label, wregex(L"(^( )+)|(( )+$)"), L"");
   themeLabel = regex_replace(themeLabel, wregex(L"( ){2,}"), L" ").substr(0, 50);

   ttConfig = L"[" + themeLabel + L"]" + new_line +
      L"Count=" + to_wstring(styleCount) + new_line +
      L"EOL=" + styleConfig(0, TT.eolStyle).substr(8) + new_line;

   for (size_t j{}; j < styleCount; ++j) {
      ttConfig += styleConfig(static_cast<int>(j), TT.vStyleInfo[j]) + new_line;
   }
}

wstring ThemeModel::toFile(const vector<ThemeType>& vThemeTypes) {
   size_t themeCount;
   wstring fileData{}, themes{}, ttCode{}, ttConfig{};

   themeCount = (vThemeTypes.size() > 999) ? 999 : vThemeTypes.size();

   for (size_t i{}; i < themeCount; ++i) {
      toConfig(vThemeTypes[i], true, ttCode, ttConfig);
      themes += (i == 0 ? L"" : L",") + ttCode;
      fileData += ttConfig + L"\r\n";
   }

   return L"[Base]\r\nThemes=" + themes + L"\r\n\r\n" + fileData;
}

// ═══════════════════════════════════════════════════════════════════════════
// Fold Structures
// ═══════════════════════════════════════════════════════════════════════════

vector<FoldModel::TypeInfo> FoldModel::fileTypes(ConfigIO& io) {
   vector<string> fileTypes;
   int ftCount{ io.getConfigValueList(fileTypes, "Base", "FileTypes") };

   vector<TypeInfo> vFileTypes(ftCount);

   for (int i{}; i < ftCount; ++i) {
      vFileTypes[i].type = fileTypes[i];
      vFileTypes[i].label = io.getConfigWideChar(fileTypes[i], "FileLabel");
   }

   return vFileTypes;
}

vector<FoldModel::TypeInfo> FoldModel::recTypes(ConfigIO& io, const string& fileType) {
   vector<string> recTypesList;
   int recTypeCount{ io.getConfigValueList(recTypesList, fileType, "RecordTypes") };

   vector<TypeInfo> vRecTypes(recTypeCount);

   for (int i{}; i < recTypeCount; ++i) {
      vRecTypes[i].type = recTypesList[i];
      vRecTypes[i].label = io.getConfigWideChar(fileType, (recTypesList[i] + "_Label"));
   }

   return vRecTypes;
}

vector<FoldModel::FoldStructInfo> FoldModel::loadAll(ConfigIO& io, const wstring& structsFile) {
   int foldStructCount{ io.getFoldStructCount(structsFile) };

   vector<FoldStructInfo> vFoldStructs(foldStructCount > 0 ? foldStructCount : 0);

   for (int i{}; i < foldStructCount; ++i) {
      loadFoldStruct(io, vFoldStructs[i], "", i, structsFile);
   }

   return vFoldStructs;
}

void FoldModel::loadFoldStruct(ConfigIO& io, FoldStructInfo& FS, string fsType, int vIndex, const wstring& sStructsFile) {
   if (fsType.empty()) {
      char buf[10];
      snprintf(buf, 6, "FS%03d", vIndex + 1);
      fsType = buf;
   }

   TypeInfo& FT{ FS.fileType };

   FT.type = io.getFoldStructValueA(fsType, "FileType", sStructsFile);

   FT.label = io.getConfigWideChar(FT.type, "FileLabel");
   if (FT.label.empty()) FT.label = N2W(FT.type);

   FS.autoFold = (io.getFoldStructValueA(fsType, "FoldLevelAuto", sStructsFile) == "Y");

   vector<TypeInfo> vRecTypes{ recTypes(io, FT.type) };

   string headerRecs{ io.getFoldStructValueA(fsType, "HeaderRecords", sStructsFile) };
   vector<string> headerRecList{};
   int headerCount{ io.Tokenize(headerRecs, headerRecList) };
   int recTypeCount{ static_cast<int>(vRecTypes.size()) };

   vector<BlockInfo>& BI{ FS.vBlocks };
   BI.clear();
   BI.resize(headerCount);

   auto labelOf = [&](const string& code) -> wstring {
      int index{ Utils::StringtoInt(code.size() > 3 ? code.substr(3) : string{}) - 1 };
      return (index < 0 || index >= recTypeCount) ? N2W(code) : vRecTypes[index].label;
   };

   for (int i{}; i < headerCount; ++i) {
      BI[i].hdrRec.type = headerRecList[i];
      BI[i].hdrRec.label = labelOf(headerRecList[i]);

      BI[i].priority = Utils::StringtoInt(io.getFoldStructValueA(fsType, headerRecList[i] + "_Priority", sStructsFile));
      BI[i].recursive = (io.getFoldStructValueA(fsType, headerRecList[i] + "_Recursive", sStructsFile) == "Y");

      string endRecs{ io.getFoldStructValueA(fsType, headerRecList[i] + "_EndRecords", sStructsFile) };
      vector<string> endRecList{};
      int endRecsCount{ io.Tokenize(endRecs, endRecList) };

      vector<TypeInfo>& ER{ BI[i].vEndRecs };
      ER.clear();
      ER.resize(endRecsCount);

      for (int j{}; j < endRecsCount; ++j) {
         ER[j].type = endRecList[j];
         ER[j].label = labelOf(endRecList[j]);
      }
   }
}

void FoldModel::toConfig(const FoldStructInfo& FS, size_t idxFS, bool cr_lf, wstring& fsConfig) {
   wstring new_line{ cr_lf ? L"\r\n" : L"\n" };

   wstring hdrRecs{}, blockConfig{};

   for (size_t i{}; i < FS.vBlocks.size(); ++i) {
      const BlockInfo& BI{ FS.vBlocks[i] };
      wstring hdrFileType{ N2W(BI.hdrRec.type) };
      wstring endRecs{};

      for (size_t j{}; j < BI.vEndRecs.size(); ++j) {
         endRecs += (j == 0 ? L"" : L",") + N2W(BI.vEndRecs[j].type);
      }

      hdrRecs += (i == 0 ? L"" : L",") + hdrFileType;
      blockConfig += hdrFileType + L"_Priority=" + to_wstring(BI.priority) + new_line +
         hdrFileType + L"_Recursive=" + (BI.recursive ? L"Y" : L"N") + new_line +
         hdrFileType + L"_EndRecords=" + endRecs + new_line;
   }

   wchar_t foldStructCode[10];
   swprintf(foldStructCode, 10, L"FS%03d", static_cast<int>(idxFS + 1));

   fsConfig = L"[" + wstring{ foldStructCode } + L"]" + new_line +
      L"FileType=" + N2W(FS.fileType.type) + new_line +
      L"FileLabel=" + FS.fileType.label + new_line +
      L"FoldLevelAuto=" + (FS.autoFold ? L"Y" : L"N") + new_line +
      L"HeaderRecords=" + hdrRecs + new_line + blockConfig;
}

wstring FoldModel::toFile(const vector<FoldStructInfo>& vFoldStructs) {
   size_t fsCount{ vFoldStructs.size() };
   wstring fileData{ L"[Base]\r\nFoldStructCount=" + to_wstring(fsCount) + L"\r\n\r\n" }, fsConfig{};

   for (size_t i{}; i < fsCount; ++i) {
      toConfig(vFoldStructs[i], i, true, fsConfig);
      fileData += fsConfig + L"\r\n";
   }

   return fileData;
}

// A file type code without its "FTnnn_" prefix, in the form the File Type
// editor generates codes (getFileTypeConfig): regex punctuation and spaces
// become '_', runs of '_' collapse, upper case. The shipped defaults carry
// hand-written codes such as "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)", which
// the editor saves as "..._CREWED_PIPE".
string FileTypeModel::codeKey(const string& code) {
   string key{ (code.size() > 6) ? code.substr(6) : "" };
   for (char& c : key) {
      if (string{ "\\^$.,*+?=()[]{}| " }.find(c) != string::npos) c = '_';
      else c = static_cast<char>(toupper(static_cast<unsigned char>(c)));
   }
   key = std::regex_replace(key, std::regex("_{2,}"), "_");
   while (!key.empty() && key.front() == '_') key.erase(0, 1);
   while (!key.empty() && key.back() == '_') key.pop_back();
   return key;
}

void FoldModel::resyncFileTypes(ConfigIO& io) {
   string allFTs{ io.getConfigStringA("Base", "FileTypes") };
   if (allFTs.empty()) return;

   vector<string> fileTypes{};
   io.Tokenize(allFTs, fileTypes);

   bool bFSConfigBackup{};
   string sFSConfig{ W2N(io.getConfigFile(ConfigIO::CONFIG_FOLDSTRUCTS)) };

   char buf[10];
   string fsFileType{};

   int foldStructCount{ io.getFoldStructCount() };

   for (int i{}; i < foldStructCount; ++i) {
      snprintf(buf, 6, "FS%03d", i + 1);
      fsFileType = io.getFoldStructValueA(buf, "FileType");
      if (fsFileType.size() < 6) continue;

      // Upstream matches with regexes built from the codes, so the "(PIPE)"
      // of a default code reads as a group, finds "..._PIPE" and leaves the
      // fold structure pointing at a code that no longer exists. Compare the
      // codes as text, then by their generated form (ignoring FTnnn_).
      if (std::find(fileTypes.begin(), fileTypes.end(), fsFileType) != fileTypes.end()) continue;

      const string wantKey{ FileTypeModel::codeKey(fsFileType) };
      string match{};
      for (const string& ft : fileTypes) {
         if (FileTypeModel::codeKey(ft) == wantKey) {
            match = ft;
            break;
         }
      }
      if (match.empty()) continue;

      if (!bFSConfigBackup) {
         io.backupConfigFile(io.getConfigFile(ConfigIO::CONFIG_FOLDSTRUCTS));
         bFSConfigBackup = true;
      }

      ini::set(sFSConfig, buf, "FileType", match);
   }
}
