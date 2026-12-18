// ConfigureDialog - upstream Dialogs/ConfigureDialog.cpp (File Type Metadata
// Editor): file types with their delimiter, their record types, and the field
// labels of each record type (one per line).
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "PluginDefinition.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

#include <regex>

using FileTypeModel::FileType;
using FileTypeModel::RecordType;

// ConfigureDialog.h vDelimTypes: the delimiters offered in the droplist. A
// file type whose Delimiter is none of these (set in the INI file) shows an
// extra "Manually entered delimiter" entry while it is selected.
struct FileDelimType {
   const char* delim;
   const char* label;
};

static const FileDelimType kDelimTypes[]{
   { ",", "Comma (,)" },
   { "|", "Pipe (|)" },
   { "<TAB>", "Tab (ASCII 9)" },
   { ";", "Semicolon (;)" },
   { ":", "Colon (:)" },
   { "~", "Tilde (~)" },
   { "^", "Caret (^)" },
   { "<US>", "Unit Separator (ASCII 31)" },
   { "||", "Double Pipe (||)" },
   { "::", "Double Colon (::)" },
};
static constexpr int kDelimTypeCount{ static_cast<int>(sizeof(kDelimTypes) / sizeof(kDelimTypes[0])) };

@interface NDConfigureDialog () <NSTextViewDelegate>
@end

@implementation NDConfigureDialog {
   NDListBox* _filesLB;
   NSButton *_fileDown, *_fileUp;
   NSTextField* _fileDesc;
   NSPopUpButton* _fileDelim;
   NSPopUpButton* _fileThemes;
   NSTextField* _adftLine[ADFT_MAX];
   NSTextField* _adftRegex[ADFT_MAX];
   NSButton *_fileAccept, *_fileNew, *_fileReset, *_fileClone, *_fileDel;

   NDListBox* _recsLB;
   NSButton *_recDown, *_recUp;
   NSTextField* _recDesc;
   NSTextField* _recStart;
   NSTextField* _recRegex;
   NSPopUpButton* _recThemes;
   NSButton *_recAccept, *_recNew, *_recReset, *_recClone, *_recDel;

   NSTextView* _fieldLabels;
   NSScrollView* _labelsScroll;
   NSButton* _fieldAccept;

   NSButton *_save, *_extract, *_append;

   wstring configFile;
   BOOL loadingEdits, cleanConfigFile, cleanFileVals, cleanRecVals, cleanFieldVals;
   vector<FileType> vFileTypes;
}

+ (instancetype)shared {
   static NDConfigureDialog* d{ [[NDConfigureDialog alloc] init] };
   return d;
}

static NSButton* arrow(NSView* v, BOOL down, NSString* tip, NSRect r, id t, SEL a) {
   return fwIconButton(v, down ? @"chevron.down" : @"chevron.up", down ? @"▼" : @"▲", tip, r, t, a);
}

