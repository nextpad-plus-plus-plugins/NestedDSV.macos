// ThemeDialog - upstream Dialogs/ThemeDialog.cpp (Viewer Theme Editor).
// The style preview swatches are drawn in the Styles list rows themselves
// (upstream: 29 static controls kept in step with the list's scroll position).
#import "Dialogs.hpp"
#import "MacUI.hpp"
#import "StyleDefComponent.hpp"
#include "Host.hpp"
#include "PluginDefinition.hpp"
#include "Strings.hpp"

using ThemeModel::ThemeType;

@implementation NDThemeDialog {
   NDListBox* _themesLB;
   NDListBox* _stylesLB;
   NSTextField* _themeLabel;
   NSButton *_themeDown, *_themeUp, *_themeAccept, *_themeNew, *_themeReset, *_themeClone, *_themeDel;
   NSButton *_styleDown, *_styleUp, *_styleNew, *_styleClone, *_styleDel;
   NSButton *_styleAccept, *_styleReset;
   NSButton *_save, *_reload, *_loadBackup, *_viewBackup, *_extract, *_append;
   NDStyleDef* _style;

   vector<ThemeType> vThemeTypes;
   wstring themeFile;
   BOOL loadingEdits, cleanConfigFile, cleanThemeVals;
}

+ (instancetype)shared {
   static NDThemeDialog* d{ [[NDThemeDialog alloc] init] };
   return d;
}

static NSButton* arrowButton(NSView* v, NSString* symbol, NSString* tip, NSRect r, id target, SEL action) {
   return fwIconButton(v, symbol, [symbol isEqualToString:@"chevron.down"] ? @"▼" : @"▲", tip, r, target, action);
}

