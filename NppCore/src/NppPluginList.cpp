// NppPluginList.cpp — see NppPluginList.h. The version arithmetic, the interval
// parsers, the index reader and the five list models are transcribed from
// pluginsAdmin.cpp and Common.cpp; the only places the code cannot follow the
// reference line for line are the two Tier-3 mappings the header names (the
// index file's container and a file's version metadata), and both keep the
// reference's guards and failure behaviour.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppPluginList.h"

#include "NppCommon.h"      // string2wstring / wstring2string, pathAppend, getFileContent
#include "NppFileStatus.h"  // nppDoesFileExist / nppDoesDirectoryExist
#include "NppMiniJson.h"    // nppJsonParse — the reference's nlohmann::json
#include "NppXml.h"         // the bundle Info.plist read
#include "Parameters.h"     // cutStringBy

#include <algorithm>    // std::fill (clearChecks)
#include <cstring>
#include <stdexcept>

namespace {

// The bundle package's version key. The reference's counterpart of every
// "read a file's version" call is the Win32 file-version resource; on macOS a
// package's version is CFBundleShortVersionString (the same key the Phase-63
// loader records for a loaded plugin, NppPluginsManager.cpp:23-65).
std::wstring readBundleShortVersion(const std::wstring& bundlePath)
{
	std::wstring plistPath = bundlePath;
	pathAppend(plistPath, L"Contents");
	pathAppend(plistPath, L"Info.plist");

	NppXml::Document doc = new NppXml::NewDocument();
	if (!NppXml::loadFile(doc, plistPath))
	{
		delete doc;
		return std::wstring();
	}

	std::wstring version;
	const auto textOf = [](const NppXml::Node& node) -> const char* {
		NppXml::Node text = NppXml::firstChild(node);
		return text ? NppXml::getValue(text) : "";
	};

	NppXml::Node plist = NppXml::firstChildElement(doc, "plist");
	NppXml::Node dict = NppXml::firstChildElement(plist, "dict");
	for (NppXml::Node key = NppXml::firstChild(dict); key; key = NppXml::nextSibling(key))
	{
		if (std::strcmp(NppXml::getName(key), "key") != 0)
			continue;
		if (std::strcmp(textOf(key), "CFBundleShortVersionString") != 0)
			continue;

		NppXml::Node value = NppXml::nextSibling(key);
		if (value)
			version = pugi::as_wide(textOf(value));
		break;
	}
	delete doc;
	return version;
}

// The JSON document's top-level "version", or "" when the file is not a JSON
// object carrying one. Reading the whole file is what the reference's
// `ifstream >> json` does (pluginsAdmin.cpp:812-816).
std::wstring readJsonDocumentVersion(const std::wstring& filePath)
{
	std::string content = getFileContent(filePath.c_str());
	if (content.empty())
		return std::wstring();

	try
	{
		const NppJsonValue doc = nppJsonParse(content);
		if (!doc.contains("version"))
			return std::wstring();
		return string2wstring(doc.at("version").stringAt());
	}
	catch (const std::exception&)
	{
		return std::wstring();
	}
	catch (const std::wstring&)
	{
		return std::wstring();
	}
}

// The first character that is not JSON whitespace — the gate that keeps a
// binary file out of the parser above.
bool looksLikeJsonObject(const std::string& text)
{
	for (const char c : text)
	{
		if (c == ' ' || c == '\t' || c == '\n' || c == '\r')
			continue;
		return c == '{';
	}
	return false;
}

// Common.h:212-216 — isNumber, the same rule written without the locale
// argument (std::isdigit in the classic locale is exactly this ASCII test).
bool versionPartIsNumber(const std::wstring& s)
{
	if (s.empty())
		return false;
	for (const wchar_t c : s)
	{
		if (c < L'0' || c > L'9')
			return false;
	}
	return true;
}

// Common.cpp:1935-1964 — the parse itself, the throw the reference's try block
// raises included.
void parseVersionParts(const std::wstring& versionStr, unsigned long& major,
                       unsigned long& minor, unsigned long& patch, unsigned long& build)
{
	const std::vector<std::wstring> ss = nppTokenizeString(versionStr, '.');

	if (ss.size() > 4)
	{
		std::wstring msg(L"\"");
		msg += versionStr;
		msg += L"\"";
		msg += L": Version parts are more than 4. The string to parse is not a valid version format. Let's make it default value in catch block.";
		throw msg;
	}

	unsigned long* v[4] = { &major, &minor, &patch, &build };
	size_t i = 0;
	for (const std::wstring& s : ss)
	{
		if (!versionPartIsNumber(s))
		{
			std::wstring msg(L"\"");
			msg += versionStr;
			msg += L"\"";
			msg += L": One of version character is not number. The string to parse is not a valid version format. Let's make it default value in catch block.";
			throw msg;
		}
		*(v[i]) = std::stoul(s);
		++i;
	}
}

} // anonymous namespace

