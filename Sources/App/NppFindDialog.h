// NppFindDialog.h — port of the FindReplaceDlg UI half
// (ScintillaComponent/FindReplaceDlg.h:280 + .cpp — Phases 25-27 landed the
// Find, Replace and Mark tabs; Phase 28 added the Find in Files tab and the
// Finder ("Search results") panel; the Find in Projects tab arrives with
// Phase 29, mirroring the reference's FINDINPROJECTS_DLG switch).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog IDD_FIND_REPLACE_DLG (WS_POPUP|WS_CAPTION|WS_THICKFRAME,
//     411×197 DLUs) -> a titled/closable NSPanel-style window with a flipped
//     content view laid out at the rc template's coordinates ×1.5 (the DLU
//     factor of the 8-pt MS Shell Dlg base units). The WS_THICKFRAME free
//     resize is not ported (the dialog's layout is fixed; the reference's
//     own resize only re-anchors the same controls) — the height instead
//     toggles with the "˄/˅" less-mode button, 1:1.
//   * Tab control (TabBar.cpp, 5 tabs) -> an NSSegmentedControl strip; the
//     Phase-25 scope enables the "Find" segment (the others greyed until
//     their phases, like the reference's doDialog(DIALOG_TYPE) switch).
//   * The dialog's own bottom status bar (StatusBar::init inside the dialog,
//     FindReplaceDlg.cpp:349) -> a bordered NSTextField strip; messages go
//     there ONLY while the dialog is visible, exactly like the reference's
//     setStatusbarMessage isVisible() branch (the main window's status bar
//     never shows find messages in 8.991).
//   * FlashWindowEx / MessageBeep on not-found -> NSApp requestUserAttention
//     (Tier-2: no taskbar-flash API; the request is a no-op while the app is
//     active, the host's flash is likewise invisible then) + NSSound beep.
//   * Transparency (SetLayeredWindowAttributes, NppParameters.cpp:4042) ->
//     NSWindow.alphaValue (Tier-2: the same 0-255 slider scale, /255).
//   * _findWindowPos keeps the Win32 RECT convention (top-left origin,
//     y-down) in config.xml; the conversion to Cocoa's bottom-left screen
//     coordinates happens here at placement/read-back time (Tier-2).
//   * SetTimer(IDT_FINDDLG_HIGHLIGHT_TIMER, 250ms) -> a cancellable
//     dispatch_after block (same debounce).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppFinder.h"
#include "NppDocking.h"  // NppDockRect (the Win32 RECT convention for _findWindowPos)
#include "Parameters.h"  // FindHistory (setProjectCheckmarks:mask:, Phase 48)

@class NppViewManager;
@class NppSearchResultWindow;
@class NppCommandDispatcher;   // Phase 43 — the WM_FRSAVE_* host

NS_ASSUME_NONNULL_BEGIN

@interface NppFindDialog : NSObject <NSWindowDelegate, NSTextFieldDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// The dispatcher owns one instance; like the reference's FindReplaceDlg the
// window is created on the first doDialog (isCreated mirrors StaticDialog::
// isCreated — Find Next and friends no-op until the dialog exists, the
// Notepad_plus.cpp:1606 guard).
- (instancetype)initWithViewManager:(NppViewManager *)viewManager
                       parentWindow:(nullable NSWindow *)parentWindow;

// FindReplaceDlg::isCreated (StaticDialog) — window exists (created once on
// the first doDialog, kept alive afterwards like the reference dialog).
@property (nonatomic, readonly) BOOL isCreated;

// FindReplaceDlg::doDialog (FindReplaceDlg.cpp:5074) — create-on-demand,
// switch to the tab, focus the "Find what" combo, restore the saved window
// position (or center), re-apply less mode + transparency.
- (void)doDialog:(DIALOG_TYPE)whichType toShow:(BOOL)toShow;

// FindReplaceDlg::isVisible (Window.h:85) — the dialog shown right now.
@property (nonatomic, readonly) BOOL isVisible;

