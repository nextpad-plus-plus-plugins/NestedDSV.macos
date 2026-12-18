// FoldStructDialog - upstream Dialogs/FoldStructDialog.cpp (Fold Structures
// Editor): fold blocks per file type, their priority / recursion and their
// implicit (computed) and explicit terminators.
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "PluginDefinition.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

using FoldModel::BlockInfo;
using FoldModel::FoldStructInfo;
using FoldModel::TypeInfo;

@implementation NDFoldStructDialog {
   NDListBox* _structsLB;
   NSPopUpButton* _ftList;
   NSButton* _autoFold;
   NSButton *_structDown, *_structUp, *_structAccept, *_structNew, *_structReset, *_structClone, *_structDel;
   NDListBox* _blocksLB;
   NSPopUpButton* _hdrRTList;
   NSTextField* _priority;
   NSButton* _recursive;
   NSButton *_blockDown, *_blockUp, *_blockAccept, *_blockNew, *_blockReset, *_blockClone, *_blockDel;
   NDListBox* _implRecs;
   NDListBox* _explRecs;
   NSPopUpButton* _explRTList;
   NSButton *_endAccept, *_endNew, *_endReset, *_endDel;
   NSButton *_save, *_extract, *_append;

   wstring structsFile;
   BOOL loadingEdits, cleanStructsFile, cleanStructVals, cleanBlockVals, cleanEndRecVals;
   vector<TypeInfo> vFileTypes, vRecTypes;
   vector<FoldStructInfo> vFoldStructs;
}

+ (instancetype)shared {
   static NDFoldStructDialog* d{ [[NDFoldStructDialog alloc] init] };
   return d;
}

static NSButton* arrowBtn(NSView* v, BOOL down, NSString* tip, NSRect r, id t, SEL a) {
   return fwIconButton(v, down ? @"chevron.down" : @"chevron.up", down ? @"▼" : @"▲", tip, r, t, a);
}