- (void)build {
   const CGFloat W{ 930 }, H{ 530 };
   self.window = fwMakeDialog(NS(THEME_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };
   __weak NDThemeDialog* weakSelf{ self };

   // Themes
   fwGroup(v, NS(THEME_DEF_GROUP_BOX), NSMakeRect(12, 10, 228, H - 22));
   _themesLB = [[NDListBox alloc] initWithFrame:NSMakeRect(24, 38, 204, H - 200) parent:v];
   _themesLB.onSelect = ^(NSInteger) { [weakSelf onThemeSelect]; };
   _themeDown = arrowButton(v, @"chevron.down", NS(THEME_DEF_MOVE_DOWN), NSMakeRect(186, H - 158, 20, 18), self, @selector(onThemeDown:));
   _themeUp = arrowButton(v, @"chevron.up", NS(THEME_DEF_MOVE_UP), NSMakeRect(208, H - 158, 20, 18), self, @selector(onThemeUp:));
   fwLabel(v, NS(THEME_DEF_DESC_LABEL), NSMakeRect(24, H - 134, 204, 16));
   _themeLabel = fwEdit(v, NSMakeRect(24, H - 116, 204, 21), self);
   const CGFloat by{ H - 64 };
   _themeAccept = fwButton(v, NS(THEME_DEF_ACCEPT_BTN), fwStrip(24, by, 204, 4, 0), self, @selector(onThemeAccept:));
   _themeNew = fwButton(v, NS(THEME_DEF_NEW_BTN), fwStrip(24, by, 204, 4, 1), self, @selector(onThemeNew:));
   _themeReset = fwButton(v, NS(THEME_DEF_RESET_BTN), fwStrip(24, by, 204, 4, 1), self, @selector(onThemeReset:));
   _themeClone = fwButton(v, NS(THEME_DEF_CLONE_BTN), fwStrip(24, by, 204, 4, 2), self, @selector(onThemeClone:));
   _themeDel = fwButton(v, NS(THEME_DEF_DEL_BTN), fwStrip(24, by, 204, 4, 3), self, @selector(onThemeDelete:));

   // Theme » Styles (with Back / Fore preview swatches)
   fwGroup(v, NS(THEME_STYLE_GROUP_BOX), NSMakeRect(252, 10, 228, H - 22));
   NSTextField* pv{ fwLabel(v, @"Preview", NSMakeRect(392, 24, 76, 14)) };
   pv.alignment = NSTextAlignmentCenter;
   pv.textColor = NSColor.secondaryLabelColor;
   _stylesLB = [[NDListBox alloc] initWithFrame:NSMakeRect(264, 38, 204, H - 128) parent:v];
   _stylesLB.accessoryWidth = 76;
   _stylesLB.drawAccessory = ^(NSInteger row, NSRect cell) { [weakSelf drawSwatchRow:row inRect:cell]; };
   _stylesLB.onSelect = ^(NSInteger) { [weakSelf onStyleSelect]; };
   _styleDown = arrowButton(v, @"chevron.down", NS(THEME_STYLE_MOVE_DOWN), NSMakeRect(426, H - 86, 20, 18), self, @selector(onStyleDown:));
   _styleUp = arrowButton(v, @"chevron.up", NS(THEME_STYLE_MOVE_UP), NSMakeRect(448, H - 86, 20, 18), self, @selector(onStyleUp:));
   _styleNew = fwButton(v, NS(THEME_STYLE_NEW_BTN), fwStrip(264, by, 204, 3, 0), self, @selector(onStyleNew:));
   _styleClone = fwButton(v, NS(THEME_STYLE_CLONE_BTN), fwStrip(264, by, 204, 3, 1), self, @selector(onStyleClone:));
   _styleDel = fwButton(v, NS(THEME_STYLE_DEL_BTN), fwStrip(264, by, 204, 3, 2), self, @selector(onStyleDelete:));

   // Style Definition
   _style = [[NDStyleDef alloc] initInView:v frame:NSMakeRect(492, 10, 204, 300) title:nil];
   _style.onEdit = ^{
      NDThemeDialog* s{ weakSelf };
      if (!s || s->loadingEdits) return;
      [s enableStyleSelection];
   };
   _styleAccept = fwButton(v, NS(THEME_STYLE_DEF_ACCEPT_BTN), NSMakeRect(512, 318, 80, 24), self, @selector(onStyleAccept:));
   _styleReset = fwButton(v, NS(THEME_STYLE_DEF_RESET_BTN), NSMakeRect(598, 318, 80, 24), self, @selector(onStyleReset:));

   // File buttons
   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 10, 20, 20), self, @selector(onInfo:));
   const CGFloat cx{ 712 }, cw{ W - cx - 16 };
   _save = fwButton(v, NS(THEME_DIALOG_SAVE_BTN), NSMakeRect(cx, 40, cw, 24), self, @selector(onSave:));
   _reload = fwButton(v, NS(THEME_DIALOG_RESET_BTN), NSMakeRect(cx, 72, cw, 24), self, @selector(onReload:));
   _loadBackup = fwButton(v, NS(THEME_DIALOG_BKUP_LOAD_BTN), NSMakeRect(cx, 104, cw, 24), self, @selector(onLoadBackup:));
   _viewBackup = fwButton(v, NS(THEME_DIALOG_BKUP_VIEW_BTN), NSMakeRect(cx, 136, cw, 24), self, @selector(onViewBackup:));
   _extract = fwButton(v, NS(THEME_DIALOG_EXTRACT_BTN), NSMakeRect(cx, 196, cw, 24), self, @selector(onExtract:));
   _append = fwButton(v, NS(THEME_DIALOG_APPEND_BTN), NSMakeRect(cx, 228, cw, 24), self, @selector(onAppend:));
   fwButton(v, NS(THEME_DIALOG_CLOSE_BTN), NSMakeRect(cx, 288, cw, 24), self, @selector(onClose:));
}

- (void)show {
   if (!self.window) [self build];
   fwShowDialog(self.window);

   themeFile = L"";
   [self loadConfigInfo];
   [self fillThemes];
}