// StaticDialog::display(false) — the bare hide the find flows perform after
// a hit (findInFilelist :2398 / findInOpenedFiles :2494 / findInCurrent-
// File :2566, gated by !_findDlgAlwaysVisible). No IDCANCEL side effects
// (no strip clear, no focus move) — the reference leaves the dialog state
// exactly as the search left it.
- (void)hideWindow;

// FindReplaceDlg::getCurrentOptions (FindReplaceDlg.h:344) /
// getText2search (:338).
- (const FindOption *)getCurrentOptions;
- (const std::wstring &)getText2search;

// FindReplaceDlg::setText — the selected text goes into the "Find what"
// field per the Search settings (_fillFindFieldWithSelected/_SelectCaret/
// _Threshold, FindReplaceDlg.cpp:5877); returns what was set ("" = nothing).
- (std::wstring)setSearchTextWithSettings;

// FindReplaceDlg::setSearchText (FindReplaceDlg.cpp:5851 overload) — put
// text2find into the Find What field verbatim.
- (void)setSearchText:(const wchar_t *)txt2find;

// FindReplaceDlg::processFindNext (:3028) — engine call + the dialog side
// effects the reference performs inside it (not-found message + beep +
// flash + focus, status strip clear on success). The dispatcher's IDM_SEARCH_*
// handlers call this exactly like Notepad_plus calls the dialog's method. Both
// trailing arguments are the reference's defaults (:306-309): a null options
// means "use _env" (the engine's `options ? options : _env`), a null status
// drops the wrap / end-reached report.
- (BOOL)processFindNext:(const wchar_t *)txt2find
                options:(const FindOption * _Nullable)pOptions
                 status:(FindStatus * _Nullable)oFindStatus
              findNextType:(FindNextType)findNextType;

// FindReplaceDlg::setStatusbarMessage (:4518) — the dialog strip only while
// visible (the reference's single branch), beep/flash for FSNotFound, flash
// for the wrap statuses while hidden.
- (void)setStatusbarMessage:(const std::wstring &)msg status:(FindStatus)status;

// FindReplaceDlg::saveFindHistory (:516) — snapshot the combo lists into the
// live FindHistory (the dispatcher's quit tail then persists config.xml,
// Notepad_plus.cpp:1180-1184).
- (void)saveFindHistory;

// Phase 26 — the current tab (the reference's _currentStatus,
// FindReplaceDlg.cpp:4301; enableReplaceFunc sets it with the visibility
// matrix, the button handlers gate on it).
@property (nonatomic, readonly) DIALOG_TYPE currentStatus;

// FindReplaceDlg::processReplace (:3241) — the Replace button's single-step
// replace: find-next-for-replace, replace only when the next find lands on
// the current selection, then the follow-up find unless replace-and-stop.
// Strip messages verbatim (read-only guard, "1 occurrence was replaced",
// the wrap pair, not-found + scope + pebkac tooltip).
- (BOOL)processReplace:(const wchar_t *)txt2find replace:(const wchar_t *)txt2replace;

// The same with explicit options — the reference's `options` default argument
// (FindReplaceDlg.h:308): NULL falls back to _env (the dialog's struct, or the
// recorded step's struct during macro playback — Phase 43).
- (BOOL)processReplace:(const wchar_t *)txt2find replace:(const wchar_t *)txt2replace
               options:(const FindOption * _Nullable)options;

// FindReplaceDlg::setStatusbarMessageWithRegExprErr (:4570) — "Find:
// Invalid Regular Expression" on the strip (FSNotFound) + the Boost engine's
// error text as tooltip (the port reads g_exceptionMessage directly, see
// nppGetBoostRegexErrMsg).
- (void)setStatusbarMessageWithRegExprErr:(ScintillaEditView *)pEditView;

// FindReplaceDlg::regexBackwardMsgBox (:4198) — the backward-regex-disabled
// notice; OK opens/focuses the Find dialog (and selects the regex radio —
// the host's IDOK branch, :4212-4220). Returns NSAlertFirstButtonReturn for
// the host's IDOK.
- (NSInteger)regexBackwardMsgBox;

