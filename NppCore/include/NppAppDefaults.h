// NppAppDefaults.h — the Parameters.h data types the Buffer data model needs,
// plus the factory-defaults seam Buffer reads instead of the (not yet
// ported) NppParameters god-singleton.
//
// Windows: Buffer.{h,cpp} pulls settings live from NppParameters::getInstance()
// (NewDocDefaultSettings, NppGUI read-only flags, tab-compact length,
// network-issue logging flag, user path, NativeLangSpeaker RTL) and resolves
// languages through the NppParameters language tables.
// macOS port (Phase 8, same pattern as Phase 7's nppSvp()/
// nppDefaultGlobalStyles()): the *types* below are ported verbatim from
// Parameters.h with their inline Windows defaults, and one mutable
// singleton carries the factory values. Replacement schedule:
//   • config.xml loading   -> Phase 21 (NppParameters port feeds these fields)
//   • Preferences UI       -> Phase 43 (writes them back, same as Windows)
//   • langs.model.xml      -> Phase 35 (implements the nppLang* seam below)
//   • localization RTL     -> Phase 61 (NativeLangSpeaker port feeds _isRTL)
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "NppBaseTypes.h"
#include "NppColors.h"      // COLORREF (TbIconInfo::_tbCustomColor)
#include "NppConstants.h"   // TAB_ flag set (NppGUI::_tabStatus), toolBarStatusType, FluentColor
#include "NppCore.h"        // NppCore::versionInternalString() — the version block
#include "NppDocking.h"     // NppDockingManagerData (NppGUI::_dockingData)
#include "NppConstants.h"

struct NppStyleArray;   // NppGlobalStyles.h (nppGetLexerStylerByName return)

// Parameters.h:86-97 — per-view scroll/caret state saved & restored per
// buffer (verbatim).
struct Position
{
	intptr_t _firstVisibleLine = 0;
	intptr_t _startPos = 0;
	intptr_t _endPos = 0;
	intptr_t _xOffset = 0;
	intptr_t _selMode = 0;
	intptr_t _scrollWidth = 1;
	intptr_t _offset = 0;
	intptr_t _wrapCount = 0;
};

// Parameters.h:99-126 — per-view document-map state (verbatim).
struct MapPosition
{
private:
	static constexpr intptr_t _maxPeekLenInKB = 512; // 512 KB
public:
	intptr_t _firstVisibleDisplayLine = -1;

	intptr_t _firstVisibleDocLine = -1; // map
	intptr_t _lastVisibleDocLine = -1;  // map
	intptr_t _nbLine = -1;              // map
	intptr_t _higherPos = -1;           // map
	intptr_t _width = -1;
	intptr_t _height = -1;
	intptr_t _wrapIndentMode = -1;

	intptr_t _KByteInDoc = _maxPeekLenInKB;

	bool _isWrap = false;
	bool isValid() const { return (_firstVisibleDisplayLine != -1); }
	bool canScroll() const { return (_KByteInDoc < _maxPeekLenInKB); } // _nbCharInDoc < _maxPeekLen : Don't scroll the document for the performance issue
	static constexpr intptr_t getMaxPeekLenInKB() { return _maxPeekLenInKB; }
};

// Parameters.h:496-505 — new-document defaults (verbatim; _format's
// EolType::osdefault resolves to unix on macOS — documented per-platform
// value of that enum member in NppConstants.h).
struct NewDocDefaultSettings final
{
	EolType _format = EolType::osdefault;
	UniMode _unicodeMode = uniUTF8_NoBOM;
	bool _openAnsiAsUtf8 = true;
	LangType _lang = L_TEXT;
	std::wstring _udl;
	int _codepage = -1; // -1 when not using
	bool _addNewDocumentOnStartup = false;
	bool _useContentAsTabName = false;
};

// Parameters.h:703-716 — large-file restrictions (verbatim, defaults incl.).
struct LargeFileRestriction final
{
	int64_t _largeFileSizeDefInByte = NPP_STYLING_FILESIZE_LIMIT_DEFAULT;
	bool _isEnabled = true;

	bool _deactivateWordWrap = true;

	bool _allowBraceMatch = false;
	bool _allowAutoCompletion = false;
	bool _allowSmartHilite = false;
	bool _allowClickableLink = false;

	bool _suppress2GBWarning = false;
};

