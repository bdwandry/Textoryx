// NppPluginList.h — the plugin index: the version type, the per-plugin record
// and the five list models Plugins Admin shows (Phase 65).
//
// Windows source: PowerEditor/src/WinControls/PluginsAdmin/pluginsAdmin.{h,cpp}
// (PluginUpdateInfo :34-70, PluginViewList :88-138, the interval parsers
// :604-671, loadFromJson :673-770, initFromJson :787-873, the list builders
// :893-1105) and the Version class PowerEditor/src/MISC/Common/Common.h:207-262
// + Common.cpp:1935-2117.
//
// The Win32 half of PluginViewList — the ListView it owns — is the port's
// NSTableView (Sources/App/NppPluginsAdminDialog.mm), so the model here keeps
// the reference's two-part shape: _list is everything the index or a scan
// produced, in the order it was produced, and _uiRows is the rows actually on
// screen, kept in the reference's alphabetical order. hideFromListIndex() is
// the reference's own asymmetry: it drops rows from the view and flags the
// record invisible, but never touches _list, so findPluginInfoFromFolderName()
// (which walks _list) still sees a plugin that vanished from the table.
//
// Tier-3 mapping (docs/PLATFORM_MAPPING.md) — the two places this file cannot
// be byte-identical:
//   * the index file. The reference reads nppPluginList.dll and pulls the JSON
//     document out of its IDR_PLUGINLISTJSONFILE resource
//     (pluginsAdmin.cpp:832-867); the debug build reads the same document as a
//     plain nppPluginList.json (:808-816). The port has no PE reader, so it
//     reads the plain JSON — the reference's own debug form, and the same bytes
//     the release resource carries.
//   * Version::setVersionFrom(). The reference asks Win32 for a file's version
//     resource (Common.cpp:1990-2014); a Mach-O has none. The port answers the
//     same question from the file's own metadata instead — see the method.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <utility>
#include <vector>

// Common.h:207-262 — a dotted version, up to four parts.
class NppVersion final
{
public:
	NppVersion() = default;
	// Common.cpp:1935-1987. The port follows the reference's !NDEBUG branch,
	// which is what its Debug builds run: an invalid string zeroes the version
	// and rethrows the wstring, so loadFromJson's per-plugin catch(...) can
	// ignore just that plugin (pluginsAdmin.cpp:734-767). The reference's
	// release branch stops at zeroing.
	explicit NppVersion(const std::wstring& versionStr);

	// Common.cpp:1990-2014 — the file's version, from the platform's own
	// metadata (see the header's Tier-3 note):
	//   * <Name>.bundle          → Contents/Info.plist's CFBundleShortVersionString
	//   * a JSON document        → the top-level "version" string
	//   * anything else          → no version (a Mach-O carries no version)
	// The reference's guard is kept: an empty path or a missing file leaves the
	// version untouched.
	void setVersionFrom(const std::wstring& filePath);

	// The port's stand-in for the notepad++.exe file resource the reference
	// reads at pluginsAdmin.cpp:899 and PluginsManager.cpp:348: the version
	// string the port reports for itself (NppAppDefaults::_nppVersionString).
	void setVersionFromString(const std::wstring& versionStr);

	// Common.cpp:2016-2053 — the trailing zero parts are dropped, and an all-zero
	// version prints as the empty string.
	std::wstring toString() const;

	// Common.h:212-216 — every part must be a run of digits.
	static bool isNumber(const std::wstring& s);

	// Common.cpp:2055-2086 — major, then minor, then patch, then build.
	int compareTo(const NppVersion& v2c) const;

	bool operator <(const NppVersion& v2c) const { return compareTo(v2c) == -1; }
	bool operator <=(const NppVersion& v2c) const { const int r = compareTo(v2c); return r == -1 || r == 0; }
	bool operator >(const NppVersion& v2c) const { return compareTo(v2c) == 1; }
	bool operator >=(const NppVersion& v2c) const { const int r = compareTo(v2c); return r == 1 || r == 0; }
	bool operator ==(const NppVersion& v2c) const { return compareTo(v2c) == 0; }
	bool operator !=(const NppVersion& v2c) const { return compareTo(v2c) != 0; }

	bool empty() const { return _major == 0 && _minor == 0 && _patch == 0 && _build == 0; }

