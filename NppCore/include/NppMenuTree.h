// NppMenuTree.h — the read-only questions the reference's context-menu resolvers
// ask a menu (Phase 72).
//
// Windows sources:
//   PowerEditor/src/Parameters.cpp:3027-3080 (getCmdIdFromMenuEntryItemName)
//   PowerEditor/src/Parameters.cpp:3082-3105 (getPluginCmdIdFromMenuEntryItemName)
//   PowerEditor/src/Parameters.cpp:3107-3180 (getContextMenuFromXmlTree)
//
// `contextMenu.xml` and `tabContextMenu.xml` name their commands the way a human
// reads the menu — `<Item MenuEntryName="Edit" MenuItemName="Copy"/>` — and the
// reference turns that name pair into a command id by *walking the real main
// menu*: for every top-level entry whose title matches, descend into its popup
// depth-first (a manual stack of `parentMenuPos`) and compare each item's title,
// returning `GetMenuItemID` of the match. The plugin form
// (`PluginEntryName`/`PluginCommandItemName`) does the same over the Plugins
// popup's one level. So the XML is resolved against the menu the user actually
// sees, which is why the names must be the English ones (`contextMenu.xml`'s own
// comment says so) and why the resolution happens after the main menu is built
// (Notepad_plus.cpp:709-712).
//
// Those four Win32 calls are the whole interface the walkers need, all of them
// positional:
//
//   ::GetMenuItemCount(hMenu)                                  → itemCount()
//   ::GetMenuString(hMenu, pos, b, n, MF_BYPOSITION)           → itemString(pos)
//   ::GetSubMenu(hMenu, pos)                                   → subMenu(pos)
//   ::GetMenuItemID(hMenu, pos)                                → itemId(pos)
//
// so `NppMenuNode` is exactly that: a menu whose items can be counted, named,
// descended into and identified. **Tier-2** (docs/PLATFORM_MAPPING.md): the port
// owns no HMENU — its menus are NSMenus (the in-window menu bar's popups, built
// by `-[NppCommandDispatcher menuForIndex:]`), and `NppNSMenuTree`
// (`Sources/App/NppContextMenuBuilder.mm`) implements this interface over
// NSMenu/NSMenuItem. Two consequences worth naming: the titles the port hands
// the walkers are the rc labels with the mnemonics already stripped (Phase 11),
// so `purgeMenuItemString` has nothing left to cut except the "(…)" tail rule the
// reference's version applies to both sides of the comparison; and the walk runs
// over the *built* menus, so it must happen after they exist — the same place in
// the boot the reference uses.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <memory>
#include <string>

class NppMenuNode
{
public:
	virtual ~NppMenuNode() = default;

	// ::GetMenuItemCount(hMenu)
	virtual int itemCount() const = 0;

	// ::GetMenuString(hMenu, pos, buf, menuItemStrLenMax, MF_BYPOSITION) — the
	// item's title at that position. A separator answers the empty string,
	// which is what the reference's comparison sees too.
	virtual std::wstring itemString(int pos) const = 0;

	// ::GetSubMenu(hMenu, pos) — nullptr when that position is not a popup.
	virtual std::unique_ptr<NppMenuNode> subMenu(int pos) const = 0;

	// ::GetMenuItemID(hMenu, pos) — the command id of a leaf item. The
	// reference never asks it for a popup position (it only calls it right
	// after a title match, and a matched popup can only be a leaf here).
	virtual int itemId(int pos) const = 0;

	// NOT one of the four Win32 questions — the fifth exists for Phase 78 only.
	//
	// Windows keeps the access key *inside* the label: GetMenuString hands back
	// "Cu&t", which is why the reference needs purgeMenuItemString at all. The
	// port displays the label the way Win32 displays it (the marker stripped, the
	// next character underlined) and carries the position out-of-band, so the
	// underline is invisible to the four questions above. Phase 78's feature
	// checklist compares the two products item by item, and an access key is part
	// of an item — the user sees the underline and Alt+F really opens File — so
	// the dump asks for it. The default is -1 ("no mnemonic"), which is also the
	// answer a menu that never sets one gives, so nothing that walks this
	// interface for the Phase-72 resolvers changes behaviour.
	virtual int itemMnemonic(int pos) const
	{
		(void)pos;
		return -1;
	}
};
