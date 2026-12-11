// NppShortcutMapper.h — the Shortcut Editor's model: the five tabs, the grid
// rows they show, the filter, the conflict probe and the Modify/Clear/Delete
// edits (Phase 45).
//
// Windows source:
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.h:33          (GridState)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.h:35-113      (the class)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:42-57     (initTabs)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:85-220    (getTabString, colors)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:222-303   (filter)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:305-545   (fillOutBabyGrid)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:822-1101  (Clear / Modify)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:1103-1245 (Delete)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:1328-1387 (BGN_ROWCHANGED)
//   PowerEditor/src/WinControls/Grid/ShortcutMapper.cpp:1422-1615 (findKeyConflicts)
//
// The reference's `ShortcutMapper` is a `StaticDialog`: one object is both the
// dialog and the logic, and the BabyGrid control holds the rows. The port
// splits the two (Tier-2, docs/PLATFORM_MAPPING.md): this class is the dialog's
// whole *decision* surface — it owns the tab state, the filter words, the
// row → model index map, the per-tab saved view, the row matrix the grid shows
// and the conflict text — while `NppShortcutMapperDialog` (Sources/App) is the
// AppKit shell (NSTabView-style tab bar, NSTableView, the info field, the four
// buttons) that renders the matrix and forwards clicks here.
//
// What that means in practice:
//   * `BabyGridWrapper` (setLineColNumber/setText/setText/setText/setMarker/
//     getSelectedRow/getHomeRow/setLastView) → `fillOutGrid()` fills
//     `rows()`/`conflictRows()`/`header()` and the App's NSTableView displays
//     them; `getSelectedRow()` is the App's table selection, passed back in as
//     the 1-based `row` argument the reference uses throughout.
//   * `setText(0,0)` is never written: BabyGrid draws the row number itself
//     (ROWSNUMBERED, BabyGrid.cpp:479-481), so the App's leading "#" column
//     renders `row + 1` and the model keeps the reference's 1-based `cs_index`.
//   * `::EnableWindow(...)` on the three buttons → `modifyEnabled()`/
//     `clearEnabled()`/`deleteEnabled()`; the App calls them after fillOutGrid.
//   * `csc.init(_hInst, _hSelf); csc.doDialog()` (the "Shortcut" popup, and
//     `ScintillaKeyMap::doDialog` for the Scintilla tab) → the App runs
//     `NppShortcutDialog` / `NppScintillaKeyDialog` on a copy and hands the
//     result to `applyModified()`, which is the reference's "the popup returned
//     OK and something changed" branch.
//   * `Accelerator::updateShortcuts()` / `ScintillaAccelerator::updateKeys()` →
//     the host's two hooks (the App's Cocoa accelerator table and the live
//     Scintilla views), called from the same places the reference calls them.
//   * `NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED` (NppBigSwitch.cpp:2000) and
//     `NPPM_INTERNAL_GETMENU` + the `RemoveMenu`/`GetSubMenu` tail of Delete →
//     the host hook / the App's model-driven menu rebuild (see .cpp).
//   * `NativeLangSpeaker` (getShortcutMapperLangStr, messageBox) → the host's
//     `localize()` and `confirmDelete()`; with no language file loaded today
//     `localize()` answers with the same English defaults.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "NppShortcut.h"	// KeyCombo, Shortcut, CommandShortcut, MacroShortcut, UserCommand, PluginCmdShortcut, ScintillaKeyMap

// ShortcutMapper.h:33 — verbatim. The order is the tab order, the conflict
// probe's scan order and the index space of the saved per-tab views.
enum GridState {STATE_MENU, STATE_MACRO, STATE_USER, STATE_PLUGIN, STATE_SCINTILLA};

// The application-side services the editor needs (the reference reaches them
// through `::SendMessage(_hParent, …)` and the Accelerator pointers held by
// NppParameters — the port's seam, installed by the App on first use).
class NppShortcutMapperHost
{
public:
	virtual ~NppShortcutMapperHost() = default;

	// Accelerator::updateShortcuts (shortcut.cpp:709-838) — rebuild the Cocoa
	// accelerator table from the four lists and refresh the menu titles.
	virtual void updateShortcuts() = 0;

	// ScintillaAccelerator::updateKeys (shortcut.cpp:1122-1149) — re-apply the
	// Scintilla key map to every live editor view.
	virtual void updateScintillaKeys() = 0;

	// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED (ShortcutMapper.cpp:926/1063) — tell
	// the plugin that owns the command its key changed. `key == 0` is the
	// reference's cleared-combo message (ShortcutMapper.cpp:920-926).
	virtual void pluginShortcutModified(unsigned long cmdID, bool isAlt, bool isCtrl,
	                                    bool isShift, char key) = 0;

	// NativeLangSpeaker::getShortcutMapperLangStr (ShortcutMapper.cpp:94-107,
	// 218-219, 314-350, 1264-1269) — the dialog's own strings.
	virtual std::wstring localize(const wchar_t* key, const wchar_t* defaultValue) = 0;

	// NativeLangSpeaker::messageBox("SCMapperDoDeleteOrNot", …, MB_OKCANCEL)
	// (ShortcutMapper.cpp:1109-1115) — returns true for IDOK.
	virtual bool confirmDelete() = 0;
};

class NppShortcutMapper
{
public:
	// ShortcutMapper.h:71 — verbatim.
	static constexpr size_t nbTab = 5;

	// ShortcutMapper.h:39-42 (Window::init + _currentState) and
	// ShortcutMapper.cpp:50 (`_tabNames[i] = getTabString(i)`).
	void init(NppShortcutMapperHost* host, GridState initState = STATE_MENU);

	GridState currentState() const { return _currentState; }

	// The tab strip (ShortcutMapper.cpp:85-108) and the two stock conflict
	// strings (ShortcutMapper.cpp:218-219).
	const std::wstring& tabName(size_t i) const { return _tabNames[i]; }
	std::wstring getTabString(size_t i) const;
	const std::wstring& conflictInfoOk() const { return _conflictInfoOk; }
	const std::wstring& conflictInfoEditing() const { return _conflictInfoEditing; }

	// IDC_BABYGRID_FILTER (ShortcutMapper.cpp:222-229 + 365-377): the raw text,
	// lowercased and split into words by fillOutGrid().
	void setFilterText(const std::wstring& filterText) { _filterText = filterText; }
	const std::vector<std::wstring>& filterWords() const { return _shortcutFilter; }

	// fillOutBabyGrid (ShortcutMapper.cpp:305-545) — re-read the filter, rebuild
	// the rows for the current tab, the conflict markers and the button states.
	void fillOutGrid();

	// The grid content. `header` is BabyGrid's title row ("" + Name + Shortcut
	// + Category|Plugin), `rows` the data rows in the same 3-column shape
	// (column 0 is empty: the row number is drawn by the control), and
	// `conflictRows` is the setMarker(true) flag of each row.
	size_t columnCount() const { return _columnCount; }
	const std::vector<std::wstring>& header() const { return _header; }
	const std::vector<std::vector<std::wstring>>& rows() const { return _rows; }
	const std::vector<bool>& conflictRows() const { return _rowConflict; }

	// The list size *before* filtering (the reference's `nbItems`, which decides
	// the button enablement and the "restore the last view" branch), and the
	// grid row → model index map (the reference's `_shortcutIndex`, 1-based
	// rows indexed with `row - 1`).
	size_t nbItems() const { return _nbItems; }
	const std::vector<size_t>& shortcutIndex() const { return _shortcutIndex; }

	bool modifyEnabled() const { return _modifyEnabled; }
	bool clearEnabled() const { return _clearEnabled; }
	bool deleteEnabled() const { return _deleteEnabled; }

	// The info field (IDC_BABYGRID_INFO). fillOutGrid clears it when the tab is
	// empty (ShortcutMapper.cpp:539-542); BGN_ROWCHANGED and the conflict probe
	// write it.
	const std::wstring& infoText() const { return _infoText; }

	// BGN_ROWCHANGED (ShortcutMapper.cpp:1328-1387) — the selection moved to the
	// 1-based grid row; writes the conflict text for that row.
	void selectedRowChanged(int row);

	// NPPM_INTERNAL_FINDKEYCONFLICTS as the ShortcutMapper handles it
	// (ShortcutMapper.cpp:766-785) — the "Shortcut" popup asking whether the
	// combo it is about to accept collides. The 1-based `row` is the grid's
	// current selection (the reference reads it off the grid).
	bool findKeyConflictsForCombo(const KeyCombo& combo, int row);

