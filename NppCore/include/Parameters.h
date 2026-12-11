// Parameters.h — macOS port of PowerEditor/src/Parameters.h (NppParameters).
//
// Phase 21 slice (docs/PHASE_LOG.md): the config.xml document bootstrap
// (load/save, user directory) + the recent-file <History> section
// (feedFileListParameters / writeRecentFileHistorySettings / writeHistory)
// + the recent-file settings members/accessors, all kept 1:1 with the
// reference. The remaining feed*/write* families arrive with their own
// phases (shortcuts 44, FindHistory 25, Session 24, langs 35, stylers 37,
// the rest of GUIConfig 51-54, plugins 59, …) and extend this class in place.
//
// Factory defaults that predate this class live in NppAppDefaults
// (nppAppDefaults()); config.xml-loaded values are applied there so the
// NppCore consumers keep reading one seam.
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

#pragma once

#include "NppBaseTypes.h"
#include "NppColors.h"    // COLORREF, RGB, white (Phase 34 — NppGUI._colorPickerCustomColors)
#include "NppConstants.h"
#include "NppDocking.h"    // NppDockRect (Phase 25 — NppGUI._findWindowPos)
#include "NppGlobalStyles.h"  // NppStyleArray / NppLexerStylerArray (Phase 37 — the stylers XML tables)
#include "NppLangNames.h"     // LanguageNameInfo (getLangNameInfoFromNameID, Phase 56)
#include "NppScintillaViewParams.h"  // ScintillaViewParams (Phase 52 — _svp, the
                                     // ScintillaPrimaryView chapter's target)
#include "NppXml.h"
#include "SciLexer.h"        // SCE_USER_* (Phase 39 — UserLangContainer + GlobalMappers)
#include "Scintilla.h"       // SC_PRINT_* (Phase 57 — PrintSettings::_printOption;
                             // the reference's Parameters.h:43 includes the same)
#include "UserDefineResource.h"  // IDC_* dialog ids (Phase 39 — GlobalMappers::nestingMapper/dialogMapper)
#include "NppMenuTree.h"   // NppMenuNode (Phase 72 — the context-menu name walkers)
#include "NppDarkMode.h"     // NppDarkMode::Colors / ColorTone (Phase 55 — _darkmode)
#include "NppAppDefaults.h"  // Position, MapPosition (Phase 24 — sessionFileInfo base)
#include "NppFileStatus.h"   // NppFileTime (Phase 24 — originalFileLastModifTimestamp)
#include "NppDynamicMenu.h"  // DynamicMenu (Phase 44 — the Macro menu's dynamic region)
#include "NppLocalization.h" // NativeLangSpeaker (Phase 61 — the speaker registration + the nativeLang chapter)
#include "NppShortcut.h"     // MacroShortcut (Phase 44 — the shortcuts.xml <Macro> chapter)

#include <algorithm>
#include <array>
#include <cassert>
#include <functional>   // std::function (Phase 68 — PlainMessageBoxHandler)
#include <unordered_map>
#include <locale>
#include <map>
#include <memory>
#include <string>
#include <unordered_set>
#include <vector>

// Parameters.h:83 — cutString (verbatim, Parameters.cpp:806-829): splits on
// std::isspace only (the Find-in-Files "Filters:" grammar — comma is NOT a
// separator in this version; Phase 28).
void cutString(const wchar_t* str2cut, std::vector<std::wstring>& patternVect);

// Parameters.h:84 — cutStringBy (verbatim, Parameters.cpp:831-855): the same
// splitter around one literal character, with empty tokens kept or dropped.
// Plugins Admin's version intervals use it with allowEmptyStr = true, because
// "[8.3,]" has to cut into "8.3" and "" (Phase 65).
void cutStringBy(const wchar_t* str2cut, std::vector<std::wstring>& patternVect,
                 wchar_t byChar, bool allowEmptyStr);

// Parameters.h:79-81 — verbatim (the "Line comment position" radio group of
// the User Define dialog; the userDefine.forcePureLC lexer property).
#define PURE_LC_NONE 0
#define PURE_LC_BOL  1
#define PURE_LC_WSP  2

// Parameters.h:68 — the fallback dialog font name (NppGUI::_fontDlgName's
// factory value, the DialogFont chapter's default attribute and the
// General-page font combo's CB_FINDSTRING fallback, preferenceDlg.cpp:830-834).
// Tier-2: the literal is kept as the config/lookup key; the port renders its
// dialogs in NSFont.systemFont (docs/PLATFORM_MAPPING.md).
#define DEFAULT_DLG_FONT L"MS Shell Dlg"

// ---------------------------------------------------------------------------
// Phase 68 — the command-line data model (Parameters.h:174-258, verbatim).
//
// winmain.cpp parses the command line into CmdLineParams before anything else
// exists (no window, no document), hands it to Notepad_plus_Window::init, and —
// when a first instance is already running — sends it to that instance instead.
// The second half needs a POD copy of the six fields the receiver actually
// reads, which is CmdLineParamsDTO: the reference's comment says it is "a POD
// class to send CmdLineParams through WM_COPYDATA", and the receiver refuses a
// payload whose size is not sizeof(CmdLineParamsDTO) (NppBigSwitch.cpp:921-924),
// so the layout is part of the wire format. The port's handoff carries the same
// struct over the same three messages (NppInstanceHandoff.h), so the field
// order, the widths and the defaults are kept exactly.
//
// POINT -> NppDockPoint (NppDocking.h:113, the port's Windows-POINT equivalent:
// two longs, y down). MAX_PATH -> NPP_MAX_PATH (NppConstants.h, the literal
// 260 kept because the fixed-width arrays are the wire format).
// ---------------------------------------------------------------------------

struct CmdLineParams
{
	bool _isNoPlugin = false;
	bool _isReadOnly = false;
	bool _isFullReadOnly = false;
	bool _isFullReadOnlySavingForbidden = false;
	bool _isNoSession = false;
	bool _isNoTab = false;
	bool _isPreLaunch = false;
	bool _showLoadingTime = false;
	bool _alwaysOnTop = false;
	bool _displayCmdLineArgs = false;
	intptr_t _line2go   = -1;
	intptr_t _column2go = -1;
	intptr_t _pos2go = -1;

	NppDockPoint _point = {};
	bool _isPointXValid = false;
	bool _isPointYValid = false;

	bool _isSessionFile = false;
	bool _isRecursive = false;
	bool _openFoldersAsWorkspace = false;
	bool _monitorFiles = false;
	bool _monitoringMode = false;

	LangType _langType = L_EXTERNAL;
	std::wstring _localizationPath;
	std::wstring _udlName;
	std::wstring _pluginMessage;

	std::wstring _easterEggName;
	unsigned char _quoteType = 0;
	int _ghostTypingSpeed = -1; // -1: initial value  1: slow  2: fast  3: speed of light

	CmdLineParams()
	{
		_point.x = 0;
		_point.y = 0;
	}

	bool isPointValid() const
	{
		return _isPointXValid && _isPointYValid;
	}
};

// Command Line Parameters Data Transfer Object class:
// A POD (Plain Old Data) class to send CmdLineParams through WM_COPYDATA and to Notepad_plus::loadCommandlineParams
struct CmdLineParamsDTO
{
	bool _isReadOnly = false;
	bool _isNoSession = false;
	bool _isSessionFile = false;
	bool _isRecursive = false;
	bool _openFoldersAsWorkspace = false;
	bool _monitorFiles = false;

	intptr_t _line2go = 0;
	intptr_t _column2go = 0;
	intptr_t _pos2go = 0;

	LangType _langType = L_EXTERNAL;
	wchar_t _udlName[NPP_MAX_PATH] = {'\0'};
	wchar_t _pluginMessage[2048] = {'\0'};

	static CmdLineParamsDTO FromCmdLineParams(const CmdLineParams& params)
	{
		CmdLineParamsDTO dto;
		dto._isReadOnly = params._isReadOnly;
		dto._isNoSession = params._isNoSession;
		dto._isSessionFile = params._isSessionFile;
		dto._isRecursive = params._isRecursive;
		dto._openFoldersAsWorkspace = params._openFoldersAsWorkspace;
		dto._monitorFiles = params._monitorFiles;

		dto._line2go = params._line2go;
		dto._column2go = params._column2go;
		dto._pos2go = params._pos2go;

		dto._langType = params._langType;
		wcsncpy(dto._udlName, params._udlName.c_str(), NPP_MAX_PATH);
		wcsncpy(dto._pluginMessage, params._pluginMessage.c_str(), 2048);
		return dto;
	}
};

// ---------------------------------------------------------------------------
// Phase 24 — the session data model (Parameters.h:123-180, verbatim; the
// FileBrowser members are kept for the session.xml format even though the
// File Browser panel itself is Phase 47 — they round-trip untouched).
// ---------------------------------------------------------------------------

// Parameters.h:123 — verbatim.
struct sessionFileInfo : public Position
{
	sessionFileInfo(const wchar_t* fn, const wchar_t* ln, int encoding, bool userReadOnly, bool isPinned, bool isUntitleTabRenamed, const Position& pos, const wchar_t* backupFilePath, NppFileTime originalFileLastModifTimestamp, const MapPosition& mapPos) noexcept
		: Position(pos), _fileName(fn ? fn : L""), _langName(ln ? ln : L"")
		, _encoding(encoding), _isUserReadOnly(userReadOnly), _isPinned(isPinned)
		, _isUntitledTabRenamed(isUntitleTabRenamed), _backupFilePath(backupFilePath ? backupFilePath : L"")
		, _originalFileLastModifTimestamp(originalFileLastModifTimestamp), _mapPos(mapPos)
	{}

	explicit sessionFileInfo(const std::wstring& fn) noexcept : _fileName(fn) {}

	std::wstring _fileName;
	std::wstring _langName;
	std::vector<size_t> _marks;
	std::vector<size_t> _foldStates;
	int	_encoding = -1;
	bool _isUserReadOnly = false;
	bool _isMonitoring = false;
	int _individualTabColour = -1;
	bool _isRTL = false;
	bool _isPinned = false;
	bool _isUntitledTabRenamed = false;
	std::wstring _backupFilePath;
	NppFileTime _originalFileLastModifTimestamp {};

	MapPosition _mapPos;
};

// Parameters.h:151 — verbatim (FileBrowser panel: Phase 47).
struct FileBrowserRootsInfo
{
	std::wstring _root;
	std::unordered_set<std::wstring> _expandedPaths;

	FileBrowserRootsInfo(const std::wstring& root) : _root(root) {}
};

// Parameters.h:159 — verbatim.
struct Session
{
	size_t nbMainFiles() const { return _mainViewFiles.size(); }
	size_t nbSubFiles() const { return _subViewFiles.size(); }
	size_t _activeView = 0;
	size_t _activeMainIndex = 0;
	size_t _activeSubIndex = 0;
	bool _includeFileBrowser = false;
	std::wstring _fileBrowserSelectedItem;
	std::vector<sessionFileInfo> _mainViewFiles;
	std::vector<sessionFileInfo> _subViewFiles;
	std::vector<FileBrowserRootsInfo> _fileBrowserRoots;
};

// ---------------------------------------------------------------------------
// Phase 25 — FindHistory (Parameters.h:1154, verbatim) + the NppGUI slice
// the Find dialog needs (Parameters.h:753-754 + 787-794). The full NppGUI
// struct lands with the Preferences phase (43) and extends this slice in
// place; the field names/order are the reference's so the config.xml
// FindHistory + FindWindowPosition chapters are byte-compatible.
// ---------------------------------------------------------------------------

// Parameters.h:1154 — verbatim.
struct FindHistory final
{
	enum searchMode{ normal, extended, regExpr };
	enum transparencyMode{ none, onLosingFocus, persistent };

	bool _isSearch2ButtonsMode = false;

	int _nbMaxFindHistoryPath    = 10;
	int _nbMaxFindHistoryFilter  = 10;
	int _nbMaxFindHistoryFind    = 10;
	int _nbMaxFindHistoryReplace = 10;

	std::vector<std::wstring> _findHistoryPaths;
	std::vector<std::wstring> _findHistoryFilters;
	std::vector<std::wstring> _findHistoryFinds;
	std::vector<std::wstring> _findHistoryReplaces;

	bool _isMatchWord = false;
	bool _isMatchCase = false;
	bool _isWrap = true;
	bool _isDirectionDown = true;
	bool _dotMatchesNewline = false;

	bool _isFifRecursive = true;
	bool _isFifInHiddenFolder = false;
	bool _isFifProjectPanel_1 = false;
	bool _isFifProjectPanel_2 = false;
	bool _isFifProjectPanel_3 = false;

	searchMode _searchMode = normal;
	transparencyMode _transparencyMode = none;
	int _transparency = 150;

	bool _isFilterFollowDoc = false;

	bool _isBookmarkLine = false;
	bool _isPurge = false;

	bool _findDlgHighlightMatches = false;
	// Allow regExpr backward search: this option is not present in UI, only to modify in config.xml
	bool _regexBackward4PowerUser = false;

	//----------------------------
	// Incremental Search settings
	//----------------------------
	bool _isIncrementalMatchCase = false;
	bool _isIncrementalHighlightAll = false;
	bool _isIncrementalCount = true;

	bool _incrementalSearchBarAtTop = false;
};

// Parameters.h:753-754 + 787-794 — the NppGUI fields the Find dialog reads
// (Phase 25 slice; Preferences phase 43 grows this struct). _findWindowPos
// keeps the reference's Win32 RECT convention (top-left origin, y down —
// NppDockRect); the App converts to Cocoa's bottom-left screen coordinates
// at placement time (Tier-2, documented in PLATFORM_MAPPING).
// Parameters.h:509 — LangMenuItem, verbatim (the excluded-language list of
// Phase 37's feedStylerArray :5298 + the Preferences "Language" menu chapter
// of the reference's Parameters.cpp:6616-6664; the case-insensitive classic
// locale ordering drives the Language menu sort in the Preferences phases).
struct LangMenuItem final
{
	LangType _langType = L_TEXT;
	int	_cmdID = -1;
	std::wstring _langName;

	explicit LangMenuItem(LangType lt, int cmdID = 0, const std::wstring& langName = L"") noexcept
		: _langType(lt), _cmdID(cmdID), _langName(langName) {}

	bool operator<(const LangMenuItem& rhs) const
	{
		static const auto& loc = std::locale::classic();
		std::wstring lhs_lang(this->_langName.length(), L'\0'), rhs_lang(rhs._langName.length(), L'\0');
		std::transform(this->_langName.begin(), this->_langName.end(), lhs_lang.begin(), [](auto c) { return std::tolower(c, loc); });
		std::transform(rhs._langName.begin(), rhs._langName.end(), rhs_lang.begin(), [](auto c) { return std::tolower(c, loc); });
		return lhs_lang < rhs_lang;
	}
};

// Parameters.h:645-661 — Phase 40: the "auto-insert" matched-pair
// configuration (the <GUIConfig name="auto-insert"> chapter, reference read
// Parameters.cpp:6806-6825 / write :8013-8031). Verbatim, including the
// hasAnyPairsPair() name (the SCN_CHARADDED gate, NppNotification.cpp:221).
class MatchedPairConf final
{
public:
	bool hasUserDefinedPairs() const { return _matchedPairs.size() != 0; }
	bool hasDefaultPairs() const { return _doParentheses||_doBrackets||_doCurlyBrackets||_doQuotes||_doDoubleQuotes||_doHtmlXmlTag; }
	bool hasAnyPairsPair() const { return hasUserDefinedPairs() || hasDefaultPairs(); }

public:
	std::vector<std::pair<char, char>> _matchedPairs;
	bool _doHtmlXmlTag = false;
	bool _doParentheses = false;
	bool _doBrackets = false;
	bool _doCurlyBrackets = false;
	bool _doQuotes = false;
	bool _doDoubleQuotes = false;
};

// Parameters.h:528-562 — Phase 57: PrintSettings, the <GUIConfig name="Print">
// chapter's record (reference read Parameters.cpp:6721-6749 / write
// :8432-8459, the Preferences ▸ Print page PrintSubDlg cpp:5231-5597). Verbatim
// except for the margin RECT: the port has no Win32 RECT, and NppDockRect
// (NppDocking.h:105-111, the long left/top/right/bottom four the Find window
// already persists with) is the port's stand-in for it, so the reference's
// `_marge.left`/`.top`/`.right`/`.bottom` reads stay character-identical.
// The four SC_PRINT_* values the _printOption field takes come from Scintilla.h
// (the reference's own Parameters.h:43 includes the same header).
struct PrintSettings final {
	bool _printLineNumber = true;
	bool _printFormFeedPageBreak = false;
	int _printOption = SC_PRINT_COLOURONWHITE;

	std::wstring _headerLeft;
	std::wstring _headerMiddle;
	std::wstring _headerRight;
	std::wstring _headerFontName;
	int _headerFontStyle = 0;
	int _headerFontSize = 0;

	std::wstring _footerLeft;
	std::wstring _footerMiddle;
	std::wstring _footerRight;
	std::wstring _footerFontName;
	int _footerFontStyle = 0;
	int _footerFontSize = 0;

	NppDockRect _marge {};

	PrintSettings() {
		_marge.left = 0; _marge.top = 0; _marge.right = 0; _marge.bottom = 0;
	}

	bool isHeaderPresent() const {
		return (!_headerLeft.empty() || !_headerMiddle.empty() || !_headerRight.empty());
	}

	bool isFooterPresent() const {
		return (!_footerLeft.empty() || !_footerMiddle.empty() || !_footerRight.empty());
	}

	bool isUserMargePresent() const {
		return ((_marge.left != 0) || (_marge.top != 0) || (_marge.right != 0) || (_marge.bottom != 0));
	}
};

// Parameters.h:567-645 — Phase 58: the YYYYMMDD date value the "noUpdate"
// GUIConfig chapter carries (Preferences ▸ MISC's Auto-updater combo,
// <GUIConfig name="noUpdate" intervalDays="15" nextUpdateDate="..."
// autoUpdateMode="1"> — reference read Parameters.cpp:6849-6880, write
// :7810-7815). Pure value type; the WinGup consumer is the Phase-71 chapter.
class Date final
{
public:
	Date() = default;
	Date(unsigned long year, unsigned long month, unsigned long day)
		: _year(year)
		, _month(month)
		, _day(day)
	{
		assert(year > 0 && year <= 9999); // I don't think Notepad++ will last till AD 10000 :)
		assert(month > 0 && month <= 12);
		assert(day > 0 && day <= 31);
		assert(!(month == 2 && day > 29) &&
			   !(month == 4 && day > 30) &&
			   !(month == 6 && day > 30) &&
			   !(month == 9 && day > 30) &&
			   !(month == 11 && day > 30));
	}

	explicit Date(const char* dateStr);

	// The constructor which makes the date of number of days from now
	// nbDaysFromNow could be negative if user want to make a date in the past
	// if the value of nbDaysFromNow is 0 then the date will be now
	explicit Date(int nbDaysFromNow) noexcept;

	void now();

	std::string toString() const // Return Notepad++ date format : YYYYMMDD
	{
		static constexpr size_t bufSize = 16;
		char dateStr[bufSize]{};
		std::snprintf(dateStr, bufSize, "%04lu%02lu%02lu", _year, _month, _day);
		return dateStr;
	}

	bool operator < (const Date & compare) const
	{
		if (this->_year != compare._year)
			return (this->_year < compare._year);
		if (this->_month != compare._month)
			return (this->_month < compare._month);
		return (this->_day < compare._day);
	}

	bool operator > (const Date & compare) const
	{
		if (this->_year != compare._year)
			return (this->_year > compare._year);
		if (this->_month != compare._month)
			return (this->_month > compare._month);
		return (this->_day > compare._day);
	}

	bool operator == (const Date & compare) const
	{
		if (this->_year != compare._year)
			return false;
		if (this->_month != compare._month)
			return false;
		return this->_day == compare._day;
	}

	bool operator != (const Date & compare) const
	{
		if (this->_year != compare._year)
			return true;
		if (this->_month != compare._month)
			return true;
		return this->_day != compare._day;
	}

private:
	unsigned long _year  = 2008;
	unsigned long _month = 4;
	unsigned long _day   = 26;
};

struct NppGUI final
{
	NppDockRect _findWindowPos {};
	bool _findWindowLessMode = false;

