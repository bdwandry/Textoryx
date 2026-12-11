// NppLocalization.cpp — the NativeLangSpeaker engine (Phase 61).
// PowerEditor/src/localization.cpp ported function by function; the header
// documents every Win32 seam. Order follows the reference file.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppLocalization.h"

#include <algorithm>
#include <cstring>
#include <strings.h>                // strcasecmp (the reference's _stricmp)

#include "NppCommon.h"              // string2wstring, wstring2string, stringReplace
#include "Parameters.h"             // NppParameters::isEndSessionCritical (Phase 71)
#include "UserDefineResource.h"     // IDC_DOCK_BUTTON / IDC_UNDOCK_BUTTON
#include "menuCmdID.h"              // IDM_VIEW_GOTO_ANOTHER_VIEW / IDM_VIEW_CLONE_TO_ANOTHER_VIEW

// resource.h:562 — the DoSaveOrNot message text control id.
#ifndef IDC_DOSAVEORNOTTEXT
	#define IDC_DOSAVEORNOTTEXT 1761
#endif

// The reference feeds raw attribute pointers to wmc.char2wchar; a malformed
// pack without the attribute answers empty here instead of dereferencing
// null (the reference's char2wchar guards the same way).
static std::wstring attrW(const char* s)
{
	return s ? string2wstring(s) : std::wstring();
}

// localization.cpp:41-125 — g_menuFolderPositions, verbatim.
static constexpr MenuPosition g_menuFolderPositions[]{
//==============================================
//	{L0,  L1, L2, id},
//==============================================
	{ 0,  -1, -1, "file" },
	{ 1,  -1, -1, "edit" },
	{ 2,  -1, -1, "search" },
	{ 3,  -1, -1, "view" },
	{ 4,  -1, -1, "encoding" },
	{ 5,  -1, -1, "language" },
	{ 6,  -1, -1, "settings" },
	{ 7,  -1, -1, "tools" },
	{ 8,  -1, -1, "macro" },
	{ 9,  -1, -1, "run" },
	{ 10, -1, -1, "Plugins" },
	{ 11, -1, -1, "Window" },

	{ 0,   2, -1, "file-openFolder" },
	{ 0,  13, -1, "file-closeMore" },
	{ 0,  22, -1, "file-recentFiles" },

	{ 1,  11, -1, "edit-insert" },
	{ 1,  12, -1, "edit-copyToClipboard" },
	{ 1,  13, -1, "edit-indent" },
	{ 1,  14, -1, "edit-convertCaseTo" },
	{ 1,  15, -1, "edit-lineOperations" },
	{ 1,  16, -1, "edit-comment" },
	{ 1,  17, -1, "edit-autoCompletion" },
	{ 1,  18, -1, "edit-eolConversion" },
	{ 1,  19, -1, "edit-blankOperations" },
	{ 1,  20, -1, "edit-pasteSpecial" },
	{ 1,  21, -1, "edit-onSelection" },
	{ 1,  23, -1, "edit-multiSelectALL" },
	{ 1,  24, -1, "edit-multiSelectNext" },
	{ 1,  33, -1, "edit-readonlyInNotepad++" },

	{ 2,  18, -1, "search-changeHistory" },
	{ 2,  20, -1, "search-markAll" },
	{ 2,  21, -1, "search-markOne" },
	{ 2,  22, -1, "search-unmarkAll" },
	{ 2,  23, -1, "search-jumpUp" },
	{ 2,  24, -1, "search-jumpDown" },
	{ 2,  25, -1, "search-copyStyledText" },
	{ 2,  27, -1, "search-bookmark" },

	{ 3,   5, -1, "view-currentFileIn" },
	{ 3,   7, -1, "view-showSymbol" },
	{ 3,   8, -1, "view-zoom" },
	{ 3,   9, -1, "view-moveCloneDocument" },
	{ 3,  10, -1, "view-tab" },
	{ 3,  19, -1, "view-collapseLevel" },
	{ 3,  20, -1, "view-uncollapseLevel" },
	{ 3,  24, -1, "view-project" },

	{ 4,   5, -1, "encoding-characterSets" },
	{ 4,   5,  0, "encoding-arabic" },
	{ 4,   5,  1, "encoding-baltic" },
	{ 4,   5,  2, "encoding-celtic" },
	{ 4,   5,  3, "encoding-cyrillic" },
	{ 4,   5,  4, "encoding-centralEuropean" },
	{ 4,   5,  5, "encoding-chinese" },
	{ 4,   5,  6, "encoding-easternEuropean" },
	{ 4,   5,  7, "encoding-greek" },
	{ 4,   5,  8, "encoding-hebrew" },
	{ 4,   5,  9, "encoding-japanese" },
	{ 4,   5, 10, "encoding-korean" },
	{ 4,   5, 11, "encoding-northEuropean" },
	{ 4,   5, 12, "encoding-thai" },
	{ 4,   5, 13, "encoding-turkish" },
	{ 4,   5, 14, "encoding-westernEuropean" },
	{ 4,   5, 15, "encoding-vietnamese" },

	{ 5,  25, -1, "language-userDefinedLanguage" },

	{ 6,   4, -1, "settings-import" },

	{ 7,   0, -1, "tools-md5" },
	{ 7,   1, -1, "tools-sha1" },
	{ 7,   2, -1, "tools-sha256" },
	{ 7,   3, -1, "tools-sha512" },

	{ 11,  0, -1, "window-sortby"},

	{ -1,  -1, -1, "" } // End of array
};