- (void)drawSwatchRow:(NSInteger)row inRect:(NSRect)cell {
   NSInteger idxTheme{ _themesLB.selectedIndex };
   if (idxTheme < 0 || idxTheme >= static_cast<NSInteger>(vThemeTypes.size())) return;
   const ThemeType& TT{ vThemeTypes[static_cast<size_t>(idxTheme)] };
   NSInteger styleCount{ static_cast<NSInteger>(TT.vStyleInfo.size()) };

   const StyleInfo* si{ nullptr };
   if (row < styleCount) si = &TT.vStyleInfo[static_cast<size_t>(row)];
   else if (row == styleCount) si = &TT.eolStyle;
   if (!si) return;

   NSRect back{ NSMakeRect(NSMinX(cell) + 2, NSMinY(cell) + 1, 44, NSHeight(cell) - 2) };
   NSRect fore{ NSMakeRect(NSMinX(cell) + 48, NSMinY(cell) + 1, 24, NSHeight(cell) - 2) };
   [colorFromBGR(si->backColor) setFill];
   NSRectFill(back);
   [colorFromBGR(si->foreColor) setFill];
   NSRectFill(fore);
   [[NSColor.separatorColor colorWithAlphaComponent:0.6] setStroke];
   NSFrameRect(back);
   NSFrameRect(fore);
}

// ── upstream logic ─────────────────────────────────────────────────────────

- (void)indicateCleanStatus {
   _save.title = cleanConfigFile ? NS(THEME_DIALOG_SAVE_BTN) : [NS(THEME_DIALOG_SAVE_BTN) stringByAppendingString:@"*"];
   fwSetBold(_save, !cleanConfigFile);
   _themeAccept.title = cleanThemeVals ? NS(THEME_DEF_ACCEPT_BTN) : [NS(THEME_DEF_ACCEPT_BTN) stringByAppendingString:@"*"];
   fwSetBold(_themeAccept, !cleanThemeVals);
   _styleAccept.title = _style.clean ? NS(THEME_STYLE_DEF_ACCEPT_BTN) : [NS(THEME_STYLE_DEF_ACCEPT_BTN) stringByAppendingString:@"*"];
   fwSetBold(_styleAccept, !_style.clean);
}

- (int)loadConfigInfo {
   vThemeTypes = ThemeModel::loadAll(config(), themeFile);
   return static_cast<int>(vThemeTypes.size());
}

- (void)fillThemes {
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const ThemeType& TT : vThemeTypes) [items addObject:NSRaw(TT.label)];
   [_themesLB setItems:items];

   if (!vThemeTypes.empty()) [_themesLB selectIndex:0];

   cleanConfigFile = YES;
   cleanThemeVals = YES;
   [self onThemeSelect];
}

- (ThemeType*)currentTheme {
   NSInteger idx{ _themesLB.selectedIndex };
   if (idx < 0 || idx >= static_cast<NSInteger>(vThemeTypes.size())) return nullptr;
   return &vThemeTypes[static_cast<size_t>(idx)];
}

- (StyleInfo*)currentStyle {
   ThemeType* TT{ [self currentTheme] };
   NSInteger idxStyle{ _stylesLB.selectedIndex };
   if (!TT || idxStyle < 0) return nullptr;
   return (idxStyle < static_cast<NSInteger>(TT->vStyleInfo.size())) ? &TT->vStyleInfo[static_cast<size_t>(idxStyle)] : &TT->eolStyle;
}

- (void)onThemeSelect {
   ThemeType* themeInfo{ [self currentTheme] };
   ThemeType newTheme{ ThemeModel::newTheme(config()) };
   if (!themeInfo) themeInfo = &newTheme;

   [self onThemeSelectFill:themeInfo];
   [self enableMoveThemeButtons];
   [self fillStyles];
}

- (void)onThemeSelectFill:(ThemeType*)themeInfo {
   loadingEdits = YES;
   _themeLabel.stringValue = NSRaw(themeInfo->label);
   loadingEdits = NO;
}

- (void)enableMoveThemeButtons {
   NSInteger idx{ _themesLB.selectedIndex };
   if (idx < 0) return;
   _themeDown.enabled = idx < static_cast<NSInteger>(vThemeTypes.size()) - 1;
   _themeUp.enabled = idx > 0;
}

