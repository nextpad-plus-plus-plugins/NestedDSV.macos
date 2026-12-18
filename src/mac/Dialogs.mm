#import "Dialogs.hpp"

@implementation NDDialogBase

- (void)hide {
   [self.window orderOut:nil];
}

- (BOOL)isVisible {
   return self.window.isVisible;
}

@end

void hideAllDialogs() {
   for (NDDialogBase* d in @[ [NDConfigureDialog shared], [NDThemeDialog shared], [NDFoldStructDialog shared],
                              [NDFieldTypeDialog shared], [NDEximDialog shared], [NDDataExtractDialog shared],
                              [NDJumpToField shared], [NDPreferencesDialog shared], [NDAboutDialog shared] ])
      if (d.window.isVisible) [d hide];
}
