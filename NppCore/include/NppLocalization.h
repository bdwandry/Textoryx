// NppLocalization.h — the NativeLangSpeaker localization engine (Phase 61).
//
// Windows source: PowerEditor/src/localization.h:34-122 (the MenuPosition and
// NativeLangSpeaker classes) + localization.cpp (all 1553 lines). The engine
// reads one loaded language pack (`<NotepadPlus><Native-Langue …>`, the
// installer's nativeLang/*.xml files) and answers every localized string the
// UI asks for, falling back to the built-in (compiled-in English) default
// whenever no pack is loaded or the pack misses the entry.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * The XML getters are pure — ported verbatim over the port's NppXml (the
//     same pugixml backend as the reference; attribute() answers UTF-8, and
//     the reference's `_nativeLangEncoding` is the constant CP_UTF8
//     (localization.h:115), so `string2wstring(name, CP_UTF8)` maps to the
//     port's UTF-8 `string2wstring(name)`.)
//   * The HMENU appliers (changeMenuLang, changeLangTabContextMenu,
//       changeLangTabDropContextMenu, changeLangTrayIconContexMenu) keep their
//     exact XML walks in this file; ModifyMenu/GetSubMenu reach the real menu
//     through a small target struct of function primitives (Tier-2), which
//     Sources/App implements over NSMenu. The Win32 `ModifyMenu(...,
//     MF_BYPOSITION, 0, name)` calls target popup items, whose uIDNewItem is
//     ignored by Win32 — so the ports of them only set the title.
//   * The HWND appliers (changeDlgLang, changeConfigLang,
//       changeUserDefineLangPopupDlg, changeUserDefineLang,
//       changeStyleCtrlsLang) walk the XML exactly like the reference and
//     reach the controls through a DlgLangTarget sink (Tier-2): GetDlgItem →
//     `controlExists`/`setControlText` (false = the reference's NULL HWND →
//     item skipped), SetWindowText → `setControlText`, the CB_GETCOUNT/
//     CB_RESETCONTENT/CB_ADDSTRING/CB_SETCURSEL combo swap → the combo
//     primitives, resizeCheckboxRadioBtn → Tier-4 inert (AppKit controls
//     size-fit their title; the reference's WM_SETBUTTONIDEALSIZE is a
//     Win32-button message).
//   * NativeLangSpeaker::messageBox's darkMessageBoxW tail → a
//     MessageBoxHandler seam (Tier-1: Sources/App shows an NSAlert and maps
//     the clicked button back to the Win32 id); the title/message resolution,
//     the $INT_REPLACE$/$STR_REPLACE$ substitution, the common-error fallback
//     and the isRTL reading are ported verbatim.
//   * isEndSessionCritical() (messageBox's early IDCANCEL) is the port's
//     established Tier-4 inert gate (no logoff bitmask on macOS — the same
//     handling every earlier call site documents).
//   * getMainMenuEntryName's GetMenuString(hMenu, pos, MF_BYPOSITION) read →
//     the caller passes the menu's current title at that position (Tier-2).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <array>
#include <cstddef>
#include <functional>
#include <map>
#include <string>
#include <vector>

#include "NppXml.h"

// localization.h:34-49 — verbatim.
class MenuPosition
{
public:
	constexpr MenuPosition(int x, int y, int z, const char* id) noexcept
		: _x(x), _y(y), _z(z), _id(id)
	{}

	int _x = -1; // menu
	int _y = -1; // sub-menu
	int _z = -1; // sub-sub-menu

	static const MenuPosition& getMenuPosition(const char* id);

private:
	const char* _id = nullptr; // a unique string defined in localization XML file
};

// localization.cpp:41-125 — g_menuFolderPositions is file-local in the
// reference; the table itself lives in the .cpp. These are the ids the
// toolbar-dropdown / margin-click / status-bar popups TrackPopupMenu by
// (Notepad_plus.cpp:9512, NppNotification.cpp:192/:1017/:1060).

// ---------------------------------------------------------------------------
// The menu sinks (Tier-2). Each mirrors one Win32 menu call; the engine's
// walks decide what to change, the sink only performs it.
// ---------------------------------------------------------------------------

// changeMenuLang's menuHandle (ModifyMenu MF_BYPOSITION/MF_BYCOMMAND + the
// GetSubMenu(x)->GetSubMenu(y)->GetSubMenu(z) walk).
struct MenuLangTarget
{
	// ModifyMenu(hMenu, pos, MF_BYPOSITION, 0, name) on a top-level popup.
	std::function<void(int pos, const std::wstring& title)> setTopLevelTitle;
	// ModifyMenu(hMenu, id, MF_BYCOMMAND, id, name) — Win32 searches all
	// sub-menus recursively; absent ids fail silently.
	std::function<void(int cmd, const std::wstring& title)> setCommandTitle;
	// GetSubMenu(x) must exist, then GetSubMenu(y) on it; when z != -1 also
	// GetSubMenu(z) on that, and the title goes on the (y)-item of the z-level
	// menu, otherwise on the (y)-item of the x-level menu. Returns false when
	// the walk fails — the reference's `continue` guards.
	std::function<bool(int x, int y, int z, const std::wstring& title)> setSubMenuTitle;
};