- (void)build {
   const CGFloat W{ 950 }, H{ 530 };
   self.window = fwMakeDialog(NS(FOLD_STRUCT_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };
   __weak NDFoldStructDialog* weakSelf{ self };
   const CGFloat by{ H - 64 };

   // Fold Structures
   fwGroup(v, NS(FOLD_DEF_FILE_GROUP_BOX), NSMakeRect(12, 10, 228, H - 22));
   _structsLB = [[NDListBox alloc] initWithFrame:NSMakeRect(24, 38, 204, H - 238) parent:v];
   _structsLB.onSelect = ^(NSInteger) { [weakSelf onFoldStructSelect]; };
   _structDown = arrowBtn(v, YES, NS(FOLD_DEF_FILE_MOVE_DOWN), NSMakeRect(186, H - 196, 20, 18), self, @selector(onStructDown:));
   _structUp = arrowBtn(v, NO, NS(FOLD_DEF_FILE_MOVE_UP), NSMakeRect(208, H - 196, 20, 18), self, @selector(onStructUp:));
   fwLabel(v, NS(FOLD_DEF_FILE_TYPE_LABEL), NSMakeRect(24, H - 172, 204, 16));
   _ftList = fwPopup(v, NSMakeRect(22, H - 154, 208, 22), self, @selector(onStructEdited:));
   _autoFold = fwCheck(v, @"Automatically apply Fold Structure on matching files", NSMakeRect(24, H - 122, 204, 32), self, @selector(onStructEdited:));
   ((NSButtonCell*)_autoFold.cell).wraps = YES;
   _structAccept = fwButton(v, NS(FOLD_DEF_FILE_ACCEPT_BTN), fwStrip(24, by, 204, 4, 0), self, @selector(onStructAccept:));
   _structNew = fwButton(v, NS(FOLD_DEF_FILE_NEW_BTN), fwStrip(24, by, 204, 4, 1), self, @selector(onStructNew:));
   _structReset = fwButton(v, NS(FOLD_DEF_FILE_RESET_BTN), fwStrip(24, by, 204, 4, 1), self, @selector(onStructReset:));
   _structClone = fwButton(v, NS(FOLD_DEF_FILE_CLONE_BTN), fwStrip(24, by, 204, 4, 2), self, @selector(onStructClone:));
   _structDel = fwButton(v, NS(FOLD_DEF_FILE_DEL_BTN), fwStrip(24, by, 204, 4, 3), self, @selector(onStructDelete:));

   // Fold Structure » Fold Blocks
   fwGroup(v, NS(FOLD_DEF_HDR_REC_GROUP_BOX), NSMakeRect(252, 10, 228, H - 22));
   _blocksLB = [[NDListBox alloc] initWithFrame:NSMakeRect(264, 38, 204, H - 238) parent:v];
   _blocksLB.onSelect = ^(NSInteger) { [weakSelf onFoldBlockSelect]; };
   _blockDown = arrowBtn(v, YES, NS(FOLD_DEF_HDR_REC_MOVE_DOWN), NSMakeRect(426, H - 196, 20, 18), self, @selector(onBlockDown:));
   _blockUp = arrowBtn(v, NO, NS(FOLD_DEF_HDR_REC_MOVE_UP), NSMakeRect(448, H - 196, 20, 18), self, @selector(onBlockUp:));
   fwLabel(v, NS(FOLD_DEF_HDR_REC_TYPE_LABEL), NSMakeRect(264, H - 172, 204, 16));
   _hdrRTList = fwPopup(v, NSMakeRect(262, H - 154, 208, 22), self, @selector(onHdrRecChanged:));
   fwLabel(v, NS(FOLD_DEF_HDR_PRIORITY_LABEL), NSMakeRect(264, H - 122, 130, 16));
   _priority = fwEdit(v, NSMakeRect(398, H - 124, 70, 21), self);
   [NDInputFilter filterFor:_priority title:NS(NDVIZ_DIALOG_NUMERIC_TITLE) text:NS(NDVIZ_DIALOG_NUMERIC_MSG) accepts:^BOOL(NSString* s) {
      return [s rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound && s.length <= 9;
   }];
   _recursive = fwCheck(v, NS(FOLD_DEF_HDR_REC_RECURSIVE), NSMakeRect(264, H - 94, 204, 18), self, @selector(onBlockValsEdited:));
   _blockAccept = fwButton(v, NS(FOLD_DEF_HDR_REC_ACCEPT_BTN), fwStrip(264, by, 204, 4, 0), self, @selector(onBlockAccept:));
   _blockNew = fwButton(v, NS(FOLD_DEF_HDR_REC_NEW_BTN), fwStrip(264, by, 204, 4, 1), self, @selector(onBlockNew:));
   _blockReset = fwButton(v, NS(FOLD_DEF_HDR_REC_RESET_BTN), fwStrip(264, by, 204, 4, 1), self, @selector(onBlockReset:));
   _blockClone = fwButton(v, NS(FOLD_DEF_HDR_REC_CLONE_BTN), fwStrip(264, by, 204, 4, 2), self, @selector(onBlockClone:));
   _blockDel = fwButton(v, NS(FOLD_DEF_HDR_REC_DEL_BTN), fwStrip(264, by, 204, 4, 3), self, @selector(onBlockDelete:));

   // Terminators
   fwGroup(v, NS(FOLD_IMPLICIT_TRMNTRS_GROUP), NSMakeRect(492, 10, 220, 180));
   _implRecs = [[NDListBox alloc] initWithFrame:NSMakeRect(504, 38, 196, 140) parent:v];
   _implRecs.enabled = NO;
   _implRecs.table.alphaValue = 1.0;
   fwGroup(v, NS(FOLD_EXPLICIT_TRMNTRS_GROUP), NSMakeRect(492, 200, 220, H - 212));
   _explRecs = [[NDListBox alloc] initWithFrame:NSMakeRect(504, 228, 196, H - 404) parent:v];
   _explRecs.onSelect = ^(NSInteger) { [weakSelf onEndRecSelect]; };
   fwLabel(v, NS(FOLD_EXPLICIT_ENDREC_LABEL), NSMakeRect(504, H - 166, 196, 16));
   _explRTList = fwPopup(v, NSMakeRect(502, H - 148, 200, 22), self, @selector(onEndRecEdited:));
   _endAccept = fwButton(v, NS(FOLD_EXPLICIT_ENDREC_ACCEPT), fwStrip(504, by, 196, 3, 0), self, @selector(onEndAccept:));
   _endNew = fwButton(v, NS(FOLD_EXPLICIT_ENDREC_NEW), fwStrip(504, by, 196, 3, 1), self, @selector(onEndNew:));
   _endReset = fwButton(v, NS(FOLD_EXPLICIT_ENDREC_RESET), fwStrip(504, by, 196, 3, 1), self, @selector(onEndReset:));
   _endDel = fwButton(v, NS(FOLD_EXPLICIT_ENDREC_DEL), fwStrip(504, by, 196, 3, 2), self, @selector(onEndDelete:));

   // File buttons
   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 10, 20, 20), self, @selector(onInfo:));
   const CGFloat cx{ 728 }, cw{ W - cx - 16 };
   _save = fwButton(v, NS(FOLD_DEF_SAVE_BTN), NSMakeRect(cx, 40, cw, 24), self, @selector(onSave:));
   fwButton(v, NS(FOLD_DEF_RESET_BTN), NSMakeRect(cx, 72, cw, 24), self, @selector(onReload:));
   fwButton(v, NS(FOLD_DEF_BACKUP_LOAD_BTN), NSMakeRect(cx, 104, cw, 24), self, @selector(onLoadBackup:));
   fwButton(v, NS(FOLD_DEF_BACKUP_VIEW_BTN), NSMakeRect(cx, 136, cw, 24), self, @selector(onViewBackup:));
   _extract = fwButton(v, NS(FOLD_DEF_EXTRACT_BTN), NSMakeRect(cx, 196, cw, 24), self, @selector(onExtract:));
   _append = fwButton(v, NS(FOLD_DEF_APPEND_BTN), NSMakeRect(cx, 228, cw, 24), self, @selector(onAppend:));
   fwButton(v, NS(NDVIZ_DIALOG_CLOSE_BTN), NSMakeRect(cx, 288, cw, 24), self, @selector(onClose:));
}