	// Parameters.h:723 — Phase 51: the chrome switch of Preferences ▸ General
	// ("Hide" under Menu), written through the reference's own NPPM_HIDEMENU
	// handler (NppBigSwitch.cpp:3511-3527). <GUIConfig name="MenuBar">
	// show|hide carries it (reference read Parameters.cpp:6108, write :8052).
	// The sibling Parameters.h:722 _statusBarShow keeps its Phase-8 home in
	// NppAppDefaults (the seam AppDelegate + Buffer read, same precedent as the
	// _rememberLastSession/_keepSessionAbsentFileEntries reads at
	// Parameters.cpp:917-920), so NPPM_HIDESTATUSBAR stays the single writer.
	bool _menuBarShow = true;                      // Parameters.h:723

	// Parameters.h:798 — Phase 51: "Hide right shortcuts ＋ ▼ ✕" (the same page).
	// The reference RemoveMenu's the three items (NPPM_INTERNAL_
	// HIDEMENURIGHTSHORTCUTS, NppBigSwitch.cpp:4447-4470); un-hiding needs a
	// restart, which is the page's "Need to restart" box (preferenceDlg.cpp
	// :890-908). <GUIConfig name="MISC" hideMenuRightShortcuts=> (reference read
	// Parameters.cpp:7032 / write :8165).
	bool _hideMenuRightShortcuts = false;

	// Parameters.h:897-898 — Phase 51: the dialog font (the same page's "Dialog
	// Font (Need to restart Notepad++)" group; StaticDialog.cpp:486-490
	// setFontResource patches every dialog template from getDlgFontSize() +
	// getDlgFontName()). <GUIConfig name="DialogFont" size= fontName=> (
	// reference read Parameters.cpp:6113-6114 / write :8059-8060).
	WORD _fontDlgSize = 8;
	std::wstring _fontDlgName = DEFAULT_DLG_FONT;

	bool _fillFindFieldWithSelected = true;
	bool _fillFindFieldSelectCaret = true;
	int _fillFindWhatThreshold = FILL_FINDWHAT_THRESHOLD_DEFAULT;

	// Parameters.h:790-793 — Phase 26 Replace-tab settings (the "Searching"
	// GUIConfig chapter feeds them with the Preferences phases, 51-54; the two
	// checkboxes persist through the full writeGUIParams rebuild then too —
	// in-memory here).
	bool _findDlgAlwaysVisible = false;
	bool _confirmReplaceInAllOpenDocs = true;
	bool _replaceStopsWithoutFindingNext = false;
	int _inSelectionAutocheckThreshold = FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT;

	// Parameters.h:742-745 — Phase 28 Finder/FiF settings (the
	// "FinderConfig" GUIConfig chapter, Parameters.cpp:6512-6515/7803-7807).
	bool _finderLinesAreCurrentlyWrapped = false;
	bool _finderPurgeBeforeEverySearch = false;
	bool _finderShowOnlyOneEntryPerFoundLine = true;
	bool _fif_ignoreunsavedChangesInOpenedFiles = false;

	// Parameters.h:775-776 — Phase 29 MarkAll settings (the "MarkAll"
	// GUIConfig chapter, Parameters.cpp:6274-6279/8205-8211): the options
	// "Style All Occurrences of Token" (IDM_SEARCH_MARKALLEXTn) searches
	// with — FindReplaceDlg::markAll(txt, styleID), :3382-3383.
	bool _markAllCaseSensitive = false;
	bool _markAllWordOnly = true;

	// Parameters.h:876-878 — Phase 31 "Search on Internet" engine choice
	// (the "searchEngine" GUIConfig chapter, Parameters.cpp:6966-6975 read
	// / :8187-8193 write). The enum values are the config attribute's ints.
	// The se_bing quirk is kept: the reference routes Bing to the
	// DuckDuckGo URL (NppCommands.cpp:866-868 — no Bing branch exists).
	enum SearchEngineChoice { se_custom = 0, se_duckDuckGo = 1, se_google = 2, se_bing = 3, se_yahoo = 4, se_stackoverflow = 5 };
	SearchEngineChoice _searchEngineChoice = se_google;
	std::wstring _searchEngineCustom;

	// Parameters.h:796 — Phase 34 (the beep gate of the RTL/LTR
	// "already-in-direction" branch, NppCommands.cpp:4105-4106). The
	// GUIConfig name="MISC" muteSounds attribute feeds it (reference
	// Parameters.cpp:7030 read / :8163 write — the write side joins the
	// Preferences phases, the mutator is that dialog's checkbox).
	bool _muteSounds = false;

	// Parameters.h:797 — Phase 54 (Preferences ▸ Editing 1's "Make current
	// level folding/unfolding commands toggleable"). The GUIConfig
	// name="MISC" enableFoldCmdToggable attribute feeds it (reference
	// Parameters.cpp:7031 read / :8164 write); the View menu's
	// Fold/Unfold-Current-Level auto-toggle reads it live.
	bool _enableFoldCmdToggable = false;

	// Parameters.h:844-845 — Phase 54 (Preferences ▸ Editing 1's Caret
	// Settings). The <GUIConfig name="Caret" width="1" blinkRate="600"/>
	// chapter feeds them (reference read :6442-6443, write :8065-8068); the
	// boot sends NPPM_INTERNAL_SETCARETWIDTH/SETCARETBLINKRATE
	// (Notepad_plus.cpp:362-363) apply them to both views.
	int _caretBlinkRate = 600;
	int _caretWidth = 1;

	// Parameters.h:831 — Phase 48: the custom workspace extension (Preferences
	// > "Define workspace extension"). The <GUIConfig name="workspaceExt">
	// chapter text feeds it (reference Parameters.cpp:6838-6847); the Project
	// Panel's Open/Save dialogs add the "Workspace file" filter from it
	// (ProjectPanel.cpp:1288-1302 setFileExtFilter). The mutator (the
	// Preferences checkbox) joins the Preferences phases.
	std::wstring _definedWorkspaceExt;

	// Parameters.h:724-731 — the 16 custom color slots of the Windows color
	// picker (ChooseColor), persisted across restarts (issue #4782). The
	// <GUIConfig name="ColorPickerCustomColors" color0=".." .. color15=".."
	// /> chapter (reference read :6054-6063 / write :8276-8288) round-trips
	// with a Windows install's config.xml. Tier-4 delta: the Windows
	// ChooseColorW "Define Custom Colour" UI that mutates the slots is
	// replaced by NSColorPanel (the file-dialog precedent), so the port
	// persists the chapter verbatim but nothing mutates the slots yet.
	std::array<COLORREF, 16> _colorPickerCustomColors{ {
		white, white, white, white, white, white, white, white,
		white, white, white, white, white, white, white, white } };

	// Parameters.h:736 — Phase 39: the User Define dialog show/dock state
	// (UDD_SHOW|UDD_DOCKED). The <GUIConfig name="UserDefineDlg"
	// position="docked|undocked">show|hide</GUIConfig> chapter feeds it
	// (reference read Parameters.cpp:6374-6427 / write :7763-7767; the
	// reference recomputes it in saveGUIParams Notepad_plus.cpp:989-991 —
	// Tier-2: the port updates it on every show/hide/dock/undock event).
	int _userDefineDlgStatus = UDD_DOCKED;

	// Parameters.h:820-828 — Phase 40: the auto-completion chapter (the
	// <GUIConfig name="auto-completion"> + "auto-insert" chapters, reference
	// read Parameters.cpp:6787-6825 / write :7999-8031). The enum order is
	// the reference's (autoc_func BEFORE autoc_word — the config attribute
	// autoCAction carries the raw int, so the order is the wire format).
	// Factory defaults verbatim: both sources on, trigger from 1 char,
	// numbers ignored, ENTER/TAB insert the selection, no brief, params on.
	enum AutocStatus { autoc_none, autoc_func, autoc_word, autoc_both };
	AutocStatus _autocStatus = autoc_both;
	UINT  _autocFromLen = 1;
	bool _autocIgnoreNumbers = true;
	bool _autocInsertSelectedUseENTER = true;
	bool _autocInsertSelectedUseTAB = true;
	bool _autocBrief = false;
	bool _funcParams = true;
	MatchedPairConf _matchedPairConf;

	// Parameters.h:738-740 — Phase 36: the tab defaults ScintillaEditView::
	// setTabSettings (:4440) falls back to when the buffer's Lang entry has
	// no tabSettings attribute. The config.xml <GUIConfig name="tabSettings"
	// .../> chapter feeds them in the Preferences phases (43/51-54).
	int _tabSize = 4;
	bool _tabReplacedBySpace = false;
	bool _backspaceUnindent = false;

	// Parameters.h:786 — Phase 36: the "sql.backslash.escapes" lexer property
	// gate of setSqlLexer (ScintillaEditView.h:777). Fed by the MISC GUIConfig
	// chapter (read :7018, written :8156) and edited live by Preferences ▸
	// Language (Phase 56).
	bool _backSlashIsEscapeCharacterForSql = true;

	// Parameters.h:767 — Preferences ▸ Indentation's Auto-indent trio (Phase 56).
	// The enum order is autoIndent_none, autoIndent_advanced, autoIndent_basic
	// (NppConstants.h:175-179), which is why the page's radio order and the
	// config.xml <GUIConfig name="MaintainIndent"> integer differ; the editor
	// consults it on ENTER (NppNotification.cpp:213, Notepad_plus.cpp:3839).
	AutoIndentMode _maintainIndent = autoIndent_advanced;

	// Parameters.h:768-773 + 779-781 — Preferences ▸ Highlighting (Phase 56).
	// The Smart Highlighting five drive the selection-token highlighter
	// (ScintillaEditView::showMatchingIndicators) and the Tags Match trio the
	// tag/attribute highlighter; both read the flags live on every caret move,
	// so the page only needs the writes + the indicator clears
	// (NPPM_INTERNAL_CLEARINDICATOR*). The MarkAll pair sits above, at
	// Parameters.h:775-776 (already ported with Phase 29).
	bool _enableSmartHilite = true;
	bool _smartHiliteCaseSensitive = false;
	bool _smartHiliteWordOnly = true;
	bool _smartHiliteUseFindSettings = false;
	bool _smartHiliteOnAnotherView = false;
	bool _enableTagsMatchHilite = true;
	bool _enableTagAttrsHilite = true;
	bool _enableHiliteNonHTMLZone = false;

	// Parameters.h:749 — Preferences ▸ Recent Files History's inverted
	// "Don't check at launch time" checkbox (Phase 56). False (the default)
	// means dead history entries are dropped when the File menu is filled
	// (Notepad_plus.cpp:687) and when the list is rebuilt
	// (LastRecentFileList::add, NppCommands.cpp:2462).
	bool _checkHistoryFiles = false;

	// Parameters.h:800-801 — Phase 36: setWordChars (ScintillaEditView.cpp:
	// 1649) — default mode restores the captured Scintilla word-char list,
	// custom mode appends _customWordChars. Phase 57 delivered the chapter:
	// <GUIConfig name="wordCharList" useDefault= charsAdded=> (reference read
	// Parameters.cpp:6905-6909 / write :8095-8101) and the Preferences ▸
	// Delimiter page's radio pair. Factory values are the reference's.
	bool _isWordCharDefault = true;
	std::string _customWordChars;

	// Parameters.h:855 — Phase 37: the active style file (a theme XML under
	// themes\ when one is chosen, the stylerPath fallback otherwise —
	// loadStylersXml Parameters.cpp:1533-1534). The ThemeSwitcher GUIConfig
	// reader (:7100-7147, windowsMode gate) + the theme chooser dialog are
	// the Phase-38 chapter; the port's factory state keeps it empty, so the
	// fallback assigns <userPath>/stylers.xml, same as Windows.
	std::wstring _themeName;

	// Parameters.h:856-864 — Phase 41: the "multiInst" GUIConfig chapter's
	// fields. The eight *_KeepState flags are the per-panel "show this docked
	// panel again next launch" state: Notepad_plus.cpp:904-929 consults them
	// while replaying the persisted _recentDockedDlgList at startup. Both
	// halves of that restore are the docking-persistence chapter (the
	// <GUIConfig name="Docking"/> reader), so until it lands the flags
	// round-trip through config.xml without a reader — the Function List
	// panel is the first member of the family this port has, and the other
	// seven belong to its panel phases (DocList 46, FAW 47, DocMap 48,
	// ClipHistory 49, project panels 45-46, plugins 60+).
	// _multiInstSetting is read and persisted verbatim, and since Phase 68 it has
	// its reference effect too: "multiInst" forces every launch into its own
	// instance (winmain.cpp:861-869), and "multiInstOnSession" makes only the
	// first launch remember the session — the handoff and the re-exec are
	// NppInstanceHandoff.h and -relaunchWithSessionFile:.
	MultiInstSetting _multiInstSetting = monoInst;
	bool _clipboardHistoryPanelKeepState = false;
	bool _docListKeepState = false;
	bool _charPanelKeepState = false;
	bool _fileBrowserKeepState = false;
	bool _projectPanelKeepState = false;
	bool _docMapKeepState = false;
	bool _funcListKeepState = false;
	bool _pluginPanelKeepState = false;

	// Parameters.h:865-869 — Phase 46: the Document List panel's column and
	// group layout (the "MISC" GUIConfig chapter, Parameters.cpp:7005-7016
	// read / :8151-8155 write). The two *_Without*Column flags are what the
	// panel's right-click "Document List" popup checks (NppCommands.cpp:
	// 1152-1157 — a check means the column is *shown*, i.e. NOT without),
	// _fileSwitcherExtWidth/_fileSwitcherPathWidth are the unscaled column
	// widths the header control persists on HDN_ENDTRACK/
	// HDN_DIVIDERDBLCLICK (VerticalFileSwitcher.cpp:436-446) and
	// _fileSwitcherDisableListViewGroups drops the MAIN_VIEW/SUB_VIEW group
	// bands (VerticalFileSwitcherListView.cpp:160-166).
	bool _fileSwitcherWithoutExtColumn = false;
	int _fileSwitcherExtWidth = 50;
	bool _fileSwitcherWithoutPathColumn = true;
	int _fileSwitcherPathWidth = 50;
	bool _fileSwitcherDisableListViewGroups = false;

	// Parameters.h:885-886 — Phase 41: the MISC sortFunctionList flag the
	// Function List panel applies to a document it lists for the first time
	// (functionListPanel.cpp:347).
	bool _shouldSortFunctionList = false;

	// Parameters.h:879-880 — Phase 50: the two MISC document-peek flags.
	// docPeekOnTab shows the Document Peeker popup (DocumentPeeker, the
	// documentSnapshot port) while the pointer rests on an inactive tab
	// (NppNotification.cpp:700-728 TCN_MOUSEMOVETAB, dismissed at :758-763
	// TCN_MOUSELEAVING); docPeekOnMap makes the same hover show the *other*
	// buffer inside the Document Map instead (DocumentMap::showInMapTemporarily,
	// :729-752, restored at :753-761). Both default to false and both are read
	// at Parameters.cpp:7026-7027 and written at :8159-8160. The Preferences
	// checkboxes that edit them are the Phase-51+ preference dialog.
	bool _isDocPeekOnTab = false;
	bool _isDocPeekOnMap = false;

	// Parameters.h:895 — Phase 47: the MISC isFawSymlinkAllowed flag. When off
	// (the default) the Folder as Workspace panel skips symlinked files while
	// building its tree (fileBrowser.cpp:1157 isSymLink guard, gated on
	// NppParameters::getInstance().isFawSymlinkAllowed()). Read :7038,
	// written :8166.
	bool _isFawSymlinkAllowed = false;

	// Parameters.h:892-893 — Phase 44: the shortcuts.xml integrity check. The
	// reference keys an HMAC-SHA256 over the shortcuts.xml bytes with the machine
	// id (NppHmac.h) and stores the digest in config.xml as
	// <GUIConfig name="shortcutsXmlHMAC" value="..."/> (read :6941-6948, written
	// :8196-8202). _shortcutsOnDiskHmac is recomputed on every load (:1692-1710)
	// and after every writeShortcuts (:5096-5106); running a saved macro or user
	// command compares the two and refuses when they differ
	// (NppCommands.cpp:4337-4381, NppBigSwitch.cpp:1689-1736).
	std::string _shortcutsXmlHmacInConfig;
	std::string _shortcutsOnDiskHmac;

	// Parameters.h:811 — Phase 37: the languages hidden from the Language
	// menu. feedStylerArray appends excluded="yes" external LexerTypes
	// (Parameters.cpp:5294-5300); the config.xml "disabledLangs"/"disabled
	// Menus" chapters (:6616-6664) join the Preferences phases. Factory:
	// empty — the model file ships no excluded entry.
	//
	// Phase 56 makes the chapter live: the "langsExcluded" gr0…gr12 bitmask
	// (read :6581-6717, written :7931-7937 + writeExcludedLangList :8461-8490)
	// fills the types, the menu build resolves _cmdID/_langName exactly like
	// Notepad_plus.cpp:637-648 does from GetMenuString, and Preferences ▸
	// Language moves items in and out of it.
	std::vector<LangMenuItem> _excludedLangList;

	// Parameters.h:812 — Phase 56: Preferences ▸ Language's "Make language
	// menu compact". The reference picks the menu layout once, at init
	// (Notepad_plus.cpp:279-282 removes whichever of the rc's two "&Language"
	// popups is not chosen), which is why the page warns that the change
	// applies on the next launch; the port's menu is built on demand, so the
	// dispatcher keeps the same launch-time snapshot (see
	// NppCommandDispatcher.mm's _langMenuCompactAtLaunch).
	bool _isLangMenuCompact = true;

	// Parameters.h:849-853 — Phase 56: Preferences ▸ Default Directory. The
	// three-way policy (NppConstants.h:150-152 dir_followCurrent/dir_last/
	// dir_userDef) plus the user-defined path and its environment-expanded
	// twin, which is what the working-dir resolution actually uses
	// (NppParameters::setWorkingDir, Parameters.cpp:3184-3196). The buffers
	// keep the reference's MAX_PATH (260) capacity, its truncating copies
	// included (Tier-3 — APFS allows PATH_MAX 1024, the reference's ceiling
	// is what the config.xml round trip and the edit control enforce).
	OpenSaveDirSetting _openSaveDir = dir_followCurrent;
	wchar_t _defaultDir[260]{};
	wchar_t _defaultDirExp[260]{};   // expanded environment variables
	// The reference reads this from config.xml's openSaveDir chapter
	// (lastUsedDirPath, :6887-6891) and never writes it back — its writer
	// (:8071-8078) emits value + defaultDirPath only. dir_last makes the open/
	// save dialogs start there (CustomFileDialog.cpp:988).
	wchar_t _lastUsedDir[260]{};

	// Parameters.h:887 — Phase 38: the "Force ... for all styles" checkboxes
	// of the Style Configurator's Global override section (WordStyleDlg.cpp
	// :432-490 mutate it, performGlobalStyles/setStyle read it). Persisted
	// through the "GlobalOverride" state of the theme file itself is NOT how
	// the reference does it — the flags live in memory only (config.xml has
	// no chapter for them), exactly like Windows.
	NppGlobalOverride _globalOverride;

	// Parameters.h:685-700 (AdvOptDefaults / AdvancedOptions / DarkModeConf) —
	// Phase 38 started this as the theme-name half, Phase 55 completes it as
	// the reference's full DarkModeConf. Tier-3 mapping
	// (docs/PLATFORM_MAPPING.md): the Windows dark-mode colour table and
	// control renderer are replaced by the macOS system appearance, but the
	// config.xml <GUIConfig name="DarkMode"> chapter and the theme resolution
	// it drives (darkThemeName/lightThemeName -> _themeName, reference
	// Parameters.cpp:7046-7147 read / :8221-8270 write) are ported verbatim,
	// because the active theme is a stylers.xml concern, not a UI-chrome one.
	// The enable flag gates which of the two theme names resolves
	// (NppDarkMode::isEnabled()).
	struct DarkMode final
	{
		// The reference's _isEnabledPlugin is true at factory
		// (Parameters.h:696) and the DarkMode chapter never reads or writes
		// it — the plugin-facing NPPM_ISDARKMODEENABLED gate keeps the
		// factory value, which is what a Windows install does too.
		bool _isEnabled = false;      // enable="no" factory (config.xml)
		bool _isEnabledPlugin = true; // Parameters.h:696 — not persisted
		NppDarkMode::ColorTone _colorTone = NppDarkMode::ColorTone::blackTone;
		NppDarkMode::Colors _customColors = NppDarkMode::getDarkModeDefaultColors();

		struct AdvOptions final
		{
			// Parameters.h:676-683 AdvOptDefaults — the per-theme defaults.
			struct Defaults final
			{
				std::wstring _xmlFileName;
				TbIconInfo _tbIconInfo{};
				int _tabIconSet = -1;
				bool _tabUseTheme = false;
			};