// changeLangTabContextMenu's hCM (ModifyMenu by command id + the positional
// sub-menu folder heads).
struct TabMenuLangTarget
{
	std::function<void(int cmd, const std::wstring& title)> setCommandTitle;
	std::function<void(int pos, const std::wstring& title)> setSubMenuTitleAtPos;
};

// changeLangTabDropContextMenu's hCM — the two leaf items at fixed positions
// (GetMenuItemID + ModifyMenu MF_BYPOSITION|MF_STRING keep the id).
struct TabDropMenuLangTarget
{
	std::function<void(int pos, const std::wstring& title)> setLeafTitleAtPos;
};

// changeLangTrayIconContexMenu's hCM. Tier-4 on the port (no tray icon) — the
// function is still ported and suite-tested.
struct TrayMenuLangTarget
{
	std::function<void(int cmd, const std::wstring& title)> setCommandTitle;
};

// changeDlgLang/changeConfigLang's hDlg (GetDlgItem + SetWindowText + the
// ComboBox item swap).
struct DlgLangTarget
{
	// SetWindowText(hDlg, name) — only called when the XML title is non-empty.
	std::function<void(const std::wstring& title)> setTitle;
	// GetDlgItem + SetWindowText; false = the reference's NULL HWND (skip).
	std::function<bool(int id, const std::wstring& text)> setControlText;
	// GetDlgItem(hDlg, id) != NULL for the ComboBox pass (the reference's
	// `if (!hCombo) return false` — the early return is kept).
	std::function<bool(int id)> controlExists;
	// CB_GETCOUNT / CB_GETCURSEL / CB_RESETCONTENT / CB_ADDSTRING / CB_SETCURSEL.
	std::function<int(int id)> comboCount;
	std::function<int(int id)> comboSel;
	std::function<void(int id)> comboReset;
	std::function<void(int id, const std::wstring& item)> comboAdd;
	std::function<void(int id, int sel)> comboSetSel;
};

// changeUserDefineLang's UserDefineDialog* (the main dialog + the four
// keyword pages + the tab strip + the docked Undock branch).
struct UserDefineLangTarget
{
	DlgLangTarget main;                              // the dialog itself (id > 30 rule)
	std::function<bool()> isDocked;                  // userDefineDlg->isDocked()
	std::function<void(int tabIndex, const std::wstring& name)> setTabName; // setTabName(i, nameW)
	std::array<DlgLangTarget, 4> pages{};            // Folder, Keywords, Comment, Operator
	std::function<void()> redraw;                    // userDefineDlg->redraw()
};

// messageBox's darkMessageBoxW tail (Tier-1). Returns the clicked button's
// Win32 id (IDOK/IDYES/IDNO/IDCANCEL/…); a null handler answers IDOK(1),
// matching the "no UI" host seams elsewhere in the port.
using LangMessageBoxHandler = std::function<int(const std::wstring& title,
                                                const std::wstring& message,
                                                int msgBoxType)>;

// winuser.h — the message-box style bits the engine and its callers use. The
// reference takes them from windows.h; the port keeps the constants (the same
// values the earlier phases' seams document).
enum LangMessageBoxType
{
	MB_OK                = 0x00000000L,
	MB_OKCANCEL          = 0x00000001L,
	MB_ABORTRETRYIGNORE  = 0x00000002L,
	MB_YESNOCANCEL       = 0x00000003L,
	MB_YESNO             = 0x00000004L,
	MB_RETRYCANCEL       = 0x00000005L,
	MB_ICONHAND          = 0x00000010L,
	MB_ICONQUESTION      = 0x00000020L,
	MB_ICONEXCLAMATION   = 0x00000030L,
	MB_ICONASTERISK      = 0x00000040L,
	MB_RTLREADING        = 0x00080000L,
	MB_RIGHT             = 0x00080000L, // same value — winuser.h quirk kept
};

// winuser.h — the button ids the boxes answer with.
enum LangMessageBoxAnswer
{
	IDOK       = 1,
	IDCANCEL   = 2,
	IDABORT    = 3,
	IDRETRY    = 4,
	IDIGNORE   = 5,
	IDYES      = 6,
	IDNO       = 7,
	IDTRYAGAIN = 10,
	IDCONTINUE = 11,
};

