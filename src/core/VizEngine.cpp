#include "VizEngine.hpp"
#include "Strings.hpp"

#include <algorithm>
#include <cstdio>

namespace {

constexpr int RGBc(int r, int g, int b) { return r | (g << 8) | (b << 16); }

StyleInfo readStyle(const Sci& sci, int index) {
   StyleInfo s{};
   s.backColor = static_cast<int>(sci(SCI_STYLEGETBACK, index));
   s.foreColor = static_cast<int>(sci(SCI_STYLEGETFORE, index));
   s.bold = static_cast<int>(sci(SCI_STYLEGETBOLD, index));
   s.italics = static_cast<int>(sci(SCI_STYLEGETITALIC, index));
   return s;
}

bool sameStyle(const StyleInfo& a, const StyleInfo& b) {
   return a.backColor == b.backColor && a.foreColor == b.foreColor && (a.bold != 0) == (b.bold != 0) &&
      (a.italics != 0) == (b.italics != 0);
}

}  // namespace

// ---------------------------------------------------------------------------
// Theme styles
// ---------------------------------------------------------------------------

int VizEngine::loadTheme(const Sci& sci, const wstring& theme) {
   if (!sci) return -1;

   bool useDefaultBackColor{ _configIO.getPreferenceBool(PREF_DEF_BACKGROUND, false) };
   int defaultBackColor{ _configIO.editorDefaultBack() };
   int styleCount{ Utils::StringtoInt(_configIO.getStyleValue(theme, "Count")) };

   // Do not load more than FW_STYLE_THEMES_MAX_ITEMS styles (including EOL styleInfo)
   styleCount = (loadedStyleCount + styleCount >= FW_STYLE_THEMES_MAX_ITEMS) ?
      (FW_STYLE_THEMES_MAX_ITEMS - loadedStyleCount - 1) : styleCount;
   if (styleCount < 1) return 0;

   int styleIndex{ FW_STYLE_THEMES_START_INDEX + loadedStyleCount };

   ThemeInfo TI{};
   TI.name = theme;
   TI.styleCount = styleCount;
   TI.rangeStartIndex = styleIndex + 1; // Offset by 1 to account for EOL Style
   vThemes.emplace_back(TI);

   StyleInfo styleInfo{};

   _configIO.getFullStyle(theme, "EOL", styleInfo);
   sci(SCI_STYLESETBACK, styleIndex, (useDefaultBackColor ? defaultBackColor : styleInfo.backColor));
   sci(SCI_STYLESETFORE, styleIndex, styleInfo.foreColor);
   sci(SCI_STYLESETBOLD, styleIndex, styleInfo.bold);
   sci(SCI_STYLESETITALIC, styleIndex, styleInfo.italics);
   ++styleIndex;

   char bufKey[8];
   for (int i{}; i < styleCount; ++i) {
      snprintf(bufKey, 8, "BFBI_%02i", i);
      _configIO.getFullStyle(theme, bufKey, styleInfo);

      sci(SCI_STYLESETBACK, styleIndex, (useDefaultBackColor ? defaultBackColor : styleInfo.backColor));
      sci(SCI_STYLESETFORE, styleIndex, styleInfo.foreColor);
      sci(SCI_STYLESETBOLD, styleIndex, styleInfo.bold);
      sci(SCI_STYLESETITALIC, styleIndex, styleInfo.italics);
      ++styleIndex;
   }

   return styleCount + 1;  // Add 1 to include EOL styleInfo
}

int VizEngine::loadUsedThemes(const Sci& sci, const string& fileType, const wstring& fileTheme) {
   loadedStyleCount = 0;
   vThemes.clear();
   sentinelValid = false;
   initCalltipStyle(sci);

   if (fileType.empty()) return 0;
   _configIO.setVizConfig(fileType);

   if (fileTheme.empty()) return 0;

   loadedStyleCount += loadTheme(sci, fileTheme);

   // Load Record Type themes different than File Type theme
   vector<string> recTypesList;
   int recTypeCount{ _configIO.getConfigValueList(recTypesList, fileType, "RecordTypes") };

   for (int i{}; i < recTypeCount; ++i) {
      wstring recTheme{};
      recTheme = _configIO.getConfigWideChar(fileType, (recTypesList[i] + "_Theme"));
      if (recTheme == L"") continue;

      bool loaded{ false };
      for (size_t j{}; j < vThemes.size(); ++j) {
         if (recTheme == vThemes[j].name) {
            loaded = true;
            break;
         }
      }

      if (!loaded)
         loadedStyleCount += loadTheme(sci, recTheme);
   }

   if (sci && loadedStyleCount >= 2) {
      sentinelStyle[0] = readStyle(sci, FW_STYLE_THEMES_START_INDEX);
      sentinelStyle[1] = readStyle(sci, FW_STYLE_THEMES_START_INDEX + 1);
      sentinelValid = true;
      sentinelEditor = sci.ptr;
   }

   return static_cast<int>(vThemes.size());
}

