// NppCommandDispatcher.h — the macOS counterpart of Notepad_plus::command
// (PowerEditor/src/NppCommands.cpp:157 — the single IDM_ switch every menu,
// toolbar, accelerator, plugin and title-bar click flows through) plus the
// enablement half of Notepad_plus::dynamicCheckMenuAndTB / checkDocState
// (Notepad_plus.cpp:2750+) via NSMenuItemValidation (the AppKit equivalent
// of WM_INITMENUPOPUP → enableCommand).
//
// It also builds the menus ported so far (Phase 11: File 1:1 with the
// IDR_M30_MENU resource + the default accelerator table Parameters.cpp:108-
// 134; View keeps the Phase-10 dual-view items until Phase 13 builds it 1:1),
// handing each item its Windows command id as the NSMenuItem tag — the
// same "menu id == command id" identity Windows uses.
//
// Commands whose underlying machinery has not landed yet dispatch to
// documented stubs naming their phase (same switch shape as Windows, case
// bodies deferred) — the menu structure, enablement and wiring are the
// Phase-11 deliverable.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <string>   // std::wstring (doOpen: parameter)
#include <vector>   // std::vector<BufferViewInfo> (fileCloseAllGiven: — Phase 23)
#include "Parameters.h"  // Session/sessionFileInfo (Session category — Phase 24)
#include "NppMacro.h"    // NppMacroRecorder + MacroStatus (Macro category — Phase 43)

#import "NppMenuBarView.h"
#import "NppViewManager.h"
#import "NppSpecialView.h" // Phase 104 — the special-view state (VisibleGUIConf port)

#import "menuCmdID.h" // all IDM_* command ids (vendored byte-identical)

class LastRecentFileList;
class AutoCompletion;	// NppAutoCompletion.h (Phase 40 — AutoCompletion category)
class NppPluginsManager;	// NppPluginsManager.h (Phase 64 — Plugins category)
struct FindOption;	// NppFinder.h (Phase 29 — findInFinderFilesFrom:options:)
@class NppStatusItemController;	// Phase 70 — the tray icon (trayIconControler port)
@class NppFindDialog;
@class NppFindCharsInRangeDialog;	// Phase 29
@class NppColumnEditorDialog;
@class NppStyleConfigDialog;	// Phase 30
@class NppPreferenceDialog;	// Phase 51 — the Preferences dialog shell
@class NppGoToLineDialog;		// Phase 32
@class NppHashFromTextDialog;	// Phase 31
@class NppHashFromFilesDialog;	// Phase 31
@class NppDebugInfoDialog;		// Phase 31
@class NppCmdLineArgsDialog;	// Phase 31
@class NppFindInFinderDialog;		// Phase 29
@class NppSearchResultWindow;
@class NppDockingManager;
@class NppUserDefineDialog;	// Phase 39
@class NppFunctionListPanel;	// Phase 41
@class NppShortcutMapperDialog;	// Phase 45
@class NppRunDialog;		// Phase 60
@class NppPluginsAdminDialog;	// Phase 65 — Plugins Admin (Settings menu)

NS_ASSUME_NONNULL_BEGIN

// The accelerator table (Parameters.cpp's winKeyDefs, the macros, the Run
// commands and the plugin commands) translated to Cocoa: Ctrl→⌘, Alt→⌥,
// Shift→⇧, function keys via the \uF7xx character (same caveat as Phase 10: bare
// F-keys need "Use F1, F2 as standard function keys"). Returns the IDM_ id for a
// key event, 0 when no entry matches — the shell content view calls this from
// performKeyEquivalent:, the AppKit slot matching Windows' accelerator pre-pass
// before key dispatch.
//
// The table is the model, rebuilt row by row (Accelerator::updateShortcuts,
// shortcut.cpp:709-838), so a re-bound or cleared Shortcut Editor row changes
// what dispatches (Phase 45). A built-in row that is still on its shipped default
// renders through the port's curated table (see kAccels in the implementation),
// which is where the documented macOS adaptations of untranslatable Windows keys
// live.
NSInteger NppAcceleratorCommandForEvent(NSEvent *event);

// Accelerator::updateShortcuts (shortcut.cpp:709-838) — rebuilds that one table
// from the model. Accelerator::init (:840-868 of the reference's header, whose
// body is a single updateShortcuts() call) is the startup call; the Shortcut
// Editor and the macro commands call it after they changed a key binding.
FOUNDATION_EXPORT void NppAcceleratorUpdate(void);

// Top-level menu positions — resource.h:790-802 MENUINDEX_*, matching the
// IDR_M30_MENU POPUP order (Notepad_plus.rc:443+). The host's stale
// MENUINDEX_FORMAT slot was replaced by Encoding when the Format menu was
// dissolved in 8.x; the rc order is authoritative.
enum NppMenuIndex
{
	NppMenuIndexFile     = 0,
	NppMenuIndexEdit     = 1,
	NppMenuIndexSearch   = 2,
	NppMenuIndexView     = 3,
	NppMenuIndexEncoding = 4,
	NppMenuIndexLanguage = 5,
	NppMenuIndexSettings = 6,
	NppMenuIndexTools    = 7,
	NppMenuIndexMacro    = 8,
	NppMenuIndexRun      = 9,
	NppMenuIndexPlugins  = 10,
	NppMenuIndexWindow   = 11,
	NppMenuIndexHelp     = 12,
};

@interface NppCommandDispatcher : NSObject <NSMenuItemValidation, NppMenuBarViewDelegate, NSMenuDelegate>

// PORT SEAM (Phase-22 suite): when set, the file-status confirm boxes
// (doReloadOrNot/doCloseOrNot + the two "Monitoring problem" boxes) call this
// instead of presenting a modal panel; returns IDYES(6)/IDNO(7)/IDOK(1).
// Declared on the main interface (a category property would have no storage).
@property (nonatomic, copy, nullable) NSInteger (^fileStatusConfirmHandler)(NSString *text, NSString *title);

// PORT SEAM (Phase-23 suite): when set, the batched-file-ops boxes (the
// DoSaveOrNot single/multi box, the DoSaveAll confirm box, the DoDeleteOrNot
// box and the Rename-Current-Tab input panel) call this instead of presenting
// a modal panel. Returns NSAlert-style button returns: First=Yes/OK,
// Second=No / "Always yes" (Save All box), Third=Cancel, Fourth="Yes to all",
// Fifth="No to all" (the 5-button DoSaveOrNotBox maps IDYES/IDNO/IDCANCEL/
// IDRETRY/IDIGNORE onto First..Fifth).
@property (nonatomic, copy, nullable) NSInteger (^fileOpsConfirmHandler)(NSString *text, NSString *title);

// PORT SEAM (Phase-44 suite): Notepad_plus::addCurrentMacro's modal Shortcut
// popup (Notepad_plus.cpp:5965 `if (ms.doDialog() != -1)`), and since Phase 60
// the Run dialog's Save... popup too (RunDlg.cpp:428 `if (uc.doDialog() != -1)`).
// Installed, the popup is not shown: the handler receives the MacroShortcut or
// UserCommand the command is about to offer — edit it the way the popup's
// controls do (name, Ctrl/Alt/Shift, key) —
// and its return value is the popup's result (0 = OK, -1 = Cancel, the two
// EndDialog codes addCurrentMacro tests). nil = the popup is shown (normal use).
@property (nonatomic, copy, nullable) NSInteger (^shortcutPopupHandler)(Shortcut *shortcut);

// PORT SEAM (Phase-45 suite): the modal Shortcut Editor of the three
// IDM_SETTING_SHORTCUT_MAPPER* commands (NppCommands.cpp:3502-3512 builds the
// ShortcutMapper on the stack, inits it with the tab to show and runs its modal
// dialog box). Installed, the dialog is not run modally: the handler receives the
// dialog the command just built — with its initial tab and its dispatcher wired —
// and drives its controls and handlers directly. nil = the modal loop runs.
@property (nonatomic, copy, nullable) void (^shortcutMapperHandler)(NppShortcutMapperDialog *dialog);

// PORT SEAM (Phase-44 suite): the two Security Warning boxes of the
// shortcuts.xml integrity gate (NppBigSwitch.cpp:1700-1710 and :1726-1736).
// Installed, the gate calls this instead of messageBoxOk:; the read-only
// "review the file" open still happens first, exactly where the reference puts
// it, so the suite sees both the box's text and the opened document.
@property (nonatomic, copy, nullable) void (^shortcutsXmlWarningHandler)(NSString *text, NSString *title);

// PORT SEAM (Phase-47 suite): the addRootFolder super-folder guard box
// (fileBrowser.cpp:1087-1093 — messageBox("FolderAsWorspaceSubfolderExists",
// $STR_REPLACE$ = the folder, "Folder as Workspace adding folder problem")).
// Installed, the box is not shown: the handler receives the body and the title
// the reference would have shown, and addRootFolder still returns without
// adding the root.
@property (nonatomic, copy, nullable) void (^subfolderExistsHandler)(NSString *text, NSString *title);

// PORT SEAM (Phase-72 suite): the ContextMenuXmlEditWarning box of
// IDM_SETTING_EDITCONTEXTMENU (NppCommands.cpp:3529-3532). Installed, the
// command calls this instead of running the modal, and the contextMenu.xml
// open + switch that follows it still happens — the suite sees the box's text
// and the opened document, like the shortcuts.xml gate's seam above.
@property (nonatomic, copy, nullable) void (^editContextMenuWarningHandler)(NSString *text, NSString *title);

// PORT SEAM (Phase-23 suite): the text the Rename-Current-Tab panel returns
// while fileOpsConfirmHandler is installed (the block carries the button,
// this carries the field — the reference StringDlg returns both).
@property (nonatomic, copy, nullable) NSString *fileOpsInputAnswer;

// PORT SEAM (Phase-23 suite): the path the Rename save panel returns while
// fileOpsConfirmHandler is installed (nil = the panel was cancelled).
@property (nonatomic, copy, nullable) NSString *fileOpsRenameAnswer;

// PORT SEAM (Phase-101 suite): the Save As panel, answered by a block instead of by
// a user. The block is handed the name the panel opens with — the buffer's own name
// with the extension the reference's filter combo owns, which is the first half of
// the rule — and answers what the user left in the field (nil = Cancel), which the
// second half then runs on: "Add file extension if missing"
// (CustomFileDialog.cpp:503-536). The two halves are only provable together, and no
// suite can type into a real panel. nil in normal use, where the panel is shown.
@property (nonatomic, copy, nullable) NSString *(^saveAsPanelHandler)(NSString *proposedName);

// Phase 25 — the Find dialog controller (Notepad_plus.h:388 _findReplaceDlg).
// The object always exists (like the Windows member object); its window is
// created on the first doDialog — isCreated gates Find Next/Previous exactly
// like the reference's isCreated() checks (NppCommands.cpp:1608).
@property (nonatomic, readonly) NppFindDialog *findDialog;

// Phase 29 — the single FindCharsInRangeDlg / FindInFinderDlg member objects
// (the reference's by-member dialog semantics, NppCommands.cpp:1913 +
// NppBigSwitch.cpp findInFinderFromPanel). Created lazily on first use.
@property (nonatomic, readonly, nullable) NppFindCharsInRangeDialog *findCharsInRangeDialog;
@property (nonatomic, readonly, nullable) NppFindInFinderDialog *findInFinderDialog;

// Phase 30 — the ColumnEditorDlg member object (NppCommands.cpp:1939
// IDM_EDIT_COLUMNMODE; the reference's _colEditorDlg, Notepad_plus.h:362).
// Created lazily on first use.
// Phase 30 — the ColumnEditorDlg member object (NppCommands.cpp:1939
// IDM_EDIT_COLUMNMODE; the reference's _colEditorDlg, Notepad_plus.h:362).
// Created lazily on first use.
@property (nonatomic, readonly, nullable) NppColumnEditorDialog *columnEditorDialog;

// Phase 38 — the WordStyleDlg member object (NppCommands.cpp:3903-3918
// IDM_LANGSTYLE_CONFIG_DLG; the reference's _configStyleDlg, Notepad_plus.h:
// 363). Created lazily on first use, and it owns the Style Configurator's
// apply path (which calls back into updateScintillasThemeChange: and
// setupColorSampleBitmapsOnMainMenuItems).
@property (nonatomic, readonly, nullable) NppStyleConfigDialog *styleConfigDialog;

// Phase 51 — the PreferenceDlg member object (Notepad_plus.h:364, init
// Notepad_plus.cpp:366; IDM_SETTING_PREFERENCE opens it with doDialog,
// NppCommands.cpp:3514-3524). Created lazily on first use like the reference's
// member: the shell itself is created on the first doDialog and never destroyed,
// so the dialog keeps its position, its selected page and its window between
// Settings ▸ Preferences visits.
@property (nonatomic, readonly, nullable) NppPreferenceDialog *preferenceDialog;
// Phase 55 — the reference's `_preference.isCreated()` /
// `_configStyleDlg.isCreated()` existence gates (NppBigSwitch.cpp:343,
// Notepad_plus.cpp:8847): "the dialog's window exists". The accessors above
// create on demand, so a caller that asks them for EXISTENCE would always get
// a dialog; the dark-mode paths ask these instead.
@property (nonatomic, readonly) BOOL preferenceDialogIsCreated;
@property (nonatomic, readonly) BOOL styleConfigDialogIsCreated;

// ---- Phase 52: the main-window messages Preferences ▸ Margins/Border/Edge
// posts. The page's ::SendMessage(::GetParent(_hParent), NPPM_*, …) calls are
// the reference's way of reaching Notepad_plus::run_dlgProc, i.e. this class;
// each method below *is* that handler, verbatim except that the message id
// becomes the selector.
// NppBigSwitch.cpp:4174-4194 — NPPM_INTERNAL_LINENUMBER /
// NPPM_INTERNAL_SYMBOLMARGIN. Both are *toggles* (hasMarginShown decides), and
// the page relies on the UI state already matching _svp when it posts.
- (void)toggleMarginShown:(NppMarginNumber)whichMargin;
// NppBigSwitch.cpp:4207-4222 — NPPM_INTERNAL_FOLDSYMBOL{SIMPLE,ARROW,CIRCLE,
// BOX,NONE}: setMakerStyle on both views.
- (void)setFoldSymbolStyle:(folderStyle)style;
// NppBigSwitch.cpp:3632-3669 — NPPM_INTERNAL_ENABLECHANGEHISTORY, incl. the
// handler's stopActionUntilNextSession static and its three enableCommand
// calls (the port answers those from validateMenuItem:, so the state is read
// from _svp there instead of being pushed).
- (void)applyChangeHistoryEnabled;
// NppBigSwitch.cpp:2020-2026 — NPPM_SETEDITORBORDEREDGE.
- (void)setEditorBorderEdge:(BOOL)withBorderEdge;

