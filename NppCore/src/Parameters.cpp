// Parameters.cpp — macOS port of the config.xml half of
// PowerEditor/src/Parameters.cpp (Notepad++ 8.991). Phase 21 slice, see
// Parameters.h. Bodies marked "verbatim" are the reference's, minus Win32
// calls documented in docs/PLATFORM_MAPPING.md:
//
//   * %APPDATA%\Notepad++ + CreateDirectory -> nppAppDefaults()._userPath
//     (Tier-2, resolved App-side to ~/Library/Application Support/Notepad++)
//     + ::mkdir (Tier-2, same "create if missing" step as the ctor).
//   * CopyFile(config.model.xml) bootstrap — Tier-4 dropped (installer
//     template not in the source repo); the reference's own load-fail branch
//     (createNewDeclaration) governs instead.
//   * getUserParametersFromXmlTree keeps the reference's exact
//     History-erase/recreate dance around feedFileListParameters; the other
//     feed* calls arrive with their phases (43/25/30-32).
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

#include "Parameters.h"

#include "NppAppDefaults.h"
#include "NppCommon.h"
#include "NppFileStatus.h"
#include "NppLangNames.h"           // nppLangNameInfoArray (getLangIDFromStr, Phase 35)
#include "NppFinder.h"              // nppGetMatchedFileNames (loadUserDefineLangs folder scan, Phase 39)
#include "NppHmac.h"               // getMachineGUID / computeHMAC (the shortcuts.xml integrity check, Phase 44)
#include "NppDynamicCommandIds.h"  // ID_MACRO (feedMacros, Phase 44)
#include "NppShortcutDefs.h"       // winKeyDefs / scintKeyDefs (initMenuKeys, initScintillaKeys, Phase 45)
#include "Scintilla.h"              // KEYWORDSET_MAX (feedKeyWordsParameters, Phase 35)
#include "SciLexer.h"               // SCE_USER_STYLE_TOTAL_STYLES (addStyler L_USER branch, Phase 37)
#include "Buffer.h"                 // FileManager::getHost() — session error boxes (Phase 24)
#include "NppNotepadPlusHost.h"     // host messageBoxOk (Phase 24)

#include <algorithm>
#include <array>
#include <cstring>
#include <cstdio>
#include <fstream>
#include <map>       // updateLangXml merge maps (Parameters.cpp:2337, Phase 35)
#include <sstream>   // updateLangXml word tokenizers (Parameters.cpp:2413, Phase 35)
#include <locale>    // cutString std::isspace(wchar_t, locale) (Parameters.cpp:815)

#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>  // ::rename (session.xml corruption swap, Phase 24)

// Parameters.cpp:654 — verbatim. The pre-overwrite copy of the previous
// session.xml, and the corruption fallback loadSessionXml() swaps in.
#define SESSION_BACKUP_EXT L".inCaseOfCorruption.bak"

// Parameters.cpp:78-81 — FindHistory chapter caps (Phase 25), verbatim.
static constexpr int NB_MAX_FINDHISTORY_FIND = 30;
static constexpr int NB_MAX_FINDHISTORY_REPLACE = 30;
static constexpr int NB_MAX_FINDHISTORY_PATH = 30;
static constexpr int NB_MAX_FINDHISTORY_FILTER = 20;

// Parameters.cpp:806-829 — cutString, verbatim (the Find-in-Files "Filters:"
// splitter, Phase 28): whitespace-only separator, empty tokens dropped.
void cutString(const wchar_t* str2cut, std::vector<std::wstring>& patternVect)
{
	if (str2cut == nullptr) return;

	const wchar_t *pBegin = str2cut;
	const wchar_t *pEnd = pBegin;

	static const auto& loc = std::locale::classic();

	while (*pEnd != L'\0')
	{
		if (std::isspace(*pEnd, loc))
		{
			if (pBegin != pEnd)
				patternVect.emplace_back(pBegin, pEnd);
			pBegin = pEnd + 1;

		}
		++pEnd;
	}

	if (pBegin != pEnd)
		patternVect.emplace_back(pBegin, pEnd);
}

// Parameters.cpp:831-855 — cutStringBy, verbatim (Phase 65): the reference's
// only caller is getIntervalVersions (pluginsAdmin.cpp:621), which needs the
// empty half of "[8.3,]" and "[,8.2.1]" to survive the cut.
void cutStringBy(const wchar_t* str2cut, std::vector<std::wstring>& patternVect,
                 wchar_t byChar, bool allowEmptyStr)
{
	if (str2cut == nullptr) return;

	const wchar_t *pBegin = str2cut;
	const wchar_t *pEnd = pBegin;

	while (*pEnd != L'\0')
	{
		if (*pEnd == byChar)
		{
			if (allowEmptyStr)
				patternVect.emplace_back(pBegin, pEnd);
			else if (pBegin != pEnd)
				patternVect.emplace_back(pBegin, pEnd);
			pBegin = pEnd + 1;
		}
		++pEnd;
	}

	if (allowEmptyStr)
		patternVect.emplace_back(pBegin, pEnd);
	else if (pBegin != pEnd)
		patternVect.emplace_back(pBegin, pEnd);
}

// Parameters.cpp:713-766 — file-local XML attribute helpers, verbatim.
static constexpr std::array<const char*, 2> STR_BOOL_YESNO{ { "yes", "no" } };

[[nodiscard]] static bool getBoolAttribute(const NppXml::Element& elem, const char* name, bool defaultVal = false, const std::array<const char*, 2>& strs2cmp = STR_BOOL_YESNO)
{
	const char* str = NppXml::attribute(elem, name);
	if (str)
	{
		if (std::strcmp(str, strs2cmp[0]) == 0)
			return true;
		if (std::strcmp(str, strs2cmp[1]) == 0)
			return false;
	}
	return defaultVal;
}

// (XmlAttrResult + getResultAttribute + getResultChildTextNode — the tri-state
// readers the Phase-53 ToolBar/TabBar chapters use — live below, added in
// Phase 39.)

template <typename T>
[[nodiscard]] static T getRangeClampAttribute(const NppXml::Element& elem, const char* name, T minVal, T maxVal, T defaultVal)
{
	const int val = NppXml::intAttribute(elem, name, static_cast<int>(defaultVal));
	if (val != static_cast<int>(defaultVal))
	{
		return static_cast<T>(std::max<int>(static_cast<int>(minVal), std::min<int>(val, static_cast<int>(maxVal))));
	}
	return defaultVal;
}

// Parameters.cpp:756-766 — getRangeDefaultAttribute (out-of-range value
// falls back to the default instead of clamping), verbatim. Used by the
// Phase-25 FindHistory feed (searchMode/transparencyMode/transparency).
template <typename T>
[[nodiscard]] static T getRangeDefaultAttribute(const NppXml::Element& elem, const char* name, T minVal, T maxVal, T defaultVal)
{
	const int val = NppXml::intAttribute(elem, name, static_cast<int>(defaultVal));
	if (val < static_cast<int>(minVal))
		return defaultVal;
	if (val > static_cast<int>(maxVal))
		return defaultVal;
	return static_cast<T>(val);
}

static void setBoolAttribute(NppXml::Element& elem, const char* name, bool isTrue, const std::array<const char*, 2>& strs2set = STR_BOOL_YESNO)
{
	NppXml::setAttribute(elem, name, isTrue ? strs2set[0] : strs2set[1]);
}

// Parameters.cpp:713-766 — getBoolChildTextNode (the <GUIConfig name="X">yes
// </GUIConfig> text-node form), verbatim semantics over the shim's text API.
[[nodiscard]] static bool getBoolChildTextNode(const NppXml::Element& elem, bool defaultVal = false, const std::array<const char*, 2>& strs2cmp = STR_BOOL_YESNO)
{
	const char* str = NppXml::getValue(NppXml::firstChild(elem));
	if (str)
	{
		if (std::strcmp(str, strs2cmp[0]) == 0)
			return true;
		if (std::strcmp(str, strs2cmp[1]) == 0)
			return false;
	}
	return defaultVal;
}

// Parameters.h:709-714 + Parameters.cpp:717/732-742/789-804 — the tri-state
// attribute/text readers (Phase 39, the <GUIConfig name="UserDefineDlg"
// position="docked|undocked">show|hide</GUIConfig> chapter), verbatim.
enum class XmlAttrResult
{
	failed = -1,
	isFalse,
	isTrue
};

static constexpr std::array<const char*, 2> STR_BOOL_SHOWHIDE{ { "show", "hide" } };

[[nodiscard]] static XmlAttrResult getResultAttribute(const NppXml::Element& elem, const char* name, const std::array<const char*, 2>& strs2cmp = STR_BOOL_YESNO)
{
	const char* str = NppXml::attribute(elem, name);
	if (str)
	{
		if (std::strcmp(str, strs2cmp[0]) == 0)
			return XmlAttrResult::isTrue;
		if (std::strcmp(str, strs2cmp[1]) == 0)
			return XmlAttrResult::isFalse;
	}
	return XmlAttrResult::failed;
}

[[nodiscard]] static XmlAttrResult getResultChildTextNode(const NppXml::Element& elemParent, const std::array<const char*, 2>& strs2cmp = STR_BOOL_YESNO)
{
	const char* val = NppXml::getValue(NppXml::firstChild(elemParent));
	if (val)
	{
		if (std::strcmp(val, strs2cmp[0]) == 0)
			return XmlAttrResult::isTrue;
		if (std::strcmp(val, strs2cmp[1]) == 0)
			return XmlAttrResult::isFalse;
	}
	return XmlAttrResult::failed;
}

NppParameters::~NppParameters()
{
	delete _xmlUserDoc._doc;
	_xmlUserDoc._doc = nullptr;
	delete _pXmlDoc._doc;
	_pXmlDoc._doc = nullptr;
	delete _pXmlUserStylerDoc._doc;
	_pXmlUserStylerDoc._doc = nullptr;
	delete _pXmlShortcutDoc;                 // Parameters.h:1816 (Phase 44)
	_pXmlShortcutDoc = nullptr;
}

// Parameters.cpp:1946-1970 — Phase 68. winmain.cpp:903 calls this on the second
// instance right before it hands its files to the first one: the process that is
// about to exit must not write config.xml / session.xml / stylers.xml on its way
// out, and every save* method here is guarded by `if (_doc)` (saveConfig_xml,
// Parameters.cpp:3789-3792), so releasing the parsed documents is what disables
// the whole exit-time write set. The port releases the documents it owns; the
// reference's _pXmlServerWhiteListDoc / _pXmlToolButtonsConfDoc /
// _pXmlContextMenuDoc / _pXmlTabContextMenuDoc have no port counterpart (the
// updater white-list is Tier-4, Phase 71; the tool-button and context-menu
// chapters are read by their own panels' loaders), and its
// `delete getInstancePointer()` is Tier-1 — see the header.
void NppParameters::destroyInstance()
{
	delete _pXmlDoc._doc;
	_pXmlDoc._doc = nullptr;
	delete _xmlUserDoc._doc;
	_xmlUserDoc._doc = nullptr;
	delete _pXmlUserStylerDoc._doc;
	_pXmlUserStylerDoc._doc = nullptr;

	// "delete _pXmlUserLangDoc; will be deleted in the vector"
	// (Parameters.cpp:1952) — userDefineLangs.xml's document is owned by the
	// vector entry that also appears as _pXmlUserLangDoc, so only the vector is
	// walked; the member is then nulled so no save can reach the freed pointer.
	for (const auto& l : _pXmlUserLangsDoc)
	{
		delete l._udlXmlDoc;
	}
	_pXmlUserLangsDoc.clear();
	_pXmlUserLangDoc._doc = nullptr;

	delete _pXmlNativeLangDoc;
	_pXmlNativeLangDoc = nullptr;
	delete _pXmlShortcutDoc;
	_pXmlShortcutDoc = nullptr;
}

// load() — the "config.xml : for per-user" chapter (Parameters.cpp:1493-1519).
void NppParameters::load()
{
	// Tier-2 user directory (see header): the reference derives it in the
	// ctor (%APPDATA%\Notepad++, CreateDirectory if missing).
	const std::wstring& userPath = nppAppDefaults()._userPath;
	if (!userPath.empty() && !nppDoesDirectoryExist(userPath.c_str()))
		::mkdir(wstring2string(userPath).c_str(), 0755);

	// Parameters.cpp:1376-1402 — Phase 58: "Detection cloud settings" (the
	// file Preferences ▸ Cloud & Link's setCloudChoice writes). The choice
	// file lives in the LOCAL settings folder — the reference's
	// getSettingsFolder recomputes %APPDATA%\Notepad++ on every call
	// (:1283-1295), so the port snapshots that folder here before any switch
	// and reads <folder>/cloud/choice from it. A valid choice redirects the
	// settings folder (the reference's _userPath = cloudChoiceStrW) before
	// langs.xml/config.xml are touched; a stale choice (unreadable content
	// or missing directory) drops the flag and keeps the local folder
	// verbatim. Tier-2: '/' separators + the nppDoes* existence pair.
	_localSettingsFolder = nppAppDefaults()._userPath;
	// Parameters.cpp:1360-1361 — "For PluginAdmin to launch the wingup with
	// UAC" (reference comment, verbatim): the reference's APPDATA-settings
	// branch marks the elevation flag because the installer directory may
	// need it to be written. The port is always in this branch — the
	// doLocalConf.xml local-mode alternative is Tier-4 (Debug Info: "Local
	// Conf mode: OFF", the port's settings folder is the app-support one,
	// Phase 21) — and the flag's only reader is the staged wingup launch
	// (shouldDoUAC → Process::run's verb choice, Tier-4 here; the flag is
	// still stored, Phase 71).
	setElevationRequired(true);
	std::wstring cloudChoicePath{_localSettingsFolder};
	pathAppend(cloudChoicePath, L"cloud");
	pathAppend(cloudChoicePath, L"choice");
	_isCloud = nppDoesFileExist(cloudChoicePath.c_str());
	if (_isCloud)
	{
		// Read cloud choice
		std::wstring cloudChoiceStrW = L"";
		bool bLoadingFailed = false;
		std::string cloudChoiceStr = getFileContent(cloudChoicePath.c_str(), &bLoadingFailed);
		if (!bLoadingFailed)
			cloudChoiceStrW = string2wstring(cloudChoiceStr); // the reference's SC_CP_UTF8 WcharMbcsConvertor hop

		if (!cloudChoiceStrW.empty() && nppDoesDirectoryExist(cloudChoiceStrW.c_str()))
		{
			nppAppDefaults()._userPath = cloudChoiceStrW;
			_nppGUI._cloudPath = cloudChoiceStrW;
			_initialCloudChoice = _nppGUI._cloudPath;
		}
		else
		{
			_isCloud = false;
		}
	}

	// Parameters.cpp:1404-1424 — Phase 68: "the 1st priority: custom settings
	// dir via command line argument" (`-settingsDir=`, parsed by NppCmdLine.cpp).
	// It runs after the cloud detection exactly as the reference does, so it wins
	// over the cloud choice; a directory that does not exist gets the box below
	// and is then *ignored* — the ladder falls through to the normal user
	// folder. The text is the reference's verbatim and is deliberately not
	// translatable: its own comment says the speaker is initialised only after
	// _userPath is settled (nativeLang.xml lives in _userPath), which is why the
	// reference calls darkMessageBoxW rather than the speaker's messageBox, and
	// why the port's seam here is a plain box handler instead of
	// NativeLangSpeaker's (see setPlainMessageBoxHandler in the header).
	// Tier-2: the box is host-shown; a headless run (no handler) skips it, like
	// every other box in this file.
	if (!_cmdSettingsDir.empty())
	{
		if (!nppDoesDirectoryExist(_cmdSettingsDir.c_str()))
		{
			if (_plainMsgBoxHandler)
			{
				std::wstring errMsg = L"The given path\r";
				errMsg += _cmdSettingsDir;
				errMsg += L"\nvia command line \"-settingsDir=\" is not a valid directory.\rThis argument will be ignored.";
				_plainMsgBoxHandler(errMsg, L"Invalid directory");
			}
		}
		else
		{
			nppAppDefaults()._userPath = _cmdSettingsDir;
			// "_sessionPath = _userPath; reset session path" (Parameters.cpp:1422).
			// The port's _sessionPath is rebuilt from _userPath by
			// loadSessionXml() (Parameters.cpp:432-433), which load() calls after
			// this block, so the reset happens there — the reference needs the
			// explicit assignment because its _sessionPath is filled in the ctor.
		}
	}

	// Parameters.cpp:1170-1172 — "Initialize current directory to startup
	// directory" (Phase 56). GetCurrentDirectory → getcwd (Tier-3), before the
	// config.xml read so the open/save dialogs have a value even when the file
	// is missing, exactly like the reference.
	{
		char cwd[PATH_MAX]{};
		if (::getcwd(cwd, sizeof(cwd) - 1))
			_currentDirectory = string2wstring(cwd);
	}

	// Parameters.cpp:1174-1178 — Notepad-compatibility mode: the module directory
	// ships asNotepad.xml (notepadStyleFile, Parameters.cpp:76) and the whole app
	// then behaves like a Notepad replacement. The reference computes it in the
	// NppParameters constructor; the port computes it here, next to the other
	// constructor-era state it derives from the process environment
	// (_currentDirectory above, _isAdminMode below), for the reason documented at
	// the top of load(). The module directory is the bundle's Resources folder
	// (Phase 35's _nppPath mapping); since a signed bundle seals that folder, the
	// user's settings directory is the second home (nppUserMarkerExists, Phase 81).
	//
	// The reference's neighbouring `_appdataNppDir.clear()` is Tier-4 (the %APPDATA%
	// probe has no macOS counterpart, see the _isCloud note above).
	{
		std::wstring notepadStylePath(nppAppDefaults()._nppPath);
		pathAppend(notepadStylePath, L"asNotepad.xml");
		_asNotepadStyle = (nppDoesFileExist(notepadStylePath.c_str()) == true) || nppUserMarkerExists(L"asNotepad.xml");
	}

	// Notepad_plus.cpp:230-238 — the elevation flag, read once here instead of
	// in the Notepad_plus constructor (Tier-2: geteuid() == 0 is the macOS
	// counterpart of the Administrators token group).
	_isAdminMode = (::geteuid() == 0);

	// langs.xml chapter (Parameters.cpp:1427-1493, Phase 35) — before
	// config.xml, exactly the reference's load() order (the language table
	// must exist before anything reads it).
	loadLangsXml();

	std::wstring configPath(userPath);
	pathAppend(configPath, L"config.xml");

	// CopyFile(config.model.xml) — Tier-4 dropped (Parameters.h header).
	_xmlUserDoc._path = configPath;
	_xmlUserDoc._doc = new NppXml::NewDocument();
	const bool loadOkay = NppXml::loadFile(_xmlUserDoc._doc, _xmlUserDoc._path.c_str());

	if (!loadOkay)
	{
		NppXml::createNewDeclaration(_xmlUserDoc._doc);
	}
	else
	{
		getUserParametersFromXmlTree();
	}

	// stylers.xml chapter (Parameters.cpp:1520-1563, Phase 37) — after
	// config.xml (the _themeName fallback reads the GUI state), before
	// session.xml, exactly the reference's load() order.
	loadStylersXml();

	// userDefineLang.xml chapter (Parameters.cpp:1568-1620, Phase 39) —
	// right after the stylers bootstrap, before session.xml, exactly the
	// reference's load() order.
	loadUserDefineLangs();

	// nativeLang.xml chapter (Parameters.cpp:1623-1656, Phase 61) — right
	// after the UDL bootstrap, before shortcuts.xml, exactly the reference's
	// load() order (the speaker init at Notepad_plus.cpp:197 reads the
	// document this chapter loads).
	loadNativeLangXml();

	// shortcuts.xml chapter (Parameters.cpp:1676-1727, Phase 44) — after
	// userDefineLang.xml, before session.xml, exactly the reference's load()
	// order (the saved macros must exist before the Macro menu is built).
	loadShortcutsXml();

	// contextMenu.xml + tabContextMenu.xml chapters (Parameters.cpp:1731-1768,
	// Phase 72) — right after shortcuts.xml, before session.xml, exactly the
	// reference's load() order. The chapters only read the files into documents
	// here: the item lists are resolved later, once the main menu exists
	// (Notepad_plus.cpp:709-712 → the dispatcher's boot seam), because the names
	// in the files are looked up in the real menu.
	loadContextMenuXmls();

	// session.xml chapter (Parameters.cpp:1828-1885, Phase 24) — runs after
	// config.xml so _rememberLastSession is the config-fed value.
	loadSessionXml();

	//-------------------------------------------------------------//
	// disableNppAutoUpdate.xml                                    //
	// This empty xml file is optional. If it exists, auto-update  //
	// will be disabled, even though WinGUp is present.            //
	//-------------------------------------------------------------//
	// Parameters.cpp:1933-1941 (Phase 71) — the same marker file, at the
	// same position: the very end of load(), right before the reference's
	// `return isAllLoaded`. Read from _nppPath (the reference's install
	// directory, here the bundle's Resources folder) and, since Phase 81,
	// also from the user's settings directory: a signed bundle seals its
	// Resources, so a sealed-only reading made the switch installer-only.
	{
		std::wstring disableNppAutoUpdatePath(nppAppDefaults()._nppPath);
		pathAppend(disableNppAutoUpdatePath, L"disableNppAutoUpdate.xml");
		_isNppAutoUpdateDisabled = (nppDoesFileExist(disableNppAutoUpdatePath.c_str()) == true) || nppUserMarkerExists(L"disableNppAutoUpdate.xml");
	}
}

// Parameters.cpp:1828-1885 — the session.xml chapter of load(). The user
// session file lives at <userPath>/session.xml (Tier-2 directory, same
// relative position as %APPDATA%\Notepad++\session.xml). Corruption falls
// back to the ".inCaseOfCorruption.bak" copy writeSession keeps: the
// reference swaps (ReplaceFile) or moves (MoveFileEx) it in — rename(2) is
// the same net effect on macOS (the corrupt file is discarded, the backup
// consumed; documented Tier-2).
void NppParameters::loadSessionXml()
{
	// PORT SEAM: the reference fills a fresh _session once per process; the
	// suite re-runs load() against redirected dirs (p21 pattern), so the
	// chapter starts from an empty accumulator instead of appending.
	_session = Session();

	_sessionPath = nppAppDefaults()._userPath;
	pathAppend(_sessionPath, L"session.xml");

	// Don't load session.xml if not required in order to speed up!! (reference comment)
	if (!nppAppDefaults()._rememberLastSession)
		return;

	NppXml::Document pXmlSessionDoc = new NppXml::NewDocument();
	bool loadOkay = NppXml::loadFile(pXmlSessionDoc, _sessionPath.c_str());
	if (loadOkay)
		loadOkay = getSessionFromXmlTree(pXmlSessionDoc, _session, _sessionPath, true);

	if (!loadOkay)
	{
		std::wstring sessionInCaseOfCorruption_bak = _sessionPath;
		sessionInCaseOfCorruption_bak += SESSION_BACKUP_EXT;
		if (nppDoesFileExist(sessionInCaseOfCorruption_bak.c_str()))
		{
			// ReplaceFile / MoveFileEx(REPLACE_EXISTING|COPY_ALLOWED|WRITE_THROUGH)
			// -> rename(2) (same volume by construction, replaces atomically).
			const bool bFileSwapOk = ::rename(wstring2string(sessionInCaseOfCorruption_bak).c_str(),
			                                  wstring2string(_sessionPath).c_str()) == 0;
			if (bFileSwapOk)
			{
				NppXml::Document pXmlSessionBackupDoc = new NppXml::NewDocument();
				loadOkay = NppXml::loadFile(pXmlSessionBackupDoc, _sessionPath.c_str());
				if (loadOkay)
					loadOkay = getSessionFromXmlTree(pXmlSessionBackupDoc, _session, _sessionPath, true);

				delete pXmlSessionBackupDoc;
			}
		}
	}

	delete pXmlSessionDoc;
}

// ---------------------------------------------------------------------------
// Phase 35 — the langs.xml chapter + the language definition table.
// Reference: Parameters.cpp:1427-1493 (load), :2157 (getLangKeywordsFromXmlTree),
// :2196 (updateFromModelXml), :2333 (updateLangXml), :5986
// (feedKeyWordsParameters), :675 (getKwClassFromName), :5767
// (getLangIDFromStr), :4459 (getLangFromExt).
// Tier mapping (docs/PLATFORM_MAPPING.md "Language definitions"):
//   • CopyFile(model, user, FALSE)          -> copyModelFile() below (Tier-2)
//   • GetFileAttributesEx size==0 probe     -> nppGetFileAttributesEx (Tier-2)
//   • fileTimeToYMD                         -> nppFileTimeToYMD (Tier-3)
//   • NativeLangSpeaker/darkMessageBoxW     -> host seam (Tier-3; a null
//     host in headless runs skips the box, same as the session error boxes)
//   • plugins/externallexers/*.xml scan     -> deferred (plugin system; the
//     reference's table is equally empty without those files)
//   • the styles case of updateFromModelXml -> live since Phase 37 (the
//     stylers document + writeStyles landed with the stylers chapter below)
// ---------------------------------------------------------------------------

// CopyFile(modelLangsPath, langs_xml_path, FALSE) — bFailIfExists FALSE
// (overwrite allowed), directory preserved (both paths live in dirs that
// already exist). Tier-2: plain stream copy; the reference's byte-for-byte
// result is the model file verbatim.
static bool copyModelFile(const std::wstring& from, const std::wstring& to)
{
	std::ifstream in(std::string(from.begin(), from.end()), std::ios::binary);
	std::ofstream out(std::string(to.begin(), to.end()), std::ios::binary | std::ios::trunc);
	if (!in || !out)
		return false;
	out << in.rdbuf();
	return static_cast<bool>(out);
}

// Parameters.cpp:1427-1493 — the langs.xml chapter of load(), verbatim flow.
void NppParameters::loadLangsXml()
{
	// PORT SEAM: the reference fills a fresh _langList once per process; the
	// suite re-runs load() against redirected dirs (p21 pattern), so the
	// chapter starts from an empty table instead of appending (same shape
	// as loadSessionXml's _session reset).
	resetLangList();

	const std::wstring& userPath = nppAppDefaults()._userPath;
	const std::wstring& nppPath = nppAppDefaults()._nppPath;

	std::wstring langs_xml_path(userPath);
	pathAppend(langs_xml_path, L"langs.xml");

	std::wstring modelLangsPath(nppPath);
	pathAppend(modelLangsPath, L"langs.model.xml");

	bool doRecover = false;
	if (nppDoesFileExist(langs_xml_path.c_str()))
	{
		NppFileAttributeData attributes{};
		attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		if (nppGetFileAttributesEx(langs_xml_path.c_str(), attributes))
		{
			if (attributes.nFileSize == 0)
			{
				// "Load langs.xml failed!\rDo you want to recover your
				// langs.xml?" — reference :1444-1456 (NativeLangSpeaker
				// first, darkMessageBoxW fallback; the port has one host
				// seam; null host = box skipped, doRecover stays false —
				// the reference's NO answer branch).
				if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
					doRecover = host->messageBoxYesNo(
						L"Load langs.xml failed!\rDo you want to recover your langs.xml?",
						L"Configurator") == 6 /*IDYES*/;
			}
		}
	}
	else
		doRecover = true;

	if (doRecover)
		copyModelFile(modelLangsPath, langs_xml_path);

	// PORT SEAM: the reference assigns _pXmlDoc._doc once per process (load()
	// runs once on a fresh singleton); the port's suite re-runs this chapter
	// against redirected paths, so the previous document is released here.
	delete _pXmlDoc._doc;
	_pXmlDoc._path = langs_xml_path;
	_pXmlDoc._doc = new NppXml::NewDocument();

	const bool loadOkay = NppXml::loadFile(_pXmlDoc._doc, _pXmlDoc._path.c_str());
	if (!loadOkay)
	{
		// "Load langs.xml failed!" — reference :1473-1486; its isAllLoaded
		// = false effect (table stays empty, the app keeps the L_TEXT-only
		// fallback) is what a null _pXmlDoc._doc yields in the port.
		if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
			host->messageBoxOk(L"Load langs.xml failed!", L"Configurator");

		delete _pXmlDoc._doc;
		_pXmlDoc._doc = nullptr;
	}
	else
		getLangKeywordsFromXmlTree();
}

// Parameters.cpp:2157 — verbatim.
void NppParameters::getLangKeywordsFromXmlTree()
{
	NppXml::Element root = NppXml::firstChildElement(_pXmlDoc._doc, "NotepadPlus");
	if (!root) return;
	updateFromModelXml(root, ConfXml::lang);	// updateKeyWordsFromModelXml(root);
	feedKeyWordsParameters(root);
}

// Parameters.cpp:675 — getKwClassFromName, verbatim (KEYWORDSET_MAX from
// Scintilla.h:1215; the digit branch stays in range because the name is a
// single '0'..'8' character, well inside Lang's NB_LIST = 20 slots).
static int getKwClassFromName(const char* str)
{
	if(!str) return -1;
	if (std::strcmp(str, "instre1") == 0) return LANG_INDEX_INSTR;
	if (std::strcmp(str, "instre2") == 0) return LANG_INDEX_INSTR2;
	if (std::strcmp(str, "type1") == 0) return LANG_INDEX_TYPE;
	if (std::strcmp(str, "type2") == 0) return LANG_INDEX_TYPE2;
	if (std::strcmp(str, "type3") == 0) return LANG_INDEX_TYPE3;
	if (std::strcmp(str, "type4") == 0) return LANG_INDEX_TYPE4;
	if (std::strcmp(str, "type5") == 0) return LANG_INDEX_TYPE5;
	if (std::strcmp(str, "type6") == 0) return LANG_INDEX_TYPE6;
	if (std::strcmp(str, "type7") == 0) return LANG_INDEX_TYPE7;
	if (std::strcmp(str, "substyle1") == 0) return LANG_INDEX_SUBSTYLE1;
	if (std::strcmp(str, "substyle2") == 0) return LANG_INDEX_SUBSTYLE2;
	if (std::strcmp(str, "substyle3") == 0) return LANG_INDEX_SUBSTYLE3;
	if (std::strcmp(str, "substyle4") == 0) return LANG_INDEX_SUBSTYLE4;
	if (std::strcmp(str, "substyle5") == 0) return LANG_INDEX_SUBSTYLE5;
	if (std::strcmp(str, "substyle6") == 0) return LANG_INDEX_SUBSTYLE6;
	if (std::strcmp(str, "substyle7") == 0) return LANG_INDEX_SUBSTYLE7;
	if (std::strcmp(str, "substyle8") == 0) return LANG_INDEX_SUBSTYLE8;

	if ((str[1] == '\0') && (str[0] >= '0') && (str[0] <= '8')) // up to KEYWORDSET_MAX
		return str[0] - '0';

	return -1;
}

// Parameters.cpp:5986 — feedKeyWordsParameters, verbatim.
void NppParameters::feedKeyWordsParameters(const NppXml::Element& element)
{
	NppXml::Element langRoot = NppXml::firstChildElement(element, "Languages");
	if (!langRoot)
		return;

	for (NppXml::Element langNode = NppXml::firstChildElement(langRoot, "Language");
		langNode;
		langNode = NppXml::nextSiblingElement(langNode, "Language"))
	{
		if (_nbLang < NB_LANG)
		{
			const char* name = NppXml::attribute(langNode, "name");
			if (name)
			{
				const std::wstring wsName = string2wstring(name);
				const std::wstring wsExt = string2wstring(NppXml::attribute(langNode, "ext", ""));

				const int tabSettings = NppXml::intAttribute(langNode, "tabSettings", -1);
				const bool isBackspaceUnindent = getBoolAttribute(langNode, "backspaceUnindent");

				_langList[_nbLang] = std::make_unique<Lang>(
					getLangIDFromStr(wsName.c_str()),
					wsName.c_str(),
					wsExt.c_str(),
					NppXml::attribute(langNode, "commentLine", ""),
					NppXml::attribute(langNode, "commentStart", ""),
					NppXml::attribute(langNode, "commentEnd", ""),
					tabSettings,
					isBackspaceUnindent);

				for (NppXml::Element kwNode = NppXml::firstChildElement(langNode, "Keywords");
					kwNode;
					kwNode = NppXml::nextSiblingElement(kwNode, "Keywords"))
				{
					const char* indexName = NppXml::attribute(kwNode, "name");
					NppXml::Node kwVal = NppXml::firstChild(kwNode);
					std::string keyWords;
					if (indexName && kwVal)
						keyWords = NppXml::getValue(kwVal);

					const int i = getKwClassFromName(indexName);

					if (!keyWords.empty() && i >= 0 && i <= KEYWORDSET_MAX)
					{
						_langList[_nbLang]->setWords(keyWords.c_str(), i);
					}
				}
				++_nbLang;
			}
		}
	}
}

// Parameters.cpp:5767 — getLangIDFromStr, verbatim. The external-lexer
// branch keeps the reference's shape against the empty table (the
// plugins/externallexers loader is plugin-system territory; without those
// files the reference returns L_TEXT for unknown names exactly like here).
LangType NppParameters::getLangIDFromStr(const wchar_t *langName)
{
	int lang = static_cast<int>(L_TEXT);
	for (; lang < static_cast<int>(L_EXTERNAL); ++lang)
	{
		const wchar_t* name = nppLangNameInfoArray[lang]._langName;
		if (std::wcscmp(name, langName) == 0) //found lang?
		{
			return static_cast<LangType>(lang);
		}
	}

	//Cannot find language, check if its an external one

	auto l = static_cast<LangType>(lang);
	if (l == L_EXTERNAL) //try find external lexer
	{
		int id = NppParameters::getInstance().getExternalLangIndexFromName(langName);
		if (id != -1) return static_cast<LangType>(id + static_cast<int>(L_EXTERNAL));
	}

	return L_TEXT;
}

// Parameters.cpp:4459 — getLangFromExt, verbatim. The styler user-ext loop
// reads the LexerStylerArray seam (0 entries until the Phase 37 stylers
// loader — the reference's state before stylers.xml is fed); the language
// loop runs back-to-front so languages later in langs.xml win on shared
// extensions.
LangType NppParameters::getLangFromExt(const wchar_t *ext)
{
	// first check a user defined extensions for styles
	for (size_t i = 0 ; i < nppGetNbLexerStylers(); ++i)
	{
		const wchar_t *extList = nppGetLexerStylerUserExt(i);

		if (extList && isInList(ext, extList))
			return getLangIDFromStr(nppGetLexerStylerName(i));
	}

	// then check languages extensions
	int i = getNbLang() - 1;
	while (i >= 0)
	{
		const Lang* l = getLangFromIndex(i--);
		const wchar_t *defList = l->getDefaultExtList();

		if (defList[0] && isInList(ext, defList))
			return l->getLangID();
	}
	return L_TEXT;
}

// Parameters.cpp:9516-9525 — getLangNameInfoFromNameID, verbatim modulo the
// table's home (ScintillaEditView::_langNameInfoArray → the free
// nppLangNameInfoArray, NppLangNames.h) and the loop form (a C array cannot be
// range-for'd). A miss returns the default-constructed row, whose _shortName is
// null — the caller's skip test (preferenceDlg.cpp:4348).
LanguageNameInfo NppParameters::getLangNameInfoFromNameID(const std::wstring& langNameID)
{
	for (size_t i = 0; i <= static_cast<size_t>(L_EXTERNAL); ++i)
	{
		const LanguageNameInfo& lnf = nppLangNameInfoArray[i];
		if (lnf._langName && langNameID == lnf._langName)
			return lnf;
	}
	return LanguageNameInfo{};
}

// Parameters.cpp:2196 — updateFromModelXml, verbatim for both cases
// (GetFileAttributesExW -> nppGetFileAttributesEx, fileTimeToYMD ->
// nppFileTimeToYMD; the styles half arrived with the Phase 37 stylers
// loader — updateStylesXml + writeStyles).
bool NppParameters::updateFromModelXml(NppXml::Element& rootUser, ConfXml whichConf)
{
	// Determine conf-specific information first
	std::wstring modelXmlFilename;
	NppXml::Document pXmlDocument = nullptr;
	std::string mainElementName;
	std::wstring docPath;
	switch (whichConf)
	{
		case ConfXml::lang:
		{
			modelXmlFilename = L"langs.model.xml";
			pXmlDocument = _pXmlDoc._doc;
			docPath = _pXmlDoc._path;
			mainElementName = "Languages";
			break;
		}
		case ConfXml::styles:
		{
			modelXmlFilename = L"stylers.model.xml";
			pXmlDocument = _pXmlUserStylerDoc._doc;
			docPath = _pXmlUserStylerDoc._path;
			mainElementName = "LexerStyles";
			break;
		}
		default:
		{
			// if it's an unknown config file, return immediately, as there's nothing to do
			return false;
		}
	}

	// Need the name of the XML model document
	std::wstring modelXmlPath(nppAppDefaults()._nppPath);
	pathAppend(modelXmlPath, modelXmlFilename);

	// compare the *.model.xml's filesystem "modified" timestamp (date only) to the value stored in the user file modelFileLastModifiedDate attribute
	const int userModelLastModifDate = NppXml::intAttribute(rootUser, "modelFileLastModifiedDate", 0);

	// read the actual timestamp from the model file; if there's a problem reading the attributes, just exit out (don't need to warn the user, since the main XML has already been loaded)
	NppFileAttributeData attributes{};
	if (!nppGetFileAttributesEx(modelXmlPath.c_str(), attributes))
		return false;

	int modifiedDate = 0;
	if (!nppFileTimeToYMD(attributes.ftLastWriteTime, modifiedDate))
		return false;

	// if modifiedDate is not later than user stored model timestamp, no need to check more.
	// Note: in case of absence of attribute "modelModifDate", userModelModifTimestamp will be 0
	if (userModelLastModifDate >= modifiedDate)
		return false;

	// update immediately the modelModifDate stored in the active XML
	NppXml::setAttribute(rootUser, "modelFileLastModifiedDate", modifiedDate);

	// At this point, need to parse the model file
	// if there's a problem loading the model XML, just exit out (don't need to warn the user, since the main XML has already been loaded
	// the same logic will be used for any other errors while trying to do this XML merge)
	NppXml::Document pXmlModel = new NppXml::NewDocument();

	auto handleErrorThenExit = [&]() {
		switch (whichConf)
		{
			case ConfXml::lang:
			{
				static_cast<void>(NppXml::saveFile(pXmlDocument, docPath.c_str()));
				break;
			}
			case ConfXml::styles:
			{
				writeStyles(_lexerStylerVect, _widgetStyleArray);
				break;
			}
		}

		delete pXmlModel;
		return false;
	};

	if (!NppXml::loadFile(pXmlModel, modelXmlPath.c_str()))
	{
		return handleErrorThenExit();
	}

	NppXml::Element rootModel = NppXml::firstChildElement(pXmlModel, "NotepadPlus");
	if (!rootModel)
	{
		return handleErrorThenExit();
	}

	// compare the *.model.xml's modelDate to that of the active XML
	const int v_model = NppXml::intAttribute(rootModel, "modelDate", 0);

	if (v_model == 0) // in case modelDate is absent in *.model.xml, no update will happen
	{
		return handleErrorThenExit();
	}

	const int v_user = NppXml::intAttribute(rootUser, "modelDate", 0);

	// v_user is 0 when "modelDate" is absent.
	if (v_user >= v_model)
	{
		return handleErrorThenExit();
	}

	// update (or add) the modelDate stored in the active XML
	NppXml::setAttribute(rootUser, "modelDate", v_model);

	// get the main internal <Languages> element from both user and model
	NppXml::Element mainElemUser = NppXml::firstChildElement(rootUser, mainElementName.c_str());
	NppXml::Element mainElemModel = NppXml::firstChildElement(rootModel, mainElementName.c_str());
	if (!mainElemUser || !mainElemModel)
	{
		return handleErrorThenExit();
	}

	switch (whichConf)
	{
		case ConfXml::lang:
		{
			updateLangXml(mainElemUser, mainElemModel);
			static_cast<void>(NppXml::saveFile(pXmlDocument, docPath.c_str()));
			break;
		}
		case ConfXml::styles:
		{
			updateStylesXml(rootUser, docPath, rootModel, mainElemUser, mainElemModel);
			writeStyles(_lexerStylerVect, _widgetStyleArray);
			break;
		}
	}

	delete pXmlModel;
	return true;
}

// Parameters.cpp:2333 — updateLangXml, verbatim (pure pugixml + std::map /
// istringstream / sort, no platform calls).
void NppParameters::updateLangXml(NppXml::Element& mainElemUser, const NppXml::Element& mainElemModel)
{
	// map each of the user-file's languages -> element-pointer, to keep track of the languages already in the user-file
	std::map<std::string, NppXml::Element> mapUserLanguages{};
	for (NppXml::Element langFromUser = NppXml::firstChildElement(mainElemUser, "Language");
		langFromUser;
		langFromUser = NppXml::nextSiblingElement(langFromUser, "Language"))
	{
		const char* languageName = NppXml::attribute(langFromUser, "name");
		if (languageName)
			mapUserLanguages[languageName] = langFromUser;
	}

	// for each language in the Model,
	for (NppXml::Element langFromModel = NppXml::firstChildElement(mainElemModel, "Language");
		langFromModel;
		langFromModel = NppXml::nextSiblingElement(langFromModel, "Language"))
	{
		std::string modelLanguageName = NppXml::attribute(langFromModel, "name", "");
		if (modelLanguageName.empty())
			continue;

		// see if language already exists in UserLanguages
		if (mapUserLanguages.contains(modelLanguageName))
		{
			// if so, see if I need to update individual entries

			// first, enumerate each keywords name -> element pointer, so I know what's already there
			std::map<std::string, NppXml::Element> mapUserKeywords{};
			for (NppXml::Element keywordsFromUser = NppXml::firstChildElement(mapUserLanguages[modelLanguageName], "Keywords");
				keywordsFromUser;
				keywordsFromUser = NppXml::nextSiblingElement(keywordsFromUser, "Keywords"))
			{
				const char* keywordsName = NppXml::attribute(keywordsFromUser, "name");
				if (keywordsName)
					mapUserKeywords[keywordsName] = keywordsFromUser;
			}

			// then, for each Keywords entry in the model, check to see if it already exists in the user list
			for (NppXml::Element keywordsFromModel = NppXml::firstChildElement(langFromModel, "Keywords");
				keywordsFromModel;
				keywordsFromModel = NppXml::nextSiblingElement(keywordsFromModel, "Keywords"))
			{
				const char* modelKwName = NppXml::attribute(keywordsFromModel, "name");
				std::string modelKeywordsName = modelKwName ? modelKwName : "";
				if (modelKeywordsName.empty())
					continue;

				// does this Keywords element exist in User already?
				if (mapUserKeywords.contains(modelKeywordsName))
				{
					// if Keywords element in user langs.xml, need to check to see if any words are missing from its contents

					// start by extracting the list of words in the user version of this Keywords element
					NppXml::Node pKwsValue = NppXml::firstChild(mapUserKeywords[modelKeywordsName]);
					std::string sText = pKwsValue ? NppXml::getValue(pKwsValue) : "";
					std::vector<std::string> vsUserWords{};
					std::map<std::string, bool> mapUserWords{};
					if (!sText.empty())
					{
						std::string sToken;
						std::istringstream strm(sText);
						while (strm >> sToken)
						{
							vsUserWords.push_back(sToken);
							mapUserWords[sToken] = true;
						}
					}

					// then go through each word in the model, and add it to the list if it's not already there
					int nWordsAdded = 0;
					NppXml::Node pKwsValueModel = NppXml::firstChild(keywordsFromModel);
					std::string sTextModel = pKwsValueModel ? NppXml::getValue(pKwsValueModel) : "";
					if (!pKwsValue)
					{
						if (pKwsValueModel)
						{
							NppXml::insertEndChild(mapUserKeywords[modelKeywordsName], pKwsValueModel);
						}
					}
					else
					{
						if (!sTextModel.empty())
						{
							std::string sToken;
							std::istringstream strm(sTextModel);
							while (strm >> sToken)
							{
								if (!mapUserWords.contains(sToken))
								{
									vsUserWords.push_back(sToken);
									++nWordsAdded;
								}
							}
						}

						// if there were any words added to the list, need to update the element contents
						if (nWordsAdded)
						{
							// sort the words in standard case-sensitive alphabetical order
							std::sort(vsUserWords.begin(), vsUserWords.end());

							// convert that list into space-separated string, with at most 8000 characters per line
							size_t lineLength = 0;
							static constexpr size_t maxLineLength = 8000;
							bool first = true;
							std::string sOutputWords;
							for (const auto& sWord : vsUserWords)
							{
								if (!first)
								{
									// space between words
									sOutputWords += " ";
									lineLength += 1;
								}
								first = false;

								if (lineLength + sWord.length() >= maxLineLength)
								{
									// start next line
									lineLength = 0;
									sOutputWords += "\n                ";
								}

								// add this word to the output string
								sOutputWords += sWord;
								lineLength += sWord.length();
							}

							// and update the XML's value
							NppXml::setValue(pKwsValue, sOutputWords);
						}
					}
				}
				else
				{
					// if this Keywords element doesn't exist in user list, need to clone it from model to the right parent language in the user list
					NppXml::insertEndChild(mapUserLanguages[modelLanguageName], keywordsFromModel);
				}
			}

			// Also, since <Language name="..." ...> can have other attributes, need to check to make sure that
			// the user langs copy of language isn't missing any of the attributes from the model
			NppXml::Element thisLanguageFromUser = mapUserLanguages[modelLanguageName];
			for (NppXml::Attribute attrModel = NppXml::firstAttribute(langFromModel);
				attrModel;
				attrModel = NppXml::next(attrModel))
			{
				// if attribute not in user, need to add it (but leave it alone if the user-langs has it, but is just an empty string, because that's intentionally blank)
				const char* attrName = NppXml::getName(attrModel);
				const char* pcUserValue = NppXml::attribute(thisLanguageFromUser, attrName);
				if (!pcUserValue)
					NppXml::setAttribute(thisLanguageFromUser, attrName, NppXml::getValue(attrModel));
				else if (std::strcmp(attrName, "ext") == 0)
				{
					// Get both user and model values for the ext attribute
					std::string sExtValues = std::string(pcUserValue) + " " + NppXml::getValue(attrModel);
					std::string sExtUpdated;
					std::map<std::string, bool> isExtDone{};
					std::string sToken;
					std::istringstream strm(sExtValues);
					while (strm >> sToken)
					{
						if (!isExtDone.contains(sToken))
						{
							if (!sExtUpdated.empty())
								sExtUpdated += " ";
							sExtUpdated += sToken;
							isExtDone[sToken] = true;
						}
					}
					NppXml::setAttribute(thisLanguageFromUser, attrName, sExtUpdated);
				}
			}
		}
		else
		{
			// otherwise, since Language doesn't exist in User Languages, need to duplicate/clone from model to user-langs structure
			NppXml::insertEndChild(mainElemUser, langFromModel);
		}
	}

	return;
}

// Parameters.cpp:2858 — slimmed to the Phase-21 section; the feed* family
// (GUIParameters 43, FindHistoryParameters 25, ProjectPanels/FileBrowser
// 30-32, ColumnEditor 30) joins here in its own phase. The History
// erase/recreate dance is kept verbatim: the in-memory document loses the
// loaded <History> so saveLRFL can rebuild it from the live list.
bool NppParameters::getUserParametersFromXmlTree()
{
	if (!_xmlUserDoc._doc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!root)
		return false;

	// Phase-24 slice of the reference's GUIConfig loop (Parameters.cpp:6226-
	// 6234 + 6756-6767): only the session/snapshot fields. The rest of the
	// <GUIConfig> family lands with the Preferences phase (43); untouched
	// nodes survive saveConfig_xml as-is (the whole tree round-trips).
	for (NppXml::Element childNode = NppXml::firstChildElement(root, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (!nm)
			continue;

		// Parameters.cpp:6173-6202 — <GUIConfig name="Auto-detection">
		// yes|auto|Update2End|autoUpdate2End (+ the *Old all-files variants)
		// </GUIConfig> (Phase 58, the MISC page's File Status Auto-Detection
		// combo). The port's _fileAutoDetection lives in NppAppDefaults (the
		// file-monitor seam reads it — a documented layout precedent, same as
		// isFolderDroppedOpenFiles below), and the value's cd* bit algebra is
		// the reference's, verbatim, unknown values included: "no" falls to
		// the cdDisabled branch.
		if (std::strcmp(nm, "Auto-detection") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
				{
					if (std::strcmp(val, "yesOld") == 0) // Enable auto-detection for all files (old default behavior)
						nppAppDefaults()._fileAutoDetection = cdEnabled4AllFiles;
					else if (std::strcmp(val, "autoOld") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4AllFiles | cdAutoUpdate);
					else if (std::strcmp(val, "Update2EndOld") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4AllFiles | cdGo2end);
					else if (std::strcmp(val, "autoUpdate2EndOld") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4AllFiles | cdAutoUpdate | cdGo2end);
					else if (std::strcmp(val, "yes") == 0) // Enable auto-detection for the current file only (new default behavior)
						nppAppDefaults()._fileAutoDetection = cdEnabled4CurrentFile;
					else if (std::strcmp(val, "auto") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4CurrentFile | cdAutoUpdate);
					else if (std::strcmp(val, "Update2End") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4CurrentFile | cdGo2end);
					else if (std::strcmp(val, "autoUpdate2End") == 0)
						nppAppDefaults()._fileAutoDetection = (cdEnabled4CurrentFile | cdAutoUpdate | cdGo2end);
					else //(std::strcmp(val, "no") == 0)
						nppAppDefaults()._fileAutoDetection = cdDisabled;
				}
			}
		}
		// Parameters.cpp:6203-6223 — <GUIConfig name="TrayIcon">0|no|1|yes|2|3
		// </GUIConfig> (Phase 58, the MISC page's system-tray combo). Since Phase 70
		// the value is live: it decides which window button hides the app to the
		// menu-bar item (NppBigSwitch.cpp:3124-3125 against traySysCommand:).
		else if (std::strcmp(nm, "TrayIcon") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
				{
					if (std::strcmp(val, "no") == 0 || std::strcmp(val, "0") == 0)
						_nppGUI._isMinimizedToTray = sta_none;
					else if (std::strcmp(val, "yes") == 0 || std::strcmp(val, "1") == 0)
						_nppGUI._isMinimizedToTray = sta_minimize;
					else if (std::strcmp(val, "2") == 0)
						_nppGUI._isMinimizedToTray = sta_close;
					else if (std::strcmp(val, "3") == 0)
						_nppGUI._isMinimizedToTray = sta_minimize_close;
					else
						_nppGUI._isMinimizedToTray = sta_none;
				}
			}
		}
		// <GUIConfig name="RememberLastSession">yes</GUIConfig>
		else if (std::strcmp(nm, "RememberLastSession") == 0)
			nppAppDefaults()._rememberLastSession = getBoolChildTextNode(childNode, nppAppDefaults()._rememberLastSession);
		// <GUIConfig name="KeepSessionAbsentFileEntries">no</GUIConfig>
		else if (std::strcmp(nm, "KeepSessionAbsentFileEntries") == 0)
			nppAppDefaults()._keepSessionAbsentFileEntries = getBoolChildTextNode(childNode, nppAppDefaults()._keepSessionAbsentFileEntries);
		// Parameters.cpp:6235-6238 — <GUIConfig name="DetectEncoding">yes
		// </GUIConfig> (Phase 58, the MISC page's "Autodetect character
		// encoding" checkbox; the encoding-detection engine has consulted
		// NppAppDefaults._detectEncoding since Phase 22).
		else if (std::strcmp(nm, "DetectEncoding") == 0)
			nppAppDefaults()._detectEncoding = getBoolChildTextNode(childNode, nppAppDefaults()._detectEncoding);
		// Parameters.cpp:6240-6243 — <GUIConfig name="SaveAllConfirm">yes
		// </GUIConfig> (Phase 58, the MISC page's "Enable Save All confirm
		// dialog" checkbox, consumed by the Save All prompt gate).
		else if (std::strcmp(nm, "SaveAllConfirm") == 0)
			nppAppDefaults()._saveAllConfirm = getBoolChildTextNode(childNode, nppAppDefaults()._saveAllConfirm);
		else if (std::strcmp(nm, "Backup") == 0)
		{
			// Parameters.cpp:6755-6768 — <GUIConfig name="Backup" action="0"
			// useCustumDir="no" dir="" isSnapshotMode="yes"
			// snapshotBackupTiming="7000" />. Phase 24 delivered the snapshot
			// pair; Phase 57's Backup page adds the backup-on-save trio. The
			// three targets live in NppAppDefaults (the port's NppGUI
			// stand-in — see NppAppDefaults.h:246-248), and the bak_none..
			// bak_verbose range gate is the reference's own.
			{
				using enum BackupFeature;
				nppAppDefaults()._backup = getRangeDefaultAttribute(childNode, "action", bak_none, bak_verbose, nppAppDefaults()._backup);
			}

			nppAppDefaults()._useDir = getBoolAttribute(childNode, "useCustumDir");
			nppAppDefaults()._backupDir = string2wstring(NppXml::attribute(childNode, "dir", ""));

			nppAppDefaults()._isSnapshotMode = getBoolAttribute(childNode, "isSnapshotMode", nppAppDefaults()._isSnapshotMode);
			nppAppDefaults()._snapshotBackupTiming = static_cast<size_t>(NppXml::uint64Attribute(childNode, "snapshotBackupTiming", nppAppDefaults()._snapshotBackupTiming));
		}
		// Parameters.cpp:6476-6508 — <GUIConfig name="FindWindowPosition"
		// left="0" top="0" right="0" bottom="0" isLessModeOn="no" /> (Phase
		// 25). The reference's nested attribute-gate + revert-to-oldRect on
		// an incomplete node is verbatim.
		else if (std::strcmp(nm, "FindWindowPosition") == 0)
		{
			NppDockRect oldRect = _nppGUI._findWindowPos;
			bool incomplete = true;

			if (const char* val = NppXml::attribute(childNode, "left"); val)
			{
				_nppGUI._findWindowPos.left = std::stoi(val);

				if (val = NppXml::attribute(childNode, "top"); val)
				{
					_nppGUI._findWindowPos.top = std::stoi(val);

					if (val = NppXml::attribute(childNode, "right"); val)
					{
						_nppGUI._findWindowPos.right = std::stoi(val);

						if (val = NppXml::attribute(childNode, "bottom"); val)
						{
							_nppGUI._findWindowPos.bottom = std::stoi(val);
							incomplete = false;
						}
					}
				}
			}
			if (incomplete)
			{
				_nppGUI._findWindowPos = oldRect;
			}

			_nppGUI._findWindowLessMode = getBoolAttribute(childNode, "isLessModeOn");
		}
		// Parameters.cpp:6510-6516 — <GUIConfig name="FinderConfig"
		// wrappedLines="no" purgeBeforeEverySearch="no"
		// showOnlyOneEntryPerFoundLine="yes"
		// FiF_ignoreunsavedChangesInOpenedFiles="no" /> (Phase 28).
		else if (std::strcmp(nm, "FinderConfig") == 0)
		{
			_nppGUI._finderLinesAreCurrentlyWrapped = getBoolAttribute(childNode, "wrappedLines");
			_nppGUI._finderPurgeBeforeEverySearch = getBoolAttribute(childNode, "purgeBeforeEverySearch");
			_nppGUI._finderShowOnlyOneEntryPerFoundLine = getBoolAttribute(childNode, "showOnlyOneEntryPerFoundLine", _nppGUI._finderShowOnlyOneEntryPerFoundLine);
			_nppGUI._fif_ignoreunsavedChangesInOpenedFiles = getBoolAttribute(childNode, "FiF_ignoreunsavedChangesInOpenedFiles", _nppGUI._fif_ignoreunsavedChangesInOpenedFiles);
		}
		// Parameters.cpp:6245-6272 — <GUIConfig name="MaintainIndent">1</GUI-
		// Config> (Phase 56, Preferences ▸ Indentation). The reference's typo-
		// alias branch and the "yes"/"no" retro values are kept verbatim, the
		// unknown-value → autoIndent_advanced fall-through included.
		else if (std::strcmp(nm, "MaintainIndent") == 0 ||
			std::strcmp(nm, "MaitainIndent") == 0) // typo - kept for the compatibility reason
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
				{
					// the retro-compatibility with the old values
					if (std::strcmp(val, "yes") == 0)
						_nppGUI._maintainIndent = autoIndent_advanced;
					else if (std::strcmp(val, "no") == 0)
						_nppGUI._maintainIndent = autoIndent_none;

					// the treatment of the new values
					else if (std::strcmp(val, "0") == 0)
						_nppGUI._maintainIndent = autoIndent_none;
					else if (std::strcmp(val, "1") == 0)
						_nppGUI._maintainIndent = autoIndent_advanced;
					else if (std::strcmp(val, "2") == 0)
						_nppGUI._maintainIndent = autoIndent_basic;
					else // other values will be ignored - use the default value
						_nppGUI._maintainIndent = autoIndent_advanced;
				}
			}
		}
		// Parameters.cpp:6273-6279 — <GUIConfig name="MarkAll"
		// matchCase="no" wholeWordOnly="yes" /> (Phase 29).
		else if (std::strcmp(nm, "MarkAll") == 0)
		{
			_nppGUI._markAllCaseSensitive = getBoolAttribute(childNode, "matchCase");
			_nppGUI._markAllWordOnly = getBoolAttribute(childNode, "wholeWordOnly", _nppGUI._markAllWordOnly);
		}
		// Parameters.cpp:6280-6292 — <GUIConfig name="SmartHighLight" matchCase=
		// "no" wholeWordOnly="yes" useFindSettings="no" onAnotherView="no">yes
		// </GUIConfig> (Phase 56, Preferences ▸ Highlighting). The whole
		// attribute half is inside the "has a text child" gate, so a chapter
		// written as an empty element leaves every flag at its default — the
		// reference's quirk, kept.
		else if (std::strcmp(nm, "SmartHighLight") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				_nppGUI._enableSmartHilite = getBoolChildTextNode(childNode, _nppGUI._enableSmartHilite);

				_nppGUI._smartHiliteCaseSensitive = getBoolAttribute(childNode, "matchCase");
				_nppGUI._smartHiliteWordOnly = getBoolAttribute(childNode, "wholeWordOnly", _nppGUI._smartHiliteWordOnly);
				_nppGUI._smartHiliteUseFindSettings = getBoolAttribute(childNode, "useFindSettings");
				_nppGUI._smartHiliteOnAnotherView = getBoolAttribute(childNode, "onAnotherView");
			}
		}
		// Parameters.cpp:6293-6303 — <GUIConfig name="TagsMatchHighLight"
		// TagAttrHighLight="yes" HighLightNonHtmlZone="no">yes</GUIConfig>
		// (Phase 56, same text-child gate).
		else if (std::strcmp(nm, "TagsMatchHighLight") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				_nppGUI._enableTagsMatchHilite = getBoolChildTextNode(childNode, _nppGUI._enableTagsMatchHilite);
				_nppGUI._enableTagAttrsHilite = getBoolAttribute(childNode, "TagAttrHighLight", _nppGUI._enableTagAttrsHilite);
				_nppGUI._enableHiliteNonHTMLZone = getBoolAttribute(childNode, "HighLightNonHtmlZone");
			}
		}
		// Parameters.cpp:6303-6306 — <GUIConfig name="TaskList">yes</GUIConfig>
		// (Phase 58, the MISC page's Document Switcher checkbox).
		else if (std::strcmp(nm, "TaskList") == 0)
		{
			_nppGUI._doTaskList = getBoolChildTextNode(childNode, _nppGUI._doTaskList);
		}
		// Parameters.cpp:6307-6310 — <GUIConfig name="MRU">yes</GUIConfig>
		// (Phase 58, the MISC page's "Enable MRU behaviour" checkbox).
		else if (std::strcmp(nm, "MRU") == 0)
		{
			_nppGUI._styleMRU = getBoolChildTextNode(childNode, _nppGUI._styleMRU);
		}
		// Parameters.cpp:6311-6333 — <GUIConfig name="URL">2</GUIConfig>
		// (Phase 58, the Cloud & Link page's clickable-link mode). The int
		// parse keeps the reference's own catch pair: an unparseable or
		// out-of-range-literal value becomes urlUnderLineFg, while a parsed
		// value outside urlMin..urlMax keeps the current one.
		else if (std::strcmp(nm, "URL") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
				{
					using enum urlMode;
					try {
						const int i = std::stoi(val);
						if ((i >= static_cast<int>(urlMin)) && (i <= static_cast<int>(urlMax)))
							_nppGUI._styleURL = static_cast<urlMode>(i);
					}
					catch (const std::invalid_argument&)
					{
						_nppGUI._styleURL = urlUnderLineFg;
					}
					catch (const std::out_of_range&)
					{
						_nppGUI._styleURL = urlUnderLineFg;
					}
				}
			}
		}
		// Parameters.cpp:6335-6347 — <GUIConfig name="uriCustomizedSchemes">
		// svn:// cvs:// ...</GUIConfig> (Phase 58, the Cloud & Link page's
		// URI customized schemes edit; isUrlSchemeSupported appends it to the
		// six default schemes, Notepad_plus.cpp:3401-3415).
		else if (std::strcmp(nm, "uriCustomizedSchemes") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
					_nppGUI._uriSchemes = string2wstring(val);
			}
		}
		// Parameters.cpp:6352-6356 — <GUIConfig name="CheckHistoryFiles">no
		// </GUIConfig> (Phase 56, Preferences ▸ Recent Files History). The
		// stored value is inverted against the checkbox: the page shows
		// "Don't check at launch time" as the checked state of a box whose
		// config value is the *negation* (preferenceDlg.cpp:4110/4240).
		else if (std::strcmp(nm, "CheckHistoryFiles") == 0)
		{
			_nppGUI._checkHistoryFiles = getBoolChildTextNode(childNode);
		}
		// Parameters.cpp:6373-6427 — <GUIConfig name="UserDefineDlg"
		// position="undocked">hide</GUIConfig> (Phase 39, verbatim including
		// the oldValue restore on a malformed chapter).
		else if (std::strcmp(nm, "UserDefineDlg") == 0)
		{
			bool isFailed = false;
			const int oldValue = _nppGUI._userDefineDlgStatus;

			using enum XmlAttrResult;
			XmlAttrResult val = getResultChildTextNode(childNode, STR_BOOL_SHOWHIDE);
			switch (val)
			{
				case isTrue:
				{
					_nppGUI._userDefineDlgStatus = UDD_SHOW;
					break;
				}

				case isFalse:
				{
					_nppGUI._userDefineDlgStatus = 0;
					break;
				}

				case failed:
				{
					isFailed = true;
					break;
				}
			}

			if (!isFailed)
			{
				val = getResultAttribute(childNode, "position", { "docked", "undocked" });
				switch (val)
				{
					case isTrue:
					{
						_nppGUI._userDefineDlgStatus |= UDD_DOCKED;
						break;
					}

					case isFalse:
					{
						break;
					}

					case failed:
					{
						isFailed = true;
						break;
					}
				}
			}

			if (isFailed)
				_nppGUI._userDefineDlgStatus = oldValue;
		}
		// Parameters.cpp:6787-6804 — <GUIConfig name="auto-completion"
		// autoCAction="3" triggerFromNbChar="1" autoCIgnoreNumbers="yes"
		// insertSelectedItemUseENTER="yes" insertSelectedItemUseTAB="yes"
		// autoCBrief="no" funcParams="yes" /> (Phase 40, AutoCompletion).
		else if (std::strcmp(nm, "auto-completion") == 0)
		{
			{
				using enum NppGUI::AutocStatus;
				_nppGUI._autocStatus = getRangeDefaultAttribute(childNode, "autoCAction", autoc_none, autoc_both, _nppGUI._autocStatus);
			}

			// from preferenceDlg.cpp
			// static constexpr int AUTOCOMPLETEFROMCHAR_SMALLEST = 1;
			// static constexpr int AUTOCOMPLETEFROMCHAR_LARGEST = 9;
			_nppGUI._autocFromLen = getRangeClampAttribute<UINT>(childNode, "triggerFromNbChar", 1U, 9U, _nppGUI._autocFromLen);

			_nppGUI._autocIgnoreNumbers = getBoolAttribute(childNode, "autoCIgnoreNumbers", _nppGUI._autocIgnoreNumbers);
			_nppGUI._autocInsertSelectedUseENTER = getBoolAttribute(childNode, "insertSelectedItemUseENTER", _nppGUI._autocInsertSelectedUseENTER);
			_nppGUI._autocInsertSelectedUseTAB = getBoolAttribute(childNode, "insertSelectedItemUseTAB", _nppGUI._autocInsertSelectedUseTAB);
			_nppGUI._autocBrief = getBoolAttribute(childNode, "autoCBrief");
			_nppGUI._funcParams = getBoolAttribute(childNode, "funcParams", _nppGUI._funcParams);
		}
		// Parameters.cpp:6805-6825 — <GUIConfig name="auto-insert"
		// parentheses="no" brackets="no" curlyBrackets="no" quotes="no"
		// doubleQuotes="no" htmlXmlTag="no" /> + the <UserDefinePair
		// open="60" close="62" /> children (Phase 40). The open/close
		// attributes are ASCII code points read through the 0-127 range
		// gate; a failed pair is dropped (both must parse).
		else if (std::strcmp(nm, "auto-insert") == 0)
		{
			// PORT SEAM (re-runnable load, the Phase-37/38/39 precedent): the
			// reference feeds this once per process into a freshly built
			// NppGUI, so the pair list starts empty; the port clears it on
			// chapter entry so a re-loaded config replaces instead of
			// accumulating duplicates.
			_nppGUI._matchedPairConf._matchedPairs.clear();

			_nppGUI._matchedPairConf._doHtmlXmlTag = getBoolAttribute(childNode, "htmlXmlTag");
			_nppGUI._matchedPairConf._doParentheses = getBoolAttribute(childNode, "parentheses");
			_nppGUI._matchedPairConf._doBrackets = getBoolAttribute(childNode, "brackets");
			_nppGUI._matchedPairConf._doCurlyBrackets = getBoolAttribute(childNode, "curlyBrackets");
			_nppGUI._matchedPairConf._doQuotes = getBoolAttribute(childNode, "quotes");
			_nppGUI._matchedPairConf._doDoubleQuotes = getBoolAttribute(childNode, "doubleQuotes");

			for (NppXml::Element subChildNode = NppXml::firstChildElement(childNode, "UserDefinePair");
				subChildNode;
				subChildNode = NppXml::nextSiblingElement(subChildNode, "UserDefinePair"))
			{
				const int open = getRangeDefaultAttribute(subChildNode, "open", 0, 127, -1);
				const int close = getRangeDefaultAttribute(subChildNode, "close", 0, 127, -1);

				if (open != -1 && close != -1)
					_nppGUI._matchedPairConf._matchedPairs.emplace_back(static_cast<char>(open), static_cast<char>(close));
			}
		}
		// Parameters.cpp:6941-6948 — <GUIConfig name="shortcutsXmlHMAC"
		// value="..." /> (Phase 44). Only a non-empty attribute feeds it, so an
		// empty entry leaves "no baseline" in place — the state that makes the
		// first saved-macro run ask for a shortcuts.xml review.
		else if (std::strcmp(nm, "shortcutsXmlHMAC") == 0)
		{
			const char* shortcutsXmlHmacValue = NppXml::attribute(childNode, "value");
			if (shortcutsXmlHmacValue && shortcutsXmlHmacValue[0])
			{
				_nppGUI._shortcutsXmlHmacInConfig = shortcutsXmlHmacValue;
			}
		}
		// Parameters.cpp:6966-6975 — <GUIConfig name="searchEngine"
		// searchEngineChoice="2" searchEngineCustom="" /> (Phase 31).
		else if (std::strcmp(nm, "searchEngine") == 0)
		{
			using enum NppGUI::SearchEngineChoice;
			_nppGUI._searchEngineChoice = getRangeDefaultAttribute(childNode, "searchEngineChoice", se_custom, se_stackoverflow, _nppGUI._searchEngineChoice);

			const char* searchEngineCustom = NppXml::attribute(childNode, "searchEngineCustom");
			if (searchEngineCustom && searchEngineCustom[0])
				_nppGUI._searchEngineCustom = string2wstring(searchEngineCustom);
		}
		// Parameters.cpp:6838-6847 — <GUIConfig name="workspaceExt">ext
		// </GUIConfig> (Phase 48): the chapter TEXT is the custom workspace
		// extension the Project Panel's Open/Save filters use (setFileExtFilter,
		// ProjectPanel.cpp:1288-1302). The write side lives in
		// createXmlTreeFromGUIParams (reference :8042-8046) and joins the
		// Preferences phases; a hand-carried chapter survives every other
		// chapter rewrite here.
		else if (std::strcmp(nm, "workspaceExt") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
					_nppGUI._definedWorkspaceExt = string2wstring(val);
			}
		}
		// Parameters.cpp:6826-6836 — <GUIConfig name="sessionExt"></GUIConfig>
		// (Phase 58, the MISC page's "Session file ext." edit; the field sits
		// on NppAppDefaults beside the other session flags, Phase 24).
		else if (std::strcmp(nm, "sessionExt") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
					nppAppDefaults()._definedSessionExt = string2wstring(val);
			}
		}
		// Parameters.cpp:6848-6880 — <GUIConfig name="noUpdate" intervalDays=
		// nextUpdateDate= autoUpdateMode=>yes|no</GUIConfig> (Phase 58, the
		// MISC page's Auto-updater combo). The child text is the legacy
		// yes(=disabled)/no(=on-startup) pair, the autoUpdateMode attribute
		// wins when present, clamped to the enum's range — all verbatim. The
		// updater itself (GUP.exe) is the Phase-71 Tier-4 chapter; the port
		// only round-trips the chapter.
		else if (std::strcmp(nm, "noUpdate") == 0)
		{
			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				using enum NppGUI::AutoUpdateMode;
				const char* val = NppXml::getValue(n);
				if (val)
				{
					// for backward compatibility with older configs
					_nppGUI._autoUpdateOpt._doAutoUpdate = (std::strcmp(val, "yes") == 0) ? autoupdate_disabled : autoupdate_on_startup;
				}

				_nppGUI._autoUpdateOpt._intervalDays = NppXml::intAttribute(childNode, "intervalDays", _nppGUI._autoUpdateOpt._intervalDays);

				const char* attrVal = NppXml::attribute(childNode, "nextUpdateDate");
				if (attrVal)
					_nppGUI._autoUpdateOpt._nextUpdateDate = Date(attrVal);

				const int iVal = NppXml::intAttribute(childNode, "autoUpdateMode", -1);
				if (iVal != -1)
					_nppGUI._autoUpdateOpt._doAutoUpdate = static_cast<NppGUI::AutoUpdateMode>(
						std::max(static_cast<int>(autoupdate_disabled), std::min(iVal, static_cast<int>(autoupdate_on_exit)))); // newer config, so overwrite
			}
		}
		// Parameters.cpp:6892-6896 — <GUIConfig name="titleBar" short="no" />
		// (Phase 58, the MISC page's "Show only filename in title bar").
		else if (std::strcmp(nm, "titleBar") == 0)
		{
			_nppGUI._shortTitlebar = getBoolAttribute(childNode, "short");
		}
		// Parameters.cpp:6898-6903 — <GUIConfig name="insertDateTime"
		// customizedFormat="yyyy-MM-dd HH:mm:ss" reverseDefaultOrder="no" />
		// (Phase 31). The two fields live on the NppAppDefaults surface
		// (they joined early with the SHORT/LONG insert slice); the
		// empty-string default for customizedFormat is the reference's —
		// a chapter without the attribute blanks the format (the writer
		// always emits it, so this only bites hand-edited configs).
		else if (std::strcmp(nm, "insertDateTime") == 0)
		{
			nppAppDefaults()._dateTimeFormat = string2wstring(NppXml::attribute(childNode, "customizedFormat", ""));
			nppAppDefaults()._dateTimeReverseDefaultOrder = getBoolAttribute(childNode, "reverseDefaultOrder");
		}
		// Parameters.cpp:6923-6938 — <GUIConfig name="largeFileRestriction"
		// fileSizeMB="200" isEnabled= allowAutoCompletion= allowBraceMatch=
		// allowSmartHilite= allowClickableLink= deactivateWordWrap=
		// suppress2GBWarning= /> (Phase 58, the Performance page). The
		// 1..4096 MB clamp and the "isEnabled/deactivateWordWrap keep the
		// current value when the attribute is missing" 3-arg forms are the
		// reference's. The target struct is NppAppDefaults._largeFileRestriction
		// — the engine half (Buffer::allow* + the 2GB warning + the no-
		// highlighting gate) has consulted it since Phases 20/22.
		else if (std::strcmp(nm, "largeFileRestriction") == 0)
		{
			const auto fileSizeLimit4StylingMB = getRangeDefaultAttribute(childNode, "fileSizeMB", 1LL, 4096LL, -1LL);
			if (fileSizeLimit4StylingMB != -1LL)
				nppAppDefaults()._largeFileRestriction._largeFileSizeDefInByte = (fileSizeLimit4StylingMB * 1024 * 1024);

			nppAppDefaults()._largeFileRestriction._isEnabled = getBoolAttribute(childNode, "isEnabled", nppAppDefaults()._largeFileRestriction._isEnabled);
			nppAppDefaults()._largeFileRestriction._allowAutoCompletion = getBoolAttribute(childNode, "allowAutoCompletion");
			nppAppDefaults()._largeFileRestriction._allowBraceMatch = getBoolAttribute(childNode, "allowBraceMatch");
			nppAppDefaults()._largeFileRestriction._allowSmartHilite = getBoolAttribute(childNode, "allowSmartHilite");
			nppAppDefaults()._largeFileRestriction._allowClickableLink = getBoolAttribute(childNode, "allowClickableLink");
			nppAppDefaults()._largeFileRestriction._deactivateWordWrap = getBoolAttribute(childNode, "deactivateWordWrap", nppAppDefaults()._largeFileRestriction._deactivateWordWrap);
			nppAppDefaults()._largeFileRestriction._suppress2GBWarning = getBoolAttribute(childNode, "suppress2GBWarning");
		}
		// Parameters.cpp:6950-6965 — <GUIConfig name="multiInst" setting="0"
		// clipboardHistory="no" documentList="no" characterPanel="no"
		// folderAsWorkspace="no" projectPanels="no" documentMap="no"
		// fuctionList="no" pluginPanels="no" /> (Phase 41). The "fuctionList"
		// typo is the reference's attribute name, kept so a Windows-written
		// config.xml is read identically. Only _funcListKeepState has a reader
		// today (the startup docked-panel restore, Notepad_plus.cpp:922); the
		// other keep-states join their panel phases, and the "setting" value
		// round-trips without a macOS effect (single-instance seam).
		else if (std::strcmp(nm, "multiInst") == 0)
		{
			using enum MultiInstSetting;
			_nppGUI._multiInstSetting = getRangeDefaultAttribute(childNode, "setting", monoInst, multiInst, _nppGUI._multiInstSetting);

			_nppGUI._clipboardHistoryPanelKeepState = getBoolAttribute(childNode, "clipboardHistory");
			_nppGUI._docListKeepState = getBoolAttribute(childNode, "documentList");
			_nppGUI._charPanelKeepState = getBoolAttribute(childNode, "characterPanel");
			_nppGUI._fileBrowserKeepState = getBoolAttribute(childNode, "folderAsWorkspace");
			_nppGUI._projectPanelKeepState = getBoolAttribute(childNode, "projectPanels");
			_nppGUI._docMapKeepState = getBoolAttribute(childNode, "documentMap");
			_nppGUI._funcListKeepState = getBoolAttribute(childNode, "fuctionList");
			_nppGUI._pluginPanelKeepState = getBoolAttribute(childNode, "pluginPanels");
		}
		// Parameters.cpp:6976-7004 — <GUIConfig name="Searching"
		// monospacedFontFindDlg= fillFindFieldWithSelected=
		// fillFindFieldSelectCaret= findDlgAlwaysVisible=
		// confirmReplaceInAllOpenDocs= replaceStopsWithoutFindingNext=
		// inSelectionAutocheckThreshold= fillFindWhatThreshold=
		// fillDirFieldFromActiveDoc= /> (Phase 58 — the chapter Phase 26/28
		// left for this page). The legacy stopFillingFindField attribute
		// (v8.4-era) seeds both fill checkboxes before the modern pair
		// overrides them, the two thresholds clamp to 0..1024 and
		// 1..FINDREPLACE_MAXLENGTH-1, and the v8.9.9-compat line feeds the
		// FindHistory's _incrementalSearchBarAtTop — all verbatim.
		else if (std::strcmp(nm, "Searching") == 0)
		{
			_nppGUI._monospacedFontFindDlg = getBoolAttribute(childNode, "monospacedFontFindDlg");

			//This is an option from previous versions of notepad++. It is handled for compatibility with older settings.
			const char* optStopFillingFindField = NppXml::attribute(childNode, "stopFillingFindField");
			if (optStopFillingFindField)
			{
				_nppGUI._fillFindFieldWithSelected = (std::strcmp(optStopFillingFindField, "no") == 0);
				_nppGUI._fillFindFieldSelectCaret = _nppGUI._fillFindFieldWithSelected;
			}

			_nppGUI._fillFindFieldWithSelected = getBoolAttribute(childNode, "fillFindFieldWithSelected", _nppGUI._fillFindFieldWithSelected);
			_nppGUI._fillFindFieldSelectCaret = getBoolAttribute(childNode, "fillFindFieldSelectCaret", _nppGUI._fillFindFieldSelectCaret);
			_nppGUI._findDlgAlwaysVisible = getBoolAttribute(childNode, "findDlgAlwaysVisible");
			_nppGUI._confirmReplaceInAllOpenDocs = getBoolAttribute(childNode, "confirmReplaceInAllOpenDocs", _nppGUI._confirmReplaceInAllOpenDocs);
			_nppGUI._replaceStopsWithoutFindingNext = getBoolAttribute(childNode, "replaceStopsWithoutFindingNext");

			_nppGUI._inSelectionAutocheckThreshold = getRangeDefaultAttribute(childNode, "inSelectionAutocheckThreshold", 0, FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT, _nppGUI._inSelectionAutocheckThreshold);
			_nppGUI._fillFindWhatThreshold = getRangeDefaultAttribute(childNode, "fillFindWhatThreshold", 1, FINDREPLACE_MAXLENGTH - 1, _nppGUI._fillFindWhatThreshold);

			_nppGUI._fillDirFieldFromActiveDoc = getBoolAttribute(childNode, "fillDirFieldFromActiveDoc");

			// Compatibility for v8.9.9 - should be removed in the future release
			_findHistory._incrementalSearchBarAtTop = getBoolAttribute(childNode, "incrementalSearchBarAtTop", _findHistory._incrementalSearchBarAtTop);
		}
		// Parameters.cpp:6100-6104 — <GUIConfig name="StatusBar">show</GUIConfig>
		// (Phase 51). Tier-2 seam: the field's port home is NppAppDefaults (the
		// _statusBarShow AppDelegate's NPPM_HIDESTATUSBAR drives), exactly as the
		// RememberLastSession chapter above feeds that seam.
		else if (std::strcmp(nm, "StatusBar") == 0)
		{
			nppAppDefaults()._statusBarShow = getBoolChildTextNode(childNode, nppAppDefaults()._statusBarShow, STR_BOOL_SHOWHIDE);
		}
		// Parameters.cpp:6106-6109 — <GUIConfig name="MenuBar">show</GUIConfig>
		// (Phase 51): Preferences ▸ General's "Hide" under Menu.
		else if (std::strcmp(nm, "MenuBar") == 0)
		{
			_nppGUI._menuBarShow = getBoolChildTextNode(childNode, _nppGUI._menuBarShow, STR_BOOL_SHOWHIDE);
		}
		// Parameters.cpp:6110-6115 — <GUIConfig name="DialogFont" size="8"
		// fontName="MS Shell Dlg" /> (Phase 51): the same page's dialog font.
		else if (std::strcmp(nm, "DialogFont") == 0)
		{
			_nppGUI._fontDlgSize = static_cast<WORD>(NppXml::uintAttribute(childNode, "size", _nppGUI._fontDlgSize));
			_nppGUI._fontDlgName = NppXml::attributeW(childNode, "fontName", "MS Shell Dlg");
		}
		// Parameters.cpp:6750-6753 — <GUIConfig name="ScintillaPrimaryView" …/>
		// feeds the whole editor-view parameter block (Phase 52: Preferences ▸
		// Margins/Border/Edge). The reference has one _svp instance
		// (Parameters.h:1827) and no secondary-view chapter.
		else if (std::strcmp(nm, "ScintillaPrimaryView") == 0)
		{
			feedScintillaParam(childNode);
		}
		// Parameters.cpp:6517-6580 — <GUIConfig name="NewDocDefaultSettings"
		// format="0" encoding="4" lang="0" codepage="-1" openAnsiAsUTF8="yes"
		// addNewDocumentOnStartup="no" useContentAsTabName="no" /> (Phase 52:
		// Preferences ▸ New Document). The _newDoc home is the port's
		// NppAppDefaults surface (Phase 8/9), which every new-document path
		// already reads (Buffer.cpp:125/1128/1246/1481/2165).
		else if (std::strcmp(nm, "NewDocDefaultSettings") == 0)
		{
			{
				using enum EolType;
				const int i = NppXml::intAttribute(childNode, "format", static_cast<int>(osdefault));
				EolType newFormat = osdefault;
				switch (i)
				{
					case static_cast<int>(windows):
						newFormat = windows;
						break;
					case static_cast<int>(macos):
						newFormat = macos;
						break;
					case static_cast<int>(unix):
						newFormat = unix;
						break;
					default:
						// the reference's assert(false && "invalid buffer
						// format - fallback to default") — osdefault stands
						break;
				}
				nppAppDefaults()._newDoc._format = newFormat;
			}

			{
				using enum UniMode;
				int i = NppXml::intAttribute(childNode, "encoding", static_cast<int>(uniUTF8_NoBOM));
				// The reference's isCurrentSystemCodepageUTF8() guard
				// ("Beta: Use Unicode UTF-8 for worldwide language support")
				// forces an ANSI default to UTF-8. macOS is always a UTF-8
				// system (Buffer.cpp:71/1294 — the same Tier-2 reading this
				// port already makes), so the guard is live here and the
				// rewrite applies. nppIsCurrentSystemCodepageUTF8() is the
				// port's seam for that member (NppAppDefaults.h:250).
				if (nppIsCurrentSystemCodepageUTF8() && static_cast<UniMode>(i) == uni8Bit)
					i = static_cast<int>(uniUTF8);
				nppAppDefaults()._newDoc._unicodeMode = static_cast<UniMode>(i);
			}

			{
				using enum LangType;
				nppAppDefaults()._newDoc._lang = static_cast<LangType>(NppXml::intAttribute(childNode, "lang", static_cast<int>(L_TEXT)));
				nppAppDefaults()._newDoc._udl = NppXml::attributeW(childNode, "udl");
				nppAppDefaults()._newDoc._codepage = NppXml::intAttribute(childNode, "codepage", nppAppDefaults()._newDoc._codepage);
			}

			// The reference ANDs the stored openAnsiAsUTF8 with "the system
			// code page is not UTF-8" (:6573-6575), so on macOS the flag reads
			// back false however the file spells it.
			const bool isOpenAnsiAsUTF8 = !nppIsCurrentSystemCodepageUTF8()
				&& getBoolAttribute(childNode, "openAnsiAsUTF8", nppAppDefaults()._newDoc._openAnsiAsUtf8);
			nppAppDefaults()._newDoc._openAnsiAsUtf8 = isOpenAnsiAsUTF8;
			nppAppDefaults()._newDoc._addNewDocumentOnStartup = getBoolAttribute(childNode, "addNewDocumentOnStartup");
			nppAppDefaults()._newDoc._useContentAsTabName = getBoolAttribute(childNode, "useContentAsTabName");
		}
		// Parameters.cpp:6064-6102 — <GUIConfig name="ToolBar" visible="yes"
		// fluentColor="0" fluentCustomColor="0" fluentMono="no">standard
		// </GUIConfig> (Phase 53: Preferences ▸ Toolbar). The icon set is the
		// chapter's TEXT node (not an attribute) — an unknown/absent value
		// falls to TB_STANDARD verbatim (the reference's else-branch does not
		// even compare "standard"). Tier-2 delta: the reference re-reads the
		// per-theme g_advOptions copy over this at boot
		// (Notepad_plus.cpp:783 NppDarkMode::getToolbarIconInfo()); the port
		// has one live _tbIconInfo (the per-theme store lands with the
		// dark-mode engine, Phase 55).
		else if (std::strcmp(nm, "ToolBar") == 0)
		{
			nppAppDefaults()._toolbarShow = getBoolAttribute(childNode, "visible", nppAppDefaults()._toolbarShow);

			{
				using enum FluentColor;
				nppAppDefaults()._tbIconInfo._tbColor = getRangeDefaultAttribute(childNode, "fluentColor", defaultColor, custom, nppAppDefaults()._tbIconInfo._tbColor);
			}

			nppAppDefaults()._tbIconInfo._tbCustomColor = static_cast<COLORREF>(NppXml::intAttribute(childNode, "fluentCustomColor", static_cast<int>(nppAppDefaults()._tbIconInfo._tbCustomColor)));

			nppAppDefaults()._tbIconInfo._tbUseMono = getBoolAttribute(childNode, "fluentMono", nppAppDefaults()._tbIconInfo._tbUseMono);

			NppXml::Node n = NppXml::firstChild(childNode);
			if (n)
			{
				const char* val = NppXml::getValue(n);
				if (val)
				{
					auto& tbIconSet = nppAppDefaults()._tbIconInfo._tbIconSet;
					if (std::strcmp(val, "small") == 0)       tbIconSet = TB_SMALL;
					else if (std::strcmp(val, "large") == 0)  tbIconSet = TB_LARGE;
					else if (std::strcmp(val, "small2") == 0) tbIconSet = TB_SMALL2;
					else if (std::strcmp(val, "large2") == 0) tbIconSet = TB_LARGE2;
					else //if (std::strcmp(val, "standard") == 0)
						tbIconSet = TB_STANDARD;
				}
			}
		}
		// Parameters.cpp:6439-6444 — <GUIConfig name="Caret" width="1"
		// blinkRate="600" /> (Phase 54: Preferences ▸ Editing 1). Both keep the
		// current value when the attribute is missing (3-arg intAttribute,
		// verbatim); the reference applies them at boot through
		// NPPM_INTERNAL_SETCARETWIDTH/SETCARETBLINKRATE (Notepad_plus.cpp:362-363).
		else if (std::strcmp(nm, "Caret") == 0)
		{
			_nppGUI._caretWidth = NppXml::intAttribute(childNode, "width", _nppGUI._caretWidth);
			_nppGUI._caretBlinkRate = NppXml::intAttribute(childNode, "blinkRate", _nppGUI._caretBlinkRate);
		}
		// Parameters.cpp:6116-6172 — <GUIConfig name="TabBar" …/> (Phase 53:
		// Preferences ▸ Tab Bar). Verbatim fail-atomic rebuild: the whole
		// _tabStatus is rebuilt from zero attribute by attribute, and one
		// unparseable value discards the entire rebuild (oldValue restored).
		// TAB_ALTICONS is NOT in the list — it persists only through the
		// DarkMode chapter's dark/lightTabIconSet (Phase 55 seam).
		else if (std::strcmp(nm, "TabBar") == 0)
		{
			bool isFailed = false;
			const int oldValue = nppAppDefaults()._tabStatus;
			nppAppDefaults()._tabStatus = 0;

			auto setTabStatus = [&childNode, &isFailed](const char* name, int flag)
			{
				if (isFailed)
					return;

				const XmlAttrResult val = getResultAttribute(childNode, name);
				switch (val)
				{
					case XmlAttrResult::isTrue:
						nppAppDefaults()._tabStatus |= flag;
						break;
					case XmlAttrResult::isFalse:
						break;
					case XmlAttrResult::failed:
						isFailed = true;
						break;
				}
			};

			setTabStatus("dragAndDrop", TAB_DRAGNDROP);
			setTabStatus("drawTopBar", TAB_DRAWTOPBAR);
			setTabStatus("drawInactiveTab", TAB_DRAWINACTIVETAB);
			setTabStatus("reduce", TAB_REDUCE);
			setTabStatus("closeButton", TAB_CLOSEBUTTON);
			setTabStatus("pinButton", TAB_PINBUTTON);
			setTabStatus("buttonsOninactiveTabs", TAB_INACTIVETABSHOWBUTTON);
			setTabStatus("showOnlyPinnedButton", TAB_SHOWONLYPINNEDBUTTON);
			setTabStatus("doubleClick2Close", TAB_DBCLK2CLOSE);
			setTabStatus("vertical", TAB_VERTICAL);
			setTabStatus("multiLine", TAB_MULTILINE);
			setTabStatus("hide", TAB_HIDE);
			setTabStatus("quitOnEmpty", TAB_QUITONEMPTY);

			if (isFailed)
				nppAppDefaults()._tabStatus = oldValue;

			nppAppDefaults()._tabCompactLabelLen = getRangeClampAttribute<UINT>(childNode, "tabCompactLabelLen", 0U, static_cast<UINT>(NB_MAX_TAB_COMPACT_LABEL_LEN), nppAppDefaults()._tabCompactLabelLen);
		}
		// Parameters.cpp:7007-7030 — <GUIConfig name="MISC" ...> (Phase 34
		// slice): the muteSounds attribute the RTL/LTR beep gate reads
		// (NppCommands.cpp:4105) and, from Phase 41, sortFunctionList, the
		// default sorting of the Function List panel
		// (functionListPanel.cpp:347). The rest of the chapter lands with
		// the Preferences phases (51-54); the write side joins its checkbox.
		else if (std::strcmp(nm, "MISC") == 0)
		{
			_nppGUI._muteSounds = getBoolAttribute(childNode, "muteSounds");
			// Parameters.cpp:7026-7027 — Phase 50: the two document-peek flags
			// (the hover-on-tab popup and the hover-on-map preview).
			_nppGUI._isDocPeekOnTab = getBoolAttribute(childNode, "docPeekOnTab");
			_nppGUI._isDocPeekOnMap = getBoolAttribute(childNode, "docPeekOnMap");
			_nppGUI._shouldSortFunctionList = getBoolAttribute(childNode, "sortFunctionList");
			// Parameters.cpp:7038 — Phase 47: Folder as Workspace symlink
			// loading gate (fileBrowser.cpp:1017). The reference keeps the
			// current value when the attribute is missing (3-arg form).
			_nppGUI._isFawSymlinkAllowed = getBoolAttribute(childNode, "isFawSymlinkAllowed", _nppGUI._isFawSymlinkAllowed);
			// Parameters.cpp:7032 — Phase 51: Preferences ▸ General's "Hide right
			// shortcuts ＋ ▼ ✕" (NppGUI::_hideMenuRightShortcuts, Parameters.h:798).
			_nppGUI._hideMenuRightShortcuts = getBoolAttribute(childNode, "hideMenuRightShortcuts");
			// Parameters.cpp:7031 — Phase 54: Preferences ▸ Editing 1's
			// "Make current level folding/unfolding commands toggleable".
			_nppGUI._enableFoldCmdToggable = getBoolAttribute(childNode, "enableFoldCmdToggable");
			// Parameters.cpp:7008-7016 — Phase 46: the Document List panel's
			// five MISC attributes (the widths keep the current value when the
			// attribute is missing, verbatim).
			_nppGUI._fileSwitcherWithoutExtColumn = getBoolAttribute(childNode, "fileSwitcherWithoutExtColumn");
			_nppGUI._fileSwitcherExtWidth = NppXml::intAttribute(childNode, "fileSwitcherExtWidth", _nppGUI._fileSwitcherExtWidth);
			_nppGUI._fileSwitcherWithoutPathColumn = getBoolAttribute(childNode, "fileSwitcherWithoutPathColumn");
			_nppGUI._fileSwitcherPathWidth = NppXml::intAttribute(childNode, "fileSwitcherPathWidth", _nppGUI._fileSwitcherPathWidth);
			_nppGUI._fileSwitcherDisableListViewGroups = getBoolAttribute(childNode, "fileSwitcherNoGroups");
			// Parameters.cpp:7018 — Phase 56: Preferences ▸ Language's "Backslash
			// is an escape character for SQL" (the sql.backslash.escapes lexer
			// property, ScintillaEditView.h:777). The 3-arg form keeps the factory
			// YES when the attribute is missing.
			_nppGUI._backSlashIsEscapeCharacterForSql = getBoolAttribute(childNode, "backSlashIsEscapeCharacterForSql", _nppGUI._backSlashIsEscapeCharacterForSql);
			// Parameters.cpp:7020-7023 — Phase 58: the MISC page's "rendering
			// mode" combo (Tier-4 value — see the field's comment). The
			// 0..directWriteTechnologyUnavailable window is the reference's.
			{
				using enum writeTechnologyEngine;
				_nppGUI._writeTechnologyEngine = getRangeDefaultAttribute(childNode, "writeTechnologyEngine", defaultTechnology, directWriteTechnologyUnavailable, _nppGUI._writeTechnologyEngine);
			}
			// Parameters.cpp:7025 — Phase 56: Preferences ▸ Default Directory's
			// "Open these files at start-up when a folder is dropped". The
			// reference moved this flag from NppAppDefaults to NppGUI
			// (Parameters.h:803); the port keeps it where its one consumer
			// already reads it (NppAppDefaults::_isFolderDroppedOpenFiles,
			// NppAppDefaults.h:197 — fileBrowser.cpp:1704's counterpart) and
			// documents the field's home as a Tier-4 layout delta only.
			nppAppDefaults()._isFolderDroppedOpenFiles = getBoolAttribute(childNode, "isFolderDroppedOpenFiles");
		}
		// Parameters.cpp:6054-6063 — <GUIConfig name="ColorPickerCustomColors"
		// color0="..." ... color15="..." /> (Phase 34): the 16 ChooseColor
		// custom slots persisted across restarts (issue #4782). Verbatim:
		// color<i> read with the current value as default, so a partial
		// chapter keeps the untouched slots.
		else if (std::strcmp(nm, "ColorPickerCustomColors") == 0)
		{
			size_t i = 0;
			for (auto &cc : _nppGUI._colorPickerCustomColors)
			{
				const std::string attrName = "color" + std::to_string(i++);
				cc = static_cast<COLORREF>(NppXml::intAttribute(childNode, attrName.c_str(), static_cast<int>(cc)));
			}
		}
		// Parameters.cpp:7040-7147 — <GUIConfig name="DarkMode" ...> (Phase 38
		// read the theme half, Phase 55 completes it: the colorTone + 12
		// customColor* colour table and the toolbar/tab-bar icon defaults are
		// now read verbatim too, because the engine needs them and the
		// Preferences ▸ Dark Mode page edits them).
		// Tier-3 delta (docs/PLATFORM_MAPPING.md): the palette feeds the
		// owner-drawn surfaces, not AppKit's control renderer — the macOS
		// system appearance replaces the Win32 colour-table/subclass engine.
		// Tier-4 delta: _isLocal/_isCloud (portable + cloud mode) are
		// Windows concepts with no macOS counterpart — the port always
		// resolves against the user dir first, install dir fallback, like
		// the reference's non-local branch. The enableWindowsMode branch
		// (handled later in Notepad_plus_Window::init at :278-309) joins
		// the AppDelegate theme bootstrap.
		else if (std::strcmp(nm, "DarkMode") == 0)
		{
			_nppGUI._darkmode._isEnabled = getBoolAttribute(childNode, "enable");

			// :7049-7060 — an out-of-range tone is blackTone, and 32
			// (customizedTone) is the one value outside the 0..6 window that
			// still counts as valid.
			using enum NppDarkMode::ColorTone;
			const int clrTone = NppXml::intAttribute(childNode, "colorTone", 0);
			if (clrTone == static_cast<int>(customizedTone)
				|| (clrTone >= static_cast<int>(blackTone)
					&& clrTone <= static_cast<int>(oliveTone)))
			{
				_nppGUI._darkmode._colorTone = static_cast<NppDarkMode::ColorTone>(clrTone);
			}
			else
			{
				_nppGUI._darkmode._colorTone = blackTone;
			}

			// :7061-7074 — note the attribute-to-field crossings: customColorTop
			// is pureBackground (the DIALOG background), customColorActive is
			// softerBackground (the CONTROL background) and customColorMain is
			// background. The defaults are the black palette in COLORREF order.
			_nppGUI._darkmode._customColors.pureBackground = NppXml::intAttribute(childNode, "customColorTop", 0x202020);
			_nppGUI._darkmode._customColors.hotBackground = NppXml::intAttribute(childNode, "customColorMenuHotTrack", 0x454545);
			_nppGUI._darkmode._customColors.softerBackground = NppXml::intAttribute(childNode, "customColorActive", 0x383838);
			_nppGUI._darkmode._customColors.background = NppXml::intAttribute(childNode, "customColorMain", 0x202020);
			_nppGUI._darkmode._customColors.errorBackground = NppXml::intAttribute(childNode, "customColorError", 0x0000B0);

			_nppGUI._darkmode._customColors.text = NppXml::intAttribute(childNode, "customColorText", 0xE0E0E0);
			_nppGUI._darkmode._customColors.darkerText = NppXml::intAttribute(childNode, "customColorDarkText", 0xC0C0C0);
			_nppGUI._darkmode._customColors.disabledText = NppXml::intAttribute(childNode, "customColorDisabledText", 0x808080);
			_nppGUI._darkmode._customColors.linkText = NppXml::intAttribute(childNode, "customColorLinkText", 0x00FFFF);

			_nppGUI._darkmode._customColors.edge = NppXml::intAttribute(childNode, "customColorEdge", 0x646464);
			_nppGUI._darkmode._customColors.hotEdge = NppXml::intAttribute(childNode, "customColorHotEdge", 0x9B9B9B);
			_nppGUI._darkmode._customColors.disabledEdge = NppXml::intAttribute(childNode, "customColorDisabledEdge", 0x484848);

			// advanced options section — :7076-7107

			using enum toolBarStatusType;
			using enum FluentColor;

			auto& windowsMode = _nppGUI._darkmode._advOptions._enableWindowsMode;
			windowsMode = getBoolAttribute(childNode, "enableWindowsMode");

			auto& darkDefaults = _nppGUI._darkmode._advOptions._darkDefaults;
			auto& darkThemeName = darkDefaults._xmlFileName;
			auto& darkTbInfo = darkDefaults._tbIconInfo;
			darkThemeName = string2wstring(NppXml::attribute(childNode, "darkThemeName", "DarkModeDefault.xml"));
			if (darkThemeName.empty())
				darkThemeName = L"DarkModeDefault.xml";
			darkTbInfo._tbIconSet = getRangeDefaultAttribute(childNode, "darkToolBarIconSet", TB_SMALL, TB_STANDARD, darkTbInfo._tbIconSet);
			darkTbInfo._tbColor = getRangeDefaultAttribute(childNode, "darkTbFluentColor", defaultColor, custom, darkTbInfo._tbColor);
			darkTbInfo._tbCustomColor = NppXml::intAttribute(childNode, "darkTbFluentCustomColor", darkTbInfo._tbCustomColor);
			darkTbInfo._tbUseMono = getBoolAttribute(childNode, "darkTbFluentMono");
			darkDefaults._tabIconSet = getRangeDefaultAttribute(childNode, "darkTabIconSet", 0, 2, darkDefaults._tabIconSet);
			// The 2-arg form: a missing darkTabUseTheme is NO…
			darkDefaults._tabUseTheme = getBoolAttribute(childNode, "darkTabUseTheme");

			auto& lightDefaults = _nppGUI._darkmode._advOptions._lightDefaults;
			auto& lightThemeName = lightDefaults._xmlFileName;
			auto& lightTbInfo = lightDefaults._tbIconInfo;
			lightThemeName = string2wstring(NppXml::attribute(childNode, "lightThemeName", ""));
			lightTbInfo._tbIconSet = getRangeDefaultAttribute(childNode, "lightToolBarIconSet", TB_SMALL, TB_STANDARD, lightTbInfo._tbIconSet);
			lightTbInfo._tbColor = getRangeDefaultAttribute(childNode, "lightTbFluentColor", defaultColor, custom, lightTbInfo._tbColor);
			lightTbInfo._tbCustomColor = NppXml::intAttribute(childNode, "lightTbFluentCustomColor", lightTbInfo._tbCustomColor);
			lightTbInfo._tbUseMono = getBoolAttribute(childNode, "lightTbFluentMono");
			lightDefaults._tabIconSet = getRangeDefaultAttribute(childNode, "lightTabIconSet", 0, 2, lightDefaults._tabIconSet);
			// …while lightTabUseTheme is the 3-arg form and keeps its current
			// (factory YES) value when the attribute is absent (:7107).
			lightDefaults._tabUseTheme = getBoolAttribute(childNode, "lightTabUseTheme", lightDefaults._tabUseTheme);

			// Windows mode is handled later in the AppDelegate theme
			// bootstrap (:7110 "handled later in Notepad_plus_Window::init").
			if (!windowsMode)
			{
				std::wstring themePath;
				std::wstring xmlFileName = _nppGUI._darkmode._isEnabled ? darkThemeName : lightThemeName;

				if (!xmlFileName.empty() && std::wcscmp(xmlFileName.c_str(), L"stylers.xml") != 0)
				{
					themePath = nppAppDefaults()._userPath;
					pathAppend(themePath, L"themes/");
					pathAppend(themePath, xmlFileName);

					if (!nppDoesFileExist(themePath.c_str()))
					{
						themePath = nppAppDefaults()._nppPath;
						pathAppend(themePath, L"themes/");
						pathAppend(themePath, xmlFileName);
					}
				}
				else
				{
					themePath = nppAppDefaults()._userPath;
					pathAppend(themePath, L"stylers.xml");

					if (!nppDoesFileExist(themePath.c_str()))
					{
						themePath = nppAppDefaults()._nppPath;
						pathAppend(themePath, L"stylers.xml");
					}
				}

				if (nppDoesFileExist(themePath.c_str()))
				{
					_nppGUI._themeName.assign(themePath);
				}
			}
		}
		// Parameters.cpp:6428-6438 — <GUIConfig name="TabSetting" replaceBy-
		// Space="no" size="4" backspaceUnindent="no" /> (Phase 56, Preferences
		// ▸ Indentation's "Default Settings" group). The -1/0 → 4 clamp is the
		// reference's, keeping a hand-edited 0 out of SCI_SETTABWIDTH.
		else if (std::strcmp(nm, "TabSetting") == 0)
		{
			_nppGUI._tabSize = NppXml::intAttribute(childNode, "size", _nppGUI._tabSize);
			if ((_nppGUI._tabSize == -1) || (_nppGUI._tabSize == 0))
				_nppGUI._tabSize = 4;

			_nppGUI._tabReplacedBySpace = getBoolAttribute(childNode, "replaceBySpace");
			_nppGUI._backspaceUnindent = getBoolAttribute(childNode, "backspaceUnindent");
		}
		// Parameters.cpp:6579-6717 — <GUIConfig name="langsExcluded" gr0="0"
		// … gr12="0" langMenuCompact="yes" /> (Phase 56, Preferences ▸
		// Language). 13 bytes of bitmask, 8 languages each, in the reference's
		// fifteen unrolled loops: a missing or out-of-range (>255) group reads
		// as 0, and the bit order is LSB = the group's first language. The
		// PORT SEAM below is the only delta — the reference appends to a
		// freshly constructed NppGUI, the suite re-runs load(), so the list is
		// cleared on chapter entry (the Phase-37/38/39/40 precedent) instead of
		// accumulating duplicates. feedStylerArray's external-lexer half
		// (Parameters.cpp:5294-5300) stays a no-op: the port's external-lexer
		// loader yields no entries.
		else if (std::strcmp(nm, "langsExcluded") == 0)
		{
			_nppGUI._excludedLangList.clear();

			int g[13]{}; // Make all elements of array to hold g0 to g12 to zero
			static constexpr const char* attributeNames[]{
				"gr0", "gr1", "gr2", "gr3", "gr4", "gr5", "gr6",
				"gr7", "gr8", "gr9", "gr10", "gr11", "gr12"
			};

			for (int j = 0; j < 13; ++j)
			{
				const int i = NppXml::intAttribute(childNode, attributeNames[j], -1);
				if (i != -1 && i <= 255)
				{
					g[j] = i;
				}
			}

			// The reference spells the thirteen groups out as thirteen loops
			// over a fresh `mask`; the port folds them into the identical
			// arithmetic (group j covers languages j*8 … j*8+7) because the
			// C-array `g` cannot be range-for'd and the repetition carries no
			// behaviour. Byte-for-byte the resulting list is the same.
			for (int j = 0; j < 13; ++j)
			{
				for (UCHAR mask = 1, i = 0; i < 8; ++i, mask <<= 1)
				{
					if (mask & g[j])
						_nppGUI._excludedLangList.emplace_back(static_cast<LangType>(j * 8 + i));
				}
			}

			_nppGUI._isLangMenuCompact = getBoolAttribute(childNode, "langMenuCompact", _nppGUI._isLangMenuCompact);
		}
		// Parameters.cpp:6874-6892 — <GUIConfig name="openSaveDir" value="0"
		// defaultDirPath="" lastUsedDirPath="" /> (Phase 56, Preferences ▸
		// Default Directory). MAX_PATH → the 260 literal the fields keep, and
		// ExpandEnvironmentStrings → nppExpandEnvironmentStringsW (Tier-3, see
		// NppCommon.h): %NAME% has no macOS meaning, so the port expands ~ and
		// $NAME/${NAME} instead. The reference's wcsncpy(dst, src, MAX_PATH)
		// can leave the buffer unterminated on an over-long value; the port
		// clamps to 259 and always terminates (the same 260-char ceiling).
		else if (std::strcmp(nm, "openSaveDir") == 0)
		{
			using enum OpenSaveDirSetting;
			_nppGUI._openSaveDir = getRangeDefaultAttribute(childNode, "value", dir_followCurrent, dir_userDef, _nppGUI._openSaveDir);

			const std::wstring path = string2wstring(NppXml::attribute(childNode, "defaultDirPath", ""));
			if (!path.empty())
			{
				const size_t n = path.size() < 260 ? path.size() : 259;
				std::wcsncpy(_nppGUI._defaultDir, path.c_str(), n);
				_nppGUI._defaultDir[n] = L'\0';

				const std::wstring pathExp = nppExpandEnvironmentStringsW(_nppGUI._defaultDir);
				const size_t ne = pathExp.size() < 260 ? pathExp.size() : 259;
				std::wcsncpy(_nppGUI._defaultDirExp, pathExp.c_str(), ne);
				_nppGUI._defaultDirExp[ne] = L'\0';
			}

			const std::wstring lastPath = string2wstring(NppXml::attribute(childNode, "lastUsedDirPath", ""));
			if (!lastPath.empty())
			{
				const size_t n = lastPath.size() < 260 ? lastPath.size() : 259;
				std::wcsncpy(_nppGUI._lastUsedDir, lastPath.c_str(), n);
				_nppGUI._lastUsedDir[n] = L'\0';
			}
		}

		// Parameters.cpp:6718-6748 — <GUIConfig name="Print" lineNumber="yes"
		// formFeedPageBreak="no" printOption="3" headerLeft="" headerMiddle=""
		// headerRight="" footerLeft="" footerMiddle="" footerRight=""
		// headerFontName="" headerFontStyle="0" headerFontSize="0"
		// footerFontName="" footerFontStyle="0" footerFontSize="0"
		// margeLeft="0" margeRight="0" margeTop="0" margeBottom="0" />
		// (Phase 57: Preferences ▸ Print).
		else if (std::strcmp(nm, "Print") == 0)
		{
			_nppGUI._printSettings._printLineNumber = getBoolAttribute(childNode, "lineNumber", _nppGUI._printSettings._printLineNumber);
			_nppGUI._printSettings._printFormFeedPageBreak = getBoolAttribute(childNode, "formFeedPageBreak", _nppGUI._printSettings._printFormFeedPageBreak);

			_nppGUI._printSettings._printOption = getRangeDefaultAttribute<int>(childNode, "printOption", SC_PRINT_NORMAL, SC_PRINT_COLOURONWHITE, _nppGUI._printSettings._printOption);

			_nppGUI._printSettings._headerLeft = string2wstring(NppXml::attribute(childNode, "headerLeft", ""));
			_nppGUI._printSettings._headerMiddle = string2wstring(NppXml::attribute(childNode, "headerMiddle", ""));
			_nppGUI._printSettings._headerRight = string2wstring(NppXml::attribute(childNode, "headerRight", ""));

			_nppGUI._printSettings._footerLeft = string2wstring(NppXml::attribute(childNode, "footerLeft", ""));
			_nppGUI._printSettings._footerMiddle = string2wstring(NppXml::attribute(childNode, "footerMiddle", ""));
			_nppGUI._printSettings._footerRight = string2wstring(NppXml::attribute(childNode, "footerRight", ""));

			_nppGUI._printSettings._headerFontName = string2wstring(NppXml::attribute(childNode, "headerFontName", ""));
			_nppGUI._printSettings._footerFontName = string2wstring(NppXml::attribute(childNode, "footerFontName", ""));

			_nppGUI._printSettings._headerFontStyle = NppXml::intAttribute(childNode, "headerFontStyle", 0);
			_nppGUI._printSettings._footerFontStyle = NppXml::intAttribute(childNode, "footerFontStyle", 0);
			_nppGUI._printSettings._headerFontSize = NppXml::intAttribute(childNode, "headerFontSize", 0);
			_nppGUI._printSettings._footerFontSize = NppXml::intAttribute(childNode, "footerFontSize", 0);

			_nppGUI._printSettings._marge.left = NppXml::intAttribute(childNode, "margeLeft", 0);
			_nppGUI._printSettings._marge.top = NppXml::intAttribute(childNode, "margeTop", 0);
			_nppGUI._printSettings._marge.right = NppXml::intAttribute(childNode, "margeRight", 0);
			_nppGUI._printSettings._marge.bottom = NppXml::intAttribute(childNode, "margeBottom", 0);
		}

		// Parameters.cpp:6904-6909 — <GUIConfig name="wordCharList"
		// useDefault="yes" charsAdded="" /> (Phase 57: the Delimiter page's
		// word-character list group). charsAdded is a plain std::string in the
		// reference, so no wstring conversion here either.
		else if (std::strcmp(nm, "wordCharList") == 0)
		{
			_nppGUI._isWordCharDefault = getBoolAttribute(childNode, "useDefault", _nppGUI._isWordCharDefault);
			_nppGUI._customWordChars = NppXml::attribute(childNode, "charsAdded", "");
		}

		// Parameters.cpp:6910-6922 — <GUIConfig name="delimiterSelection"
		// leftmostDelimiter="40" rightmostDelimiter="41"
		// delimiterSelectionOnEntireDocument="no" /> (Phase 57). The two
		// characters are the ASCII code the XML carries, and an out-of-range
		// attribute keeps the current value (the -1 default of the reference's
		// getRangeDefaultAttribute pair).
		else if (std::strcmp(nm, "delimiterSelection") == 0)
		{
			const int leftmost = getRangeDefaultAttribute(childNode, "leftmostDelimiter", 1, 255, -1);
			if (leftmost != -1)
				_nppGUI._leftmostDelimiter = static_cast<char>(leftmost);

			const int rightmost = getRangeDefaultAttribute(childNode, "rightmostDelimiter", 1, 255, -1);
			if (rightmost != -1)
				_nppGUI._rightmostDelimiter = static_cast<char>(rightmost);

			_nppGUI._delimiterSelectionOnEntireDocument = getBoolAttribute(childNode, "delimiterSelectionOnEntireDocument");
		}
		// Parameters.cpp:6770-6773 — <GUIConfig name="DockingManager"> (Phase 85):
		// the four docked sizes, the float rects, the per-panel container records
		// and the active tabs. The reference reads it between Backup and
		// globalOverride; this chain has grown in phase order rather than the
		// reference's, and branch order in a strcmp chain carries no behaviour.
		else if (std::strcmp(nm, "DockingManager") == 0)
		{
			feedDockingManager(childNode);
		}
	}

	// Get History parameters
	feedFileListParameters(root);

	// Erase the History root
	NppXml::Element histRoot = NppXml::firstChildElement(root, "History");
	NppXml::deleteChild(root, histRoot);

	// Add a new empty History root
	NppXml::createChildElement(root, "History");

	// Get Find history parameters (Parameters.cpp:2880-2881, Phase 25)
	feedFindHistoryParameters(root);

	// Get Project Panel parameters (Parameters.cpp:2883-2884, Phase 48)
	feedProjectPanelsParameters(root);

	// Get File browser parameters (Parameters.cpp:2886-2887, Phase 47)
	feedFileBrowserParameters(root);

	// Get Column editor parameters (Parameters.cpp:2889-2890, Phase 30)
	feedColumnEditorParameters(root);

	return true;
}

// Parameters.cpp:7151-7357 — <GUIConfig name="ScintillaPrimaryView"
// lineNumberMargin="show" lineNumberDynamicWidth="yes" bookMarkMargin="show"
// indentGuideLine="show" folderMarkStyle="box" isChangeHistoryEnabled="1"
// lineWrapMethod="aligned" currentLineIndicator="1" currentLineFrameWidth="1"
// virtualSpace="no" scrollBeyondLastLine="yes" rightClickKeepsSelection="no"
// selectedTextForegroundSingleColor="no" disableAdvancedScrolling="no"
// wrapSymbolShow="hide" Wrap="no" borderEdge="yes" isEdgeBgMode="no"
// edgeMultiColumnPos="" zoom="0" zoom2="0" whiteSpaceShow="hide"
// eolShow="hide" eolMode="1" npcShow="hide" npcMode="1" npcCustomColor="no"
// npcIncludeCcUniEOL="no" npcNoInputC0="yes" ccShow="yes" borderWidth="2"
// smoothFont="no" paddingLeft="0" paddingRight="0" distractionFreeDivPart="4"
// lineCopyCutWithoutSelection="yes" multiSelection="yes"
// columnSel2MultiEdit="yes" disableSelectedTextDragDrop="no" />
// (Phase 52: Preferences ▸ Margins/Border/Edge), verbatim.
void NppParameters::feedScintillaParam(const NppXml::Element& element)
{
	// Line Number Margin
	_svp._lineNumberMarginShow = getBoolAttribute(element, "lineNumberMargin", _svp._lineNumberMarginShow, STR_BOOL_SHOWHIDE);
	// Line Number Margin dynamic width
	_svp._lineNumberMarginDynamicWidth = getBoolAttribute(element, "lineNumberDynamicWidth", _svp._lineNumberMarginDynamicWidth);
	// Bookmark Margin
	_svp._bookMarkMarginShow = getBoolAttribute(element, "bookMarkMargin", _svp._bookMarkMarginShow, STR_BOOL_SHOWHIDE);

	// Change History Margin
	{
		using enum changeHistoryState;
		if (const char* nm = NppXml::attribute(element, "isChangeHistoryEnabled");
			nm && std::strcmp(nm, "yes") == 0) // for the retro-compatibility
		{
			_svp._isChangeHistoryEnabled4NextSession = margin;
		}
		else
		{
			_svp._isChangeHistoryEnabled4NextSession = getRangeDefaultAttribute(element, "isChangeHistoryEnabled", disable, marginIndicator, _svp._isChangeHistoryEnabled4NextSession);
		}

		switch (_svp._isChangeHistoryEnabled4NextSession)
		{
			case disable:
			{
				_svp._isChangeHistoryMarginEnabled = false;
				_svp._isChangeHistoryIndicatorEnabled = false;
				break;
			}

			case margin:
			{
				_svp._isChangeHistoryMarginEnabled = true;
				_svp._isChangeHistoryIndicatorEnabled = false;
				break;
			}

			case indicator:
			{
				_svp._isChangeHistoryMarginEnabled = false;
				_svp._isChangeHistoryIndicatorEnabled = true;
				break;
			}

			case marginIndicator:
			{
				_svp._isChangeHistoryMarginEnabled = true;
				_svp._isChangeHistoryIndicatorEnabled = true;
				break;
			}

			default: // should not happen
			{
				_svp._isChangeHistoryMarginEnabled = true;
				_svp._isChangeHistoryIndicatorEnabled = false;
				_svp._isChangeHistoryEnabled4NextSession = margin;
				break;
			}
		}
	}

	// Indent GuideLine
	_svp._indentGuideLineShow = getBoolAttribute(element, "indentGuideLine", _svp._indentGuideLineShow, STR_BOOL_SHOWHIDE);

	// Folder Mark Style
	const char* nm = NppXml::attribute(element, "folderMarkStyle");
	if (nm)
	{
		using enum folderStyle;
		if (std::strcmp(nm, "box") == 0)
			_svp._folderStyle = FOLDER_STYLE_BOX;
		else if (std::strcmp(nm, "circle") == 0)
			_svp._folderStyle = FOLDER_STYLE_CIRCLE;
		else if (std::strcmp(nm, "arrow") == 0)
			_svp._folderStyle = FOLDER_STYLE_ARROW;
		else if (std::strcmp(nm, "simple") == 0)
			_svp._folderStyle = FOLDER_STYLE_SIMPLE;
		else if (std::strcmp(nm, "none") == 0)
			_svp._folderStyle = FOLDER_STYLE_NONE;
		else
			_svp._folderStyle = FOLDER_STYLE_BOX;
	}

	// Line Wrap method
	nm = NppXml::attribute(element, "lineWrapMethod");
	if (nm)
	{
		using enum lineWrapMethod;
		if (std::strcmp(nm, "default") == 0)
			_svp._lineWrapMethod = LINEWRAP_DEFAULT;
		else if (std::strcmp(nm, "aligned") == 0)
			_svp._lineWrapMethod = LINEWRAP_ALIGNED;
		else if (std::strcmp(nm, "indent") == 0)
			_svp._lineWrapMethod = LINEWRAP_INDENT;
		else
			_svp._lineWrapMethod = LINEWRAP_ALIGNED;
	}

	// Current Line Highlighting State
	{
		nm = NppXml::attribute(element, "currentLineHilitingShow");
		using enum lineHiliteMode;
		if (nm)
		{
			if (std::strcmp(nm, "show") == 0)
				_svp._currentLineHiliteMode = LINEHILITE_HILITE;
			else
				_svp._currentLineHiliteMode = LINEHILITE_NONE;
		}
		else
		{
			_svp._currentLineHiliteMode = getRangeDefaultAttribute(element, "currentLineIndicator", LINEHILITE_NONE, LINEHILITE_FRAME, _svp._currentLineHiliteMode);
		}
	}

	// Current Line Frame Width
	{
		_svp._currentLineFrameWidth = getRangeClampAttribute<unsigned char>(element, "currentLineFrameWidth", 1U, 6U, _svp._currentLineFrameWidth);
	}

	// Virtual Space
	_svp._virtualSpace = getBoolAttribute(element, "virtualSpace");

	// Scrolling Beyond Last Line State
	_svp._scrollBeyondLastLine = getBoolAttribute(element, "scrollBeyondLastLine", _svp._scrollBeyondLastLine);

	// Do not change selection or caret position when right-clicking with mouse
	_svp._rightClickKeepsSelection = getBoolAttribute(element, "rightClickKeepsSelection");

	// Make selected text foreground single color
	_svp._selectedTextForegroundSingleColor = getBoolAttribute(element, "selectedTextForegroundSingleColor");

	// Disable Advanced Scrolling
	_svp._disableAdvancedScrolling = getBoolAttribute(element, "disableAdvancedScrolling");

	// Current wrap symbol visibility State
	_svp._wrapSymbolShow = getBoolAttribute(element, "wrapSymbolShow", _svp._wrapSymbolShow, STR_BOOL_SHOWHIDE);

	// Do Wrap
	_svp._doWrap = getBoolAttribute(element, "Wrap");

	// Do Edge
	_svp._isEdgeBgMode = getBoolAttribute(element, "isEdgeBgMode");

	// Do Scintilla border edge
	_svp._showBorderEdge = getBoolAttribute(element, "borderEdge", _svp._showBorderEdge);

	nm = NppXml::attribute(element, "edgeMultiColumnPos");
	if (nm)
	{
		str2numberVector(string2wstring(nm), _svp._edgeMultiColumnPos);
	}

	_svp._zoom = static_cast<intptr_t>(NppXml::int64Attribute(element, "zoom", _svp._zoom));
	_svp._zoom2 = static_cast<intptr_t>(NppXml::int64Attribute(element, "zoom2", _svp._zoom2));
	_svp._zoomSync = getBoolAttribute(element, "zoomSync", _svp._zoomSync);

	// White Space visibility State
	_svp._whiteSpaceShow = getBoolAttribute(element, "whiteSpaceShow", _svp._whiteSpaceShow, STR_BOOL_SHOWHIDE);

	// EOL visibility State
	_svp._eolShow = getBoolAttribute(element, "eolShow", _svp._eolShow, STR_BOOL_SHOWHIDE);

	{
		using enum ScintillaViewParams::crlfMode;
		_svp._eolMode = getRangeDefaultAttribute(element, "eolMode", plainText, roundedRectangleTextCustomColor, _svp._eolMode);
	}

	// Unicode control and ws characters visibility state
	_svp._npcShow = getBoolAttribute(element, "npcShow", _svp._npcShow, STR_BOOL_SHOWHIDE);

	{
		using enum ScintillaViewParams::npcMode;
		_svp._npcMode = getRangeDefaultAttribute(element, "npcMode", identity, codepoint, _svp._npcMode);
	}

	_svp._npcCustomColor = getBoolAttribute(element, "npcCustomColor");
	_svp._npcIncludeCcUniEol = getBoolAttribute(element, "npcIncludeCcUniEOL");
	_svp._npcNoInputC0 = getBoolAttribute(element, "npcNoInputC0", _svp._npcNoInputC0);

	// C0, C1 control and Unicode EOL visibility state
	_svp._ccUniEolShow = getBoolAttribute(element, "ccShow", _svp._ccUniEolShow);

	_svp._borderWidth = getRangeClampAttribute(element, "borderWidth", 0, 30, _svp._borderWidth);

	// Do antialiased font
	_svp._doSmoothFont = getBoolAttribute(element, "smoothFont");

	_svp._paddingLeft = getRangeClampAttribute<unsigned char>(element, "paddingLeft", 0U, 30U, _svp._paddingLeft);
	_svp._paddingRight = getRangeClampAttribute<unsigned char>(element, "paddingRight", 0U, 30U, _svp._paddingRight);

	_svp._distractionFreeDivPart = getRangeClampAttribute<unsigned char>(element, "distractionFreeDivPart", 3U, 9U, _svp._distractionFreeDivPart);

	_svp._lineCopyCutWithoutSelection = getBoolAttribute(element, "lineCopyCutWithoutSelection", _svp._lineCopyCutWithoutSelection);
	_svp._disableSelectedTextDragDrop = getBoolAttribute(element, "disableSelectedTextDragDrop", _svp._disableSelectedTextDragDrop);
	_svp._multiSelection = getBoolAttribute(element, "multiSelection", _svp._multiSelection);
	_svp._columnSel2MultiEdit = getBoolAttribute(element, "columnSel2MultiEdit", _svp._columnSel2MultiEdit);
}

// Parameters.cpp:3756 — verbatim.
void NppParameters::feedFileListParameters(const NppXml::Element& element)
{
	NppXml::Element historyRoot = NppXml::firstChildElement(element, "History");
	if (!historyRoot) return;

	// nbMaxFile value
	_nbMaxRecentFile = getRangeClampAttribute<UINT>(historyRoot, "nbMaxFile", 0, static_cast<UINT>(NB_MAX_LRF_FILE), _nbMaxRecentFile);

	// customLen value
	const int customLen = NppXml::intAttribute(historyRoot, "customLength", RECENTFILES_SHOWFULLPATH);
	_recentFileCustomLength = std::min<int>(customLen, NB_MAX_LRF_CUSTOMLENGTH);

	// inSubMenu value
	_putRecentFileInSubMenu = getBoolAttribute(historyRoot, "inSubMenu");

	for (NppXml::Element childNode = NppXml::firstChildElement(historyRoot, "File");
		childNode && (_nbRecentFile < NB_MAX_LRF_FILE);
		childNode = NppXml::nextSiblingElement(childNode, "File"))
	{
		const std::wstring filePath = string2wstring(NppXml::attribute(childNode, "filename", ""));
		if (!filePath.empty())
		{
			_LRFileList[_nbRecentFile] = std::make_unique<std::wstring>(filePath);
			++_nbRecentFile;
		}
	}
}

// Parameters.cpp:5534 — verbatim.
bool NppParameters::writeRecentFileHistorySettings(int nbMaxFile)
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element historyNode = NppXml::firstChildElement(nppRoot, "History");
	if (!historyNode)
	{
		historyNode = NppXml::createChildElement(nppRoot, "History");
	}

	NppXml::setAttribute(historyNode, "nbMaxFile", nbMaxFile != -1 ? nbMaxFile : _nbMaxRecentFile);
	setBoolAttribute(historyNode, "inSubMenu", _putRecentFileInSubMenu);
	NppXml::setAttribute(historyNode, "customLength", _recentFileCustomLength);
	return true;
}

// Parameters.cpp:5731 — verbatim.
bool NppParameters::writeHistory(const wchar_t* fullpath)
{
	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element historyNode = NppXml::firstChildElement(nppRoot, "History");
	if (!historyNode)
	{
		historyNode = NppXml::createChildElement(nppRoot, "History");
	}

	NppXml::Element recentFileNode = NppXml::createChildElement(historyNode, "File");
	NppXml::setAttribute(recentFileNode, "filename", wstring2string(fullpath));

	return true;
}

// ---------------------------------------------------------------------------
// Phase 37 — the stylers.xml chapter.
//
// Reference: Parameters.cpp:1520-1563 (load() stylers bootstrap), :2183
// (getUserStylersFromXmlTree), :5278 (feedStylerArray), :5323
// (addStyleDefaultColors), :5391 (addDefaultStyles), :5439
// (LexerStylerArray::addLexerStyler), :5465 (StyleArray::addStyler), :2518
// (updateStylesXml), :8854 (writeStyles), :8979 (writeStyle2Element), :640
// (strVal/hexStrVal), :702 (RGBHEX).
//
// Tier mapping (docs/PLATFORM_MAPPING.md, Phase 37 rows):
//   • CopyFile(stylers.model.xml, stylers.xml, TRUE) -> copyModelFile(),
//     only invoked when the user file is absent (bFailIfExists TRUE cannot
//     fire then — same outcome, Tier-2 stream copy).
//   • NativeLangSpeaker "LoadStylersFailed" / darkMessageBoxW fallback ->
//     host seam (Tier-3; a null host in headless runs skips the box).
//   • _themeSwitcher._stylesXmlPath + addDefaultThemeFromXml (:1565-1566)
//     and getSavePathFrom (:8939) -> Phase 38 (theme chooser + .theme
//     load/save). The reference's factory map is empty, so getSavePathFrom
//     returns L"" for stylers.xml there too — the port's in-place save is
//     the verbatim factory behavior.
//   • the _pXmlExternalLexerDoc loop of writeStyles (:8890-8926) -> plugins
//     phase (no external-lexer XML documents exist without
//     plugins/externallexers/*.xml — the reference's fresh-install state).
//   • globalMappper().styleNameMapper (addStyler L_USER branch) ->
//     nppGetUdlStyleName seam (Phase 39; the reference's mapper is empty
//     without UDL files, and std::map::operator[] then yields the same "").
// ---------------------------------------------------------------------------

// Parameters.cpp:640 — strVal/hexStrVal, verbatim (the %.6X hex attributes
// of the stylers XML parse back through base 16; a malformed value yields -1
// whose 0xFF... bytes addStyler folds into the colour on purpose — the
// "attribute absent" STYLE_NOT_USED shape).
static int strVal(const char* str, int base)
{
	if (!str) return -1;
	if (!str[0]) return 0;

	char* finStr;
	const int result = static_cast<int>(std::strtol(str, &finStr, base));	// the model's hex values fit int (MSVC compiles the narrowing silently)
	if (*finStr != '\0')
		return -1;
	return result;
}

static int hexStrVal(const char* str)
{
	return strVal(str, 16);
}

// Parameters.cpp:702 — RGBHEX, verbatim (COLORREF 0x00BBGGRR → 0x00RRGGBB,
// the form the XML hex attributes carry).
static constexpr uint32_t RGBHEX(COLORREF color)
{
	return (((color & 0x0000FF) << 16) | ((color & 0x00FF00)) | ((color & 0xFF0000) >> 16));
}

// Parameters.cpp:5465 — StyleArray::addStyler(styleID, styleNode), verbatim.
void NppStyleArray::addStyler(int styleID, const NppXml::Element& styleNode)
{
	bool isUser = styleID >> 16 == L_USER;
	if (isUser)
	{
		styleID = (styleID & 0xFFFF);
		if (styleID >= SCE_USER_STYLE_TOTAL_STYLES || findByID(styleID))
			return;
	}

	_styleVect.emplace_back();
	NppStyle& s = _styleVect.back();
	s._styleID = styleID;

	if (styleNode)
	{
		// For _fgColor & _bgColor :
		// RGB() | (result & 0xFF000000): it's for the case of -1 (0xFFFFFFFF) returned by "hexStrVal(str)"
		const char* str = NppXml::attribute(styleNode, "name");
		if (str)
		{
			if (isUser)
				// PORT SEAM: the reference reads globalMappper()
				// .styleNameMapper[styleID] (the UDL style names); without
				// UDL files the mapper is empty and operator[] yields "" —
				// the seam returns exactly that until Phase 39.
				s._styleDesc = nppGetUdlStyleName(styleID);
			else
				s._styleDesc = str;
		}

		str = NppXml::attribute(styleNode, "fgColor");
		if (str)
		{
			unsigned long result = hexStrVal(str);
			s._fgColor = (RGB((result >> 16) & 0xFF, (result >> 8) & 0xFF, result & 0xFF)) | (result & 0xFF000000);
		}

		str = NppXml::attribute(styleNode, "bgColor");
		if (str)
		{
			unsigned long result = hexStrVal(str);
			s._bgColor = (RGB((result >> 16) & 0xFF, (result >> 8) & 0xFF, result & 0xFF)) | (result & 0xFF000000);
		}

		s._colorStyle = NppXml::intAttribute(styleNode, "colorStyle", COLORSTYLE_ALL);

		str = NppXml::attribute(styleNode, "fontName");
		if (str)
		{
			s._fontName = str;
			s._isFontEnabled = true;
		}

		s._fontStyle = NppXml::intAttribute(styleNode, "fontStyle", STYLE_NOT_USED);
		s._fontSize = NppXml::intAttribute(styleNode, "fontSize", STYLE_NOT_USED);

		s._nesting = NppXml::intAttribute(styleNode, "nesting", static_cast<int>(FONTSTYLE_NONE));

		str = NppXml::attribute(styleNode, "keywordClass");
		if (str)
		{
			s._keywordClass = getKwClassFromName(str);
		}

		NppXml::Node v = NppXml::firstChild(styleNode);
		if (v)
		{
			s._keywords = NppXml::getValue(v);
		}
	}
}

// Parameters.cpp:5439 — LexerStylerArray::addLexerStyler, verbatim.
void NppLexerStylerArray::addLexerStyler(const char* lexerName, const char* lexerDesc, const char* lexerUserExt, const NppXml::Element& lexerNode)
{
	_lexerStylerVect.emplace_back();
	NppLexerStyler& ls = _lexerStylerVect.back();

	if (lexerName)
		ls.setLexerName(string2wstring(lexerName).c_str());

	if (lexerDesc)
		ls.setLexerDesc(string2wstring(lexerDesc).c_str());

	if (lexerUserExt)
		ls.setLexerUserExt(string2wstring(lexerUserExt).c_str());

	for (NppXml::Element childNode = NppXml::firstChildElement(lexerNode, "WordsStyle");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "WordsStyle"))
	{
		const int styleID = NppXml::intAttribute(childNode, "styleID", -1);
		if (styleID != -1)
		{
			ls.addStyler(styleID, childNode);
		}
	}
}

// Parameters.cpp:5278 — feedStylerArray, verbatim.
bool NppParameters::feedStylerArray(const NppXml::Element& element)
{
	NppXml::Element styleRoot = NppXml::firstChildElement(element, "LexerStyles");
	if (!styleRoot) return false;

	// For each lexer
	for (NppXml::Element childNode = NppXml::firstChildElement(styleRoot, "LexerType");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "LexerType") )
	{
		const char* lexerName = NppXml::attribute(childNode, "name");
		const char* lexerDesc = NppXml::attribute(childNode, "desc");
		const char* lexerUserExt = NppXml::attribute(childNode, "ext");
		if (lexerName)
		{
			_lexerStylerVect.addLexerStyler(lexerName, lexerDesc, lexerUserExt, childNode);
			if (getBoolAttribute(childNode, "excluded"))
			{
				int index = getExternalLangIndexFromName(string2wstring(lexerName).c_str());
				if (index != -1)
					_nppGUI._excludedLangList.emplace_back(static_cast<LangType>(index + L_EXTERNAL));
			}
		}
	}

	_lexerStylerVect.sort();

	// The global styles for all lexers
	NppXml::Element globalStyleRoot = NppXml::firstChildElement(element, "GlobalStyles");
	if (!globalStyleRoot) return false;

	for (NppXml::Element childNode = NppXml::firstChildElement(globalStyleRoot, "WidgetStyle");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "WidgetStyle") )
	{
		const char* name = NppXml::attribute(childNode, "name");
		if (name && _widgetStyleArray.findByName(name))
			continue;

		const int styleID = NppXml::intAttribute(childNode, "styleID", -1);
		if (styleID != -1)
		{
			_widgetStyleArray.addStyler(styleID, childNode);
		}
	}

	return true;
}

// Parameters.cpp:5323 — addStyleDefaultColors, verbatim (the %.6lX
// re-serialization of the fromStyle colors included; the port's style names
// are UTF-8 std::string, so the wstring lookups convert — same keys).
int NppParameters::addStyleDefaultColors(
	NppXml::Element& globalStyleRoot,
	const std::wstring& name,
	const std::string& fgColor,
	const std::string& bgColor,
	const std::wstring& fromStyle,
	const std::string& styleID
)
{
	int result = 0;
	const NppStyle* pStyle = _widgetStyleArray.findByName(wstring2string(name));
	if (!pStyle)
	{
		NppXml::Element newStyle = NppXml::createChildElement(globalStyleRoot, "WidgetStyle");
		NppXml::setAttribute(newStyle, "name", wstring2string(name));
		NppXml::setAttribute(newStyle, "styleID", styleID);

		const NppStyle* pStyleFrom = fromStyle.empty() ? nullptr : _widgetStyleArray.findByName(wstring2string(fromStyle));
		if (pStyleFrom)
		{
			static constexpr size_t bufSize = 7;
			if (!fgColor.empty())
			{
				char strColor[bufSize] = { '\0' };
				std::snprintf(strColor, bufSize, "%.6lX", static_cast<unsigned long>(RGBHEX(pStyleFrom->_fgColor)));
				NppXml::setAttribute(newStyle, "fgColor", strColor);
			}

			if (!bgColor.empty())
			{
				char strColor[bufSize] = { '\0' };
				std::snprintf(strColor, bufSize, "%.6lX", static_cast<unsigned long>(RGBHEX(pStyleFrom->_bgColor)));
				NppXml::setAttribute(newStyle, "bgColor", strColor);
			}

			result = 2;
		}
		else
		{
			if (!fgColor.empty())
			{
				NppXml::setAttribute(newStyle, "fgColor", fgColor);
			}

			if (!bgColor.empty())
			{
				NppXml::setAttribute(newStyle, "bgColor", bgColor);
			}

			result = 1;
		}


		if (!fgColor.empty() || !bgColor.empty())
		{
			_widgetStyleArray.addStyler(0, newStyle);
			return result;
		}
		return -1;
	}
	return result;
}

// Parameters.cpp:5391 — addDefaultStyles, verbatim. The styleID strings and
// the derivation pairs (multi-select ← Selected text colour etc.) are the
// reference's, down to the FINDDLG/TABBAR/EOL/NPC literal colors.
void NppParameters::addDefaultStyles(const NppXml::Element& element)
{
	// check void ScintillaEditView::performGlobalStyles() for default colors

	NppXml::Element globalStyleRoot = NppXml::firstChildElement(element, "GlobalStyles");
	if (!globalStyleRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(globalStyleRoot, "WidgetStyle");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "WidgetStyle"))
	{
		const int styleID = NppXml::intAttribute(childNode, "styleID", -1);
		if (styleID != -1)
		{
			_widgetStyleArray.addStyler(styleID, childNode);
		}
	}

	addStyleDefaultColors(globalStyleRoot, L"Multi-selected text color", "", "C0C0C0", L"Selected text colour"); // liteGrey
	addStyleDefaultColors(globalStyleRoot, L"Multi-edit carets color", "404040", "", L"Caret colour"); // darkGrey

	addStyleDefaultColors(globalStyleRoot, L"Bookmark margin", "", "C0C0C0", L"Line number margin");
	addStyleDefaultColors(globalStyleRoot, L"Change History margin", "", "C0C0C0", L"Line number margin");

	addStyleDefaultColors(globalStyleRoot, L"Change History modified", "FF8000", "FF8000");
	addStyleDefaultColors(globalStyleRoot, L"Change History revert modified", "A0C000", "A0C000");
	addStyleDefaultColors(globalStyleRoot, L"Change History revert origin", "40A0BF", "40A0BF");
	addStyleDefaultColors(globalStyleRoot, L"Change History saved", "00A000", "00A000");

	addStyleDefaultColors(globalStyleRoot, FINDDLG_STAUSNOTFOUND_COLOR, "FF0000", "");
	addStyleDefaultColors(globalStyleRoot, FINDDLG_STAUSMESSAGE_COLOR, "0000FF", "");
	addStyleDefaultColors(globalStyleRoot, FINDDLG_STAUSREACHED_COLOR, "008000", "");

	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_1, "", "F3F0CB");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_2, "", "DBF3CB");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_3, "", "CBDBF3");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_4, "", "F3DBCB");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_5, "", "F3CBEE");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_DM_1, "", "807848");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_DM_2, "", "568048");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_DM_3, "", "507094");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_DM_4, "", "804849");
	addStyleDefaultColors(globalStyleRoot, TABBAR_INDIVIDUALCOLOR_DM_5, "", "754880");

	addStyleDefaultColors(globalStyleRoot, L"EOL custom color", "DADADA");
	addStyleDefaultColors(globalStyleRoot, g_npcStyleName, "DADADA", "", L"White space symbol");
}

// Parameters.cpp:2183 — getUserStylersFromXmlTree, verbatim.
bool NppParameters::getUserStylersFromXmlTree()
{
	NppXml::Element root = NppXml::firstChildElement(_pXmlUserStylerDoc._doc, "NotepadPlus");
	if (!root)
		return false;

	addDefaultStyles(root);	// make sure that GlobalStyles > WidgetStyles has certain elements, allowing defaults to be populated based on other existing WidgetStyles if needed
	updateFromModelXml(root, ConfXml::styles);	// look for any WidgetStyles or LexerType>WordsStyles that are missing in the current XML and populate from Model if needed
	return feedStylerArray(root);	// transfer the XML data structure into Notepad++'s internal data structure
}

// Parameters.cpp:1520-1563 — the stylers.xml chapter of load(). The
// ThemeSwitcher bootstrap (:1565-1566 _stylesXmlPath +
// addDefaultThemeFromXml) is the Phase-38 seam — the theme chooser list;
// the factory editor behavior is fully driven by the tables fed here.
void NppParameters::loadStylersXml()
{
	// PORT SEAM: the reference fills the tables once per process (load()
	// runs once on a fresh singleton); the suite re-runs load() against
	// redirected dirs (p21 pattern), so the chapter starts from cleared
	// tables + a released document (same rationale as loadLangsXml's
	// resetLangList). Phase 38 adds the ThemeSwitcher list to the reset —
	// the reference appends the default theme entry once per process.
	_widgetStyleArray.clear();
	_lexerStylerVect.clear();
	_themeSwitcher.clearThemeList();
	delete _pXmlUserStylerDoc._doc;
	_pXmlUserStylerDoc._doc = nullptr;

	const std::wstring& userPath = nppAppDefaults()._userPath;
	const std::wstring& nppPath = nppAppDefaults()._nppPath;

	// stylers.xml : for per-user //
	_stylerPath = userPath;
	pathAppend(_stylerPath, L"stylers.xml");

	if (!nppDoesFileExist(_stylerPath.c_str()))
	{
		std::wstring srcStylersPath(nppPath);
		pathAppend(srcStylersPath, L"stylers.model.xml");
		// ::CopyFile(..., TRUE) — bFailIfExists TRUE is inert here (the
		// branch only runs when the destination is absent).
		static_cast<void>(copyModelFile(srcStylersPath, _stylerPath));
	}

	if (_nppGUI._themeName.empty() || (!nppDoesFileExist(_nppGUI._themeName.c_str())))
		_nppGUI._themeName.assign(_stylerPath);

	_pXmlUserStylerDoc._path = _nppGUI._themeName;
	_pXmlUserStylerDoc._doc = new NppXml::NewDocument();

	const bool loadOkay = NppXml::loadFile(_pXmlUserStylerDoc._doc, _pXmlUserStylerDoc._path.c_str());
	if (!loadOkay)
	{
		// "Load "<path>" failed!" / "Load stylers.xml failed" — reference
		// :1541-1556 (NativeLangSpeaker LoadStylersFailed first,
		// darkMessageBoxW fallback; the port has one host seam; a null host
		// skips the box). isAllLoaded = false: the tables stay empty, the
		// editor keeps Scintilla's built-in defaults — the reference's
		// degraded state too.
		if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
		{
			const std::wstring boxText = std::wstring(L"Load \"") + _stylerPath + L"\" failed!";
			host->messageBoxOk(boxText.c_str(), L"Load stylers.xml failed");
		}

		delete _pXmlUserStylerDoc._doc;
		_pXmlUserStylerDoc._doc = nullptr;
	}
	else
		getUserStylersFromXmlTree();

	// Phase 38 (reference :1563-1565): the ThemeSwitcher bootstrap — the
	// default theme entry heads the chooser list, its path is the fallback
	// theme file the Style Configurator reads.
	_themeSwitcher._stylesXmlPath = _stylerPath;
	// Firstly, add the default theme
	_themeSwitcher.addDefaultThemeFromXml(_stylerPath);
}

// Parameters.cpp:902-909 — ThemeSwitcher::getThemeFromXmlFileName, verbatim
// (PathFindFileNameW + PathRemoveExtensionW; the port strips the last dot
// suffix of the file name instead — same result for the *.xml themes).
std::wstring ThemeSwitcher::getThemeFromXmlFileName(const wchar_t* xmlFullPath)
{
	if (!xmlFullPath || !xmlFullPath[0])
		return L"";

	std::wstring fn(xmlFullPath);
	const size_t sep = fn.find_last_of(L"\\/");
	fn = (sep == std::wstring::npos) ? fn : fn.substr(sep + 1);

	const size_t dot = fn.find_last_of(L'.');
	if (dot != std::wstring::npos)
		fn.erase(dot);
	return fn;
}

// ---------------------------------------------------------------------------
// Phase 61 — the LocalizationSwitcher + nativeLang.xml chapter.
// ---------------------------------------------------------------------------

// localizationString.h:18-116 — localizationDefs, verbatim (the language
// display names ↔ file names table; the reference includes the header from
// Parameters.cpp:65, the port keeps the table at its only consumer). The
// order is the combo's order when the localization dir ships everything.
static const LocalizationSwitcher::LocalizationDefinition localizationDefs[] =
{
	{L"English",                L"english.xml"},
	{L"English (customizable)", L"english_customizable.xml"},
	{L"Français",               L"french.xml"},
	{L"台灣繁體",                L"taiwaneseMandarin.xml"},
	{L"中文简体",                L"chineseSimplified.xml"},
	{L"한국어",                  L"korean.xml"},
	{L"ລາວ",                    L"lao.xml"},
	{L"日本語",                  L"japanese.xml"},
	{L"Deutsch",                L"german.xml"},
	{L"Español",                L"spanish.xml"},
	{L"Italiano",               L"italian.xml"},
	{L"Português",              L"portuguese.xml"},
	{L"Português (Brasil)",     L"brazilian_portuguese.xml"},
	{L"Nederlands",             L"dutch.xml"},
	{L"Русский",                L"russian.xml"},
	{L"Polski",                 L"polish.xml"},
	{L"Català",                 L"catalan.xml"},
	{L"Česky",                  L"czech.xml"},
	{L"Magyar",                 L"hungarian.xml"},
	{L"Română",                 L"romanian.xml"},
	{L"Türkçe",                 L"turkish.xml"},
	{L"فارسی",                  L"farsi.xml"},
	{L"Українська",             L"ukrainian.xml"},
	{L"עברית",                  L"hebrew.xml"},
	{L"Nynorsk",                L"nynorsk.xml"},
	{L"Norsk",                  L"norwegian.xml"},
	{L"Occitan",                L"occitan.xml"},
	{L"ไทย",                    L"thai.xml"},
	{L"Furlan",                 L"friulian.xml"},
	{L"العربية",                L"arabic.xml"},
	{L"Suomi",                  L"finnish.xml"},
	{L"Lietuvių",               L"lithuanian.xml"},
	{L"Ελληνικά",               L"greek.xml"},
	{L"Svenska",                L"swedish.xml"},
	{L"Galego",                 L"galician.xml"},
	{L"Slovenščina",            L"slovenian.xml"},
	{L"Slovenčina",             L"slovak.xml"},
	{L"Dansk",                  L"danish.xml"},
	{L"Estremeñu",              L"extremaduran.xml"},
	{L"Žemaitiu ruoda",         L"samogitian.xml"},
	{L"Български",              L"bulgarian.xml"},
	{L"Bahasa Indonesia",       L"indonesian.xml"},
	{L"Gjuha shqipe",           L"albanian.xml"},
	{L"Hrvatski",               L"croatian.xml"},
	{L"ქართული ენა",            L"georgian.xml"},
	{L"Euskara",                L"basque.xml"},
	{L"Español (Argentina)",    L"spanish_ar.xml"},
	{L"Беларуская мова",        L"belarusian.xml"},
	{L"Srpski",                 L"serbian.xml"},
	{L"Cрпски",                 L"serbianCyrillic.xml"},
	{L"Bahasa Melayu",          L"malay.xml"},
	{L"മലയാളം",              L"malayalam.xml"},
	{L"Lëtzebuergesch",         L"luxembourgish.xml"},
	{L"Tagalog",                L"tagalog.xml"},
	{L"Afrikaans",              L"afrikaans.xml"},
	{L"Қазақша",                L"kazakh.xml"},
	{L"O‘zbekcha",              L"uzbek.xml"},
	{L"Ўзбекча",                L"uzbekCyrillic.xml"},
	{L"Кыргыз тили",            L"kyrgyz.xml"},
	{L"Македонски јазик",       L"macedonian.xml"},
	{L"latviešu valoda",        L"latvian.xml"},
	{L"தமிழ்",                  L"tamil.xml"},
	{L"Azərbaycan dili",        L"azerbaijani.xml"},
	{L"Bosanski",               L"bosnian.xml"},
	{L"Esperanto",              L"esperanto.xml"},
	{L"Zeneize",                L"ligurian.xml"},
	{L"हिन्दी",                    L"hindi.xml"},
	{L"Sardu",                  L"sardinian.xml"},
	{L"ئۇيغۇرچە",               L"uyghur.xml"},
	{L"తెలుగు",                  L"telugu.xml"},
	{L"aragonés",               L"aragonese.xml"},
	{L"বাংলা",                   L"bengali.xml"},
	{L"සිංහල",                  L"sinhala.xml"},
	{L"Taqbaylit",              L"kabyle.xml"},
	{L"मराठी",                   L"marathi.xml"},
	{L"tiếng Việt",             L"vietnamese.xml"},
	{L"Aranés",                 L"aranese.xml"},
	{L"ગુજરાતી",                 L"gujarati.xml"},
	{L"Монгол хэл",             L"mongolian.xml"},
	{L"اُردُو‎",              L"urdu.xml"},
	{L"ಕನ್ನಡ‎",             L"kannada.xml"},
	{L"Cymraeg",                L"welsh.xml"},
	{L"eesti keel",             L"estonian.xml"},
	{L"Тоҷик",                  L"tajikCyrillic.xml"},
	{L"татарча",                L"tatar.xml"},
	{L"ਪੰਜਾਬੀ",                   L"punjabi.xml"},
	{L"Corsu",                  L"corsican.xml"},
	{L"Brezhoneg",              L"breton.xml"},
	{L"کوردی‬",            L"kurdish.xml"},
	{L"Pig Latin",              L"piglatin.xml"},
	{L"Zulu",                   L"zulu.xml"},
	{L"Vèneto",                 L"venetian.xml"},
	{L"Gaeilge",                L"irish.xml"},
	{L"नेपाली",                   L"nepali.xml"},
	{L"香港繁體",                L"hongKongCantonese.xml"},
	{L"Аԥсуа бызшәа",           L"abkhazian.xml"}
};

// Parameters.cpp:857-865 — getLangFromXmlFileName, verbatim (the reference
// gets the bare file name from the caller; the port's callers pass either
// form, and the scan site passes the full path — nppPathFindFileName first,
// same as addLanguageFromXml does below).
std::wstring LocalizationSwitcher::getLangFromXmlFileName(const wchar_t* fn)
{
	for (const auto& locDef : localizationDefs)
	{
		if (::_wcsicmp(fn, locDef._xmlFileName) == 0)
			return locDef._langName;
	}
	return L"";
}

// Parameters.cpp:868-876 — getXmlFilePathFromLangName, verbatim.
std::wstring LocalizationSwitcher::getXmlFilePathFromLangName(const wchar_t *langName) const
{
	for (size_t i = 0, len = _localizationList.size(); i < len ; ++i)
	{
		if (_wcsicmp(langName, _localizationList[i].first.c_str()) == 0)
			return _localizationList[i].second;
	}
	return std::wstring();
}

// Parameters.cpp:879-890 — addLanguageFromXml, verbatim (PathFindFileNameW →
// nppPathFindFileName).
bool LocalizationSwitcher::addLanguageFromXml(const std::wstring& xmlFullPath)
{
	const wchar_t * fn = nppPathFindFileName(xmlFullPath);
	const std::wstring foundLang = getLangFromXmlFileName(fn);
	if (!foundLang.empty())
	{
		_localizationList.emplace_back(foundLang, xmlFullPath);
		return true;
	}
	return false;
}

// Parameters.cpp:892-899 — switchToLang, verbatim; CopyFileW(..., FALSE) →
// copyModelFile (overwrite-allowed stream copy, Tier-2). This copy IS the
// "save the chosen language" step — localization has no config.xml entry
// (the reference works the same: the chosen file is copied to
// <userPath>/nativeLang.xml, which the boot chapter reads back).
bool LocalizationSwitcher::switchToLang(const wchar_t *lang2switch) const
{
	const std::wstring langPath = getXmlFilePathFromLangName(lang2switch);
	if (langPath.empty())
		return false;

	return copyModelFile(langPath, _nativeLangPath);
}

// Parameters.cpp:1623-1656 — the nativeLang.xml chapter of load(). The
// reference's isAllLoaded = false tail is the port's "document stays
// nullptr" convention (no load accumulator — see loadLangsXml's note).
void NppParameters::loadNativeLangXml()
{
	// PORT SEAM: the reference loads once per process; the suite re-runs
	// load() against redirected dirs, so release the previous document
	// first (the loadStylersXml pattern).
	delete _pXmlNativeLangDoc;
	_pXmlNativeLangDoc = nullptr;

	//----------------------------------------------//
	// nativeLang.xml : for per-user				//
	// In case of absence of user's nativeLang.xml, //
	// We'll look in the Notepad++ Dir.			    //
	//----------------------------------------------//

	std::wstring nativeLangPath;
	nativeLangPath = nppAppDefaults()._userPath;
	pathAppend(nativeLangPath, L"nativeLang.xml");

	// LocalizationSwitcher should use always user path
	_localizationSwitcher._nativeLangPath = nativeLangPath;

	if (!_startWithLocFileName.empty()) // localization argument detected, use user wished localization
	{
		// overwrite nativeLangPath variable
		nativeLangPath = nppAppDefaults()._nppPath;
		pathAppend(nativeLangPath, L"localization/");
		pathAppend(nativeLangPath, _startWithLocFileName);
	}
	else // use %appdata% location, or (if absence then) npp installed location
	{
		if (!nppDoesFileExist(nativeLangPath.c_str()))
		{
			nativeLangPath = nppAppDefaults()._nppPath;
			pathAppend(nativeLangPath, L"nativeLang.xml");
		}
	}

	_pXmlNativeLangDoc = new NppXml::NewDocument();
	const bool loadOkay = NppXml::loadFileNativeLang(_pXmlNativeLangDoc, nativeLangPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlNativeLangDoc;
		_pXmlNativeLangDoc = nullptr;
	}
}

// Parameters.cpp:1242-1267 — reloadLang, verbatim (existence pair + the
// user → nppDir fallback + the re-load; the reference's reload does NOT
// re-seed _nativeLangPath — the switcher keeps the boot value).
bool NppParameters::reloadLang()
{
	// use user path
	std::wstring nativeLangPath(_localizationSwitcher._nativeLangPath);

	// if "nativeLang.xml" does not exist, use npp path
	if (!nppDoesFileExist(nativeLangPath.c_str()))
	{
		nativeLangPath = nppAppDefaults()._nppPath;
		pathAppend(nativeLangPath, std::wstring(L"nativeLang.xml"));
		if (!nppDoesFileExist(nativeLangPath.c_str()))
			return false;
	}

	delete _pXmlNativeLangDoc;

	_pXmlNativeLangDoc = new NppXml::NewDocument();
	const bool loadOkay = NppXml::loadFileNativeLang(_pXmlNativeLangDoc, nativeLangPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlNativeLangDoc;
		_pXmlNativeLangDoc = nullptr;
		return false;
	}
	return loadOkay;
}

// ---------------------------------------------------------------------------
// Phase 38 — the Style Chooser chapter: theme reload + the custom-color
// seeds the Style Configurator keeps live (individual tab colors, Find
// status colors) + the font-family list for its font combo.
// ---------------------------------------------------------------------------

// Parameters.cpp:1198-1236 — reloadStylers, verbatim except the external-
// lexer reload loop (:1224-1232 — plugins seam) and the NativeLangSpeaker
// "LoadStylersFailed" box, which maps to the host seam (same pattern as
// loadStylersXml's load-failure box above).
bool NppParameters::reloadStylers(const wchar_t* stylePath)
{
	delete _pXmlUserStylerDoc._doc;

	_pXmlUserStylerDoc._path = stylePath ? stylePath : _stylerPath.c_str();
	_pXmlUserStylerDoc._doc = new NppXml::NewDocument();

	const bool loadOkay = NppXml::loadFile(_pXmlUserStylerDoc._doc, _pXmlUserStylerDoc._path.c_str());
	if (!loadOkay)
	{
		// "Load "$STR_REPLACE$" failed!" / "Load stylers.xml failed"
		// (:1206-1220) — host seam (a null host skips the box).
		if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
		{
			const std::wstring boxText = std::wstring(L"Load \"") + _pXmlUserStylerDoc._path + L"\" failed!";
			host->messageBoxOk(boxText.c_str(), L"Load stylers.xml failed");
		}

		delete _pXmlUserStylerDoc._doc;
		_pXmlUserStylerDoc._doc = nullptr;
		return false;
	}
	_lexerStylerVect.clear();
	_widgetStyleArray.clear();

	getUserStylersFromXmlTree();

	// Reload plugin styles. — PORT SEAM: getExternalLexerDoc() is always
	// empty without the plugin system (fresh-install state of the
	// reference); the loop joins the plugins chapter.
	return true;
}

// Parameters.cpp:9368-9432 — initTabCustomColors, verbatim. The unset
// (black) style colors keep the factory hue: loadFromRGB(0) would turn the
// hue achromatic, so the reference guards each assignment with the style
// existing; a present-but-unset "Tab color N" (bgColor 0, the stylers.model
// default) still seeds the achromatic hue exactly like Windows.
void NppParameters::initTabCustomColors()
{
	NppStyleArray& stylers = getMiscStylerArray();

	const NppStyle* pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_1));
	if (pStyle)
	{
		individualTabHues[0].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_2));
	if (pStyle)
	{
		individualTabHues[1].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_3));
	if (pStyle)
	{
		individualTabHues[2].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_4));
	if (pStyle)
	{
		individualTabHues[3].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_5));
	if (pStyle)
	{
		individualTabHues[4].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_DM_1));
	if (pStyle)
	{
		individualTabHuesFor_Dark[0].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_DM_2));
	if (pStyle)
	{
		individualTabHuesFor_Dark[1].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_DM_3));
	if (pStyle)
	{
		individualTabHuesFor_Dark[2].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_DM_4));
	if (pStyle)
	{
		individualTabHuesFor_Dark[3].loadFromRGB(pStyle->_bgColor);
	}

	pStyle = stylers.findByName(wstring2string(TABBAR_INDIVIDUALCOLOR_DM_5));
	if (pStyle)
	{
		individualTabHuesFor_Dark[4].loadFromRGB(pStyle->_bgColor);
	}
}

// Parameters.cpp:9435-9445 — verbatim.
void NppParameters::setIndividualTabColor(COLORREF colour2Set, int colourIndex, bool isDarkMode)
{
	if ((colourIndex < 0) || (colourIndex >= TAB_COLORS_COUNT)) return;

	if (isDarkMode)
		individualTabHuesFor_Dark[colourIndex].loadFromRGB(colour2Set);
	else
		individualTabHues[colourIndex].loadFromRGB(colour2Set);

	return;
}

// Parameters.cpp:9447-9474 — verbatim.
COLORREF NppParameters::getIndividualTabColor(int colourIndex, bool isDarkMode, bool saturated)
{
	if ((colourIndex < 0) || (colourIndex >= TAB_COLORS_COUNT)) return {};

	NppHlsColour result;
	if (isDarkMode)
	{
		result = individualTabHuesFor_Dark[colourIndex];

		if (saturated)
		{
			result._lightness = 146;
			result._saturation = std::min(240, result._saturation + 100);
		}
	}
	else
	{
		result = individualTabHues[colourIndex];

		if (saturated)
		{
			result._lightness = 140;
			result._saturation = std::min(240, result._saturation + 30);
		}
	}

	return result.toRGB();
}

// Parameters.cpp:9476-9498 — verbatim (the 4th orange slot stays factory:
// the reference binds only the three named styles).
void NppParameters::initFindDlgStatusMsgCustomColors()
{
	NppStyleArray& stylers = getMiscStylerArray();

	const NppStyle* pStyle = stylers.findByName(wstring2string(FINDDLG_STAUSNOTFOUND_COLOR));
	if (pStyle)
	{
		findDlgStatusMessageColor[0] = pStyle->_fgColor;
	}

	pStyle = stylers.findByName(wstring2string(FINDDLG_STAUSMESSAGE_COLOR));
	if (pStyle)
	{
		findDlgStatusMessageColor[1] = pStyle->_fgColor;
	}

	pStyle = stylers.findByName(wstring2string(FINDDLG_STAUSREACHED_COLOR));
	if (pStyle)
	{
		findDlgStatusMessageColor[2] = pStyle->_fgColor;
	}
}

// Parameters.cpp:9500-9507 — verbatim.
void NppParameters::setFindDlgStatusMsgIndexColor(COLORREF colour2Set, int colourIndex)
{
	if (colourIndex < 0 || colourIndex > 2) return;

	findDlgStatusMessageColor[colourIndex] = colour2Set;

	return;
}

// Parameters.cpp:9509-9514 — verbatim.
COLORREF NppParameters::getFindDlgStatusMsgColor(int colourIndex)
{
	if (colourIndex < 0 || colourIndex >= static_cast<int>(findDlgStatusMessageColor.size())) return black;

	return findDlgStatusMessageColor[colourIndex];
}

// Parameters.cpp:1058-1090 — prepareFontsFamilies. Windows enumerates GDI
// font families (EnumFonts LOGFONT default charset, sorted); the macOS
// equivalent is CTFontManagerCopyAvailableFontFamilyNames (sorted already),
// implemented in NppFontFamilies.mm (Tier-2 — same list, same combo).
void NppParameters::prepareFontsFamilies()
{
	extern std::vector<std::wstring> nppEnumerateFontFamilies();
	_fontlist = nppEnumerateFontFamilies();
}

// Parameters.cpp:2518 — updateStylesXml, verbatim: the WidgetStyle map keys
// (styleID 1-256 else the name), the Default-Style default colors, the
// useDefaultColors rule (themes only — stylers.xml keeps the user/model
// colors), the javascript.js ← embedded-javascript color inheritance table
// and the three clone/merge levels (GlobalStyles, LexerType, WordsStyle).
void NppParameters::updateStylesXml(const NppXml::Element& rootUser, const std::wstring& userDocPath, const NppXml::Element& rootModel, NppXml::Element& mainElemUser, const NppXml::Element& mainElemModel)
{
	std::string defaultFgColor, defaultBgColor;

	auto endsWith = [](std::wstring const& fullString, std::wstring const& suffix) -> bool
	{
		if (fullString.length() >= suffix.length())
		{
			// Compare the last 'suffix.length()' characters of 'fullString' with 'suffix'
			return fullString.compare(fullString.length() - suffix.length(), suffix.length(), suffix) == 0;
		}
		else
		{
			return false;
		}
	};
	const bool useDefaultColors = !endsWith(userDocPath, L"stylers.xml"); // use the Colors from "Default Style", except when it's stylers.xml

	// Start with GlobalStyles
	//		(even though it comes later in the actual XML file, need to be able to extract the defaultFgColor and defaultBgColor before doing the individual lexers)
	NppXml::Element gsUser = NppXml::firstChildElement(rootUser, "GlobalStyles");
	NppXml::Element gsModel = NppXml::firstChildElement(rootModel, "GlobalStyles");
	if (!gsUser || !gsModel)
		return;

	// map UserStyler's widget styleID||name -> node-pointer
	std::map<std::string, NppXml::Element> mapUserWidgets{};
	for (NppXml::Element widgetFromUser = NppXml::firstChildElement(gsUser, "WidgetStyle");
		widgetFromUser;
		widgetFromUser = NppXml::nextSiblingElement(widgetFromUser, "WidgetStyle"))
	{
		// use StyleID for the map's key, or if styleID not found or if "0" then use the widget's name (lowercase) instead
		const int styleID = NppXml::intAttribute(widgetFromUser, "styleID", 0);
		std::string widgetKey;
		if (styleID > 0 && styleID <= 256)
			widgetKey = std::to_string(styleID);
		else if (const char* name = NppXml::attribute(widgetFromUser, "name"); name)
			widgetKey = name;

		// add widget to map using the key
		if (!widgetKey.empty())
		{
			mapUserWidgets[widgetKey] = widgetFromUser;

			// save the colors from <WidgetStyle name="Default Style" styleID="32" ...>
			if (widgetKey == "32")
			{
				defaultFgColor = NppXml::attribute(widgetFromUser, "fgColor");
				defaultBgColor = NppXml::attribute(widgetFromUser, "bgColor");
			}
		}
	}

	// for each WidgetStyle in the model,
	for (NppXml::Element widgetFromModel = NppXml::firstChildElement(gsModel, "WidgetStyle");
		widgetFromModel;
		widgetFromModel = NppXml::nextSiblingElement(widgetFromModel, "WidgetStyle"))
	{
		// extract the key
		const int styleID = NppXml::intAttribute(widgetFromModel, "styleID", 0);
		std::string widgetKey;
		if (styleID > 0 && styleID <= 256)
			widgetKey = std::to_string(styleID);
		else if (const char* name = NppXml::attribute(widgetFromModel, "name"); name)
			widgetKey = name;

		if (widgetKey.empty())
			continue;

		// see if WidgetStyle already exists in UserStyles
		if (mapUserWidgets.contains(widgetKey))
		{
			// if so, see if I need to update individual attributes
			for (NppXml::Attribute attrModel = NppXml::firstAttribute(widgetFromModel);
				attrModel;
				attrModel = NppXml::next(attrModel))
			{
				// if attribute not in user, need to add it (but leave it alone if it's there but an empty string, because then it's intentionally set blank)
				const char* attrName = NppXml::getName(attrModel);
				const char* pcUserValue = NppXml::attribute(mapUserWidgets[widgetKey], attrName);
				if (!pcUserValue)
				{
					NppXml::setAttribute(mapUserWidgets[widgetKey], attrName, NppXml::getValue(attrModel));

					if (useDefaultColors)
					{
						// override the value from the model file with the default value, for fgColor and bgColor only
						if (std::strcmp(attrName, "fgColor") == 0)
							NppXml::setAttribute(mapUserWidgets[widgetKey], attrName, defaultFgColor);
						else if (std::strcmp(attrName, "bgColor") == 0)
							NppXml::setAttribute(mapUserWidgets[widgetKey], attrName, defaultBgColor);
					}
				}
			}
		}
		else
		{
			// otherwise, need to duplicate/clone from model to userStyles
			NppXml::Element p_cloneElement = NppXml::insertEndChild(gsUser, widgetFromModel);

			// if using the default colors, need to override fgColor and bgColor
			if (useDefaultColors)
			{
				if (NppXml::attribute(p_cloneElement, "fgColor"))
					NppXml::setAttribute(p_cloneElement, "fgColor", defaultFgColor);
				if (NppXml::attribute(p_cloneElement, "bgColor"))
					NppXml::setAttribute(p_cloneElement, "bgColor", defaultBgColor);
			}
		}
	}


	// map UserStyler's lexer name -> element-pointer
	std::map<std::string, NppXml::Element> mapUserLexers{};
	for (NppXml::Element lexerFromUser = NppXml::firstChildElement(mainElemUser, "LexerType");
		lexerFromUser;
		lexerFromUser = NppXml::nextSiblingElement(lexerFromUser, "LexerType"))
	{
		const char* lexerName = NppXml::attribute(lexerFromUser, "name");
		if (lexerName)
			mapUserLexers[lexerName] = lexerFromUser;
	}

	// For each lexer in the model,
	for (NppXml::Element lexerFromModel = NppXml::firstChildElement(mainElemModel, "LexerType");
		lexerFromModel;
		lexerFromModel = NppXml::nextSiblingElement(lexerFromModel, "LexerType"))
	{
		const char* modelLexerName = NppXml::attribute(lexerFromModel, "name");

		if (!modelLexerName)
			continue;

		// map styleID numbers: index will be the target dot-js ID, intermediate index is fgColor/bgColor, stored value will be the source embedded-javascript color string
		std::map <std::string, std::map<std::string, std::string>> mapColorsEmbeddedToDotJs;
		if (std::strcmp(modelLexerName, "javascript.js") == 0 && mapUserLexers.contains("javascript"))
		{
			NppXml::Element srcEmbeddedLexer = mapUserLexers["javascript"];

			// iterate through each embedded WordsStyle element
			for (NppXml::Element embeddedWordsStyle = NppXml::firstChildElement(srcEmbeddedLexer, "WordsStyle");
				embeddedWordsStyle;
				embeddedWordsStyle = NppXml::nextSiblingElement(embeddedWordsStyle, "WordsStyle"))
			{
				const char* embeddedID = NppXml::attribute(embeddedWordsStyle, "styleID");
				const char* embeddedFG = NppXml::attribute(embeddedWordsStyle, "fgColor");
				const char* embeddedBG = NppXml::attribute(embeddedWordsStyle, "bgColor");
				if (embeddedID)
				{
					auto do_embedded_to_dot_js_map = [](std::map <std::string, std::map<std::string, std::string>>&colorid_map, const std::string& dotjs_id, const std::string& emb_id_desired, const char* embID, const char* embFG, const char* embBG) {
						if (emb_id_desired == embID)
						{
							if (embFG)
								colorid_map[dotjs_id]["fgColor"] = embFG;
							if (embBG)
								colorid_map[dotjs_id]["bgColor"] = embBG;
						}
					};
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "11", "41", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::DEFAULT from EMBEDDED::DEFAULT
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "4", "45", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::NUMBER from EMBEDDED::NUMBER
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "16", "46", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::TYPE_WORD<type1> from EMBEDDED::WORD
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "5", "47", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::INSTRUCTION_WORD <instre1> from EMBEDDED::KEYWORD <instre1>
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "19", "47", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::WINDOW_INSTRUCTION <instre2> also from EMBEDDED::KEYWORD <instre1> (there isn't 1:1 mapping, so multiple .js styles inherit from from same embedded style)
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "6", "48", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::STRING from EMBEDDED::DOUBLE STRING
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "20", "48", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::STRING_RAW also from EMBEDDED::DOUBLE STRING
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "7", "49", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::CHARACTER from EMBEDDED::SINGLE STRING
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "10", "50", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::OPERATOR from EMBEDDED::SYMBOLS
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "14", "52", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::REGEX from EMBEDDED::REGEX
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "1", "42", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::COMMENT from EMBEDDED::COMMENT
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "2", "43", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::COMMENT LINE from EMBEDDED::COMMENT LINE
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "3", "44", embeddedID, embeddedFG, embeddedBG);     // get DOTJS::COMMENT DOC from EMBEDDED::COMMENT DOC
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "15", "44", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::COMMENT LINE DOC also from EMBEDDED::COMMENT DOC
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "17", "44", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::COMMENT LINE DOC also from EMBEDDED::COMMENT DOC
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "18", "44", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::COMMENT DOC KEYWORD also from EMBEDDED::COMMENT DOC
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "19", "44", embeddedID, embeddedFG, embeddedBG);    // get DOTJS::COMMENT DOC KEYWORD ERROR also from EMBEDDED::COMMENT DOC
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "128", "200", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "129", "201", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "130", "202", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "131", "203", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "132", "204", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "133", "205", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "134", "206", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
					do_embedded_to_dot_js_map(mapColorsEmbeddedToDotJs, "135", "207", embeddedID, embeddedFG, embeddedBG);  // get DOTJS::USER* from EMBEDDED::USER*
				}
			}
		}

		// see if lexer already exists in UserStyles
		if (mapUserLexers.contains(modelLexerName))
		{
			// if so, see if I need to update individual entries

			// first, enumerate each words-style ID -> element-pointer, so I know what's already there
			std::map<std::string, NppXml::Element> mapUserWordsStyles{};
			for (NppXml::Element wordsStyleFromUser = NppXml::firstChildElement(mapUserLexers[modelLexerName], "WordsStyle");
				wordsStyleFromUser;
				wordsStyleFromUser = NppXml::nextSiblingElement(wordsStyleFromUser, "WordsStyle"))
			{
				const char* wordsStyleID = NppXml::attribute(wordsStyleFromUser, "styleID");
				if (wordsStyleID)
					mapUserWordsStyles[wordsStyleID] = wordsStyleFromUser;
			}

			// then, for each words-style in the Model, check to see if it already exists in the user list
			for (NppXml::Element wordsStyleFromModel = NppXml::firstChildElement(lexerFromModel, "WordsStyle");
				wordsStyleFromModel;
				wordsStyleFromModel = NppXml::nextSiblingElement(wordsStyleFromModel, "WordsStyle"))
			{
				std::string modelWordsStyleID = NppXml::attribute(wordsStyleFromModel, "styleID", "");
				if (modelWordsStyleID.empty())
					continue;

				// does it exist in User already?
				if (mapUserWordsStyles.contains(modelWordsStyleID))
				{
					// if already exists, check for missing attributes

					// need the element from user, to be able to check its attributes against the model's attributes
					NppXml::Element elementFromUser = mapUserWordsStyles[modelWordsStyleID];

					// loop through each attribute in the model's element
					for (NppXml::Attribute attrModel = NppXml::firstAttribute(wordsStyleFromModel);
						attrModel;
						attrModel = NppXml::next(attrModel))
					{
						// if attribute not in user, need to add it (but leave it alone if it's there but an empty string, because then it's intentionally set blank)
						const char* attrName = NppXml::getName(attrModel);
						const char* pcUserValue = NppXml::attribute(elementFromUser, attrName);
						if (!pcUserValue)
						{
							NppXml::setAttribute(elementFromUser, attrName, NppXml::getValue(attrModel));

							if (useDefaultColors)
							{
								std::string newFg = defaultFgColor;
								std::string newBg = defaultBgColor;
								std::string dest_id = NppXml::attribute(elementFromUser, "styleID", "");
								if (!dest_id.empty() && mapColorsEmbeddedToDotJs.contains(dest_id))
								{
									//std::string src_id = mapColorsEmbeddedToDotJs[dest_id];
									if (std::strcmp(attrName, "fgColor") == 0 && mapColorsEmbeddedToDotJs[dest_id].contains(attrName))
										newFg =  mapColorsEmbeddedToDotJs[dest_id][attrName];
									if (std::strcmp(attrName, "bgColor") == 0 && mapColorsEmbeddedToDotJs[dest_id].contains(attrName))
										newBg = mapColorsEmbeddedToDotJs[dest_id][attrName];
								}

								// override the value from the model file with the default value, for fgColor and bgColor only
								if (std::strcmp(attrName, "fgColor") == 0)
									NppXml::setAttribute(elementFromUser, attrName, newFg);
								else if (std::strcmp(attrName, "bgColor") == 0)
									NppXml::setAttribute(elementFromUser, attrName, newBg);
							}
						}
					}
				}
				else
				{
					// if WordsStyle doesn't exist, need to clone it from model to the right parent lexer in the user list
					NppXml::Element p_cloneElement = NppXml::insertEndChild(mapUserLexers[modelLexerName], wordsStyleFromModel);

					// if using the default colors, need to override fgColor and bgColor
					if (useDefaultColors)
					{
						std::string newFg = defaultFgColor;
						std::string newBg = defaultBgColor;
						std::string dest_id = NppXml::attribute(p_cloneElement, "styleID", "");
						if (!dest_id.empty() && mapColorsEmbeddedToDotJs.contains(dest_id))
						{
							if (NppXml::attribute(p_cloneElement, "fgColor") && mapColorsEmbeddedToDotJs[dest_id].contains("fgColor"))
								newFg = mapColorsEmbeddedToDotJs[dest_id]["fgColor"];
							if (NppXml::attribute(p_cloneElement, "bgColor") && mapColorsEmbeddedToDotJs[dest_id].contains("bgColor"))
								newBg = mapColorsEmbeddedToDotJs[dest_id]["bgColor"];
						}

						if (NppXml::attribute(p_cloneElement, "fgColor"))
							NppXml::setAttribute(p_cloneElement, "fgColor", newFg);
						if (NppXml::attribute(p_cloneElement, "bgColor"))
							NppXml::setAttribute(p_cloneElement, "bgColor", newBg);
					}
				}
			}
		}
		else
		{
			// otherwise, if Lexer doesn't exist in the userStyles, need to duplicate/clone from model to userStyles
			NppXml::Node p_clone = NppXml::insertEndChild(mainElemUser, lexerFromModel);

			if (useDefaultColors)
			{
				std::string newFg = defaultFgColor;
				std::string newBg = defaultBgColor;

				// iterate through all WordsStyle in the clone, and override fg and bg colors as needed
				for (NppXml::Element wordsStyleFromClone = NppXml::firstChildElement(p_clone, "WordsStyle");
					wordsStyleFromClone;
					wordsStyleFromClone = NppXml::nextSiblingElement(wordsStyleFromClone, "WordsStyle"))
				{
					std::string dest_id = NppXml::attribute(wordsStyleFromClone, "styleID", "");
					if (!dest_id.empty() && mapColorsEmbeddedToDotJs.contains(dest_id))
					{
						if (NppXml::attribute(wordsStyleFromClone, "fgColor") && mapColorsEmbeddedToDotJs[dest_id].contains("fgColor"))
							newFg = mapColorsEmbeddedToDotJs[dest_id]["fgColor"];
						if (NppXml::attribute(wordsStyleFromClone, "bgColor") && mapColorsEmbeddedToDotJs[dest_id].contains("bgColor"))
							newBg = mapColorsEmbeddedToDotJs[dest_id]["bgColor"];
					}

					if (NppXml::attribute(wordsStyleFromClone, "fgColor"))
						NppXml::setAttribute(wordsStyleFromClone, "fgColor", newFg);
					if (NppXml::attribute(wordsStyleFromClone, "bgColor"))
						NppXml::setAttribute(wordsStyleFromClone, "bgColor", newBg);
				}
			}
		}
	}
}

// Parameters.cpp:8979 — writeStyle2Element, verbatim (the HIBYTE(HIWORD())
// "colour untouched" test becomes the shift form; the missing-attribute font
// skip and the ""-for-fontSize-0 quirk are the reference's).
void NppParameters::writeStyle2Element(const NppStyle& style2Write, NppStyle& style2Sync, NppXml::Element& element)
{
	static constexpr size_t bufSize = 7;
	if (((style2Write._fgColor >> 24) & 0xFF) != 0xFF)
	{
		const uint32_t rgbVal = RGBHEX(style2Write._fgColor);
		char fgStr[bufSize]{};
		std::snprintf(fgStr, bufSize, "%.6lX", static_cast<unsigned long>(rgbVal));
		NppXml::setAttribute(element, "fgColor", fgStr);
	}

	if (((style2Write._bgColor >> 24) & 0xFF) != 0xFF)
	{
		const uint32_t rgbVal = RGBHEX(style2Write._bgColor);
		char bgStr[bufSize]{};
		std::snprintf(bgStr, bufSize, "%.6lX", static_cast<unsigned long>(rgbVal));
		NppXml::setAttribute(element, "bgColor", bgStr);
	}

	if (style2Write._colorStyle != COLORSTYLE_ALL)
	{
		NppXml::setAttribute(element, "colorStyle", style2Write._colorStyle);
	}
	else
	{
		NppXml::removeAttribute(element, "colorStyle");
	}

	if (!style2Write._fontName.empty())
	{
		const char* oldFontName = NppXml::attribute(element, "fontName");
		const std::string fontName = style2Write._fontName;
		if (oldFontName && oldFontName != fontName)
		{
			NppXml::setAttribute(element, "fontName", fontName);
			style2Sync._fontName = style2Write._fontName;
		}
	}

	if (style2Write._fontSize != STYLE_NOT_USED)
	{
		if (style2Write._fontSize == 0)
			NppXml::setAttribute(element, "fontSize", "");
		else
			NppXml::setAttribute(element, "fontSize", style2Write._fontSize);
	}

	if (style2Write._fontStyle != STYLE_NOT_USED)
	{
		NppXml::setAttribute(element, "fontStyle", style2Write._fontStyle);
	}

	NppXml::Node teteDeNoeud = NppXml::lastChild(element);

	const std::string& kws = style2Write._keywords;

	if (teteDeNoeud)
		NppXml::setValue(teteDeNoeud, kws);
	else
		NppXml::createChildText(element, kws);

}

// Parameters.cpp:8854 — writeStyles: sync the in-memory tables back into the
// live stylers document and save. PORT SEAM: the _pXmlExternalLexerDoc pass
// (:8890-8926) is the plugins phase (no external-lexer docs without the
// plugin files — the reference's fresh-install state). The
// _themeSwitcher.getSavePathFrom theme redirect (:8939) is live since
// Phase 38 — unmapped files (stylers.xml, user-dir themes) save in place.
std::wstring NppParameters::writeStyles(NppLexerStylerArray& lexersStylers, NppStyleArray& globalStylers)
{
	NppXml::Element root = NppXml::firstChildElement(_pXmlUserStylerDoc._doc, "NotepadPlus");
	NppXml::Element lexersRoot = NppXml::firstChildElement(root, "LexerStyles");
	for (NppXml::Element childNode = NppXml::firstChildElement(lexersRoot, "LexerType");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "LexerType"))
	{
		const std::string nm = NppXml::attribute(childNode, "name", "");
		if (nm.empty())
			continue;

		NppLexerStyler* pLs = _lexerStylerVect.getLexerStylerByName(string2wstring(nm).c_str());
		NppLexerStyler* pLs2 = lexersStylers.getLexerStylerByName(string2wstring(nm).c_str());

		if (pLs)
		{
			NppXml::setAttribute(childNode, "ext", pLs->getLexerUserExt());

			for (NppXml::Element grChildNode = NppXml::firstChildElement(childNode, "WordsStyle");
				grChildNode;
				grChildNode = NppXml::nextSiblingElement(grChildNode, "WordsStyle"))
			{
				const std::string styleName = NppXml::attribute(grChildNode, "name", "");
				const NppStyle* pStyle = pLs->findByName(styleName);
				NppStyle* pStyle2Sync = pLs2 ? pLs2->findByName(styleName) : nullptr;
				if (pStyle && pStyle2Sync)
				{
					writeStyle2Element(*pStyle, *pStyle2Sync, grChildNode);
				}
			}
		}
	}

	NppXml::Element globalStylesRoot = NppXml::firstChildElement(root, "GlobalStyles");

	for (NppXml::Element childNode = NppXml::firstChildElement(globalStylesRoot, "WidgetStyle");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "WidgetStyle"))
	{
		const std::string styleName = NppXml::attribute(childNode, "name", "");
		const NppStyle* pStyle = _widgetStyleArray.findByName(styleName);
		NppStyle* pStyle2Sync = globalStylers.findByName(styleName);
		if (pStyle && pStyle2Sync)
		{
			writeStyle2Element(*pStyle, *pStyle2Sync, childNode);
		}
	}

	// Phase 38 (reference :8939-8947): when the active style file is a
	// bundled theme (nppPath/themes/...), the write is redirected to the
	// user themes dir via the ThemeSwitcher save-path map; the mapped path
	// is returned so the caller (Style Configurator Save & Close) can
	// rebind the active theme to it. Unmapped files (stylers.xml, user
	// themes) save in place and return "".
	const auto savePath = _themeSwitcher.getSavePathFrom(_pXmlUserStylerDoc._path);
	if (!savePath.empty())
	{
		static_cast<void>(NppXml::saveFile(_pXmlUserStylerDoc._doc, savePath.c_str()));
		return savePath;
	}

	static_cast<void>(NppXml::saveFile(_pXmlUserStylerDoc._doc, _pXmlUserStylerDoc._path.c_str()));
	return L"";
}

// Parameters.cpp:1973 — verbatim.
void NppParameters::saveConfig_xml() const
{
	if (_xmlUserDoc._doc)
		static_cast<void>(NppXml::saveFile(_xmlUserDoc._doc, _xmlUserDoc._path.c_str()));
}

// ---------------------------------------------------------------------------
// Phase 25 — the FindHistory chapter. Reference: Parameters.cpp:3927 (feed)
// + :8311 (write) + :6477/:7789 (FindWindowPosition). Node/attribute names
// and order are byte-identical with the Windows file.
// ---------------------------------------------------------------------------

// Parameters.cpp:3927 — verbatim.
void NppParameters::feedFindHistoryParameters(const NppXml::Element& element)
{
	NppXml::Element findHistoryRoot = NppXml::firstChildElement(element, "FindHistory");
	if (!findHistoryRoot) return;

	_findHistory._nbMaxFindHistoryPath = NppXml::intAttribute(findHistoryRoot, "nbMaxFindHistoryPath", _findHistory._nbMaxFindHistoryPath);
	if (_findHistory._nbMaxFindHistoryPath > NB_MAX_FINDHISTORY_PATH)
	{
		_findHistory._nbMaxFindHistoryPath = NB_MAX_FINDHISTORY_PATH;
	}
	if ((_findHistory._nbMaxFindHistoryPath > 0) && (_findHistory._nbMaxFindHistoryPath <= NB_MAX_FINDHISTORY_PATH))
	{
		for (NppXml::Element childNode = NppXml::firstChildElement(findHistoryRoot, "Path");
			childNode && (_findHistory._findHistoryPaths.size() < NB_MAX_FINDHISTORY_PATH);
			childNode = NppXml::nextSiblingElement(childNode, "Path"))
		{
			const char* filePath = NppXml::attribute(childNode, "name");
			if (filePath)
			{
				_findHistory._findHistoryPaths.push_back(string2wstring(filePath));
			}
		}
	}

	_findHistory._nbMaxFindHistoryFilter = NppXml::intAttribute(findHistoryRoot, "nbMaxFindHistoryFilter", _findHistory._nbMaxFindHistoryFilter);
	if (_findHistory._nbMaxFindHistoryFilter > NB_MAX_FINDHISTORY_FILTER)
	{
		_findHistory._nbMaxFindHistoryFilter = NB_MAX_FINDHISTORY_FILTER;
	}
	if ((_findHistory._nbMaxFindHistoryFilter > 0) && (_findHistory._nbMaxFindHistoryFilter <= NB_MAX_FINDHISTORY_FILTER))
	{
		for (NppXml::Element childNode = NppXml::firstChildElement(findHistoryRoot, "Filter");
			childNode && (_findHistory._findHistoryFilters.size() < NB_MAX_FINDHISTORY_FILTER);
			childNode = NppXml::nextSiblingElement(childNode, "Filter"))
		{
			const char* filter = NppXml::attribute(childNode, "name");
			if (filter)
			{
				_findHistory._findHistoryFilters.push_back(string2wstring(filter));
			}
		}
	}

	_findHistory._nbMaxFindHistoryFind = NppXml::intAttribute(findHistoryRoot, "nbMaxFindHistoryFind", _findHistory._nbMaxFindHistoryFind);
	if (_findHistory._nbMaxFindHistoryFind > NB_MAX_FINDHISTORY_FIND)
	{
		_findHistory._nbMaxFindHistoryFind = NB_MAX_FINDHISTORY_FIND;
	}
	if ((_findHistory._nbMaxFindHistoryFind > 0) && (_findHistory._nbMaxFindHistoryFind <= NB_MAX_FINDHISTORY_FIND))
	{
		for (NppXml::Element childNode = NppXml::firstChildElement(findHistoryRoot, "Find");
			childNode && (_findHistory._findHistoryFinds.size() < NB_MAX_FINDHISTORY_FIND);
			childNode = NppXml::nextSiblingElement(childNode, "Find"))
		{
			const char* fileFind = NppXml::attribute(childNode, "name");
			if (fileFind)
			{
				_findHistory._findHistoryFinds.push_back(string2wstring(fileFind));
			}
		}
	}

	_findHistory._nbMaxFindHistoryReplace = NppXml::intAttribute(findHistoryRoot, "nbMaxFindHistoryReplace", _findHistory._nbMaxFindHistoryReplace);
	if (_findHistory._nbMaxFindHistoryReplace > NB_MAX_FINDHISTORY_REPLACE)
	{
		_findHistory._nbMaxFindHistoryReplace = NB_MAX_FINDHISTORY_REPLACE;
	}
	if ((_findHistory._nbMaxFindHistoryReplace > 0) && (_findHistory._nbMaxFindHistoryReplace <= NB_MAX_FINDHISTORY_REPLACE))
	{
		for (NppXml::Element childNode = NppXml::firstChildElement(findHistoryRoot, "Replace");
			childNode && (_findHistory._findHistoryReplaces.size() < NB_MAX_FINDHISTORY_REPLACE);
			childNode = NppXml::nextSiblingElement(childNode, "Replace"))
		{
			const char* fileReplace = NppXml::attribute(childNode, "name");
			if (fileReplace)
			{
				_findHistory._findHistoryReplaces.push_back(string2wstring(fileReplace));
			}
		}
	}

	_findHistory._isMatchWord = getBoolAttribute(findHistoryRoot, "matchWord");
	_findHistory._isMatchCase = getBoolAttribute(findHistoryRoot, "matchCase");
	_findHistory._isWrap = getBoolAttribute(findHistoryRoot, "wrap", _findHistory._isWrap);
	_findHistory._isDirectionDown = getBoolAttribute(findHistoryRoot, "directionDown", _findHistory._isDirectionDown);
	_findHistory._isFifRecursive = getBoolAttribute(findHistoryRoot, "fifRecuisive", _findHistory._isFifRecursive);
	_findHistory._isFifInHiddenFolder = getBoolAttribute(findHistoryRoot, "fifInHiddenFolder");
	_findHistory._isFifProjectPanel_1 = getBoolAttribute(findHistoryRoot, "fifProjectPanel1");
	_findHistory._isFifProjectPanel_2 = getBoolAttribute(findHistoryRoot, "fifProjectPanel2");
	_findHistory._isFifProjectPanel_3 = getBoolAttribute(findHistoryRoot, "fifProjectPanel3");
	_findHistory._isFilterFollowDoc = getBoolAttribute(findHistoryRoot, "fifFilterFollowsDoc");

	{
		using enum FindHistory::searchMode;
		_findHistory._searchMode = getRangeDefaultAttribute(findHistoryRoot, "searchMode", normal, regExpr, _findHistory._searchMode);
	}

	{
		using enum FindHistory::transparencyMode;
		_findHistory._transparencyMode = getRangeDefaultAttribute(findHistoryRoot, "transparencyMode", none, persistent, _findHistory._transparencyMode);
	}

	_findHistory._transparency = getRangeDefaultAttribute(findHistoryRoot, "transparency", 1, 200, _findHistory._transparency);

	_findHistory._dotMatchesNewline = getBoolAttribute(findHistoryRoot, "dotMatchesNewline");
	_findHistory._isSearch2ButtonsMode = getBoolAttribute(findHistoryRoot, "isSearch2ButtonsMode");
	_findHistory._regexBackward4PowerUser = getBoolAttribute(findHistoryRoot, "regexBackward4PowerUser");
	_findHistory._findDlgHighlightMatches = getBoolAttribute(findHistoryRoot, "findDlgHighlightMatches");
	_findHistory._isBookmarkLine = getBoolAttribute(findHistoryRoot, "bookmarkLine");
	_findHistory._isPurge = getBoolAttribute(findHistoryRoot, "purge");

	_findHistory._isIncrementalMatchCase = getBoolAttribute(findHistoryRoot, "incrementalMatchCase", _findHistory._isIncrementalMatchCase);
	_findHistory._isIncrementalHighlightAll = getBoolAttribute(findHistoryRoot, "incrementalHighlightAll", _findHistory._isIncrementalHighlightAll);
	_findHistory._isIncrementalCount = getBoolAttribute(findHistoryRoot, "incrementalCount", _findHistory._isIncrementalCount);
	_findHistory._incrementalSearchBarAtTop = getBoolAttribute(findHistoryRoot, "incrementalSearchBarAtTop", _findHistory._incrementalSearchBarAtTop);
}

// Parameters.cpp:8311 — verbatim (attribute order included). Like the
// reference this only mutates the in-memory document; the caller pairs it
// with saveConfig_xml() (Notepad_plus.cpp:1180-1184 saveFindHistory).
bool NppParameters::writeFindHistory()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element findHistoryRoot = NppXml::firstChildElement(nppRoot, "FindHistory");
	if (!findHistoryRoot)
	{
		findHistoryRoot = NppXml::createChildElement(nppRoot, "FindHistory");
	}
	else
	{
		NppXml::clear(findHistoryRoot);
	}

	NppXml::setAttribute(findHistoryRoot, "nbMaxFindHistoryPath", _findHistory._nbMaxFindHistoryPath);
	NppXml::setAttribute(findHistoryRoot, "nbMaxFindHistoryFilter", _findHistory._nbMaxFindHistoryFilter);
	NppXml::setAttribute(findHistoryRoot, "nbMaxFindHistoryFind", _findHistory._nbMaxFindHistoryFind);
	NppXml::setAttribute(findHistoryRoot, "nbMaxFindHistoryReplace", _findHistory._nbMaxFindHistoryReplace);

	setBoolAttribute(findHistoryRoot, "matchWord", _findHistory._isMatchWord);
	setBoolAttribute(findHistoryRoot, "matchCase", _findHistory._isMatchCase);
	setBoolAttribute(findHistoryRoot, "wrap", _findHistory._isWrap);
	setBoolAttribute(findHistoryRoot, "directionDown", _findHistory._isDirectionDown);

	setBoolAttribute(findHistoryRoot, "fifRecuisive", _findHistory._isFifRecursive);
	setBoolAttribute(findHistoryRoot, "fifInHiddenFolder", _findHistory._isFifInHiddenFolder);
	setBoolAttribute(findHistoryRoot, "fifProjectPanel1", _findHistory._isFifProjectPanel_1);
	setBoolAttribute(findHistoryRoot, "fifProjectPanel2", _findHistory._isFifProjectPanel_2);
	setBoolAttribute(findHistoryRoot, "fifProjectPanel3", _findHistory._isFifProjectPanel_3);
	setBoolAttribute(findHistoryRoot, "fifFilterFollowsDoc", _findHistory._isFilterFollowDoc);

	NppXml::setAttribute(findHistoryRoot, "searchMode", _findHistory._searchMode);
	NppXml::setAttribute(findHistoryRoot, "transparencyMode", _findHistory._transparencyMode);
	NppXml::setAttribute(findHistoryRoot, "transparency", _findHistory._transparency);
	setBoolAttribute(findHistoryRoot, "dotMatchesNewline", _findHistory._dotMatchesNewline);
	setBoolAttribute(findHistoryRoot, "isSearch2ButtonsMode", _findHistory._isSearch2ButtonsMode);
	setBoolAttribute(findHistoryRoot, "regexBackward4PowerUser", _findHistory._regexBackward4PowerUser);
	setBoolAttribute(findHistoryRoot, "findDlgHighlightMatches", _findHistory._findDlgHighlightMatches);

	setBoolAttribute(findHistoryRoot, "bookmarkLine", _findHistory._isBookmarkLine);
	setBoolAttribute(findHistoryRoot, "purge", _findHistory._isPurge);

	setBoolAttribute(findHistoryRoot, "incrementalMatchCase", _findHistory._isIncrementalMatchCase);
	setBoolAttribute(findHistoryRoot, "incrementalHighlightAll", _findHistory._isIncrementalHighlightAll);
	setBoolAttribute(findHistoryRoot, "incrementalCount", _findHistory._isIncrementalCount);
	setBoolAttribute(findHistoryRoot, "incrementalSearchBarAtTop", _findHistory._incrementalSearchBarAtTop);

	for (const auto& path : _findHistory._findHistoryPaths)
	{
		NppXml::Element pathElement = NppXml::createChildElement(findHistoryRoot, "Path");
		NppXml::setAttribute(pathElement, "name", wstring2string(path));
	}

	for (const auto& filter : _findHistory._findHistoryFilters)
	{
		NppXml::Element filterElement = NppXml::createChildElement(findHistoryRoot, "Filter");
		NppXml::setAttribute(filterElement, "name", wstring2string(filter));
	}

	for (const auto& find : _findHistory._findHistoryFinds)
	{
		NppXml::Element findElement = NppXml::createChildElement(findHistoryRoot, "Find");
		NppXml::setAttribute(findElement, "name", wstring2string(find));
	}

	for (const auto& replace : _findHistory._findHistoryReplaces)
	{
		NppXml::Element replaceElement = NppXml::createChildElement(findHistoryRoot, "Replace");
		NppXml::setAttribute(replaceElement, "name", wstring2string(replace));
	}

	return true;
}

// Parameters.cpp:7789-7798 — the FindWindowPosition GUIConfig entry. The
// reference rebuilds the whole GUIConfig family inside writeGUIParams
// (Phase 43); the port's targeted update keeps every other <GUIConfig>
// node untouched through the saveConfig_xml round trip.
bool NppParameters::writeFindWindowPosition()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "FindWindowPosition") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="FindWindowPosition" left="134" top="320" right="723" bottom="684" />
	NppXml::setAttribute(GUIConfigElement, "name", "FindWindowPosition");
	NppXml::setAttribute(GUIConfigElement, "left", _nppGUI._findWindowPos.left);
	NppXml::setAttribute(GUIConfigElement, "top", _nppGUI._findWindowPos.top);
	NppXml::setAttribute(GUIConfigElement, "right", _nppGUI._findWindowPos.right);
	NppXml::setAttribute(GUIConfigElement, "bottom", _nppGUI._findWindowPos.bottom);
	setBoolAttribute(GUIConfigElement, "isLessModeOn", _nppGUI._findWindowLessMode);

	return true;
}

// Parameters.cpp:7800-7808 — the FinderConfig GUIConfig entry (Phase 28).
bool NppParameters::writeFinderConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "FinderConfig") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="FinderConfig" wrappedLines="no" purgeBeforeEverySearch="no" showOnlyOneEntryPerFoundLine="yes" FiF_ignoreunsavedChangesInOpenedFiles="no" />
	NppXml::setAttribute(GUIConfigElement, "name", "FinderConfig");
	setBoolAttribute(GUIConfigElement, "wrappedLines", _nppGUI._finderLinesAreCurrentlyWrapped);
	setBoolAttribute(GUIConfigElement, "purgeBeforeEverySearch", _nppGUI._finderPurgeBeforeEverySearch);
	setBoolAttribute(GUIConfigElement, "showOnlyOneEntryPerFoundLine", _nppGUI._finderShowOnlyOneEntryPerFoundLine);
	setBoolAttribute(GUIConfigElement, "FiF_ignoreunsavedChangesInOpenedFiles", _nppGUI._fif_ignoreunsavedChangesInOpenedFiles);

	return true;
}

// Parameters.cpp:8205-8211 — the MarkAll GUIConfig entry (Phase 29).
bool NppParameters::writeMarkAllConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "MarkAll") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="MarkAll" matchCase="no" wholeWordOnly="yes" />
	NppXml::setAttribute(GUIConfigElement, "name", "MarkAll");
	setBoolAttribute(GUIConfigElement, "matchCase", _nppGUI._markAllCaseSensitive);
	setBoolAttribute(GUIConfigElement, "wholeWordOnly", _nppGUI._markAllWordOnly);

	return true;
}

// Parameters.cpp:8187-8193 — the searchEngine GUIConfig entry (Phase 31;
// same targeted-update pattern). The reference writes searchEngineChoice as
// the enum's int (setAttribute has an int overload).
bool NppParameters::writeSearchEngineConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "searchEngine") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="searchEngine" searchEngineChoice="2" searchEngineCustom="" />
	NppXml::setAttribute(GUIConfigElement, "name", "searchEngine");
	NppXml::setAttribute(GUIConfigElement, "searchEngineChoice", static_cast<int>(_nppGUI._searchEngineChoice));
	NppXml::setAttribute(GUIConfigElement, "searchEngineCustom", wstring2string(_nppGUI._searchEngineCustom));

	return true;
}

// Parameters.cpp:7998-8011 — the auto-completion GUIConfig entry (Phase 40).
// Tier-2 targeted writer (the reference rebuilds the whole GUIConfig section
// in one writeGUIParams pass on exit; the port updates just this entry — the
// DarkMode/searchEngine precedent). The mutators are the Preferences
// "Auto-completion" group (Phase 51-53); the chapter is ported now so a
// Windows config.xml configures the engine and the values round trip.
bool NppParameters::writeAutoCompleteConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "auto-completion") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="auto-completion" autoCAction="3" triggerFromNbChar="1"
	// autoCIgnoreNumbers="yes" insertSelectedItemUseENTER="yes"
	// insertSelectedItemUseTAB="yes" autoCBrief="no" funcParams="yes" />
	NppXml::setAttribute(GUIConfigElement, "name", "auto-completion");
	NppXml::setAttribute(GUIConfigElement, "autoCAction", static_cast<int>(_nppGUI._autocStatus));
	NppXml::setAttribute(GUIConfigElement, "triggerFromNbChar", static_cast<int>(_nppGUI._autocFromLen));

	setBoolAttribute(GUIConfigElement, "autoCIgnoreNumbers", _nppGUI._autocIgnoreNumbers);
	setBoolAttribute(GUIConfigElement, "insertSelectedItemUseENTER", _nppGUI._autocInsertSelectedUseENTER);
	setBoolAttribute(GUIConfigElement, "insertSelectedItemUseTAB", _nppGUI._autocInsertSelectedUseTAB);
	setBoolAttribute(GUIConfigElement, "autoCBrief", _nppGUI._autocBrief);
	setBoolAttribute(GUIConfigElement, "funcParams", _nppGUI._funcParams);

	return true;
}

// Parameters.cpp:8013-8031 — the auto-insert GUIConfig entry (Phase 40).
// The existing <UserDefinePair> children are dropped and rewritten from the
// live pairs, exactly like the reference's fresh section rebuild.
bool NppParameters::writeAutoInsertConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "auto-insert") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}
	else
	{
		for (NppXml::Element pair = NppXml::firstChildElement(GUIConfigElement, "UserDefinePair");
			pair;)
		{
			NppXml::Element next = NppXml::nextSiblingElement(pair, "UserDefinePair");
			static_cast<void>(NppXml::deleteChild(GUIConfigElement, pair));
			pair = next;
		}
	}

	// <GUIConfig name="auto-insert" parentheses="no" brackets="no"
	// curlyBrackets="no" quotes="no" doubleQuotes="no" htmlXmlTag="no" />
	NppXml::setAttribute(GUIConfigElement, "name", "auto-insert");

	setBoolAttribute(GUIConfigElement, "parentheses", _nppGUI._matchedPairConf._doParentheses);
	setBoolAttribute(GUIConfigElement, "brackets", _nppGUI._matchedPairConf._doBrackets);
	setBoolAttribute(GUIConfigElement, "curlyBrackets", _nppGUI._matchedPairConf._doCurlyBrackets);
	setBoolAttribute(GUIConfigElement, "quotes", _nppGUI._matchedPairConf._doQuotes);
	setBoolAttribute(GUIConfigElement, "doubleQuotes", _nppGUI._matchedPairConf._doDoubleQuotes);
	setBoolAttribute(GUIConfigElement, "htmlXmlTag", _nppGUI._matchedPairConf._doHtmlXmlTag);

	for (auto const& pair : _nppGUI._matchedPairConf._matchedPairs)
	{
		NppXml::Element hist_element = NppXml::createChildElement(GUIConfigElement, "UserDefinePair");

		NppXml::setAttribute(hist_element, "open", pair.first);
		NppXml::setAttribute(hist_element, "close", pair.second);
	}

	return true;
}

// Parameters.cpp:8129-8142 — the multiInst GUIConfig entry (Phase 41). The
// docked panels persist their "show me again next launch" state here; the
// Function List panel is the first of the family this port has, and the
// remaining seven flags are written from the fields the loader keeps in sync
// with config.xml, so a Windows-written chapter round-trips untouched.
bool NppParameters::writeMultiInstConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "multiInst") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="multiInst" setting="0" clipboardHistory="no"
	// documentList="no" characterPanel="no" folderAsWorkspace="no"
	// projectPanels="no" documentMap="no" fuctionList="no" pluginPanels="no" />
	NppXml::setAttribute(GUIConfigElement, "name", "multiInst");
	NppXml::setAttribute(GUIConfigElement, "setting", static_cast<int>(_nppGUI._multiInstSetting));

	setBoolAttribute(GUIConfigElement, "clipboardHistory", _nppGUI._clipboardHistoryPanelKeepState);
	setBoolAttribute(GUIConfigElement, "documentList", _nppGUI._docListKeepState);
	setBoolAttribute(GUIConfigElement, "characterPanel", _nppGUI._charPanelKeepState);
	setBoolAttribute(GUIConfigElement, "folderAsWorkspace", _nppGUI._fileBrowserKeepState);
	setBoolAttribute(GUIConfigElement, "projectPanels", _nppGUI._projectPanelKeepState);
	setBoolAttribute(GUIConfigElement, "documentMap", _nppGUI._docMapKeepState);
	setBoolAttribute(GUIConfigElement, "fuctionList", _nppGUI._funcListKeepState);
	setBoolAttribute(GUIConfigElement, "pluginPanels", _nppGUI._pluginPanelKeepState);

	return true;
}

// Parameters.cpp:8143-8168 — the MISC GUIConfig entry (Phase 41 half:
// muteSounds + sortFunctionList, Phase 50 half: docPeekOnTab + docPeekOnMap).
// The attributes whose fields join the Preferences phases (fileSwitcher*,
// writeTechnologyEngine, ...) are left as the loader found them.
bool NppParameters::writeMiscConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "MISC") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="MISC" ... sortFunctionList="no" ... muteSounds="no" />
	NppXml::setAttribute(GUIConfigElement, "name", "MISC");

	setBoolAttribute(GUIConfigElement, "muteSounds", _nppGUI._muteSounds);
	// Parameters.cpp:8159-8160 — Phase 50: the two document-peek flags.
	setBoolAttribute(GUIConfigElement, "docPeekOnTab", _nppGUI._isDocPeekOnTab);
	setBoolAttribute(GUIConfigElement, "docPeekOnMap", _nppGUI._isDocPeekOnMap);
	setBoolAttribute(GUIConfigElement, "sortFunctionList", _nppGUI._shouldSortFunctionList);
	// Parameters.cpp:8157 — Phase 56: Preferences ▸ Language's "Treat backslash
	// as escape character for SQL". The reader already had it; the page is what
	// makes it worth persisting.
	setBoolAttribute(GUIConfigElement, "backSlashIsEscapeCharacterForSql", _nppGUI._backSlashIsEscapeCharacterForSql);
	// Parameters.cpp:8157 — Phase 58: the MISC page's "rendering mode" combo
	// (Tier-4 value — see the field's comment; the attribute round-trips).
	NppXml::setAttribute(GUIConfigElement, "writeTechnologyEngine", static_cast<int>(_nppGUI._writeTechnologyEngine));
	// Parameters.cpp:8159 — Phase 56: Preferences ▸ Default Directory's folder-
	// dropped flag. The field lives in NppAppDefaults (the existing consumer),
	// which is a documented layout delta only — the attribute is the
	// reference's, in the reference's position.
	setBoolAttribute(GUIConfigElement, "isFolderDroppedOpenFiles", nppAppDefaults()._isFolderDroppedOpenFiles);
	// Parameters.cpp:8166 — Phase 47: the Folder as Workspace symlink flag.
	setBoolAttribute(GUIConfigElement, "isFawSymlinkAllowed", _nppGUI._isFawSymlinkAllowed);
	// Parameters.cpp:8164 — Phase 54: Preferences ▸ Editing 1's folding-toggle flag.
	setBoolAttribute(GUIConfigElement, "enableFoldCmdToggable", _nppGUI._enableFoldCmdToggable);
	// Parameters.cpp:8165 — Phase 51: Preferences ▸ General's "Hide right
	// shortcuts ＋ ▼ ✕".
	setBoolAttribute(GUIConfigElement, "hideMenuRightShortcuts", _nppGUI._hideMenuRightShortcuts);

	// Parameters.cpp:8151-8155 — Phase 46: the Document List half of the
	// chapter. The widths go out unscaled, exactly as the reference stores
	// the header control's HDITEM cxy after DpiManager::unscaleX (the panel
	// re-scales them when it builds its columns).
	setBoolAttribute(GUIConfigElement, "fileSwitcherWithoutExtColumn", _nppGUI._fileSwitcherWithoutExtColumn);
	NppXml::setAttribute(GUIConfigElement, "fileSwitcherExtWidth", _nppGUI._fileSwitcherExtWidth);
	setBoolAttribute(GUIConfigElement, "fileSwitcherWithoutPathColumn", _nppGUI._fileSwitcherWithoutPathColumn);
	NppXml::setAttribute(GUIConfigElement, "fileSwitcherPathWidth", _nppGUI._fileSwitcherPathWidth);
	setBoolAttribute(GUIConfigElement, "fileSwitcherNoGroups", _nppGUI._fileSwitcherDisableListViewGroups);

	return true;
}

// Parameters.cpp:7723-7727 — the StatusBar GUIConfig entry (Phase 51):
// <GUIConfig name="StatusBar">show|hide</GUIConfig>, the General page's
// "Hide" under Status Bar. Tier-2: the value's port home is the NppAppDefaults
// seam NPPM_HIDESTATUSBAR drives (see the read side), and the reference's one
// writeGUIParams rebuild of the whole GUIConfig family is the port's targeted
// chapter update.
bool NppParameters::writeStatusBarConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "StatusBar") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "StatusBar");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, nppAppDefaults()._statusBarShow ? "show" : "hide");

	return true;
}

// Parameters.cpp:8048-8052 — the MenuBar GUIConfig entry (Phase 51):
// <GUIConfig name="MenuBar">show|hide</GUIConfig>, the General page's "Hide"
// under Menu.
bool NppParameters::writeMenuBarConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "MenuBar") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "MenuBar");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, _nppGUI._menuBarShow ? "show" : "hide");

	return true;
}

// Parameters.cpp:7676-7720 — the ToolBar GUIConfig entry (Phase 53):
// <GUIConfig name="ToolBar" visible="yes" fluentColor="0" fluentCustomColor="0"
// fluentMono="no">standard</GUIConfig>. The icon set is the chapter's TEXT
// node (the five toolBarStatusType names); the four Fluent fields are
// attributes. Preferences ▸ Toolbar applies everything live; only this exit
// step (writeGUIParams) persists, mirroring the reference — and, like the
// reference's saveGUIParams (Notepad_plus.cpp:985-986), the caller syncs the
// live band's visibility + icon-set state into the fields first.
bool NppParameters::writeToolBarConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "ToolBar") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	const auto& nppGUITbInfo = nppAppDefaults()._tbIconInfo;
	NppXml::setAttribute(GUIConfigElement, "name", "ToolBar");
	setBoolAttribute(GUIConfigElement, "visible", nppAppDefaults()._toolbarShow);
	NppXml::setAttribute(GUIConfigElement, "fluentColor", static_cast<int>(nppGUITbInfo._tbColor));
	NppXml::setAttribute(GUIConfigElement, "fluentCustomColor", static_cast<int>(nppGUITbInfo._tbCustomColor));
	setBoolAttribute(GUIConfigElement, "fluentMono", nppGUITbInfo._tbUseMono);

	const char* pStr = "standard";
	switch (nppGUITbInfo._tbIconSet)
	{
		case TB_SMALL:   pStr = "small";   break;
		case TB_LARGE:   pStr = "large";   break;
		case TB_SMALL2:  pStr = "small2";  break;
		case TB_LARGE2:  pStr = "large2";  break;
		case TB_STANDARD:
		default:         pStr = "standard"; break;
	}
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, pStr);

	return true;
}

// Parameters.cpp:7730-7752 — the TabBar GUIConfig entry (Phase 53): the 13
// _tabStatus attributes (TAB_ALTICONS is NOT one of them — it persists only
// through the DarkMode chapter, Phase 55) + tabCompactLabelLen. The "hide"
// quirk is kept verbatim: (_tabStatus & TAB_HIDE) != 0 && !_forceTabbarVisible
// — a bar force-shown while TAB_HIDE was set (View ▸ Show Tab Bar through the
// NPPM_ force path) does not persist its hidden state.
bool NppParameters::writeTabBarConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "TabBar") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "TabBar");
	setBoolAttribute(GUIConfigElement, "dragAndDrop", (nppAppDefaults()._tabStatus & TAB_DRAGNDROP) != 0);
	setBoolAttribute(GUIConfigElement, "drawTopBar", (nppAppDefaults()._tabStatus & TAB_DRAWTOPBAR) != 0);
	setBoolAttribute(GUIConfigElement, "drawInactiveTab", (nppAppDefaults()._tabStatus & TAB_DRAWINACTIVETAB) != 0);
	setBoolAttribute(GUIConfigElement, "reduce", (nppAppDefaults()._tabStatus & TAB_REDUCE) != 0);
	setBoolAttribute(GUIConfigElement, "closeButton", (nppAppDefaults()._tabStatus & TAB_CLOSEBUTTON) != 0);
	setBoolAttribute(GUIConfigElement, "pinButton", (nppAppDefaults()._tabStatus & TAB_PINBUTTON) != 0);
	setBoolAttribute(GUIConfigElement, "showOnlyPinnedButton", (nppAppDefaults()._tabStatus & TAB_SHOWONLYPINNEDBUTTON) != 0);
	setBoolAttribute(GUIConfigElement, "buttonsOninactiveTabs", (nppAppDefaults()._tabStatus & TAB_INACTIVETABSHOWBUTTON) != 0);
	setBoolAttribute(GUIConfigElement, "doubleClick2Close", (nppAppDefaults()._tabStatus & TAB_DBCLK2CLOSE) != 0);
	setBoolAttribute(GUIConfigElement, "vertical", (nppAppDefaults()._tabStatus & TAB_VERTICAL) != 0);
	setBoolAttribute(GUIConfigElement, "multiLine", (nppAppDefaults()._tabStatus & TAB_MULTILINE) != 0);
	setBoolAttribute(GUIConfigElement, "hide", (nppAppDefaults()._tabStatus & TAB_HIDE) != 0 && !nppAppDefaults()._forceTabbarVisible);
	setBoolAttribute(GUIConfigElement, "quitOnEmpty", (nppAppDefaults()._tabStatus & TAB_QUITONEMPTY) != 0);
	NppXml::setAttribute(GUIConfigElement, "tabCompactLabelLen", static_cast<int>(nppAppDefaults()._tabCompactLabelLen));

	return true;
}

// Parameters.cpp:8055-8060 — the DialogFont GUIConfig entry (Phase 51):
// <GUIConfig name="DialogFont" size="8" fontName="MS Shell Dlg" />. The
// reference writes the raw _fontDlgSize (no getDlgFontSize() clamp) and the
// font name as-is, verbatim here.
bool NppParameters::writeDialogFontConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "DialogFont") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "DialogFont");
	NppXml::setAttribute(GUIConfigElement, "size", _nppGUI._fontDlgSize);
	NppXml::setAttribute(GUIConfigElement, "fontName", wstring2string(_nppGUI._fontDlgName));

	return true;
}

// Parameters.cpp:8062-8068 — the Caret GUIConfig entry (Phase 54: Preferences
// ▸ Editing 1). Attribute set and order verbatim (width before blinkRate);
// like every other chapter here it is upserted as a direct <NotepadPlus>
// child instead of rebuilt inside the reference's <GUIConfigs> sweep.
bool NppParameters::writeCaretConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "Caret") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "Caret");
	NppXml::setAttribute(GUIConfigElement, "width", _nppGUI._caretWidth);
	NppXml::setAttribute(GUIConfigElement, "blinkRate", _nppGUI._caretBlinkRate);

	return true;
}

// Parameters.cpp:7490-7627 — the ScintillaPrimaryView GUIConfig entry (Phase
// 52: Preferences ▸ Margins/Border/Edge). The attribute set, order and value
// spellings are verbatim; the two Windows-only placement details are ported as
// documented Tier-2 deviations: the reference nests the chapter under
// <GUIConfigs> (its createXmlTreeFromGUIParams rebuilds that block from
// scratch on every writeGUIParams, :8296), while this port upserts every
// GUIConfig chapter as a direct <NotepadPlus> child because that is where its
// reader loop looks (see getUserParametersFromXmlTree). The reference's
// "columnSel2MultiEdit requires multiSelection" rule at the end is kept — it
// is what keeps the two attributes consistent on disk.
bool NppParameters::writeScintillaParams()
{
	if (!_xmlUserDoc._doc) return false;

	const char* pViewName = "ScintillaPrimaryView";
	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element scintNode{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, pViewName) == 0)
		{
			scintNode = childNode;
			break;
		}
	}
	if (!scintNode)
	{
		scintNode = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	setBoolAttribute(scintNode, "lineNumberMargin", _svp._lineNumberMarginShow, STR_BOOL_SHOWHIDE);
	setBoolAttribute(scintNode, "lineNumberDynamicWidth", _svp._lineNumberMarginDynamicWidth);
	setBoolAttribute(scintNode, "bookMarkMargin", _svp._bookMarkMarginShow, STR_BOOL_SHOWHIDE);
	setBoolAttribute(scintNode, "indentGuideLine", _svp._indentGuideLineShow, STR_BOOL_SHOWHIDE);

	const char* pFolderStyleStr = nullptr;
	switch (_svp._folderStyle)
	{
		using enum folderStyle;
		case FOLDER_TYPE:
		case FOLDER_STYLE_BOX:
		{
			pFolderStyleStr = "box";
			break;
		}

		case FOLDER_STYLE_SIMPLE:
		{
			pFolderStyleStr = "simple";
			break;
		}

		case FOLDER_STYLE_ARROW:
		{
			pFolderStyleStr = "arrow";
			break;
		}

		case FOLDER_STYLE_CIRCLE:
		{
			pFolderStyleStr = "circle";
			break;
		}

		case FOLDER_STYLE_NONE:
		{
			pFolderStyleStr = "none";
			break;
		}
	}

	NppXml::setAttribute(scintNode, "name", pViewName);
	NppXml::setAttribute(scintNode, "folderMarkStyle", pFolderStyleStr);
	NppXml::setAttribute(scintNode, "isChangeHistoryEnabled", _svp._isChangeHistoryEnabled4NextSession); // no -> 0 (disable), yes -> 1 (margin), yes -> 2 (indicator), yes-> 3 (margin + indicator)

	const char* pWrapMethodStr = nullptr;
	switch (_svp._lineWrapMethod)
	{
		using enum lineWrapMethod;
		case LINEWRAP_DEFAULT:
		{
			pWrapMethodStr = "default";
			break;
		}

		case LINEWRAP_ALIGNED:
		{
			pWrapMethodStr = "aligned";
			break;
		}

		case LINEWRAP_INDENT:
		{
			pWrapMethodStr = "indent";
			break;
		}
	}

	NppXml::setAttribute(scintNode, "lineWrapMethod", pWrapMethodStr);

	NppXml::setAttribute(scintNode, "currentLineIndicator", _svp._currentLineHiliteMode);
	NppXml::setAttribute(scintNode, "currentLineFrameWidth", _svp._currentLineFrameWidth);

	setBoolAttribute(scintNode, "virtualSpace", _svp._virtualSpace);
	setBoolAttribute(scintNode, "scrollBeyondLastLine", _svp._scrollBeyondLastLine);
	setBoolAttribute(scintNode, "rightClickKeepsSelection", _svp._rightClickKeepsSelection);
	setBoolAttribute(scintNode, "selectedTextForegroundSingleColor", _svp._selectedTextForegroundSingleColor);
	setBoolAttribute(scintNode, "disableAdvancedScrolling", _svp._disableAdvancedScrolling);
	setBoolAttribute(scintNode, "wrapSymbolShow", _svp._wrapSymbolShow, STR_BOOL_SHOWHIDE);
	setBoolAttribute(scintNode, "Wrap", _svp._doWrap);
	setBoolAttribute(scintNode, "borderEdge", _svp._showBorderEdge);

	std::string edgeColumnPosStr;
	for (const auto& i : _svp._edgeMultiColumnPos)
	{
		edgeColumnPosStr += std::to_string(i);
		edgeColumnPosStr += " ";
	}
	setBoolAttribute(scintNode, "isEdgeBgMode", _svp._isEdgeBgMode);
	NppXml::setAttribute(scintNode, "edgeMultiColumnPos", edgeColumnPosStr.c_str());
	NppXml::setAttribute(scintNode, "zoom", _svp._zoom);
	NppXml::setAttribute(scintNode, "zoom2", _svp._zoom2);
	setBoolAttribute(scintNode, "zoomSync", _svp._zoomSync);
	setBoolAttribute(scintNode, "whiteSpaceShow", _svp._whiteSpaceShow, STR_BOOL_SHOWHIDE);
	setBoolAttribute(scintNode, "eolShow", _svp._eolShow, STR_BOOL_SHOWHIDE);
	NppXml::setAttribute(scintNode, "eolMode", _svp._eolMode);
	setBoolAttribute(scintNode, "npcShow", _svp._npcShow, STR_BOOL_SHOWHIDE);
	NppXml::setAttribute(scintNode, "npcMode", _svp._npcMode);
	setBoolAttribute(scintNode, "npcCustomColor", _svp._npcCustomColor);
	setBoolAttribute(scintNode, "npcIncludeCcUniEOL", _svp._npcIncludeCcUniEol);
	setBoolAttribute(scintNode, "npcNoInputC0", _svp._npcNoInputC0);
	setBoolAttribute(scintNode, "ccShow", _svp._ccUniEolShow);
	NppXml::setAttribute(scintNode, "borderWidth", _svp._borderWidth);
	setBoolAttribute(scintNode, "smoothFont", _svp._doSmoothFont);
	NppXml::setAttribute(scintNode, "paddingLeft", _svp._paddingLeft);
	NppXml::setAttribute(scintNode, "paddingRight", _svp._paddingRight);
	NppXml::setAttribute(scintNode, "distractionFreeDivPart", _svp._distractionFreeDivPart);
	setBoolAttribute(scintNode, "lineCopyCutWithoutSelection", _svp._lineCopyCutWithoutSelection);
	setBoolAttribute(scintNode, "disableSelectedTextDragDrop", _svp._disableSelectedTextDragDrop);

	setBoolAttribute(scintNode, "multiSelection", _svp._multiSelection);
	const bool canEnableColumnSel2MultiEdit = _svp._multiSelection && _svp._columnSel2MultiEdit;
	setBoolAttribute(scintNode, "columnSel2MultiEdit", canEnableColumnSel2MultiEdit);

	return true;
}

// Parameters.cpp:7917-7930 — the NewDocDefaultSettings GUIConfig entry (Phase
// 52: Preferences ▸ New Document). Verbatim attribute set and order (the
// reference writes "udl" even when empty, so this does too); the state lives
// on the port's NppAppDefaults._newDoc surface (see the read side), and the
// chapter is upserted as a direct <NotepadPlus> child like every other port
// chapter instead of being rebuilt into <GUIConfigs>.
bool NppParameters::writeNewDocDefaultSettings()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "NewDocDefaultSettings") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "NewDocDefaultSettings");
	NppXml::setAttribute(GUIConfigElement, "format", static_cast<int>(nppAppDefaults()._newDoc._format));
	NppXml::setAttribute(GUIConfigElement, "encoding", nppAppDefaults()._newDoc._unicodeMode);
	NppXml::setAttribute(GUIConfigElement, "lang", nppAppDefaults()._newDoc._lang);
	NppXml::setAttribute(GUIConfigElement, "udl", nppAppDefaults()._newDoc._udl);
	NppXml::setAttribute(GUIConfigElement, "codepage", nppAppDefaults()._newDoc._codepage);
	setBoolAttribute(GUIConfigElement, "openAnsiAsUTF8", nppAppDefaults()._newDoc._openAnsiAsUtf8);
	setBoolAttribute(GUIConfigElement, "addNewDocumentOnStartup", nppAppDefaults()._newDoc._addNewDocumentOnStartup);
	setBoolAttribute(GUIConfigElement, "useContentAsTabName", nppAppDefaults()._newDoc._useContentAsTabName);

	return true;
}

// Parameters.cpp:8087-8093 — the insertDateTime GUIConfig entry (Phase 31).
// The two fields live on the NppAppDefaults surface (see the read side).
bool NppParameters::writeInsertDateTimeConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "insertDateTime") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="insertDateTime" customizedFormat="yyyy-MM-dd HH:mm:ss" reverseDefaultOrder="no" />
	NppXml::setAttribute(GUIConfigElement, "name", "insertDateTime");
	NppXml::setAttribute(GUIConfigElement, "customizedFormat", wstring2string(nppAppDefaults()._dateTimeFormat));
	setBoolAttribute(GUIConfigElement, "reverseDefaultOrder", nppAppDefaults()._dateTimeReverseDefaultOrder);

	return true;
}

// Parameters.cpp:8276-8288 — the ColorPickerCustomColors GUIConfig entry
// (Phase 34; the 16 ChooseColor custom slots, issue #4782). Verbatim
// attribute names/values (color0..color15 as ints), same targeted-update
// pattern; the chapter round-trips with a Windows install's config.xml.
bool NppParameters::writeColorPickerCustomColors()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "ColorPickerCustomColors") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// <GUIConfig name="ColorPickerCustomColors" color0="..." ... color15="..." />
	NppXml::setAttribute(GUIConfigElement, "name", "ColorPickerCustomColors");

	size_t i = 0;
	for (auto & cc : _nppGUI._colorPickerCustomColors)
	{
		const std::string attrName = "color" + std::to_string(i++);
		NppXml::setAttribute(GUIConfigElement, attrName.c_str(), static_cast<int>(cc));
	}

	return true;
}

// Parameters.cpp:8221-8270 — the DarkMode GUIConfig entry (Phase 38 started
// it, Phase 55 completed it: all 27 attributes are now written from live
// state in the reference's order, after the setAdvancedOptions() copy-back).
// The reference rebuilds it in the one writeGUIParams pass; the port uses the
// same targeted-update pattern as the other chapters (find-or-create the
// named GUIConfig element). Invoked from the quit tail and when the Style
// Configurator persists a theme (setThemeName), so a theme switch survives a
// restart.
//
// Tier-3 delta (docs/PLATFORM_MAPPING.md): the palette drives the port's
// owner-drawn surfaces instead of a Win32 colour-table/subclass renderer —
// AppKit's appearance owns the control palette. The chapter itself, and the
// theme resolution it drives, stay byte-interchangeable with config.xml.
bool NppParameters::writeDarkModeConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "DarkMode") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "DarkMode");

	// :8231 — the reference copies the RUNTIME advanced options back into the
	// config before persisting, so the Toolbar/Tab Bar pages' live choices land
	// in the right theme's slots.
	NppDarkMode::setAdvancedOptions();

	setBoolAttribute(GUIConfigElement, "enable", _nppGUI._darkmode._isEnabled);
	NppXml::setAttribute(GUIConfigElement, "colorTone", _nppGUI._darkmode._colorTone);

	// :8235-8246 — the Customized palette, in the reference's crossing order
	// (pureBackground under customColorTop, softerBackground under
	// customColorActive, background under customColorMain).
	NppXml::setAttribute(GUIConfigElement, "customColorTop", _nppGUI._darkmode._customColors.pureBackground);
	NppXml::setAttribute(GUIConfigElement, "customColorMenuHotTrack", _nppGUI._darkmode._customColors.hotBackground);
	NppXml::setAttribute(GUIConfigElement, "customColorActive", _nppGUI._darkmode._customColors.softerBackground);
	NppXml::setAttribute(GUIConfigElement, "customColorMain", _nppGUI._darkmode._customColors.background);
	NppXml::setAttribute(GUIConfigElement, "customColorError", _nppGUI._darkmode._customColors.errorBackground);
	NppXml::setAttribute(GUIConfigElement, "customColorText", _nppGUI._darkmode._customColors.text);
	NppXml::setAttribute(GUIConfigElement, "customColorDarkText", _nppGUI._darkmode._customColors.darkerText);
	NppXml::setAttribute(GUIConfigElement, "customColorDisabledText", _nppGUI._darkmode._customColors.disabledText);
	NppXml::setAttribute(GUIConfigElement, "customColorLinkText", _nppGUI._darkmode._customColors.linkText);
	NppXml::setAttribute(GUIConfigElement, "customColorEdge", _nppGUI._darkmode._customColors.edge);
	NppXml::setAttribute(GUIConfigElement, "customColorHotEdge", _nppGUI._darkmode._customColors.hotEdge);
	NppXml::setAttribute(GUIConfigElement, "customColorDisabledEdge", _nppGUI._darkmode._customColors.disabledEdge);

	// advanced options section — :8248-8269, reading the copy setAdvancedOptions
	// just made (the reference binds `advOpt` after that call for the same
	// reason).
	const auto& advOpt = _nppGUI._darkmode._advOptions;
	setBoolAttribute(GUIConfigElement, "enableWindowsMode", advOpt._enableWindowsMode);

	const auto& darkDefaults = advOpt._darkDefaults;
	const auto& darkThemeName = darkDefaults._xmlFileName;
	const auto& darkTbInfo = darkDefaults._tbIconInfo;
	NppXml::setAttribute(GUIConfigElement, "darkThemeName", wstring2string(darkThemeName));
	NppXml::setAttribute(GUIConfigElement, "darkToolBarIconSet", darkTbInfo._tbIconSet);
	NppXml::setAttribute(GUIConfigElement, "darkTbFluentColor", static_cast<int>(darkTbInfo._tbColor));
	NppXml::setAttribute(GUIConfigElement, "darkTbFluentCustomColor", darkTbInfo._tbCustomColor);
	setBoolAttribute(GUIConfigElement, "darkTbFluentMono", darkTbInfo._tbUseMono);
	NppXml::setAttribute(GUIConfigElement, "darkTabIconSet", darkDefaults._tabIconSet);
	setBoolAttribute(GUIConfigElement, "darkTabUseTheme", darkDefaults._tabUseTheme);

	const auto& lightDefaults = advOpt._lightDefaults;
	const auto& lightThemeName = lightDefaults._xmlFileName;
	const auto& lightTbInfo = lightDefaults._tbIconInfo;
	NppXml::setAttribute(GUIConfigElement, "lightThemeName", wstring2string(lightThemeName));
	NppXml::setAttribute(GUIConfigElement, "lightToolBarIconSet", lightTbInfo._tbIconSet);
	NppXml::setAttribute(GUIConfigElement, "lightTbFluentColor", static_cast<int>(lightTbInfo._tbColor));
	NppXml::setAttribute(GUIConfigElement, "lightTbFluentCustomColor", lightTbInfo._tbCustomColor);
	setBoolAttribute(GUIConfigElement, "lightTbFluentMono", lightTbInfo._tbUseMono);
	NppXml::setAttribute(GUIConfigElement, "lightTabIconSet", lightDefaults._tabIconSet);
	setBoolAttribute(GUIConfigElement, "lightTabUseTheme", lightDefaults._tabUseTheme);

	return true;
}

// ---------------------------------------------------------------------------
// Phase 56 — the seven GUIConfig chapters the Default Directory, Recent Files
// History, Language, Indentation and Highlighting pages own. The reference
// emits all of them inside the single writeGUIParams pass on exit
// (createXmlTreeFromGUIParams); the port keeps the established targeted-update
// pattern (writeStatusBarConfig et al.): find the named <GUIConfig> element,
// or create it, and overwrite only its own attributes/text so a chapter a
// Windows install wrote stays interchangeable. Each is called from the quit
// tail (quitSessionTail) next to its siblings.
// ---------------------------------------------------------------------------

// Parameters.cpp:7869-7872 — insertGUIConfigBoolNode(newGUIRoot,
// "CheckHistoryFiles", _nppGUI._checkHistoryFiles), i.e.
// <GUIConfig name="CheckHistoryFiles">yes|no</GUIConfig>.
bool NppParameters::writeCheckHistoryFilesConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "CheckHistoryFiles") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "CheckHistoryFiles");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, _nppGUI._checkHistoryFiles ? "yes" : "no");

	return true;
}

// Parameters.cpp:7881-7887 — <GUIConfig name="MaintainIndent">0|1|2</GUIConfig>.
// The text is the AutoIndentMode enum's numeric value (the reference's
// commented-out insertGUIConfigBoolNode is why the old "yes"/"no" reader branch
// still exists); std::to_string over the enum, verbatim.
bool NppParameters::writeMaintainIndentConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "MaintainIndent") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "MaintainIndent");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, std::to_string(static_cast<int>(_nppGUI._maintainIndent)));

	return true;
}

// Parameters.cpp:7889-7894 — <GUIConfig name="TagsMatchHighLight"
// TagAttrHighLight="yes" HighLightNonHtmlZone="no">yes</GUIConfig>.
bool NppParameters::writeTagsMatchHighLightConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "TagsMatchHighLight") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "TagsMatchHighLight");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, _nppGUI._enableTagsMatchHilite ? "yes" : "no");
	setBoolAttribute(GUIConfigElement, "TagAttrHighLight", _nppGUI._enableTagAttrsHilite);
	setBoolAttribute(GUIConfigElement, "HighLightNonHtmlZone", _nppGUI._enableHiliteNonHTMLZone);

	return true;
}

// Parameters.cpp:8212-8218 — <GUIConfig name="SmartHighLight" matchCase="no"
// wholeWordOnly="yes" useFindSettings="no" onAnotherView="no">yes</GUIConfig>.
bool NppParameters::writeSmartHighLightConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "SmartHighLight") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "SmartHighLight");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, _nppGUI._enableSmartHilite ? "yes" : "no");
	setBoolAttribute(GUIConfigElement, "matchCase", _nppGUI._smartHiliteCaseSensitive);
	setBoolAttribute(GUIConfigElement, "wholeWordOnly", _nppGUI._smartHiliteWordOnly);
	setBoolAttribute(GUIConfigElement, "useFindSettings", _nppGUI._smartHiliteUseFindSettings);
	setBoolAttribute(GUIConfigElement, "onAnotherView", _nppGUI._smartHiliteOnAnotherView);

	return true;
}

// Parameters.cpp:8461-8545 — the gr0…gr12 bitmask. The reference's thirteen
// named accumulators + the switch on nGrp fold to one array here (identical
// arithmetic: group = langType / 8, bit = 1 << langType % 8); the
// L_EXTERNAL..L_END skip and the gr0→gr12 attribute order are verbatim.
void NppParameters::writeExcludedLangList(NppXml::Element& element) const
{
	int g[13]{};

	static constexpr int groupNbMember = 8;

	// The reference's L_END (Parameters.h:1436) is the member it seeds with
	// L_EXTERNAL at Parameters.cpp:1300 and bumps once per loaded external
	// lexer (:2178); the port tracks that count in _nbExternalLang, which its
	// missing external-lexer loader never moves, so the value is L_EXTERNAL —
	// the same as a Windows install with no plugins/externallexers/*.xml.
	const int L_END = L_EXTERNAL + getNbExternalLang();

	for (const auto& exclLang : _nppGUI._excludedLangList)
	{
		const LangType langType = exclLang._langType;
		if (langType >= L_EXTERNAL && langType < L_END)
			continue;

		const int nGrp = langType / groupNbMember;
		const int nMask = 1 << langType % groupNbMember;

		if (nGrp >= 0 && nGrp < 13)
			g[nGrp] |= nMask;
	}

	for (int i = 0; i < 13; ++i)
	{
		const std::string attrName = "gr" + std::to_string(i);
		NppXml::setAttribute(element, attrName.c_str(), g[i]);
	}
}

// Parameters.cpp:7930-7936 — <GUIConfig name="langsExcluded" gr0="0" … gr12="0"
// langMenuCompact="yes" />. writeExcludedLangList first, then the compact flag:
// the attribute order matches the reference's element exactly.
bool NppParameters::writeLangsExcludedConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "langsExcluded") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "langsExcluded");
	writeExcludedLangList(GUIConfigElement);
	setBoolAttribute(GUIConfigElement, "langMenuCompact", _nppGUI._isLangMenuCompact);

	return true;
}

// Parameters.cpp:7769-7775 — <GUIConfig name="TabSetting" replaceBySpace="no"
// size="4" backspaceUnindent="no" />. Attribute order verbatim.
bool NppParameters::writeTabSettingConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "TabSetting") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "TabSetting");
	setBoolAttribute(GUIConfigElement, "replaceBySpace", _nppGUI._tabReplacedBySpace);
	NppXml::setAttribute(GUIConfigElement, "size", _nppGUI._tabSize);
	setBoolAttribute(GUIConfigElement, "backspaceUnindent", _nppGUI._backspaceUnindent);

	return true;
}

// Parameters.cpp:8071-8077 — <GUIConfig name="openSaveDir" value="0"
// defaultDirPath="" lastUsedDirPath="" />. The reference writes the raw
// _defaultDir, never the expanded twin, and _lastUsedDir is read-only here
// (its writer's absence is the reference's, Parameters.cpp:8076).
bool NppParameters::writeOpenSaveDirConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "openSaveDir") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "openSaveDir");
	NppXml::setAttribute(GUIConfigElement, "value", static_cast<int>(_nppGUI._openSaveDir));
	NppXml::setAttribute(GUIConfigElement, "defaultDirPath", wstring2string(_nppGUI._defaultDir));
	NppXml::setAttribute(GUIConfigElement, "lastUsedDirPath", wstring2string(_nppGUI._lastUsedDir));

	return true;
}

// Parameters.cpp:7897-7899 — insertGUIConfigBoolNode(newGUIRoot,
// "RememberLastSession", _nppGUI._rememberLastSession), i.e.
// <GUIConfig name="RememberLastSession">yes|no</GUIConfig> (Phase 57: the
// Backup page's first checkbox; the reader at :6225-6228 has been here since
// Phase 24, the writer is what the page needs to make the choice survive).
bool NppParameters::writeRememberLastSessionConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "RememberLastSession") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "RememberLastSession");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, nppAppDefaults()._rememberLastSession ? "yes" : "no");

	return true;
}

// Parameters.cpp:7901-7904 — insertGUIConfigBoolNode(newGUIRoot,
// "KeepSessionAbsentFileEntries", _nppGUI._keepSessionAbsentFileEntries)
// (Phase 57, the Backup page's third checkbox; reader :6230-6234).
bool NppParameters::writeKeepSessionAbsentFileEntriesConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "KeepSessionAbsentFileEntries") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "KeepSessionAbsentFileEntries");
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, nppAppDefaults()._keepSessionAbsentFileEntries ? "yes" : "no");

	return true;
}

// Parameters.cpp:8432-8459 (writePrintSetting) + :7939-7945 (the chapter's
// createChildElement) — verbatim, Phase 57. The reference keeps the attribute
// body in a one-caller helper because its exit pass builds the whole tree from
// scratch; the port's upsert needs the chapter lookup around it, so the two are
// one function here and the attribute order is unchanged.
bool NppParameters::writePrintConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "Print") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	const auto& prSet = _nppGUI._printSettings;

	NppXml::setAttribute(GUIConfigElement, "name", "Print");

	setBoolAttribute(GUIConfigElement, "lineNumber", prSet._printLineNumber);
	setBoolAttribute(GUIConfigElement, "formFeedPageBreak", prSet._printFormFeedPageBreak);

	NppXml::setAttribute(GUIConfigElement, "printOption", prSet._printOption);

	NppXml::setAttribute(GUIConfigElement, "headerLeft", wstring2string(prSet._headerLeft));
	NppXml::setAttribute(GUIConfigElement, "headerMiddle", wstring2string(prSet._headerMiddle));
	NppXml::setAttribute(GUIConfigElement, "headerRight", wstring2string(prSet._headerRight));
	NppXml::setAttribute(GUIConfigElement, "footerLeft", wstring2string(prSet._footerLeft));
	NppXml::setAttribute(GUIConfigElement, "footerMiddle", wstring2string(prSet._footerMiddle));
	NppXml::setAttribute(GUIConfigElement, "footerRight", wstring2string(prSet._footerRight));

	NppXml::setAttribute(GUIConfigElement, "headerFontName", wstring2string(prSet._headerFontName));
	NppXml::setAttribute(GUIConfigElement, "headerFontStyle", prSet._headerFontStyle);
	NppXml::setAttribute(GUIConfigElement, "headerFontSize", prSet._headerFontSize);
	NppXml::setAttribute(GUIConfigElement, "footerFontName", wstring2string(prSet._footerFontName));
	NppXml::setAttribute(GUIConfigElement, "footerFontStyle", prSet._footerFontStyle);
	NppXml::setAttribute(GUIConfigElement, "footerFontSize", prSet._footerFontSize);

	NppXml::setAttribute(GUIConfigElement, "margeLeft", static_cast<int>(prSet._marge.left));
	NppXml::setAttribute(GUIConfigElement, "margeTop", static_cast<int>(prSet._marge.top));
	NppXml::setAttribute(GUIConfigElement, "margeRight", static_cast<int>(prSet._marge.right));
	NppXml::setAttribute(GUIConfigElement, "margeBottom", static_cast<int>(prSet._marge.bottom));

	return true;
}

// Parameters.cpp:7947-7957 — <GUIConfig name="Backup" action="0"
// useCustumDir="no" dir="" isSnapshotMode="yes" snapshotBackupTiming="7000" />
// (Phase 57). The five targets are the port's NppAppDefaults copies of
// NppGUI::_backup/_useDir/_backupDir/_isSnapshotMode/_snapshotBackupTiming.
bool NppParameters::writeBackupConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "Backup") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "Backup");
	NppXml::setAttribute(GUIConfigElement, "action", static_cast<int>(nppAppDefaults()._backup));
	setBoolAttribute(GUIConfigElement, "useCustumDir", nppAppDefaults()._useDir);
	NppXml::setAttribute(GUIConfigElement, "dir", wstring2string(nppAppDefaults()._backupDir));

	setBoolAttribute(GUIConfigElement, "isSnapshotMode", nppAppDefaults()._isSnapshotMode);
	NppXml::setAttribute(GUIConfigElement, "snapshotBackupTiming", nppAppDefaults()._snapshotBackupTiming);

	return true;
}

// Parameters.cpp:8095-8101 — <GUIConfig name="wordCharList" useDefault="yes"
// charsAdded="" /> (Phase 57, the Delimiter page's upper group).
bool NppParameters::writeWordCharListConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "wordCharList") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "wordCharList");
	setBoolAttribute(GUIConfigElement, "useDefault", _nppGUI._isWordCharDefault);
	NppXml::setAttribute(GUIConfigElement, "charsAdded", _nppGUI._customWordChars);

	return true;
}

// Parameters.cpp:8103-8110 — <GUIConfig name="delimiterSelection"
// leftmostDelimiter="40" rightmostDelimiter="41"
// delimiterSelectionOnEntireDocument="no" /> (Phase 57). The two characters go
// out as their ASCII codes, exactly as the reference's char-to-int promotion
// does; the reader's 1..255 gate is the other half of that round trip.
bool NppParameters::writeDelimiterSelectionConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "delimiterSelection") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "delimiterSelection");
	NppXml::setAttribute(GUIConfigElement, "leftmostDelimiter", static_cast<int>(_nppGUI._leftmostDelimiter));
	NppXml::setAttribute(GUIConfigElement, "rightmostDelimiter", static_cast<int>(_nppGUI._rightmostDelimiter));
	setBoolAttribute(GUIConfigElement, "delimiterSelectionOnEntireDocument", _nppGUI._delimiterSelectionOnEntireDocument);

	return true;
}

// ---------------------------------------------------------------------------
// Phase 58 — the GUIConfig chapters edited by Preferences ▸ Searching,
// Multi-Instance & Date, Performance, Cloud & Link and MISC. The reference
// rebuilds them inside the single createXmlTreeFromGUIParams pass; the port
// keeps its established targeted-update pattern (find the chapter, patch it,
// create it when absent), so a hand-edited config.xml keeps its shape. The
// two helpers below share the find-or-create dance and the child-text swap
// every text-chapter writer needs (same as writeStatusBarConfig above).
// ---------------------------------------------------------------------------
static NppXml::Element findOrAddGuiConfigNode(NppXml::Document& doc, const char* chapterName)
{
	NppXml::Element nppRoot = NppXml::firstChildElement(doc, "NotepadPlus");
	if (!nppRoot)
		nppRoot = NppXml::createChildElement(doc, "NotepadPlus");

	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, chapterName) == 0)
			return childNode;
	}
	return NppXml::createChildElement(nppRoot, "GUIConfig");
}

static void setGuiConfigChildText(NppXml::Element& elem, const std::string& text)
{
	if (NppXml::Node old = NppXml::firstChild(elem); old)
		static_cast<void>(NppXml::deleteChild(elem, old));
	NppXml::createChildText(elem, text.c_str());
}

// Parameters.cpp:7810-7815 — <GUIConfig name="noUpdate" intervalDays="15"
// nextUpdateDate="20161022" autoUpdateMode="1">no</GUIConfig>. The child text
// is the legacy flag: "yes" = autoupdate_disabled (the reference's
// insertGUIConfigBoolNode on `_doAutoUpdate == autoupdate_disabled`), the
// autoUpdateMode attribute is the modern carrier — both verbatim.
bool NppParameters::writeNoUpdateConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "noUpdate");
	NppXml::setAttribute(GUIConfigElement, "name", "noUpdate");
	setGuiConfigChildText(GUIConfigElement,
		_nppGUI._autoUpdateOpt._doAutoUpdate == NppGUI::AutoUpdateMode::autoupdate_disabled ? "yes" : "no");
	NppXml::setAttribute(GUIConfigElement, "intervalDays", _nppGUI._autoUpdateOpt._intervalDays);
	NppXml::setAttribute(GUIConfigElement, "nextUpdateDate", _nppGUI._autoUpdateOpt._nextUpdateDate.toString());
	NppXml::setAttribute(GUIConfigElement, "autoUpdateMode", static_cast<int>(_nppGUI._autoUpdateOpt._doAutoUpdate));

	return true;
}

// Parameters.cpp:7840-7868 — <GUIConfig name="Auto-detection">…</GUIConfig>.
// The cd* bit algebra maps back to the eight strings verbatim, *Old variants
// for the all-files bits, cdDisabled falling to "no".
bool NppParameters::writeAutoDetectionConfig()
{
	if (!_xmlUserDoc._doc) return false;

	const int detection = nppAppDefaults()._fileAutoDetection;
	const char* pStr = "no";
	if (detection & cdEnabled4AllFiles)
	{
		if ((detection & cdAutoUpdate) && (detection & cdGo2end))
			pStr = "autoUpdate2EndOld";
		else if (detection & cdAutoUpdate)
			pStr = "autoOld";
		else if (detection & cdGo2end)
			pStr = "Update2EndOld";
		else
			pStr = "yesOld";
	}
	else if (detection & cdEnabled4CurrentFile)
	{
		if ((detection & cdAutoUpdate) && (detection & cdGo2end))
			pStr = "autoUpdate2End";
		else if (detection & cdAutoUpdate)
			pStr = "auto";
		else if (detection & cdGo2end)
			pStr = "Update2End";
		else
			pStr = "yes";
	}

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "Auto-detection");
	NppXml::setAttribute(GUIConfigElement, "name", "Auto-detection");
	setGuiConfigChildText(GUIConfigElement, pStr);

	return true;
}

// Parameters.cpp:7875-7879 — <GUIConfig name="TrayIcon">0</GUIConfig>. The value
// is read back by the loader above and drives traySysCommand: (Phase 70).
bool NppParameters::writeTrayIconConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "TrayIcon");
	NppXml::setAttribute(GUIConfigElement, "name", "TrayIcon");
	setGuiConfigChildText(GUIConfigElement, std::to_string(_nppGUI._isMinimizedToTray));

	return true;
}

// Parameters.cpp:7907-7909 — <GUIConfig name="DetectEncoding">yes</GUIConfig>.
bool NppParameters::writeDetectEncodingConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "DetectEncoding");
	NppXml::setAttribute(GUIConfigElement, "name", "DetectEncoding");
	setGuiConfigChildText(GUIConfigElement, nppAppDefaults()._detectEncoding ? "yes" : "no");

	return true;
}

// Parameters.cpp:7912-7914 — <GUIConfig name="SaveAllConfirm">yes</GUIConfig>.
bool NppParameters::writeSaveAllConfirmConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "SaveAllConfirm");
	NppXml::setAttribute(GUIConfigElement, "name", "SaveAllConfirm");
	setGuiConfigChildText(GUIConfigElement, nppAppDefaults()._saveAllConfirm ? "yes" : "no");

	return true;
}

// Parameters.cpp:7960-7962 — <GUIConfig name="TaskList">yes</GUIConfig>.
bool NppParameters::writeTaskListConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "TaskList");
	NppXml::setAttribute(GUIConfigElement, "name", "TaskList");
	setGuiConfigChildText(GUIConfigElement, _nppGUI._doTaskList ? "yes" : "no");

	return true;
}

// Parameters.cpp:7964-7967 — <GUIConfig name="MRU">yes</GUIConfig>.
bool NppParameters::writeMRUConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "MRU");
	NppXml::setAttribute(GUIConfigElement, "name", "MRU");
	setGuiConfigChildText(GUIConfigElement, _nppGUI._styleMRU ? "yes" : "no");

	return true;
}

// Parameters.cpp:7969-7974 — <GUIConfig name="URL">2</GUIConfig>.
bool NppParameters::writeURLConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "URL");
	NppXml::setAttribute(GUIConfigElement, "name", "URL");
	setGuiConfigChildText(GUIConfigElement, std::to_string(static_cast<int>(_nppGUI._styleURL)));

	return true;
}

// Parameters.cpp:7976-7982 — <GUIConfig name="uriCustomizedSchemes">…
// </GUIConfig>.
bool NppParameters::writeUriCustomizedSchemesConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "uriCustomizedSchemes");
	NppXml::setAttribute(GUIConfigElement, "name", "uriCustomizedSchemes");
	setGuiConfigChildText(GUIConfigElement, wstring2string(_nppGUI._uriSchemes));

	return true;
}

// Parameters.cpp:8034-8039 — <GUIConfig name="sessionExt"></GUIConfig>.
bool NppParameters::writeSessionExtConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "sessionExt");
	NppXml::setAttribute(GUIConfigElement, "name", "sessionExt");
	setGuiConfigChildText(GUIConfigElement, wstring2string(nppAppDefaults()._definedSessionExt));

	return true;
}

// Parameters.cpp:8041-8046 — <GUIConfig name="workspaceExt"></GUIConfig>.
bool NppParameters::writeWorkspaceExtConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "workspaceExt");
	NppXml::setAttribute(GUIConfigElement, "name", "workspaceExt");
	setGuiConfigChildText(GUIConfigElement, wstring2string(_nppGUI._definedWorkspaceExt));

	return true;
}

// Parameters.cpp:8081-8085 — <GUIConfig name="titleBar" short="no" />.
bool NppParameters::writeTitleBarConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "titleBar");
	NppXml::setAttribute(GUIConfigElement, "name", "titleBar");
	setBoolAttribute(GUIConfigElement, "short", _nppGUI._shortTitlebar);

	return true;
}

// Parameters.cpp:8112-8125 — <GUIConfig name="largeFileRestriction"
// fileSizeMB= isEnabled= allowAutoCompletion= allowBraceMatch=
// allowSmartHilite= allowClickableLink= deactivateWordWrap=
// suppress2GBWarning= />. The bytes-to-MB division is the reference's.
bool NppParameters::writeLargeFileRestrictionConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "largeFileRestriction");
	NppXml::setAttribute(GUIConfigElement, "name", "largeFileRestriction");
	NppXml::setAttribute(GUIConfigElement, "fileSizeMB", nppAppDefaults()._largeFileRestriction._largeFileSizeDefInByte / 1024 / 1024);
	setBoolAttribute(GUIConfigElement, "isEnabled", nppAppDefaults()._largeFileRestriction._isEnabled);
	setBoolAttribute(GUIConfigElement, "allowAutoCompletion", nppAppDefaults()._largeFileRestriction._allowAutoCompletion);
	setBoolAttribute(GUIConfigElement, "allowBraceMatch", nppAppDefaults()._largeFileRestriction._allowBraceMatch);
	setBoolAttribute(GUIConfigElement, "allowSmartHilite", nppAppDefaults()._largeFileRestriction._allowSmartHilite);
	setBoolAttribute(GUIConfigElement, "allowClickableLink", nppAppDefaults()._largeFileRestriction._allowClickableLink);
	setBoolAttribute(GUIConfigElement, "deactivateWordWrap", nppAppDefaults()._largeFileRestriction._deactivateWordWrap);
	setBoolAttribute(GUIConfigElement, "suppress2GBWarning", nppAppDefaults()._largeFileRestriction._suppress2GBWarning);

	return true;
}

// Parameters.cpp:8170-8189 — <GUIConfig name="Searching" … />. The legacy
// stopFillingFindField attribute is not re-emitted (the reference dropped it
// from the writer too — the reader keeps it for old configs only).
bool NppParameters::writeSearchingConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element GUIConfigElement = findOrAddGuiConfigNode(_xmlUserDoc._doc, "Searching");
	NppXml::setAttribute(GUIConfigElement, "name", "Searching");

	setBoolAttribute(GUIConfigElement, "monospacedFontFindDlg", _nppGUI._monospacedFontFindDlg);
	setBoolAttribute(GUIConfigElement, "fillFindFieldWithSelected", _nppGUI._fillFindFieldWithSelected);
	setBoolAttribute(GUIConfigElement, "fillFindFieldSelectCaret", _nppGUI._fillFindFieldSelectCaret);
	setBoolAttribute(GUIConfigElement, "findDlgAlwaysVisible", _nppGUI._findDlgAlwaysVisible);
	setBoolAttribute(GUIConfigElement, "confirmReplaceInAllOpenDocs", _nppGUI._confirmReplaceInAllOpenDocs);
	setBoolAttribute(GUIConfigElement, "replaceStopsWithoutFindingNext", _nppGUI._replaceStopsWithoutFindingNext);
	NppXml::setAttribute(GUIConfigElement, "inSelectionAutocheckThreshold", _nppGUI._inSelectionAutocheckThreshold);
	NppXml::setAttribute(GUIConfigElement, "fillFindWhatThreshold", _nppGUI._fillFindWhatThreshold);
	setBoolAttribute(GUIConfigElement, "fillDirFieldFromActiveDoc", _nppGUI._fillDirFieldFromActiveDoc);

	return true;
}

// ---------------------------------------------------------------------------
// Parameters.cpp:4484-4620 — Phase 58: the cloud-choice trio + the settings
// folder getter + the first-time settings copy (Preferences ▸ Cloud & Link).
// Tier-2 mapping: <settings>\cloud\choice -> <folder>/cloud/choice, the
// CreateDirectory/DeleteFile pair -> mkdir/remove, and getSettingsFolder's
// per-call CSIDL_APPDATA recompute -> the _localSettingsFolder snapshot load()
// takes before a cloud choice is applied (the same always-local folder the
// reference reads even in cloud mode).
// ---------------------------------------------------------------------------
std::wstring NppParameters::getSettingsFolder() const
{
	if (!_localSettingsFolder.empty())
		return _localSettingsFolder;
	// The reference falls back to _nppPath when CSIDL_APPDATA fails
	// (Parameters.cpp:1289-1292); the port falls back to the live _userPath
	// first (set by the App-side bootstrap right before load()), then _nppPath.
	if (!nppAppDefaults()._userPath.empty())
		return nppAppDefaults()._userPath;
	return nppAppDefaults()._nppPath;
}

void NppParameters::setCloudChoice(const wchar_t* pathChoice) const
{
	std::wstring cloudChoicePath = getSettingsFolder();
	pathAppend(cloudChoicePath, L"cloud");

	if (!nppDoesDirectoryExist(cloudChoicePath.c_str()))
		::mkdir(wstring2string(cloudChoicePath).c_str(), 0755);

	pathAppend(cloudChoicePath, L"choice");

	// The reference's WcharMbcsConvertor wchar2char(SC_CP_UTF8) hop is the
	// port's UTF-8 wstring2string.
	writeFileContent(cloudChoicePath.c_str(), wstring2string(pathChoice).c_str());
}

void NppParameters::removeCloudChoice() const
{
	std::wstring cloudChoicePath = getSettingsFolder();
	pathAppend(cloudChoicePath, L"cloud");
	pathAppend(cloudChoicePath, L"choice");
	if (nppDoesFileExist(cloudChoicePath.c_str()))
		::remove(wstring2string(cloudChoicePath).c_str());
}

// The trailing-slash tolerance is the reference's verbatim, size()-difference
// arithmetic included (Parameters.cpp:4510-4536).
bool NppParameters::isCloudPathChanged() const
{
	if (_initialCloudChoice == _nppGUI._cloudPath)
		return false;
	else if (_initialCloudChoice.size() - _nppGUI._cloudPath.size() == 1)
	{
		wchar_t c = _initialCloudChoice.at(_initialCloudChoice.size()-1);
		if (c == L'\\' || c == L'/')
		{
			if (_initialCloudChoice.starts_with(_nppGUI._cloudPath))
				return false;
		}
	}
	else if (_nppGUI._cloudPath.size() - _initialCloudChoice.size() == 1)
	{
		wchar_t c = _nppGUI._cloudPath.at(_nppGUI._cloudPath.size() - 1);
		if (c == L'\\' || c == L'/')
		{
			if (_nppGUI._cloudPath.starts_with(_initialCloudChoice))
				return false;
		}
	}
	return true;
}

// Parameters.cpp:4538-4620 — the seven-file copy, skip-if-exists + bail on
// the first failure, verbatim. Tier-2 scope note: the port holds five of the
// seven documents (config/stylers/langs/userDefineLang/shortcuts); the
// contextMenu.xml and nativeLang.xml halves land with their own phases (72
// and 61) and extend this list there. SHORTCUTSXML_FILENAME rides the
// saveFileShortcut HMAC writer like every other shortcuts.xml write.
bool NppParameters::writeSettingsFilesOnCloudForThe1stTime(const std::wstring& cloudSettingsPath) const
{
	if (cloudSettingsPath.empty())
		return false;

	bool isOK = false;

	// config.xml
	std::wstring cloudConfigPath = cloudSettingsPath;
	pathAppend(cloudConfigPath, L"config.xml");
	if (!nppDoesFileExist(cloudConfigPath.c_str()) && _xmlUserDoc._doc)
	{
		isOK = NppXml::saveFile(_xmlUserDoc._doc, cloudConfigPath.c_str());
		if (!isOK)
			return false;
	}

	// stylers.xml
	std::wstring cloudStylersPath = cloudSettingsPath;
	pathAppend(cloudStylersPath, L"stylers.xml");
	if (!nppDoesFileExist(cloudStylersPath.c_str()) && _pXmlUserStylerDoc._doc)
	{
		isOK = NppXml::saveFile(_pXmlUserStylerDoc._doc, cloudStylersPath.c_str());
		if (!isOK)
			return false;
	}

	// langs.xml
	std::wstring cloudLangsPath = cloudSettingsPath;
	pathAppend(cloudLangsPath, L"langs.xml");
	if (!nppDoesFileExist(cloudLangsPath.c_str()) && _pXmlDoc._doc)
	{
		isOK = NppXml::saveFile(_pXmlDoc._doc, cloudLangsPath.c_str());
		if (!isOK)
			return false;
	}

	// userDefineLang.xml
	std::wstring cloudUserLangsPath = cloudSettingsPath;
	pathAppend(cloudUserLangsPath, L"userDefineLang.xml");
	if (!nppDoesFileExist(cloudUserLangsPath.c_str()) && _pXmlUserLangDoc._doc)
	{
		isOK = NppXml::saveFile(_pXmlUserLangDoc._doc, cloudUserLangsPath.c_str());
		if (!isOK)
			return false;
	}

	// shortcuts.xml (SHORTCUTSXML_FILENAME, defined below in this file)
	std::wstring cloudShortcutsPath = cloudSettingsPath;
	pathAppend(cloudShortcutsPath, L"shortcuts.xml");
	if (!nppDoesFileExist(cloudShortcutsPath.c_str()) && _pXmlShortcutDoc)
	{
		isOK = NppXml::saveFileShortcut(_pXmlShortcutDoc, cloudShortcutsPath.c_str());
		if (!isOK)
			return false;
	}

	return true;
}

// Parameters.cpp:9275-9337 — Phase 58: the Date value type. The YYYYMMDD
// parser keeps the reference's all-or-nothing validation (a bad string falls
// to now()), the day-offset constructor its localtime hop. Quirk kept
// verbatim: the reference has no try/catch around the std::stoi trio, so an
// 8-character non-numeric string terminates the process there too — the
// noUpdate reader only ever feeds it config.xml attribute text.
Date::Date(const char* dateStr)
{
	// timeStr should be Notepad++ date format : YYYYMMDD
	assert(dateStr);
	const size_t D = std::strlen(dateStr);

	if (8==D)
	{
		const std::string ds(dateStr);
		const std::string yyyy(ds, 0, 4);
		const std::string mm(ds, 4, 2);
		const std::string dd(ds, 6, 2);

		const int y = std::stoi(yyyy);
		const int m = std::stoi(mm);
		const int d = std::stoi(dd);

		if ((y > 0 && y <= 9999) && (m > 0 && m <= 12) && (d > 0 && d <= 31))
		{
			_year = y;
			_month = m;
			_day = d;
			return;
		}
	}
	now();
}

// The constructor which makes the date of number of days from now
// nbDaysFromNow could be negative if user want to make a date in the past
// if the value of nbDaysFromNow is 0 then the date will be now
Date::Date(int nbDaysFromNow) noexcept
{
	static constexpr time_t oneDay = (60 * 60 * 24);

	time_t rawtime;
	const tm* timeinfo;

	time(&rawtime);
	rawtime += (nbDaysFromNow * oneDay);

	timeinfo = localtime(&rawtime);
	if (timeinfo)
	{
		_year = timeinfo->tm_year + 1900;
		_month = timeinfo->tm_mon + 1;
		_day = timeinfo->tm_mday;
	}
}

void Date::now()
{
	time_t rawtime;
	const tm* timeinfo;

	time(&rawtime);
	timeinfo = localtime(&rawtime);
	if (timeinfo)
	{
		_year = timeinfo->tm_year + 1900;
		_month = timeinfo->tm_mon + 1;
		_day = timeinfo->tm_mday;
	}
}

// Parameters.cpp:8950-8987 — verbatim (Phase 56). The Preferences ▸ Indentation
// page calls it on every change so the per-language <Language tabSettings=…>
// attributes land in the user langs.xml immediately; the config.xml TabSetting
// chapter is the *default* half and stays an exit-time write.
//
// Tier-4 delta: the reference's second loop over _pXmlExternalLexerDoc (the
// external-lexer documents, :8972-8985) is unreachable in the port — the
// external-lexer loader yields no entries (see getNbExternalLang), so a name
// that is not a built-in language returns false exactly as it does there.
bool NppParameters::insertTabInfo(const wchar_t* langName, int tabInfo, bool backspaceUnindent)
{
	if (!_pXmlDoc._doc) return false;
	const std::string sLangName = wstring2string(langName);
	NppXml::Element root = NppXml::firstChildElement(_pXmlDoc._doc, "NotepadPlus");
	NppXml::Element langRoot = NppXml::firstChildElement(root, "Languages");
	for (NppXml::Element childNode = NppXml::firstChildElement(langRoot, "Language");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Language"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(sLangName.c_str(), nm) == 0)
		{
			NppXml::setAttribute(childNode, "tabSettings", tabInfo);
			setBoolAttribute(childNode, "backspaceUnindent", backspaceUnindent);
			return NppXml::saveFile(_pXmlDoc._doc, _pXmlDoc._path.c_str());
		}
	}

	return false;
}

// Parameters.cpp:3855-3925 feedColumnEditorParameters — verbatim (Phase 30;
// the config.xml <ColumnEditor> chapter written by writeColumnEditorSettings
// in the quit tail, NppBigSwitch.cpp:2982 saveColumnEditorParams).
void NppParameters::feedColumnEditorParameters(const NppXml::Element& element)
{
	NppXml::Element columnEditorRoot = NppXml::firstChildElement(element, "ColumnEditor");
	if (!columnEditorRoot) return;

	const char* strVal = NppXml::attribute(columnEditorRoot, "choice");
	if (strVal)
	{
		if (std::strcmp(strVal, "text") == 0)
			_columnEditParam._mainChoice = activeText;
		else
			_columnEditParam._mainChoice = activeNumeric;
	}
	NppXml::Element childNode = NppXml::firstChildElement(columnEditorRoot, "text");
	if (!childNode) return;

	const char* content = NppXml::attribute(childNode, "content");
	if (content && content[0])
	{
		_columnEditParam._insertedTextContent = string2wstring(content);
	}

	childNode = NppXml::firstChildElement(columnEditorRoot, "number");
	if (!childNode) return;

	int val = NppXml::intAttribute(childNode, "initial", -1);
	if (val > -1)
		_columnEditParam._initialNum = val;

	val = NppXml::intAttribute(childNode, "increase", -1);
	if (val > -1)
		_columnEditParam._increaseNum = val;

	val = NppXml::intAttribute(childNode, "repeat", -1);
	if (val > -1)
		_columnEditParam._repeatNum = val;

	strVal = NppXml::attribute(childNode, "formatChoice");
	if (strVal)
	{
		using enum NumBase;
		if (std::strcmp(strVal, "hex") == 0)
			_columnEditParam._formatChoice = BASE_16;
		else if (std::strcmp(strVal, "hexuc") == 0)
			_columnEditParam._formatChoice = BASE_16_UPPERCASE;
		else if (std::strcmp(strVal, "oct") == 0)
			_columnEditParam._formatChoice = BASE_08;
		else if (std::strcmp(strVal, "bin") == 0)
			_columnEditParam._formatChoice = BASE_02;
		else // "dec"
			_columnEditParam._formatChoice = BASE_10;
	}

	strVal = NppXml::attribute(childNode, "leadingChoice");
	if (strVal)
	{
		using enum ColumnEditorParam::leadingChoice;
		if (std::strcmp(strVal, "zeros") == 0)
		{
			_columnEditParam._leadingChoice = zeroLeading;
		}
		else if (std::strcmp(strVal, "spaces") == 0)
		{
			_columnEditParam._leadingChoice = spaceLeading;
		}
		else // "none"
		{
			_columnEditParam._leadingChoice = noneLeading;
		}
	}
}

// Parameters.cpp:5556-5646 writeColumnEditorSettings — verbatim: erase the
// <ColumnEditor> root, rebuild it with the choice/text/number nodes (the
// reference's "Erase the Project Panel root" comment is a copy-paste relic
// and kept for traceability).
bool NppParameters::writeColumnEditorSettings()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element oldColumnEditorNode = NppXml::firstChildElement(nppRoot, "ColumnEditor");
	if (oldColumnEditorNode)
	{
		// Erase the Project Panel root
		NppXml::deleteChild(nppRoot, oldColumnEditorNode);
	}

	// Create the new ColumnEditor root
	NppXml::Element columnEditorRootNode = NppXml::createChildElement(nppRoot, "ColumnEditor");
	NppXml::setAttribute(columnEditorRootNode, "choice",
	                     _columnEditParam._mainChoice == activeNumeric ? "number" : "text");

	NppXml::Element textNode = NppXml::createChildElement(columnEditorRootNode, "text");
	NppXml::setAttribute(textNode, "content", wstring2string(_columnEditParam._insertedTextContent));

	NppXml::Element numberNode = NppXml::createChildElement(columnEditorRootNode, "number");
	NppXml::setAttribute(numberNode, "initial", _columnEditParam._initialNum);
	NppXml::setAttribute(numberNode, "increase", _columnEditParam._increaseNum);
	NppXml::setAttribute(numberNode, "repeat", _columnEditParam._repeatNum);

	std::string format;
	switch (_columnEditParam._formatChoice)
	{
		using enum NumBase;
		case BASE_10:				format = "dec"; break;
		case BASE_16:				format = "hex"; break;
		case BASE_08:				format = "oct"; break;
		case BASE_02:				format = "bin"; break;
		case BASE_16_UPPERCASE:		format = "hexuc"; break;
	}
	NppXml::setAttribute(numberNode, "formatChoice", format);

	std::string leading;
	switch (_columnEditParam._leadingChoice)
	{
		using enum ColumnEditorParam::leadingChoice;
		case noneLeading:			leading = "none"; break;
		case zeroLeading:			leading = "zeros"; break;
		case spaceLeading:			leading = "spaces"; break;
	}
	NppXml::setAttribute(numberNode, "leadingChoice", leading);

	return true;
}

// Parameters.cpp:3785-3830 feedFileBrowserParameters — verbatim (Phase 47).
// Loads config.xml's <FileBrowser> chapter: the "latestSelectedItem" attribute
// into _fileBrowserSelectedItemPath, then each <root foldername="..."> with its
// <expanded path="..."/> children. Each expanded path is kept only when it is
// prefixed (case-insensitively) by its own root, and duplicate lower-cased
// paths are dropped — both verbatim Windows behaviours.
// Parameters.cpp:1980-1986 — verbatim (Phase 48). The quit-tail
// saveProjectPanelsParams (Notepad_plus.cpp:1033/1038/1043) stores each live
// panel's workspace file path here; bounds-checked, null-rejecting.
void NppParameters::setWorkSpaceFilePath(int i, const wchar_t* wsFile)
{
	if (i < 0 || i > 2 || !wsFile)
		return;
	_workSpaceFilePaths[i] = wsFile;
}

// Parameters.cpp:3833-3853 — the <ProjectPanels> chapter loader (Phase 48).
// Each <ProjectPanel id="N" workSpaceFile="..."/> feeds _workSpaceFilePaths[N]
// when the attribute carries text; an empty attribute keeps the (empty) default.
void NppParameters::feedProjectPanelsParameters(const NppXml::Element& element)
{
	NppXml::Element projPanelRoot = NppXml::firstChildElement(element, "ProjectPanels");
	if (!projPanelRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(projPanelRoot, "ProjectPanel");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "ProjectPanel"))
	{
		const int index = NppXml::intAttribute(childNode, "id", 0);
		if (index >= 0 && index <= 2)
		{
			const char* filePath = NppXml::attribute(childNode, "workSpaceFile");
			if (filePath && filePath[0])
			{
				_workSpaceFilePaths[index] = string2wstring(filePath);
			}
		}
	}
}

void NppParameters::feedFileBrowserParameters(const NppXml::Element& element)
{
	NppXml::Element fileBrowserRoot = NppXml::firstChildElement(element, "FileBrowser");
	if (!fileBrowserRoot) return;

	const char* selectedItemPath = NppXml::attribute(fileBrowserRoot, "latestSelectedItem");
	if (selectedItemPath && selectedItemPath[0])
	{
		_fileBrowserSelectedItemPath = string2wstring(selectedItemPath);
	}

	for (NppXml::Element childNode = NppXml::firstChildElement(fileBrowserRoot, "root");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "root"))
	{
		const char* filePath = NppXml::attribute(childNode, "foldername");
		if (filePath && filePath[0])
		{
			std::wstring rootFolder = string2wstring(filePath);
			std::wstring lowerRoot = stringToLower(rootFolder);
			FileBrowserRootsInfo fileRootInfo(std::move(rootFolder));

			std::unordered_set<std::wstring> seenLower;
			for (NppXml::Element expNode = NppXml::firstChildElement(childNode, "expanded");
				expNode;
				expNode = NppXml::nextSiblingElement(expNode, "expanded"))
			{
				const char* pathAttr = NppXml::attribute(expNode, "path");
				if (!pathAttr || !pathAttr[0])
					continue;

				std::wstring expandedPath = string2wstring(pathAttr);
				std::wstring lowerExpanded = stringToLower(expandedPath);

				if (lowerExpanded.rfind(lowerRoot, 0) != 0)
					continue;

				auto [it, inserted] = seenLower.insert(std::move(lowerExpanded));
				if (!inserted)
					continue;

				fileRootInfo._expandedPaths.insert(std::move(expandedPath));
			}

			_fileBrowserRoots.push_back(fileRootInfo);
		}
	}
}

// Parameters.cpp:5679-5730 writeFileBrowserSettings — verbatim (Phase 47).
// Rebuilds the <FileBrowser> chapter from the panel's live roots + selected
// item + expanded path set. Each root gets only the expanded paths under it
// (case-insensitive prefix), sorted; the whole set is written even when empty
// (the chapter is created, just without children, mirroring the reference).
// Parameters.cpp:5648-5677 — the <ProjectPanels> chapter writer (Phase 48).
// Erase + recreate, then the three <ProjectPanel id="N" workSpaceFile="..."/>
// rows verbatim (empty path writes the empty attribute, like the reference).
bool NppParameters::writeProjectPanelsSettings()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element oldProjPanelRootNode = NppXml::firstChildElement(nppRoot, "ProjectPanels");
	if (oldProjPanelRootNode)
	{
		// Erase the Project Panel root
		NppXml::deleteChild(nppRoot, oldProjPanelRootNode);
	}

	// Create the Project Panel root
	NppXml::Element projPanelRootNode = NppXml::createChildElement(nppRoot, "ProjectPanels");

	// Add 3 Project Panel parameters
	for (int i = 0; i < 3; ++i)
	{
		NppXml::Element projPanelNode = NppXml::createChildElement(projPanelRootNode, "ProjectPanel");
		NppXml::setAttribute(projPanelNode, "id", i);
		NppXml::setAttribute(projPanelNode, "workSpaceFile", wstring2string(_workSpaceFilePaths[i]));
	}

	return true;
}

bool NppParameters::writeFileBrowserSettings(const std::vector<std::wstring>& rootPaths, const std::wstring& latestSelectedItemPath, const std::unordered_set<std::wstring>& expandedPaths)
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element oldFileBrowserRootNode = NppXml::firstChildElement(nppRoot, "FileBrowser");
	if (oldFileBrowserRootNode)
	{
		// Erase the file browser root
		NppXml::deleteChild(nppRoot, oldFileBrowserRootNode);
	}

	// Create the file browser root
	NppXml::Element fileBrowserRootNode = NppXml::createChildElement(nppRoot, "FileBrowser");

	if (!rootPaths.empty())
	{
		NppXml::setAttribute(fileBrowserRootNode, "latestSelectedItem", wstring2string(latestSelectedItemPath));

		// add roots
		for (const auto& rootPath : rootPaths)
		{
			NppXml::Element fbRootNode = NppXml::createChildElement(fileBrowserRootNode, "root");
			NppXml::setAttribute(fbRootNode, "foldername", wstring2string(rootPath));

			std::vector<std::wstring> sortedExpanded;
			for (const auto& ep : expandedPaths)
			{
				std::wstring lowerEp = stringToLower(ep);
				std::wstring lowerRoot = stringToLower(rootPath);
				if (lowerEp.rfind(lowerRoot, 0) == 0)
				{
					sortedExpanded.push_back(ep);
				}
			}
			std::sort(sortedExpanded.begin(), sortedExpanded.end());
			for (const auto& ep : sortedExpanded)
			{
				NppXml::Element expNode = NppXml::createChildElement(fbRootNode, "expanded");
				NppXml::setAttribute(expNode, "path", wstring2string(ep));
			}
		}
	}

	return true;
}

// ---------------------------------------------------------------------------
// Phase 24 — the session.xml chapter. Reference: Parameters.cpp:3199 (load
// + error box), :3416 (getSessionFromXmlTree), :4832 (writeSession). Node and
// attribute names/order are byte-identical with the Windows file, so a
// session.xml written here opens on Windows and vice versa.
// ---------------------------------------------------------------------------

// Parameters.cpp:4822 removeReadOnlyFlagFromFileAttributes — Tier-3: the
// Win32 FILE_ATTRIBUTE_READONLY toggle is the POSIX write bit.
static void nppRemoveReadOnlyFlagFromFileAttributes(const wchar_t* fileName)
{
	struct stat st{};
	if (::stat(wstring2string(fileName).c_str(), &st) == 0 && (st.st_mode & S_IWUSR) == 0)
		::chmod(wstring2string(fileName).c_str(), st.st_mode | S_IWUSR);
}

// Parameters.cpp:3184-3197 — verbatim (Phase 56). The empty/null form is what
// Notepad_plus::setWorkingDir sends for the dir_userDef policy, so the user's
// configured directory (its environment-expanded twin, which the page keeps in
// step on every keystroke) takes over; when that is not a directory the
// application directory is the last resort, exactly like Windows. doesDirectory-
// Exist → nppDoesDirectoryExist (NppFileStatus.h:107) and _nppPath → the port's
// NppAppDefaults seam (the bundle's Resources dir) per the file header.
void NppParameters::setWorkingDir(const wchar_t* newPath)
{
	if (newPath && newPath[0])
	{
		_currentDirectory = newPath;
	}
	else
	{
		if (nppDoesDirectoryExist(_nppGUI._defaultDirExp))
			_currentDirectory = _nppGUI._defaultDirExp;
		else
			_currentDirectory = nppAppDefaults()._nppPath;
	}
}

// Parameters.cpp:3199 — verbatim; the NativeLangSpeaker MB_OK box runs
// through the host seam (null host in headless runs = box skipped).
bool NppParameters::loadSession(Session& session, const wchar_t* sessionFileName, const bool bSuppressErrorMsg)
{
	NppXml::Document pXmlSessionDocument = new NppXml::NewDocument();
	bool loadOkay = NppXml::loadFile(pXmlSessionDocument, sessionFileName);
	if (loadOkay)
		loadOkay = getSessionFromXmlTree(pXmlSessionDocument, session, sessionFileName, true);

	if (!loadOkay && !bSuppressErrorMsg)
	{
		if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
			host->messageBoxOk(L"Session file is either corrupted or not valid.", L"Could not Load Session");
	}

	delete pXmlSessionDocument;
	return loadOkay;
}

// Parameters.cpp:3416 — the session tree walker. Tier-4 dropped: the UNC
// network-path whitelist branch (serverWhiteList.xml + NetworkPathWarningBox
// — macOS has no \\server\share namespace; detectNetworkPath is kept in the
// signature for call-site 1:1 and simply unused). The backupFilePath
// path-escape confinement keeps the reference's reconstructed outcome:
// the backup file always resolves to <userPath>/backup/<basename>
// (Tier-2: basename re-join replaces PathCanonicalize + the
// CompareStringOrdinal prefix test + PathFindFileName rebuild).
bool NppParameters::getSessionFromXmlTree(const NppXml::Document& pSessionDoc, Session& session,
                                          const std::wstring& /*sessionDocFileName*/, bool /*detectNetworkPath*/)
{
	if (!pSessionDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(pSessionDoc, "NotepadPlus");
	if (!root)
		return false;

	NppXml::Element sessionRoot = NppXml::firstChildElement(root, "Session");
	if (!sessionRoot)
		return false;

	const int index = NppXml::intAttribute(sessionRoot, "activeView", -1);
	if (index >= 0)
	{
		session._activeView = static_cast<size_t>(index);
	}

	static constexpr size_t nbView = 2;
	NppXml::Element viewRoots[nbView] {
		NppXml::firstChildElement(sessionRoot, "mainView"),
		NppXml::firstChildElement(sessionRoot, "subView")
	};

	for (size_t k = 0; k < nbView; ++k)
	{
		if (viewRoots[k])
		{
			const int index2 = NppXml::intAttribute(viewRoots[k], "activeIndex", -1);
			if (index2 >= 0)
			{
				if (k == 0)
					session._activeMainIndex = static_cast<size_t>(index2);
				else // k == 1
					session._activeSubIndex = static_cast<size_t>(index2);
			}

			for (NppXml::Element childNode = NppXml::firstChildElement(viewRoots[k], "File"), nextNode;
				childNode;
				childNode = nextNode)
			{
				// cache the possible next sibling before doing anything else (nodes can be removed further in the cycle...)
				nextNode = NppXml::nextSiblingElement(childNode, "File");

				const char* fileName = NppXml::attribute(childNode, "filename");
				if (fileName)
				{
					const std::wstring wstrFileName = string2wstring(fileName);

					Position position{
						._firstVisibleLine = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "firstVisibleLine", 0)),
						._startPos = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "startPos", 0)),
						._endPos = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "endPos", 0)),
						._xOffset = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "xOffset", 0)),
						._selMode = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "selMode", 0)),
						._scrollWidth = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "scrollWidth", 1)),
						._offset = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "offset", 0)),
						._wrapCount = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "wrapCount", 0))
					};

					MapPosition mapPosition{
						._firstVisibleDisplayLine = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapFirstVisibleDisplayLine", -1)),
						._firstVisibleDocLine = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapFirstVisibleDocLine", -1)),
						._lastVisibleDocLine = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapLastVisibleDocLine", -1)),
						._nbLine = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapNbLine", -1)),
						._higherPos = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapHigherPos", -1)),
						._width = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapWidth", -1)),
						._height = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapHeight", -1)),
						._wrapIndentMode = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapWrapIndentMode", -1)),
						._KByteInDoc = static_cast<intptr_t>(NppXml::int64Attribute(childNode, "mapKByteInDoc", MapPosition::getMaxPeekLenInKB())),
						._isWrap = getBoolAttribute(childNode, "mapIsWrap")
					};

					const char* langName = NppXml::attribute(childNode, "lang");
					const std::wstring wstrLangName = langName ? string2wstring(langName) : L"";

					const char* backupFilePath = NppXml::attribute(childNode, "backupFilePath");
					const std::wstring wstrBackupFilePath = backupFilePath ? string2wstring(backupFilePath) : L"";

					// Reference confinement (PathCanonicalize + backup-dir prefix
					// test + PathFindFileName rebuild, :3575-3617): any backup
					// path outside <userPath>\backup\ is rebuilt from its file
					// name. The port takes the basename directly — same result,
					// and safe against path traversal by construction.
					std::wstring normalizedBackupFilePath;
					if (!wstrBackupFilePath.empty())
					{
						const size_t sep = wstrBackupFilePath.find_last_of(L"/\\");
						const std::wstring baseName = sep != std::wstring::npos ? wstrBackupFilePath.substr(sep + 1) : wstrBackupFilePath;
						normalizedBackupFilePath = nppAppDefaults()._userPath;
						pathAppend(normalizedBackupFilePath, L"backup");
						normalizedBackupFilePath += L"/" + baseName;
					}

					// FILETIME low/high pair (NppFileTime keeps the same 100-ns
					// since-1601 value in one 64-bit field — the split is the
					// documented Tier-2 equivalence).
					NppFileTime fileModifiedTimestamp{};
					fileModifiedTimestamp._100nsSince1601 =
						static_cast<uint64_t>(NppXml::uint64Attribute(childNode, "originalFileLastModifTimestamp", 0)) |
						(static_cast<uint64_t>(NppXml::uint64Attribute(childNode, "originalFileLastModifTimestampHigh", 0)) << 32);

					const int encoding = NppXml::intAttribute(childNode, "encoding", -1);

					const bool isUserReadOnly = getBoolAttribute(childNode, "userReadOnly");
					const bool isPinned = getBoolAttribute(childNode, "tabPinned");
					const bool isUntitleTabRenamed = getBoolAttribute(childNode, "untitleTabRenamed");

					sessionFileInfo sfi(wstrFileName.c_str(), wstrLangName.c_str(), encoding,
						isUserReadOnly, isPinned, isUntitleTabRenamed,
						position, normalizedBackupFilePath.c_str(), fileModifiedTimestamp, mapPosition);

					sfi._individualTabColour = NppXml::intAttribute(childNode, "tabColourId", -1);
					sfi._isRTL = getBoolAttribute(childNode, "RTL");

					for (NppXml::Element markNode = NppXml::firstChildElement(childNode, "Mark");
						markNode;
						markNode = NppXml::nextSiblingElement(markNode, "Mark"))
					{
						const auto lineNumber = static_cast<intptr_t>(NppXml::int64Attribute(markNode, "line", -1));
						if (lineNumber > -1)
						{
							sfi._marks.push_back(static_cast<size_t>(lineNumber));
						}
					}

					for (NppXml::Element foldNode = NppXml::firstChildElement(childNode, "Fold");
						foldNode;
						foldNode = NppXml::nextSiblingElement(foldNode, "Fold"))
					{
						const auto lineNumber = static_cast<intptr_t>(NppXml::int64Attribute(foldNode, "line", -1));
						if (lineNumber > -1)
						{
							sfi._foldStates.push_back(static_cast<size_t>(lineNumber));
						}
					}
					if (k == 0)
						session._mainViewFiles.push_back(sfi);
					else // k == 1
						session._subViewFiles.push_back(sfi);
				}
			}
		}
	}

	// Node structure and naming corresponds to config.xml (reference comment).
	// Parsed for round-trip fidelity; opening the roots is the File Browser
	// panel (Phase 47).
	NppXml::Element fileBrowserRoot = NppXml::firstChildElement(sessionRoot, "FileBrowser");
	if (fileBrowserRoot)
	{
		const char* selectedItemPath = NppXml::attribute(fileBrowserRoot, "latestSelectedItem");
		if (selectedItemPath && selectedItemPath[0])
		{
			session._fileBrowserSelectedItem = string2wstring(selectedItemPath);
		}

		for (NppXml::Element childNode = NppXml::firstChildElement(fileBrowserRoot, "root"), nextNode;
			childNode;
			childNode = nextNode)
		{
			nextNode = NppXml::nextSiblingElement(childNode, "root");

			const char* fileName = NppXml::attribute(childNode, "foldername");
			if (fileName && fileName[0])
			{
				FileBrowserRootsInfo rootInfo(string2wstring(fileName));

				for (NppXml::Element expNode = NppXml::firstChildElement(childNode, "expanded");
					expNode;
					expNode = NppXml::nextSiblingElement(expNode, "expanded"))
				{
					const char* expPath = NppXml::attribute(expNode, "path");
					if (expPath && expPath[0])
						rootInfo._expandedPaths.insert(string2wstring(expPath));
				}
				session._fileBrowserRoots.push_back(rootInfo);
			}
		}
	}

	return true;
}

// Parameters.cpp:4832 — verbatim node/attribute order; the .inCaseOfCorruption.bak
// pre-overwrite copy keeps the Windows file name exactly. CopyFile → POSIX
// stream copy (Tier-2); GetLastErrorAsString → strerror(errno) (Tier-3,
// established Phase-20 mapping).
void NppParameters::writeSession(const Session& session, const wchar_t* fileName)
{
	const wchar_t* sessionPathName = fileName ? fileName : _sessionPath.c_str();

	//
	// Make sure session file is not read-only
	//
	nppRemoveReadOnlyFlagFromFileAttributes(sessionPathName);

	//
	// Backup session file before overriting it (reference comment, verbatim)
	//
	std::wstring backupPathName;
	bool doesBackupCopyExist = false;
	if (nppDoesFileExist(sessionPathName))
	{
		backupPathName = sessionPathName;
		backupPathName += SESSION_BACKUP_EXT;

		// Make sure backup file is not read-only, if it exists
		nppRemoveReadOnlyFlagFromFileAttributes(backupPathName.c_str());

		std::ifstream in;
		std::ofstream out;
		in.open(wstring2string(sessionPathName), std::ifstream::binary);
		out.open(wstring2string(backupPathName), std::ofstream::binary | std::ofstream::trunc);
		if (in.is_open() && out.is_open())
		{
			out << in.rdbuf();
			doesBackupCopyExist = out.good();
		}
		if (!doesBackupCopyExist && !isEndSessionCritical())
		{
			std::wstring errTitle = L"Session file backup error: ";
			errTitle += string2wstring(std::strerror(errno));
			if (NppNotepadPlusHost* host = FileManager::getInstance().getHost())
				host->messageBoxOk(errTitle.c_str(), sessionPathName);
		}
	}

	//
	// Prepare for writing
	//
	NppXml::Document pXmlSessionDoc = new NppXml::NewDocument();
	NppXml::createNewDeclaration(pXmlSessionDoc);
	NppXml::Element root = NppXml::createChildElement(pXmlSessionDoc, "NotepadPlus");

	if (root)
	{
		NppXml::Element sessionNode = NppXml::createChildElement(root, "Session");
		NppXml::setAttribute(sessionNode, "activeView", session._activeView);

		struct ViewElem {
			NppXml::Element viewNode;
			const std::vector<sessionFileInfo>* viewFiles = nullptr;
			size_t activeIndex = 0;
		};

		static constexpr int nbElem = 2;
		ViewElem viewElems[nbElem]{
			ViewElem{.viewNode = NppXml::createChildElement(sessionNode, "mainView"), .viewFiles = &session._mainViewFiles, .activeIndex = session._activeMainIndex},
			ViewElem{.viewNode = NppXml::createChildElement(sessionNode, "subView"), .viewFiles = &session._subViewFiles, .activeIndex = session._activeSubIndex}
		};

		for (size_t k = 0; k < nbElem ; ++k)
		{
			NppXml::setAttribute(viewElems[k].viewNode, "activeIndex", viewElems[k].activeIndex);
			const std::vector<sessionFileInfo>& viewSessionFiles = *(viewElems[k].viewFiles);

			for (const auto& vsFile : viewSessionFiles)
			{
				NppXml::Element fileNameNode = NppXml::createChildElement(viewElems[k].viewNode, "File");

				NppXml::setAttribute(fileNameNode, "firstVisibleLine", vsFile._firstVisibleLine);
				NppXml::setAttribute(fileNameNode, "xOffset", vsFile._xOffset);
				NppXml::setAttribute(fileNameNode, "scrollWidth", vsFile._scrollWidth);
				NppXml::setAttribute(fileNameNode, "startPos", vsFile._startPos);
				NppXml::setAttribute(fileNameNode, "endPos", vsFile._endPos);
				NppXml::setAttribute(fileNameNode, "selMode", vsFile._selMode);
				NppXml::setAttribute(fileNameNode, "offset", vsFile._offset);
				NppXml::setAttribute(fileNameNode, "wrapCount", vsFile._wrapCount);
				NppXml::setAttribute(fileNameNode, "lang", wstring2string(vsFile._langName));
				NppXml::setAttribute(fileNameNode, "encoding", vsFile._encoding);
				setBoolAttribute(fileNameNode, "userReadOnly", (vsFile._isUserReadOnly && !vsFile._isMonitoring));
				NppXml::setAttribute(fileNameNode, "filename", wstring2string(vsFile._fileName));
				NppXml::setAttribute(fileNameNode, "backupFilePath", wstring2string(vsFile._backupFilePath));
				NppXml::setAttribute(fileNameNode, "originalFileLastModifTimestamp", static_cast<unsigned int>(vsFile._originalFileLastModifTimestamp._100nsSince1601 & 0xFFFFFFFFu));
				NppXml::setAttribute(fileNameNode, "originalFileLastModifTimestampHigh", static_cast<unsigned int>(vsFile._originalFileLastModifTimestamp._100nsSince1601 >> 32));
				NppXml::setAttribute(fileNameNode, "tabColourId", vsFile._individualTabColour);
				setBoolAttribute(fileNameNode, "RTL", vsFile._isRTL);
				setBoolAttribute(fileNameNode, "tabPinned", vsFile._isPinned);

				// Save this info only when it's an untitled entry
				if (vsFile._isUntitledTabRenamed)
					NppXml::setAttribute(fileNameNode, "untitleTabRenamed", "yes");

				// docMap
				NppXml::setAttribute(fileNameNode, "mapFirstVisibleDisplayLine", vsFile._mapPos._firstVisibleDisplayLine);
				NppXml::setAttribute(fileNameNode, "mapFirstVisibleDocLine", vsFile._mapPos._firstVisibleDocLine);
				NppXml::setAttribute(fileNameNode, "mapLastVisibleDocLine", vsFile._mapPos._lastVisibleDocLine);
				NppXml::setAttribute(fileNameNode, "mapNbLine", vsFile._mapPos._nbLine);
				NppXml::setAttribute(fileNameNode, "mapHigherPos", vsFile._mapPos._higherPos);
				NppXml::setAttribute(fileNameNode, "mapWidth", vsFile._mapPos._width);
				NppXml::setAttribute(fileNameNode, "mapHeight", vsFile._mapPos._height);
				NppXml::setAttribute(fileNameNode, "mapKByteInDoc", vsFile._mapPos._KByteInDoc);
				NppXml::setAttribute(fileNameNode, "mapWrapIndentMode", vsFile._mapPos._wrapIndentMode);
				setBoolAttribute(fileNameNode, "mapIsWrap", vsFile._mapPos._isWrap);

				for (const auto& markLine : vsFile._marks)
				{
					NppXml::Element markNode = NppXml::createChildElement(fileNameNode, "Mark");
					NppXml::setAttribute(markNode, "line", markLine);
				}

				for (const auto& foldLine : vsFile._foldStates)
				{
					NppXml::Element foldNode = NppXml::createChildElement(fileNameNode, "Fold");
					NppXml::setAttribute(foldNode, "line", foldLine);
				}
			}
		}

		if (session._includeFileBrowser)
		{
			// Node structure and naming corresponds to config.xml
			NppXml::Element fileBrowserRootNode = NppXml::createChildElement(sessionNode, "FileBrowser");
			NppXml::setAttribute(fileBrowserRootNode, "latestSelectedItem", wstring2string(session._fileBrowserSelectedItem));
			for (const auto& fbRootInfo : session._fileBrowserRoots)
			{
				NppXml::Element fileNameNode = NppXml::createChildElement(fileBrowserRootNode, "root");
				NppXml::setAttribute(fileNameNode, "foldername", wstring2string(fbRootInfo._root));

				for (const auto& i : fbRootInfo._expandedPaths)
				{
					NppXml::Element expNode = NppXml::createChildElement(fileNameNode, "expanded");
					NppXml::setAttribute(expNode, "path", wstring2string(i));
				}
			}
		}
	}

	//
	// Write the session file
	//
	bool sessionSaveOK = NppXml::saveFile(pXmlSessionDoc, sessionPathName);

	//
	// Double checking: prevent written session file corrupted while writting
	//
	if (sessionSaveOK)
	{
		NppXml::Document pXmlSessionCheck = new NppXml::NewDocument();
		sessionSaveOK = NppXml::loadFile(pXmlSessionCheck, sessionPathName);
		if (sessionSaveOK)
		{
			Session sessionCheck;
			sessionSaveOK = getSessionFromXmlTree(pXmlSessionCheck, sessionCheck); // test only
		}
		delete pXmlSessionCheck;
	}
	else if (!isEndSessionCritical())
	{
		NppNotepadPlusHost* host = FileManager::getInstance().getHost();
		if (host)
			host->messageBoxOk(L"Error of saving session XML file", sessionPathName);
	}

	delete pXmlSessionDoc;

	//
	// If error after double checking, restore session backup file
	//
	if (!sessionSaveOK)
	{
		if (doesBackupCopyExist) // session backup file exists, restore it
		{
			if (!isEndSessionCritical())
			{
				NppNotepadPlusHost* host = FileManager::getInstance().getHost();
				if (host)
					host->messageBoxOk(L"Saving session error - restoring from the backup:", backupPathName.c_str());
			}

			// ReplaceFile(session.xml, bak, session.xml.fail2Load) — Tier-2:
			// two renames, same net effect (the failed file is kept aside).
			const std::string target = wstring2string(sessionPathName);
			const std::string fail2Load = target + ".fail2Load";
			::rename(target.c_str(), fail2Load.c_str());
			::rename(wstring2string(backupPathName).c_str(), target.c_str());
		}
	}
	/*
	 * Keep session backup file in case of corrupted session file
	 *
	else
	{
		if (backupPathName[0]) // session backup file not useful, delete it
		{
			::DeleteFile(backupPathName);
		}
	}
	*/
}

// ===========================================================================
// Phase 39 — the UserLangContainer / userDefineLang.xml chapter.
// ===========================================================================

// UserDefineDialog.cpp:57-63 — the globalMappper() singleton, verbatim.
GlobalMappers & globalMappper()
{
	// getting global object as reference to static ensures that only one
	// object is created even if called from different code units
	static GlobalMappers gm;
	return gm;
}

// Parameters.cpp:9580-9602 — UserLangContainer::startAtTheme, verbatim.
void UserLangContainer::startAtTheme()
{
	// don't reset to the theme colors if it's already been set
	if (!_isUnset)
		return;

	NppParameters& nppParams = NppParameters::getInstance();
	COLORREF fg = nppParams.getCurrentDefaultFgColor();
	COLORREF bg = nppParams.getCurrentDefaultBgColor();

	for (NppStyle& st : _styles)
	{
		st._bgColor = bg;
		st._fgColor = fg;

		// make BG "transparent" by default, to discourage changing background
		// accidentally; but keep the _bgColor set, so that if they do
		// un-transparent it, it starts at a reasonable default
		st._colorStyle = COLORSTYLE_FOREGROUND;
	}

	// now that it's started at theme values, not "unset" anymore
	_isUnset = false;
}

// Parameters.cpp:1568-1620 — the userDefineLang.xml chapter of load().
// Tier-3 mapping (PLATFORM_MAPPING): getFilesInFolder (FindFirstFile) ->
// nppGetMatchedFileNames (the ✅28 opendir/readdir enumerator, same flat
// non-recursive *.xml scan). The reference's isAllLoaded=false on a
// userDefineLang.xml load failure feeds the shared "some components failed
// to load" tail box — the port's load() has no isAllLoaded accumulator
// (the Phase-37 loadStylersXml precedent: the failed document simply stays
// null and the chapter is skipped).
void NppParameters::loadUserDefineLangs()
{
	// PORT SEAM (suite re-runnability): the reference loads the UDL chapter
	// exactly once per process (Parameters.cpp:1568 runs inside the single
	// load() call), so it never resets the containers, the file-state list
	// or the default document. The port's load() is re-runnable (the suite
	// redirects _userPath — the Phase-37/38 precedent), so the chapter
	// state is torn down here first: the container array empties, the
	// folder documents (owned by the state list, the default doc excluded)
	// are freed along with the list, and the default document is dropped
	// (the ~NppParameters pairs below stay consistent — they only ever see
	// the current generation).
	while (_nbUserLang > 0)
		_userLangArray[--_nbUserLang].reset();
	for (auto& uxfs : _pXmlUserLangsDoc)
	{
		if (uxfs._udlXmlDoc && uxfs._udlXmlDoc != _pXmlUserLangDoc._doc)
			delete uxfs._udlXmlDoc;
	}
	_pXmlUserLangsDoc.clear();
	if (_pXmlUserLangDoc._doc)
	{
		delete _pXmlUserLangDoc._doc;
		_pXmlUserLangDoc._doc = nullptr;
	}

	//-----------------------------------//
	// userDefineLang.xml : for per-user //
	//-----------------------------------//
	_userDefineLangsFolderPath = _userDefineLangPath = nppAppDefaults()._userPath;
	pathAppend(_userDefineLangPath, L"userDefineLang.xml");
	pathAppend(_userDefineLangsFolderPath, L"userDefineLangs");

	std::vector<std::wstring> udlFiles;
	{
		// getFilesInFolder(udlFiles, L"*.xml", _userDefineLangsFolderPath)
		std::wstring folder = _userDefineLangsFolderPath;
		folder += L'/';
		std::vector<std::wstring> patterns;
		patterns.push_back(L"*.xml");
		std::vector<SearchCandidate> candidates;
		nppGetMatchedFileNames(folder.c_str(), 0, patterns, candidates, false, false, nullptr);
		for (const auto& c : candidates)
			udlFiles.push_back(c._path);
	}

	_pXmlUserLangDoc._path = _userDefineLangPath;
	_pXmlUserLangDoc._doc = new NppXml::NewDocument();
	bool loadOkay = NppXml::loadFileUDL(_pXmlUserLangDoc._doc, _userDefineLangPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlUserLangDoc._doc;
		_pXmlUserLangDoc._doc = nullptr;
	}
	else
	{
		auto r = addUserDefineLangsFromXmlTree(_pXmlUserLangDoc._doc);
		if (r.second - r.first > 0)
		{
			_pXmlUserLangsDoc.emplace_back(_pXmlUserLangDoc._doc, _pXmlUserLangDoc._path, false, true, r);
		}
		else
		{
			delete _pXmlUserLangDoc._doc;
			_pXmlUserLangDoc._doc = nullptr;
		}
	}

	for (const auto& i : udlFiles)
	{
		NppXml::Document udlDoc = new NppXml::NewDocument();
		loadOkay = NppXml::loadFileUDL(udlDoc, i.c_str());
		if (!loadOkay)
		{
			delete udlDoc;
		}
		else
		{
			auto r = addUserDefineLangsFromXmlTree(udlDoc);
			if (r.second - r.first > 0)
			{
				_pXmlUserLangsDoc.emplace_back(udlDoc, i, false, false, r);
			}
			else
			{
				delete udlDoc;
			}
		}
	}
}

// Parameters.cpp:2896-2907 — verbatim.
std::pair<unsigned char, unsigned char> NppParameters::addUserDefineLangsFromXmlTree(NppXml::Document xmldoc)
{
	if (!xmldoc)
		return std::make_pair(static_cast<unsigned char>(0), static_cast<unsigned char>(0));

	NppXml::Element root = NppXml::firstChildElement(xmldoc, "NotepadPlus");
	if (!root)
		return std::make_pair(static_cast<unsigned char>(0), static_cast<unsigned char>(0));

	return feedUserLang(root);
}

// Parameters.cpp:4354-4413 — feedUserLang, verbatim (the try/catch rollback
// of a malformed entry included).
std::pair<unsigned char, unsigned char> NppParameters::feedUserLang(const NppXml::Element& element)
{
	const int iBegin = _nbUserLang;

	for (NppXml::Element childNode = NppXml::firstChildElement(element, "UserLang");
		childNode && (_nbUserLang < NB_MAX_USER_LANG);
		childNode = NppXml::nextSiblingElement(childNode, "UserLang"))
	{
		std::wstring name = string2wstring(NppXml::attribute(childNode, "name", ""));
		std::wstring ext = string2wstring(NppXml::attribute(childNode, "ext", ""));
		std::string udlVersion = NppXml::attribute(childNode, "udlVersion", "");

		if (name.empty())
		{
			// UserLang name is missing, just ignore this entry
			continue;
		}

		const bool isDarkModeTheme = getBoolAttribute(childNode, "darkModeTheme");

		try {
			_userLangArray[_nbUserLang] = std::make_unique<UserLangContainer>(name.c_str(), ext.c_str(), udlVersion.c_str(), isDarkModeTheme);

			++_nbUserLang;

			NppXml::Element settingsRoot = NppXml::firstChildElement(childNode, "Settings");
			if (!settingsRoot)
				throw std::runtime_error("NppParameters::feedUserLang : Settings node is missing");

			feedUserSettings(settingsRoot);

			NppXml::Element keywordListsRoot = NppXml::firstChildElement(childNode, "KeywordLists");
			if (!keywordListsRoot)
				throw std::runtime_error("NppParameters::feedUserLang : KeywordLists node is missing");

			feedUserKeywordList(keywordListsRoot);

			NppXml::Element stylesRoot = NppXml::firstChildElement(childNode, "Styles");
			if (!stylesRoot)
				throw std::runtime_error("NppParameters::feedUserLang : Styles node is missing");

			feedUserStyles(stylesRoot);

			// styles that were not read from xml file should get default values
			for (int i = 0 ; i < SCE_USER_STYLE_TOTAL_STYLES ; ++i)
			{
				const NppStyle* pStyle = _userLangArray[_nbUserLang - 1]->_styles.findByID(i);
				if (!pStyle)
					_userLangArray[_nbUserLang - 1]->_styles.addStyler(i, globalMappper().styleNameMapper[i]);
			}
			_userLangArray[_nbUserLang - 1]->_isUnset = false;

		}
		catch (const std::exception&)
		{
			_userLangArray[--_nbUserLang].reset();
		}
	}
	const int iEnd = _nbUserLang;

	return std::make_pair(static_cast<unsigned char>(iBegin), static_cast<unsigned char>(iEnd));
}

// Parameters.cpp:5143-5178 — feedUserSettings, verbatim (the pre-2.0
// "wordsN" Prefix fallback included).
void NppParameters::feedUserSettings(const NppXml::Element& settingsRoot)
{
	NppXml::Element globalSettingNode = NppXml::firstChildElement(settingsRoot, "Global");
	if (globalSettingNode)
	{
		_userLangArray[_nbUserLang - 1]->_isCaseIgnored = getBoolAttribute(globalSettingNode, "caseIgnored");
		_userLangArray[_nbUserLang - 1]->_allowFoldOfComments = getBoolAttribute(globalSettingNode, "allowFoldOfComments");

		_userLangArray[_nbUserLang - 1]->_forcePureLC = NppXml::intAttribute(globalSettingNode, "forcePureLC", 0);
		_userLangArray[_nbUserLang - 1]->_decimalSeparator = NppXml::intAttribute(globalSettingNode, "decimalSeparator", 0);

		_userLangArray[_nbUserLang - 1]->_foldCompact = getBoolAttribute(globalSettingNode, "foldCompact");
	}

	NppXml::Element prefixNode = NppXml::firstChildElement(settingsRoot, "Prefix");
	if (prefixNode)
	{
		const char* udlVersion = _userLangArray[_nbUserLang - 1]->getUdlVersion();
		if (std::strcmp(udlVersion, "2.1") == 0 || std::strcmp(udlVersion, "2.0") == 0)
		{
			for (int i = 0 ; i < SCE_USER_TOTAL_KEYWORD_GROUPS ; ++i)
			{
				_userLangArray[_nbUserLang - 1]->_isPrefix[i] = getBoolAttribute(prefixNode, globalMappper().keywordNameMapper[i + SCE_USER_KWLIST_KEYWORDS1].c_str());
			}
		}
		else	// support for old style (pre 2.0)
		{
			static constexpr const char names[SCE_USER_TOTAL_KEYWORD_GROUPS][7] = { "words1", "words2", "words3", "words4" };
			for (int i = 0 ; i < 4 ; ++i)
			{
				_userLangArray[_nbUserLang - 1]->_isPrefix[i] = getBoolAttribute(prefixNode, names[i]);
			}
		}
	}
}

// Parameters.cpp:5180-5258 — feedUserKeywordList, verbatim (the pre-2.0
// Delimiters/Comment migrations + the max_char too-long placeholder
// included).
void NppParameters::feedUserKeywordList(const NppXml::Element& element)
{
	const char* udlVersion = _userLangArray[_nbUserLang - 1]->getUdlVersion();

	for (NppXml::Element childNode = NppXml::firstChildElement(element, "Keywords");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Keywords"))
	{
		const char* keywordsName = NppXml::attribute(childNode, "name", "");
		NppXml::Node valueNode = NppXml::firstChild(childNode);
		if (valueNode)
		{
			const char* kwl = nullptr;
			if (!udlVersion[0] && std::strcmp(keywordsName, "Delimiters") == 0) // support for old style (pre 2.0)
			{
				std::string temp;
				kwl = NppXml::getValue(valueNode);

				temp += "00";  if (kwl[0] != '0') temp += kwl[0]; temp += " 01";
				temp += " 02"; if (kwl[3] != '0') temp += kwl[3];
				temp += " 03"; if (kwl[1] != '0') temp += kwl[1]; temp += " 04";
				temp += " 05"; if (kwl[4] != '0') temp += kwl[4];
				temp += " 06"; if (kwl[2] != '0') temp += kwl[2]; temp += " 07";
				temp += " 08"; if (kwl[5] != '0') temp += kwl[5];

				temp += " 09 10 11 12 13 14 15 16 17 18 19 20 21 22 23";
				_userLangArray[_nbUserLang - 1]->_keywordLists[SCE_USER_KWLIST_DELIMITERS] = temp;
			}
			else if (std::strcmp(keywordsName, "Comment") == 0)
			{
				kwl = NppXml::getValue(valueNode);
				std::string temp{" "};

				temp += kwl;
				size_t pos = 0;

				pos = temp.find(" 0");
				while (pos != std::string::npos)
				{
					temp.replace(pos, 2, " 00");
					pos = temp.find(" 0", pos + 1);
				}
				pos = temp.find(" 1");
				while (pos != std::string::npos)
				{
					temp.replace(pos, 2, " 03");
					pos = temp.find(" 1");
				}
				pos = temp.find(" 2");
				while (pos != std::string::npos)
				{
					temp.replace(pos, 2, " 04");
					pos = temp.find(" 2");
				}

				temp += " 01 02";
				if (temp[0] == ' ')
					temp.erase(0, 1);
				_userLangArray[_nbUserLang - 1]->_keywordLists[SCE_USER_KWLIST_COMMENTS] = temp;
			}
			else
			{
				kwl = NppXml::getValue(valueNode);
				if (globalMappper().keywordIdMapper.find(keywordsName) != globalMappper().keywordIdMapper.end())
				{
					int id = globalMappper().keywordIdMapper[keywordsName];
					if (std::strlen(kwl) < static_cast<size_t>(max_char))
					{
						_userLangArray[_nbUserLang - 1]->_keywordLists[id] = kwl;
					}
					else
					{
						_userLangArray[_nbUserLang - 1]->_keywordLists[id] = "imported string too long, needs to be < max_char(30720)";
					}
				}
			}
		}
	}
}

// Parameters.cpp:5260-5275 — feedUserStyles, verbatim (the L_USER<<16 tag
// rides the Phase-37 addStyler L_USER branch, whose names now resolve
// through globalMappper().styleNameMapper via nppGetUdlStyleName).
void NppParameters::feedUserStyles(const NppXml::Element& element)
{
	for (NppXml::Element childNode = NppXml::firstChildElement(element, "WordsStyle");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "WordsStyle"))
	{
		const std::string styleName = NppXml::attribute(childNode, "name", "");
		if (!styleName.empty())
		{
			if (globalMappper().styleIdMapper.find(styleName) != globalMappper().styleIdMapper.end())
			{
				int id = globalMappper().styleIdMapper[styleName];
				_userLangArray[_nbUserLang - 1]->_styles.addStyler((id | L_USER << 16), childNode);
			}
		}
	}
}

// Parameters.cpp:2020-2054 — getUserDefinedLangNameFromExt, verbatim.
// Tier note: NppDarkMode::isEnabled() is false until Phase 55, so the
// light-mode UDLs win the first pass and the "matched anyway" fallback
// still picks up dark-only UDLs (the reference's dark-mode mirror).
const wchar_t* NppParameters::getUserDefinedLangNameFromExt(const wchar_t* ext, const wchar_t* fullName) const
{
	if ((!ext) || (!ext[0]))
		return nullptr;

	std::vector<std::wstring> extVect;
	int iMatched = -1;
	for (int i = 0 ; i < _nbUserLang ; ++i)
	{
		extVect.clear();
		cutString(_userLangArray[i]->_ext.c_str(), extVect);

		// Force to use dark mode UDL in dark mode or to use light mode UDL
		// in light mode
		for (const auto& extStr : extVect)
		{
			if (_wcsicmp(extStr.c_str(), ext) == 0 || (std::wcschr(fullName, L'.') && _wcsicmp(extStr.c_str(), fullName) == 0))
			{
				// preserve ext matched UDL
				iMatched = i;

				// NppDarkMode::isEnabled() is false until Phase 55 — the
				// reference's two-clause condition collapses to the
				// light-mode branch.
				if (!_userLangArray[i]->_isDarkModeTheme)
					return _userLangArray[i]->_name.c_str();
			}
		}
	}

	// In case that we are in dark mode but no dark UDL or we are in light
	// mode but no light UDL. We use it anyway.
	if (iMatched >= 0)
	{
		return _userLangArray[iMatched]->_name.c_str();
	}

	return nullptr;
}

// Parameters.cpp:2069-2079 — getULCFromName, verbatim.
const UserLangContainer* NppParameters::getULCFromName(const wchar_t* userLangName) const
{
	for (int i = 0 ; i < _nbUserLang ; ++i)
	{
		if (userLangName == _userLangArray[i]->_name)
			return _userLangArray[i].get();
	}

	// qui doit etre jamais passer
	return nullptr;
}

// Parameters.cpp:5110-5127 — addUserLangToEnd, verbatim.
int NppParameters::addUserLangToEnd(const UserLangContainer* userLang, const wchar_t *newName)
{
	if (isExistingUserLangName(newName))
		return -1;
	unsigned char iBegin = _nbUserLang;
	_userLangArray[_nbUserLang] = std::make_unique<UserLangContainer>(*userLang);
	_userLangArray[_nbUserLang]->_name = newName;
	++_nbUserLang;
	unsigned char iEnd = _nbUserLang;

	_pXmlUserLangsDoc.emplace_back(nullptr, L"", true, true, std::pair(iBegin, iEnd));

	// imported UDL from xml file will be added into default udl, so we
	// should make default udl dirty
	setUdlXmlDirtyFromXmlDoc(_pXmlUserLangDoc._doc);

	return _nbUserLang-1;
}

// Parameters.cpp:5129-5142 — removeUserLang, verbatim.
void NppParameters::removeUserLang(size_t index)
{
	if (index >= static_cast<size_t>(_nbUserLang))
		return;
	_userLangArray[index].reset();

	for (size_t i = index; i < (static_cast<size_t>(_nbUserLang) - 1); ++i)
		_userLangArray[i] = std::move(_userLangArray[i + 1]);
	_userLangArray[_nbUserLang--].reset();

	removeIndexFromXmlUdls(index);
}

// Parameters.cpp:4416-4437 — importUDLFromFile, verbatim.
std::pair<unsigned char, unsigned char> NppParameters::importUDLFromFile(const std::wstring& sourceFile)
{
	NppXml::Document pXmlUserLangDoc = new NppXml::NewDocument();

	std::pair<unsigned char, unsigned char> addUdlResult(static_cast<unsigned char>(0), static_cast<unsigned char>(0));

	const bool loadOkay = NppXml::loadFileUDL(pXmlUserLangDoc, sourceFile.c_str());
	if (loadOkay)
	{
		addUdlResult = addUserDefineLangsFromXmlTree(pXmlUserLangDoc);
		unsigned char addedUdlNumber = addUdlResult.second - addUdlResult.first;

		if (addedUdlNumber)
		{
			_pXmlUserLangsDoc.emplace_back(nullptr, sourceFile, true, true, addUdlResult);

			// imported UDL from xml file will be added into default udl, so
			// we should make default udl dirty
			setUdlXmlDirtyFromXmlDoc(_pXmlUserLangDoc._doc);
		}
	}
	delete pXmlUserLangDoc;
	return addUdlResult;
}

// Parameters.cpp:4439-4455 — exportUDLToFile, verbatim.
bool NppParameters::exportUDLToFile(size_t langIndex2export, const std::wstring& fileName2save)
{
	if (langIndex2export >= static_cast<size_t>(NB_MAX_USER_LANG))
		return false;

	if (langIndex2export >= static_cast<size_t>(_nbUserLang))
		return false;

	NppXml::Document pNewXmlUserLangDoc = new NppXml::NewDocument();
	NppXml::createNewDeclaration(pNewXmlUserLangDoc);
	NppXml::Element newRoot2export = NppXml::createChildElement(pNewXmlUserLangDoc, "NotepadPlus");

	insertUserLang2Tree(newRoot2export, _userLangArray[langIndex2export].get());
	const bool result = NppXml::saveFileUDL(pNewXmlUserLangDoc, fileName2save.c_str());

	delete pNewXmlUserLangDoc;
	return result;
}

// Parameters.cpp:9053-9151 — insertUserLang2Tree, verbatim (the udlVersion
// "2.1" tag, the darkModeTheme="yes" attribute only when set, the
// colorStyle/fontStyle/fontSize STYLE_NOT_USED branches and the %.6lX
// colour hexes included).
void NppParameters::insertUserLang2Tree(NppXml::Element& node, const UserLangContainer* userLang)
{
	NppXml::Element rootElement = NppXml::createChildElement(node, "UserLang");

	static const std::string udlVersion = std::to_string(SCE_UDL_VERSION_MAJOR) + "." + std::to_string(SCE_UDL_VERSION_MINOR);

	NppXml::setAttribute(rootElement, "name", wstring2string(userLang->_name));
	NppXml::setAttribute(rootElement, "ext", wstring2string(userLang->_ext));
	if (userLang->_isDarkModeTheme) // set only if it's dark theme
		NppXml::setAttribute(rootElement, "darkModeTheme", "yes");
	NppXml::setAttribute(rootElement, "udlVersion", udlVersion);

	NppXml::Element settingsElement = NppXml::createChildElement(rootElement,"Settings");
	{
		NppXml::Element globalElement = NppXml::createChildElement(settingsElement, "Global");
		setBoolAttribute(globalElement, "caseIgnored", userLang->_isCaseIgnored);
		setBoolAttribute(globalElement, "allowFoldOfComments", userLang->_allowFoldOfComments);
		setBoolAttribute(globalElement, "foldCompact", userLang->_foldCompact);
		NppXml::setAttribute(globalElement, "forcePureLC", userLang->_forcePureLC);
		NppXml::setAttribute(globalElement, "decimalSeparator", userLang->_decimalSeparator);

		NppXml::Element prefixElement = NppXml::createChildElement(settingsElement, "Prefix");
		for (int i = 0 ; i < SCE_USER_TOTAL_KEYWORD_GROUPS ; ++i)
			setBoolAttribute(prefixElement, globalMappper().keywordNameMapper[i + SCE_USER_KWLIST_KEYWORDS1].c_str(), userLang->_isPrefix[i]);
	}

	NppXml::Element kwlElement = NppXml::createChildElement(rootElement, "KeywordLists");

	for (int i = 0 ; i < SCE_USER_KWLIST_TOTAL ; ++i)
	{
		NppXml::Element kwElement = NppXml::createChildElement(kwlElement, "Keywords");
		NppXml::setAttribute(kwElement, "name", globalMappper().keywordNameMapper[i]);
		NppXml::createChildText(kwElement, userLang->_keywordLists[i].c_str());
	}

	NppXml::Element styleRootElement = NppXml::createChildElement(rootElement, "Styles");

	for (const NppStyle & style2Write : userLang->_styles)
	{
		NppXml::Element styleElement = NppXml::createChildElement(styleRootElement, "WordsStyle");

		if (style2Write._styleID == -1)
			continue;

		NppXml::setAttribute(styleElement, "name", style2Write._styleDesc);
		static constexpr size_t bufSize = 7;
		//if (HIBYTE(HIWORD(style2Write._fgColor)) != 0xFF)
		{
			const DWORD rgbVal = RGBHEX(style2Write._fgColor);
			char fgStr[bufSize]{};
			std::snprintf(fgStr, bufSize, "%.6lX", rgbVal);
			NppXml::setAttribute(styleElement, "fgColor", fgStr);
		}

		//if (HIBYTE(HIWORD(style2Write._bgColor)) != 0xFF)
		{
			const DWORD rgbVal = RGBHEX(style2Write._bgColor);
			char bgStr[bufSize]{};
			std::snprintf(bgStr, bufSize, "%.6lX", rgbVal);
			NppXml::setAttribute(styleElement, "bgColor", bgStr);
		}

		if (style2Write._colorStyle != COLORSTYLE_ALL)
		{
			NppXml::setAttribute(styleElement, "colorStyle", style2Write._colorStyle);
		}
		else
		{
			NppXml::removeAttribute(styleElement, "colorStyle");
		}

		if (!style2Write._fontName.empty())
		{
			const std::string fontName = style2Write._fontName;
			NppXml::setAttribute(styleElement, "fontName", fontName);
		}

		if (style2Write._fontStyle == STYLE_NOT_USED)
		{
			NppXml::setAttribute(styleElement, "fontStyle", "0");
		}
		else
		{
			NppXml::setAttribute(styleElement, "fontStyle", style2Write._fontStyle);
		}

		if (style2Write._fontSize != STYLE_NOT_USED)
		{
			if (style2Write._fontSize == 0)
				NppXml::setAttribute(styleElement, "fontSize", "");
			else
				NppXml::setAttribute(styleElement, "fontSize", style2Write._fontSize);
		}

		NppXml::setAttribute(styleElement, "nesting", style2Write._nesting);
	}
}

// Parameters.cpp:4621-4677 — writeDefaultUDL, verbatim (::DeleteFileW ->
// ::unlink, the Phase-20 Tier-3 mapping).
void NppParameters::writeDefaultUDL()
{
	bool firstCleanDone = false;
	std::vector<std::pair<bool, bool>> deleteState; //vector< pair<toDel, isInDefaultSharedContainer> >
	for (const auto& udl : _pXmlUserLangsDoc)
	{
		if (!_pXmlUserLangDoc._doc)
		{
			_pXmlUserLangDoc._doc = new NppXml::NewDocument();
			NppXml::createNewDeclaration(_pXmlUserLangDoc._doc);
			NppXml::createChildElement(_pXmlUserLangDoc._doc, "NotepadPlus");
		}

		bool toDelete = (udl._indexRange.second - udl._indexRange.first) == 0;
		deleteState.emplace_back(toDelete, udl._isInDefaultSharedContainer);
		if ((!udl._udlXmlDoc || udl._udlXmlDoc == _pXmlUserLangDoc._doc) && udl._isDirty && !toDelete) // new created or/and imported UDL plus _pXmlUserLangDoc (if exist)
		{
			NppXml::Element root = NppXml::firstChildElement(_pXmlUserLangDoc._doc, "NotepadPlus");
			if (root && !firstCleanDone)
			{
				NppXml::deleteChild(_pXmlUserLangDoc._doc, root);
				NppXml::createChildElement(_pXmlUserLangDoc._doc, "NotepadPlus");
				firstCleanDone = true;
			}

			root = NppXml::firstChildElement(_pXmlUserLangDoc._doc, "NotepadPlus");

			for (int i = udl._indexRange.first; i < udl._indexRange.second; ++i)
			{
				insertUserLang2Tree(root, _userLangArray[i].get());
			}
		}
	}

	bool deleteAll = true;
	for (const auto& udlState : deleteState)
	{
		if (!udlState.first && udlState.second) // if not marked to be delete udl is (&&) in default shared container (ie. "userDefineLang.xml" file)
		{
			deleteAll = false; // let's keep "userDefineLang.xml" file
			break;
		}
	}

	if (firstCleanDone) // at least one udl is for saving, the udl to be deleted are ignored
	{
		static_cast<void>(NppXml::saveFileUDL(_pXmlUserLangDoc._doc, _userDefineLangPath.c_str()));
	}
	else if (deleteAll)
	{
		if (nppDoesFileExist(_userDefineLangPath.c_str()))
		{
			::unlink(wstring2string(_userDefineLangPath).c_str());
		}
	}
	// else nothing to change, do nothing
}

// Parameters.cpp:4679-4714 — writeNonDefaultUDL, verbatim.
void NppParameters::writeNonDefaultUDL()
{
	for (auto& udl : _pXmlUserLangsDoc)
	{
		if (udl._isDirty && udl._udlXmlDoc != nullptr && udl._udlXmlDoc != _pXmlUserLangDoc._doc)
		{
			if (udl._indexRange.second == udl._indexRange.first) // no more udl for this xmldoc container
			{
				// no need to save, delete file
				const std::wstring& docFilePath = udl._path;
				if (!docFilePath.empty() && nppDoesFileExist(docFilePath.c_str()))
				{
					::unlink(wstring2string(docFilePath).c_str());
				}
			}
			else
			{
				NppXml::Element root = NppXml::firstChildElement(udl._udlXmlDoc, "NotepadPlus");
				if (root)
				{
					NppXml::deleteChild(udl._udlXmlDoc, root);
				}

				NppXml::createChildElement(udl._udlXmlDoc, "NotepadPlus");

				root = NppXml::firstChildElement(udl._udlXmlDoc, "NotepadPlus");

				for (int i = udl._indexRange.first; i < udl._indexRange.second; ++i)
				{
					insertUserLang2Tree(root, _userLangArray[i].get());
				}
				static_cast<void>(NppXml::saveFileUDL(udl._udlXmlDoc, udl._path.c_str()));
			}
		}
	}
}

// Parameters.cpp:4716-4720 — verbatim. The reference calls this from
// writeGUIParams at exit; the port calls it on every structural mutation
// (create/save-as/rename/remove/import) and on the dialog's close — the
// Tier-2 immediate-persistence precedent (Phase 38 DarkMode).
void NppParameters::writeNeed2SaveUDL()
{
	writeDefaultUDL();
	writeNonDefaultUDL();
}

// Parameters.cpp:9206-9215 — verbatim.
void NppParameters::setUdlXmlDirtyFromIndex(size_t i)
{
	for (auto& uxfs : _pXmlUserLangsDoc)
	{
		if (i >= uxfs._indexRange.first && i < uxfs._indexRange.second)
		{
			uxfs._isDirty = true;
			return;
		}
	}
}

// Parameters.cpp:9237-9261 — removeIndexFromXmlUdls, verbatim (the
// index-range compaction of the comment table above the function).
void NppParameters::removeIndexFromXmlUdls(size_t i)
{
	bool isUpdateBegin = false;
	for (auto& uxfs : _pXmlUserLangsDoc)
	{
		// Find index
		if (!isUpdateBegin && (i >= uxfs._indexRange.first && i < uxfs._indexRange.second)) // found it
		{
			if (uxfs._indexRange.second > 0)
				uxfs._indexRange.second -= 1;
			uxfs._isDirty = true;

			isUpdateBegin = true;
		}

		// Update
		else if (isUpdateBegin)
		{
			if (uxfs._indexRange.first > 0)
				uxfs._indexRange.first -= 1;
			if (uxfs._indexRange.second > 0)
				uxfs._indexRange.second -= 1;
		}
	}
}

// Parameters.cpp:9263-9272 — verbatim.
void NppParameters::setUdlXmlDirtyFromXmlDoc(const NppXml::Document& xmlDoc)
{
	for (auto& uxfs : _pXmlUserLangsDoc)
	{
		if (xmlDoc == uxfs._udlXmlDoc)
		{
			uxfs._isDirty = true;
			return;
		}
	}
}

// The <GUIConfig name="UserDefineDlg" position="docked|undocked">show|hide
// </GUIConfig> targeted writer (the reference emits it inside the full
// writeGUIParams rebuild, Parameters.cpp:7761-7767 — the port's
// targeted-chapter pattern, the writeDarkModeConfig precedent). The
// reference recomputes the status in saveGUIParams (Notepad_plus.cpp:
// 989-991); the dispatcher updates _userDefineDlgStatus on every
// show/hide/dock/undock event and calls this writer + saveConfig_xml.
bool NppParameters::writeUserDefineDlgConfig()
{
	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "UserDefineDlg") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "UserDefineDlg");
	NppXml::setAttribute(GUIConfigElement, "position", (_nppGUI._userDefineDlgStatus & UDD_DOCKED) != 0 ? "docked" : "undocked");
	// The text node replaces the old one exactly like the reference's fresh
	// element (pugi set_value on a text child).
	if (NppXml::Node text = NppXml::firstChild(GUIConfigElement); text)
	{
		static_cast<void>(NppXml::deleteChild(GUIConfigElement, text));
	}
	NppXml::createChildText(GUIConfigElement, (_nppGUI._userDefineDlgStatus & UDD_SHOW) != 0 ? "show" : "hide");

	return true;
}

// ---------------------------------------------------------------------------
// Phase 44 — the shortcuts.xml chapter: the saved macros.
//
// Reference: Parameters.cpp:1676-1727 (the load() chapter), :2924-2935
// (getMacrosFromXmlTree), :4073-4094 (feedMacros), :4096-4176 (getActions),
// :4329-4351 (getShortcuts), :4738-4766 (insertMacro), :5018-5108
// (writeShortcuts), :6941-6948/:8196-8202 (the config.xml "shortcutsXmlHMAC"
// entry) and Parameters.h:2077 (generateXmlFromScratch).
//
// Tier mapping (docs/PLATFORM_MAPPING.md "Saved macros"):
//   • CopyFile(shortcuts.model.xml, shortcuts.xml, TRUE) -> copyModelFile
//     (Tier-2, the langs.xml precedent; bFailIfExists is moot because the
//     branch only runs when the destination does not exist)
//   • generateXmlFromScratch/writeFileContent (CreateFile+WriteFile) ->
//     NppCommon's writeFileContent (Tier-2)
//   • getMachineGUID (registry MachineGuid)  -> IOPlatformUUID (Tier-3)
//   • computeHMAC (BCrypt SHA256/HMAC)       -> CCHmac SHA256 (Tier-2)
//   • isAllLoaded = false on a failed load   -> Tier-4 drop: that flag drives
//     the startup "configuration file could not be loaded" report, which the
//     port has not ported (no caller); the document is released and the macro
//     list stays empty, which is the same functional outcome.
//   • <InternalCommands>/<UserDefinedCommands>/<PluginCommands>/<ScintillaKeys>
//     are NOT rewritten (see writeShortcuts).
// ---------------------------------------------------------------------------

// Parameters.cpp:648-649 — verbatim (the reference defines them at file scope
// too; the port keeps them next to the chapter that uses them).
#define SHORTCUTSXML_FILENAME L"shortcuts.xml"
#define SHORTCUTSXML_MODEL_FILENAME L"shortcuts.model.xml"

// Parameters.h:2077-2079 — generateXmlFromScratch, i.e. writeFileContent. The
// reference exposes it as a private static of NppParameters; the port calls the
// Common.cpp helper directly (it is the helper's only other use in this file).

// Parameters.cpp:1676-1727 — the shortcuts.xml chapter of load().
void NppParameters::loadShortcutsXml()
{
	// PORT SEAM (loadSessionXml/loadLangsXml pattern): the reference fills
	// _macros once per process; the suite re-runs this against redirected dirs,
	// so the chapter starts from empty accumulators.
	_macros.clear();
	_macroMenuItems = DynamicMenu();

	// The same seam for the Shortcut Editor's tables (Phase 45). The reference
	// builds them once, in the NppParameters singleton constructor
	// (Parameters.cpp:1180-1181 — "Load initial accelerator key definitions",
	// before load() ever reads the file), and load() only ever *replays* the
	// overrides onto them. Re-initialising here is what keeps a re-run of the
	// chapter from applying the overrides twice.
	_shortcuts.clear();
	_customizedShortcuts.clear();
	_userCommands.clear();
	_runMenuItems = DynamicMenu();
	_scintillaKeyCommands.clear();
	_scintillaModifiedKeyIndices.clear();
	initMenuKeys();
	initScintillaKeys();

	// The plugin half is deliberately NOT cleared here, and this is the one
	// accumulator in the chapter the port treats differently from a plain
	// "start from empty". The reference's load() touches neither _pluginCommands
	// nor _pluginCustomizedCmds (Parameters.cpp:1675-1729 reads the file and
	// replays the overrides onto the tables the constructor built): the rows are
	// the plugin host's registrations, appended by initMenu
	// (PluginsManager.cpp:596-600), and the XML chapter's only contact with them
	// is reloading a saved override onto an existing row, which
	// Notepad_plus::init does through reloadPluginCmds() after the plugins are
	// registered (Notepad_plus.cpp:763). Clearing them here therefore dropped a
	// loaded plugin's own ShortcutKey rows on every re-run of the chapter — the
	// row, the Shortcut Editor's Plugin tab and the accelerator entry with it,
	// so a plugin's own shortcut stopped working. Both vectors describe the same
	// registrations (the second holds indices into the first), so both are kept,
	// and the boot's reloadPluginCmds() stays the only place that fills the
	// second — exactly once per process, like the reference's.

	_shortcutsPath = nppAppDefaults()._userPath;
	pathAppend(_shortcutsPath, SHORTCUTSXML_FILENAME);

	if (!nppDoesFileExist(_shortcutsPath.c_str()))
	{
		std::wstring srcShortcutsPath(nppAppDefaults()._nppPath);
		pathAppend(srcShortcutsPath, SHORTCUTSXML_MODEL_FILENAME);
		if (nppDoesFileExist(srcShortcutsPath.c_str()))
			::copyModelFile(srcShortcutsPath, _shortcutsPath);
		else
			writeFileContent(_shortcutsPath.c_str(), SHORTCUT_XML_CONTENT);

		// Calculate the shortcuts.xml file HMAC to write it in config.xml for later integrity check (reference comment)
		std::string fileContent = getFileContent(_shortcutsPath.c_str());

		// Compute HMAC
		std::string machineGUID = getMachineGUID();
		_nppGUI._shortcutsOnDiskHmac = computeHMAC(machineGUID, fileContent);

		// For the HMAC of new copied or generated shortcuts.xml, store it in config.xml without any condition (reference comment)
		_nppGUI._shortcutsXmlHmacInConfig = _nppGUI._shortcutsOnDiskHmac;
	}
	else // shortcuts.xml already exists, keep tracking its HMAC for checking the integrity later (reference comment)
	{
		// Calculate the HMAC of shortcuts.xml on disk (reference comment)
		std::string fileContent = getFileContent(_shortcutsPath.c_str());

		// Compute HMAC
		std::string machineGUID = getMachineGUID();
		_nppGUI._shortcutsOnDiskHmac = computeHMAC(machineGUID, fileContent);
	}

	// PORT SEAM: release the previously loaded document (the suite re-runs the
	// chapter; the reference loads exactly once per process).
	delete _pXmlShortcutDoc;
	_pXmlShortcutDoc = nullptr;

	_pXmlShortcutDoc = new NppXml::NewDocument();
	bool loadOkay = NppXml::loadFileShortcut(_pXmlShortcutDoc, _shortcutsPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlShortcutDoc;
		_pXmlShortcutDoc = nullptr;
		// isAllLoaded = false; — Tier-4 (see the chapter header).
	}
	else
	{
		// Parameters.cpp:1722-1728 — verbatim order. The overrides are replayed
		// onto the tables initMenuKeys/initScintillaKeys just built, and only
		// the rows an override touched end up in the *_modified/_customized
		// index lists writeShortcuts replays.
		//
		// The reference's sibling getPluginCmdsFromXmlTree() is not here: it runs
		// from Notepad_plus::init through reloadPluginCmds() once the plugins
		// have registered their commands (Notepad_plus.cpp:763, Phase 59).
		getShortcutsFromXmlTree();
		getMacrosFromXmlTree();
		getUserCmdsFromXmlTree();

		// fill out _scintillaModifiedKeys :
		// those user-defined Scintilla keys will be used to remap the Scintilla Key Array (reference comment)
		getScintKeysFromXmlTree();
	}
}

// ---------------------------------------------------------------------------
// Phase 72 — the context-menu customization chapter: contextMenu.xml (the
// edit-zone popup) and tabContextMenu.xml (the tab popup).
//
// Windows sources: Parameters.cpp:651-652 (the two file names), :1731-1768
// (the two chapters of load()), :3027-3080 (getCmdIdFromMenuEntryItemName),
// :3082-3105 (getPluginCmdIdFromMenuEntryItemName), :3107-3180
// (getContextMenuFromXmlTree). The shipped file's text is
// NppConstants.h:470-550 (CONTEXTMENU_XML_CONTENT); its reading is
// NppXml.h:59 (loadFileContextMenu); what the two lists drive is
// Notepad_plus.cpp:709-758 (the boot), NppNotification.cpp:1109-1167 (the tab
// popup) and NppBigSwitch.cpp:2174-2215 (the edit-zone popup).
// ---------------------------------------------------------------------------

// Parameters.cpp:651-652 — verbatim. The model file is what an installer ships
// beside the executable; the port's install directory is the bundle's
// Resources folder (NppAppDefaults' _nppPath, Phase 35), and the shipped bundle
// carries no contextMenu.model.xml, so the generate-from-scratch branch is the
// one that runs — exactly as on a Windows install that ships without the model.
#define CONTEXTMENUXML_FILENAME L"contextMenu.xml"
#define CONTEXTMENUXML_MODEL_FILENAME L"contextMenu.model.xml"

void NppParameters::loadContextMenuXmls()
{
	//--------------------------------//
	// contextMenu.xml : for per-user //
	//--------------------------------//
	// Parameters.cpp:1734-1746 — the path, then the bootstrap: a model file
	// beside the executable is copied, otherwise the shipped default is
	// written from CONTEXTMENU_XML_CONTENT. The file is created here and never
	// rewritten by the program: the user edits it (Settings ▸ Editing Context
	// Menu… opens it) and restarts — the warning box IDM_SETTING_EDITCONTEXTMENU
	// shows says exactly that (NppCommands.cpp:3529-3532).
	_contextMenuPath = nppAppDefaults()._userPath;
	pathAppend(_contextMenuPath, CONTEXTMENUXML_FILENAME);

	if (!nppDoesFileExist(_contextMenuPath.c_str()))
	{
		std::wstring srcContextMenuPath(nppAppDefaults()._nppPath);
		pathAppend(srcContextMenuPath, CONTEXTMENUXML_MODEL_FILENAME);

		if (nppDoesFileExist(srcContextMenuPath.c_str()))
			::copyModelFile(srcContextMenuPath, _contextMenuPath);
		else
			writeFileContent(_contextMenuPath.c_str(), CONTEXTMENU_XML_CONTENT);
	}

	// PORT SEAM: release the previously loaded document (the suite re-runs the
	// chapter; the reference loads exactly once per process).
	delete _pXmlContextMenuDoc;
	_pXmlContextMenuDoc = nullptr;

	_pXmlContextMenuDoc = new NppXml::NewDocument();
	bool loadOkay = NppXml::loadFileContextMenu(_pXmlContextMenuDoc, _contextMenuPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlContextMenuDoc;
		_pXmlContextMenuDoc = nullptr;
		// isAllLoaded = false; — Tier-4 (the flag feeds the reference's startup
		// "some configuration file could not be read" report, which this port
		// never shows; see the shortcuts.xml chapter's note).
	}

	//---------------------------------------------//
	// tabContextMenu.xml : for per-user, optional //
	//---------------------------------------------//
	// Parameters.cpp:1758-1768 — and it really is optional: there is no model
	// file and no generation, and a load failure leaves the document null,
	// which is what makes the tab popup fall back to its built-in list.
	_tabContextMenuPath = nppAppDefaults()._userPath;
	pathAppend(_tabContextMenuPath, L"tabContextMenu.xml");

	delete _pXmlTabContextMenuDoc;
	_pXmlTabContextMenuDoc = nullptr;

	_pXmlTabContextMenuDoc = new NppXml::NewDocument();
	loadOkay = NppXml::loadFileContextMenu(_pXmlTabContextMenuDoc, _tabContextMenuPath.c_str());
	if (!loadOkay)
	{
		delete _pXmlTabContextMenuDoc;
		_pXmlTabContextMenuDoc = nullptr;
	}
}

// Parameters.cpp:3027-3080 — the name walker, verbatim apart from the handle
// (NppMenuTree.h). The walk is the reference's own, quirks included: the
// top-level title is compared case-insensitively after purgeMenuItemString, the
// descent is a manual stack (`parentMenuPos`) that dives into the first popup
// position it meets, and the loop's exit is the `(currMenu == topMenu) &&
// (currMenuPos >= maxTopMenuPos)` test. The comparison is done on the purged
// titles, and the id comes from GetMenuItemID of the matching position.
int NppParameters::getCmdIdFromMenuEntryItemName(const NppMenuNode& mainMenu, const std::wstring& menuEntryName, const std::wstring& menuItemName)
{
	const int nbMenuEntry = mainMenu.itemCount();
	for (int i = 0; i < nbMenuEntry; ++i)
	{
		if (_wcsicmp(menuEntryName.c_str(), purgeMenuItemString(mainMenu.itemString(i).c_str()).c_str()) == 0)
		{
			// The reference's stack holds the menu it came FROM, plus the
			// position it was at — so the pop below hands `currMenu` back to the
			// parent and the walk continues with the row after the folder. The
			// handles are borrowed (the menus own them), and so are the port's
			// nodes: `subMenu()` hands back an owning pointer per call, so every
			// node the walk borrows goes into `pool` and lives as long as the
			// walk does — which is the lifetime the real menus give the
			// reference's handles (Tier-2, NppMenuTree.h).
			std::vector<std::pair<const NppMenuNode*, int>> parentMenuPos;
			std::vector<std::unique_ptr<NppMenuNode>> pool;
			std::unique_ptr<NppMenuNode> topMenu = mainMenu.subMenu(i);
			if (!topMenu)
				continue;
			const int maxTopMenuPos = topMenu->itemCount();
			const NppMenuNode* currMenu = topMenu.get();
			int currMaxMenuPos = maxTopMenuPos;

			int currMenuPos = 0;
			bool notFound = false;

			do {
				if (std::unique_ptr<NppMenuNode> sub = currMenu->subMenu(currMenuPos))
				{
					//  Go into sub menu
					parentMenuPos.emplace_back(currMenu, currMenuPos);
					currMenu = sub.get();
					pool.push_back(std::move(sub));
					currMenuPos = 0;
					currMaxMenuPos = currMenu->itemCount();
				}
				else
				{
					//  Check current menu position.
					if (_wcsicmp(menuItemName.c_str(), purgeMenuItemString(currMenu->itemString(currMenuPos).c_str()).c_str()) == 0)
					{
						return currMenu->itemId(currMenuPos);
					}

					if ((currMenuPos >= currMaxMenuPos) && (parentMenuPos.size() > 0))
					{
						currMenu = parentMenuPos.back().first;
						currMenuPos = parentMenuPos.back().second;
						parentMenuPos.pop_back();
						currMaxMenuPos = currMenu->itemCount();
					}

					if ((currMenu == topMenu.get()) && (currMenuPos >= maxTopMenuPos))
					{
						notFound = true;
					}
					else
					{
						++currMenuPos;
					}
				}
			} while (!notFound);
		}
	}
	return -1;
}

// Parameters.cpp:3082-3105 — the Plugins popup's one-level twin, verbatim apart
// from the handle. The reference does not guard the missing sub-menu here
// (GetMenuItemCount(NULL) is 0 on Windows); the port's null sub-menu is skipped,
// which is the same net behaviour.
int NppParameters::getPluginCmdIdFromMenuEntryItemName(const NppMenuNode& pluginsMenu, const std::wstring& pluginName, const std::wstring& pluginCmdName)
{
	const int nbPlugins = pluginsMenu.itemCount();
	for (int i = 0; i < nbPlugins; ++i)
	{
		if (_wcsicmp(pluginName.c_str(), purgeMenuItemString(pluginsMenu.itemString(i).c_str()).c_str()) == 0)
		{
			std::unique_ptr<NppMenuNode> pluginMenu = pluginsMenu.subMenu(i);
			if (!pluginMenu)
				continue;
			const int nbPluginCmd = pluginMenu->itemCount();
			for (int j = 0; j < nbPluginCmd; ++j)
			{
				if (_wcsicmp(pluginCmdName.c_str(), purgeMenuItemString(pluginMenu->itemString(j).c_str()).c_str()) == 0)
				{
					return pluginMenu->itemId(j);
				}
			}
		}
	}
	return -1;
}

// Parameters.cpp:3107-3180 — the file → item-list resolver, verbatim. The two
// ternaries at the top are the whole "same code for both files" trick: the
// document, the section name and the destination vector all come from `isEditCM`.
// An item resolves in exactly one of three ways, tried in this order: `id`, then
// the `MenuEntryName`/`MenuItemName` pair, then the `PluginEntryName`/
// `PluginCommandItemName` pair — and an item that resolves neither way is
// skipped silently (a wrong name costs the user one menu row and nothing else,
// which is why the shipped file's comments insist on the English names).
// `FolderName`/`TranslateID`/`ItemNameAs` are read for every item, including the
// ones that are dropped.
bool NppParameters::getContextMenuFromXmlTree(const NppMenuNode& mainMenu, const NppMenuNode* pluginsMenu, bool isEditCM)
{
	NppXml::Document pXmlContextMenuDoc = isEditCM ? _pXmlContextMenuDoc : _pXmlTabContextMenuDoc;
	const std::string cmName = isEditCM ? "ScintillaContextMenu" : "TabContextMenu";

	if (!pXmlContextMenuDoc)
		return false;
	NppXml::Element root = NppXml::firstChildElement(pXmlContextMenuDoc, "NotepadPlus");
	if (!root)
		return false;

	NativeLangSpeaker* pNativeSpeaker = NppParameters::getInstance().getNativeLangSpeaker();

	NppXml::Element contextMenuRoot = NppXml::firstChildElement(root, cmName.c_str());
	if (contextMenuRoot)
	{
		std::vector<MenuItemUnit>& contextMenuItems = isEditCM ? _contextMenuItems : _tabContextMenuItems;

		for (NppXml::Element childNode = NppXml::firstChildElement(contextMenuRoot, "Item");
			childNode;
			childNode = NppXml::nextSiblingElement(childNode, "Item"))
		{
			// The attribute reads keep the reference's presence/absence split:
			// TranslateID is consulted when the attribute is *there*, even when
			// empty. pugi::as_wide is the port's char2wchar(..., SC_CP_UTF8).
			const char* folderNameDefaultA = NppXml::attribute(childNode, "FolderName");
			const char* folderNameTranslateID_A = NppXml::attribute(childNode, "TranslateID");
			const char* displayAsA = NppXml::attribute(childNode, "ItemNameAs");

			std::wstring folderName = folderNameDefaultA ? pugi::as_wide(folderNameDefaultA) : std::wstring();
			std::wstring displayAs = displayAsA ? pugi::as_wide(displayAsA) : std::wstring();

			if (folderNameTranslateID_A)
			{
				folderName = pNativeSpeaker->getLocalizedStrFromID(folderNameTranslateID_A, folderName);
			}

			const int id = NppXml::intAttribute(childNode, "id", -1);
			if (id >= 0)
			{
				contextMenuItems.emplace_back(id, displayAs, folderName);
			}
			else
			{
				const char* menuEntryNameA = NppXml::attribute(childNode, "MenuEntryName");
				const char* menuItemNameA = NppXml::attribute(childNode, "MenuItemName");

				std::wstring menuEntryName = menuEntryNameA ? pugi::as_wide(menuEntryNameA) : std::wstring();
				std::wstring menuItemName = menuItemNameA ? pugi::as_wide(menuItemNameA) : std::wstring();

				if (!menuEntryName.empty() && !menuItemName.empty())
				{
					int cmd = getCmdIdFromMenuEntryItemName(mainMenu, menuEntryName, menuItemName);
					if (cmd != -1)
						contextMenuItems.emplace_back(cmd, displayAs, folderName);
				}
				else
				{
					const char* pluginNameA = NppXml::attribute(childNode, "PluginEntryName");
					const char* pluginCmdNameA = NppXml::attribute(childNode, "PluginCommandItemName");

					std::wstring pluginName = pluginNameA ? pugi::as_wide(pluginNameA) : std::wstring();
					std::wstring pluginCmdName = pluginCmdNameA ? pugi::as_wide(pluginCmdNameA) : std::wstring();

					// if plugin menu exists, also the value of PluginEntryName and PluginCommandItemName are valid (reference comment)
					if (pluginsMenu && !pluginName.empty() && !pluginCmdName.empty())
					{
						const int pluginCmdId = getPluginCmdIdFromMenuEntryItemName(*pluginsMenu, pluginName, pluginCmdName);
						if (pluginCmdId != -1)
							contextMenuItems.emplace_back(pluginCmdId, displayAs, folderName);
					}
				}
			}
		}
	}
	return true;
}


// Parameters.cpp:2924-2935 — verbatim.
bool NppParameters::getMacrosFromXmlTree()
{
	if (!_pXmlShortcutDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
		return false;

	feedMacros(root);
	return true;
}

// Parameters.cpp:4073-4094 — verbatim. The id of the i-th macro is ID_MACRO + i
// (NppDynamicCommandIds.h), which is the number its Macro menu item carries and
// the number command() maps back through getMacroList() (NppCommands.cpp:4385-
// 4392).
void NppParameters::feedMacros(const NppXml::Element& element)
{
	NppXml::Element macrosRoot = NppXml::firstChildElement(element, "Macros");
	if (!macrosRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(macrosRoot, "Macro");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Macro"))
	{
		Shortcut sc;
		std::string fdnm;
		if (getShortcuts(childNode, sc, &fdnm))
		{
			Macro macro;
			getActions(childNode, macro);
			const auto cmdID = ID_MACRO + static_cast<int>(_macros.size());
			_macros.emplace_back(sc, macro, cmdID);
			_macroMenuItems.emplace_back(cmdID, string2wstring(sc.getName()), string2wstring(fdnm));
		}
	}
}

// Parameters.cpp:4096-4176 — verbatim, including the whole EOL normalizer: the
// same fold the live recorder performs (NppMacro.cpp's recordMacroRecord),
// applied to macros saved by an older Notepad++ where a Return arrived as a CR
// step followed by an LF step.
void NppParameters::getActions(const NppXml::Element& element, Macro& macro)
{
	for (NppXml::Element childNode = NppXml::firstChildElement(element, "Action");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Action") )
	{
		const int type = NppXml::intAttribute(childNode, "type", 4);
		if (type > 3)
			continue;

		const int msg = NppXml::intAttribute(childNode, "message", 0);
		const int wParam = NppXml::intAttribute(childNode, "wParam", 0);
		const int lParam = NppXml::intAttribute(childNode, "lParam", 0);

		const char* sParam = NppXml::attribute(childNode, "sParam", "");

		// Normalize end-of-line (EOL) characters for macro steps to address issues with old saved macros
		// potentially having inconsistent EOL formats due to TinyXML1 and the native API.
		//
		// The logic replaces macro steps that use SCI_REPLACESEL with a single EOL with step using SCI_NEWLINE.
		// Special handling is implemented for previous step that used CR (carriage return) EOL.
		// If the current step has CRLF or LF, the previous step with CR is removed
		// to avoid generating consecutive double newlines. (reference comments)

		const bool isPrevMacroCR =
			!macro.empty()
			&& macro.back()._message == SCI_REPLACESEL
			&& macro.back()._sParameter == "\r";

		const bool isCR = std::strcmp(sParam, "\r") == 0;

		if (msg == SCI_REPLACESEL
			&& sParam[0] != '\0'
			&& (isCR
				|| std::strcmp(sParam, "\r\n") == 0
				|| std::strcmp(sParam, "\n") == 0))
		{
			if (isPrevMacroCR)
			{
				if (isCR)
				{
					macro.back() = recordedMacroStep(SCI_NEWLINE, 0, 0, nullptr, 0);
				}
				else
				{
					// Remove the last macro step to prevent double newlines. (reference comment)
					macro.pop_back();
				}
			}

			if (isCR)
			{
				// Insert the original macro step with SCI_REPLACESEL and CR for later checking.
				// See check for `isPrevMacroCR`. (reference comments)
				macro.emplace_back(msg, wParam, lParam, sParam, type);
			}
			else
			{
				macro.emplace_back(SCI_NEWLINE, 0, 0, nullptr, 0);
			}
		}
		else
		{
			if (isPrevMacroCR)
			{
				macro.back() = recordedMacroStep(SCI_NEWLINE, 0, 0, nullptr, 0);
			}

			macro.emplace_back(msg, wParam, lParam, sParam, type);
		}
	}

	// Ensure the last macro step is correctly recorded as SCI_NEWLINE if it had an original CR. (reference comment)
	if (!macro.empty()
		&& macro.back()._message == SCI_REPLACESEL
		&& macro.back()._sParameter == "\r")
	{
		macro.back() = recordedMacroStep(SCI_NEWLINE, 0, 0, nullptr, 0);
	}
}

// Parameters.cpp:4329-4351 — verbatim. A <Macro> without a Key attribute is not
// a shortcut at all, so the whole entry is skipped by feedMacros (the reference's
// `return false`), and a Key of 0 ("None") is a valid entry with no accelerator.
bool NppParameters::getShortcuts(const NppXml::Element& element, Shortcut& sc, std::string* folderName)
{
	assert(element && "Element in NppParameters::getShortcuts is null node.");

	const char* name = NppXml::attribute(element, "name", "");

	const bool isCtrl = getBoolAttribute(element, "Ctrl");
	const bool isAlt = getBoolAttribute(element, "Alt");
	const bool isShift = getBoolAttribute(element, "Shift");

	const int key = NppXml::intAttribute(element, "Key", -1);
	if (key == -1)
		return false;


	if (folderName)
	{
		*folderName = NppXml::attribute(element, "FolderName", "");
	}

	sc = Shortcut(name, isCtrl, isAlt, isShift, static_cast<unsigned char>(key));
	return true;
}

// Parameters.cpp:4738-4766 — verbatim. The attributes are written in the
// reference's order, and the step is written through its own members, so the
// file a Windows build reads is the same file (recordedMacroStep's member order
// is the format; see NppMacro.h).
void NppParameters::insertMacro(NppXml::Element& macrosRoot, const MacroShortcut& macro, const std::string& folderName)
{
	const KeyCombo& key = macro.getKeyCombo();
	NppXml::Element macroRoot = NppXml::createChildElement(macrosRoot, "Macro");

	NppXml::setAttribute(macroRoot, "name", macro.getMenuName());
	setBoolAttribute(macroRoot, "Ctrl", key._isCtrl);
	setBoolAttribute(macroRoot, "Alt", key._isAlt);
	setBoolAttribute(macroRoot, "Shift", key._isShift);
	NppXml::setAttribute(macroRoot, "Key", key._key);
	if (!folderName.empty())
	{
		NppXml::setAttribute(macroRoot, "FolderName", folderName);
	}

	for (size_t i = 0, len = macro._macro.size(); i < len; ++i)
	{
		const recordedMacroStep& action = macro._macro[i];
		NppXml::Element actionNode = NppXml::createChildElement(macroRoot, "Action");

		NppXml::setAttribute(actionNode, "type", action._macroType);
		NppXml::setAttribute(actionNode, "message", action._message);
		NppXml::setAttribute(actionNode, "wParam", action._wParameter);
		NppXml::setAttribute(actionNode, "lParam", action._lParameter);
		NppXml::setAttribute(actionNode, "sParam", action._sParameter);
	}
}

// Parameters.cpp:5018-5107 — the write side, verbatim since Phase 45: the file's
// five sections are each deleted and re-created from the model, in the
// reference's order (InternalCommands, Macros, UserDefinedCommands,
// PluginCommands, ScintillaKeys), and an empty model still leaves the (empty)
// element behind. Reading all five is what makes that safe (see the chapter
// header): everything the file had and the port understands is in the model, so
// the rebuild reproduces it. <PluginCommands> is the one section whose model
// list is still always empty — the plugin loader (Phase 59+) owns it — so a
// Windows-authored entry there is dropped on save, exactly as on a Windows
// install where the plugin that owns it is not loaded.
//
// The HMAC recalculation tail is verbatim, and it is why the quit tail calls
// this before the config writers (NppBigSwitch.cpp:3023-3026: "it should be
// done before saveGUIParams for recalculeting its HMAC to save in config.xml").
void NppParameters::writeShortcuts()
{
	if (!_isAnyShortcutModified) return;

	if (!_pXmlShortcutDoc)
	{
		//do the treatment (reference comment)
		_pXmlShortcutDoc = new NppXml::NewDocument();
		NppXml::createNewDeclaration(_pXmlShortcutDoc);
	}

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
	{
		root = NppXml::createChildElement(_pXmlShortcutDoc, "NotepadPlus");
	}

	NppXml::Element cmdRoot = NppXml::firstChildElement(root, "InternalCommands");
	if (cmdRoot)
		NppXml::deleteChild(root, cmdRoot);

	cmdRoot = NppXml::createChildElement(root, "InternalCommands");

	for (size_t i = 0, len = _customizedShortcuts.size(); i < len ; ++i)
	{
		size_t index = _customizedShortcuts[i];
		CommandShortcut csc = _shortcuts[index];
		insertCmd(cmdRoot, csc);
	}

	NppXml::Element macrosRoot = NppXml::firstChildElement(root, "Macros");
	if (macrosRoot)
		NppXml::deleteChild(root, macrosRoot);

	macrosRoot = NppXml::createChildElement(root, "Macros");

	for (size_t i = 0, len = _macros.size(); i < len ; ++i)
	{
		insertMacro(macrosRoot, _macros[i], wstring2string(_macroMenuItems.getItemFromIndex(i)._parentFolderName));
	}

	NppXml::Element userCmdRoot = NppXml::firstChildElement(root, "UserDefinedCommands");
	if (userCmdRoot)
		NppXml::deleteChild(root, userCmdRoot);

	userCmdRoot = NppXml::createChildElement(root, "UserDefinedCommands");

	for (size_t i = 0, len = _userCommands.size(); i < len ; ++i)
	{
		insertUserCmd(userCmdRoot, _userCommands[i], wstring2string(_runMenuItems.getItemFromIndex(i)._parentFolderName));
	}

	NppXml::Element pluginCmdRoot = NppXml::firstChildElement(root, "PluginCommands");
	if (pluginCmdRoot)
		NppXml::deleteChild(root, pluginCmdRoot);

	pluginCmdRoot = NppXml::createChildElement(root, "PluginCommands");

	for (size_t i = 0, len = _pluginCustomizedCmds.size(); i < len ; ++i)
	{
		insertPluginCmd(pluginCmdRoot, _pluginCommands[_pluginCustomizedCmds[i]]);
	}

	NppXml::Element scitillaKeyRoot = NppXml::firstChildElement(root, "ScintillaKeys");
	if (scitillaKeyRoot)
		NppXml::deleteChild(root, scitillaKeyRoot);

	scitillaKeyRoot = NppXml::createChildElement(root, "ScintillaKeys");

	for (size_t i = 0, len = _scintillaModifiedKeyIndices.size(); i < len ; ++i)
	{
		insertScintKey(scitillaKeyRoot, _scintillaKeyCommands[_scintillaModifiedKeyIndices[i]]);
	}

	const bool isSaveShortcutOK = NppXml::saveFileShortcut(_pXmlShortcutDoc, _shortcutsPath.c_str());

	// Recalculate the hash of shortcuts file after saving it successfully, and write it into config.xml, to be used for next time shortcut file integrity check (reference comment)
	if (isSaveShortcutOK)
	{
		// Read back the file content as bytes (reference comment)
		std::string fileContent = getFileContent(_shortcutsPath.c_str());

		// Compute HMAC
		std::string machineGUID = getMachineGUID();
		std::string hmac = computeHMAC(machineGUID, fileContent);

		// Store in config.xml
		_nppGUI._shortcutsXmlHmacInConfig = hmac;
	}
}

// Parameters.cpp:8196-8202 — the config.xml "shortcutsXmlHMAC" entry (Tier-2
// targeted writer, the searchEngine/DarkMode precedent). The reference's
// `if (!_nppGUI._shortcutsXmlHmacInConfig.empty())` guard is kept: an empty
// digest means "no integrity baseline yet", and the absence of the entry is what
// makes the first macro run ask the user to review shortcuts.xml.
bool NppParameters::writeShortcutsXmlHMACConfig()
{
	if (!_xmlUserDoc._doc) return false;

	if (_nppGUI._shortcutsXmlHmacInConfig.empty())
		return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element GUIConfigElement{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "shortcutsXmlHMAC") == 0)
		{
			GUIConfigElement = childNode;
			break;
		}
	}
	if (!GUIConfigElement)
	{
		GUIConfigElement = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	NppXml::setAttribute(GUIConfigElement, "name", "shortcutsXmlHMAC");
	NppXml::setAttribute(GUIConfigElement, "value", _nppGUI._shortcutsXmlHmacInConfig);

	return true;
}

// ---------------------------------------------------------------------------
// Phase 45 — the Shortcut Editor's half of shortcuts.xml.
// ---------------------------------------------------------------------------

// Parameters.cpp:2910-2921 — verbatim.
bool NppParameters::getShortcutsFromXmlTree()
{
	if (!_pXmlShortcutDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
		return false;

	feedShortcut(root);
	return true;
}

// Parameters.cpp:2938-2949 — verbatim.
bool NppParameters::getUserCmdsFromXmlTree()
{
	if (!_pXmlShortcutDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
		return false;

	feedUserCmds(root);
	return true;
}

// Parameters.cpp:2952-2963 — verbatim.
bool NppParameters::getPluginCmdsFromXmlTree()
{
	if (!_pXmlShortcutDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
		return false;

	feedPluginCustomizedCmds(root);
	return true;
}

// Parameters.cpp:2966-2977 — verbatim.
bool NppParameters::getScintKeysFromXmlTree()
{
	if (!_pXmlShortcutDoc)
		return false;

	NppXml::Element root = NppXml::firstChildElement(_pXmlShortcutDoc, "NotepadPlus");
	if (!root)
		return false;

	feedScintKeys(root);
	return true;
}

// Parameters.cpp:2979-2986 — verbatim. One row per winKeyDefs entry, in its
// order: that order is the Shortcut Editor's Main-menu tab order, the reference
// accelerator table's precedence order and the index space of
// _customizedShortcuts, so the vector and the table may never drift apart.
//
// A row whose command has no special name gets the empty name: the Shortcut
// Editor's "Fill names into the shortcut list" pass (Notepad_plus.cpp:9266-9302,
// the App's updateCommandShortcuts) fills it from the menu afterwards, and the
// winKeyDefs special name is the fallback when the menu has no such item.
void NppParameters::initMenuKeys()
{
	int previousFuncID = 0;
	for (const auto& wkd : winKeyDefs)
	{
		Shortcut sc((wkd.specialName ? wkd.specialName : ""), wkd.isCtrl, wkd.isAlt, wkd.isShift, static_cast<unsigned char>(wkd.vKey));
		_shortcuts.emplace_back(sc, wkd.functionId, previousFuncID == wkd.functionId);
		previousFuncID = wkd.functionId;
	}
}

// Parameters.cpp:2988-3008 — verbatim, including its warning: rows of the same
// Scintilla command must be consecutive in scintKeyDefs for the fold to work.
void NppParameters::initScintillaKeys()
{
	//Warning! Matching function have to be consecutive
	int prevIndex = -1;
	int prevID = -1;
	for (const auto& skd : scintKeyDefs)
	{
		if (skd.functionId == prevID)
		{
			KeyCombo kc;
			kc._isCtrl = skd.isCtrl;
			kc._isAlt = skd.isAlt;
			kc._isShift = skd.isShift;
			kc._key = static_cast<unsigned char>(skd.vKey);
			_scintillaKeyCommands[prevIndex].addKeyCombo(kc);
		}
		else
		{
			Shortcut s = Shortcut(skd.name, skd.isCtrl, skd.isAlt, skd.isShift, static_cast<unsigned char>(skd.vKey));
			_scintillaKeyCommands.emplace_back(s, skd.functionId, skd.redirFunctionId);
			++prevIndex;
		}
		prevID = skd.functionId;
	}
}

// Parameters.cpp:4044-4071 — verbatim. <MainShortcuts><InternalCommands> stores
// one <Shortcut> per re-bound built-in command, found by its command id; the
// row index goes into _customizedShortcuts so writeShortcuts can replay it.
void NppParameters::feedShortcut(const NppXml::Element& element)
{
	NppXml::Element shortcutsRoot = NppXml::firstChildElement(element, "InternalCommands");
	if (!shortcutsRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(shortcutsRoot, "Shortcut");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Shortcut"))
	{
		const int id = NppXml::intAttribute(childNode, "id", -1);
		if (id > 0)
		{
			//find the commandid that matches this Shortcut sc and alter it, push back its index in the modified list, if not present
			size_t len = _shortcuts.size();
			bool isFound = false;
			for (size_t i = 0; i < len && !isFound; ++i)
			{
				if (_shortcuts[i].getID() == static_cast<unsigned long>(id))
				{	//found our match
					isFound = getInternalCommandShortcuts(childNode, _shortcuts[i]);

					if (isFound)
						addUserModifiedIndex(i);
				}
			}
		}
	}
}

// Parameters.cpp:4177-4200 — verbatim. A <Command> with no text is skipped
// entirely (no command to run), and the id is positional: ID_USER_CMD + the
// number of commands accepted so far.
void NppParameters::feedUserCmds(const NppXml::Element& element)
{
	NppXml::Element userCmdsRoot = NppXml::firstChildElement(element, "UserDefinedCommands");
	if (!userCmdsRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(userCmdsRoot, "Command");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "Command"))
	{
		Shortcut sc;
		std::string fdnm;
		if (getShortcuts(childNode, sc, &fdnm))
		{
			NppXml::Node aNode = NppXml::firstChild(childNode); // text node
			if (aNode)
			{
				const char* cmdStr = NppXml::getValue(aNode);
				if (cmdStr)
				{
					const auto cmdID = ID_USER_CMD + static_cast<int>(_userCommands.size());
					_userCommands.emplace_back(sc, cmdStr, cmdID);
					_runMenuItems.emplace_back(cmdID, string2wstring(sc.getName()), string2wstring(fdnm));
				}
			}
		}
	}
}

// Parameters.cpp:4202-4235 — verbatim. The (module, internal id) pair comes from
// the plugin, so a <PluginCommand> only matches a row of the list the plugin
// loader built (Phase 59+); with no plugins loaded the loop finds nothing, which
// is the reference's behaviour for a plugin that is not installed either.
void NppParameters::feedPluginCustomizedCmds(const NppXml::Element& element)
{
	NppXml::Element pluginCustomizedCmdsRoot = NppXml::firstChildElement(element, "PluginCommands");
	if (!pluginCustomizedCmdsRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(pluginCustomizedCmdsRoot, "PluginCommand");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "PluginCommand"))
	{
		const char *moduleName = NppXml::attribute(childNode, "moduleName");
		if (!moduleName)
			continue;

		const int internalID = NppXml::intAttribute(childNode, "internalID", -1);
		if (internalID == -1)
			continue;

		//Find the corresponding plugincommand and alter it, put the index in the list
		size_t len = _pluginCommands.size();
		for (size_t i = 0; i < len; ++i)
		{
			PluginCmdShortcut& pscOrig = _pluginCommands[i];
			if (!::_strnicmp(pscOrig.getModuleName(), moduleName, std::strlen(moduleName)) && pscOrig.getInternalID() == internalID)
			{
				//Found matching command
				getShortcuts(childNode, _pluginCommands[i]);
				addPluginModifiedIndex(i);
				break;
			}
		}
	}
}

// Parameters.cpp:4238-4297 — verbatim, including the attribute-by-attribute
// `continue`s in the <NextKey> loop: a <NextKey> missing any one of the four
// attributes is skipped whole (and the partially filled `kc` is reused by the
// next <NextKey> that does have them — the reference declares it outside the
// loop, so a "Ctrl" read before a later attribute is missing survives into the
// next row; kept verbatim).
void NppParameters::feedScintKeys(const NppXml::Element& element)
{
	NppXml::Element scintKeysRoot = NppXml::firstChildElement(element, "ScintillaKeys");
	if (!scintKeysRoot) return;

	for (NppXml::Element childNode = NppXml::firstChildElement(scintKeysRoot, "ScintKey");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "ScintKey"))
	{
		const int scintKey = NppXml::intAttribute(childNode, "ScintID", -1);
		if (scintKey == -1)
			continue;

		const int menuID = NppXml::intAttribute(childNode, "menuCmdID", -1);
		if (menuID == -1)
			continue;

		//Find the corresponding scintillacommand and alter it, put the index in the list
		size_t len = _scintillaKeyCommands.size();
		for (int i = 0; i < static_cast<int>(len); ++i)
		{
			ScintillaKeyMap & skmOrig = _scintillaKeyCommands[i];
			if (skmOrig.getScintillaKeyID() == static_cast<unsigned long>(scintKey) && skmOrig.getMenuCmdID() == menuID)
			{
				//Found matching command
				_scintillaKeyCommands[i].clearDups();
				getShortcuts(childNode, _scintillaKeyCommands[i]);
				_scintillaKeyCommands[i].setKeyComboByIndex(0, _scintillaKeyCommands[i].getKeyCombo());
				addScintillaModifiedIndex(i);
				KeyCombo kc;
				for (NppXml::Element nextNode = NppXml::firstChildElement(childNode, "NextKey");
					nextNode;
					nextNode = NppXml::nextSiblingElement(nextNode, "NextKey"))
				{
					const char *str = NppXml::attribute(nextNode, "Ctrl");
					if (!str)
						continue;
					kc._isCtrl = (strcmp("yes", str) == 0);

					str = NppXml::attribute(nextNode, "Alt");
					if (!str)
						continue;
					kc._isAlt = (strcmp("yes", str) == 0);

					str = NppXml::attribute(nextNode, "Shift");
					if (!str)
						continue;
					kc._isShift = (strcmp("yes", str) == 0);

					const int key = NppXml::intAttribute(nextNode, "Key", -1);
					if (key == -1)
						continue;
					kc._key = static_cast<unsigned char>(key);
					_scintillaKeyCommands[i].addKeyCombo(kc);
				}
				break;
			}
		}
	}
}

// Parameters.cpp:4299-4327 — verbatim. Same attributes as getShortcuts plus
// `nth`, which is how a command with two default rows (Ctrl+X and Shift+Del for
// Cut) is told apart: only the row whose _nth is 1 may be overridden by an entry
// that says nth="1", and any other value (including the absent -1) is ignored.
bool NppParameters::getInternalCommandShortcuts(const NppXml::Element& element, CommandShortcut& cs, std::string* folderName)
{
	// assert(element && "Element in NppParameters::getInternalCommandShortcuts is null node.");

	const char* name = NppXml::attribute(element, "name", "");

	const bool isCtrl = getBoolAttribute(element, "Ctrl");
	const bool isAlt = getBoolAttribute(element, "Alt");
	const bool isShift = getBoolAttribute(element, "Shift");

	const int key = NppXml::intAttribute(element, "Key", -1);
	if (key == -1)
		return false;

	const int nth = NppXml::intAttribute(element, "nth", -1); // 0 based
	if (nth == 1)
	{
		if (cs.getNth() != nth)
			return false;
	}

	if (folderName)
	{
		*folderName = NppXml::attribute(element, "FolderName", "");
	}

	cs = Shortcut(name, isCtrl, isAlt, isShift, static_cast<unsigned char>(key));
	return true;
}

// Parameters.cpp:4723-4736 — verbatim (`<Shortcut id=… Ctrl Alt Shift Key
// [nth]>`, no name: the name is the command's own, from the menu).
void NppParameters::insertCmd(NppXml::Element& cmdRoot, const CommandShortcut& cmd)
{
	const KeyCombo& key = cmd.getKeyCombo();
	NppXml::Element sc = NppXml::createChildElement(cmdRoot, "Shortcut");

	NppXml::setAttribute(sc, "id", cmd.getID());
	setBoolAttribute(sc, "Ctrl", key._isCtrl);
	setBoolAttribute(sc, "Alt", key._isAlt);
	setBoolAttribute(sc, "Shift", key._isShift);
	NppXml::setAttribute(sc, "Key", key._key);
	if (cmd.getNth() != 0)
		NppXml::setAttribute(sc, "nth", cmd.getNth());
}

// Parameters.cpp:4767-4784 — verbatim.
void NppParameters::insertUserCmd(NppXml::Element& userCmdRoot, const UserCommand& userCmd, const std::string& folderName)
{
	const KeyCombo& key = userCmd.getKeyCombo();
	NppXml::Element cmdRoot = NppXml::createChildElement(userCmdRoot, "Command");

	NppXml::setAttribute(cmdRoot, "name", userCmd.getMenuName());
	setBoolAttribute(cmdRoot, "Ctrl", key._isCtrl);
	setBoolAttribute(cmdRoot, "Alt", key._isAlt);
	setBoolAttribute(cmdRoot, "Shift", key._isShift);
	NppXml::setAttribute(cmdRoot, "Key", key._key);

	NppXml::createChildText(cmdRoot, userCmd._cmd);
	if (!folderName.empty())
	{
		NppXml::setAttribute(cmdRoot, "FolderName", folderName);
	}
}

// Parameters.cpp:4786-4798 — verbatim.
void NppParameters::insertPluginCmd(NppXml::Element& pluginCmdRoot, const PluginCmdShortcut& pluginCmd)
{
	const KeyCombo& key = pluginCmd.getKeyCombo();
	NppXml::Element pluginCmdNode = NppXml::createChildElement(pluginCmdRoot, "PluginCommand");

	NppXml::setAttribute(pluginCmdNode, "moduleName", pluginCmd.getModuleName());
	NppXml::setAttribute(pluginCmdNode, "internalID", pluginCmd.getInternalID());
	setBoolAttribute(pluginCmdNode, "Ctrl", key._isCtrl);
	setBoolAttribute(pluginCmdNode, "Alt", key._isAlt);
	setBoolAttribute(pluginCmdNode, "Shift", key._isShift);
	NppXml::setAttribute(pluginCmdNode, "Key", key._key);
}

// Parameters.cpp:4800-4825 — verbatim: the first combination is the element's
// own attributes, the rest become <NextKey> children.
void NppParameters::insertScintKey(NppXml::Element& scintKeyRoot, const ScintillaKeyMap& scintKeyMap)
{
	NppXml::Element keyRoot = NppXml::createChildElement(scintKeyRoot, "ScintKey");

	NppXml::setAttribute(keyRoot, "ScintID", scintKeyMap.getScintillaKeyID());
	NppXml::setAttribute(keyRoot, "menuCmdID", scintKeyMap.getMenuCmdID());

	//Add main shortcut
	KeyCombo key = scintKeyMap.getKeyComboByIndex(0);
	setBoolAttribute(keyRoot, "Ctrl", key._isCtrl);
	setBoolAttribute(keyRoot, "Alt", key._isAlt);
	setBoolAttribute(keyRoot, "Shift", key._isShift);
	NppXml::setAttribute(keyRoot, "Key", key._key);

	//Add additional shortcuts
	size_t size = scintKeyMap.getSize();
	for (size_t i = 1; i < size; ++i)
	{
		NppXml::Element nextKey = NppXml::createChildElement(keyRoot, "NextKey");
		KeyCombo key = scintKeyMap.getKeyComboByIndex(i);
		setBoolAttribute(nextKey, "Ctrl", key._isCtrl);
		setBoolAttribute(nextKey, "Alt", key._isAlt);
		setBoolAttribute(nextKey, "Shift", key._isShift);
		NppXml::setAttribute(nextKey, "Key", key._key);
	}
}

// Parameters.cpp:9151-9177 — verbatim (the three "add if not already there").
void NppParameters::addUserModifiedIndex(size_t index)
{
	if (!std::any_of(_customizedShortcuts.begin(), _customizedShortcuts.end(),
		[index](size_t userCmdIdx) { return userCmdIdx == index; }))
	{
		_customizedShortcuts.push_back(index); // Add index if not found
	}
}

void NppParameters::addPluginModifiedIndex(size_t index)
{
	if (!std::any_of(_pluginCustomizedCmds.begin(), _pluginCustomizedCmds.end(),
		[index](size_t pluginCmdIdx) { return pluginCmdIdx == index; }))
	{
		_pluginCustomizedCmds.push_back(index); // Add index if not found
	}
}

void NppParameters::addScintillaModifiedIndex(int index)
{
	if (!std::any_of(_scintillaModifiedKeyIndices.begin(), _scintillaModifiedKeyIndices.end(),
		[index](int scintCmdIdx) { return scintCmdIdx == index; }))
	{
		_scintillaModifiedKeyIndices.push_back(index); // Add index if not found
	}
}

// PORT SEAM (see the header) — the same "is it in the list?" test.
bool NppParameters::isUserModifiedIndex(size_t index) const
{
	return std::find(_customizedShortcuts.begin(), _customizedShortcuts.end(), index)
		!= _customizedShortcuts.end();
}

// nppUserMarkerExists — the second home of an install-directory marker
// (declared in NppAppDefaults.h, Phase 81, docs/PACKAGING.md).
//
// `asNotepad.xml` and `disableNppAutoUpdate.xml` are opt-in markers the
// reference reads from its install directory. Windows lets anyone put a file
// there; a packaged macOS app does not, because Contents/Resources is sealed by
// the code signature — adding a file breaks `codesign --verify`, and Gatekeeper
// refuses a bundle whose seal does not match. The user's settings directory is
// the port's writable counterpart of the reference's `%APPDATA%\Notepad++`, so
// it is where a marker can live for a user who installed the app instead of
// building it. The install directory is still tried first by both readers, so a
// build tree and a portable bundle behave exactly as they did before this.
bool nppUserMarkerExists(const wchar_t *markerName)
{
	std::wstring markerPath(nppAppDefaults()._userPath);
	pathAppend(markerPath, markerName);
	return nppDoesFileExist(markerPath.c_str()) == true;
}

// ---------------------------------------------------------------------------
// Phase 85 — the DockingManager chapter. Reference: feedDockingManager
// (Parameters.cpp:7363-7488) + insertDockingParamNode (:8391-8430), fed by
// Notepad_plus::saveDockingParams (Notepad_plus.cpp:1061-1165). Shape, on
// disk, as the Windows program writes it:
//
//   <GUIConfig name="DockingManager" leftWidth="328" rightWidth="359"
//              topHeight="200" bottomHeight="436">
//     <FloatingWindow cont="4" x="1270" y="210" width="1620" height="540" />
//     <PluginDlg pluginName="notepad++" id="4109" curr="3" prev="-1" isVisible="yes" />
//     <ActiveTabs cont="0" activeTab="-1" />
//   </GUIConfig>
//
// Two of those names do not mean what they read like, and both are the
// reference's own: <FloatingWindow width= height=> stores the window RECT's
// right/bottom, not a size (:8408-8409 writes _pos.right/_pos.bottom, and the
// reader hands all four numbers straight to isWindowVisibleOnAnyMonitor as
// {x,y,w,h} at :7446). The port keeps the words and the reading, so a
// config.xml written by either program is readable by the other.
// ---------------------------------------------------------------------------

// Parameters.cpp:7363-7488 — verbatim, with the two Tier deltas the reader
// cannot avoid: the clamp window and the monitor query.
void NppParameters::feedDockingManager(const NppXml::Element& element)
{
	// The clamp window (:7365-7410). The reference takes the primary monitor,
	// then the client area of the Notepad++ window the panels will dock into —
	// and FindWindow answers that only in multi-instance mode, for an instance
	// that is not the first (:7367-7397). The port has no cross-process window
	// query, and its second instance hands its files over and exits before it
	// docks anything (Phase 68), so it always runs the reference's
	// "no real Notepad++ wnd available" branch (:7398-7410). That branch reads
	// _appPos/_isMaximized, which the port does not persist — the main window's
	// frame is AppKit's, and the port's own note on why is at
	// AppDelegate.mm:2718-2726 — so the branch lands on its own fallback: the
	// monitor size. Tier delta, docs/PLATFORM_MAPPING.md row 32.
	long monitorCx = 0;
	long monitorCy = 0;
	if (!nppPrimaryScreenSize(monitorCx, monitorCy))
		return;	// no screen at all: the factory DockingManagerData stands

	NppDockingManagerData& dmd = nppAppDefaults()._dockingData;
	// nppSize in the reference — and only its cx is ever read, which is the
	// quirk the block below keeps. monitorCy is what the reference's
	// _appPos-based branch would have needed instead (:7381-7393), and that
	// branch is the one the port cannot take.
	long nppSizeCx = monitorCx;

	// Parameters.cpp:7412-7427 — verbatim, including the reference's use of the
	// WIDTH for all four sizes: the lambda takes one axis and is called four
	// times, so the two heights are clamped against nppSize.cx as well. Keeping
	// the quirk is the point — a "corrected" port would accept a saved height
	// the reference rejects, and the two programs would then disagree about one
	// and the same file.
	auto setPanelSize = [&element, nppSizeCx, &dmd](int& size2set, const char* attrName) {
		const int panelSize = NppXml::intAttribute(element, attrName, NppDockPanelWhDefault);
		if (panelSize > dmd._minDockedPanelVisibility)
		{
			if (panelSize < (nppSizeCx - dmd._minDockedPanelVisibility))
				size2set = panelSize;
			else
				size2set = static_cast<int>(nppSizeCx - dmd._minDockedPanelVisibility); // invalid, reset
		}
		else
		{
			// invalid, reset
			size2set = static_cast<int>(dmd._minDockedPanelVisibility);
		}
	};

	setPanelSize(dmd._leftWidth, "leftWidth");
	setPanelSize(dmd._rightWidth, "rightWidth");
	setPanelSize(dmd._topHeight, "topHeight");
	setPanelSize(dmd._bottomHeight, "bottomHeight");

	// <FloatingWindow> — one per floating container, and a rect that no longer
	// lands on any screen (the monitor was unplugged, the file was copied from
	// another machine) is reset to adjusted factory defaults rather than
	// restored off-screen: the reference's reason at :7448-7449, and the case
	// this phase's brief asks to be tested rather than assumed.
	for (NppXml::Element childNode = NppXml::firstChildElement(element, "FloatingWindow");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "FloatingWindow"))
	{
		const int cont = NppXml::intAttribute(childNode, "cont", -1);
		if (cont > -1)
		{
			int x = NppXml::intAttribute(childNode, "x", 0);
			int y = NppXml::intAttribute(childNode, "y", 0);
			int w = NppXml::intAttribute(childNode, "width", NppFwiPanelWhDefault);
			int h = NppXml::intAttribute(childNode, "height", NppFwiPanelWhDefault);

			if (!nppRectVisibleOnAnyScreen(NppDockRect{x, y, w, h}))
			{
				// reset to adjusted factory defaults
				// (and the panel will automatically be on the current primary monitor
				//  due to the x,y == 0,0)
				x = 0;
				y = 0;
				w = static_cast<int>(dmd._minFloatingPanelSize.right);
				h = static_cast<int>(dmd._minFloatingPanelSize.bottom) + NppFwiPanelWhDefault;
			}

			dmd._floatingWindowInfo.emplace_back(cont, x, y, w, h);
		}
	}

	// <PluginDlg> — one per dockable panel: which container it was in, which one
	// before that (the -1 means "has never been floated", and it is what keeps
	// getIntegralDockingData from looking for a float rect), and whether it was
	// open at all. Name + id is the panel's identity, so a row for a panel this
	// install does not have is simply never matched.
	for (NppXml::Element childNode = NppXml::firstChildElement(element, "PluginDlg");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "PluginDlg"))
	{
		const char* name = NppXml::attribute(childNode, "pluginName");

		const int id = NppXml::intAttribute(childNode, "id", -1);
		if (name && id > -1)
		{
			const int current = NppXml::intAttribute(childNode, "curr", 0); // on left
			const int prev = NppXml::intAttribute(childNode, "prev", 0); // on left
			const bool isVisible = getBoolAttribute(childNode, "isVisible");

			dmd._pluginDockInfo.emplace_back(string2wstring(name).c_str(), id, current, prev, isVisible);
		}
	}

	// <ActiveTabs> — which tab was showing in each container, -1 for "no tab".
	for (NppXml::Element childNode = NppXml::firstChildElement(element, "ActiveTabs");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "ActiveTabs"))
	{
		const int cont = NppXml::intAttribute(childNode, "cont", -1);
		if (cont > -1)
		{
			const int activeTab = NppXml::intAttribute(childNode, "activeTab", 0);
			dmd._containerTabInfo.emplace_back(cont, activeTab);
		}
	}
}

// Parameters.cpp:8391-8430 — the writer. Attribute order and child order are
// the reference's, and so is the empty-chapter case: a plain launch with no
// panel open writes the four ActiveTabs rows and nothing else, which is what
// the Windows program's own config.xml looks like on a fresh profile.
bool NppParameters::writeDockingManagerConfig()
{
	// -nosession: the panels this chapter describes were never launched this
	// session, so writing the live (empty) state would erase the user's layout.
	// The reference carries the OLD chapter into the tree it rebuilds
	// (:7639-7666 + :8300-8304); the port's tree is never rebuilt, so carrying
	// it means not touching it. Same rule, same file.
	if (nppAppDefaults()._isCmdlineNosessionActivated)
		return true;

	if (!_xmlUserDoc._doc) return false;

	NppXml::Element nppRoot = NppXml::firstChildElement(_xmlUserDoc._doc, "NotepadPlus");
	if (!nppRoot)
	{
		nppRoot = NppXml::createChildElement(_xmlUserDoc._doc, "NotepadPlus");
	}

	NppXml::Element DMNode{};
	for (NppXml::Element childNode = NppXml::firstChildElement(nppRoot, "GUIConfig");
		childNode;
		childNode = NppXml::nextSiblingElement(childNode, "GUIConfig"))
	{
		const char* nm = NppXml::attribute(childNode, "name");
		if (nm && std::strcmp(nm, "DockingManager") == 0)
		{
			DMNode = childNode;
			break;
		}
	}
	if (!DMNode)
	{
		DMNode = NppXml::createChildElement(nppRoot, "GUIConfig");
	}

	// The children are a snapshot of the live docking state: the old ones are
	// not reusable (a panel may have moved container, floated, closed), so they
	// go before the new rows are appended. The reference gets this for free — it
	// builds a whole new tree per save.
	NppXml::clear(DMNode);

	const NppDockingManagerData& dmd = nppAppDefaults()._dockingData;

	NppXml::setAttribute(DMNode, "name", "DockingManager");
	NppXml::setAttribute(DMNode, "leftWidth", dmd._leftWidth);
	NppXml::setAttribute(DMNode, "rightWidth", dmd._rightWidth);
	NppXml::setAttribute(DMNode, "topHeight", dmd._topHeight);
	NppXml::setAttribute(DMNode, "bottomHeight", dmd._bottomHeight);

	for (const auto& fwi : dmd._floatingWindowInfo)
	{
		NppXml::Element FWNode = NppXml::createChildElement(DMNode, "FloatingWindow");

		NppXml::setAttribute(FWNode, "cont", fwi._cont);
		NppXml::setAttribute(FWNode, "x", fwi._pos.left);
		NppXml::setAttribute(FWNode, "y", fwi._pos.top);
		NppXml::setAttribute(FWNode, "width", fwi._pos.right);
		NppXml::setAttribute(FWNode, "height", fwi._pos.bottom);
	}

	for (const auto& pdi : dmd._pluginDockInfo)
	{
		NppXml::Element PDNode = NppXml::createChildElement(DMNode, "PluginDlg");

		NppXml::setAttribute(PDNode, "pluginName", wstring2string(pdi._name));
		NppXml::setAttribute(PDNode, "id", pdi._internalID);
		NppXml::setAttribute(PDNode, "curr", pdi._currContainer);
		NppXml::setAttribute(PDNode, "prev", pdi._prevContainer);
		setBoolAttribute(PDNode, "isVisible", pdi._isVisible);
	}

	for (const auto& cti : dmd._containerTabInfo)
	{
		NppXml::Element CTNode = NppXml::createChildElement(DMNode, "ActiveTabs");

		NppXml::setAttribute(CTNode, "cont", cti._cont);
		NppXml::setAttribute(CTNode, "activeTab", cti._activeTab);
	}

	return true;
}