// --- NppVersion -------------------------------------------------------------

// Common.cpp:1935-1987.
NppVersion::NppVersion(const std::wstring& versionStr)
{
	try
	{
		parseVersionParts(versionStr, _major, _minor, _patch, _build);
	}
	catch (const std::wstring& s)
	{
		_major = 0;
		_minor = 0;
		_patch = 0;
		_build = 0;

		throw;
	}
	catch (...)
	{
		_major = 0;
		_minor = 0;
		_patch = 0;
		_build = 0;
		throw std::wstring(L"Unknown exception from \"Version::Version(const wstring& versionStr)\"");
	}
}

// Common.cpp:1990-2014, Tier-3 (see the header). The reference's first gate is
// doesFileExist(); the port's plugin package is a directory, so the gate is
// "exists as a file or a directory", and only the two forms the port can read
// answer a version. A parse failure leaves the version untouched, which is what
// the reference's "no version resource" path does.
void NppVersion::setVersionFrom(const std::wstring& filePath)
{
	if (filePath.empty())
		return;

	const bool isDir = nppDoesDirectoryExist(filePath.c_str());
	if (!isDir && !nppDoesFileExist(filePath.c_str()))
		return;

	std::wstring versionStr;
	if (isDir)
	{
		const std::wstring name = nppPathFindFileName(filePath);
		if (name.size() < 7 || name.compare(name.size() - 7, 7, L".bundle") != 0)
			return;
		versionStr = readBundleShortVersion(filePath);
	}
	else
	{
		std::string content = getFileContent(filePath.c_str());
		if (content.empty() || !looksLikeJsonObject(content))
			return;
		versionStr = readJsonDocumentVersion(filePath);
	}

	if (versionStr.empty())
		return;

	try
	{
		unsigned long major = 0;
		unsigned long minor = 0;
		unsigned long patch = 0;
		unsigned long build = 0;
		parseVersionParts(versionStr, major, minor, patch, build);
		_major = major;
		_minor = minor;
		_patch = patch;
		_build = build;
	}
	catch (const std::wstring&)
	{
		// The reference never throws out of a file read: an unreadable version
		// resource simply leaves the version at zero.
	}
}

void NppVersion::setVersionFromString(const std::wstring& versionStr)
{
	try
	{
		unsigned long major = 0;
		unsigned long minor = 0;
		unsigned long patch = 0;
		unsigned long build = 0;
		parseVersionParts(versionStr, major, minor, patch, build);
		_major = major;
		_minor = minor;
		_patch = patch;
		_build = build;
	}
	catch (const std::wstring&)
	{
	}
}

// Common.cpp:2016-2053.
std::wstring NppVersion::toString() const
{
	if (_build == 0 && _patch == 0 && _minor == 0 && _major == 0) // ""
	{
		return std::wstring();
	}
	else if (_build == 0 && _patch == 0 && _minor == 0) // "major"
	{
		return std::to_wstring(_major);
	}
	else if (_build == 0 && _patch == 0) // "major.minor"
	{
		std::wstring v = std::to_wstring(_major);
		v += L".";
		v += std::to_wstring(_minor);
		return v;
	}
	else if (_build == 0) // "major.minor.patch"
	{
		std::wstring v = std::to_wstring(_major);
		v += L".";
		v += std::to_wstring(_minor);
		v += L".";
		v += std::to_wstring(_patch);
		return v;
	}

	// "major.minor.patch.build"
	std::wstring ver = std::to_wstring(_major);
	ver += L".";
	ver += std::to_wstring(_minor);
	ver += L".";
	ver += std::to_wstring(_patch);
	ver += L".";
	ver += std::to_wstring(_build);

	return ver;
}

