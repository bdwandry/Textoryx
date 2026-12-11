// NppConstants.h — Notepad++ shared constants/enums, ported from
// PowerEditor/src/MISC/Common/NppConstants.h (Windows reference).
//
// PORTING NOTE: the Windows header is 550 lines mixing pure data with Win32
// UI plumbing (WM_USER messages, RGB(), REBARBANDINFO, UAC L"..." markers,
// window subclassing IDs). Only the platform-independent enums are ported
// here — enum names, members and values are byte-identical to the Windows
// file so both codebases share one data model. Win32-only constants are
// replaced by native macOS equivalents in their own ported modules and are
// intentionally absent here.
//
// Extend this file (same rule: verbatim enum bodies) as later phases need
// more of these enums.
#pragma once

#include <cstdint>
#include "NppBaseTypes.h"
#include "NppColors.h"   // COLORREF + RGB (Phase 55 — the g_cDefault* colourisation fallbacks)

enum changeHistoryState
{
	disable,
	margin,
	indicator,
	marginIndicator
};

enum folderStyle
{
	FOLDER_TYPE,
	FOLDER_STYLE_SIMPLE,
	FOLDER_STYLE_ARROW,
	FOLDER_STYLE_CIRCLE,
	FOLDER_STYLE_BOX,
	FOLDER_STYLE_NONE
};

enum lineWrapMethod
{
	LINEWRAP_DEFAULT,
	LINEWRAP_ALIGNED,
	LINEWRAP_INDENT
};

enum lineHiliteMode
{
	LINEHILITE_NONE,
	LINEHILITE_HILITE,
	LINEHILITE_FRAME
};

inline constexpr bool fold_expand = true;
inline constexpr bool fold_collapse = false;

// Windows NppConstants.h:24-25 verbatim (activateNextDoc's direction).
inline constexpr bool dirUp = true;
inline constexpr bool dirDown = false;

// Windows NppConstants.h:105 — SCI_SETMODEVENTMASK value that silences
// SCN_MODIFIED while a document pointer is swapped into a view.
inline constexpr int MODEVENTMASK_OFF = 0;

// View numbering — Notepad_plus_msgs.h:176-177 verbatim.
#define MAIN_VIEW 0
#define SUB_VIEW  1

// Notepad_plus.h:82-85 — docGotoAnotherEditView() transfer modes, verbatim.
enum FileTransferMode {
	TransferClone		= 0x01,
	TransferMove		= 0x02
};

// Notepad_plus.h:87-94 — Notepad_plus::_mainWindowStatus bitwise mask,
// verbatim. WindowUserActive marks the docked-user-dialog layout (Phase 45+);
// the dual-view phases use only the Main/Sub/Both bits.
enum WindowStatus {	//bitwise mask
	WindowMainActive	= 0x01,
	WindowSubActive		= 0x02,
	WindowBothActive	= 0x03,	//little helper shortcut
	WindowUserActive	= 0x04,
	WindowMask			= 0x07
};

enum TextCase : unsigned char
{
	UPPERCASE,
	LOWERCASE,
	PROPERCASE_FORCE,
	PROPERCASE_BLEND,
	SENTENCECASE_FORCE,
	SENTENCECASE_BLEND,
	INVERTCASE,
	RANDOMCASE
};

enum class NumBase : unsigned char
{
	BASE_10,
	BASE_16,
	BASE_08,
	BASE_02,
	BASE_16_UPPERCASE
};

enum class EolType : std::uint8_t
{
	windows,
	macos,
	unix,

	// special values
	unknown, // cannot be the first value for legacy code
	// macOS port: "system default" is unix EOL (see Buffer/EolType handling;
	// Windows reference used `osdefault = windows`). Kept under the same name
	// so ported logic reading `EolType::osdefault` behaves per-platform.
	osdefault = unix,
};