- (void)show {
   if (!self.window) [self build];
   fwShowDialog(self.window);

   structsFile = L"";
   [self loadFileTypesList];
   vFoldStructs = FoldModel::loadAll(config(), structsFile);
   [self fillFoldStructs];

   // Select the fold structure of the current document's file type.
   string fileType{};
   if (dsvPanel().getDocFileType(fileType)) {
      NSInteger index{ [_structsLB findString:NSRaw(config().getConfigWideChar(fileType, "FileLabel"))] };
      if (index >= 0) {
         [_structsLB selectIndex:index];
         [self onFoldStructSelect];
      }
   }
}

// ── upstream logic ─────────────────────────────────────────────────────────

static void markDirty(NSButton* b, NSString* base, BOOL clean) {
   b.title = clean ? base : [base stringByAppendingString:@"*"];
   fwSetBold(b, !clean);
}

- (void)indicateCleanStatus {
   markDirty(_save, NS(FOLD_DEF_SAVE_BTN), cleanStructsFile);
   markDirty(_structAccept, NS(FOLD_DEF_FILE_ACCEPT_BTN), cleanStructVals);
   markDirty(_blockAccept, NS(FOLD_DEF_HDR_REC_ACCEPT_BTN), cleanBlockVals);
   markDirty(_endAccept, NS(FOLD_EXPLICIT_ENDREC_ACCEPT), cleanEndRecVals);
}

- (void)loadFileTypesList {
   vFileTypes = FoldModel::fileTypes(config());
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const TypeInfo& t : vFileTypes) [items addObject:NSRaw(t.label)];
   fwPopupSetItems(_ftList, items);
}

- (void)loadRecTypesList:(const string&)fileType {
   vRecTypes = FoldModel::recTypes(config(), fileType);
}

- (void)fillFoldStructs {
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const FoldStructInfo& FS : vFoldStructs) [items addObject:NSRaw(FS.fileType.label)];
   [_structsLB setItems:items];

   if (!vFoldStructs.empty()) [_structsLB selectIndex:0];

   cleanStructsFile = YES;
   cleanStructVals = YES;
   [self onFoldStructSelect];
}

- (FoldStructInfo*)currentStruct {
   NSInteger i{ _structsLB.selectedIndex };
   return (i < 0 || i >= static_cast<NSInteger>(vFoldStructs.size())) ? nullptr : &vFoldStructs[static_cast<size_t>(i)];
}

- (BlockInfo*)currentBlock {
   FoldStructInfo* FS{ [self currentStruct] };
   NSInteger i{ _blocksLB.selectedIndex };
   return (!FS || i < 0 || i >= static_cast<NSInteger>(FS->vBlocks.size())) ? nullptr : &FS->vBlocks[static_cast<size_t>(i)];
}

- (void)onFoldStructSelect {
   FoldStructInfo* fsInfo{ [self currentStruct] };
   FoldStructInfo newFile{};
   if (!fsInfo) fsInfo = &newFile;

   [self onFoldStructSelectFill:fsInfo];
   [self enableMoveStructButtons];
   [self fillFoldBlocks];
}

- (void)onFoldStructSelectFill:(FoldStructInfo*)fsInfo {
   loadingEdits = YES;
   fwPopupSelect(_ftList, fwPopupFind(_ftList, NSRaw(fsInfo->fileType.label)));
   _autoFold.state = fsInfo->autoFold ? NSControlStateValueOn : NSControlStateValueOff;
   loadingEdits = NO;
}

- (void)enableMoveStructButtons {
   NSInteger idx{ _structsLB.selectedIndex };
   if (idx < 0) return;
   _structDown.enabled = idx < static_cast<NSInteger>(vFoldStructs.size()) - 1;
   _structUp.enabled = idx > 0;
}