// FindReplaceDlg::setSearchText's IDREPLACEWITH sibling (the WM_SETTEXT the
// swap/copy actions perform, :2271-2293).
- (void)setReplaceText:(const wchar_t *)txt2replace;

// PORT SEAM (Phase-26 suite): the "Find what" field's current text (the
// reference's swap/copy handlers read IDC_FIND_COMBO through GetDlgItem;
// getText2search is the _env copy, not the field).
- (std::wstring)findFieldText;

// PORT SEAM (Phase-26 suite): the "Replace with" field's current text (the
// reference reads it only through GetDlgItem inside its handlers).
- (std::wstring)replaceFieldText;

// PORT SEAM (Phase-26 suite): the In-selection checkbox state + enablement
// (the reference's isCheckedOrNot/IsWindowEnabled reads inside its handlers,
// e.g. the processAll empty-zone uncheck tail :3506-3515).
- (BOOL)inSelectionChecked;
- (BOOL)inSelectionEnabled;

// The WM_ACTIVATE WA_ACTIVE half (:1869-1923): enable the In-selection
// checkbox per the selection (non-empty, single, non-rectangle) and
// auto-check it per nppGUI._inSelectionAutocheckThreshold; seeds
// _options._isInSelection. Called from windowDidBecomeKey (the PeekMessage
// queue-steal of a pending action click, :1910-1918, is a Win32 message-
// queue artifact with no Cocoa counterpart — the checkbox action always
// completes before the next click lands).
- (void)updateInSelectionOnActivate;

// The Replace-All-in-Opened-Documents hop — the reference's SendMessage
// (WM_REPLACEALL_INOPENEDDOC) → Notepad_plus::replaceInOpenedFiles
// (NppBigSwitch.cpp:482). The dispatcher installs the runner (it owns the
// scratch view loop); nil = no-op (window-less test hosts).
@property (nonatomic, copy, nullable) void (^openedDocsReplaceRunner)(void);

// PORT SEAM (Phase-26 suite): replaceInOpenDocsConfirmCheck (:2470) — when
// set, called instead of the modal "Are you sure?" box; YES = OK clicked.
@property (nonatomic, copy, nullable) BOOL (^openDocsConfirmHandler)(void);

// PORT SEAM (Phase-26 suite): the regexBackwardMsgBox alert — when set,
// called instead of the modal alert; returns the button (First = IDOK).
@property (nonatomic, copy, nullable) NSInteger (^regexBackwardAlertHandler)(void);

// PORT SEAM (Phase-26 suite): the Replace tab's button actions (the
// reference's IDREPLACE / IDREPLACEALL / IDC_REPLACE_OPENEDFILES /
// IDD_FINDREPLACE_SWAP_BUTTON WM_COMMAND handlers, :2378/:2594/:2569/:2264).
- (void)replaceClicked:(nullable id)sender;
- (void)replaceAllClicked:(nullable id)sender;
- (void)replaceAllInOpenedDocsClicked:(nullable id)sender;
- (void)swapClicked:(nullable id)sender;

// PORT SEAM (Phase-26 suite): the swap button's popup modes (the menu items
// IDC_SWAP_FIND_REPLACE / IDC_COPY_FIND2REPLACE / IDC_COPY_REPLACE2FIND,
// :2228-2262) — 0 = swap, 1 = copy find→replace, 2 = copy replace→find.
- (void)applySwapModeAtIndex:(NSInteger)mode;

// ---- Phase 27: Count + the Mark tab ---------------------------------------

// FindReplaceDlg::enableMarkFunc (:5653) — switch to the Mark tab (the
// doDialog(MARK_DLG)/tab-strip path runs it; exposed for the suite).
- (void)enableMarkFunc;