enum UniMode
{
	uni8Bit       = 0,  // ANSI
	uniUTF8       = 1,  // UTF-8 with BOM
	uni16BE       = 2,  // UTF-16 Big Endian with BOM
	uni16LE       = 3,  // UTF-16 Little Endian with BOM
	uniUTF8_NoBOM = 4,  // UTF-8 without BOM
	uni7Bit       = 5,  // 0 - 127 ASCII
	uni16BE_NoBOM = 6,  // UTF-16 Big Endian without BOM
	uni16LE_NoBOM = 7,  // UTF-16 Little Endian without BOM
	uniEnd
};

enum ChangeDetect
{
	cdDisabled               = 0x00,
	cdEnabled4AllFiles       = 0x01,
	cdEnabled4CurrentFile    = 0x02,
	cdAutoUpdate             = 0x04,
	cdGo2end                 = 0x08
};

enum BackupFeature
{
	bak_none,
	bak_simple,
	bak_verbose
};

enum OpenSaveDirSetting
{
	dir_followCurrent,
	dir_last,
	dir_userDef
};

enum MultiInstSetting
{
	monoInst,
	multiInstOnSession,
	multiInst
};

enum urlMode
{
	urlDisable,
	urlNoUnderLineFg,
	urlUnderLineFg,
	urlNoUnderLineBg,
	urlUnderLineBg,

	urlMin = urlDisable,
	urlMax = urlUnderLineBg
};

enum AutoIndentMode
{
	autoIndent_none,
	autoIndent_advanced,
	autoIndent_basic
};

enum SysTrayAction
{
	sta_none,
	sta_minimize,
	sta_close,
	sta_minimize_close
};

// NppConstants.h:223-231 (Phase 58: Preferences ▸ MISC's "rendering mode"
// combo). Windows text-rendering technologies; 5 (unavailable) is what the
// reference's runtime falls back to when DirectWrite cannot be created, and
// the MISC page disables the combo on it (preferenceDlg.cpp:3399-3408).
// Tier-4 on macOS (CoreText renders; the field only round-trips config.xml).
enum writeTechnologyEngine
{
	defaultTechnology,
	directWriteTechnology,
	directWriteRetainTechnology,
	directWriteDcTechnology,
	directWriteDX11Technology,
	directWriteTechnologyUnavailable
};

// --- Style/theming constants (Windows NppConstants.h:305-316, verbatim) ----
// Needed by the Phase-7 style application code (NppEditorView setStyle: /
// performGlobalStyles) and later by the Phase-37 theming engine.
enum FontStyle
{
	FONTSTYLE_NONE = 0,
	FONTSTYLE_BOLD = 1,
	FONTSTYLE_ITALIC = 2,
	FONTSTYLE_UNDERLINE = 4
};

inline constexpr int STYLE_NOT_USED = -1;

inline constexpr int COLORSTYLE_FOREGROUND = 0x01;
inline constexpr int COLORSTYLE_BACKGROUND = 0x02;
inline constexpr int COLORSTYLE_ALL = COLORSTYLE_FOREGROUND | COLORSTYLE_BACKGROUND;

// --- Phase 37 (stylers loader) additions ------------------------------------
// Style names — Windows MISC/Common/NppConstants.h:381-405, verbatim. The
// addDefaultStyles chapter (Parameters.cpp:5391) synthesizes the entries the
// user stylers.xml may be missing under exactly these names, and the tab
// context menu / find status bar / change-history margin readers look them
// up by the same strings.
inline constexpr const wchar_t TABBAR_ACTIVEFOCUSEDINDCATOR[] = L"Active tab focused indicator";
inline constexpr const wchar_t TABBAR_ACTIVEUNFOCUSEDINDCATOR[] = L"Active tab unfocused indicator";
inline constexpr const wchar_t TABBAR_ACTIVETEXT[] = L"Active tab text";
inline constexpr const wchar_t TABBAR_INACTIVETEXT[] = L"Inactive tabs";

inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_1[] = L"Tab color 1";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_2[] = L"Tab color 2";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_3[] = L"Tab color 3";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_4[] = L"Tab color 4";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_5[] = L"Tab color 5";

inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_DM_1[] = L"Tab color dark mode 1";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_DM_2[] = L"Tab color dark mode 2";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_DM_3[] = L"Tab color dark mode 3";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_DM_4[] = L"Tab color dark mode 4";
inline constexpr const wchar_t TABBAR_INDIVIDUALCOLOR_DM_5[] = L"Tab color dark mode 5";

