#import "NestedDSVPanel.hpp"

#import "Dialogs.hpp"
#import "MacUI.hpp"
#include "PluginDefinition.hpp"
#include "Strings.hpp"

#include <algorithm>
#include <filesystem>

namespace fs = std::filesystem;

// ── Samples (upstream Resources/SamplesMenuDefs.h) ─────────────────────────
struct SampleFileInfo {
   const char* display_name;
   const char* file_name;
   const char* file_type;
};

static const SampleFileInfo gSampleFiles[] = {
   { "Apollo Missions (Pipe)", "ApolloMissions-pipe.dsv", "FT001_APOLLO_MISSIONS_-_CREWED_(PIPE)" },
   { "Apollo Missions (Caret)", "ApolloMissions-caret.dsv", "FT002_APOLLO_MISSIONS_-_CREWED_(CARET)" },
   { "Planets and Moons Sampler (Pipe)", "PlanetsMoons-pipe.dsv", "FT003_PLANETS_&_MOONS_(PIPE)" },
   { "Planets and Moons Sampler (Unit Separator)", "PlanetsMoons-us.dsv", "FT004_PLANETS_&_MOONS_(US)" },
   { "Geological Regions Sampler (Comma)", "GeoRegions-comma.dsv", "FT005_GEOLOGICAL_REGIONS_(COMMA)" },
   { "Geological Regions Sampler (Double Colons)", "GeoRegions-dcolon.dsv", "FT006_GEOLOGICAL_REGIONS_(2_COLONS)" },
   { "Linnaeus Taxonomy Sampler (Pipe)", "Linaeus-pipe.dsv", "FT007_LINNAEUS_TAXONOMY_(PIPE)" },
   { "Linnaeus Taxonomy Sampler (Tilde)", "Linaeus-tilde.dsv", "FT008_LINNAEUS_TAXONOMY_(TILDE)" },
};
constexpr size_t kSampleCount{ sizeof(gSampleFiles) / sizeof(gSampleFiles[0]) };

static string samplePath(size_t i) {
   return (fs::u8path(pluginHomeDir()) / "Samples" / gSampleFiles[i].file_name).u8string();
}

// ═══════════════════════════════════════════════════════════════════════════
// NDPanelView - the panel's controls (upstream IDD_VISUALIZER_DOCKPANEL)
// ═══════════════════════════════════════════════════════════════════════════

@interface NDPanelView : NDFlippedView
@property NSTextField* fileTypeLabel;
@property NSButton* infoBtn;
@property NSButton* samplesBtn;
@property NSButton* fileConfigBtn;
@property NSPopUpButton* fileTypes;
@property NSTextField* themeLabel;
@property NSButton* themeConfigBtn;
@property NSPopUpButton* themes;
@property NSButton* clearBtn;
@property NSButton* closeBtn;
@property NSButton* prefsBtn;
@property NSButton* adft;
@property NSButton* defaultBack;
@property NSButton* showCalltip;
@property NSTextField* fieldLabel;
@property NSTextView* fieldInfo;
@property NSScrollView* fieldInfoScroll;
@property NSButton* hopLeft;
@property NSButton* jumpBtn;
@property NSButton* hopRight;
@property NSButton* fieldCopyBtn;
@property NSButton* pasteBtn;
@property NSButton* extractBtn;
@property NSBox* foldGroup;
@property NSButton* foldInfoBtn;
@property NSButton* foldApply;
@property NSButton* foldRemove;
@property NSButton* foldDefine;
@property NSButton* foldFold;
@property NSButton* foldToggle;
@property NSButton* foldUnfold;
@property NSButton* iniFilesBtn;
@property NSButton* aboutBtn;
@end

// Height of the laid-out controls (rows are fixed height; only widths stretch).
static const CGFloat kPanelContentHeight{ 632 };

@implementation NDPanelView

- (instancetype)initWithFrame:(NSRect)frame {
   if ((self = [super initWithFrame:frame])) [self build];
   return self;
}

- (void)build {
   NSRect z{ NSZeroRect };

   _fileTypeLabel = fwLabel(self, NS(VIZ_PANEL_FILETYPE_LABEL), z);
   _infoBtn = fwIconButton(self, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), z, self, @selector(onInfo:));
   _samplesBtn = fwIconButton(self, @"doc.on.doc", @"S", NS(VIZ_PANEL_FILE_SAMPLES_TIP), z, self, @selector(onSamples:));
   _fileConfigBtn = fwIconButton(self, @"tablecells", @"F", NS(VIZ_PANEL_FILE_CONFIG_TIP), z, self, @selector(onFileConfig:));
   _fileTypes = fwPopup(self, z, self, @selector(onFileType:));

   _themeLabel = fwLabel(self, NS(VIZ_PANEL_THEME_LABEL), z);
   _themeConfigBtn = fwIconButton(self, @"paintpalette", @"T", NS(VIZ_PANEL_THEME_CONFIG_TIP), z, self, @selector(onThemeConfig:));
   _themes = fwPopup(self, z, self, @selector(onTheme:));

   _clearBtn = fwButton(self, NS(VIZ_PANEL_CLEAR_BUTTON), z, self, @selector(onClear:));
   _clearBtn.toolTip = NS(VIZ_PANEL_CLEAR_BTN_TIP);
   _closeBtn = fwButton(self, NS(VIZ_PANEL_CLOSE), z, self, @selector(onClose:));
   _prefsBtn = fwButton(self, NS(VIZ_PANEL_PREFERENCES), z, self, @selector(onPrefs:));

   _adft = fwCheck(self, NS(VIZ_PANEL_AUTO_DETECT_FT), z, self, @selector(onADFT:));
   _defaultBack = fwCheck(self, NS(VIZPANEL_DEFAULT_BACKGROUND), z, self, @selector(onDefaultBack:));
   _showCalltip = fwCheck(self, NS(VIZPANEL_SHOW_CALLTIP), z, self, @selector(onCalltip:));

   _fieldLabel = fwLabel(self, NS(VIZ_PANEL_FIELD_LABEL), z);
   NSFont* mono{ fwMonoFont(11) };
   _fieldLabel.attributedStringValue = [[NSAttributedString alloc]
      initWithString:NS(VIZ_PANEL_FIELD_LABEL)
          attributes:@{ NSFontAttributeName : [[NSFontManager sharedFontManager] convertFont:mono toHaveTrait:NSBoldFontMask],
                        NSUnderlineStyleAttributeName : @(NSUnderlineStyleSingle),
                        NSForegroundColorAttributeName : NSColor.labelColor }];
   NSScrollView* sv{ nil };
   _fieldInfo = fwTextArea(self, z, false, mono, &sv);
   _fieldInfoScroll = sv;

   _hopLeft = fwButton(self, @"<", z, self, @selector(onHopLeft:));
   _hopLeft.toolTip = NS(VIZ_PANEL_FIELD_LEFT_TIP);
   _jumpBtn = fwButton(self, NS(VIZ_PANEL_JUMP_FIELD_BTN), z, self, @selector(onJump:));
   _hopRight = fwButton(self, @">", z, self, @selector(onHopRight:));

   _fieldCopyBtn = fwButton(self, NS(VIZ_PANEL_FIELD_COPY_BTN), z, self, @selector(onCopy:));
   _fieldCopyBtn.toolTip = NS(VIZ_PANEL_FIELD_COPY_TIP);
   _pasteBtn = fwButton(self, NS(VIZ_PANEL_FIELD_PASTE_BTN), z, self, @selector(onPaste:));
   _pasteBtn.toolTip = NS(VIZ_PANEL_FIELD_PASTE_TIP);

   _extractBtn = fwButton(self, NS(VIZ_PANEL_EXTRACT_DATA_BTN), z, self, @selector(onExtract:));

   _foldGroup = fwGroup(self, NS(VIZPANEL_FOLD_GROUP_BOX), z);
   _foldInfoBtn = fwIconButton(self, @"info.circle", @"i", NS(VIZ_PANEL_INFO_TIP), z, self, @selector(onFoldInfo:));
   _foldApply = fwButton(self, NS(VIZPANEL_FOLD_APPLY_BTN), z, self, @selector(onFoldApply:));
   _foldRemove = fwButton(self, NS(VIZPANEL_FOLD_REMOVE_BTN), z, self, @selector(onFoldRemove:));
   _foldDefine = fwButton(self, NS(VIZPANEL_FOLD_DEFINE_BTN), z, self, @selector(onFoldDefine:));
   _foldFold = fwButton(self, NS(VIZPANEL_FOLD_FOLD_BTN), z, self, @selector(onFoldFold:));
   _foldToggle = fwButton(self, NS(VIZPANEL_FOLD_TOGGLE_BTN), z, self, @selector(onFoldToggle:));
   _foldUnfold = fwButton(self, NS(VIZPANEL_FOLD_UNFOLD_BTN), z, self, @selector(onFoldUnfold:));

   _iniFilesBtn = fwIconButton(self, @"doc.text.magnifyingglass", @"…",
      NS(wstring(VIZ_PANEL_FILE_INFO_TITLE) + L"\n" + VIZ_PANEL_FILE_INFO_TIP), z, self, @selector(onIniFiles:));
   _aboutBtn = fwIconButton(self, @"questionmark.circle", @"?", NS(ABOUT_DIALOG_TITLE), z, self, @selector(onAbout:));
}

