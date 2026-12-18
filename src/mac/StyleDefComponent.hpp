// StyleDefComponent - upstream Dialogs/StyleDefComponent.cpp: the "Style
// Definition" group shared by the Theme editor and Define Field Types.
// Colours are shown as upstream does: the hex of the Win32 COLORREF (BGR),
// next to a colour well that shows (and picks) the real colour.
#pragma once

#import <Cocoa/Cocoa.h>

#include "ConfigIO.hpp"

@interface NDStyleDef : NSObject <NSTextFieldDelegate>
// The user changed a value (upstream: cleanStyleDefs = FALSE).
@property(nonatomic, copy) void (^onEdit)(void);
@property(nonatomic) BOOL clean;
- (instancetype)initInView:(NSView*)view frame:(NSRect)frame title:(NSString*)title;
- (void)fill:(const StyleInfo&)style;   // fillStyleDefs
- (int)color:(BOOL)back;                // getStyleDefColor
- (BOOL)bold;
- (BOOL)italics;
- (void)setEnabled:(BOOL)enabled;
- (void)deactivateWells;
@end
