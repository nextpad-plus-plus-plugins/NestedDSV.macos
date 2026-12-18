// NestedDSVPanel - upstream Dialogs/NestedDSVPanel.{h,cpp}: the docked
// "Nested DSV Viewer" panel. The orchestration is upstream's,
// method for method; the engine work is VizEngine (src/core) and the Win32
// dialog is an AppKit view (NDPanelView in NestedDSVPanel.mm).
#pragma once

#import <Cocoa/Cocoa.h>

#include "Host.hpp"
#include "VizEngine.hpp"

typedef VizEngine::RecordInfo RecordInfo;

class NestedDSVPanel {
public:
   void initPanel();
   void display(bool toShow);
   bool isVisible() const;
   bool isPanelMounted() const { return panelMounted; }
   void refreshDarkMode();
   void updateHopRightTip();
   void setFocusOnEditor();

   void loadListFileTypes();
   bool getDocFileType(string& fileType);
   bool getDocDelim(string& delim);
   void loadListThemes();
   void onBufferActivate();
   void renderScrolledPage();
   void renderCurrentPage();
   void visualizeFile(string fileType, bool bCachedFT, bool bAutoFT, bool bSyncFT);
   void delDocInfo(intptr_t bufferID);
   // After a File Type save: follow regenerated / renumbered type codes.
   void remapDocFileTypes();
   // SCN_PAINTED: the host re-applied its own styles (theme / Style
   // Configurator / dark mode run SCI_STYLECLEARALL) -> reload ours.
   void checkThemeStyles();
   void applyFoldLineColorAlpha();

   void showConfigDialog();
   void showThemeDialog();
   void showJumpDialog();
   void showAboutDialog();

   void jumpToField(const string fileType, const int recordIndex, const int fieldIdx);
   void fieldLeft();
   void fieldRight();
   void fieldCopy();
   void fieldPaste();
   void showExtractDialog();

   // Samples (upstream SubmenuManager)
   void listSampleFiles();
   void loadSampleFile(size_t index);
   void foldLevelChosen(bool bFold, int option);

   // Panel control handlers (upstream run_dlgProc WM_COMMAND cases)
   void onFileTypeSelChange();
   void onThemeSelChange();
   void onClear();
   void onClose();
   void onPreferences();
   void onADFT();
   void onDefaultBackground();
   void onShowCalltip();
   void onExtractData();
   void onFoldApply();
   void onFoldRemove();
   void onFoldDefine();
   void onFoldLevelMenu(bool fold, NSView* anchor);
   void onFoldToggle();
   void onFileInfo();
   void onSamples(NSView* anchor);
   void panelClosedByUser();

   NSString* debugFieldInfo() const;   // SelfTest
   bool debugPickFileType(NSString* label);   // SelfTest: choose in the File Type list
   int caretRecordIndex() const { return engine.caretRecordRegIndex; }
   int caretFieldIndex() const { return engine.caretFieldIndex; }
   const vector<RecordInfo>& recInfoList() const { return engine.recordInfo(); }

private:
   // File Type Info
   struct FileTypeInfo {
      string fileType{};
      wstring fileLabel{};
   };

   // Doc Info (+ bufferId / docPtr: NPPN_FILECLOSED and split-view panes)
   struct DocInfo {
      wstring fileName{};
      string docType{};
      string docDelim{};     // raw delimiter of docType (getFileDelim(.., true))
      string docTheme{};
      string foldStructType{};
      bool folded{};
      intptr_t bufferId{};
      intptr_t docPtr{};
      int savedLang{ -1 };   // language before detachLexer() (-1: untouched)
   };

   VizEngine engine{ config() };        // the current editor
   VizEngine otherEngine{ config() };   // the other split-view pane
   intptr_t otherDocPtr{}, otherFirstVisible{ -1 };

   bool created{}, panelMounted{}, unlexed{}, utf8Config{}, themeEnabled{}, fieldEnabled{};
   bool rendering{}, flashing{}, styleCheckPending{};
   vector<FileTypeInfo> vFileTypes{};
   vector<DocInfo> vDocInfo{};

   void create();
   bool detectFileType(string& fileType);
   const wstring getCurrentFileName();
   DocInfo* currentDocInfo();
   void setDocInfo(bool bDocType, string val);
   bool getDocTheme(wstring& theme);
   string getDocFoldStructType();
   bool getDocFolded();
   void setDocFileType(string fileType);
   void setDocTheme(string theme, string fileType = "");
   void setDocFoldStructType(string foldStructType);
   void setDocFolded(bool bFolding);
   void setADFTCheckbox();
   void setDefaultBackground();
   void setShowCalltip();

   void enableThemeList(bool enable);
   void syncListFileTypes();
   void syncListThemes();
   void enableFieldControls(bool enable);

   void clearVisualize(bool sync = true);
   void detachLexer();
   void restoreLanguage();
   int loadUsedThemes();
   int loadLexer();
   void clearLexer() { engine.clearLexer(); }
   void visualizeTheme();
   void renderOtherView(bool force);

   void displayCaretFieldInfo(const intptr_t startLine, const intptr_t endLine);
   void clearCaretFieldInfo();
   void moveToFieldEdge(const int fieldIdx, bool jumpTo, bool rightEdge, bool hilite);
   void flashCaret();

   string detectFoldStructType(string fileType);
   void applyFolding(string fsType);
   void removeFolding();
   void enableFoldableControls(bool bFoldable);
   void enableFoldedControls(bool bFolded);
   void toggleFolding();
   void expandFoldLevel(bool bExpand, int level);
};

NestedDSVPanel& dsvPanel();
