#import "MacUI.hpp"

#include "Host.hpp"

#include <cmath>

// ── Strings ────────────────────────────────────────────────────────────────

NSString* NS(const wstring& w) {
   wstring out;
   out.reserve(w.size());

   for (size_t i{}; i < w.size(); ++i) {
      wchar_t c{ w[i] };
      if (c == L'&') {
         if (i + 1 < w.size() && w[i + 1] == L'&') {
            out.push_back(L'&');
            ++i;
         }
         continue;
      }
      if (c == L'\r' && i + 1 < w.size() && w[i + 1] == L'\n') continue;
      if (c == L'\t') {
         while (i + 1 < w.size() && w[i + 1] == L'\t') ++i;
         out.push_back(L' ');
         continue;
      }
      out.push_back(c);
   }

   return NSU(Utils::WideToNarrow(out));
}

NSString* NSRaw(const wstring& w) {
   wstring out;
   out.reserve(w.size());
   for (size_t i{}; i < w.size(); ++i) {
      if (w[i] == L'\r' && i + 1 < w.size() && w[i + 1] == L'\n') continue;
      out.push_back(w[i]);
   }
   return NSU(Utils::WideToNarrow(out));
}

NSString* NSU(const string& s) { return [[NSString alloc] initWithBytes:s.data() length:s.size() encoding:NSUTF8StringEncoding] ?: @""; }

wstring W(NSString* s) { return Utils::NarrowToWide(U(s)); }

string U(NSString* s) {
   const char* c{ s.UTF8String };
   return c ? string{ c } : string{};
}

// ── Colours ────────────────────────────────────────────────────────────────

NSColor* colorFromBGR(int bgr) {
   return [NSColor colorWithSRGBRed:(bgr & 0xFF) / 255.0
                              green:((bgr >> 8) & 0xFF) / 255.0
                               blue:((bgr >> 16) & 0xFF) / 255.0
                              alpha:1.0];
}

int bgrFromColor(NSColor* c) {
   NSColor* s{ [c colorUsingColorSpace:NSColorSpace.sRGBColorSpace] };
   if (!s) return 0;
   long r{ lround(s.redComponent * 255.0) }, g{ lround(s.greenComponent * 255.0) }, b{ lround(s.blueComponent * 255.0) };
   auto clamp = [](long v) { return static_cast<int>(v < 0 ? 0 : (v > 255 ? 255 : v)); };
   return clamp(r) | (clamp(g) << 8) | (clamp(b) << 16);
}

// ── Messages ───────────────────────────────────────────────────────────────

static string oneLine(NSString* s) {
   string t{ U(s) };
   for (char& c : t)
      if (c == '\n' || c == '\r') c = ' ';
   return t;
}

void fwAlert(NSString* title, NSString* text, NSAlertStyle style) {
   if (selftestLog()) {
      logLine("[Alert] " + oneLine(title) + " | " + oneLine(text));
      return;
   }
   NSAlert* a{ [[NSAlert alloc] init] };
   a.messageText = title ?: @"";
   a.informativeText = text ?: @"";
   a.alertStyle = style;
   [a addButtonWithTitle:@"OK"];
   [a runModal];
}

bool fwConfirm(NSString* title, NSString* text) {
   if (selftestLog()) {
      logLine("[Confirm] " + oneLine(title) + " | " + oneLine(text) + " -> Yes");
      return true;
   }
   NSAlert* a{ [[NSAlert alloc] init] };
   a.messageText = title ?: @"";
   a.informativeText = text ?: @"";
   a.alertStyle = NSAlertStyleWarning;
   [a addButtonWithTitle:@"No"];    // default (MB_DEFBUTTON2)
   [a addButtonWithTitle:@"Yes"];
   a.buttons[0].keyEquivalent = @"\r";
   return [a runModal] == NSAlertSecondButtonReturn;
}

