// NppClipboardHistoryPanel.h — macOS counterpart of the Clipboard History panel
// (PowerEditor/src/WinControls/ClipboardHistory/clipboardHistoryPanel.{h,cpp}
// 109 + 396 lines + clipboardHistoryPanel.rc + clipboardFormats.h:23).
//
// The Windows original is DockingDlgInterface(IDD_CLIPBOARDHISTORY_PANEL) — a
// 142×324 dialog whose client area is ONE report-mode list view (CBHListView:
// LVS_REPORT | LVS_SINGLESEL | LVS_SHOWSELALWAYS | LVS_NOCOLUMNHEADER, extended
// LVS_EX_FULLROWSELECT | LVS_EX_LABELTIP | LVS_EX_BORDERSELECT |
// LVS_EX_DOUBLEBUFFER) with a single width-only column and text-only items. It
// is the clipboard viewer: WM_INITDIALOG joins the chain with
// SetClipboardViewer and every WM_DRAWCLIPBOARD reads the clipboard
// (getClipboadData) and pushes it to the TOP of the list
// (addToClipboadHistory), so the newest copy is row 0 and the list is the
// machine's copy history — with no entry limit at all (the panel has no
// max-entry preference in this version). Double-clicking a row writes that
// entry into the editor at the selection (onDoubleClick). The model is a
// std::vector<ClipboardDataInfo> of raw bytes: CF_UNICODETEXT's payload
// (UTF-16 + the terminating NUL) for text, or the CF_TEXT bytes plus
// _isBinaryContained when the clipboard also carries Notepad++'s own
// "Notepad++ Binary Length" format (the Copy/Cut Binary Content pair).
// This port reproduces that 1:1 (docs/PLATFORM_MAPPING.md, Phase 49):
//
//   * DockingDlgInterface + the launchClipboardHistoryPanel DockedWidgetData
//     block -> the NppDockablePanel protocol on NppDockingManager
//     (DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
//     IDM_EDIT_CLIPBOARDHISTORY_PANEL, the tab icon IDR_CLIPBOARDPANEL_ICO*,
//     title ClipboardHistory/PanelTitle = "Clipboard History");
//   * the clipboard viewer chain (SetClipboardViewer / WM_DRAWCLIPBOARD /
//     WM_CHANGECBCHAIN / ChangeClipboardChain) -> an NSPasteboard changeCount
//     poll (Tier-2: macOS exposes no clipboard chain; polling the general
//     pasteboard's changeCount is the native equivalent, and -pollClipboard
//     below is the verbatim WM_DRAWCLIPBOARD body);
//   * the ListView -> one view-based NSTableView with NO header, single
//     selection, no grid and one full-width column; the item array is
//     _clipboardDataInfos below, one row per record;
//   * NM_DBLCLK + ListView_GetNextItem(LVNI_SELECTED) -> the table's
//     doubleAction reading its own selectedRow, then the verbatim onDoubleClick
//     byte plumbing (SCI_REPLACESEL "" + SCI_ADDTEXT + grabFocus);
//   * the panel's lifetime (Notepad_plus::_pClipboardHistoryPanel) -> the
//     dispatcher's lazy create on the first IDM_EDIT_CLIPBOARDHISTORY_PANEL
//     (NppCommands.cpp:1113-1128), which never destroys it: the poll keeps
//     recording while the panel is hidden, exactly like a hidden window stays
//     in the clipboard chain.
//
// Tier-3 deltas (documented where they occur in the .mm): the dotted focus
// rectangle LVS_EX_BORDERSELECT draws over the selected row is reproduced by
// the row view (in the inverse of the row's background, the way Win32's
// DrawFocusRect NOT-XORs), the ellipsis is the native truncation instead of the
// list view's "..", the label tooltip (LVS_EX_LABELTIP) is the native
// NSToolTip mechanism, and the 8-pt "MS Sans Serif" dialog font is the 11-pt
// system font (the mapping the Function List / Document List / Project Panel
// already make).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // COLORREF-free Win32 aliases
#include "NppColors.h"      // COLORREF

