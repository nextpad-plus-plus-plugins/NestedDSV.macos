// PreferencesDialog - upstream Dialogs/PreferencesDialog.cpp.
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "Strings.hpp"
#include "NestedDSVPanel.hpp"

@implementation NDPreferencesDialog {
   NSButton* _clearAuto;
   NSButton* _clearPanel;
   NSButton* _hopLeftEdge;
   NSColorWell* _foldColor;
   NSSlider* _foldAlpha;
}

+ (instancetype)shared {
   static NDPreferencesDialog* d{ [[NDPreferencesDialog alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 380 }, H{ 258 };
   self.window = fwMakeDialog(NS(PREFERENCES_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 12, 20, 20), self, @selector(onInfo:));

   _clearAuto = fwCheck(v, NS(PREFERENCES_CLEARVIZ_AUTO), NSMakeRect(16, 16, W - 56, 18), self, @selector(onCheck:));
   _clearAuto.toolTip = NS(PREF_CLEARVIZ_AUTO_TIP);
   _clearPanel = fwCheck(v, NS(PREFERENCES_CLEARVIZ_PANEL), NSMakeRect(16, 44, W - 32, 18), self, @selector(onCheck:));
   _clearPanel.toolTip = NS(PREF_CLEARVIZ_PANEL_TIP);
   _hopLeftEdge = fwCheck(v, NS(PREFERENCES_HOP_LEFT_EDGE), NSMakeRect(16, 72, W - 32, 18), self, @selector(onCheck:));
   _hopLeftEdge.toolTip = NS(PREF_HOP_RT_NEXT_LEFT_TIP);

   fwGroup(v, @"Fold Line Color & Alpha", NSMakeRect(14, 104, W - 28, 100));
   fwLabel(v, @"Transparent", NSMakeRect(30, 138, 90, 16));
   fwLabel(v, @"Opaque", NSMakeRect(W - 90, 138, 60, 16)).alignment = NSTextAlignmentRight;
   _foldColor = [[NSColorWell alloc] initWithFrame:NSMakeRect(W / 2 - 22, 128, 44, 28)];
   _foldColor.target = self;
   _foldColor.action = @selector(onFoldColor:);
   [v addSubview:_foldColor];
   _foldAlpha = [NSSlider sliderWithValue:255 minValue:0 maxValue:255 target:self action:@selector(onFoldAlpha:)];
   _foldAlpha.controlSize = NSControlSizeSmall;
   _foldAlpha.continuous = YES;
   _foldAlpha.frame = NSMakeRect(30, 166, W - 60, 20);
   [v addSubview:_foldAlpha];

   NSButton* close{ fwButton(v, NS(PREFERENCES_CLOSE_BTN), NSMakeRect(W / 2 - 45, H - 40, 90, 24), self, @selector(onClose:)) };
   close.keyEquivalent = @"\r";
}

- (void)load {
   ConfigIO& io{ config() };
   _clearAuto.state = io.getPreferenceBool(PREF_CLEARVIZ_AUTO, false) ? NSControlStateValueOn : NSControlStateValueOff;
   _clearPanel.state = io.getPreferenceBool(PREF_CLEARVIZ_PANEL, false) ? NSControlStateValueOn : NSControlStateValueOff;
   _hopLeftEdge.state = io.getPreferenceBool(PREF_HOP_RT_NEXT_LEFT, false) ? NSControlStateValueOn : NSControlStateValueOff;

   // The fold line colour actually in effect: the preference once the user
   // picked one, otherwise the editor's current (host theme) colour.
   wstring pref{ io.getPreference(PREF_FOLDLINE_COLOR, "") };
   int color{}, alpha{ 0xFF };
   if (!pref.empty()) {
      color = Utils::StringtoInt(pref, 16) & 0xFFFFFF;
      alpha = io.getPreferenceInt(PREF_FOLDLINE_ALPHA, 0xFF);
   }
   else if (Sci s{ currentSci() }) {
      if (s(SCI_GETELEMENTISSET, SC_ELEMENT_FOLD_LINE)) {
         intptr_t ca{ s(SCI_GETELEMENTCOLOUR, SC_ELEMENT_FOLD_LINE) };
         color = static_cast<int>(ca & 0xFFFFFF);
         alpha = static_cast<int>((ca >> 24) & 0xFF);
      }
      else {
         color = static_cast<int>(s(SCI_STYLEGETFORE, STYLE_DEFAULT)) & 0xFFFFFF;   // Scintilla's default
      }
   }
   _foldColor.color = colorFromBGR(color);
   _foldAlpha.intValue = alpha;
}

- (void)show {
   if (!self.window) [self build];
   [self load];
   fwShowDialog(self.window);
}

- (void)onCheck:(NSButton*)b {
   ConfigIO& io{ config() };
   bool on{ b.state == NSControlStateValueOn };

   if (b == _clearAuto) io.setPreferenceBool(PREF_CLEARVIZ_AUTO, on);
   else if (b == _clearPanel) io.setPreferenceBool(PREF_CLEARVIZ_PANEL, on);
   else if (b == _hopLeftEdge) {
      io.setPreferenceBool(PREF_HOP_RT_NEXT_LEFT, on);
      dsvPanel().updateHopRightTip();
   }
}

- (void)saveFoldLine {
   wchar_t hexColor[10];
   swprintf(hexColor, 10, L"%06X", bgrFromColor(_foldColor.color));
   config().setPreference(PREF_FOLDLINE_COLOR, hexColor);
   config().setPreferenceInt(PREF_FOLDLINE_ALPHA, _foldAlpha.intValue);
   dsvPanel().applyFoldLineColorAlpha();
}

- (void)onInfo:(id)s { fwOpenURL(PREFERENCES_INFO_README); }
- (void)onFoldColor:(id)s { [self saveFoldLine]; }
- (void)onFoldAlpha:(id)s { [self saveFoldLine]; }

- (void)onClose:(id)s {
   if (_foldColor.isActive) [_foldColor deactivate];
   [self hide];
}

- (void)windowWillClose:(NSNotification*)n {
   if (_foldColor.isActive) [_foldColor deactivate];
}

@end
