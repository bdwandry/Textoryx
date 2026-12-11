// NppContextMenuBuilder.mm — see NppContextMenuBuilder.h for the Tier map.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppContextMenuBuilder.h"

#import "NppCommandDispatcher.h"
#import "NppMenuPopupController.h"   // NppMenuItemSetMnemonic + NppMenuItemMnemonic
#import "NppMenuMnemonics.h"         // nppMenuBarMnemonicIndices (Phase 78 dump)

#include "menuCmdID.h"
#include "Parameters.h"              // NppParameters + the NativeLangSpeaker
#include "NppLocalization.h"

#include <string>
#include <utility>

// Defined at the bottom of this file (declared in the header).
std::pair<std::wstring, NSInteger> nppSplitMenuMnemonic(const std::wstring &raw);

namespace
{

// The port's per-file wide-string → NSString helper (the AppDelegate's
// NSStringFromW and the dispatcher's NppNSStringFromW are the same file-local
// function; wchar_t is UTF-32 here, so the conversion goes through UTF-8).
NSString *s_ns(const std::wstring& w)
{
	if (w.empty())
		return @"";
	const std::string utf8 = wstring2string(w);
	return [NSString stringWithUTF8String:utf8.c_str()];
}

std::wstring s_w(NSString* s)
{
	return s ? string2wstring(std::string([s UTF8String])) : std::wstring();
}

// ContextMenu.cpp:41-42's `HMENU hParentFolder` + `currentParentFolderStr`, and
// the `int j` that counts positions inside the current folder.
struct FolderState
{
	NSMenu* menu = nil;
	std::wstring title;
	NSInteger j = 0;
};

// MF_BYPOSITION with a position past the end appends (MSDN, InsertMenu); NSMenu
// throws, so every insert goes through this clamp. The clamp is the Tier-2 note
// in the header: it is what lets a hand-written contextMenu.xml whose first item
// is a dropped separator still build the same popup Windows builds.
void s_insert(NSMenu* menu, NSMenuItem* item, NSInteger position)
{
	const NSInteger at = MIN(MAX(position, 0), static_cast<NSInteger>(menu.numberOfItems));
	[menu insertItem:item atIndex:at];
}

NSMenuItem* s_leaf(const MenuItemUnit& item, id target, SEL action)
{
	NSMenuItem* mi = [[NSMenuItem alloc] initWithTitle:s_ns(item._itemName) action:action keyEquivalent:@""];
	mi.target = target;
	mi.tag = static_cast<NSInteger>(item._cmdID);
	// No mnemonic: the labels are purgeMenuItemString's output (the ampersands
	// are gone — Notepad_plus.cpp:741/754), so the Windows popup underlines
	// nothing either.
	return mi;
}

}   // namespace

