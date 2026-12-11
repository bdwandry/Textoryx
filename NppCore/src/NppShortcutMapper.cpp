// NppShortcutMapper.cpp — see NppShortcutMapper.h.
//
// Every function below is the reference's, with the BabyGrid control replaced by
// the row matrix the App's NSTableView renders and the dialog's controls
// replaced by the model's own state. The decision logic — the filter's word
// matching, the conflict scan order, the "don't catch oneself" rule, the
// per-tab view memory, which buttons are enabled in which tab, and the exact
// model edits behind Clear/Modify/Delete — is copied line for line, including
// the reference's quirks (noted where they are not obvious).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#include "NppShortcutMapper.h"

#include "NppCommon.h"			// stringToLower, string2wstring, stringSplit
#include "Parameters.h"			// NppParameters::getInstance() + the five lists

using namespace std;

namespace {
	// NativeLangSpeaker::getShortcutMapperLangStr, through the host (null host =
	// the shipped English defaults, which is what the reference answers with
	// before a language file is loaded).
	wstring localize(NppShortcutMapperHost* host, const wchar_t* key, const wchar_t* defaultValue)
	{
		return host ? host->localize(key, defaultValue) : wstring(defaultValue);
	}
}

// ShortcutMapper.cpp:39-42 (Window::init + _currentState) + the dialog's two
// other setup steps that are pure data: the tab labels (initTabs, :42-57) and
// the two stock conflict strings (initBabyGrid, :216-219). The grid's colour and
// font setup (:110-214) is the App's rendering, and the per-tab view vectors are
// the reference's `resize(5, 1)` from initBabyGrid (:158-159).
void NppShortcutMapper::init(NppShortcutMapperHost* host, GridState initState)
{
	_host = host;
	_currentState = initState;

	_lastHomeRow.resize(nbTab, 1);
	_lastCursorRow.resize(nbTab, 1);
	_homeRow = 1;
	_cursorRow = 1;

	for (size_t i = 0; i < nbTab; ++i)
		_tabNames[i] = getTabString(i);

	_conflictInfoOk = localize(_host, L"ConflictInfoOk", L"No shortcut conflicts for this item.");
	_conflictInfoEditing = localize(_host, L"ConflictInfoEditing", L"No conflicts . . .");
}

// ShortcutMapper.cpp:85-108 — verbatim (the native-lang keys and their English
// defaults included; note the `default:` case is tab 0, "Main menu").
wstring NppShortcutMapper::getTabString(size_t i) const
{
	if (i >= nbTab)
		return L"";

	switch (i)
	{
		case 1:
			return localize(_host, L"MacrosTab", L"Macros");

		case 2:
			return localize(_host, L"RunCommandsTab", L"Run commands");

		case 3:
			return localize(_host, L"PluginCommandsTab", L"Plugin commands");

		case 4:
			return localize(_host, L"ScintillaCommandsTab", L"Scintilla commands");

		default: //0
			return localize(_host, L"MainMenuTab", L"Main menu");
	}
}

// ShortcutMapper.cpp:222-229 (getTextFromCombo) + :365-377 (the split) —
// verbatim: lowercase the whole field, split on " ", drop the empty words.
bool NppShortcutMapper::isFilterValid(const Shortcut& sc)
{
	// all words in _shortcutFilter must be in the name or keycombo
	// For example, the shortcut with name "foo bar baz" and keycombo "Ctrl+A"
	// would be matched by the filter "foo ctrl" and the filter "bar +a"
	// but *not* by the filter "foo shift" or the filter "quz +a"
	size_t filterSize = _shortcutFilter.size();
	if (filterSize == 0)
		return true;

	wstring shortcut_name = stringToLower(string2wstring(sc.getName()));
	wstring shortcut_value = stringToLower(string2wstring(sc.toString()));

	for (size_t i = 0; i < filterSize; ++i)
	{
		wstring filterWord = _shortcutFilter.at(i);
		// every word must be matched by keycombo or name
		if (shortcut_name.find(filterWord) == std::string::npos &&
			shortcut_value.find(filterWord) == std::string::npos)
			return false;
	}
	return true;
}