bool VizEngine::themeStylesIntact(const Sci& sci) const {
   // Only meaningful for the editor the styles were loaded into (each tab
   // has its own editor here).
   if (!sentinelValid || !sci || sci.ptr != sentinelEditor) return true;

   return sameStyle(readStyle(sci, FW_STYLE_THEMES_START_INDEX), sentinelStyle[0]) &&
      sameStyle(readStyle(sci, FW_STYLE_THEMES_START_INDEX + 1), sentinelStyle[1]);
}

void VizEngine::initCalltipStyle(const Sci& sci) {
   if (!sci) return;

   sci(SCI_STYLESETFONT, STYLE_CALLTIP, reinterpret_cast<intptr_t>("Menlo"));
   sci(SCI_STYLESETWEIGHT, STYLE_CALLTIP, 550);
   sci(SCI_STYLESETFORE, STYLE_CALLTIP, RGBc(175, 95, 63));
   sci(SCI_STYLESETBACK, STYLE_CALLTIP, RGBc(255, 255, 255));
   sci(SCI_CALLTIPUSESTYLE, 3, 0);
}

// ---------------------------------------------------------------------------
// Record types
// ---------------------------------------------------------------------------

void VizEngine::clearLexer() {
   vRecInfo.clear();
   fwVizRegexed = "";
}

int VizEngine::loadLexer(const Sci& sci, const string& fileType) {
   if (!sci) return -1;

   if (fileType.empty()) {
      clearLexer();
      return 0;
   }

   if (fwVizRegexed.compare(fileType) != 0)
      clearLexer();

   if (vRecInfo.size() > 0)
      return static_cast<int>(vRecInfo.size());

   const std::wregex trimSpace{ std::wregex(L"(^( )+)|(( )+$)") };
   int styleIndex{ FW_STYLE_THEMES_START_INDEX + FW_STYLE_THEMES_MAX_ITEMS };
   struct loadedStyle {
      int index;
      string style;
   };
   vector<loadedStyle> loadedStyles{};

   vector<string> recTypes;
   int recTypeCount{ _configIO.getConfigValueList(recTypes, fileType, "RecordTypes") };

   vRecInfo.resize(recTypeCount);

   for (int i{}; i < recTypeCount; ++i) {
      string& recType = recTypes[i];
      RecordInfo& RT = vRecInfo[i];

      RT.label = _configIO.getConfigWideChar(fileType, (recType + "_Label"), recType, "");

      RT.marker = _configIO.getConfigStringA(fileType, (recType + "_Marker"), ".", "");
      if (Utils::isInvalidRegex(RT.marker)) RT.marker = "";

      RT.regExpr = std::regex{ RT.marker + ".*" };
      RT.theme = _configIO.getConfigWideChar(fileType, (recType + "_Theme"));

      int fieldCount;
      wstring fieldLabelList, fieldType;
      size_t colonPos{};

      fieldLabelList = _configIO.getConfigWideChar(fileType, (recType + "_FieldLabels"));
      fieldCount = _configIO.Tokenize(fieldLabelList, RT.fieldLabels);

      RT.fieldStyles.clear();
      RT.fieldStyles.resize(fieldCount);

      for (int fnum{}; fnum < fieldCount; ++fnum) {
         wstring& field{ RT.fieldLabels[fnum] };
         RT.fieldStyles[fnum] = -1;

         colonPos = field.find(':');
         if (colonPos != wstring::npos) {
            fieldType = field.substr(colonPos + 1);
            fieldType = regex_replace(fieldType, trimSpace, L"");

            string styleText{ _configIO.getFieldStyleText(fieldType) };
            if (styleText.length() != 16) {
               RT.fieldStyles[fnum] = STYLE_DEFAULT;
               continue;
            }

            // If this styleInfo is already loaded, just map to that styleInfo slot
            bool styleMatched{ false };
            for (size_t k{}; k < loadedStyles.size(); ++k) {
               if (styleText == loadedStyles[k].style) {
                  RT.fieldStyles[fnum] = loadedStyles[k].index;
                  styleMatched = true;
                  break;
               }
            }
            if (styleMatched) continue;

            if (styleIndex < FW_STYLE_FIELDS_MIN_INDEX) continue;

            StyleInfo fieldStyle;
            _configIO.parseFieldStyle(styleText, fieldStyle);

            sci(SCI_STYLESETBACK, styleIndex, fieldStyle.backColor);
            sci(SCI_STYLESETFORE, styleIndex, fieldStyle.foreColor);
            sci(SCI_STYLESETBOLD, styleIndex, fieldStyle.bold);
            sci(SCI_STYLESETITALIC, styleIndex, fieldStyle.italics);

            RT.fieldStyles[fnum] = styleIndex;
            loadedStyles.emplace_back(loadedStyle{ styleIndex, styleText });
            --styleIndex;
         }
      }
   }

   fwVizRegexed = fileType;
   return recTypeCount;
}

// ---------------------------------------------------------------------------
// Styling
// ---------------------------------------------------------------------------

void VizEngine::clearStyles(const Sci& sci) {
   if (!sci) return;

   sci(SCI_STARTSTYLING, 0, 0);
   sci(SCI_SETSTYLING, sci(SCI_GETLENGTH), STYLE_DEFAULT);
}

