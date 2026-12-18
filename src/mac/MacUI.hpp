// MacUI - the small AppKit toolkit the panel and dialogs are built from
// (the Win32 dialog-resource controls of upstream, as native views).
#pragma once

#import <Cocoa/Cocoa.h>

#include "Common.hpp"

// ── Strings ────────────────────────────────────────────────────────────────
// Upstream UI text: Win32 mnemonics stripped ("&x" -> "x", "&&" -> "&"),
// "\r\n" -> "\n", tab runs (Win32 label wrapping) -> one space.
NSString* NS(const wstring& w);
NSString* NSRaw(const wstring& w);   // data text: only "\r\n" -> "\n"
NSString* NSU(const string& s);
wstring W(NSString* s);
string U(NSString* s);

// ── Colours (Win32 COLORREF = 0x00BBGGRR, as Scintilla and the INI files) ──
NSColor* colorFromBGR(int bgr);
int bgrFromColor(NSColor* c);

// ── Messages ───────────────────────────────────────────────────────────────
void fwAlert(NSString* title, NSString* text, NSAlertStyle style);
bool fwConfirm(NSString* title, NSString* text);   // Yes / No (default No)
void fwOpenURL(const wstring& url);
void fwRevealFolder(const string& path);
// bOpen, backupFolder -> path (false when cancelled)
bool fwFileDialog(bool bOpen, bool backupFolder, NSString* title, const string& backupDir, wstring& path);
// Win32 EM_SHOWBALLOONTIP: a transient popover pointing at the control.
void fwBalloon(NSView* anchor, NSString* title, NSString* text);

// ── Controls (small control size, flipped-coordinate frames) ───────────────
NSFont* fwFont();
NSFont* fwBoldFont();
NSFont* fwMonoFont(CGFloat size = 11);

NSTextField* fwLabel(NSView* parent, NSString* text, NSRect frame);
NSTextField* fwWrapLabel(NSView* parent, NSString* text, NSRect frame);
NSButton* fwButton(NSView* parent, NSString* title, NSRect frame, id target, SEL action);
NSButton* fwCheck(NSView* parent, NSString* title, NSRect frame, id target, SEL action);
NSButton* fwIconButton(NSView* parent, NSString* symbol, NSString* fallback, NSString* tip, NSRect frame, id target, SEL action);
NSPopUpButton* fwPopup(NSView* parent, NSRect frame, id target, SEL action);
NSTextField* fwEdit(NSView* parent, NSRect frame, id<NSTextFieldDelegate> delegate);
NSBox* fwGroup(NSView* parent, NSString* title, NSRect frame);
// Frame of button i of n laid out across [x, x+w], 8pt apart (small rounded
// push buttons draw their bezel ~2pt inside the frame).
NSRect fwStrip(CGFloat x, CGFloat y, CGFloat w, int n, int i);
// A scrolling, non-wrapping text view (multi-line edit controls).
NSTextView* fwTextArea(NSView* parent, NSRect frame, bool editable, NSFont* font, NSScrollView** scrollOut = nullptr);

void fwSetBold(NSButton* b, bool bold);
void fwSetLabel(NSTextField* f, NSString* s);

// Popup (combo box) helpers. CB_FINDSTRING: exact match first, then the
// first case-insensitive prefix match; -1 when none.
void fwPopupSetItems(NSPopUpButton* p, NSArray<NSString*>* items);
NSInteger fwPopupFind(NSPopUpButton* p, NSString* s);
void fwPopupSelect(NSPopUpButton* p, NSInteger index);   // -1 = no selection
NSString* fwPopupText(NSPopUpButton* p);                 // "" when none

// An input filter for an edit control (upstream's subclassed WM_CHAR /
// WM_PASTE procs): rejected text beeps and shows a balloon on the field.
@interface NDInputFilter : NSFormatter
@property(nonatomic, copy) BOOL (^accepts)(NSString* whole);
@property(nonatomic, copy) NSString* balloonTitle;
@property(nonatomic, copy) NSString* balloonText;
@property(nonatomic, weak) NSView* anchor;
+ (instancetype)filterFor:(NSTextField*)field title:(NSString*)title text:(NSString*)text accepts:(BOOL (^)(NSString* whole))accepts;
@end

// ── Windows ────────────────────────────────────────────────────────────────
@interface NDFlippedView : NSView
@end

// A modeless dialog window (upstream StaticDialog): titled + closable panel
// that stays above the editor while the app is active.
NSPanel* fwMakeDialog(NSString* title, NSSize size, id<NSWindowDelegate> delegate);
void fwShowDialog(NSPanel* panel);

// ── List box (LB_*) ────────────────────────────────────────────────────────
@interface NDListBox : NSScrollView <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, copy) void (^onSelect)(NSInteger index);
@property(nonatomic, copy) void (^onScroll)(void);
@property(nonatomic, readonly) NSTableView* table;
@property(nonatomic) BOOL enabled;
// Optional extra columns drawn right of the text (Theme editor swatches).
@property(nonatomic, copy) void (^drawAccessory)(NSInteger row, NSRect cell);
@property(nonatomic) CGFloat accessoryWidth;
- (instancetype)initWithFrame:(NSRect)frame parent:(NSView*)parent;
- (void)setItems:(NSArray<NSString*>*)items;
- (NSInteger)count;
- (NSInteger)selectedIndex;                  // -1 = none (LB_ERR)
- (void)selectIndex:(NSInteger)index;        // no onSelect callback (LB_SETCURSEL)
- (void)addItem:(NSString*)s;
- (void)insertItem:(NSString*)s atIndex:(NSInteger)i;
- (void)removeItemAtIndex:(NSInteger)i;
- (void)replaceItemAtIndex:(NSInteger)i with:(NSString*)s;
- (NSString*)itemAtIndex:(NSInteger)i;
- (NSInteger)findString:(NSString*)s;
- (NSInteger)topIndex;
- (void)reloadAccessories;
@end