// ShortcutMapper.cpp:255-279 — verbatim (the plugin name is the third thing a
// word may match).
bool NppShortcutMapper::isFilterValid(PluginCmdShortcut sc)
{
	// all words in _shortcutFilter must be in the name or the keycombo or the plugin name
	// For example, the shortcut with name "foo bar baz" and keycombo "Ctrl+A" and plugin "BlahLint"
	// would be matched by the filter "foo ctrl" and the filter "bar +a blah"
	// but *not* by the filter "baz shift" or the filter "lint quz" 
	size_t filterSize = _shortcutFilter.size();
	if (filterSize == 0)
		return true;

	wstring shortcut_name = stringToLower(string2wstring(sc.getName()));
	wstring shortcut_value = stringToLower(string2wstring(sc.toString()));
	wstring module_name = stringToLower(string2wstring(sc.getModuleName()));

	for (size_t i = 0; i < filterSize; ++i)
	{
		wstring filterWord = _shortcutFilter.at(i);
		// every word must be matched by keycombo or name or plugin name
		if (shortcut_name.find(filterWord) == std::string::npos &&
			shortcut_value.find(filterWord) == std::string::npos &&
			module_name.find(filterWord) == std::string::npos)
			return false;
	}
	return true;
}

// ShortcutMapper.cpp:281-303 — verbatim. ScintillaKeyMap::toString() is every
// combination joined by " / ", so a word may match any of them ("bar alt or").
bool NppShortcutMapper::isFilterValid(ScintillaKeyMap sc)
{
	// all words in _shortcutFilter must be in the name or the list of keycombos
	// For example, the shortcut with name "foo bar baz" and keycombo "Ctrl+A or Alt+G"
	// would be matched by the filter "foo ctrl" and the filter "bar alt or"
	// but *not* by the filter "foo shift" or the filter "quz +a"
	size_t filterSize = _shortcutFilter.size();
	if (filterSize == 0)
		return true;

	wstring shortcut_name = stringToLower(string2wstring(sc.getName()));
	wstring shortcut_value = stringToLower(string2wstring(sc.toString()));

	for (size_t i = 0; i < filterSize; ++i)
	{
		wstring filterWord = _shortcutFilter.at(i);
		// every word must be matched by keycombo or name
		if (shortcut_name.find(filterWord) == std::string::npos &&
			shortcut_value.find(filterWord) == std::string::npos)
			return false;
	}
	return true;
}