			// Parameters.h:685-691 AdvancedOptions — the factory defaults are
			// dark = DarkModeDefault.xml + TB_SMALL + tabIconSet 2 + no theme,
			// light = no theme file + TB_STANDARD + tabIconSet 0 + themed tabs.
			Defaults _darkDefaults  { L"DarkModeDefault.xml",
				TbIconInfo{ toolBarStatusType::TB_SMALL, FluentColor::defaultColor, 0, false }, 2, false };
			Defaults _lightDefaults { L"",
				TbIconInfo{ toolBarStatusType::TB_STANDARD, FluentColor::defaultColor, 0, false }, 0, true };
			bool _enableWindowsMode = false; // enableWindowsMode="no"
		};
		AdvOptions _advOptions;
	};
	DarkMode _darkmode;

	// The theme-name half of this chapter is NOT stored here: the reference
	// keeps it in the engine's runtime AdvancedOptions copy (NppDarkMode.cpp:568-582,
	// setThemeName/getThemeName incl. the "stylers.xml" -> "" quirk), which
	// initAdvancedOptions() pulls from this struct at startup and
	// setAdvancedOptions() pushes back to it on every config.xml write
	// (:655-662). Phase 55 removed the local pair Phase 38 had put here as the
	// engine's stand-in: with the engine present a second copy would only let
	// callers bypass that sync protocol, and the writer's flush would silently
	// undo their writes.

	// Parameters.h:814 — Phase 57: the Print chapter's record (Preferences ▸
	// Print, PrintSubDlg cpp:5231-5597). The printing engine that consumes it
	// (Printer.cpp, IDM_FILE_PRINT) is the Phase-59+ chapter; the page, the
	// state and the chapter live here.
	PrintSettings _printSettings;

	// Parameters.h:783-785 — Phase 57: the Delimiter page's delimiter-selection
	// trio (Preferences ▸ Delimiter, DelimiterSubDlg cpp:6529-6712). The Ctrl +
	// mouse double click itself is the SCN_DOUBLECLICK handler
	// (NppNotification.cpp:229-380, the port's NppEditorView
	// -handleDelimiterSelectionAtPosition:), fed by the same three fields.
	// <GUIConfig name="delimiterSelection"> (reference read
	// Parameters.cpp:6911-6922 / write :8103-8110).
	char _leftmostDelimiter = '(';
	char _rightmostDelimiter = ')';
	bool _delimiterSelectionOnEntireDocument = false;

	// Parameters.h:789 + 795 — Phase 58: the two remaining "Searching"
	// GUIConfig chapter flags (reference read Parameters.cpp:6979-7004 /
	// write :8174-8189). _monospacedFontFindDlg is the Find dialog's font
	// switch (FindReplaceDialog.cpp:1246 — "Need to restart" per the page's
	// own label); _fillDirFieldFromActiveDoc makes the FiF tab seed its
	// Directory field from the active document's folder
	// (FindReplaceDlg.cpp:2925-2932).
	bool _monospacedFontFindDlg = false;
	bool _fillDirFieldFromActiveDoc = false;

	// Parameters.h:757 + 799 — Phase 58: the two MISC-chapter combos.
	// _isMinimizedToTray is the "system tray" combo (TrayIcon chapter,
	// reference read Parameters.cpp:6204-6223 / write :7875-7879) — Tier-4:
	// macOS has no notification-area icon, the value only round-trips
	// config.xml (the Finder/status-item half is Phase 70).
	// _writeTechnologyEngine is the "rendering mode" combo (MISC
	// writeTechnologyEngine attribute, reference read :7020-7023 / write
	// :8157) — Tier-4 likewise (CoreText renders; the DirectWrite engine
	// family is Windows-only), and the page's unavailable-combo quirk below
	// is ported for UI parity.
	int _isMinimizedToTray = sta_none;
	writeTechnologyEngine _writeTechnologyEngine = directWriteTechnology;

	// Parameters.h:766 + 782 + 847 — Phase 58: the Document Switcher pair
	// (TaskList / MRU chapters, reference read :6304-6313 / write :7960-7967)
	// and the titleBar "short" flag (read :6893-6896 / write :8081-8085).
	// _doTaskList makes Ctrl+Tab / Ctrl+Shift+Tab open the TaskListDlg
	// (NppCommands.cpp:4042-4078) whose dark-style variant _styleMRU selects;
	// the dialog window is a later dialog phase, the port keeps the plain
	// walk meanwhile (NppCommandDispatcher.mm's IDC_PREV_DOC/IDC_NEXT_DOC).
	// _shortTitlebar swaps the title bar's path for the bare file name
	// (Notepad_plus.cpp:4375-4381, the port's updateWindowTitleFromBuffer).
	bool _doTaskList = true;
	bool _styleMRU = true;
	bool _shortTitlebar = false;

	// Parameters.h:802-803 + 873 — Phase 58: the Cloud & Link page.
	// _styleURL is the clickable-link mode (URL chapter, reference read
	// :6315-6337 / write :7969-7974) consumed by the hot-spot engine
	// (Notepad_plus.cpp:3696-3782 addHotSpot / :3678-3694 removeAllHotSpot,
	// the SCN_DOUBLECLICK URL branch NppNotification.cpp:374-437 and the
	// IDM_EDIT_COPY_LINK command NppCommands.cpp:540-550). _uriSchemes
	// extends the scheme list (uriCustomizedSchemes chapter, read :6339-6349
	// / write :7976-7982) and is consumed by isUrlSchemeSupported
	// (Notepad_plus.cpp:3401-3415). _cloudPath is never in config.xml
	// (reference comment Parameters.h:873) — it mirrors the <settings>\
	// cloud\choice file, see NppParameters below.
	urlMode _styleURL = urlUnderLineFg;
	std::wstring _uriSchemes = L"svn:// cvs:// git:// imap:// irc:// irc6:// ircs:// ldap:// ldaps:// news: telnet:// gopher:// ssh:// sftp:// smb:// skype: snmp:// spotify: steam:// sms: slack:// chrome:// bitcoin:";
	std::wstring _cloudPath;

	// Parameters.h:833-841 — Phase 58: the Auto-updater combo (the "noUpdate"
	// GUIConfig chapter, reference read Parameters.cpp:6849-6880 / write
	// :7810-7815). The enum order is the autoUpdateMode attribute's int;
	// 15 days between checks is the factory interval. Tier-4: GUP.exe is the
	// Windows updater (Phase 71), so _doesExistUpdater stays false and the
	// page hides its row exactly like a Windows install without updater\.
	enum AutoUpdateMode { autoupdate_disabled, autoupdate_on_startup, autoupdate_on_exit };
	struct AutoUpdateOptions
	{
		AutoUpdateMode _doAutoUpdate = autoupdate_on_startup;
		int _intervalDays = 15;
		Date _nextUpdateDate;
		AutoUpdateOptions(): _nextUpdateDate(Date()) {}
	}
	_autoUpdateOpt;
	bool _doesExistUpdater = false;
};

// Parameters.h:1206-1220 — the Column Editor's persisted state (Phase 30;
// the config.xml <ColumnEditor> chapter, Parameters.cpp:3855-3925 feed +
// :5556-5625 write). The _mainChoice values are activeText/activeNumeric
// (NppConstants.h:166-167); the -1 numeric fields mean "empty field".
struct ColumnEditorParam final
{
	enum class leadingChoice : unsigned char { noneLeading, zeroLeading, spaceLeading };

	bool _mainChoice = activeNumeric;

	std::wstring _insertedTextContent;

	int _initialNum = -1;
	int _increaseNum = -1;
	int _repeatNum = -1;
	NumBase _formatChoice = NumBase::BASE_10; // 0:Dec 1:Hex 2:Oct 3:Bin 4:HexUpperCase
	leadingChoice _leadingChoice = leadingChoice::noneLeading;
};

// ---------------------------------------------------------------------------
// Phase 38 — shlwapi ColorRGBToHLS/ColorHLSToRGB (the Win32 HLS color space:
// H, L, S all 0-240). The reference's HLSColour (Parameters.h:1337-1355)
// converts through these two; the algorithms below are the native ones
// (Windows 95-era shlwapi, as documented/reimplemented by Wine/ReactOS) —
// including the RGB() macro's per-channel byte mask, which makes the
// saturated tab colors wrap exactly like on Windows.
// ---------------------------------------------------------------------------

// shlwapi ConvertHue — verbatim (ReactOS ordinal.c:3431-3443).
inline int nppConvertHue(int wHue, int wMid1, int wMid2)
{
	wHue = wHue > 240 ? wHue - 240 : wHue < 0 ? wHue + 240 : wHue;

	if (wHue > 160)
		return wMid1;
	else if (wHue > 120)
		wHue = 160 - wHue;
	else if (wHue > 40)
		return wMid2;

	return ((wHue * (wMid2 - wMid1) + 20) / 40) + wMid1;
}

// shlwapi ColorHLSToRGB — verbatim (ReactOS ordinal.c:3465-3488). Inputs
// 0-240; the native GET_RGB result can exceed 255 and RGB() truncates it to
// a BYTE — kept (the saturated individual tab colors depend on it).
inline COLORREF nppColorHLSToRGB(int wHue, int wLuminosity, int wSaturation)
{
	if (wSaturation != 0)
	{
		const int wMid2 = wLuminosity > 120
			? wSaturation + wLuminosity - (wSaturation * wLuminosity + 120) / 240
			: ((wSaturation + 240) * wLuminosity + 120) / 240;
		const int wMid1 = wLuminosity * 2 - wMid2;

		const int wRed   = (nppConvertHue(wHue + 80, wMid1, wMid2) * 255 + 120) / 240;
		const int wGreen = (nppConvertHue(wHue,      wMid1, wMid2) * 255 + 120) / 240;
		const int wBlue  = (nppConvertHue(wHue - 80, wMid1, wMid2) * 255 + 120) / 240;

		return (COLORREF)((wRed & 0xFF) | ((wGreen & 0xFF) << 8) | ((wBlue & 0xFF) << 16));
	}

	const int wRed = wLuminosity * 255 / 240;
	return (COLORREF)((wRed & 0xFF) | ((wRed & 0xFF) << 8) | ((wRed & 0xFF) << 16));
}

// shlwapi ColorRGBToHLS — verbatim (ReactOS ordinal.c:3764-3819), including
// the native's hue=160 for the achromatic case and its integer roundings.
inline void nppColorRGBToHLS(COLORREF cRGB, int* pwHue, int* pwLuminance, int* pwSaturation)
{
	const int wR = GetRValue(cRGB);
	const int wG = GetGValue(cRGB);
	const int wB = GetBValue(cRGB);

	const int wMax = std::max(wR, std::max(wG, wB));
	const int wMin = std::min(wR, std::min(wG, wB));

	int wLuminosity = ((wMax + wMin) * 240 + 255) / 510;

	int wHue = 0;
	int wSaturation = 0;

	if (wMax == wMin)
	{
		// Achromatic case — hue is unrepresentable; native returns 160.
		wSaturation = 0;
		wHue = 160;
	}
	else
	{
		const int wDelta = wMax - wMin;

		if (wLuminosity <= 120)
			wSaturation = ((wMax + wMin) / 2 + wDelta * 240) / (wMax + wMin);
		else
			wSaturation = ((510 - wMax - wMin) / 2 + wDelta * 240) / (510 - wMax - wMin);

		const int wRNorm = (wDelta / 2 + wMax * 40 - wR * 40) / wDelta;
		const int wGNorm = (wDelta / 2 + wMax * 40 - wG * 40) / wDelta;
		const int wBNorm = (wDelta / 2 + wMax * 40 - wB * 40) / wDelta;

		if (wR == wMax)
			wHue = wBNorm - wGNorm;
		else if (wG == wMax)
			wHue = 80 + wRNorm - wBNorm;
		else
			wHue = 160 + wGNorm - wRNorm;

		if (wHue < 0)
			wHue += 240;
		else if (wHue > 240)
			wHue -= 240;
	}

	if (pwHue)
		*pwHue = wHue;
	if (pwLuminance)
		*pwLuminance = wLuminosity;
	if (pwSaturation)
		*pwSaturation = wSaturation;
}

// Parameters.h:1337-1355 struct HLSColour — verbatim (WORD -> int; the
// Win32 ColorRGBToHLS/ColorHLSToRGB calls -> the ports above).
struct NppHlsColour
{
	int _hue = 0;
	int _lightness = 0;
	int _saturation = 0;

	NppHlsColour() = default;
	NppHlsColour(int hue, int lightness, int saturation) : _hue(hue), _lightness(lightness), _saturation(saturation) {}
	explicit NppHlsColour(COLORREF rgb) noexcept { nppColorRGBToHLS(rgb, &_hue, &_lightness, &_saturation); }

	void loadFromRGB(COLORREF rgb) { nppColorRGBToHLS(rgb, &_hue, &_lightness, &_saturation); }
	COLORREF toRGB() const { return nppColorHLSToRGB(_hue, _lightness, _saturation); }

	COLORREF toRGB4DarkModeWithTuning(int lightnessMore, int saturationLess) const
	{
		return nppColorHLSToRGB(_hue, _lightness + lightnessMore, _saturation - saturationLess);
	}
	COLORREF toRGB4DarkMod() const { return toRGB4DarkModeWithTuning(50, 20); }
};

// ---------------------------------------------------------------------------
// Phase 38 — Parameters.h:1267-1333 class ThemeSwitcher, verbatim except:
//   * lstrcmp(a,b) == 0  ->  a == b (case-sensitive, same semantics);
//   * the member clear (clearThemeList) is a PORT SEAM — the reference
//     builds the list once per process, the suite re-runs the stylers
//     chapter against redirected dirs (the Phase-37 seam pattern).
// ---------------------------------------------------------------------------
class ThemeSwitcher final
{
	friend class NppParameters;

public:
	void addThemeFromXml(const std::wstring& xmlFullPath) {
		_themeList.push_back(std::pair<std::wstring, std::wstring>(getThemeFromXmlFileName(xmlFullPath.c_str()), xmlFullPath));
	}

	void addDefaultThemeFromXml(const std::wstring& xmlFullPath) {
		_themeList.push_back(std::pair<std::wstring, std::wstring>(_defaultThemeLabel, xmlFullPath));
	}

	// Parameters.cpp:902-909 — PathFindFileName + PathRemoveExtension.
	static std::wstring getThemeFromXmlFileName(const wchar_t* xmlFullPath);

	std::wstring getXmlFilePathFromThemeName(const wchar_t* themeName) const {
		// The reference's inverted guard is kept (returns the path only for
		// an EMPTY theme name; callers never pass one — dead branch).
		if (!themeName || themeName[0])
			return std::wstring();
		std::wstring themePath = _stylesXmlPath;
		return themePath;
	}

	bool themeNameExists(const wchar_t* themeName) {
		for (size_t i = 0; i < _themeList.size(); ++i)
		{
			auto& themeNameOnList = getElementFromIndex(i).first;
			if (themeNameOnList == themeName)
				return true;
		}
		return false;
	}

	size_t size() const { return _themeList.size(); }

	std::pair<std::wstring, std::wstring>& getElementFromIndex(size_t index) {
		assert(index < _themeList.size());
		return _themeList[index];
	}

	void setThemeDirPath(const std::wstring& themeDirPath) { _themeDirPath = themeDirPath; }
	const std::wstring& getThemeDirPath() const { return _themeDirPath; }

	const std::wstring& getDefaultThemeLabel() const { return _defaultThemeLabel; }

	std::wstring getSavePathFrom(const std::wstring& path) const {
		const auto iter = _themeStylerSavePath.find(path);
		if (iter == _themeStylerSavePath.end())
		{
			return L"";
		}
		else
		{
			return iter->second;
		}
	}

	void addThemeStylerSavePath(const std::wstring& key, const std::wstring& val) {
		_themeStylerSavePath[key] = val;
	}

	// PORT SEAM (Phase 38): see header comment.
	void clearThemeList() { _themeList.clear(); _themeStylerSavePath.clear(); }

private:
	std::vector<std::pair<std::wstring, std::wstring>> _themeList;
	std::map<std::wstring, std::wstring> _themeStylerSavePath;
	std::wstring _themeDirPath;
	const std::wstring _defaultThemeLabel = L"Default (stylers.xml)";
	std::wstring _stylesXmlPath;
};


// ---------------------------------------------------------------------------
// Phase 61 — Parameters.h:1221-1264 class LocalizationSwitcher, verbatim
// except:
//   * ::PathFindFileNameW → nppPathFindFileName (Tier-2);
//   * ::CopyFileW(..., FALSE) → copyModelFile (the file-static stream copy
//     in Parameters.cpp — bFailIfExists FALSE is its plain behavior);
//   * ::_wcsicmp → the port's own _wcsicmp (NppBaseTypes.h), same semantics;
//   * the member clear (clearLanguageList) is a PORT SEAM — the reference
//     builds the list once per process (the boot scan runs once), the suite
//     re-runs the bootstrap against redirected dirs (the Phase-38
//     clearThemeList pattern).
// The list heads with whatever <nppDir>/localization/*.xml the scan finds;
// the shipped install scans exactly english.xml (verified against the live
// reference), which is why the reference combo shows the single "English"
// entry. localizationDefs (localizationString.h, the name ↔ file table) is
// defined in Parameters.cpp next to the methods, like the reference's
// Parameters.cpp:65 include of localizationString.h.
// ---------------------------------------------------------------------------
class LocalizationSwitcher final
{
	friend class NppParameters;

public:
	struct LocalizationDefinition
	{
		const wchar_t *_langName = nullptr;
		const wchar_t *_xmlFileName = nullptr;
	};

	bool addLanguageFromXml(const std::wstring& xmlFullPath);
	static std::wstring getLangFromXmlFileName(const wchar_t* fn);

	std::wstring getXmlFilePathFromLangName(const wchar_t *langName) const;
	bool switchToLang(const wchar_t *lang2switch) const;

	size_t size() const
	{
		return _localizationList.size();
	}

	std::pair<std::wstring, std::wstring> getElementFromIndex(size_t index) const
	{
		if (index >= _localizationList.size())
			return std::pair<std::wstring, std::wstring>(std::wstring(), std::wstring());
		return _localizationList[index];
	}

	void setFileName(const char *fn)
	{
		if (fn)
			_fileName = fn;
	}

	const std::string& getFileName() const
	{
		return _fileName;
	}

	// PORT SEAM (Phase 61): see header comment.
	void clearLanguageList() { _localizationList.clear(); }

private:
	std::vector< std::pair< std::wstring, std::wstring > > _localizationList;
	std::wstring _nativeLangPath;
	std::string _fileName;
};


// ---------------------------------------------------------------------------
// Phase 39 — UserLangContainer (Parameters.h:1031-1130, verbatim logic).
// PORT SEAM: the reference keeps the members private behind
// friend class Notepad_plus/ScintillaEditView/NppParameters (Parameters.h
// :1121-1125); the port's Cocoa dialogs are ObjC classes that cannot be
// C++ friends, so the members are public (the same in-memory data the
// reference's friends read/write directly). The copy ctor/assignment keep
// the reference's STYLE_NOT_USED -> black/white normalization verbatim.
// ---------------------------------------------------------------------------
class UserLangContainer final
{
public:
	UserLangContainer() noexcept :_name(L"new user define"), _ext(L""), _udlVersion(""), _isDarkModeTheme(false) {}

	explicit UserLangContainer(const wchar_t* name, const wchar_t* ext, const char* udlVer, bool isDarkModeTheme) noexcept
		: _name(name), _ext(ext), _udlVersion(udlVer), _isDarkModeTheme(isDarkModeTheme), _isUnset(true) {}

	UserLangContainer(const UserLangContainer& ulc) noexcept
		: _styles(ulc._styles),
		_name(ulc._name),
		_ext(ulc._ext),
		_udlVersion(ulc._udlVersion),
		_forcePureLC(ulc._forcePureLC),
		_decimalSeparator(ulc._decimalSeparator),
		_isCaseIgnored(ulc._isCaseIgnored),
		_allowFoldOfComments(ulc._allowFoldOfComments),
		_foldCompact(ulc._foldCompact),
		_isDarkModeTheme(ulc._isDarkModeTheme),
		_isUnset(ulc._isUnset)
	{
		for (NppStyle& st : _styles)
		{
			if (st._bgColor == static_cast<COLORREF>(STYLE_NOT_USED))
				st._bgColor = white;
			if (st._fgColor == static_cast<COLORREF>(STYLE_NOT_USED))
				st._fgColor = black;
		}

		for (int i = 0; i < SCE_USER_KWLIST_TOTAL; ++i)
		{
			_keywordLists[i] = ulc._keywordLists[i];
		}

		for (int i = 0; i < SCE_USER_TOTAL_KEYWORD_GROUPS; ++i)
		{
			_isPrefix[i] = ulc._isPrefix[i];
		}
	}