void fwOpenURL(const wstring& url) {
   NSString* s{ NSRaw(url) };
   if (selftestLog()) {
      logLine("[OpenURL] " + U(s));
      return;
   }
   if (NSURL* u{ [NSURL URLWithString:s] }) [[NSWorkspace sharedWorkspace] openURL:u];
}

void fwRevealFolder(const string& path) {
   if (selftestLog()) {
      logLine("[Reveal] " + path);
      return;
   }
   [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:NSU(path) isDirectory:YES]];
}

bool fwFileDialog(bool bOpen, bool backupFolder, NSString* title, const string& backupDir, wstring& path) {
   NSString* dir{ backupFolder ? NSU(backupDir)
                               : [NSSearchPathForDirectoriesInDomains(NSDesktopDirectory, NSUserDomainMask, YES) firstObject] };
   if (selftestLog()) {
      logLine(string("[FileDialog] ") + (bOpen ? "open " : "save ") + oneLine(title) + " in " + U(dir) + " -> cancelled");
      return false;
   }

   NSSavePanel* panel;
   if (bOpen) {
      NSOpenPanel* op{ [NSOpenPanel openPanel] };
      op.canChooseFiles = YES;
      op.canChooseDirectories = NO;
      op.allowsMultipleSelection = NO;
      panel = op;
   }
   else {
      panel = [NSSavePanel savePanel];
      panel.nameFieldStringValue = @"Untitled.ini";
      panel.allowsOtherFileTypes = YES;
   }
   panel.title = title ?: @"";
   panel.message = title ?: @"";
   if (dir) panel.directoryURL = [NSURL fileURLWithPath:dir isDirectory:YES];

   if ([panel runModal] != NSModalResponseOK || !panel.URL) return false;
   path = W(panel.URL.path);
   return true;
}

void fwBalloon(NSView* anchor, NSString* title, NSString* text) {
   NSBeep();
   if (!anchor.window || selftestLog()) {
      logLine("[Balloon] " + oneLine(title) + " | " + oneLine(text));
      return;
   }

   NSView* v{ [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 60)] };
   NSTextField* t{ [NSTextField labelWithString:title ?: @""] };
   t.font = [NSFont boldSystemFontOfSize:NSFont.smallSystemFontSize];
   NSTextField* m{ [NSTextField wrappingLabelWithString:text ?: @""] };
   m.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
   m.preferredMaxLayoutWidth = 276;
   NSSize ms{ [m sizeThatFits:NSMakeSize(276, 1000)] };
   CGFloat h{ 12 + 16 + 4 + ms.height + 12 };
   v.frame = NSMakeRect(0, 0, 300, h);
   t.frame = NSMakeRect(12, h - 12 - 16, 276, 16);
   m.frame = NSMakeRect(12, 12, 276, ms.height);
   [v addSubview:t];
   [v addSubview:m];

   NSViewController* vc{ [[NSViewController alloc] init] };
   vc.view = v;
   NSPopover* p{ [[NSPopover alloc] init] };
   p.contentViewController = vc;
   p.behavior = NSPopoverBehaviorTransient;
   [p showRelativeToRect:anchor.bounds ofView:anchor preferredEdge:NSRectEdgeMaxY];
}

// ── Controls ───────────────────────────────────────────────────────────────

NSFont* fwFont() { return [NSFont systemFontOfSize:NSFont.smallSystemFontSize]; }
NSFont* fwBoldFont() { return [NSFont boldSystemFontOfSize:NSFont.smallSystemFontSize]; }
NSFont* fwMonoFont(CGFloat size) {
   if (@available(macOS 10.15, *)) return [NSFont monospacedSystemFontOfSize:size weight:NSFontWeightRegular];
   return [NSFont userFixedPitchFontOfSize:size];
}

NSTextField* fwLabel(NSView* parent, NSString* text, NSRect frame) {
   NSTextField* f{ [NSTextField labelWithString:text ?: @""] };
   f.font = fwFont();
   f.frame = frame;
   f.lineBreakMode = NSLineBreakByTruncatingTail;
   [parent addSubview:f];
   return f;
}