inline constexpr const wchar_t VIEWZONE_DOCUMENTMAP[] = L"Document map";

inline constexpr const wchar_t FINDDLG_STAUSNOTFOUND_COLOR[] = L"Find status: Not found";
inline constexpr const wchar_t FINDDLG_STAUSMESSAGE_COLOR[] = L"Find status: Message";
inline constexpr const wchar_t FINDDLG_STAUSREACHED_COLOR[] = L"Find status: Search end reached";

inline constexpr const wchar_t g_npcStyleName[] = L"Non-printing characters custom color";

// --- Phase 8 (Buffer) additions --------------------------------------------
// LangType: Windows defines it in MISC/PluginsManager/Notepad_plus_msgs.h:27
// (plugin API surface — the plugin messages themselves arrive with the
// plugin phases; the enum is needed by the core data model now). Verbatim.
enum LangType {L_TEXT, L_PHP , L_C, L_CPP, L_CS, L_OBJC, L_JAVA, L_RC,\
			   L_HTML, L_XML, L_MAKEFILE, L_PASCAL, L_BATCH, L_INI, L_ASCII, L_USER,\
			   // Don't use L_JS_EMBEDDED, use L_JAVASCRIPT instead
			   L_ASP, L_SQL, L_VB, L_JS_EMBEDDED, L_CSS, L_PERL, L_PYTHON, L_LUA, \
			   L_TEX, L_FORTRAN, L_BASH, L_FLASH, L_NSIS, L_TCL, L_LISP, L_SCHEME,\
			   L_ASM, L_DIFF, L_PROPS, L_PS, L_RUBY, L_SMALLTALK, L_VHDL, L_KIX, L_AU3,\
			   L_CAML, L_ADA, L_VERILOG, L_MATLAB, L_HASKELL, L_INNO, L_SEARCHRESULT,\
			   L_CMAKE, L_YAML, L_COBOL, L_GUI4CLI, L_D, L_POWERSHELL, L_R, L_JSP,\
			   L_COFFEESCRIPT, L_JSON, L_JAVASCRIPT, L_FORTRAN_77, L_BAANC, L_SREC,\
			   L_IHEX, L_TEHEX, L_SWIFT,\
			   L_ASN1, L_AVS, L_BLITZBASIC, L_PUREBASIC, L_FREEBASIC, \
			   L_CSOUND, L_ERLANG, L_ESCRIPT, L_FORTH, L_LATEX, \
			   L_MMIXAL, L_NIM, L_NNCRONTAB, L_OSCRIPT, L_REBOL, \
			   L_REGISTRY, L_RUST, L_SPICE, L_TXT2TAGS, L_VISUALPROLOG,\
			   L_TYPESCRIPT, L_JSON5, L_MSSQL, L_GDSCRIPT, L_HOLLYWOOD,\
			   L_GOLANG, L_RAKU, L_TOML, L_SAS, L_ERRORLIST, L_ESCSEQ, L_STTXT,\
			   // The end of enumerated language type, so it should be always at the end
			   L_EXTERNAL};

// NppConstants.h:27-28 — Windows default ANSI codepage (LastRecentFileList::
// initMenu's native-lang default, Phase 21) + DOS codepage 437 (set by
// Buffer::setLangType(L_ASCII)).
inline constexpr int NPP_CP_WIN_1252 = 1252;
inline constexpr int NPP_CP_DOS_437 = 437;

// NppConstants.h:295 — large-file threshold (NppGUI LargeFileRestriction).
inline constexpr int NPP_STYLING_FILESIZE_LIMIT_DEFAULT = (200 * 1024 * 1024); // 200MB+ file won't be styled

// NppConstants.h:338 — number of lexer keyword lists (Lang struct).
inline constexpr int NB_LIST = 20;