- (void)enableStructSelection {
   BOOL enable{ cleanStructVals && cleanBlockVals && cleanEndRecVals };
   BOOL structRecsExist{ _structsLB.count > 0 };
   BOOL fileTypesExist{ !vFileTypes.empty() };

   _structNew.hidden = !cleanStructVals;
   _structReset.hidden = cleanStructVals;

   _structsLB.enabled = enable;
   _autoFold.enabled = fileTypesExist;
   _structAccept.enabled = fileTypesExist;
   _structNew.enabled = fileTypesExist && enable;
   _structClone.enabled = fileTypesExist && enable;
   _structDel.enabled = structRecsExist;
   _extract.enabled = enable;
   _append.enabled = enable;

   if (enable) [self enableMoveStructButtons];
   else {
      _structDown.enabled = NO;
      _structUp.enabled = NO;
   }

   [self indicateCleanStatus];
}

- (void)moveStruct:(int)dir {
   NSInteger idx{ _structsLB.selectedIndex };
   if (idx < 0) return;
   if (dir > 0 && idx >= static_cast<NSInteger>(vFoldStructs.size()) - 1) return;
   if (dir < 0 && idx == 0) return;

   std::swap(vFoldStructs[static_cast<size_t>(idx)], vFoldStructs[static_cast<size_t>(idx + dir)]);
   [_structsLB replaceItemAtIndex:idx with:NSRaw(vFoldStructs[static_cast<size_t>(idx)].fileType.label)];
   [_structsLB replaceItemAtIndex:idx + dir with:NSRaw(vFoldStructs[static_cast<size_t>(idx + dir)].fileType.label)];
   [_structsLB selectIndex:idx + dir];

   cleanStructsFile = NO;
   [self indicateCleanStatus];
   [self enableMoveStructButtons];
}

- (int)structEditAccept:(BOOL)accept {
   if (cleanStructVals) return 0;

   NSInteger idxFS{ _structsLB.selectedIndex };

   if (idxFS < 0) {
      FoldStructInfo newFS{};

      if (accept) {
         vFoldStructs.push_back(newFS);
         [_structsLB addItem:NSRaw(newFS.fileType.label)];
         [_structsLB selectIndex:static_cast<NSInteger>(vFoldStructs.size()) - 1];
         idxFS = _structsLB.selectedIndex;
         if (idxFS < 0) return -1;
      }
      else {
         [self onFoldStructSelectFill:&newFS];
         return 0;
      }
   }

   FoldStructInfo& fsInfo{ vFoldStructs[static_cast<size_t>(idxFS)] };

   if (accept) {
      NSInteger index{ _ftList.indexOfSelectedItem };
      if (index < 0 || index >= static_cast<NSInteger>(vFileTypes.size())) return -1;

      fsInfo.fileType.type = vFileTypes[static_cast<size_t>(index)].type;
      fsInfo.fileType.label = vFileTypes[static_cast<size_t>(index)].label;
      fsInfo.autoFold = (_autoFold.state == NSControlStateValueOn);
   }
   else if (fsInfo.fileType.label.empty()) {
      [self structEditDelete];
      return 0;
   }
   else {
      [self onFoldStructSelectFill:&fsInfo];
   }

   [_structsLB replaceItemAtIndex:idxFS with:NSRaw(fsInfo.fileType.label)];
   [_structsLB selectIndex:idxFS];

   cleanStructsFile = NO;
   cleanStructVals = YES;

   if (accept) {
      for (BlockInfo& BI : fsInfo.vBlocks) {
         if (BI.hdrRec.type.empty()) continue;

         wstring hdrLabel{ config().getConfigWideChar(fsInfo.fileType.type, (BI.hdrRec.type + "_Label")) };
         if (!hdrLabel.empty()) BI.hdrRec.label = hdrLabel;
      }
   }

   [self onFoldStructSelect];
   return 1;
}

- (void)structEditNew {
   FoldStructInfo newFS{};
   vFoldStructs.push_back(newFS);

   [_structsLB addItem:@""];
   [_structsLB selectIndex:static_cast<NSInteger>(vFoldStructs.size()) - 1];
   [self onFoldStructSelect];

   cleanStructsFile = NO;
   cleanStructVals = NO;
   [self enableStructSelection];
}

- (void)structEditClone {
   FoldStructInfo* FS{ [self currentStruct] };
   if (!FS) return;

   FoldStructInfo NF{ *FS };
   vFoldStructs.push_back(NF);

   [_structsLB addItem:NSRaw(NF.fileType.label)];
   [_structsLB selectIndex:static_cast<NSInteger>(vFoldStructs.size()) - 1];
   [self onFoldStructSelect];

   cleanStructsFile = NO;
   cleanStructVals = NO;
   [self enableStructSelection];
}

- (int)structEditDelete {
   NSInteger idxFS{ _structsLB.selectedIndex };
   if (idxFS < 0) return -1;

   vFoldStructs.erase(vFoldStructs.begin() + idxFS);

   NSInteger lastFile{ static_cast<NSInteger>(vFoldStructs.size()) - 1 };
   NSInteger moveTo{ (idxFS <= lastFile) ? idxFS : lastFile };

   [_structsLB removeItemAtIndex:idxFS];
   [_structsLB selectIndex:moveTo];

   cleanStructsFile = NO;
   cleanStructVals = YES;
   [self onFoldStructSelect];
   return static_cast<int>(moveTo);
}