// localization.cpp:127-137 — verbatim.
const MenuPosition& MenuPosition::getMenuPosition(const char* id)
{
	int nbSubMenuPos = sizeof(g_menuFolderPositions) / sizeof(MenuPosition);

	for (int i = 0; i < nbSubMenuPos; ++i)
	{
		if (strcmp(g_menuFolderPositions[i]._id, id) == 0)
			return g_menuFolderPositions[i];
	}
	return g_menuFolderPositions[nbSubMenuPos - 1];
}

// localization.cpp:139-180 — verbatim. The english.xml quirk (a boot-time
// English pack disables the speaker — English is the built-in default) is the
// reference's own: selecting "English" in the combo re-activates it through
// the reload pass, which passes loadIfEnglish = true.
void NativeLangSpeaker::init(NppXml::Document nativeLangDocRoot, bool loadIfEnglish)
{
	if (nativeLangDocRoot)
	{
		_nativeLang = NppXml::firstChildElement(nativeLangDocRoot, "NotepadPlus");
		if (_nativeLang)
		{
			_nativeLang = NppXml::firstChildElement(_nativeLang, "Native-Langue");
			if (_nativeLang)
			{
				const char* rtl = NppXml::attribute(_nativeLang, "RTL");
				if (rtl != nullptr)
				{
					_isRTL = (strcmp(rtl, "yes") == 0);
					if (_isRTL)
					{
						const char* editZoneRtl = NppXml::attribute(_nativeLang, "editZoneRTL");
						if (editZoneRtl)
							_isEditZoneRTL = !(strcmp(editZoneRtl, "no") == 0);
						else
							_isEditZoneRTL = true;
					}
					else
						_isEditZoneRTL = false;
				}
				else
				{
					_isRTL = false;
					_isEditZoneRTL = false;
				}

				// get original file name (defined by Notpad++) from the attribute
				const char* fn = NppXml::attribute(_nativeLang, "filename");
				_fileName = fn ? fn : "";

				if (!loadIfEnglish && !_fileName.empty() && ::strcasecmp("english.xml", _fileName.c_str()) == 0)
				{
					_nativeLang = {};
				}
			}
		}
	}
}