NSTextField* fwWrapLabel(NSView* parent, NSString* text, NSRect frame) {
   NSTextField* f{ [NSTextField wrappingLabelWithString:text ?: @""] };
   f.font = fwFont();
   f.frame = frame;
   f.preferredMaxLayoutWidth = frame.size.width;
   [parent addSubview:f];
   return f;
}

NSButton* fwButton(NSView* parent, NSString* title, NSRect frame, id target, SEL action) {
   NSButton* b{ [NSButton buttonWithTitle:title ?: @"" target:target action:action] };
   b.controlSize = NSControlSizeSmall;
   b.font = fwFont();
   b.bezelStyle = NSBezelStyleRounded;
   b.frame = frame;
   [parent addSubview:b];
   return b;
}

NSButton* fwCheck(NSView* parent, NSString* title, NSRect frame, id target, SEL action) {
   NSButton* b{ [NSButton checkboxWithTitle:title ?: @"" target:target action:action] };
   b.controlSize = NSControlSizeSmall;
   b.font = fwFont();
   b.frame = frame;
   [parent addSubview:b];
   return b;
}

NSButton* fwIconButton(NSView* parent, NSString* symbol, NSString* fallback, NSString* tip, NSRect frame, id target, SEL action) {
   NSImage* img{ nil };
   if (@available(macOS 11.0, *)) img = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tip];

   NSButton* b;
   if (img) {
      b = [NSButton buttonWithImage:img target:target action:action];
      b.imagePosition = NSImageOnly;
      b.bordered = NO;
      if (@available(macOS 11.0, *)) {
         b.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightRegular];
      }
      b.contentTintColor = NSColor.controlAccentColor;
   }
   else {
      b = [NSButton buttonWithTitle:fallback ?: @"?" target:target action:action];
      b.controlSize = NSControlSizeSmall;
      b.font = fwFont();
      b.bezelStyle = NSBezelStyleRounded;
   }
   b.toolTip = tip;
   b.frame = frame;
   [parent addSubview:b];
   return b;
}

NSPopUpButton* fwPopup(NSView* parent, NSRect frame, id target, SEL action) {
   NSPopUpButton* p{ [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO] };
   p.controlSize = NSControlSizeSmall;
   p.font = fwFont();
   p.target = target;
   p.action = action;
   [parent addSubview:p];
   return p;
}

NSTextField* fwEdit(NSView* parent, NSRect frame, id<NSTextFieldDelegate> delegate) {
   NSTextField* f{ [[NSTextField alloc] initWithFrame:frame] };
   f.controlSize = NSControlSizeSmall;
   f.font = fwFont();
   f.delegate = delegate;
   f.usesSingleLineMode = YES;
   f.cell.scrollable = YES;
   f.cell.wraps = NO;
   [parent addSubview:f];
   return f;
}

NSBox* fwGroup(NSView* parent, NSString* title, NSRect frame) {
   NSBox* b{ [[NSBox alloc] initWithFrame:frame] };
   b.title = title ?: @"";
   b.titleFont = fwBoldFont();
   b.titlePosition = title.length ? NSAtTop : NSNoTitle;
   b.boxType = NSBoxPrimary;
   [parent addSubview:b positioned:NSWindowBelow relativeTo:nil];
   return b;
}

NSRect fwStrip(CGFloat x, CGFloat y, CGFloat w, int n, int i) {
   const CGFloat gap{ 8 }, vis{ (w - (n - 1) * gap) / n };
   return NSMakeRect(x - 2 + i * (vis + gap), y, vis + 4, 24);
}