void VizEngine::visibleLines(const Sci& sci, intptr_t& startLine, intptr_t& endLine) {
   intptr_t linesOnScreen, firstVisible;

   linesOnScreen = sci(SCI_LINESONSCREEN);
   firstVisible = sci(SCI_GETFIRSTVISIBLELINE);
   startLine = sci(SCI_DOCLINEFROMVISIBLE, firstVisible);
   endLine = sci(SCI_DOCLINEFROMVISIBLE, firstVisible + linesOnScreen);
}

int VizEngine::splitFields(string_view lineText, const string& delim, size_t fieldCount,
   vector<int>& starts, vector<int>& ends) {
   starts.assign(fieldCount, -1);
   ends.assign(fieldCount, -1);

   const size_t lineLength{ lineText.length() };
   const size_t delimWidth{ delim.length() };
   if (delimWidth < 1) return 0;

   size_t fieldStartPos{}, fieldEndPos, nextDelim;
   size_t i{};

   for (; (i < fieldCount) && (fieldStartPos <= lineLength); ++i) {
      nextDelim = lineText.find(delim, fieldStartPos);
      fieldEndPos = ((nextDelim == string_view::npos) ? lineLength : nextDelim) - 1;

      starts[i] = static_cast<int>(fieldStartPos);
      ends[i] = static_cast<int>(fieldEndPos);

      if (fieldEndPos < fieldStartPos) {
         fieldStartPos += delimWidth;
         continue;
      }

      fieldStartPos = fieldEndPos + delimWidth + 1;
   }

   return static_cast<int>(i);
}

void VizEngine::applyLexer(const Sci& sci, const string& fileType, const string& fileDelim, const wstring& fileTheme,
   const intptr_t startLine, intptr_t endLine) {
   if (!sci) return;
   if (fileType.empty()) return;

   int delimWidth{ static_cast<int>(fileDelim.length()) };
   if (delimWidth < 1) return;

   if (fileTheme.empty()) return;

   if (vThemes.size() < 1) return;

   int shiftPerRec{ vThemes[0].styleCount };
   if (shiftPerRec < 1) return;

   intptr_t lineCount;
   lineCount = sci(SCI_GETLINECOUNT);
   if (endLine > lineCount) endLine = lineCount;

   // set shiftPerRec to an integer just less than half of base theme's styleCount
   shiftPerRec = (shiftPerRec < 5) ? 1 : ((shiftPerRec + 1) >> 1) - 1;

   string lineTextCStr(FW_LINE_MAX_LENGTH, '\0');
   intptr_t caretLine, lineStartPos, lineEndPos;
   size_t lineLength;
   const size_t regexedCount{ vRecInfo.size() };
   const intptr_t docLength{ sci(SCI_GETLENGTH) };

   caretLine = sci(SCI_LINEFROMPOSITION, sci(SCI_GETCURRENTPOS));

   caretRecordRegIndex = -1;
   caretRecordStartPos = 0;
   caretRecordEndPos = 0;

   vector<int> fieldStarts, fieldEnds;

   for (auto currentLine{ startLine }; currentLine < endLine; ++currentLine) {
      if (sci(SCI_LINELENGTH, currentLine) > FW_LINE_MAX_LENGTH) continue;

      sci(SCI_GETLINE, currentLine, reinterpret_cast<intptr_t>(lineTextCStr.data()));
      lineStartPos = sci(SCI_POSITIONFROMLINE, currentLine);
      lineEndPos = sci(SCI_GETLINEENDPOSITION, currentLine);

      lineLength = static_cast<size_t>(lineEndPos - lineStartPos);
      if (lineLength < 1) continue;

      string_view lineText{ lineTextCStr.c_str(), lineLength };
      string lineTextChomped{ lineText };

      int colorOffset{};
      size_t regexIndex{};

      while (regexIndex < regexedCount) {
         if (regex_match(lineTextChomped, vRecInfo[regexIndex].regExpr)) {
            if (caretLine == currentLine) {
               caretRecordRegIndex = static_cast<int>(regexIndex);
               caretRecordStartPos = lineStartPos;
               caretRecordEndPos = lineEndPos;
            }

            break;
         }

         ++regexIndex;
         colorOffset += shiftPerRec;
      }

      if (regexIndex >= regexedCount) continue;

      wstring recTheme{ vRecInfo[regexIndex].theme };
      size_t themeIndex{};

      if ((recTheme != L"") && (recTheme != fileTheme)) {
         for (size_t i{ 0 }; i < vThemes.size(); ++i) {
            if (recTheme == vThemes[i].name) {
               themeIndex = i;
               colorOffset = 0;
               break;
            }
         }
      }

      const int& styleRangeStart{ vThemes[themeIndex].rangeStartIndex };
      const int& styleCount{ vThemes[themeIndex].styleCount };
      if (styleCount < 1) continue;

      size_t styleIndex{};
      const vector<int>& recFieldStyles{ vRecInfo[regexIndex].fieldStyles };
      const size_t fieldCount{ vRecInfo[regexIndex].fieldLabels.size() };

      const int reached{ splitFields(lineText, fileDelim, fieldCount, fieldStarts, fieldEnds) };

      if (caretLine == currentLine) {
         caretFieldStartPositions = fieldStarts;
         caretFieldEndPositions = fieldEnds;
         caretFieldsReached = reached;
      }

      // Where upstream's field walk stopped: one past the last field's
      // delimiter (or past the line end).
      size_t fieldStartPos{};

      for (int i{}; i < reached; ++i) {
         const intptr_t fieldBegin{ fieldStarts[i] }, fieldEnd{ fieldEnds[i] };

         if (fieldEnd < fieldBegin) {
            fieldStartPos = static_cast<size_t>(fieldBegin) + delimWidth;
            continue;
         }

         styleIndex = (recFieldStyles[i] >= 0) ?
            recFieldStyles[i] : styleRangeStart + ((i + colorOffset) % styleCount);

         sci(SCI_STARTSTYLING, lineStartPos + fieldBegin, 0);
         sci(SCI_SETSTYLING, (fieldEnd - fieldBegin + 1), styleIndex);

         fieldStartPos = static_cast<size_t>(fieldEnd) + delimWidth + 1;
      }

      // Data past the defined fields takes the theme's EOL style (upstream
      // styles one byte further, into the line end; kept within the document).
      if (fieldCount > 0 && fieldStartPos <= lineLength) {
         intptr_t from{ lineStartPos + static_cast<intptr_t>(fieldStartPos) };
         intptr_t len{ static_cast<intptr_t>(lineLength - fieldStartPos + 1) };
         if (from + len > docLength) len = docLength - from;

         if (len > 0) {
            sci(SCI_STARTSTYLING, from, 0);
            sci(SCI_SETSTYLING, len, styleRangeStart - 1);
         }
      }
   }
}

