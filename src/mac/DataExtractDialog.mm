// DataExtractDialog - upstream Dialogs/DataExtractDialog.cpp (NestedDSV Data
// Extraction): up to 30 line items (3 pages of 10) of prefix + record field +
// suffix, reusable templates in Extracts.ini, and the result in a new tab.
//
// Keyboard (upstream Ctrl -> Command; Insert/Delete -> + / -):
//   Up / Down            previous / next line item
//   Cmd+Up / Cmd+Down    move the line item up / down
//   Page Up / Page Down  first / last line item of the page
//   Cmd+Page Up / Down   previous / next page
//   Cmd+Home / Cmd+End   first Prefix / last Suffix
//   Opt+Home / Opt+End   Prefix / Suffix of the current line item
//   Cmd+= (+) / Cmd+-    insert / delete a line item
//   Cmd+Shift+= / -      add / delete a page
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "PluginDefinition.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

#include <Carbon/Carbon.h>

constexpr int LINES_PER_PAGE{ 10 };
constexpr int MAX_PAGES{ 3 };
constexpr int MAX_BUFFER_LINES{ LINES_PER_PAGE * MAX_PAGES };
constexpr int MAX_TEMPLATE_NAME{ 50 };
static const int IDM_FILE_NEW_CMD{ 41001 };  // menuCmdID.h: IDM_FILE + 1

typedef VizEngine::LineItemInfo LineItemInfo;

@implementation NDDataExtractDialog {
   NSTextField* _seq[LINES_PER_PAGE];
   NSTextField* _prefix[LINES_PER_PAGE];
   NSPopUpButton* _record[LINES_PER_PAGE];
   NSPopUpButton* _field[LINES_PER_PAGE];
   NSTextField* _suffix[LINES_PER_PAGE];
   NSButton* _add[LINES_PER_PAGE];
   NSButton* _del[LINES_PER_PAGE];
   NSTextField* _indicator;
   NSButton* _trim;
   NSButton *_pagePrev, *_pageNext, *_pageAdd, *_pageDel, *_itemDown, *_itemUp;
   NSButton* _currOnly;
   NSPopUpButton* _templates;
   NSTextField* _templateName;
   NSButton *_saveTemplate, *_deleteTemplate;
   id _keyMonitor;

   int currentLineItem, currentPage;
   string extractsConfigFile, initFileType;
   wstring initFileTypeLabel;
   vector<VizEngine::RecordInfo> recInfoList;
   vector<LineItemInfo> liBuffer;
}