NSTextView* fwTextArea(NSView* parent, NSRect frame, bool editable, NSFont* font, NSScrollView** scrollOut) {
   NSScrollView* sv{ [[NSScrollView alloc] initWithFrame:frame] };
   sv.hasVerticalScroller = YES;
   sv.hasHorizontalScroller = YES;
   sv.autohidesScrollers = YES;
   sv.borderType = NSBezelBorder;

   NSTextView* tv{ [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)] };
   tv.editable = editable;
   tv.selectable = YES;
   tv.richText = NO;
   tv.font = font ?: fwFont();
   tv.allowsUndo = editable;
   tv.automaticQuoteSubstitutionEnabled = NO;
   tv.automaticDashSubstitutionEnabled = NO;
   tv.automaticTextReplacementEnabled = NO;
   tv.automaticSpellingCorrectionEnabled = NO;
   tv.continuousSpellCheckingEnabled = NO;
   tv.smartInsertDeleteEnabled = NO;
   tv.horizontallyResizable = YES;
   tv.verticallyResizable = YES;
   tv.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
   tv.textContainer.widthTracksTextView = NO;
   tv.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
   tv.textContainerInset = NSMakeSize(2, 3);
   sv.documentView = tv;

   [parent addSubview:sv];
   if (scrollOut) *scrollOut = sv;
   return tv;
}

void fwSetBold(NSButton* b, bool bold) { b.font = bold ? fwBoldFont() : fwFont(); }

void fwSetLabel(NSTextField* f, NSString* s) { f.stringValue = s ?: @""; }

void fwPopupSetItems(NSPopUpButton* p, NSArray<NSString*>* items) {
   [p removeAllItems];
   // addItemsWithTitles drops duplicates; add one by one to keep indices.
   for (NSString* s in items) {
      [p addItemWithTitle:@""];
      p.lastItem.title = s;
   }
}