// Upstream's dialog is laid out top to bottom at a fixed width; here every
// row stretches with the panel width.
- (void)layout {
   [super layout];

   const CGFloat W{ NSWidth(self.bounds) }, m{ 10 }, w{ MAX(W - 2 * m, 200) };
   const CGFloat bh{ 24 }, ch{ 18 }, ph{ 22 }, lh{ 16 };
   CGFloat y{ 10 };

   _fileTypeLabel.frame = NSMakeRect(m, y + 2, w - 72, lh);
   _fileConfigBtn.frame = NSMakeRect(m + w - 20, y, 20, 20);
   _samplesBtn.frame = NSMakeRect(m + w - 44, y, 20, 20);
   _infoBtn.frame = NSMakeRect(m + w - 68, y, 20, 20);
   y += 22;
   _fileTypes.frame = NSMakeRect(m - 2, y, w + 4, ph);
   y += ph + 12;

   _themeLabel.frame = NSMakeRect(m, y + 2, w - 24, lh);
   _themeConfigBtn.frame = NSMakeRect(m + w - 20, y, 20, 20);
   y += 22;
   _themes.frame = NSMakeRect(m - 2, y, w + 4, ph);
   y += ph + 12;

   _clearBtn.frame = fwStrip(m, y, w, 3, 0);
   _closeBtn.frame = fwStrip(m, y, w, 3, 1);
   _prefsBtn.frame = fwStrip(m, y, w, 3, 2);
   y += bh + 10;

   const CGFloat half{ (w - 8) / 2 };
   _adft.frame = NSMakeRect(m, y, w, ch);
   y += ch + 4;
   _defaultBack.frame = NSMakeRect(m, y, half, ch);
   _showCalltip.frame = NSMakeRect(m + half + 8, y, half, ch);
   y += ch + 14;

   _fieldLabel.frame = NSMakeRect(m, y, w, lh + 2);
   y += lh + 6;
   _fieldInfoScroll.frame = NSMakeRect(m, y, w, 128);
   y += 128 + 12;

   const CGFloat mid{ MIN(w - 84, 150) }, cx{ m + w / 2 };
   _hopLeft.frame = NSMakeRect(cx - mid / 2 - 40, y, 34, bh);
   _jumpBtn.frame = NSMakeRect(cx - mid / 2, y, mid, bh);
   _hopRight.frame = NSMakeRect(cx + mid / 2 + 6, y, 34, bh);
   y += bh + 6;

   _fieldCopyBtn.frame = NSMakeRect(cx - mid / 2, y, mid, bh);
   y += bh + 6;
   _pasteBtn.frame = NSMakeRect(cx - mid / 2, y, mid, bh);
   y += bh + 6;

   _extractBtn.frame = NSMakeRect(cx - mid / 2, y, mid, bh);
   y += bh + 14;

   const CGFloat gh{ 92 };
   _foldGroup.frame = NSMakeRect(m - 2, y, w + 4, gh);
   _foldInfoBtn.frame = NSMakeRect(m + w - 22, y + 1, 18, 18);
   const CGFloat fy1{ y + 26 }, fy2{ y + 56 };
   _foldApply.frame = fwStrip(m + 8, fy1, w - 16, 3, 0);
   _foldRemove.frame = fwStrip(m + 8, fy1, w - 16, 3, 1);
   _foldDefine.frame = fwStrip(m + 8, fy1, w - 16, 3, 2);
   _foldFold.frame = fwStrip(m + 8, fy2, w - 16, 3, 0);
   _foldToggle.frame = fwStrip(m + 8, fy2, w - 16, 3, 1);
   _foldUnfold.frame = fwStrip(m + 8, fy2, w - 16, 3, 2);
   y += gh + 10;

   const CGFloat H{ NSHeight(self.bounds) };
   CGFloat by{ MAX(y, H - 26) };
   _aboutBtn.frame = NSMakeRect(m + w - 20, by, 20, 20);
   _iniFilesBtn.frame = NSMakeRect(m + w - 44, by, 20, 20);
}

- (NSSize)intrinsicContentSize { return NSMakeSize(280, kPanelContentHeight); }