- (void)fillFoldBlocks {
   FoldStructInfo* fsInfo{ [self currentStruct] };
   FoldStructInfo newFs{};
   if (!fsInfo) fsInfo = &newFs;

   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const BlockInfo& BI : fsInfo->vBlocks) [items addObject:NSRaw(BI.hdrRec.label)];
   [_blocksLB setItems:items];
   if (!fsInfo->vBlocks.empty()) [_blocksLB selectIndex:0];

   [self loadRecTypesList:fsInfo->fileType.type];
   NSMutableArray<NSString*>* rts{ [NSMutableArray array] };
   for (const TypeInfo& RT : vRecTypes) [rts addObject:NSRaw(RT.label)];
   fwPopupSetItems(_hdrRTList, rts);
   fwPopupSetItems(_explRTList, rts);

   cleanBlockVals = YES;
   [self onFoldBlockSelect];
}

- (void)onFoldBlockSelect {
   BlockInfo* blockInfo{ [self currentBlock] };
   BlockInfo newBlock{};
   if (!blockInfo) blockInfo = &newBlock;

   [self onFoldBlockSelectFill:blockInfo];
   [self enableMoveBlockButtons];
   [self fillImplicitEndRecs];
   [self fillExplicitEndRecs:blockInfo];
}

- (void)onFoldBlockSelectFill:(BlockInfo*)blockInfo {
   loadingEdits = YES;
   fwPopupSelect(_hdrRTList, fwPopupFind(_hdrRTList, NSRaw(blockInfo->hdrRec.label)));
   _priority.stringValue = [NSString stringWithFormat:@"%d", blockInfo->priority];
   _recursive.state = blockInfo->recursive ? NSControlStateValueOn : NSControlStateValueOff;
   loadingEdits = NO;
}

- (void)enableMoveBlockButtons {
   FoldStructInfo* FS{ [self currentStruct] };
   NSInteger idx{ _blocksLB.selectedIndex };
   if (!FS || idx < 0) return;
   _blockDown.enabled = idx < static_cast<NSInteger>(FS->vBlocks.size()) - 1;
   _blockUp.enabled = idx > 0;
}

- (void)enableBlockSelection {
   BOOL enable{ cleanBlockVals && cleanEndRecVals };
   BOOL blockRecsExist{ _blocksLB.count > 0 };
   BOOL recTypesExist{ !vRecTypes.empty() };

   _blockNew.hidden = !cleanBlockVals;
   _blockReset.hidden = cleanBlockVals;

   _blocksLB.enabled = enable;
   _hdrRTList.enabled = blockRecsExist && recTypesExist;
   _priority.enabled = blockRecsExist && recTypesExist;
   _recursive.enabled = blockRecsExist && recTypesExist;
   _blockAccept.enabled = blockRecsExist && recTypesExist;
   _blockNew.enabled = recTypesExist && enable;
   _blockClone.enabled = blockRecsExist && recTypesExist && enable;
   _blockDel.enabled = blockRecsExist;

   if (enable) [self enableMoveBlockButtons];
   else {
      _blockDown.enabled = NO;
      _blockUp.enabled = NO;
   }

   [self enableStructSelection];
}

- (void)moveBlock:(int)dir {
   FoldStructInfo* FS{ [self currentStruct] };
   NSInteger idx{ _blocksLB.selectedIndex };
   if (!FS || idx < 0) return;

   vector<BlockInfo>& blockList{ FS->vBlocks };
   if (dir > 0 && idx >= static_cast<NSInteger>(blockList.size()) - 1) return;
   if (dir < 0 && idx == 0) return;

   std::swap(blockList[static_cast<size_t>(idx)], blockList[static_cast<size_t>(idx + dir)]);
   [_blocksLB replaceItemAtIndex:idx with:NSRaw(blockList[static_cast<size_t>(idx)].hdrRec.label)];
   [_blocksLB replaceItemAtIndex:idx + dir with:NSRaw(blockList[static_cast<size_t>(idx + dir)].hdrRec.label)];
   [_blocksLB selectIndex:idx + dir];

   cleanStructsFile = NO;
   [self indicateCleanStatus];
   [self enableMoveBlockButtons];
}