// ---- Phase 54: Preferences ▸ Editing 1 / Editing 2 ------------------------
// Every method below is one NppBigSwitch.cpp handler for a message the two
// Editing pages post; the page writes the _svp/_nppGUI field first, exactly
// like the reference page does.

// NppBigSwitch.cpp:2005-2011 — NPPM_SETSMOOTHFONT: SCI_SETFONTQUALITY
// (DEFAULT vs LCD_OPTIMIZED) on both views, from svp._doSmoothFont.
- (void)applySmoothFont;
// NppBigSwitch.cpp:2127-2133 — NPPM_INTERNAL_SETCARETBLINKRATE:
// SCI_SETCARETPERIOD from nppGUI._caretBlinkRate on both views.
- (void)applyCaretBlinkRate;
// NppBigSwitch.cpp:1977-2003 — NPPM_INTERNAL_SETCARETWIDTH: the three-way
// _caretWidth branch (0-3 line, 4 Block, 5 Block After) on both views.
- (void)applyCaretWidth;
// NppBigSwitch.cpp:2013-2018 — NPPM_INTERNAL_CARETLINEFRAME: SCI_SETCARETLINEFRAME
// with the slider's lParam width on both views.
- (void)applyCaretLineFrameWidth:(NSInteger)width;
// NppBigSwitch.cpp:4151-4172 — NPPM_INTERNAL_HILITECURRENTLINE: the current
// line element colour from the "Current line background colour" styler (or its
// reset) + the frame width (only in FRAME mode) on both views.
- (void)applyHiliteCurrentLine;
// NppBigSwitch.cpp:2028-2040 — NPPM_INTERNAL_VIRTUALSPACE: SCI_SETVIRTUALSPACEOPTIONS
// from svp._virtualSpace on both views.
- (void)applyVirtualSpace;
// NppBigSwitch.cpp:2042-2048 — NPPM_INTERNAL_SCROLLBEYONDLASTLINE:
// SCI_SETENDATLASTLINE from svp._scrollBeyondLastLine on both views.
- (void)applyScrollBeyondLastLine;
// NppBigSwitch.cpp:2744-2761 — NPPM_INTERNAL_LINECUTCOPYWITHOUTSELECTION.
// Windows pushes enableCommand(IDM_EDIT_CUT/COPY); the port's menu and toolbar
// answer those from the same svp flag live (isCommandEnabled:/validateMenuItem:),
// so the seam only has to refresh the toolbar cells.
- (void)applyLineCopyCutWithoutSelection;
// NppBigSwitch.cpp:2763-2769 — NPPM_INTERNAL_DISABLESELECTEDTEXTDRAGDROP:
// SCI_SETDRAGDROPENABLED(!svp._disableSelectedTextDragDrop) on both views.
- (void)applyDisableSelectedTextDragDrop;
// NppBigSwitch.cpp:2050-2083 — NPPM_INTERNAL_CHANGESELECTTEXTFORGROUND: the
// three selection-text element colours from the "Selected text colour" styler
// (or their resets) on both views + the Style Configurator sync when open.
- (void)applySelectedTextForeground;
// NppBigSwitch.cpp:4196-4205 — NPPM_INTERNAL_LWDEF/LWALIGN/LWINDENT:
// SCI_SETWRAPINDENTMODE from svp._lineWrapMethod on both views.
- (void)applyLineWrapMethod;
// NppBigSwitch.cpp:2119-2125 — NPPM_INTERNAL_SETMULTISELECTION:
// SCI_SETMULTIPLESELECTION from svp._multiSelection on both views.
- (void)applyMultiSelection;
// NppBigSwitch.cpp:3611-3616 — NPPM_INTERNAL_CRLFFORMCHANGED: setCRLF on both
// views (the -1 argument re-reads the "EOL custom color" styler).
- (void)applyCrlfFormChanged;
// NppBigSwitch.cpp:3618-3629 — NPPM_INTERNAL_NPCFORMCHANGED:
// setNpcAndCcUniEOL on both views + updateFinderScintillaForNpc(onlyColor)
// when svp._npcShow.
- (void)applyNpcFormChanged;
// NppBigSwitch.cpp:2097-2117 — NPPM_INTERNAL_SETNPC. The include-CcUniEol
// control passes IDC_CHECK_NPC_INCLUDECCUNIEOL as wParam and the handler then
// only re-runs showCcUniEol; every other wParam (0 at startup) runs both the
// CcUniEol re-show (when the flag is on) and the full showNpc + finder update.
- (void)applySetNpcFromIncludeCcCtrl:(BOOL)fromIncludeCcUniEolCtrl;
// ScintillaEditView.cpp:844 (WM_RBUTTONDOWN subclass) and :684 (WM_CHAR) read
// svp._rightClickKeepsSelection / _npcNoInputC0 live on every event; the
// port's filters live on the views' content views, so these two seams push
// the current value to both views (same effective state, documented
// adaptation — docs/PLATFORM_MAPPING.md).
- (void)applyRightClickKeepsSelection;
- (void)applyNpcNoInputC0;
// NppBigSwitch.cpp:3687-3709 — NPPM_INTERNAL_CRLFLAUNCHSTYLECONF /
// NPPM_INTERNAL_NPCLAUNCHSTYLECONF: command(IDM_LANGSTYLE_CONFIG_DLG) +
// goToSection(L"Global Styles:<style name>").
- (void)openStyleConfigSection:(const wchar_t *)sectionNames;
// NppBigSwitch.cpp:3891-3949 — NPPM_INTERNAL_EDGEMULTISETSIZE.
- (void)applyEdgeMultiSetSize;
// NppBigSwitch.cpp:4075-4092 — NPPM_INTERNAL_UPDATETEXTZONEPADDING.
- (void)updateTextZonePadding;
// preferenceDlg.cpp:3162 — the border-width slider's ::SendMessage(…, WM_SIZE,
// 0, 0), i.e. the main window's layout pass for the document area.
- (void)relayoutDocumentArea;

// ---- Phase 58 — clickable-link seams (Preferences ▸ Cloud & Link) ----------
// NppBigSwitch.cpp:4045-4071 — NPPM_INTERNAL_UPDATECLICKABLELINKS. The
// Cloud page's Enable toggle posts wParam 0 (scan) or 1 (clear); the
// ScintillaEditView/GoToLineDlg sites pass a view pointer (the port's
// keyboard seams drive the scan through the SCN_PAINTED bridge instead).
- (void)updateClickableLinks:(NSInteger)wParam;
// NppBigSwitch.cpp:3671-3677 — NPPM_INTERNAL_CLEANBRACEMATCH: the Performance
// page's Brace match disable clears the guide + bad-lighting on both views.
- (void)cleanBraceMatch;
// NppBigSwitch.cpp:3680-3684 — NPPM_INTERNAL_CLEANSMARTHILITING: same page's
// Smart highlighting disable clears SCE_UNIVERSAL_FOUND_STYLE_SMART.
- (void)cleanSmartHiliting;
// NppBigSwitch.cpp:4105-4121 — NPPM_INTERNAL_DOCMODIFIEDBYREPLACEALL: when
// the replace-all target is the active buffer, re-scan its links, then the
// message's own NPPN_GLOBALMODIFIED plugin notify (Phase 64).
- (void)docModifiedByReplaceAllForBuffer:(Buffer *)buf;

// Native MessageBox equivalent (messageBoxOk semantics: OK button, info).
// A MB_YESNO box (the reference's messageBox(..., MB_YESNO)), answered by the
// fileOps seam when a suite installed it. IDYES / IDNO.
- (NSInteger)messageBoxYesNo:(NSString *)text title:(NSString *)title;

// GetMenuString(MF_BYCOMMAND): the main menu's own label for a command id, with
// the accelerator text stripped (nil when no item carries that id).
- (NSString *)menuTitleForCommandId:(NSInteger)cmdID;

- (void)messageBoxOk:(NSString *)text title:(NSString *)title;

// The self-test seam for the box above. NativeLangSpeaker::messageBox is the
// reference's door and the port's C++ host answers it (NppNotepadPlusHost::
// messageBoxOk, whose hostOkHandler seam the pre-existing suites use), but the
// App-layer pages need the same door from Objective-C++. Installed,
// -messageBoxOk:title: records instead of running the modal, so a suite can
// drive a page's message-box branch without blocking (Phase 56 ▸ Language's
// "LanguageMenuCompactWarning"). nil = the modal, i.e. the shipping behaviour.
@property (nonatomic, copy, nullable) void (^messageBoxOkNoticeHandler)(NSString *text,
                                                                       NSString *title);

// ---- Phase 52: Preferences ▸ New Document's two combo fillers ---------------
// getNameStrFromCmd (shortcut.cpp:455-514) — the menu-string half of it: the
// reference's GetMenuString(m, cmd, MF_BYCOMMAND) plus its '&'/'\t' strip. The
// port builds every menu title from the same English menu strings *without* the
// markers, so its title is already the stripped form. nil is the reference's
// "nbChar == 0" (no menu item carries that id), which makes the caller skip the
// entry exactly like the reference's `if (str.length() > 0)`.
- (nullable NSString *)nameStrForCommand:(NSInteger)cmdID;
// NppParameters::langTypeToCommandID (Parameters.cpp:8555-8812) — the port's
// Phase-13 table (nppLangTypeToCommandID, NppCommandDispatcher.mm). -1 is the
// reference's L_SEARCHRESULT answer, and the page's `cmdID != -1` gate.
- (NSInteger)commandIdForLangType:(LangType)langType;

// ---- Phase 56: Default Directory / Recent Files History / Language /
//            Indentation / Highlighting -------------------------------------
// The nine ::SendMessage(::GetParent(_hParent), NPPM_*, …) the five new pages
// post, one method each (the pages themselves are NppPreferenceDialog.mm).
// NppBigSwitch.cpp:4094-4101 — NPPM_INTERNAL_REFRESHWORKDIR: re-derive the
// working directory from the active document through Notepad_plus::setWorking-
// Dir's policy (:7351-7364), which the port has as NppParameters::setWorkingDir.
- (void)refreshWorkingDir;
// NppBigSwitch.cpp:3885-3889 — NPPM_INTERNAL_SETTING_HISTORY_SIZE.
- (void)applyRecentFileHistorySize;
// NppBigSwitch.cpp:3957-3961 — NPPM_INTERNAL_RECENTFILELIST_UPDATE.
- (void)updateRecentFileListMenu;
// NppBigSwitch.cpp:3951-3955 — NPPM_INTERNAL_SET_TAB_SETTINGS: setTabSettings
// on the *active* view only, with the active buffer's own Lang.
- (void)applyTabSettingsToActiveView;
// NppBigSwitch.cpp:2090-2095 — NPPM_INTERNAL_SETWORDCHARS: _mainEditView.
// setWordChars() + _subEditView.setWordChars(). The Delimiter page drives it
// after every word-characters write (default/custom radio and the custom edit).
- (void)applyWordCharsToBothViews;
// NppBigSwitch.cpp:3572-3576 / :3578-3583 / :3585-3589 — the three indicator
// clears the Highlighting page drives.
- (void)clearSmartHighlightIndicator;
- (void)clearTagMatchIndicators;
- (void)clearTagAttrIndicator;
// NPPM_INTERNAL_SQLBACKSLASHESCAPE (:4472-4502) — the open-file sweep.
- (void)applySqlBackslashEscapeToOpenFiles;
// The Language page's menu surgery (preferenceDlg.cpp:5030-5036: NPPM_INTERNAL
// _GETMENU + DeleteMenu/InsertMenu + DrawMenuBar). The port's Language menu is
// built on demand from the model, so the whole of it is dropping the cached
// menu — the next build re-reads _excludedLangList (Tier-2).
- (void)invalidateLanguageMenu;
// The self-test seam for Notepad_plus.cpp:278-282's launch-time pick (see
// languageMenuIsCompactAtLaunch): -1 is the unlatched state, the next build
// reads _isLangMenuCompact; anything else pins the layout, which lets a suite
// drive both rc resources and the excluded filter through them without a
// relaunch.
- (void)setLangMenuCompactAtLaunchSnapshot:(NSInteger)snapshot;

// WM_UPDATESCINTILLAS (NppBigSwitch.cpp:2592) — re-lex + restyle both views
// and repaint the tab bars from the (possibly new) theme. `themeChanged` is
// the reference's doChangePanel (dark-mode docking refresh — Tier-3).
- (void)updateScintillasThemeChange:(BOOL)themeChanged;

// Notepad_plus.cpp:2871 setupColorSampleBitmapsOnMainMenuItems — the colour
// samples on the Mark-style (Search menu) and tab-colour (View > Tab) items.
// Called at boot (Notepad_plus.cpp:549) and on WM_UPDATEMAINMENUBITMAPS.
- (void)setupColorSampleBitmapsOnMainMenuItems;

// Phase 31 — the eight Tools-menu digest dialog members (the reference's
// _md5FromTextDlg ... _sha512FromFilesDlg, Notepad_plus.h; NppCommands.cpp:
// 3585-3681) + the Help-menu _debugInfoDlg/_cmdLineArgsDlg members
// (NppCommands.cpp:3740/3809). The hash accessors take the IDM_TOOL_*_
// GENERATE (text family) / *_GENERATEFROMFILE (files family) command id and
// create the member lazily. WindowsDlg is created fresh per invocation like
// the reference's stack object (NppCommands.cpp:4126) — no accessor.
- (NppHashFromTextDialog *)hashFromTextDialog:(NSInteger)cmdID;
- (NppHashFromFilesDialog *)hashFromFilesDialog:(NSInteger)cmdID;
@property (nonatomic, readonly, nullable) NppDebugInfoDialog *debugInfoDialog;
@property (nonatomic, readonly, nullable) NppCmdLineArgsDialog *cmdLineArgsDialog;

// Phase 32 — the GoToLineDlg member object (NppCommands.cpp:1904-1910
// IDM_SEARCH_GOTOLINE; the reference's _goToLineDlg, Notepad_plus.cpp:808).
// Created lazily on first use; the AppDelegate's updateStatusBar drives its
// updateLinesNumbers while visible (Notepad_plus.cpp:4698-4701).
@property (nonatomic, readonly, nullable) NppGoToLineDialog *goToLineDialog;