- (void)onInfo:(id)s { fwOpenURL(VIZPANEL_INFO_README); }
- (void)onSamples:(id)s { dsvPanel().onSamples(_samplesBtn); }
- (void)onFileConfig:(id)s { dsvPanel().showConfigDialog(); }
- (void)onFileType:(id)s { dsvPanel().onFileTypeSelChange(); }
- (void)onThemeConfig:(id)s { dsvPanel().showThemeDialog(); }
- (void)onTheme:(id)s { dsvPanel().onThemeSelChange(); }
- (void)onClear:(id)s { dsvPanel().onClear(); }
- (void)onClose:(id)s { dsvPanel().onClose(); }
- (void)onPrefs:(id)s { dsvPanel().onPreferences(); }
- (void)onADFT:(id)s { dsvPanel().onADFT(); }
- (void)onDefaultBack:(id)s { dsvPanel().onDefaultBackground(); }
- (void)onCalltip:(id)s { dsvPanel().onShowCalltip(); }
- (void)onHopLeft:(id)s { dsvPanel().fieldLeft(); dsvPanel().setFocusOnEditor(); }
- (void)onJump:(id)s { dsvPanel().showJumpDialog(); }
- (void)onHopRight:(id)s { dsvPanel().fieldRight(); dsvPanel().setFocusOnEditor(); }
- (void)onCopy:(id)s { dsvPanel().fieldCopy(); dsvPanel().setFocusOnEditor(); }
- (void)onPaste:(id)s { dsvPanel().fieldPaste(); dsvPanel().setFocusOnEditor(); }
- (void)onExtract:(id)s { dsvPanel().onExtractData(); }
- (void)onFoldInfo:(id)s { fwOpenURL(VIZPANEL_FOLD_INFO_README); }
- (void)onFoldApply:(id)s { dsvPanel().onFoldApply(); }
- (void)onFoldRemove:(id)s { dsvPanel().onFoldRemove(); }
- (void)onFoldDefine:(id)s { dsvPanel().onFoldDefine(); }
- (void)onFoldFold:(id)s { dsvPanel().onFoldLevelMenu(true, _foldFold); }
- (void)onFoldToggle:(id)s { dsvPanel().onFoldToggle(); }
- (void)onFoldUnfold:(id)s { dsvPanel().onFoldLevelMenu(false, _foldUnfold); }
- (void)onIniFiles:(id)s { dsvPanel().onFileInfo(); }
- (void)onAbout:(id)s { dsvPanel().showAboutDialog(); }

@end

// A target for menu items built at run time (samples, fold levels).
@interface NDMenuTarget : NSObject
@end

@implementation NDMenuTarget
- (void)onSample:(NSMenuItem*)item { dsvPanel().loadSampleFile(static_cast<size_t>(item.tag)); }
- (void)onFoldLevel:(NSMenuItem*)item {
   dsvPanel().foldLevelChosen([item.representedObject boolValue], static_cast<int>(item.tag));
}
@end

static NDPanelView* gView{ nil };
static NDMenuTarget* gMenuTarget{ nil };

// The docked client: the panel scrolls when the window is shorter than it.
@interface NDPanelScroll : NSScrollView
@end

@implementation NDPanelScroll

- (void)tile {
   [super tile];
   NSSize cs{ self.contentSize };
   NSSize want{ cs.width, MAX(cs.height, kPanelContentHeight) };
   if (gView && !NSEqualSizes(gView.frame.size, want)) [gView setFrameSize:want];
}

// Host callback: the user closed the docked panel (DMN_CLOSE).
- (void)panelWillClose { dsvPanel().panelClosedByUser(); }

// Host theme flips reach the view through its appearance (this host does not
// send NPPN_DARKMODECHANGED).
- (void)viewDidChangeEffectiveAppearance {
   [super viewDidChangeEffectiveAppearance];
   dsvPanel().refreshDarkMode();
}

@end

static NDPanelScroll* gScroll{ nil };

// ═══════════════════════════════════════════════════════════════════════════
// NestedDSVPanel
// ═══════════════════════════════════════════════════════════════════════════

NestedDSVPanel& dsvPanel() {
   static NestedDSVPanel p;
   return p;
}

void NestedDSVPanel::create() {
   if (created) return;
   created = true;

   gView = [[NDPanelView alloc] initWithFrame:NSMakeRect(0, 0, 290, kPanelContentHeight)];
   gScroll = [[NDPanelScroll alloc] initWithFrame:NSMakeRect(0, 0, 290, kPanelContentHeight)];
   gScroll.hasVerticalScroller = YES;
   gScroll.autohidesScrollers = YES;
   gScroll.drawsBackground = NO;
   gScroll.borderType = NSNoBorder;
   gScroll.documentView = gView;

   static string panelName{ Utils::WideToNarrow(MENU_PANEL_NAME) };
   tTbData d;
   memset(&d, 0, sizeof(d));
   d.hClient = (__bridge void*)gScroll;
   d.pszName = panelName.c_str();
   d.dlgID = MI_NDVIZ_PANEL;  // the FuncItem the host reruns when restoring the session
   d.uMask = DWS_DF_CONT_RIGHT;
   d.pszModuleName = PLUGIN_FOLDER_NAME;
   intptr_t h{ npp(NPPM_DMMREGASDCKDLG, 0, reinterpret_cast<intptr_t>(&d)) };
   logLine(h ? "panel registered" : "panel registration FAILED");

   initPanel();
}

void NestedDSVPanel::initPanel() {
   utf8Config = config().checkConfigFilesforUTF8();
   if (!utf8Config) return;

   applyFoldLineColorAlpha();
   updateHopRightTip();
}

void NestedDSVPanel::display(bool toShow) {
   if (toShow) {
      create();
      npp(NPPM_DMMSHOW, 0, (intptr_t)(__bridge void*)gScroll);
   }
   else if (created) {
      npp(NPPM_DMMHIDE, 0, (intptr_t)(__bridge void*)gScroll);
   }

   checkMenuItem(MI_NDVIZ_PANEL, toShow);

   if (!utf8Config) return;

   panelMounted = toShow;

   if (!toShow) {
      hideAllDialogs();

      unlexed = (config().getPreferenceBool(PREF_CLEARVIZ_PANEL, false));
      if (unlexed) {
         clearVisualize(false);
         restoreLanguage();
      }
      return;
   }

   gView.adft.state = config().getPreferenceBool(PREF_ADFT) ? NSControlStateValueOn : NSControlStateValueOff;
   gView.defaultBack.state = config().getPreferenceBool(PREF_DEF_BACKGROUND, false) ? NSControlStateValueOn : NSControlStateValueOff;
   gView.showCalltip.state = config().getPreferenceBool(PREF_SHOW_CALLTIP, false) ? NSControlStateValueOn : NSControlStateValueOff;

   unlexed = true;
   visualizeFile("", true, true, true);

   if (unlexed) [gView.window makeFirstResponder:gView.fileTypes];
   else setFocusOnEditor();
}

// The user closed the docked panel from its title bar (upstream DMN_CLOSE).
void NestedDSVPanel::panelClosedByUser() {
   checkMenuItem(MI_NDVIZ_PANEL, false);
   if (!utf8Config) return;

   panelMounted = false;
   hideAllDialogs();
   unlexed = (config().getPreferenceBool(PREF_CLEARVIZ_PANEL, false));
   if (unlexed) {
      clearVisualize(false);
      restoreLanguage();
   }
}

bool NestedDSVPanel::isVisible() const {
   return gView && gView.window != nil && !gView.hiddenOrHasHiddenAncestor;
}

void NestedDSVPanel::refreshDarkMode() {
   // AppKit restyles the controls; the editor theme may have changed with it.
   checkThemeStyles();
}