// NppConstants.h:259-277 — keyword-slot names of <Keywords name="..."> in
// langs.model.xml (feedKeyWordsParameters → getKwClassFromName, Lang's
// _langKeyWordList indices). Phase 35.
enum LangIdxStyle
{
	LANG_INDEX_INSTR = 0,
	LANG_INDEX_INSTR2 = 1,
	LANG_INDEX_TYPE = 2,
	LANG_INDEX_TYPE2 = 3,
	LANG_INDEX_TYPE3 = 4,
	LANG_INDEX_TYPE4 = 5,
	LANG_INDEX_TYPE5 = 6,
	LANG_INDEX_TYPE6 = 7,
	LANG_INDEX_TYPE7 = 8,
	LANG_INDEX_SUBSTYLE1 = 9,
	LANG_INDEX_SUBSTYLE2 = 10,
	LANG_INDEX_SUBSTYLE3 = 11,
	LANG_INDEX_SUBSTYLE4 = 12,
	LANG_INDEX_SUBSTYLE5 = 13,
	LANG_INDEX_SUBSTYLE6 = 14,
	LANG_INDEX_SUBSTYLE7 = 15,
	LANG_INDEX_SUBSTYLE8 = 16
};

// Parameters.h:1368 — capacity of the language definition table (Phase 35).
inline constexpr int NB_LANG = 100;

// NppConstants.h:341 — external-lexer table capacity (documented here for
// grep-ability; the container array itself belongs to the external-lexer
// loader — the reference's plugins/externallexers/*.xml scan, which only
// yields entries once the plugin system lands. The port's counter stays 0
// exactly like the reference on a machine with no external-lexer files).
inline constexpr int NB_MAX_EXTERNAL_LANG = 30;

// NppConstants.h:339-352 — recent-file history block (Phase 21).
inline constexpr int NB_MAX_LRF_FILE = 30;
// NB_MAX_LRF_CUSTOMLENGTH = MAX_PATH - 1 on Windows; the literal 260-1 is kept
// as the config.xml "customLength" clamp value only (Tier-3 — it is an XML
// attribute bound, not a platform path limit; APFS paths cap at PATH_MAX 1024).
inline constexpr int NB_DEFAULT_LRF_CUSTOMLENGTH = 100;
inline constexpr int NB_MAX_LRF_CUSTOMLENGTH = 260 - 1;
inline constexpr int RECENTFILES_SHOWFULLPATH = -1;
inline constexpr int RECENTFILES_SHOWONLYFILENAME = 0;

// NppConstants.h:297/300 — Find dialog block (Phase 25).
inline constexpr int FINDREPLACE_MAXLENGTH = 16384; // the maximum length of the string (decrease 1 for '\0') to search in the editor
inline constexpr int FILL_FINDWHAT_THRESHOLD_DEFAULT = 1024;
inline constexpr int FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT = 1024;

// NppConstants.h:354 — network-drive issue log file name (Buffer file-state
// logging; the flag itself lives in the app defaults, default off).
inline constexpr const wchar_t nppLogNetworkDriveIssue[] = L"nppLogNetworkDriveIssue"; // issue xml/log file name

// NppConstants.h:360 — max language/user-tab name length (Buffer::normalizeTabName).
inline constexpr int langNameLenMax = 64;

// NppConstants.h:361 — the User Define dialog's "Ext.:" field limit (Phase 39,
// UserDefineDialog.cpp:1183).
inline constexpr int extsLenMax = 256;

// NppConstants.h:141-142 — User Define dialog show/dock state (Phase 39;
// NppGUI._userDefineDlgStatus, the config.xml <GUIConfig name="UserDefineDlg"
// position="docked|undocked">show|hide</GUIConfig> chapter).
inline constexpr int UDD_SHOW   = 0x01; // 0000 0001
inline constexpr int UDD_DOCKED = 0x02; // 0000 0010

// NppConstants.h:340 — the UserLangContainer array ceiling (Phase 39).
inline constexpr int NB_MAX_USER_LANG = 30;

// NppConstants.h:288-292 — the "Decimal separator" radio group (Phase 39,
// CommentStyleDialog; userDefine.decimalSeparator lexer property).
enum UdlDecSep
{
	DECSEP_DOT,
	DECSEP_COMMA,
	DECSEP_BOTH
};