// Phase 60 — the RunDlg member object (NppCommands.cpp:2953-2961 IDM_EXECUTE;
// the reference's _runDlg, Notepad_plus.h:300). Created lazily on first use,
// like the reference's `if (!_runDlg) _runDlg = new RunDlg(); … doDialog()`.
@property (nonatomic, readonly, nullable) NppRunDialog *runDialog;

// Phase 27 — IDM_SEARCH_FINDINCREMENT (NppCommands.cpp:1589) reaches the
// incremental search bar through this block (the shell owns the band's
// layout; the AppDelegate installs it). The block is the reference's
// FindIncrementDlg::display() + the accelerator re-entry (:6700-6710):
// hidden → seed from the selection + show; shown → focus the field or
// repeat the search. nil = no band installed (headless test hosts).
@property (nonatomic, copy, nullable) void (^incrementalSearchToggle)(void);

// Phase 53 — the saveGUIParams toolbar slice (Notepad_plus.cpp:985-986:
// _toolbarShow = the rebar band's visibility, _tbIconInfo._tbIconSet =
// ToolBar::getState()) runs through this block right before the ToolBar
// GUIConfig writer in quitSessionTail — the band lives in the App layer.
@property (nonatomic, copy, nullable) void (^toolbarExitSync)(void);

// Phase 26 — the hidden scratch editor (FileManager's _pscratchTilla,
// installed by the AppDelegate right after its creation). Replace All in
// Opened Documents runs the per-buffer replace loop on it — the port's role
// merge of the reference's separate _invisibleEditView (Notepad_plus.h:326,
// "for searches"); FileManager::init receives the same view (Buffer.h:130).
@property (nonatomic, weak, nullable) NppEditorView *scratchEditor;

// Phase 29 — the docking manager (installed by the AppDelegate right after
// its creation, same time as the finder creators). "Close these search
// results" (NPPM_INTERNAL_REMOVEFINDER) removes the volatile panel from it.
@property (nonatomic, weak, nullable) NppDockingManager *docking;

// Phase 28 — PORT SEAM (suite + QA): when YES the Find/Replace in Files flows
// keep the Progress window off screen. The flows still call the panel's whole
// API, but an unopened panel is inert — every setter is a no-op and
// isCancelled stays NO (the reference's Progress with _hwnd == NULL,
// FindReplaceDlg.cpp:7032). The startup suite runs the real flows without
// pumping a modal session; the QA hooks use it to keep the shots focused.
@property (nonatomic, assign) BOOL progressPanelSuppressed;

// Phase 29 — the CF_NPPTEXTLEN counterpart (clipboardFormats.h:23
// "Notepad++ Binary Length"): the custom pasteboard type the Paste Special
// binary commands (IDM_EDIT_COPY/CUT/PASTE_BINARY, NppCommands.cpp:555-705)
// store alongside the raw bytes, carrying the byte count as the same
// unsigned-long binary payload the Win32 clipboard format holds.
OBJC_EXPORT NSPasteboardType const NppBinaryLengthPasteboardType;

// Phase 29 — "Find in these search results..." (the Search results panel's
// context menu, NPPM_INTERNAL_FINDINFINDERDLG FindReplaceDlg.cpp:6505-6513):
// opens the Find-in-Finder dialog with the panel as the source. Find All
// runs the findInFinderFiles flow (Notepad_plus.cpp:2183-2266) into a new
// volatile finder panel.
- (void)findInFinderFromPanel:(NppSearchResultWindow *)panel;
// Notepad_plus.cpp:2183-2266 findInFinderFiles — the scan itself (the
// dialog's Find All hop, WM_FINDALL_INCURRENTFINDER). Public for the suite.
- (void)findInFinderFilesFrom:(NppSearchResultWindow *)source options:(FindOption *)opt;
// NPPM_INTERNAL_REMOVEFINDER (FindReplaceDlg.cpp:6409-6416) — "Close these
// search results": volatile panels only (DMMHIDE + setClosed(true)).
- (void)removeFinderPanel:(NppSearchResultWindow *)panel;

- (instancetype)initWithWindow:(NSWindow *)window
                   viewManager:(NppViewManager *)viewManager NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

// Notepad_plus.h:246-247 (_mainEditView/_subEditView reached through
// _pEditView) — the view pair the plugin host's two NppData handles are the
// same objects (Phase 64). Public for Sources/App/NppPluginMessages.mm, the
// doorway the bundles and the other NPPN_* seams come through.
- (NppViewManager *)viewManager;

// Notepad_plus::command (NppCommands.cpp:157).
- (void)command:(NSInteger)cmdID;

// Phase 104 — the special-view state: the reference's _beforeSpecialView
// (Notepad_plus.h:383, VisibleGUIConf at :111-131), read-only here. The
// toggles that write it are the three command cases' alone; the suites and
// qa/phase104's seam read it.
- (const NppVisibleGUIConf *)beforeSpecialView;

// Posted after every -command: completes. Windows refreshes the toolbar/menu
// state right after the WM_COMMAND handler runs (checkDocState after
// fileClose, checkUndoState after SCN_MODIFIED, ...); the toolbar subscribes
// (the menus re-validate themselves on every open via validateMenuItem:).
FOUNDATION_EXPORT NSNotificationName const NppCommandDidDispatchNotification;

// Toolbar-side enable+check query — the TOOLBAR branch of enableCommand +
// TB_CHECKBUTTON. Runs the same validateMenuItem: switch (the single
// enablement source, mirroring dynamicCheckMenuAndTB feeding both menu and
// toolbar on Windows) over an ephemeral item.
- (void)commandState:(NSInteger)cmdID enabled:(nullable BOOL *)enabled checked:(nullable BOOL *)checked;

// The menu label of a command id anywhere in the menu tree — Windows
// getNameStrFromCmd (shortcut.cpp:455) reads it via GetMenuString on the
// main menu; it is the toolbar tooltip text (TTN_GETDISPINFO,
// NppNotification.cpp:1282). nil when the id has no menu item.
- (nullable NSString *)commandTooltip:(NSInteger)cmdID;

// Notepad_plus::fileNew (NppIO.cpp:2416).
- (void)fileNew;
// Notepad_plus::doOpen (NppIO.cpp:213) — Phase 19. Opens (or focuses, via
// the getBufferFromName dedup) one path: unsupported-name check, full-path
// resolution, create-new-file prompt, FileManager::loadFile (encoding
// auto-detect + html/xml declaration scan inside), read-only flag,
// loadBufferIntoView. Returns the buffer id, BUFFER_INVALID on any abort.
// The Windows .lnk resolution / raw-namespace / session&workspace-file
// branches are documented in the body; the snapshot parameters
// (backupFileName/file-name timestamp) arrive with Phase 24.
- (BufferID)doOpen:(const std::wstring &)fileName;
// Full reference signature (NppIO.h:193) — the snapshot branch: a non-null
// backupFileName that exists loads the buffer content from the backup file
// (dirty, snapshot-backed); the 1-arg form calls this with (NO, NO, -1,
// nullptr, {}).
- (BufferID)doOpen:(const std::wstring &)fileName
       isRecursive:(BOOL)isRecursive
        isReadOnly:(BOOL)isReadOnly
          encoding:(int)encoding
    backupFileName:(nullable const wchar_t *)backupFileName
         timestamp:(NppFileTime)fileNameTimestamp;
// Notepad_plus::isFileSession (NppIO.cpp:2435) — the user-defined session
// extension (NppGUI::_definedSessionExt, factory empty = always false).
- (BOOL)isFileSession:(const std::wstring &)fileName;
// Notepad_plus::fileOpen (NppIO.cpp:2390) — multi-select NSOpenPanel (the
// native counterpart of CustomFileDialog with the "All types" .* filter),
// doOpen per pick, switchToFile to the last one opened.
- (void)fileOpen;
// Notepad_plus::fileReload (NppIO.cpp:2427) + doReload (:588) — reload the
// active buffer from disk; the dirty-discard confirmation is the DocReload-
// Warning MB_YESNO box (NSAlert).
- (BOOL)fileReload;
// Notepad_plus::dropFiles (Notepad_plus.cpp:4704) — WM_DROPFILES port. The
// Windows point→window resolution (ChildWindowFromPointEx over editor +
// tab strip) maps to the AppKit drag destination telling us which pane was
// the target; whichOne == -1 keeps the current view. Files open via doOpen
// (last one activated); folder handling follows _isFolderDroppedOpenFiles
// (the mixed files+folders error ports verbatim, folder-only
// launchFileBrowser/Folder-as-Workspace is Phase 45).
- (void)dropURLs:(NSArray<NSURL *> *)urls intoView:(int)whichOne;
// The same, for the paths that arrive as strings (the handoff's quoted file
// list, the suite). Builds the NSURL list dropFiles wants and keeps the current
// view (whichOne == -1 — the reference's "do not change the current Notepad++
// edit-view" branch, which is what a Dock/shell drop is when nothing was
// hit-tested).
- (void)dropPaths:(const std::vector<std::wstring> &)paths;
// Notepad_plus::loadCommandlineParams (Notepad_plus.cpp:7104-7200) — Phase 68.
// The single consumer of the command line's file list, used by BOTH roads in:
// the first instance's startup (Notepad_plus_Window.cpp:322-326 hands it the
// quotFileNames string) and the handoff from a second instance
// (NppBigSwitch.cpp:962). `commandLine` is the quoted list
// (FileNameStringSplitter's format); the DTO carries the sender's -ro/-l/-udl/
// -n/-c/-p/-r/-monitor/-openSession/-openSession answers.
//
// Returns the file names (the reference returns fnss.getFileNames() so
// Notepad_plus_Window.cpp:331-336 can hand them to launchFileBrowser when
// -openFoldersAsWorkspace is set), empty when the list was a session file.
- (std::vector<std::wstring>)loadCommandlineParams:(const std::wstring &)commandLine
                                        cmdParams:(const CmdLineParamsDTO *)pCmdParams;
// The same, driven by this instance's own CmdLineParams (the startup call, which
// has the full struct rather than the POD copy).
- (std::vector<std::wstring>)loadCommandlineParams:(const std::wstring &)commandLine
                                          fullParams:(const CmdLineParams &)params;
// winmain.cpp:892-972's receiver-side restore: the sender cannot reach another
// process's window, so the first instance does its own
// IsZoomed/IsIconic/SetForegroundWindow equivalent when a handoff lands.
// Phase 70 gave the message this method already sent in spirit a real answer:
// winmain.cpp:909's NPPM_INTERNAL_RESTOREFROMMINIMIZED runs first (-restoreFromMinimized),
// and when it restores the instance out of the tray the IsZoomed/IsIconic half is
// skipped, which is winmain.cpp:911's `if (!isInSystemTray)`.
- (void)restoreForHandoff;
// Parameters.h:600-637 — CmdLineParamsDTO back to CmdLineParams. The DTO is the
// wire form (six fewer fields than the struct), so the fields it does not carry
// keep the struct's defaults. Public because the handoff path builds a DTO on one
// side and the loader reads the struct.
- (CmdLineParams)cmdLineParamsFromDTO:(const CmdLineParamsDTO &)dto;
// Notepad_plus::fileLoadSession's multi-instance branch (NppIO.cpp:2891-2905) —
// re-launch the app with "-multiInst -nosession -openSession <file>" so the
// session opens in a second instance. Tier-2: ShellExecute(open, nppFullPath,
// args) -> NSWorkspace openApplicationAtURL:configuration: (its `arguments`
// field is the same parameter string, and LaunchServices is what resolves the
// app the way ShellExecute resolves the module path).
- (BOOL)relaunchWithSessionFile:(NSString *)sessionFileName;

// ---------------------------------------------------------------------------
// Phase 70 — minimize to tray (Notepad_plus::_pTrayIco + the tray callbacks +
// the tray popup) and the Services verb that feeds the same open roads
// ---------------------------------------------------------------------------

// Notepad_plus_Window.h:37-42 + :111 — IPublicInterface::isPrelaunch() /
// setIsPrelaunch(), the -systemtray flag (NppCmdLine.cpp:507 parses it). The
// reference keeps the field on the window class and reads it through the public
// interface; every one of its readers is Notepad_plus code (NppBigSwitch.cpp:3124
// and :3189, NppIO.cpp:324 and :496) and its one writer is IDM_SYSTRAYPOPUP_CLOSE
// (NppCommands.cpp:4278), so on the port it lives here, in the Notepad_plus
// counterpart. AppDelegate writes it from the parsed command line before the frame
// is shown (Notepad_plus_Window.cpp:196-208's branch) and reads it in the close path.
@property (nonatomic) BOOL isPrelaunch;

// _pTrayIco (Notepad_plus.h:419). The reference builds it at three sites and shows
// it at two of them: Notepad_plus.cpp:520-524 constructs it when the MinimizeToTray
// preference is set (and does NOT add the icon — the object exists, isInTray() is
// false), Notepad_plus_Window.cpp:205-208 constructs AND adds it for -systemtray,
// and NppBigSwitch.cpp:3126-3131 does the same on the first SC_MINIMIZE/SC_CLOSE the
// preference turns into a hide. All three are ported; this is the read-only view.
@property (nonatomic, readonly, nullable) NppStatusItemController *trayIcon;

// _sysTrayHiddenHwnd (Notepad_plus.h:451) — the windows minimizeDialogs hid, in
// hide order. Public for the suite: it is the only observable trace of the hide.
@property (nonatomic, readonly) NSArray<NSWindow *> *sysTrayHiddenWindows;

// WM_SYSCOMMAND's tray branch (NppBigSwitch.cpp:3118-3141), verbatim including the
// `return TRUE` it answers when it takes the message. YES: the window is now hidden
// and the caller must not minimize or close it. NO: DefWindowProc. `sc` is
// NppScMinimize or NppScClose, the two the branch tests.
- (BOOL)traySysCommand:(NSInteger)sc;

// minimizeDialogs / restoreMinimizeDialogs (Notepad_plus.cpp:8688-8714) — the
// reference's ordered list. See the .mm for the two entries the reference does not
// carry, and for the four hash dialogs it genuinely forgets.
- (void)minimizeDialogs;
- (void)restoreMinimizeDialogs;

// NPPM_INTERNAL_RESTOREFROMMINIMIZED (NppBigSwitch.cpp:3103-3118). YES: this
// instance was sitting in the tray and this call brought it back (the reference
// re-sends its own tray handler the WM_LBUTTONUP). NO: it was not in the tray, and
// the caller's IsIconic/SW_RESTORE half still applies.
- (BOOL)restoreFromMinimized;