- (int)blockEditAccept:(BOOL)accept {
   if (cleanBlockVals) return 0;

   BlockInfo* BI{ [self currentBlock] };
   NSInteger idxBlock{ _blocksLB.selectedIndex };
   if (!BI) return -1;

   if (accept) {
      NSInteger index{ _hdrRTList.indexOfSelectedItem };
      if (index < 0 || index >= static_cast<NSInteger>(vRecTypes.size())) return -1;

      BI->hdrRec.type = vRecTypes[static_cast<size_t>(index)].type;
      BI->hdrRec.label = vRecTypes[static_cast<size_t>(index)].label;
      BI->priority = Utils::StringtoInt(U(_priority.stringValue));
      BI->recursive = (_recursive.state == NSControlStateValueOn);
   }
   else if (BI->hdrRec.label.empty()) {
      [self blockEditDelete];
      return 0;
   }
   else {
      [self onFoldBlockSelectFill:BI];
   }

   [_blocksLB replaceItemAtIndex:idxBlock with:NSRaw(BI->hdrRec.label)];
   [_blocksLB selectIndex:idxBlock];

   cleanStructsFile = NO;
   cleanBlockVals = YES;
   [self enableBlockSelection];
   return 1;
}

- (void)blockEditNew:(BOOL)clone {
   FoldStructInfo* FS{ [self currentStruct] };
   if (!FS) return;

   BlockInfo* src{ [self currentBlock] };
   if (clone && !src) return;

   BlockInfo NB{};
   if (clone) NB = *src;

   FS->vBlocks.push_back(NB);
   [_blocksLB addItem:NSRaw(NB.hdrRec.label)];
   [_blocksLB selectIndex:static_cast<NSInteger>(FS->vBlocks.size()) - 1];
   [self onFoldBlockSelect];

   cleanStructsFile = NO;
   cleanBlockVals = clone;
   [self enableBlockSelection];
}

- (int)blockEditDelete {
   FoldStructInfo* FS{ [self currentStruct] };
   NSInteger idxBlock{ _blocksLB.selectedIndex };
   if (!FS || idxBlock < 0) return -1;

   vector<BlockInfo>& blocks{ FS->vBlocks };
   blocks.erase(blocks.begin() + idxBlock);

   NSInteger lastRec{ static_cast<NSInteger>(blocks.size()) - 1 };
   NSInteger moveTo{ (idxBlock <= lastRec - 1) ? idxBlock : lastRec };

   [_blocksLB removeItemAtIndex:idxBlock];
   [_blocksLB selectIndex:moveTo];

   cleanStructsFile = NO;
   cleanBlockVals = YES;
   [self onFoldBlockSelect];
   return static_cast<int>(moveTo);
}

- (void)fillImplicitEndRecs {
   FoldStructInfo* fsInfo{ [self currentStruct] };
   FoldStructInfo newFs{};
   if (!fsInfo) fsInfo = &newFs;

   NSInteger recTypeIndex{ _hdrRTList.indexOfSelectedItem };
   int priority{ Utils::StringtoInt(U(_priority.stringValue)) };
   bool recursive{ _recursive.state == NSControlStateValueOn };
   int threshold{ priority - (recursive ? 1 : 0) };
   const bool hdrKnown{ recTypeIndex >= 0 && recTypeIndex < static_cast<NSInteger>(vRecTypes.size()) };

   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const BlockInfo& BI : fsInfo->vBlocks) {
      if (BI.hdrRec.label.empty()) continue;
      if (recursive && hdrKnown && (BI.hdrRec.type == vRecTypes[static_cast<size_t>(recTypeIndex)].type)) continue;
      if (BI.priority > threshold) continue;

      [items addObject:NSRaw(BI.hdrRec.label)];
   }
   [items addObject:NS(FOLD_IMPLICIT_END_OF_FILE)];
   [_implRecs setItems:items];
}

- (void)fillExplicitEndRecs:(BlockInfo*)blockInfo {
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (const TypeInfo& ER : blockInfo->vEndRecs) [items addObject:NSRaw(ER.label)];
   [_explRecs setItems:items];
   if (!blockInfo->vEndRecs.empty()) [_explRecs selectIndex:0];

   [self onEndRecSelect];

   cleanEndRecVals = YES;
   [self enableBlockSelection];
}

- (void)onEndRecSelect {
   [self onEndRecSelectFill];
   [self enableEndRecSelection];
}

- (void)onEndRecSelectFill {
   loadingEdits = YES;
   NSInteger sel{ _explRecs.selectedIndex };
   fwPopupSelect(_explRTList, sel < 0 ? -1 : fwPopupFind(_explRTList, [_explRecs itemAtIndex:sel]));
   loadingEdits = NO;
}

- (void)enableEndRecSelection {
   BOOL enable{ cleanEndRecVals };
   BOOL blockRecsExist{ _blocksLB.count > 0 };
   BOOL endRecsExist{ _explRecs.count > 0 };
   BOOL recTypesExist{ !vRecTypes.empty() };

   _endNew.hidden = !cleanEndRecVals;
   _endReset.hidden = cleanEndRecVals;

   _explRecs.enabled = enable;
   _explRTList.enabled = endRecsExist && recTypesExist;
   _endAccept.enabled = endRecsExist && recTypesExist;
   _endNew.enabled = blockRecsExist && recTypesExist && enable;
   _endDel.enabled = endRecsExist;

   [self enableBlockSelection];
}