// Parameters.h:970-1028 — one language's definition table entry (verbatim).
// The table itself is filled by the Phase-35 langs.model.xml loader.
struct Lang final
{
	LangType _langID = L_TEXT;
	std::wstring _langName;
	std::wstring _defaultExtList;
	std::string _langKeyWordList[NB_LIST];
	std::string _pCommentLineSymbol;
	std::string _pCommentStart;
	std::string _pCommentEnd;

	int _tabSize = -1;
	bool _isTabReplacedBySpace = false;
	bool _isBackspaceUnindent = false;

	Lang() noexcept = default;

	Lang(LangType langID, const wchar_t* name, const wchar_t* extLst, const char* commentLine, const char* commentStart, const char* commentEnd, int tabInfo, bool isBackspaceUnindent) noexcept
		: _langID(langID), _langName(name), _defaultExtList(extLst)
		, _pCommentLineSymbol(commentLine), _pCommentStart(commentStart), _pCommentEnd(commentEnd)
		, _isBackspaceUnindent(isBackspaceUnindent)
	{
		setTabInfo(tabInfo);
	}

	~Lang() = default;

	void setTabInfo(int tabInfo)
	{
		static constexpr int MASK_ReplaceBySpc = 0x80;
		static constexpr int MASK_TabSize = 0x7F;
		if (tabInfo != -1 && tabInfo & MASK_TabSize)
		{
			_isTabReplacedBySpace = (tabInfo & MASK_ReplaceBySpc) != 0;
			_tabSize = tabInfo & MASK_TabSize;
		}
	}

	const wchar_t* getDefaultExtList() const {
		return _defaultExtList.c_str();
	}

	void setWords(const char* words, int index) {
		_langKeyWordList[index] = words;
	}

	const char* getWords(int index) const {
		return _langKeyWordList[index].c_str();
	}

	LangType getLangID() const { return _langID; }
	const wchar_t* getLangName() const { return _langName.c_str(); }

	int getTabInfo() const
	{
		if (_tabSize == -1) return -1;
		return (_isTabReplacedBySpace?0x80:0x00) | _tabSize;
	}
};

// Parameters.h:663-671 — TbIconInfo, the toolbar icon set + Fluent
// colourisation state the Preferences ▸ Toolbar page owns (Phase 53). The
// reference keeps per-theme copies in NppDarkMode's g_advOptions and syncs
// them at exit (NppDarkMode.cpp:668-674); the port has one live instance —
// the per-theme store lands with the dark-mode engine (Phase 55).
struct TbIconInfo
{
	toolBarStatusType _tbIconSet = toolBarStatusType::TB_STANDARD;

	// fluent icon color
	FluentColor _tbColor = FluentColor::defaultColor;

	// fluent icon custom color, used when _tbColor == FluentColor::custom
	COLORREF _tbCustomColor = 0;

	// does fluent icon use monochrome colorization
	bool _tbUseMono = false;
};