	UserLangContainer & operator = (const UserLangContainer & ulc)
	{
		if (this != &ulc)
		{
			this->_styles = ulc._styles;
			this->_name = ulc._name;
			this->_ext = ulc._ext;
			this->_udlVersion = ulc._udlVersion;
			this->_forcePureLC = ulc._forcePureLC;
			this->_decimalSeparator = ulc._decimalSeparator;
			this->_isCaseIgnored = ulc._isCaseIgnored;
			this->_allowFoldOfComments = ulc._allowFoldOfComments;
			this->_foldCompact = ulc._foldCompact;
			this->_isDarkModeTheme = ulc._isDarkModeTheme;
			this->_isUnset = ulc._isUnset;
			for (NppStyle & st : this->_styles)
			{
				if (st._bgColor == static_cast<COLORREF>(-1))
					st._bgColor = white;
				if (st._fgColor == static_cast<COLORREF>(-1))
					st._fgColor = black;
			}

			for (int i = 0 ; i < SCE_USER_KWLIST_TOTAL ; ++i)
				this->_keywordLists[i] = ulc._keywordLists[i];

			for (int i = 0 ; i < SCE_USER_TOTAL_KEYWORD_GROUPS ; ++i)
				_isPrefix[i] = ulc._isPrefix[i];
		}
		return *this;
	}

	// Parameters.cpp:9580-9602 — seed fg/bg from the live "Default Style"
	// colors once, background "transparent" (COLORSTYLE_FOREGROUND only).
	void startAtTheme();

	const wchar_t* getName() const { return _name.c_str(); }
	const wchar_t* getExtention() const { return _ext.c_str(); }
	const char* getUdlVersion() const { return _udlVersion.c_str(); }

	NppStyleArray _styles;          // the reference's private StyleArray
	std::wstring _name;
	std::wstring _ext;
	std::string _udlVersion;

	std::string _keywordLists[SCE_USER_KWLIST_TOTAL];
	bool _isPrefix[SCE_USER_TOTAL_KEYWORD_GROUPS] = { false };

	int  _forcePureLC = PURE_LC_NONE;
	int _decimalSeparator = DECSEP_DOT;
	bool _isCaseIgnored = false;
	bool _allowFoldOfComments = false;
	bool _foldCompact = false;
	bool _isDarkModeTheme = false;
	bool _isUnset = true;
};

// ---------------------------------------------------------------------------
// Phase 39 — GlobalMappers (UserDefineDialog.h:42-243 + .cpp:57-63), the
// keyword/style/nesting/dialog/lexer-id tables the UDL chapter keys on.
// Verbatim including the three-pass "newer string overwrites older" build
// (unordered_map iteration order is irrelevant — every pass fully
// overwrites the ids it touches, same as the reference). The reference
// hosts the class in UserDefineDialog.h; the port hosts it here because
// NppParameters (feedUser* / insertUserLang2Tree) and NppAppDefaults
// (nppGetUdlStyleName) need it without the dialog header.
// ---------------------------------------------------------------------------
class GlobalMappers
{
public:

	std::unordered_map<std::string, int> keywordIdMapper;
	std::unordered_map<int, std::string> keywordNameMapper;

	std::unordered_map<std::string, int> styleIdMapper;
	std::unordered_map<int, std::string> styleNameMapper;

	std::unordered_map<std::string, int> temp;
	std::unordered_map<std::string, int>::iterator iter;

	std::unordered_map<int, int> nestingMapper;
	std::unordered_map<int, int> dialogMapper;
	std::unordered_map<int, std::string> setLexerMapper;

	// only default constructor is needed
	GlobalMappers()
	{
		// pre 2.0
		temp["Operators"]                     = SCE_USER_KWLIST_OPERATORS1;
		temp["Folder+"]                       = SCE_USER_KWLIST_FOLDERS_IN_CODE1_OPEN;
		temp["Folder-"]                       = SCE_USER_KWLIST_FOLDERS_IN_CODE1_CLOSE;
		temp["Words1"]                        = SCE_USER_KWLIST_KEYWORDS1;
		temp["Words2"]                        = SCE_USER_KWLIST_KEYWORDS2;
		temp["Words3"]                        = SCE_USER_KWLIST_KEYWORDS3;
		temp["Words4"]                        = SCE_USER_KWLIST_KEYWORDS4;

		// in case of duplicate entries, newer string should overwrite old one !
		for (iter = temp.begin(); iter != temp.end(); ++iter)
			keywordNameMapper[iter->second] = iter->first;
		keywordIdMapper.insert(temp.begin(), temp.end());
		temp.clear();

		// 2.0
		temp["Comments"]                      = SCE_USER_KWLIST_COMMENTS;
		temp["Numbers, additional"]           = SCE_USER_KWLIST_NUMBER_RANGE;
		temp["Numbers, prefixes"]             = SCE_USER_KWLIST_NUMBER_PREFIX2;
		temp["Numbers, extras with prefixes"] = SCE_USER_KWLIST_NUMBER_EXTRAS2;
		temp["Numbers, suffixes"]             = SCE_USER_KWLIST_NUMBER_SUFFIX2;
		temp["Operators1"]                    = SCE_USER_KWLIST_OPERATORS1;
		temp["Operators2"]                    = SCE_USER_KWLIST_OPERATORS2;
		temp["Folders in code1, open"]        = SCE_USER_KWLIST_FOLDERS_IN_CODE1_OPEN;
		temp["Folders in code1, middle"]      = SCE_USER_KWLIST_FOLDERS_IN_CODE1_MIDDLE;
		temp["Folders in code1, close"]       = SCE_USER_KWLIST_FOLDERS_IN_CODE1_CLOSE;
		temp["Folders in code2, open"]        = SCE_USER_KWLIST_FOLDERS_IN_CODE2_OPEN;
		temp["Folders in code2, middle"]      = SCE_USER_KWLIST_FOLDERS_IN_CODE2_MIDDLE;
		temp["Folders in code2, close"]       = SCE_USER_KWLIST_FOLDERS_IN_CODE2_CLOSE;
		temp["Folders in comment, open"]      = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_OPEN;
		temp["Folders in comment, middle"]    = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_MIDDLE;
		temp["Folders in comment, close"]     = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_CLOSE;
		temp["Keywords1"]                     = SCE_USER_KWLIST_KEYWORDS1;
		temp["Keywords2"]                     = SCE_USER_KWLIST_KEYWORDS2;
		temp["Keywords3"]                     = SCE_USER_KWLIST_KEYWORDS3;
		temp["Keywords4"]                     = SCE_USER_KWLIST_KEYWORDS4;
		temp["Keywords5"]                     = SCE_USER_KWLIST_KEYWORDS5;
		temp["Keywords6"]                     = SCE_USER_KWLIST_KEYWORDS6;
		temp["Keywords7"]                     = SCE_USER_KWLIST_KEYWORDS7;
		temp["Keywords8"]                     = SCE_USER_KWLIST_KEYWORDS8;
		temp["Delimiters"]                    = SCE_USER_KWLIST_DELIMITERS;

		// in case of duplicate entries, newer string should overwrite old one !
		for (iter = temp.begin(); iter != temp.end(); ++iter)
			keywordNameMapper[iter->second] = iter->first;
		keywordIdMapper.insert(temp.begin(), temp.end());
		temp.clear();

		// 2.1
		temp["Numbers, prefix1"]              = SCE_USER_KWLIST_NUMBER_PREFIX1;
		temp["Numbers, prefix2"]              = SCE_USER_KWLIST_NUMBER_PREFIX2;
		temp["Numbers, extras1"]              = SCE_USER_KWLIST_NUMBER_EXTRAS1;
		temp["Numbers, extras2"]              = SCE_USER_KWLIST_NUMBER_EXTRAS2;
		temp["Numbers, suffix1"]              = SCE_USER_KWLIST_NUMBER_SUFFIX1;
		temp["Numbers, suffix2"]              = SCE_USER_KWLIST_NUMBER_SUFFIX2;
		temp["Numbers, range"]                = SCE_USER_KWLIST_NUMBER_RANGE;

		// in case of duplicate entries, newer string should overwrite old one !
		for (iter = temp.begin(); iter != temp.end(); ++iter)
			keywordNameMapper[iter->second] = iter->first;
		keywordIdMapper.insert(temp.begin(), temp.end());
		temp.clear();

		// pre 2.0
		temp["FOLDEROPEN"]           = SCE_USER_STYLE_FOLDER_IN_CODE1;
		temp["FOLDERCLOSE"]          = SCE_USER_STYLE_FOLDER_IN_CODE1;
		temp["KEYWORD1"]             = SCE_USER_STYLE_KEYWORD1;
		temp["KEYWORD2"]             = SCE_USER_STYLE_KEYWORD2;
		temp["KEYWORD3"]             = SCE_USER_STYLE_KEYWORD3;
		temp["KEYWORD4"]             = SCE_USER_STYLE_KEYWORD4;
		temp["COMMENT"]              = SCE_USER_STYLE_COMMENT;
		temp["COMMENT LINE"]         = SCE_USER_STYLE_COMMENTLINE;
		temp["NUMBER"]               = SCE_USER_STYLE_NUMBER;
		temp["OPERATOR"]             = SCE_USER_STYLE_OPERATOR;
		temp["DELIMINER1"]           = SCE_USER_STYLE_DELIMITER1;
		temp["DELIMINER2"]           = SCE_USER_STYLE_DELIMITER2;
		temp["DELIMINER3"]           = SCE_USER_STYLE_DELIMITER3;

		// in case of duplicate entries, newer string should overwrite old one !
		for (iter = temp.begin(); iter != temp.end(); ++iter)
			styleNameMapper[iter->second] = iter->first;
		styleIdMapper.insert(temp.begin(), temp.end());
		temp.clear();

		// post 2.0
		temp["DEFAULT"]              = SCE_USER_STYLE_DEFAULT;
		temp["COMMENTS"]             = SCE_USER_STYLE_COMMENT;
		temp["LINE COMMENTS"]        = SCE_USER_STYLE_COMMENTLINE;
		temp["NUMBERS"]              = SCE_USER_STYLE_NUMBER;
		temp["KEYWORDS1"]            = SCE_USER_STYLE_KEYWORD1;
		temp["KEYWORDS2"]            = SCE_USER_STYLE_KEYWORD2;
		temp["KEYWORDS3"]            = SCE_USER_STYLE_KEYWORD3;
		temp["KEYWORDS4"]            = SCE_USER_STYLE_KEYWORD4;
		temp["KEYWORDS5"]            = SCE_USER_STYLE_KEYWORD5;
		temp["KEYWORDS6"]            = SCE_USER_STYLE_KEYWORD6;
		temp["KEYWORDS7"]            = SCE_USER_STYLE_KEYWORD7;
		temp["KEYWORDS8"]            = SCE_USER_STYLE_KEYWORD8;
		temp["OPERATORS"]            = SCE_USER_STYLE_OPERATOR;
		temp["FOLDER IN CODE1"]      = SCE_USER_STYLE_FOLDER_IN_CODE1;
		temp["FOLDER IN CODE2"]      = SCE_USER_STYLE_FOLDER_IN_CODE2;
		temp["FOLDER IN COMMENT"]    = SCE_USER_STYLE_FOLDER_IN_COMMENT;
		temp["DELIMITERS1"]          = SCE_USER_STYLE_DELIMITER1;
		temp["DELIMITERS2"]          = SCE_USER_STYLE_DELIMITER2;
		temp["DELIMITERS3"]          = SCE_USER_STYLE_DELIMITER3;
		temp["DELIMITERS4"]          = SCE_USER_STYLE_DELIMITER4;
		temp["DELIMITERS5"]          = SCE_USER_STYLE_DELIMITER5;
		temp["DELIMITERS6"]          = SCE_USER_STYLE_DELIMITER6;
		temp["DELIMITERS7"]          = SCE_USER_STYLE_DELIMITER7;
		temp["DELIMITERS8"]          = SCE_USER_STYLE_DELIMITER8;

		// in case of duplicate entries, newer string should overwrite old one !
		for (iter = temp.begin(); iter != temp.end(); ++iter)
			styleNameMapper[iter->second] = iter->first;
		styleIdMapper.insert(temp.begin(), temp.end());
		temp.clear();

		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER1]      = SCE_USER_MASK_NESTING_DELIMITER1;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER2]      = SCE_USER_MASK_NESTING_DELIMITER2;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER3]      = SCE_USER_MASK_NESTING_DELIMITER3;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER4]      = SCE_USER_MASK_NESTING_DELIMITER4;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER5]      = SCE_USER_MASK_NESTING_DELIMITER5;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER6]      = SCE_USER_MASK_NESTING_DELIMITER6;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER7]      = SCE_USER_MASK_NESTING_DELIMITER7;
		nestingMapper[IDC_STYLER_CHECK_NESTING_DELIMITER8]      = SCE_USER_MASK_NESTING_DELIMITER8;
		nestingMapper[IDC_STYLER_CHECK_NESTING_COMMENT]         = SCE_USER_MASK_NESTING_COMMENT;
		nestingMapper[IDC_STYLER_CHECK_NESTING_COMMENT_LINE]    = SCE_USER_MASK_NESTING_COMMENT_LINE;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD1]        = SCE_USER_MASK_NESTING_KEYWORD1;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD2]        = SCE_USER_MASK_NESTING_KEYWORD2;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD3]        = SCE_USER_MASK_NESTING_KEYWORD3;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD4]        = SCE_USER_MASK_NESTING_KEYWORD4;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD5]        = SCE_USER_MASK_NESTING_KEYWORD5;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD6]        = SCE_USER_MASK_NESTING_KEYWORD6;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD7]        = SCE_USER_MASK_NESTING_KEYWORD7;
		nestingMapper[IDC_STYLER_CHECK_NESTING_KEYWORD8]        = SCE_USER_MASK_NESTING_KEYWORD8;
		nestingMapper[IDC_STYLER_CHECK_NESTING_OPERATORS1]      = SCE_USER_MASK_NESTING_OPERATORS1;
		nestingMapper[IDC_STYLER_CHECK_NESTING_OPERATORS2]      = SCE_USER_MASK_NESTING_OPERATORS2;
		nestingMapper[IDC_STYLER_CHECK_NESTING_NUMBERS]         = SCE_USER_MASK_NESTING_NUMBERS;

		dialogMapper[IDC_NUMBER_PREFIX1_EDIT]           = SCE_USER_KWLIST_NUMBER_PREFIX1;
		dialogMapper[IDC_NUMBER_PREFIX2_EDIT]           = SCE_USER_KWLIST_NUMBER_PREFIX2;
		dialogMapper[IDC_NUMBER_EXTRAS1_EDIT]           = SCE_USER_KWLIST_NUMBER_EXTRAS1;
		dialogMapper[IDC_NUMBER_EXTRAS2_EDIT]           = SCE_USER_KWLIST_NUMBER_EXTRAS2;
		dialogMapper[IDC_NUMBER_SUFFIX1_EDIT]           = SCE_USER_KWLIST_NUMBER_SUFFIX1;
		dialogMapper[IDC_NUMBER_SUFFIX2_EDIT]           = SCE_USER_KWLIST_NUMBER_SUFFIX2;
		dialogMapper[IDC_NUMBER_RANGE_EDIT]             = SCE_USER_KWLIST_NUMBER_RANGE;

		dialogMapper[IDC_FOLDER_IN_CODE1_OPEN_EDIT]     = SCE_USER_KWLIST_FOLDERS_IN_CODE1_OPEN;
		dialogMapper[IDC_FOLDER_IN_CODE1_MIDDLE_EDIT]   = SCE_USER_KWLIST_FOLDERS_IN_CODE1_MIDDLE;
		dialogMapper[IDC_FOLDER_IN_CODE1_CLOSE_EDIT]    = SCE_USER_KWLIST_FOLDERS_IN_CODE1_CLOSE;
		dialogMapper[IDC_FOLDER_IN_CODE2_OPEN_EDIT]     = SCE_USER_KWLIST_FOLDERS_IN_CODE2_OPEN;
		dialogMapper[IDC_FOLDER_IN_CODE2_MIDDLE_EDIT]   = SCE_USER_KWLIST_FOLDERS_IN_CODE2_MIDDLE;
		dialogMapper[IDC_FOLDER_IN_CODE2_CLOSE_EDIT]    = SCE_USER_KWLIST_FOLDERS_IN_CODE2_CLOSE;
		dialogMapper[IDC_FOLDER_IN_COMMENT_OPEN_EDIT]   = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_OPEN;
		dialogMapper[IDC_FOLDER_IN_COMMENT_MIDDLE_EDIT] = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_MIDDLE;
		dialogMapper[IDC_FOLDER_IN_COMMENT_CLOSE_EDIT]  = SCE_USER_KWLIST_FOLDERS_IN_COMMENT_CLOSE;

		dialogMapper[IDC_KEYWORD1_EDIT]                 = SCE_USER_KWLIST_KEYWORDS1;
		dialogMapper[IDC_KEYWORD2_EDIT]                 = SCE_USER_KWLIST_KEYWORDS2;
		dialogMapper[IDC_KEYWORD3_EDIT]                 = SCE_USER_KWLIST_KEYWORDS3;
		dialogMapper[IDC_KEYWORD4_EDIT]                 = SCE_USER_KWLIST_KEYWORDS4;
		dialogMapper[IDC_KEYWORD5_EDIT]                 = SCE_USER_KWLIST_KEYWORDS5;
		dialogMapper[IDC_KEYWORD6_EDIT]                 = SCE_USER_KWLIST_KEYWORDS6;
		dialogMapper[IDC_KEYWORD7_EDIT]                 = SCE_USER_KWLIST_KEYWORDS7;
		dialogMapper[IDC_KEYWORD8_EDIT]                 = SCE_USER_KWLIST_KEYWORDS8;

		setLexerMapper[SCE_USER_KWLIST_COMMENTS]                = "userDefine.comments";
		setLexerMapper[SCE_USER_KWLIST_DELIMITERS]              = "userDefine.delimiters";
		setLexerMapper[SCE_USER_KWLIST_OPERATORS1]              = "userDefine.operators1";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_PREFIX1]          = "userDefine.numberPrefix1";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_PREFIX2]          = "userDefine.numberPrefix2";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_EXTRAS1]          = "userDefine.numberExtras1";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_EXTRAS2]          = "userDefine.numberExtras2";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_SUFFIX1]          = "userDefine.numberSuffix1";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_SUFFIX2]          = "userDefine.numberSuffix2";
		setLexerMapper[SCE_USER_KWLIST_NUMBER_RANGE]            = "userDefine.numberRange";
		setLexerMapper[SCE_USER_KWLIST_FOLDERS_IN_CODE1_OPEN]   = "userDefine.foldersInCode1Open";
		setLexerMapper[SCE_USER_KWLIST_FOLDERS_IN_CODE1_MIDDLE] = "userDefine.foldersInCode1Middle";
		setLexerMapper[SCE_USER_KWLIST_FOLDERS_IN_CODE1_CLOSE]  = "userDefine.foldersInCode1Close";
	}
};

// UserDefineDialog.cpp:57-63 — the Meyers-singleton accessor, verbatim.
GlobalMappers & globalMappper();

// Parameters.h:1357-1367 — UdlXmlFileState, verbatim (the per-XML-file UDL
// bookkeeping: doc, path, dirty flag, "in userDefineLang.xml" flag and the
// [first,last) range of _userLangArray entries it owns).
struct UdlXmlFileState final {
	NppXml::Document _udlXmlDoc = nullptr;
	std::wstring _path;
	bool _isDirty = false;
	bool _isInDefaultSharedContainer = false;
	std::pair<unsigned char, unsigned char> _indexRange;

	UdlXmlFileState(NppXml::Document doc, const std::wstring& path, bool isDirty, bool isInDefaultSharedContainer, std::pair<unsigned char, unsigned char> range) noexcept
		: _udlXmlDoc(doc), _path(path), _isDirty(isDirty), _isInDefaultSharedContainer(isInDefaultSharedContainer), _indexRange(range) {}
};

class NppParameters final
{
public:
	// Parameters.h:1415-1419 — verbatim.
	struct XmlDocPath final
	{
		NppXml::Document _doc{};
		std::wstring _path;
	};

