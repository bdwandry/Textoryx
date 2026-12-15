// NppMenuProbePlugin.mm — Phase 87's probe plugin (qa/phase87).
//
// Phase 87 changes one message: NPPM_GETMENUHANDLE, which for twenty-two phases
// answered 0 and so told every plugin that this host has no menu. It answers the
// menu now — the object that *is* the Plugins popup, and an object for the bar —
// and "answers an object" is exactly the kind of claim a host cannot make about
// itself. A log line saying the case returned non-zero would be true whether the
// object was the live menu, an empty NSMenu, or the bar wired to a stale popup.
// So this file is a plugin: the real loader finds it, the real dlopen maps it,
// setInfo hands it the real NppData, and NPPN_READY tells it to go and read the
// host's menu through the value the message handed back.
//
// What each row is a claim about:
//
//   liveness     the value is the object the host itself uses, twice over — the
//                same pointer on a second call (a plugin caches this value the way
//                it caches an HMENU, and a fresh copy each call would make that
//                cache silently wrong), and the same object as the bar's own
//                Plugins submenu, which is the reference's own invariant:
//                GetSubMenu(hMenu, MENUINDEX_PLUGINS) *is* _hPluginsMenu
//                (PluginsManager.cpp:623), so NPPPLUGINMENU and that submenu of
//                NPPMAINMENU must be one thing here too.
//   content      the rows it carries are the rows the user sees, with the command
//                ids the host assigned: the probe's own row, found by the tag its
//                FuncItem was given, and the rc file's "Open Plugins Folder..."
//                row as the last one, which is where Windows leaves it.
//   structure    thirteen top-level titles in MENUINDEX_* order, every one of them
//                a non-empty popup, and the File popup carrying IDM_FILE_NEW — the
//                walk a plugin does with GetMenuItemCount, GetMenuString and
//                GetMenuItemID, done with AppKit because this platform ships no
//                Win32 menu function.
//   the failure branch  a menuChoice that is neither of the two answers the
//                reference's NULL. That is the one branch whose answer is the same
//                number on both programs, and it is the branch the message used to
//                answer for every input.
//
// The walk is Objective-C++, not C++: reading an NSMenu *is* messaging it, and a
// plugin that wants the menu on this platform writes .mm for the same reason it
// links AppKit. The four published headers are still the only host interface this
// file includes — everything else it touches is the platform's own.
//
// Env (set by run.sh):
//   NPP_QA_PHASE87_REPORT  the file to write rows to (required)

#include <cstddef>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <functional>
#include <string>

#import <AppKit/AppKit.h>

#include "NppPluginInterface.h"    // NppData, FuncItem, ShortcutKey, the six exports
#include "NppNotepadPlusMsgs.h"    // NPPM_GETMENUHANDLE, NPPPLUGINMENU, NPPMAINMENU, NPPN_READY
#include "menuCmdID.h"             // the IDM_* ids the rows carry as their tag