+ (instancetype)shared {
   static NDDataExtractDialog* d{ [[NDDataExtractDialog alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 1000 }, H{ 524 };
   self.window = fwMakeDialog(NS(DATA_EXTRACT_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   fwLabel(v, NS(DATA_EXTRACT_PREFIX_LABEL), NSMakeRect(46, 14, 200, 16));
   fwLabel(v, NS(DATA_EXTRACT_RECORD_LABEL), NSMakeRect(266, 14, 200, 16));
   fwLabel(v, NS(DATA_EXTRACT_FIELD_LABEL), NSMakeRect(486, 14, 34, 16));
   _trim = fwCheck(v, NS(DATA_EXTRACT_FIELD_TRIM), NSMakeRect(516, 13, 186, 18), nil, nil);
   fwLabel(v, NS(DATA_EXTRACT_SUFFIX_LABEL), NSMakeRect(710, 14, 200, 16));
   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 32, 10, 20, 20), self, @selector(onInfo:));

   for (int i{}; i < LINES_PER_PAGE; ++i) {
      const CGFloat y{ 38.0 + i * 31 };
      _seq[i] = fwLabel(v, @"", NSMakeRect(12, y + 3, 28, 16));
      _seq[i].alignment = NSTextAlignmentRight;
      _seq[i].textColor = NSColor.secondaryLabelColor;
      _prefix[i] = fwEdit(v, NSMakeRect(46, y, 212, 22), self);
      _record[i] = fwPopup(v, NSMakeRect(264, y, 214, 22), self, @selector(onRecord:));
      _record[i].tag = i;
      _field[i] = fwPopup(v, NSMakeRect(484, y, 214, 22), self, @selector(onField:));
      _field[i].tag = i;
      _suffix[i] = fwEdit(v, NSMakeRect(706, y, 212, 22), self);
      _add[i] = fwIconButton(v, @"plus.circle.fill", @"+", @"Insert Line Item  [⌘+]", NSMakeRect(924, y + 1, 20, 20), self, @selector(onAdd:));
      _add[i].contentTintColor = NSColor.systemGreenColor;
      _add[i].tag = i;
      _del[i] = fwIconButton(v, @"minus.circle.fill", @"-", @"Delete Line Item  [⌘-]", NSMakeRect(946, y + 1, 20, 20), self, @selector(onDel:));
      _del[i].contentTintColor = NSColor.systemRedColor;
      _del[i].tag = i;
      for (NSTextField* f in @[ _prefix[i], _suffix[i] ]) {
         [NDInputFilter filterFor:f title:@"Text too long" text:@"Prefix and Suffix texts are limited to 260 characters." accepts:^BOOL(NSString* s) { return s.length <= 260; }];
      }
   }
   _indicator = fwLabel(v, @"●", NSMakeRect(970, 42, 14, 14));
   _indicator.font = [NSFont systemFontOfSize:8];
   _indicator.textColor = NSColor.controlAccentColor;

   const CGFloat by{ 352 };
   _pagePrev = fwIconButton(v, @"chevron.backward.2", @"«", @"Previous Page  [⌘Page Up]", NSMakeRect(16, by, 22, 20), self, @selector(onPagePrev:));
   _pageNext = fwIconButton(v, @"chevron.forward.2", @"»", @"Next Page  [⌘Page Down]", NSMakeRect(40, by, 22, 20), self, @selector(onPageNext:));
   _pageAdd = fwIconButton(v, @"doc.badge.plus", @"+P", @"Add Page  [⌘⇧+]", NSMakeRect(72, by, 22, 20), self, @selector(onPageAdd:));
   _pageDel = fwIconButton(v, @"doc.badge.ellipsis", @"-P", @"Delete Page  [⌘⇧-]", NSMakeRect(96, by, 22, 20), self, @selector(onPageDel:));
   _pageDel.contentTintColor = NSColor.systemRedColor;
   _itemDown = fwIconButton(v, @"chevron.down", @"▼", @"Move down the selected Line Item  [⌘↓]", NSMakeRect(924, by, 20, 20), self, @selector(onItemDown:));
   _itemUp = fwIconButton(v, @"chevron.up", @"▲", @"Move up the selected Line Item  [⌘↑]", NSMakeRect(946, by, 20, 20), self, @selector(onItemUp:));

   NSButton* keys{ fwButton(v, NS(DATA_EXTRACT_KEYBOARD_TIP), NSMakeRect(14, by + 30, 200, 18), self, @selector(onKeysHelp:)) };
   keys.bordered = NO;
   keys.alignment = NSTextAlignmentLeft;
   keys.attributedTitle = [[NSAttributedString alloc] initWithString:NS(DATA_EXTRACT_KEYBOARD_TIP)
      attributes:@{ NSForegroundColorAttributeName : NSColor.linkColor, NSFontAttributeName : fwFont(),
                    NSUnderlineStyleAttributeName : @(NSUnderlineStyleSingle) }];
   keys.toolTip = @"↑ ↓  previous / next line item\n⌘↑ ⌘↓  move the line item\nPage Up / Down  first / last line item of the page\n"
                  @"⌘Page Up / Down  previous / next page\n⌘Home / ⌘End  first Prefix / last Suffix\n"
                  @"⌥Home / ⌥End  Prefix / Suffix of the line item\n⌘+ / ⌘-  insert / delete a line item\n⌘⇧+ / ⌘⇧-  add / delete a page";
   fwWrapLabel(v, NS(DATA_EXTRACT_NEW_LINE_TAB), NSMakeRect(16, by + 58, 230, 56));

   fwGroup(v, NS(DATA_EXTRACT_TEMPLATE_GROUP), NSMakeRect(262, by + 16, 440, 140));
   _currOnly = fwCheck(v, NS(DATA_EXTRACT_TEMPLATE_CURR), NSMakeRect(370, by + 42, 260, 18), self, @selector(onCurrOnly:));
   fwLabel(v, NS(DATA_EXTRACT_TEMPLATE_LOAD), NSMakeRect(274, by + 72, 96, 16)).alignment = NSTextAlignmentRight;
   _templates = fwPopup(v, NSMakeRect(374, by + 69, 214, 22), self, @selector(onTemplate:));
   _saveTemplate = fwButton(v, NS(DATA_EXTRACT_TEMPLATE_SAVE), NSMakeRect(590, by + 67, 104, 24), self, @selector(onSaveTemplate:));
   fwLabel(v, NS(DATA_EXTRACT_TEMPLATE_NAME), NSMakeRect(274, by + 106, 96, 16)).alignment = NSTextAlignmentRight;
   _templateName = fwEdit(v, NSMakeRect(376, by + 103, 210, 22), self);
   [NDInputFilter filterFor:_templateName title:NS(DATA_EXTRACT_INVTEMPL_TITLE) text:NS(DATA_EXTRACT_INVTEMPL_MSG) accepts:^BOOL(NSString* s) {
      return [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"[]"]].location == NSNotFound &&
         s.length <= MAX_TEMPLATE_NAME;
   }];
   fwButton(v, NS(DATA_EXTRACT_TEMPLATE_NEW), fwStrip(592, by + 101, 102, 2, 0), self, @selector(onNewTemplate:));
   _deleteTemplate = fwButton(v, NS(DATA_EXTRACT_TEMPLATE_DEL), fwStrip(592, by + 101, 102, 2, 1), self, @selector(onDeleteTemplate:));

   NSButton* ex{ fwButton(v, NS(DATA_EXTRACT_EXTRACT_BTN), NSMakeRect(784, by + 64, 124, 24), self, @selector(onExtract:)) };
   ex.keyEquivalent = @"\r";
   fwButton(v, NS(DATA_EXTRACT_CLOSE_BTN), NSMakeRect(784, by + 98, 124, 24), self, @selector(onClose:));
}

- (void)showForFileType:(const string&)fileType records:(const vector<VizEngine::RecordInfo>&)records {
   if (!self.window) [self build];
   fwShowDialog(self.window);

   initFileType = fileType;
   recInfoList = records;
   initFileTypeLabel = config().getConfigWideChar(initFileType, "FileLabel");
   extractsConfigFile = Utils::WideToNarrow(config().getConfigFile(ConfigIO::CONFIG_EXTRACTS));
   _currOnly.state = NSControlStateValueOn;

   [self initRecTypeLists];
   [self loadTemplatesList];
   [self newTemplate];
   [self moveIndicators:0 focusPrefix:YES];
   [self installKeyMonitor];
}

// ── upstream logic ─────────────────────────────────────────────────────────

- (void)resetDropDown:(NSPopUpButton*)p {
   fwPopupSetItems(p, @[ @"-" ]);
   fwPopupSelect(p, 0);
}

- (void)initRecTypeLists {
   NSMutableArray<NSString*>* items{ [NSMutableArray arrayWithObject:@"-"] };
   for (const auto& RT : recInfoList) [items addObject:NSRaw(RT.label)];
   for (int i{}; i < LINES_PER_PAGE; ++i) {
      fwPopupSetItems(_record[i], items);
      fwPopupSelect(_record[i], 0);
   }
}

- (void)initLineItemFieldList:(int)line {
   [self resetDropDown:_field[line]];

   string fileType{};
   if (!dsvPanel().getDocFileType(fileType) || (initFileType != fileType)) return;

   NSInteger RTIndex{ _record[line].indexOfSelectedItem };
   if (RTIndex <= 0 || RTIndex > static_cast<NSInteger>(recInfoList.size())) return;

   NSMutableArray<NSString*>* items{ [NSMutableArray arrayWithObject:@"-"] };
   for (const wstring& f : recInfoList[static_cast<size_t>(RTIndex - 1)].fieldLabels) [items addObject:NSRaw(f)];
   fwPopupSetItems(_field[line], items);
   fwPopupSelect(_field[line], 0);
}

- (int)pageCount:(int)items {
   if (items == 0) items = static_cast<int>(liBuffer.size());
   return ((items - 1) / 10) + 1;
}

- (void)moveIndicators:(int)line focusPrefix:(BOOL)focusPrefix {
   currentLineItem = line;

   NSRect r{ _del[line].frame };
   _indicator.frame = NSMakeRect(NSMaxX(r) + 4, NSMinY(r) + 3, 14, 14);

   _itemDown.enabled = line < LINES_PER_PAGE - 1 || currentPage < [self pageCount:0] - 1;
   _itemUp.enabled = line > 0 || currentPage > 0;

   if (focusPrefix) [self.window makeFirstResponder:_prefix[line]];
}

static bool isBlankLineItem(const LineItemInfo& li) {
   return (li.prefix.length() + li.suffix.length() + li.recType + li.fieldType == 0);
}

- (void)getLineItem:(int)line into:(LineItemInfo&)li {
   li.prefix = W(_prefix[line].stringValue);
   li.suffix = W(_suffix[line].stringValue);
   li.recType = static_cast<int>(_record[line].indexOfSelectedItem);
   li.fieldType = static_cast<int>(_field[line].indexOfSelectedItem);
   if (li.recType < 0) li.recType = 0;
   if (li.fieldType < 0) li.fieldType = 0;
}

- (void)setLineItem:(int)line from:(const LineItemInfo&)li {
   _prefix[line].stringValue = NSRaw(li.prefix);
   _suffix[line].stringValue = NSRaw(li.suffix);
   fwPopupSelect(_record[line], li.recType);
   [self initLineItemFieldList:line];
   fwPopupSelect(_field[line], li.fieldType);
}

- (void)readPage {
   size_t seq{ static_cast<size_t>(currentPage) * LINES_PER_PAGE };
   if (liBuffer.size() < seq + LINES_PER_PAGE) liBuffer.resize(seq + LINES_PER_PAGE);

   for (int i{}; i < LINES_PER_PAGE; ++i) [self getLineItem:i into:liBuffer[seq + static_cast<size_t>(i)]];
}

- (void)loadPage:(int)pageNum {
   size_t seq{ static_cast<size_t>(pageNum) * LINES_PER_PAGE };
   if (pageNum < 0 || liBuffer.size() <= seq) return;
   if (liBuffer.size() < seq + LINES_PER_PAGE) liBuffer.resize(seq + LINES_PER_PAGE);

   currentPage = pageNum;
   [self enablePageButtons];

   for (int i{}; i < LINES_PER_PAGE; ++i) {
      [self setLineItem:i from:liBuffer[seq]];
      _seq[i].stringValue = [NSString stringWithFormat:@"%zu", ++seq];
   }

   [self moveIndicators:0 focusPrefix:YES];
}

- (void)enablePageButtons {
   const int pageCount{ [self pageCount:0] };
   _add[LINES_PER_PAGE - 1].enabled = pageCount < MAX_PAGES;
   _pagePrev.enabled = currentPage > 0;
   _pageNext.enabled = currentPage < pageCount - 1;
   _pageAdd.enabled = pageCount < MAX_PAGES;
   _pageDel.enabled = currentPage > 0;
}

- (void)addLineItem:(int)line {
   int idx{ (currentPage * 10) + line };
   [self readPage];

   if (isBlankLineItem(liBuffer.back())) liBuffer.erase(liBuffer.end() - 1);

   liBuffer.insert(liBuffer.begin() + idx, LineItemInfo{});
   if (liBuffer.size() > MAX_BUFFER_LINES) liBuffer.resize(MAX_BUFFER_LINES);

   [self loadPage:currentPage];
   [self moveIndicators:line focusPrefix:YES];
}

- (void)delLineItem:(int)line {
   int idx{ (currentPage * 10) + line };
   [self readPage];
   if (idx < static_cast<int>(liBuffer.size())) liBuffer.erase(liBuffer.begin() + idx);

   [self loadPage:currentPage];
   [self moveIndicators:line focusPrefix:YES];
}

- (void)swapLineItems:(int)lineFrom to:(int)lineTo {
   int idxFrom{ (currentPage * 10) + lineFrom };
   int idxTo{ (currentPage * 10) + lineTo };
   int page{ currentPage };
   int line{ lineTo };

   BOOL inSuffix{ [self focusedRowField] == 2 };

   if (idxTo < 0 || idxTo >= static_cast<int>(liBuffer.size())) return;

   [self readPage];
   std::swap(liBuffer[static_cast<size_t>(idxFrom)], liBuffer[static_cast<size_t>(idxTo)]);

   if (lineTo < 0) {
      line = LINES_PER_PAGE - 1;
      --page;
   }
   else if (lineTo >= LINES_PER_PAGE) {
      line = 0;
      ++page;
   }

   [self loadPage:page];
   [self moveIndicators:line focusPrefix:NO];
   [self.window makeFirstResponder:inSuffix ? _suffix[line] : _prefix[line]];
}

// 1 = a Prefix field, 2 = a Suffix field, 0 = elsewhere
- (int)focusedRowField {
   NSResponder* fr{ self.window.firstResponder };
   for (int i{}; i < LINES_PER_PAGE; ++i) {
      if (fr == _prefix[i] || fr == _prefix[i].currentEditor) return 1;
      if (fr == _suffix[i] || fr == _suffix[i].currentEditor) return 2;
   }
   return 0;
}

- (void)gotoLine:(int)lineTo suffix:(BOOL)suffix {
   int idxTo{ (currentPage * 10) + lineTo };
   int page{ currentPage };
   int line{ lineTo };

   if (idxTo < 0 || idxTo >= static_cast<int>(liBuffer.size())) return;

   if (lineTo < 0 || lineTo >= LINES_PER_PAGE) {
      [self readPage];
      if (lineTo < 0) {
         line = LINES_PER_PAGE - 1;
         --page;
      }
      else {
         line = 0;
         ++page;
      }
      [self loadPage:page];
   }

   [self moveIndicators:line focusPrefix:NO];
   [self.window makeFirstResponder:suffix ? _suffix[line] : _prefix[line]];
}

- (size_t)getValidLineItems:(vector<LineItemInfo>&)validLIs validFieldType:(BOOL)validFieldType activateNLT:(BOOL)activateNLT {
   [self readPage];
   validLIs.clear();

   for (LineItemInfo lineInfo : liBuffer) {
      if (isBlankLineItem(lineInfo)) continue;
      if (validFieldType && lineInfo.fieldType == 0) continue;

      // Decrement both recType & fieldType by one to account for the first "-" item in their dropdowns
      lineInfo.recType--;
      lineInfo.fieldType--;

      if (activateNLT) {
         config().ActivateNewLineTabs(lineInfo.prefix);
         config().ActivateNewLineTabs(lineInfo.suffix);
      }

      validLIs.emplace_back(lineInfo);
   }

   return validLIs.size();
}

- (void)extractData {
   vector<LineItemInfo> validLIs{};
   if ([self getValidLineItems:validLIs validFieldType:YES activateNLT:YES] < 1) return;

   string fileType{};
   if (!dsvPanel().getDocFileType(fileType) || (initFileType != fileType)) {
      fwAlert(NS(DATA_EXTRACT_DIALOG_TITLE), NS(DATA_EXTRACT_CHANGED_DOC), NSAlertStyleCritical);
      return;
   }

   string fileDelim;
   if (!dsvPanel().getDocDelim(fileDelim)) return;

   Sci s{ currentSci() };
   if (!s) return;

   VizEngine engine{ config() };
   wstring extract{ engine.extractData(s, fileDelim, recInfoList, validLIs, _trim.state == NSControlStateValueOn) };
   const string text{ Utils::WideToNarrow(extract) };
   logLine("extract: " + std::to_string(text.size()) + " bytes");

   // Upstream: NPPM_MENUCOMMAND(IDM_FILE_NEW), then SCI_SETTEXT through the
   // view's Scintilla. Here the new tab is asynchronous and has its own
   // editor, so wait for it to be current and address it then.
   const intptr_t before{ currentBufferId() };
   npp(NPPM_MENUCOMMAND, 0, IDM_FILE_NEW_CMD);
   afterAsyncHost([before] { return currentBufferId() != before; },
                  [text] {
                     NppHandle h{ currentScintillaHandle() };
                     int eol{ static_cast<int>(sciSend(h, SCI_GETEOLMODE)) };  // 0 CRLF, 1 CR, 2 LF
                     string out;
                     out.reserve(text.size() + text.size() / 16);
                     for (char c : text) {
                        if (c == '\n') out += (eol == SC_EOL_CRLF) ? "\r\n" : (eol == SC_EOL_CR) ? "\r" : "\n";
                        else out.push_back(c);
                     }
                     sciSend(h, SCI_SETTEXT, 0, reinterpret_cast<intptr_t>(out.c_str()));
                  });
}

- (int)loadTemplatesList {
   [self resetDropDown:_templates];
   _templateName.stringValue = @"";

   bool currentOnly{ _currOnly.state == NSControlStateValueOn };

   vector<string> sectionList{};
   int sectionCount{ config().getConfigAllSectionsList(sectionList, extractsConfigFile) };

   NSMutableArray<NSString*>* items{ [NSMutableArray arrayWithObject:@"-"] };
   for (int i{}; i < sectionCount; ++i) {
      bool matching{ initFileType == config().getConfigStringA(sectionList[i], "FileType", "", extractsConfigFile) };

      string templateName{ currentOnly ? (matching ? sectionList[i] : "")
                                       : (string{ matching ? "" : DATA_EXTRACT_TEMPLATE_OTHER } + sectionList[i]) };
      if (!templateName.empty()) [items addObject:NSU(templateName)];
   }
   fwPopupSetItems(_templates, items);
   fwPopupSelect(_templates, 0);
   return sectionCount;
}

- (string)selectedTemplate {
   if (_templates.indexOfSelectedItem <= 0) return "";

   string templateName{ U(fwPopupText(_templates)) };
   const string other{ DATA_EXTRACT_TEMPLATE_OTHER };
   if (templateName.compare(0, other.length(), other) == 0) templateName = templateName.substr(other.length());
   return templateName;
}

- (string)templateName { return U(_templateName.stringValue); }

- (void)enableSaveTemplate { _saveTemplate.enabled = [self templateName].length() > 2; }

- (void)enableDeleteTemplate { _deleteTemplate.enabled = _templates.indexOfSelectedItem > 0; }

- (void)loadTemplate {
   string templateName{ [self selectedTemplate] };

   if (templateName.length() <= 1) {
      [self newTemplate];
      return;
   }

   _templateName.stringValue = NSU(templateName);
   _trim.state = config().getConfigStringA(templateName, "TrimSpaces", "N", extractsConfigFile) == "Y" ? NSControlStateValueOn
                                                                                                        : NSControlStateValueOff;
   _saveTemplate.enabled = YES;
   [self enableDeleteTemplate];

   int liCount{ config().getConfigInt(templateName, "LineItemCount", 0, extractsConfigFile) };
   if (liCount < 1) {
      [self newTemplate];
      return;
   }

   int loadCount{ liCount <= MAX_BUFFER_LINES ? liCount : MAX_BUFFER_LINES };

   liBuffer.clear();
   liBuffer.resize(static_cast<size_t>([self pageCount:loadCount]) * 10);

   for (int i{}; i < loadCount; ++i) {
      LineItemInfo& LI{ liBuffer[static_cast<size_t>(i)] };

      char tNum[4];
      snprintf(tNum, 4, "%02d_", i);
      string numSuffix{ tNum };

      LI.prefix = config().getConfigWideChar(templateName, numSuffix + "Prefix", "", extractsConfigFile);
      LI.suffix = config().getConfigWideChar(templateName, numSuffix + "Suffix", "", extractsConfigFile);

      LI.recType = config().getConfigInt(templateName, numSuffix + "Record", 0, extractsConfigFile);
      if (LI.recType >= static_cast<int>(recInfoList.size())) LI.recType = -1;

      LI.fieldType = -1;
      if (LI.recType >= 0) {
         LI.fieldType = config().getConfigInt(templateName, numSuffix + "Field", 0, extractsConfigFile);
         if (LI.fieldType >= static_cast<int>(recInfoList[static_cast<size_t>(LI.recType)].fieldLabels.size())) LI.fieldType = -1;
      }

      LI.recType++;
      LI.fieldType++;
   }

   [self loadPage:0];
}

- (void)saveTemplate {
   vector<LineItemInfo> validLIs{};
   [self getValidLineItems:validLIs validFieldType:NO activateNLT:NO];

   string templateName{ [self templateName] };
   if (templateName.length() < 3) return;

   // First, delete any existing section with the same name
   config().deleteSection(templateName, extractsConfigFile);
   config().setConfigStringA(templateName, "FileType", initFileType, extractsConfigFile);
   config().setConfigMultiByte(templateName, "FileLabel", initFileTypeLabel, extractsConfigFile);
   config().setConfigStringA(templateName, "LineItemCount", std::to_string(validLIs.size()), extractsConfigFile);
   config().setConfigStringA(templateName, "TrimSpaces", (_trim.state == NSControlStateValueOn) ? "Y" : "N", extractsConfigFile);

   for (size_t i{}; i < validLIs.size(); ++i) {
      LineItemInfo& LI{ validLIs[i] };

      char tNum[4];
      snprintf(tNum, 4, "%02d_", static_cast<int>(i));
      string numSuffix{ tNum };

      config().setConfigMultiByte(templateName, numSuffix + "Prefix", LI.prefix, extractsConfigFile);
      config().setConfigStringA(templateName, numSuffix + "Record", std::to_string(LI.recType), extractsConfigFile);
      config().setConfigStringA(templateName, numSuffix + "Field", std::to_string(LI.fieldType), extractsConfigFile);
      config().setConfigMultiByte(templateName, numSuffix + "Suffix", LI.suffix, extractsConfigFile);
   }

   NSString* lbName{ NSU(templateName) };
   NSInteger found{ fwPopupFind(_templates, lbName) };
   if (found < 0 || ![[_templates itemAtIndex:found].title isEqualToString:lbName]) {
      [_templates addItemWithTitle:@""];
      _templates.lastItem.title = lbName;
      found = _templates.numberOfItems - 1;
   }
   fwPopupSelect(_templates, found);

   [self loadTemplate];
}

- (void)newTemplate {
   liBuffer.clear();
   liBuffer.resize(LINES_PER_PAGE);
   [self loadPage:0];

   fwPopupSelect(_templates, 0);
   _templateName.stringValue = @"";
   _trim.state = NSControlStateValueOff;
   _saveTemplate.enabled = NO;
   [self enableDeleteTemplate];
}

- (void)deleteTemplate {
   if (!fwConfirm(NS(DATA_EXTRACT_DIALOG_TITLE), NS(DATA_EXTRACT_DELETE_PROMPT))) return;

   config().deleteSection([self templateName], extractsConfigFile);
   NSInteger sel{ _templates.indexOfSelectedItem };
   if (sel > 0) [_templates removeItemAtIndex:sel];

   [self newTemplate];
}

- (void)previousPage {
   if (currentPage > 0) [self readPage];
   [self loadPage:currentPage - 1];
}

- (void)nextPage {
   if (currentPage < [self pageCount:0] - 1) {
      [self readPage];
      [self loadPage:currentPage + 1];
   }
}

- (void)addPage {
   const int pageCount{ [self pageCount:0] };
   if (pageCount < MAX_PAGES) {
      [self readPage];
      liBuffer.resize(liBuffer.size() + LINES_PER_PAGE);
      [self loadPage:pageCount];
   }
}

- (void)deletePage {
   if (currentPage > 0) {
      size_t start{ static_cast<size_t>(currentPage) * 10 };
      if (start + LINES_PER_PAGE <= liBuffer.size())
         liBuffer.erase(liBuffer.begin() + static_cast<long>(start), liBuffer.begin() + static_cast<long>(start + LINES_PER_PAGE));
      [self loadPage:currentPage - 1];
   }
}

// ── keyboard (upstream processKey / processSysKey) ─────────────────────────

- (void)installKeyMonitor {
   if (_keyMonitor) return;
   __weak NDDataExtractDialog* weakSelf{ self };
   _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent*(NSEvent* e) {
      NDDataExtractDialog* s{ weakSelf };
      if (!s || e.window != s.window) return e;
      return [s handleKey:e] ? nil : e;
   }];
}