	// Tier-3: the reference resolves the singleton through a pointer set in
	// winmain; a Meyers singleton is the same lifecycle for a single-window
	// app (constructed on first use, destroyed at exit).
	static NppParameters& getInstance() {
		static NppParameters instance;
		return instance;
	}

	// load() — the config.xml chapter of NppParameters::load()
	// (Parameters.cpp:1493-1519). The user directory is read from
	// nppAppDefaults()._userPath (Tier-2: ~/Library/Application Support/
	// Notepad++ replaces %APPDATA%\Notepad++; resolved App-side at startup).
	// Tier-4 dropped: localConf.xml portable mode, cloud-settings choice,
	// NPP settings-dir cmdline arg, CopyFile(config.model.xml) bootstrap —
	// the model template is installer-generated, not in the source repo; a
	// missing config.xml starts from the reference's own load-fail branch
	// (fresh document + XML declaration).
	void load();

	bool getUserParametersFromXmlTree();
	void feedFileListParameters(const NppXml::Element& element);

	bool writeRecentFileHistorySettings(int nbMaxFile = -1);
	bool writeHistory(const wchar_t *fullpath);

	// Parameters.h:1493-1495 + 1500-1515 — recent-file accessors, verbatim
	// (getLRFile indexes unbounded like the reference — callers loop
	// i < getNbLRFile()).
	int getNbLRFile() const { return _nbRecentFile; }

	// Port seam: the reference process calls load() exactly once per run, so
	// its feed* functions never reset the in-memory file list between loads.
	// The Phase-21 suite (and the future Preferences reload path) load
	// config.xml repeatedly in one process — clear first so each load's view
	// of <History> stands alone.
	void resetLRFileList() {
		for (auto& f : _LRFileList)
			f.reset(nullptr);
		_nbRecentFile = 0;
	}

	std::wstring* getLRFile(int index) const {
		return _LRFileList[index].get();
	}

	void setNbMaxRecentFile(UINT nb) {
		_nbMaxRecentFile = nb;
	}

	UINT getNbMaxRecentFile() const { return _nbMaxRecentFile; }

	void setPutRecentFileInSubMenu(bool doSubmenu) {
		_putRecentFileInSubMenu = doSubmenu;
	}

	bool putRecentFileInSubMenu() const { return _putRecentFileInSubMenu; }

	void setRecentFileCustomLength(int len) {
		_recentFileCustomLength = len;
	}

	int getRecentFileCustomLength() const { return _recentFileCustomLength; }

	// Parameters.h:1973 — save the live config.xml document back to disk.
	void saveConfig_xml() const;

	// -----------------------------------------------------------------------
	// Phase 41 — the command-line export switches (Parameters.h:1667-1670).
	// `-export=functionList` makes the startup chain send
	// NPPM_INTERNAL_EXPORTFUNCLISTANDQUIT (Notepad_plus_Window.cpp:448), which
	// launches the Function List panel, serializes it next to the document as
	// <file>.result.json and quits (NppBigSwitch.cpp:787-797). The flag parser
	// itself (winmain.cpp:377/744/851 FLAG_FUNCLSTEXPORT) is the Phase-65
	// command-line chapter; the setter/getter pair is ported now so the export
	// logic below is 1:1 and testable.
	// -----------------------------------------------------------------------

	void setFunctionListExportBoolean(bool doIt) {
		_doFunctionListExport = doIt;
	}
	bool doFunctionListExport() const { return _doFunctionListExport; }

	// -----------------------------------------------------------------------
	// Phase 68 — the rest of the command-line chapter (Parameters.h:1603-1610,
	// :1672-1675, :1769-1773, :1849-1850, :1865, :1899 + the winmain.cpp
	// call sites). The `-export=functionList` pair above was ported in Phase 41
	// with the export logic; the parser that feeds all of these is
	// NppCmdLine.cpp (Phase 68).
	//
	// setCmdlineParam is the receiver's side of the handoff: the second
	// instance's DTO replaces this instance's copy (NppBigSwitch.cpp:928), which
	// is what makes a hand-off run's `-ro`/`-l`/`-n`/`-c`/`-p`/`-openSession`/
	// `-openFoldersAsWorkspace`/`-monitor` apply to the files it asked for.
	// -----------------------------------------------------------------------

	void setCmdlineParam(const CmdLineParamsDTO & cmdLineParams) {
		_cmdLineParams = cmdLineParams;
	}

	const CmdLineParamsDTO& getCmdLineParams() const { return _cmdLineParams; }

	const std::wstring& getCmdLineString() const { return _cmdLineString; }
	void setCmdLineString(const std::wstring& str) { _cmdLineString = str; }

	// Parameters.h:1672-1675 — the `-quickPrint` flag. Notepad_plus_Window.cpp:
	// 449-450 turns it into NPPM_INTERNAL_PRNTANDQUIT and :392-395 hides the
	// window while it runs.
	void setPrintAndExitBoolean(bool doIt) {
		_doPrintAndExit = doIt;
	}
	bool doPrintAndExit() const { return _doPrintAndExit; }

	// Parameters.h:1881-1882 + :1933 — `-monitoringMode` (winmain.cpp:762, applied
	// at Notepad_plus_Window.cpp:177-178). ONE reader, and it is not the
	// command-line file list: NppIO.cpp:466, the tail of doOpen's
	// non-snapshot branch, monitors EVERY file this process opens while the flag is
	// on — the difference between "watch the files I named on the command line"
	// (`-monitor`, carried per file by loadCommandlineParams) and "watch everything
	// this window ever opens". It is a process-lifetime switch: nothing turns it
	// back off, and it is deliberately not persisted to config.xml.
	void setMonitoringModeOn() { _isMonitoringMode = true; }
	bool isMonitoringMode() const { return _isMonitoringMode; }

	// Parameters.h:1769-1773 — the `-titleAdd=` string, appended by
	// Notepad_plus::setTitle (Notepad_plus.cpp:4390-4396) as " - <text>".
	void setTitleBarAdd(const std::wstring& titleAdd) {
		_titleBarAdditional = titleAdd;
	}

	const std::wstring& getTitleBarAdd() const { return _titleBarAdditional; }

	// Parameters.h:1765-1767 — the `-settingsDir=` override, applied inside
	// load() (Parameters.cpp:1408-1424) as the FIRST priority of the user
	// directory ladder, ahead of the portable and per-user candidates.
	void setCmdSettingsDir(const std::wstring& settingsDir) {
		_cmdSettingsDir = settingsDir;
	}

	// Port seam (no reference twin; the reference has no reason to ask): the
	// startup QA suite neutralizes the command-line settings dir for its own
	// duration, because load() re-applies it to _userPath and would undo every
	// block's own temp tree. Neutralizing it means saving it — see
	// -[AppDelegate _runEditorSelfTests].
	const std::wstring& getCmdSettingsDir() const {
		return _cmdSettingsDir;
	}

	// Parameters.h:1697 (+ the isAsNotepadStyle() twin at :1785, which the Debug
	// Info dialog reads) — Notepad-compatibility mode. NOT a command-line flag:
	// the reference turns it on when the module directory ships `asNotepad.xml`
	// (Parameters.cpp:1174-1178, `notepadStyleFile` at :76), and winmain.cpp:854-858
	// then forces a private instance with no tab bar and no session — the shape of
	// "a Notepad replacement", where every launch is its own editor. The port's
	// module directory is the bundle's Resources folder (Phase 35), so the file is
	// simply a file the user (or a QA run) may put there.
	bool asNotepadStyle() const { return _asNotepadStyle; }
	bool isAsNotepadStyle() const { return _asNotepadStyle; }

	// -----------------------------------------------------------------------
	// PORT SEAM (Phase 68): the plain (non-localized) message box.
	//
	// The reference reaches this box as NppDarkMode::darkMessageBoxW, not as the
	// speaker's messageBox, because the speaker cannot exist yet: its own comment
	// at Parameters.cpp:1410-1412 explains that _pNativeLangSpeaker is created
	// only after _userPath is determined, since nativeLang.xml is read from
	// _userPath. So the port cannot route this through NativeLangSpeaker's
	// LangMessageBoxHandler either, and the box must still be a real box when the
	// user gets it. A null handler means "no window server is listening" (the
	// suite, a headless run) and the box is skipped — the same convention every
	// other box in this file already follows.
	// -----------------------------------------------------------------------
	using PlainMessageBoxHandler = std::function<void (const std::wstring& text,
	                                                   const std::wstring& title)>;

	void setPlainMessageBoxHandler(PlainMessageBoxHandler handler) {
		_plainMsgBoxHandler = std::move(handler);
	}

	// Parameters.cpp:1946-1970 — the second instance calls this on winmain.cpp:
	// 903, just before it hands its files to the first one, so the process that
	// is about to exit cannot write config.xml / session.xml / stylers.xml on
	// its way out. Every save* method is guarded by `if (_doc)` (see
	// saveConfig_xml, Parameters.cpp:1973-1976), so releasing the parsed
	// documents is what disables the whole exit-time write set.
	//
	// Tier-1 drop: the reference's last statement is `delete
	// getInstancePointer()` — its singleton is a raw pointer. The port's
	// getInstance() returns a function-local static (Parameters.h:1593-1596),
	// which C++ destroys at exit; the exiting process never reaches a save
	// anyway, and destroying the singleton here would leave the app's own
	// references dangling. The documents are the part that matters and they are
	// released verbatim.
	void destroyInstance();

	// -----------------------------------------------------------------------
	// Phase 24 — the session.xml chapter (Parameters.h:1565/1630/1677/1683 +
	// Parameters.cpp:1828-1885/3199/3416/4832). The file lives at
	// _userPath + session.xml — the same directory the reference uses
	// (%APPDATA%\Notepad++\session.xml), so the format and the location are
	// both interchangeable with a Windows install.
	// -----------------------------------------------------------------------

	// Parameters.cpp:1828-1885 — the session.xml chapter of load(): parse
	// _sessionPath into getSession() when _rememberLastSession; on a parse
	// failure swap in session.xml.inCaseOfCorruption.bak (writeSession keeps
	// it). Port seam: the reference inlines this in load(); the port exposes
	// it so the self-test suite can re-run it against a redirected _userPath
	// (same rationale as resetLRFileList — the reference loads once per run).
	void loadSessionXml();

	// Parameters.h:1630 — the last session loaded at startup, verbatim.
	const Session& getSession() const { return _session; }

	// PORT SEAM (Phase 24 suite): the reference fills _session exactly once
	// per process (load() runs loadSessionXml() once on a fresh member); the
	// suite re-runs loadSessionXml() against redirected paths, and
	// getSessionFromXmlTree appends — so it needs a way to reset the
	// accumulator between runs.
	void resetSession() { _session = Session(); }

	// Parameters.cpp:3199 — parse one session file (any path, not only
	// session.xml); the "Session file is either corrupted or not valid."
	// MB_OK box runs through the host seam unless bSuppressErrorMsg.
	bool loadSession(Session& session, const wchar_t* sessionFileName, const bool bSuppressErrorMsg = false);

	// Parameters.cpp:3416 — the tree walker. Tier-4 dropped: the UNC/network
	// path whitelist branch (serverWhiteList.xml, NetworkPathWarningBox —
	// macOS has no UNC server paths; documented in PLATFORM_MAPPING). The
	// backupFilePath confinement (path-escape guard) keeps the reference's
	// "reconstruct under <userPath>/backup/" outcome (Tier-2: basename
	// re-join replaces PathCanonicalize + CompareStringOrdinal).
	bool getSessionFromXmlTree(const NppXml::Document& pSessionDoc, Session& session,
	                           const std::wstring& sessionDocFileName = std::wstring(),
	                           bool detectNetworkPath = false);

	// Parameters.cpp:4832 — serialize + save; fileName null = _sessionPath.
	// Same node/attribute names and order as the reference (byte-comparable
	// session.xml), same ".inCaseOfCorruption.bak" pre-overwrite backup.
	void writeSession(const Session& session, const wchar_t* fileName = nullptr);

	// Parameters.h:1683 (+ setter) — the user-created session file a loaded
	// session came from; on exit the session is also written back into it
	// when it still exists (NppBigSwitch.cpp:3053-3057).
	const std::wstring& getLoadedSessionFilePath() const { return _loadedSessionFullFilePath; }
	void setLoadedSessionFilePath(const std::wstring& path) { _loadedSessionFullFilePath = path; }

	// Parameters.h:1893-1899 — the "File inaccessible" placeholder warning
	// one-shot + the user's answer (FileManager::newPlaceholderDocument).
	bool theWarningHasBeenGiven() const { return _theWarningHasBeenGiven; }
	void setTheWarningHasBeenGiven(bool b) { _theWarningHasBeenGiven = b; }
	bool isPlaceHolderEnabled() const { return _isPlaceHolderEnabled; }
	void setPlaceHolderEnable(bool b) { _isPlaceHolderEnabled = b; }

	// -----------------------------------------------------------------------
	// Phase 56 — the working directory (Preferences ▸ Default Directory) and
	// the elevation flag (Preferences ▸ File Association).
	// -----------------------------------------------------------------------

	// Parameters.h:1650/1661 + Parameters.cpp:3184-3197 — the directory the
	// open/save dialogs start in (CustomFileDialog.cpp:988). Notepad_plus::
	// setWorkingDir (Notepad_plus.cpp:7351-7364) is the policy half and lives
	// on the dispatcher: dir_last ignores every update, dir_userDef forces the
	// null form below, dir_followCurrent passes the active document's folder.
	// Initialised like the reference's GetCurrentDirectory (Parameters.cpp:
	// 1170-1172) with getcwd (Tier-3 — the same process working directory).
	const wchar_t* getWorkingDir() const { return _currentDirectory.c_str(); }
	void setWorkingDir(const wchar_t* newPath);

	// Parameters.h:1877/1949 — the reference asks the access token for the
	// Administrators group once, in the Notepad_plus constructor
	// (Notepad_plus.cpp:230-238). Tier-2: the macOS counterpart of "this
	// process is elevated" is the effective uid being 0, read once in load().
	// Preferences ▸ File Association gates its three list boxes and its
	// "relaunch in Administrator mode" notice on it (regExtDlg.cpp:88-98).
	bool isAdmin() const { return _isAdminMode; }
	void setIsAdminMode(bool b) { _isAdminMode = b; }

	// Parameters.h:1986 — Phase 58: the MISC page's Auto-updater-row gate
	// partner (see the _isNppAutoUpdateDisabled member). Phase 71 feeds it
	// from the marker file, exactly where the reference does (load()).
	bool isNppAutoUpdateDisabled() const { return _isNppAutoUpdateDisabled; }

	// ---------------------------------------------------------------------
	// Phase 71 — the updater's exit-time hand-off (Parameters.h:1945-1948,
	// :1976-1982) and the end-session state machine (Parameters.h:1955-1956,
	// :1988-1991). Both are verbatim, names included: "wingup" is what the
	// reference calls the staged `updater\gup.exe` run that Plugins Admin
	// prepares (pluginsAdmin.cpp:367-376) and the WM_CLOSE tail fires
	// (NppBigSwitch.cpp:3081-3089), and `shouldDoUAC` is that run's elevation
	// flag. The port keeps the trio for the same reason the reference does —
	// the values are computed long before the process that consumes them can
	// be started — and documents the two Windows halves of the road
	// (docs/PLATFORM_MAPPING.md): the elevation itself, and the signature
	// pinning the release-only `SecurityGuard::checkModule` does.
	// ---------------------------------------------------------------------

	const std::wstring& getWingupFullPath() const { return _wingupFullPath; }
	const std::wstring& getWingupParams() const { return _wingupParams; }
	const std::wstring& getWingupDir() const { return _wingupDir; }
	bool shouldDoUAC() const { return _isElevationRequired; }
	void setWingupFullPath(const std::wstring& val2set) { _wingupFullPath = val2set; }
	void setWingupParams(const std::wstring& val2set) { _wingupParams = val2set; }
	void setWingupDir(const std::wstring& val2set) { _wingupDir = val2set; }
	void setElevationRequired(bool val2set) { _isElevationRequired = val2set; }

	// Parameters.h:1988-1991 — the four accessors of the shutdown state,
	// verbatim. `endSessionStart` marks "the OS has begun ending our session"
	// (the reference sets it on every WM_QUERYENDSESSION and again on
	// WM_ENDSESSION, and never resets it — the comment at NppBigSwitch.cpp:
	// 2822-2826 says why: a reset would make the app refuse the *next*
	// shutdown too, forever). `makeEndSessionCritical` marks the forced
	// variant, and `isEndSessionCritical` is the guard the reference reads at
	// eleven sites to drop every modal box, every save prompt and every
	// elevation attempt: "simulate Esc-key or Cancel-button as there should
	// not be any big delay / code-flow block" (Notepad_plus.cpp:2589).
	// The macOS roads that set them are documented in PLATFORM_MAPPING.
	void endSessionStart() { _isEndSessionStarted = true; }
	bool isEndSessionStarted() const { return _isEndSessionStarted; }
	void makeEndSessionCritical() { _isEndSessionCritical = true; }
	bool isEndSessionCritical() const { return _isEndSessionCritical; }

	// Parameters.h:1794 — the updater's command line, verbatim (see
	// buildGupParams in Parameters.cpp for the Tier map of its parts).
	static void buildGupParams(std::wstring& params);

	// -----------------------------------------------------------------------
	// Phase 25 — the FindHistory chapter (Parameters.h:1876 getFindHistory +
	// Parameters.cpp:3927 feed / :8311 write) + the FindWindowPosition
	// GUIConfig entry (feed :6477 / write :7789). config.xml node/attribute
	// names and order are the reference's, so the chapter round-trips with a
	// Windows install's file.
	// -----------------------------------------------------------------------

	// Parameters.h:1876 — verbatim (the dialog mutates the live struct, the
	// reference persists it on exit via Notepad_plus::saveFindHistory).
	FindHistory& getFindHistory() { return _findHistory; }

	// PORT SEAM (Phase 25 suite): the reference process loads config.xml
	// exactly once per run, so feedFindHistoryParameters may append to a
	// fresh FindHistory. The suite re-runs load() repeatedly in one process —
	// clear first so each load's view of <FindHistory> stands alone (same
	// rationale as resetSession/resetLRFileList).
	void resetFindHistory() { _findHistory = FindHistory(); }

	// Parameters.h:1781-1782 — verbatim (Phase 25 slice of NppGUI).
	NppGUI& getNppGUI() { return _nppGUI; }
	const NppGUI& getNppGUI() const { return _nppGUI; }

	// Parameters.h:1517 — the editor view parameters the <GUIConfig
	// name="ScintillaPrimaryView"> chapter feeds (read Parameters.cpp:7157-7357
	// feedScintillaParam, written :7490-7627 writeScintillaParams) and that
	// Preferences ▸ Margins/Border/Edge mutates (preferenceDlg.cpp:3009-3337,
	// Phase 52). The reference exposes only the const form and const_casts at
	// the two mutating call sites (preferenceDlg.cpp:3013/3156); the port's
	// mutable accessor below is that cast made explicit, so the App layer's
	// nppSharedSvp() seam (NppEditorView.mm) keeps one state home — the
	// reference's — instead of a second singleton.
	const ScintillaViewParams& getSVP() const { return _svp; }
	ScintillaViewParams& svp() { return _svp; }

	// Parameters.h:2039 — the <GUIConfig name="ScintillaPrimaryView"> loader
	// (Parameters.cpp:7151-7357, Phase 52), called from the GUIConfig loop of
	// getUserParametersFromXmlTree.
	void feedScintillaParam(const NppXml::Element& element);

	// Parameters.h:2040 — the <GUIConfig name="DockingManager"> loader
	// (Parameters.cpp:7363-7488, Phase 85), called from the same loop. It fills
	// NppAppDefaults::_dockingData (the port's home of NppGUI::_dockingData) —
	// the four docked sizes, the float rects, the per-panel container records and
	// each container's active tab. It is the first thing ever to fill that struct
	// with anything other than factory defaults: the consumers have been reading
	// it since Phase 17.
	void feedDockingManager(const NppXml::Element& element);

	// Parameters.h:1782 (public member on Windows; the port keeps the
	// accessor idiom) — the Column Editor's persisted state (Phase 30).
	ColumnEditorParam& getColumnEditParam() { return _columnEditParam; }

	// Parameters.h:1656-1657 — verbatim (Phase 47). The Folder as Workspace
	// roots + latest selected item from config.xml's <FileBrowser> chapter,
	// consumed by the first panel launch (NppCommands.cpp:1219).
	std::vector<FileBrowserRootsInfo>& getFileBrowserRoots() { return _fileBrowserRoots; }
	const std::wstring& getFileBrowserSelectedItemPath() const { return _fileBrowserSelectedItemPath; }