- (void)build {
   const CGFloat W{ 990 }, H{ 548 };
   self.window = fwMakeDialog(NS(NDVIZ_DEF_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };
   __weak NDConfigureDialog* weakSelf{ self };
   const CGFloat by{ H - 40 };

   // ── File Types ──
   fwGroup(v, NS(NDVIZ_DEF_FILE_GROUP_BOX), NSMakeRect(12, 10, 232, H - 22));
   _filesLB = [[NDListBox alloc] initWithFrame:NSMakeRect(24, 36, 208, 150) parent:v];
   _filesLB.onSelect = ^(NSInteger) { [weakSelf onFileTypeSelect]; };
   _fileDown = arrow(v, YES, NS(NDVIZ_DEF_FILE_MOVE_DOWN), NSMakeRect(190, 190, 20, 18), self, @selector(onFileDown:));
   _fileUp = arrow(v, NO, NS(NDVIZ_DEF_FILE_MOVE_UP), NSMakeRect(212, 190, 20, 18), self, @selector(onFileUp:));

   fwLabel(v, NS(NDVIZ_DEF_FILE_DESC_LABEL), NSMakeRect(24, 206, 208, 16));
   _fileDesc = fwEdit(v, NSMakeRect(24, 223, 208, 21), self);
   // The .rc text; upstream's localize() string for this label reads
   // "File Type - Records Terminator:" (copied over from FWDataViz).
   fwLabel(v, @"File Type - Delimiter:", NSMakeRect(24, 254, 208, 16));
   _fileDelim = fwPopup(v, NSMakeRect(22, 271, 212, 22), self, @selector(onFileValsEdited:));
   _fileDelim.font = fwFont();
   fwLabel(v, NS(NDVIZ_DEF_FILE_THEME_LABEL), NSMakeRect(24, 310, 208, 16));
   _fileThemes = fwPopup(v, NSMakeRect(22, 327, 212, 22), self, @selector(onFileValsEdited:));

   NSTextField* adft{ fwLabel(v, NS(NDVIZ_DEF_ADFT_GROUP_LABEL), NSMakeRect(24, 370, 184, 16)) };
   adft.attributedStringValue = [[NSAttributedString alloc] initWithString:NS(NDVIZ_DEF_ADFT_GROUP_LABEL)
      attributes:@{ NSFontAttributeName : fwFont(), NSUnderlineStyleAttributeName : @(NSUnderlineStyleSingle),
                    NSForegroundColorAttributeName : NSColor.labelColor }];
   fwIconButton(v, @"info.circle", @"i", NS(wstring(NDVIZ_DEF_ADFT_HINT_TITLE) + L"\n\n" + NDVIZ_DEF_ADFT_HINT_TEXT),
                NSMakeRect(212, 368, 20, 20), self, @selector(onAdftInfo:));
   fwLabel(v, NS(NDVIZ_DEF_ADFT_LINE_LABEL), NSMakeRect(24, 390, 48, 14)).textColor = NSColor.secondaryLabelColor;
   fwLabel(v, NS(NDVIZ_DEF_ADFT_REGEX_LABEL), NSMakeRect(78, 390, 150, 14)).textColor = NSColor.secondaryLabelColor;
   for (int i{}; i < ADFT_MAX; ++i) {
      _adftLine[i] = fwEdit(v, NSMakeRect(24, 406 + i * 25, 48, 21), self);
      _adftRegex[i] = fwEdit(v, NSMakeRect(78, 406 + i * 25, 154, 21), self);
      [NDInputFilter filterFor:_adftLine[i] title:NS(NDVIZ_DIALOG_NUMERIC_TITLE) text:NS(NDVIZ_DIALOG_NUMERIC_MSG) accepts:^BOOL(NSString* s) {
         return [s rangeOfString:@"^-?[0-9]*$" options:NSRegularExpressionSearch].location != NSNotFound && s.length <= 9;
      }];
   }

   _fileAccept = fwButton(v, NS(NDVIZ_DEF_FILE_ACCEPT_BTN), fwStrip(24, by, 208, 4, 0), self, @selector(onFileAccept:));
   _fileNew = fwButton(v, NS(NDVIZ_DEF_FILE_NEW_BTN), fwStrip(24, by, 208, 4, 1), self, @selector(onFileNew:));
   _fileReset = fwButton(v, NS(NDVIZ_DEF_FILE_RESET_BTN), fwStrip(24, by, 208, 4, 1), self, @selector(onFileReset:));
   _fileClone = fwButton(v, NS(NDVIZ_DEF_FILE_CLONE_BTN), fwStrip(24, by, 208, 4, 2), self, @selector(onFileClone:));
   _fileDel = fwButton(v, NS(NDVIZ_DEF_FILE_DEL_BTN), fwStrip(24, by, 208, 4, 3), self, @selector(onFileDelete:));

   // ── File Type » Record Types ──
   fwGroup(v, NS(NDVIZ_DEF_REC_GROUP_BOX), NSMakeRect(256, 10, 232, H - 22));
   _recsLB = [[NDListBox alloc] initWithFrame:NSMakeRect(268, 36, 208, 232) parent:v];
   _recsLB.onSelect = ^(NSInteger) { [weakSelf onRecTypeSelect]; };
   _recDown = arrow(v, YES, NS(NDVIZ_DEF_REC_MOVE_DOWN), NSMakeRect(434, 272, 20, 18), self, @selector(onRecDown:));
   _recUp = arrow(v, NO, NS(NDVIZ_DEF_REC_MOVE_UP), NSMakeRect(456, 272, 20, 18), self, @selector(onRecUp:));
   fwLabel(v, NS(NDVIZ_DEF_REC_DESC_LABEL), NSMakeRect(268, 294, 208, 16));
   _recDesc = fwEdit(v, NSMakeRect(268, 311, 208, 21), self);
   fwLabel(v, NS(NDVIZ_DEF_REC_START_LABEL), NSMakeRect(268, 340, 208, 16));
   _recStart = fwEdit(v, NSMakeRect(268, 357, 208, 21), self);
   fwLabel(v, NS(NDVIZ_DEF_REC_REGEX_LABEL), NSMakeRect(268, 386, 208, 16));
   _recRegex = fwEdit(v, NSMakeRect(268, 403, 208, 21), self);
   _recRegex.font = fwMonoFont(11);
   fwLabel(v, NS(NDVIZ_DEF_REC_THEME_LABEL), NSMakeRect(268, 432, 184, 16));
   fwIconButton(v, @"info.circle", @"i", NS(wstring(NDVIZ_DEF_RECTHEME_HINT_HDR) + L"\n\n" + NDVIZ_DEF_RECTHEME_HINT_TXT),
                NSMakeRect(456, 430, 20, 20), self, @selector(onRecThemeInfo:));
   _recThemes = fwPopup(v, NSMakeRect(266, 449, 212, 22), self, @selector(onRecValsEdited:));

   _recAccept = fwButton(v, NS(NDVIZ_DEF_REC_ACCEPT_BTN), fwStrip(268, by, 208, 4, 0), self, @selector(onRecAccept:));
   _recNew = fwButton(v, NS(NDVIZ_DEF_REC_NEW_BTN), fwStrip(268, by, 208, 4, 1), self, @selector(onRecNew:));
   _recReset = fwButton(v, NS(NDVIZ_DEF_REC_RESET_BTN), fwStrip(268, by, 208, 4, 1), self, @selector(onRecReset:));
   _recClone = fwButton(v, NS(NDVIZ_DEF_REC_CLONE_BTN), fwStrip(268, by, 208, 4, 2), self, @selector(onRecClone:));
   _recDel = fwButton(v, NS(NDVIZ_DEF_REC_DEL_BTN), fwStrip(268, by, 208, 4, 3), self, @selector(onRecDelete:));

   // ── Record Type » Field Labels ──
   fwGroup(v, NS(NDVIZ_DEF_FIELD_GROUP_BOX), NSMakeRect(500, 10, 276, H - 22));
   NSScrollView* ls{ nil };
   _fieldLabels = fwTextArea(v, NSMakeRect(512, 36, 252, H - 96), true, fwFont(), &ls);
   _labelsScroll = ls;
   _fieldLabels.delegate = self;
   _fieldAccept = fwButton(v, NS(NDVIZ_DEF_FIELD_ACCEPT_BTN), fwStrip(512, by, 120, 2, 0), self, @selector(onFieldAccept:));
   fwButton(v, NS(NDVIZ_DEF_FIELD_RESET_BTN), fwStrip(512, by, 120, 2, 1), self, @selector(onFieldReset:));
   fwButton(v, NS(NDVIZ_DEF_FIELD_TYPE_BTN), NSMakeRect(640, by, 126, 24), self, @selector(onFieldTypes:));

   // ── File buttons ──
   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 10, 20, 20), self, @selector(onInfo:));
   const CGFloat cx{ 792 }, cw{ W - cx - 16 };
   _save = fwButton(v, NS(NDVIZ_DIALOG_SAVE_BTN), NSMakeRect(cx, 40, cw, 24), self, @selector(onSave:));
   fwButton(v, NS(NDVIZ_DIALOG_RESET_BTN), NSMakeRect(cx, 72, cw, 24), self, @selector(onReload:));
   fwButton(v, NS(NDVIZ_DIALOG_BKUP_LOAD_BTN), NSMakeRect(cx, 104, cw, 24), self, @selector(onLoadBackup:));
   fwButton(v, NS(NDVIZ_DIALOG_BKUP_VIEW_BTN), NSMakeRect(cx, 136, cw, 24), self, @selector(onViewBackup:));
   _extract = fwButton(v, NS(NDVIZ_DIALOG_EXTRACT_BTN), NSMakeRect(cx, 196, cw, 24), self, @selector(onExtract:));
   _append = fwButton(v, NS(NDVIZ_DIALOG_APPEND_BTN), NSMakeRect(cx, 228, cw, 24), self, @selector(onAppend:));
   fwButton(v, NS(NDVIZ_DIALOG_CLOSE_BTN), NSMakeRect(cx, 288, cw, 24), self, @selector(onClose:));
}