NSMenu *nppContextMenuFromItems(const std::vector<MenuItemUnit> &items,
                                id target,
                                SEL action,
                                BOOL copyLink)
{
	NSMenu* menu = [[NSMenu alloc] initWithTitle:@"Context Menu"];

	// ContextMenu.cpp:40-43 — lastIsSep / hParentFolder / currentParentFolderStr / j.
	BOOL lastIsSep = NO;
	FolderState folder;

	const size_t len = items.size();
	for (size_t i = 0; i < len; ++i)
	{
		const MenuItemUnit& item = items[i];

		// ContextMenu.cpp:49-66 — the folder runs. Comparison against the
		// PREVIOUS item's folder name only: a name that comes back later in the
		// file opens a second submenu with the same title, and an item with no
		// FolderName at all closes the current one (and resets j).
		if (item._parentFolderName.empty())
		{
			folder.title.clear();
			folder.menu = nil;
			folder.j = 0;
		}
		else if (item._parentFolderName != folder.title)
		{
			folder.title = item._parentFolderName;
			folder.j = 0;

			// InsertMenu(_hMenu, i, MF_BYPOSITION | MF_POPUP, hParentFolder, title)
			NSMenuItem* folderItem = [[NSMenuItem alloc] initWithTitle:s_ns(folder.title)
			                                           action:nil
	                                            keyEquivalent:@""];
			folder.menu = [[NSMenu alloc] initWithTitle:s_ns(folder.title)];
			folderItem.submenu = folder.menu;
			s_insert(menu, folderItem, static_cast<NSInteger>(i));
		}

		const BOOL isSep = (item._cmdID == 0);

		if (folder.menu)
		{
			// ContextMenu.cpp:69-73 — inside a folder the separator rules do NOT
			// apply: every item goes in at j++, separators included, and
			// lastIsSep is forced back to false. A <Item id="0"/> twice in a row
			// inside a FolderName really does draw two lines on Windows.
			if (isSep)
				s_insert(folder.menu, [NSMenuItem separatorItem], folder.j++);
			else
				s_insert(folder.menu, s_leaf(item, target, action), folder.j++);
			lastIsSep = NO;
		}
		else if ((i == 0 || i == len - 1) && isSep)
		{
			// ContextMenu.cpp:74-77 — a leading or trailing top-level separator
			// is never inserted… but it does set lastIsSep, so a file that
			// starts with two separators and then an item still draws none.
			lastIsSep = YES;
		}
		else if (!isSep)
		{
			s_insert(menu, s_leaf(item, target, action), static_cast<NSInteger>(i));
			lastIsSep = NO;
		}
		else if (!lastIsSep)
		{
			// ContextMenu.cpp:83-87 — "separator, and the previous row was not a
			// separator": insert, and remember it.
			s_insert(menu, [NSMenuItem separatorItem], static_cast<NSInteger>(i));
			lastIsSep = YES;
		}
		else
		{
			// ContextMenu.cpp:88-91 — two separators in a row: the second is
			// dropped (and keeps the flag set).
			lastIsSep = YES;
		}

		// ContextMenu.cpp:93-113 — the main-menu state + bitmap-checkmark copy.
		// Tier-2, header note: the port's enablement/checking runs through
		// validateMenuItem: when the popup opens, so there is nothing to copy.

		// ContextMenu.cpp:115-129 — the URL case. For every IDM_EDIT_COPY it
		// meets while copyLink is on, the reference rewrites row `c - 1` of the
		// top-level popup (SetMenuItemInfo(_hMenu, c - 1, TRUE, …) with
		// MIIM_ID | MIIM_STRING | MIIM_STATE), where `c` is
		// GetMenuItemCount(_hMenu) taken right after the insert — so the row is
		// the one just inserted, the Copy row itself, which is the whole point
		// ("Copy" turns into "Copy link" when the caret sits on a URL and nothing
		// is selected). The count is the TOP-LEVEL popup's count even when the
		// Copy item lives in a folder — the item went into the folder's own menu,
		// so `c - 1` lands on the last top-level row instead (the folder head,
		// when the folder is the one this item opened). The reference's own
		// behaviour, kept.
		if (copyLink && item._cmdID == IDM_EDIT_COPY)
		{
			NppParameters& nppParam = NppParameters::getInstance();
			NativeLangSpeaker* nativeLangSpeaker = nppParam.getNativeLangSpeaker();
			std::wstring localized = nativeLangSpeaker
				? nativeLangSpeaker->getNativeLangMenuString(IDM_EDIT_COPY_LINK)
				: std::wstring();
			if (localized.empty())
				localized = L"Copy link";

			// The localized string carries the rc's access-key "&" (Windows
			// consumes it as the underline); the port keeps the same information
			// as the mnemonic index instead of drawing an ampersand.
			const std::pair<std::wstring, NSInteger> label = nppSplitMenuMnemonic(localized);

			// MIIM_ID | MIIM_STRING | MIIM_STATE on the existing row — the row
			// itself stays (its submenu included, which is what the reference
			// leaves alone when the last row happens to be a folder head). NSMenu
			// has no replace call, and remove + insert would drop that submenu,
			// so the row is written in place. MFS_ENABLED is the reference's
			// state; the port's enablement answer for the id is validateMenuItem:'s
			// default (the reference's enableCommand switch has no
			// IDM_EDIT_COPY_LINK case either).
			const NSInteger c = static_cast<NSInteger>(menu.numberOfItems);
			if (c > 0)
			{
				NSMenuItem* link = [menu itemAtIndex:c - 1];
				link.title = s_ns(label.first);
				link.tag = IDM_EDIT_COPY_LINK;
				// Windows routes by the row's id, which the reference just set;
				// the port's rows route by target/action, so they follow.
				link.action = action;
				link.target = target;
				if (label.second >= 0)
					NppMenuItemSetMnemonic(link, label.second);
			}
		}
	}

	return menu;
}

#pragma mark - The menu trees the XML names are resolved against

namespace
{

// One NSMenu as an HMENU: the four positional questions
// (GetMenuItemCount / GetMenuString / GetSubMenu / GetMenuItemID).
class NppNSMenuNode final : public NppMenuNode
{
public:
	explicit NppNSMenuNode(NSMenu* menu) : _menu(menu) {}

	int itemCount() const override
	{
		return _menu ? static_cast<int>(_menu.numberOfItems) : 0;
	}