// The tray popup (IDR_SYSTRAYPOPUP_MENU, Notepad_plus.rc:1374-1387), localized by
// changeLangTrayIconContexMenu on every showing like the reference's WM_RBUTTONUP
// case (NppBigSwitch.cpp:3201-3216). Public for the suite, which has no mouse to
// right-click the status item with.
- (NSMenu *)trayMenu;

// The two halves of the tray that are window behaviour rather than Notepad_plus
// behaviour. The reference reaches them as ::ShowWindow(hwnd, SW_HIDE) /
// ::ShowWindow(hwnd, SW_SHOW) and ::PostMessage(hwnd, WM_CLOSE, 0, 0); on macOS the
// window's visibility and the activation policy that goes with it (the Dock tile is
// the taskbar button — docs/PLATFORM_MAPPING.md, "Tray icon") belong to whoever
// owns the window, which is AppDelegate.

// Notepad_plus_Window.cpp:203-208 — the -systemtray startup: construct the icon and
// add it, without the SC_MINIMIZE/SC_CLOSE condition that gates the other two sites.
// The window half of "start hidden" is the caller's, because the caller is the one
// that would otherwise have shown the frame (its showCmd was SW_HIDE, :137-139).
- (void)addTrayIconForPrelaunch;

// ::ShowWindow(hwnd, SW_HIDE) (NppBigSwitch.cpp:3138).
@property (nonatomic, copy, nullable) void (^hideToTrayHandler)(void);

// ShowWindow(hwnd, nppGUI._isMaximized ? SW_MAXIMIZE : SW_SHOW)
// (NppBigSwitch.cpp:3183, NppCommands.cpp:4229/4238/4250/4267). The ternary
// collapses to SW_SHOW: the port has no _isMaximized field at all (NppGUI never grew
// it — the zoomed state is not modelled), so there is nothing to branch on.
@property (nonatomic, copy, nullable) void (^showFromTrayHandler)(void);

// ::PostMessage(hwnd, WM_CLOSE, 0, 0) — IDM_FILE_EXIT (NppCommands.cpp:474) and
// "Close Tray Icon" (NppCommands.cpp:4280). What WM_CLOSE does NOT do is consult
// MinimizeToTray: that preference moves the close *button* (SC_CLOSE) to the tray,
// while Exit still quits. Its own first branch is the prelaunch re-route to
// SC_MINIMIZE (NppBigSwitch.cpp:2936-2939).
@property (nonatomic, copy, nullable) void (^postCloseMessageHandler)(void);

// Notepad_plus::fileClose (NppIO.cpp:1139) — single-document close incl. the
// cloned-buffer and dirty-prompt paths (the prompt's YES branch needs
// fileSave — Phase 19 — so it aborts, like pressing Cancel while the save
// dialog is up). id may be BUFFER_INVALID (the active view's buffer).
- (BOOL)fileClose:(nullable BufferID)id curView:(int)curView;
// Notepad_plus::doSaveOrNot single-file path (Notepad_plus.cpp:2612-2620):
// "Save file \"<fn>\" ?" Yes/No/Cancel question box. NSAlert is the native
// equivalent of the Win32 MessageBox (MB_APPLMODAL == runModal app-modal).
// Returns NSAlertFirstButtonReturn (Yes/IDYES), Second (No/IDNO) or
// Third (Cancel/IDCANCEL).
- (NSInteger)doSaveOrNot:(const wchar_t *)fn;

// Notepad_plus::fileSave (NppIO.cpp:1768) — Phase 20. Dirty gate; read-only
// file -> "Save Failed - File is Read-Only" box; untitled -> fileSaveAs;
// backup-before-save (NppGUI._backup simple/verbose, NppIO.cpp:1795-1878)
// via NSFileManager copy; then doSave. BUFFER_INVALID = current buffer.
- (BOOL)fileSave:(nullable BufferID)bufferID;

// Notepad_plus::doSave (NppIO.cpp:681) — Phase 20. MainFileManager.saveBuffer
// + the SavingStatus error boxes (UAC/admin-mode elevation branches are
// Tier-4 dropped — documented in the .cpp). Returns res == SaveOK.
- (BOOL)doSave:(BufferID)id filename:(const wchar_t *)filename isCopy:(BOOL)isCopy;

// Notepad_plus::fileSaveAs (NppIO.cpp:1994) — Phase 20. NSSavePanel (the
// CustomFileDialog counterpart); duplicate-open guard ("The file is already
// opened in Notepad++." + switchToFile); isSaveCopy -> "Save a Copy As"
// (buffer keeps its path; Shift while confirming opens the copy, porting the
// reference's hidden Shift-Save feature, CustomFileDialog.cpp:864).
- (BOOL)fileSaveAs:(nullable BufferID)bufferID isSaveCopy:(BOOL)isSaveCopy;

// The in-window menu bar dropdowns (index = MENUINDEX_* order:
// File Edit Search View Encoding Language Settings Tools Macro Run Plugins
// Window ?). Menus whose phase has not arrived return nil (empty popup).
// Built once, cached.
- (nullable NSMenu *)menuForIndex:(NSUInteger)index;

// ---- Phase 15 tab bar popups ----------------------------------------------
// The tab context menu (NM_RCLICK on a doc tab, NppNotification.cpp:1037):
// the 35-entry default menu, base enablement from the same validateMenuItem:
// switch Windows copies off the main menu at creation + the popup's explicit
// enableItem/checkItem overrides, applied here at build time (the menu is
// rebuilt per right-click — AppKit's pull model instead of the Windows
// create-once ModifyMenu dance).
//
// Phase 72 — the custom branch is live: with a tabContextMenu.xml whose names
// resolve, NppNotification.cpp:1115-1117 hands that item list to
// ContextMenu::create instead of the built-in one, and the same tail (the
// native-language rename, the colour swatches, the Pin/Unpin swap) runs on
// whichever menu was built. See -[NppCommandDispatcher tabContextMenu]'s notes.
- (NSMenu *)tabContextMenu;

// The drop-on-own-editor popup (TCN_TABDROPPEDOUTSIDE over _pEditView,
// NppNotification.cpp:794): Move to Other View / Clone to Other View.
- (NSMenu *)tabDropPopup;

// ---- Phase 72 context-menu customization ----------------------------------
// Notepad_plus.cpp:708-716 + 735-758, the "Main menu is loaded" seam: resolve
// contextMenu.xml and tabContextMenu.xml against the two real menus (the
// 13 menu-bar popups and the Plugins popup — NppMenuTree.h is the handle view
// the reference's walkers need), turn Scintilla's own popup off on both views
// when the edit-zone file resolved to anything (:714-717), then fill every
// item's empty label from the main menu (GetMenuString MF_BYCOMMAND +
// purgeMenuItemString, :735-758). `titles` is the menu bar's own title array
// (the root's item names — the reference's _mainMenuHandle carries them).
- (void)resolveContextMenusWithMenuBarTitles:(NSArray<NSString *> *)titles;

// ContextMenu::create over the resolved edit-zone list (NppBigSwitch.cpp:2192)
// — the popup WM_CONTEXTMENU displays. `copyLink` is the URL-under-the-caret
// case (:2191), which rewrites the Copy row into "Copy link".
- (NSMenu *)editContextMenuWithCopyLink:(BOOL)copyLink;

// NppBigSwitch.cpp:2174-2215 — the WM_CONTEXTMENU port, answering
// +[NppEditorView nppEditorContextMenuItemNotification]: switch to the view
// the click came from, decide `copyLink`, build, display at the cursor.
- (void)editZoneContextMenuRequested:(NSNotification *)note;

// ---- Phase 33 — Bookmarks --------------------------------------------------
// The Search > Bookmark submenu (Notepad_plus.rc:729-740) doubles as the
// symbol-margin right-click popup (SCN_MARGINRIGHTCLICK,
// NppNotification.cpp:179-203 — TrackPopupMenu of the same submenu). Built
// fresh per right-click like tabContextMenu; the items route through the
// same nppInvoke: command dispatch as the menu-bar submenu.
- (NSMenu *)bookmarkPopup;
// Notepad_plus.h:559-592 bookmark inline family (MARK_BOOKMARK) — public in
// the reference header; the SCN_MARGINCLICK handler needs bookmarkToggle
// (active view's current line when lineno == -1, the clicked line otherwise)
// and the suite walks the whole family. The marked-line helpers
// (getMarkedLine/deleteMarkedline/replaceMarkedline) stay private.
- (BOOL)bookmarkPresent:(intptr_t)lineno;
- (void)bookmarkAdd:(intptr_t)lineno;
- (void)bookmarkDelete:(size_t)lineno;
- (void)bookmarkToggle:(intptr_t)lineno;
- (void)bookmarkNext:(BOOL)forwardScan;

// Notepad_plus::_isNppSessionSavedAtExit (Notepad_plus.h:455, Phase 24) —
// set once the quit-time session save ran, so a second quit attempt does not
// empty session.xml again. Declared on the main interface (a category
// property would have no storage); quitSessionTail is the only writer.
@property (nonatomic) BOOL nppSessionSavedAtExit;

// ---- Phase 61 — the localization engine's app-side half ---------------------
// changeMenuLang's Entries pass (localization.cpp:397-412) renames the
// top-level menus, which live on the menu bar (AppDelegate owns it, the
// dispatcher does not). The reference's ModifyMenu reaches them through
// _mainMenuHandle; the dispatcher calls this block instead (AppDelegate
// installs it at startup to update self.menuBar). A nil block is the
// reference's "menu not built yet" state — the pass is skipped. Declared on the
// main interface (a category property would have no storage); the boot/reload
// methods that drive it (-bootstrapNativeLang / -reloadNativeLang) ride the
// (Macro) category next to updateCommandShortcuts, which a reload refreshes.
@property (nonatomic, copy, nullable) void (^topLevelTitleHandler)(NSInteger pos, NSString *title);

// Phase 64 — NPPM_SETSTATUSBAR (NppBigSwitch.cpp:1878-1897) writes a caller's
// text into one status-bar part. The bar is the AppDelegate's view, so the
// write reaches it through this block, the same seam pattern as
// topLevelTitleHandler above (the reference's _statusBar.setText is a member
// call inside the same class that dispatches the message). `part` is one of the
// NppStatusPart* values, which are the reference's STATUSBAR_* numbers. A nil
// block drops the write — the reference's "status bar hidden" state as far as
// the caller can see (docs/PLUGIN_API.md §7.5).
@property (nonatomic, copy, nullable) void (^statusBarTextHandler)(NSInteger part, NSString *text);

// Phase 68 — PORT SEAM: the print step of `-quickPrint` (see -printAndExit in the
// (FunctionList) category, which owns the rest of the flag). The reference's
// NPPM_INTERNAL_PRNTANDQUIT posts IDM_FILE_PRINTNOW, a silent print into the system
// default printer; this port never does that on a flag's word, so the step is this
// block and a nil block means "declined" (logged, and the exit still runs).
// AppDelegate installs it for a QA run that redirects the output to a file, and the
// suite installs its own to observe the two steps. Runs on the main thread,
// synchronously, before the exit is posted. Declared on the main interface (a
// category property would have no storage).
@property (nonatomic, copy, nullable) void (^printNowHandler)(void);

@end

// Phase 21 — recent-file history (PowerEditor/src/lastRecentFileList.h port).
// The dispatcher owns the list (Notepad_plus._lastRecentFileList,
// Notepad_plus.h:372); NppViewManager::doClose adds closed files through a
// borrowed pointer (NppIO.cpp:946-954), the File menu rebuilds its recent
// region from it on every open (LastRecentFileList::updateMenu Tier-2).
@interface NppCommandDispatcher (RecentFiles)
- (void)initRecentFileList;			// Notepad_plus::init :680-692 (after NppParameters::load)
- (void)saveRecentFilesOnQuit;		// NppBigSwitch.cpp:3030-3036 (saveLRFL + saveConfig_xml)
// setLock port (NppBigSwitch.cpp:2971-2978): Windows locks the list around
// the quit-time fileCloseAll so session-reopened files do not pollute it;
// the port also locks around the startup self-test suite (documented QA
// seam) so suite closes do not write test paths into the user's config.xml.
- (void)setRecentFileListLocked:(BOOL)lock;
// switchMode seam (lastRecentFileList.cpp:48): the Preferences "Recent file
// history in submenu" checkbox (its UI = Phase 43) flips the layout mode;
// exported so the Phase-21 self-test can exercise both region layouts.
- (void)toggleRecentFileSubMenuMode;
// Current history size (test/diagnostic seam — Windows code reads the
// private _lastRecentFileList directly; the port exposes the count).
- (NSInteger)recentFileListSize;
// The list's current cap (LastRecentFileList::_userMax), the value NPPM_INTERNAL_-
// SETTING_HISTORY_SIZE hands it. Same seam as above.
- (NSInteger)recentFileListUserMax;

	// Test/QA seams (Phase-21 suite): snapshot/restore of the live list so
	// the suite can run against the real list without erasing the user's
	// history (paths round-trip UTF-8-lossless through wstring2string).
	- (NSString *)recentFilePathAt:(int)index;
	- (void)addRecentFilePath:(NSString *)path;
@end

// Phase 22 — File Status Auto-Detection + tail-follow monitoring.
// Notepad_plus::checkModifiedDocument/NPPM_INTERNAL_CHECKDOCSTATUS + the
// monitorFileOnChange family. The macOS watcher mechanism is NppFileMonitor;
// the decision flow (checkFileState -> BufferChangeStatus -> reload/keep
// dialogs, tail reload + scroll-to-end, stop-on-delete) ports 1:1.
@interface NppCommandDispatcher (FileStatus)
// NPPM_INTERNAL_CHECKDOCSTATUS (NppBigSwitch.cpp:2493, posted on
// WM_ACTIVATEAPP :2488 — NSApplicationDidBecomeActive on macOS): run the
// auto-detection sweep when the preference is on.
- (void)checkDocStatus;
// Notepad_plus.cpp:9225 monitoringStartOrStopAndUpdateUI — the
// isMonitoringOn flag + the menu/toolbar check + the user read-only state.
- (void)monitoringStartOrStopAndUpdateUI:(Buffer *)pBuf starting:(BOOL)isStarting;
// Notepad_plus::notifyBufferChanged's BufferChangeStatus switch
// (Notepad_plus.cpp:6823-6940) — the reload/keep/scroll-to-end flows.
// Runs for ANY buffer (before the active-view guard).
- (void)handleBufferFileStatus:(Buffer *)buffer mainActive:(BOOL)mainActive subActive:(BOOL)subActive;
// Notepad_plus.cpp:2652 doReloadOrNot / :2672 doCloseOrNot — verbatim boxes.
// Return IDYES(6)/IDNO(7).
- (NSInteger)doReloadOrNot:(const wchar_t *)fn dirty:(BOOL)dirty;
- (NSInteger)doCloseOrNot:(const wchar_t *)fn;
// Live watcher count (diagnostic seam — Windows keeps the threads private;
// the port exposes the size so the suite can prove close/toggle drop them).
- (NSInteger)monitoringWatchCount;
@end