namespace {

std::FILE *g_report = nullptr;
NppData g_npp{};

// The plugin's own rows, so the walk can look for them by the id the host gave
// them. Row 2 is a NULL _pFunc row: the separator the reference inserts
// (addInMenuFromPMIndex's `_pFunc == NULL` case, PluginsManager.cpp:589-592),
// which is a row the walk has to step over rather than mis-read as a command.
constexpr int kRowWalk = 0;
constexpr int kRowDepth = 1;
constexpr int kRowSeparator = 2;
constexpr int kNbRows = 3;

FuncItem g_rows[kNbRows] = {};
// Ctrl+Alt+Shift+K. The three bools are the Win32 modifier set the host maps to
// Cocoa modifiers (docs/PLUGIN_API.md §5); 'K' is not a chord this port binds.
ShortcutKey g_walkShortcut = { true, true, true, 'K' };

// ID_PLUGINS_CMD (NppDynamicCommandIds.h:48, mirrored from resource.h). A plugin
// is not given that header — the reference's plugins hardcode the block too — so
// the probe states the number it is told to expect and checks the host agrees.
constexpr NSInteger kPluginCmdBase = 22000;
constexpr NSInteger kPluginCmdLimit = 23000;

void row(const std::string &key, const std::string &value)
{
	if (g_report == nullptr)
		return;
	std::fprintf(g_report, "%s %s\n", key.c_str(), value.c_str());
	std::fflush(g_report);
}

void rowNum(const std::string &key, long long value)
{
	row(key, std::to_string(value));
}

void rowBool(const std::string &key, bool value)
{
	row(key, value ? "1" : "0");
}

// -[NSMenu itemAtIndex:] does not answer nil past the end of a menu: it raises
// NSInternalInconsistencyException. A walker that reads a menu it did not build
// has to ask the count first, which is what these two are for — and the harness
// needs them for a second reason: an exception thrown on the host's stack is the
// host's problem to catch, and a caught exception means the walk stops silently
// and the report comes back short. Every index below goes through here.
NSMenuItem *itemAt(NSMenu *menu, NSInteger i)
{
	if (menu == nil || i < 0 || i >= [menu numberOfItems])
		return nil;
	return [menu itemAtIndex:i];
}

NSMenu *submenuAt(NSMenu *menu, NSInteger i)
{
	return [itemAt(menu, i) submenu];
}

// A menu title, or NONE for a nil menu. Rows are single tokens so the harness can
// compare whole lines.
std::string titleOf(NSMenu *menu)
{
	if (menu == nil)
		return "NONE";
	std::string s([[menu title] UTF8String] ?: "");
	for (char &c : s)
		if (c == ' ')
			c = '_';
	return s.empty() ? "EMPTY" : s;
}

std::string itemTitleOf(NSMenuItem *item)
{
	if (item == nil)
		return "NONE";
	std::string s([[item title] UTF8String] ?: "");
	for (char &c : s)
		if (c == ' ')
			c = '_';
	return s.empty() ? "EMPTY" : s;
}

LRESULT sendHost(UINT message, WPARAM w, LPARAM l)
{
	if (g_npp._sendMessage == nullptr || g_npp._nppHandle == nullptr)
		return 0;
	return g_npp._sendMessage(g_npp._nppHandle, message, w, l);
}

// The answer as the object the host says it is. The host's comment in
// NppCommandDispatcher.mm spells the decision out: the value is the menu, not a
// handle to one.
NSMenu *menuFromAnswer(LRESULT answer)
{
	if (answer == 0)
		return nil;
	return (__bridge NSMenu *)reinterpret_cast<void *>(answer);
}

// The deepest menu under a popup, counting the popup itself as 1. The reference's
// plugin block is two levels deep (the plugin's submenu inside the Plugins menu),
// and its rc rows are one, so the answer here is 2 whenever a plugin has rows.
NSInteger depthBelow(NSMenu *menu, NSInteger level)
{
	NSInteger deepest = level;
	for (NSInteger i = 0; i < [menu numberOfItems]; ++i)
	{
		NSMenu *sub = submenuAt(menu, i);
		if (sub != nil)
		{
			const NSInteger d = depthBelow(sub, level + 1);
			if (d > deepest)
				deepest = d;
		}
	}
	return deepest;
}

// Is there a row with this command id anywhere below a menu? The reference's
// question is GetMenuItemID over a submenu; the port's rows carry the same id as
// their tag, which is what makes the question answerable at all.
bool carriesTag(NSMenu *menu, NSInteger tag)
{
	if (menu == nil)
		return false;
	for (NSInteger i = 0; i < [menu numberOfItems]; ++i)
	{
		NSMenuItem *item = itemAt(menu, i);
		if ([item tag] == tag)
			return true;
		NSMenu *sub = [item submenu];
		if (sub != nil && carriesTag(sub, tag))
			return true;
	}
	return false;
}

// The first row below a menu with this tag — the walk back the plugin does when it
// wants the row it was assigned, which is what GetMenuItemID + GetMenuString give
// it on Windows.
NSMenuItem *rowWithTag(NSMenu *menu, NSInteger tag)
{
	if (menu == nil)
		return nil;
	for (NSInteger i = 0; i < [menu numberOfItems]; ++i)
	{
		NSMenuItem *item = itemAt(menu, i);
		if ([item tag] == tag)
			return item;
		NSMenu *sub = [item submenu];
		if (sub != nil)
		{
			if (NSMenuItem *found = rowWithTag(sub, tag))
				return found;
		}
	}
	return nil;
}

// Every command id below a menu, in the plugin block's range, is unique: the
// reference's initMenu assigns ID_PLUGINS_CMD + n once per row and the port's
// rebuild says the same promise (NppCommandDispatcher.h's rebuildPluginsMenuRegion
// comment: "same order, same ids, same checks, no command id assigned twice").
// A duplicate is the rebuild wiring two rows to one command.
bool tagsUniqueInBlock(NSMenu *menu)
{
	bool unique = true;
	NSMutableArray<NSNumber *> *seen = [NSMutableArray array];
	std::function<void(NSMenu *)> walk = [&](NSMenu *m) {
		for (NSInteger i = 0; i < [m numberOfItems]; ++i)
		{
			NSMenuItem *item = itemAt(m, i);
			const NSInteger tag = [item tag];
			if (tag >= kPluginCmdBase && tag < kPluginCmdLimit)
			{
				if ([seen containsObject:@(tag)])
					unique = false;
				[seen addObject:@(tag)];
			}
			if (NSMenu *sub = [item submenu])
				walk(sub);
		}
	};
	walk(menu);
	return unique;
}

void runProbe(void)
{
	// ---- the two answers, and whether they are the objects they claim to be ---
	const LRESULT pluginsAnswer = sendHost(NPPM_GETMENUHANDLE, NPPPLUGINMENU, 0);
	const LRESULT mainAnswer = sendHost(NPPM_GETMENUHANDLE, NPPMAINMENU, 0);
	NSMenu *pluginsMenu = menuFromAnswer(pluginsAnswer);
	NSMenu *mainMenu = menuFromAnswer(mainAnswer);

	rowBool("MENU_PLUGINMENU_NONZERO", pluginsAnswer != 0);
	rowBool("MENU_MAINMENU_NONZERO", mainAnswer != 0);
	// A plugin keeps this value for the life of the process — that is what an
	// HMENU is for. A second call must answer the same object.
	rowBool("MENU_PLUGINMENU_SAME_ON_REPEAT",
	        sendHost(NPPM_GETMENUHANDLE, NPPPLUGINMENU, 0) == pluginsAnswer);
	rowBool("MENU_MAINMENU_SAME_ON_REPEAT",
	        sendHost(NPPM_GETMENUHANDLE, NPPMAINMENU, 0) == mainAnswer);
	// The reference's invariant: the Plugins handle it hands out is the bar's own
	// MENUINDEX_PLUGINS submenu, because initMenu takes it with GetSubMenu
	// (PluginsManager.cpp:623). If the port's two answers were different objects,
	// one of them would be a copy, and a plugin editing one would not move the
	// menu the user opens.
	rowBool("MENU_BAR_PLUGINS_SUBMENU_IS_PLUGINMENU",
	        submenuAt(mainMenu, 10) == pluginsMenu);
	// The two questions are different questions, so the answers are different
	// objects. (The old behaviour made them equal too: both were 0.)
	rowBool("MENU_TWO_ANSWERS_DIFFER", pluginsAnswer != 0 && pluginsAnswer != mainAnswer);

	// ---- the Plugins popup: the rows the user sees, with the ids the host gave -
	row("MENU_PLUGINMENU_TITLE", titleOf(pluginsMenu));
	rowNum("MENU_PLUGINMENU_ITEM_COUNT",
	       pluginsMenu != nil ? [pluginsMenu numberOfItems] : -1);
	// The rc row (Notepad_plus.rc:1327 "Open Plugins Folder...") is the last row
	// on Windows, and the port's rebuild appends it last for the same reason.
	rowNum("MENU_PLUGINMENU_LAST_ROW_TAG",
	       [itemAt(pluginsMenu, [pluginsMenu numberOfItems] - 1) tag]);
	row("MENU_PLUGINMENU_LAST_ROW_TITLE",
           itemTitleOf(itemAt(pluginsMenu, [pluginsMenu numberOfItems] - 1)));
	rowBool("MENU_PLUGINMENU_HAS_PLUGINS_ADMIN_ROW",
	        carriesTag(pluginsMenu, IDM_SETTING_PLUGINADM));
	rowBool("MENU_PLUGINMENU_HAS_OPENPLUGINSDIR_ROW",
	        carriesTag(pluginsMenu, IDM_SETTING_OPENPLUGINSDIR));
	rowBool("MENU_PLUGINMENU_TAGS_UNIQUE", tagsUniqueInBlock(pluginsMenu));
	// The plugin block is two levels: the popup, then each plugin's own submenu.
	rowNum("MENU_PLUGINMENU_DEPTH", depthBelow(pluginsMenu, 1));

	// The probe's own rows, reached through the value the message answered with.
	// This is the row a plugin cares about: the host told it an id in getFuncsArray
	// and a menu row in the popup, and nothing but this message lets it check the
	// two are the same row.
	rowBool("MENU_SELF_ROW_FOUND_BY_ASSIGNED_ID",
	        rowWithTag(pluginsMenu, g_rows[kRowWalk]._cmdID) != nil);
	NSMenuItem *ownRow = rowWithTag(pluginsMenu, g_rows[kRowWalk]._cmdID);
	row("MENU_SELF_ROW_TITLE", itemTitleOf(ownRow));
	rowNum("MENU_SELF_ROW_ASSIGNED_ID_IS_IN_PLUGIN_BLOCK",
	       (g_rows[kRowWalk]._cmdID >= kPluginCmdBase
	        && g_rows[kRowWalk]._cmdID < kPluginCmdLimit) ? 1 : 0);
	// The row's shortcut. The reference appends it to the row text as a tab
	// suffix (PluginsManager.cpp:600-601) because Windows draws accelerators into
	// the string; the port puts it in keyEquivalent, which is where a walker has
	// to look for it here.
	std::string key = ownRow != nil
	    ? std::string([[ownRow keyEquivalent] UTF8String] ?: "") : "";
	row("MENU_SELF_ROW_KEY_EQUIV", key.empty() ? "NONE" : key);
	// The modifiers, named rather than as the raw NS device-dependent-flag mask:
	// the probe asked for Ctrl+Alt+Shift+K, and the row has to carry exactly that
	// chord for the shortcut the host registered to be the one the user presses.
	// A raw mask in the expected table would be a number nobody can read and
	// AppKit could renumber without meaning anything.
	std::string mods;
	if (ownRow != nil)
	{
		const NSEventModifierFlags f = [ownRow keyEquivalentModifierMask];
		if (f & NSEventModifierFlagControl) mods += "+Ctrl";
		if (f & NSEventModifierFlagOption)  mods += "+Alt";
		if (f & NSEventModifierFlagShift)   mods += "+Shift";
		// The Windows chord has no Win-key half, so a Command flag here would mean
		// the host mapped the plugin's chord onto a shortcut nobody asked for.
		if (f & NSEventModifierFlagCommand) mods += "+Cmd";
	}
	row("MENU_SELF_ROW_KEY_EQUIV_MODIFIERS", mods.empty() ? "NONE" : mods.substr(1));
	// The plugin's own submenu, as the reference builds it: the two command rows
	// and the `_pFunc == NULL` row, which addInMenuFromPMIndex inserts as
	// MF_SEPARATOR (PluginsManager.cpp:589-592). A walker has to read that third
	// row as a separator, not as a command with an empty name and id 0.
	NSMenu *ownSubmenu = [ownRow menu];
	rowNum("MENU_SELF_SUBMENU_ITEM_COUNT", [ownSubmenu numberOfItems]);
	rowBool("MENU_SELF_SEPARATOR_ROW_IS_A_SEPARATOR",
	        [ownSubmenu numberOfItems] == 3 && [itemAt(ownSubmenu, 2) isSeparatorItem]);

	// ---- the bar: thirteen popups in MENUINDEX_* order ------------------------
	rowNum("MENU_MAINMENU_ITEM_COUNT", mainMenu != nil ? [mainMenu numberOfItems] : -1);
	std::string titles;
	for (NSInteger i = 0; i < [mainMenu numberOfItems]; ++i)
	{
		if (i > 0)
			titles += "|";
		titles += titleOf(submenuAt(mainMenu, i));
	}
	row("MENU_MAINMENU_SUBMENU_TITLES", titles.empty() ? "NONE" : titles);

	bool everySubmenuLive = mainMenu != nil && [mainMenu numberOfItems] == 13;
	for (NSInteger i = 0; i < [mainMenu numberOfItems]; ++i)
	{
		NSMenu *sub = submenuAt(mainMenu, i);
		if (sub == nil || [sub numberOfItems] == 0)
			everySubmenuLive = false;
	}
	rowBool("MENU_MAINMENU_EVERY_SUBMENU_LIVE", everySubmenuLive);
	// The bar's item titles carry the top-level names the user reads, which is what
	// GetMenuString on the bar answers there.
	std::string itemTitles;
	for (NSInteger i = 0; i < [mainMenu numberOfItems]; ++i)
	{
		if (i > 0)
			itemTitles += "|";
		itemTitles += itemTitleOf(itemAt(mainMenu, i));
	}
	row("MENU_MAINMENU_ITEM_TITLES", itemTitles.empty() ? "NONE" : itemTitles);
	// Walking down to a command: File ▸ New, the first row of the first menu on
	// both programs. A bar that was a skeleton would answer nothing here.
	rowBool("MENU_MAINMENU_FILE_HAS_NEW_ROW",
	        carriesTag(submenuAt(mainMenu, 0), IDM_FILE_NEW));
	rowNum("MENU_MAINMENU_FILE_ITEM_COUNT", [submenuAt(mainMenu, 0) numberOfItems]);
	// The Help menu is titled "?" in the bar (the p11 suite check pins the same
	// title from the other side), and it is the thirteenth.
	row("MENU_MAINMENU_LAST_TITLE",
           itemTitleOf(itemAt(mainMenu, [mainMenu numberOfItems] - 1)));

	// ---- the branch the message used to answer for everything ----------------
	// NppBigSwitch.cpp:1906 — a menuChoice that is neither constant answers NULL.
	// Two of them, because the port's old behaviour was indistinguishable from this
	// branch: it answered 0 for the two real choices as well.
	rowBool("MENU_CHOICE_2_ANSWERS_NULL",
	        sendHost(NPPM_GETMENUHANDLE, 2, 0) == 0);
	rowBool("MENU_CHOICE_HUGE_ANSWERS_NULL",
	        sendHost(NPPM_GETMENUHANDLE, 0xFFFFFFFF, 0) == 0);
}

} // namespace