// ---------------------------------------------------------------------------
// Cursor Position Data
// ---------------------------------------------------------------------------

VizEngine::CaretInfo VizEngine::caretFieldInfo(const Sci& sci, const string& fileType, const string& fileDelim,
   const intptr_t startLine, const intptr_t endLine, bool showCalltip) {
   CaretInfo out{};
   if (!sci || fileType.empty()) return out;

   int delimWidth{ static_cast<int>(fileDelim.length()) };
   if (delimWidth < 1) return out;

   wstring fieldInfoText{};
   intptr_t caretPos;
   intptr_t caretLine;
   wstring newLine{ L"\n" };

   caretFieldIndex = -1;
   caretPos = sci(SCI_GETCURRENTPOS);
   caretLine = sci(SCI_LINEFROMPOSITION, caretPos);

   if (caretLine < startLine || caretLine > endLine) {
      return out;
   }

   if (caretRecordRegIndex < 0 || caretRecordRegIndex >= static_cast<int>(vRecInfo.size())) {
      if (sci(SCI_POSITIONFROMLINE, caretLine) == sci(SCI_GETLINEENDPOSITION, caretLine)) {
         fieldInfoText = CUR_POS_DATA_BLANK_LINE;
      }
      else {
         fieldInfoText = CUR_POS_DATA_UNKOWN_REC;
      }
   }
   else {
      RecordInfo& FLD{ vRecInfo[caretRecordRegIndex] };
      int caretColumn;
      int fieldCount, matchedField{ -1 };

      caretColumn = static_cast<int>(caretPos - caretRecordStartPos);

      fieldInfoText = CUR_POS_DATA_REC_TYPE + FLD.label;
      fieldCount = static_cast<int>(FLD.fieldLabels.size());

      // A field owns its trailing delimiter (the caret on a delimiter reports
      // the field before it, marked ">>").
      const int reached{ std::min(caretFieldsReached, static_cast<int>(caretFieldStartPositions.size())) };
      for (int i{}; i < reached; ++i) {
         if (caretColumn >= caretFieldStartPositions[i] && caretColumn <= caretFieldEndPositions[i] + delimWidth) {
            matchedField = i;
            break;
         }
      }

      fieldInfoText += newLine + CUR_POS_DATA_REC_FIELD_NUM +
         ((matchedField < 0) ? L"_" : to_wstring(matchedField + 1)) +
         L"/" + to_wstring(fieldCount) + CUR_POS_DATA_CUR_DEFINED;

      if (matchedField < 0) {
         fieldInfoText += newLine + CUR_POS_DATA_OVERFLOW;
      }
      else {
         caretFieldIndex = matchedField;
         fieldInfoText += newLine + CUR_POS_DATA_FIELD_LABEL;

         if (fieldCount == 0 || matchedField >= fieldCount)
            fieldInfoText += CUR_POS_DATA_FIELD_NUM + to_wstring(matchedField + 1);
         else if (caretColumn > caretFieldEndPositions[matchedField])
            fieldInfoText += L">>" + FLD.fieldLabels[matchedField];
         else
            fieldInfoText += FLD.fieldLabels[matchedField];

         const int fieldBegin{ caretFieldStartPositions[matchedField] };
         const int fieldEnd{ caretFieldEndPositions[matchedField] };

         fieldInfoText += newLine + CUR_POS_DATA_FIELD_START + to_wstring(fieldBegin + 1);
         fieldInfoText += newLine + CUR_POS_DATA_FIELD_WIDTH + to_wstring(fieldEnd - fieldBegin + 1);
         fieldInfoText += newLine + CUR_POS_DATA_FIELD_COL + to_wstring(caretColumn - fieldBegin + 1);
      }
   }

   wchar_t byteInfo[200];
   unsigned char startChar = static_cast<unsigned char>(sci(SCI_GETCHARAT, caretPos));

   if (!(startChar & 0x80)) {
      swprintf(byteInfo, 200, L"0x%X [%u]", startChar, startChar);
      fieldInfoText += newLine + CUR_POS_DATA_ANSI_BYTE + wstring(byteInfo);
   }
   else {
      swprintf(byteInfo, 200, L"%X", startChar);
      fieldInfoText += newLine + CUR_POS_DATA_UTF8_BYTES + wstring(byteInfo);

      int unicodeHead{ 0 }, unicodeTail{ 0 };
      unsigned char nextChar{};

      nextChar = static_cast<unsigned char>(sci(SCI_GETCHARAT, caretPos + 1));
      swprintf(byteInfo, 200, L" %X", nextChar);
      fieldInfoText += wstring(byteInfo);

      unicodeHead = (startChar & 31) << 6;
      unicodeTail = (nextChar & 63);

      if ((startChar & 0xE0) == 0xE0) {
         nextChar = static_cast<unsigned char>(sci(SCI_GETCHARAT, caretPos + 2));
         swprintf(byteInfo, 200, L" %X", nextChar);
         fieldInfoText += wstring(byteInfo);

         unicodeHead = (startChar & 15) << 12;
         unicodeTail = (unicodeTail << 6) + (nextChar & 63);

         if ((startChar & 0xF0) == 0xF0) {
            nextChar = static_cast<unsigned char>(sci(SCI_GETCHARAT, caretPos + 3));
            swprintf(byteInfo, 200, L" %X", nextChar);
            fieldInfoText += wstring(byteInfo);

            unicodeHead = (startChar & 7) << 18;
            unicodeTail = (unicodeTail << 6) + (nextChar & 63);
         }
      }

      swprintf(byteInfo, 200, L"  (U+%X)", (unicodeHead + unicodeTail));
      fieldInfoText += wstring(byteInfo);
   }

   out.shown = true;
   out.text = fieldInfoText;
   out.caretPos = caretPos;

   if (showCalltip) {
      int foldLevel{ static_cast<int>(sci(SCI_GETFOLDLEVEL, caretLine)) };

      if (foldLevel > 0) {
         int level{ (foldLevel - SC_FOLDLEVELBASE) & SC_FOLDLEVELNUMBERMASK };
         fieldInfoText += L"\n" + wstring(40, '-') +
            ((foldLevel & SC_FOLDLEVELHEADERFLAG) ?
               L"\n  Fold Header: " + to_wstring(level + 1) :
               L"\n   Fold Level: " + to_wstring(level));
      }

      out.calltipText = Utils::WideToNarrow(fieldInfoText);
   }

   return out;
}