void NestedDSVPanel::updateHopRightTip() {
   if (!gView) return;
   gView.hopRight.toolTip = NS(config().getPreferenceBool(PREF_HOP_RT_NEXT_LEFT, false) ? VIZ_PANEL_FLD_ALT_RIGHT_TIP : VIZ_PANEL_FIELD_RIGHT_TIP);
}

void NestedDSVPanel::setFocusOnEditor() {
   NppHandle h{ currentScintillaHandle() };
   if (h) sciSend(h, SCI_GRABFOCUS);
}

void NestedDSVPanel::loadListFileTypes() {
   if (!gView) return;
   NSMutableArray<NSString*>* items{ [NSMutableArray arrayWithObject:@"-"] };
   vFileTypes.clear();

   if (utf8Config) {
      vector<string> fileTypes;
      int ftCount{ config().getConfigValueList(fileTypes, "Base", "FileTypes") };
      vFileTypes.resize(ftCount);

      for (int i{}; i < ftCount; ++i) {
         wstring fileLabel{ config().getConfigWideChar(fileTypes[i], "FileLabel") };
         vFileTypes[i].fileType = fileTypes[i];
         vFileTypes[i].fileLabel = fileLabel;
         [items addObject:NSRaw(fileLabel)];
      }
   }

   fwPopupSetItems(gView.fileTypes, items);
}

void NestedDSVPanel::loadListThemes() {
   if (!gView) return;
   NSMutableArray<NSString*>* items{ [NSMutableArray array] };

   if (utf8Config) {
      vector<wstring> themesList;
      config().getThemesList(themesList);
      for (const wstring& theme : themesList) [items addObject:NSRaw(theme)];
   }

   fwPopupSetItems(gView.themes, items);
}

void NestedDSVPanel::syncListFileTypes() {
   if (!panelMounted) return;

   string fileType;
   getDocFileType(fileType);

   if (fileType.empty()) {
      if (config().getPreferenceBool(PREF_ADFT))
         detectFileType(fileType);
   }
   else
      config().setVizConfig(fileType);

   loadListFileTypes();

   if (!fileType.empty())
      fwPopupSelect(gView.fileTypes, fwPopupFind(gView.fileTypes, NSRaw(config().getConfigWideChar(fileType, "FileLabel"))));
   else
      fwPopupSelect(gView.fileTypes, 0);

   enableThemeList(!fileType.empty());
}

void NestedDSVPanel::syncListThemes() {
   wstring theme;

   getDocTheme(theme);
   loadListThemes();

   fwPopupSelect(gView.themes, theme.empty() ? -1 : fwPopupFind(gView.themes, NSRaw(theme)));
}

void NestedDSVPanel::enableFieldControls(bool enable) {
   if (!isVisible()) return;

   gView.fieldInfo.textColor = enable ? NSColor.textColor : NSColor.disabledControlTextColor;

   bool recEnabled{ enable && (engine.caretRecordRegIndex >= 0) };
   gView.jumpBtn.enabled = recEnabled;
   gView.extractBtn.enabled = recEnabled;
   gView.hopLeft.enabled = recEnabled;
   gView.hopRight.enabled = recEnabled;

   fieldEnabled = recEnabled && (engine.caretFieldIndex >= 0);
   gView.fieldCopyBtn.enabled = fieldEnabled;
   gView.pasteBtn.enabled = fieldEnabled;

   enableMenuItem(MI_FIELD_JUMP, recEnabled);
   enableMenuItem(MI_DATA_EXTRACTION, recEnabled);
   enableMenuItem(MI_FIELD_LEFT, recEnabled);
   enableMenuItem(MI_FIELD_RIGHT, recEnabled);
   enableMenuItem(MI_FIELD_COPY, fieldEnabled);
   enableMenuItem(MI_FIELD_PASTE, fieldEnabled);
}

void NestedDSVPanel::enableThemeList(bool enable) {
   if (!panelMounted) return;

   themeEnabled = enable;
   gView.themeLabel.textColor = enable ? NSColor.labelColor : NSColor.disabledControlTextColor;
   gView.themes.enabled = enable;
}

void NestedDSVPanel::visualizeFile(string fileType, bool bCachedFT, bool bAutoFT, bool bSyncFT) {
   if (!currentScintillaHandle() || !created) return;

   if (bCachedFT) {
      getDocFileType(fileType);
      config().setVizConfig(fileType);
   }

   if (fileType.empty()) {
      if (bAutoFT) {
         if (config().getPreferenceBool(PREF_ADFT))
            detectFileType(fileType);
      }
      else {
         NSInteger index{ gView.fileTypes.indexOfSelectedItem };
         if (index > 0 && static_cast<size_t>(index - 1) < vFileTypes.size())
            fileType = vFileTypes[index - 1].fileType;
      }
   }

   if (fileType.empty()) {
      syncListFileTypes();
      syncListThemes();
      return;
   }

   wstring theme{};
   getDocTheme(theme);

   clearVisualize(false);
   setDocFileType(fileType);
   if (bSyncFT) syncListFileTypes();

   setDocTheme(Utils::WideToNarrow(theme), theme.empty() ? fileType : "");
   syncListThemes();

   detachLexer();
   loadUsedThemes();
   loadLexer();
   renderCurrentPage();

   string fsType{ detectFoldStructType(fileType) };
   logLine("visualizeFile " + fileType + " fold=" + fsType + " auto=" + (fsType.empty() ? "" : config().getFoldStructValueA(fsType, "FoldLevelAuto")));

   if (!fsType.empty() && (config().getFoldStructValueA(fsType, "FoldLevelAuto") == "Y"))
      applyFolding(fsType);

   enableFoldableControls(!fsType.empty());
   setFocusOnEditor();
}

void NestedDSVPanel::delDocInfo(intptr_t bufferID) {
   for (size_t i{}; i < vDocInfo.size(); ++i) {
      if (vDocInfo[i].bufferId == bufferID) {
         if (vDocInfo[i].docPtr == otherDocPtr) otherDocPtr = 0;
         vDocInfo.erase(vDocInfo.begin() + static_cast<long>(i));
         return;
      }
   }
}

// A File Type save regenerates every code from its label (the shipped
// "..._(PIPE)" codes lose their parentheses) and renumbers moved types, so a
// document's cached code would no longer be in the user configuration and
// setVizConfig would fall back to the default file. Point open documents at
// their type's new code instead.
void NestedDSVPanel::remapDocFileTypes() {
   vector<string> userTypes{};
   config().getConfigValueList(userTypes, "Base", "FileTypes", "",
                               Utils::WideToNarrow(config().getConfigFile(ConfigIO::CONFIG_VIZ)));

   for (DocInfo& DI : vDocInfo) {
      if (DI.docType.empty()) continue;
      if (std::find(userTypes.begin(), userTypes.end(), DI.docType) != userTypes.end()) continue;

      const string key{ FileTypeModel::codeKey(DI.docType) };
      for (const string& ft : userTypes) {
         if (FileTypeModel::codeKey(ft) != key) continue;
         logLine("remap file type " + DI.docType + " -> " + ft);
         DI.docType = ft;
         break;
      }
   }
}

void NestedDSVPanel::showConfigDialog() {
   if (config().fixIfNotUTF8File(ConfigIO::CONFIG_VIZ)) [[NDConfigureDialog shared] show];
}