// The two command rows' body. Nothing happens: a row that did something would
// make the harness depend on what it does.
void probeRow(void *)
{
}


extern "C" {

void cmdlineErrorNotify(void)
{
}

// The loader's first question, and the reason every export below is inside
// `extern "C"`: the loader looks the names up with dlsym, so a C++-mangled
// isUnicode is simply not there, and the refusal it produces — "This ANSI plugin
// is not compatible with your Unicode Textoryx" (NppPluginsManager.cpp:336) — is
// the reference's answer to a plugin that is not Unicode, in this product's own
// name, because the sentence names the application that refused. The probe is
// Unicode: every string it hands the host is wchar_t.
BOOL isUnicode(void)
{
	return TRUE;
}

void setInfo(NppData notepadPlusData)
{
	g_npp = notepadPlusData;
}

const wchar_t *getName(void)
{
	return L"Phase 87 Menu Probe";
}

FuncItem *getFuncsArray(int *nbFuncItem)
{
	g_rows[kRowWalk]._pFunc = reinterpret_cast<PFUNCPLUGINCMD>(&probeRow);
	swprintf(g_rows[kRowWalk]._itemName, menuItemSize, L"Walk the Menu");
	g_rows[kRowWalk]._pShKey = &g_walkShortcut;

	g_rows[kRowDepth]._pFunc = reinterpret_cast<PFUNCPLUGINCMD>(&probeRow);
	swprintf(g_rows[kRowDepth]._itemName, menuItemSize, L"Count the Depth");

	// _pFunc == NULL is the separator row, exactly as the reference's sample
	// plugin declares it.
	g_rows[kRowSeparator]._pFunc = nullptr;
	swprintf(g_rows[kRowSeparator]._itemName, menuItemSize, L"");

	// PFUNCPLUGINCMD is `void (*)()` (NppPluginInterface.h:57), which no C++
	// function pointer with parameters converts to implicitly — the reference's
	// sample plugin casts for the same reason. The rows are inert: this probe's
	// proof is the walk it does at NPPN_READY, not what a row does when clicked.
	*nbFuncItem = kNbRows;
	return g_rows;
}

void beNotified(SCNotification *notifyCode)
{
	if (notifyCode == nullptr || notifyCode->nmhdr.code != NPPN_READY)
		return;

	const char *path = std::getenv("NPP_QA_PHASE87_REPORT");
	if (path == nullptr || path[0] == '\0')
		return;
	g_report = std::fopen(path, "wb");
	if (g_report == nullptr)
		return;

	// NPPN_READY is the gate the reference gives a plugin for "the host is
	// queryable now" (docs/PLUGIN_API.md §7.3), and the menus are built before it
	// fires: the boot builds them, runs the plugin menu model pass, and only then
	// notifies. Asking earlier would measure a half-built bar.
	runProbe();

	std::fflush(g_report);
	std::fclose(g_report);
	g_report = nullptr;
	std::fprintf(stderr, "p87-qa: menu probe reported\n");
}

void messageProc(WPARAM, LPARAM, LPARAM *)
{
}

} // extern "C"