// ---------------------------------------------------------------------------
// Field navigation / copy / paste
// ---------------------------------------------------------------------------

int VizEngine::getFieldEdges(const int fieldIdx, intptr_t& leftPos, intptr_t& width) const {
   if (caretRecordRegIndex < 0 || caretRecordRegIndex >= static_cast<int>(vRecInfo.size())) return -1;

   const RecordInfo& FLD{ vRecInfo[caretRecordRegIndex] };

   if (fieldIdx < 0 || fieldIdx >= static_cast<int>(FLD.fieldLabels.size())) return -1;

   // A field the caret line does not reach (fewer fields than defined) has no
   // edges; upstream left it at 0 and moved the caret to the line start.
   if (fieldIdx >= caretFieldsReached || fieldIdx >= static_cast<int>(caretFieldStartPositions.size())) return -1;

   const int& leftOffset{ caretFieldStartPositions[fieldIdx] };
   const int& rightOffset{ caretFieldEndPositions[fieldIdx] };

   leftPos = caretRecordStartPos + leftOffset;
   width = (rightOffset >= leftOffset) ? (rightOffset - leftOffset + 1) : 0;

   return 0;
}

bool VizEngine::moveToFieldEdge(const Sci& sci, const int fieldIdx, bool jumpTo, bool rightEdge) {
   if (!sci) return false;

   // Not on a record (blank or unknown line): upstream sent the caret to
   // caretRecordEndPos - 1, i.e. the start of the document.
   if (caretRecordRegIndex < 0) return false;

   intptr_t caretPos{ sci(SCI_GETCURRENTPOS) };

   if (fieldIdx < 0) {
      if (caretPos >= caretRecordEndPos) {
         caretPos = caretRecordEndPos - 1;
         sci(SCI_GOTOPOS, caretPos);
      }
      return false;
   }

   intptr_t leftPos{}, rightPos{}, width{};

   if (getFieldEdges(fieldIdx, leftPos, width) < 0) return false;
   rightPos = leftPos + width - (width ? 1 : 0);

   if (!jumpTo) {
      if (rightEdge) {
         if (caretPos >= rightPos && caretPos < caretRecordEndPos)
            if (getFieldEdges(fieldIdx + 1, leftPos, width) < 0) return false;
      }
      else {
         if (caretPos == leftPos && caretPos > caretRecordStartPos)
            if (getFieldEdges(fieldIdx - 1, leftPos, width) < 0) return false;
      }
   }

   rightPos = leftPos + width - (width ? 1 : 0);
   sci(SCI_SETXCARETPOLICY, CARET_JUMPS | CARET_EVEN, 0);
   sci(SCI_GOTOPOS, (rightEdge ? rightPos : leftPos));
   return true;
}

