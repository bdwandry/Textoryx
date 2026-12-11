// NppShortcutMapperDialog.h — the Shortcut Editor: the five tabs, the grid of
// key bindings, the filter, the conflict line and Modify/Clear/Delete (Phase 45).
//
// Windows sources: PowerEditor/src/WinControls/Grid/ShortcutMapper.h:35-113 (the
// class), ShortcutMapper.cpp:39-645 (setup, tabs, grid metrics, resize),
// :645-820 (run_dlgProc: init, size, tabs, conflict probe, Close), :822-1245
// (Clear / Modify / Delete), :1246-1330 (the grid's notifications: double-click,
// right-click menu, VK_DELETE, row changed), :1391-1404 (the filter + its ✕) and
// ShortcutMapper.rc:20-33 (IDD_SHORTCUTMAPPER_DLG, 450×353 dialog units).
//
// The reference's one object is the dialog, the grid control and the logic. The
// port split those in two (Tier-2, docs/PLATFORM_MAPPING.md): NppShortcutMapper
// (NppCore) holds every decision — the tab state, the filter words, the row →
// model index map, the per-tab saved view, the row matrix, the conflict scan and
// the model edits — and this class is the AppKit shell that shows the matrix and
// forwards the clicks, exactly like the BabyGrid control and the dialog template
// do on Windows. Which side a given line lives on is decided by the same rule as
// in the earlier phases: what the suite can check without a window is in
// NppCore, what only a window can do is here.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `ShortcutMapper::doDialog` is `StaticDialog::myCreateDialogBoxIndirectParam`
//     (ShortcutMapper.h:44-48) — a *modal* dialog box, built fresh by each of the
//     three menu commands (NppCommands.cpp:3502-3512) and destroyed when it
//     closes. → a modal window + `[NSApp runModalForWindow:]`; IDOK (the Close
//     button, Enter) → 0 and IDCANCEL (Esc) → -1, the reference's two EndDialog
//     codes (:812-821), which its caller ignores.
//   * The dialog is WS_THICKFRAME | WS_MAXIMIZEBOX with `resizeDialogElements`
//     re-laying out on every WM_SIZE → an NSWindow with NSWindowStyleMaskResizable
//     and the same autoresizing rules: the grid grows with the window, the four
//     buttons stay centred as a group, the filter row and the info box stay
//     full-width. The numbers below are the *post-resize* ones (`resizeDialogElements`
//     runs at creation, so they are what a Windows user sees): tab strip
//     5,6,384,12; grid 6,18,438,258 (ShortcutMapper::getClientRect, :59-90:
//     top = the tab strip's bottom, bottom = the info box's top minus the
//     filter's gap, inset 6 on both sides); info box 6,281,438,29; "Filter:"
//     6,317; filter edit 32,315,404,12; ✕ 434,315,12,12; Modify 121,332, Clear
//     175,332, Delete 228,332, Close 282,332, each 47×14.
//   * `BabyGridWrapper` (the BABYGRID window class, created in initBabyGrid and
//     sized by getClientRect) → a view-based NSTableView in an NSScrollView, with
//     a leading row-number column (ROWSNUMBERED is BabyGrid's default and
//     ShortcutMapper never switches it off — only setColsNumbered(false), which
//     turns off the *column* numbers, :166) and a header view for the title row
//     (`setText(0, 1..3)`).
//     `setMarker(true)` → the row's protect colours: RGB(255,130,120) background,
//     RGB(244,10,20) while selected (RGB(230,194,190) when the window is not
//     key), white text on both (initBabyGrid, :176-212).
//     `makeColAutoWidth(true)` + EXTENDLASTCOLUMN → columns measured to their
//     longest cell, the last one filling the rest; column 0 fixed at "3 digit
//     widths + 3px" (setFontColRowMetrics, :137-139).
//     `setLastView(_lastHomeRow, _lastCursorRow)` → scroll to and select a row.
//     BGN_CELLDBCLICKED → `doubleAction:` (Modify), BGN_CELLRCLICKED → the
//     context menu, BGN_DELETECELL (VK_DELETE) → the Delete command,
//     BGN_ROWCHANGED → the selection handler.
//   * The grid fonts (`setFontColRowMetrics`: the dialog font +1 for the rows,
//     +3 bold for the header) → 12pt rows and 14pt bold header on the port's 11pt
//     dialog font.
//   * `ControlsTab` (SysTabControl32, 384×12 — a tab strip with no page) →
//     NSSegmentedControl, the port's own precedent for a tab strip (NppFindDialog).
//   * ES_MULTILINE | ES_READONLY | WS_VSCROLL info edit → a read-only NSTextView
//     in an NSScrollView. The reference's `\r\n`-joined conflict list is shown
//     with the line breaks it has.
//   * `NPPM_INTERNAL_FINDKEYCONFLICTS` from a nested "Shortcut" popup → the
//     popup's `conflictProbe` block, which calls NppShortcutMapper's
//     findKeyConflictsForCombo and refreshes the info box (ShortcutMapper.cpp:766-785).
//   * `Accelerator::updateShortcuts` / `ScintillaAccelerator::updateKeys` /
//     NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED / NativeLangSpeaker / NppDarkMode →
//     the host installed by NppCommandDispatcher (the Cocoa accelerator table and
//     the live editors), the port's own menu rebuild, localize() and Phase 55.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <memory>

