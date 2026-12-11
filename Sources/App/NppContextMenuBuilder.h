// NppContextMenuBuilder.h — the two popups the user's XML files describe
// (Phase 72).
//
// Windows sources:
//   PowerEditor/src/WinControls/ContextMenu/ContextMenu.h:35-75
//   PowerEditor/src/WinControls/ContextMenu/ContextMenu.cpp:36-131 (create)
//   PowerEditor/src/Parameters.cpp:3027-3180 (the resolvers NppMenuTree.h feeds)
//
// Two jobs, both of which the reference does with an HMENU:
//
//   1. `nppContextMenuFromItems()` is `ContextMenu::create` — it turns a
//      `std::vector<MenuItemUnit>` into the popup itself. The algorithm's
//      quirks are the feature, because `contextMenu.xml` is written by hand and
//      users hit them: a run of items with the same `FolderName` becomes ONE
//      submenu (and the same name later in the file, after a different name,
//      becomes a SECOND submenu — the reference compares against the previous
//      item only); a top-level `id="0"` separator is dropped when it is the
//      first or the last item and collapsed when it follows another separator,
//      while separators *inside* a folder are inserted unconditionally; and
//      `copyLink` overwrites the Copy row with "Copy link" (the reference's
//      `SetMenuItemInfo(_hMenu, c - 1, TRUE, …)`, reached from the URL-indicator
//      test at NppBigSwitch.cpp:2192).
//
//      **Tier-2** (docs/PLATFORM_MAPPING.md): `HMENU`/`InsertMenu` → `NSMenu`/
//      `insertItem:atIndex:`. Two details of that swap are worth stating:
//      `InsertMenu(MF_BYPOSITION)` with a position past the end appends, which
//      the port reproduces by clamping the index (NSMenu throws); and the
//      reference's main-menu state copy (`GetMenuState` → `enableItem`/
//      `checkItem`, plus the `MIIM_CHECKMARKS` bitmap copy, ContextMenu.cpp:93-113)
//      has no counterpart here because the port's single source of menu
//      enablement/checking is `validateMenuItem:`, which AppKit runs over the
//      popup at display time — the same rules, evaluated when the menu opens
//      rather than copied when it is built (the mapping Phase 15 recorded for
//      the tab popup).
//
//   2. `nppMainMenuTree()` / `nppPluginsMenuTree()` hand the resolvers
//      (`NppParameters::getCmdIdFromMenuEntryItemName` and its plugin twin) the
//      `NppMenuNode` view of the two menus they resolve names against: the 13
//      menu-bar titles with their popups, and the Plugins popup.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <AppKit/AppKit.h>

#include <memory>
#include <utility>
#include <vector>

#include "NppDynamicMenu.h"   // MenuItemUnit
#include "NppMenuTree.h"      // NppMenuNode

@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

// ContextMenu.cpp:36-131 — the item list → the popup. `target`/`action` are the
// row's command dispatch (the port's dispatcher + `nppInvoke:`, the same pair
// `-[NppCommandDispatcher _addItemTo:title:cmdID:]` wires for the built-in
// menus), and `copyLink` is the URL-under-the-caret case.
//
// The items arrive with their labels already filled: the reference fills an
// empty `_itemName` from the main menu right after resolving the file
// (Notepad_plus.cpp:735-758), and `-[NppCommandDispatcher
// resolveContextMenusWithMenuBarTitles:]` is that step here.
NSMenu *nppContextMenuFromItems(const std::vector<MenuItemUnit> &items,
                                id _Nullable target,
                                SEL _Nullable action,
                                BOOL copyLink);

// NppMenuTree.h — the two menus the XML names are looked up in. The main-menu
// root is the menu bar: its "items" are the 13 top-level titles (the array the
// `NppMenuBarView` was built with), its "sub-menus" the popups
// `-[NppCommandDispatcher menuForIndex:]` builds. The Plugins root is that one
// popup: its items are the plugin names, its sub-menus the plugins' commands
// (`GetMenuItemCount(pluginsMenu)`'s one level).
std::unique_ptr<NppMenuNode> nppMainMenuTree(NppCommandDispatcher *dispatcher,
                                             NSArray<NSString *> *titles);
std::unique_ptr<NppMenuNode> nppPluginsMenuTree(NppCommandDispatcher *dispatcher);

// The same four positional questions over any NSMenu. Phase 72 needed the view
// for the two menus the XML resolvers walk; Phase 78's feature-surface dump
// (`qa/phase78/`) needs it for the popups that are not resolvers' business — the
// tray popup, the tab popup — so that every menu the port reports is reported
// through one interface rather than through a second walk written from scratch.
std::unique_ptr<NppMenuNode> nppMenuNodeFromNSMenu(NSMenu *_Nullable menu);

// A native-language pack label (and the rc labels before Phase 11 stripped them)
// carries the access key as `&`; handing that string to ModifyMenu makes Windows
// underline the next character and drop the ampersand. The port keeps the same
// information as NSMenuItem's mnemonic index instead of drawing an ampersand, so
// every pack label that reaches a popup goes through this split first. Only the
// FIRST `&` is an access key (the reference's own ModifyMenu consumes one);
// the returned index is -1 when the label has none.
std::pair<std::wstring, NSInteger> nppSplitMenuMnemonic(const std::wstring &raw);

NS_ASSUME_NONNULL_END