// fillOutBabyGrid (ShortcutMapper.cpp:305-545) — verbatim, with the grid writes
// replaced by the row matrix.
void NppShortcutMapper::fillOutGrid()
{
	NppParameters& nppParam = NppParameters::getInstance();

	_rows.clear();
	_rowConflict.clear();
	_shortcutIndex.clear();

	// The title row: BabyGrid's column 0 is the row-number gutter, which the
	// control draws itself and ShortcutMapper never writes (:317-318 write
	// cells (0,1) and (0,2) only).
	_header = vector<wstring>{ L"", localize(_host, L"ColumnName", L"Name"),
	                           localize(_host, L"ColumnShortcut", L"Shortcut") };

	size_t nbItems = 0;

	switch (_currentState)
	{
		case STATE_MENU:
		{
			nbItems = nppParam.getUserShortcuts().size();
			_columnCount = 3;
			_header.push_back(localize(_host, L"ColumnCategory", L"Category"));
		}
		break;

		case STATE_MACRO:
		{
			nbItems = nppParam.getMacroList().size();
			_columnCount = 2;
		}
		break;

		case STATE_USER:
		{
			nbItems = nppParam.getUserCommandList().size();
			_columnCount = 2;
		}
		break;

		case STATE_PLUGIN:
		{
			nbItems = nppParam.getPluginCommandList().size();
			_columnCount = 3;
			_header.push_back(localize(_host, L"ColumnPlugin", L"Plugin"));
		}
		break;

		case STATE_SCINTILLA:
		{
			nbItems = nppParam.getScintillaKeyList().size();
			_columnCount = 2;
		}
		break;
	}
	_nbItems = nbItems;

	// make _shortcutFilter a list of the words in IDC_BABYGRID_FILTER (:365-377)
	const wstring shortcutFilterStr = stringToLower(_filterText);
	const wstring whitespace(L" ");
	std::vector<wstring> shortcutFilterWithEmpties;
	stringSplit(shortcutFilterStr, whitespace, shortcutFilterWithEmpties);
	// now add only the non-empty strings in the split list to _shortcutFilter
	_shortcutFilter = std::vector<wstring>();
	for (size_t i = 0; i < shortcutFilterWithEmpties.size(); ++i)
	{
		wstring filterWord = shortcutFilterWithEmpties.at(i);
		if (!filterWord.empty())
			_shortcutFilter.push_back(filterWord);
	}

	switch (_currentState)
	{
		case STATE_MENU:
		{
			vector<CommandShortcut> & cshortcuts = nppParam.getUserShortcuts();
			for (size_t i = 0; i < nbItems; ++i)
			{
				if (isFilterValid(cshortcuts[i]))
				{
					const bool isMarker = findKeyConflicts(nullptr, cshortcuts[i].getKeyCombo(), i);

					// The category column is written unconditionally (no
					// isEnabled() guard, unlike the shortcut cell).
					vector<wstring> row(4);
					row[0] = L"";
					row[1] = string2wstring(cshortcuts[i].getName());
					if (cshortcuts[i].isEnabled()) //avoid empty strings for better performance
						row[2] = string2wstring(cshortcuts[i].toString());
					row[3] = cshortcuts[i].getCategory();

					_rows.push_back(row);
					_rowConflict.push_back(isMarker);
					_shortcutIndex.push_back(i);
				}
			}
			_modifyEnabled = true;
			_clearEnabled = true;
			_deleteEnabled = false;
		}
		break;

		case STATE_MACRO:
		{
			vector<MacroShortcut> & cshortcuts = nppParam.getMacroList();
			for (size_t i = 0; i < nbItems; ++i)
			{
				if (isFilterValid(cshortcuts[i]))
				{
					const bool isMarker = findKeyConflicts(nullptr, cshortcuts[i].getKeyCombo(), i);

					vector<wstring> row(3);
					row[0] = L"";
					row[1] = string2wstring(cshortcuts[i].getName());
					if (cshortcuts[i].isEnabled()) //avoid empty strings for better performance
						row[2] = string2wstring(cshortcuts[i].toString());

					_rows.push_back(row);
					_rowConflict.push_back(isMarker);
					_shortcutIndex.push_back(i);
				}
			}
			const bool shouldBeEnabled = nbItems > 0;
			_modifyEnabled = shouldBeEnabled;
			_clearEnabled = shouldBeEnabled;
			_deleteEnabled = shouldBeEnabled;
		}
		break;

		case STATE_USER:
		{
			vector<UserCommand> & cshortcuts = nppParam.getUserCommandList();
			for (size_t i = 0; i < nbItems; ++i)
			{
				if (isFilterValid(cshortcuts[i]))
				{
					const bool isMarker = findKeyConflicts(nullptr, cshortcuts[i].getKeyCombo(), i);

					vector<wstring> row(3);
					row[0] = L"";
					row[1] = string2wstring(cshortcuts[i].getName());
					if (cshortcuts[i].isEnabled()) //avoid empty strings for better performance
						row[2] = string2wstring(cshortcuts[i].toString());

					_rows.push_back(row);
					_rowConflict.push_back(isMarker);
					_shortcutIndex.push_back(i);
				}
			}
			const bool shouldBeEnabled = nbItems > 0;
			_modifyEnabled = shouldBeEnabled;
			_clearEnabled = shouldBeEnabled;
			_deleteEnabled = shouldBeEnabled;
		}
		break;

		case STATE_PLUGIN:
		{
			vector<PluginCmdShortcut> & cshortcuts = nppParam.getPluginCommandList();
			for (size_t i = 0; i < nbItems; ++i)
			{
				if (isFilterValid(cshortcuts[i]))
				{
					const bool isMarker = findKeyConflicts(nullptr, cshortcuts[i].getKeyCombo(), i);

					vector<wstring> row(4);
					row[0] = L"";
					row[1] = string2wstring(cshortcuts[i].getName());
					if (cshortcuts[i].isEnabled()) //avoid empty strings for better performance
						row[2] = string2wstring(cshortcuts[i].toString());
					row[3] = string2wstring(cshortcuts[i].getModuleName());

					_rows.push_back(row);
					_rowConflict.push_back(isMarker);
					_shortcutIndex.push_back(i);
				}
			}
			const bool shouldBeEnabled = nbItems > 0;
			_modifyEnabled = shouldBeEnabled;
			_clearEnabled = shouldBeEnabled;
			_deleteEnabled = false;
		}
		break;

		case STATE_SCINTILLA:
		{
			vector<ScintillaKeyMap> & cshortcuts = nppParam.getScintillaKeyList();
			for (size_t i = 0; i < nbItems; ++i)
			{
				if (isFilterValid(cshortcuts[i]))
				{
					bool isMarker = false;
					if (cshortcuts[i].isEnabled())
					{
						size_t sciCombos = cshortcuts[i].getSize();
						for (size_t sciIndex = 0; sciIndex < sciCombos; ++sciIndex)
						{
							if (findKeyConflicts(nullptr, cshortcuts[i].getKeyComboByIndex(sciIndex), i))
							{
								isMarker = true;
								break;
							}
						}
					}

					vector<wstring> row(3);
					row[0] = L"";
					row[1] = string2wstring(cshortcuts[i].getName());
					if (cshortcuts[i].isEnabled()) //avoid empty strings for better performance
						row[2] = string2wstring(cshortcuts[i].toString());

					_rows.push_back(row);
					_rowConflict.push_back(isMarker);
					_shortcutIndex.push_back(i);
				}
			}
			_modifyEnabled = true;
			_clearEnabled = false;
			_deleteEnabled = false;
		}
		break;
	}

	// :539-542 — with nothing to list the info field is cleared; the "restore the
	// last view" half of that branch is the App's (it reads lastHomeRow/
	// lastCursorRow for the current tab).
	if (nbItems == 0)
		_infoText.clear();
}

