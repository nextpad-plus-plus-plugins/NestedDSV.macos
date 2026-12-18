#import "StyleDefComponent.hpp"

#import "MacUI.hpp"
#include "Strings.hpp"

#include <cstdlib>

@implementation NDStyleDef {
   NSBox* _group;
   NSTextField* _backLabel;
   NSTextField* _foreLabel;
   NSTextField* _backEdit;
   NSTextField* _foreEdit;
   NSColorWell* _backWell;
   NSColorWell* _foreWell;
   NSButton* _bold;
   NSButton* _italics;
   NSTextField* _previewLabel;
   NSTextField* _preview;
   BOOL _loading;
}

- (instancetype)initInView:(NSView*)v frame:(NSRect)f title:(NSString*)title {
   if (!(self = [super init])) return nil;
   _clean = YES;

   const CGFloat x{ NSMinX(f) + 12 }, y{ NSMinY(f) }, w{ NSWidth(f) - 24 };
   _group = fwGroup(v, title ?: NS(STYLE_DEF_GROUP_BOX), f);

   _backLabel = fwLabel(v, NS(STYLE_DEF_BACK_LABEL), NSMakeRect(x, y + 26, w, 16));
   _backEdit = fwEdit(v, NSMakeRect(x, y + 44, 72, 21), self);
   _backWell = [[NSColorWell alloc] initWithFrame:NSMakeRect(x + 84, y + 40, 40, 28)];

   _foreLabel = fwLabel(v, NS(STYLE_DEF_FORE_LABEL), NSMakeRect(x, y + 76, w, 16));
   _foreEdit = fwEdit(v, NSMakeRect(x, y + 94, 72, 21), self);
   _foreWell = [[NSColorWell alloc] initWithFrame:NSMakeRect(x + 84, y + 90, 40, 28)];

   for (NSColorWell* well in @[ _backWell, _foreWell ]) {
      well.target = self;
      well.action = @selector(onWell:);
      [v addSubview:well];
   }

   for (NSTextField* e in @[ _backEdit, _foreEdit ]) {
      e.font = fwMonoFont(11);
      [NDInputFilter filterFor:e title:NS(STYLE_DEF_HEX_TITLE) text:NS(STYLE_DEF_HEX_CHARS_ONLY) accepts:^BOOL(NSString* s) {
         if (s.length > 6) return NO;
         NSCharacterSet* bad{ [[NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEFabcdef"] invertedSet] };
         return [s rangeOfCharacterFromSet:bad].location == NSNotFound;
      }];
   }

   _bold = fwCheck(v, NS(STYLE_DEF_BOLD), NSMakeRect(x, y + 128, w, 18), self, @selector(onFontStyle:));
   _italics = fwCheck(v, NS(STYLE_DEF_ITALICS), NSMakeRect(x, y + 152, w, 18), self, @selector(onFontStyle:));

   _previewLabel = fwLabel(v, NS(STYLE_DEF_PREVIEW_LABEL), NSMakeRect(x, y + 180, w, 16));
   _preview = [NSTextField wrappingLabelWithString:@""];
   _preview.frame = NSMakeRect(x, y + 198, w, MAX(NSMaxY(f) - (y + 198) - 12, 44));
   _preview.drawsBackground = YES;
   _preview.bezeled = NO;
   _preview.font = fwMonoFont(10);
   _preview.toolTip = @"Click for another pangram";
   [_preview addGestureRecognizer:[[NSClickGestureRecognizer alloc] initWithTarget:self action:@selector(onPreviewClick:)]];
   [v addSubview:_preview];

   [self setPangram];
   return self;
}

- (void)setPangram {
   static NSString* const pangrams[]{
      @"SPHINX OF BLACK QUARTZ,\nJUDGE MY VOW.",
      @"A QUART JAR OF OIL\nMIXED WITH ZINC OXIDE\nMAKES A VERY BRIGHT PAINT.",
      @"A WIZARD'S JOB IS TO\nVEX CHUMPS QUICKLY IN FOG.",
      @"AMAZINGLY FEW DISCOTHEQUES\nPROVIDE JUKEBOXES.",
      @"PACK MY BOX WITH\nFIVE DOZEN LIQUOR JUGS.",
      @"THE LAZY MAJOR WAS FIXING\nCUPID'S BROKEN QUIVER.",
      @"MY FAXED JOKE WON A PAGER\nIN THE CABLE TV QUIZ SHOW.",
      @"THE FIVE BOXING WIZARDS\nJUMP QUICKLY.",
      @"FEW BLACK TAXIS\nDRIVE UP MAJOR ROADS\nON QUIET HAZY NIGHTS.",
      @"WE PROMPTLY JUDGED\nANTIQUE IVORY BUCKLES\nFOR THE NEXT PRIZE.",
   };
   _preview.stringValue = pangrams[arc4random_uniform(10)];
}

- (void)onPreviewClick:(id)s { [self setPangram]; }

- (int)color:(BOOL)back {
   return Utils::StringtoInt(U((back ? _backEdit : _foreEdit).stringValue), 16);
}

- (BOOL)bold { return _bold.state == NSControlStateValueOn; }
- (BOOL)italics { return _italics.state == NSControlStateValueOn; }

// setOutputFontStyle
- (void)updatePreview {
   NSFont* f{ fwMonoFont(10) };
   NSFontManager* fm{ [NSFontManager sharedFontManager] };
   if (self.bold) f = [fm convertFont:f toHaveTrait:NSBoldFontMask];
   if (self.italics) f = [fm convertFont:f toHaveTrait:NSItalicFontMask];
   _preview.font = f;
   _preview.backgroundColor = colorFromBGR([self color:YES]);
   _preview.textColor = colorFromBGR([self color:NO]);
}

// setStyleDefColor
- (void)setColor:(int)color back:(BOOL)back setEdit:(BOOL)setEdit {
   _loading = YES;
   if (setEdit) (back ? _backEdit : _foreEdit).stringValue = [NSString stringWithFormat:@"%06X", color & 0xFFFFFF];
   (back ? _backWell : _foreWell).color = colorFromBGR(color);
   _loading = NO;
   [self updatePreview];
}

- (void)fill:(const StyleInfo&)style {
   _bold.state = style.bold ? NSControlStateValueOn : NSControlStateValueOff;
   _italics.state = style.italics ? NSControlStateValueOn : NSControlStateValueOff;

   [self setColor:style.backColor back:YES setEdit:YES];
   [self setColor:style.foreColor back:NO setEdit:YES];

   _clean = YES;
}

- (void)edited {
   _clean = NO;
   if (_onEdit) _onEdit();
}

- (void)controlTextDidChange:(NSNotification*)n {
   if (_loading) return;
   BOOL back{ n.object == _backEdit };
   [self setColor:[self color:back] back:back setEdit:NO];
   [self edited];
}

- (void)onWell:(NSColorWell*)well {
   if (_loading) return;
   BOOL back{ well == _backWell };
   [self setColor:bgrFromColor(well.color) back:back setEdit:YES];
   [self edited];
}

- (void)onFontStyle:(id)s {
   [self updatePreview];
   [self edited];
}

- (void)setEnabled:(BOOL)enabled {
   for (NSControl* c in @[ _backEdit, _foreEdit, _backWell, _foreWell, _bold, _italics ]) c.enabled = enabled;
}

- (void)deactivateWells {
   if (_backWell.isActive) [_backWell deactivate];
   if (_foreWell.isActive) [_foreWell deactivate];
}

@end