// The exact surface Buffer reads from NppParameters, with Windows' inline
// defaults (Parameters.h NppGUI: _isFullReadOnly/_isFullReadOnlySavingForbidden
// = false, _tabCompactLabelLen = 0 "no compacting", _doNppLogNetworkDriveIssue
// = false; NativeLangSpeaker RTL defaults false until a RTL locale loads).
struct NppAppDefaults
{
	NewDocDefaultSettings _newDoc;
	bool _isFullReadOnly = false;                  // NppGUI::_isFullReadOnly
	bool _isFullReadOnlySavingForbidden = false;   // NppGUI::_isFullReadOnlySavingForbidden
	bool _statusBarShow = true;                    // NppGUI::_statusBarShow (Parameters.h:722) — factory shown
	TbIconInfo _tbIconInfo;                        // NppGUI::_tbIconInfo (Parameters.h:719) — factory TB_STANDARD (Phase 53)
	bool _toolbarShow = true;                      // NppGUI::_toolbarShow (Parameters.h:720) — factory shown; written back at exit from the live band, like the reference's saveGUIParams (Notepad_plus.cpp:985)
	bool _forceTabbarVisible = false;              // NppGUI::_forceTabbarVisible (Parameters.h:732) — the TabBar chapter's hide="…" && !_forceTabbarVisible quirk (Phase 53)
	LargeFileRestriction _largeFileRestriction;
	bool _detectEncoding = true;                   // NppGUI::_detectEncoding (Parameters.h:763) — "Detect all non ANSI Encodings at load"
	bool _isFolderDroppedOpenFiles = false;        // NppGUI::_isFolderDroppedOpenFiles (Parameters.h:880) — "Open all files of folder instead of launching Folder as Workspace on folder dropping"
	// NppGUI::_tabStatus (Parameters.h:731) — the TAB_ flag set of
	// NppConstants.h; factory default TAB_DRAWTOPBAR | TAB_DRAWINACTIVETAB |
	// TAB_DRAGNDROP | TAB_REDUCE | TAB_CLOSEBUTTON | TAB_PINBUTTON.
	int _tabStatus = (TAB_DRAWTOPBAR | TAB_DRAWINACTIVETAB | TAB_DRAGNDROP |
	                  TAB_REDUCE | TAB_CLOSEBUTTON | TAB_PINBUTTON);
	UINT _tabCompactLabelLen = 0;                  // NppGUI::_tabCompactLabelLen (0 = no compacting)
	NppDockingManagerData _dockingData;            // NppGUI::_dockingData (Parameters.h:818) — docking framework state, config.xml Phase 21
	bool _logNetworkDriveIssue = false;            // NppParameters::_doNppLogNetworkDriveIssue
	int _fileAutoDetection = cdEnabled4CurrentFile; // NppGUI::_fileAutoDetection (Parameters.h:747) —
	                                                // cdDisabled/cdEnabled4AllFiles/cdEnabled4CurrentFile/
	                                                // cdAutoUpdate/cdGo2end (NppConstants.h); config.xml
	                                                // <GUIConfig name="autoDetect"> feeds Phase 43
	bool _saveAllConfirm = true;                     // NppGUI::_saveAllConfirm (Parameters.h:764) — the
	                                                 // Save All confirmation box (fileSaveAllConfirm,
	                                                 // NppIO.cpp:1907); "Always yes" clears it, the
	                                                 // Preferences ▸ MISC checkbox feeds Phase 43

	// ---- Session / snapshot section (Phase 24) — NppGUI fields, verbatim ----
	bool _rememberLastSession = true;                // NppGUI::_rememberLastSession (Parameters.h:758) —
	                                                 // <GUIConfig name="RememberLastSession">yes</GUIConfig>
	                                                 // (Parameters.cpp:6226-6229); gates session.xml load
	                                                 // (Notepad_plus_Window.cpp:185-190) + quit save
	bool _keepSessionAbsentFileEntries = false;      // NppGUI::_keepSessionAbsentFileEntries (Parameters.h:759) —
	                                                 // <GUIConfig name="KeepSessionAbsentFileEntries">
	                                                 // (Parameters.cpp:6231-6234); absent session files ask
	                                                 // the "File inaccessible" box (newPlaceholderDocument)
	std::wstring _definedSessionExt;                 // NppGUI::_definedSessionExt (Parameters.h:830) — factory
	                                                 // EMPTY: no extension counts as a session file
	                                                 // (isFileSession always false until Preferences sets one).
	                                                 // config.xml <GUIConfig name="sessionExt"> feed lands 43.
	bool _isCmdlineNosessionActivated = false;       // NppGUI::_isCmdlineNosessionActivated (Parameters.h:760) —
	                                                 // -nosession, arrives with the command-line port (65)
	bool isSnapshotMode() const { return _isSnapshotMode && _rememberLastSession && !_isCmdlineNosessionActivated; }
	                                                 // NppGUI::isSnapshotMode (Parameters.h:870) — verbatim
	bool _isSnapshotMode = true;                     // NppGUI::_isSnapshotMode (Parameters.h:871) — factory ON;
	                                                 // <GUIConfig name="Backup" isSnapshotMode=...> feeds it
	                                                 // (Parameters.cpp:6765)
	size_t _snapshotBackupTiming = 7000;             // NppGUI::_snapshotBackupTiming (Parameters.h:872) — the
	                                                 // backupDocument() thread period (Notepad_plus.cpp:8994,
	                                                 // floor 1000 ms); <Backup snapshotBackupTiming=...>
	std::wstring _dateTimeFormat = L"yyyy-MM-dd HH:mm:ss"; // NppGUI::_dateTimeFormat (Parameters.h:806, Insert Date Time customized — Phase 31)
	bool _dateTimeReverseDefaultOrder = false;     // NppGUI::_dateTimeReverseDefaultOrder (Parameters.h:807, Insert Date Time order)