// BGN_ROWCHANGED (ShortcutMapper.cpp:1328-1387) — verbatim.
void NppShortcutMapper::selectedRowChanged(int row)
{
	// `_babygrid.getNumberRows() < 1` in the reference; the port also refuses a
	// row the matrix does not have, which the reference can never be handed
	// (BabyGrid only reports a row it drew).
	if (row < 1 || static_cast<size_t>(row - 1) >= _shortcutIndex.size())
		return;

	NppParameters& nppParam = NppParameters::getInstance();
	const size_t currentIndex = static_cast<size_t>(row) - 1;

	// In case of using filter will make the filtered items change index, so here we get its real index (reference comment)
	size_t realIndexOfSelectedItem = _shortcutIndex[currentIndex];

	wstring conflictInfo;

	switch (_currentState)
	{
		case STATE_MENU:
		{
			vector<CommandShortcut> & vShortcuts = nppParam.getUserShortcuts();
			findKeyConflicts(&conflictInfo, vShortcuts[realIndexOfSelectedItem].getKeyCombo(), realIndexOfSelectedItem);
		}
		break;

		case STATE_MACRO:
		{
			vector<MacroShortcut> & vShortcuts = nppParam.getMacroList();
			findKeyConflicts(&conflictInfo, vShortcuts[realIndexOfSelectedItem].getKeyCombo(), realIndexOfSelectedItem);
		}
		break;

		case STATE_USER:
		{
			vector<UserCommand> & vShortcuts = nppParam.getUserCommandList();
			findKeyConflicts(&conflictInfo, vShortcuts[realIndexOfSelectedItem].getKeyCombo(), realIndexOfSelectedItem);
		}
		break;

		case STATE_PLUGIN:
		{
			vector<PluginCmdShortcut> & vShortcuts = nppParam.getPluginCommandList();
			findKeyConflicts(&conflictInfo, vShortcuts[realIndexOfSelectedItem].getKeyCombo(), realIndexOfSelectedItem);
		}
		break;

		case STATE_SCINTILLA:
		{
			vector<ScintillaKeyMap> & vShortcuts = nppParam.getScintillaKeyList();
			size_t sciCombos = vShortcuts[realIndexOfSelectedItem].getSize();
			for (size_t sciIndex = 0; sciIndex < sciCombos; ++sciIndex)
				findKeyConflicts(&conflictInfo, vShortcuts[realIndexOfSelectedItem].getKeyComboByIndex(sciIndex), realIndexOfSelectedItem);
		}
		break;
	}

	if (conflictInfo.empty())
		_infoText = _conflictInfoOk;
	else
		_infoText = conflictInfo;
}

// NPPM_INTERNAL_FINDKEYCONFLICTS as this dialog handles it
// (ShortcutMapper.cpp:766-785) — the "Shortcut" popup's live probe: it tests the
// combo the user is about to accept and shows the clash in the info field.
bool NppShortcutMapper::findKeyConflictsForCombo(const KeyCombo& combo, int row)
{
	// The reference indexes _shortcutIndex unconditionally: the probe only ever
	// runs while the dialog has a selected row.
	if (row < 1 || static_cast<size_t>(row - 1) >= _shortcutIndex.size())
		return false;

	wstring conflictInfo;

	// In case of using filter will make the filtered items change index, so here we get its real index (reference comment)
	size_t realIndexOfSelectedItem = _shortcutIndex[static_cast<size_t>(row) - 1];

	const bool isConflict = findKeyConflicts(&conflictInfo, combo, realIndexOfSelectedItem);

	_infoText = isConflict ? conflictInfo : _conflictInfoEditing;

	return isConflict;
}