NSInteger fwPopupFind(NSPopUpButton* p, NSString* s) {
   if (!s) return -1;
   NSArray<NSMenuItem*>* items{ p.itemArray };
   for (NSUInteger i{}; i < items.count; ++i)
      if ([items[i].title isEqualToString:s]) return static_cast<NSInteger>(i);
   if (!s.length) return -1;
   for (NSUInteger i{}; i < items.count; ++i)
      if ([items[i].title rangeOfString:s options:NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound)
         return static_cast<NSInteger>(i);
   return -1;
}

void fwPopupSelect(NSPopUpButton* p, NSInteger index) {
   if (index < 0 || index >= p.numberOfItems) [p selectItem:nil];
   else [p selectItemAtIndex:index];
}

NSString* fwPopupText(NSPopUpButton* p) { return p.selectedItem ? p.selectedItem.title : @""; }

// ── Input filter ───────────────────────────────────────────────────────────

@implementation NDInputFilter

+ (instancetype)filterFor:(NSTextField*)field title:(NSString*)title text:(NSString*)text accepts:(BOOL (^)(NSString* whole))accepts {
   NDInputFilter* f{ [[NDInputFilter alloc] init] };
   f.accepts = accepts;
   f.balloonTitle = title;
   f.balloonText = text;
   f.anchor = field;
   field.formatter = f;
   return f;
}

- (NSString*)stringForObjectValue:(id)obj { return [obj isKindOfClass:[NSString class]] ? obj : [obj description]; }

- (BOOL)getObjectValue:(id*)obj forString:(NSString*)string errorDescription:(NSString**)error {
   if (obj) *obj = string;
   return YES;
}

- (BOOL)isPartialStringValid:(NSString*)partial newEditingString:(NSString**)newString errorDescription:(NSString**)error {
   if (!_accepts || _accepts(partial)) return YES;
   NSView* anchor{ _anchor };
   NSString *t{ _balloonTitle }, *m{ _balloonText };
   dispatch_async(dispatch_get_main_queue(), ^{ fwBalloon(anchor, t, m); });
   return NO;
}

@end

// ── Windows ────────────────────────────────────────────────────────────────

@implementation NDFlippedView
- (BOOL)isFlipped { return YES; }
@end

@interface NDDialogPanel : NSPanel
@end

@implementation NDDialogPanel
// Esc = IDCANCEL: close through the delegate (which may prompt to discard).
- (void)cancelOperation:(id)sender { [self performClose:sender]; }
@end

NSPanel* fwMakeDialog(NSString* title, NSSize size, id<NSWindowDelegate> delegate) {
   NDDialogPanel* p{ [[NDDialogPanel alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                                       styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                         backing:NSBackingStoreBuffered
                                                           defer:YES] };
   p.title = title ?: @"";
   p.releasedWhenClosed = NO;
   p.floatingPanel = YES;
   p.hidesOnDeactivate = YES;
   p.becomesKeyOnlyIfNeeded = NO;
   p.delegate = delegate;
   p.contentView = [[NDFlippedView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
   [p center];
   return p;
}

void fwShowDialog(NSPanel* panel) {
   if (!panel.isVisible) [panel center];
   [panel makeKeyAndOrderFront:nil];
}

// ── NDListBox ──────────────────────────────────────────────────────────────

@interface NDAccessoryView : NSView
@property(nonatomic) NSInteger row;
@property(nonatomic, weak) NDListBox* owner;
@end

@implementation NDListBox {
   NSTableView* _table;
   NSMutableArray<NSString*>* _items;
   BOOL _suppress;
}

- (instancetype)initWithFrame:(NSRect)frame parent:(NSView*)parent {
   if ((self = [super initWithFrame:frame])) {
      _items = [NSMutableArray array];
      _enabled = YES;
      self.hasVerticalScroller = YES;
      self.autohidesScrollers = YES;
      self.borderType = NSBezelBorder;

      _table = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)];
      NSTableColumn* col{ [[NSTableColumn alloc] initWithIdentifier:@"c"] };
      col.resizingMask = NSTableColumnAutoresizingMask;
      [_table addTableColumn:col];
      _table.headerView = nil;
      _table.rowHeight = 17;
      _table.intercellSpacing = NSMakeSize(0, 0);
      _table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
      _table.allowsEmptySelection = YES;
      _table.allowsMultipleSelection = NO;
      _table.focusRingType = NSFocusRingTypeDefault;
      if (@available(macOS 11.0, *)) _table.style = NSTableViewStylePlain;
      _table.dataSource = self;
      _table.delegate = self;
      self.documentView = _table;
      [col setWidth:frame.size.width - 4];
      [parent addSubview:self];
   }
   return self;
}

- (NSTableView*)table { return _table; }

- (void)setEnabled:(BOOL)enabled {
   _enabled = enabled;
   _table.enabled = enabled;
   _table.alphaValue = enabled ? 1.0 : 0.55;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView*)tv { return static_cast<NSInteger>(_items.count); }

- (NSView*)tableView:(NSTableView*)tv viewForTableColumn:(NSTableColumn*)col row:(NSInteger)row {
   NSTableCellView* cell{ [tv makeViewWithIdentifier:@"cell" owner:self] };
   if (!cell) {
      cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, col.width, 17)];
      cell.identifier = @"cell";
      NSTextField* t{ [NSTextField labelWithString:@""] };
      t.font = fwFont();
      t.lineBreakMode = NSLineBreakByTruncatingTail;
      t.translatesAutoresizingMaskIntoConstraints = YES;
      t.autoresizingMask = NSViewWidthSizable;
      t.frame = NSMakeRect(4, 1, col.width - 8 - _accessoryWidth, 15);
      [cell addSubview:t];
      cell.textField = t;

      if (_accessoryWidth > 0) {
         NDAccessoryView* a{ [[NDAccessoryView alloc] initWithFrame:NSMakeRect(col.width - _accessoryWidth, 0, _accessoryWidth, 17)] };
         a.autoresizingMask = NSViewMinXMargin;
         a.owner = self;
         a.identifier = @"accessory";
         [cell addSubview:a];
      }
   }
   cell.textField.stringValue = _items[static_cast<NSUInteger>(row)];
   for (NSView* v in cell.subviews) {
      if ([v isKindOfClass:[NDAccessoryView class]]) {
         ((NDAccessoryView*)v).row = row;
         [v setNeedsDisplay:YES];
      }
   }
   return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification*)n {
   if (_suppress) return;
   if (_onSelect) _onSelect(_table.selectedRow);
}

