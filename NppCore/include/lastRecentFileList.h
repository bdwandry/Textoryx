// lastRecentFileList.h — macOS port of PowerEditor/src/lastRecentFileList.h
// (Notepad++ 8.991). Data model ported 1:1; the Win32 menu plumbing is a
// documented Tier-4 replacement (see below).
//
// This file is part of Notepad++ project
// Copyright (C)2021 Don HO <don.h@free.fr>

// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// at your option any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

// ---------------------------------------------------------------------------
// Port notes (Phase 21 — docs/PLATFORM_MAPPING.md):
//   * Data model verbatim: RecentItem/recentList deque, _userMax (from
//     NppParameters::getNbMaxRecentFile), _size, _idFreeArray, _locked,
//     find/add (bump-to-front + oldest-id reuse)/remove/clear/getItem (menu-id
//     keyed, falls back to first)/getIndex/getFirstItem/setUserMaxNbLRF (pop
//     tail)/popFirstAvailableID/setAvailable/saveLRFL.
//   * Tier-4 dropped: the HMENU machinery (initMenu CreatePopupMenu,
//     updateMenu InsertMenu/RemoveMenu with BuildMenuFileName labels,
//     switchMode DestroyMenu swap, Accelerator::updateFullMenu). The in-window
//     menu bar reads the live NSMenu model on every open (Phase 18 renderer),
//     so the App layer rebuilds the File-menu recent region from this model
//     at open time — behaviourally identical to Windows' eager InsertMenu,
//     and the labels/separators are built App-side (BuildMenuFileName lives
//     there too). updateMenu()/switchMode() survive as model-change
//     notifications via setMenuUpdateHandler().
//   * _nativeLangEncoding (set-only in the reference — dead value) kept for
//     fidelity; localization Phase 61 may consume it.
// ---------------------------------------------------------------------------

#pragma once

#include <Parameters.h>
#include <NppConstants.h>

#include <deque>
#include <functional>

struct RecentItem {
	int _id = 0;
	std::wstring _name;
	explicit RecentItem(const wchar_t* name) : _name(name) {}
};

typedef std::deque<RecentItem> recentList;

class LastRecentFileList
{
public:
	LastRecentFileList() {
		_userMax = (NppParameters::getInstance()).getNbMaxRecentFile();
	}

	// initMenu(hMenu, idBase, posBase, accelerator, doSubMenu) — the menu
	// handle/position/accelerator args are the Tier-4-dropped half: the App
	// inserts the recent block at the rc's IDM_FILEMENU_EXISTCMDPOSITION when
	// it rebuilds the File menu. idBase == IDM_FILEMENU_LASTONE + 1.
	void init(int idBase, bool doSubMenu);
	void switchMode();
	void updateMenu();

	// App-side sink for model changes (Windows: updateMenu re-synced the
	// HMENU in place; here it invalidates nothing — the menu rebuilds itself
	// on open — but subscribers (tests, future panels) can react).
	void setMenuUpdateHandler(std::function<void()> handler) { _menuUpdateHandler = std::move(handler); }

	void add(const wchar_t *fn);
	void remove(const wchar_t *fn);
	void remove(size_t index);
	void clear();

	int getSize() {
		return _size;
	}

	static int getMaxNbLRF() {
		return NB_MAX_LRF_FILE;
	}

	int getUserMaxNbLRF() const {
		return _userMax;
	}

	std::wstring & getItem(int id);	//use menu id
	std::wstring & getIndex(int index);	//use menu index

	// Port seam: updateMenu read _lrfl.at(i)._id directly while rebuilding
	// the HMENU rows; the App-side menu rebuild takes the row's menu id here.
	int getId(int index) const {
		return _lrfl.at(index)._id;
	}

	std::wstring getFirstItem() const {
		if (_lrfl.size() == 0)
			return L"";
		return _lrfl.front()._name;
	}

	void setUserMaxNbLRF(int size);

	void saveLRFL();

	void setLock(bool lock) {
		_locked = lock;
	}

	void setLangEncoding(int nativeLangEncoding) {
		_nativeLangEncoding = nativeLangEncoding;
	}

	bool isSubMenuMode() const {
		return _subMenuMode;
	}

private:
	recentList _lrfl;
	int _userMax = 0;
	int _size = 0;
	int _nativeLangEncoding = -1;

	// For the menu (Tier-4: HMENU/posBase/Accelerator dropped — see header)
	int _idBase = -1;
	bool _subMenuMode = false;
	bool _idFreeArray[NB_MAX_LRF_FILE] = {false};
	bool _locked = false;
	std::function<void()> _menuUpdateHandler;

	int find(const wchar_t *fn);
	int popFirstAvailableID();
	void setAvailable(int id);
};
