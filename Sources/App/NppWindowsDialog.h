// NppWindowsDialog.h — port of WindowsDlg (WinControls/WindowsDlg/
// WindowsDlg.{h,cpp} + WindowsDlg.rc): the "Windows" document-list dialog
// (Window menu, IDM_WINDOW_WINDOWS, NppCommands.cpp:4125). Lists every
// buffer of the active view's document tab (Name / Path / Type / Size /
// Modified time), click-to-sort headers (stable_sort, BufferEquivalent +
// NumericStringEquivalence natural order), multi-select with Activate /
// Save / Close window(s) / Sort tabs, the Copy Name(s)/Pathname(s) context
// menu, Ctrl+A / Ctrl+C and list type-ahead.
//
// The WDN_NOTIFY SendMessage pair (WindowsDlg -> NppBigSwitch.cpp:4512-4580)
// maps to direct calls on the dispatcher + view manager (Tier-3 — the
// registered-window-message round trip is a Win32 IPC mechanism):
//   * WDT_ACTIVATE -> activateDoc:                     (processed = TRUE)
//   * WDT_SAVE     -> fileSave: per selected tab index (processed = TRUE)
//   * WDT_CLOSE    -> fileClose:curView: per item + the closed-marker/
//                     index-shift bookkeeping          (processed = TRUE)
//   * WDT_SORT     -> setBuffer reorder + activateBuffer + the
//                     NPPM_INTERNAL_DOCORDERCHANGED note (Phase 47) —
//                     verbatim: the reference never sets processed here, so
//                     the dialog keeps its (stale-but-self-correcting) map
//                     and re-runs doColumnSort, reproduced exactly.
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * DialogBoxIndirectParam modal loop (myCreateDialogBoxIndirectParam) ->
//     NSApp runModalForWindow: (Tier-2). showWindow is the non-pumping
//     entry (suite + QA seams) — every control action is a direct call on
//     Cocoa, the modal loop is pure message dispatch.
//   * SysListView32 LVS_REPORT|LVS_OWNERDATA (LVEDISINFO pull model) ->
//     view-based NSTableView (the documented ListView mapping); the cell
//     text rules (dirty '*', " [Read Only]", path-minus-name, lang name,
//     docLength, "%04u-%02u-%02u %02u:%02u:%02u") are verbatim.
//   * LVN_COLUMNCLICK / LVCOLUMN header text ("⇵ "/"▽ "/"△ ") ->
//     NSTableColumn titles + per-column header action.
//   * WM_CHAR message hook + WM_CHAR_REPLACEMENT type-ahead -> table
//     keyDown (first-character match, skip-selected, restore + gated
//     NSBeep); GetKeyState(VK_CONTROL) -> the ⌘ modifier (the port's
//     Ctrl→⌘ convention).
//   * WM_CONTEXTMENU ContextMenu -> NSMenu (same two items).
//   * _lastKnownLocation (static, remembered across instances) -> a file
//     static NSRect.
//   * WinMgr responsive layout (WindowsDlgMap: list fills, bottom button
//     row) -> manual layout in the flipped content view.
//   * NppDarkMode / DPI V2 -> system appearance + NppDpiManager (inherent).
//   * changeDlgLang("Window") -> Tier-4 drop (localization deferred).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppViewManager;
@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppWindowsDialog : NSObject <NSWindowDelegate>
// The dialog's window, nil until it is built (the reference's _hSelf, which its own
// classes reach through Window::getHSelf). Phase 79's dump asks the dialog to build
// itself and then reads its tab order out of the controls without showing it: an
// invisible QA launch has to stay invisible, and a tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;


// WindowsDlg::init(hInst, parent, _pDocTab) (WindowsDlg.cpp:283) — the
// dialog works on the active view's document tab, re-read per operation
// like the reference's _pTab snapshot at init.
- (instancetype)initWithViewManager:(NppViewManager *)viewManager
						 dispatcher:(NppCommandDispatcher *)dispatcher;

// doDialog (WindowsDlg.cpp:741-748) — modal (EndDialog on close).
- (void)doDialog;
// Non-pumping show (suite + QA entry): onInitDialog + doRefresh, no modal
// loop. All actions below work identically.
- (void)showWindow;
- (BOOL)isWindowVisible;

// ---- control seams (suite + QA) --------------------------------------------
// The five column buttons in the reference map to the table's bottom-row
// buttons: IDOK Activate, IDC_WINDOWS_SAVE, IDC_WINDOWS_CLOSE,
// IDC_WINDOWS_SORT, IDCANCEL "&OK" (close).
- (void)activateCurrent;			// IDOK (only with exactly one selection)
- (void)doSave;						// IDC_WINDOWS_SAVE (WDT_SAVE)
- (void)doClose;					// IDC_WINDOWS_CLOSE (WDT_CLOSE)
- (void)sortTabsClicked;			// IDC_WINDOWS_SORT (WDT_SORT + resort)
- (void)cancelClicked;				// IDCANCEL — remember position, close
- (void)headerClicked:(id)sender;		// LVN_COLUMNCLICK (NSNumber column)
- (void)selectAllRows;				// LVN_KEYDOWN Ctrl+A
- (void)copySelectedPaths;			// LVN_KEYDOWN Ctrl+C / menu Copy Pathname(s)
- (void)putItemsToClipboard:(BOOL)isFullPath;	// WindowsDlg.cpp:1304

// The doRefresh / resetSelection / doCount trio, public for the suite.
- (void)doRefresh;
- (void)resetSelection;
- (void)doCount;

// Table seams.
- (NSInteger)rowCount;
- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column;
- (NSIndexSet *)selectedRows;
- (void)selectRows:(NSIndexSet *)rows;
- (NSString *)windowTitle;
- (NSString *)headerTitleAtColumn:(NSInteger)column;
// WM_CHAR_REPLACEMENT type-ahead (WindowsDlg.cpp:577-671), suite seam.
- (void)typeAheadCharacter:(unichar)ch;
// The row of the current tab (resetSelection's target), -1 when unmapped.
- (NSInteger)currentTabRow;

@end

NS_ASSUME_NONNULL_END
