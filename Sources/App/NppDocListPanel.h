// NppDocListPanel.h — macOS counterpart of the Document List panel
// (PowerEditor/src/WinControls/VerticalFileSwitcher/VerticalFileSwitcher.{h,
// cpp} 173 + 681 lines + the VerticalFileSwitcherListView.{h,cpp} 107 + 522
// lines it drives).
//
// The Windows original is DockingDlgInterface(IDD_DOCLIST) holding ONE
// report-mode ListView (IDC_LIST_DOCLIST, LVS_REPORT | LVS_SHOWSELALWAYS |
// LVS_SHAREIMAGELISTS, extended styles LVS_EX_FULLROWSELECT |
// LVS_EX_BORDERSELECT | LVS_EX_INFOTIP | LVS_EX_DOUBLEBUFFER) whose items are
// heap TaskLstFnStatus records in the LVITEM lParam, whose image list is the
// MAIN tab bar's (Notepad_plus.cpp:7635 _mainDocTab.getImgLst(tabIconSet)) and
// whose rows are grouped into the MAIN_VIEW / SUB_VIEW groups with an EMPTY
// header and LVGS_COLLAPSIBLE. This port reproduces that structure 1:1
// (docs/PLATFORM_MAPPING.md, Phase 46):
//
//   * DockingDlgInterface + the launchDocumentListPanel DockedWidgetData block
//     -> the NppDockablePanel protocol on NppDockingManager
//     (DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
//     IDM_VIEW_DOCLIST, the tab icon IDR_DOCLIST_ICO*, title "DocList/
//     PanelTitle" = "Document List");
//   * the ListView -> one view-based NSTableView in an NSScrollView; its item
//     array is _rows below, one NppDocListRow per document (the LVITEM fields
//     + the TaskLstFnStatus lParam payload, kept as separate fields exactly as
//     the Win32 control keeps pszText/iImage apart from lParam);
//   * ListView_InsertGroup/LVGS_COLLAPSIBLE -> the group bands interleaved into
//     the table's display list (_displayList), collapsible by clicking them;
//   * LVS_EX_BORDERSELECT + the CDDS_ITEMPREPAINT custom draw -> the row view
//     below: no blue selection fill, a dotted focus rectangle on the selected
//     row and a 1px COLOR_WINDOWTEXT frame on the hot row, per-row individual
//     tab colour as the text background (VerticalFileSwitcher.cpp:139-218);
//   * ListView_SortItemsEx + ListViewCompareProc -> the same case-sensitive
//     comparison over the clicked column's cell text (lstrcmp is a plain
//     code-unit compare, so the port compares std::wstring with operator<);
//   * the two popup menus -> NSMenus: the columns/groups menu built by
//     initPopupMenus (:530-552) when nothing is selected (or the header was
//     right-clicked) and the 4-item multi-file menu (NppNotification.cpp:
//     1078-1103) when more than one row is selected;
//   * WM_GETTASKLISTINFO / Notepad_plus::getTaskListInfo (:6020-6044) ->
//     -getTaskListInfo: below, driven through the view manager's two tab
//     models instead of _pDocTab/_pNonDocTab.
//
// Tier-3 deltas (documented where they occur in the .mm): the group band draws
// the macOS equivalent of the themed group header (empty title, bottom
// separator, collapse chevron at the right) instead of the uxtheme
// EVP_GROUPHEADER part; the middle-click close arrives through
// -otherMouseDown: instead of the WM_PARENTNOTIFY(WM_MBUTTONUP) subclass
// redirect; the header's sort arrow is the native NSTableHeaderView indicator
// instead of HDF_SORTUP/HDF_SORTDOWN; and the tooltip is the native
// NSTableView toolTip mechanism (LVS_EX_INFOTIP/LVN_GETINFOTIP).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // COLORREF-free Win32 aliases
#include "NppColors.h"      // COLORREF
#include "Buffer.h"         // Buffer / BufferID / BufferViewInfo

#include "Parameters.h"     // NppGUI::_fileSwitcher*

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppDocListRowView;
@class NppDocListTableView;
@class NppViewManager;

// VerticalFileSwitcher.h:34 — FS_PROJECTPANELTITLE, the DockedWidgetData
// pszName the reference reads from the DocList/PanelTitle attribute.
#define DL_PANELTITLE       @"Document List"
// VerticalFileSwitcherListView.h:34-38 — the localization root + attributes.
#define DL_ROOTNODE         "DocList"
#define DL_CLMNNAME         "ColumnName"
#define DL_CLMNEXT          "ColumnExt"
#define DL_CLMNPATH         "ColumnPath"
#define DL_LVGROUPS         "ListGroups"

// Notepad_plus.cpp:104 — the tab image-list indices the LVITEM iImage uses.
enum NppTaskBarStatus { tb_saved = 0, tb_unsaved = 1, tb_ro = 2, tb_monitored = 3 };

// VerticalFileSwitcher.h:36-41 — SortDirection, verbatim values.
enum class NppSortDirection {
	NONE = -1,
	UP,
	DOWN
};

