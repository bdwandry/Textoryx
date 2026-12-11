// NppIncrementalSearchBar.h — port of FindIncrementDlg (ScintillaComponent/
// FindReplaceDlg.cpp:6571+, Phase 27): the incremental search bar, the
// child dialog the Windows build docks as a ReBar band (REBAR_BAR_SEARCH,
// RBBS_BREAK — a row of its own; the bottom rebar by default, the top one
// when FindHistory._incrementalSearchBarAtTop, NppBigSwitch.cpp:2771-2791).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * IDD_INCREMENT_FIND (DS_CONTROL|WS_CHILD, 880x20 DLUs, rebar band) ->
//     an NSView band the shell content view lays out full-width at the
//     bottom of the document area (above the status bar) or at the top
//     (below the toolbar) per _incrementalSearchBarAtTop — the same two
//     positions the two rebar bands give Windows. The band hides/shows
//     (setIDVisible ↔ setHidden + relayout).
//   * WM_CTLCOLOREDIT red-on-not-found (BCKGRD_COLOR RGB(255,102,102) +
//     TXT_COLOR white, FindReplaceDlg.cpp:6615-6638) -> the field's
//     backgroundColor/textColor switched with the last find status.
//   * The accelerator table's IDM_SEARCH_FINDINCREMENT (Ctrl+Alt+I) reaches
//     the bar through the dispatcher seam (the reference's WM_COMMAND hop to
//     the focused dialog).
//   * The bar's search runs the shared processFindNext engine with
//     First/NextIncremental (no dialog messages — the reference's
//     incrementalType guard), the "Highlight all" checkbox drives
//     nppProcessAll(ProcessMarkAll_IncSearch) on the selection (the
//     reference's markSelectedTextInc, :6838), and the "Count" checkbox
//     nppProcessAll(ProcessCountAll) for the "nth/total" status.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppViewManager;
@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppIncrementalSearchBar : NSView

// The band is created once (hidden) and handed to the shell content view
// (setIncrementalSearchBar:). The dispatcher's IDM_SEARCH_FINDINCREMENT
// handler drives showOrFocus.
- (instancetype)initWithViewManager:(NppViewManager *)viewManager
                         dispatcher:(nullable NppCommandDispatcher *)dispatcher;

// FindIncrementDlg::display(true/false) (:6591) — show (focus + select-all
// the field) or hide (the band keeps its controls).
- (void)display:(BOOL)toShow;

// Window::isVisible — the band shown right now (the dispatcher's toggle).
@property (nonatomic, readonly) BOOL barVisible;

// The IDM_SEARCH_FINDINCREMENT re-entry (:6700-6710): focus back to the
// field when focus is elsewhere, otherwise repeat the search forwards.
- (void)showOrFocus;

// PORT SEAM (Phase-27 suite): the field's text + the <>/Enter actions —
// IDC_INCFINDTEXT EN_CHANGE / IDC_INCFINDNXTOK / IDC_INCFINDPREVOK (the
// reference's WM_COMMAND ids).
- (void)simulateTyping:(NSString *)text;
- (void)findNextClicked:(nullable id)sender;
- (void)findPrevClicked:(nullable id)sender;

// PORT SEAM (Phase-27 suite): the "˅/˄" top/bottom toggle (IDC_GOUPDOWN_
// TOGGLE_BUTTON, :6676-6685) and the checkbox toggles (IDC_INCFINDMATCH-
// CASE / IDC_INCFINDHILITEALL / IDC_INCFINDCOUNT, :6722-6739).
- (void)togglePositionClicked:(nullable id)sender;
- (void)matchCaseToggled:(nullable id)sender;
- (void)highlightAllToggled:(nullable id)sender;
- (void)countToggled:(nullable id)sender;

// PORT SEAM (Phase-27 suite): the IDCANCEL close (:6687-6692) and the
// status label's current text (IDC_INCFINDSTATUS).
- (void)closeClicked:(nullable id)sender;
- (NSString *)statusText;

// PORT SEAM (Phase-27 suite): programmatic checkbox clicks (the user's
// IDC_INCFINDMATCHCASE / IDC_INCFINDHILITEALL / IDC_INCFINDCOUNT path —
// set the box + run the WM_COMMAND handler, persistence included).
- (void)setMatchCaseChecked:(BOOL)on;
- (void)setHighlightAllChecked:(BOOL)on;
- (void)setCountChecked:(BOOL)on;

@end

NS_ASSUME_NONNULL_END