bool NppVersion::isNumber(const std::wstring& s)
{
	return versionPartIsNumber(s);
}

// Common.cpp:2055-2086.
int NppVersion::compareTo(const NppVersion& v2c) const
{
	if (_major > v2c._major)
		return 1;
	else if (_major < v2c._major)
		return -1;

	if (_minor > v2c._minor)
		return 1;
	else if (_minor < v2c._minor)
		return -1;

	if (_patch > v2c._patch)
		return 1;
	else if (_patch < v2c._patch)
		return -1;

	if (_build > v2c._build)
		return 1;
	else if (_build < v2c._build)
		return -1;

	return 0;
}

// Common.cpp:2088-2117.
bool NppVersion::isCompatibleTo(const NppVersion& from, const NppVersion& to) const
{
	if (empty()) // no version: compatible to nothing
		return false;

	if (from.empty() && to.empty()) // an unbounded interval matches everything
		return true;

	if (from <= *this && to >= *this) // from_ver <= this_ver <= to_ver
		return true;

	if (from <= *this && to.empty()) // from_ver <= this_ver, no upper end
		return true;

	return false;
}

// --- NppPluginUpdateInfo ----------------------------------------------------

// pluginsAdmin.cpp:64-89 — the text is kept byte-identical, "\r\n" included:
// the same buffer the suite pins is the one the dialog shows, and the panel
// turns the pair into the single line break its own control needs (Tier-1,
// NppPluginsAdminDialog.mm's -descriptionTextForRow:).
std::wstring NppPluginUpdateInfo::describe() const
{
	std::wstring desc;
	const wchar_t *EOL = L"\r\n";
	if (!_description.empty())
	{
		desc = _description;
		desc += EOL;
	}

	if (!_author.empty())
	{
		desc += L"Author: ";
		desc += _author;
		desc += EOL;
	}

	if (!_homepage.empty())
	{
		desc += L"Homepage: ";
		desc += _homepage;
		desc += EOL;
	}

	return desc;
}

// pluginsAdmin.cpp:772-785 — an installed plugin the index does not describe.
// The reference's getFileContent() read is a liveness check only (its result is
// unused); the port keeps the check, and the version comes from the package.
NppPluginUpdateInfo::NppPluginUpdateInfo(const std::wstring& fullFilePath,
                                         const std::wstring& fileName)
{
	if (!nppDoesFileExist(fullFilePath.c_str()) &&
	    !nppDoesDirectoryExist(fullFilePath.c_str()))
		return;

	_fullFilePath = fullFilePath;
	_displayName = fileName;

	if (fullFilePath.empty())
		return;

	_version.setVersionFrom(fullFilePath);
}

// --- NppPluginViewList ------------------------------------------------------

NppPluginViewList::~NppPluginViewList()
{
	for (NppPluginUpdateInfo* i : _list)
		delete i;
}

// ListView.cpp:246-275 — the ordinal compare, first row that sorts after the
// new name. The reference reads the row's own text back out of the ListView;
// the port has the records, so it compares against the row's display name.
size_t NppPluginViewList::findAlphabeticalOrderPos(const std::wstring& string2Cmp) const
{
	const size_t itemCount = _uiRows.size();
	if (!itemCount)
		return 0;

	for (size_t i = 0; i < itemCount; ++i)
	{
		const std::wstring str = _uiRows[i]->_displayName;
		const int res = string2Cmp.compare(str);

		if (res < 0) // string2Cmp < str
		{
			if (_sortType == NPP_DISPLAY_NAME_ALPHABET_ENCREASE)
				return i;
		}
		else // str2Cmp >= str
		{
			if (_sortType == NPP_DISPLAY_NAME_ALPHABET_DECREASE)
				return i;
		}
	}
	return itemCount;
}