	bool _muteSounds = false;                      // NppGUI::_muteSounds (Parameters.h:796; the "Misc" GUIConfig chapter joins with the Preference dialog (52) — the not-found beep of change-history navigation honors it meanwhile)
	// NppGUI backup section (Parameters.h:815-817, "Preferences > Backup") —
	// consumed by Notepad_plus::fileSave's backup-before-save step (Phase 20).
	// Factory default is bak_none (backup off); config.xml <Backup/> Phase 21,
	// Preferences UI Phase 43 write these, snapshot-mode fields arrive 24.
	BackupFeature _backup = bak_none;              // NppGUI::_backup
	bool _useDir = false;                          // NppGUI::_useDir (custom backup dir)
	std::wstring _backupDir;                       // NppGUI::_backupDir
	std::wstring _userPath;                        // NppParameters::getUserPath() (Phase 21 config dir)
	std::wstring _nppPath;                         // NppParameters::getNppPath() (Parameters.h:1644) —
	                                               // the model-file directory (langs.model.xml, Phase 35).
	                                               // Windows: the exe folder; Tier-2: the app bundle's
	                                               // Resources dir (set App-side at startup).
	std::wstring _pluginRootDir;                   // NppParameters::getPluginRootDir() (Parameters.h:1647,
	                                               // built at Parameters.cpp:1329-1330). Windows: <nppPath>\
	                                               // plugins; Tier-3 (PLUGIN_API.md §7.1): a macOS app bundle
	                                               // is code-sealed, so plugin packages live in the user
	                                               // config dir instead — <userPath>/plugins, which is also
	                                               // where Plugins Admin moves packages in and out of
	                                               // <root>/disabled (Phase 65).
	std::wstring _pluginConfigDir;                 // NppParameters::getUserPluginConfDir() (Parameters.h:1649,
	                                               // built at Parameters.cpp:1350-1358): Windows
	                                               // %APPDATA%\Notepad++\plugins\Config, the per-user plugin
	                                               // settings folder NPPM_GETPLUGINSCONFIGDIR reports and the
	                                               // folder Plugins Admin keeps the plugin index in. The
	                                               // reference has a second one, _pluginConfDir = the
	                                               // install-side <pluginRootDir>\Config (Parameters.cpp:1364-1365,
	                                               // "for plugin list home"); Tier-3: the port's install dir is
	                                               // the read-only bundle, so the two fold into this one —
	                                               // exactly the shape the reference's own local mode uses
	                                               // (_userPluginConfDir = _pluginRootDir + "Config",
	                                               // :1339-1340).
	std::wstring _nppVersionString;                // The reference's own file-version resource value
	                                               // (notepad++.exe's VS_FIXEDFILEINFO), which the reference
	                                               // reads through Version::setVersionFrom(GetModuleFileName())
	                                               // (Common.cpp:1990-2014, pluginsAdmin.cpp:895-899,
	                                               // PluginsManager.cpp:345-348). Tier-3: a Mach-O carries no
	                                               // version resource, so the app sets the string it also
	                                               // reports through NPPM_GETNPPVERSION ("8.991") and the
	                                               // version arithmetic reads that instead.
	bool _isRTL = false;                           // NativeLangSpeaker::isRTL() (Phase 61)
	bool _isEditZoneRTL = false;                   // NativeLangSpeaker::isEditZoneRTL() (Phase 61)
};

// Mutable singleton: Phase 21 (config.xml) / 43 (Preferences) / 58 (l10n)
// write these fields; tests may too. The Buffer port reads it at exactly the
// positions Windows reads NppParameters.
NppAppDefaults& nppAppDefaults();

// ScintillaEditView document-switch plumbing (activateBuffer) and view
// creation read this: NppParameters::getScintillaModEventMask()
// (Parameters.h:1783). The member default (Parameters.h:2010) is
//   SC_MOD_DELETETEXT | SC_MOD_INSERTTEXT | SC_PERFORMED_UNDO |
//   SC_PERFORMED_REDO | SC_MOD_CHANGEINDICATOR
// — config.xml "modified status sync" settings (Phase 21) may widen it;
// the value stays a plain unsigned long so this header needs no Scintilla.
unsigned long nppScintillaModEventMask();