// NppConstants.h:362 — the keyword-list payload ceiling (Phase 39; the
// setUserLexer temp buffer + the feedUserKeywordList too-long guard).
inline constexpr int max_char = 1024 * 30;

// NppConstants.h:149-164 — NppGUI::_tabStatus flag set (Phase 15 tab bar;
// the Windows default is TAB_DRAWTOPBAR|TAB_DRAWINACTIVETAB|TAB_DRAGNDROP|
// TAB_REDUCE|TAB_CLOSEBUTTON|TAB_PINBUTTON, Parameters.h:731).
inline constexpr int TAB_DRAWTOPBAR            = 0x0001;
inline constexpr int TAB_DRAWINACTIVETAB       = 0x0002;
inline constexpr int TAB_DRAGNDROP             = 0x0004;
inline constexpr int TAB_REDUCE                = 0x0008;
inline constexpr int TAB_CLOSEBUTTON           = 0x0010;
inline constexpr int TAB_DBCLK2CLOSE           = 0x0020;
inline constexpr int TAB_VERTICAL              = 0x0040;
inline constexpr int TAB_MULTILINE             = 0x0080;
inline constexpr int TAB_HIDE                  = 0x0100;
inline constexpr int TAB_QUITONEMPTY           = 0x0200;
inline constexpr int TAB_ALTICONS              = 0x0400;
inline constexpr int TAB_PINBUTTON             = 0x0800;
inline constexpr int TAB_INACTIVETABSHOWBUTTON = 0x1000;
inline constexpr int TAB_SHOWONLYPINNEDBUTTON  = 0x2000;
inline constexpr int TAB_COLORS_COUNT          = 5;

// NppConstants.h:347 — the Preferences ▸ Tab Bar compact-label ceiling
// (MAX_PATH - 3, the -3 for the possible ending ellipsis; the literal 260 is
// kept like NB_MAX_LRF_CUSTOMLENGTH above — Phase 53).
inline constexpr int NB_MAX_TAB_COMPACT_LABEL_LEN = 260 - 3;

// Windows SDK MAX_PATH (260) — Phase 68. The port keeps the Windows value, not
// PATH_MAX, wherever 260 *is* the behaviour being ported: the
// FileNameStringSplitter's scan buffer, dropFiles' `wchar_t
// pathDropped[MAX_PATH]` + its "not enough space for the trailing backslash"
// skip (Notepad_plus.cpp:4727-4740), and the CmdLineParamsDTO's fixed-width
// wchar_t arrays (Parameters.h:236-237). Where a Windows path limit is
// *incidental* the port uses the platform's own (docs/PLATFORM_MAPPING.md,
// NppCommon.h:235).
inline constexpr int NPP_MAX_PATH = 260;

// ToolBar.h:35 — the toolbar icon-set state (the live toolbar's state machine;
// the Preferences ▸ Toolbar page's five radios map onto it, Phase 53). The
// port's ObjC-side twin is NppToolbarStatusType in NppToolbarView.h.
enum toolBarStatusType { TB_SMALL, TB_LARGE, TB_SMALL2, TB_LARGE2, TB_STANDARD };

// NppConstants.h:323-335 — the Fluent-icon colourisation choice of the
// Preferences ▸ Toolbar page (Phase 53); written as the ToolBar chapter's
// fluentColor int (Parameters.cpp:7682).
enum class FluentColor
{
	defaultColor, // 0
	red,          // 1
	green,        // 2
	blue,         // 3
	purple,       // 4
	cyan,         // 5
	olive,        // 6
	yellow,       // 7
	accent,       // 8
	custom,       // 9
	maxValue      // 10
};