void NestedDSVPanel::showThemeDialog() {
   if (config().fixIfNotUTF8File(ConfigIO::CONFIG_THEMES)) [[NDThemeDialog shared] show];
}

void NestedDSVPanel::jumpToField(const string fileType, const int recordIndex, const int fieldIdx) {
   string currFileType{};
   if (!getDocFileType(currFileType) || (fileType != currFileType)) {
      fwAlert(NS(VIZ_PANEL_JUMP_FIELD_TITLE), NS(VIZ_PANEL_JUMP_CHANGED_DOC), NSAlertStyleCritical);
      return;
   }

   if (recordIndex != engine.caretRecordRegIndex) {
      fwAlert(NS(VIZ_PANEL_JUMP_FIELD_TITLE), NS(VIZ_PANEL_JUMP_CHANGED_REC), NSAlertStyleCritical);
      return;
   }

   moveToFieldEdge(fieldIdx, true, false, true);
}

void NestedDSVPanel::fieldLeft() {
   moveToFieldEdge(engine.caretFieldIndex, false, false, false);
}

void NestedDSVPanel::fieldRight() {
   bool hopRight_NextLeft{ config().getPreferenceBool(PREF_HOP_RT_NEXT_LEFT, false) };
   moveToFieldEdge(engine.caretFieldIndex + (hopRight_NextLeft ? 1 : 0), false, !hopRight_NextLeft, false);
}

void NestedDSVPanel::fieldCopy() {
   string fileType;
   if (!getDocFileType(fileType)) return;
   engine.fieldCopy(currentSci());
}

void NestedDSVPanel::fieldPaste() {
   string fileType;
   if (!getDocFileType(fileType)) return;

   NSString* clip{ [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] };
   if (!clip.length) return;
   engine.fieldPaste(currentSci(), W(clip));
}

void NestedDSVPanel::visualizeTheme() {
   wstring theme{ W(fwPopupText(gView.themes)) };

   if (theme.length() < 2) {
      clearVisualize();
      return;
   }

   setDocTheme(Utils::WideToNarrow(theme));
   loadUsedThemes();
   renderCurrentPage();
}

// A lexer re-styles the text and rewrites the fold levels on every pass, so a
// lexed document cannot hold the visualization: upstream documents that such
// files are simply not visualized (VersionHistory, NPP 8.4 lexer note). Here
// the buffer is switched to Normal Text instead; an explicit Clear restores a
// built-in language (a User Defined Language cannot be set by number, so that
// buffer stays Normal Text until the user picks a language).
void NestedDSVPanel::detachLexer() {
   Sci s{ currentSci() };
   if (!s) return;

   constexpr intptr_t SCLEX_CONTAINER_{ 0 }, SCLEX_NULL_{ 1 };
   intptr_t lexer{ s(SCI_GETLEXER) };
   if (lexer == SCLEX_CONTAINER_ || lexer == SCLEX_NULL_) return;

   intptr_t bufferId{ currentBufferId() };
   int lang{ static_cast<int>(npp(NPPM_GETBUFFERLANGTYPE, static_cast<uintptr_t>(bufferId))) };
   if (DocInfo* DI{ currentDocInfo() }) {
      if (DI->savedLang < 0) DI->savedLang = lang;
      DI->folded = false;   // the lexer rewrote the fold levels: fold again
   }

   npp(NPPM_SETBUFFERLANGTYPE, static_cast<uintptr_t>(bufferId), 0);   // L_TEXT
   logLine("detachLexer: lexer " + std::to_string(lexer) + " (lang " + std::to_string(lang) + ") -> Normal Text");
}

void NestedDSVPanel::restoreLanguage() {
   DocInfo* DI{ currentDocInfo() };
   if (!DI || DI->savedLang < 0) return;

   int lang{ DI->savedLang };
   DI->savedLang = -1;
   constexpr int L_USER_{ 15 };
   if (lang > 0 && lang != L_USER_) npp(NPPM_SETBUFFERLANGTYPE, static_cast<uintptr_t>(currentBufferId()), lang);
}

void NestedDSVPanel::clearVisualize(bool sync) {
   if (!engine.regexedFileType().empty()) {
      Sci s{ currentSci() };
      if (!s) return;
      VizEngine::clearStyles(s);
   }

   setDocFileType("");
   setDocTheme("");
   clearLexer();

   if (sync) {
      syncListFileTypes();
      syncListThemes();
   }
}

int NestedDSVPanel::loadUsedThemes() {
   string fileType;
   wstring fileTheme;
   getDocFileType(fileType);
   getDocTheme(fileTheme);
   return engine.loadUsedThemes(currentSci(), fileType, fileTheme);
}

int NestedDSVPanel::loadLexer() {
   if (unlexed && !panelMounted) return 0;

   Sci s{ currentSci() };
   if (!s) return -1;

   string fileType;
   getDocFileType(fileType);

   bool cached{ !fileType.empty() && engine.regexedFileType() == fileType && !engine.recordInfo().empty() };
   int count{ engine.loadLexer(s, fileType) };
   if (!fileType.empty() && !cached) unlexed = false;
   return count;
}

void NestedDSVPanel::renderScrolledPage() {
   renderCurrentPage();
   renderOtherView(false);
}

void NestedDSVPanel::renderCurrentPage() {
   if (rendering) return;
   rendering = true;

   if (loadLexer() < 1) {
      clearCaretFieldInfo();
      rendering = false;
      return;
   }

   Sci s{ currentSci() };
   if (!s) {
      rendering = false;
      return;
   }

   intptr_t startLine, endLine;
   VizEngine::visibleLines(s, startLine, endLine);

   if (!(unlexed && !panelMounted)) {
      string fileType, fileDelim;
      wstring fileTheme;
      getDocFileType(fileType);
      getDocDelim(fileDelim);
      getDocTheme(fileTheme);
      engine.applyLexer(s, fileType, fileDelim, fileTheme, startLine, endLine + 1);
   }
   displayCaretFieldInfo(startLine, endLine);
   rendering = false;
}

// Upstream renders a scrolled non-current view by switching to it and back
// (IDM_VIEW_SWITCHTO_OTHER_VIEW). Here the other pane is addressed directly:
// its document is found by its Scintilla document pointer, and a second
// engine styles its visible lines.
void NestedDSVPanel::renderOtherView(bool force) {
   if (!panelMounted || unlexed || !splitViewActive()) return;

   NppHandle h{ otherScintillaHandle() };
   Sci s{ sciFor(h) };
   if (!s) return;

   intptr_t docPtr{ s(SCI_GETDOCPOINTER) };
   intptr_t first{ s(SCI_GETFIRSTVISIBLELINE) };
   if (!force && docPtr == otherDocPtr && first == otherFirstVisible && otherEngine.themeStylesIntact(s)) return;

   const DocInfo* di{ nullptr };
   for (const DocInfo& d : vDocInfo)
      if (d.docPtr == docPtr && !d.docType.empty() && !d.docTheme.empty()) di = &d;
   if (!di) {
      otherDocPtr = docPtr;
      otherFirstVisible = first;
      return;
   }

   const string fileType{ di->docType };
   const string fileDelim{ di->docDelim };
   const wstring theme{ Utils::NarrowToWide(di->docTheme) };

   if (docPtr != otherDocPtr || otherEngine.regexedFileType() != fileType || !otherEngine.themeStylesIntact(s)) {
      otherEngine.loadUsedThemes(s, fileType, theme);
      otherEngine.clearLexer();
      otherEngine.loadLexer(s, fileType);
   }
   else {
      config().setVizConfig(fileType);
   }

   intptr_t startLine, endLine;
   VizEngine::visibleLines(s, startLine, endLine);
   otherEngine.applyLexer(s, fileType, fileDelim, theme, startLine, endLine + 1);

   otherDocPtr = docPtr;
   otherFirstVisible = first;

   // Back to the current document's configuration.
   string cur;
   if (getDocFileType(cur)) config().setVizConfig(cur);
   else config().userVizConfig();
}

