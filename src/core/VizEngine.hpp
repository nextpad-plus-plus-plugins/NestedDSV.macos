// VizEngine - the engine half of upstream Dialogs/NestedDSVPanel.cpp and
// the extraction loop of Dialogs/DataExtractDialog.cpp (NestedDSV v1.1.0.1).
// Method bodies are upstream's, with the editor (Sci), the document's file
// type, delimiter and theme passed in explicitly instead of read from Win32
// globals, and the UI side effects (list boxes, buttons, message boxes) left
// to the caller. One engine instance holds the styling/regex state for one
// editor. `delim` is always the raw delimiter: ConfigIO::getFileDelim(.., true)
// with the "<TAB>" / "<US>" tokens already mapped to their characters.
#pragma once

#include "ConfigIO.hpp"

#include <regex>

constexpr int FW_STYLE_THEMES_START_INDEX{ STYLE_LASTPREDEFINED + 1 };
constexpr int FW_STYLE_THEMES_MAX_ITEMS{ 200 };
constexpr int FW_STYLE_FIELDS_MIN_INDEX{ FW_STYLE_THEMES_START_INDEX + 36 };
constexpr int FOLDING_MARGIN{ 3 };

class VizEngine {
public:
   struct RecordInfo {
      wstring label;
      string marker;
      std::regex regExpr;
      wstring theme;
      vector<wstring> fieldLabels;
      vector<int> fieldStyles;
   };

   struct ThemeInfo {
      wstring name{};
      int styleCount{};
      int rangeStartIndex{};
   };

   // Cursor Position Data (displayCaretFieldInfo)
   struct CaretInfo {
      bool shown{};            // false: caret outside the rendered lines (panel cleared)
      wstring text{};          // panel text ("\n"-separated)
      string calltipText{};    // set when showCalltip is requested
      intptr_t caretPos{};
   };

   // A Data Extraction line item (indices already shifted past the "-" entry).
   struct LineItemInfo {
      wstring prefix;
      int recType{};
      int fieldType{};
      wstring suffix;
   };

   explicit VizEngine(ConfigIO& config) : _configIO(config) {}

   // Theme styles (loadTheme / loadUsedThemes)
   int loadTheme(const Sci& sci, const wstring& theme);
   int loadUsedThemes(const Sci& sci, const string& fileType, const wstring& fileTheme);
   void initCalltipStyle(const Sci& sci);
   // The theme styles last sent to the editor are still in place (false after
   // the host re-applied its own styles with SCI_STYLECLEARALL).
   bool themeStylesIntact(const Sci& sci) const;

   // Record types (loadLexer / clearLexer)
   int loadLexer(const Sci& sci, const string& fileType);
   void clearLexer();
   const string& regexedFileType() const { return fwVizRegexed; }
   const vector<RecordInfo>& recordInfo() const { return vRecInfo; }
   const vector<ThemeInfo>& themes() const { return vThemes; }

   // Styling (applyLexer, and the reset in clearVisualize)
   void applyLexer(const Sci& sci, const string& fileType, const string& delim, const wstring& fileTheme,
                   const intptr_t startLine, intptr_t endLine);
   static void clearStyles(const Sci& sci);
   // renderCurrentPage's visible line range
   static void visibleLines(const Sci& sci, intptr_t& startLine, intptr_t& endLine);

   // Cursor Position Data
   CaretInfo caretFieldInfo(const Sci& sci, const string& fileType, const string& delim,
                            const intptr_t startLine, const intptr_t endLine, bool showCalltip);

   // Field navigation / copy / paste (fields of the caret line, as found by
   // the last applyLexer)
   int getFieldEdges(const int fieldIdx, intptr_t& leftPos, intptr_t& width) const;
   // Returns true when the caret moved to a field edge (the caller flashes it).
   bool moveToFieldEdge(const Sci& sci, const int fieldIdx, bool jumpTo, bool rightEdge);
   void fieldCopy(const Sci& sci);
   void fieldPaste(const Sci& sci, const wstring& clipText);

   // Auto-detect File Type: the matching file type of one config, or "".
   // Leaves _configIO on the default config when defaultVizConfig matched,
   // exactly like upstream detectFileTypeByVizConfig.
   string detectFileTypeByVizConfig(const Sci& sci, bool defaultVizConfig);

   // Folding (every line is a record)
   bool applyFolding(const Sci& sci, const vector<FoldingInfo>& foldingInfoList);
   static void removeFolding(const Sci& sci);
   static void expandFoldLevel(const Sci& sci, bool bExpand, int foldLevel);
   static bool toggleFolding(const Sci& sci);
   static void setFoldMargin(const Sci& sci);

   // Data Extraction (DataExtractDialog::extractData without the new-tab step)
   wstring extractData(const Sci& sci, const string& delim, const vector<RecordInfo>& recInfoList,
                       const vector<LineItemInfo>& validLIs, bool trimSpaces);

   // Splits a record line into its first fieldCount fields, the way
   // upstream's applyLexer walks them: field i spans starts[i]..ends[i]
   // (inclusive); an empty field ends one before it starts (an empty first
   // field gives -1, upstream's size_t wrap). Returns how many fields the line
   // reaches; the others are set to -1.
   static int splitFields(string_view lineText, const string& delim, size_t fieldCount,
                          vector<int>& starts, vector<int>& ends);

   // Caret state (Field Info tracking)
   intptr_t caretRecordStartPos{}, caretRecordEndPos{};
   int caretRecordRegIndex{ -1 }, caretFieldIndex{ -1 };
   vector<int> caretFieldStartPositions, caretFieldEndPositions;
   int caretFieldsReached{};

private:
   ConfigIO& _configIO;

   vector<ThemeInfo> vThemes{};
   int loadedStyleCount{};
   StyleInfo sentinelStyle[2]{};
   bool sentinelValid{};
   sptr_t sentinelEditor{};   // the editor the theme styles were loaded into

   string fwVizRegexed{};
   vector<RecordInfo> vRecInfo;
};