// NppConstants.h:319-322 — the four Fluent colourisation fallbacks (Phase 55;
// Phase 53 inlined g_cDefaultSecondaryLight at NppToolbarView.mm:219, which now
// reads the constant). The Dark pair is the dark-theme secondary, the Light
// pair the Windows accent-blue fallback the reference uses when
// DwmGetColorizationColor fails (NppDarkMode.cpp:459-460).
inline constexpr COLORREF g_cDefaultMainDark       = RGB(0xDE, 0xDE, 0xDE);
inline constexpr COLORREF g_cDefaultSecondaryDark  = RGB(0x4C, 0xC2, 0xFF);
inline constexpr COLORREF g_cDefaultMainLight      = RGB(0x21, 0x21, 0x21);
inline constexpr COLORREF g_cDefaultSecondaryLight = RGB(0x00, 0x78, 0xD4);

// NppConstants.h:302 — the Style Configurator's font-size combo feed
// (WordStyleDlg.cpp:116-117; the "" entry at index 0 means STYLE_NOT_USED).
inline constexpr const wchar_t fontSizeStrs[][3]{ L"", L"5", L"6", L"7", L"8", L"9", L"10", L"11", L"12", L"14", L"16", L"18", L"20", L"22", L"24", L"26", L"28" };

// NppConstants.h:166-167 — ColumnEditorParam::_mainChoice semantics
// (Phase 30, the Column Editor's Text/Number radio pair).
inline constexpr bool activeText    = true;
inline constexpr bool activeNumeric = false;

// NppConstants.h:368/373/374 — tab icon sizes (status icon 16px; the close/
// pin button image lists draw at 11px in the light theme).
inline constexpr int g_TabIconSize    = 16;
inline constexpr int g_TabCloseBtnSize = 11;
inline constexpr int g_TabPinBtnSize   = 11;

// NppConstants.h:416-466 — SHORTCUT_XML_CONTENT, the file the reference writes
// when the user has no shortcuts.xml yet (Parameters.cpp:1688
// generateXmlFromScratch). Pure data, byte-identical: the commented-out sample
// macros are what a user un-comments to learn the <Macro>/<Action> format, and
// the live "Trim Trailing Space and Save" macro is the shipped example, so the
// text is part of the feature (Phase 44). The \\r\\n line endings are kept —
// the file is shared with a Windows install, and its HMAC (the shortcuts.xml
// integrity check) is computed over these exact bytes.
inline constexpr const char SHORTCUT_XML_CONTENT[] = "\
<?xml version=\"1.0\" encoding=\"UTF-8\" ?>\r\n\
<NotepadPlus>\r\n\
	<InternalCommands />\r\n\
\r\n\
	<!--\r\n\
	You can organize you Macro menu & Run menu by adding the attribute 'FolderName=\"My sub-menu name\"' to any Macro or Command node.\r\n\
	This will place the corresponding node within a \"My sub-menu name\" sub-menu in the appropriate menu. Please consider the following examples:\r\n\
	-->\r\n\
	<Macros>\r\n\
		<!--\r\n\
		<Macro name=\"aa\" Ctrl=\"no\" Alt=\"no\" Shift=\"no\" Key=\"0\">\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"A\" />\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"A\" />\r\n\
		</Macro>\r\n\
		<Macro name=\"az\" Ctrl=\"no\" Alt=\"no\" Shift=\"no\" Key=\"0\" FolderName=\"words\">\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"a\" />\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"z\" />\r\n\
		</Macro>\r\n\
			<Macro name=\"qw\" Ctrl=\"no\" Alt=\"no\" Shift=\"no\" Key=\"0\" FolderName=\"words\">\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"q\" />\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"w\" />\r\n\
		</Macro>\r\n\
		<Macro name=\"BB\" Ctrl=\"no\" Alt=\"no\" Shift=\"no\" Key=\"0\">\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"B\" />\r\n\
			<Action type=\"1\" message=\"2170\" wParam=\"0\" lParam=\"0\" sParam=\"B\" />\r\n\
		</Macro>\r\n\
		<Macro name=\"Trim Trailing Space and Save\" Ctrl=\"no\" Alt=\"yes\" Shift=\"yes\" Key=\"83\" FolderName=\"func\">\r\n\
			<Action type=\"2\" message=\"0\" wParam=\"42024\" lParam=\"0\" sParam=\"\" />\r\n\
			<Action type=\"2\" message=\"0\" wParam=\"41006\" lParam=\"0\" sParam=\"\" />\r\n\
		</Macro>\r\n\
		-->\r\n\
		<Macro name=\"Trim Trailing Space and Save\" Ctrl=\"no\" Alt=\"yes\" Shift=\"yes\" Key=\"83\">\r\n\
			<Action type=\"2\" message=\"0\" wParam=\"42024\" lParam=\"0\" sParam=\"\" />\r\n\
			<Action type=\"2\" message=\"0\" wParam=\"41006\" lParam=\"0\" sParam=\"\" />\r\n\
		</Macro>\r\n\
	</Macros>\r\n\
	<UserDefinedCommands>\r\n\
		<!--\r\n\
		<Command name=\"Get PHP help\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"112\" FolderName=\"Help on Internet\">https://www.php.net/$(CURRENT_WORD)</Command>\r\n\
		<Command name=\"Wikipedia Search\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"114\" FolderName=\"Help on Internet\">https://en.wikipedia.org/wiki/Special:Search?search=$(CURRENT_WORD)</Command>\r\n\
		<Command name=\"Open selected file path in new instance\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"117\">$(NPP_FULL_FILE_PATH) $(CURRENT_WORD) -nosession -multiInst</Command>\r\n\
		-->\r\n\
		<Command name=\"Get PHP help\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"112\">https://www.php.net/$(CURRENT_WORD)</Command>\r\n\
		<Command name=\"Wikipedia Search\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"114\">https://en.wikipedia.org/wiki/Special:Search?search=$(CURRENT_WORD)</Command>\r\n\
		<Command name=\"Open selected file path in new instance\" Ctrl=\"no\" Alt=\"yes\" Shift=\"no\" Key=\"117\">$(NPP_FULL_FILE_PATH) $(CURRENT_WORD) -nosession -multiInst</Command>\r\n\
	</UserDefinedCommands>\r\n\
	<PluginCommands />\r\n\
	<ScintillaKeys />\r\n\
</NotepadPlus>\r\n\
";

