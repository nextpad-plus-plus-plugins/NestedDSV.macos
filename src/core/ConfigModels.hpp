// ConfigModels - the data halves of the three upstream editors
// (Dialogs/ConfigureDialog.cpp, ThemeDialog.cpp, FoldStructDialog.cpp):
// the in-memory structs, loading them from an INI file, and serializing them
// back to the exact INI text upstream writes. The dialogs keep only UI logic.
#pragma once

#include "ConfigIO.hpp"

constexpr int FILE_TYPE_LIMIT{ 999 };
constexpr int REC_TYPE_LIMIT{ 999 };
constexpr int THEME_ITEM_LIMIT{ 999 };
constexpr int STYLE_ITEM_LIMIT{ 99 };
extern const wstring REGEX_META_CHARS;

// ── File Type Metadata (ConfigureDialog) ───────────────────────────────────
namespace FileTypeModel {
   struct RecordType {
      wstring label;
      wstring marker;
      wstring fieldLabels;
      wstring theme{};
   };

   struct FileType {
      wstring label{};
      string delim{};          // the raw INI value ("<TAB>", "<US>" kept as tokens)
      wstring theme{};
      vector<RecordType> vRecTypes;
      int lineNums[ADFT_MAX]{};
      wstring regExprs[ADFT_MAX]{};
   };

   RecordType newRec();
   FileType newFileType();
   FileType cloneFileType(const FileType& FT);

   // configFile "" = the active Visualizer config (ConfigIO's current file).
   vector<FileType> loadAll(ConfigIO& io, const wstring& configFile);
   void loadFileType(ConfigIO& io, FileType& FT, const string& fileType, const wstring& configFile);

   // getFileTypeConfig: false (with a message for the user) when a regex is
   // invalid, as upstream shows in a message box.
   bool toConfig(const FileType& FT, size_t idxFT, bool cr_lf, wstring& ftCode, wstring& ftConfig, wstring& error);
   // saveConfigInfo's whole-file text.
   bool toFile(const vector<FileType>& vFileTypes, wstring& fileData, wstring& error);

   // A code without "FTnnn_", normalized the way generated codes are written:
   // "FT001_A_(PIPE)" and "FT004_A_PIPE" share the key "A_PIPE".
   string codeKey(const string& code);

   // Record Type "Starts With" <-> "Regex Key" helpers
   wstring startsWithToRegex(const wstring& startText);
   wstring getOnlyStartsWith(const wstring& expr);
}

// ── Visualizer Themes (ThemeDialog) ────────────────────────────────────────
namespace ThemeModel {
   struct ThemeType {
      wstring label;
      StyleInfo eolStyle;
      vector<StyleInfo> vStyleInfo;
   };

   StyleInfo newStyle(const ConfigIO& io);
   ThemeType newTheme(const ConfigIO& io);
   vector<ThemeType> loadAll(ConfigIO& io, const wstring& themeFile);
   void loadTheme(ConfigIO& io, ThemeType& TT, const wstring& themeType, const wstring& themeFile);
   wstring styleConfig(int idx, const StyleInfo& style);
   void toConfig(const ThemeType& TT, bool cr_lf, wstring& themeLabel, wstring& ttConfig);
   wstring toFile(const vector<ThemeType>& vThemeTypes);
}

// ── Fold Structures (FoldStructDialog) ─────────────────────────────────────
namespace FoldModel {
   struct TypeInfo {
      string type{};
      wstring label{};
   };

   struct BlockInfo {
      TypeInfo hdrRec{};
      int priority{};
      bool recursive{};
      vector<TypeInfo> vEndRecs{};
   };

   struct FoldStructInfo {
      TypeInfo fileType{};
      bool autoFold{};
      vector<BlockInfo> vBlocks{};
   };

   // The file types / record types of the active Visualizer config.
   vector<TypeInfo> fileTypes(ConfigIO& io);
   vector<TypeInfo> recTypes(ConfigIO& io, const string& fileType);

   vector<FoldStructInfo> loadAll(ConfigIO& io, const wstring& structsFile);
   void loadFoldStruct(ConfigIO& io, FoldStructInfo& FS, string fsType, int vIndex, const wstring& structsFile);
   void toConfig(const FoldStructInfo& FS, size_t idxFS, bool cr_lf, wstring& fsConfig);
   wstring toFile(const vector<FoldStructInfo>& vFoldStructs);

   // FoldStructDialog::resyncFileTypes: re-point fold structures whose file
   // type code changed (FTnnn_ renumbering after a File Type save).
   void resyncFileTypes(ConfigIO& io);
}