// localization.cpp:184-207 — verbatim.
std::wstring NativeLangSpeaker::getSubMenuEntryName(const char* nodeName) const
{
	if (!_nativeLang) return L"";
	NppXml::Element mainMenu = NppXml::firstChildElement(_nativeLang, "Menu");
	if (!mainMenu) return L"";
	mainMenu = NppXml::firstChildElement(mainMenu, "Main");
	if (!mainMenu) return L"";
	NppXml::Element entriesRoot = NppXml::firstChildElement(mainMenu, "SubEntries");
	if (!entriesRoot) return L"";

	for (NppXml::Element childNode = NppXml::firstChildElement(entriesRoot, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const char* idName = NppXml::attribute(childNode, "subMenuId");
		if (idName)
		{
			const char* name = NppXml::attribute(childNode, "name");
			if (std::strcmp(idName, nodeName) == 0)
			{
				return string2wstring(name);
			}
		}
	}
	return L"";
}

// localization.cpp:209-247 — purifyMenuString, verbatim.
static void purifyMenuString(std::string& s)
{
	// Remove & for CJK localization
	size_t posAndCJK = s.find("(&", 0);
	if (posAndCJK != std::string::npos)
	{
		if (posAndCJK + 3 < s.length())
		{
			if (s[posAndCJK + 3] == ')')
				s.erase(posAndCJK, 4);
		}
	}

	// Remove & and transform && to & for all localizations
	for (int i = static_cast<int>(s.length()) - 1; i >= 0; --i)
	{
		if (s[i] == '&')
		{
			if (i - 1 >= 0 && s[static_cast<size_t>(i) - 1] == '&')
			{
				s.erase(i, 1);
				i -= 1;
			}
			else
			{
				s.erase(i, 1);
			}
		}
	}

	// Remove ellipsis...
	size_t len = s.length();
	if (len <= 3)
		return;
	size_t posEllipsis = len - 3;
	if (s.substr(posEllipsis) == "...")
		s.erase(posEllipsis, 3);

}

// localization.cpp:249-282 — verbatim.
std::wstring NativeLangSpeaker::getNativeLangMenuString(int itemID, const std::wstring& inCaseOfFailureStr, bool removeMarkAnd) const
{
	if (!_nativeLang)
		return inCaseOfFailureStr;

	NppXml::Element node = NppXml::firstChildElement(_nativeLang, "Menu");
	if (!node) return inCaseOfFailureStr;

	node = NppXml::firstChildElement(node, "Main");
	if (!node) return inCaseOfFailureStr;

	node = NppXml::firstChildElement(node, "Commands");
	if (!node) return inCaseOfFailureStr;

	for (NppXml::Element childNode = NppXml::firstChildElement(node, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		if (const int id = NppXml::intAttribute(childNode, "id", 0); (id == itemID))
		{
			const char* name = NppXml::attribute(childNode, "name");
			if (name)
			{
				std::string nameStr = name;
				if (removeMarkAnd)
				{
					purifyMenuString(nameStr);
				}
				return string2wstring(nameStr);
			}
		}
	}
	return inCaseOfFailureStr;
}

// localization.cpp:284-312 — verbatim.
std::wstring NativeLangSpeaker::getShortcutNameString(int itemID) const
{
	if (!_nativeLang)
		return L"";

	NppXml::Element node = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!node)
		return L"";

	NppXml::Element node2 = NppXml::firstChildElement(node, "ShortcutMapper");
	if (!node2) return L"";

	node2 = NppXml::firstChildElement(node2, "MainCommandNames");
	if (!node2) return L"";

	for (NppXml::Element childNode = NppXml::firstChildElement(node2, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		if (NppXml::intAttribute(childNode, "id", 0) == itemID)
		{
			const char* name = NppXml::attribute(childNode, "name");
			if (name)
			{
				return string2wstring(name);
			}
		}
	}
	return L"";
}

// localization.cpp:314-332 — verbatim.
std::string NativeLangSpeaker::getLocalizedStrFromID(const char* strID, const std::string& defaultString) const
{
	if (!_nativeLang)
		return defaultString;

	if (!strID)
		return defaultString;

	NppXml::Element node = NppXml::firstChildElement(_nativeLang, "MiscStrings");
	if (!node) return defaultString;

	node = NppXml::firstChildElement(node, strID);
	if (!node) return defaultString;

	const char* value = NppXml::attribute(node, "value");
	if (!value) return defaultString;

	return value;
}

// localization.cpp:334-338 — verbatim (CP_UTF8 round-trip = identity).
std::wstring NativeLangSpeaker::getLocalizedStrFromID(const char* strID, const std::wstring& defaultString) const
{
	const std::string defaultStringA = wstring2string(defaultString);
	return string2wstring(NativeLangSpeaker::getLocalizedStrFromID(strID, defaultStringA));
}

// localization.cpp:341-375 — the GetMenuString(hMenu, menuPos._x,
// MF_BYPOSITION) read is the caller's menuTitle parameter (Tier-2 — the
// AppKit side reads NSMenu.titleOfItem at that position); everything else is
// verbatim, including the "&"-strip (not purifyMenuString — this one only
// removes '&', ellipsis and "(&X)" groups stay) and the "about" branch.
void NativeLangSpeaker::getMainMenuEntryName(std::wstring& dest, const std::wstring& menuTitle, const char* menuId, const wchar_t* defaultDest)
{
	const auto iter = _shortcutMenuEntryNameMap.find(menuId);
	if (iter == _shortcutMenuEntryNameMap.end())
	{
		const MenuPosition& menuPos = MenuPosition::getMenuPosition(menuId);
		if (menuPos._x != -1 && menuPos._y == -1 && menuPos._z == -1)
		{
			dest = menuTitle;
			dest.erase(std::remove(dest.begin(), dest.end(), L'&'), dest.end());
			_shortcutMenuEntryNameMap[menuId] = dest;

		}
		else
		{
			if (strcmp(menuId, "about") == 0)
			{
				dest = getShortcutMapperLangStr("AboutCategory", defaultDest);
			}
			else
			{
				_shortcutMenuEntryNameMap[menuId] = defaultDest;
				dest = defaultDest;
			}
		}
	}
	else
	{
		dest = iter->second;
	}
}

// localization.cpp:378-467 — the three XML walks are verbatim. ModifyMenu
// (top-level popup, id kept), ModifyMenu MF_BYCOMMAND (recursive id search)
// and the GetSubMenu(x)->(y)->(z) walk become the target's three primitives;
// the reference's null-menu `continue` guards ride on setSubMenuTitle's
// return value.
void NativeLangSpeaker::changeMenuLang(const MenuLangTarget& menu) const
{
	if (nullptr == _nativeLang)
		return;

	NppXml::Element mainMenu = NppXml::firstChildElement(_nativeLang, "Menu");
	if (nullptr == mainMenu)
		return;

	mainMenu = NppXml::firstChildElement(mainMenu, "Main");
	if (nullptr == mainMenu)
		return;

	NppXml::Element entriesRoot = NppXml::firstChildElement(mainMenu, "Entries");
	if (nullptr == entriesRoot)
		return;

	for (NppXml::Element childNode = NppXml::firstChildElement(entriesRoot, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const char* menuIdStr = NppXml::attribute(childNode, "menuId");
		if (menuIdStr)
		{
			const MenuPosition& menuPos = MenuPosition::getMenuPosition(menuIdStr);
			if (menuPos._x != -1)
			{
				const char* name = NppXml::attribute(childNode, "name");
				const std::wstring nameW = attrW(name);
				menu.setTopLevelTitle(menuPos._x, nameW);
			}
		}
	}

	NppXml::Element menuCommandsRoot = NppXml::firstChildElement(mainMenu, "Commands");
	for (NppXml::Element childNode = NppXml::firstChildElement(menuCommandsRoot, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", 0);
		const char* name = NppXml::attribute(childNode, "name");

		const std::wstring nameW = attrW(name);
		menu.setCommandTitle(id, nameW);
	}

	NppXml::Element subEntriesRoot = NppXml::firstChildElement(mainMenu, "SubEntries");

	for (NppXml::Element childNode = NppXml::firstChildElement(subEntriesRoot, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const char* subMenuIdStr = NppXml::attribute(childNode, "subMenuId");
		const char* name = NppXml::attribute(childNode, "name");

		if (nullptr == subMenuIdStr || nullptr == name)
			continue;

		const MenuPosition& menuPos = MenuPosition::getMenuPosition(subMenuIdStr);
		int x = menuPos._x;
		int y = menuPos._y;
		int z = menuPos._z;

		const std::wstring nameW = string2wstring(name);
		// GetSubMenu(x), GetSubMenu(y) and (z != -1) GetSubMenu(z) must all
		// exist — the target performs the walk and answers false for any
		// missing level, the reference's three `continue` guards.
		if (!menu.setSubMenuTitle(x, y, z, nameW))
			continue;
	}
}

// localization.cpp:470-482 — tabCmSubMenuEntryPos, verbatim.
static constexpr int tabCmSubMenuEntryPos[]{
//   +-------------- The submenu entry item position on the top level of tab context menu
//   |
//   |       +------- Index order (CMDID: Context Menu submenu entry ID): in <TabBar> of english.xml - the number and the order of this array should be synchronized with <TabBar>
//   |       |
//   |       |
//   |       |
     1,   // 0  Close Multiple Tabs
     5,   // 1  Open into
    14,   // 2  Copy to Clipboard
    15,   // 3  Move Document
    16,   // 4  Apply Color to Tab
};

// localization.cpp:485-532 — verbatim, with ModifyMenu on the sink.
// NppParameters::getInstance().hasCustomTabContextMenu(): the port has no
// user tabContextMenu.xml feature yet (Phase 72) — hasCustomTabContextMenu()
// is the reference's false for a fresh install, so the port's answer is the
// reference's default; the gate is kept for the day the feature lands.
void NativeLangSpeaker::changeLangTabContextMenu(const TabMenuLangTarget& cm) const
{
	if (_nativeLang)
	{
		NppXml::Element tabBarMenu = NppXml::firstChildElement(_nativeLang, "Menu");
		if (tabBarMenu)
		{
			tabBarMenu = NppXml::firstChildElement(tabBarMenu, "TabBar");
			if (tabBarMenu)
			{
				int nbSubEntry = sizeof(tabCmSubMenuEntryPos) / sizeof(int);

				for (NppXml::Element childNode = NppXml::firstChildElement(tabBarMenu, "Item");
					childNode;
					childNode = NppXml::nextSiblingElement(childNode, "Item"))
				{
					const int cmd = NppXml::intAttribute(childNode, "CMDID", -1);
					if (cmd < 0)
						continue;

					const char* pName = NppXml::attribute(childNode, "name");
					const std::wstring pNameW = attrW(pName);

					if (cmd > nbSubEntry) // menu item CMD
					{
						cm.setCommandTitle(cmd, pNameW);

						// Here CMDID are default Tab Context Menu commands.
						// User can always add any command beyond the default commands in tabContextMenu.xml file.
						// But such command won't be translated.
					}
					else // sub-menu entry id.
					{
						// The customized sub-menu entry cannot be translated.
						// User can use his/her native language as value of attribute "FolderName" in tabContextMenu.xml file.
						// Parameters.cpp's hasCustomTabContextMenu() is live
						// since Phase 72: with a tabContextMenu.xml the folder
						// heads sit wherever the user's file puts them, so the
						// positional rename below (which is written against the
						// DEFAULT popup's layout) would title the wrong row —
						// the reference skips it and leaves the user's
						// FolderName alone.
						if (!NppParameters::getInstance().hasCustomTabContextMenu())
						{
							int subEntryIndex = cmd;
							int subEntrypos = tabCmSubMenuEntryPos[subEntryIndex];
							cm.setSubMenuTitleAtPos(subEntrypos, pNameW);
						}
					}
				}
			}
		}
	}
}

// localization.cpp:534-563 — verbatim.
void NativeLangSpeaker::getAlternativeNameFromTabContextMenu(std::wstring& output, int cmdID, bool isAlternative, const std::wstring& defaultValue) const
{
	if (_nativeLang)
	{
		NppXml::Element tabBarMenu = NppXml::firstChildElement(_nativeLang, "Menu");
		if (tabBarMenu)
		{
			tabBarMenu = NppXml::firstChildElement(tabBarMenu, "TabBar");
			if (tabBarMenu)
			{
				for (NppXml::Element childNode = NppXml::firstChildElement(tabBarMenu, "Item");
					childNode;
					childNode = NppXml::nextSiblingElement(childNode, "Item"))
				{
					if (NppXml::intAttribute(childNode, "CMDID", -1) == cmdID)
					{
						const char* pName = NppXml::attribute(childNode, isAlternative ? "alternativeName" : "name");
						if (pName)
						{
							output = string2wstring(pName);
							return;
						}
					}
				}
			}
		}
	}
	output = defaultValue;
}

// localization.cpp:565-608 — verbatim; GetMenuItemID + ModifyMenu keep the
// leaf's id, so the sink is the title set alone.
void NativeLangSpeaker::changeLangTabDropContextMenu(const TabDropMenuLangTarget& cm) const
{
	const int POS_GO2VIEW = 0;
	const int POS_CLONE2VIEW = 1;

	if (_nativeLang)
	{
		const char* goToViewA = nullptr;
		const char* cloneToViewA = nullptr;

		NppXml::Element tabBarMenu = NppXml::firstChildElement(_nativeLang, "Menu");
		if (tabBarMenu)
			tabBarMenu = NppXml::firstChildElement(tabBarMenu, "TabBar");

		if (tabBarMenu)
		{
			for (NppXml::Element childNode = NppXml::firstChildElement(tabBarMenu, "Item");
				childNode;
				childNode = NppXml::nextSiblingElement(childNode, "Item"))
			{
				const int cmd = NppXml::intAttribute(childNode, "CMDID", -1);
				if (cmd == IDM_VIEW_GOTO_ANOTHER_VIEW)
					goToViewA = NppXml::attribute(childNode, "name");
				else if (cmd == IDM_VIEW_CLONE_TO_ANOTHER_VIEW)
					cloneToViewA = NppXml::attribute(childNode, "name");
			}
		}

		if (goToViewA && goToViewA[0])
		{
			const std::wstring goToViewG = string2wstring(goToViewA);
			cm.setLeafTitleAtPos(POS_GO2VIEW, goToViewG);
		}

		if (cloneToViewA && cloneToViewA[0])
		{
			const std::wstring cloneToViewG = string2wstring(cloneToViewA);
			cm.setLeafTitleAtPos(POS_CLONE2VIEW, cloneToViewG);
		}
	}
}

// localization.cpp:610-634 — verbatim. Tier-4 inert on the port (no tray
// icon) — ported + suite-tested for the engine.
void NativeLangSpeaker::changeLangTrayIconContexMenu(const TrayMenuLangTarget& cm) const
{
	if (!_nativeLang) return;

	NppXml::Element tryIconMenu = NppXml::firstChildElement(_nativeLang, "Menu");
	if (!tryIconMenu) return;

	tryIconMenu = NppXml::firstChildElement(tryIconMenu, "TrayIcon");
	if (!tryIconMenu) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(tryIconMenu, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="43101" name="Activate"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			const std::wstring nameW = string2wstring(name);
			cm.setCommandTitle(id, nameW);
		}
	}
}

// localization.cpp:636-694 — verbatim over the DlgLangTarget sink.
void NativeLangSpeaker::changeConfigLang(const DlgLangTarget& dlg) const
{
	if (nullptr == _nativeLang)
		return;

	NppXml::Element styleConfDlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!styleConfDlgNode)
		return;

	styleConfDlgNode = NppXml::firstChildElement(styleConfDlgNode, "StyleConfig");
	if (!styleConfDlgNode) return;

	// Set Title
	const char* titre = NppXml::attribute(styleConfDlgNode, "title");

	if ((titre && titre[0]))
	{
		const std::wstring nameW = string2wstring(titre);
		dlg.setTitle(nameW);
	}
	for (NppXml::Element childNode = NppXml::firstChildElement(styleConfDlgNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="2" name="Cancel"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			const std::wstring nameW = string2wstring(name);
			if (dlg.setControlText(id, nameW))
				resizeCheckboxRadioBtn(dlg, id);
		}
	}
	styleConfDlgNode = NppXml::firstChildElement(styleConfDlgNode, "SubDialog");

	for (NppXml::Element childNode = NppXml::firstChildElement(styleConfDlgNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="2204" name="Bold"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			const std::wstring nameW = string2wstring(name);
			if (dlg.setControlText(id, nameW))
				resizeCheckboxRadioBtn(dlg, id);
		}
	}
}

// localization.cpp:697-717 — verbatim (the reference's dead code — no live
// call sites; kept for fidelity).
void NativeLangSpeaker::changeStyleCtrlsLang(const DlgLangTarget& dlg, int* idArray, const char** translatedText)
{
	static constexpr int iColorStyle = 0;
	static constexpr int iUnderline = 8;

	for (int i = iColorStyle; i < (iUnderline + 1); ++i)
	{
		if (translatedText[i] && translatedText[i][0])
		{
			const std::wstring nameW = string2wstring(translatedText[i]);
			dlg.setControlText(idArray[i], nameW);
		}
	}
}

// localization.cpp:719-757 — verbatim over the sink.
void NativeLangSpeaker::changeUserDefineLangPopupDlg(const DlgLangTarget& dlg) const
{
	if (!_nativeLang) return;

	NppXml::Element userDefineDlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!userDefineDlgNode) return;

	userDefineDlgNode = NppXml::firstChildElement(userDefineDlgNode, "UserDefine");
	if (!userDefineDlgNode) return;

	NppXml::Element stylerDialogNode = NppXml::firstChildElement(userDefineDlgNode, "StylerDialog");
	if (!stylerDialogNode) return;

	const char* titre = NppXml::attribute(stylerDialogNode, "title");
	if (titre && titre[0])
	{
		const std::wstring nameW = string2wstring(titre);
		dlg.setTitle(nameW);
	}
	for (NppXml::Element childNode = NppXml::firstChildElement(stylerDialogNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="1" name="OK"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			const std::wstring nameW = string2wstring(name);
			if (dlg.setControlText(id, nameW))
				resizeCheckboxRadioBtn(dlg, id);
		}
	}
}

// localization.cpp:759-853 — verbatim over the UserDefineLangTarget sink
// (the dialog object's getHSelf/getFolderHandle/.../isDocked/setTabName/
// redraw become the sink's parts).
void NativeLangSpeaker::changeUserDefineLang(const UserDefineLangTarget& udl) const
{
	if (!_nativeLang) return;

	NppXml::Element userDefineDlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!userDefineDlgNode) return;

	userDefineDlgNode = NppXml::firstChildElement(userDefineDlgNode, "UserDefine");
	if (!userDefineDlgNode) return;

	// Set Title
	const char* titre = NppXml::attribute(userDefineDlgNode, "title");
	if (titre && titre[0])
	{
		const std::wstring nameW = string2wstring(titre);
		udl.main.setTitle(nameW);
	}

	for (NppXml::Element childNode = NppXml::firstChildElement(userDefineDlgNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="20001" name="Dock"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id > 30 && (name && name[0]))
		{
			if (id == IDC_DOCK_BUTTON && udl.isDocked())
			{
				std::wstring undockStr = getAttrNameByIdStr(L"Undock", userDefineDlgNode, std::to_string(IDC_UNDOCK_BUTTON).c_str());
				udl.main.setControlText(id, undockStr);
			}
			else
			{
				const std::wstring nameW = string2wstring(name);
				if (udl.main.setControlText(id, nameW))
					resizeCheckboxRadioBtn(udl.main, id);
			}
		}
	}

	static constexpr int nbDlg = 4;

	static constexpr char nodeNameArray[nbDlg][16]{ "Folder", "Keywords", "Comment", "Operator" };

	for (int i = 0; i < nbDlg; ++i)
	{
		NppXml::Element node = NppXml::firstChildElement(userDefineDlgNode, nodeNameArray[i]);

		if (node)
		{
			// Set Title
			titre = NppXml::attribute(node, "title");
			if (titre && titre[0])
			{
				const std::wstring nameW = string2wstring(titre);
				udl.setTabName(i, nameW);
			}
			for (NppXml::Element childNode = NppXml::firstChildElement(node, "Item");
				childNode;
				childNode = NppXml::nextSiblingElement(childNode, "Item"))
			{
				// "Folder" id starts with <Item id="21101" name="Default style"/>
				// "Keywords" id starts with <Item id="22101" name="1st Group"/>
				// "Comment" id starts with <Item id="23003" name="Line comment position"/>
				// "Operator" id starts with <Item id="24101" name="Operators style"/>
				const int id = NppXml::intAttribute(childNode, "id", -1);
				const char* name = NppXml::attribute(childNode, "name");
				if (id >= 0 && (name && name[0]))
				{
					const std::wstring nameW = string2wstring(name);
					if (udl.pages[i].setControlText(id, nameW))
						resizeCheckboxRadioBtn(udl.pages[i], id);
				}
			}
		}
	}

	udl.redraw();
}

// The shared XML half of changeFindReplaceDlgLang (localization.cpp:855-902)
// and changePluginsAdminDlgLang (localization.cpp:904-972): the multi-title
// attributes (titleFind/titleReplace/…/titleDisabled) read from the searched
// Dialog node. Empty answer = the reference's null/empty attribute — the
// dialog side keeps its current title, exactly like the reference's
// `if (titre && titre[0])` guards.
std::wstring NativeLangSpeaker::getDlgTitleAttr(const char* dlgTagName, const char* titleAttr) const
{
	if (!_nativeLang) return L"";

	NppXml::Element dlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!dlgNode) return L"";

	dlgNode = searchDlgNode(dlgNode, dlgTagName);
	if (!dlgNode) return L"";

	const char* titre = NppXml::attribute(dlgNode, titleAttr);
	if (!titre || !titre[0]) return L"";

	return string2wstring(titre);
}