// TaskList/TaskListDlg.h:32-42 — TaskLstFnStatus, the record the LVITEM lParam
// points at. _bufID stays a void* like the Windows field (the panel is the
// only place that casts it back to BufferID). The plain-C++ records live above
// NS_ASSUME_NONNULL_BEGIN, where that void* is not a nullability question.
struct NppTaskLstFnStatus {
	int _iView = -1;
	int _docIndex = 0;
	std::wstring _fn;
	int _status = 0;
	void *_Nullable _bufID = nullptr;   // _Nullable is the annotation clang asks
	                                    // for in a header that carries
	                                    // nullability regions; the field itself
	                                    // is the Windows `void *` verbatim
	int _docColor = -1;

	NppTaskLstFnStatus() = default;
	NppTaskLstFnStatus(const std::wstring &str, int status) : _fn(str), _status(status) {}
	NppTaskLstFnStatus(int iView, int docIndex, std::wstring str, int status, void *_Nullable bufID, int docColor)
		: _iView(iView), _docIndex(docIndex), _fn(str), _status(status), _bufID(bufID), _docColor(docColor)
	{}
};

// TaskList/TaskListDlg.h:45-48 — TaskListInfo (the WM_GETTASKLISTINFO payload).
struct NppTaskListInfo {
	std::vector<NppTaskLstFnStatus> _tlfsLst;
	int _currentIndex = -1;
};

// One ListView item: the LVITEM fields the control draws (pszText, iImage and
// the two subitem texts) plus the lParam payload. The reference keeps the
// texts in the control and the payload on the heap; the port keeps them in one
// struct but updates each field at exactly the Windows call sites, so the
// quirks that fall out of that split stay visible — e.g. add() stores status 0
// in the payload while the icon shows the buffer's real status (:366-382), and
// setItemIconStatus refreshes the name text from Buffer::getFileName() while
// initList builds it from the full path (:164 vs :253).
struct NppDocListRow {
	std::wstring _nameText;      // LVITEM pszText (column 0)
	int _iImage = tb_saved;      // LVITEM iImage
	std::wstring _extText;       // subitem 1 (only when the Ext. column exists)
	std::wstring _pathText;      // subitem 2 (only when the Path column exists)
	NppTaskLstFnStatus _tlfs;    // the lParam record
};

NS_ASSUME_NONNULL_BEGIN

// The interleaved table content: either a group band (isGroupItem YES) or one
// of _rows (rowIndex = the index into _rows).
@interface NppDocListDisplayItem : NSObject
@property (nonatomic) BOOL isGroupItem;
@property (nonatomic) NSInteger iView;      // group bands: MAIN_VIEW / SUB_VIEW
@property (nonatomic) NSInteger rowIndex;   // document rows
@end

@interface NppDocListPanel : NSObject <NppDockablePanel>
{
	// VerticalFileSwitcherListView's item array (the LVITEMs) + the two
	// VerticalFileSwitcher sort fields + the header-right-click flag. The
	// initializers live in -init (Objective-C ivar blocks take none).
	std::vector<NppDocListRow> _rows;
	int _lastSortingColumn;
	NppSortDirection _lastSortingDirection;
	BOOL _colHeaderRClick;

	// VerticalFileSwitcherListView.h:95 — the item selectCurrentItem /
	// ensureVisibleCurrentItem work on.
	NSInteger _currentIndex;

	// LVGS_COLLAPSIBLE state, one band per group (ListView_IsGroupCollapsed).
	BOOL _groupCollapsed[2];

	COLORREF _bgColor;   // launchDocumentListPanel :7668
	COLORREF _fgColor;   // :7669
}

// Notepad_plus::_pDocumentListPanel side: the panel enumerates the documents
// through the view manager and docks through the docking manager; the
// dispatcher is the DMN_CLOSE -> IDM_VIEW_DOCLIST hop (:333-337) and the
// activator / closer the rows ask for (activateDoc / closeDoc, :590-619).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1128-1170 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;

// VerticalFileSwitcher::init(hInst, hParent, hImgLst) (Notepad_plus.cpp:7637)
// — the dialog-creation hop (WM_INITDIALOG :271-284: buildInterface +
// initPopupMenus + the first initList). The dispatcher calls it right after
// setting viewManager/docking/dispatcher, before registering the panel —
// the reference news the panel first and inits it one call later.
- (void)initPanel;