- (void)show {
   if (!self.window) [self build];
   fwShowDialog(self.window);

   configFile = L"";
   [self loadConfigInfo];
   [self fillFileTypes];

   // Set File Type selection to the current file type in the viewer panel
   string fileType{};
   if (dsvPanel().getDocFileType(fileType)) {
      NSInteger index{ [_filesLB findString:NSRaw(config().getConfigWideChar(fileType, "FileLabel"))] };
      if (index >= 0) {
         [_filesLB selectIndex:index];
         [self onFileTypeSelect];
      }
   }
}

// ── upstream logic ─────────────────────────────────────────────────────────

static void dirtyMark(NSButton* b, NSString* base, BOOL clean) {
   b.title = clean ? base : [base stringByAppendingString:@"*"];
   fwSetBold(b, !clean);
}

- (void)indicateCleanStatus {
   dirtyMark(_save, NS(NDVIZ_DIALOG_SAVE_BTN), cleanConfigFile);
   dirtyMark(_fileAccept, NS(NDVIZ_DEF_FILE_ACCEPT_BTN), cleanFileVals);
   dirtyMark(_recAccept, NS(NDVIZ_DEF_REC_ACCEPT_BTN), cleanRecVals);
   dirtyMark(_fieldAccept, NS(NDVIZ_DEF_FIELD_ACCEPT_BTN), cleanFieldVals);
}

- (int)loadConfigInfo {
   vFileTypes = FileTypeModel::loadAll(config(), configFile);
   return static_cast<int>(vFileTypes.size());
}

- (void)fillFileTypes {
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const FileType& FT : vFileTypes) [items addObject:NSRaw(FT.label)];
   [_filesLB setItems:items];
   if (!vFileTypes.empty()) [_filesLB selectIndex:0];

   // Fill Files & Records Themes Droplists
   vector<wstring> themesList;
   config().getThemesList(themesList);
   NSMutableArray<NSString*>* themes{ [NSMutableArray array] };
   for (const wstring& theme : themesList) [themes addObject:NSRaw(theme)];
   fwPopupSetItems(_fileThemes, themes);
   fwPopupSetItems(_recThemes, [@[ NS(NDVIZ_DEF_REC_THEME_FROM_FT) ] arrayByAddingObjectsFromArray:themes]);

   // Fill File Delimiter Droplist
   NSMutableArray<NSString*>* delims{ [NSMutableArray array] };
   for (const FileDelimType& d : kDelimTypes) [delims addObject:NSU(d.label)];
   fwPopupSetItems(_fileDelim, delims);

   cleanConfigFile = YES;
   cleanFileVals = YES;
   [self onFileTypeSelect];
}

- (FileType*)currentFileType {
   NSInteger i{ _filesLB.selectedIndex };
   return (i < 0 || i >= static_cast<NSInteger>(vFileTypes.size())) ? nullptr : &vFileTypes[static_cast<size_t>(i)];
}