// Phase 23 — the batched file operations: Save All (+ its confirm box), the
// Close All family, Rename (file rename via NSSavePanel / tab rename via the
// StringDlg port) and Move to Recycle Bin (Finder Trash). fileCloseAll /
// fileCloseAllGiven / fileCloseAll* + fileSaveAll / fileSaveAllConfirm +
// fileRename / fileDelete, NppIO.cpp:1204-1767/1907-2000/2097/2346.
@interface NppCommandDispatcher (FileOps)
// BufferViewInfo (core Buffer.h:89, reference Buffer.h:64) — the (buffer,
// view) pair the batched close helpers carry.
- (BOOL)fileCloseAllDeletingBackup:(BOOL)doDeleteBackup;
// The reference takes both flags (NppIO.cpp:1204): the command Close All
// passes fileCloseAll(isSnapshotMode, false) — dirty buffers whose snapshot
// backup file vanished get the NoBackupDoSaveFile box instead of the plain
// save prompt; the quit path passes fileCloseAll(false, isSnapshotMode).
// The 1-arg form keeps isSnapshotMode = NO (the pre-24 semantics).
- (BOOL)fileCloseAllDeletingBackup:(BOOL)doDeleteBackup isSnapshotMode:(BOOL)isSnapshotMode;
- (BOOL)fileCloseAllGiven:(const std::vector<BufferViewInfo> &)fileInfos;
- (BOOL)fileCloseAllToLeft;
- (BOOL)fileCloseAllToRight;
- (void)fileCloseAllButPinned;
- (BOOL)fileCloseAllUnchanged;
- (BOOL)fileCloseAllButCurrent;
// Notepad_plus::fileSaveAll (NppIO.cpp:1958) — per-view dirty scan, the
// single-dirty shortcut, then the DoSaveAll box + the both-views save loop.
- (BOOL)fileSaveAll;
// Notepad_plus.cpp:2587 doSaveOrNot — both branches. Single: the plain
// "Save file "X" ?" Yes/No/Cancel box. Multi (isMulti, NppIO.cpp:1266): the
// DoSaveOrNotBox 5-button box (Yes / No / Cancel / Yes to all / No to all —
// IDYES/IDNO/IDCANCEL/IDRETRY/IDIGNORE).
- (NSInteger)doSaveOrNot:(const wchar_t *)fn isMulti:(BOOL)isMulti;
// Notepad_plus.cpp:2633 doSaveAll — the DoSaveAllBox ("Are you sure you want
// to save all modified documents?…" Yes / Always yes / No). IDYES / IDRETRY
// (Always yes — also clears _saveAllConfirm) / IDNO / IDCANCEL.
- (NSInteger)doSaveAll;
// Notepad_plus::fileSaveAllConfirm (NppIO.cpp:1907).
- (BOOL)fileSaveAllConfirm;
// Notepad_plus::fileRename (NppIO.cpp:2097) — file exists: the Rename save
// dialog + FileManager::moveFile; no file (untitled/deleted/renamed tab):
// the "Rename Current Tab" StringDlg with the reserved-character filter,
// the duplicate-name and empty-name boxes.
- (BOOL)fileRename:(nullable BufferID)bufferID;
// Notepad_plus::fileDelete (NppIO.cpp:2346) — doDeleteOrNot box,
// FileManager::deleteFile (Finder Trash), "Delete File failed" on failure,
// then doClose in both views.
- (BOOL)fileDelete:(nullable BufferID)id;
// Notepad_plus.cpp:2683 doDeleteOrNot — the verbatim OK/Cancel box.
- (NSInteger)doDeleteOrNot:(const wchar_t *)fn;
@end

// Phase 31 — the full NppCommands batch (NppCommands.cpp cases that were
// orphaned stubs): File shell actions, open-selected-path, locale sort,
// stream uncomment, paste as HTML/RTF, redact, search on internet, change-
// history navigation, toggle system read-only, Insert Date Time (customized).
@interface NppCommandDispatcher (ShellActions)
// Tier-3 for Command(L"%COMSPEC%"|psPath).run(hwnd, "$(CURRENT_DIRECTORY)")
// (RunDlg.cpp:207-262): open Terminal.app at the current buffer's directory;
// launchCommand non-nil = pwsh, run through a one-shot .command script
// (NppPwshLaunchScriptContent). A launch failure maps to the reference's
// "ShellExecute - ERROR" box (Command::run :244-259).
- (void)openShellInCurrentDirectory:(nullable NSString *)launchCommand;
// ---- Phase 47 (Folder as Workspace panel) ---------------------------------
// The panel's context-menu shell hops, the same mappings as the current-buffer
// variants but for an explicit directory/path.
// Explorer here (fileBrowser.cpp:852-877): a directory opens in Finder, a file
// is revealed (activateFileViewerSelectingURLs), the parent opened on a miss.
- (void)revealPathInFinder:(const std::wstring &)path;
// CMD here (fileBrowser.cpp:879-894): Terminal.app at `dir` (Tier-2 for
// Command(L"%COMSPEC%").run(hwnd, dir)).
- (void)openShellInDirectory:(const std::wstring &)dir;
// PowerShell here (fileBrowser.cpp:895-917): the pwsh .command script at `dir`
// (no pwsh on PATH -> the reference's registry-miss no-op).
- (void)openPowerShellInDirectory:(const std::wstring &)dir;
// Find in Files (fileBrowser.cpp:938-944 / NPPM_LAUNCHFINDINFILESDLG): open the
// FiF tab and set its directory field to `dir`.
- (void)findInFilesInDirectory:(const std::wstring &)dir;
// The addRootFolder guard box (fileBrowser.cpp:1087-1093): the
// FolderAsWorspaceSubfolderExists messageBox (misspelled key, verbatim).
- (void)messageBoxSubfolderExists:(const std::wstring &)folderPath;
// folderBrowser (Common.cpp:226) — the directory chooser. Tier-3: the Win32
// CustomFileDialog folder picker maps to NSOpenPanel in directories-only mode
// (the same mapping the Find in Files "Browse…" button uses), so `title`
// becomes its message and the picked directory comes back empty on cancel (the
// reference's pickFolder() empty result).
- (std::wstring)folderBrowserWithTitle:(NSString *)title;
// NPPM_GETFILENAMEATCURSOR (NppBigSwitch.cpp:1150-1208) — the selection
// (or the word under the caret), kept verbatim when it contains a slash;
// otherwise the enclosing token of the current line between the reference's
// start/end delimiter sets.
- (NSString *)filenameAtCursor;
// IDM_EDIT_SEARCHONINTERNET core (NppCommands.cpp:845-886): engine URL from
// the choice + custom string, $(CURRENT_WORD) replaced by the (percent-
// encoded) word. Pure seam for the suite.
- (NSString *)searchEngineUrlForWord:(NSString *)word;
// changedHistoryGoTo (Notepad_plus.cpp:9385-9460) — verbatim marker scan +
// wrap-around + the _muteSounds-gated MessageBeep.
- (void)changedHistoryGoTo:(NSInteger)idGoTo;
// clearChangesHistory (Notepad_plus.cpp:9355-9382).
- (void)clearChangesHistory:(int)iView;
// SortLocale::sort (MISC/Common/SortLocale.cpp:28-318) via the Tier-3
// native collation seam; the dispatch shows the Result box (NppCommands.cpp
// :1075-1080).
- (void)sortLinesLocale:(NSInteger)cmdID;
// undoStreamComment (Notepad_plus.cpp:9014-9223) — the flexible multi-level
// stream uncomment; dispatch passes tryBlockComment = YES (NppCommands.cpp
// :2222-2224, the doBlockComment(cm_uncomment) tail passes NO :5833).
- (BOOL)undoStreamComment:(BOOL)tryBlockComment;
// editPasteAsHtml/editPasteAsRtf (NppCommands.cpp:895-923) — Tier-3:
// Windows "HTML Format"/"Rich Text Format" clipboard formats map to the
// public.html/public.rtf pasteboard types; the raw payload goes into the
// selection verbatim (no fragment parsing in the reference either).
- (void)pasteAsRichContent:(BOOL)isHtml;
// IDM_EDIT_REDACT_SELECTION (NppCommands.cpp:711-759) — per-character mask
// (█ / ● with Shift) over every selection, newlines preserved.
- (void)redactSelection;
// IDM_EDIT_TOGGLESYSTEMREADONLY (NppCommands.cpp:2306-2331) —
// toggleReadOnlyFlagFromFileAttributes (Common.cpp:1710) via the POSIX R
// bit; failure = the reference's "Changing file read-only attribute failed"
// box (the UAC elevated-retry Tier-4).
- (void)toggleSystemReadOnly;
// IDM_EDIT_INSERT_DATETIME_CUSTOMIZED (NppCommands.cpp:205-220) —
// getDateTimeStrFrom(nppGUI._dateTimeFormat) insertion.
- (void)editInsertDateTimeCustomized;
// open-selected-path pair (NppCommands.cpp:761-843).
- (void)openSelectedPathToEdit:(BOOL)toEdit;
@end

// Tier-3 for the HKLM PowerShell Shell Ids lookup (NppCommands.cpp:250-267):
// the pwsh binary probe; empty = "key not found" (the reference's silent
// return). Suite-observable install-state dependent.
NSString *NppFindPwsh(void);
// The one-shot .command script content the pwsh action drops into the temp
// directory (Terminal executes .command files in a new window): cd into dir
// (single-quoted, POSIX-escaped), then exec the pwsh path.
NSString *NppPwshLaunchScriptContent(NSString *dir, NSString *pwshPath);
// Port of getDateTimeStrFrom (Common.cpp:1637-1675 + the escape/unescape
// pair :1574-1635). Tier-3: the Windows GetTimeFormatEx→GetDateFormatEx
// two-pass becomes one NSDateFormatter pass (both read the same Unicode
// LDML pattern letters); t/tt stay escaped through the pass and are
// replaced by the locale's AM/PM string (tt) or its first letter (t),
// exactly like unescapeTimeFormat. Empty result = the reference's ret == 0.
std::wstring NppGetDateTimeStrFrom(const std::wstring &dateTimeFormat, NSDate *date);
// Port of toggleReadOnlyFlagFromFileAttributes (Common.cpp:1710-1749) —
// flips the POSIX write bits (the R-bit equivalent); returns the new
// read-only state, NO on failure with errno set (the UAC elevated-retry
// branch is Tier-4).
BOOL NppToggleReadOnlyFlagFromFileAttributes(const wchar_t *fileFullPath, BOOL *isChangedToReadOnly);

// Phase 24 — sessions: session.xml load/save + snapshot mode. NppIO.cpp:
// 2483-3006 (loadLastSession / loadSession / fileLoadSession / fileSaveSession
// / saveSession / saveCurrentSession) + Notepad_plus.cpp:6590
// (getCurrentOpenedFiles) + NppBigSwitch.cpp:992-1003/2955-3060 (the quit
// tail). The Session/sessionFileInfo structs are the ported NppParameters
// model (Parameters.h:123-180).
@interface NppCommandDispatcher (Session)
// Notepad_plus::getCurrentOpenedFiles (Notepad_plus.cpp:6590) — snapshot the
// live tabs/views into a Session (positions, folds, bookmarks, pinned,
// read-only, tab-rename state, per-file timestamps).
- (void)getCurrentOpenedFiles:(Session &)session includeUntitledDoc:(BOOL)includeUntitledDoc;
// Notepad_plus::loadSession (NppIO.cpp:2494) — open every session entry in
// its view (clone detection for the sub view), apply lang/encoding/position/
// fold/markers/pinned/read-only/RTL, activate the saved active file + view.
// Absent files: snapshot backup, else the placeholder flow (newPlaceholder-
// Document) when _keepSessionAbsentFileEntries, else dropped. userCreated-
// SessionName non-null = a user-saved session file (box wording variant).
- (BOOL)loadSession:(Session &)session isSnapshotMode:(BOOL)isSnapshotMode userCreatedSessionName:(nullable NSString *)userCreatedSessionName;
// Notepad_plus::loadLastSession (NppIO.cpp:2483) — the startup call.
- (void)loadLastSession;
// Notepad_plus::fileLoadSession (NppIO.cpp:2852) — nil fn: the Load Session
// open panel; then NppParameters::loadSession + loadSession(..., false, path).
- (BOOL)fileLoadSession:(nullable NSString *)fn;
// Notepad_plus::fileSaveSession (NppIO.cpp:2921/2967) — the Save Session
// panel variant, then the explicit variant (getCurrentOpenedFiles +
// writeSession). Returns the written path, nil on cancel. The reference's
// explicit (nbFile, fileNames) overload is driven only by NPPM_SAVESESSION
// (NppBigSwitch.cpp:1920-1925, served in Phase 86), whose case builds the
// Session from the plugin's own list instead of calling this — the plugin
// names every file, so there is nothing to capture. This variant always
// captures the live session.
- (nullable NSString *)fileSaveSessionPanel;
- (nullable NSString *)fileSaveSessionToPath:(NSString *)sessionFile2save
			   includeFileBrowser:(BOOL)includeFileBrowser;
// Notepad_plus::filePrint (Notepad_plus.cpp:2576-2585, Phase 59) — the
// Printer init + doPrint pair; showDialog false is the PD_RETURNDEFAULT
// "print straight to the default printer" mode of Printer.cpp:61-65.
- (void)filePrint:(BOOL)showDialog;
// Notepad_plus::saveSession (:2997) / saveCurrentSession (:3003, = the
// NPPM_INTERNAL_SAVECURRENTSESSION handler NppBigSwitch.cpp:992).
- (void)saveSession:(const Session &)session;
- (void)saveCurrentSession;
// The quit-time sequence of the WM_CLOSE handler (NppBigSwitch.cpp:2955-3060,
// session part): snapshot backup, capture the session (untitled included),
// lock the recent list, fileCloseAll(false, isSnapshotMode) — a Cancel
// aborts the whole quit — then the config/session writes. Returns NO when
// the user cancelled the close prompts (the app keeps running).
// The _isNppSessionSavedAtExit guard it honors lives on the main interface.
- (BOOL)quitSessionTail;
@end