// PORT SEAM (Phase-27 suite): the Mark tab's button actions (the reference's
// IDCCOUNTALL / IDCMARKALL / IDC_CLEAR_ALL / IDC_COPY_MARKED_TEXT WM_COMMAND
// handlers, :2656/:2711/:2765/:2775).
- (void)countClicked:(nullable id)sender;
- (void)markAllClicked:(nullable id)sender;
- (void)clearAllMarksClicked:(nullable id)sender;
- (void)copyMarkedTextClicked:(nullable id)sender;

// PORT SEAM (Phase-27 suite): the Mark tab's checkboxes' current state (the
// reference's isCheckedOrNot reads inside its handlers: IDC_MARKLINE_CHECK /
// IDC_PURGE_CHECK / IDC_BACKWARDDIRECTION).
- (BOOL)markLineChecked;
- (BOOL)purgeChecked;
- (BOOL)backwardChecked;

// PORT SEAM (Phase-27 suite): enablement of the Backward-direction checkbox
// (the regex rule, hideOrShowCtrl4reduceOrNormalMode :5474 + searchMode-
// Changed: :2843).
- (BOOL)backwardEnabled;

// PORT SEAM (Phase-27 suite): the Mark-tab control set's visibility (the
// enableMarkAllControls :4370 / enableReplaceFunc :4306 /
// hideOrShowCtrl4reduceOrNormalMode :5481-5511 matrix — Bookmark line +
// Purge + Copy Marked Text as a group) and the borderless In-selection
// group box (IDC_REPLACEINSELECTION, shown on all three tabs in normal
// mode).
- (BOOL)markSetVisible;
- (BOOL)inSelectionGroupVisible;

// PORT SEAM (Phase-27 suite): the dialog's own status strip — its current
// text + tooltip (the reference's owner-drawn StatusBar text and the
// NM_CUSTOMDRAW tooltip; the suite observes the Count/Mark/regex messages).
- (std::wstring)statusStripText;
- (std::wstring)statusStripToolTip;

// setStatusbarMessage's companion (Phase 74): the reference keeps the reason for a
// failed find in a tooltip AND paints the glyph that advertises it
// (_statusbarTooltipMsg + _statusbarTooltipIcon, FindReplaceDlg.cpp:4526 and
// :5764-5790). Setting the two together here is what keeps the glyph honest: it
// appears exactly when a reason exists and disappears when the strip is cleared.
- (void)setStatusStripReason:(const std::wstring &)reason;

// PORT SEAM (Phase 74 suite) — is the strip drawing the tooltip glyph right now?
// The reference's condition is `_statusbarTooltipMsg` non-empty
// (FindReplaceDlg.cpp:5764); the port keeps that answer in the strip view, so this
// reads it back instead of trusting that the setter ran.
- (BOOL)statusStripShowsGlyph;

// PORT SEAM (Phase-27 suite): programmatic Mark-tab checkbox clicks — the
// user's IDC_MARKLINE_CHECK / IDC_PURGE_CHECK / IDC_BACKWARDDIRECTION path
// (set the box + run the WM_COMMAND handler, persistence included).
- (void)setMarkLineChecked:(BOOL)on;
- (void)setPurgeChecked:(BOOL)on;
- (void)setBackwardChecked:(BOOL)on;

// The IDC_COPY_MARKED_TEXT hop (SendMessage(_hParent, IDM_SEARCH_MARKEDTOCLIP)
// → Notepad_plus::command :1898 markedTextToClipboard). The dispatcher
// installs the runner (it owns the editor helper); nil = no-op.
@property (nonatomic, copy, nullable) void (^markedToClipRunner)(void);

// PORT SEAM (Phase 25 suite): the dialog's Find Next / Find Previous button
// actions (the reference's IDOK / IDC_FINDPREV WM_COMMAND handlers). The
// suite drives the full button path (combo read + updateCombo history +
// direction + wrap messages) without owning the private controls.
- (void)findNextClicked:(nullable id)sender;
- (void)findPrevClicked:(nullable id)sender;

