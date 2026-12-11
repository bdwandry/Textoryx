// lastRecentFileList.cpp — macOS port of PowerEditor/src/lastRecentFileList.cpp
// (Notepad++ 8.991). See lastRecentFileList.h for the Tier-4 menu-plumbing
// notes; every surviving body is the reference's, verbatim minus the
// ::InsertMenu/::RemoveMenu lines.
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

#include "lastRecentFileList.h"
#include "menuCmdID.h"
#include "Parameters.h"

#include <cstring>

using namespace std;

// initMenu (lastRecentFileList.cpp:25) — the HMENU/CreatePopupMenu half is
// Tier-4 dropped (see header); the id base + submenu mode + id-pool init stay.
void LastRecentFileList::init(int idBase, bool doSubMenu)
{
	_idBase = idBase;
	_subMenuMode = doSubMenu;
	_nativeLangEncoding = NPP_CP_WIN_1252;

	for (size_t i = 0 ; i < sizeof(_idFreeArray) ; ++i)
		_idFreeArray[i] = true;
}

// switchMode (lastRecentFileList.cpp:48) — Preferences "Recent File History
// in Submenu" toggle: Windows tore the items between the File menu and a
// freshly created popup; the App rebuilds the region on next open, so the
// port only flips the mode and notifies.
void LastRecentFileList::switchMode()
{
	_subMenuMode = !_subMenuMode;
	updateMenu();
}

// updateMenu (lastRecentFileList.cpp:86) — Windows removed and re-inserted
// every recent row + the separator/command block into the live HMENU. The
// macOS in-window menu bar re-reads the NSMenu model on every open
// (dispatcher _rebuildFileMenuRecentRegion), which is the behavioural
// equivalent; here the model-change notification replaces the eager edit.
void LastRecentFileList::updateMenu()
{
	if (_menuUpdateHandler)
		_menuUpdateHandler();
}

void LastRecentFileList::add(const wchar_t *fn)
{
	if (_userMax == 0 || _locked)
		return;

	RecentItem itemToAdd(fn);

	int index = find(fn);
	if (index != -1)
	{
		//already in list, bump upwards
		remove(index);
	}

	if (_size == _userMax)
	{
		itemToAdd._id = _lrfl.back()._id;
		_lrfl.pop_back();	//remove oldest
	}
	else
	{
		itemToAdd._id = popFirstAvailableID();
		++_size;
	}
	_lrfl.push_front(itemToAdd);
	updateMenu();
}

void LastRecentFileList::remove(const wchar_t *fn)
{
	int index = find(fn);
	if (index != -1)
		remove(index);
}

void LastRecentFileList::remove(size_t index)
{
	if (_size == 0 || _locked)
		return;
	if (index < _lrfl.size())
	{
		setAvailable(_lrfl.at(index)._id);
		_lrfl.erase(_lrfl.begin() + index);
		--_size;
		updateMenu();
	}
}

void LastRecentFileList::clear()
{
	if (_size == 0)
		return;

	for (int i = (_size-1); i >= 0; i--)
	{
		setAvailable(_lrfl.at(i)._id);
		_lrfl.erase(_lrfl.begin() + i);
	}
	_size = 0;
	updateMenu();
}

wstring & LastRecentFileList::getItem(int id)
{
	int i = 0;
	for (; i < _size; ++i)
	{
		if (_lrfl.at(i)._id == id)
			break;
	}

	if (i == _size)
		i = 0;

	return _lrfl.at(i)._name;	//if not found, return first
}

wstring & LastRecentFileList::getIndex(int index)
{
	return _lrfl.at(index)._name;	//if not found, return first
}

void LastRecentFileList::setUserMaxNbLRF(int size)
{
	_userMax = size;
	if (_size > _userMax)
	{	//start popping items
		int toPop = _size-_userMax;
		while (toPop > 0)
		{
			setAvailable(_lrfl.back()._id);
			_lrfl.pop_back();
			toPop--;
			_size--;
		}

		updateMenu();
		_size = _userMax;
	}
}

void LastRecentFileList::saveLRFL()
{
	NppParameters& nppParams = NppParameters::getInstance();
	if (nppParams.writeRecentFileHistorySettings(_userMax))
	{
		for (int i = _size - 1; i >= 0; i--)	//reverse order: so loading goes in correct order
		{
			nppParams.writeHistory(_lrfl.at(i)._name.c_str());
		}
	}
}

int LastRecentFileList::find(const wchar_t *fn)
{
	for (int i = 0; i < _size; ++i)
	{
		if (wcscmp(_lrfl.at(i)._name.c_str(), fn) == 0)
		{
			return i;
		}
	}
	return -1;
}

int LastRecentFileList::popFirstAvailableID()
{
	for (int i = 0 ; i < NB_MAX_LRF_FILE ; ++i)
	{
		if (_idFreeArray[i])
		{
			_idFreeArray[i] = false;
			return i + _idBase;
		}
	}
	return 0;
}

void LastRecentFileList::setAvailable(int id)
{
	int index = id - _idBase;
	_idFreeArray[index] = true;
}