void VizEngine::fieldCopy(const Sci& sci) {
   if (caretFieldIndex < 0 || !sci) return;

   intptr_t leftPos{}, width{};
   if (getFieldEdges(caretFieldIndex, leftPos, width) < 0) return;
   if (width < 1) return;

   sci(SCI_COPYRANGE, leftPos, leftPos + width);
}

void VizEngine::fieldPaste(const Sci& sci, const wstring& clipText) {
   if (caretFieldIndex < 0 || !sci) return;

   intptr_t leftPos{}, width{};
   if (getFieldEdges(caretFieldIndex, leftPos, width) < 0) return;

   int clipLength{ static_cast<int>(clipText.length()) };
   if (clipLength < 1) return;

   string text{ Utils::WideToNarrow(clipText) };

   // One undo step (upstream: two).
   sci(SCI_BEGINUNDOACTION);
   if (width > 0)
      sci(SCI_DELETERANGE, leftPos, width);

   sci(SCI_INSERTTEXT, leftPos, reinterpret_cast<intptr_t>(text.c_str()));
   sci(SCI_ENDUNDOACTION);
}

// ---------------------------------------------------------------------------
// Auto-detect File Type
// ---------------------------------------------------------------------------

string VizEngine::detectFileTypeByVizConfig(const Sci& sci, bool defaultVizConfig) {
   string fileType{};
   if (!sci) return fileType;

   if (defaultVizConfig) {
      _configIO.defaultVizConfig();
   }
   else {
      _configIO.userVizConfig();
      if (!_configIO.checkConfigFilesforUTF8()) return fileType;
   }

   string lineTextCStr(FW_LINE_MAX_LENGTH, '\0');
   intptr_t startPos, endPos;

   vector<string> fileTypes;
   _configIO.getConfigValueList(fileTypes, "Base", "FileTypes");

   for (const string& fType : fileTypes) {
      bool matched{ false };

      for (int i{}; i < ADFT_MAX; ++i) {
         char idx[5];
         snprintf(idx, 5, "%02d", i + 1);

         intptr_t line = _configIO.getConfigInt(fType, "ADFT_Line_" + string{ idx });
         if (line == 0) continue;

         string strRegex = _configIO.getConfigStringA(fType, "ADFT_Regex_" + string{ idx });
         if (strRegex.empty()) continue;
         if (Utils::isInvalidRegex(strRegex)) continue;

         intptr_t lineCount = sci(SCI_GETLINECOUNT);

         line += (line < 0) ? lineCount : -1;
         if (line < 0 || line >= lineCount) continue;

         if (strRegex.substr(strRegex.length() - 1) != "$")
            strRegex += ".*";

         if (sci(SCI_LINELENGTH, line) > FW_LINE_MAX_LENGTH)
            continue;

         sci(SCI_GETLINE, line, reinterpret_cast<intptr_t>(lineTextCStr.data()));
         startPos = sci(SCI_POSITIONFROMLINE, line);
         endPos = sci(SCI_GETLINEENDPOSITION, line);
         string_view lineText{ lineTextCStr.c_str(), static_cast<size_t>(endPos - startPos) };

         if (regex_match(string{ lineText }, std::regex{ strRegex }))
            matched = true;
         else {
            matched = false;
            break;
         }
      }

      if (matched) {
         fileType = fType;
         break;
      }
   }

   if (defaultVizConfig && fileType.empty())
      _configIO.userVizConfig();

   return fileType;
}

// ---------------------------------------------------------------------------
// Folding
// ---------------------------------------------------------------------------