// NppConstants.h:470-550 — CONTEXTMENU_XML_CONTENT, the file the reference writes
// when the user has no contextMenu.xml yet (Parameters.cpp:1745
// generateXmlFromScratch). Pure data, byte-identical (Phase 72): the <Item>
// elements are the shipped edit-zone context menu — Cut/Copy/Paste/… resolved by
// MenuEntryName+MenuItemName, the id="0" separators, the styling commands by id
// inside FolderName submenus, and the plugin commands by PluginEntryName +
// PluginCommandItemName. A user edits THIS file to customize the popup (Settings
// ▸ Editing Context Menu… opens it), so the text is the feature: the comments are
// the documentation the user reads, and the order is the shipped menu.
// The \r\n line endings are kept — the file is shared with a Windows install.
inline constexpr const char CONTEXTMENU_XML_CONTENT[] = "\
<?xml version=\"1.0\" encoding=\"UTF-8\" ?>\r\n\
<!--\r\n\
By modifying this file, you can customize your context menu popuped as right clicking on the edit zone.\r\n\
It may be more convinient to access to your frequent used commands via context menu than via the top menu.\r\n\
\r\n\
Please check \"How to Customize the Context Menu\" on:\r\n\
https://npp-user-manual.org/docs/config-files/#the-context-menu-contextmenu-xml\r\n\
-->\r\n\
<NotepadPlus>\r\n\
	<ScintillaContextMenu>\r\n\
		<!-- \r\n\
		Use MenuEntryName and MenuItemName to localize your commands to add. \r\n\
		The values should be in English but not in translated language.\r\n\
		(You can set Notepad++ language back to English from Preferences dialog via menu \"Settings->Preferences...\")\r\n\
		-->\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Cut\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Copy\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Paste\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Delete\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Select all\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Begin/End Select\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Begin/End Select in Column Mode\"/>\r\n\
		\r\n\
		<!-- id=\"0\" is the separator -->\r\n\
		<Item id=\"0\"/>\r\n\
		\r\n\
		<!-- You can use command id to add the commands you want. \r\n\
		Check english.xml to get commands id:\r\n\
		https://github.com/notepad-plus-plus/notepad-plus-plus/blob/master/PowerEditor/installer/nativeLang/english.xml\r\n\
		\r\n\
		Use FolderName (optional) to create sub-menu. FolderName can be used in any type of item.\r\n\
		FolderName value can be in any language.\r\n\
		TranslateID is for translating FolderName's value. If you create your FolderName, don't add TranslateID.\r\n\
		-->\r\n\
		<Item FolderName=\"Style all occurrences of token\" TranslateID=\"contextMenu-styleAlloccurrencesOfToken\" id=\"43022\"/>\r\n\
		<Item FolderName=\"Style all occurrences of token\" TranslateID=\"contextMenu-styleAlloccurrencesOfToken\" id=\"43024\"/>\r\n\
		<Item FolderName=\"Style all occurrences of token\" TranslateID=\"contextMenu-styleAlloccurrencesOfToken\" id=\"43026\"/>\r\n\
		<Item FolderName=\"Style all occurrences of token\" TranslateID=\"contextMenu-styleAlloccurrencesOfToken\" id=\"43028\"/>\r\n\
		<Item FolderName=\"Style all occurrences of token\" TranslateID=\"contextMenu-styleAlloccurrencesOfToken\" id=\"43030\"/>\r\n\
		\r\n\
		<Item FolderName=\"Style one token\"  TranslateID=\"contextMenu-styleOneToken\" id=\"43062\"/>\r\n\
		<Item FolderName=\"Style one token\"  TranslateID=\"contextMenu-styleOneToken\" id=\"43063\"/>\r\n\
		<Item FolderName=\"Style one token\"  TranslateID=\"contextMenu-styleOneToken\" id=\"43064\"/>\r\n\
		<Item FolderName=\"Style one token\"  TranslateID=\"contextMenu-styleOneToken\" id=\"43065\"/>\r\n\
		<Item FolderName=\"Style one token\"  TranslateID=\"contextMenu-styleOneToken\" id=\"43066\"/>\r\n\
		\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43023\"/>\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43025\"/>\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43027\"/>\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43029\"/>\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43031\"/>\r\n\
		<Item FolderName=\"Clear style\"  TranslateID=\"contextMenu-clearStyle\" id=\"43032\"/>\r\n\
		<Item id=\"0\"/>\r\n\
		\r\n\
		<!--\r\n\
		To add plugin commands, you have to use PluginEntryName and PluginCommandItemName to localize the plugin commands\r\n\
		-->\r\n\
		<Item FolderName=\"Plugin commands\" TranslateID=\"contextMenu-PluginCommands\" PluginEntryName=\"MIME Tools\" PluginCommandItemName=\"Base64 Encode\" />\r\n\
		<Item FolderName=\"Plugin commands\" TranslateID=\"contextMenu-PluginCommands\" PluginEntryName=\"MIME Tools\" PluginCommandItemName=\"Base64 Decode\" />\r\n\
		\r\n\
		<!--\r\n\
		Use ItemNameAs (optional) to rename the menu item name in the context menu \r\n\
		ItemNameAs can be used in any type of item. ItemNameAs value can be in any language.\r\n\
		-->\r\n\
		<Item FolderName=\"Plugin commands\"  TranslateID=\"contextMenu-PluginCommands\" PluginEntryName=\"NppExport\" PluginCommandItemName=\"Copy all formats to clipboard\" ItemNameAs=\"Copy Text with Syntax Highlighting\" />\r\n\
		<Item id=\"0\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"UPPERCASE\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"lowercase\"/>\r\n\
		<Item id=\"0\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Open File\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Search on Internet\"/>\r\n\
		<Item id=\"0\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Toggle Single Line Comment\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Block Comment\"/>\r\n\
		<Item MenuEntryName=\"Edit\" MenuItemName=\"Block Uncomment\"/>\r\n\
		<Item id=\"0\"/>\r\n\
		<Item MenuEntryName=\"View\" MenuItemName=\"Hide lines\"/>\r\n\
	</ScintillaContextMenu>\r\n\
</NotepadPlus>\r\n\
";