- (RecordType*)currentRec {
   FileType* FT{ [self currentFileType] };
   NSInteger i{ _recsLB.selectedIndex };
   return (!FT || i < 0 || i >= static_cast<NSInteger>(FT->vRecTypes.size())) ? nullptr : &FT->vRecTypes[static_cast<size_t>(i)];
}

- (void)onFileTypeSelect {
   FileType* fileInfo{ [self currentFileType] };
   FileType newFile{ FileTypeModel::newFileType() };
   if (!fileInfo) fileInfo = &newFile;

   [self onFileTypeSelectFill:fileInfo];
   [self enableMoveFileButtons];
   [self fillRecTypes];
}

- (void)onFileTypeSelectFill:(FileType*)fileInfo {
   loadingEdits = YES;
   _fileDesc.stringValue = NSRaw(fileInfo->label);

   // Set File Delimiter List
   const string& delim{ fileInfo->delim };
   int delimCurSel{ -1 };
   bool otherDelim{ !delim.empty() };
   for (int i{}; otherDelim && i < kDelimTypeCount; ++i) {
      if (delim != kDelimTypes[i].delim) continue;
      delimCurSel = i;
      otherDelim = false;
   }
   while (_fileDelim.numberOfItems > kDelimTypeCount) [_fileDelim removeItemAtIndex:kDelimTypeCount];
   if (otherDelim) {
      delimCurSel = kDelimTypeCount;
      // The entry also shows the delimiter itself (upstream: the label only).
      [_fileDelim addItemWithTitle:@""];
      _fileDelim.lastItem.title = [NSString stringWithFormat:@"%@:  %@", NS(NDVIZ_DEF_FILE_DELIM_OTHER), NSU(delim.c_str())];
   }
   fwPopupSelect(_fileDelim, delimCurSel);

   for (int i{}; i < ADFT_MAX; ++i) {
      _adftLine[i].stringValue = (fileInfo->lineNums[i] == 0) ? @"" : [NSString stringWithFormat:@"%d", fileInfo->lineNums[i]];
      _adftRegex[i].stringValue = NSRaw(fileInfo->regExprs[i]);
   }

   fwPopupSelect(_fileThemes, fwPopupFind(_fileThemes, NSRaw(fileInfo->theme)));
   loadingEdits = NO;
}

- (void)enableMoveFileButtons {
   NSInteger idx{ _filesLB.selectedIndex };
   if (idx < 0) return;
   _fileDown.enabled = idx < static_cast<NSInteger>(vFileTypes.size()) - 1;
   _fileUp.enabled = idx > 0;
}

- (void)enableFileSelection {
   BOOL enable{ cleanFileVals && cleanRecVals && cleanFieldVals };
   BOOL fileTypesExist{ _filesLB.count > 0 };

   _fileNew.hidden = !cleanFileVals;
   _fileReset.hidden = cleanFileVals;

   _filesLB.enabled = enable;
   _fileNew.enabled = enable;
   _fileClone.enabled = enable;
   _fileDel.enabled = fileTypesExist;
   _extract.enabled = enable;
   _append.enabled = enable;

   if (enable) [self enableMoveFileButtons];
   else {
      _fileDown.enabled = NO;
      _fileUp.enabled = NO;
   }

   [self indicateCleanStatus];
}

- (void)moveFileType:(int)dir {
   NSInteger idx{ _filesLB.selectedIndex };
   if (idx < 0) return;
   if (dir > 0 && idx >= static_cast<NSInteger>(vFileTypes.size()) - 1) return;
   if (dir < 0 && idx == 0) return;

   std::swap(vFileTypes[static_cast<size_t>(idx)], vFileTypes[static_cast<size_t>(idx + dir)]);
   [_filesLB replaceItemAtIndex:idx with:NSRaw(vFileTypes[static_cast<size_t>(idx)].label)];
   [_filesLB replaceItemAtIndex:idx + dir with:NSRaw(vFileTypes[static_cast<size_t>(idx + dir)].label)];
   [_filesLB selectIndex:idx + dir];

   cleanConfigFile = NO;
   [self indicateCleanStatus];
   [self enableMoveFileButtons];
}

- (void)fillRecTypes {
   FileType* fileInfo{ [self currentFileType] };
   FileType newFile{ FileTypeModel::newFileType() };
   if (!fileInfo) fileInfo = &newFile;

   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const RecordType& RT : fileInfo->vRecTypes) [items addObject:NSRaw(RT.label)];
   [_recsLB setItems:items];
   if (!fileInfo->vRecTypes.empty()) [_recsLB selectIndex:0];

   cleanRecVals = YES;
   [self onRecTypeSelect];
}

- (void)onRecTypeSelect {
   RecordType* recInfo{ [self currentRec] };
   RecordType newRec{ FileTypeModel::newRec() };
   if (!recInfo) recInfo = &newRec;

   [self onRecTypeSelectFill:recInfo];
   [self enableMoveRecButtons];
   [self fillFieldTypes];
}