// ---------------------------------------------------------------------------
// Phase 39 — the User Define Language dialog seam (NppUserDefineDialog).
// The reference wires the dialog through window messages
// (WM_DOCK/UNDOCK/CLOSE_USERDEFINE_DLG, WM_REMOVE/RENAME_USERLANG,
// NPPM_INTERNAL_GETMENU + InsertMenu/RemoveMenu/ModifyMenu,
// NppBigSwitch.cpp:427-481 + UserDefineDialog.cpp:1289-1438); the port
// exposes the same operations as methods the dialog calls.
// ---------------------------------------------------------------------------
@interface NppCommandDispatcher (Udl)

// The reference's static ScintillaEditView::_userDefineDlg — created on
// first use (NppCommands.cpp:2000-2006), kept alive.
- (NppUserDefineDialog *)udlDialog;

// The Language-menu chapter. initMenu's "Add User Defined Languages Entry"
// (Notepad_plus.cpp:667-675): MF_BYPOSITION at count-1 (before
// "User-Defined"), ids IDM_LANG_USER + i + 1. The dialog's granular
// insert/remove/rename mirror the reference's InsertMenu(MF_BYCOMMAND,
// before id) / RemoveMenu / ModifyMenu calls (UserDefineDialog.cpp:1292,
// :1345, :1401, :1436) — including the reference's stale-id behaviour
// after a removal (no renumbering, kept verbatim).
- (void)udlMenuAddAllEntries;
- (void)udlMenuInsertNamed:(NSString *)name beforeTag:(NSInteger)beforeTag withTag:(NSInteger)newTag;
- (void)udlMenuRemoveItemWithTag:(NSInteger)tag;
- (void)udlMenuRenameItemWithTag:(NSInteger)tag toName:(NSString *)name;

// WM_REMOVE_USERLANG / WM_RENAME_USERLANG (NppBigSwitch.cpp:439-473) —
// sweep the buffers carrying the (L_USER, name) language.
- (void)udlLanguageRemoved:(const wchar_t *)removedName;
- (void)udlLanguageRenamedFrom:(const wchar_t *)oldName to:(const wchar_t *)newName;

// WM_DOCK_USERDEFINE_DLG / WM_UNDOCK_USERDEFINE_DLG (dockUserDlg/
// undockUserDlg Notepad_plus.cpp:5077-5130 — the RIGHT_FIX splitter half
// maps to the docking manager's right container, Tier-3) — updates
// _isUDDocked + the UserDefineDlg config chapter.
- (void)udlDockChanged:(BOOL)docked;

// WM_CLOSE_USERDEFINE_DLG (NppBigSwitch.cpp:475-481) — the check quirk
// store (the toggle's checkMenuItem(IDM_LANG_USER_DLG, !isUDDlgVisible)
// mirror lives in validateMenuItem:).
- (void)udlDialogClosed;

// display() bookkeeping: the (dock?UDD_DOCKED:0)|(visible?UDD_SHOW:0)
// status + the config write (the reference recomputes it in saveGUIParams
// at exit, Notepad_plus.cpp:989-991; the port updates it per event).
- (void)udlVisibilityChanged;

// The status recompute + write pair behind every UDL dialog event.
- (void)updateUserDefineDlgStatus;

// create/save-as/rename/remove/import + close: writeNeed2SaveUDL + the
// UserDefineDlg config chapter (Tier-2 immediate persistence).
- (void)udlStructuralChange;

// The boot chapter (Notepad_plus.cpp:836-860): UDD_SHOW -> doDialog,
// UDD_DOCKED -> _isUDDocked, both -> doDialog + the dock-button click.
- (void)restoreUserDefineDlgFromConfig;

@end

// ---------------------------------------------------------------------------
// Phase 40 — Auto-completion (AutoCompletion.cpp + the NppNotification.cpp
// wiring). The reference owns Notepad_plus::_autoCompleteMain /
// _autoCompleteSub (Notepad_plus.h:400-401) and every entry point resolves
// the serving instance with isFromPrimary = (notifying view == main view);
// the port mirrors the pair and the selection rule.
// ---------------------------------------------------------------------------
@interface NppCommandDispatcher (AutoCompletion)

// Notepad_plus::_autoCompleteMain / _autoCompleteSub. The reference builds
// both in the Notepad_plus constructor (Notepad_plus.cpp:189-190) over the
// concrete views; the port constructs lazily over the NppEditorView engine
// seam (the views exist long before the first completion request).
- (AutoCompletion *)autoCompletionForMainView:(BOOL)mainView;

// isFromPrimary = (_pEditView == &_mainEditView) — the active view's
// instance (the six Edit-menu commands, Notepad_plus.cpp:5461-5500).
- (AutoCompletion *)autoCompletionForActiveView;

// SCN_CHARADDED (NppNotification.cpp:205-227): macro guard,
// Buffer::allowAutoCompletion, the column-mode/multi-selection guard,
// insertMatchedChars + update(ch).
- (void)autoCompletionCharAdded:(NSInteger)character inView:(NppEditorView *)view;

// SCN_UPDATEUI tail (NppNotification.cpp:508-509) — autoC->update(0). The
// reference's update() early-returns on a 0 character, so this is inert
// today (and stays so — the guard is the reference's); wired for parity.
- (void)autoCompletionUpdateUIInView:(NppEditorView *)view;

// SCN_CALLTIPCLICK (NppNotification.cpp:625-632) — position carries the
// click direction (1 = up arrow, 2 = down/body).
- (void)autoCompletionCallTipClickInView:(NppEditorView *)view direction:(NSUInteger)direction;

// SCN_AUTOCSELECTION (NppNotification.cpp:634-660) — the ENTER/TAB gates.
- (void)autoCompletionSelectionInView:(NppEditorView *)view
					 completionMethod:(NSInteger)completionMethod;

// The setLanguage refresh (Notepad_plus.cpp:6995/6997 BufferChangeLanguage,
// :7032/:7037 notifyBufferActivated).
- (void)autoCompletionSetLanguage:(LangType)lang inMainView:(BOOL)mainView;

// Notepad_plus::drawAutocompleteColoursFromTheme (Notepad_plus.cpp:6726-6776)
// from the live STYLE_DEFAULT colors + AutoCompletion::drawAutocomplete on
// both views — the boot chapter (init :478-494) and the theme switch
// (NppBigSwitch.cpp:2621-2631) both run it.
- (void)drawAutocompleteColoursFromTheme;

// The colour half on explicit colours — the reference's parameter list
// (both call sites pass the STYLE_DEFAULT fg/bg it reads anyway; the split
// lets the self-test suite drive the arithmetic branch deterministically).
- (void)drawAutocompleteColoursFromTheme:(COLORREF)fgColor bgColor:(COLORREF)bgColor;

@end

// ---------------------------------------------------------------------------
// Phase 41 — the Function List panel (WinControls/FunctionList/
// functionListPanel.{h,cpp} + Notepad_plus::launchFunctionList). The reference
// owns Notepad_plus::_pFuncList (Notepad_plus.h:398), created on the first
// IDM_VIEW_FUNC_LIST and docked through DockingManager; the port mirrors the
// one live panel plus the checkMenuItem/_toolBar.setCheck store the two
// commands maintain (NppCommands.cpp:1271-1303).
// ---------------------------------------------------------------------------
@interface NppCommandDispatcher (FunctionList)

// Notepad_plus::_pFuncList — nil until the first launch.
- (nullable NppFunctionListPanel *)functionListPanel;

// Notepad_plus::launchFunctionList (:7976-8020) — create + init + register as
// a dockable dialog + the editor's default colours, then display().
- (void)launchFunctionList;

// The `if (_pFuncList && !isClosed() && isVisible()) _pFuncList->reload()`
// guard of notifyBufferChanged (:6998-7001), notifyBufferActivated
// (:7077-7081) and doSave (NppIO.cpp:843-846).
- (void)funcListReload;

// NppNotification.cpp:504-505 — the SCN_UPDATEUI markEntry (same guard).
- (void)funcListMarkEntry;

// NppBigSwitch.cpp:2641-2643 (NPPM_INTERNAL_REFRESHDARKMODE) — the panel takes
// the new theme's default colours and re-picks its tree image set.
- (void)funcListRefreshThemeColours;

// NppBigSwitch.cpp:787-797 — NPPM_INTERNAL_EXPORTFUNCLISTANDQUIT. The cmdline
// FLAG_ table that turns doFunctionListExport on (-export=functionList) landed in
// Phase 68 (NppCmdLine.h); the panel half lives here, and it is the reference's
// five steps now: menu/toolbar check, launch, open, serialize, post the exit.
- (BOOL)funcListExportAndQuit;

// NppBigSwitch.cpp:800-805 — NPPM_INTERNAL_PRNTANDQUIT, the -quickPrint tail:
// IDM_FILE_PRINTNOW then IDM_FILE_EXIT. The print step runs through
// printNowHandler and is DECLINED (logged) when no handler is installed, because
// this port never sends a flag-initiated job to the real default printer; the exit
// is posted either way. See the implementation for the full safety note.
- (void)printAndExit;

@end

// ---------------------------------------------------------------------------
// Phase 46 — the Document List panel (WinControls/VerticalFileSwitcher/
// VerticalFileSwitcher.{h,cpp} + VerticalFileSwitcherListView.{h,cpp} +
// Notepad_plus::launchDocumentListPanel). The reference owns
// Notepad_plus::_pDocumentListPanel (Notepad_plus.h:441), news it on the first
// IDM_VIEW_DOCLIST and docks it LEFT through DockingManager; the port mirrors
// that one live panel plus the checkMenuItem/_toolBar.setCheck store the two
// View commands maintain (NppCommands.cpp:1128-1170).
// ---------------------------------------------------------------------------
@class NppDocListPanel;

@interface NppCommandDispatcher (DocumentList)

// Notepad_plus::_pDocumentListPanel — nil until the first launch.
- (nullable NppDocListPanel *)documentListPanel;

// Notepad_plus::launchDocumentListPanel (:7619-7671) — create + init with the
// tab-bar image list + register as a dockable dialog + the editor's default
// colours, then display().
- (void)launchDocumentList;

// The `if (_pDocumentListPanel)` item hooks: newItem (NppIO.cpp:508-510),
// closeItem (NppIO.cpp:929-947, Notepad_plus.cpp:4952-4954), activateItem
// (Notepad_plus.cpp:7067-7070), setItemIconStatus (:6963-6965), setItemColor
// (:5257-5261 / NppCommands.cpp:1320-1323), updateTabOrder
// (NppBigSwitch.cpp:770-776) and reload (NppIO.cpp:2827-2828). Each is a no-op
// while the panel is nil — the reference's own null guard.
- (void)docListNewItem:(BufferID)bufferID view:(int)iView;
- (void)docListCloseItem:(BufferID)bufferID view:(int)iView;
- (void)docListActivateItem:(BufferID)bufferID view:(int)iView;
- (void)docListUpdateIcon:(Buffer *)buf;
- (void)docListUpdateColor:(Buffer *)buf;
- (void)docListUpdateTabOrder;
- (void)docListReload;

// NppBigSwitch.cpp:2653-2656 (NPPM_INTERNAL_REFRESHDARKMODE) — the panel takes
// the new theme's editor default colours.
- (void)docListRefreshThemeColours;

// IDM_DOCLIST_FILESCLOSE / IDM_DOCLIST_FILESCLOSEOTHERS (NppCommands.cpp:
// 366-379) — the multi-file popup's two close commands, and
// IDM_DOCLIST_COPYNAMES / IDM_DOCLIST_COPYPATHS (:381-390) — its two copy
// commands. `reverse` selects the "Other files" reading of the selection.
- (void)docListCloseFiles:(BOOL)reverse;
- (void)docListCopyFiles:(BOOL)pathnames;

@end


// ---------------------------------------------------------------------------
// Phase 47 — the Folder as Workspace panel (WinControls/FileBrowser/
// fileBrowser.{h,cpp} + WinControls/TreeView/ + Notepad_plus::launchFileBrowser).
// The reference owns Notepad_plus::_pFileBrowser (Notepad_plus.h:437), news it
// on the first IDM_VIEW_FILEBROWSER (or the first File-menu Folder-as-Workspace
// command) and docks it LEFT through DockingManager; the port mirrors that one
// live panel plus the checkMenuItem/_toolBar.setCheck store the View commands
// maintain (NppCommands.cpp:1211-1247).
// ---------------------------------------------------------------------------
@class NppFolderAsWorkspacePanel;

@interface NppCommandDispatcher (FolderAsWorkspace)

// Notepad_plus::_pFileBrowser — nil until the first launch.
- (nullable NppFolderAsWorkspacePanel *)folderAsWorkspacePanel;

// Notepad_plus::launchFileBrowser (:7758-7830) — create + init + register as a
// dockable dialog + the editor's default colours, then the fromScratch wipe,
// the roots (with their expanded-path sets when pFileBrowserRoots is given,
// otherwise the plain folders), display() and the selectedItemPath selection.
// The reference always ends by checking IDM_VIEW_FILEBROWSER and clearing
// isClosed.
- (void)launchFileBrowser:(const std::vector<std::wstring> &)folders
         selectedItemPath:(const std::wstring &)selectedItemPath
               fromScratch:(BOOL)fromScratch
                     roots:(nullable std::vector<FileBrowserRootsInfo> *)pFileBrowserRoots;

// Notepad_plus::saveFileBrowserParam (Notepad_plus.cpp:1048-1059) — the WM_CLOSE
// tail hop (NppBigSwitch.cpp:2981) that writes config.xml's <FileBrowser>
// chapter. Returns the reference's write result (true when no panel exists).
- (BOOL)saveFileBrowserParam;

@end


// ---------------------------------------------------------------------------
// Phase 48 — the Project Panels (WinControls/ProjectPanel/ProjectPanel.{h,cpp,rc}
// + WinControls/TreeView/ + Notepad_plus::launchProjectPanel). The reference
// owns three of them (Notepad_plus.h:434-436 _pProjectPanel_1..3), news each on
// the first IDM_VIEW_PROJECT_PANEL_N and docks it LEFT; the port mirrors those
// three instances plus the checkMenuItem/_toolBar.setCheck store the View
// commands maintain (NppCommands.cpp:1172-1207) and the checkProjectMenuItem
// parent-submenu check (Notepad_plus.cpp:7832-7869).
// ---------------------------------------------------------------------------
@class NppProjectPanel;

@interface NppCommandDispatcher (ProjectPanel)

// Notepad_plus::_pProjectPanel_1..3 (panelID 0..2) — nil until that panel's
// first launch.
- (nullable NppProjectPanel *)projectPanelAtIndex:(NSInteger)panelID;