// PORT SEAM (Phase 25 QA hook): the reduced-mode toggle button action
// (IDD_RESIZE_TOGGLE_BUTTON / IDC_RESIZEBUTTON).
- (void)resizeToggleClicked:(nullable id)sender;

// PORT SEAM (Phase 25 QA hook): flip the "Highlight all matches in finding"
// checkbox after creation (its normal source is fillFindHistory, which runs
// only once) and re-run the highlighting.
- (void)setHighlightMatchesChecked:(BOOL)on;

// PORT SEAM (Phase-26 suite): select a search-mode radio programmatically —
// the user's IDNORMAL/IDEXTENDED/IDREGEXP click path (searchModeChanged:,
// :2797), including the regex side effects (whole-word disable, Find Prev
// gate, dot-matches-newline enable).
- (void)setSearchMode:(SearchType)mode;

// PORT SEAM (Phase 25 suite): re-seed the combo + option controls from the
// live FindHistory (the fillFindHistory half of create). The suite restores
// the persisted FindHistory after exercising the dialog and needs the
// in-window state to match, so a later saveFindHistory writes the user's
// real history back, not the suite's searches.
- (void)reloadHistoryFromParameters;

// FindReplaceDlg::updateMatchHighlighting (:5106) — "highlight all matches
// while the dialog is open" (visible-lines window, FINDDLG_HIGHLIGHT_INDIC).
- (void)updateMatchHighlighting;

// Close box / Escape (the dialog's IDCANCEL branch, :2139) — hide, clear the
// strip, drop the match highlighting, focus the editor.
- (void)dismiss;

// The current Cocoa frame in the reference's Win32 RECT convention (top-left
// origin, y-down) — read for config persistence (writeFindWindowPosition).
- (NppDockRect)win32PositionRect;

// ---- Phase 28: Find in Files tab + the Search Results panel ---------------

// The Finder panel (FindReplaceDlg::_pFinder) — created lazily on the first
// findAllIn (FindReplaceDlg.cpp:3912-4006). The creation itself runs through
// the finderCreator seam (AppDelegate owns the docking manager and installs
// the window + registration); nil while no search has run (the reference's
// !_pFinder guards, e.g. gotoNextFoundResult :913 via the Search menu).
@property (nonatomic, readonly, nullable) NppSearchResultWindow *finderPanel;
// Seam: create + register the Finder dockable panel; returns the panel, or
// nil when there is no docking host (window-less suite hosts).
@property (nonatomic, copy, nullable) NppSearchResultWindow * (^finderCreator)(void);

// Phase 29 seam — Finder::createFinder (FindReplaceDlg.cpp:4065-4160): the
// extra VOLATILE "Search results" panel a Find-in-Finder run writes into.
// The AppDelegate installs the real creator (panel + registerDockablePanel
// + app-side retain, mirroring the _findersOfFinder vector); the panel
// keeps the Finder class default _canBeVolatiled = true (FindReplaceDlg.
// h:212 — createFinder never calls setVolatiled, only findAllIn :3918
// clears the flag on the main panel). nil seam = createVolatileFinder
// falls back to finderCreator so window-less suite hosts get a standalone
// panel.
@property (nonatomic, copy, nullable) NppSearchResultWindow * (^volatileFinderCreator)(void);
// The createFinder equivalent (nil when no host answers either seam).
- (nullable NppSearchResultWindow *)createVolatileFinder;

// The _findersOfFinder list (FindReplaceDlg.h:222). The port keeps the
// app-side retain (the volatileFinderCreator comment above), so the list is
// read back through this block, installed by the AppDelegate next to the
// creator.
@property (nonatomic, copy, nullable) NSArray<NppSearchResultWindow *> * (^volatileFindersProvider)(void);

// FindReplaceDlg::updateFinderScintillaForNpc (FindReplaceDlg.h:412-424) —
// the NPPM_INTERNAL_SETNPC / NPPM_INTERNAL_NPCFORMCHANGED tail: the main
// panel gets the onlyColor argument, the volatile finders always the full
// form (the reference does not forward the parameter — kept verbatim).
- (void)updateFinderScintillaForNpc:(BOOL)onlyColor;