- (void)onRecTypeSelectFill:(RecordType*)recInfo {
   loadingEdits = YES;
   _recDesc.stringValue = NSRaw(recInfo->label);
   _recRegex.stringValue = NSRaw(recInfo->marker);
   _recStart.stringValue = NSRaw(FileTypeModel::getOnlyStartsWith(recInfo->marker));
   loadingEdits = NO;

   if (recInfo->theme == L"") recInfo->theme = NDVIZ_DEF_REC_THEME_FROM_FT;

   fwPopupSelect(_recThemes, fwPopupFind(_recThemes, NSRaw(recInfo->theme)));
}

- (void)enableMoveRecButtons {
   FileType* FT{ [self currentFileType] };
   NSInteger idx{ _recsLB.selectedIndex };
   if (!FT || idx < 0) return;
   _recDown.enabled = idx < static_cast<NSInteger>(FT->vRecTypes.size()) - 1;
   _recUp.enabled = idx > 0;
}

- (void)enableRecSelection {
   BOOL enable{ cleanRecVals && cleanFieldVals };
   BOOL recTypesExist{ _recsLB.count > 0 };

   _recNew.hidden = !cleanRecVals;
   _recReset.hidden = cleanRecVals;

   _recsLB.enabled = enable;
   _recNew.enabled = enable;
   _recClone.enabled = enable;
   _recDel.enabled = recTypesExist;

   if (enable) [self enableMoveRecButtons];
   else {
      _recDown.enabled = NO;
      _recUp.enabled = NO;
   }

   [self enableFileSelection];
}

- (void)moveRecType:(int)dir {
   FileType* FT{ [self currentFileType] };
   NSInteger idx{ _recsLB.selectedIndex };
   if (!FT || idx < 0) return;

   vector<RecordType>& recList{ FT->vRecTypes };
   if (dir > 0 && idx >= static_cast<NSInteger>(recList.size()) - 1) return;
   if (dir < 0 && idx == 0) return;

   std::swap(recList[static_cast<size_t>(idx)], recList[static_cast<size_t>(idx + dir)]);
   [_recsLB replaceItemAtIndex:idx with:NSRaw(recList[static_cast<size_t>(idx)].label)];
   [_recsLB replaceItemAtIndex:idx + dir with:NSRaw(recList[static_cast<size_t>(idx + dir)].label)];
   [_recsLB selectIndex:idx + dir];

   cleanConfigFile = NO;
   [self indicateCleanStatus];
   [self enableMoveRecButtons];
}

- (void)fillFieldTypes {
   RecordType* recInfo{ [self currentRec] };
   RecordType newRec{ FileTypeModel::newRec() };
   if (!recInfo) recInfo = &newRec;

   loadingEdits = YES;
   _fieldLabels.string = NSRaw(std::regex_replace(recInfo->fieldLabels, std::wregex(L","), L"\n"));
   loadingEdits = NO;

   cleanFieldVals = YES;
   [self enableRecSelection];
}

- (void)fieldEditsAccept {
   if (cleanFieldVals) return;

   RecordType* recInfo{ [self currentRec] };
   if (!recInfo) return;

   // Field Labels: trailing spaces + newlines -> commas; commas + leading
   // spaces -> commas; trim the whole string.
   wstring vals{ std::regex_replace(W(_fieldLabels.string), std::wregex(L" *\r?\n"), L",") };
   vals = std::regex_replace(vals, std::wregex(L", +([^,]*)"), L",$1");
   vals = std::regex_replace(vals, std::wregex(L"^ +(.*[^ ]) +$"), L"$1");

   recInfo->fieldLabels = vals;
   loadingEdits = YES;
   _fieldLabels.string = NSRaw(std::regex_replace(vals, std::wregex(L","), L"\n"));
   loadingEdits = NO;

   cleanConfigFile = NO;
   cleanFieldVals = YES;
   [self enableRecSelection];
}

- (int)recEditAccept:(BOOL)accept {
   if (cleanRecVals) return 0;

   FileType* FT{ [self currentFileType] };
   if (!FT) return -1;

   NSInteger idxRec{ _recsLB.selectedIndex };

   if (idxRec < 0) {
      RecordType newRec{ FileTypeModel::newRec() };

      if (accept) {
         FT->vRecTypes.push_back(newRec);
         [_recsLB addItem:@""];
         [_recsLB selectIndex:static_cast<NSInteger>(FT->vRecTypes.size()) - 1];
         idxRec = _recsLB.selectedIndex;
         if (idxRec < 0) return -1;
      }
      else {
         [self onRecTypeSelectFill:&newRec];
         return 0;
      }
   }

   RecordType& recInfo{ FT->vRecTypes[static_cast<size_t>(idxRec)] };

   if (accept) {
      recInfo.label = W(_recDesc.stringValue);

      wstring regexVal{ W(_recRegex.stringValue) };
      string err{ Utils::regexError(regexVal) };
      if (!err.empty()) {
         fwAlert(NS(UTILS_REGEX_ERROR), NS(wstring(NDVIZ_DEF_REC_REGEX_LABEL) + L"\n" + Utils::NarrowToWide(err)), NSAlertStyleCritical);
         return -2;
      }
      recInfo.marker = regexVal;

      wstring themeVal{ W(fwPopupText(_recThemes)) };
      recInfo.theme = (themeVal == NDVIZ_DEF_REC_THEME_FROM_FT) ? L"" : themeVal;
   }
   else if (recInfo.label.empty()) {
      [self recEditDelete];
      return 0;
   }
   else {
      [self onRecTypeSelectFill:&recInfo];
   }

   [_recsLB replaceItemAtIndex:idxRec with:NSRaw(recInfo.label)];
   [_recsLB selectIndex:idxRec];

   cleanConfigFile = NO;
   cleanRecVals = YES;
   [self enableRecSelection];
   return 1;
}