	// Common.cpp:2088-2117 — is this version inside <from, to>? Both ends empty
	// means "whatever", an empty `to` means "from and up", and an empty *this*
	// matches nothing.
	bool isCompatibleTo(const NppVersion& from, const NppVersion& to) const;

private:
	unsigned long _major = 0;
	unsigned long _minor = 0;
	unsigned long _patch = 0;
	unsigned long _build = 0;
};

// pluginsAdmin.h:88-89 — the two list columns, and the one sort order the
// dialog ever uses (the increase/decrease pair exists for a header that is
// LVS_NOSORTHEADER, i.e. never clickable).
enum NppColumnType { NPP_COLUMN_PLUGIN, NPP_COLUMN_VERSION };
enum NppSortType { NPP_DISPLAY_NAME_ALPHABET_ENCREASE, NPP_DISPLAY_NAME_ALPHABET_DECREASE };

// pluginsAdmin.h:34-70 — one plugin, as the index describes it and as the
// installed scan overrides it.
struct NppPluginUpdateInfo
{
	// pluginsAdmin.cpp:772-785 — an installed plugin the index does not know:
	// the full path, the display name the scan found, and the version read off
	// the file itself.
	NppPluginUpdateInfo() = default;
	NppPluginUpdateInfo(const std::wstring& fullFilePath, const std::wstring& fileName);

	std::wstring _fullFilePath;             // only for the installed plugin
	std::wstring _folderName;               // the package's name, unique among plugins
	std::wstring _displayName;              // the description name
	NppVersion _version;
	std::pair<NppVersion, NppVersion> _nppCompatibleVersions;   // <from, to>
	std::pair<std::pair<NppVersion, NppVersion>,
	          std::pair<NppVersion, NppVersion>> _oldVersionCompatibility;
	std::wstring _homepage;
	std::wstring _sourceUrl;
	std::wstring _description;
	std::wstring _author;
	std::wstring _id;                       // the package's SHA-256
	std::wstring _repository;
	bool _isVisible = true;

	// pluginsAdmin.cpp:64-89 — the description panel's text: the description,
	// then "Author: ", then "Homepage: ", each on its own line. The reference's
	// EOL is \r\n; the port's control is an NSTextView, so the separator is the
	// one it renders as a line break (Tier-1, docs/PLATFORM_MAPPING.md).
	std::wstring describe() const;
};

// pluginsAdmin.h:92-138 — one of the five lists. The reference's _ui is a
// ListView; the port's rows are the dialog's table rows, and the model keeps
// the same two views of the same records.
class NppPluginViewList
{
public:
	NppPluginViewList() = default;
	NppPluginViewList(const NppPluginViewList&) = delete;
	NppPluginViewList& operator=(const NppPluginViewList&) = delete;
	~NppPluginViewList();

	// pluginsAdmin.cpp:588-601 — the record joins _list, and its row goes into
	// the view at its alphabetical position (ListView.cpp:246-275, an ordinal
	// compare, so the reference's order is case-sensitive).
	void pushBack(NppPluginUpdateInfo* pi);

	// pluginsAdmin.h:94 — the reference's `friend class PluginsAdminDlg` in
	// method form. The index's records join _list WITHOUT a row
	// (loadFromJson(_availableList._list, …), pluginsAdmin.cpp:872); the row for
	// one of them is added later, and only when the plugin earns it —
	// initAvailablePluginsViewFromList gives one to every compatible record
	// (:907-914) through addRowForRecord, which is pushBack's second half
	// without its first.
	void addRecordFromIndex(NppPluginUpdateInfo* pi) { _list.push_back(pi); }
	void addRowForRecord(NppPluginUpdateInfo* pi);

	// The reference's direct `_list` walks (:901, :930).
	const std::vector<NppPluginUpdateInfo*>& records() const { return _list; }

	// pluginsAdmin.cpp:1217-1233 — the row(s) go away, the record stays and is
	// flagged invisible.
	bool hideFromListIndex(size_t index2hide);
	bool hideFromPluginInfoPtr(NppPluginUpdateInfo* pluginInfo2hide);

	// pluginsAdmin.cpp:1131-1153 — the record leaves both views and is deleted.
	bool removeFromFolderName(const std::wstring& folderName);