// pluginsAdmin.cpp:588-601.
void NppPluginViewList::pushBack(NppPluginUpdateInfo* pi)
{
	_list.push_back(pi);
	addRowForRecord(pi);
}

// The reference's _ui.addLine(values, (LPARAM)pi, findAlphabeticalOrderPos(…))
// pair (:594-599, :907-914, :934-939) — the row half of pushBack on its own.
void NppPluginViewList::addRowForRecord(NppPluginUpdateInfo* pi)
{
	const size_t i = findAlphabeticalOrderPos(pi->_displayName);
	_uiRows.insert(_uiRows.begin() + static_cast<ptrdiff_t>(i), pi);
	_checked.push_back(false);
}

// pluginsAdmin.cpp:1217-1233 — the rows go, the record stays and is flagged.
bool NppPluginViewList::hideFromListIndex(size_t index2hide)
{
	if (index2hide >= _list.size())
		return false;

	for (size_t i = 0; i < _uiRows.size(); ++i)
	{
		if (_uiRows[i] == _list[index2hide])
		{
			_uiRows.erase(_uiRows.begin() + static_cast<ptrdiff_t>(i));
			_checked.erase(_checked.begin() + static_cast<ptrdiff_t>(i));
			// The reference keeps looking: one record can own several rows.
			--i;
		}
	}

	_list[index2hide]->_isVisible = false;

	return true;
}

// pluginsAdmin.cpp:1186-1214 — the pointer form of the same hide.
bool NppPluginViewList::hideFromPluginInfoPtr(NppPluginUpdateInfo* pluginInfo2hide)
{
	for (size_t i = 0; i < _list.size(); ++i)
	{
		if (_list[i] != pluginInfo2hide)
			continue;
		return hideFromListIndex(i);
	}
	return false;
}

// pluginsAdmin.cpp:1131-1153 — the record leaves the index for good. The
// reference erases the pointer without deleting it (a leak); the port frees it,
// which no caller can observe.
bool NppPluginViewList::removeFromFolderName(const std::wstring& folderName)
{
	for (size_t i = 0; i < _uiRows.size(); ++i)
	{
		NppPluginUpdateInfo* pi = _uiRows[i];
		if (pi->_folderName == folderName)
		{
			_uiRows.erase(_uiRows.begin() + static_cast<ptrdiff_t>(i));
			_checked.erase(_checked.begin() + static_cast<ptrdiff_t>(i));

			for (size_t j = 0; j < _list.size(); ++j)
			{
				if (_list[j] == pi)
				{
					_list.erase(_list.begin() + static_cast<ptrdiff_t>(j));
					delete pi;
					return true;
				}
			}
		}
	}
	return false;
}

NppPluginUpdateInfo* NppPluginViewList::getPluginInfoFromUiIndex(size_t index) const
{
	if (index >= _uiRows.size())
		return nullptr;
	return _uiRows[index];
}

NppPluginUpdateInfo* NppPluginViewList::getRecordFromListIndex(size_t index) const
{
	if (index >= _list.size())
		return nullptr;
	return _list[index];
}

// pluginsAdmin.cpp:965-976 — case-insensitive, over _list, index into _list.
NppPluginUpdateInfo* NppPluginViewList::findPluginInfoFromFolderName(const std::wstring& folderName,
                                                                     int& index) const
{
	index = 0;
	for (NppPluginUpdateInfo* i : _list)
	{
		if (_wcsicmp(i->_folderName.c_str(), folderName.c_str()) == 0)
			return i;
		++index;
	}
	index = -1;
	return nullptr;
}

std::vector<size_t> NppPluginViewList::getCheckedIndexes() const
{
	std::vector<size_t> indexes;
	for (size_t i = 0; i < _checked.size(); ++i)
	{
		if (_checked[i])
			indexes.push_back(i);
	}
	return indexes;
}

std::vector<NppPluginUpdateInfo*> NppPluginViewList::getCheckedInfos() const
{
	return fromUiIndexesToPluginInfos(getCheckedIndexes());
}