bool VizEngine::applyFolding(const Sci& sci, const vector<FoldingInfo>& foldingInfoListIn) {
   if (!sci) return false;

   vector<FoldingInfo> foldingInfoList{ foldingInfoListIn };
   const size_t regexedCount{ vRecInfo.size() };

   string lineTextCStr(FW_LINE_MAX_LENGTH, '\0');
   string recStartText{};

   size_t startPos, endPos;

   vector<FoldingInfo> foldStack{ {} };
   int currentLevel{ 0 };
   bool bFoldExists{};

   const intptr_t lineCount{ sci(SCI_GETLINECOUNT) };
   const intptr_t endLine{ lineCount };

   for (intptr_t currentLine{}; currentLine < endLine; ++currentLine) {
      if (sci(SCI_LINELENGTH, currentLine) > FW_LINE_MAX_LENGTH) {
         continue;
      }

      sci(SCI_GETLINE, currentLine, reinterpret_cast<intptr_t>(lineTextCStr.data()));
      startPos = static_cast<size_t>(sci(SCI_POSITIONFROMLINE, currentLine));
      endPos = static_cast<size_t>(sci(SCI_GETLINEENDPOSITION, currentLine));
      string_view lineText{ lineTextCStr.c_str(), static_cast<size_t>(endPos - startPos) };

      // Every line is a record
      recStartText = lineText;

      if (lineText.empty()) {
         continue;
      }

      size_t regexIndex{};

      while (regexIndex < regexedCount) {
         if (regex_match(recStartText, vRecInfo[regexIndex].regExpr)) break;
         ++regexIndex;
      }

      if (regexIndex >= regexedCount) {
         sci(SCI_SETFOLDLEVEL, currentLine, SC_FOLDLEVELBASE | currentLevel);
         continue;
      }

      FoldingInfo* pLevelFI{ &foldStack.back() };
      wchar_t recTypeCode[7];
      swprintf(recTypeCode, 7, L"REC%03d", static_cast<int>(regexIndex + 1));

      bool bFoldLevelRec{};
      FoldingInfo* pLineFI{};

      for (size_t j{}; j < foldingInfoList.size(); ++j) {
         pLineFI = &foldingInfoList[j];

         if (static_cast<int>(regexIndex + 1) == pLineFI->recTypeIndex) {
            bFoldLevelRec = true;
            break;
         }
      }

      if (bFoldLevelRec) {
         while (currentLevel > 0 &&
            (pLevelFI->priority > pLineFI->priority ||
               (pLevelFI->priority == pLineFI->priority && !pLineFI->recursive) ||
               (!pLevelFI->endRecords.empty() && pLevelFI->endRecords.find(recTypeCode) != wstring::npos)))
         {
            foldStack.pop_back();
            pLevelFI = &foldStack.back();
            --currentLevel;

            if (pLevelFI->recursive && pLevelFI->priority <= pLineFI->priority) break;
         }

         sci(SCI_SETFOLDLEVEL, currentLine, SC_FOLDLEVELHEADERFLAG | SC_FOLDLEVELBASE | currentLevel);
         foldStack.emplace_back(*pLineFI);
         ++currentLevel;
         bFoldExists = true;
      }
      else {
         if (currentLevel > 0 &&
            !pLevelFI->endRecords.empty() &&
            pLevelFI->endRecords.find(recTypeCode) != wstring::npos) {
            foldStack.pop_back();
            pLevelFI = &foldStack.back();
            sci(SCI_SETFOLDLEVEL, currentLine, SC_FOLDLEVELBASE | currentLevel--);
         }
         else
            sci(SCI_SETFOLDLEVEL, currentLine, SC_FOLDLEVELBASE | currentLevel);
      }
   }

   return bFoldExists;
}

void VizEngine::removeFolding(const Sci& sci) {
   if (!sci) return;

   // First, unfold all levels
   expandFoldLevel(sci, true, MAXBYTE_LEVEL);

   const intptr_t lineCount{ sci(SCI_GETLINECOUNT) };

   const intptr_t endLine{ lineCount };
   for (intptr_t currentLine{}; currentLine < endLine; ++currentLine) {
      sci(SCI_SETFOLDLEVEL, currentLine, SC_FOLDLEVELBASE);
   }
}

void VizEngine::expandFoldLevel(const Sci& sci, bool bExpand, int foldLevel) {
   if (foldLevel < 0 || !sci) return;

   intptr_t lineCount{ sci(SCI_GETLINECOUNT) };

   for (intptr_t line{ 0 }; line < lineCount; ++line) {
      int level{ static_cast<int>(sci(SCI_GETFOLDLEVEL, line)) };
      if (!(level & SC_FOLDLEVELHEADERFLAG)) continue;

      level -= SC_FOLDLEVELBASE;
      if (foldLevel < MAXBYTE_LEVEL && foldLevel != (level & SC_FOLDLEVELNUMBERMASK)) continue;

      if (static_cast<bool>(sci(SCI_GETFOLDEXPANDED, line)) != bExpand)
         sci(SCI_TOGGLEFOLD, line);
   }
}

bool VizEngine::toggleFolding(const Sci& sci) {
   if (!sci) return false;

   intptr_t currentLine, headerLine;

   currentLine = sci(SCI_LINEFROMPOSITION, sci(SCI_GETCURRENTPOS));

   if (sci(SCI_GETFOLDLEVEL, currentLine) & SC_FOLDLEVELHEADERFLAG)
      headerLine = currentLine;
   else {
      headerLine = sci(SCI_GETFOLDPARENT, currentLine);
      if (headerLine == -1) return false;
   }

   sci(SCI_TOGGLEFOLD, headerLine);
   return true;
}

// The Scintilla half of upstream enableFoldedControls(TRUE). The host already
// keeps margin 3 as a symbol fold margin with fold markers defined; this only
// (re)asserts it for the current editor, as upstream does.
void VizEngine::setFoldMargin(const Sci& sci) {
   if (!sci) return;

   sci(SCI_SETMARGINTYPEN, FOLDING_MARGIN, SC_MARGIN_SYMBOL);
   sci(SCI_SETMARGINMASKN, FOLDING_MARGIN, SC_MASK_FOLDERS);
   sci(SCI_SETMARGINSENSITIVEN, FOLDING_MARGIN, 1);
   if (sci(SCI_GETMARGINWIDTHN, FOLDING_MARGIN) < 12)
      sci(SCI_SETMARGINWIDTHN, FOLDING_MARGIN, 14);
   sci(SCI_SETFOLDFLAGS, SC_FOLDFLAG_LINEBEFORE_CONTRACTED | SC_FOLDFLAG_LINEAFTER_CONTRACTED, 0);

   if (sci(SCI_MARKERSYMBOLDEFINED, SC_MARKNUM_FOLDEROPEN) < SC_MARK_ARROWDOWN) {
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDEROPEN, SC_MARK_BOXMINUS);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDER, SC_MARK_BOXPLUS);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDERSUB, SC_MARK_VLINE);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDERTAIL, SC_MARK_LCORNER);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDERMIDTAIL, SC_MARK_TCORNER);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDEROPENMID, SC_MARK_BOXMINUSCONNECTED);
      sci(SCI_MARKERDEFINE, SC_MARKNUM_FOLDEREND, SC_MARK_BOXPLUSCONNECTED);
   }
}