// FindReplaceDlg::focusOnFinder (FindReplaceDlg.h:371).
- (void)focusOnFinder;
// FindReplaceDlg::gotoNextFoundResult (:322) — F4 (0/1 next, -1 previous);
// no-op while the panel is uncreated (the reference's _pFinder guard).
- (void)gotoNextFoundResult:(int)direction;

// The dispatcher's Notepad_plus.cpp flows call these (the FindReplaceDlg.h
// :326/:329/:345/:346/:362/:367 wrappers): the result-count stash, the
// search-header open, the merge/summary close, and the walker inputs.
- (void)putFindResult:(int)result;
- (void)beginNewFilesSearch;
- (void)finishFilesSearch:(int)count countSearched:(int)searchedCount
 searchedEntireNotSelection:(bool)searchedEntireNotSelection;
- (std::wstring)dir2Search;                        // getDir2Search
- (std::wstring)filters;                           // getFilters
- (BOOL)isRecursive;                               // isRecursive
- (BOOL)isInHiddenDir;                             // isInHiddenDir
// The project-panel trio (:347-349, Phase 48) — createFilelistForProjects
// (Notepad_plus.cpp:2023) asks the dialog which panels the search covers.
- (BOOL)isProjectPanel_1;
- (BOOL)isProjectPanel_2;
- (BOOL)isProjectPanel_3;
// getAndValidatePatterns (:4454) — cutString + the "*.*" fallbacks.
- (void)getAndValidatePatterns:(std::vector<std::wstring> &)patternVect;
// setFindInFilesDirFilter (:4966) — set the dir/filter fields (NULL = skip).
- (void)setFindInFilesDirFilter:(nullable const wchar_t *)dir filters:(nullable const wchar_t *)filters;

// FindReplaceDlg::findAllIn (:3909) — the lazy Finder creation, the purge,
// the @MarkingsStruct first-install, the WM_FIND* hop through the runner,
// the hits-string/focus result handling. The button handlers + the
// dispatcher's NPPM_LAUNCHFINDINFILESDLG path run it.
- (void)findAllIn:(InWhat)op;

// The WM_FIND*/WM_REPLACEINFILES hop (NppBigSwitch.cpp) — the dispatcher
// installs the runner (it owns the walker + progress + scratch-doc loops);
// returns the reference's BOOL (YES = search ran, NO = bad directory). nil
// runner = NO (window-less hosts). limitToSelection is set for
// CURR_DOC_SELECTION only (findAllIn :4057).
@property (nonatomic, copy, nullable) BOOL (^findAllInRunner)(InWhat op, BOOL limitToSelection);
// WM_REPLACEINFILES (the Replace in Files button) — same ownership notes.
@property (nonatomic, copy, nullable) void (^replaceInFilesRunner)(void);
// PORT SEAM (Phase 28 suite): replaceInFilesConfirmCheck (:5802) — when set,
// called instead of the modal "Are you sure?" box; YES = OK clicked.
@property (nonatomic, copy, nullable) BOOL (^replaceInFilesConfirmHandler)(const std::wstring &directory,
                                                                            const std::wstring &fileTypes);

// PORT SEAM (Phase 28 suite): the FiF tab + Find-All button actions (the
// reference's IDD_FINDINFILES_FIND_BUTTON / IDD_FINDINFILES_REPLACEINFILES /
// IDC_FINDALL_CURRENTFILE / IDC_FINDALL_OPENEDFILES /
// IDD_FINDINFILES_SETDIRFROMDOC_BUTTON / IDD_FINDINFILES_BROWSE_BUTTON
// WM_COMMAND handlers).
- (void)findInFilesClicked:(nullable id)sender;
- (void)replaceInFilesClicked:(nullable id)sender;
- (void)findAllInCurrentDocClicked:(nullable id)sender;
- (void)findAllInOpenedDocsClicked:(nullable id)sender;
- (void)dirFromDocClicked:(nullable id)sender;
- (void)browseFolderClicked:(nullable id)sender;
// FindReplaceDlg::enableFindInFilesFunc (:5621) — switch to the FiF tab.
- (void)enableFindInFilesFunc;

