// NppFunctionListPanel.h — macOS counterpart of the Function List panel
// (PowerEditor/src/WinControls/FunctionList/functionListPanel.{h,cpp},
// 154 + 1025 lines, + the WinControls/TreeView wrapper it drives).
//
// The Windows original is DockingDlgInterface(IDD_FUNCLIST_PANEL) holding a
// toolbar (the search edit + sort/reload/preferences buttons) and TWO
// Win32 TreeView controls — _treeView (the parsed function list) and
// _treeViewSearchResult (the filtered copy) — swapped by _pTreeView as the
// search field fills and empties. The port reproduces that structure 1:1
// (docs/PLATFORM_MAPPING.md, Phase 41):
//
//   * DockingDlgInterface + the launchFunctionList DockedWidgetData block ->
//     the NppDockablePanel protocol on NppDockingManager
//     (DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
//     IDM_VIEW_FUNC_LIST, the tab icon IDR_FUNC_LIST_ICO*);
//   * the two TreeViews -> two NSOutlineViews in the same rect, one hidden,
//     over the shared NppFuncListTreeNode model, which carries the Win32
//     item fields: display text, the image-list index (INDEX_ROOT/NODE/LEAF)
//     and the lParam payload (the std::wstring* the reference stores — a
//     position string on leaves/nodes, the full file path on the root);
//   * the toolbar control -> a 24pt band: the 100x20 search edit at (2,2)
//     inside the 105pt separator, then the 16pt sort (BTNS_CHECK)/reload/
//     preferences buttons, +4pt before the tree (WM_SIZE, :999-1019);
//   * TVM_SORTCHILDREN / TVM_SORTCHILDRENCB -> the same two orders over the
//     model (alphabetical, and the position order of categorySortFunc);
//   * WM_CTLCOLOREDIT's not-found red -> the search field's red background
//     (BCKGRD_COLOR RGB(255,102,102) + TXT_COLOR white);
//   * the preferences popup menu -> an NSMenu under the preferences button;
//   * the parser engine is the ported C++ FunctionParsersManager
//     (NppCore/include/NppFunctionParser.h), driven through the
//     ScintillaEditView seam exactly like the reference's &_pEditView.
//
// Tier-3 deltas (documented in the .cpp where they occur): the disclosure
// triangles replace the Win32 +/- boxes and the TVS_HASLINES dotted lines;
// the JSON export (serialize) uses the port's nlohmann-format writer
// (NppMiniJson.h — Tier-4, no vendored JSON library). The tree images follow
// NppDarkMode::getTreeViewStyle() through nppTreeViewImage() (Phase 55): the
// classic style keeps the standard set, dark and light take the themed ones, and
// the style is recomputed from the theme's Default Style on every theme change
// (NppDarkMode::calculateTreeViewStyle, called from
// -[NppCommandDispatcher applyThemeDefaultColoursToPanels]).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"     // COLORREF-free Win32 aliases
#include "NppColors.h"        // COLORREF
#include "NppFunctionParser.h"  // foundInfo, FunctionParsersManager, AssociationInfo

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppFuncListTreeNode;
@class NppViewManager;

// functionListPanel.h:31-33 — the panel title + the localization root node.
#define FL_PANELTITLE     @"Function List"
#define FL_FUNCTIONLISTROOTNODE "FunctionList"

// functionListPanel.h:34-38 — the localization attribute names.
#define FL_SORTLOCALNODENAME        "SortTip"
#define FL_RELOADLOCALNODENAME      "ReloadTip"
#define FL_PREFERENCESLOCALNODENAME "PreferencesTip"
#define FL_PREFERENCE_INITIALSORT "PreferencesInitialSort"

// functionListPanel.cpp:52-54 — the tree image-list indices.
#define INDEX_ROOT        0
#define INDEX_NODE        1
#define INDEX_LEAF        2

// TreeView.h:31-37 TreeStateNode — verbatim shape (the folding-state record
// retrieveFoldingStateTo builds / restoreFoldingStateFrom replays).
struct NppTreeStateNode {
	std::wstring _label;
	std::wstring _extraData;
	bool _isExpanded = false;
	bool _isSelected = false;
	std::vector<NppTreeStateNode> _children;
};

// functionListPanel.h:64-76 — SearchParameters + TreeParams, verbatim.
struct NppFlSearchParameters {
	std::wstring _text2Find;
	bool _doSort = false;

	bool hasParams() const {
		return (_text2Find != L"" || _doSort);
	}
};

struct NppFlTreeParams {
	NppTreeStateNode _treeState;
	NppFlSearchParameters _searchParameters;
};

NS_ASSUME_NONNULL_BEGIN