@class NppCbhRowView;
@class NppCbhTableView;
@class NppCommandDispatcher;
@class NppDockingManager;
@class NppViewManager;

// clipboardHistoryPanel.h:32 — CH_PROJECTPANELTITLE, the DockedWidgetData
// pszName the reference reads from the ClipboardHistory/PanelTitle attribute.
#define CH_PROJECTPANELTITLE  @"Clipboard History"

// clipboardHistoryPanel.h:36-39 — ClipboardDataInfo, verbatim. _data is the
// clipboard payload: for text the CF_UNICODETEXT bytes (UTF-16 + NUL), for the
// binary copy the CF_TEXT bytes. The 2-byte unit is spelled out in the .mm as
// char16_t, since the port's wchar_t is UTF-32 (Tier-2 note there).
struct NppClipboardDataInfo {
	std::vector<unsigned char> _data;
	bool _isBinaryContained = false;
};

// clipboardHistoryPanel.cpp:309 — the panel's one message box is
// MB_OK | MB_APPLMODAL ("Clipboard problem"), so the seam needs no styles
// beyond the OK box; the enum keeps the panel-box idiom of the other panels.
enum NppClipboardAskStyle {
	kClipboardAskOk = 0      // MB_OK | MB_APPLMODAL
};

NS_ASSUME_NONNULL_BEGIN

@interface NppClipboardHistoryPanel : NSObject <NppDockablePanel>
{
	// clipboardHistoryPanel.h:97 — the history, newest first. The rows are this
	// vector's indices, so the reference's "list index == model index" holds.
	std::vector<NppClipboardDataInfo> _clipboardDataInfos;

	// clipboardHistoryPanel.h:100 — `bool _isTrackingClipboardOps = true`, the
	// flag the encoding-conversion commands flip around their own copy
	// (NppCommands.cpp:3367-3376) so the conversion does not pollute history.
	BOOL _isTrackingClipboardOps;

	// The changeCount seen by the last poll (the WM_DRAWCLIPBOARD edge).
	NSInteger _lastChangeCount;

	// launchClipboardHistoryPanel :7610-7612 — the editor's default colours.
	COLORREF _bgColor;
	COLORREF _fgColor;
}

// The panel writes into the editor through the view manager (the reference's
// ScintillaEditView **_ppEditView, clipboardHistoryPanel.h:96), docks through
// the docking manager and posts its own toggle command through the dispatcher
// (the DMN_CLOSE hop, clipboardHistoryPanel.cpp:376-380).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1115 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;
// clipboardHistoryPanel.h:86-90 — trackClipboardOps(bTrack) RETURNS the
// previous state; -trackClipboardOps: is that method verbatim and this is the
// read-only view of the flag.
@property (nonatomic, readonly) BOOL isTrackingClipboardOps;

// Notepad_plus::launchClipboardHistoryPanel's init(hInst, hParent, &pEditView)
// (:7579) — the dialog-creation hop, i.e. WM_INITDIALOG (:317-326): join the
// clipboard chain, build the list view, setFontForChild, display. The dispatcher
// calls it right after wiring viewManager/docking/dispatcher, before
// registering the panel (the reference's own order).
- (void)initPanel;

// ---- the clipboard viewer (clipboardHistoryPanel.cpp:343-357) --------------
// The WM_DRAWCLIPBOARD body: when tracking, read the clipboard and record it.
// The NSPasteboard changeCount poll drives it in production.
- (void)pollClipboard;
// clipboardHistoryPanel.h:86-90 — the guard the CONV2 encoding commands use.
- (BOOL)trackClipboardOps:(BOOL)bTrack;