// The Notepad++ version this port reports — the single source for both
// NPPM_GETNPPVERSION (NppBigSwitch.cpp:2531-2543, whose HIWORD/LOWORD packing
// the dispatcher reproduces) and the version arithmetic the plugin index's
// compatibility gate runs (pluginsAdmin.cpp:895-899, PluginsManager.cpp:345-348,
// where the reference reads the same number out of notepad++.exe's file-version
// resource). It is the reference's version, not the port's marketing version:
// plugins gate features on it, so answering the port's own number would switch
// off features the port does implement (docs/PLUGIN_API.md §7.5).
// Phase 81: the number is derived from the version block (NppCore.h, the port's
// copy of resource.h:20-30) instead of being written here a second time, so the
// ABI answer, the Debug Info dialog's first line and the packaged bundle's
// Info.plist are the same fact (docs/PACKAGING.md, "One version").
inline const std::wstring &nppReportedVersionString()
{
	static const std::string internal = NppCore::versionInternalString();
	static const std::wstring kVersion(internal.begin(), internal.end());
	return kVersion;
}

// An opt-in marker file that the reference reads from its install directory
// (`asNotepad.xml`, `disableNppAutoUpdate.xml`). On Windows the install
// directory is writable, so the marker has one home and the user can create it.
// A packaged macOS app is code-sealed — a file dropped into `Contents/Resources`
// invalidates the signature, and Gatekeeper then refuses to launch the app at
// all — so the port accepts the marker in the user's settings directory as well.
// That directory is the port's mapping of the reference's writable
// `%APPDATA%\Notepad++` (docs/PLATFORM_MAPPING.md, "Settings location"), and it
// is the only place a installed-bundle user can actually put a file.
// NppParameters::load() tries the install directory first, so a build tree and a
// portable `.app` behave exactly as before (docs/PACKAGING.md, "Files a signed
// bundle cannot carry"). Defined in Parameters.cpp.
bool nppUserMarkerExists(const wchar_t *markerName);

// NppParameters::isCurrentSystemCodepageUTF8() (Parameters.h:1710) — on
// Windows true only for the "Beta: Use Unicode UTF-8 for worldwide language
// support" system codepage; Notepad_plus.cpp:727-731 then disables ANSI +
// "Convert to ANSI" for the whole session. macOS has no ANSI codepage layer
// (every file read/write path is UTF-8), so the port is permanently in that
// state — the documented platform mapping (PLATFORM_MAPPING), and the same
// reason uni8Bit maps to Scintilla's default code page in -bufferUpdated:.
bool nppIsCurrentSystemCodepageUTF8();

// --- Language-resolution seam (Windows: NppParameters language tables) -----
// Phase 35 (langs.model.xml + user overrides) — these resolve through the
// NppParameters language table (loadLangsXml/getLangKeywordsFromXmlTree feed
// it at startup, the model merge updates it on upgrade). A miss resolves to
// the Windows fallback behaviour (no extension match -> L_TEXT; empty table
// entry -> nullptr), which is also what a failed langs.xml load leaves
// behind (the reference's isAllLoaded=false path with the table unfilled).
LangType nppLangFromExt(const wchar_t* ext);
const wchar_t* nppUserDefinedLangNameFromExt(const wchar_t* ext, const wchar_t* fileName);
Lang* nppGetLangFromIndex(int idx);

// NppParameters::getLangFromID (Parameters.h:1458) — the language-table entry
// for a LangType (Windows Window-menu "Sort By Type" column reads the entry's
// display name). nullptr until Phase 35 loads the table, which is the Windows
// behaviour for a language whose table entry is missing: the column falls
// back to the full-path comparison (WindowsDlg.cpp BufferEquivalent::compare).
Lang* nppGetLangFromID(LangType langID);

// --- Lexer-styler seam (Windows: NppParameters::getLStylerArray()) ----------
// getLangFromExt checks the stylers.xml per-lexer "user ext" list BEFORE the
// language table (Parameters.cpp:4459-4470). Live since Phase 37: the
// NppParameters stylers loader feeds the array from the user stylers.xml.
size_t nppGetNbLexerStylers();
const wchar_t* nppGetLexerStylerUserExt(size_t idx);   // nullptr when none
const wchar_t* nppGetLexerStylerName(size_t idx);      // nullptr when none