- (void)recEditNew:(BOOL)clone {
   FileType* FT{ [self currentFileType] };
   if (!FT) return;

   NSInteger idxRT{ _recsLB.selectedIndex };
   if (clone && idxRT < 0) return;

   vector<RecordType>& records{ FT->vRecTypes };

   if (static_cast<int>(records.size()) >= REC_TYPE_LIMIT) {
      wchar_t buf[100];
      swprintf(buf, 100, NDVIZ_RT_LIMIT_ERROR, REC_TYPE_LIMIT);
      fwAlert(NS(clone ? NDVIZ_RT_CLONE_ACTION : NDVIZ_RT_NEW_ACTION), NS(buf), NSAlertStyleCritical);
      return;
   }

   RecordType newRec{ FileTypeModel::newRec() };

   if (clone) {
      const RecordType& src{ records[static_cast<size_t>(idxRT)] };
      newRec.label = src.label;
      newRec.marker = src.marker;
      newRec.fieldLabels = src.fieldLabels;
   }

   records.push_back(newRec);

   [_recsLB addItem:NSRaw(newRec.label)];
   [_recsLB selectIndex:static_cast<NSInteger>(records.size()) - 1];
   [self onRecTypeSelect];

   cleanConfigFile = NO;
   cleanRecVals = clone;
   [self enableRecSelection];
   if (!clone) [self.window makeFirstResponder:_recDesc];
}

- (int)recEditDelete {
   FileType* FT{ [self currentFileType] };
   NSInteger idxRec{ _recsLB.selectedIndex };
   if (!FT || idxRec < 0) return -1;

   vector<RecordType>& records{ FT->vRecTypes };
   records.erase(records.begin() + idxRec);

   NSInteger lastRec{ static_cast<NSInteger>(records.size()) - 1 };
   NSInteger moveTo{ (idxRec <= lastRec - 1) ? idxRec : lastRec };

   [_recsLB removeItemAtIndex:idxRec];
   [_recsLB selectIndex:moveTo];

   cleanConfigFile = NO;
   cleanRecVals = YES;
   [self onRecTypeSelect];
   return static_cast<int>(moveTo);
}

- (int)fileEditAccept:(BOOL)accept {
   if (cleanFileVals) return 0;

   NSInteger idxFT{ _filesLB.selectedIndex };

   if (idxFT < 0) {
      FileType newFile{ FileTypeModel::newFileType() };

      if (accept) {
         vFileTypes.push_back(newFile);
         [_filesLB addItem:NSRaw(newFile.label)];
         [_filesLB selectIndex:static_cast<NSInteger>(vFileTypes.size()) - 1];
         idxFT = _filesLB.selectedIndex;
         if (idxFT < 0) return -1;
      }
      else {
         [self onFileTypeSelectFill:&newFile];
         return 0;
      }
   }

   FileType& fileInfo{ vFileTypes[static_cast<size_t>(idxFT)] };

   if (accept) {
      fileInfo.label = W(_fileDesc.stringValue);
      fileInfo.theme = W(fwPopupText(_fileThemes));

      NSInteger delimCurSel{ _fileDelim.indexOfSelectedItem };
      fileInfo.delim = (delimCurSel >= 0 && delimCurSel < kDelimTypeCount) ? kDelimTypes[delimCurSel].delim :
         (delimCurSel == kDelimTypeCount) ? fileInfo.delim : "|";
      // Remove "Manually entered delimiter" entry from the listing if that's not the one selected
      if (delimCurSel != kDelimTypeCount)
         while (_fileDelim.numberOfItems > kDelimTypeCount) [_fileDelim removeItemAtIndex:kDelimTypeCount];
      if (delimCurSel < 0) fwPopupSelect(_fileDelim, 1);   // "|", what was stored

      // ADFT Info
      for (int i{}; i < ADFT_MAX; ++i) {
         fileInfo.lineNums[i] = Utils::StringtoInt(U(_adftLine[i].stringValue));

         wstring regExpr{ W(_adftRegex[i].stringValue) };
         string err{ Utils::regexError(regExpr) };
         if (!err.empty()) {
            fwAlert(NS(UTILS_REGEX_ERROR),
                    NS(wstring(NDVIZ_DEF_ADFT_GROUP_LABEL) + L" - " + NDVIZ_DEF_ADFT_LINE_LABEL + L" " + to_wstring(i + 1) + L"\n" +
                       Utils::NarrowToWide(err)),
                    NSAlertStyleCritical);
            return -2;
         }
         fileInfo.regExprs[i] = regExpr;
      }
   }
   else if (fileInfo.label.empty()) {
      [self fileEditDelete];
      return 0;
   }
   else {
      [self onFileTypeSelectFill:&fileInfo];
   }

   [_filesLB replaceItemAtIndex:idxFT with:NSRaw(fileInfo.label)];
   [_filesLB selectIndex:idxFT];

   cleanConfigFile = NO;
   cleanFileVals = YES;
   [self enableFileSelection];
   return 1;
}

