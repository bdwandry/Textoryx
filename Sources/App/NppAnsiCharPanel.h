// NppAnsiCharPanel.h — macOS counterpart of the ASCII Codes Insertion panel
// (PowerEditor/src/WinControls/AnsiCharPanel/ansiCharPanel.{h,cpp} 70 + 242
// lines + asciiListView.{h,cpp} 34 + 575 + ansiCharPanel.rc + the shared
// ListView.{h,cpp} base) and of the Notepad_plus side that drives it
// (launchAnsiCharPanel, Notepad_plus.cpp:7710-7754, the IDM_EDIT_CHAR_PANEL
// toggle, NppCommands.cpp:1096-1111, the encoding-change hop
// (Notepad_plus.cpp:2808-2809) and the Style-Configurator colour hop
// (NppBigSwitch.cpp:2646-2650)).
//
// The Windows original is DockingDlgInterface(IDD_ANSIASCII_PANEL) — a
// 142×324 dialog whose whole client area is ONE report-mode list view
// (ListViewBase: LVS_REPORT | LVS_SINGLESEL | LVS_SHOWSELALWAYS |
// LVS_NOSORTHEADER, extended LVS_EX_FULLROWSELECT | LVS_EX_BORDERSELECT |
// LVS_EX_DOUBLEBUFFER, WS_BORDER) with SIX columns ("Value", "Hex",
// "Character", "HTML Name", "HTML Decimal", "HTML Hexadecimal") and exactly 256
// rows, one per byte value (AsciiListView::setValues). Double-clicking a cell
// writes that cell's text into the editor at the selection — except in column 2
// ("Character"), where the ROW INDEX is written as a byte instead
// (ansiCharPanel.cpp:100-127); Return does the byte form unconditionally
// (:129-147). The row set is rebuilt whenever the active buffer's encoding
// changes (switchEncoding, :43-47), because the "Character" column decodes the
// byte through that code page (asciiListView.cpp:121) and the HTML columns only
// exist for code page 0/1252 (:533-562).
// This port reproduces that 1:1 (docs/PLATFORM_MAPPING.md, Phase 50):
//
//   * DockingDlgInterface + the launchAnsiCharPanel DockedWidgetData block ->
//     the NppDockablePanel protocol on NppDockingManager (DWS_DF_CONT_RIGHT |
//     DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID IDM_EDIT_CHAR_PANEL, the tab icon
//     IDR_ASCIIPANEL_ICO*, title AsciiInsertion/PanelTitle = "ASCII Codes
//     Insertion Panel");
//   * the ListView -> one view-based NSTableView with a header (the reference's
//     LVS_NOSORTHEADER shows the header, it only removes the sort arrows),
//     single selection, no grid and six columns; the item array is _rows below,
//     so "list index == model index" holds exactly like the reference's
//     ListView items;
//   * NM_DBLCLK + ListView_SubItemHitTest + ListView_GetItem -> the table's
//     double-click hit test reading the row AND the column, then the verbatim
//     insertString/insertChar byte plumbing (SCI_REPLACESEL "" + SCI_ADDTEXT +
//     grabFocus, :211-214 / :238-241);
//   * LVN_KEYDOWN VK_RETURN -> the table's keyDown: on VK_RETURN-equivalent
//     (the Return key) reading getSelectedIndex() (ListView_GetSelectionMark);
//   * MultiByteToWideChar(codepage) + WideCharToMultiByte(CP_UTF8) ->
//     WcharMbcsConvertor::encode(codepage, SC_CP_UTF8, …) (the Tier-2 pair the
//     load path already uses; the reference's two calls are one iconv pass);
//   * the panel's lifetime (Notepad_plus::_pAnsiCharPanel) -> the dispatcher's
//     lazy create on the first IDM_EDIT_CHAR_PANEL, which never destroys it
//     (the reference's only delete is Notepad_plus.cpp:248).
//
// Tier-3 deltas (documented where they occur in the .mm): the six column widths
// are `avgWidth * kDefaultColBaseWidths` with avgWidth measured from the panel's
// own font instead of DPIManagerV2::getFontAvgAlphaWidth's 8pt "MS Sans Serif"
// (the port's fixed dialog-font mapping is the 11pt system font, the same
// substitution the Clipboard History / Document List panels make), the 14pt
// Windows row pitch becomes the 18pt the other plain report lists use, the
// dotted LVS_EX_BORDERSELECT frame is drawn by the row view in the inverse of
// the fill, and the header's sort arrows are absent because the reference's
// LVS_NOSORTHEADER never shows them.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <string>
#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // COLORREF-free Win32 aliases
#include "NppColors.h"      // COLORREF

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppViewManager;

// ansiCharPanel.h:28 — AI_PROJECTPANELTITLE. The macro keeps the Project Panel
// name it was copied from (the Clipboard History panel's CH_PROJECTPANELTITLE is
// the same copy-paste), and its value is this panel's caption.
#define AI_PROJECTPANELTITLE  @"ASCII Codes Insertion Panel"

// ansiCharPanel.cpp:41 — kDefaultColBaseWidths, the six column widths in the
// dialog font's average-character widths.
static const int kDefaultColBaseWidths[6] = { 6, 6, 10, 13, 14, 17 };

// asciiListView.cpp:520 — `for (int i = 0; i < 256; ++i)`: one row per byte.
static const int kAsciiRowCount = 256;