- (void)enableThemeSelection {
   BOOL enable{ cleanThemeVals && _style.clean };
   BOOL themesExist{ _themesLB.count > 0 };

   _themeNew.hidden = !cleanThemeVals;
   _themeReset.hidden = cleanThemeVals;

   _themesLB.enabled = enable;
   _themeNew.enabled = enable;
   _themeClone.enabled = enable;
   _themeDel.enabled = themesExist;
   _extract.enabled = enable;
   _append.enabled = enable;

   if (enable) [self enableMoveThemeButtons];
   else {
      _themeDown.enabled = NO;
      _themeUp.enabled = NO;
   }

   [self indicateCleanStatus];
}

- (int)moveThemeType:(int)dir {
   NSInteger idx{ _themesLB.selectedIndex };
   if (idx < 0) return -1;
   if (dir > 0 && idx >= static_cast<NSInteger>(vThemeTypes.size()) - 1) return -1;
   if (dir < 0 && idx == 0) return -1;

   std::swap(vThemeTypes[static_cast<size_t>(idx)], vThemeTypes[static_cast<size_t>(idx + dir)]);
   [_themesLB replaceItemAtIndex:idx with:NSRaw(vThemeTypes[static_cast<size_t>(idx)].label)];
   [_themesLB replaceItemAtIndex:idx + dir with:NSRaw(vThemeTypes[static_cast<size_t>(idx + dir)].label)];
   [_themesLB selectIndex:idx + dir];

   cleanConfigFile = NO;
   [self indicateCleanStatus];
   [self enableMoveThemeButtons];
   return static_cast<int>(idx + dir);
}

- (void)fillStyles {
   ThemeType* themeInfo{ [self currentTheme] };
   ThemeType newTheme{ ThemeModel::newTheme(config()) };
   if (!themeInfo) themeInfo = &newTheme;

   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (size_t i{}; i < themeInfo->vStyleInfo.size(); ++i) [items addObject:[NSString stringWithFormat:@"Style #%02d", static_cast<int>(i)]];
   [items addObject:@"EOL Marker Style"];
   [_stylesLB setItems:items];
   [_stylesLB selectIndex:0];

   [self onStyleSelect];
}

- (void)onStyleSelect {
   NSInteger idxTheme{ _themesLB.selectedIndex };
   NSInteger idxStyle{ _stylesLB.selectedIndex };
   if (idxTheme < 0 || idxStyle < 0) return;

   _styleDel.enabled = idxStyle < static_cast<NSInteger>(vThemeTypes[static_cast<size_t>(idxTheme)].vStyleInfo.size());
   [self enableMoveStyleButtons];
   [self fillStyleDefs];
}

- (void)enableMoveStyleButtons {
   NSInteger idxTheme{ _themesLB.selectedIndex };
   NSInteger idxStyle{ _stylesLB.selectedIndex };
   if (idxTheme < 0 || idxStyle < 0) return;

   NSInteger styleCount{ static_cast<NSInteger>(vThemeTypes[static_cast<size_t>(idxTheme)].vStyleInfo.size()) };
   _styleDown.enabled = idxStyle < styleCount - 1;
   _styleUp.enabled = idxStyle > 0 && idxStyle < styleCount;
}

- (void)enableStyleSelection {
   BOOL clean{ _style.clean };
   _stylesLB.enabled = clean;
   _styleClone.enabled = clean;
   _styleNew.enabled = clean;

   if (clean) [self enableMoveStyleButtons];
   else {
      _styleDown.enabled = NO;
      _styleUp.enabled = NO;
   }

   [self enableThemeSelection];
}

- (int)moveStyleType:(int)dir {
   ThemeType* TT{ [self currentTheme] };
   NSInteger idx{ _stylesLB.selectedIndex };
   if (!TT || idx < 0) return -1;

   vector<StyleInfo>& styleList{ TT->vStyleInfo };
   if (dir > 0 && idx >= static_cast<NSInteger>(styleList.size()) - 1) return -1;
   if (dir < 0 && idx == 0) return -1;

   std::swap(styleList[static_cast<size_t>(idx)], styleList[static_cast<size_t>(idx + dir)]);
   [_stylesLB selectIndex:idx + dir];
   [_stylesLB reloadAccessories];

   cleanConfigFile = NO;
   [self indicateCleanStatus];
   [self enableMoveStyleButtons];
   return static_cast<int>(idx + dir);
}