// localization.cpp:1154-1174 — verbatim.
std::wstring NativeLangSpeaker::getShortcutMapperLangStr(const char* nodeName, const wchar_t* defaultStr) const
{
	if (!_nativeLang) return defaultStr;

	NppXml::Element targetNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!targetNode) return defaultStr;

	targetNode = NppXml::firstChildElement(targetNode, "ShortcutMapper");
	if (!targetNode) return defaultStr;

	targetNode = NppXml::firstChildElement(targetNode, nodeName);
	if (!targetNode) return defaultStr;

	const char* name = NppXml::attribute(targetNode, "name");
	if (name && name[0])
	{
		return string2wstring(name);
	}

	return defaultStr;
}

// localization.cpp:1177-1189 — verbatim.
NppXml::Element NativeLangSpeaker::searchDlgNode(NppXml::Element node, const char* dlgTagName)
{
	NppXml::Element dlgNode = NppXml::firstChildElement(node, dlgTagName);
	if (dlgNode) return dlgNode;
	for (NppXml::Element childNode = NppXml::firstChildElement(node, nullptr);
		childNode;
		childNode = NppXml::nextSibling(childNode))
	{
		dlgNode = searchDlgNode(childNode, dlgTagName);
		if (dlgNode) return dlgNode;
	}
	return {};
}