// ---- the model (clipboardHistoryPanel.cpp) --------------------------------
// getClipboadData (:43-102) — the current clipboard payload (the reference's
// typo kept: it is spelled that way in the Windows source).
- (NppClipboardDataInfo)getClipboadData;
// getClipboardDataIndex (:140-167) — the byte-for-byte search, -1 when absent.
- (NSInteger)getClipboardDataIndex:(const NppClipboardDataInfo &)cbd;
// getDisplayStr (:169-222) — the row label: the binary bytes or the UTF-16
// text, cut at MAX_PATH - 3 code units with the surrogate-pair rule and "...".
- (NSString *)getDisplayStr:(const NppClipboardDataInfo &)cbd;
// addToClipboadHistory (:224-252) — the duplicate rotates to the front (and its
// old row is deleted), otherwise the record is inserted at the front; then the
// new row lands at index 0.
- (void)addToClipboadHistory:(const NppClipboardDataInfo &)cbd;

// ---- the double-click paste (clipboardHistoryPanel.cpp:254-311) -----------
// NM_DBLCLK + onDoubleClick — pastes the SELECTED row into the editor. The
// selection is read inside, exactly like ListView_GetNextItem(LVNI_SELECTED).
- (void)onDoubleClick;

// ---- the panel's own windows (Notepad_plus.cpp:7572-7617) -----------------
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
// DockingDlgInterface::setBackgroundColor/setForegroundColor
// (clipboardHistoryPanel.h:76-84).
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColor;
// NPPM_INTERNAL_REFRESHDARKMODE (:328-332) — the Phase-55 seam.
- (void)refreshDarkMode;

// ---- self-test seams ------------------------------------------------------
// ListView_GetItemCount.
- (NSInteger)nbItem;
// The record at index (nullptr out of range) — the reference reads its own
// vector the same way the list view reads its items.
- (const NppClipboardDataInfo *)dataAtIndex:(NSInteger)index;
// getDisplayStr of the row (what the list shows).
- (NSString *)displayStrAtIndex:(NSInteger)index;
// Selects a row (LVS_SINGLESEL — the reference's single selection) so
// -onDoubleClick has something to read; -1 clears the selection.
- (void)selectRow:(NSInteger)index;
// The selected row (ListView_GetNextItem(-1, LVNI_SELECTED), -1 when none).
- (NSInteger)selectedRow;
// ListView_SetTextColor (clipboardHistoryPanel.h:81-84) — pushes the colour onto
// the visible rows and repaints. COLOR_HIGHLIGHTTEXT is not part of it: the item
// draw takes that one up from the draw state (LVIS_SELECTED + the emphasis).
- (void)refreshRowColours;
// The row view's label + the colour it paints it with — the suite's read of the
// item draw: LVITEM.pszText reaching the row, and the ListView_SetTextColor
// value. -isRowSelectedAtIndex: is the LVIS_SELECTED bit the draw tests.
- (NSString *)labelTextAtIndex:(NSInteger)index;
- (NSColor *)labelTextColorAtIndex:(NSInteger)index;
- (BOOL)isRowSelectedAtIndex:(NSInteger)index;
// Pushes one record straight into the model + the list, standing for the two
// lines addToClipboadHistory runs after its guards. The suite needs it for the
// shapes the clipboard cannot produce (an odd byte count, a payload whose
// length format overruns the raw data).
- (NSInteger)injectClipboardData:(const NppClipboardDataInfo &)cbd;
// Empties the history. The reference has NO clear-all (its history is
// per-process and dies with the app — Notepad_plus.cpp:249 is the only
// teardown), so this exists only so the suite can leave the panel as it found
// it; nothing in the port's own command surface calls it.
- (void)removeAllClipboardData;
// The list's current background (the suite's read of ListView_SetBkColor's
// effect — the reference stores nothing, it hands the colour to the control).
- (NSColor *)listBackgroundColor;
// The column width (CBHListView::reSizeToWH keeps it at the list's client
// width) and the list view's own frame.
- (CGFloat)columnWidth;
// The message box (clipboardHistoryPanel.cpp:309). nil in production, where the
// box is an NSAlert.
@property (nonatomic, copy, nullable) NSInteger (^askHandler)(NSString *text, NSString *title, NppClipboardAskStyle style);

@end

NS_ASSUME_NONNULL_END