// ScintillaEditView::makeStyle's lookup (:1583, called by every defineDocType
// lexer installer). Live since Phase 37: NppParameters::getLStylerArray()
// .getLexerStylerByName over the table parsed from the user stylers.xml —
// every language gets its per-language colours + the styler keywords, and
// setJsLexer takes its modern branch (the "javascript.js" LexerType exists
// in the shipped model). A null styler is the reference's state when the
// user file lacks that LexerType: makeStyle applies no styles and the
// keywords fall through to the langs table alone (concatToBuildKeywordList).
const NppStyleArray* nppGetLexerStylerByName(const wchar_t* langName);

// Windows: NppParameters::getGlobalStylers()/getMiscStylerArray() (the two
// aliases of the one _widgetStyleArray, Parameters.h:1535-1537) — perform-
// GlobalStyles, the defineDocType head/tail, the EOL/NPC/custom-color and
// search-result readers all go through this seam exactly where the Windows
// code reads the singleton array. Live since Phase 37 (the stylers XML
// chapter): the Phase-7 factory seed nppDefaultGlobalStyles() is retired.
NppStyleArray& nppGlobalStylerArray();

// --- User-defined-language seam (Windows: NppParameters UDL containers) ----
// FileManager::newEmptyDocument validates NewDocDefaultSettings._udl against
// the loaded UDL list. Phase 39 (UDL/userDefine.lang) fills these; until
// then: zero user languages (the Windows fallback path resets _udl to L""
// and uses L_TEXT — the code path taken when no UDL is configured).
size_t nppGetNbUserLang();
const wchar_t* nppUserLangNameFromIndex(size_t idx); // nullptr when none

// StyleArray::addStyler's L_USER branch (Parameters.cpp:5487) names the UDL
// substyle entries through globalMappper().styleNameMapper — built from the
// UDL style list (UserDefineDialog.h:50). Phase 39 (UDL engine) fills it;
// until then the seam returns "" — exactly what the reference's std::map::
// operator[] yields for a mapper without UDL files (a fresh install).
std::string nppGetUdlStyleName(int styleID);

// --- Localization seam (Windows: NativeLangSpeaker::getLocalizedStrFromID) -
// Returns the localized string for `id`, falling back to `defaultValue`.
// Phase 61 (localization.xml/NativeLangSpeaker port) implements the lookup;
// until then the default (English) value is returned — the same result
// Windows produces with no language pack loaded. Used for the untitled-tab
// label "tab-untitled-string" (UNTITLED_STR "new ").
std::wstring nppLocalizedStr(const wchar_t* id, const std::wstring& defaultValue);

// NppParameters::addScintillaModEventMask (Parameters.h:1784) — `_sintillaModEventMask
// |= mask2Add`, the widening half of NPPM_ADDSCNMODIFIEDFLAGS (NppBigSwitch.cpp:
// 4141-4149): a plugin asks for the SCN_MODIFIED events it cares about, the host
// ORs them into the one mask every view then carries, and applies the widened mask
// to both views. The getter above is the read half; nothing else in this tree has
// ever widened it, because until Phase 86 the only writer was config.xml's
// "modified status sync" chapter, which sets rather than adds.
void nppAddScintillaModEventMask(unsigned long mask2Add);

// NppBigSwitch.cpp:1478-1517 — NPPM_ENCODESCI's answer. The reference reads the
// view's whole text, hands it to Utf8_16_Read, and answers (and stores in the
// buffer) the encoding that converter's detector found. This is that detector on
// its own: bytes in, UniMode out, no rewrite of anything. The two answers that
// matter are the ones a plugin can see and no one guesses: text that is pure
// 7-bit ASCII is uni7Bit (5), not uniUTF8, and text that is UTF-8 without a BOM
// is uniUTF8_NoBOM (4) — also 5 for an empty document, because the reference's
// loop runs zero times and leaves its ASCII flag set. The bytes must be the
// view's own: a BOM the buffer carries in its mode is not in Scintilla's text on
// either program, which is why this message really does drop a BOM'd buffer's
// BOM on Windows, and here.
UniMode nppDetectTextEncoding(const char *utf8Text, size_t len);