// Notepad_plus::launchProjectPanel (:7871-7920) — create + init + the persisted
// workspace path + register as a dockable dialog + the editor's default colours
// for the first launch; a live panel only re-runs openWorkSpace with the
// persisted path (the non-forced variant). Ends by displaying the panel,
// checking cmdID + the View parent submenu and clearing isClosed.
- (void)launchProjectPanel:(NSInteger)cmdID panelIndex:(NSInteger)panelID;

// Notepad_plus::checkProjectMenuItem (Notepad_plus.cpp:7832-7869) — the View
// submenu that carries the three panel items is checked when any of them is.
- (void)checkProjectMenuItem;

// Notepad_plus::saveProjectPanelsParams (Notepad_plus.cpp:1028-1045) — the quit
// tail hop (NppBigSwitch.cpp:2980): every live panel answers checkIfNeedSave
// (false = the quit stops), its workspace file path is stored in NppParameters
// and the <ProjectPanels> chapter is written. NO = the user cancelled a save
// prompt, or the chapter could not be written.
- (BOOL)saveProjectPanelsParams;

// NPPM_INTERNAL_FINDINPROJECTS (NppBigSwitch.cpp:548-559) — the panel's "Find
// in Projects..." command: show the Find dialog on the Find-in-Projects tab,
// seed "Find what" from the settings, then set the three project checkmarks
// from the caller's bitmask (bit N = Project Panel N + 1).
- (void)findInProjectsWithMask:(NSInteger)msk;

// Notepad_plus::createFilelistForProjects (Notepad_plus.cpp:2023-2046) — the
// checked-and-open panels' workspaces walked with the dialog's filter patterns.
// false = no panel contributed (nothing is selected).
- (BOOL)createFilelistForProjects:(std::vector<std::wstring> &)fileNames;

// Notepad_plus::findInProjects (:2277-2289) / replaceInProjects (:2073-2081).
- (BOOL)findInProjects;
- (BOOL)replaceInProjects;

@end


// ---------------------------------------------------------------------------
// Phase 49 — the Clipboard History panel (WinControls/ClipboardHistory/
// clipboardHistoryPanel.{h,cpp} + clipboardFormats.h +
// Notepad_plus::launchClipboardHistoryPanel). The reference owns
// Notepad_plus::_pClipboardHistoryPanel (Notepad_plus.h:440), news it on the
// first IDM_EDIT_CLIPBOARDHISTORY_PANEL and docks it RIGHT through
// DockingManager; the port mirrors that one live panel plus the
// checkMenuItem/_toolBar.setCheck store the toggle maintains
// (NppCommands.cpp:1113-1128). The panel is never destroyed, so its clipboard
// viewer (the changeCount poll) keeps recording while it is hidden.
// ---------------------------------------------------------------------------
@class NppClipboardHistoryPanel;

@interface NppCommandDispatcher (ClipboardHistory)

// Notepad_plus::_pClipboardHistoryPanel — nil until the first launch.
- (nullable NppClipboardHistoryPanel *)clipboardHistoryPanel;

// Notepad_plus::launchClipboardHistoryPanel (:7572-7617) — create + init (which
// joins the clipboard viewer chain) + register as a dockable dialog + the
// editor's default colours, then display(). A live panel only displays.
- (void)launchClipboardHistory;

// NppBigSwitch.cpp:2658-2662 + Notepad_plus.cpp:8766-8669 — the panel takes the
// new theme's editor default colours (the dark-mode seam, Phase 55).
- (void)clipboardHistoryRefreshThemeColours;

// NppCommands.cpp:3366-3376 — the CONV2 encoding commands' trackClipboardOps
// guard, answered with the previous state. The command calls the panel itself
// (the reference's `if (_pClipboardHistoryPanel)` pair); this is the same hop
// for the suite.
- (BOOL)clipboardHistoryTrackOps:(BOOL)bTrack;

@end


// ---------------------------------------------------------------------------
// Phase 50 — the Document Map panel + the Document Peeker popup
// (WinControls/DocumentMap/documentMap.{h,cpp} + documentSnapshot.{h,cpp} +
// Notepad_plus::launchDocMap). The reference owns Notepad_plus::_pDocMap
// (Notepad_plus.h, the DocumentMap pointer, news on the first
// IDM_VIEW_DOC_MAP) and Notepad_plus::_documentPeeker (Notepad_plus.h:367, a
// member object that exists from startup and whose window arrives on the first
// hover), and it drives the map from ~15 places. The port mirrors the one live
// panel, the one live peeker, and the checkMenuItem/_toolBar.setCheck store the
// toggle maintains (NppCommands.cpp:1251-1270).
// ---------------------------------------------------------------------------
@class NppDocumentMapPanel;
@class NppDocumentPeeker;
@class NppTabBarView;

@interface NppCommandDispatcher (DocumentMap)

// Notepad_plus::_pDocMap / _documentPeeker — the map is nil until the first
// launch; the peeker is nil until the first hover (the reference's is a member
// object whose WINDOW is what arrives on that first hover, so "no object" and
// "no window" are the same observable state: every peeker hop is a nil-safe
// no-op until then).
- (nullable NppDocumentMapPanel *)documentMapPanel;
- (nullable NppDocumentPeeker *)documentPeeker;

// Notepad_plus::launchDocMap (:7922-7975) — create + init + register as a
// dockable dialog, then initWrapMap + wrapMap + display + the editor's focus.
// The reference's isTransparentAvailable() early-out is Tier-4 here (see the
// implementation). A live panel only re-wraps and displays.
- (void)launchDocMap;

// The ~15 Notepad_plus-side hops, in the order the reference reaches them:
// NppNotification.cpp:164-166 + :684 — a fold-margin / fold click in the editor
// is copied to the map.
- (void)docMapFold:(size_t)line foldOrNot:(BOOL)foldOrNot;
// NppCommands.cpp:2449-2452 — View > Fold All / Unfold All.
- (void)docMapFoldAll:(BOOL)mode;
// NppCommands.cpp:2745-2749 — the wrap toggle: initWrapMap then wrapMap.
- (void)docMapWrapRefresh;
// Notepad_plus.cpp:5062-5065 — switching the active view re-inits the map's
// wrap state (the new _pEditView is a different view with its own width).
- (void)docMapViewSwitched;
// NppCommands.cpp:4022-4025 / :4322-4326 / :4330-4334 + NppBigSwitch.cpp:2695 —
// the language, UDL, external-language and theme changes re-lex the map.
- (void)docMapSyntaxRefresh;
// NppCommands.cpp:4118-4121 — Edit > RTL / LTR.
- (void)docMapChangeTextDirection:(BOOL)toRTL;
// NppNotification.cpp:619-623 — the tail of the SCN_PAINTED case: wrapMap +
// scrollMap, unless the map is showing another buffer because the pointer
// rests on its tab.
- (void)docMapPainted;
// Notepad_plus.cpp:7072-7076 — the buffer switch: reload + re-lex.
- (void)docMapReloadOnBufferActivated;
// NppBigSwitch.cpp:832-836 — the main window's WM_SIZE: doMove + reloadMap.
// (:858-865 WM_MOVING's doMove is the Tier-3 delta — a subview follows its
// window.)
- (void)docMapMainResized;
// Notepad_plus.cpp:6780-6787 — the "Document map" style's two colours, called at
// startup (:497) and on every theme change (NppBigSwitch.cpp:2619).
- (void)drawDocumentMapColoursFromStylerArray;
// NppNotification.cpp:691-752 (TCN_MOUSEHOVERING / TCN_MOUSEHOVERSWITCHING) —
// the two document-peek preferences: the popup on the hovered tab, and/or the
// hovered buffer inside the map. `bar` is the tab bar the hover came from.
- (void)docMapPeekTab:(int)index inBar:(NppTabBarView *)bar;
// NppNotification.cpp:758-777 (TCN_MOUSELEAVING) — undo both.
- (void)docMapPeekEnded;
// NppNotification.cpp:935 — TCN_SELCHANGE saves the outgoing document's view
// into its buffer before the switch (the peeker and the map share it).
- (void)documentPeekerSaveSnapshot;
@end


// ---------------------------------------------------------------------------
// Phase 50 — the ASCII Codes Insertion panel
// (WinControls/AnsiCharPanel/ansiCharPanel.{h,cpp} + asciiListView.{h,cpp} +
// Notepad_plus::launchAnsiCharPanel). The reference owns
// Notepad_plus::_pAnsiCharPanel (Notepad_plus.h, news on the first
// IDM_EDIT_CHAR_PANEL), keeps it for the process, and re-builds its 256 rows
// whenever the active buffer's encoding changes (Notepad_plus.cpp:2808-2809).
// The toggle keeps only checkMenuItem — the reference has no toolbar button and
// no IDM_VIEW_SWITCHTO_ command for this panel.
// ---------------------------------------------------------------------------
@class NppAnsiCharPanel;

@interface NppCommandDispatcher (AnsiCharPanel)

// Notepad_plus::_pAnsiCharPanel — nil until the first launch.
- (nullable NppAnsiCharPanel *)ansiCharPanel;

// Notepad_plus::launchAnsiCharPanel (:7710-7754) — create + init (which builds
// the six columns and the 256 rows) + register as a dockable dialog + the
// editor's default colours, then display(). A live panel only displays.
- (void)launchAnsiCharPanel;

// NppBigSwitch.cpp:2645-2650 — the new theme's editor default colours.
- (void)ansiCharPanelRefreshThemeColours;

// Phase 55 — NppBigSwitch.cpp:2633-2690, the doChangePanel half of
// WM_UPDATESCINTILLAS: NppDarkMode::calculateTreeViewStyle(), the new theme's
// Default Style fg/bg into every internal panel, the tree-view style into the
// four tree owners, then updateTreeViewStylePrev().
- (void)applyThemeDefaultColoursToPanels;

// Phase 55 — Notepad_plus.cpp:8723-8766, the NPPM_INTERNAL_REFRESHDARKMODE
// fan-out over the docking panels (no colour re-read, only the image sets).
- (void)refreshDarkModePanels;

// Notepad_plus.cpp:2808-2809 — doTabChanged's switchEncoding() on the live
// panel (the "Character" column decodes the byte through the buffer's code
// page, and the HTML columns only exist for code page 0 and 1252).
- (void)ansiCharPanelSwitchEncoding;
@end


// ---------------------------------------------------------------------------
// Phase 60 — the Run dialog surface (RunDlg.cpp). The dialog itself is
// NppRunDialog; this category is the Notepad_plus-side half of its two buttons:
// executing a command line and turning one into a saved Run-menu command.
// ---------------------------------------------------------------------------
@interface NppCommandDispatcher (Run)

// RunDlg::run(_hParent) (RunDlg.cpp:166-190) + Command::run (RunDlg.cpp:202-262)
// — the single place a command line is executed, shared by the dialog's Run
// button and the Run menu's user commands (NppCommands.cpp:4402-4405). The
// line is expanded ($(...) against the live editor, %NAME%/$NAME against the
// process environment), handed to the ShellExecute seam, and a failure above
// 32 opens the reference's "ShellExecute - ERROR" box. YES is the reference's
// `> 32` answer, which is what keeps the dialog away and remembers the line.
- (BOOL)runCommandText:(NSString *)cmdLine;

// RunDlg.cpp:413-457 IDC_BUTTON_SAVE — the Shortcut popup for the combo's text
// (the same modal the macro dialog's "Save Current Recorded Macro..." uses),
// then the model half of the answer: the UserCommand joins the saved list and
// the Run menu's dynamic region, and shortcuts.xml is marked dirty. The menu
// inserts (the separator pair + the new row) are the menu's job on the port,
// exactly as in -addCurrentMacro (Tier-2, NppDynamicMenu.h).
- (BOOL)addUserCommandFromText:(NSString *)cmdLine;

@end


// ---------------------------------------------------------------------------
// Phase 43 — the macro recording engine. The reference keeps the state in
// Notepad_plus (_macro / _recordingMacro / _playingBackMacro /
// _recordingSaved, Notepad_plus.h:389-392), records from three places (the
// SCN_MACRORECORD notification, the tail of Notepad_plus::command() and the
// WM_FRSAVE_* stream of the Find/Replace dialog) and replays through
// Notepad_plus::macroPlayback. The engine itself is NppCore's NppMacroRecorder
// (NppMacro.h); this category is the Notepad_plus-side surface.
// ---------------------------------------------------------------------------
@class NppRunMacroDialog;


@interface NppCommandDispatcher (Macro)

// The four Notepad_plus members + the engine (NppMacro.h).
- (NppMacroRecorder &)macroRecorder;

// _runMacroDlg (Notepad_plus.h:317) — the modeless "Run a Macro Multiple Times"
// dialog, created on first use (RunMacroDlg::doDialog's isCreated() branch; a
// nil object is the reference's "not created yet", so initMacroList on it is a
// no-op). Owned by the dispatcher, released with it.
- (NppRunMacroDialog *)runMacroDialog;

// WM_MACRODLGRUNMACRO (NppBigSwitch.cpp:1683-1825) — the dialog's Run button:
// the shortcuts.xml integrity check, then "run N times" or "run until the end of
// file" against the recorded chain or the selected saved macro, then the one
// undo action per affected document for the whole loop.
- (void)runMacroFromDialog;

// Notepad_plus::addCurrentMacro (Notepad_plus.cpp:5954-5993) — the Shortcut
// popup for the recorded chain; on OK the MacroShortcut joins the saved list and
// the Macro menu's dynamic region, and shortcuts.xml is marked dirty so the quit
// tail writes it.
- (BOOL)addCurrentMacro;

// IDM_EXECUTE_VALIDATE_SHORTCUTSXML (NppCommands.cpp:2962-2976) — re-hash the
// shortcuts.xml on disk and store the digest in config.xml (the "I reviewed the
// file" answer to the integrity warning).
- (void)validateShortcutsXml;

// Accelerator::updateShortcuts (shortcut.cpp:709-838) — rebuilds the app's one
// accelerator table from the model (the built-in rows in winKeyDefs order, then
// the macros, the Run commands and the plugin commands). Called after the macro
// list changes, after the macros are loaded and after the Shortcut Editor
// changed any key binding (Phase 45; the Phase-44 name of this seam was
// -updateMacroAccelerators, when only the macro rows were user-assignable).
- (void)updateAccelerators;