// localization.cpp:1191-1226 — verbatim.
bool NativeLangSpeaker::getDoSaveOrNotStrings(std::wstring& title, std::wstring& msg) const
{
	if (!_nativeLang) return false;

	NppXml::Element dlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!dlgNode) return false;

	dlgNode = searchDlgNode(dlgNode, "DoSaveOrNot");
	if (!dlgNode) return false;

	const char* title2set = NppXml::attribute(dlgNode, "title");
	if (!title2set || !title2set[0]) return false;

	const std::wstring titleW = string2wstring(title2set);
	title = titleW;

	for (NppXml::Element childNode = NppXml::firstChildElement(dlgNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="2" name="&amp;Cancel"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			if (id == IDC_DOSAVEORNOTTEXT)
			{
				const std::wstring msgW = string2wstring(name);
				msg = msgW;

				return true;
			}
		}
	}
	return false;
}

// localization.cpp:1228-1311 — the whole walk verbatim over the sink: the
// title (with the titleOut copy), the Item pass (GetDlgItem NULL → skip),
// the ComboBox pass (missing control → the reference's mid-function
// `return false`), count-match reset/add/restore-selection.
bool NativeLangSpeaker::changeDlgLang(const DlgLangTarget& dlg, const char* dlgTagName, char* titleOut, size_t titleOutMaxSize, const char* titleOutTag) const
{
	if (titleOut)
		titleOut[0] = '\0';

	if (!_nativeLang) return false;

	NppXml::Element dlgNode = NppXml::firstChildElement(_nativeLang, "Dialog");
	if (!dlgNode) return false;

	dlgNode = searchDlgNode(dlgNode, dlgTagName);
	if (!dlgNode) return false;

	// Set Title
	const char* titleToset = NppXml::attribute(dlgNode, titleOutTag && titleOutTag[0] ? titleOutTag : "title");
	if ((titleToset && titleToset[0]))
	{
		const std::wstring nameW = string2wstring(titleToset);
		dlg.setTitle(nameW);

		if (titleOut && titleOutMaxSize)
			strncpy(titleOut, titleToset, titleOutMaxSize - 1);
	}

	// Set the text of child control
	for (NppXml::Element childNode = NppXml::firstChildElement(dlgNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="1" name="depends on dialog"/>
		const char* name = NppXml::attribute(childNode, "name");
		if (id >= 0 && (name && name[0]))
		{
			const std::wstring nameW = string2wstring(name);
			if (dlg.setControlText(id, nameW))
				resizeCheckboxRadioBtn(dlg, id);
		}
	}

	// Set the text of child control
	for (NppXml::Element childNode = NppXml::firstChildElement(dlgNode, "ComboBox");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "ComboBox"))
	{
		std::vector<std::wstring> comboElms;
		const int id = NppXml::intAttribute(childNode, "id", -1);
		if (!dlg.controlExists(id)) return false;

		for (NppXml::Element gChildNode = NppXml::firstChildElement(childNode, "Element");
			gChildNode;
			gChildNode = NppXml::nextSiblingElement(gChildNode, "Element"))
		{
			const char* name = NppXml::attribute(gChildNode, "name");
			comboElms.push_back(string2wstring(name));
		}

		size_t count = static_cast<size_t>(dlg.comboCount(id));
		if (count == comboElms.size())
		{
			// get selected index
			auto selIndex = dlg.comboSel(id);

			// remove all old items
			dlg.comboReset(id);

			// add translated entries
			for (const auto& i : comboElms)
			{
				dlg.comboAdd(id, i);
			}

			// restore selected index
			dlg.comboSetSel(id, selIndex);
		}
	}
	return true;
}