- (void)fillStyleDefs {
   StyleInfo* style{ [self currentStyle] };
   StyleInfo newStyle{ ThemeModel::newStyle(config()) };
   if (!style) style = &newStyle;

   loadingEdits = YES;
   [_style fill:*style];
   loadingEdits = NO;
   [self enableStyleSelection];
}

- (void)styleDefsAccept {
   if (_style.clean) return;

   StyleInfo* style{ [self currentStyle] };
   if (!style) return;

   style->backColor = [_style color:YES];
   style->foreColor = [_style color:NO];
   style->bold = [_style bold];
   style->italics = [_style italics];
   [_stylesLB reloadAccessories];

   cleanConfigFile = NO;
   _style.clean = YES;
   [self enableStyleSelection];
}

- (void)styleEditNew:(BOOL)clone {
   ThemeType* TT{ [self currentTheme] };
   if (!TT) return;

   NSInteger idxST{ _stylesLB.selectedIndex };
   if (clone && idxST < 0) return;

   vector<StyleInfo>& styles{ TT->vStyleInfo };
   int newIdx{ static_cast<int>(styles.size()) };

   if (newIdx >= STYLE_ITEM_LIMIT) {
      wchar_t buf[100];
      swprintf(buf, 100, THEME_STYLE_LIMIT_ERROR, STYLE_ITEM_LIMIT);
      fwAlert(NS(clone ? THEME_STYLE_CLONE_ACTION : THEME_STYLE_NEW_ACTION), NS(buf), NSAlertStyleCritical);
      return;
   }

   StyleInfo newStyle{ ThemeModel::newStyle(config()) };
   if (clone && idxST < static_cast<NSInteger>(styles.size())) newStyle = styles[static_cast<size_t>(idxST)];
   else if (clone) newStyle = TT->eolStyle;

   styles.push_back(newStyle);

   [_stylesLB insertItem:[NSString stringWithFormat:@"Style #%02d", newIdx] atIndex:newIdx];
   [_stylesLB selectIndex:newIdx];
   [self onStyleSelect];

   cleanConfigFile = NO;
   [self enableStyleSelection];
}

- (int)styleEditDelete {
   ThemeType* TT{ [self currentTheme] };
   NSInteger idx{ _stylesLB.selectedIndex };
   if (!TT || idx < 0 || idx >= static_cast<NSInteger>(TT->vStyleInfo.size())) return -1;

   vector<StyleInfo>& records{ TT->vStyleInfo };
   records.erase(records.begin() + idx);

   NSInteger lastRec{ static_cast<NSInteger>(records.size()) - 1 };
   NSInteger moveTo{ (idx <= lastRec - 1) ? idx : lastRec };

   // Relabel: "Style #nn" follows the position.
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (size_t i{}; i < records.size(); ++i) [items addObject:[NSString stringWithFormat:@"Style #%02d", static_cast<int>(i)]];
   [items addObject:@"EOL Marker Style"];
   [_stylesLB setItems:items];
   [_stylesLB selectIndex:moveTo < 0 ? 0 : moveTo];

   cleanConfigFile = NO;
   [self onStyleSelect];
   return static_cast<int>(moveTo);
}