// ---- the ListView item list (VerticalFileSwitcherListView.cpp) ------------
// initList (:115-196) — the columns from the NppGUI layout, the rows from
// getTaskListInfo, then selectCurrentItem + ensureVisibleCurrentItem.
- (void)initList;
// reload (:198-214) — removeAll + initList + resizeColumns + the ensure.
- (void)reload;
// newItem (:238-246) — find, else add.
- (NSInteger)newItem:(BufferID)bufferID view:(int)iView;
// closeItem (:333-339) — find, else nothing.
- (NSInteger)closeItem:(BufferID)bufferID view:(int)iView;
// activateItem (:341-358) — clear the selection, newItem, select, ensure.
- (void)activateItem:(BufferID)bufferID view:(int)iView;
// setItemIconStatus (:248-292) — every row of the buffer gets the fresh name
// text, status icon and Ext./Path cells.
- (void)setItemIconStatus:(BufferID)bufferID;
// setItemColor (:294-316) — the payload's _docColor + a redraw.
- (void)setItemColor:(BufferID)bufferID;
// getFullFilePath (:318-331) — the LVN_GETINFOTIP text; the reference's
// `i > nbItem` bound (not >=) is kept verbatim.
- (NSString *)getFullFilePath:(NSUInteger)i;
// getBufferInfoFromIndex (:222-236).
- (BufferID)getBufferInfoFromIndex:(NSInteger)index view:(int *)iView;
// find (:436-455) — the row of (buffer, view), -1 when absent.
- (NSInteger)find:(BufferID)bufferID view:(int)iView;

// ---- the columns and the group bands --------------------------------------
// setListviewColumns is the reference's initList/insertColumn pair; the two
// flags are the NppGUI fields the popup menu toggles (popupMenuCmd, :553-583).
- (void)setExtColumn:(BOOL)isOn;
- (void)setPathColumn:(BOOL)isOn;
- (void)setGroupsEnabled:(BOOL)isOn;
@property (nonatomic, readonly) BOOL extColumnVisible;
@property (nonatomic, readonly) BOOL pathColumnVisible;
@property (nonatomic, readonly) BOOL groupsEnabled;
// HDN_ENDTRACK / HDN_DIVIDERDBLCLICK (:438-460) — the dragged column's width,
// stored unscaled like the reference's _dpiManager.unscale(hdi.cxy).
- (void)column:(NSString *)title didEndResizeTo:(NSInteger)width;

// ---- sorting (VerticalFileSwitcher.cpp) -----------------------------------
// setHeaderOrder (:620-657) — the next direction for the clicked column. The
// reference reads _lastSortingColumn AFTER the call, so the click handler
// assigns it afterwards (-headerClicked: reproduces that order).
- (NppSortDirection)setHeaderOrder:(int)columnIndex;
// startColumnSort (:99-118) — sort while a direction is active.
- (void)startColumnSort;
// updateHeaderArrow (:658-680) — the native sort indicator.
- (void)updateHeaderArrow;
// VerticalFileSwitcher::reload (:106-109) and updateTabOrder (:111-115) —
// the tab-order refresh is a no-op while a column sort is active.
- (void)panelReload;
- (void)updateTabOrder;

// ---- selection (VerticalFileSwitcherListView.h:63, .cpp:500-522) ----------
- (NSInteger)nbSelectedFiles;
- (std::vector<BufferViewInfo>)getSelectedFiles:(BOOL)reverse;

// ---- the two popup menus (TrackPopupMenu, VerticalFileSwitcher.cpp:501-506
// + the redirected NM_RCLICK, NppNotification.cpp:1081-1102) ---------------
// Public for the screenshot QA hook; the panel's own right-click handling
// reaches them through listRightClickedRow:fromHeader:atScreenPoint:.
- (void)trackColumnsPopupAtScreen:(NSPoint)screenPoint;
- (void)trackMultiFilePopupAtScreen:(NSPoint)screenPoint;

// ---- the panel's own windows (Notepad_plus.cpp:7619-7671) -----------------
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
// DockingDlgInterface::setBackgroundColor/setForegroundColor + the static
// _bgColor the dark-mode group band needs (VerticalFileSwitcher.h:117-145).
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColor;
// NPPM_INTERNAL_REFRESHDARKMODE (:232-236) — the Phase-55 seam.
- (void)refreshDarkMode;

// ---- self-test seams ------------------------------------------------------
// ListView_GetItemCount.
- (NSInteger)nbItem;
// The row of _rows at index (nullptr out of range).
- (const NppDocListRow *)rowAtIndex:(NSInteger)index;
// _currentIndex (selectCurrentItem's target).
- (NSInteger)currentIndex;
// The sort state (the reference's private fields).
- (int)lastSortingColumn;
- (NppSortDirection)lastSortingDirection;
// The group band's collapsed state (ListView_IsGroupCollapsed).
- (BOOL)isGroupCollapsed:(NSInteger)iView;
// The interleaved table content count (documents + bands).
- (NSInteger)nbDisplayRows;
// The header column count (the _fileSwitcherWithout* layout flags).
- (NSInteger)nbColumns;
// Select the given _displayList indices (the multi-file popup's selection).
- (void)selectDisplayRows:(NSIndexSet *)displayRows;
// The LVN_COLUMNCLICK body (:422-437) for one header column.
- (void)columnClicked:(NSInteger)columnIndex;
// LVGS_COLLAPSIBLE's band hit test.
- (void)groupBandClicked:(NSInteger)iView;

@end

NS_ASSUME_NONNULL_END
