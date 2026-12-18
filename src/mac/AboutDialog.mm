// AboutDialog - upstream Dialogs/AboutDialog.cpp.
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Strings.hpp"

#ifndef NDSV_PORT_VERSION
#define NDSV_PORT_VERSION "0.0.0"
#endif

static const char kUpstreamVersion[]{ "1.1.0.1" };
static const char kUpstreamURL[]{ "https://github.com/shriprem/NestedDSV" };
static const char kPortURL[]{ "https://github.com/nextpad-plus-plus-plugins/NestedDSV.macos" };

@implementation NDAboutDialog

+ (instancetype)shared {
   static NDAboutDialog* d{ [[NDAboutDialog alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 480 }, H{ 236 };
   self.window = fwMakeDialog(NS(ABOUT_DIALOG_TITLE), NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   NSImageView* icon{ [NSImageView imageViewWithImage:[NSImage imageNamed:NSImageNameApplicationIcon]] };
   if (@available(macOS 11.0, *)) {
      if (NSImage* sym{ [NSImage imageWithSystemSymbolName:@"tablecells" accessibilityDescription:nil] }) {
         icon.image = sym;
         icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:34 weight:NSFontWeightLight];
         icon.contentTintColor = NSColor.controlAccentColor;
      }
   }
   icon.frame = NSMakeRect(20, 20, 48, 48);
   [v addSubview:icon];

   NSTextField* name{ fwLabel(v, @"Nested DSV Viewer plugin for Nextpad++", NSMakeRect(80, 20, W - 100, 18)) };
   name.font = [NSFont boldSystemFontOfSize:NSFont.systemFontSize];
   fwLabel(v, [NSString stringWithFormat:@"Version: %s (macOS)", NDSV_PORT_VERSION], NSMakeRect(80, 44, W - 100, 16));
   fwLabel(v, [NSString stringWithFormat:@"Port of NestedDSV %s for Notepad++", kUpstreamVersion], NSMakeRect(80, 62, W - 100, 16));
   NSTextField* built{ fwLabel(v, [NSString stringWithFormat:@"Build time: %s - %s", __DATE__, __TIME__], NSMakeRect(80, 80, W - 100, 16)) };
   built.textColor = NSColor.secondaryLabelColor;
   fwLabel(v, @"Copyright (C) 2025 by Shridhar Kumar", NSMakeRect(80, 106, W - 100, 16));
   fwLabel(v, @"macOS port (C) 2026 — GPL-3.0", NSMakeRect(80, 124, W - 100, 16));

   NSButton* up{ fwButton(v, NSU(kUpstreamURL), NSMakeRect(76, 148, W - 96, 18), self, @selector(onUpstream:)) };
   NSButton* port{ fwButton(v, NSU(kPortURL), NSMakeRect(76, 166, W - 96, 18), self, @selector(onPort:)) };
   for (NSButton* b in @[ up, port ]) {
      b.bordered = NO;
      b.alignment = NSTextAlignmentLeft;
      b.attributedTitle = [[NSAttributedString alloc] initWithString:b.title
                                                          attributes:@{ NSForegroundColorAttributeName : NSColor.linkColor,
                                                                        NSFontAttributeName : fwFont(),
                                                                        NSUnderlineStyleAttributeName : @(NSUnderlineStyleSingle) }];
   }

   NSButton* ok{ fwButton(v, NS(ABOUT_BTN_LABEL_OK), NSMakeRect(W - 100, H - 38, 84, 24), self, @selector(onOK:)) };
   ok.keyEquivalent = @"\r";
}

- (void)show {
   if (!self.window) [self build];
   fwShowDialog(self.window);
}

- (void)onUpstream:(id)s { fwOpenURL(Utils::NarrowToWide(kUpstreamURL)); [self hide]; }
- (void)onPort:(id)s { fwOpenURL(Utils::NarrowToWide(kPortURL)); [self hide]; }
- (void)onOK:(id)s { [self hide]; }

@end