#include "NppShortcutMapper.h"

@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppShortcutMapperDialog : NSObject
// The dialog's window, nil until it is built (the reference's _hSelf, which its own
// classes reach through Window::getHSelf). Phase 79's dump asks the dialog to build
// itself and then reads its tab order out of the controls without showing it: an
// invisible QA launch has to stay invisible, and a tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;


// ShortcutMapper::init(hInst, parent, initState) + doDialog — the initial tab is
// the one the menu command asked for (NppCommands.cpp:3506).
- (instancetype)initWithInitialState:(GridState)initialState;

// The `_hParent` of ShortcutMapper::init — the three services the reference asks
// its parent window for (ScintillaAccelerator::updateKeys' two editor views and
// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED's plugin manager) live behind the
// dispatcher on the port. The accelerator table needs no parent: it is the
// app's own (NppAcceleratorUpdate). nil = the headless case, in which those two
// services do nothing, exactly as the reference's null `_hParent` answers.
@property (nonatomic, weak, nullable) NppCommandDispatcher *dispatcher;

// StaticDialog::myCreateDialogBoxIndirectParam — the modal loop. IDOK/Close → 0,
// IDCANCEL/Esc/window close → -1.
- (NSInteger)runModal;

// ---- the model seam (suite + QA) --------------------------------------------
- (NppShortcutMapper &)mapper;

// ---- control seams ----------------------------------------------------------
@property (nonatomic, readonly) NSSegmentedControl *tabStrip;		// IDC_BABYGRID_TABBAR
@property (nonatomic, readonly) NSTableView *grid;				// the BabyGrid control
@property (nonatomic, readonly) NSTextView *infoField;			// IDC_BABYGRID_INFO
@property (nonatomic, readonly) NSTextField *filterField;		// IDC_BABYGRID_FILTER
@property (nonatomic, readonly) NSButton *filterClearButton;	// IDC_BABYGRID_FILTER_CLEAR
@property (nonatomic, readonly) NSButton *modifyButton;			// IDM_BABYGRID_MODIFY
@property (nonatomic, readonly) NSButton *clearButton;			// IDM_BABYGRID_CLEAR
@property (nonatomic, readonly) NSButton *deleteButton;			// IDM_BABYGRID_DELETE
@property (nonatomic, readonly) NSButton *closeButton;			// IDOK
- (NSString *)windowTitle;

// The grid, in the reference's 1-based row space (0 = no row, BabyGrid's
// getSelectedRow() answer for an empty grid). `gridColumn` is the reference's
// BabyGrid column number: 1 = Name, 2 = Shortcut, 3 = Category/Plugin.
- (NSInteger)gridRowCount;
- (NSInteger)selectedGridRow;
- (NSInteger)gridHomeRow;			// BabyGrid's getHomeRow()
- (void)selectGridRow:(NSInteger)row;
- (NSString *)gridCellText:(NSInteger)row column:(NSInteger)column;
- (NSString *)gridHeaderText:(NSInteger)column;
- (BOOL)gridRowIsMarked:(NSInteger)row;

// The two states BabyGrid paints a row from, both in AppKit's 0-based row space:
// the cursor row (BGHS.cursorrow — the port keeps it as the table's selection) and
// whether the grid control itself has the window's focus (BGHS.GRIDHASFOCUS, set by
// WM_SETFOCUS/WM_KILLFOCUS at BabyGrid.cpp:2714-2745 — the *grid*, not the window).
// `textColorForGridRow:` is the text colour that goes with them (:455-468).
- (BOOL)gridHasFocus;
- (BOOL)isCursorRow:(NSInteger)appRow;
- (NSColor *)textColorForGridRow:(NSInteger)appRow;

