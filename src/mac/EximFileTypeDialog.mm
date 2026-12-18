// EximFileTypeDialog - upstream Dialogs/EximFileTypeDialog.cpp: the
// Extract / Append text window shared by the three editors.
#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "Host.hpp"
#include "Strings.hpp"

#include <filesystem>

static const wchar_t* const APPEND_TITLE[]{ EXIM_APPEND_FT_TITLE, EXIM_APPEND_THEME_TITLE, EXIM_APPEND_FOLD_TITLE };
static const wchar_t* const EXTRACT_TITLE[]{ EXIM_EXTRACT_FT_TITLE, EXIM_EXTRACT_THEME_TITLE, EXIM_EXTRACT_FOLD_TITLE };
static const wchar_t* const EDIT_LABEL[]{ EXIM_EDIT_FT_LABEL, EXIM_EDIT_THEME_LABEL, EXIM_EDIT_FOLD_LABEL };
static const wchar_t* const APPEND_BTN[]{ EXIM_APPEND_FT_BTN, EXIM_APPEND_THEME_BTN, EXIM_APPEND_FOLD_BTN };

@implementation NDEximDialog {
   NSTextField* _editLabel;
   NSTextView* _edit;
   NSButton* _load;
   NSButton* _save;
   NSButton* _append;
   NSButton* _close;
   NDEximMode _mode;
   BOOL _extract;
   std::function<void(const wstring&)> _onAppend;
}

+ (instancetype)shared {
   static NDEximDialog* d{ [[NDEximDialog alloc] init] };
   return d;
}

- (void)build {
   const CGFloat W{ 980 }, H{ 520 };
   self.window = fwMakeDialog(@"", NSMakeSize(W, H), self);
   NSView* v{ self.window.contentView };

   _editLabel = fwLabel(v, @"", NSMakeRect(14, 12, W - 60, 16));
   fwIconButton(v, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), NSMakeRect(W - 34, 10, 20, 20), self, @selector(onInfo:));
   _edit = fwTextArea(v, NSMakeRect(14, 34, W - 28, H - 34 - 54), true, fwMonoFont(12));

   _load = fwButton(v, NS(EXIM_LOAD_FILE_BTN), NSMakeRect(190, H - 40, 160, 24), self, @selector(onLoad:));
   _save = fwButton(v, NS(EXIM_SAVE_FILE_BTN), NSMakeRect(190, H - 40, 160, 24), self, @selector(onSave:));
   _append = fwButton(v, @"", NSMakeRect(W / 2 - 90, H - 40, 180, 24), self, @selector(onAppend:));
   _close = fwButton(v, NS(EXIM_CLOSE_BTN), NSMakeRect(W - 350, H - 40, 160, 24), self, @selector(onClose:));
}

- (void)showMode:(NDEximMode)mode extract:(BOOL)extract data:(const wstring&)data
        onAppend:(std::function<void(const wstring&)>)onAppend {
   if (!self.window) [self build];

   _mode = mode;
   _extract = extract;
   _onAppend = onAppend;

   self.window.title = NS(extract ? EXTRACT_TITLE[mode] : APPEND_TITLE[mode]);
   _editLabel.stringValue = NS(EDIT_LABEL[mode]);
   _edit.string = NSRaw(data);
   _save.hidden = !extract;
   _load.hidden = extract;
   _append.hidden = extract;
   _append.title = NS(APPEND_BTN[mode]);
   _close.title = NS(extract ? EXIM_CLOSE_BTN : EXIM_CANCEL_BTN);

   fwShowDialog(self.window);
   [self.window makeFirstResponder:_edit];
}

- (wstring)text {
   // The INI APIs and the Windows tools behind the shared format expect CRLF.
   wstring t{ W(_edit.string) }, out;
   for (size_t i{}; i < t.size(); ++i) {
      if (t[i] == L'\n' && (i == 0 || t[i - 1] != L'\r')) out += L"\r\n";
      else out.push_back(t[i]);
   }
   return out;
}

- (void)onInfo:(id)s { fwOpenURL(_extract ? CONFIG_EXTRACT_INFO_README : CONFIG_APPEND_INFO_README); }

- (void)onLoad:(id)s {
   wstring file{};
   if (config().queryConfigFileName(true, false, file)) {
      if (config().fixIfNotUTF8File(file)) _edit.string = NSRaw(Utils::NarrowToWide(config().readConfigFile(file)));
   }
}

- (void)onSave:(id)s {
   wstring file{};
   if (config().queryConfigFileName(false, false, file)) config().saveConfigFile([self text], file);
}

- (void)onAppend:(id)s {
   wstring tmpFile{};
   if (config().getBackupTempFileName(tmpFile) < 0) return;
   config().saveConfigFile([self text], tmpFile);
   [self hide];
   if (_onAppend) _onAppend(tmpFile);
   std::error_code ec;
   std::filesystem::remove(std::filesystem::u8path(Utils::WideToNarrow(tmpFile)), ec);
}

- (void)onClose:(id)s { [self hide]; }

@end