- (BOOL)checkFTLimit:(BOOL)clone {
   if (vFileTypes.size() < FILE_TYPE_LIMIT) return YES;

   wchar_t buf[100];
   swprintf(buf, 100, NDVIZ_FT_LIMIT_ERROR, FILE_TYPE_LIMIT);
   fwAlert(NS(clone ? NDVIZ_FT_CLONE_ACTION : NDVIZ_FT_NEW_ACTION), NS(buf), NSAlertStyleCritical);
   return NO;
}

- (int)appendFileTypeConfigs:(const wstring&)sConfigFile {
   vector<string> sectionList{};
   int sectionCount{ config().getConfigAllSectionsList(sectionList, Utils::WideToNarrow(sConfigFile)) }, validCount{};

   for (int i{}; i < sectionCount; ++i) {
      wstring sectionLabel{ config().getConfigWideChar(sectionList[i], "FileLabel", "", Utils::WideToNarrow(sConfigFile)) };
      if (sectionLabel.empty()) continue;

      if (![self checkFTLimit:NO]) break;

      FileType newFile{ FileTypeModel::newFileType() };
      FileTypeModel::loadFileType(config(), newFile, sectionList[i], sConfigFile);
      vFileTypes.push_back(newFile);
      [_filesLB addItem:NSRaw(sectionLabel)];
      ++validCount;
   }

   [_filesLB selectIndex:static_cast<NSInteger>(vFileTypes.size()) - 1];
   [self onFileTypeSelect];

   cleanConfigFile = NO;
   [self enableFileSelection];
   return validCount;
}

- (void)fileEditNew {
   if (![self checkFTLimit:NO]) return;

   FileType newFile{ FileTypeModel::newFileType() };
   vFileTypes.push_back(newFile);

   [_filesLB addItem:NSRaw(newFile.label)];
   [_filesLB selectIndex:static_cast<NSInteger>(vFileTypes.size()) - 1];
   [self onFileTypeSelect];

   cleanConfigFile = NO;
   cleanFileVals = NO;
   [self enableFileSelection];
   [self.window makeFirstResponder:_fileDesc];
}

- (void)fileEditClone {
   if (![self checkFTLimit:YES]) return;

   FileType* FT{ [self currentFileType] };
   if (!FT) return;

   FileType NF{ FileTypeModel::cloneFileType(*FT) };
   vFileTypes.push_back(NF);

   [_filesLB addItem:NSRaw(NF.label)];
   [_filesLB selectIndex:static_cast<NSInteger>(vFileTypes.size()) - 1];
   [self onFileTypeSelect];

   cleanConfigFile = NO;
   [self enableFileSelection];
}

- (int)fileEditDelete {
   NSInteger idxFT{ _filesLB.selectedIndex };
   if (idxFT < 0) return -1;

   vFileTypes.erase(vFileTypes.begin() + idxFT);

   NSInteger lastFile{ static_cast<NSInteger>(vFileTypes.size()) - 1 };
   NSInteger moveTo{ (idxFT <= lastFile - 1) ? idxFT : lastFile };

   [_filesLB removeItemAtIndex:idxFT];
   [_filesLB selectIndex:moveTo];

   cleanConfigFile = NO;
   cleanFileVals = YES;
   [self onFileTypeSelect];
   return static_cast<int>(moveTo);
}

- (BOOL)promptDiscardChangesNo {
   if (!(cleanConfigFile && cleanFileVals && cleanRecVals && cleanFieldVals)) {
      if (!fwConfirm(NS(NDVIZ_DEF_DIALOG_TITLE), NS(NDVIZ_DISCARD_CHANGES))) return YES;
   }
   return NO;
}

- (void)saveConfigInfo {
   if (config().isCurrentVizConfigDefault() && !fwConfirm(NS(NDVIZ_DEF_DIALOG_TITLE), NS(NDVIZ_DEFAULT_OVERWRITE)))
      return;

   if (!cleanFieldVals) [self fieldEditsAccept];
   if (!cleanRecVals && [self recEditAccept:YES] < 0) return;
   if (!cleanFileVals && [self fileEditAccept:YES] < 0) return;

   wstring fileData{}, error{};
   if (!FileTypeModel::toFile(vFileTypes, fileData, error)) {
      fwAlert(NS(UTILS_REGEX_ERROR), NSRaw(error), NSAlertStyleCritical);
      return;
   }

   config().backupConfigFile(config().getConfigFile(ConfigIO::CONFIG_VIZ));
   config().saveConfigFile(fileData, config().getConfigFile(ConfigIO::CONFIG_VIZ));
   FoldModel::resyncFileTypes(config());

   cleanConfigFile = YES;
   [self indicateCleanStatus];
   RefreshNestedDSVPanel();
}

- (void)showEximDialog:(BOOL)bExtract {
   wstring ftConfig{};
   if (bExtract) {
      FileType* FT{ [self currentFileType] };
      if (!FT) return;
      wstring ftCode{}, error{};
      if (!FileTypeModel::toConfig(*FT, static_cast<size_t>(_filesLB.selectedIndex), true, ftCode, ftConfig, error)) {
         fwAlert(NS(UTILS_REGEX_ERROR), NSRaw(error), NSAlertStyleCritical);
         return;
      }
   }

   __weak NDConfigureDialog* weakSelf{ self };
   [[NDEximDialog shared] showMode:NDEximFileTypes extract:bExtract data:ftConfig onAppend:[weakSelf](const wstring& file) {
      [weakSelf appendFileTypeConfigs:file];
   }];
}

