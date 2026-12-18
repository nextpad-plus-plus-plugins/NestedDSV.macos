// JumpToField - upstream Dialogs/JumpToField.cpp.
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

@implementation NDJumpToField {
   NSPopUpButton* _fields;
   NSButton* _seqNum;
   NSSlider* _flash;
   NSTextField* _flashValue;
   string _fileType;
   int _recordIndex;
   vector<wstring> _labels;
}

+ (instancetype)shared {
   static NDJumpToField* d{ [[NDJumpToField alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 320 }, H{ 208 };
   self.window = fwMakeDialog(NS(JUMP_FIELD_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   fwLabel(v, NS(JUMP_FIELD_SELECT_LABEL), NSMakeRect(16, 16, W - 32, 16));
   _fields = fwPopup(v, NSMakeRect(14, 36, W - 28, 22), nil, nil);
   _seqNum = fwCheck(v, NS(JUMP_FIELD_PREF_SEQ_NUM), NSMakeRect(16, 66, W - 32, 18), self, @selector(onSeqNum:));

   NSTextField* fl{ fwLabel(v, NS(JUMP_LABEL_CARET_FLASH), NSMakeRect(16, 100, W - 32, 16)) };
   fl.toolTip = NS(JUMP_TIP_CARET_FLASH);
   _flash = [NSSlider sliderWithValue:5 minValue:1 maxValue:10 target:self action:@selector(onFlash:)];
   _flash.controlSize = NSControlSizeSmall;
   _flash.numberOfTickMarks = 10;
   _flash.allowsTickMarkValuesOnly = YES;
   _flash.frame = NSMakeRect(16, 122, W - 80, 24);
   _flash.toolTip = NS(JUMP_TIP_CARET_FLASH);
   [v addSubview:_flash];
   _flashValue = fwLabel(v, @"5", NSMakeRect(W - 56, 125, 40, 16));
   _flashValue.alignment = NSTextAlignmentCenter;
   _flashValue.font = fwMonoFont(11);
   _flashValue.toolTip = NS(JUMP_TIP_CARET_FLASH);

   NSButton* jump{ fwButton(v, NS(JUMP_FIELD_GO_BTN), NSMakeRect(W - 196, H - 40, 90, 24), self, @selector(onJump:)) };
   jump.keyEquivalent = @"\r";
   fwButton(v, NS(JUMP_FIELD_CLOSE_BTN), NSMakeRect(W - 102, H - 40, 90, 24), self, @selector(onCancel:));
}

- (void)loadJumpList:(int)fieldIndex {
   if (fieldIndex < 0) fieldIndex = static_cast<int>(_fields.indexOfSelectedItem);

   bool showSeqNo{ config().getPreferenceBool(PREF_JUMP_FIELD_SEQ, false) };
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (size_t i{}; i < _labels.size(); ++i) {
      NSString* label{ NSRaw(_labels[i]) };
      [items addObject:showSeqNo ? [NSString stringWithFormat:@"%02d. %@", static_cast<int>(i + 1), label] : label];
   }
   fwPopupSetItems(_fields, items);

   if (!_labels.empty()) fwPopupSelect(_fields, fieldIndex < 0 ? 0 : fieldIndex);
}

- (void)showForFileType:(const string&)fileType record:(int)recordIndex field:(int)fieldIndex labels:(const vector<wstring>&)labels {
   if (!self.window) [self build];

   _fileType = fileType;
   _recordIndex = recordIndex;
   _labels = labels;

   _seqNum.state = config().getPreferenceBool(PREF_JUMP_FIELD_SEQ, false) ? NSControlStateValueOn : NSControlStateValueOff;
   [self loadJumpList:fieldIndex];

   int flashSecs{ config().getPreferenceInt(PREF_CARET_FLASH, 5) };
   _flash.intValue = flashSecs;
   _flashValue.intValue = flashSecs;

   fwShowDialog(self.window);
   [self.window makeFirstResponder:_fields];
}

- (void)onSeqNum:(id)s {
   config().setPreferenceBool(PREF_JUMP_FIELD_SEQ, _seqNum.state == NSControlStateValueOn);
   [self loadJumpList:-1];
}

- (void)onFlash:(id)s {
   _flashValue.intValue = _flash.intValue;
   config().setPreferenceInt(PREF_CARET_FLASH, _flash.intValue);
}

- (void)onJump:(id)s {
   [self hide];
   dsvPanel().jumpToField(_fileType, _recordIndex, static_cast<int>(_fields.indexOfSelectedItem));
}

- (void)onCancel:(id)s { [self hide]; }

@end