NS_ASSUME_NONNULL_BEGIN

@interface NppAnsiCharPanel : NSObject <NppDockablePanel>
{
	// asciiListView.h:33 — `int _codepage = -1`, the code page the rows were
	// built for. -1 until the first setValues, which is what makes the first
	// resetValues do the work instead of returning early.
	int _codepage;

	// The list's items: 256 rows of the six columns, in the reference's
	// addLine(values2Add) order (asciiListView.cpp:564-573).
	std::vector<std::vector<std::wstring>> _rows;

	// launchAnsiCharPanel :7746-7750 — getCurrentDefaultFgColor/BgColor, the
	// pair ListView_SetTextColor/SetBkColor receive.
	COLORREF _bgColor;
	COLORREF _fgColor;
}

// The panel writes into the editor through the view manager (the reference's
// ScintillaEditView **_ppEditView, ansiCharPanel.h:64), docks through the
// docking manager and posts its own toggle command through the dispatcher (the
// DMN_CLOSE hop, ansiCharPanel.cpp:93-98).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1098 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;

// launchAnsiCharPanel's init(hInst, hParent, &pEditView) (:7715) — the
// dialog-creation hop, i.e. WM_INITDIALOG (:53-81): add the six columns, build
// the list, setFontForChild, setValues(active encoding), display. The
// dispatcher calls it right after wiring viewManager/docking/dispatcher, before
// registering the panel (the reference's own order).
- (void)initPanel;

// ---- the model (asciiListView.cpp) ----------------------------------------
// setValues (:516-575) — build all 256 rows for `codepage` and append them. The
// reference appends (it is called on an empty list); the port's call is the
// same, and resetValues is the only path that reaches it twice.
- (void)setValues:(int)codepage;
// resetValues (:31-41) — the code page is first clamped (-1 -> 0), then an
// unchanged code page is a no-op, otherwise the list is emptied and refilled.
- (void)resetValues:(int)codepage;
// getAscii (:43-126) — the "Character" cell: the C0 mnemonics, "Space", "DEL",
// otherwise the byte decoded through the panel's code page.
- (NSString *)getAscii:(unsigned char)value;
// getHtmlName (:128-447) — the HTML entity name table.
+ (NSString *)getHtmlName:(unsigned char)value;
// getHtmlNumber (:449-514) — the HTML entity number, -1 when there is none.
+ (int)getHtmlNumber:(unsigned char)value;

// ---- the inserts (ansiCharPanel.cpp:184-242) ------------------------------
// insertChar — the byte at the selection, through the buffer's code page.
- (void)insertChar:(unsigned char)char2insert;
// insertString — the cell's text at the selection.
- (void)insertString:(NSString *)string2insert;
// NM_DBLCLK (:100-127) — the whole hit-test + read-cell + branch body, reading
// the cell the pointer is over (row AND column, ListView_SubItemHitTest).
- (void)onDoubleClickRow:(NSInteger)row column:(NSInteger)column;
// LVN_KEYDOWN VK_RETURN (:129-146) — the byte of the selected row.
- (void)returnKeyPressed;

// ---- the panel's own windows (Notepad_plus.cpp:7710-7754) -----------------
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
// DockingDlgInterface::setBackgroundColor/setForegroundColor
// (ansiCharPanel.h:49-58).
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColor;
// Notepad_plus::doTabChanged's `if (_pAnsiCharPanel)
// _pAnsiCharPanel->switchEncoding()` (:2808-2809) — the active buffer's new
// encoding, fed to resetValues.
- (void)switchEncoding;
// NPPM_INTERNAL_REFRESHDARKMODE (:83-87) — _listView.setDarkTheme(). The
// Phase-55 seam.
- (void)refreshDarkMode;

// ---- self-test seams ------------------------------------------------------
// ListView_GetItemCount.
- (NSInteger)nbItem;
// The six columns' titles (initDialog's six getAttrNameStr defaults).
- (NSArray<NSString *> *)columnTitles;
// The column widths the reference computes as avgWidth * kDefaultColBaseWidths.
- (NSArray<NSNumber *> *)columnWidths;
// ListView_GetItem(i, j).pszText.
- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column;
// ListView_GetSelectionMark.
- (NSInteger)getSelectedIndex;
// ListView_SetItemState + EnsureVisible + SetSelectionMark (:85-89); -1 clears.
- (void)setSelection:(NSInteger)itemIndex;
// Pushes a code page straight into the model, standing for WM_INITDIALOG's
// `setValues(codepage == -1 ? 0 : codepage)` (:76-77) — the suite needs it
// because the port's documents are always SC_CP_UTF8 with getEncoding() == -1.
- (void)initValuesForCodepage:(int)codepage;
// The list's current background (the suite's read of ListView_SetBkColor's
// effect — the reference stores nothing, it hands the colour to the control).
- (NSColor *)listBackgroundColor;
// The row view's label + the colour it paints it with — the suite's read of the
// item draw (LVITEM.pszText reaching the row, and the ListView_SetTextColor
// value).
- (NSString *)labelTextAtIndex:(NSInteger)row column:(NSInteger)column;
- (NSColor *)labelTextColorAtIndex:(NSInteger)row column:(NSInteger)column;
// The row view's selected state (the LVIS_SELECTED bit the draw tests).
- (BOOL)isRowSelectedAtIndex:(NSInteger)row;

@end

NS_ASSUME_NONNULL_END