// ---------------------------------------------------------------------------
// Data Extraction
// ---------------------------------------------------------------------------

wstring VizEngine::extractData(const Sci& sci, const string& fileDelim, const vector<RecordInfo>& recInfoList,
   const vector<LineItemInfo>& validLIs, bool trimSpaces) {
   wstring extract{};
   if (!sci || validLIs.empty()) return extract;

   int delimWidth{ static_cast<int>(fileDelim.length()) };
   if (delimWidth < 1) return extract;

   const vector<RecordInfo>* pRecInfoList{ &recInfoList };

   const intptr_t lineCount{ sci(SCI_GETLINECOUNT) };
   if (lineCount < 1) return extract;

   const size_t regexedCount{ pRecInfoList->size() };

   string lineTextCStr(FW_LINE_MAX_LENGTH, '\0');
   intptr_t lineStartPos, lineEndPos;
   size_t lineLength;

   bool recMatch{};

   string fieldText(FW_LINE_MAX_LENGTH, '\0');
   Sci_TextRangeFull sciTR{};
   sciTR.lpstrText = fieldText.data();

   const std::wregex regexTrimSpaces{ std::wregex(L"^\\s+|\\s+$") };
   wstring fieldData{};

   intptr_t fieldIndexedLine{ -1 };
   vector<int> lineFieldStartPositions, lineFieldEndPositions;
   int lineFieldsReached{};

   for (intptr_t currentLine{}; currentLine < lineCount; ++currentLine) {
      if (sci(SCI_LINELENGTH, currentLine) > FW_LINE_MAX_LENGTH) {
         continue;
      }

      sci(SCI_GETLINE, currentLine, reinterpret_cast<intptr_t>(lineTextCStr.data()));
      lineStartPos = sci(SCI_POSITIONFROMLINE, currentLine);
      lineEndPos = sci(SCI_GETLINEENDPOSITION, currentLine);

      lineLength = static_cast<size_t>(lineEndPos - lineStartPos);
      if (lineLength < 1) continue;

      string_view lineText{ lineTextCStr.c_str(), lineLength };
      string lineTextChomped{ lineText };

      size_t regexIndex{};

      while (regexIndex < regexedCount) {
         if (regex_match(lineTextChomped, pRecInfoList->at(regexIndex).regExpr)) break;
         ++regexIndex;
      }

      if (regexIndex >= regexedCount) continue;

      recMatch = false;

      for (size_t j{}; j < validLIs.size(); ++j) {
         const LineItemInfo& LI{ validLIs[j] };
         if (static_cast<int>(regexIndex) != LI.recType) continue;

         const RecordInfo& RI{ pRecInfoList->at(LI.recType) };
         if (LI.fieldType < 0 || LI.fieldType >= static_cast<int>(RI.fieldLabels.size())) continue;

         // Upstream splits the line once per line, but scans the whole line
         // buffer (stale bytes past the line end included) and stops one field
         // early; split it exactly as the lexer does instead.
         if (currentLine != fieldIndexedLine) {
            lineFieldsReached = splitFields(lineText, fileDelim, RI.fieldLabels.size(),
               lineFieldStartPositions, lineFieldEndPositions);
            fieldIndexedLine = currentLine;
         }

         // A field the line does not have is not extracted (upstream copied
         // the line's first character).
         if (LI.fieldType >= lineFieldsReached) continue;

         sciTR.chrg.cpMin = lineStartPos + lineFieldStartPositions[LI.fieldType];
         sciTR.chrg.cpMax = lineStartPos + lineFieldEndPositions[LI.fieldType] + 1;

         // (Upstream also maps cpMax 0 to the line end, a FWDataViz leftover
         // that turned an empty first field at the document start into the
         // whole line.)
         if (sciTR.chrg.cpMax > lineEndPos)
            sciTR.chrg.cpMax = lineEndPos;

         if (sciTR.chrg.cpMin <= lineEndPos && sciTR.chrg.cpMin >= 0) {
            if (sciTR.chrg.cpMax < sciTR.chrg.cpMin) sciTR.chrg.cpMax = sciTR.chrg.cpMin;
            sci(SCI_GETTEXTRANGEFULL, 0, reinterpret_cast<intptr_t>(&sciTR));

            fieldData = Utils::NarrowToWide(fieldText.c_str());
            if (trimSpaces)
               fieldData = std::regex_replace(fieldData, regexTrimSpaces, L"");

            extract += validLIs[j].prefix + fieldData + validLIs[j].suffix;
            recMatch = true;
         }
      }

      if (recMatch) extract += L"\n";
   }

   return extract;
}