// localization.h:54-122 — verbatim, with the HWND/HMENU parameters replaced by
// the sinks above (see the header comment).
class NativeLangSpeaker
{
public:
	void init(NppXml::Document nativeLangDocRoot, bool loadIfEnglish = false);
	void changeConfigLang(const DlgLangTarget& dlg) const;
	void changeLangTabContextMenu(const TabMenuLangTarget& cm) const;
	void getAlternativeNameFromTabContextMenu(std::wstring& output, int cmdID, bool isAlternative, const std::wstring& defaultValue) const;
	static NppXml::Element searchDlgNode(NppXml::Element node, const char* dlgTagName);
	bool changeDlgLang(const DlgLangTarget& dlg, const char* dlgTagName,
	                   char* titleOut = nullptr, size_t titleOutMaxSize = 0,
	                   const char* titleOutTag = nullptr) const;
	void changeLangTabDropContextMenu(const TabDropMenuLangTarget& cm) const;
	void changeLangTrayIconContexMenu(const TrayMenuLangTarget& cm) const;
	std::wstring getSubMenuEntryName(const char* nodeName) const;
	std::wstring getNativeLangMenuString(int itemID, const std::wstring& inCaseOfFailureStr = L"", bool removeMarkAnd = false) const;
	std::wstring getShortcutNameString(int itemID) const;

	void changeMenuLang(const MenuLangTarget& menu) const;
	static void changeStyleCtrlsLang(const DlgLangTarget& dlg, int* idArray, const char** translatedText);
	void changeUserDefineLang(const UserDefineLangTarget& udl) const;
	void changeUserDefineLangPopupDlg(const DlgLangTarget& dlg) const;
	// changeFindReplaceDlgLang / changePluginsAdminDlgLang /
	// changePreferenceDlgLang keep their dialog-specific halves in Sources/App
	// (the tab-title/column-name/renames need the live dialogs); the shared
	// half of each is the changeDlgLang call, and the Find/PluginsAdmin title
	// attributes are exposed here so the dialog side reads them verbatim:
	std::wstring getDlgTitleAttr(const char* dlgTagName, const char* titleAttr) const;

	bool getDoSaveOrNotStrings(std::wstring& title, std::wstring& msg) const;

	bool isRTL() const {
		return _isRTL;
	}

	bool isEditZoneRTL() const {
		return _isEditZoneRTL;
	}

	const std::string& getFileName() const {
		return _fileName;
	}

	const NppXml::Element& getNativeLang() const {
		return _nativeLang;
	}

	static constexpr int getLangEncoding() {
		return _nativeLangEncoding;
	}

	bool getMsgBoxLang(const char* msgBoxTagName, std::wstring& title, std::wstring& message) const;
	std::wstring getShortcutMapperLangStr(const char* nodeName, const wchar_t* defaultStr) const;
	std::wstring getProjectPanelLangMenuStr(const char* nodeName, int cmdID, const wchar_t* defaultStr) const;
	std::wstring getDlgLangMenuStr(const char* firstLevelNodeName, const char* secondLevelNodeName, int cmdID, const wchar_t* defaultStr) const;
	std::wstring getCmdLangStr(const std::vector<const char*>& nodeNames, int cmdID, const wchar_t* defaultStr) const;
	std::wstring getAttrNameStr(const wchar_t* defaultStr, const char* nodeL1Name, const char* nodeL2Name, const char* nodeL3Name = "name") const;
	static std::wstring getAttrNameByIdStr(const wchar_t* defaultStr, NppXml::Element targetNode, const char* nodeL1Value, const char* nodeL1Name = "id", const char* nodeL2Name = "name");
	std::string getLocalizedStrFromID(const char* strID, const std::string& defaultString) const;
	std::wstring getLocalizedStrFromID(const char* strID, const std::wstring& defaultString) const;
	// localization.cpp:343-375 — the GetMenuString(hMenu, menuPos._x,
	// MF_BYPOSITION) read is passed in as menuTitle (Tier-2); the map, the
	// "about" branch and the defaults are verbatim.
	void getMainMenuEntryName(std::wstring& dest, const std::wstring& menuTitle, const char* menuId, const wchar_t* defaultDest);

	void resetShortcutMenuNameMap() {
		_shortcutMenuEntryNameMap.clear();
	}

	// darkMessageBoxW → the installed handler (Tier-1).
	void setMessageBoxHandler(LangMessageBoxHandler handler) {
		_msgBoxHandler = std::move(handler);
	}
	int messageBox(const char* msgBoxTagName, const wchar_t* defaultMessage, const wchar_t* defaultTitle,
	               int msgBoxType, int intInfo = 0, const wchar_t* strInfo = nullptr) const;

private:
	NppXml::Element _nativeLang{};
	static constexpr int _nativeLangEncoding = 65001; // CP_UTF8 (localization.h:115) — all Notepad++ xml files should be UTF8
	bool _isRTL = false; // for Notepad++ GUI
	bool _isEditZoneRTL = false; // for Scintilla
	// The reference keeps a const char* into the tinyxml pool; the port copies
	// the attribute (the document can be reloaded while the speaker lives).
	std::string _fileName;
	std::map<std::string, std::wstring> _shortcutMenuEntryNameMap;
	LangMessageBoxHandler _msgBoxHandler;

	// Tier-4 inert: the Win32 button auto-size message (NppDarkMode's
	// WM_SETBUTTONIDEALSIZE); AppKit controls size-fit their title.
	static void resizeCheckboxRadioBtn(const DlgLangTarget& dlg, int id);
};