// NPPM_INTERNAL_FINDKEYCONFLICTS (:766-785) — the nested "Shortcut" popup's live
// probe. The row the cursor is on is skipped by its *real* index in the tab's list
// (`_shortcutIndex[getSelectedRow() - 1]`, :773-774), which stops being the visible
// row number as soon as the filter is on; the answer also lands in the info line.
- (BOOL)probeConflictForCombo:(KeyCombo *)combo;

// WM_NOTIFY TCN_SELCHANGE (:712-760) and WM_COMMAND (:822-1245, 1391-1404) —
// public so the suite can drive them with a nil sender.
- (void)selectTab:(nullable id)sender;			// the tab strip
- (void)selectTabAtIndex:(NSInteger)state;		// the same, by GridState
- (void)modifyClicked:(nullable id)sender;		// IDM_BABYGRID_MODIFY
- (void)clearClicked:(nullable id)sender;			// IDM_BABYGRID_CLEAR
- (void)deleteClicked:(nullable id)sender;			// IDM_BABYGRID_DELETE
- (void)closeClicked:(nullable id)sender;			// IDOK (Close, Enter)
- (void)cancelClicked:(nullable id)sender;			// IDCANCEL (Esc, the close box)
- (void)filterChanged:(nullable id)sender;			// EN_CHANGE on IDC_BABYGRID_FILTER
- (void)filterClearClicked:(nullable id)sender;		// IDC_BABYGRID_FILTER_CLEAR

// The grid's notifications (ShortcutMapper.cpp:1250-1330): the double-click and
// the right-click menu's three items, and the row-changed notification.
- (void)gridDoubleClick:(nullable id)sender;
- (nullable NSMenu *)gridContextMenu;

// Refills the table from the model, updates the three buttons' enablement and
// restores the tab's saved view (the reference's setLastView), and shows the
// info line. Public for the suite.
- (void)reloadGrid;

// The info line (IDC_BABYGRID_INFO).
- (NSString *)infoText;
- (void)setInfoText:(NSString *)text;

// EndDialog's code of the last run: 0 = OK (Close/Enter), -1 = Cancel (Esc, the
// close box). Kept so the suite can inspect a run driven through the handlers.
@property (nonatomic, readonly) NSInteger lastDialogResult;

// Suite seam: installed, it stands in for the modal "Shortcut" popup Modify
// opens (ShortcutMapper.cpp:1007/1024/1041/1058/1078 — `csc.doDialog()`, and
// `ScintillaKeyMap::doDialog()` on the last tab). It gets the tab's GridState and
// the row's *copy* (the same `Shortcut*` the Win32 popup edits through) and
// returns the EndDialog code the popup would have returned: -1 (IDCANCEL) leaves
// the model untouched, anything else with a changed copy is the reference's
// "OK and different" branch. With no seam installed the real popup runs.
@property (nonatomic, copy, nullable) NSInteger (^modifyPopupHandler)(NSInteger state, Shortcut *row);

// The "Are you sure you want to delete this shortcut?" box
// (NativeLangSpeaker::messageBox("SCMapperDoDeleteOrNot", …, MB_OKCANCEL),
// ShortcutMapper.cpp:1109-1115). Suite seam: installed, it answers for the alert
// (YES = IDOK, the row is deleted).
@property (nonatomic, copy, nullable) BOOL (^confirmDeleteHandler)(void);

// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED (ShortcutMapper.cpp:920-926 / :1056-1063 →
// NppBigSwitch.cpp:1047-1055) — the NPPN_SHORTCUTREMAPPED notification for the
// plugin that owns the command. The plugin manager is Phase 59, so the port
// records the request here; the model edit it accompanies is already done.
// `lastPluginShortcutModifiedCmd` is -1 until the first one, and
// `lastPluginShortcutModifiedCombo` is the cleared combo for the Clear command.
@property (nonatomic, readonly) NSInteger lastPluginShortcutModifiedCmd;
@property (nonatomic, readonly) KeyCombo lastPluginShortcutModifiedCombo;

@end

NS_ASSUME_NONNULL_END