	// PORT SEAM (Phase 47 suite): the reference loads config.xml once per run so
	// feedFileBrowserParameters appends to a fresh vector. The suite re-runs
	// load() repeatedly in one process — clear first so each load's view of
	// <FileBrowser> stands alone (same rationale as resetFindHistory).
	void resetFileBrowser()
	{
		_fileBrowserRoots.clear();
		_fileBrowserSelectedItemPath.clear();
	}

	// Parameters.h:1651-1659 — verbatim (Phase 48). The three Project Panel
	// workspace file paths, read by launchProjectPanel (Notepad_plus.cpp:7876/
	// 7913) and written by saveProjectPanelsParams (:1030-1045) from the panels'
	// getWorkSpaceFilePath(). The getter keeps the reference's unchecked index
	// (only the setter validates); the callers pass panelID 0..2.
	const wchar_t* getWorkSpaceFilePath(int i) const {
		return _workSpaceFilePaths[i].c_str();
	}
	void setWorkSpaceFilePath(int i, const wchar_t *wsFile);

	// Parameters.h:1878 — verbatim (regex backward search gate, Phase 26).
	bool regexBackward4PowerUser() const { return _findHistory._regexBackward4PowerUser; }

	// Parameters.cpp:3927 — verbatim port; called from
	// getUserParametersFromXmlTree like the reference's load().
	void feedFindHistoryParameters(const NppXml::Element& element);

	// Parameters.cpp:8311 — rewrite the <FindHistory> chapter in the live
	// config.xml document (saveConfig_xml persists it, mirroring
	// Notepad_plus.cpp:1180-1184 saveFindHistory).
	bool writeFindHistory();

	// Parameters.cpp:7789-7798 — the <GUIConfig name="FindWindowPosition">
	// entry. The reference rebuilds the whole GUIConfig family in
	// writeGUIParams (Phase 43); the port updates (or appends) just this
	// node so untouched GUIConfig nodes survive the round trip.
	bool writeFindWindowPosition();
	// Parameters.cpp:7800-7808 — the FinderConfig GUIConfig entry (Phase 28;
	// same targeted-update pattern as writeFindWindowPosition, written in the
	// same quit-tail step because the reference rebuilds both inside one
	// writeGUIParams call).
	bool writeFinderConfig();

	// Parameters.cpp:8205-8211 — the MarkAll GUIConfig entry (Phase 29; the
	// "Style All Occurrences of Token" options). Same targeted-update pattern
	// (the reference rebuilds it in the one writeGUIParams pass).
	bool writeMarkAllConfig();

	// Parameters.cpp:8187-8193 / :8087-8093 — the searchEngine and
	// insertDateTime GUIConfig entries (Phase 31; Search on Internet +
	// Insert Date Time customized). Same targeted-update pattern.
	bool writeSearchEngineConfig();
	bool writeInsertDateTimeConfig();

	// Parameters.cpp:7998-8031 — the auto-completion + auto-insert GUIConfig
	// entries (Phase 40). Tier-2 targeted writers (the reference rebuilds the
	// GUIConfig section in one writeGUIParams pass on exit); the mutators are
	// the Preferences "Auto-completion"/"Auto-insert" groups (Phase 51-53).
	bool writeAutoCompleteConfig();
	bool writeAutoInsertConfig();

	// Parameters.cpp:8129-8142 / :8143-8168 — the multiInst + MISC GUIConfig
	// entries (Phase 41: the docked-panel keep-state flags and sortFunctionList
	// ride these two chapters). Same Tier-2 targeted-update pattern; the
	// attributes the port has no field for yet (the Preferences phases 51-54)
	// are left untouched by the update, so a Windows-written chapter survives.
	bool writeMultiInstConfig();
	bool writeMiscConfig();

	// Parameters.cpp:8276-8288 — the ColorPickerCustomColors GUIConfig entry
	// (Phase 34; the 16 ChooseColor custom slots, issue #4782). Same
	// targeted-update pattern: the chapter round-trips with a Windows
	// install's config.xml.
	bool writeColorPickerCustomColors();

	// Parameters.cpp:7723-7727 / :8048-8052 / :8055-8060 — the StatusBar,
	// MenuBar and DialogFont GUIConfig entries (Phase 51: the three chrome and
	// dialog-font settings Preferences ▸ General edits live). The reference
	// writes all of them inside its single writeGUIParams pass on exit
	// (_statusBarShow/_menuBarShow also reach config.xml only there, so the
	// port's mutators call these chapter writers the same moment the reference
	// would have persisted them). Same Tier-2 targeted-update pattern.
	bool writeStatusBarConfig();
	bool writeMenuBarConfig();
	bool writeDialogFontConfig();
	bool writeCaretConfig();

	// Parameters.cpp:7676-7720 + :7730-7752 — the ToolBar + TabBar GUIConfig
	// chapters (Phase 53: Preferences ▸ Toolbar / ▸ Tab Bar). Like the three
	// chrome chapters above the reference persists them at exit only
	// (writeGUIParams); the pages apply everything live and never write.
	bool writeToolBarConfig();
	bool writeTabBarConfig();

	// Parameters.cpp:7490-7627 — the ScintillaPrimaryView chapter (Phase 52:
	// Preferences ▸ Margins/Border/Edge). The reference writes it as the last
	// step of writeGUIParams (:8296), i.e. at exit only; the port calls it from
	// the same exit tail as the three chrome chapters above. Its reader is
	// feedScintillaParam (:7157-7357), reached from the GUIConfig loop.
	bool writeScintillaParams();

	// Parameters.cpp:7917-7930 — the NewDocDefaultSettings chapter (Phase 52:
	// Preferences ▸ New Document). The reference writes it inside
	// createXmlTreeFromGUIParams (the full writeGUIParams rebuild); the port
	// upserts the chapter in place like every other chapter here, and reads it
	// back at :6517-6580.
	bool writeNewDocDefaultSettings();

	// Parameters.cpp:8221-8270 — the DarkMode GUIConfig entry (Phase 38).
	// The reference writes it in the one writeGUIParams pass on exit; the
	// port uses the same targeted-update pattern as the other chapters,
	// invoked when the Style Configurator persists a theme (setThemeName).
	// Tier-3 delta: the 12 customColor* + colorTone attributes are emitted
	// with their factory values (the macOS appearance replaces the dark
	// color table); enable + the dark/light theme names are the live half.
	bool writeDarkModeConfig();

	// Phase 56 — the seven GUIConfig chapters the Default Directory, Recent
	// Files History, Language, Indentation and Highlighting pages own, all
	// exit-only in the reference (createXmlTreeFromGUIParams writes them inside
	// the one writeGUIParams pass, Parameters.cpp:7870-7872 CheckHistoryFiles,
	// :7882-7888 MaintainIndent, :7890-7895 TagsMatchHighLight, :7931-7937 +
	// :8461-8490 langsExcluded, :7769-7776 TabSetting, :8071-8078 openSaveDir,
	// :8212-8219 SmartHighLight — MarkAll's slice came with Phase 29). The port
	// upserts each chapter in place, the writeStatusBarConfig pattern.
	bool writeCheckHistoryFilesConfig();
	bool writeMaintainIndentConfig();
	bool writeTagsMatchHighLightConfig();
	bool writeSmartHighLightConfig();
	bool writeLangsExcludedConfig();
	bool writeTabSettingConfig();
	bool writeOpenSaveDirConfig();

	// Phase 57 — the four GUIConfig chapters the Print, Backup and Delimiter
	// pages own, all exit-only in the reference too (createXmlTreeFromGUIParams
	// writes them inside the one writeGUIParams pass: Print :7939-7945 +
	// writePrintSetting :8432-8459, Backup :7947-7957, wordCharList
	// :8095-8101, delimiterSelection :8103-8110), plus the two bool-node
	// chapters the Backup page's session checkboxes drive — RememberLastSession
	// (:7897-7899) and KeepSessionAbsentFileEntries (:7901-7904), whose readers
	// Phase 24 shipped without a writer. The port upserts each chapter in place.
	bool writePrintConfig();
	bool writeBackupConfig();
	bool writeWordCharListConfig();
	bool writeDelimiterSelectionConfig();
	bool writeRememberLastSessionConfig();
	bool writeKeepSessionAbsentFileEntriesConfig();

	// Phase 58 — the GUIConfig chapters the Searching / Multi-Instance &
	// Date / Performance / Cloud & Link / MISC pages edit (reference
	// createXmlTreeFromGUIParams order): noUpdate :7810-7815, Auto-detection
	// :7866-7873, TrayIcon :7875-7879, DetectEncoding :7907-7909,
	// SaveAllConfirm :7912-7914, TaskList :7960-7962, MRU :7964-7967, URL
	// :7969-7974, uriCustomizedSchemes :7976-7982, sessionExt :8034-8039,
	// workspaceExt :8041-8046, titleBar :8081-8085, largeFileRestriction
	// :8112-8125, Searching :8169-8189. Same Tier-2 targeted-update pattern
	// as the writers above; the multiInst chapter (writeMultiInstConfig) and
	// the insertDateTime one (writeInsertDateTimeConfig) already exist and
	// merely gain their exit-tail wiring here.
	bool writeNoUpdateConfig();
	bool writeAutoDetectionConfig();
	bool writeTrayIconConfig();
	bool writeDetectEncodingConfig();
	bool writeSaveAllConfirmConfig();
	bool writeTaskListConfig();
	bool writeMRUConfig();
	bool writeURLConfig();
	bool writeUriCustomizedSchemesConfig();
	bool writeSessionExtConfig();
	bool writeWorkspaceExtConfig();
	bool writeTitleBarConfig();
	bool writeLargeFileRestrictionConfig();
	bool writeSearchingConfig();

	// Parameters.cpp:8391-8430 — the DockingManager chapter (Phase 85): the four
	// docked-panel sizes, then one <FloatingWindow> per floating container, one
	// <PluginDlg> per dockable panel and one <ActiveTabs> per container, in that
	// order. The reference writes it last inside createXmlTreeFromGUIParams and
	// is fed by Notepad_plus::saveDockingParams (:1061-1165); the port upserts
	// the chapter in place like every other writer here, and the collector that
	// fills the struct lives in the docking manager (-nppDockSaveParams).
	// -nosession: the reference copies the OLD chapter into the tree it is about
	// to rebuild (:7639-7666 + :8300-8304), because the panels it describes were
	// never launched this session and the live state would erase them. The port
	// never rebuilds the tree, so the identical rule is "leave the chapter
	// exactly as the loader found it" — which is what the writer does.
	bool writeDockingManagerConfig();

	// Parameters.cpp:4487-4536 — Phase 58: the cloud-choice file trio + the
	// settings-folder getter (the <settings>\cloud\choice file behind
	// Preferences ▸ Cloud & Link) and the first-run copy of the settings
	// files into the cloud folder (:4538-4620, invoked from the exit tail
	// like the reference's NppBigSwitch.cpp:3060-3070). Tier-2: the file
	// lives at <getSettingsFolder()>/cloud/choice, the reference's
	// %APPDATA%\Notepad++\cloud\choice position.
	void setCloudChoice(const wchar_t* pathChoice) const;
	void removeCloudChoice() const;
	bool isCloudPathChanged() const;
	bool isCloudMode() const { return _isCloud; }
	std::wstring getSettingsFolder() const;
	// Parameters.cpp:1283-1295 — the %LOCALAPPDATA% half of that getter (the
	// reference recomputes both per call; load() snapshots this one, see the
	// _localSettingsFolder member). Phase 71: the updater's -errLogPath.
	const std::wstring& localSettingsFolder() const { return _localSettingsFolder; }
	bool writeSettingsFilesOnCloudForThe1stTime(const std::wstring& cloudSettingsPath) const;

	// Parameters.cpp:8950-8987 — persist one language's tab settings into the
	// user langs.xml (the <Language name="…"> element's tabSettings +
	// backspaceUnindent attributes) and save the file. Preferences ▸
	// Indentation calls it on every change, so this is the one writeGUIParams
	// exception the pages make: it is live (Phase 56). The reference's second
	// loop over the external-lexer documents is unreachable in the port — its
	// external-lexer loader yields no entries (see getNbExternalLang).
	bool insertTabInfo(const wchar_t* langName, int tabInfo, bool backspaceUnindent);

	// Parameters.cpp:3855-3925 — the <ColumnEditor> chapter loader (Phase 30;
	// NppBigSwitch.cpp:2982 saveColumnEditorParams writes it back through
	// writeColumnEditorSettings in the quit tail).
	void feedColumnEditorParameters(const NppXml::Element& element);
	// Parameters.cpp:5556-5625 — rewrite the <ColumnEditor> chapter in the
	// live config.xml document.
	bool writeColumnEditorSettings();

	// Parameters.cpp:3785-3830 — the <FileBrowser> config.xml chapter loader
	// (Phase 47): the "latestSelectedItem" attribute into
	// _fileBrowserSelectedItemPath, then each <root foldername="..."> with its
	// <expanded path="..."/> children (case-insensitive root-prefix filter +
	// lower-case dedup) into _fileBrowserRoots. Called from feedFileList-
	// Parameters' sibling seam in readParameters (Parameters.cpp:2887).
	void feedFileBrowserParameters(const NppXml::Element& element);
	// Parameters.cpp:3834-3853 — the <ProjectPanels> config.xml chapter loader
	// (Phase 48): each <ProjectPanel id="N" workSpaceFile="..."/> (N = 0..2)
	// feeds _workSpaceFilePaths[N] when the attribute is non-empty. Called from
	// getUserParametersFromXmlTree (Parameters.cpp:2884).
	void feedProjectPanelsParameters(const NppXml::Element& element);
	// Parameters.cpp:5679-5730 — rewrite the <FileBrowser> chapter in the
	// live config.xml document from the panel's current roots + selected item
	// + expanded paths (each root's expanded set filtered to its own prefix
	// and sorted). saveFileBrowserParam (Notepad_plus.cpp:1048) in the quit
	// tail is the sole caller.
	bool writeFileBrowserSettings(const std::vector<std::wstring>& rootPaths,
	                              const std::wstring& latestSelectedItemPath,
	                              const std::unordered_set<std::wstring>& expandedPaths);

	// Parameters.cpp:5648-5677 — rewrite the <ProjectPanels> chapter in the
	// live config.xml document (erase + recreate, then the three
	// <ProjectPanel id="N" workSpaceFile="..."/> rows). saveProjectPanelsParams
	// (Notepad_plus.cpp:1028-1045) in the quit tail is the sole caller
	// (Phase 48).
	bool writeProjectPanelsSettings();

	// -----------------------------------------------------------------------
	// Phase 35 — the langs.xml chapter (Parameters.cpp:1427-1493 load() +
	// :2157 getLangKeywordsFromXmlTree + :2196 updateFromModelXml + :2333
	// updateLangXml + :5986 feedKeyWordsParameters + the table accessors
	// :1450-1483/4459/5767). The user file lives at <userPath>/langs.xml —
	// the same relative position as %APPDATA%\Notepad++\langs.xml; the model
	// template lives at <nppPath>/langs.model.xml (Tier-2: the app bundle's
	// Resources dir, Windows ships it next to the exe). Same file format —
	// the XML is byte-interchangeable with a Windows install.
	// -----------------------------------------------------------------------

	// Parameters.cpp:1427-1493 — the langs.xml chapter of load(): bootstrap
	// the user copy from the model on first run (CopyFile), the zero-length
	// file recovery prompt, then getLangKeywordsFromXmlTree. PORT SEAM: the
	// reference inlines it in load(); the port exposes it so the self-test
	// suite can re-run it against redirected paths (same rationale as
	// loadSessionXml/resetLRFileList — the reference loads once per run).
	void loadLangsXml();

	// Parameters.cpp:2157 — verbatim: updateFromModelXml(lang) then
	// feedKeyWordsParameters on the langs.xml root.
	void getLangKeywordsFromXmlTree();

	// Parameters.cpp:2196 — merge the newer langs.model.xml /
	// stylers.model.xml into the user XML (modelFileLastModifiedDate date
	// shortcut, then modelDate compare). Both cases live since Phase 37.
	enum class ConfXml { lang, styles };   // Parameters.h:2011 — verbatim.
	bool updateFromModelXml(NppXml::Element& rootUser, ConfXml whichConf);

	// Parameters.cpp:2333 — the <Language>/<Keywords> merge itself, verbatim.
	static void updateLangXml(NppXml::Element& mainElemUser, const NppXml::Element& mainElemModel);

	// Parameters.cpp:5986 — feed <Languages> into the _langList table.
	void feedKeyWordsParameters(const NppXml::Element& element);

	// Parameters.cpp:9516-9525 — verbatim (Phase 56): the langs.xml <Language
	// name="…"> identifier back to its LanguageNameInfo row. Preferences ▸
	// Indentation fills its list box through it (preferenceDlg.cpp:4347): the
	// language table's _langName is the XML identifier, the table's _shortName
	// is what the list shows, and a row that is missing (or L_JS_EMBEDDED)
	// drops the entry. ScintillaEditView::_langNameInfoArray → the port's free
	// nppLangNameInfoArray (NppLangNames.h, see that header). The reference's
	// default-constructed miss has a null _shortName, which is exactly the
	// caller's skip test.
	static LanguageNameInfo getLangNameInfoFromNameID(const std::wstring& langNameID);

	// Parameters.cpp:4459 — extension → LangType (styler user-exts first,
	// then the language table in reverse order so later <Language> entries
	// win on shared extensions; miss → L_TEXT).
	LangType getLangFromExt(const wchar_t* ext);

	// Parameters.cpp:5767 — the internal <Language name> → LangType lookup
	// through the built-in name table (nppLangNameInfoArray), external
	// lexers second (the table stays empty until the external-lexer loader).
	static LangType getLangIDFromStr(const wchar_t* langName);

	// Parameters.h:1458-1471 + 1450-1456 — the table accessors, verbatim.
	int getNbLang() const { return _nbLang; }
	Lang* getLangFromIndex(size_t i) const {
		return (i < static_cast<size_t>(_nbLang)) ? _langList[i].get() : nullptr;
	}
	Lang* getLangFromID(LangType langID) const {
		for (int i = 0 ; i < _nbLang ; ++i)
		{
			if ( _langList[i] && _langList[i]->_langID == langID )
				return _langList[i].get();
		}
		return nullptr;
	}
	const char* getWordList(LangType langID, int typeIndex) const {
		const Lang* pLang = getLangFromID(langID);
		if (!pLang) return nullptr;

		return pLang->getWords(typeIndex);
	}
	const wchar_t* getLangExtFromName(const wchar_t* langName) const {
		for (int i = 0 ; i < _nbLang ; ++i)
		{
			if (_langList[i]->_langName == langName)
				return _langList[i]->getDefaultExtList();
		}
		return nullptr;
	}
	// Parameters.h:1485-1492 — verbatim.
	const wchar_t* getLangExtFromLangType(LangType langType) const {
		for (int i = 0 ; i < _nbLang ; ++i)
		{
			if (_langList[i]->_langID == langType)
				return _langList[i]->getDefaultExtList();
		}
		return nullptr;
	}

	// Parameters.h:1551-1552 — the external-lexer table. The container array
	// belongs to the plugins/externallexers/*.xml loader (the reference's
	// load() scan at :1887 — plugin system territory); without those files
	// the reference keeps _nbExternalLang at 0, the port's permanent state
	// until the plugin loader lands — the loops below are the verbatim
	// zero-iteration shape.
	int getNbExternalLang() const { return _nbExternalLang; }
	int getExternalLangIndexFromName(const wchar_t* /*externalLangName*/) const {
		return -1;   // Parameters.cpp:5802 loop over the empty array
	}

	// PORT SEAM (Phase 35 suite): reset the language table so a re-run of
	// loadLangsXml against redirected paths builds it from scratch (the
	// reference fills _langList once per process on a fresh singleton).
	void resetLangList() {
		for (auto& l : _langList)
			l.reset();
		_nbLang = 0;
	}

	// -----------------------------------------------------------------------
	// Phase 37 — the stylers.xml chapter (Parameters.cpp:1520-1563 load() +
	// :2183 getUserStylersFromXmlTree + :5391 addDefaultStyles + :5323
	// addStyleDefaultColors + :5278 feedStylerArray + :5439 addLexerStyler +
	// :5465 StyleArray::addStyler + :2518 updateStylesXml + :8854 writeStyles
	// + :8979 writeStyle2Element). The user file lives at
	// <userPath>/stylers.xml (Tier-2 relative position of %APPDATA%\
	// Notepad++\stylers.xml); the model template is <nppPath>/
	// stylers.model.xml (bundle Resources). Same file format — byte-
	// interchangeable with a Windows install. The ThemeSwitcher (theme
	// chooser list + .theme load/save) is the Phase-38 chapter.
	// -----------------------------------------------------------------------