// Accelerator::updateFullMenu (shortcut.cpp:840-868) + updateMenuItemByCommand
// (:869-879) — the display half of the reference's accelerator update: every
// command that has a row in the model gets its menu item's accelerator text
// rewritten from that row (a cleared row removes the text, a re-bound row moves
// it), every other item is left alone. Windows rewrites the item string with
// ModifyMenu and redraws the bar; the port's item string has no accelerator in it
// at all (AppKit draws the key equivalent next to the title), so the equivalent
// operation is to re-apply -[NSMenuItem keyEquivalent]/…ModifierMask from the
// rebuilt table to every item of every built menu (Tier-2,
// docs/PLATFORM_MAPPING.md). NppAcceleratorUpdate() calls it, so the Shortcut
// Editor's own updates reach the menu bar.
- (void)refreshMenuAccelerators;

// Notepad_plus::updateCommandShortcuts (Notepad_plus.cpp:9266-9298) — the two
// names of every built-in command row (the menu name the menu shows and the
// shortcut name the Shortcut Editor's grid shows) plus its Category column.
// Windows reads both off _mainMenuHandle (GetMenuString + purgeMenuItemString);
// the port reads them off its own menu tree through -commandTooltip: (Tier-2,
// docs/PLATFORM_MAPPING.md). Called at startup (Notepad_plus.cpp:760) and after
// a menu rebuild (:7467).
- (void)updateCommandShortcuts;

// ---- Phase 61 — the localization engine's app-side half (ride this category:
// a language reload refreshes the shortcut rows this category owns).
// Notepad_plus ctor :195-206: build the single NativeLangSpeaker from
// getNativeLang(), seed the LocalizationSwitcher's file name, register the
// speaker into NppParameters, feed the RTL flags to NppAppDefaults (Buffer's
// edit-zone gate, Buffer.cpp:134). Runs once after load(); idempotent.
- (void)bootstrapNativeLang;

// NPPM_INTERNAL_RELOADNATIVELANG (NppBigSwitch.cpp:1025-1037) →
// Notepad_plus::reloadLang (:7431-7569): re-load nativeLang.xml, re-init the
// speaker (loadIfEnglish = true), re-translate the main menu, reset the
// shortcut-name map, refresh the shortcut rows + accelerators, re-seed the
// recent-file list's encoding, re-translate the created Run dialog. The plugin
// notification half (NPPN_NATIVELANGCHANGED) is the plugin phase.
- (void)reloadNativeLang;

// The same with the reference's doNotif half of NPPM_INTERNAL_RELOADNATIVELANG
// (NppBigSwitch.cpp:1025-1039): Preferences' "English as the basic language"
// step sends FALSE and never tells plugins, the real language change sends TRUE
// and follows the reload with NPPN_NATIVELANGCHANGED. -reloadNativeLang is the
// FALSE case.
- (void)reloadNativeLangNotifyingPlugins:(BOOL)doNotif;

// ScintillaAccelerator::updateKeys (shortcut.cpp:1122-1149) — re-apply the
// Scintilla key map to both editor views: SCI_CLEARALLCMDKEYS, then
// SCI_ASSIGNCMDKEY for every combination of every enabled row, bottom of the
// table first ("reverse order, top of the list has highest priority").
// Notepad_plus.cpp:776 at startup and the Shortcut Editor's Scintilla tab after
// every edit. The vendored Scintilla (5.x, the same version the reference builds
// against) no longer implements either message, so on both platforms this is a
// model-only update; the port keeps the calls so the seam is the reference's.
- (void)updateScintillaKeys;

// _runMacroDlg.initMacroList() with the reference's `if (!isCreated()) return;`
// bail (RunMacroDlg.cpp:35) — a nil dialog is a no-op, so this is safe to call
// from the recorder before the dialog was ever opened.
- (void)refreshRunMacroDialogList;

// The "-- shortcuts.xml security validation --" gate (NppBigSwitch.cpp:1687-1736
// = NppCommands.cpp:4338-4386). NO means "the command does not run" (the
// reference's `return`), after opening shortcuts.xml read-only and explaining why.
- (BOOL)shortcutsXmlIntegrityOk;

// NPPM_GETCURRENTMACROSTATUS (NppBigSwitch.cpp:1640-1647) as an int, the way
// the plugin message hands it over.
- (NSInteger)macroStatus;

// FindReplaceDlg.cpp:2012 — static_cast<MacroStatus>(SendMessage(_hParent,
// NPPM_GETCURRENTMACROSTATUS, 0, 0)) == MacroStatus::RecordInProgress.
- (BOOL)isMacroRecording;

// NppNotification.cpp:538-575 — one SCN_MACRORECORD of a main/sub view.
- (void)recordMacroRecordMessage:(NSInteger)message
						 wParam:(NSUInteger)wParam
						 lParam:(NSInteger)lParam;

// NppBigSwitch.cpp:1668-1681 — WM_FRSAVE_INT / WM_FRSAVE_STR, the saved
// Find/Replace step stream (FindReplaceDlg::saveInMacro).
- (void)recordSavedSnRInt:(NSInteger)cmd value:(NSInteger)lParam;
- (void)recordSavedSnRStr:(NSInteger)cmd value:(const std::wstring &)strValue;

// checkMacroState() (Notepad_plus.cpp:2840-2848) — the reference pushes the
// five enablements onto the menu + toolbar; the port's menu asks
// validateMenuItem: live, so this only needs to wake the toolbar up.
- (void)macroStateChanged;

// The NppMacroHost hooks (called by the host shim, never by the UI layer).
- (ScintillaEditView *)macroViewEngineForView:(int)whichOne;
- (ScintillaEditView *)macroActiveEngine;
- (ScintillaEditView *)macroScratchEngine;
// shortcut.cpp:1097-1106 — the SCN_CHARADDED a text-inserting step implies.
- (void)macroCharAdded:(ScintillaEditView *)fromView character:(unsigned int)character;
// NppCommands.cpp:123 — the mtSavedSnR step, string2wstring(CP_UTF8) half done
// by the caller (the port's std::string is always UTF-8).
- (void)macroExecSavedCommand:(NSInteger)cmd
					 intValue:(NSUInteger)intValue
				  stringValue:(const std::string &)stringValue;

@end


// ---------------------------------------------------------------------------
// Phase 64 — the plugin menu + message integration. The reference's plugin
// surface is Notepad_plus-side: the Plugins menu half of
// PluginsManager::initMenu/addInMenuFromPMIndex lives in the same class that
// owns the HMENU, the NPPM_* half of Notepad_plus::runProc (NppBigSwitch.cpp)
// answers the messages a plugin sends through NppData._sendMessage, and the
// command dispatch's ID_PLUGINS_CMD ranges (NppCommands.cpp:4404-4412) run the
// plugin commands. The port's Notepad_plus is this class, so its half of the
// loader integration is this category. The loader itself is NppCore's
// NppPluginsManager (Phase 63); the free-function doorway the rest of the app
// uses is Sources/App/NppPluginMessages.h.
// ---------------------------------------------------------------------------


@interface NppCommandDispatcher (Plugins)

// Notepad_plus.h:294 _pluginsManager — the loader. The reference constructs it
// with Notepad_plus; the port's boot (-bootstrapPlugins, which runs the
// scan) owns it and hands it over here, so the menu, the command dispatch and
// the message dispatcher reach it. Nil before the boot (a headless dispatcher,
// and the suite's early phases). Handing a manager over also empties the plugin
// check store: those ticks were asked for by the plugins the previous manager
// loaded, and on Windows they were destroyed with those plugins' submenus (see
// -setPluginCommand:checked:).
- (NppPluginsManager *)pluginsManager;
- (void)setPluginsManager:(NppPluginsManager *)manager;

// Notepad_plus.h:292 `PluginsAdminDlg _pluginsAdminDlg;` — Plugins Admin
// (Phase 65). The reference builds it with Notepad_plus and reads the plugin
// index through it BEFORE the scan, because the loader's compatibility gate
// needs the records (Notepad_plus.cpp:538-540); the port's boot therefore owns
// the instance and hands it over, and the lazy accessor keeps a headless
// dispatcher (and the suite's early phases) working without one.
- (NppPluginsAdminDialog *)pluginsAdminDialog;
- (void)setPluginsAdminDialog:(nullable NppPluginsAdminDialog *)dialog;

// Notepad_plus.cpp:538 — the `_pluginsAdminDlg.initFromJson()` answer the boot
// records: true when the plugin index loaded, which is what puts the
// "Plugins Admin..." row in the Plugins menu (initMenu's enablePluginAdmin,
// PluginsManager.cpp:628-633) and what feeds the loader's compatibility gate
// (:540). False before the boot and when no index file is present.
- (BOOL)pluginAdminEnabled;
- (void)setPluginAdminEnabled:(BOOL)enabled;

// Notepad_plus::addNppPlugins (Notepad_plus.cpp:7304-7349) + the
// IDM_SETTING_IMPORTPLUGIN handler (NppCommands.cpp:3434-3452). The URL-taking
// half is the copy rule alone (no panel), so the suite can pin where a package
// lands without a user; -importPlugins is the menu command, panel + the
// NeedToRestartToLoadPlugins box. Both return the destination paths, which is
// the reference's copiedFiles vector.
- (NSArray<NSString *> *)importPluginPackagesFromURLs:(NSArray<NSURL *> *)urls;
- (void)importPlugins;

// NppData._nppHandle/_scintillaMainHandle/_scintillaSecondHandle
// (Notepad_plus.cpp:529-532) — the three handles setInfo receives, and the
// NppData._sendMessage trampoline that answers what a plugin does with them.
// Installed by the boot, together with the manager (NppPluginsSetHost).
- (void)installPluginHost;

// The NPPM_* dispatcher — Notepad_plus::runProc's plugin half
// (NppBigSwitch.cpp:532-4380). `handle` is the handle the message was
// addressed to (the reference's runProc only ever serves its own window, and
// the SCI_* family goes to the edit views instead, so the parameter is only
// logged); the return is the reference's LRESULT. A message the port does not
// serve answers 0 — DefWindowProc's answer for an unhandled message.
// The signatures use the port's integer spellings rather than the Win32
// typedefs so this header stays free of the plugin ABI's macros
// (NppPluginInterface.h's LRESULT/WPARAM/LPARAM are these very types).
- (intptr_t)pluginMessage:(unsigned int)message handle:(nullable void *)handle
				   wParam:(uintptr_t)wParam lParam:(intptr_t)lParam;

// The model half of Notepad_plus.cpp:695 — _pluginsManager.initMenu. The
// reference's insertions land in the HMENU it keeps for the process; the port's
// Plugins popup is rebuilt from the model on every open
// (-rebuildPluginsMenuRegion:), so this runs the pass into a throwaway menu.
// What stays is what initMenu produces as side effects, and they are the ones
// everything else reads: the ID_PLUGINS_CMD + n ids on the plugin's own
// FuncItems, the flat _pluginsCommands list the command dispatch indexes, the
// PluginCmdShortcut rows the Shortcut Editor and the accelerator table index,
// and the _init2Check states.
- (void)runPluginsMenuModelPass;

// Empties the plugin check store — the port's counterpart of a tick dying with
// the plugin submenu it was drawn in, which Windows destroys with the plugin
// (NppBigSwitch.cpp:3301-3306). The model pass above runs it before it rebuilds
// the rows, and -setPluginsManager: runs it when the plugin set changes; the
// loaded plugins' _init2Check rows are re-marked by the pass itself.
- (void)resetPluginMenuChecksForRebuiltMenu;

// The Plugins popup's plugin region — the port's Tier-2 counterpart of the
// reference's persistent _hPluginsMenu (PluginsManager.cpp:576-645). The
// reference inserts the rows once into the HMENU; the port's menu bar rebuilds
// this menu on every open, so the rebuild re-renders the rows initMenu handed
// out (NppPluginsManager::renderMenuInto) — same order, same ids, same checks,
// no command id assigned twice.
- (void)rebuildPluginsMenuRegion:(NSMenu *)menu;

// The NPPN_* fan-out at the seams the earlier phases left (the reference's
// `SCNotification scnN{}; ...; _pluginsManager.notify(&scnN)`). NppData's
// handles are the dispatcher and the two editor views, so the notification's
// hwndFrom is the Npp handle unless the reference names another window.
- (void)notifyPlugins:(unsigned int)code idFrom:(uintptr_t)idFrom;

// The check store write (the reference's CheckMenuItem(_hPluginsMenu, cmdID,
// MF_BYCOMMAND | MF_CHECKED), PluginsManager.cpp:610 and
// NppBigSwitch.cpp:3301-3306). Public because the menu target seam above is the
// other caller.
- (void)markPluginCommandChecked:(NSInteger)cmdID;
- (void)setPluginCommand:(NSInteger)cmdID checked:(BOOL)checked;

// The same store read (the reference reads its HMENU back with
// GetMenuState; the port has no persistent HMENU, so -validateMenuItem: and the
// suite ask this).
- (BOOL)isPluginCommandChecked:(NSInteger)cmdID;

@end


// ---------------------------------------------------------------------------
// Phase 87 — the menu handles NPPM_GETMENUHANDLE hands out
// ---------------------------------------------------------------------------
//
// The reference answers this message with an HMENU, and a plugin then calls
// GetMenuItemCount/GetMenuString/GetMenuItemID/CheckMenuItem on it. This platform
// has no such functions — the port ships no Win32 menu API at all — so what the
// message can honestly answer is the object that *is* the menu, which is already
// how NppData's three handles work (NppPluginMessages.h:42-51: the dispatcher is
// the Notepad++ handle, opaque to the plugin).
@interface NppCommandDispatcher (MenuSurface)

// The port's counterpart of Notepad_plus::_mainMenuHandle (Notepad_plus.cpp:278,
// `::GetMenu(hwnd)`): the one menu object that holds the whole bar, so a walker
// can descend it the way GetSubMenu(hMenu, MENUINDEX_*) does there. Its thirteen
// items are the thirteen top-level menus and its submenus are the live popups
// themselves — the same NSMenu objects -menuForIndex: caches and
// NppMenuPopupController tracks when the user opens the bar — so a row a walker
// reads is the row the user sees, and a check the host draws is a check the
// walker reads.
//
// Two things it is not: it is not drawn (the bar the user sees is NppMenuBarView,
// a view, and this object exists to be walked), and it is not a snapshot — the
// submenus are re-pointed at the live popups on every call, because a language
// switch drops the Language popup from -menuForIndex:'s cache and builds a new
// one, exactly as the reference's Language popup is emptied and refilled in place
// (Notepad_plus.cpp:583).
- (nullable NSMenu *)nppMainMenuHandle;

@end

NS_ASSUME_NONNULL_END