// ---------------------------------------------------------------------------
// Phase 48 — the Find in Projects tab (FindReplaceDlg.cpp:5636 + the
// project-check pair at :4981-5045).
// ---------------------------------------------------------------------------

// FindReplaceDlg::enableFindInProjectsFunc (:5636) — switch to the FIP tab
// (the matrix with projectPanels = true, then the "at least one panel is
// checked" enablement of both right-column buttons).
- (void)enableFindInProjectsFunc;

// FindReplaceDlg::enableFindInFilesControls (:4382) — the shared FiF/FIP
// visibility matrix (the two tab functions run it with true/false and
// true/true).
- (void)enableFindInFilesControls:(BOOL)isEnable projectPanels:(BOOL)projectPanels;

// FindReplaceDlg::enableProjectCheckmarks (:4981) — the WM_ACTIVATE hop
// (:1950): every panel that is not open loses its checkmark (in both option
// sets) and its box, and the two right-column buttons follow what is left.
- (void)enableProjectCheckmarks;

// FindReplaceDlg::setProjectCheckmarks (:5018) — the NPPM_INTERNAL_FINDINPROJECTS
// entry (NppBigSwitch.cpp:558): bit N of the mask checks Project Panel N + 1.
// The reference's nullable history pointer is always NULL at that call site
// (the live FindHistory is the fallback).
- (void)setProjectCheckmarks:(nullable FindHistory *)findHistory mask:(NSInteger)msk;

// FindReplaceDlg::replaceInProjectsConfirmCheck (:5824) — the "Are you sure?"
// gate of the Replace in Projects flow (both the live button and the recorded
// macro step run it).
- (BOOL)replaceInProjectsConfirmCheck;

// WM_REPLACEINPROJECTS (NppBigSwitch.cpp:526-530 → replaceInProjects) — the
// dispatcher installs the runner (it owns the project file list + the walker).
@property (nonatomic, copy, nullable) void (^replaceInProjectsRunner)(void);

// PORT SEAM (Phase 48 suite): replaceInProjectsConfirmCheck — when set, called
// instead of the modal "Are you sure?" box; YES = OK clicked.
@property (nonatomic, copy, nullable) BOOL (^replaceInProjectsConfirmHandler)(void);

// PORT SEAM (Phase 48): GetMenuState(NPPM_INTERNAL_GETMENU,
// IDM_VIEW_PROJECT_PANEL_N, MF_BYCOMMAND)'s MF_CHECKED bit
// (FindReplaceDlg.cpp:4994-4996). The dispatcher answers from its
// checkMenuItem/_toolBar.setCheck store; nil = no menu handle, so
// enableProjectCheckmarks does nothing at all (the reference's hMenu == NULL
// branch).
@property (nonatomic, copy, nullable) BOOL (^projectPanelCheckedHandler)(NSInteger panelCmd);

// PORT SEAM (Phase 48 suite): the FIP tab's actions + the trio's accessors
// (the reference's IDD_FINDINFILES_REPLACEINPROJECTS /
// IDD_FINDINFILES_PROJECT*_CHECK WM_COMMAND handlers).
- (void)replaceInProjectsClicked:(nullable id)sender;
- (void)projectCheckToggled:(nullable id)sender;
- (nullable NSButton *)projectCheckAt:(NSInteger)index;   // 0..2 → PROJECT1..3
// PORT SEAM (Phase 48 suite): the enablement of the FIP tab's two right-column
// buttons — the writes the reference's enableFindDlgItem pairs do
// (enableFindInProjectsFunc :5647-5649, enableProjectCheckmarks :5013-5014,
// setProjectCheckmarks :5041-5044). IDD_FINDINFILES_FIND_BUTTON is the port's
// _btnFindAll, IDD_FINDINFILES_REPLACEINPROJECTS is _btnReplaceInProjects.
- (BOOL)findAllEnabled;
- (BOOL)replaceInProjectsEnabled;

