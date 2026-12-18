// FieldTypeDialog - upstream Dialogs/FieldTypeDialog.cpp ("Define Field
// Types": [Styles] of FieldTypes.ini, applied to "Label : TYPE" fields).
#import "Dialogs.hpp"
#import "MacUI.hpp"
#import "StyleDefComponent.hpp"
#include "Host.hpp"
#include "Strings.hpp"

@implementation NDFieldTypeDialog {
   NDListBox* _fields;
   NSTextField* _label;
   NSTextField* _regex;
   NDStyleDef* _style;
   NSButton* _newBtn;
   NSButton* _cloneBtn;
   NSButton* _delBtn;
   NSButton* _saveBtn;
   string _configFile;
   wstring _fieldDefLabel, _fieldDefRegex;
   string _fieldDefStyle;
   BOOL _loadingEdits, _newFieldDef;
}

+ (instancetype)shared {
   static NDFieldTypeDialog* d{ [[NDFieldTypeDialog alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 480 }, H{ 540 };
   self.window = fwMakeDialog(NS(FIELD_TYPE_DEF_DLG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   fwGroup(v, NS(FIELD_TYPE_GROUP_BOX), NSMakeRect(12, 10, 220, H - 22));
   _fields = [[NDListBox alloc] initWithFrame:NSMakeRect(24, 38, 196, H - 112) parent:v];
   __weak NDFieldTypeDialog* weakSelf{ self };
   _fields.onSelect = ^(NSInteger) { [weakSelf onFieldSelect]; };
   _newBtn = fwButton(v, NS(FIELD_TYPE_NEW_BTN), fwStrip(24, H - 64, 196, 3, 0), self, @selector(onNew:));
   _cloneBtn = fwButton(v, NS(FIELD_TYPE_CLONE_BTN), fwStrip(24, H - 64, 196, 3, 1), self, @selector(onClone:));
   _delBtn = fwButton(v, NS(FIELD_TYPE_DEL_BTN), fwStrip(24, H - 64, 196, 3, 2), self, @selector(onDelete:));

   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 10, 20, 20), self, @selector(onInfo:));

   const CGFloat rx{ 248 }, rw{ W - rx - 14 };
   fwLabel(v, NS(FIELD_TYPE_DESC_LABEL), NSMakeRect(rx, 40, rw, 16));
   _label = fwEdit(v, NSMakeRect(rx, 58, rw, 21), self);
   NSTextField* rl{ fwLabel(v, NS(FIELD_TYPE_REGEX_LABEL), NSMakeRect(rx, 92, rw, 16)) };
   rl.textColor = NSColor.disabledControlTextColor;
   _regex = fwEdit(v, NSMakeRect(rx, 110, rw, 21), self);
   _regex.enabled = NO;  // reserved upstream (validation regex not used yet)

   _style = [[NDStyleDef alloc] initInView:v frame:NSMakeRect(rx, 146, rw, 290) title:@"Field Style Definition"];
   _style.onEdit = ^{
      NDFieldTypeDialog* s{ weakSelf };
      if (!s || s->_loadingEdits) return;
      [s enableFieldSelection];
   };

   _saveBtn = fwButton(v, NS(FIELD_STYLE_DEF_SAVE_BTN), fwStrip(rx, H - 64, rw, 3, 0), self, @selector(onSave:));
   fwButton(v, NS(FIELD_STYLE_DEF_RESET_BTN), fwStrip(rx, H - 64, rw, 3, 1), self, @selector(onReset:));
   fwButton(v, NS(NDVIZ_DIALOG_CLOSE_BTN), fwStrip(rx, H - 64, rw, 3, 2), self, @selector(onClose:));
}

- (void)show {
   if (!self.window) [self build];
   _configFile = Utils::WideToNarrow(config().getConfigFile(ConfigIO::CONFIG_FIELD_TYPES));
   fwShowDialog(self.window);
   [self fillFields];
}

- (string)newStyle {
   char styleDef[17];
   snprintf(styleDef, 17, "%06X %06X 00", editorDefaultBack() & 0xFFFFFF, editorDefaultFore() & 0xFFFFFF);
   return string{ styleDef };
}

- (string)styleConfig {
   char styleDef[15];
   snprintf(styleDef, 15, "%06X %06X ", [_style color:YES] & 0xFFFFFF, [_style color:NO] & 0xFFFFFF);
   return string{ styleDef } + ([_style bold] ? "1" : "0") + ([_style italics] ? "1" : "0");
}

- (void)fillFields {
   vector<wstring> keyList{};
   int keyCount{ config().getConfigAllKeysList("Styles", keyList, _configFile) };

   NSMutableArray<NSString*>* items{ [NSMutableArray array] };
   for (int i{}; i < keyCount; ++i) [items addObject:NSRaw(keyList[i])];
   [_fields setItems:items];

   if (keyCount < 1) {
      [self fieldEditNew];
      return;
   }

   [_fields selectIndex:0];
   [self onFieldSelect];
}

- (void)onFieldSelect {
   NSInteger idx{ _fields.selectedIndex };
   if (idx < 0) return;

   wstring label{ W([_fields itemAtIndex:idx]) };
   _fieldDefLabel = label;
   _fieldDefRegex = config().getConfigWideChar("Validations", Utils::WideToNarrow(label), "", _configFile);
   _fieldDefStyle = config().getConfigStringA("Styles", Utils::WideToNarrow(label), "", _configFile);
   _newFieldDef = NO;

   [self fillStyleDefs];
}

- (void)enableFieldSelection {
   BOOL clean{ _style.clean };
   _fields.enabled = clean;
   _newBtn.enabled = clean;
   _cloneBtn.enabled = clean;
   _saveBtn.enabled = _label.stringValue.length > 0;
   _saveBtn.title = clean ? NS(FIELD_STYLE_DEF_SAVE_BTN) : [NS(FIELD_STYLE_DEF_SAVE_BTN) stringByAppendingString:@"*"];
   fwSetBold(_saveBtn, !clean);
}

- (void)fieldEditNew {
   [_fields addItem:@""];
   [_fields selectIndex:_fields.count - 1];

   _fieldDefLabel = L"";
   _fieldDefRegex = L"";
   _fieldDefStyle = [self newStyle];

   [self fillStyleDefs];

   _newFieldDef = YES;
   _style.clean = NO;
   [self enableFieldSelection];
}

- (void)fieldEditClone {
   _fieldDefLabel += L"_clone";
   [_fields addItem:NSRaw(_fieldDefLabel)];
   [_fields selectIndex:_fields.count - 1];

   [self fillStyleDefs];

   _newFieldDef = YES;
   _style.clean = NO;
   [self enableFieldSelection];
}

- (void)fieldEditDelete {
   NSInteger idx{ _fields.selectedIndex };
   if (idx < 0) return;

   if (!_newFieldDef) config().deleteKey("Styles", Utils::WideToNarrow(_fieldDefLabel), _configFile);

   [_fields removeItemAtIndex:idx];

   NSInteger last{ _fields.count - 1 };
   if (last < 0) {
      [self fieldEditNew];
      return;
   }

   [_fields selectIndex:(idx <= last) ? idx : last];

   _newFieldDef = NO;
   [self onFieldSelect];
}

- (void)fillStyleDefs {
   _loadingEdits = YES;
   _label.stringValue = NSRaw(_fieldDefLabel);
   _regex.stringValue = @"";
   _loadingEdits = NO;

   if (_fieldDefStyle.length() != 16) _fieldDefStyle = [self newStyle];

   StyleInfo style{};
   config().parseFieldStyle(_fieldDefStyle, style);

   _loadingEdits = YES;
   [_style fill:style];
   _loadingEdits = NO;
   [self enableFieldSelection];
}

- (void)styleDefSave {
   if (_style.clean) return;

   NSInteger idx{ _fields.selectedIndex };
   if (idx < 0) return;

   wstring fieldLabel{ W(_label.stringValue) };
   if (fieldLabel.empty()) return;

   if (!_newFieldDef) config().deleteKey("Styles", Utils::WideToNarrow(_fieldDefLabel), _configFile);

   _fieldDefLabel = fieldLabel;
   _fieldDefRegex = L"";
   _fieldDefStyle = [self styleConfig];

   config().setConfigStringA("Styles", Utils::WideToNarrow(_fieldDefLabel), _fieldDefStyle, _configFile);

   [_fields replaceItemAtIndex:idx with:NSRaw(fieldLabel)];
   [_fields selectIndex:idx];

   _newFieldDef = NO;
   _style.clean = YES;
   [self enableFieldSelection];
}

- (void)controlTextDidChange:(NSNotification*)n {
   if (n.object == _label && !_loadingEdits) {
      _style.clean = NO;
      [self enableFieldSelection];
   }
}

- (void)onInfo:(id)s { fwOpenURL(FIELD_TYPE_INFO_README); }
- (void)onNew:(id)s { [self fieldEditNew]; }
- (void)onClone:(id)s { [self fieldEditClone]; }
- (void)onDelete:(id)s { [self fieldEditDelete]; }
- (void)onSave:(id)s { [self styleDefSave]; }
- (void)onReset:(id)s {
   if (_newFieldDef) [self fieldEditDelete];
   else [self onFieldSelect];
}
- (void)onClose:(id)s {
   [_style deactivateWells];
   [self hide];
}
- (void)windowWillClose:(NSNotification*)n { [_style deactivateWells]; }

@end