// localization.cpp:1313-1338 — verbatim.
bool NativeLangSpeaker::getMsgBoxLang(const char* msgBoxTagName, std::wstring& title, std::wstring& message) const
{
	title = L"";
	message = L"";

	if (!_nativeLang) return false;

	NppXml::Element msgBoxNode = NppXml::firstChildElement(_nativeLang, "MessageBox");
	if (!msgBoxNode) return false;

	msgBoxNode = searchDlgNode(msgBoxNode, msgBoxTagName);
	if (!msgBoxNode) return false;

	// Set Title
	const char* titre = NppXml::attribute(msgBoxNode, "title");
	const char* msg = NppXml::attribute(msgBoxNode, "message");
	if ((titre && titre[0]) && (msg && msg[0]))
	{
		title = string2wstring(titre);
		message = string2wstring(msg);
		return true;
	}
	return false;
}

// localization.cpp:1340-1376 — verbatim.
std::wstring NativeLangSpeaker::getDlgLangMenuStr(const char* firstLevelNodeName, const char* secondLevelNodeName, int cmdID, const wchar_t* defaultStr) const
{
	if (!_nativeLang) return defaultStr;

	NppXml::Element targetNode = NppXml::firstChildElement(_nativeLang, firstLevelNodeName);
	if (!targetNode) return defaultStr;

	if (secondLevelNodeName && secondLevelNodeName[0])
	{
		targetNode = NppXml::firstChildElement(targetNode, secondLevelNodeName);
		if (!targetNode) return defaultStr;
	}

	targetNode = NppXml::firstChildElement(targetNode, "Menu");
	if (!targetNode) return defaultStr;

	const char* name = nullptr;
	for (NppXml::Element childNode = NppXml::firstChildElement(targetNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		// depends on which menu (Find smap button, FolderAsWorkspace menu)
		// smallest id starts with <Item id="1726" name="⇅ Swap Find with Replace"/>
		const int id = NppXml::intAttribute(childNode, "id", -1);
		if (id >= 0 && id == cmdID)
		{
			name = NppXml::attribute(childNode, "name");
			break;
		}
	}

	if (name && name[0])
	{
		return string2wstring(name);
	}
	return defaultStr;
}

// localization.cpp:1378-1418 — verbatim.
std::wstring NativeLangSpeaker::getCmdLangStr(const std::vector<const char*>& nodeNames, int cmdID, const wchar_t* defaultStr) const
{
	if (!_nativeLang) return defaultStr;
	NppXml::Element targetNode = NppXml::firstChildElement(_nativeLang, nodeNames.at(0));
	if (targetNode == nullptr)
		return defaultStr;

	auto it = nodeNames.begin();
	++it;

	for (auto end = nodeNames.end(); it != end; ++it)
	{
		targetNode = NppXml::firstChildElement(targetNode, *it);
		if (targetNode == nullptr)
			return defaultStr;
	}

	if (targetNode == nullptr)
		return defaultStr;

	const char* name = nullptr;
	for (NppXml::Element childNode = NppXml::firstChildElement(targetNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		// used by dark mode custom color reset button
		// id starts with <Item id="7102" name="Black"/>
		const int id = NppXml::intAttribute(childNode, "id", -1);
		if (id >= 0 && id == cmdID)
		{
			name = NppXml::attribute(childNode, "name");
			break;
		}
	}

	if (name && name[0])
	{
		return string2wstring(name);
	}
	return defaultStr;
}

// localization.cpp:1420-1451 — verbatim.
std::wstring NativeLangSpeaker::getProjectPanelLangMenuStr(const char* nodeName, int cmdID, const wchar_t* defaultStr) const
{
	if (!_nativeLang) return defaultStr;

	NppXml::Element targetNode = NppXml::firstChildElement(_nativeLang, "ProjectManager");
	if (!targetNode) return defaultStr;

	targetNode = NppXml::firstChildElement(targetNode, "Menus");
	if (!targetNode) return defaultStr;

	targetNode = NppXml::firstChildElement(targetNode, nodeName);
	if (!targetNode) return defaultStr;

	const char* name = nullptr;
	for (NppXml::Element childNode = NppXml::firstChildElement(targetNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1); // id starts with <Item id="0" name="Workspace"/>
		if (id >= 0 && id == cmdID)
		{
			name = NppXml::attribute(childNode, "name");
			break;
		}
	}

	if (name && name[0])
	{
		return string2wstring(name);
	}
	return defaultStr;
}

// localization.cpp:1453-1470 — verbatim.
std::wstring NativeLangSpeaker::getAttrNameStr(const wchar_t* defaultStr, const char* nodeL1Name, const char* nodeL2Name, const char* nodeL3Name) const
{
	if (!_nativeLang) return defaultStr;

	NppXml::Element targetNode = NppXml::firstChildElement(_nativeLang, nodeL1Name);
	if (!targetNode) return defaultStr;
	if (nodeL2Name)
		targetNode = NppXml::firstChildElement(targetNode, nodeL2Name);

	if (!targetNode) return defaultStr;

	const char* name = NppXml::attribute(targetNode, nodeL3Name);
	if (name && name[0])
	{
		return string2wstring(name);
	}
	return defaultStr;
}

// localization.cpp:1472-1491 — verbatim.
std::wstring NativeLangSpeaker::getAttrNameByIdStr(const wchar_t* defaultStr, NppXml::Element targetNode, const char* nodeL1Value, const char* nodeL1Name, const char* nodeL2Name)
{
	if (!targetNode) return defaultStr;

	for (NppXml::Element childNode = NppXml::firstChildElement(targetNode, "Item");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Item"))
	{
		const char* id = NppXml::attribute(childNode, nodeL1Name);
		if (id && id[0] && !strcmp(id, nodeL1Value))
		{
			const char* name = NppXml::attribute(childNode, nodeL2Name);
			if (name && name[0])
			{
				return string2wstring(name);
			}
		}
	}
	return defaultStr;
}

// localization.cpp:1493-1523 — verbatim, gate included: Phase 71 gives the
// port the reference's end-session flags (Parameters.h endSessionStart/
// makeEndSessionCritical, fed by AppDelegate's power-off and SIGTERM roads —
// the macOS counterparts of WM_QUERYENDSESSION/WM_ENDSESSION), so the
// universal box gate is live: during a forced session end no modal box may
// delay the process, and every speaker box answers Cancel. darkMessageBoxW
// is the installed handler (Tier-1 NSAlert). The HWND parent parameter is
// dropped (Tier-1: NSAlert runs app-modal against the active window).
int NativeLangSpeaker::messageBox(const char* msgBoxTagName, const wchar_t* defaultMessage, const wchar_t* defaultTitle, int msgBoxType, int intInfo, const wchar_t* strInfo) const
{
	if (NppParameters::getInstance().isEndSessionCritical())
		return IDCANCEL; // simulate Esc-key or Cancel-button as there should not be any big delay / code-flow block (reference comment, verbatim)

	std::wstring msg;
	std::wstring title;
	if (!getMsgBoxLang(msgBoxTagName, title, msg))
	{
		title = defaultTitle;
		msg = defaultMessage;
	}
	title = stringReplace(title, L"$INT_REPLACE$", std::to_wstring(intInfo));
	msg = stringReplace(msg, L"$INT_REPLACE$", std::to_wstring(intInfo));
	if (strInfo)
	{
		title = stringReplace(title, L"$STR_REPLACE$", strInfo);
		msg = stringReplace(msg, L"$STR_REPLACE$", strInfo);
	}
	if (_isRTL)
	{
		// MB_RTLREADING | MB_RIGHT — the handler maps this to the alert's
		// right-to-left base writing direction (Tier-1).
		msgBoxType |= MB_RTLREADING;
	}

	if (title.empty() || title == L"0")
	{
		title = getLocalizedStrFromID("common-error", L"Error");
	}

	if (_msgBoxHandler)
		return _msgBoxHandler(title, msg, msgBoxType);
	// No UI installed (headless suite): the reference's MB_OK answer.
	return IDOK;
}

// localization.cpp:1525-1553 — Tier-4 inert: GetClassNameW/BS_TYPEMASK/
// WM_SETBUTTONIDEALSIZE is the Win32 button auto-size dance; AppKit
// NSButton/NSSwitch/NSTextField size-fit their title natively, which is why
// the reference's English-default path lives in NppDarkMode's button
// subclass and the port needs neither. Kept as the call-site anchor so every
// engine pass mirrors the reference's shape.
void NativeLangSpeaker::resizeCheckboxRadioBtn(const DlgLangTarget&, int)
{
}