// PORT SEAM (Phase 28 suite): drop the Finder panel reference (the suite
// installs a standalone, unregistered panel through finderCreator; the app
// delegate's real creator is restored by the suite afterwards, and the next
// real findAllIn must create the registered one).
- (void)resetFinderPanelForSuite;

// PORT SEAM (Phase 28 suite): pin the shared search options the FiF/Find-All
// flows use (Match case/Whole word/In selection off, Normal mode, .-matches-
// newline off) so the suite's corpora are deterministic regardless of the
// user's persisted FindHistory (the p25-27 dialog tests drove the engine
// with explicit FindOptions; the Phase-28 flows read the dialog's _options).
- (void)pinDialogSearchOptions;

// PORT SEAM (Phase 28 suite): the putFindResult stash (FindReplaceDlg.h:326
// _findAllResult — the reference reads it back inside findAllIn's result
// branch, :4044; the port exposes it for the suite's flow assertions).
- (int)lastFindAllResult;

// PORT SEAM (Phase 28 suite): the FiF fields' text + the two option
// checkboxes (the reference's GetDlgItemText/SetDlgItemText/BM_SETCHECK/
// isCheckedOrNot reads inside its handlers).
- (std::wstring)filtersFieldText;
- (std::wstring)directoryFieldText;
- (BOOL)recursiveChecked;
- (BOOL)hiddenChecked;
// programmatic user clicks (set the box + run the WM_COMMAND persistence).
- (void)setRecursiveChecked:(BOOL)on;
- (void)setHiddenChecked:(BOOL)on;
// PORT SEAM (Phase 28 suite): the In-selection checkbox through the user's
// click path — enablement + BM_SETCHECK + the BN_CLICKED handler that mirrors
// it into _options._isInSelection. A hidden dialog never receives WM_ACTIVATE,
// so the enablement the real dialog derives from the selection is applied
// here (setEnabled:on — off restores the disabled default).
- (void)setInSelectionCheckedForSuite:(BOOL)on;

// ---------------------------------------------------------------------------
// Phase 43 — the recorded Find/Replace step (the macro chain's mtSavedSnR type)
// ---------------------------------------------------------------------------

// The WM_FRSAVE_INT / WM_FRSAVE_STR target, i.e. Notepad_plus (the port's
// command dispatcher). The reference sends to its _hParent, which always
// exists; a nil host drops the step (docs/PLATFORM_MAPPING.md).
@property (nonatomic, weak, nullable) NppCommandDispatcher *macroHost;

// FindReplaceDlg::saveInMacro (:4467-4516) — stream the dialog's current
// options to the macro chain as the saved-command step: INIT, the "Find what"
// (empty for Clear All), the search mode, the "Replace with" for replace
// operations, the FiF/FiP directory + filters, the option-flag word and finally
// EXEC with the clicked control id as its verb.
- (void)saveInMacro:(NSInteger)cmd cmdType:(int)cmdType;

// FindReplaceDlg::execSavedCommand (:4647-4926) — one step of that stream read
// back during macro playback. The accumulating step lives in a temporary
// FindOption (_env, the reference's static indirection: FindReplaceDlg.h
// :284-289 — _options is static and _env points at it, except while a saved
// command is being replayed).
- (void)execSavedCommand:(int)cmd
				intValue:(NSUInteger)intValue
			 stringValue:(const std::wstring &)stringValue;

// PORT SEAM (Phase 43 suite): the engine-facing options pointer — the
// reference's _env (FindReplaceDlg.h:285/289). &_options except while
// execSavedCommand accumulates a saved command.
- (FindOption *)macroEnv;

@end

NS_ASSUME_NONNULL_END