// ── Field Labels ───────────────────────────────────────────────────────────

- (BOOL)textView:(NSTextView*)tv shouldChangeTextInRange:(NSRange)range replacementString:(NSString*)text {
   if (text && tv == _fieldLabels && [text containsString:@","])
      fwBalloon(_labelsScroll, NS(NDVIZ_DIALOG_COMMAS_TITLE), NS(NDVIZ_DIALOG_COMMAS_MESSAGE));
   return YES;
}

- (void)textDidChange:(NSNotification*)n {
   if (loadingEdits) return;
   if (n.object == _fieldLabels) {
      cleanFieldVals = NO;
      [self enableRecSelection];
   }
}

// ── actions ────────────────────────────────────────────────────────────────

- (void)controlTextDidChange:(NSNotification*)n {
   if (loadingEdits) return;
   id o{ n.object };

   if (o == _recDesc) {
      cleanRecVals = NO;
      [self enableRecSelection];
   }
   else if (o == _recStart) {
      cleanRecVals = NO;
      [self enableRecSelection];
      loadingEdits = YES;
      _recRegex.stringValue = NSRaw(FileTypeModel::startsWithToRegex(W(_recStart.stringValue)));
      loadingEdits = NO;
   }
   else if (o == _recRegex) {
      cleanRecVals = NO;
      [self enableRecSelection];
      loadingEdits = YES;
      _recStart.stringValue = NSRaw(FileTypeModel::getOnlyStartsWith(W(_recRegex.stringValue)));
      loadingEdits = NO;
   }
   else {
      [self onFileValsEdited:nil];
   }
}

- (void)controlTextDidEndEditing:(NSNotification*)n {
   if (n.object == _recRegex && _recRegex.stringValue.length == 0) _recRegex.stringValue = @".";
}

- (void)onFileValsEdited:(id)s {
   if (loadingEdits) return;
   cleanFileVals = NO;
   [self enableFileSelection];
}

- (void)onRecValsEdited:(id)s {
   if (loadingEdits) return;
   cleanRecVals = NO;
   [self enableRecSelection];
}

- (void)onFileDown:(id)s { [self moveFileType:1]; }
- (void)onFileUp:(id)s { [self moveFileType:-1]; }
- (void)onFileAccept:(id)s { [self fileEditAccept:YES]; }
- (void)onFileReset:(id)s { [self fileEditAccept:NO]; }
- (void)onFileNew:(id)s { [self fileEditNew]; }
- (void)onFileClone:(id)s { [self fileEditClone]; }
- (void)onFileDelete:(id)s { [self fileEditDelete]; }
- (void)onRecDown:(id)s { [self moveRecType:1]; }
- (void)onRecUp:(id)s { [self moveRecType:-1]; }
- (void)onRecAccept:(id)s { [self recEditAccept:YES]; }
- (void)onRecReset:(id)s { [self recEditAccept:NO]; }
- (void)onRecNew:(id)s { [self recEditNew:NO]; }
- (void)onRecClone:(id)s { [self recEditNew:YES]; }
- (void)onRecDelete:(id)s { [self recEditDelete]; }
- (void)onFieldAccept:(id)s { [self fieldEditsAccept]; }
- (void)onFieldReset:(id)s { [self fillFieldTypes]; }
- (void)onFieldTypes:(id)s { [[NDFieldTypeDialog shared] show]; }
- (void)onInfo:(id)s { fwOpenURL(NDVIZ_DEF_INFO_README); }
- (void)onAdftInfo:(id)s { fwOpenURL(NDVIZ_DEF_ADFT_INFO_README); }
- (void)onRecThemeInfo:(id)s { fwOpenURL(NDVIZ_RT_THEME_INFO_README); }
- (void)onSave:(id)s { [self saveConfigInfo]; }

- (void)onReload:(id)s {
   if ([self promptDiscardChangesNo]) return;
   configFile = L"";
   [self loadConfigInfo];
   [self fillFileTypes];
}

- (void)onLoadBackup:(id)s {
   if ([self promptDiscardChangesNo]) return;

   wstring backupConfigFile;
   if (config().queryConfigFileName(true, true, backupConfigFile)) {
      if (config().fixIfNotUTF8File(backupConfigFile)) {
         configFile = backupConfigFile;
         [self loadConfigInfo];
         [self fillFileTypes];
         cleanConfigFile = NO;
         [self enableFileSelection];
      }
   }
}

- (void)onViewBackup:(id)s { config().viewBackupFolder(); }
- (void)onExtract:(id)s { [self showEximDialog:YES]; }
- (void)onAppend:(id)s { [self showEximDialog:NO]; }

- (void)onClose:(id)s {
   if ([self promptDiscardChangesNo]) return;
   [self hide];
   if ([[NDFieldTypeDialog shared] isVisible]) [[NDFieldTypeDialog shared] hide];
}

- (BOOL)windowShouldClose:(NSWindow*)w {
   if ([self promptDiscardChangesNo]) return NO;
   if ([[NDFieldTypeDialog shared] isVisible]) [[NDFieldTypeDialog shared] hide];
   return YES;
}

@end
