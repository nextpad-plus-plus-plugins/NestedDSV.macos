// Dialogs - the upstream StaticDialog classes as AppKit windows.
#pragma once

#import <Cocoa/Cocoa.h>

#include "ConfigModels.hpp"
#include "VizEngine.hpp"

#include <functional>

// Every modeless dialog (upstream hides them all when the panel closes).
void hideAllDialogs();

@interface NDDialogBase : NSObject <NSWindowDelegate, NSTextFieldDelegate>
@property(nonatomic, strong) NSPanel* window;
- (void)hide;
- (BOOL)isVisible;
@end

// File Type Metadata Editor (ConfigureDialog)
@interface NDConfigureDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end

// Viewer Theme Editor (ThemeDialog)
@interface NDThemeDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end

// Fold Structures Editor (FoldStructDialog)
@interface NDFoldStructDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end

// Define Field Types (FieldTypeDialog)
@interface NDFieldTypeDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end

// Extract / Append configuration text (EximFileTypeDialog)
typedef NS_ENUM(NSInteger, NDEximMode) { NDEximFileTypes, NDEximThemes, NDEximFolds };
@interface NDEximDialog : NDDialogBase
+ (instancetype)shared;
// extract: show `data` read-only-ish with "Save to a File"; append: an empty
// editor whose text is handed to `onAppend` as a temporary INI file path.
- (void)showMode:(NDEximMode)mode extract:(BOOL)extract data:(const wstring&)data
        onAppend:(std::function<void(const wstring&)>)onAppend;
@end

// Data Extraction (DataExtractDialog)
@interface NDDataExtractDialog : NDDialogBase
+ (instancetype)shared;
- (void)showForFileType:(const string&)fileType records:(const vector<VizEngine::RecordInfo>&)records;
- (void)selfTestRunTemplate:(const string&)name;   // SelfTest: load a template and extract
@end

// Jump to Field (JumpToField)
@interface NDJumpToField : NDDialogBase
+ (instancetype)shared;
- (void)showForFileType:(const string&)fileType record:(int)recordIndex field:(int)fieldIndex labels:(const vector<wstring>&)labels;
@end

// Preferences (PreferencesDialog)
@interface NDPreferencesDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end

// About (AboutDialog)
@interface NDAboutDialog : NDDialogBase
+ (instancetype)shared;
- (void)show;
@end