void NestedDSVPanel::checkThemeStyles() {
   if (!panelMounted || styleCheckPending) return;

   Sci s{ currentSci() };
   bool currentWiped{ s && !engine.themeStylesIntact(s) };
   bool otherWiped{ false };
   if (splitViewActive()) {
      Sci o{ sciFor(otherScintillaHandle()) };
      otherWiped = o && !otherEngine.themeStylesIntact(o);
   }
   if (!currentWiped && !otherWiped) return;

   styleCheckPending = true;
   dispatch_async(dispatch_get_main_queue(), ^{
      NestedDSVPanel& p{ dsvPanel() };
      p.styleCheckPending = false;
      logLine("theme styles were reset by the host; reloading");
      string fileType;
      if (p.getDocFileType(fileType)) {
         p.loadUsedThemes();
         p.clearLexer();
         p.renderCurrentPage();
      }
      p.renderOtherView(true);
   });
}

void NestedDSVPanel::applyFoldLineColorAlpha() {
   // Upstream applies its default (black, opaque) on every start; this port
   // leaves the host theme's fold line alone until the user picks a colour.
   wstring color{ config().getPreference(PREF_FOLDLINE_COLOR, "") };
   if (color.empty()) return;

   Sci s{ currentSci() };
   if (!s) return;

   int foldColorAlpha{ Utils::StringtoInt(color, 16) & 0xFFFFFF };
   foldColorAlpha |= config().getPreferenceInt(PREF_FOLDLINE_ALPHA, 0xFF) << 24;
   s(SCI_SETELEMENTCOLOUR, SC_ELEMENT_FOLD_LINE, foldColorAlpha);
}

NSString* NestedDSVPanel::debugFieldInfo() const { return gView ? [gView.fieldInfo.string copy] : @""; }

bool NestedDSVPanel::debugPickFileType(NSString* label) {
   if (!gView) return false;
   NSInteger i{ fwPopupFind(gView.fileTypes, label) };
   if (i <= 0) return false;
   fwPopupSelect(gView.fileTypes, i);
   onFileTypeSelChange();
   return true;
}

void NestedDSVPanel::clearCaretFieldInfo() {
   enableFieldControls(false);
   if (gView) gView.fieldInfo.string = @"";
}

void NestedDSVPanel::moveToFieldEdge(const int fieldIdx, bool jumpTo, bool rightEdge, bool hilite) {
   string fileType;
   if (!getDocFileType(fileType)) return;

   if (engine.moveToFieldEdge(currentSci(), fieldIdx, jumpTo, rightEdge)) {
      if (hilite) flashCaret();
      setFocusOnEditor();
   }
}

// threadPositionHighlighter: block caret for the "Cursor Flash duration".
void NestedDSVPanel::flashCaret() {
   if (flashing) return;

   NppHandle h{ currentScintillaHandle() };
   if (!h) return;
   flashing = true;

   const intptr_t docPtr{ sciSend(h, SCI_GETDOCPOINTER) };
   const intptr_t oldStyle{ sciSend(h, SCI_GETCARETSTYLE) };
   sciSend(h, SCI_SETCARETSTYLE, CARETSTYLE_BLOCK);

   int secs{ config().getPreferenceInt(PREF_CARET_FLASH, 5) };
   if (secs < 1) secs = 1;
   if (secs > 10) secs = 10;

   dispatch_after(dispatch_time(DISPATCH_TIME_NOW, static_cast<int64_t>(secs) * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      for (NppHandle v : { nppData._scintillaMainHandle, nppData._scintillaSecondHandle }) {
         if (sciSend(v, SCI_GETDOCPOINTER) == docPtr) {
            sciSend(v, SCI_SETCARETSTYLE, oldStyle);
            break;
         }
      }
      dsvPanel().flashing = false;
   });
}

void NestedDSVPanel::displayCaretFieldInfo(const intptr_t startLine, const intptr_t endLine) {
   if (!isVisible()) return;

   string fileType;
   if (!getDocFileType(fileType)) return;

   string fileDelim;
   if (!getDocDelim(fileDelim)) return;

   bool showCalltip{ config().getPreferenceBool(PREF_SHOW_CALLTIP, false) };
   VizEngine::CaretInfo ci{ engine.caretFieldInfo(currentSci(), fileType, fileDelim, startLine, endLine, showCalltip) };

   if (!ci.shown) {
      clearCaretFieldInfo();
      return;
   }

   gView.fieldInfo.string = NSRaw(ci.text);
   enableFieldControls(true);

   if (showCalltip && !ci.calltipText.empty()) {
      // Upstream PostMessage(SCI_CALLTIPSHOW): shown after this notification.
      string text{ ci.calltipText };
      intptr_t pos{ ci.caretPos };
      dispatch_async(dispatch_get_main_queue(), ^{
         NppHandle h{ currentScintillaHandle() };
         if (h) sciSend(h, SCI_CALLTIPSHOW, static_cast<uintptr_t>(pos), reinterpret_cast<intptr_t>(text.c_str()));
      });
   }
}

void NestedDSVPanel::showJumpDialog() {
   string fileType;
   if (!getDocFileType(fileType)) return;
   if (engine.caretRecordRegIndex < 0 || engine.caretRecordRegIndex >= static_cast<int>(engine.recordInfo().size())) return;

   const RecordInfo& FLD{ engine.recordInfo()[engine.caretRecordRegIndex] };

   [[NDJumpToField shared] showForFileType:fileType record:engine.caretRecordRegIndex field:engine.caretFieldIndex labels:FLD.fieldLabels];
}

void NestedDSVPanel::showAboutDialog() { [[NDAboutDialog shared] show]; }

void NestedDSVPanel::showExtractDialog() {
   string fileType;
   if (!getDocFileType(fileType)) return;

   [[NDDataExtractDialog shared] showForFileType:fileType records:engine.recordInfo()];
}

bool NestedDSVPanel::detectFileType(string& fileType) {
   if (!panelMounted) return false;

   Sci s{ currentSci() };
   if (!s) return false;

   for (bool defaultConfig : { false, true }) {
      string ft{ engine.detectFileTypeByVizConfig(s, defaultConfig) };
      if (!ft.empty()) {
         fileType = ft;
         setDocFileType(fileType);

         wstring theme{};
         if (!getDocTheme(theme)) setDocTheme("", fileType);
         return true;
      }
   }

   return false;
}