	std::wstring itemString(int pos) const override
	{
		if (!_menu || pos < 0 || pos >= _menu.numberOfItems)
			return std::wstring();
		NSMenuItem* item = [_menu itemAtIndex:pos];
		return s_w(item.title);
	}

	std::unique_ptr<NppMenuNode> subMenu(int pos) const override
	{
		if (!_menu || pos < 0 || pos >= _menu.numberOfItems)
			return nullptr;
		NSMenu* sub = [_menu itemAtIndex:pos].submenu;
		return sub ? std::make_unique<NppNSMenuNode>(sub) : nullptr;
	}

	int itemId(int pos) const override
	{
		if (!_menu || pos < 0 || pos >= _menu.numberOfItems)
			return -1;
		return static_cast<int>([_menu itemAtIndex:pos].tag);
	}

	// Phase 78: the access-key position the port carries out-of-band (see
	// NppMenuTree.h). It is a property of the built item, so the answer comes from
	// the same NSMenuItem the other four questions read.
	int itemMnemonic(int pos) const override
	{
		if (!_menu || pos < 0 || pos >= _menu.numberOfItems)
			return -1;
		return static_cast<int>(NppMenuItemMnemonic([_menu itemAtIndex:pos]));
	}

private:
	NSMenu* __strong _menu;
};

// The menu bar as the reference's main-menu handle: the 13 titles are its items,
// the popups `-[NppCommandDispatcher menuForIndex:]` builds are its submenus.
// GetMenuItemID of a top-level position is (UINT)-1 on Windows (a popup has no
// id), and the walkers never ask for it — the reference only calls it after a
// title match at a leaf position.
class NppMainMenuRoot final : public NppMenuNode
{
public:
	NppMainMenuRoot(NppCommandDispatcher* dispatcher, NSArray<NSString*>* titles)
		: _dispatcher(dispatcher), _titles(titles) {}

	int itemCount() const override
	{
		return static_cast<int>(_titles.count);
	}

	std::wstring itemString(int pos) const override
	{
		if (pos < 0 || pos >= static_cast<int>(_titles.count))
			return std::wstring();
		return s_w(_titles[static_cast<NSUInteger>(pos)]);
	}

	std::unique_ptr<NppMenuNode> subMenu(int pos) const override
	{
		if (pos < 0 || pos >= static_cast<int>(_titles.count))
			return nullptr;
		NSMenu* menu = [_dispatcher menuForIndex:static_cast<NSUInteger>(pos)];
		return menu ? std::make_unique<NppNSMenuNode>(menu) : nullptr;
	}

	int itemId(int pos) const override
	{
		(void)pos;
		return -1;
	}

	// Phase 78. The menu-bar titles' access keys come from the generated table —
	// the same `nppMenuBarMnemonicIndices()` the bar itself underlines through
	// (NppMenuBarView.mm:148), in rc POPUP order — so the dump reports what the
	// bar draws rather than a second guess at it.
	int itemMnemonic(int pos) const override
	{
		const NSArray<NSNumber *> *bar = nppMenuBarMnemonicIndices();
		if (pos < 0 || pos >= static_cast<int>(bar.count))
			return -1;
		return static_cast<int>(bar[static_cast<NSUInteger>(pos)].integerValue);
	}

private:
	__weak NppCommandDispatcher* _dispatcher;
	NSArray<NSString*>* __strong _titles;
};

}   // namespace

std::unique_ptr<NppMenuNode> nppMainMenuTree(NppCommandDispatcher *dispatcher,
                                             NSArray<NSString *> *titles)
{
	return std::make_unique<NppMainMenuRoot>(dispatcher, titles);
}

std::unique_ptr<NppMenuNode> nppPluginsMenuTree(NppCommandDispatcher *dispatcher)
{
	return std::make_unique<NppNSMenuNode>([dispatcher menuForIndex:NppMenuIndexPlugins]);
}

std::unique_ptr<NppMenuNode> nppMenuNodeFromNSMenu(NSMenu *menu)
{
	return std::make_unique<NppNSMenuNode>(menu);
}

std::pair<std::wstring, NSInteger> nppSplitMenuMnemonic(const std::wstring &raw)
{
	std::wstring clean;
	NSInteger mnemonic = -1;
	for (wchar_t c : raw)
	{
		if (c == L'&' && mnemonic < 0)
		{
			mnemonic = static_cast<NSInteger>(clean.size());
			continue;
		}
		clean.push_back(c);
	}
	return { clean, mnemonic };
}