	// Parameters.cpp:1520-1563 — the stylers.xml chapter of load(): copy the
	// model on first run (CopyFile bFailIfExists TRUE — the port only copies
	// when the file is absent, same outcome), the _themeName fallback, the
	// load + the "Load stylers.xml failed" box, then
	// getUserStylersFromXmlTree. PORT SEAM: exposed (not inlined) like
	// loadLangsXml — the suite re-runs it against redirected paths; the
	// chapter therefore clears the live arrays + releases the previous
	// document first (the reference loads once per process).
	void loadStylersXml();

	// Parameters.cpp:1623-1656 — the nativeLang.xml chapter of load()
	// (Phase 61): the _nativeLangPath bootstrap for the LocalizationSwitcher
	// (:1633), the -L override (:1635-1641, live as soon as the CLI phase
	// fills the field), the user → nppDir fallback (:1642-1648) and the
	// loadFileNativeLang into _pXmlNativeLangDoc (:1650-1656). PORT SEAM:
	// exposed + re-runnable (release the old document first) like the other
	// chapters — the reference loads once per process.
	void loadNativeLangXml();

	// Parameters.cpp:2183 — verbatim: addDefaultStyles + updateFromModelXml
	// (styles) + feedStylerArray on the stylers.xml root.
	bool getUserStylersFromXmlTree();

	// Parameters.cpp:5391 — synthesize the WidgetStyle entries a user file
	// may predate (multi-select/multi-caret colors, the change-history
	// family, the find-status colors, the ten tab colors, the EOL/NPC custom
	// colors), deriving colors from sibling entries where the reference does.
	void addDefaultStyles(const NppXml::Element& element);

	// Parameters.cpp:5323 — the single-entry synthesizer addDefaultStyles
	// drives; 0 = already present, 1 = literal colors added, 2 = colors
	// copied from the fromStyle entry, -1 = nothing added.
	int addStyleDefaultColors(NppXml::Element& globalStyleRoot,
		const std::wstring& name,
		const std::string& fgColor = "",
		const std::string& bgColor = "",
		const std::wstring& fromStyle = L"",
		const std::string& styleID = "0");

	// Parameters.cpp:5278 — transfer <LexerStyles>/<GlobalStyles> into the
	// live _lexerStylerVect (sorted) + _widgetStyleArray; the excluded=
	// "yes" external LexerTypes append to _nppGUI._excludedLangList.
	bool feedStylerArray(const NppXml::Element& element);

	// Parameters.cpp:2518 — the stylers half of the model merge (WidgetStyle
	// + LexerType/WordsStyle entries added from the model, user colors kept;
	// the javascript.js embedded-color inheritance included), verbatim.
	static void updateStylesXml(const NppXml::Element& rootUser, const std::wstring& userDocPath,
		const NppXml::Element& rootModel, NppXml::Element& mainElemUser, const NppXml::Element& mainElemModel);

	// Parameters.cpp:8854 — sync the in-memory tables back into the live
	// stylers document and save it; returns the theme save path when the
	// active style file is a theme (ThemeSwitcher — Phase 38; the port's
	// stylers.xml state always saves in place and returns "").
	std::wstring writeStyles(NppLexerStylerArray& lexersStylers, NppStyleArray& globalStylers);

	// Parameters.cpp:8979 — one Style → one XML element (the %.6X color
	// serialization, the colorStyle/fontSize quirks, the keywords text node).
	static void writeStyle2Element(const NppStyle& style2Write, NppStyle& style2Sync, NppXml::Element& element);

	// Parameters.h:1780/1534-1537 — the stylers accessors, verbatim. Both
	// global accessors alias the same array exactly like the reference.
	bool isStylerDocLoaded() const { return _pXmlUserStylerDoc._doc != nullptr; }
	NppLexerStylerArray& getLStylerArray() { return _lexerStylerVect; }
	NppStyleArray& getGlobalStylers() { return _widgetStyleArray; }
	NppStyleArray& getMiscStylerArray() { return _widgetStyleArray; }

	// -----------------------------------------------------------------------
	// Phase 38 — the ThemeSwitcher chapter.
	// -----------------------------------------------------------------------

	// Parameters.h:1730 — verbatim.
	ThemeSwitcher& getThemeSwitcher() { return _themeSwitcher; }

	// -----------------------------------------------------------------------
	// Phase 61 — the nativeLang.xml / LocalizationSwitcher chapter
	// (Parameters.h:1430/1589/1663-1665/1728/1735-1736 + the speaker
	// registration). The document member is the boot load's
	// (_pXmlNativeLangDoc, Parameters.cpp:1623-1656); reloadLang is the
	// combo switch's re-read (:1242-1267). The speaker itself is owned by
	// the app shell (Notepad_plus.h:318 `_nativeLangSpeaker`) and registered
	// here for the readers (Buffer.cpp:134, lastRecentFileList.cpp:95, …).
	// -----------------------------------------------------------------------

	// Parameters.h:1589 — verbatim. nullptr = no language pack (the built-in
	// English default — the live reference's shipped state).
	NppXml::Document getNativeLang() const { return _pXmlNativeLangDoc; }

	// Parameters.h:1728 — verbatim.
	LocalizationSwitcher& getLocalizationSwitcher() { return _localizationSwitcher; }

	// Parameters.h:1735-1736 — verbatim.
	NativeLangSpeaker* getNativeLangSpeaker() { return _pNativeLangSpeaker; }
	void setNativeLangSpeaker(NativeLangSpeaker *nls) { _pNativeLangSpeaker = nls; }

	// Parameters.h:1663-1665 — the `-L<locale code>` localization CLI override
	// slot (winmain.cpp:765 reads it, `:827-831` writes it here before
	// parameters are loaded, and the boot chapter below honours the field).
	// Wired since Phase 68: nppParseCmdLine does the same two steps in the same
	// order, so `-Lfr-FR` starts the process with that language pack.
	void setStartWithLocFileName(const std::wstring& locPath) {
		_startWithLocFileName = locPath;
	}

	// Parameters.cpp:1242-1267 — reload the language pack from the user
	// nativeLang.xml (nppDir fallback), verbatim apart from the existence
	// pair + loadFileNativeLang (identical to the reference's).
	bool reloadLang();

	// Parameters.cpp:1198-1236 — reload the active style document into the
	// live tables (the Style Configurator's theme switch). PORT SEAM: the
	// external-lexer-docs reload loop (":1224-1232") joins the plugin
	// chapter; the "Load stylers.xml failed" box maps to NSAlert.
	bool reloadStylers(const wchar_t* stylePath = nullptr);

	// Parameters.h:1998 — after every stylers load: seed the five individual
	// tab hues from the live "Tab color N"/"Tab color M (dark mode)" styles
	// (Parameters.cpp:9368-9432; loadFromRGB keeps the factory hue when the
	// style color is the unset 0).
	void initTabCustomColors();

	// Parameters.cpp:9435-9474 — verbatim (the saturated variants'
	// L=140/146 + S+30/+100 tuning included).
	void setIndividualTabColor(COLORREF colour2Set, int colourIndex, bool isDarkMode);
	COLORREF getIndividualTabColor(int colourIndex, bool isDarkMode, bool saturated);

	// Parameters.cpp:9476-9514 — the three Find-dialog status-message colors
	// ("Find Status Message" / "... Not Found" / "... Reached end") + the
	// fourth (orange) factory slot the reference keeps but never binds.
	void initFindDlgStatusMsgCustomColors();
	void setFindDlgStatusMsgIndexColor(COLORREF colour2Set, int colourIndex);
	COLORREF getFindDlgStatusMsgColor(int colourIndex);

	// Parameters.h:1545 — the font-family list the Style Configurator's font
	// combo feeds. Windows prepareFontsFamilies (Parameters.cpp:1058-1090)
	// enumerates GDI font families; the macOS equivalent is
	// CTFontManagerCopyAvailableFontFamilyNames (NppFontFamilies.mm,
	// Tier-2: the same sorted family-name list, no GDI).
	const std::vector<std::wstring>& getFontList() const { return _fontlist; }
	void prepareFontsFamilies();

	// Parameters.h:1442-1448 — Phase 51: the dialog-font pair the General page
	// edits and every dialog template is built from (StaticDialog.cpp:486-490
	// setFontResource). The size clamp is the reference's, verbatim.
	[[nodiscard]] WORD getDlgFontSize() const noexcept {
		return std::clamp<WORD>(_nppGUI._fontDlgSize, 8U, 24U);
	}

	[[nodiscard]] const std::wstring& getDlgFontName() const noexcept {
		return _nppGUI._fontDlgName;
	}

	// -----------------------------------------------------------------------
	// Phase 39 — the UserLangContainer / userDefineLang.xml chapter.
	// -----------------------------------------------------------------------

	// Parameters.h:1712-1716 — getULCFromIndex/getULCFromName/getNbUserLang.
	UserLangContainer* getULCFromIndex(int index) {
		assert(index < _nbUserLang);
		return _userLangArray[index].get();
	}
	int getNbUserLang() const { return _nbUserLang; }

	// Parameters.cpp:2069-2079 — verbatim (the "should never happen"
	// nullptr tail included).
	const UserLangContainer* getULCFromName(const wchar_t* userLangName) const;

	// Parameters.h:1721 — verbatim.
	bool isExistingUserLangName(const wchar_t* udlName) const { return getULCFromName(udlName) ? true : false; }

	// Parameters.cpp:2020-2054 — the ext match with the darkModeTheme
	// preference. NppDarkMode::isEnabled() is live since Phase 55, so both
	// branches run: a UDL whose darkModeTheme disagrees with the current mode
	// loses to the same-named entry that agrees, and the "matched but wrong
	// mode" fallback still keeps a dark-only UDL usable (it is the last
	// candidate, remembered through bFoundMismatch).
	const wchar_t* getUserDefinedLangNameFromExt(const wchar_t* ext, const wchar_t* fullName) const;

	// The XML feed (Parameters.cpp:2896-2907 / :4354-4413 / :5143-5178 /
	// :5180-5258 / :5260-5275) — verbatim, the pre-2.0 Comment/Delimiters
	// migrations included.
	std::pair<unsigned char, unsigned char> addUserDefineLangsFromXmlTree(NppXml::Document xmldoc);
	std::pair<unsigned char, unsigned char> feedUserLang(const NppXml::Element& element);
	void feedUserSettings(const NppXml::Element& settingsRoot);
	void feedUserKeywordList(const NppXml::Element& element);
	void feedUserStyles(const NppXml::Element& element);

	// Parameters.cpp:5110-5142 — the dialog's Save as.../Remove engine.
	int addUserLangToEnd(const UserLangContainer* userLang, const wchar_t* newName);
	void removeUserLang(size_t index);

	// Parameters.cpp:4416-4437 / :4439-4455 — the dialog's Import.../Export
	// engine (the "UDL_importSuccessful" boxes live in the dialog).
	std::pair<unsigned char, unsigned char> importUDLFromFile(const std::wstring& sourceFile);
	bool exportUDLToFile(size_t langIndex2export, const std::wstring& fileName2save);

	// The write chapter (Parameters.cpp:9053-9151 / :4621-4721 /
	// :9206-9275) — verbatim; the reference calls writeNeed2SaveUDL from
	// writeGUIParams at exit, the port calls it on the dialog's close and
	// on every structural mutation (Tier-2 immediate persistence, the
	// Phase-38 DarkMode precedent).
	void insertUserLang2Tree(NppXml::Element& node, const UserLangContainer* userLang);
	void writeDefaultUDL();
	void writeNonDefaultUDL();
	void writeNeed2SaveUDL();
	void setUdlXmlDirtyFromIndex(size_t i);
	void removeIndexFromXmlUdls(size_t i);
	void setUdlXmlDirtyFromXmlDoc(const NppXml::Document& xmlDoc);

	// Parameters.h:1746 + the load() chapter (Parameters.cpp:1568-1630,
	// userDefineLang.xml + userDefineLangs/*.xml).
	const std::wstring& getUserDefineLangFolderPath() const { return _userDefineLangsFolderPath; }
	void loadUserDefineLangs();

	// Parameters.h:1753-1758 — the live "Default Style" colors (set at boot
	// Notepad_plus.cpp:483-488 + WM_UPDATESCINTILLAS NppBigSwitch.cpp
	// :2623-2626); UserLangContainer::startAtTheme seeds the UDL styler
	// popup from them.
	COLORREF getCurrentDefaultBgColor() const { return _currentDefaultBgColor; }
	COLORREF getCurrentDefaultFgColor() const { return _currentDefaultFgColor; }
	void setCurrentDefaultBgColor(COLORREF color) { _currentDefaultBgColor = color; }
	void setCurrentDefaultFgColor(COLORREF color) { _currentDefaultFgColor = color; }

	// The <GUIConfig name="UserDefineDlg" .../> targeted writer (Phase 39;
	// the port's targeted-chapter pattern, the writeDarkModeConfig
	// precedent — the reference writes it inside the exit-time
	// writeGUIParams rebuild).
	bool writeUserDefineDlgConfig();

	// Parameters.h:1994-1997 (subset) — the global-override accessor the
	// Style Configurator's "Force ..." checkboxes mutate.
	NppGlobalOverride& getGlobalOverrideStyle() { return _nppGUI._globalOverride; }

	// -----------------------------------------------------------------------
	// Phase 44 — the shortcuts.xml chapter: the saved macros.
	//
	// Windows sources: Parameters.cpp:1676-1727 (the load() chapter),
	// :2924-2935 (getMacrosFromXmlTree), :4073-4094 (feedMacros),
	// :4096-4176 (getActions), :4329-4351 (getShortcuts), :4738-4766
	// (insertMacro), :5018-5108 (writeShortcuts), :6941-6948 + :8196-8202
	// (the config.xml "shortcutsXmlHMAC" GUIConfig entry) and
	// Parameters.h:1816/1875/1880/1885/1888/1905 (the members).
	//
	// The file is read into _pXmlShortcutDoc and, since Phase 45, all five of its
	// sections are read: <InternalCommands> and <ScintillaKeys> are the Shortcut
	// Editor's overrides (below), <Macros> and <UserDefinedCommands> the Macro
	// and Run menus' (the Run menu itself is Phase 57) and <PluginCommands> the
	// plugins' (Phase 60+ — the list it re-keys is filled by the plugin loader,
	// so its entries are dropped on save until then, exactly as on a Windows
	// install where that plugin is not loaded). writeShortcuts (below) replaces
	// all five sections from the model, as the reference does.
	// -----------------------------------------------------------------------

	// Parameters.cpp:1676-1727 — the shortcuts.xml chapter of load(): the path,
	// the model-file copy / generate-from-scratch bootstrap, the on-disk HMAC,
	// and the document load + getMacrosFromXmlTree. Port seam: exposed as a
	// method (like loadSessionXml) so the suite can re-run it on redirected
	// directories.
	void loadShortcutsXml();

	// Parameters.h:1880 — <userPath>/shortcuts.xml.
	const std::wstring& getShortcutsPath() const { return _shortcutsPath; }

	// Parameters.h:1888 — the saved macros, in file order. The id of entry i is
	// ID_MACRO + i (feedMacros), which is what the Macro menu item carries and
	// what Notepad_plus::command() maps back through this list.
	std::vector<MacroShortcut>& getMacroList() { return _macros; }

	// Parameters.h:1634 — the Macro menu's dynamic region (the labels + the
	// optional folder names the items are grouped under).
	DynamicMenu& getMacroMenuItems() { return _macroMenuItems; }

	// Parameters.h:1875 + :1885 — shortcuts.xml is only rewritten on exit when
	// something changed it (writeShortcuts:5020 bails on the flag).
	void setShortcutDirty() { _isAnyShortcutModified = true; }
	bool isShortcutModified() const { return _isAnyShortcutModified; }

	// PORT SEAM (Phase-44 suite): the reference only ever *sets* the dirty flag
	// (Parameters.h:1875) and clears it nowhere — the Shortcut Mapper's Apply
	// (Phase 45) is its only other writer, and writeShortcuts leaves it set for
	// the process lifetime. The suite needs to put the flag back after exercising
	// the write side, so a user's shortcuts.xml is not rewritten by an unrelated
	// later quit.
	void setShortcutModified(bool isModified) { _isAnyShortcutModified = isModified; }

	// Parameters.cpp:2924-2935 — verbatim.
	bool getMacrosFromXmlTree();

	// Parameters.cpp:4073-4094 — verbatim (the Shortcut Editor's own feed is
	// Phase 45; feedShortcut is not ported).
	void feedMacros(const NppXml::Element& element);

	// Parameters.cpp:4096-4176 — verbatim, including the EOL normalizer that
	// mirrors the recorder's live one (old macros saved a CR and a LF as two
	// steps; the fold is the same rule, applied to the file).
	static void getActions(const NppXml::Element& element, Macro& macro);

	// Parameters.cpp:4329-4351 — verbatim: name / Ctrl / Alt / Shift / Key
	// (+ FolderName), false when the Key attribute is missing.
	static bool getShortcuts(const NppXml::Element& element, Shortcut& sc, std::string* folderName = nullptr);

	// Parameters.cpp:4738-4766 — verbatim (the <Macro> node + its <Action> list).
	static void insertMacro(NppXml::Element& macrosRoot, const MacroShortcut& macro, const std::string& folderName);

	// Parameters.cpp:5018-5108 — the write side + the HMAC recalculation that
	// must happen before saveGUIParams writes config.xml
	// (NppBigSwitch.cpp:3023-3026).
	void writeShortcuts();

	// Parameters.cpp:8196-8202 — the config.xml "shortcutsXmlHMAC" entry
	// (Tier-2 targeted writer, the searchEngine/DarkMode precedent).
	bool writeShortcutsXmlHMACConfig();

	// -----------------------------------------------------------------------
	// Phase 72 — the context-menu customization chapter: contextMenu.xml (the
	// edit-zone popup) and tabContextMenu.xml (the tab popup), the same files,
	// the same format, the same per-user location as the Windows install.
	//
	// Windows sources: Parameters.cpp:651 (CONTEXTMENUXML_FILENAME), :1731-1768
	// (the two chapters of load()), :3027-3080 (getCmdIdFromMenuEntryItemName),
	// :3082-3105 (getPluginCmdIdFromMenuEntryItemName), :3107-3180
	// (getContextMenuFromXmlTree), NppConstants.h:470-550
	// (CONTEXTMENU_XML_CONTENT), Parameters.h:1632-1637 + :1819-1820 +
	// :1903-1904 (the accessors and the members), NppXml.h:59
	// (loadFileContextMenu's parse flags).
	// -----------------------------------------------------------------------

	// Parameters.cpp:1731-1768 — the two chapters of load(), in the
	// reference's order: contextMenu.xml (path, model-copy /
	// generate-from-scratch bootstrap, document load — a failure is a load
	// failure there) then tabContextMenu.xml (optional: no model file, no
	// generation, and a missing or broken file simply leaves no document).
	// Port seam: exposed as a method so the suite can re-run it on redirected
	// directories, like loadShortcutsXml.
	void loadContextMenuXmls();

	// Parameters.h:1880's siblings — <userPath>/contextMenu.xml and
	// <userPath>/tabContextMenu.xml. getContextMenuPath() is Parameters.h's
	// accessor IDM_SETTING_EDITCONTEXTMENU opens the file through
	// (NppCommands.cpp:3534).
	const std::wstring& getContextMenuPath() const { return _contextMenuPath; }
	const std::wstring& getTabContextMenuPath() const { return _tabContextMenuPath; }

	// Parameters.h:1632-1637 — the two resolved item lists and the "the user
	// customized this popup" answer. Both answers are `!empty()`: an XML file
	// that resolves to nothing (every name wrong, say) is not a custom menu,
	// which is why the reference asks the list, not the document.
	std::vector<MenuItemUnit>& getContextMenuItems() { return _contextMenuItems; }
	std::vector<MenuItemUnit>& getTabContextMenuItems() { return _tabContextMenuItems; }
	bool hasCustomContextMenu() const { return !_contextMenuItems.empty(); }
	bool hasCustomTabContextMenu() const { return !_tabContextMenuItems.empty(); }