const wstring NestedDSVPanel::getCurrentFileName() { return currentFileKey(); }

NestedDSVPanel::DocInfo* NestedDSVPanel::currentDocInfo() {
   const wstring fileName{ getCurrentFileName() };
   for (DocInfo& DI : vDocInfo)
      if (fileName == DI.fileName) return &DI;
   return nullptr;
}

void NestedDSVPanel::setDocInfo(bool bDocType, string val) {
   const wstring fileName{ getCurrentFileName() };
   const intptr_t bufferId{ currentBufferId() };
   const intptr_t docPtr{ sciSend(currentScintillaHandle(), SCI_GETDOCPOINTER) };

   // Upstream initDocInfo reads the delimiter only when the entry is created,
   // so it stays that of the first file type the document had (none at all
   // when that was a manual pick). It is re-read with every file type here.
   const string delim{ (bDocType && !val.empty()) ? config().getFileDelim(val, true) : "" };

   for (DocInfo& DI : vDocInfo) {
      if (fileName == DI.fileName) {
         if (bDocType) {
            DI.docType = val;
            DI.docDelim = delim;
         }
         if (!bDocType) DI.docTheme = val;
         DI.bufferId = bufferId;
         DI.docPtr = docPtr;
         return;
      }
   }

   DocInfo fi{ fileName, (bDocType ? val : ""), delim, (!bDocType ? val : ""), "", false, bufferId, docPtr, -1 };
   vDocInfo.emplace_back(fi);
}

bool NestedDSVPanel::getDocFileType(string& fileType) {
   const DocInfo* DI{ currentDocInfo() };
   fileType = DI ? DI->docType : "";
   return (!fileType.empty());
}

bool NestedDSVPanel::getDocDelim(string& delim) {
   const DocInfo* DI{ currentDocInfo() };
   delim = DI ? DI->docDelim : "";
   return (!delim.empty());
}

bool NestedDSVPanel::getDocTheme(wstring& theme) {
   const DocInfo* DI{ currentDocInfo() };
   theme = DI ? Utils::NarrowToWide(DI->docTheme) : L"";
   return (!theme.empty());
}

string NestedDSVPanel::getDocFoldStructType() {
   const DocInfo* DI{ currentDocInfo() };
   return DI ? DI->foldStructType : "";
}

bool NestedDSVPanel::getDocFolded() {
   const DocInfo* DI{ currentDocInfo() };
   return DI ? DI->folded : false;
}

void NestedDSVPanel::setDocFileType(string fileType) {
   if (!panelMounted) return;

   enableThemeList(!fileType.empty());
   setDocInfo(true, fileType);
}

void NestedDSVPanel::setDocTheme(string theme, string fileType) {
   if (theme.empty() && (!fileType.empty()))
      theme = config().getConfigStringA(fileType, "FileTheme");

   setDocInfo(false, theme);
}

void NestedDSVPanel::setDocFoldStructType(string foldStructType) {
   if (DocInfo* DI{ currentDocInfo() }) DI->foldStructType = foldStructType;
}

void NestedDSVPanel::setDocFolded(bool bFolding) {
   if (DocInfo* DI{ currentDocInfo() }) DI->folded = bFolding;
}

static bool adftChecked() { return gView && gView.adft.state == NSControlStateValueOn; }

void NestedDSVPanel::setADFTCheckbox() {
   bool checked{ adftChecked() };

   config().setPreferenceBool(PREF_ADFT, checked);
   if (checked) visualizeFile("", false, true, true);
}

void NestedDSVPanel::setDefaultBackground() {
   config().setPreferenceBool(PREF_DEF_BACKGROUND, gView.defaultBack.state == NSControlStateValueOn);
   visualizeFile("", true, adftChecked(), true);
}

void NestedDSVPanel::setShowCalltip() {
   config().setPreferenceBool(PREF_SHOW_CALLTIP, gView.showCalltip.state == NSControlStateValueOn);
   visualizeFile("", true, adftChecked(), true);
}

void NestedDSVPanel::onBufferActivate() {
   unlexed = true;
   otherFirstVisible = -1;
   enableFoldableControls(false);

   if (panelMounted) visualizeFile("", true, true, true);

   enableFoldedControls(getDocFolded());
}

string NestedDSVPanel::detectFoldStructType(string fileType) {
   if (fileType.empty()) return "";

   int foldStructCount{ config().getFoldStructCount() };
   char fsType[8];

   for (int i{}; i < foldStructCount; ++i) {
      snprintf(fsType, sizeof(fsType), "FS%03d", i + 1);
      if (config().getFoldStructValueA(fsType, "FileType") == fileType) {
         setDocFoldStructType(fsType);
         return fsType;
      }
   }
   return "";
}

void NestedDSVPanel::applyFolding(string fsType) {
   if (getDocFolded()) {
      logLine("applyFolding: already folded");
      return;
   }

   string fileType{};
   getDocFileType(fileType);
   if (fileType.empty()) return;

   if (fsType.empty())
      fsType = getDocFoldStructType();
   if (fsType.empty()) return;

   vector<FoldingInfo> foldingInfoList{};
   config().getFoldStructFoldingInfo(Utils::NarrowToWide(fsType), foldingInfoList);

   Sci s{ currentSci() };
   if (!s) return;
   if (engine.regexedFileType() != fileType) loadLexer();

   bool bFoldExists{ engine.applyFolding(s, foldingInfoList) };
   char dp[80];
   snprintf(dp, sizeof(dp), " doc=%lx ed=%lx lvl0=%lx", (long)s(SCI_GETDOCPOINTER), (long)s.ptr, (long)s(SCI_GETFOLDLEVEL, 0));
   logLine(string(dp) + " path=" + currentFullPath());
   logLine("applyFolding " + fsType + " blocks=" + std::to_string(foldingInfoList.size()) +
           " records=" + std::to_string(engine.recordInfo().size()) + " -> " + (bFoldExists ? "folded" : "none"));

   enableFoldedControls(bFoldExists);
   setDocFolded(bFoldExists);
}

void NestedDSVPanel::removeFolding() {
   VizEngine::removeFolding(currentSci());
   renderCurrentPage();

   enableFoldedControls(false);
   setDocFolded(false);
}

void NestedDSVPanel::enableFoldableControls(bool bFoldable) {
   if (gView) gView.foldApply.enabled = bFoldable;
}

void NestedDSVPanel::enableFoldedControls(bool bFolded) {
   if (gView) {
      gView.foldApply.title = NS(bFolded ? VIZPANEL_FOLD_REAPPLY_BTN : VIZPANEL_FOLD_APPLY_BTN);
      gView.foldRemove.enabled = bFolded;
   }

   if (bFolded) {
      VizEngine::setFoldMargin(currentSci());
      applyFoldLineColorAlpha();
   }
}

void NestedDSVPanel::toggleFolding() {
   if (VizEngine::toggleFolding(currentSci())) renderCurrentPage();
}