// One TreeView item: the display text (TVIF_TEXT), the image-list index
// (TVIF_IMAGE) and the lParam payload (TVIF_PARAM). This is the port's
// HTREEITEM — the panel's mainRoot/auxRoot/selection accessors hand them out,
// and the outline view's data source walks children/parent. The reference
// keeps the lParam as a heap std::wstring* it only frees with the panel itself
// (_posStrs, functionListPanel.h:136 + the destructor :57-63); the port owns it
// as a copied string, which retires the leak without changing behaviour.
@interface NppFuncListTreeNode : NSObject
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic) NSInteger imageIndex;
@property (nonatomic, copy, nullable) NSString *lParamStr;
@property (nonatomic, strong) NSMutableArray<NppFuncListTreeNode *> *children;
@property (nonatomic, weak, nullable) NppFuncListTreeNode *parent;
@property (nonatomic) BOOL isExpanded;
@property (nonatomic) BOOL isSelected;
// TreeView.h:57-77 — the child/sibling walk the reference uses everywhere.
- (nullable NppFuncListTreeNode *)childFrom;
- (nullable NppFuncListTreeNode *)nextSibling;
@end

@interface NppFunctionListPanel : NSObject <NppDockablePanel>
{
	// functionListPanel.h:125-141 — the panel state. _findLine/_findEndLine
	// bound the line range the current caret line falls in (the markEntry
	// short-circuit), _findItem is the leaf markEntry selects.
	NSInteger _findLine;
	NSInteger _findEndLine;
	NppFuncListTreeNode *_Nullable _findItem;

	std::vector<foundInfo> _foundFuncInfos;
	FunctionParsersManager _funcParserMgr;
	std::vector<NppFlTreeParams> _treeParams;

	// Notepad_plus::_pEditView — the reference hands FunctionParsersManager
	// the address of that live pointer; the port snapshots the active view's
	// seam into this member before every parse (see -refreshEditView).
	ScintillaEditView *_Nullable _pEditView;
}

// Notepad_plus::_pFuncList side: the panel talks to the active editor through
// the view manager and docks through the docking manager; the dispatcher is
// the DMN_CLOSE -> IDM_VIEW_FUNC_LIST hop (notified(), :602-605).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1288-1303 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// DockingDlgInterface::isVisible / display().
@property (nonatomic, readonly) BOOL isVisible;

// ---- functionalities (functionListPanel.h:102-110) -------------------------
// sortOrUnsort() — the sort button: alphabetical when checked, document
// order (categorySortFunc) when not, re-running the search on the aux tree.
- (void)sortOrUnsort;
// reload() — the reload button and every buffer/language change.
- (void)reload;
// markEntry() — SCN_UPDATEUI (NppNotification.cpp:504-505).
- (void)markEntry;
// serialize() — the `-export=functionList` JSON dump (NppMiniJson.h).
- (BOOL)serializeTo:(const std::wstring &)outputFilename;
- (BOOL)serialize;
// removeAllEntries().
- (void)removeAllEntries;
// searchFuncAndSwitchView() — EN_CHANGE on the search field.
- (void)searchFuncAndSwitchView;

// shouldSort()/setSort() — the sort button's checked state (TB_GETBUTTONINFO
// / TB_SETBUTTONINFO on IDC_SORTBUTTON_FUNCLIST).
- (BOOL)shouldSort;
- (void)setSort:(BOOL)isEnabled;

// DockingDlgInterface::display(BOOL) + grabFocus().
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
// DockingDlgInterface::setBackgroundColor/setForegroundColor (launchFunctionList
// :8012-8016 — the editor's default colours on both trees).
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColour;
// setTVImageList() — the standard/dark/light root/node/leaf sets.
- (void)setTVImageList;
// NPPM_INTERNAL_REFRESHDARKMODE (:915-931) — the Phase-55 seam.
- (void)refreshDarkMode;

// init() (:463-504) — the parser's functionList XML directories (called once,
// from -init; see the .cpp for the two-path fallback the reference drives).
- (void)initParser;
// YES once FunctionParsersManager::init accepted a rule directory.
@property (nonatomic, readonly) BOOL parserReady;

// The live selection of the visible tree (TreeView::getSelection).
- (nullable NppFuncListTreeNode *)selection;
// openSelection() — jump to the selected leaf's position (Return / double
// click); NO = the item is the root or a node (the caller toggles expansion).
- (BOOL)openSelection;

// ---- self-test seams ------------------------------------------------------
// The parsed entry count (_foundFuncInfos.size()).
- (NSInteger)foundInfoCount;
// IDC_SEARCHFIELD_FUNCLIST's WM_GETTEXT / WM_SETTEXT pair. The setter replays
// the EN_CHANGE notification Windows' SetWindowText fires on the edit.
- (NSString *)searchText;
- (void)setSearchText:(NSString *)text;
// YES while the search field carries the BCKGRD_COLOR not-found palette
// (WM_CTLCOLOREDIT, :738-790).
- (BOOL)searchFieldIsNotFound;
// The main / search-result tree roots (nullptr when the tree is empty).
- (nullable NppFuncListTreeNode *)mainRoot;
- (nullable NppFuncListTreeNode *)auxRoot;
// Which tree is currently visible (_pTreeView — YES = the search result).
@property (nonatomic, readonly) BOOL showingSearchResult;
// The preferences menu state ("Sort functions (A to Z) by default").
- (BOOL)preferenceSortChecked;

@end

NS_ASSUME_NONNULL_END