	// Parameters.cpp:3107-3180 — resolve one of the two files against the two
	// real menus (the main menu and the Plugins popup) into the matching item
	// list. `mainMenu`/`pluginsMenu` are the port's MenuNode view of the two
	// HMENU handles (NppMenuTree.h); `isEditCM` picks the document and the
	// section name exactly as the reference's ternaries do. The reference
	// writes into the member; so does this.
	bool getContextMenuFromXmlTree(const NppMenuNode& mainMenu,
	                               const NppMenuNode* pluginsMenu,
	                               bool isEditCM = true);

	// Parameters.h:1701-1702 — the two name walkers, verbatim apart from the
	// handle type (NppMenuTree.h). Public there and here: the suite walks them
	// directly, and the second one is what a plugin item resolves through.
	int getCmdIdFromMenuEntryItemName(const NppMenuNode& mainMenu,
	                                  const std::wstring& menuEntryName,
	                                  const std::wstring& menuItemName);
	int getPluginCmdIdFromMenuEntryItemName(const NppMenuNode& pluginsMenu,
	                                        const std::wstring& pluginName,
	                                        const std::wstring& pluginCmdName);

	// PORT SEAM (Phase-72 suite): the reference drops the two item lists only
	// by never re-running the chapter; the suite re-runs it on redirected
	// directories, so the lists need an explicit reset between runs.
	void clearContextMenuItems() { _contextMenuItems.clear(); _tabContextMenuItems.clear(); }

	// -----------------------------------------------------------------------
	// Phase 45 — the Shortcut Editor's half of the same chapter.
	//
	// Windows sources: Parameters.cpp:1174-1182 (the singleton ctor's
	// initMenuKeys/initScintillaKeys), :2910-2921 + :2966-2977 (the two
	// get*FromXmlTree), :2979-3008 (initMenuKeys/initScintillaKeys),
	// :4044-4071 (feedShortcut), :4177-4200 (feedUserCmds), :4202-4235
	// (feedPluginCustomizedCmds), :4238-4297 (feedScintKeys), :4299-4327
	// (getInternalCommandShortcuts), :4723-4736 (insertCmd), :4767-4784
	// (insertUserCmd), :4786-4798 (insertPluginCmd), :4800-4825 (insertScintKey),
	// :5018-5107 (writeShortcuts, all five sections), :9151-9177 (the three
	// add*ModifiedIndex) and Parameters.h:1615-1642 + :1886-1894 (the members).
	//
	// `_shortcuts` is the Shortcut Editor's Main-menu tab and, on Windows, the
	// only source of the process' accelerator table (Accelerator::updateShortcuts
	// reads nothing else for the built-in commands); `_scintillaKeyCommands` is
	// the Scintilla-commands tab and the source of every SCI_ASSIGNCMDKEY. Both
	// are static-size: they are built from the two hard-coded tables
	// (NppShortcutDefs.h) once, before the file's overrides are replayed, and
	// only the *_modified/_customized index lists ever change size.
	// -----------------------------------------------------------------------

	// Parameters.h:1615 — verbatim ("has the static table been built at all?").
	bool isRemappingShortcut() const { return _shortcuts.size() != 0; }

	// Parameters.h:1617-1628 — verbatim.
	std::vector<CommandShortcut>& getUserShortcuts() { return _shortcuts; }
	std::vector<UserCommand>& getUserCommandList() { return _userCommands; }
	std::vector<PluginCmdShortcut>& getPluginCommandList() { return _pluginCommands; }
	std::vector<size_t>& getPluginModifiedKeyIndices() { return _pluginCustomizedCmds; }
	std::vector<ScintillaKeyMap>& getScintillaKeyList() { return _scintillaKeyCommands; }
	std::vector<int>& getScintillaModifiedKeyIndices() { return _scintillaModifiedKeyIndices; }
	void addUserModifiedIndex(size_t index);
	void addPluginModifiedIndex(size_t index);
	void addScintillaModifiedIndex(int index);

	// Parameters.h:1635 — the Run menu's dynamic region (the labels + folder
	// names, filled by feedUserCmds; the menu itself is Phase 57).
	DynamicMenu& getRunMenuItems() { return _runMenuItems; }

	// Parameters.h:1699-1701 — verbatim. The reference calls it from
	// Notepad_plus::init right after the plugins have handed over their command
	// lists (Notepad_plus.cpp:763); until the plugin loader lands (Phase 59) the
	// list it re-keys is empty, so the call is a no-op.
	bool reloadPluginCmds() {
		return getPluginCmdsFromXmlTree();
	}

	// PORT SEAM (Phase-45 accelerator layer): the Shortcut Editor's
	// "did this row leave its shipped default?" question, which the reference
	// never asks — its accelerator table is rebuilt from the rows themselves, so
	// a row that keeps its default needs no special case. The port renders each
	// row's *default* combo through its own curated macOS table (some Windows
	// keys have no Cocoa counterpart, see NppCommandDispatcher.mm), so the
	// rebuild needs to know whether a row is still on its default.
	bool isUserModifiedIndex(size_t index) const;

	// Parameters.cpp:2979-2992 — verbatim: one CommandShortcut per winKeyDefs
	// row, the `isDuplicated` flag set for a row whose command id equals the
	// previous row's (that is what _nth/_nth="1" means).
	void initMenuKeys();

	// Parameters.cpp:2994-3008 — verbatim: consecutive scintKeyDefs rows with the
	// same SCI_* id fold into one ScintillaKeyMap with several combinations.
	void initScintillaKeys();

	// Parameters.cpp:2910-2921 / :2938-2949 / :2952-2963 / :2966-2977 — verbatim.
	bool getShortcutsFromXmlTree();
	bool getUserCmdsFromXmlTree();
	bool getPluginCmdsFromXmlTree();
	bool getScintKeysFromXmlTree();

	// Parameters.cpp:4044-4071 / :4177-4200 / :4202-4235 / :4238-4297 — verbatim.
	void feedShortcut(const NppXml::Element& element);
	void feedUserCmds(const NppXml::Element& element);
	void feedPluginCustomizedCmds(const NppXml::Element& element);
	void feedScintKeys(const NppXml::Element& element);

	// Parameters.cpp:4299-4327 — verbatim (the <Shortcut> of an
	// <InternalCommands> entry: same attributes as getShortcuts, plus the `nth`
	// attribute and "no Key attribute → the row is not overridden at all").
	static bool getInternalCommandShortcuts(const NppXml::Element& element, CommandShortcut& cs, std::string* folderName = nullptr);

	// Parameters.cpp:4723-4736 / :4767-4784 / :4786-4798 / :4800-4825 — verbatim.
	static void insertCmd(NppXml::Element& cmdRoot, const CommandShortcut& cmd);
	static void insertUserCmd(NppXml::Element& userCmdRoot, const UserCommand& userCmd, const std::string& folderName);
	static void insertPluginCmd(NppXml::Element& pluginCmdRoot, const PluginCmdShortcut& pluginCmd);
	static void insertScintKey(NppXml::Element& scintKeyRoot, const ScintillaKeyMap& scintKeyMap);

	~NppParameters();

private:
	NppParameters() = default;
	NppParameters(const NppParameters&) = delete;
	NppParameters(NppParameters&&) = delete;
	NppParameters& operator=(const NppParameters&) = delete;

	// Parameters.h:2069 — the gr0…gr12 bitmask writer (writeLangsExcluded-
	// Config's helper, Parameters.cpp:8461-8545, Phase 56). Private in the
	// reference, and in the port.
	void writeExcludedLangList(NppXml::Element& element) const;

	// Parameters.h:1816 — shortcuts.xml (Phase 44). The reference keeps the raw
	// document pointer (not the XmlDocPath pair) because the path is a member of
	// its own, _shortcutsPath.
	NppXml::Document _pXmlShortcutDoc = nullptr;

	// Parameters.h:1880 + :1677-1679 — <userPath>/shortcuts.xml.
	std::wstring _shortcutsPath;

	// Parameters.h:1819-1820 + :1903-1904 — the two context-menu documents (the
	// edit-zone one and the tab one) and the two resolved item lists. The
	// documents are the parsed files; the lists are what the popups are built
	// from, and "did the user customize this popup?" is asked of the LIST
	// (Parameters.h:1636-1637 — `!empty()`), so a file whose names all fail to
	// resolve behaves exactly like no file at all.
	NppXml::Document _pXmlContextMenuDoc = nullptr;    // contextMenu.xml
	NppXml::Document _pXmlTabContextMenuDoc = nullptr; // tabContextMenu.xml
	std::vector<MenuItemUnit> _contextMenuItems;
	std::vector<MenuItemUnit> _tabContextMenuItems;
	std::wstring _contextMenuPath;
	std::wstring _tabContextMenuPath;

	// Parameters.h:1885 — writeShortcuts' "nothing changed" bail-out flag.
	bool _isAnyShortcutModified = false;

	// Parameters.h:1888 — the saved macros (Phase 44).
	std::vector<MacroShortcut> _macros;

	// Parameters.h:1905 — the Macro menu's dynamic region (Phase 44).
	DynamicMenu _macroMenuItems;

	// Parameters.h:1886-1894 + :1906 — the Shortcut Editor's tables (Phase 45).
	// The two "static size" vectors are built once by initMenuKeys/
	// initScintillaKeys from the shipped default tables (NppShortcutDefs.h) and
	// only ever modified in place; the index lists are what writeShortcuts
	// replays, which is why they must never be re-sorted or re-numbered.
	std::vector<CommandShortcut> _shortcuts;			//main menu shortcuts. Static size
	std::vector<size_t> _customizedShortcuts;			//altered main menu shortcuts. Indices static. Needed when saving alterations
	std::vector<UserCommand> _userCommands;			//run shortcuts, dynamic size, defined on loading run commands and adding/deleting them
	std::vector<PluginCmdShortcut> _pluginCommands;	//plugin commands, dynamic size, defined on loading plugins
	std::vector<size_t> _pluginCustomizedCmds;			//plugincommands that have been altered. Indices determined after loading ALL plugins. Needed when saving alterations

	std::vector<ScintillaKeyMap> _scintillaKeyCommands;	//scintilla keycommands. Static size
	std::vector<int> _scintillaModifiedKeyIndices;		//modified scintilla keys. Indices static, determined by searching for commandId. Needed when saving alterations

	// Parameters.h:1906 — the Run menu's dynamic region (feedUserCmds fills it;
	// the menu itself is Phase 57).
	DynamicMenu _runMenuItems;

	// Parameters.h:1810 — config.xml.
	XmlDocPath _xmlUserDoc{};

	// Parameters.h:1809 — langs.xml (Phase 35).
	XmlDocPath _pXmlDoc{};

	// Parameters.h:1811 — stylers.xml (Phase 37). The active style document
	// — _nppGUI._themeName when a theme file is active (Phase 38), the
	// stylers.xml path otherwise (the :1533-1536 fallback).
	XmlDocPath _pXmlUserStylerDoc{};

	// Parameters.cpp:1523 — <userPath>/stylers.xml (Phase 37).
	std::wstring _stylerPath;

	// Parameters.h:1855-1856 — the two live style tables (Phase 37): the
	// per-lexer <LexerType> tables (makeStyle) and the global widget table
	// (performGlobalStyles and friends).
	NppLexerStylerArray _lexerStylerVect;
	NppStyleArray _widgetStyleArray;

	// Parameters.h:1901 — Phase 38: the theme chooser state (list of
	// selectable theme files + the per-theme save-path map that redirects
	// writes of bundled themes into the user directory).
	ThemeSwitcher _themeSwitcher;
	// Parameters.h:1818/1897 + the Phase 61 chapter members — the loaded
	// language pack document (nullptr = built-in English), the language
	// chooser state, and the speaker registered by the app shell.
	NppXml::Document _pXmlNativeLangDoc = nullptr; // nativeLang.xml
	LocalizationSwitcher _localizationSwitcher;
	NativeLangSpeaker* _pNativeLangSpeaker = nullptr;
	std::wstring _startWithLocFileName;
	// Phase 39 — the UDL chapter members (Parameters.h:1794-1801 pattern:
	// the NB_MAX_USER_LANG container array + count, the default shared
	// userDefineLang.xml doc and the per-file state list; the paths are the
	// load() chapter's _userDefineLangPath/_userDefineLangsFolderPath).
	std::unique_ptr<UserLangContainer> _userLangArray[NB_MAX_USER_LANG]{};
	int _nbUserLang = 0;
	XmlDocPath _pXmlUserLangDoc;
	std::vector<UdlXmlFileState> _pXmlUserLangsDoc;
	std::wstring _userDefineLangPath;
	std::wstring _userDefineLangsFolderPath;
	COLORREF _currentDefaultFgColor = 0;
	COLORREF _currentDefaultBgColor = 0;

	// Parameters.h:1546 — Phase 38: the font families for the Style
	// Configurator's font combo (prepareFontsFamilies).
	std::vector<std::wstring> _fontlist;

	// Parameters.h:1869-1872 — Phase 38: the individual tab hues (factory
	// values verbatim; initTabCustomColors overwrites slots whose
	// "Tab color N" style carries a real color) + the Find-dialog
	// status-message colors.
	std::array<NppHlsColour, TAB_COLORS_COUNT> individualTabHuesFor_Dark{ { NppHlsColour{37, 60, 60}, NppHlsColour{70, 60, 60}, NppHlsColour{144, 70, 60}, NppHlsColour{255, 60, 60}, NppHlsColour{195, 60, 60} } };
	std::array<NppHlsColour, TAB_COLORS_COUNT> individualTabHues{ { NppHlsColour{37, 210, 150}, NppHlsColour{70, 210, 150}, NppHlsColour{144, 210, 150}, NppHlsColour{255, 210, 150}, NppHlsColour{195, 210, 150} } };

	std::array<COLORREF, 4> findDlgStatusMessageColor{ red, blue, darkGreen, orange };

	// Parameters.h:1828-1829 — the language definition table (Phase 35).
	std::unique_ptr<Lang> _langList[NB_LANG] = { nullptr };
	int _nbLang = 0;

	// Parameters.h:1846-1847 — the external-lexer half. The container array
	// arrives with the external-lexer loader (plugins/externallexers/*.xml,
	// plugin-system territory); the counter stays 0 exactly like the
	// reference on a machine without those files.
	int _nbExternalLang = 0;

	// Parameters.h:1832-1836 — recent-file history state, verbatim.
	std::unique_ptr<std::wstring> _LRFileList[NB_MAX_LRF_FILE] = { nullptr };
	int _nbRecentFile = 0;
	UINT _nbMaxRecentFile = 10;
	bool _putRecentFileInSubMenu = false;
	int _recentFileCustomLength = RECENTFILES_SHOWFULLPATH;	//	<0: Full File Path Name

	// Parameters.h:1921 — Phase 56: the working directory the open/save dialogs
	// start in (see the getWorkingDir/setWorkingDir pair above). The reference
	// seeds it with GetCurrentDirectory at load (Parameters.cpp:1170-1172); the
	// port seeds it with getcwd, which is the same value on both platforms for a
	// normally launched app ("/").
	std::wstring _currentDirectory;

	// Parameters.h:1949 — Phase 56: the elevation flag (see isAdmin above).
	bool _isAdminMode = false;

	// Parameters.h:1916-1918 — Phase 58: the cloud-choice state behind
	// Preferences ▸ Cloud & Link (see the setCloudChoice/removeCloudChoice/
	// isCloudPathChanged trio above). The reference detects <userPath>\
	// cloud\choice at init (Parameters.cpp:1377-1402) and switches the
	// settings folder to its content before any file is read.
	bool _isCloud = false;
	std::wstring _initialCloudChoice;
	// The reference's getSettingsFolder() recomputes %APPDATA%\Notepad++ on
	// every call (Parameters.cpp:1283-1295), so the choice file lives in the
	// LOCAL folder even once the settings folder is the cloud one. The port
	// snapshots that local folder at load() time for the same effect.
	std::wstring _localSettingsFolder;

	// Parameters.h:1953 — Phase 58: the "nppAutoUpdateDisabled" marker-file
	// flag (reference Parameters.cpp:1940 — a Windows Store-build gate).
	// Phase 71: fed the reference's way — the marker file's mere existence
	// beside the executable (installer/xml4Config/disableNppAutoUpdate.xml is
	// what a distributor drops there). With it, the Help menu loses its two
	// updater rows and the Backup page its Auto-updater row, and the startup
	// check never runs (winmain.cpp:990, Notepad_plus.cpp:573).
	bool _isNppAutoUpdateDisabled = false;

	// Parameters.h:1945-1948 (Phase 71) — the staged updater run. Empty
	// `_wingupFullPath` means "nothing staged", which is the state every road
	// but Plugins Admin leaves them in; the WM_CLOSE tail fires the run only
	// when a staging site filled them (NppBigSwitch.cpp:3082-3088).
	std::wstring _wingupFullPath;
	std::wstring _wingupParams;
	std::wstring _wingupDir;
	bool _isElevationRequired = false;

	// Parameters.h:1955-1956 (Phase 71) — the end-session state. See the four
	// accessors above for what each means and why neither is ever reset.
	bool _isEndSessionStarted = false;
	bool _isEndSessionCritical = false;

	// Parameters.h:1898 — Phase 41: the `-export=functionList` flag (see the
	// setter/getter pair above).
	bool _doFunctionListExport = false;

	// Phase 68 — the command-line chapter's state (Parameters.h:1849-1850,
	// :1865, :1899). _cmdLineParams is the DTO the receiver of a handoff
	// replaces with the sender's; _cmdLineString is the verbatim command line,
	// which the Debug Info dialog prints (Notepad_plus::doDebugInfo reads
	// getCmdLineString) and which the handoff forwards as its own message.
	CmdLineParamsDTO _cmdLineParams;
	std::wstring _cmdLineString;
	std::wstring _titleBarAdditional;            // Parameters.h:1865 (-titleAdd=)
	bool _doPrintAndExit = false;                // Parameters.h:1899 (-quickPrint)
	bool _isMonitoringMode = false;              // Parameters.h:1933 (-monitoringMode)
	std::wstring _cmdSettingsDir;                // Parameters.h:1864 (-settingsDir=)
	bool _asNotepadStyle = false;                // Parameters.h:1931 (asNotepad.xml)

	// PORT SEAM (Phase 68) — see setPlainMessageBoxHandler.
	PlainMessageBoxHandler _plainMsgBoxHandler;

	// Phase 24 — session chapter (Parameters.h:1838/1958-1959 + the
	// _loadedSessionFullFilePath accessor pair). Defaults verbatim.
	Session _session;                              // Parameters.h:1565 getSession() target
	std::wstring _sessionPath;                     // <userPath>/session.xml (loadSessionXml)
	std::wstring _loadedSessionFullFilePath;       // user-created session file of the loaded session
	bool _isPlaceHolderEnabled = false;            // Parameters.h:1958
	bool _theWarningHasBeenGiven = false;          // Parameters.h:1959

	// Phase 25 — Find chapter state (Parameters.h:1956-1957 area: the
	// _findHistory + _nppGUI members). Defaults verbatim (in-struct).
	FindHistory _findHistory;                      // Parameters.h:1876 getFindHistory() target
	NppGUI _nppGUI;                                // Parameters.h:1781 getNppGUI() target

	// Parameters.h:1827 — the editor view parameters (Phase 52). The reference
	// keeps exactly one instance, fed by <GUIConfig name="ScintillaPrimaryView">
	// and mutated by Preferences ▸ Margins/Border/Edge; the port's App-layer
	// seam nppSharedSvp() (NppEditorView.mm) returns this member, so the editor
	// configuration code and the Preferences page share the reference's single
	// state home instead of a second copy.
	ScintillaViewParams _svp;                      // Parameters.h:1827 getSVP()
	ColumnEditorParam _columnEditParam;            // Parameters.h:1782 (Phase 30)

	// Parameters.h:1924-1925 — Phase 47: the Folder as Workspace roots loaded
	// from config.xml's <FileBrowser> chapter (feedFileBrowserParameters) and
	// consumed by the first panel launch (NppCommands.cpp:1219
	// launchFileBrowser(..., &getFileBrowserRoots())). _fileBrowser-
	//SelectedItemPath is the "latestSelectedItem" attribute, restored as the
	// selection on that first launch.
	std::vector<FileBrowserRootsInfo> _fileBrowserRoots;
	std::wstring _fileBrowserSelectedItemPath;

	// Parameters.h:1922 — Phase 48: the three Project Panels' workspace file
	// paths (feedProjectPanelsParameters read, setWorkSpaceFilePath the quit
	// write, launchProjectPanel the consumers).
	std::wstring _workSpaceFilePaths[3];
};