- (int)endRecEditAccept:(BOOL)accept {
   if (cleanEndRecVals) return 0;

   BlockInfo* BI{ [self currentBlock] };
   NSInteger idxEndRec{ _explRecs.selectedIndex };
   if (!BI || idxEndRec < 0 || idxEndRec >= static_cast<NSInteger>(BI->vEndRecs.size())) return -1;

   TypeInfo& TI{ BI->vEndRecs[static_cast<size_t>(idxEndRec)] };

   if (accept) {
      NSInteger index{ _explRTList.indexOfSelectedItem };
      if (index < 0 || index >= static_cast<NSInteger>(vRecTypes.size())) return -1;

      TI.type = vRecTypes[static_cast<size_t>(index)].type;
      TI.label = vRecTypes[static_cast<size_t>(index)].label;
   }
   else if (TI.label.empty()) {
      [self endRecEditDelete];
      return 0;
   }
   else {
      [self onEndRecSelectFill];
   }

   [_explRecs replaceItemAtIndex:idxEndRec with:NSRaw(TI.label)];
   [_explRecs selectIndex:idxEndRec];

   cleanStructsFile = NO;
   cleanEndRecVals = YES;
   [self enableEndRecSelection];
   return 1;
}

- (void)endRecEditNew {
   if (vRecTypes.empty()) return;

   BlockInfo* BI{ [self currentBlock] };
   if (!BI) return;

   BI->vEndRecs.push_back(TypeInfo{});
   [_explRecs addItem:@""];
   [_explRecs selectIndex:static_cast<NSInteger>(BI->vEndRecs.size()) - 1];
   [self onEndRecSelect];

   cleanStructsFile = NO;
   cleanEndRecVals = NO;
   [self enableEndRecSelection];
}

- (int)endRecEditDelete {
   if (_explRecs.count == 0) return 0;

   BlockInfo* BI{ [self currentBlock] };
   NSInteger idxEndRec{ _explRecs.selectedIndex };
   if (!BI || idxEndRec < 0 || idxEndRec >= static_cast<NSInteger>(BI->vEndRecs.size())) return -1;

   vector<TypeInfo>& endRecs{ BI->vEndRecs };
   endRecs.erase(endRecs.begin() + idxEndRec);

   NSInteger lastRec{ static_cast<NSInteger>(endRecs.size()) - 1 };
   NSInteger moveTo{ (idxEndRec <= lastRec - 1) ? idxEndRec : lastRec };

   [_explRecs removeItemAtIndex:idxEndRec];
   [_explRecs selectIndex:moveTo];

   cleanStructsFile = NO;
   cleanEndRecVals = YES;
   [self onEndRecSelect];
   return static_cast<int>(moveTo);
}

- (BOOL)promptDiscardChangesNo {
   if (!(cleanStructsFile && cleanStructVals && cleanBlockVals && cleanEndRecVals)) {
      if (!fwConfirm(NS(FOLD_STRUCT_DIALOG_TITLE), NS(FOLD_DEF_DISCARD_CHANGES))) return YES;
   }
   return NO;
}

- (void)saveFoldStructInfo {
   if (config().isCurrentVizConfigDefault() && !fwConfirm(NS(NDVIZ_DEF_DIALOG_TITLE), NS(NDVIZ_DEFAULT_OVERWRITE)))
      return;

   if (!cleanEndRecVals) [self endRecEditAccept:YES];
   if (!cleanBlockVals && [self blockEditAccept:YES] < 0) return;
   if (!cleanStructVals && [self structEditAccept:YES] < 0) return;

   wstring fileData{ FoldModel::toFile(vFoldStructs) };

   config().backupConfigFile(config().getConfigFile(ConfigIO::CONFIG_FOLDSTRUCTS));
   config().saveConfigFile(fileData, config().getConfigFile(ConfigIO::CONFIG_FOLDSTRUCTS));

   cleanStructsFile = YES;
   [self indicateCleanStatus];
}