- (void)removeKeyMonitor {
   if (_keyMonitor) [NSEvent removeMonitor:_keyMonitor];
   _keyMonitor = nil;
}

- (BOOL)handleKey:(NSEvent*)e {
   int where{ [self focusedRowField] };
   NSEventModifierFlags m{ e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl) };
   BOOL cmd{ (m & NSEventModifierFlagCommand) != 0 }, shift{ (m & NSEventModifierFlagShift) != 0 }, opt{ (m & NSEventModifierFlagOption) != 0 };
   NSString* ch{ e.charactersIgnoringModifiers };

   // Line item / page insertion and deletion work from any control.
   if (cmd && ([ch isEqualToString:@"="] || [ch isEqualToString:@"+"])) {
      if (shift) [self addPage];
      else [self addLineItem:currentLineItem];
      return YES;
   }
   if (cmd && ([ch isEqualToString:@"-"] || [ch isEqualToString:@"_"])) {
      if (shift) [self deletePage];
      else [self delLineItem:currentLineItem];
      return YES;
   }

   if (where == 0) return NO;
   BOOL suffix{ where == 2 };

   switch (e.keyCode) {
      case kVK_UpArrow:
         if (cmd) [self swapLineItems:currentLineItem to:currentLineItem - 1];
         else if (!opt && !shift) [self gotoLine:currentLineItem - 1 suffix:suffix];
         else return NO;
         return YES;
      case kVK_DownArrow:
         if (cmd) [self swapLineItems:currentLineItem to:currentLineItem + 1];
         else if (!opt && !shift) [self gotoLine:currentLineItem + 1 suffix:suffix];
         else return NO;
         return YES;
      case kVK_Home:
         if (cmd) [self.window makeFirstResponder:_prefix[0]];
         else if (opt) [self.window makeFirstResponder:_prefix[currentLineItem]];
         else return NO;
         return YES;
      case kVK_End:
         if (cmd) [self.window makeFirstResponder:_suffix[LINES_PER_PAGE - 1]];
         else if (opt) [self.window makeFirstResponder:_suffix[currentLineItem]];
         else return NO;
         return YES;
      case kVK_PageUp:
         if (cmd) [self previousPage];
         else [self gotoLine:0 suffix:suffix];
         return YES;
      case kVK_PageDown:
         if (cmd) [self nextPage];
         else [self gotoLine:LINES_PER_PAGE - 1 suffix:suffix];
         return YES;
      default:
         return NO;
   }
}

