// NppDynamicMenu.h — the model behind a menu whose items the user creates
// (Phase 44).
//
// Windows sources:
//   PowerEditor/src/WinControls/ContextMenu/ContextMenu.h:22-32 (MenuItemUnit)
//   PowerEditor/src/Parameters.h:1370-1402                      (DynamicMenu)
//   PowerEditor/src/Parameters.cpp:911-941  (getTopLevelItemNumber)
//   PowerEditor/src/Parameters.cpp:951-961  (attach)
//   PowerEditor/src/Parameters.cpp:963-974  (clearMenu)
//   PowerEditor/src/Parameters.cpp:976-1041 (createMenu)
//
// A `DynamicMenu` is the list of items Notepad++ appends to one of its popups at
// runtime — the Macro menu's saved macros (posBase 6, Notepad_plus.cpp:552-558),
// the Run menu's user commands (:563-570) and the plugin command regions. The
// items are `MenuItemUnit`s (a command id, a label, and the optional parent
// folder that turns a run of items into a submenu), and `getTopLevelItemNumber()`
// is the reference's own count of "rows the user sees at the top level",
// ported verbatim because both the separator insertion (`posBase - 1`) and the
// "Modify Shortcut/Delete Macro…" tail are positioned from it.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `HMENU _hMenu` + `InsertMenu`/`DeleteMenu` (`createMenu`/`clearMenu`) →
//     **Tier-2**: this class keeps the *model* only. The port owns no HMENU; its
//     menus are NSMenus rebuilt on open (the `menuNeedsUpdate:` =
//     WM_INITMENUPOPUP mechanism the File-menu recent region and the Window-menu
//     document list already use). The reference's createMenu/clearMenu
//     algorithms — the folder runs, the "no two separators in a row" rule, the
//     trailing separator + last-command pair — are reproduced in
//     `-[NppCommandDispatcher _rebuildMacroMenuDynamicRegion:]`, next to the
//     other region rebuilds, with the line numbers of this file as the source of
//     truth.
//   * `attach()` therefore keeps everything except the `if (!hMenu) return
//     false;` guard: posBase, lastCmd and lastCmdLabel are the data the rebuild
//     reads, and it still returns true (the "no menu attached" failure mode
//     cannot happen — the Macro menu always exists).
//
// MenuItemUnit replaces the inline `{cmdID, label}` literals the Phase-15
// context-menu chapter used for the same Windows type; new users of the type
// (the Macro menu here) go through it.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

// ContextMenu.h:22-32 — verbatim (the (unsigned long, const wchar_t*, const
// wchar_t*) ctor is not ported: it exists to take Win32 string literals and
// widens nothing the port needs).
struct MenuItemUnit final
{
	unsigned long _cmdID = 0;
	std::wstring _itemName;
	std::wstring _parentFolderName;

	MenuItemUnit() = default;
	MenuItemUnit(unsigned long cmdID, const std::wstring& itemName, const std::wstring& parentFolderName = std::wstring())
		: _cmdID(cmdID), _itemName(itemName), _parentFolderName(parentFolderName) {}
};

// Parameters.h:1370-1402 — the item list, verbatim apart from the HMENU (see the
// header note).
class DynamicMenu final
{
public:
	// Parameters.cpp:951-961 — without the HMENU guard (Tier-2, header note).
	// The reference's attach() also runs createMenu(); the port's menu is
	// rebuilt on open instead, so attaching only records the geometry.
	bool attach(unsigned int posBase, int lastCmd, const std::wstring& lastCmdLabel)
	{
		_posBase = posBase;
		_lastCmd = lastCmd;
		_lastCmdLabel = lastCmdLabel;
		return true;
	}

	void push_back(const MenuItemUnit& m) {
		_menuItems.push_back(m);
	}
	void emplace_back(unsigned long cmdID, const std::wstring& itemName, const std::wstring& parentFolderName) {
		_menuItems.emplace_back(cmdID, itemName, parentFolderName);
	}

	MenuItemUnit& getItemFromIndex(size_t i) {
		return _menuItems[i];
	}

	size_t size() const { return _menuItems.size(); }

	void erase(size_t i) {
		_menuItems.erase(_menuItems.begin() + i);
	}

	unsigned int getPosBase() const { return _posBase; }

	int getLastCmd() const { return _lastCmd; }

	const std::wstring& getLastCmdLabel() const { return _lastCmdLabel; }

	// Parameters.cpp:911-941 — verbatim, including the unreachable
	// `i._parentFolderName.empty()` test inside the else branch (the reference
	// keeps it; the counting behaviour it produces is the ported behaviour).
	int getTopLevelItemNumber() const;

private:
	std::vector<MenuItemUnit> _menuItems;
	unsigned int _posBase = 0;
	int _lastCmd = 0;
	std::wstring _lastCmdLabel;
};