- (void)themeEditAccept:(BOOL)accept {
   if (cleanThemeVals) return;

   NSInteger idx{ _themesLB.selectedIndex };

   if (idx < 0) {
      ThemeType newFile{ ThemeModel::newTheme(config()) };

      if (accept) {
         vThemeTypes.push_back(newFile);
         [_themesLB addItem:NSRaw(newFile.label)];
         [_themesLB selectIndex:static_cast<NSInteger>(vThemeTypes.size()) - 1];
         idx = _themesLB.selectedIndex;
         if (idx < 0) return;
      }
      else {
         [self onThemeSelectFill:&newFile];
         return;
      }
   }

   ThemeType& fileInfo{ vThemeTypes[static_cast<size_t>(idx)] };

   if (accept) {
      fileInfo.label = W(_themeLabel.stringValue);
   }
   else if (fileInfo.label.empty()) {
      [self themeEditDelete];
      return;
   }
   else {
      [self onThemeSelectFill:&fileInfo];
   }

   [_themesLB replaceItemAtIndex:idx with:NSRaw(fileInfo.label)];
   [_themesLB selectIndex:idx];

   cleanConfigFile = NO;
   cleanThemeVals = YES;
   [self onThemeSelect];
}

- (BOOL)checkThemeLimit:(BOOL)clone {
   if (vThemeTypes.size() < THEME_ITEM_LIMIT) return YES;

   wchar_t buf[100];
   swprintf(buf, 100, THEME_DEF_LIMIT_ERROR, THEME_ITEM_LIMIT);
   fwAlert(NS(clone ? THEME_DEF_CLONE_ACTION : THEME_DEF_NEW_ACTION), NS(buf), NSAlertStyleCritical);
   return NO;
}

- (void)themeEditNew {
   if (![self checkThemeLimit:NO]) return;

   ThemeType newFile{ ThemeModel::newTheme(config()) };
   vThemeTypes.push_back(newFile);

   [_themesLB addItem:NSRaw(newFile.label)];
   [_themesLB selectIndex:static_cast<NSInteger>(vThemeTypes.size()) - 1];
   [self onThemeSelect];

   cleanConfigFile = NO;
   cleanThemeVals = NO;
   [self enableThemeSelection];
   [self.window makeFirstResponder:_themeLabel];
}

- (void)themeEditClone {
   if (![self checkThemeLimit:YES]) return;

   ThemeType* TT{ [self currentTheme] };
   if (!TT) return;

   ThemeType NT{};
   NT.label = TT->label + L"_clone";
   NT.vStyleInfo = TT->vStyleInfo;
   NT.eolStyle = TT->eolStyle;   // upstream leaves it zeroed (black on black)

   vThemeTypes.push_back(NT);

   [_themesLB addItem:NSRaw(NT.label)];
   [_themesLB selectIndex:static_cast<NSInteger>(vThemeTypes.size()) - 1];

   [self onThemeSelect];
   cleanConfigFile = NO;
   [self enableThemeSelection];
}

- (int)themeEditDelete {
   NSInteger idx{ _themesLB.selectedIndex };
   if (idx < 0) return -1;

   vThemeTypes.erase(vThemeTypes.begin() + idx);

   NSInteger lastFile{ static_cast<NSInteger>(vThemeTypes.size()) - 1 };
   NSInteger moveTo{ (idx <= lastFile - 1) ? idx : lastFile };

   [_themesLB removeItemAtIndex:idx];
   [_themesLB selectIndex:moveTo];

   cleanConfigFile = NO;
   cleanThemeVals = YES;
   [self onThemeSelect];
   return static_cast<int>(moveTo);
}

- (BOOL)promptDiscardChangesNo {
   if (!(cleanConfigFile && cleanThemeVals && _style.clean)) {
      if (!fwConfirm(NS(THEME_DIALOG_TITLE), NS(THEME_DISCARD_CHANGES))) return YES;
   }
   return NO;
}

- (void)saveConfigInfo {
   if (!_style.clean) [self styleDefsAccept];
   if (!cleanThemeVals) [self themeEditAccept:YES];

   wstring fileData{ ThemeModel::toFile(vThemeTypes) };

   config().backupConfigFile(config().getConfigFile(ConfigIO::CONFIG_THEMES));
   config().saveConfigFile(fileData, config().getConfigFile(ConfigIO::CONFIG_THEMES));

   cleanConfigFile = YES;
   [self indicateCleanStatus];
   RefreshNestedDSVPanel();
}