- (BOOL)tableView:(NSTableView*)tv shouldSelectRow:(NSInteger)row { return _enabled; }

- (void)setItems:(NSArray<NSString*>*)items {
   _suppress = YES;
   [_items setArray:items];
   [_table reloadData];
   [_table deselectAll:nil];
   _suppress = NO;
}

- (NSInteger)count { return static_cast<NSInteger>(_items.count); }

- (NSInteger)selectedIndex { return _table.selectedRow; }

- (void)selectIndex:(NSInteger)index {
   _suppress = YES;
   if (index < 0 || index >= static_cast<NSInteger>(_items.count)) [_table deselectAll:nil];
   else {
      [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:static_cast<NSUInteger>(index)] byExtendingSelection:NO];
      [_table scrollRowToVisible:index];
   }
   _suppress = NO;
}

- (void)addItem:(NSString*)s {
   _suppress = YES;
   NSInteger sel{ _table.selectedRow };
   [_items addObject:s ?: @""];
   [_table reloadData];
   [self selectIndex:sel];
   _suppress = NO;
}

- (void)insertItem:(NSString*)s atIndex:(NSInteger)i {
   _suppress = YES;
   if (i < 0) i = 0;
   if (i > static_cast<NSInteger>(_items.count)) i = static_cast<NSInteger>(_items.count);
   [_items insertObject:s ?: @"" atIndex:static_cast<NSUInteger>(i)];
   [_table reloadData];
   [_table deselectAll:nil];
   _suppress = NO;
}

- (void)removeItemAtIndex:(NSInteger)i {
   if (i < 0 || i >= static_cast<NSInteger>(_items.count)) return;
   _suppress = YES;
   [_items removeObjectAtIndex:static_cast<NSUInteger>(i)];
   [_table reloadData];
   [_table deselectAll:nil];
   _suppress = NO;
}

- (void)replaceItemAtIndex:(NSInteger)i with:(NSString*)s {
   if (i < 0 || i >= static_cast<NSInteger>(_items.count)) return;
   _suppress = YES;
   NSInteger sel{ _table.selectedRow };
   _items[static_cast<NSUInteger>(i)] = s ?: @"";
   [_table reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:static_cast<NSUInteger>(i)]
                     columnIndexes:[NSIndexSet indexSetWithIndex:0]];
   [self selectIndex:sel];
   _suppress = NO;
}

- (NSString*)itemAtIndex:(NSInteger)i {
   if (i < 0 || i >= static_cast<NSInteger>(_items.count)) return @"";
   return _items[static_cast<NSUInteger>(i)];
}

- (NSInteger)findString:(NSString*)s {
   if (!s) return -1;
   for (NSUInteger i{}; i < _items.count; ++i)
      if ([_items[i] isEqualToString:s]) return static_cast<NSInteger>(i);
   if (!s.length) return -1;
   for (NSUInteger i{}; i < _items.count; ++i)
      if ([_items[i] rangeOfString:s options:NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound)
         return static_cast<NSInteger>(i);
   return -1;
}

- (NSInteger)topIndex {
   NSRange r{ [_table rowsInRect:self.contentView.documentVisibleRect] };
   return static_cast<NSInteger>(r.location);
}

- (void)reloadAccessories {
   [_table enumerateAvailableRowViewsUsingBlock:^(NSTableRowView* rowView, NSInteger row) {
      for (NSView* cell in rowView.subviews)
         for (NSView* v in cell.subviews)
            if ([v isKindOfClass:[NDAccessoryView class]]) [v setNeedsDisplay:YES];
   }];
}

@end

@implementation NDAccessoryView
- (void)drawRect:(NSRect)dirty {
   NDListBox* o{ self.owner };
   if (o.drawAccessory) o.drawAccessory(self.row, self.bounds);
}
@end