	// pluginsAdmin.h:120 — the REFERENCE counts the rows, not the records: after
	// hideFromListIndex() the two numbers differ.
	size_t nbItem() const { return _uiRows.size(); }
	size_t nbRecord() const { return _list.size(); }
	NppPluginUpdateInfo* getPluginInfoFromUiIndex(size_t index) const;
	NppPluginUpdateInfo* getRecordFromListIndex(size_t index) const;

	// pluginsAdmin.cpp:965-976 — walks _list (not the rows), case-insensitive,
	// and reports the index into _list or -1.
	NppPluginUpdateInfo* findPluginInfoFromFolderName(const std::wstring& folderName, int& index) const;

	// pluginsAdmin.h:109 — the ticked rows, as UI row indexes. The reference
	// reads them off the ListView's state images; the port's table drives the
	// same set through setChecked()/toggleChecked().
	std::vector<size_t> getCheckedIndexes() const;
	std::vector<NppPluginUpdateInfo*> getCheckedInfos() const;
	void setChecked(size_t uiIndex, bool isChecked);
	bool isChecked(size_t uiIndex) const;
	void clearChecks();

	// pluginsAdmin.cpp:248-261 — the checked rows' records, skipping indexes the
	// view no longer has.
	std::vector<NppPluginUpdateInfo*> fromUiIndexesToPluginInfos(const std::vector<size_t>& uiIndexes) const;

	const std::vector<NppPluginUpdateInfo*>& uiRows() const { return _uiRows; }
	NppSortType sortType() const { return _sortType; }

	// ListView.cpp:246-275 — the row a name sorts in front of, in the list's own
	// order. Exposed for the suite: it pins the insertion order the reference's
	// addLine(findAlphabeticalOrderPos(...)) pair produces.
	size_t findAlphabeticalOrderPos(const std::wstring& string2Cmp) const;

private:
	// _list and _uiRows stay in step, exactly like the reference's comment says.
	std::vector<NppPluginUpdateInfo*> _list;
	std::vector<NppPluginUpdateInfo*> _uiRows;
	std::vector<bool> _checked;
	NppSortType _sortType = NPP_DISPLAY_NAME_ALPHABET_ENCREASE;
};

// pluginsAdmin.cpp:604-650 — "6.9" is one exact version, "[4.2,6.6.6]" a closed
// interval, "[8.3,]" "from 8.3 up", "[,8.2.1]" "up to 8.2.1"; anything else
// leaves both ends empty.
std::pair<NppVersion, NppVersion> nppGetIntervalVersions(std::wstring intervalVerStr);

// pluginsAdmin.cpp:652-671 — two intervals glued with "][", e.g.
// "[4.2,6.6.6][6.4,8.9]". Without the separator both pairs stay empty.
std::pair<std::pair<NppVersion, NppVersion>,
          std::pair<NppVersion, NppVersion>> nppGetTwoIntervalVersions(const std::wstring& twoIntervalVerStr);

// pluginsAdmin.cpp:673-770 — the document's "version" + "npp-plugins" array into
// the record list. verStr is the document's version string. A plugin missing a
// mandatory property or carrying an unparsable one is skipped, the reference's
// per-item catch(...) (:761-767). Returns false when the document is empty or
// its "version"/"npp-plugins" are missing or of the wrong type.
bool nppPluginListLoadFromJson(const std::string& jsonText,
                               std::vector<NppPluginUpdateInfo*>& pl,
                               std::wstring& verStr);

// pluginsAdmin.cpp:787-873 — read the file, then nppPluginListLoadFromJson. The
// reference's two extra gates are Win32-only and dropped (Tier-4): the XP check
// (:789-794) and gup.exe's presence (:801-804, the updater the port has no
// equivalent for). The Authenticode check (:820-830) has no macOS counterpart
// either: the port reads the JSON form, which carries no signature to check.
// Returns false when the file is missing or unreadable.
bool nppPluginListLoadFromFile(const std::wstring& filePath,
                               std::vector<NppPluginUpdateInfo*>& pl,
                               std::wstring& verStr);

// pluginsAdmin.cpp:283-288 — the "Plugin list version:" label's text, read off
// the index file itself.
std::wstring nppPluginListVersionString(const std::wstring& filePath);