- (int)appendThemeConfigs:(const wstring&)sThemeFile {
   vector<wstring> sectionList{};
   int sectionCount{ config().getConfigAllSectionsList(sectionList, sThemeFile) }, validCount{};

   for (int i{}; i < sectionCount; ++i) {
      if (config().getConfigInt(sectionList[i], "Count", 0, sThemeFile) > 0) {
         if (![self checkThemeLimit:NO]) break;

         ThemeType newTheme{ ThemeModel::newTheme(config()) };
         ThemeModel::loadTheme(config(), newTheme, sectionList[i], sThemeFile);
         vThemeTypes.push_back(newTheme);
         [_themesLB addItem:NSRaw(sectionList[i])];
         ++validCount;
      }
   }

   [_themesLB selectIndex:static_cast<NSInteger>(vThemeTypes.size()) - 1];
   [self onThemeSelect];

   cleanConfigFile = NO;
   [self enableThemeSelection];
   return validCount;
}

- (void)showEximDialog:(BOOL)bExtract {
   wstring ttConfig{};
   if (bExtract) {
      ThemeType* TT{ [self currentTheme] };
      if (!TT) return;
      wstring ttCode{};
      ThemeModel::toConfig(*TT, true, ttCode, ttConfig);
   }

   __weak NDThemeDialog* weakSelf{ self };
   [[NDEximDialog shared] showMode:NDEximThemes extract:bExtract data:ttConfig onAppend:[weakSelf](const wstring& file) {
      [weakSelf appendThemeConfigs:file];
   }];
}

// ── actions ────────────────────────────────────────────────────────────────

- (void)controlTextDidChange:(NSNotification*)n {
   if (n.object == _themeLabel && !loadingEdits) {
      cleanThemeVals = NO;
      [self enableThemeSelection];
   }
}

- (void)onThemeDown:(id)s { [self moveThemeType:1]; }
- (void)onThemeUp:(id)s { [self moveThemeType:-1]; }
- (void)onThemeAccept:(id)s { [self themeEditAccept:YES]; }
- (void)onThemeReset:(id)s { [self themeEditAccept:NO]; }
- (void)onThemeNew:(id)s { [self themeEditNew]; }
- (void)onThemeClone:(id)s { [self themeEditClone]; }
- (void)onThemeDelete:(id)s { [self themeEditDelete]; }
- (void)onStyleDown:(id)s { [self moveStyleType:1]; }
- (void)onStyleUp:(id)s { [self moveStyleType:-1]; }
- (void)onStyleNew:(id)s { [self styleEditNew:NO]; }
- (void)onStyleClone:(id)s { [self styleEditNew:YES]; }
- (void)onStyleDelete:(id)s { [self styleEditDelete]; }
- (void)onStyleAccept:(id)s { [self styleDefsAccept]; }
- (void)onStyleReset:(id)s { [self fillStyleDefs]; }
- (void)onInfo:(id)s { fwOpenURL(THEME_DEF_INFO_README); }

- (void)onSave:(id)s { [self saveConfigInfo]; }

- (void)onReload:(id)s {
   if (![self promptDiscardChangesNo]) {
      themeFile = L"";
      [self loadConfigInfo];
      [self fillThemes];
   }
}

- (void)onLoadBackup:(id)s {
   if ([self promptDiscardChangesNo]) return;

   wstring backupThemeFile;
   if (config().queryConfigFileName(true, true, backupThemeFile)) {
      if (config().fixIfNotUTF8File(backupThemeFile)) {
         themeFile = backupThemeFile;
         [self loadConfigInfo];
         [self fillThemes];
         cleanConfigFile = NO;
         [self enableThemeSelection];
      }
   }
}

- (void)onViewBackup:(id)s { config().viewBackupFolder(); }
- (void)onExtract:(id)s { [self showEximDialog:YES]; }
- (void)onAppend:(id)s { [self showEximDialog:NO]; }

- (void)onClose:(id)s {
   if ([self promptDiscardChangesNo]) return;
   [_style deactivateWells];
   [self hide];
}

- (BOOL)windowShouldClose:(NSWindow*)w {
   if ([self promptDiscardChangesNo]) return NO;
   [_style deactivateWells];
   return YES;
}

@end