void NestedDSVPanel::expandFoldLevel(bool bExpand, int foldLevel) {
   if (foldLevel < 0) return;
   VizEngine::expandFoldLevel(currentSci(), bExpand, foldLevel);
   renderCurrentPage();
}

// ── Panel control handlers ─────────────────────────────────────────────────

void NestedDSVPanel::onFileTypeSelChange() {
   if (gView.fileTypes.indexOfSelectedItem > 0)
      visualizeFile("", false, false, false);
   else {
      clearVisualize(false);
      restoreLanguage();
   }
}

void NestedDSVPanel::onThemeSelChange() { visualizeTheme(); }

void NestedDSVPanel::onClear() {
   if (config().getPreferenceBool(PREF_CLEARVIZ_AUTO, false)) {
      gView.adft.state = NSControlStateValueOff;
      setADFTCheckbox();
   }
   fwPopupSelect(gView.fileTypes, -1);
   clearVisualize(false);
   restoreLanguage();
}

void NestedDSVPanel::onClose() {
   setFocusOnEditor();
   display(false);
}

void NestedDSVPanel::onPreferences() { [[NDPreferencesDialog shared] show]; }
void NestedDSVPanel::onADFT() { setADFTCheckbox(); }
void NestedDSVPanel::onDefaultBackground() { setDefaultBackground(); }
void NestedDSVPanel::onShowCalltip() { setShowCalltip(); }

void NestedDSVPanel::onExtractData() {
   if (config().fixIfNotUTF8File(ConfigIO::CONFIG_EXTRACTS)) showExtractDialog();
}

void NestedDSVPanel::onFoldApply() {
   if (config().fixIfNotUTF8File(ConfigIO::CONFIG_FOLDSTRUCTS)) {
      setDocFolded(false);
      applyFolding("");
   }
   setFocusOnEditor();
}

void NestedDSVPanel::onFoldRemove() {
   removeFolding();
   setFocusOnEditor();
}

void NestedDSVPanel::onFoldDefine() { [[NDFoldStructDialog shared] show]; }

// foldLevelFromPopup: "All Levels" / "Level 1".."Level 10" under the button.
void NestedDSVPanel::onFoldLevelMenu(bool bFold, NSView* anchor) {
   if (!gMenuTarget) gMenuTarget = [[NDMenuTarget alloc] init];

   NSMenu* m{ [[NSMenu alloc] initWithTitle:@""] };
   NSMenuItem* all{ [m addItemWithTitle:@"All Levels" action:@selector(onFoldLevel:) keyEquivalent:@""] };
   all.tag = MAXBYTE_LEVEL;
   [m addItem:[NSMenuItem separatorItem]];
   for (int i{ 1 }; i <= 10; ++i) {
      NSMenuItem* it{ [m addItemWithTitle:[NSString stringWithFormat:@"Level %d", i] action:@selector(onFoldLevel:) keyEquivalent:@""] };
      it.tag = i;
   }
   for (NSMenuItem* it in m.itemArray) {
      it.target = gMenuTarget;
      it.representedObject = @(bFold);
   }

   NSPoint at{ bFold ? NSMakePoint(0, NSHeight(anchor.bounds) + 2) : NSMakePoint(NSWidth(anchor.bounds) - 110, NSHeight(anchor.bounds) + 2) };
   [m popUpMenuPositioningItem:nil atLocation:at inView:anchor];
}

void NestedDSVPanel::foldLevelChosen(bool bFold, int option) {
   expandFoldLevel(!bFold, option == MAXBYTE_LEVEL ? MAXBYTE_LEVEL : option - 1);
}

void NestedDSVPanel::onFoldToggle() {
   toggleFolding();
   setFocusOnEditor();
}

// The "…" button: the INI files active for the current document.
void NestedDSVPanel::onFileInfo() {
   wstring fileList = config().getActiveConfigFile(ConfigIO::CONFIG_VIZ) + L"\n" +
      config().getActiveConfigFile(ConfigIO::CONFIG_THEMES) + L"\n" +
      config().getActiveConfigFile(ConfigIO::CONFIG_FOLDSTRUCTS);

   gView.iniFilesBtn.toolTip = NSRaw(wstring(VIZ_PANEL_FILE_INFO_TITLE) + L"\n" + fileList);
   fwBalloon(gView.iniFilesBtn, NS(VIZ_PANEL_FILE_INFO_TITLE), NSRaw(fileList));
}

// The samples button: the Sample Data Files submenu as a popup under it
// (upstream initSamplesPopup + TrackPopupMenu, right-aligned).
void NestedDSVPanel::onSamples(NSView* anchor) {
   if (!gMenuTarget) gMenuTarget = [[NDMenuTarget alloc] init];

   NSMenu* m{ [[NSMenu alloc] initWithTitle:@""] };
   for (size_t i{}; i < kSampleCount; ++i) {
      if (!fs::is_regular_file(fs::u8path(samplePath(i)))) continue;
      NSMenuItem* it{ [m addItemWithTitle:NSU(gSampleFiles[i].display_name) action:@selector(onSample:) keyEquivalent:@""] };
      it.target = gMenuTarget;
      it.tag = static_cast<NSInteger>(i);
   }
   if (m.numberOfItems == 0) return;

   const CGFloat menuWidth{ m.size.width };
   [m popUpMenuPositioningItem:nil
                    atLocation:NSMakePoint(NSWidth(anchor.bounds) - menuWidth, NSHeight(anchor.bounds) + 2)
                        inView:anchor];
}

// ── Samples (SubmenuManager) ───────────────────────────────────────────────

void NestedDSVPanel::listSampleFiles() {
   if (!gMenuTarget) gMenuTarget = [[NDMenuTarget alloc] init];

   NSMenuItem* parent{ pluginMenuItem(MI_DEMO_SAMPLE_DATA_FILES) };
   if (!parent) return;

   NSMenu* sub{ [[NSMenu alloc] initWithTitle:parent.title] };
   for (size_t i{}; i < kSampleCount; ++i) {
      if (!fs::is_regular_file(fs::u8path(samplePath(i)))) continue;
      NSMenuItem* it{ [sub addItemWithTitle:NSU(gSampleFiles[i].display_name) action:@selector(onSample:) keyEquivalent:@""] };
      it.target = gMenuTarget;
      it.tag = static_cast<NSInteger>(i);
   }
   parent.submenu = sub;
}

void NestedDSVPanel::loadSampleFile(size_t index) {
   if (index >= kSampleCount) return;

   const string path{ samplePath(index) };
   if (!fs::is_regular_file(fs::u8path(path))) return;

   const string fileType{ gSampleFiles[index].file_type };
   npp(NPPM_DOOPEN, 0, reinterpret_cast<intptr_t>(path.c_str()));   // asynchronous on this host

   afterAsyncHost(
      [path] {
         std::error_code ec;
         string cur{ currentFullPath() };
         return !cur.empty() && fs::equivalent(fs::u8path(cur), fs::u8path(path), ec);
      },
      [fileType] {
         ShowNestedDSVPanel(true);

         config().defaultVizConfig();
         dsvPanel().visualizeFile(fileType, false, false, true);
      });
}