- (int)appendFoldStructInfo:(const wstring&)sConfigFile {
   vector<string> sectionList{};
   int sectionCount{ config().getConfigAllSectionsList(sectionList, Utils::WideToNarrow(sConfigFile)) }, validCount{};

   for (int i{}; i < sectionCount; ++i) {
      string sectionFT{ config().getConfigStringA(sectionList[i], "FileType", "", Utils::WideToNarrow(sConfigFile)) };
      if (sectionFT.empty()) continue;

      wstring sectionLabel{ config().getConfigWideChar(sectionList[i], "FileLabel", "", Utils::WideToNarrow(sConfigFile)) };
      if (sectionLabel.empty()) continue;

      FoldStructInfo newFS{};
      FoldModel::loadFoldStruct(config(), newFS, sectionList[i], static_cast<int>(vFoldStructs.size()), sConfigFile);
      vFoldStructs.push_back(newFS);
      [_structsLB addItem:NSRaw(sectionLabel)];
      ++validCount;
   }

   [_structsLB selectIndex:static_cast<NSInteger>(vFoldStructs.size()) - 1];
   [self onFoldStructSelect];

   cleanStructsFile = NO;
   [self enableStructSelection];
   return validCount;
}

- (void)showEximDialog:(BOOL)bExtract {
   wstring fsConfig{};
   if (bExtract) {
      FoldStructInfo* FS{ [self currentStruct] };
      if (!FS) return;
      FoldModel::toConfig(*FS, static_cast<size_t>(_structsLB.selectedIndex), true, fsConfig);
   }

   __weak NDFoldStructDialog* weakSelf{ self };
   [[NDEximDialog shared] showMode:NDEximFolds extract:bExtract data:fsConfig onAppend:[weakSelf](const wstring& file) {
      [weakSelf appendFoldStructInfo:file];
   }];
}

// ── actions ────────────────────────────────────────────────────────────────

- (void)controlTextDidChange:(NSNotification*)n {
   if (n.object == _priority) [self onBlockValsEdited:nil];
}

- (void)onStructEdited:(id)s {
   if (loadingEdits) return;
   cleanStructVals = NO;
   [self enableStructSelection];
}

- (void)onHdrRecChanged:(id)s {
   if (loadingEdits) return;
   cleanBlockVals = NO;
   [self enableBlockSelection];
}

- (void)onBlockValsEdited:(id)s {
   if (loadingEdits) return;
   cleanBlockVals = NO;
   [self fillImplicitEndRecs];
   [self enableBlockSelection];
}

- (void)onEndRecEdited:(id)s {
   if (loadingEdits) return;
   cleanEndRecVals = NO;
   [self enableEndRecSelection];
}

- (void)onStructDown:(id)s { [self moveStruct:1]; }
- (void)onStructUp:(id)s { [self moveStruct:-1]; }
- (void)onStructAccept:(id)s { [self structEditAccept:YES]; }
- (void)onStructReset:(id)s { [self structEditAccept:NO]; }
- (void)onStructNew:(id)s { [self structEditNew]; }
- (void)onStructClone:(id)s { [self structEditClone]; }
- (void)onStructDelete:(id)s { [self structEditDelete]; }
- (void)onBlockDown:(id)s { [self moveBlock:1]; }
- (void)onBlockUp:(id)s { [self moveBlock:-1]; }
- (void)onBlockAccept:(id)s { [self blockEditAccept:YES]; [self fillImplicitEndRecs]; }
- (void)onBlockReset:(id)s { [self blockEditAccept:NO]; [self fillImplicitEndRecs]; }
- (void)onBlockNew:(id)s { [self blockEditNew:NO]; }
- (void)onBlockClone:(id)s { [self blockEditNew:YES]; }
- (void)onBlockDelete:(id)s { [self blockEditDelete]; }
- (void)onEndAccept:(id)s { [self endRecEditAccept:YES]; }
- (void)onEndReset:(id)s { [self endRecEditAccept:NO]; }
- (void)onEndNew:(id)s { [self endRecEditNew]; }
- (void)onEndDelete:(id)s { [self endRecEditDelete]; }
- (void)onInfo:(id)s { fwOpenURL(FOLD_DEF_INFO_README); }
- (void)onSave:(id)s { [self saveFoldStructInfo]; }

- (void)onReload:(id)s {
   if ([self promptDiscardChangesNo]) return;
   structsFile = L"";
   vFoldStructs = FoldModel::loadAll(config(), structsFile);
   [self fillFoldStructs];
}

- (void)onLoadBackup:(id)s {
   if ([self promptDiscardChangesNo]) return;

   wstring backupFile;
   if (config().queryConfigFileName(true, true, backupFile)) {
      if (config().fixIfNotUTF8File(backupFile)) {
         structsFile = backupFile;
         vFoldStructs = FoldModel::loadAll(config(), structsFile);
         [self fillFoldStructs];
         cleanStructsFile = NO;
         [self enableStructSelection];
      }
   }
}

- (void)onViewBackup:(id)s { config().viewBackupFolder(); }
- (void)onExtract:(id)s { [self showEximDialog:YES]; }
- (void)onAppend:(id)s { [self showEximDialog:NO]; }

- (void)onClose:(id)s {
   if ([self promptDiscardChangesNo]) return;
   [self hide];
}

- (BOOL)windowShouldClose:(NSWindow*)w { return ![self promptDiscardChangesNo]; }

@end