// IDM_BABYGRID_CLEAR (ShortcutMapper.cpp:822-943) — verbatim per tab. The
// reference's `CommandShortcut csc = shortcuts[i]; csc.clear();
// shortcuts[i] = csc;` round-trip is kept: the write-back goes through the
// implicit copy-assignment, which is what leaves the row's id, _nth and names
// alone while the base's assignment applies its "no empty names" rule to a name
// the copy already has.
bool NppShortcutMapper::clearSelectedRow(int row)
{
	if (row < 1 || static_cast<size_t>(row - 1) >= _shortcutIndex.size())
		return false;

	NppParameters& nppParam = NppParameters::getInstance();
	size_t shortcutIndex = _shortcutIndex[static_cast<size_t>(row) - 1];
	bool isModified = false;

	switch (_currentState)
	{
		case STATE_MENU:
		{
			//Get CommandShortcut corresponding to row
			vector<CommandShortcut> & shortcuts = nppParam.getUserShortcuts();
			CommandShortcut csc = shortcuts[shortcutIndex];
			csc.clear();
			shortcuts[shortcutIndex] = csc;
			//shortcut was altered
			nppParam.addUserModifiedIndex(shortcutIndex);

			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;
			fillOutGrid();

			isModified = true;

			//Notify current Accelerator class to update everything
			if (_host)
				_host->updateShortcuts();
			nppParam.setShortcutDirty();
		}
		break;

		case STATE_MACRO:
		{
			//Get MacroShortcut corresponding to row
			vector<MacroShortcut> & shortcuts = nppParam.getMacroList();
			MacroShortcut msc = shortcuts[shortcutIndex];
			msc.clear();
			shortcuts[shortcutIndex] = msc;
			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;
			fillOutGrid();

			isModified = true;

			//Notify current Accelerator class to update everything
			if (_host)
				_host->updateShortcuts();
			nppParam.setShortcutDirty();
		}
		break;

		case STATE_USER:
		{
			//Get UserCommand corresponding to row
			vector<UserCommand> & shortcuts = nppParam.getUserCommandList();
			UserCommand ucmd = shortcuts[shortcutIndex];
			ucmd.clear();

			//shortcut was altered
			shortcuts[shortcutIndex] = ucmd;

			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;
			fillOutGrid();

			isModified = true;

			//Notify current Accelerator class to update everything
			if (_host)
				_host->updateShortcuts();
			nppParam.setShortcutDirty();
		}
		break;

		case STATE_PLUGIN:
		{
			//Get PluginCmdShortcut corresponding to row
			vector<PluginCmdShortcut> & shortcuts = nppParam.getPluginCommandList();
			PluginCmdShortcut pcsc = shortcuts[shortcutIndex];
			pcsc.clear();
			//shortcut was altered
			nppParam.addPluginModifiedIndex(shortcutIndex);
			shortcuts[shortcutIndex] = pcsc;

			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;
			fillOutGrid();

			isModified = true;

			//Notify current Accelerator class to update everything
			if (_host)
			{
				_host->updateShortcuts();

				// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED with a cleared ShortcutKey
				// (:919-926) — the plugin is told its command has no key now.
				_host->pluginShortcutModified(pcsc.getID(), false, false, false, '\0');
			}
			nppParam.setShortcutDirty();
		}
		break;

		case STATE_SCINTILLA:
		{
			// Do nothing
		}
		break;

	}

	// The reference re-posts BGN_ROWCHANGED when nothing changed, so the info
	// field is recomputed for the still-selected row (:939-940).
	if (!isModified)
		selectedRowChanged(row);

	return isModified;
}

// The tails of IDM_BABYGRID_MODIFY (ShortcutMapper.cpp:945-1101). The App has
// run the popup on a copy and only calls in here when the popup returned OK and
// the copy differs from the row — the reference's `doDialog() != -1 &&
// prevcsc != csc`.

bool NppShortcutMapper::applyModifiedCommandShortcut(size_t realIndex, const CommandShortcut& edited)
{
	NppParameters& nppParam = NppParameters::getInstance();

	//Get CommandShortcut corresponding to row
	vector<CommandShortcut> & shortcuts = nppParam.getUserShortcuts();

	//shortcut was altered
	nppParam.addUserModifiedIndex(realIndex);
	shortcuts[realIndex] = edited;

	//save the current view
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	fillOutGrid();

	//Notify current Accelerator class to update everything
	if (_host)
		_host->updateShortcuts();
	nppParam.setShortcutDirty();

	return true;
}

bool NppShortcutMapper::applyModifiedMacroShortcut(size_t realIndex, const MacroShortcut& edited)
{
	NppParameters& nppParam = NppParameters::getInstance();

	//Get MacroShortcut corresponding to row
	vector<MacroShortcut> & shortcuts = nppParam.getMacroList();

	// Note: no addUserModifiedIndex here — macros are saved in full, so the
	// reference does not track their modified rows (:983-1005).
	shortcuts[realIndex] = edited;

	//save the current view
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	fillOutGrid();

	//Notify current Accelerator class to update everything
	if (_host)
		_host->updateShortcuts();
	nppParam.setShortcutDirty();

	return true;
}

bool NppShortcutMapper::applyModifiedUserCommand(size_t realIndex, const UserCommand& edited)
{
	NppParameters& nppParam = NppParameters::getInstance();

	//Get UserCommand corresponding to row
	vector<UserCommand> & shortcuts = nppParam.getUserCommandList();

	//shortcut was altered
	shortcuts[realIndex] = edited;

	//save the current view
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	fillOutGrid();

	//Notify current Accelerator class to update everything
	if (_host)
		_host->updateShortcuts();
	nppParam.setShortcutDirty();

	return true;
}