// ── actions ────────────────────────────────────────────────────────────────

- (int)rowOf:(id)control {
   for (int i{}; i < LINES_PER_PAGE; ++i)
      if (control == _prefix[i] || control == _suffix[i] || control == _record[i] || control == _field[i]) return i;
   return -1;
}

- (void)controlTextDidBeginEditing:(NSNotification*)n {
   int row{ [self rowOf:n.object] };
   if (row >= 0) [self moveIndicators:row focusPrefix:NO];
}

- (void)controlTextDidChange:(NSNotification*)n {
   if (n.object == _templateName) [self enableSaveTemplate];
}

- (void)onRecord:(NSPopUpButton*)p {
   [self initLineItemFieldList:static_cast<int>(p.tag)];
   [self moveIndicators:static_cast<int>(p.tag) focusPrefix:NO];
}

- (void)onField:(NSPopUpButton*)p { [self moveIndicators:static_cast<int>(p.tag) focusPrefix:NO]; }
- (void)onAdd:(NSButton*)b { [self addLineItem:static_cast<int>(b.tag)]; }
- (void)onDel:(NSButton*)b { [self delLineItem:static_cast<int>(b.tag)]; }
- (void)onPagePrev:(id)s { [self previousPage]; }
- (void)onPageNext:(id)s { [self nextPage]; }
- (void)onPageAdd:(id)s { [self addPage]; }
- (void)onPageDel:(id)s { [self deletePage]; }
- (void)onItemDown:(id)s { [self swapLineItems:currentLineItem to:currentLineItem + 1]; }
- (void)onItemUp:(id)s { [self swapLineItems:currentLineItem to:currentLineItem - 1]; }
- (void)onInfo:(id)s { fwOpenURL(DATA_EXTRACT_INFO_README); }
- (void)onKeysHelp:(id)s { fwOpenURL(DATA_EXTRACT_KEYNAV_README); }
- (void)onCurrOnly:(id)s { [self loadTemplatesList]; [self newTemplate]; }
- (void)onTemplate:(id)s { [self loadTemplate]; }
- (void)onSaveTemplate:(id)s { [self saveTemplate]; }
- (void)onNewTemplate:(id)s { [self newTemplate]; }
- (void)onDeleteTemplate:(id)s { [self deleteTemplate]; }
- (void)onExtract:(id)s { [self extractData]; }
- (void)onClose:(id)s { [self hide]; }

- (void)selfTestRunTemplate:(const string&)name {
   _currOnly.state = NSControlStateValueOff;
   [self loadTemplatesList];
   NSInteger i{ fwPopupFind(_templates, NSU(name)) };
   if (i < 0) i = fwPopupFind(_templates, NSU(string{ DATA_EXTRACT_TEMPLATE_OTHER } + name));
   logLine("selftest: template [" + name + "] at " + std::to_string(i));
   if (i <= 0) return;
   fwPopupSelect(_templates, i);
   [self loadTemplate];
   [self extractData];
}

- (void)hide {
   [self removeKeyMonitor];
   [super hide];
}

- (void)windowWillClose:(NSNotification*)n { [self removeKeyMonitor]; }

@end