void NppPluginViewList::setChecked(size_t uiIndex, bool isChecked)
{
	if (uiIndex < _checked.size())
		_checked[uiIndex] = isChecked;
}

bool NppPluginViewList::isChecked(size_t uiIndex) const
{
	return uiIndex < _checked.size() && _checked[uiIndex];
}

void NppPluginViewList::clearChecks()
{
	std::fill(_checked.begin(), _checked.end(), false);
}

// pluginsAdmin.cpp:248-261 — out-of-range indexes are skipped, not fatal.
std::vector<NppPluginUpdateInfo*> NppPluginViewList::fromUiIndexesToPluginInfos(
	const std::vector<size_t>& uiIndexes) const
{
	std::vector<NppPluginUpdateInfo*> r;
	const size_t nb = _uiRows.size();

	for (const size_t i : uiIndexes)
	{
		if (i < nb)
			r.push_back(_uiRows[i]);
	}
	return r;
}

// --- the interval parsers ---------------------------------------------------

// pluginsAdmin.cpp:609-650.
std::pair<NppVersion, NppVersion> nppGetIntervalVersions(std::wstring intervalVerStr)
{
	std::pair<NppVersion, NppVersion> result;

	if (intervalVerStr.empty())
		return result;

	const size_t indexEnd = intervalVerStr.length() - 1;
	if (intervalVerStr[0] == L'[' && intervalVerStr[indexEnd] == L']') // interval versions format
	{
		std::wstring cleanIntervalVerStr = intervalVerStr.substr(1, indexEnd - 1);
		std::vector<std::wstring> versionVect;
		cutStringBy(cleanIntervalVerStr.c_str(), versionVect, L',', true);
		if (versionVect.size() == 2)
		{
			if (!versionVect[0].empty() && !versionVect[1].empty()) // "[4.2,6.6.6]" : from version 4.2 to 6.6.6 inclusive
			{
				result.first = NppVersion(versionVect[0]);
				result.second = NppVersion(versionVect[1]);
			}
			else if (!versionVect[0].empty() && versionVect[1].empty()) // "[8.3,]" : any version from 8.3 to the latest one
			{
				result.first = NppVersion(versionVect[0]);
			}
			else if (versionVect[0].empty() && !versionVect[1].empty()) // "[,8.2.1]" : 8.2.1 and any previous version
			{
				result.second = NppVersion(versionVect[1]);
			}
		}
	}
	else if (intervalVerStr[0] != L'[' && intervalVerStr[indexEnd] != L']') // one version format -> "6.9" : exact version 6.9
	{
		result.first = NppVersion(intervalVerStr);
		result.second = NppVersion(intervalVerStr);
	}
	else // invalid format
	{
		// do nothing
	}

	return result;
}

// pluginsAdmin.cpp:656-671. The second substring's length argument is the
// reference's own off-by-two (length - pos + 1); std::wstring::substr clamps it
// to the end of the string, so the cut is right anyway — kept verbatim.
std::pair<std::pair<NppVersion, NppVersion>,
          std::pair<NppVersion, NppVersion>> nppGetTwoIntervalVersions(const std::wstring& twoIntervalVerStr)
{
	std::pair<std::pair<NppVersion, NppVersion>,
	          std::pair<NppVersion, NppVersion>> r;
	std::wstring sep = L"][";
	std::wstring::size_type pos = twoIntervalVerStr.find(sep, 0);
	if (pos == std::wstring::npos)
		return r;

	std::wstring intervalStr1 = twoIntervalVerStr.substr(0, pos + 1);
	std::wstring intervalStr2 = twoIntervalVerStr.substr(pos + 1, twoIntervalVerStr.length() - pos + 1);

	r.first = nppGetIntervalVersions(intervalStr1);
	r.second = nppGetIntervalVersions(intervalStr2);

	return r;
}

// --- the index --------------------------------------------------------------