bool NppShortcutMapper::applyModifiedPluginCmdShortcut(size_t realIndex, const PluginCmdShortcut& edited)
{
	NppParameters& nppParam = NppParameters::getInstance();

	//Get PluginCmdShortcut corresponding to row
	vector<PluginCmdShortcut> & shortcuts = nppParam.getPluginCommandList();

	//shortcut was altered
	nppParam.addPluginModifiedIndex(realIndex);
	shortcuts[realIndex] = edited;

	//save the current view
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	fillOutGrid();

	//Notify current Accelerator class to update everything
	if (_host)
	{
		_host->updateShortcuts();

		// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED with the new combo (:1056-1063).
		const KeyCombo& kc = edited.getKeyCombo();
		_host->pluginShortcutModified(edited.getID(), kc._isAlt, kc._isCtrl, kc._isShift,
		                              static_cast<char>(kc._key));
	}
	nppParam.setShortcutDirty();

	return true;
}

bool NppShortcutMapper::applyModifiedScintillaKeyMap(size_t realIndex, const ScintillaKeyMap& edited)
{
	NppParameters& nppParam = NppParameters::getInstance();

	//Get ScintillaKeyMap corresponding to row
	vector<ScintillaKeyMap> & shortcuts = nppParam.getScintillaKeyList();

	//shortcut was altered
	nppParam.addScintillaModifiedIndex(static_cast<int>(realIndex));
	shortcuts[realIndex] = edited;

	//save the current view
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	fillOutGrid();
	// _babygrid.updateView() (:1085) — the App reloads its table.

	//Notify current Accelerator class to update key
	if (_host)
		_host->updateScintillaKeys();
	nppParam.setShortcutDirty();

	return true;
}

// IDM_BABYGRID_DELETE (ShortcutMapper.cpp:1103-1245) — verbatim.
void NppShortcutMapper::deleteSelectedRow(int row)
{
	if (row < 1 || static_cast<size_t>(row - 1) >= _shortcutIndex.size())
		return;

	NppParameters& nppParam = NppParameters::getInstance();
	if (!(_host && _host->confirmDelete()))
		return;

	const int selectedRow = row;
	size_t shortcutIndex = _shortcutIndex[static_cast<size_t>(selectedRow) - 1];

	switch (_currentState)
	{
		case STATE_MENU:
		case STATE_PLUGIN:
		case STATE_SCINTILLA:
		{
			// The reference's `return FALSE`: nothing happens (and the buttons
			// are disabled for these three tabs anyway).
			return;
		}

		case STATE_MACRO:
		{
			vector<MacroShortcut> & theMacros = nppParam.getMacroList();
			theMacros.erase(theMacros.begin() + shortcutIndex);

			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;

			const size_t numberRows = _rows.size();
			if (_lastHomeRow[_currentState] == numberRows)
				--_lastHomeRow[_currentState];
			if (_lastCursorRow[_currentState] == numberRows)
				--_lastCursorRow[_currentState];

			fillOutGrid();

			// clear all menu (macroMenu.clearMenu()) — Tier-2: that call is the
			// HMENU-side half of DynamicMenu (Parameters.cpp:963-974, a DeleteMenu
			// loop over the reference's own menu handle); the port's Macro menu is
			// rebuilt from the model on every open, so clearing the model region
			// below is the whole operation.
			DynamicMenu& macroMenu = nppParam.getMacroMenuItems();

			// Erase the menu item
			macroMenu.erase(shortcutIndex);

			size_t nbElem = theMacros.size();
			for (size_t i = shortcutIndex; i < nbElem; ++i)	//lower the IDs of the remaining items so there are no gaps (reference comment)
			{
				MacroShortcut ms = theMacros[i];
				ms.setID(ms.getID() - 1);	//shift all IDs (reference comment)
				theMacros[i] = ms;

				// Adjust menu items
				MenuItemUnit& miu = macroMenu.getItemFromIndex(i);
				miu._cmdID -= 1;	//shift all IDs (reference comment)
			}
			// create from scratch according the new menu items structure
			// (macroMenu.createMenu()) — the model is the port's createMenu input;
			// the App's Macro menu rebuild reads it.

			// The nbElem == 0 tail (:1172-1179) removes "Modify Shortcut/Delete
			// Macro..." and the two separators from the HMENU. Phase 44 recorded
			// that the reference never has that item in the Macro menu (its
			// MF_BYCOMMAND insert fails), so the first RemoveMenu fails too; the
			// two by-position removes take the region's tail separators, which is
			// what the port's model-driven rebuild produces for an empty region.
		}
		break;

		case STATE_USER:
		{
			vector<UserCommand> & theUserCmds = nppParam.getUserCommandList();
			theUserCmds.erase(theUserCmds.begin() + shortcutIndex);

			//save the current view
			_lastHomeRow[_currentState] = _homeRow;
			_lastCursorRow[_currentState] = _cursorRow;

			const size_t numberRows = _rows.size();
			if (_lastHomeRow[_currentState] == numberRows)
				--_lastHomeRow[_currentState];
			if (_lastCursorRow[_currentState] == numberRows)
				--_lastCursorRow[_currentState];

			fillOutGrid();

			DynamicMenu& runMenu = nppParam.getRunMenuItems();

			// Erase the menu item
			runMenu.erase(shortcutIndex);

			// preparing to remove from menu (reference comment)

			size_t nbElem = theUserCmds.size();
			for (size_t i = shortcutIndex; i < nbElem; ++i)	//lower the IDs of the remaining items so there are no gaps (reference comment)
			{
				UserCommand uc = theUserCmds[i];
				uc.setID(uc.getID() - 1);	//shift all IDs (reference comment)
				theUserCmds[i] = uc;

				// Adjust menu items
				MenuItemUnit& miu = runMenu.getItemFromIndex(i);
				miu._cmdID -= 1;	//shift all IDs (reference comment)
			}

			// The Run menu's own region is Phase 57; the model it will read is
			// kept consistent here.
		}
		break;
	}

	// updateShortcuts() will update all menu item - the menu items will be shifted (reference comment)
	if (_host)
		_host->updateShortcuts();
	nppParam.setShortcutDirty();
}