	// findKeyConflicts (ShortcutMapper.cpp:1422-1615) — verbatim.
	bool findKeyConflicts(std::wstring* keyConflictLocation,
	                      const KeyCombo& itemKeyComboToTest,
	                      const size_t& itemIndexToTest) const;

	// IDM_BABYGRID_CLEAR (ShortcutMapper.cpp:822-943) — 1-based grid row.
	// Returns whether the tab was modified (the reference's `isModified`: the
	// Scintilla tab does nothing at all).
	bool clearSelectedRow(int row);

	// The tail of IDM_BABYGRID_MODIFY (ShortcutMapper.cpp:945-1101) once the
	// popup has returned OK and the copy differs from the row: the reference
	// writes the edited copy back into the model list itself, so the App passes
	// the copy in for the state that owns it.
	bool applyModifiedCommandShortcut(size_t realIndex, const CommandShortcut& edited);
	bool applyModifiedMacroShortcut(size_t realIndex, const MacroShortcut& edited);
	bool applyModifiedUserCommand(size_t realIndex, const UserCommand& edited);
	bool applyModifiedPluginCmdShortcut(size_t realIndex, const PluginCmdShortcut& edited);
	bool applyModifiedScintillaKeyMap(size_t realIndex, const ScintillaKeyMap& edited);

	// IDM_BABYGRID_DELETE (ShortcutMapper.cpp:1103-1245) — 1-based grid row.
	// The confirm box is the host's; the model list, the DynamicMenu region and
	// the shifted ids are updated here.
	void deleteSelectedRow(int row);

	// The per-tab saved view (ShortcutMapper.cpp:158-159 + 733-735 + 1138-1142).
	// The reference reads them off the grid (`getHomeRow()`/`getSelectedRow()`);
	// the App pushes its table's state in with setCurrentView() before each
	// command and reads the two numbers back to restore the view afterwards.
	void setCurrentView(size_t homeRow, size_t cursorRow) { _homeRow = homeRow; _cursorRow = cursorRow; }
	size_t homeRow() const { return _homeRow; }
	size_t cursorRow() const { return _cursorRow; }
	size_t& lastHomeRow(size_t state) { return _lastHomeRow[state]; }
	size_t& lastCursorRow(size_t state) { return _lastCursorRow[state]; }

	// TCN_SELCHANGE (ShortcutMapper.cpp:726-764) — save the current tab's view,
	// switch tabs and refill.
	void selectTab(GridState newState);

	// isFilterValid (ShortcutMapper.cpp:231-303) — verbatim, all three.
	bool isFilterValid(const Shortcut& sc);
	bool isFilterValid(PluginCmdShortcut sc);
	bool isFilterValid(ScintillaKeyMap sc);

	// ShortcutMapper.h:103-109 — verbatim.
	static bool isConflict(const KeyCombo& lhs, const KeyCombo& rhs)
	{
		return ( (lhs._isCtrl  == rhs._isCtrl ) &&
				 (lhs._isAlt   == rhs._isAlt  ) &&
				 (lhs._isShift == rhs._isShift) &&
				 (lhs._key	   == rhs._key	  ) );
	}

private:
	NppShortcutMapperHost* _host = nullptr;

	GridState _currentState = STATE_MENU;

	std::wstring _tabNames[nbTab];
	std::wstring _filterText;
	std::vector<std::wstring> _shortcutFilter;
	std::vector<size_t> _shortcutIndex;

	// The grid's content (the BabyGrid control's data in the reference).
	size_t _columnCount = 2;
	std::vector<std::wstring> _header;
	std::vector<std::vector<std::wstring>> _rows;
	std::vector<bool> _rowConflict;
	size_t _nbItems = 0;
	bool _modifyEnabled = false;
	bool _clearEnabled = false;
	bool _deleteEnabled = false;
	std::wstring _infoText;

	// The grid's current view, as reported by the App (BabyGrid's
	// getHomeRow/getSelectedRow).
	size_t _homeRow = 1;
	size_t _cursorRow = 1;

	//save/restore the last view
	std::vector<size_t> _lastHomeRow;
	std::vector<size_t> _lastCursorRow;

	std::wstring _conflictInfoOk;
	std::wstring _conflictInfoEditing;
};