// pluginsAdmin.cpp:673-770. The reference's CP_ACP/CP_UTF8 split
// (char2wchar(valStr.c_str(), CP_ACP) for the names and URLs, CP_UTF8 for the
// author and description) is a no-op here: the port's strings are UTF-8 end to
// end, and CP_ACP on Windows is the code page the file's non-UTF-8 bytes were
// written in — the port reads the file as bytes and keeps them (Tier-1).
bool nppPluginListLoadFromJson(const std::string& jsonText,
                               std::vector<NppPluginUpdateInfo*>& pl,
                               std::wstring& verStr)
{
	NppJsonValue j;
	try
	{
		j = nppJsonParse(jsonText);
	}
	catch (const std::exception&)
	{
		return false;
	}
	catch (const std::wstring&)
	{
		return false;
	}

	if (j.empty())
		return false;

	try
	{
		const NppJsonValue& jVerStr = j.at("version");
		if (jVerStr.empty() || jVerStr.kind() != NppJsonValue::Kind::String)
			return false;

		verStr = string2wstring(jVerStr.stringAt());
	}
	catch (const std::out_of_range&)
	{
		return false;
	}
	catch (const std::logic_error&)
	{
		return false;
	}

	// json::operator[] on a missing key yields null, which the type check below
	// rejects — same as the reference's j["npp-plugins"].
	if (!j.contains("npp-plugins"))
		return false;
	const NppJsonValue& jArray = j.at("npp-plugins");
	if (jArray.empty() || jArray.kind() != NppJsonValue::Kind::Array)
		return false;

	for (const NppJsonValue& i : jArray.arrayRef())
	{
		NppPluginUpdateInfo* pi = new NppPluginUpdateInfo();
		try
		{
			pi->_folderName = string2wstring(i.at("folder-name").stringAt());
			pi->_displayName = string2wstring(i.at("display-name").stringAt());
			pi->_author = string2wstring(i.at("author").stringAt());
			pi->_description = string2wstring(i.at("description").stringAt());
			pi->_id = string2wstring(i.at("id").stringAt());

			try
			{
				const std::wstring versionStr = string2wstring(i.at("version").stringAt());
				pi->_version = NppVersion(versionStr);

				if (i.contains("npp-compatible-versions"))
				{
					const std::string versionsStr = i.at("npp-compatible-versions").stringAt();
					const std::wstring nppCompatibleVersionStr = string2wstring(versionsStr);
					pi->_nppCompatibleVersions = nppGetIntervalVersions(nppCompatibleVersionStr);
				}

				if (i.contains("old-versions-compatibility"))
				{
					const std::string versionsStr = i.at("old-versions-compatibility").stringAt();
					const std::wstring oldVerCompatibilityStr = string2wstring(versionsStr);
					pi->_oldVersionCompatibility = nppGetTwoIntervalVersions(oldVerCompatibilityStr);
				}
			}
			catch (const std::wstring& exceptionStr)
			{
				std::wstring msg = pi->_displayName;
				msg += L": ";
				throw msg + exceptionStr;
			}

			pi->_repository = string2wstring(i.at("repository").stringAt());
			pi->_homepage = string2wstring(i.at("homepage").stringAt());
		}
		catch (const std::wstring&)
		{
			// The version problem the branch above rethrows with the plugin's
			// name: the reference boxes it in a debug build and drops the
			// plugin. The port records nothing and drops it.
			delete pi;
			continue;
		}
		catch (const std::exception&)
		{
			delete pi;
			continue;
		}
		catch (...) // If one of mandatory properties is missing or with the incorrect format, an exception is thrown then this plugin will be ignored
		{
			delete pi;
			continue;
		}

		pl.push_back(pi);
	}
	return true;
}

// pluginsAdmin.cpp:787-873, the two Win32-only gates dropped (see the header).
bool nppPluginListLoadFromFile(const std::wstring& filePath,
                               std::vector<NppPluginUpdateInfo*>& pl,
                               std::wstring& verStr)
{
	if (!nppDoesFileExist(filePath.c_str()))
		return false;

	const std::string content = getFileContent(filePath.c_str());
	if (content.empty())
		return false;

	return nppPluginListLoadFromJson(content, pl, verStr);
}

// pluginsAdmin.cpp:283-288.
std::wstring nppPluginListVersionString(const std::wstring& filePath)
{
	NppVersion v;
	v.setVersionFrom(filePath);
	return v.toString();
}