// TCN_SELCHANGE (ShortcutMapper.cpp:729-761) — verbatim.
void NppShortcutMapper::selectTab(GridState newState)
{
	//save the current view (reference comment)
	_lastHomeRow[_currentState] = _homeRow;
	_lastCursorRow[_currentState] = _cursorRow;
	_currentState = newState;
	fillOutGrid();
}

// findKeyConflicts (ShortcutMapper.cpp:1422-1615) — verbatim: the scan order is
// the tab order starting at Main menu, a key-less combo can never conflict, the
// row under test is skipped only when both its index and the current tab match
// (so a filtered view still reports the row against itself correctly), and the
// out-of-parameter is the "list every clash" mode the info field shows — in
// probe mode (nullptr) it returns on the first clash.
bool NppShortcutMapper::findKeyConflicts(wstring* const keyConflictLocation,
                                         const KeyCombo & itemKeyComboToTest, const size_t & itemIndexToTest) const
{
	if (itemKeyComboToTest._key == 0) //no key assignment
		return false;

	bool retIsConflict = false; //returns true when a conflict is found
	NppParameters& nppParam = NppParameters::getInstance();

	for (size_t gridState = STATE_MENU; gridState <= STATE_SCINTILLA; ++gridState)
	{
		switch (gridState)
		{
			case STATE_MENU:
			{
				vector<CommandShortcut> & vShortcuts = nppParam.getUserShortcuts();
				size_t nbItems = vShortcuts.size();
				for (size_t itemIndex = 0; itemIndex < nbItems; ++itemIndex)
				{
					if (!vShortcuts[itemIndex].isEnabled()) //no key assignment
						continue;

					if ((itemIndex == itemIndexToTest) && (gridState == static_cast<size_t>(_currentState))) //don't catch oneself (reference comment)
						continue;

					if (isConflict(vShortcuts[itemIndex].getKeyCombo(), itemKeyComboToTest))
					{
						retIsConflict = true;
						if (keyConflictLocation == nullptr)
							return retIsConflict;
						else
						{
							if (!keyConflictLocation->empty())
								*keyConflictLocation += L"\r\n";
							*keyConflictLocation += _tabNames[gridState];
							*keyConflictLocation += L"  |  ";
							*keyConflictLocation += std::to_wstring(itemIndex + 1);
							*keyConflictLocation += L"   ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].getName());
							*keyConflictLocation += L"  ( ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].toString());
							*keyConflictLocation += L" )";
						}
					}
				}
				break;
			} //case STATE_MENU
			case STATE_MACRO:
			{
				vector<MacroShortcut> & vShortcuts = nppParam.getMacroList();
				size_t nbItems = vShortcuts.size();
				for (size_t itemIndex = 0; itemIndex < nbItems; ++itemIndex)
				{
					if (!vShortcuts[itemIndex].isEnabled()) //no key assignment
						continue;

					if ((itemIndex == itemIndexToTest) && (gridState == static_cast<size_t>(_currentState))) //don't catch oneself
						continue;

					if (isConflict(vShortcuts[itemIndex].getKeyCombo(), itemKeyComboToTest))
					{
						retIsConflict = true;
						if (keyConflictLocation == nullptr)
							return retIsConflict;
						else
						{
							if (!keyConflictLocation->empty())
								*keyConflictLocation += L"\r\n";
							*keyConflictLocation += _tabNames[gridState];
							*keyConflictLocation += L"  |  ";
							*keyConflictLocation += std::to_wstring(itemIndex + 1);
							*keyConflictLocation += L"   ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].getName());
							*keyConflictLocation += L"  ( ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].toString());
							*keyConflictLocation += L" )";
						}
					}
				}
				break;
			} //case STATE_MACRO
			case STATE_USER:
			{
				vector<UserCommand> & vShortcuts = nppParam.getUserCommandList();
				size_t nbItems = vShortcuts.size();
				for (size_t itemIndex = 0; itemIndex < nbItems; ++itemIndex)
				{
					if (!vShortcuts[itemIndex].isEnabled()) //no key assignment
						continue;

					if ((itemIndex == itemIndexToTest) && (gridState == static_cast<size_t>(_currentState))) //don't catch oneself
						continue;

					if (isConflict(vShortcuts[itemIndex].getKeyCombo(), itemKeyComboToTest))
					{
						retIsConflict = true;
						if (keyConflictLocation == nullptr)
							return retIsConflict;
						else
						{
							if (!keyConflictLocation->empty())
								*keyConflictLocation += L"\r\n";
							*keyConflictLocation += _tabNames[gridState];
							*keyConflictLocation += L"  |  ";
							*keyConflictLocation += std::to_wstring(itemIndex + 1);
							*keyConflictLocation += L"   ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].getName());
							*keyConflictLocation += L"  ( ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].toString());
							*keyConflictLocation += L" )";
						}
					}
				}
				break;
			} //case STATE_USER
			case STATE_PLUGIN:
			{
				vector<PluginCmdShortcut> & vShortcuts = nppParam.getPluginCommandList();
				size_t nbItems = vShortcuts.size();
				for (size_t itemIndex = 0; itemIndex < nbItems; ++itemIndex)
				{
					if (!vShortcuts[itemIndex].isEnabled()) //no key assignment
						continue;

					if ((itemIndex == itemIndexToTest) && (gridState == static_cast<size_t>(_currentState))) //don't catch oneself
						continue;

					if (isConflict(vShortcuts[itemIndex].getKeyCombo(), itemKeyComboToTest))
					{
						retIsConflict = true;
						if (keyConflictLocation == nullptr)
							return retIsConflict;
						else
						{
							if (!keyConflictLocation->empty())
								*keyConflictLocation += L"\r\n";
							*keyConflictLocation += _tabNames[gridState];
							*keyConflictLocation += L"  |  ";
							*keyConflictLocation += std::to_wstring(itemIndex + 1);
							*keyConflictLocation += L"   ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].getName());
							*keyConflictLocation += L"  ( ";
							*keyConflictLocation += string2wstring(vShortcuts[itemIndex].toString());
							*keyConflictLocation += L" )";
						}
					}
				}
				break;
			} //case STATE_PLUGIN
			case STATE_SCINTILLA:
			{
				vector<ScintillaKeyMap> & vShortcuts = nppParam.getScintillaKeyList();
				size_t nbItems = vShortcuts.size();
				for (size_t itemIndex = 0; itemIndex < nbItems; ++itemIndex)
				{
					if (!vShortcuts[itemIndex].isEnabled()) //no key assignment
						continue;

					if ((itemIndex == itemIndexToTest) && (gridState == static_cast<size_t>(_currentState))) //don't catch oneself
						continue;

					size_t sciCombos = vShortcuts[itemIndex].getSize();
					for (size_t sciIndex = 0; sciIndex < sciCombos; ++sciIndex)
					{
						if (isConflict(vShortcuts[itemIndex].getKeyComboByIndex(sciIndex), itemKeyComboToTest))
						{
							retIsConflict = true;
							if (keyConflictLocation == nullptr)
								return retIsConflict;
							else
							{
								if (!keyConflictLocation->empty())
									*keyConflictLocation += L"\r\n";
								*keyConflictLocation += _tabNames[gridState];
								*keyConflictLocation += L"  |  ";
								*keyConflictLocation += std::to_wstring(itemIndex + 1);
								if (sciIndex > 0)
									*keyConflictLocation += L"*   ";
								else
									*keyConflictLocation += L"   ";
								*keyConflictLocation += string2wstring(vShortcuts[itemIndex].getName());
								*keyConflictLocation += L"  ( ";
								*keyConflictLocation += string2wstring(vShortcuts[itemIndex].toString(sciIndex));
								*keyConflictLocation += L" )";
							}
						}
					}
				}
				break;
			}
		}
	}
	return retIsConflict;
}
