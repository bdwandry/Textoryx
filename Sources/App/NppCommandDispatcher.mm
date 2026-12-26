// NppCommandDispatcher.mm — see NppCommandDispatcher.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppCommandDispatcher.h"

#import "NppProductName.h"   // the product's own name and settings folder
#include "NppDarkMode.h"	// Phase 55 — calculateTreeViewStyle + the fan-outs
#import "NppDarkModeSupport.h"	// Phase 103 — nppCurrentAppearanceToken (the helper's palette)
#import "NppFileMonitor.h"	// Phase 22 — tail-follow watcher (FSEvents)
#import "NppStringInputPanel.h"	// Phase 23 — StringDlg port (Rename Current Tab)
#import "NppFindDialog.h"	// Phase 25 — FindReplaceDlg port (Find tab)
#import "NppProgressPanel.h"	// Phase 28 — Progress port (Find/Replace in Files)
#import "NppSearchResultWindow.h"	// Phase 28 — Finder port (Search results panel)
#import "NppFindCharsInRangeDialog.h"	// Phase 29 — FindCharsInRangeDlg port
#import "NppFindInFinderDialog.h"	// Phase 29 — FindInFinderDlg port
#import "NppDockingManager.h"	// Phase 29 — removeDockablePanel (Close these search results)
#import "NppColumnEditorDialog.h"	// Phase 30 — ColumnEditorDlg port
#import "NppStyleConfigDialog.h"	// Phase 38 — WordStyleDlg port (Style Configurator)
#import "NppUserDefineDialog.h"	// Phase 39 — UserDefineDialog port (UDL editor)
#import "NppWindowsSorters.h"	// Phase 31 — WindowsDlg sort comparators (shared)
#import "NppWindowsDialog.h"		// Phase 31 — WindowsDlg port (IDM_WINDOW_WINDOWS)
#import "NppHashDialogs.h"		// Phase 31 — HashFromTextDlg/HashFromFilesDlg ports
#import "NppAboutInfoDialogs.h"	// Phase 31 — DebugInfoDlg/CmdLineArgsDlg ports
#import "NppOwnedDialog.h"		// the owned-dialog z-order (IDM_ABOUT panel attach)
#import "NppGoToLineDialog.h"	// Phase 32 — GoToLineDlg port (IDM_SEARCH_GOTOLINE)
#import "NppFunctionListPanel.h"	// Phase 41 — FunctionListPanel port (View > Function List)
#import "NppDocListPanel.h"		// Phase 46 — VerticalFileSwitcher port (View > Document List)
#import "NppFolderAsWorkspacePanel.h"	// Phase 47 — FileBrowser port (View > Folder as Workspace)
#import "NppProjectPanel.h"			// Phase 48 — ProjectPanel port (View > Project Panel N)
#import "NppClipboardHistoryPanel.h"	// Phase 49 — ClipboardHistoryPanel port (Edit > Clipboard History)
#import "NppDocumentMapPanel.h"		// Phase 50 — DocumentMap port (View > Document Map)
#import "NppDocumentPeeker.h"		// Phase 50 — DocumentPeeker port (the tab-hover popup)
#import "NppAnsiCharPanel.h"			// Phase 50 — AnsiCharPanel port (Edit > Character Panel)
#import "NppTabBarView.h"			// Phase 50 — the tab hover that drives the two peeks
#import "NppShortcutDialog.h"	// Phase 44 — the Shortcut popup (Save Current Recorded Macro)
#import "NppShortcutMapperDialog.h"	// Phase 45 — the Shortcut Editor (IDM_SETTING_SHORTCUT_MAPPER*)
#import "NppPreferenceDialog.h"	// Phase 51 — the PreferenceDlg port (Preferences shell + pages)
#include "NppShortcutDefs.h"	// Phase 45 — winKeyDefs (the accelerator table's default rows)
#import "NppRunMacroDialog.h"	// Phase 44 — RunMacroDlg port (Run a Macro Multiple Times)
#import "NppPrinter.h"			// Phase 59 — the Printer port (IDM_FILE_PRINT*)
#import "NppRunDialog.h"		// Phase 60 — RunDlg port (IDM_EXECUTE)
#import "NppMacShellProvider.h"	// Phase 60 — the ShellExecute("open") seam
#import "NppPluginMessages.h"	// Phase 64 — the plugin host doorway (NPPN_* fan-out)
#import "NppPluginsAdminDialog.h"	// Phase 65 — Plugins Admin (IDM_SETTING_PLUGINADM)
#import "NppStatusItemController.h"	// Phase 70 — the tray icon (trayIconControler port)
#import "NppGhostTyping.h"	// Phase 102 — the ghost-typing player (IDM_ABOUT's quote road)
#import "NppSpecialView.h"	// Phase 104 — VisibleGUIConf + the button-status bits (lesDlgs.h:28-31)
#import "NppRestoreButton.h"	// Phase 104 — ButtonDlg port (lesDlgs.h:33-59, the restore button)
#include "NppQuotes.h"		// Phase 102 — the quote table + getQuoteIndexFrom (NppCore)
#include "NppPluginsManager.h"	// Phase 64 — the loader + its integration half (NppCore)
#import "NppPluginBridge.h"	// Phase 110 — the bridge provider
#include "NppNotepadPlusMsgs.h"	// Phase 64 — the NPPM_* ids this class dispatches
#include "NppRunCommand.h"		// Phase 60 — RunDlg's Command pipeline (NppCore)
#include "NppEditorVarProvider.h"	// Phase 60 — the $(...) answers of the live editor
#include "NppAutoCompletion.h"	// Phase 40 — AutoCompletion engine (NppCore)
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>  // UTType — session-file filters (Phase 24)

#include <algorithm>
#include <cerrno>
#include <chrono>	// Phase 28 — MatchedFileNameProgress 50 ms throttle
#include <cstdlib>	// Phase 31 — getenv (ExpandEnvironmentStrings Tier-3)
#include <cstring>
#include <ctime>
#include <cwchar>
#include <cwctype>
#include <iterator>	// Phase 31 — std::size (middayFormat, Common.cpp:1624)
#include <cmath>	// std::lround (Phase 40 — NppAutoCompSysColor)
#include <memory>	// std::unique_ptr (LastRecentFileList, Phase 21)
#include <stdexcept>
#include <string>
#include <unordered_map>	// Phase 22 — monitor table
#include <unordered_set>	// Phase 23 — fileCloseAll buffer dedup (NppIO.cpp:1213)
#include <vector>

#include <sys/stat.h>	// Phase 31 — stat/chmod (toggleReadOnlyFlagFromFileAttributes)
#include <strings.h>	// Phase 31 — strncasecmp (_strnicmp, undoStreamComment)

#include <CommonCrypto/CommonDigest.h> // MD5/SHA-1/SHA-256/SHA-512 (Tools menu)

#include "NppCore.h"            // FileManager, Buffer, nppSharedSvp …
#include "NppCommon.h"          // wstring2string, pathRemoveFileSpec
#include "NppFileStatus.h"      // nppDoesFileExist
#include "Parameters.h"         // NppParameters — config.xml (Phase 21)
#include "EncodingMapper.h"     // Phase 76 — Encoding ▸ Character sets (NppCommands.cpp:3155)
#include "FileNameStringSplitter.h" // Phase 68 — the quoted command-line file list
#include "lastRecentFileList.h" // LastRecentFileList — recent-file history (Phase 21)
#include "NppScintillaViewParams.h"
#include "NppEditorView.h"      // editor helpers used by the Edit commands
#include "NppMenuPopupController.h" // mnemonic association for the owner-drawn menus
#include "NppMenuMnemonics.h"   // rc access-key underline table (generated)
#include "NppContextMenuBuilder.h" // Phase 72 — ContextMenu::create + the menu trees
#include "NppLocalization.h"    // Phase 72 — NativeLangSpeaker::changeLangTabContextMenu
#include "SciLexer.h"           // SCE_UNIVERSAL_FOUND_STYLE_* (Search menu indicators)
#include "NppLocaleCompat.h"    // MSVC locale trio → POSIX (for Sorters.h)
#include "NppShortcut.h"        // Shortcut/MacroShortcut + namedKeyArray (Phase 44)
#include "NppUpdater.h"         // Phase 71 — the auto-update mechanism (NppCore)
#include "NppDynamicCommandIds.h" // ID_MACRO range (Phase 44)
#include "NppLangNames.h"		// Phase 64 — nppGetLangName/Desc (NPPM_GETLANGUAGENAME)
#include "NppHmac.h"            // getMachineGUID/computeHMAC (shortcuts.xml integrity, Phase 44)
#include "Sorters.h"            // ISorter family (byte-identical vendored)

NSNotificationName const NppCommandDidDispatchNotification = @"NppCommandDidDispatch";

// ---------------------------------------------------------------------------
// Accelerator table — the Windows default table (Parameters.cpp winKeyDefs)
// for every menu that has landed (File 11, Edit/Search 12, View subset 10);
// grows per phase. Windows {key, ctrl, alt, shift} → Cocoa {chars, modifier
// flags}: Ctrl→⌘, Alt→⌥, Shift→⇧, VK_Fx→\uF70x (see header for the F-key
// caveat). Windows entries that macOS reserves are deliberately absent,
// documented at the table below and in PLATFORM_MAPPING.
// ---------------------------------------------------------------------------
namespace
{
	struct NppAccel
	{
		NSUInteger cmd;
		unsigned short vk;              // the winKeyDefs vKey this row renders (0 =
		                                // not a default row — see kAccels below)
		NSString *key;                  // lower-case charactersIgnoringModifiers
		NSEventModifierFlags mods;      // required modifiers
	};

	// The *default* rendering table (Phase 45).
	//
	// This is not a second accelerator table: it is how the port renders each
	// winKeyDefs row's shipped default key in Cocoa terms, one row per built-in
	// command that the port binds a key for. The table the app actually uses is
	// rebuilt from the model by NppAcceleratorUpdate() below (the reference's
	// Accelerator::updateShortcuts), and a row the user has not touched gets its
	// entry from here. `vk` is the winKeyDefs vKey the row stands for, which is
	// what makes that lookup exact: three commands (Cut, Copy, Paste) have two
	// default rows each, and Cut's two are both bound (Shift+Del and Ctrl+X), so
	// the command id alone does not identify a row.
	//
	// Nine of the 119 keyed winKeyDefs rows are deliberately absent, because the
	// Windows key is one macOS reserves or does not have: Alt+F4 (Exit),
	// Ctrl+Shift+T (Restore Last Closed), Ctrl+Q (Toggle Comment), Ctrl+H
	// (Replace), Ctrl+M (Mark), Ctrl+Shift+R (Toggle Record), Ctrl+Shift+P
	// (Playback) and the two Ctrl+Ins/Shift+Ins rows (no Insert key). An absent
	// row dispatches on nothing until the user binds it in the Shortcut Editor,
	// which is the port's documented platform delta (docs/PLATFORM_MAPPING.md).
	//
	// Several rows are deliberate adaptations rather than literal translations,
	// and they are the reason the rebuild keeps using this table for the defaults
	// instead of running every default through the generic VK→Cocoa mapping:
	// Ctrl+Tab/Ctrl+Shift+Tab and Ctrl+PgUp/PgDn use ⌃ (⌘Tab is the app switcher,
	// and ⌘⇧… would not reach the app), Ctrl+Alt+F and Ctrl+Alt+R/L use ⌃⌥, the
	// Ctrl+Numpad1-9 tab rows use the main-row digits, and the F-keys carry
	// NSEventModifierFlagFunction.
	const NppAccel kAccels[] = {
		// ---- File (Parameters.cpp:108-135) --------------------------------
		{ IDM_FILE_NEW,                    VK_N,         @"n",      NSEventModifierFlagCommand },                    // :108
		{ IDM_FILE_OPEN,                   VK_O,         @"o",      NSEventModifierFlagCommand },                    // :109
		{ IDM_FILE_RELOAD,                 VK_R,         @"r",      NSEventModifierFlagCommand },                    // :115
		{ IDM_FILE_SAVE,                   VK_S,         @"s",      NSEventModifierFlagCommand },                    // :116
		{ IDM_FILE_SAVEAS,                 VK_S,         @"s",      NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :117 Ctrl+Alt+S
		{ IDM_FILE_SAVEALL,                VK_S,         @"s",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :119 Ctrl+Shift+S
		{ IDM_FILE_CLOSE,                  VK_W,         @"w",      NSEventModifierFlagCommand },                    // :121
		{ IDM_FILE_CLOSEALL,               VK_W,         @"w",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :122
		{ IDM_FILE_PRINT,                  VK_P,         @"p",      NSEventModifierFlagCommand },                    // :131
		// IDM_FILE_EXIT is Alt+F4 on Windows — no Cocoa equivalent (the app
		// menu's ⌘Q stays the macOS exit; documented platform delta).

		// ---- Edit (Parameters.cpp:141-236) --------------------------------
		// Undo/Redo are NOT in the Windows table either (commented out at
		// :141-142): Ctrl+Z / Ctrl+Y are handled inside Scintilla. macOS:
		// ⌘Z/⇧⌘Z reach the Scintilla Cocoa undo:/redo: responder actions
		// (same net effect); the menu items show no accel — 1:1 with the
		// Windows menu text. Same for Select All (Ctrl+A is Scintilla's own;
		// ⌘A goes through the responder selectAll:).
		{ IDM_EDIT_CUT,                    VK_DELETE,    @"\uF728", NSEventModifierFlagShift },                      // :143 Shift+Del (fn+⌦)
		{ IDM_EDIT_CUT,                    VK_X,         @"x",      NSEventModifierFlagCommand },                    // :144
		{ IDM_EDIT_COPY,                   VK_C,         @"c",      NSEventModifierFlagCommand },                    // :147 (Ctrl+Ins :146 — no Insert key on Mac keyboards)
		{ IDM_EDIT_PASTE,                  VK_V,         @"v",      NSEventModifierFlagCommand },                    // :150 (Shift+Ins :149 — no Insert key on Mac keyboards)
		{ IDM_EDIT_BEGINENDSELECT,         VK_B,         @"b",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :153
		{ IDM_EDIT_BEGINENDSELECT_COLUMNMODE, VK_B,         @"b",   NSEventModifierFlagOption | NSEventModifierFlagShift },   // :154
		{ IDM_EDIT_UPPERCASE,              VK_U,         @"u",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :162
		{ IDM_EDIT_LOWERCASE,              VK_U,         @"u",      NSEventModifierFlagCommand },                    // :163
		{ IDM_EDIT_PROPERCASE_FORCE,       VK_U,         @"u",      NSEventModifierFlagOption },                     // :164
		{ IDM_EDIT_PROPERCASE_BLEND,       VK_U,         @"u",      NSEventModifierFlagOption | NSEventModifierFlagShift },   // :165
		{ IDM_EDIT_SENTENCECASE_FORCE,     VK_U,         @"u",      NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :166
		{ IDM_EDIT_SENTENCECASE_BLEND,     VK_U,         @"u",      NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagShift }, // :167
		{ IDM_EDIT_SPLIT_LINES,            VK_I,         @"i",      NSEventModifierFlagCommand },                    // :171
		{ IDM_EDIT_JOIN_LINES,             VK_J,         @"j",      NSEventModifierFlagCommand },                    // :172
		{ IDM_EDIT_LINE_UP,                VK_UP,        @"\uF700", NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :173 Ctrl+Shift+Up
		{ IDM_EDIT_LINE_DOWN,              VK_DOWN,      @"\uF701", NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :174
		{ IDM_EDIT_BLANKLINEABOVECURRENT,  VK_RETURN,    @"\r",     NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :177
		{ IDM_EDIT_BLANKLINEBELOWCURRENT,  VK_RETURN,    @"\r",     NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagShift }, // :178
		// :185 Ctrl+Q toggle comment — ⌘Q is macOS Quit; omitted (documented).
		{ IDM_EDIT_BLOCK_COMMENT_SET,      VK_K,         @"k",      NSEventModifierFlagCommand },                    // :186
		{ IDM_EDIT_BLOCK_UNCOMMENT,        VK_K,         @"k",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :187
		{ IDM_EDIT_STREAM_COMMENT,         VK_Q,         @"q",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :188
		{ IDM_EDIT_AUTOCOMPLETE,           VK_SPACE,     @" ",      NSEventModifierFlagCommand },                    // :190 (Spotlight may keep ⌘Space)
		{ IDM_EDIT_AUTOCOMPLETE_PATH,      VK_SPACE,     @" ",      NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :191
		{ IDM_EDIT_AUTOCOMPLETE_CURRENTFILE, VK_RETURN,    @"\r",   NSEventModifierFlagCommand },                    // :192
		{ IDM_EDIT_FUNCCALLTIP,            VK_SPACE,     @" ",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :193
		{ IDM_EDIT_FUNCCALLTIP_PREVIOUS,   VK_UP,        @"\uF700", NSEventModifierFlagOption },                     // :194
		{ IDM_EDIT_FUNCCALLTIP_NEXT,       VK_DOWN,      @"\uF701", NSEventModifierFlagOption },                     // :195
		{ IDM_EDIT_COLUMNMODE,             VK_C,         @"c",      NSEventModifierFlagOption },                     // :236

		// ---- Search (Parameters.cpp:251-305) ------------------------------
		{ IDM_SEARCH_FIND,                 VK_F,         @"f",      NSEventModifierFlagCommand },                    // :251
		{ IDM_SEARCH_FINDINFILES,          VK_F,         @"f",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :252
		{ IDM_SEARCH_FINDNEXT,             VK_F3,        @"\uF706", NSEventModifierFlagFunction },                   // :253 VK_F3
		{ IDM_SEARCH_FINDPREV,             VK_F3,        @"\uF706", NSEventModifierFlagFunction | NSEventModifierFlagShift }, // :254
		{ IDM_SEARCH_SETANDFINDNEXT,       VK_F3,        @"\uF706", NSEventModifierFlagFunction | NSEventModifierFlagCommand }, // :255
		{ IDM_SEARCH_SETANDFINDPREV,       VK_F3,        @"\uF706", NSEventModifierFlagFunction | NSEventModifierFlagCommand | NSEventModifierFlagShift }, // :256
		{ IDM_SEARCH_VOLATILE_FINDNEXT,    VK_F3,        @"\uF706", NSEventModifierFlagFunction | NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :257
		{ IDM_SEARCH_VOLATILE_FINDPREV,    VK_F3,        @"\uF706", NSEventModifierFlagFunction | NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagShift }, // :258
		// :259 Ctrl+H Replace — ⌘H is macOS Hide; omitted (documented).
		{ IDM_SEARCH_FINDINCREMENT,        VK_I,         @"i",      NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :260
		{ IDM_FOCUS_ON_FOUND_RESULTS,      VK_F7,        @"\uF70A", NSEventModifierFlagFunction },                   // :261 VK_F7
		{ IDM_SEARCH_GOTOPREVFOUND,        VK_F4,        @"\uF707", NSEventModifierFlagFunction | NSEventModifierFlagShift }, // :262 VK_F4
		{ IDM_SEARCH_GOTONEXTFOUND,        VK_F4,        @"\uF707", NSEventModifierFlagFunction },                   // :263
		{ IDM_SEARCH_GOTOLINE,             VK_G,         @"g",      NSEventModifierFlagCommand },                    // :264
		{ IDM_SEARCH_GOTOMATCHINGBRACE,    VK_B,         @"b",      NSEventModifierFlagCommand },                    // :265
		{ IDM_SEARCH_SELECTMATCHINGBRACES, VK_B,         @"b",      NSEventModifierFlagCommand | NSEventModifierFlagOption }, // :266
		// :270 Ctrl+M Mark — ⌘M is the macOS Minimize convention; omitted
		// (documented).
		{ IDM_SEARCH_GOPREVMARKER1,        VK_1,         @"1",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :271
		{ IDM_SEARCH_GOPREVMARKER2,        VK_2,         @"2",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :272
		{ IDM_SEARCH_GOPREVMARKER3,        VK_3,         @"3",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :273
		{ IDM_SEARCH_GOPREVMARKER4,        VK_4,         @"4",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :274
		{ IDM_SEARCH_GOPREVMARKER5,        VK_5,         @"5",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :275
		{ IDM_SEARCH_GOPREVMARKER_DEF,     VK_0,         @"0",      NSEventModifierFlagCommand | NSEventModifierFlagShift },  // :276
		{ IDM_SEARCH_GONEXTMARKER1,        VK_1,         @"1",      NSEventModifierFlagCommand },                    // :277
		{ IDM_SEARCH_GONEXTMARKER2,        VK_2,         @"2",      NSEventModifierFlagCommand },                    // :278
		{ IDM_SEARCH_GONEXTMARKER3,        VK_3,         @"3",      NSEventModifierFlagCommand },                    // :279
		{ IDM_SEARCH_GONEXTMARKER4,        VK_4,         @"4",      NSEventModifierFlagCommand },                    // :280
		{ IDM_SEARCH_GONEXTMARKER5,        VK_5,         @"5",      NSEventModifierFlagCommand },                    // :281
		{ IDM_SEARCH_GONEXTMARKER_DEF,     VK_0,         @"0",      NSEventModifierFlagCommand },                    // :282
		{ IDM_SEARCH_TOGGLE_BOOKMARK,      VK_F2,        @"\uF705", NSEventModifierFlagCommand | NSEventModifierFlagFunction }, // :303 Ctrl+F2 (Full Keyboard Access may keep it)
		{ IDM_SEARCH_NEXT_BOOKMARK,        VK_F2,        @"\uF705", NSEventModifierFlagFunction },                   // :304 VK_F2
		{ IDM_SEARCH_PREV_BOOKMARK,        VK_F2,        @"\uF705", NSEventModifierFlagFunction | NSEventModifierFlagShift }, // :305

		// ---- View ----------------------------------------------------------
		{ IDM_VIEW_SWITCHTO_OTHER_VIEW,    VK_F8,        @"\uF70B", NSEventModifierFlagFunction },                   // :360 VK_F8
		// Tab selection (Parameters.cpp:341-349) — Windows Ctrl+Numpad1-9.
		// MacBooks have no numpad and ⌥1-9 is taken by Fold Level (below), so
		// the port binds the main-row digits with ⌘ (documented adaptation;
		// Windows itself has no main-row Ctrl+digit binding to collide with).
		{ IDM_VIEW_TAB1,                   VK_NUMPAD1,   @"1",      NSEventModifierFlagCommand },                   // :341
		{ IDM_VIEW_TAB2,                   VK_NUMPAD2,   @"2",      NSEventModifierFlagCommand },                   // :342
		{ IDM_VIEW_TAB3,                   VK_NUMPAD3,   @"3",      NSEventModifierFlagCommand },                   // :343
		{ IDM_VIEW_TAB4,                   VK_NUMPAD4,   @"4",      NSEventModifierFlagCommand },                   // :344
		{ IDM_VIEW_TAB5,                   VK_NUMPAD5,   @"5",      NSEventModifierFlagCommand },                   // :345
		{ IDM_VIEW_TAB6,                   VK_NUMPAD6,   @"6",      NSEventModifierFlagCommand },                   // :346
		{ IDM_VIEW_TAB7,                   VK_NUMPAD7,   @"7",      NSEventModifierFlagCommand },                   // :347
		{ IDM_VIEW_TAB8,                   VK_NUMPAD8,   @"8",      NSEventModifierFlagCommand },                   // :348
		{ IDM_VIEW_TAB9,                   VK_NUMPAD9,   @"9",      NSEventModifierFlagCommand },                   // :349
		{ IDM_VIEW_TAB_NEXT,               VK_NEXT,      @"\uF72D", NSEventModifierFlagControl },                    // :352 Ctrl+PgDn (NSPageDownFunctionKey 0xF72D)
		{ IDM_VIEW_TAB_PREV,               VK_PRIOR,     @"\uF72C", NSEventModifierFlagControl },                    // :353 Ctrl+PgUp (NSPageUpFunctionKey 0xF72C)
		{ IDM_VIEW_TAB_MOVEFORWARD,        VK_NEXT,      @"\uF72D", NSEventModifierFlagControl | NSEventModifierFlagShift }, // :354
		{ IDM_VIEW_TAB_MOVEBACKWARD,       VK_PRIOR,     @"\uF72C", NSEventModifierFlagControl | NSEventModifierFlagShift }, // :355
		{ IDC_PREV_DOC,                    VK_TAB,       @"\t",     NSEventModifierFlagControl | NSEventModifierFlagShift }, // :356 (pre-pass runs before the key-view loop)
		{ IDC_NEXT_DOC,                    VK_TAB,       @"\t",     NSEventModifierFlagControl },                    // :357
		{ IDM_VIEW_HIDELINES,              VK_H,         @"h",      NSEventModifierFlagOption },                     // :359 Alt+H
		{ IDM_VIEW_FOLDALL,                VK_0,         @"0",      NSEventModifierFlagOption },                     // :361 Alt+0
		{ IDM_VIEW_UNFOLDALL,              VK_0,         @"0",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :362
		{ IDM_VIEW_FOLD_CURRENT,           VK_F,         @"f",      NSEventModifierFlagControl | NSEventModifierFlagOption }, // :363 Ctrl+Alt+F
		{ IDM_VIEW_UNFOLD_CURRENT,         VK_F,         @"f",      NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift }, // :364
		{ IDM_VIEW_FOLD_1,                 VK_1,         @"1",      NSEventModifierFlagOption },                     // :365 Alt+1
		{ IDM_VIEW_FOLD_2,                 VK_2,         @"2",      NSEventModifierFlagOption },                     // :366
		{ IDM_VIEW_FOLD_3,                 VK_3,         @"3",      NSEventModifierFlagOption },                     // :367
		{ IDM_VIEW_FOLD_4,                 VK_4,         @"4",      NSEventModifierFlagOption },                     // :368
		{ IDM_VIEW_FOLD_5,                 VK_5,         @"5",      NSEventModifierFlagOption },                     // :369
		{ IDM_VIEW_FOLD_6,                 VK_6,         @"6",      NSEventModifierFlagOption },                     // :370
		{ IDM_VIEW_FOLD_7,                 VK_7,         @"7",      NSEventModifierFlagOption },                     // :371
		{ IDM_VIEW_FOLD_8,                 VK_8,         @"8",      NSEventModifierFlagOption },                     // :372
		{ IDM_VIEW_UNFOLD_1,               VK_1,         @"1",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :374 Alt+Shift+1
		{ IDM_VIEW_UNFOLD_2,               VK_2,         @"2",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :375
		{ IDM_VIEW_UNFOLD_3,               VK_3,         @"3",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :376
		{ IDM_VIEW_UNFOLD_4,               VK_4,         @"4",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :377
		{ IDM_VIEW_UNFOLD_5,               VK_5,         @"5",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :378
		{ IDM_VIEW_UNFOLD_6,               VK_6,         @"6",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :379
		{ IDM_VIEW_UNFOLD_7,               VK_7,         @"7",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :380
		{ IDM_VIEW_UNFOLD_8,               VK_8,         @"8",      NSEventModifierFlagOption | NSEventModifierFlagShift }, // :381
		{ IDM_EDIT_RTL,                    VK_R,         @"r",      NSEventModifierFlagControl | NSEventModifierFlagOption }, // :405 Ctrl+Alt+R
		{ IDM_EDIT_LTR,                    VK_L,         @"l",      NSEventModifierFlagControl | NSEventModifierFlagOption }, // :406 Ctrl+Alt+L
		// F11 is macOS "Show Desktop" unless the user frees it (System
		// Settings → Keyboard shortcuts); the binding is kept for parity.
		{ IDM_VIEW_FULLSCREENTOGGLE,       VK_F11,       @"\uF70E", NSEventModifierFlagFunction },                   // :315 VK_F11
		// F12 is a media key on Apple keyboards (sound volume) — same note.
		{ IDM_VIEW_POSTIT,                 VK_F12,       @"\uF70F", NSEventModifierFlagFunction },                   // :316 VK_F12
		{ IDM_EXECUTE,                     VK_F5,        @"\uF708", NSEventModifierFlagFunction },                   // :487 VK_F5 (Run menu)
		{ IDM_ABOUT,                       VK_F1,        @"\uF704", NSEventModifierFlagFunction },                   // :514 VK_F1 (Help menu)
	};

	const NSEventModifierFlags kAllRelevant = NSEventModifierFlagCommand | NSEventModifierFlagOption
		| NSEventModifierFlagShift | NSEventModifierFlagControl | NSEventModifierFlagFunction;

	// The VK → Cocoa half of the mapping, for a key combination the user picked.
	//
	// The key set is the "Shortcut" popup's own list (namedKeyArray's named rows —
	// what the Shortcut Editor's dropdown offers), and the modifier rule is the
	// port's documented one: Ctrl→⌘, Alt→⌥, Shift→⇧, with the F-keys carrying
	// NSEventModifierFlagFunction like the rows of kAccels. The character rows are
	// the *unshifted* key of the US main row, because the dispatch side folds the
	// shifted character of an event back onto it (nppUnshiftMainRow), which is how
	// ⌥⇧B (chars "B") reaches a row spelled @"b" today.
	//
	// Three families of rows the Windows dropdown offers have no Cocoa row, and
	// the command then stays menu-only — the same state as a Windows accelerator
	// whose key the keyboard cannot produce (Tier-3, docs/PLATFORM_MAPPING.md):
	//   * VK_INSERT (no Insert key on Mac keyboards — the reason kAccels skips the
	//     two Ctrl+Ins/Shift+Ins rows too);
	//   * the numeric-keypad operators (Num * + - / .): on a Mac they are the
	//     shifted main-row characters, which the port cannot tell apart from the
	//     user pressing Shift with that character, so ⌘⇧8 is not ⌘Num*;
	//   * VK_OEM_8 and VK_SEPARATOR, which the reference's own table calls keys
	//     "not on US keyboards" / "not on most keyboards".
	// The numeric-keypad *digits* do get a row, as the main-row digits: the
	// port's documented choice already made Ctrl+Numpad1-9 (the tab rows of
	// kAccels) the main-row digits, and a MacBook has no keypad at all.
	const NppAccel *accelFromKeyCombo(const KeyCombo &kc, NSUInteger cmd)
	{
		static NppAccel row;
		if (kc._key == 0)
			return nullptr;

		NSString *key = nil;
		NSEventModifierFlags mods = 0;
		if (kc._key >= VK_A && kc._key <= VK_Z)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(kc._key - VK_A + 'a')];
		else if (kc._key >= VK_0 && kc._key <= VK_9)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(kc._key - VK_0 + '0')];
		else if (kc._key >= VK_NUMPAD0 && kc._key <= VK_NUMPAD9)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(kc._key - VK_NUMPAD0 + '0')];
		else if (kc._key >= VK_F1 && kc._key <= VK_F24)
		{
			// The macOS function-key character scalars run consecutively from
			// F1 = U+F704 (the same convention the static rows above use).
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(0xF704 + (kc._key - VK_F1))];
			mods |= NSEventModifierFlagFunction;
		}
		else if (kc._key == VK_SPACE)
			key = @" ";
		else if (kc._key == VK_RETURN)
			key = @"\r";
		else if (kc._key == VK_TAB)
			key = @"\t";
		else if (kc._key == VK_BACK)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSBackspaceCharacter)];
		else if (kc._key == VK_ESCAPE)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(0x1B)];
		else if (kc._key == VK_DELETE)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSDeleteFunctionKey)];	// fn+⌦, as the Cut row spells it
		else if (kc._key == VK_UP)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSUpArrowFunctionKey)];
		else if (kc._key == VK_DOWN)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSDownArrowFunctionKey)];
		else if (kc._key == VK_LEFT)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSLeftArrowFunctionKey)];
		else if (kc._key == VK_RIGHT)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSRightArrowFunctionKey)];
		else if (kc._key == VK_PRIOR)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSPageUpFunctionKey)];
		else if (kc._key == VK_NEXT)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSPageDownFunctionKey)];
		else if (kc._key == VK_HOME)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSHomeFunctionKey)];
		else if (kc._key == VK_END)
			key = [NSString stringWithFormat:@"%C", static_cast<unichar>(NSEndFunctionKey)];
		else if (kc._key == VK_OEM_1)   key = @";";
		else if (kc._key == VK_OEM_2)   key = @"/";
		else if (kc._key == VK_OEM_3)   key = @"`";
		else if (kc._key == VK_OEM_4)   key = @"[";
		else if (kc._key == VK_OEM_5)   key = @"\\";
		else if (kc._key == VK_OEM_6)   key = @"]";
		else if (kc._key == VK_OEM_7)   key = @"'";
		else if (kc._key == VK_OEM_MINUS)  key = @"-";
		else if (kc._key == VK_OEM_PLUS)   key = @"=";
		else if (kc._key == VK_OEM_COMMA)  key = @",";
		else if (kc._key == VK_OEM_PERIOD) key = @".";
		else if (kc._key == VK_OEM_102)    key = @"\\";	// the ISO <>/| key: the port's US target has the \ key there
		else
			return nullptr;

		if (kc._isCtrl)
			mods |= NSEventModifierFlagCommand;
		if (kc._isAlt)
			mods |= NSEventModifierFlagOption;
		if (kc._isShift)
			mods |= NSEventModifierFlagShift;

		row.cmd = cmd;
		row.vk = kc._key;
		row.key = key;
		row.mods = mods;
		return &row;
	}

	// The one accelerator table (Phase 45). The reference has exactly one array
	// too — Accelerator::updateShortcuts (shortcut.cpp:709-838) deletes and
	// rebuilds it from getUserShortcuts() (the winKeyDefs order), then
	// getMacroList(), then getUserCommandList(), then getPluginCommandList(), one
	// entry per *enabled* row, and hands it to TranslateAccelerator
	// (winmain.cpp:1013). A duplicate pair therefore resolves to the FIRST entry
	// the rebuild put in, which is why a macro whose key a built-in already owns
	// stays menu-only on Windows; the same order here gives the same answer.
	//
	// The Phase-44 shape of this layer (a static default table plus a second
	// "dynamic" vector searched first) could add and re-take macro rows but could
	// not *remove* a built-in default, which is what the Shortcut Editor's Clear
	// button does. So there is one table again, rebuilt from the model:
	//   * a built-in row still on its shipped default keeps its kAccels rendering
	//     (several defaults are deliberate macOS adaptations — see the table);
	//   * a re-bound row goes through accelFromKeyCombo above;
	//   * a cleared row contributes nothing, which is the reference's `isEnabled()`
	//     test dropping it from the array.
	std::vector<NppAccel> &accelTable()
	{
		static std::vector<NppAccel> v;
		return v;
	}

	bool &accelTableDirty()
	{
		static bool b = true;	// the first lookup builds it, as the reference's
		return b;				// _accelerator.init() does at startup
	}

	// Every command that has a row in the model, keyed or not, disabled or not —
	// Accelerator::updateFullMenu (shortcut.cpp:840-868) walks the same four
	// lists with no isEnabled() test at all and rewrites each row's menu item
	// from `csc.toMenuItemString()`, so a cleared row takes the item's
	// accelerator text away rather than leaving the old one behind.
	std::vector<NSUInteger> &shortcutRowCmds()
	{
		static std::vector<NSUInteger> v;
		return v;
	}

	bool hasShortcutRow(NSUInteger cmd)
	{
		const std::vector<NSUInteger> &v = shortcutRowCmds();
		return std::find(v.begin(), v.end(), cmd) != v.end();
	}

	// The kAccels row that renders winKeyDefs index i's default (nullptr when the
	// port deliberately binds nothing for that Windows key).
	const NppAccel *defaultAccelForRow(size_t i, const CommandShortcut &cs)
	{
		const size_t nbRows = sizeof(winKeyDefs) / sizeof(winKeyDefs[0]);
		if (i >= nbRows)
			return nullptr;

		// Still on its shipped default? (A row the user cleared and re-typed with
		// the same key is on its default again, and keeps its curated rendering.)
		const WinMenuKeyDefinition &wkd = winKeyDefs[i];
		const KeyCombo &kc = cs.getKeyCombo();
		if (kc._key != static_cast<unsigned char>(wkd.vKey) || kc._isCtrl != wkd.isCtrl ||
			kc._isAlt != wkd.isAlt || kc._isShift != wkd.isShift)
			return nullptr;

		for (const NppAccel &a : kAccels)
			if (a.cmd == static_cast<NSUInteger>(cs.getID()) && a.vk == static_cast<unsigned short>(wkd.vKey))
				return &a;
		return nullptr;
	}

	// Accelerator::updateShortcuts (shortcut.cpp:709-838) — the rebuild.
	void rebuildAccelTable()
	{
		NppParameters& nppParam = NppParameters::getInstance();
		std::vector<NppAccel>& table = accelTable();
		table.clear();

		//no validation performed, it might be that invalid shortcuts are being used
		//by default. Allows user to 'hack', might be a good thing (reference comment)
		shortcutRowCmds().clear();

		std::vector<CommandShortcut> &shortcuts = nppParam.getUserShortcuts();
		for (size_t i = 0; i < shortcuts.size(); ++i)
		{
			shortcutRowCmds().push_back(static_cast<NSUInteger>(shortcuts[i].getID()));
			if (!shortcuts[i].isEnabled())
				continue;
			if (const NppAccel *a = defaultAccelForRow(i, shortcuts[i]))
				table.push_back(*a);
			else if (const NppAccel *a = accelFromKeyCombo(shortcuts[i].getKeyCombo(),
			                                               static_cast<NSUInteger>(shortcuts[i].getID())))
				table.push_back(*a);
		}

		std::vector<MacroShortcut> &macros = nppParam.getMacroList();
		for (size_t i = 0; i < macros.size(); ++i)
		{
			shortcutRowCmds().push_back(static_cast<NSUInteger>(macros[i].getID()));
			if (!macros[i].isEnabled())
				continue;
			if (const NppAccel *a = accelFromKeyCombo(macros[i].getKeyCombo(),
			                                          static_cast<NSUInteger>(macros[i].getID())))
				table.push_back(*a);
		}

		std::vector<UserCommand> &userCommands = nppParam.getUserCommandList();
		for (size_t i = 0; i < userCommands.size(); ++i)
		{
			shortcutRowCmds().push_back(static_cast<NSUInteger>(userCommands[i].getID()));
			if (!userCommands[i].isEnabled())
				continue;
			if (const NppAccel *a = accelFromKeyCombo(userCommands[i].getKeyCombo(),
			                                          static_cast<NSUInteger>(userCommands[i].getID())))
				table.push_back(*a);
		}

		std::vector<PluginCmdShortcut> &pluginCommands = nppParam.getPluginCommandList();
		for (size_t i = 0; i < pluginCommands.size(); ++i)
		{
			// A plugin's own row is a shortcut row: updateShortcuts
			// (shortcut.cpp:709-838) fills the array from all four lists, and
			// updateFullMenu (:840-868) then walks the menu writing the chord of
			// every array entry — the plugin's rows included, which is why a
			// plugin's ShortcutKey shows up on its menu row there. Without this
			// line the rows are in the table but refreshMenuAcceleratorsIn's gate
			// below never asks about them, so the row keeps the empty key
			// equivalent insertRow gave it when the table was still the one the
			// boot built before the plugin registered anything.
			shortcutRowCmds().push_back(static_cast<NSUInteger>(pluginCommands[i].getID()));
			if (!pluginCommands[i].isEnabled())
				continue;
			if (const NppAccel *a = accelFromKeyCombo(pluginCommands[i].getKeyCombo(),
			                                          static_cast<NSUInteger>(pluginCommands[i].getID())))
				table.push_back(*a);
		}

		accelTableDirty() = false;
	}

	// Display accelerator for a menu item — the LAST table entry wins,
	// matching Windows accelerateMenu (Notepad_plus.cpp), which walks the
	// whole accelerator table and rewrites the item text on every match:
	// Cut ends up "Ctrl+X" (not the earlier "Shift+Del"), Copy "Ctrl+C"
	// (not "Ctrl+Ins"). Dispatch (NppAcceleratorCommandForEvent) still
	// honours every entry. The order of the rebuild is what makes the last
	// entry the right one: Accelerator::updateFullMenu (shortcut.cpp:840-868)
	// rewrites the item text from every command in that same order, so a
	// macro's own row is the last word for its id, and a re-bound built-in is
	// the last word for its command. A macro id only ever has one row, so its
	// menu row shows its name + key combination — toMenuItemString's
	// "name\tCtrl+Alt+K".
	const NppAccel *accelForCommand(NSUInteger cmd)
	{
		if (accelTableDirty())
			rebuildAccelTable();

		const NppAccel *last = nullptr;
		for (const NppAccel &a : accelTable())
			if (a.cmd == cmd)
				last = &a;
		return last;
	}

	// The mask an NSMenuItem may be given. AppKit honours
	// NSEventModifierFlagFunction only on items it owns: for ours
	// -setKeyEquivalentModifierMask: logs "NSEventModifierFlagFunction specified
	// to -setKeyEquivalentModifierMask: for item <NSMenuItem: … Exit,
	// ke='Command-F4', action: nppInvoke:>, but is only supported for
	// system-provided menu items; will not be used" once per item and drops the
	// bit — 36 records over 18 distinct items (the F-key rows of the table: Exit,
	// the Find family, the bookmark family, full screen, Post-It, Focus on
	// Another View, Run…, About), twice each because the same item is written by
	// the main menu and by the menu-bar popup. Dropping it here changes nothing
	// on screen or in dispatch: the F-key rows carry the function-key character
	// (U+F70x), in which AppKit folds Function by itself, so the item reads back
	// without the bit either way (docs/PLATFORM_MAPPING.md, the Phase 11 delta;
	// the F8 note in the Phase 13 selftest). The dispatch side keeps the flag —
	// NppAcceleratorCommandForEvent compares real key events, where the bit is
	// the caller's own.
	NSUInteger menuItemKeyMask(NSUInteger mods)
	{
		return mods & ~static_cast<NSUInteger>(NSEventModifierFlagFunction);
	}

	// Accelerator::updateMenuItemByCommand (shortcut.cpp:869-879) for one menu and
	// every submenu under it — the walk Accelerator::updateFullMenu does over the
	// whole main menu after the table is rebuilt.
	void refreshMenuAcceleratorsIn(NSMenu *menu)
	{
		for (NSMenuItem *item in menu.itemArray)
		{
			if (item.submenu)
				refreshMenuAcceleratorsIn(item.submenu);

			const NSUInteger cmd = static_cast<NSUInteger>(item.tag);
			if (cmd == 0 || !hasShortcutRow(cmd))
				continue;

			if (const NppAccel *a = accelForCommand(cmd))
			{
				// Only write what changed: the refresh runs after every Shortcut
				// Editor edit. Compared through menuItemKeyMask, because that is
				// what the item can hold — comparing the raw row would never match
				// an F-key row and would rewrite every menu on every edit.
				const NSUInteger mods = menuItemKeyMask(a->mods);
				if ([[item keyEquivalent] isEqualToString:a->key]
				    && [item keyEquivalentModifierMask] == mods)
					continue;
				item.keyEquivalent = a->key;
				item.keyEquivalentModifierMask = mods;
			}
			else if ([[item keyEquivalent] length] != 0 || [item keyEquivalentModifierMask] != 0)
			{
				// The row exists but has no key: ModifyMenu writes the bare name.
				item.keyEquivalent = @"";
				item.keyEquivalentModifierMask = 0;
			}
		}
	}
} // namespace

// Accelerator::updateShortcuts (shortcut.cpp:709-838) — the seam the Shortcut
// Editor and the macro commands call after they changed the model. The reference
// also rebuilds the menu text here (updateFullMenu); the port's menu item text is
// its keyEquivalent property, so the display half is the owner's menu walk below
// (Tier-2, docs/PLATFORM_MAPPING.md).
//
// The owner is the dispatcher whose menu cache the table feeds, registered by its
// own initializer. Headless (no dispatcher) the seam is the table rebuild alone.
static __weak NppCommandDispatcher *gAccelMenuOwner = nil;

void NppAcceleratorUpdate()
{
	rebuildAccelTable();
	[gAccelMenuOwner refreshMenuAccelerators];
}

// AppKit applies Shift to charactersIgnoringModifiers ("respecting shift and
// caps lock"), so ⌘⇧1 arrives as "!" and ⌥⇧0 as ")" while the Windows table
// keys on the physical digit (VK_1/VK_0). Fold the US-layout shifted character
// back onto its base key before matching — the same main-row layout assumption
// the ⌥1-8 / ⌘1-9 rows above make, and the same one the Shortcut Editor's
// shifted punctuation rows (Ctrl+Alt+Shift+; is ⌥⇧;, whose characters are ":")
// depend on. No row of the table is ever spelled with a shifted character, so
// the fold cannot hide one.
static NSString *nppUnshiftMainRow(NSString *chars)
{
	static const unichar kPairs[][2] = {
		{ ')', '0' }, { '!', '1' }, { '@', '2' }, { '#', '3' }, { '$', '4' },
		{ '%', '5' }, { '^', '6' }, { '&', '7' }, { '*', '8' }, { '(', '9' },
		{ '~', '`' }, { '_', '-' }, { '+', '=' }, { '{', '[' }, { '}', ']' },
		{ '|', '\\' }, { ':', ';' }, { '"', '\'' }, { '<', ',' }, { '>', '.' },
		{ '?', '/' },
	};
	if (chars.length != 1)
		return chars;
	const unichar c = [chars characterAtIndex:0];
	for (size_t i = 0; i < sizeof(kPairs) / sizeof(kPairs[0]); ++i)
		if (c == kPairs[i][0])
			return [NSString stringWithFormat:@"%C", kPairs[i][1]];
	return chars;
}

NSInteger NppAcceleratorCommandForEvent(NSEvent *event)
{
	NSString *chars = nppUnshiftMainRow(event.charactersIgnoringModifiers.lowercaseString);
	if (chars.length == 0)
		return 0;
	const NSEventModifierFlags mods = event.modifierFlags & kAllRelevant;

	// The table is searched in build order: Accelerator::updateShortcuts
	// (shortcut.cpp:709-838) builds the ONE ACCEL array TranslateAccelerator sees
	// in the order getUserShortcuts() (every built-in command, default or
	// re-bound), then getMacroList(), then the user commands, then the plugin
	// commands, and a duplicate pair resolves to the first entry. So a macro
	// whose key a built-in already owns stays a menu-only command on Windows —
	// the Shortcut Editor's "CONFLICT FOUND!" label is what tells the user — and
	// the same precedence is kept here (the display side does show the macro's
	// own text, because Accelerator::updateMenuItemByCommand rewrites every
	// command's item from its own entry, shortcut.cpp:869-879).
	if (accelTableDirty())
		rebuildAccelTable();

	for (const NppAccel &a : accelTable())
	{
		if ([chars isEqualToString:a.key] &&
		    (mods & a.mods) == a.mods &&                 // all required present
		    (mods & ~a.mods) == 0)                       // no extra modifiers
			return static_cast<NSInteger>(a.cmd);
	}
	return 0;
}

// std::wstring -> NSString (UTF-32 wchar_t -> UTF-8 -> NSString) — defined
// below next to the file helpers; declared here for the viewer check.
static NSString *NppNSStringFromW(const std::wstring &w);
// NSString -> std::wstring (UTF-8 -> UTF-32) — the Phase 39 UDL chapter
// reads menu titles and panel strings back into the engine (defined next
// to its UTF-8 sibling below).
static std::wstring NppWFromNSString(NSString *s);

// Phase 31 — the Tools-menu digest command -> hashType (md5Dlgs.h:24);
// defined with the hash-dialog accessors below.
static NppHashType NppHashTypeForCommand(NSInteger cmdID);

// Phase 72 — the recursive by-tag item lookup (defined next to the two popups
// that need it). NSMenu itemWithTag: only searches the menu's own items, while
// the reference's ModifyMenu/CheckMenuItem/EnableMenuItem/SetMenuItemBitmaps
// (…, MF_BYCOMMAND) calls all search the whole popup tree — so every
// by-command touch on a popup goes through this.
static NSMenuItem *s_itemWithTag(NSMenu *menu, NSInteger tag);

// ---------------------------------------------------------------------------
// Default-viewer association — Windows isAssoCommandExisting() reads the
// HKCR registry; the native equivalent asks NSWorkspace for the default
// application of the file type.
// ---------------------------------------------------------------------------
static BOOL NppHasDefaultViewer(const wchar_t *fn)
{
	if (fn == nullptr || fn[0] == L'\0')
		return NO;	// Windows: no association for an unsaved/empty name
	@autoreleasepool
	{
		// wstring2string conversion (wchar_t is UTF-32 on macOS — a raw
		// unichar cast would corrupt the path and yield a nil URL).
		NSString *path = NppNSStringFromW(std::wstring(fn));
		NSURL *url = path.length ? [NSURL fileURLWithPath:path] : nil;
		return url != nil && [[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:url] != nil;
	}
}

// ---------------------------------------------------------------------------
// Shell helpers (Phase 13) — the Windows ShellExecute equivalents.
// ---------------------------------------------------------------------------

// ShellExecute(NULL, L"open", url, ...) → open the URL with the registered
// handler (NSWorkspace picks the default browser for http(s)).
static void NppOpenURL(NSString *urlString)
{
	NSURL *url = [NSURL URLWithString:urlString];
	if (url)
		[NSWorkspace.sharedWorkspace openURL:url];
}

// NppParameters::getPluginRootDir() / getUserDefineLangFolderPath() (the
// "open folder" ShellExecute targets). The Windows install-relative plugin
// and UDL homes arrive with the config-directory phase (21); until then the
// port's Application Support folder is the native counterpart of "the folder
// Notepad++ keeps user add-ons in" (%APPDATA%\Notepad++), with this product's
// own name as its leaf (NppProductName.h's NppSettingsFolderName).
static NSString *NppAppSupportDirectory()
{
	NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES)
		firstObject];
	NSString *nppDir = [dir stringByAppendingPathComponent:NppNSStringFromW(NppSettingsFolderName)];
	NSError *err = nil;
	[[NSFileManager defaultManager] createDirectoryAtPath:nppDir
	                          withIntermediateDirectories:YES
	                                           attributes:nil
	                                                error:&err];
	return nppDir;
}

// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Menu-file-name labels (Phase 13, Window menu) — Common.cpp:652
// BuildMenuFileName. Windows appends "&N: " mnemonic prefixes and escapes a
// literal '&' by doubling it (convertFileName); AppKit menu titles have no
// mnemonic syntax, so the port emits the *visible* Windows label: the same
// "N: <compact path>" text with the mnemonic markers resolved.
// ---------------------------------------------------------------------------
namespace
{
	// PathCompactPathEx (shlwapi) equivalent: fit `path` into cchMax
	// characters, keeping the tail (the file name) visible and marking the
	// elision with '…' in the middle — the same shape Windows produces for
	// paths with flags = 0. Shorter paths are returned unchanged.
	std::wstring nppPathCompactPathEx(const std::wstring &path, unsigned int cchMax)
	{
		if (cchMax == 0 || path.size() <= cchMax)
			return path;

		static constexpr wchar_t const kEllipsis[] = L"…"; // …
		const size_t avail = cchMax - 1; // one slot for the ellipsis
		const size_t tailLen = std::max<size_t>(avail / 2, 8);
		const size_t headLen = avail - tailLen;

		std::wstring out;
		out.reserve(cchMax);
		out.append(path, 0, headLen);
		out += kEllipsis;
		out.append(path, path.size() - tailLen, tailLen);
		return out;
	}

	// BuildMenuFileName — the ordinal-prefix + compacting logic verbatim,
	// minus the Win32 mnemonic escaping (documented above).
	NSString *nppBuildMenuFileName(int filenameLen, unsigned int pos, const std::wstring &filename, bool ordinalNumber)
	{
		std::wstring strTemp;

		if (ordinalNumber)
		{
			strTemp += std::to_wstring(pos + 1);
			strTemp += L": ";
		}

		if (filenameLen > 0)
		{
			strTemp += nppPathCompactPathEx(filename, static_cast<unsigned int>(filenameLen));
		}
		else
		{
			// (filenameLen < 0) — Common.cpp:676: the bare file name, and
			// only trimmed when it is longer than MAX_PATH.
			std::wstring name = filename;
			const size_t sep = name.find_last_of(L"\\/");
			if (sep != std::wstring::npos)
				name.erase(0, sep + 1);

			static constexpr size_t MAX_PATH_LEN = 260; // Windows MAX_PATH
			if (name.size() >= MAX_PATH_LEN)
				name = nppPathCompactPathEx(name, static_cast<unsigned int>(MAX_PATH_LEN - 4));
			strTemp += name;
		}

		return [NSString stringWithUTF8String:wstring2string(strTemp).c_str()];
	}
} // namespace

// ---------------------------------------------------------------------------
// Language menu id mapping (Phase 13) — Notepad_plus::menuID2LangType
// (Notepad_plus.cpp:4155) + NppParameters::langTypeToCommandID
// (Parameters.cpp:8555), verbatim. The runtime boundary Windows keeps as the
// variable L_END (Parameters.cpp:1300, "L_END = L_EXTERNAL;" — it grows only
// when external lexers register languages) is the enum's L_EXTERNAL here, so
// the default branch yields IDM_LANG_TEXT until the external-language phase.
// ---------------------------------------------------------------------------
namespace
{
	static constexpr int nppLEnd = L_EXTERNAL; // Parameters.cpp:1300 (no external langs yet)

	LangType nppMenuID2LangType(int cmdID)
	{
		switch (cmdID)
		{
			case IDM_LANG_C: return L_C;
			case IDM_LANG_CPP: return L_CPP;
			case IDM_LANG_JAVA: return L_JAVA;
			case IDM_LANG_CS: return L_CS;
			case IDM_LANG_HTML: return L_HTML;
			case IDM_LANG_XML: return L_XML;
			case IDM_LANG_JS: return L_JAVASCRIPT;
			case IDM_LANG_JSON: return L_JSON;
			case IDM_LANG_JSON5: return L_JSON5;
			case IDM_LANG_PHP: return L_PHP;
			case IDM_LANG_ASP: return L_ASP;
			case IDM_LANG_JSP: return L_JSP;
			case IDM_LANG_CSS: return L_CSS;
			case IDM_LANG_LUA: return L_LUA;
			case IDM_LANG_PERL: return L_PERL;
			case IDM_LANG_PYTHON: return L_PYTHON;
			case IDM_LANG_PASCAL: return L_PASCAL;
			case IDM_LANG_BATCH: return L_BATCH;
			case IDM_LANG_OBJC: return L_OBJC;
			case IDM_LANG_VB: return L_VB;
			case IDM_LANG_SQL: return L_SQL;
			case IDM_LANG_MSSQL: return L_MSSQL;
			case IDM_LANG_ASCII: return L_ASCII;
			case IDM_LANG_TEXT: return L_TEXT;
			case IDM_LANG_RC: return L_RC;
			case IDM_LANG_MAKEFILE: return L_MAKEFILE;
			case IDM_LANG_INI: return L_INI;
			case IDM_LANG_TEX: return L_TEX;
			case IDM_LANG_FORTRAN: return L_FORTRAN;
			case IDM_LANG_FORTRAN_77: return L_FORTRAN_77;
			case IDM_LANG_BASH: return L_BASH;
			case IDM_LANG_FLASH: return L_FLASH;
			case IDM_LANG_NSIS: return L_NSIS;
			case IDM_LANG_TCL: return L_TCL;
			case IDM_LANG_LISP: return L_LISP;
			case IDM_LANG_SCHEME: return L_SCHEME;
			case IDM_LANG_ASM: return L_ASM;
			case IDM_LANG_DIFF: return L_DIFF;
			case IDM_LANG_PROPS: return L_PROPS;
			case IDM_LANG_PS: return L_PS;
			case IDM_LANG_RUBY: return L_RUBY;
			case IDM_LANG_SMALLTALK: return L_SMALLTALK;
			case IDM_LANG_VHDL: return L_VHDL;
			case IDM_LANG_KIX: return L_KIX;
			case IDM_LANG_CAML: return L_CAML;
			case IDM_LANG_ADA: return L_ADA;
			case IDM_LANG_VERILOG: return L_VERILOG;
			case IDM_LANG_MATLAB: return L_MATLAB;
			case IDM_LANG_HASKELL: return L_HASKELL;
			case IDM_LANG_AU3: return L_AU3;
			case IDM_LANG_INNO: return L_INNO;
			case IDM_LANG_CMAKE: return L_CMAKE;
			case IDM_LANG_YAML: return L_YAML;
			case IDM_LANG_COBOL: return L_COBOL;
			case IDM_LANG_D: return L_D;
			case IDM_LANG_GUI4CLI: return L_GUI4CLI;
			case IDM_LANG_POWERSHELL: return L_POWERSHELL;
			case IDM_LANG_R: return L_R;
			case IDM_LANG_COFFEESCRIPT: return L_COFFEESCRIPT;
			case IDM_LANG_BAANC: return L_BAANC;
			case IDM_LANG_SREC: return L_SREC;
			case IDM_LANG_IHEX: return L_IHEX;
			case IDM_LANG_TEHEX: return L_TEHEX;
			case IDM_LANG_SWIFT: return L_SWIFT;
			case IDM_LANG_ASN1: return L_ASN1;
			case IDM_LANG_AVS: return L_AVS;
			case IDM_LANG_BLITZBASIC: return L_BLITZBASIC;
			case IDM_LANG_PUREBASIC: return L_PUREBASIC;
			case IDM_LANG_FREEBASIC: return L_FREEBASIC;
			case IDM_LANG_CSOUND: return L_CSOUND;
			case IDM_LANG_ERLANG: return L_ERLANG;
			case IDM_LANG_ESCRIPT: return L_ESCRIPT;
			case IDM_LANG_FORTH: return L_FORTH;
			case IDM_LANG_LATEX: return L_LATEX;
			case IDM_LANG_MMIXAL: return L_MMIXAL;
			case IDM_LANG_NIM: return L_NIM;
			case IDM_LANG_NNCRONTAB: return L_NNCRONTAB;
			case IDM_LANG_OSCRIPT: return L_OSCRIPT;
			case IDM_LANG_REBOL: return L_REBOL;
			case IDM_LANG_REGISTRY: return L_REGISTRY;
			case IDM_LANG_RUST: return L_RUST;
			case IDM_LANG_SPICE: return L_SPICE;
			case IDM_LANG_TXT2TAGS: return L_TXT2TAGS;
			case IDM_LANG_VISUALPROLOG: return L_VISUALPROLOG;
			case IDM_LANG_TYPESCRIPT: return L_TYPESCRIPT;
			case IDM_LANG_GDSCRIPT: return L_GDSCRIPT;
			case IDM_LANG_HOLLYWOOD: return L_HOLLYWOOD;
			case IDM_LANG_GOLANG: return L_GOLANG;
			case IDM_LANG_RAKU: return L_RAKU;
			case IDM_LANG_TOML: return L_TOML;
			case IDM_LANG_SAS: return L_SAS;
			case IDM_LANG_ERRORLIST: return L_ERRORLIST;
			case IDM_LANG_ESCSEQ: return L_ESCSEQ;
			case IDM_LANG_STTXT: return L_STTXT;
			case IDM_LANG_USER: return L_USER;
			default:
			{
				if (cmdID >= IDM_LANG_USER && cmdID <= IDM_LANG_USER_LIMIT)
					return L_USER;
				break;
			}
		}
		return L_EXTERNAL;
	}

	int nppLangTypeToCommandID(LangType lt)
	{
		int id;
		switch (lt)
		{
			case L_C: id = IDM_LANG_C; break;
			case L_CPP: id = IDM_LANG_CPP; break;
			case L_JAVA: id = IDM_LANG_JAVA; break;
			case L_CS: id = IDM_LANG_CS; break;
			case L_OBJC: id = IDM_LANG_OBJC; break;
			case L_HTML: id = IDM_LANG_HTML; break;
			case L_XML: id = IDM_LANG_XML; break;
			case L_JS_EMBEDDED:
			case L_JAVASCRIPT: id = IDM_LANG_JS; break;
			case L_JSON: id = IDM_LANG_JSON; break;
			case L_JSON5: id = IDM_LANG_JSON5; break;
			case L_PHP: id = IDM_LANG_PHP; break;
			case L_ASP: id = IDM_LANG_ASP; break;
			case L_JSP: id = IDM_LANG_JSP; break;
			case L_CSS: id = IDM_LANG_CSS; break;
			case L_LUA: id = IDM_LANG_LUA; break;
			case L_PERL: id = IDM_LANG_PERL; break;
			case L_PYTHON: id = IDM_LANG_PYTHON; break;
			case L_BATCH: id = IDM_LANG_BATCH; break;
			case L_PASCAL: id = IDM_LANG_PASCAL; break;
			case L_MAKEFILE: id = IDM_LANG_MAKEFILE; break;
			case L_INI: id = IDM_LANG_INI; break;
			case L_ASCII: id = IDM_LANG_ASCII; break;
			case L_RC: id = IDM_LANG_RC; break;
			case L_TEX: id = IDM_LANG_TEX; break;
			case L_FORTRAN: id = IDM_LANG_FORTRAN; break;
			case L_FORTRAN_77: id = IDM_LANG_FORTRAN_77; break;
			case L_BASH: id = IDM_LANG_BASH; break;
			case L_FLASH: id = IDM_LANG_FLASH; break;
			case L_NSIS: id = IDM_LANG_NSIS; break;
			case L_USER: id = IDM_LANG_USER; break;
			case L_SQL: id = IDM_LANG_SQL; break;
			case L_MSSQL: id = IDM_LANG_MSSQL; break;
			case L_VB: id = IDM_LANG_VB; break;
			case L_TCL: id = IDM_LANG_TCL; break;
			case L_LISP: id = IDM_LANG_LISP; break;
			case L_SCHEME: id = IDM_LANG_SCHEME; break;
			case L_ASM: id = IDM_LANG_ASM; break;
			case L_DIFF: id = IDM_LANG_DIFF; break;
			case L_PROPS: id = IDM_LANG_PROPS; break;
			case L_PS: id = IDM_LANG_PS; break;
			case L_RUBY: id = IDM_LANG_RUBY; break;
			case L_SMALLTALK: id = IDM_LANG_SMALLTALK; break;
			case L_VHDL: id = IDM_LANG_VHDL; break;
			case L_ADA: id = IDM_LANG_ADA; break;
			case L_MATLAB: id = IDM_LANG_MATLAB; break;
			case L_HASKELL: id = IDM_LANG_HASKELL; break;
			case L_KIX: id = IDM_LANG_KIX; break;
			case L_AU3: id = IDM_LANG_AU3; break;
			case L_VERILOG: id = IDM_LANG_VERILOG; break;
			case L_CAML: id = IDM_LANG_CAML; break;
			case L_INNO: id = IDM_LANG_INNO; break;
			case L_CMAKE: id = IDM_LANG_CMAKE; break;
			case L_YAML: id = IDM_LANG_YAML; break;
			case L_COBOL: id = IDM_LANG_COBOL; break;
			case L_D: id = IDM_LANG_D; break;
			case L_GUI4CLI: id = IDM_LANG_GUI4CLI; break;
			case L_POWERSHELL: id = IDM_LANG_POWERSHELL; break;
			case L_R: id = IDM_LANG_R; break;
			case L_COFFEESCRIPT: id = IDM_LANG_COFFEESCRIPT; break;
			case L_BAANC: id = IDM_LANG_BAANC; break;
			case L_SREC: id = IDM_LANG_SREC; break;
			case L_IHEX: id = IDM_LANG_IHEX; break;
			case L_TEHEX: id = IDM_LANG_TEHEX; break;
			case L_SWIFT: id = IDM_LANG_SWIFT; break;
			case L_ASN1: id = IDM_LANG_ASN1; break;
			case L_AVS: id = IDM_LANG_AVS; break;
			case L_BLITZBASIC: id = IDM_LANG_BLITZBASIC; break;
			case L_PUREBASIC: id = IDM_LANG_PUREBASIC; break;
			case L_FREEBASIC: id = IDM_LANG_FREEBASIC; break;
			case L_CSOUND: id = IDM_LANG_CSOUND; break;
			case L_ERLANG: id = IDM_LANG_ERLANG; break;
			case L_ESCRIPT: id = IDM_LANG_ESCRIPT; break;
			case L_FORTH: id = IDM_LANG_FORTH; break;
			case L_LATEX: id = IDM_LANG_LATEX; break;
			case L_MMIXAL: id = IDM_LANG_MMIXAL; break;
			case L_NIM: id = IDM_LANG_NIM; break;
			case L_NNCRONTAB: id = IDM_LANG_NNCRONTAB; break;
			case L_OSCRIPT: id = IDM_LANG_OSCRIPT; break;
			case L_REBOL: id = IDM_LANG_REBOL; break;
			case L_REGISTRY: id = IDM_LANG_REGISTRY; break;
			case L_RUST: id = IDM_LANG_RUST; break;
			case L_SPICE: id = IDM_LANG_SPICE; break;
			case L_TXT2TAGS: id = IDM_LANG_TXT2TAGS; break;
			case L_VISUALPROLOG: id = IDM_LANG_VISUALPROLOG; break;
			case L_TYPESCRIPT: id = IDM_LANG_TYPESCRIPT; break;
			case L_GDSCRIPT: id = IDM_LANG_GDSCRIPT; break;
			case L_HOLLYWOOD: id = IDM_LANG_HOLLYWOOD; break;
			case L_GOLANG: id = IDM_LANG_GOLANG; break;
			case L_RAKU: id = IDM_LANG_RAKU; break;
			case L_TOML: id = IDM_LANG_TOML; break;
			case L_SAS: id = IDM_LANG_SAS; break;
			case L_ERRORLIST: id = IDM_LANG_ERRORLIST; break;
			case L_ESCSEQ: id = IDM_LANG_ESCSEQ; break;
			case L_STTXT: id = IDM_LANG_STTXT; break;
			case L_SEARCHRESULT: id = -1; break;
			case L_TEXT: id = IDM_LANG_TEXT; break;

			default:
				if (lt >= L_EXTERNAL && lt < nppLEnd)
					id = lt - L_EXTERNAL + IDM_LANG_EXTERNAL;
				else
					id = IDM_LANG_TEXT;
		}
		return id;
	}

	// Phase 24 — the session.xml `lang` attribute value domain. The
	// reference writes/reads the Language-menu display strings through
	// GetMenuString(MF_BYCOMMAND) (getLangFromMenu / getLangFromMenuName,
	// Notepad_plus.cpp:7346/7366); the port's menus are built on demand and
	// not retained, so the same strings live in this table. The titles are
	// the exact literals _buildLanguageMenu uses (mirroring the reference's
	// English menu strings — a real Windows session.xml carries e.g.
	// lang="None (Normal Text)"), keeping the two files interchangeable.
	// The three non-language items of the Language menu (Define your
	// language... / Open UDL folder / UDL collection) are not part of the
	// langTypeToCommandID domain, so they are absent here, as are the
	// hidden-language (_excludedLangList) fallbacks (Preferences phase 43).
	struct LangMenuTitle { int cmdID; const wchar_t* title; };
	static const LangMenuTitle nppLangMenuTitles[] {
		{ IDM_LANG_TEXT, L"None (Normal Text)" },
		{ IDM_LANG_FLASH, L"ActionScript" },
		{ IDM_LANG_ADA, L"Ada" },
		{ IDM_LANG_ASN1, L"ASN.1" },
		{ IDM_LANG_ASP, L"ASP" },
		{ IDM_LANG_ASM, L"Assembly" },
		{ IDM_LANG_AU3, L"AutoIt" },
		{ IDM_LANG_AVS, L"AviSynth" },
		{ IDM_LANG_BAANC, L"BaanC" },
		{ IDM_LANG_BATCH, L"Batch" },
		{ IDM_LANG_BLITZBASIC, L"Blitzbasic" },
		{ IDM_LANG_C, L"C" },
		{ IDM_LANG_CS, L"C#" },
		{ IDM_LANG_CPP, L"C++" },
		{ IDM_LANG_CAML, L"Caml" },
		{ IDM_LANG_CMAKE, L"CMake" },
		{ IDM_LANG_COBOL, L"COBOL" },
		{ IDM_LANG_CSOUND, L"CSound" },
		{ IDM_LANG_COFFEESCRIPT, L"CoffeeScript" },
		{ IDM_LANG_CSS, L"CSS" },
		{ IDM_LANG_D, L"D" },
		{ IDM_LANG_DIFF, L"Diff" },
		{ IDM_LANG_ERLANG, L"Erlang" },
		{ IDM_LANG_ERRORLIST, L"ErrorList" },
		{ IDM_LANG_ESCSEQ, L"Escape Sequence (ANSI)" },
		{ IDM_LANG_ESCRIPT, L"ESCRIPT" },
		{ IDM_LANG_FORTH, L"Forth" },
		{ IDM_LANG_FORTRAN, L"Fortran (free form)" },
		{ IDM_LANG_FORTRAN_77, L"Fortran (fixed form)" },
		{ IDM_LANG_FREEBASIC, L"Freebasic" },
		{ IDM_LANG_GDSCRIPT, L"GDScript" },
		{ IDM_LANG_GOLANG, L"Go" },
		{ IDM_LANG_GUI4CLI, L"Gui4Cli" },
		{ IDM_LANG_HASKELL, L"Haskell" },
		{ IDM_LANG_HOLLYWOOD, L"Hollywood" },
		{ IDM_LANG_HTML, L"HTML" },
		{ IDM_LANG_INI, L"INI file" },
		{ IDM_LANG_INNO, L"Inno Setup" },
		{ IDM_LANG_IHEX, L"Intel HEX" },
		{ IDM_LANG_JAVA, L"Java" },
		{ IDM_LANG_JS, L"JavaScript" },
		{ IDM_LANG_JSON, L"JSON" },
		{ IDM_LANG_JSON5, L"JSON5" },
		{ IDM_LANG_JSP, L"JSP" },
		{ IDM_LANG_KIX, L"KIXtart" },
		{ IDM_LANG_LATEX, L"LaTeX" },
		{ IDM_LANG_LISP, L"LISP" },
		{ IDM_LANG_LUA, L"Lua" },
		{ IDM_LANG_MAKEFILE, L"Makefile" },
		{ IDM_LANG_MATLAB, L"Matlab" },
		{ IDM_LANG_MSSQL, L"Microsoft Transact-SQL" },
		{ IDM_LANG_MMIXAL, L"MMIXAL" },
		{ IDM_LANG_ASCII, L"MS-DOS Style" },
		{ IDM_LANG_NIM, L"Nim" },
		{ IDM_LANG_NNCRONTAB, L"Nncrontab" },
		{ IDM_LANG_NSIS, L"NSIS" },
		{ IDM_LANG_OBJC, L"Objective-C" },
		{ IDM_LANG_OSCRIPT, L"OScript" },
		{ IDM_LANG_PASCAL, L"Pascal" },
		{ IDM_LANG_PERL, L"Perl" },
		{ IDM_LANG_PHP, L"PHP" },
		{ IDM_LANG_PS, L"PostScript" },
		{ IDM_LANG_POWERSHELL, L"PowerShell" },
		{ IDM_LANG_PROPS, L"Properties" },
		{ IDM_LANG_PUREBASIC, L"Purebasic" },
		{ IDM_LANG_PYTHON, L"Python" },
		{ IDM_LANG_R, L"R" },
		{ IDM_LANG_RAKU, L"Raku" },
		{ IDM_LANG_REBOL, L"REBOL" },
		{ IDM_LANG_REGISTRY, L"Registry" },
		{ IDM_LANG_RC, L"Resource file" },
		{ IDM_LANG_RUBY, L"Ruby" },
		{ IDM_LANG_RUST, L"Rust" },
		{ IDM_LANG_SAS, L"SAS" },
		{ IDM_LANG_BASH, L"Shell" },
		{ IDM_LANG_SCHEME, L"Scheme" },
		{ IDM_LANG_SMALLTALK, L"Smalltalk" },
		{ IDM_LANG_SPICE, L"Spice" },
		{ IDM_LANG_SQL, L"SQL" },
		{ IDM_LANG_STTXT, L"Structured Text" },
		{ IDM_LANG_SWIFT, L"Swift" },
		{ IDM_LANG_SREC, L"S-Record" },
		{ IDM_LANG_TCL, L"TCL" },
		{ IDM_LANG_TEHEX, L"Tektronix extended HEX" },
		{ IDM_LANG_TEX, L"TeX" },
		{ IDM_LANG_TOML, L"TOML" },
		{ IDM_LANG_TXT2TAGS, L"txt2tags" },
		{ IDM_LANG_TYPESCRIPT, L"TypeScript" },
		{ IDM_LANG_VB, L"Visual Basic" },
		{ IDM_LANG_VISUALPROLOG, L"Visual Prolog" },
		{ IDM_LANG_VHDL, L"VHDL" },
		{ IDM_LANG_VERILOG, L"Verilog" },
		{ IDM_LANG_XML, L"XML" },
		{ IDM_LANG_YAML, L"YAML" },
		{ IDM_LANG_USER, L"User-Defined" },
	};

	// Notepad_plus::getLangFromMenu (Notepad_plus.cpp:7346) — the menu title
	// for a buffer's language (UDL display names arrive with phase 38:
	// isUserDefineLangExt() is always false until then, so L_USER reports
	// "User-Defined" exactly like the reference's non-UDL branch).
	std::wstring nppGetLangFromMenu(const Buffer* buf)
	{
		const int id = nppLangTypeToCommandID(buf->getLangType());
		for (const auto& lmt : nppLangMenuTitles)
			if (lmt.cmdID == id)
				return lmt.title;
		return L"";
	}

	// Notepad_plus::getLangFromMenuName (Notepad_plus.cpp:7366) — reverse
	// lookup: session.xml lang attribute -> Language menu command id
	// (0 = not found: unknown/hidden language, the caller keeps L_TEXT).
	int nppGetLangFromMenuName(const wchar_t* langName)
	{
		if (!langName)
			return 0;
		for (const auto& lmt : nppLangMenuTitles)
			if (::wcscmp(langName, lmt.title) == 0)
				return lmt.cmdID;
		return 0;
	}
} // namespace

// ---------------------------------------------------------------------------

// Notepad_plus.h:184 — comment_mode (verbatim).
enum npp_comment_mode { cm_comment, cm_uncomment, cm_toggle };

// Notepad_plus.h:95-100/102-106 — trimOp/spaceTab (verbatim, Phase 30).
enum npp_trim_op { lineHeader = 0, lineTail = 1, lineBoth = 2, lineEol = 3 };
enum npp_space_tab { tab2Space = 0, space2TabLeading = 1, space2TabAll = 2 };

// Phase 29 — CF_NPPTEXTLEN (clipboardFormats.h:23) verbatim name; the
// Win32 RegisterClipboardFormat string doubles as the NSPasteboard type id
// (Tier-2 mapping, docs/PLATFORM_MAPPING.md).
NSPasteboardType const NppBinaryLengthPasteboardType = @"Textoryx Binary Length";

@interface NppCommandDispatcher ()
// Target-action for every menu item built by this dispatcher (tag = IDM_ id).
- (void)nppInvoke:(NSMenuItem *)item;

// Phase 70 — the tray. On Windows the icon lives on Notepad_plus and its callback is
// a message to the window procedure; here the callback is a block, and a block that
// captured self would keep the dispatcher alive for as long as the status item
// exists, so the click handler is a class method with an explicit receiver and the
// ivars it touches are reached directly.
- (NppStatusItemController *)_trayIconOrCreate;
- (void)showWindowFromTray;
- (void)showWindowFromOpen;
+ (void)_trayClicked:(NppTrayClick)click on:(nullable NppCommandDispatcher *)disp;

// Phase 42 — the WM_SIZE/WM_MOVE popup cancel (NppBigSwitch.cpp:838-842,
// :850-854).
- (void)closeAutoCompletionAndCallTip;

// Phase-12 command helpers (Windows counterparts named at each body).
- (void)editInsertDateTime:(BOOL)isLong;
- (BOOL)doBlockComment:(npp_comment_mode)currCommentMode;
- (void)doStreamComment;
- (void)sortLinesCurrent:(NSInteger)cmdID;
- (void)changeReadOnlyUserModeForAllOpenedTabs:(BOOL)ro;
- (void)removeDuplicateLines;

// Phase 104 — the special-view toggles (Notepad_plus.cpp:6301-6495) and the
// Summary computation (Notepad_plus.cpp:4444-4598, NppCommands.cpp:2836-2912).
- (void)postItToggle;
- (void)distractionFreeToggle;
- (void)placeRestoreButton:(BOOL)postItStyle;
- (NppRestoreButton *)restoreButtonOrCreate;
- (size_t)getSelectedCharNumber:(UniMode)u;
- (size_t)getCurrentDocCharCount:(UniMode)u;
- (size_t)getSelectedAreas;
- (size_t)getSelectedBytes;
- (int)wordCount;
// ---- Phase 30 — blank operations (Notepad_plus.cpp) -------------------------
- (void)doTrim:(npp_trim_op)whichPart;
- (void)eol2ws;
- (void)removeEmptyLine:(BOOL)isBlankContained;
- (void)wsTabConvert:(npp_space_tab)whichWay;
- (void)findMatchingBracePos:(intptr_t *)braceAtCaret opposite:(intptr_t *)braceOpposite;
- (BOOL)goToNextIndicator:(NSInteger)indicID2Search isWrap:(BOOL)isWrap;
- (BOOL)goToPreviousIndicator:(NSInteger)indicID2Search isWrap:(BOOL)isWrap;
// Notepad_plus.h:559-592 bookmark inline family (MARK_BOOKMARK, .mm).
- (BOOL)bookmarkPresent:(intptr_t)lineno;
- (void)bookmarkAdd:(intptr_t)lineno;
- (void)bookmarkDelete:(size_t)lineno;
- (void)bookmarkToggle:(intptr_t)lineno;
- (void)bookmarkNext:(BOOL)forwardScan;
// The 10 "Bookmark" MENUITEMs (Notepad_plus.rc:731-740) — shared by the
// Search menu submenu and the margin right-click popup (Phase 33).
- (void)_populateBookmarkItems:(NSMenu *)bookmark;
// Notepad_plus.cpp marked-line helpers.
- (std::wstring)getMarkedLine:(size_t)ln;
- (void)deleteMarkedline:(size_t)ln;
- (void)replaceMarkedline:(size_t)ln str:(const std::wstring &)str;
// Notepad_plus.cpp:1321 replaceInOpenedFiles (WM_REPLACEALL_INOPENEDDOC,
// NppBigSwitch.cpp:482) — the Replace All in All Opened Documents loop over
// both document tabs, each buffer's document parked on the scratch view for
// the duration (Phase 26).
- (void)replaceInOpenedFiles;

// ---- Phase 28 — Find in Files / Replace in Files flows --------------------
// (Notepad_plus.cpp:1946-2560, the WM_FIND*/WM_REPLACEINFILES bodies; the
// dialog's findAllIn/replaceInFilesClicked reach them through the runners
// installed in init.)
- (NppProgressPanel *)progressPanelForSearch;
- (void)openProgressPanel:(NppProgressPanel *)progress header:(const wchar_t *)header;
- (BOOL)createFilelistForFiles:(std::vector<SearchCandidate> &)fileNames;
- (BOOL)findInFiles;
- (BOOL)findInFilelist:(std::vector<SearchCandidate> &)fileNames;
- (void)findInOpenedFiles;
- (BOOL)findInCurrentFile:(BOOL)isEntireDoc;
- (void)replaceInFiles;
- (void)replaceInFilelist:(std::vector<std::wstring> &)fileNames;
@end

// Phase 43 — the NppMacroHost shim (NppMacro.h). The reference's macro engine
// reaches six Notepad_plus members directly; the port hands them over through
// the dispatcher, which owns the two editors, the view manager (the active
// view), FileManager's scratch view (the reference's _invisibleEditView,
// Buffer.h:184), the Find dialog and the command funnel:
//
//   _mainEditView / _subEditView  → -macroViewEngineForView:
//   _pEditView                    → -macroActiveEngine
//   _invisibleEditView            → -macroScratchEngine
//   _findReplaceDlg               → -macroExecSavedCommand:…
//   _pPublicInterface (WM_COMMAND / WM_NOTIFY sends) → -command: /
//                                                     -macroCharAdded:…
// The dispatcher outlives the recorder (it owns it), so the raw back-pointer
// cannot dangle.
class NppDispatcherMacroHost final : public NppMacroHost
{
public:
	explicit NppDispatcherMacroHost(NppCommandDispatcher *dispatcher) : _dispatcher(dispatcher) {}

	ScintillaEditView *macroMainView() override { return [_dispatcher macroViewEngineForView:MAIN_VIEW]; }
	ScintillaEditView *macroSubView() override { return [_dispatcher macroViewEngineForView:SUB_VIEW]; }
	ScintillaEditView *macroActiveView() override { return [_dispatcher macroActiveEngine]; }
	ScintillaEditView *macroScratchView() override { return [_dispatcher macroScratchEngine]; }

	void macroMenuCommand(int commandId) override { [_dispatcher command:commandId]; }
	void macroCharAdded(ScintillaEditView *fromView, unsigned int character) override
	{
		[_dispatcher macroCharAdded:fromView character:character];
	}
	void macroExecSavedCommand(int cmd, uptr_t intValue, const std::string &stringValue) override
	{
		[_dispatcher macroExecSavedCommand:cmd intValue:intValue stringValue:stringValue];
	}
	void macroStateChanged() override { [_dispatcher macroStateChanged]; }

	// _runMacroDlg.initMacroList() (NppCommands.cpp:1463/1510). The dispatcher
	// only hands the object over when the dialog exists, so "not created yet"
	// is the reference's early return (RunMacroDlg.cpp:35).
	void macroListRefreshed() override { [_dispatcher refreshRunMacroDialogList]; }

	// !(NppParameters::getInstance().getMacroList()).empty() — the saved half of
	// the "Run a Macro Multiple Times…" enablement (Notepad_plus.cpp:2845).
	bool macroListEmpty() const override
	{
		return NppParameters::getInstance().getMacroList().empty();
	}

private:
	NppCommandDispatcher *_dispatcher;
};

// ---------------------------------------------------------------------------
// Phase 104 — the Summary character counts. The reference's two file-scope
// helpers (Notepad_plus.cpp:4444 and :4495-4508), verbatim. utflen maps a
// UTF-8 leading byte's high nibble to the number of continuation bytes that
// follow it; countUtf8Characters walks a byte range counting characters,
// skipping unexpected continuation bytes (a character split mid-sequence) and
// the end-of-line bytes. The reference's OpenMP parallel branch
// (:4533-4545) has no port counterpart — this port ships no OpenMP, and the
// count is the same whichever thread does it (a documented deviation).
// ---------------------------------------------------------------------------
static const char utflen[] = {1,1,2,3};

static inline size_t countUtf8Characters(const unsigned char *buf, size_t pos, size_t endpos)
{
	size_t result = 0;
	while (pos < endpos)
	{
		unsigned char c = buf[pos++];
		if ((c&0xc0) == 0x80 // do not count unexpected continuation bytes (this handles the case where an UTF-8 character is split in the middle)
			|| c == '\n' || c == '\r') continue; // do not count end of lines
		if (c >= 0xc0)
			pos += utflen[(c & 0x30) >>  4];
		++result;
	}
	return result;
}

@implementation NppCommandDispatcher
{
	__weak NSWindow *_window;
	__strong NppViewManager *_viewManager;
	NSMutableDictionary<NSNumber *, NSMenu *> *_menuCache;

	// Notepad_plus.cpp:278-282 — Windows picks which of its two Language
	// resources survives at init, from NppGUI::_isLangMenuCompact, and never
	// re-picks: that is why the Preferences checkbox answers with
	// "This option will be changed on the next launch." (preferenceDlg.cpp:
	// 4955). The port latches the same decision the first time the menu is
	// built (which is the port's init-time equivalent of that RemoveMenu) and
	// keeps it for the session, so -1 means "not latched yet".
	NSInteger _langMenuCompactAtLaunch;
	int _multiSelectFlag;	// Notepad_plus.h — last multi-select search flags (SCFIND_*)
	BOOL _isFileOpening;	// Notepad_plus.h:425 — set while doOpen runs (the
							// checkFilesystemChanges/monitoring re-entrancy guard)

	// Phase 104 — Notepad_plus.h:383 (_beforeSpecialView) and :426
	// (_restoreButton), the state the three special-view commands share.
	NppVisibleGUIConf _beforeSpecialView;
	NppRestoreButton *_restoreButton;
	std::unique_ptr<LastRecentFileList> _lastRecentFileList;	// Notepad_plus.h:372 (Phase 21)
	// Notepad_plus.h:318 — the single NativeLangSpeaker the app owns (Phase
	// 61). The reference builds it in the Notepad_plus ctor from
	// NppParameters::getNativeLang() and registers it into NppParameters
	// (setNativeLangSpeaker); every menu/dialog reader reaches it through
	// getNativeLangSpeaker(). bootstrapNativeLang (below) runs the same three
	// steps after NppParameters::load(), and reloadNativeLang is the
	// NPPM_INTERNAL_RELOADNATIVELANG target (Notepad_plus::reloadLang).
	std::unique_ptr<NativeLangSpeaker> _nativeLangSpeaker;
	// Phase 39 — the User Define Language dialog trio. The reference hosts
	// the dialog as the static ScintillaEditView::_userDefineDlg with
	// Notepad_plus::_isUDDocked + the checkMenuItem(IDM_LANG_USER_DLG, ...)
	// store refreshed by the toggle/close (NppCommands.cpp:2058-2059,
	// NppBigSwitch.cpp:477-479); the port keeps the three on the dispatcher.
	NppUserDefineDialog *_udDialog;
	BOOL _isUDDocked;
	BOOL _udDlgMenuChecked;
	// Phase 40 — Notepad_plus.h:400-401 _autoCompleteMain/_autoCompleteSub.
	// The reference owns one AutoCompletion per editor view and picks the
	// serving one with isFromPrimary = (_pEditView == &_mainEditView)
	// (NppNotification.cpp:219, Notepad_plus.cpp:5462/5468/5476/5483/5491).
	std::unique_ptr<AutoCompletion> _autoCompMain;
	std::unique_ptr<AutoCompletion> _autoCompSub;
	// Phase 43 — Notepad_plus.h:389-392 (_macro, _recordingMacro,
	// _playingBackMacro, _recordingSaved) + the recording/playback engine
	// (NppCore's NppMacroRecorder). The host shim is the reference's
	// _mainEditView/_subEditView/_pEditView/_invisibleEditView/
	// _findReplaceDlg/_pPublicInterface surface (NppMacro.h).
	std::unique_ptr<NppMacroHost> _macroHost;
	std::unique_ptr<NppMacroRecorder> _macroRecorder;
	// Phase 44 — Notepad_plus.h:317 `RunMacroDlg _runMacroDlg`. The reference
	// creates the dialog's window on first use (RunMacroDlg.h:34-41 doDialog's
	// isCreated() branch), so the port creates the object then too: a nil
	// _runMacroDlg *is* the reference's "not created", and an Objective-C
	// message to nil reproduces RunMacroDlg::initMacroList()'s
	// `if (!isCreated()) return;` bail (RunMacroDlg.cpp:35).
	NppRunMacroDialog *_runMacroDlg;
	// Phase 41 — Notepad_plus.h:398 _pFuncList. The reference news the panel on
	// the first IDM_VIEW_FUNC_LIST (launchFunctionList, Notepad_plus.cpp:7976)
	// and keeps it for the process; the checkMenuItem(IDM_VIEW_FUNC_LIST) +
	// _toolBar.setCheck store of NppCommands.cpp:1280-1302 is the menu/toolbar
	// check state, which validateMenuItem: answers from.
	NppFunctionListPanel *_funcList;
	BOOL _funcListMenuChecked;
	// Phase 46 — Notepad_plus.h:441 _pDocumentListPanel. The reference news the
	// panel on the first IDM_VIEW_DOCLIST (launchDocumentListPanel,
	// Notepad_plus.cpp:7619-7671) and keeps it for the process; the
	// checkMenuItem(IDM_VIEW_DOCLIST) + _toolBar.setCheck store of
	// NppCommands.cpp:1136-1160 is the menu/toolbar check state, which
	// validateMenuItem: answers from.
	NppDocListPanel *_docList;
	BOOL _docListMenuChecked;
	// Phase 47 — Notepad_plus.h:437 _pFileBrowser. The reference news the panel
	// on the first IDM_VIEW_FILEBROWSER / File-menu Folder-as-Workspace command
	// (launchFileBrowser, Notepad_plus.cpp:7758-7830) and keeps it for the
	// process; the checkMenuItem(IDM_VIEW_FILEBROWSER) + _toolBar.setCheck store
	// of NppCommands.cpp:1211-1247 is the menu/toolbar check state, which
	// validateMenuItem: answers from.
	NppFolderAsWorkspacePanel *_fileBrowser;
	BOOL _fileBrowserMenuChecked;
	// Phase 48 — Notepad_plus.h:434-436 _pProjectPanel_1..3. The reference news
	// each panel on its first IDM_VIEW_PROJECT_PANEL_N (launchProjectPanel,
	// Notepad_plus.cpp:7871-7920) and keeps it for the process; the
	// checkMenuItem(id) + _toolBar.setCheck store of NppCommands.cpp:1189-1204 is
	// each panel's menu/toolbar check state, which validateMenuItem: answers from
	// (and checkProjectMenuItem folds into the View parent submenu's check).
	NppProjectPanel *_projectPanels[3];
	BOOL _projectPanelMenuChecked[3];
	// Phase 49 — Notepad_plus.h:440 _pClipboardHistoryPanel. The reference news
	// the panel on the first IDM_EDIT_CLIPBOARDHISTORY_PANEL
	// (launchClipboardHistoryPanel, Notepad_plus.cpp:7572-7617) and keeps it for
	// the process — which is what keeps the clipboard viewer recording while the
	// panel is hidden; the checkMenuItem(IDM_EDIT_CLIPBOARDHISTORY_PANEL) +
	// _toolBar.setCheck store of NppCommands.cpp:1119/1123 is the menu/toolbar
	// check state, which validateMenuItem: answers from.
	NppClipboardHistoryPanel *_clipboardHistory;
	BOOL _clipboardHistoryMenuChecked;
	// Phase 50 — Notepad_plus.h's DocumentMap pointer. The reference news the
	// panel on the first IDM_VIEW_DOC_MAP (launchDocMap, Notepad_plus.cpp:
	// 7922-7975) and keeps it for the process; the
	// checkMenuItem(IDM_VIEW_DOC_MAP) + _toolBar.setCheck store of
	// NppCommands.cpp:1257-1258/1263-1264 is the menu/toolbar check state, which
	// validateMenuItem: answers from (the toolbar DOES have a docMap button —
	// NppToolbarView.mm's "docMap" entry — so both halves matter here, unlike
	// the Character Panel below).
	NppDocumentMapPanel *_docMap;
	BOOL _docMapMenuChecked;
	// Phase 50 — Notepad_plus.h:367 `DocumentPeeker _documentPeeker;`. A member
	// object, so it exists from Notepad_plus::init (its init(hInst, hwnd) is
	// :816); what is lazy is its WINDOW, which doDialog creates on the first
	// hover (documentSnapshot.cpp:59-62). The port's object is created on first
	// use, which is the same observable state: nothing exists until a hover with
	// docPeekOnTab on, and docPeekOnTab is off by default.
	NppDocumentPeeker *_documentPeeker;
	// Phase 50 — Notepad_plus.h's AnsiCharPanel pointer. The reference news the
	// panel on the first IDM_EDIT_CHAR_PANEL (launchAnsiCharPanel,
	// Notepad_plus.cpp:7710-7754) and keeps it for the process; its toggle keeps
	// ONLY checkMenuItem (NppCommands.cpp:1098-1109) — no _toolBar.setCheck,
	// because the toolbar has no Character Panel button.
	NppAnsiCharPanel *_ansiCharPanel;
	BOOL _ansiCharPanelMenuChecked;
	std::unordered_map<Buffer *, NppFileMonitor *> _monitors;	// Phase 22 — the
																// createMonitoringThread
																// replacement, one watcher
																// per monitored buffer
	NppFindDialog *_findDialog;		// Notepad_plus.h:388 _findReplaceDlg (Phase 25) —
									// the object exists from init (a member object on
									// Windows); the window is created on first doDialog

	NppProgressPanel *_progressPanel;	// Phase 28 — Progress (Notepad_plus.cpp:1966
										// createFilelistForFiles + :2091/:2291): the
										// reference builds one per flow (stack object,
										// ~Progress closes the window); the port keeps
										// one lazily created panel and re-opens it per
										// search (open() resets the state).

	NppFindCharsInRangeDialog *_findCharsInRangeDlg;	// Phase 29 — the single
										// FindCharsInRangeDlg (NppCommands.cpp:1913
										// doDialog on the member object).

	NppFindInFinderDialog *_findInFinderDlg;	// Phase 29 — the single
										// FindInFinderDlg (a FindReplaceDlg member,
										// FindReplaceDlg.h:306; doDialog per panel).

	NppColumnEditorDialog *_colEditorDlg;	// Phase 30 — the single
										// ColumnEditorDlg (Notepad_plus.h:362;
										// NppCommands.cpp:1939 doDialog on the
										// member object).

	NppStyleConfigDialog *_configStyleDlg;	// Phase 38 — the single
										// WordStyleDlg (Notepad_plus.h:363;
										// NppCommands.cpp:3910 doDialog on the
										// member object).

	NppPreferenceDialog *_prefDlg;		// Phase 51 — the single PreferenceDlg
										// (Notepad_plus.h:364; NppCommands.cpp
										// :3514-3524 doDialog on the member).

	// Phase 31 — the eight Tools-menu digest dialogs (Notepad_plus.h
	// _md5FromTextDlg ... _sha512FromFilesDlg members; NppCommands.cpp:3585-
	// 3681 doDialog on the member objects; lazy-created here, the reference
	// objects exist from startup but their windows only on the first
	// doDialog — the same observable lifetime).
	NppHashFromTextDialog *_md5FromTextDlg;
	NppHashFromFilesDialog *_md5FromFilesDlg;
	NppHashFromTextDialog *_sha1FromTextDlg;
	NppHashFromFilesDialog *_sha1FromFilesDlg;
	NppHashFromTextDialog *_sha2FromTextDlg;
	NppHashFromFilesDialog *_sha2FromFilesDlg;
	NppHashFromTextDialog *_sha512FromTextDlg;
	NppHashFromFilesDialog *_sha512FromFilesDlg;

	// Phase 31 — the Help-menu info dialogs (Notepad_plus.h _debugInfoDlg /
	// _cmdLineArgsDlg members; NppCommands.cpp:3740/3809).
	NppDebugInfoDialog *_debugInfoDlg;
	NppCmdLineArgsDialog *_cmdLineArgsDlg;

	// Phase 32 — the GoToLineDlg member (Notepad_plus.cpp:808 init;
	// NppCommands.cpp:1904-1910 doDialog on the member object).
	NppGoToLineDialog *_goToLineDlg;

	// Phase 60 — the RunDlg member (Notepad_plus.h:300; NppCommands.cpp:2955-2960
	// create-on-first-use + doDialog).
	NppRunDialog *_runDlg;

	// Phase 64 — Notepad_plus.h:294 `PluginsManager _pluginsManager;`. The
	// reference constructs it with the class; the port's loader is created and
	// loaded by AppDelegate's boot (Notepad_plus.cpp:536-540 — the plugin scan
	// runs before the menu is built), which then hands it here for the menu,
	// the command dispatch and the NPPM_* dispatcher. Non-owning: the boot
	// owns the object, and it outlives every call this class makes.
	// Phase 70 — _pTrayIco (Notepad_plus.h:419) and _sysTrayHiddenHwnd (:451). The
	// vector of HWNDs becomes the array of NSWindows the dialogs own; both are the
	// reference's own members, named the same, with the same lifetime rules.
	NppStatusItemController *_pTrayIco;
	NSMutableArray<NSWindow *> *_sysTrayHiddenHwnd;

	NppPluginsManager *_pluginsManager;

	// Phase 64 — the plugin menu's check store. The reference has no such
	// member because its CheckMenuItem writes the persistent HMENU, which the
	// next menu open reads back; the port rebuilds the menu from the model on
	// every open, so the two writes that make a plugin row checked (initMenu's
	// _init2Check pass and NPPM_SETMENUITEMCHECK, NppBigSwitch.cpp:3301-3306)
	// record here instead, and validateMenuItem: answers from it.
	NSMutableSet<NSNumber *> *_pluginMenuChecks;

	// Phase 65 — Notepad_plus.h:292 `PluginsAdminDlg _pluginsAdminDlg;`. The boot
	// creates it (its index read runs before the plugin scan, Notepad_plus.cpp:538)
	// and the Settings menu opens it; created on demand for a boot that never ran
	// (the suite's headless dispatchers).
	NppPluginsAdminDialog *_pluginsAdminDlg;

	// Phase 65 — Notepad_plus.cpp:538's `_pluginsAdminDlg.initFromJson()` answer,
	// which the reference hands to initMenu as enablePluginAdmin (:539 → the
	// "Plugins Admin..." row, PluginsManager.cpp:628-633) and to loadPlugins as
	// the two index pointers (:540 → the compatibility gate). The boot sets it;
	// false means no index loaded, which is the reference's own no-admin state.
	BOOL _pluginAdminEnabled;
}

// Notepad_plus.h:246-247 — the view pair behind the plugin host's handles.
- (NppViewManager *)viewManager
{
	return _viewManager;
}

- (instancetype)initWithWindow:(NSWindow *)window viewManager:(NppViewManager *)viewManager
{
	self = [super init];
	if (self)
	{
		_window = window;
		_viewManager = viewManager;
		_menuCache = [NSMutableDictionary dictionary];
		_pluginMenuChecks = [NSMutableSet set];	// Phase 64 — see the ivar

		// Phase 70 — Notepad_plus::init:520-524, the tray icon's first construction
		// site: the MinimizeToTray preference (Preferences > Misc, the sta_* combo)
		// makes the object exist, and nothing else. It is NOT added here —
		// isInTray() stays false until a hide shows it — but three readers test the
		// pointer rather than the flag (WM_CLOSE's REMOVE at NppBigSwitch.cpp:2950,
		// IDM_SYSTRAYPOPUP_CLOSE's at :4278, and the isInTray() test at :3106), so
		// building it only at the first hide would change what those three do.
		//
		// Through -_trayIconOrCreate, never a bare alloc: the reference's ctor takes the
		// callback message as an argument, so a tray object cannot exist without its
		// callback. Here the callback is two blocks the helper installs, and building the
		// object any other way produced an icon that answered no click at all — measured,
		// with MinimizeToTray=Minimize in config.xml: the yellow button hid the window and
		// put the item on the bar, and the item's left click did nothing.
		if (NppParameters::getInstance().getNppGUI()._isMinimizedToTray != sta_none)
			[self _trayIconOrCreate];
		_langMenuCompactAtLaunch = -1;	// the launch-time Language layout, unlatched
		gAccelMenuOwner = self;	// the free NppAcceleratorUpdate() seam's menus

		// Phase 25 — the Find dialog object (Notepad_plus's FindReplaceDlg
		// member): exists from startup, the window is created on the first
		// doDialog (StaticDialog::isCreated stays false until then — the
		// Find Next no-op guard, NppCommands.cpp:1608).
		_findDialog = [[NppFindDialog alloc] initWithViewManager:viewManager parentWindow:window];

		// Phase 43 — the dialog's WM_FRSAVE_INT/WM_FRSAVE_STR target
		// (NppBigSwitch.cpp:1668-1681): the reference's _hParent, i.e.
		// Notepad_plus, which is the dispatcher here.
		_findDialog.macroHost = self;

		// Phase 26 — the dialog's WM_REPLACEALL_INOPENEDDOC hop
		// (NppBigSwitch.cpp:482 → replaceInOpenedFiles).
		__weak NppCommandDispatcher *wselfDlg = self;
		_findDialog.openedDocsReplaceRunner = ^{
			[wselfDlg replaceInOpenedFiles];
		};

		// Phase 27 — the Mark tab's IDC_COPY_MARKED_TEXT hop (:2775):
		// SendMessage(_hParent, WM_COMMAND, IDM_SEARCH_MARKEDTOCLIP) — the
		// same command re-entry the Win32 parent window performs.
		_findDialog.markedToClipRunner = ^{
			[wselfDlg command:IDM_SEARCH_MARKEDTOCLIP];
		};

		// Phase 28 — the dialog's WM_FIND* hops (NppBigSwitch.cpp:500-530):
		// findAllIn's cmdid switch (FindReplaceDlg.cpp:4033-4042). The return
		// value is the reference's message result (findInOpenedFiles' handler
		// returns TRUE unconditionally; the others the flow's BOOL).
		// FILES_IN_PROJECTS (Phase 48) has no runner → NO.
		__weak NppCommandDispatcher *wselfHost = self;
		_findDialog.findAllInRunner = ^BOOL(InWhat op, BOOL limitToSelection) {
			switch (op)
			{
				case ALL_OPEN_DOCS:      [wselfDlg findInOpenedFiles]; return YES;
				case FILES_IN_DIR:       return [wselfDlg findInFiles] ? YES : NO;
				case CURRENT_DOC:        return [wselfDlg findInCurrentFile:YES] ? YES : NO;
				case CURR_DOC_SELECTION: return [wselfDlg findInCurrentFile:NO] ? YES : NO;
				// WM_FINDINPROJECTS (NppBigSwitch.cpp:505-508) — findInProjects,
				// whose result is the message's (Phase 48).
				case FILES_IN_PROJECTS:  return [wselfHost findInProjects] ? YES : NO;
			}
			return NO;
		};

		// Phase 28 — WM_REPLACEINFILES (NppBigSwitch.cpp:532 → replaceInFiles).
		_findDialog.replaceInFilesRunner = ^{
			[wselfDlg replaceInFiles];
		};

		// Phase 48 — WM_REPLACEINPROJECTS (NppBigSwitch.cpp:526-530 →
		// replaceInProjects; the message result is TRUE either way).
		_findDialog.replaceInProjectsRunner = ^{
			[wselfHost replaceInProjects];
		};

		// Phase 48 — enableProjectCheckmarks (FindReplaceDlg.cpp:4981-5005) asks
		// whether IDM_VIEW_PROJECT_PANEL_N is checked in the View menu; the
		// dispatcher's checkMenuItem/_toolBar.setCheck store answers it (the
		// GetMenuState(hMenu, id, MF_BYCOMMAND) probe).
		_findDialog.projectPanelCheckedHandler = ^BOOL(NSInteger panelCmd) {
			BOOL checked = NO;
			[wselfHost commandState:panelCmd enabled:NULL checked:&checked];
			return checked;
		};

		// Phase 22 — doClose turns monitoring off before closing
		// (NppIO.cpp:910-916); the view manager calls through this hook.
		__weak NppCommandDispatcher *wself = self;
		_viewManager.willCloseBufferHook = ^(Buffer *buf) {
			[wself monitoringStartOrStopAndUpdateUI:buf starting:NO];
		};

		// Phase 40 — notifyBufferActivated refreshes the view's
		// AutoCompletion language (Notepad_plus.cpp:7032/7037); the
		// dispatcher owns the pair, so the view manager calls through.
		_viewManager.autoCompletionLangHook = ^(LangType langType, int view) {
			[wself autoCompletionForMainView:(view == MAIN_VIEW)]->setLanguage(langType);
		};

		// Phase 41 — notifyBufferActivated reloads the open Function List panel
		// (Notepad_plus.cpp:7077-7081); the dispatcher owns the panel.
		_viewManager.funcListReloadHook = ^{
			[wself funcListReload];
		};

		// Phase 46 — the Document List item hooks: loadBufferIntoView closes
		// the clean untitled it replaced (Notepad_plus.cpp:4952-4954),
		// notifyBufferActivated follows the activation (:7067-7070), doClose
		// removes the closed entries (NppIO.cpp:920-947) and
		// docGotoAnotherEditView keeps the tab colour (Notepad_plus.cpp:
		// 5257-5261); the dispatcher owns the panel, so the view manager
		// calls through.
		_viewManager.docListCloseItemHook = ^(Buffer *buf, int view) {
			[wself docListCloseItem:buf view:view];
		};
		_viewManager.docListActivateItemHook = ^(Buffer *buf, int view) {
			[wself docListActivateItem:buf view:view];
		};
		_viewManager.docListSetColorHook = ^(Buffer *buf) {
			[wself docListUpdateColor:buf];
		};

		// Phase 50 — notifyBufferActivated brings the open, visible Document Map
		// back to the activated buffer (Notepad_plus.cpp:7072-7076), and
		// doSwitchView re-inits its wrap state for the new active view
		// (Notepad_plus.cpp:5062-5065); the dispatcher owns the panel, so the
		// view manager calls through.
		_viewManager.docMapReloadHook = ^{
			[wself docMapReloadOnBufferActivated];
		};
		_viewManager.docMapViewSwitchedHook = ^{
			[wself docMapViewSwitched];
		};
		_viewManager.docMapPaintedHook = ^{
			[wself docMapPainted];
		};

		// Phase 50 — Notepad_plus::checkDocState's
		// `if (_pAnsiCharPanel) _pAnsiCharPanel->switchEncoding();`
		// (Notepad_plus.cpp:2808-2809). checkDocState runs after almost every
		// command (NppCommands.cpp:396-428 & co.) and on every buffer change and
		// activation (Notepad_plus.cpp:6946/6983/7045), which is why the port
		// hangs it off the same post-command notification the toolbar's
		// enablement refresh uses: AnsiCharPanel::resetValues returns at once
		// when the code page did not change (asciiListView.cpp:35-37), so the
		// reference's chatty call is a cheap no-op here too.
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(ansiCharPanelSwitchEncoding)
			name:NppCommandDidDispatchNotification object:nil];

		// Phase 111 — a bridged plugin's NPPM_SETMENUITEMCHECK arrives on the
		// bridge's socket and is announced here; the tick lands on the bridge's
		// own menu row through the same check-state machinery native plugin
		// commands use, so one mechanism owns both kinds of tick.
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(bridgeCheckChanged:)
			name:@"NppPluginBridgeCheckChanged" object:nil];

		// Phase 111 QA seam: with NPP_QA_MENU_DUMP=Plugins, wait for the bridge
		// to load and then build the Plugins popup once — the rebuild dumps its
		// rows — so a harness measures the live menu model from outside without
		// having to aim a pointer at the owner-drawn menu bar.
		if (getenv("NPP_QA_MENU_DUMP") && strcmp(getenv("NPP_QA_MENU_DUMP"), "Plugins") == 0)
		{
			[NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) {
				BOOL any = NO;
				for (NSDictionary *p in [NppPluginBridge.shared providers])
					if ([p[@"alive"] boolValue] && [p[@"names"] count] > 0)
						any = YES;
				if (!any)
					return;
				[t invalidate];
				NSMenu *menu = [self _buildPluginsMenu];
				[self rebuildPluginsMenuRegion:menu];
			}];
		}

		// Phase 42 — Notepad_plus::process WM_SIZE (NppBigSwitch.cpp:838-842)
		// and WM_MOVE (:850-854): "Close AutoComplete and CallTip". The
		// NSWindow notifications are the AppKit sources of those two messages
		// (the reference's WM_SIZE fires on every client relayout, which is
		// exactly where its own comment sits).
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(closeAutoCompletionAndCallTip)
			name:NSWindowDidResizeNotification object:window];
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(closeAutoCompletionAndCallTip)
			name:NSWindowDidMoveNotification object:window];

		// Phase 50 — the same WM_SIZE's Document Map half (NppBigSwitch.cpp:
		// 832-836): doMove + reloadMap, after the docking manager has re-laid the
		// containers out. The reference's WM_MOVING twin (:858-865, doMove only)
		// needs no port — the view-zone overlay is a subview here, so it moves
		// with the window instead of being a popup that has to be chased.
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(docMapMainResized)
			name:NSWindowDidResizeNotification object:window];

		// Phase 72 — WM_CONTEXTMENU from an edit view (NppBigSwitch.cpp:2174-2215).
		// The inner content view posts the notification when it declines to hand
		// the click to Scintilla's own popup, which is exactly the Windows
		// propagation: the Scintilla window has SCI_USEPOPUP SC_POPUP_NEVER
		// (Notepad_plus.cpp:714-717), so the message reaches Notepad_plus — and
		// Notepad_plus::process is this class.
		[NSNotificationCenter.defaultCenter addObserver:self
			selector:@selector(editZoneContextMenuRequested:)
			name:NppEditorView.nppEditorContextMenuItemNotification object:nil];
	}
	return self;
}

// NppBigSwitch.cpp:838-842 / :850-854 — the reference cancels both popups on
// both views; Scintilla's own cancel is a no-op while nothing is up, so this
// stays cheap on every resize/redraw.
- (void)closeAutoCompletionAndCallTip
{
	for (int whichOne : {MAIN_VIEW, SUB_VIEW})
	{
		NppEditorView *v = [_viewManager editViewForView:whichOne];
		[v execute:SCI_AUTOCCANCEL];
		[v execute:SCI_CALLTIPCANCEL];
	}
}

- (void)dealloc
{
	// The monitoring threads die with the process on Windows; stop the
	// streams/timers explicitly so no callback can fire after teardown.
	for (auto &kv : _monitors)
		[kv.second stop];
	_monitors.clear();

	// Phase 42 — the WM_SIZE/WM_MOVE popup-cancel observers (see init).
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// All menu items target this; tag carries the Windows IDM_ id (Windows:
// WM_COMMAND with the menu id as LOWORD(wParam)).
- (void)nppInvoke:(NSMenuItem *)item
{
	// Phase 111 — the bridge's rows carry synthetic ids in the bridge range;
	// they route to the bridge's provider list, never to the command switch.
	NSInteger tag = item.tag;
	if (tag >= NPP_BRIDGE_CMD_BASE && tag < NPP_BRIDGE_CMD_BASE + 8 * 0x10000)
	{
		NSInteger slot = (tag - NPP_BRIDGE_CMD_BASE) / 0x10000;
		NSInteger idx = (tag - NPP_BRIDGE_CMD_BASE) % 0x10000;
		NSArray<NSDictionary *> *provs = [NppPluginBridge.shared providers];
		if (slot >= 0 && slot < (NSInteger)provs.count)
		{
			// The stub invokes by INDEX (some plugins leave every _cmdID at 0,
			// so an id-based lookup cannot tell their commands apart); the
			// synthetic id already carries the index.
			[NppPluginBridge.shared invokeProvider:slot command:idx];
		}
		return;
	}
	[self command:item.tag];
}

// Phase 25 — the Find dialog accessor (declared readonly in the header).
- (NppFindDialog *)findDialog
{
	return _findDialog;
}

// Phase 29 — the two new dialog accessors (declared readonly in the header).
- (nullable NppFindCharsInRangeDialog *)findCharsInRangeDialog
{
	return _findCharsInRangeDlg;
}

- (nullable NppFindInFinderDialog *)findInFinderDialog
{
	return _findInFinderDlg;
}

// Phase 30 — the Column Editor accessor (declared readonly in the header).
- (nullable NppColumnEditorDialog *)columnEditorDialog
{
	return _colEditorDlg;
}

// Phase 38 — the Style Configurator accessor (the reference's _configStyleDlg
// member object, Notepad_plus.h:363; created on the first command).
- (nullable NppStyleConfigDialog *)styleConfigDialog
{
	if (!_configStyleDlg)
	{
		_configStyleDlg = [[NppStyleConfigDialog alloc] init];
		_configStyleDlg.viewManager = _viewManager;
		_configStyleDlg.dispatcher = self;
	}
	return _configStyleDlg;
}

// The reference's isCreated() gates (see the header note): the objects are
// created on first use, so existence is asked off the windows they hold.
- (BOOL)preferenceDialogIsCreated
{
	return _prefDlg != nil && _prefDlg.isCreated;
}

- (BOOL)styleConfigDialogIsCreated
{
	return _configStyleDlg != nil && _configStyleDlg.window != nil;
}

- (nullable NppPreferenceDialog *)preferenceDialog
{
	// The reference's PreferenceDlg is a Notepad_plus member built at startup
	// (Notepad_plus.cpp:366 init(_hInst, hwnd)) and only its *window* is created
	// on the first doDialog; the port builds the object on the same first use.
	if (!_prefDlg)
	{
		_prefDlg = [[NppPreferenceDialog alloc] init];
		// The pages' ::SendMessage(::GetParent(_hParent), …) target: Windows
		// reaches Notepad_plus' window procedure from the child dialog, the port
		// reaches this dispatcher (see the Phase-52 seam in the header). The
		// reference's PreferenceDlg keeps _hParent for exactly this.
		_prefDlg.dispatcher = self;
	}
	return _prefDlg;
}

// ---- Phase 52: the main-window messages Preferences ▸ Margins/Border/Edge
// posts (the header's seam). Every method is the reference's NppBigSwitch case
// body, both views included.

// NppBigSwitch.cpp:4174-4194 — NPPM_INTERNAL_LINENUMBER /
// NPPM_INTERNAL_SYMBOLMARGIN, verbatim: hasMarginShown turns the message into a
// hide-or-show decision, so the message itself carries no state.
- (void)toggleMarginShown:(NppMarginNumber)whichMargin
{
	NppEditorView *mainEV = _viewManager.mainEditor;
	NppEditorView *subEV = _viewManager.subEditor;

	if ([mainEV hasMarginShown:whichMargin])
	{
		[mainEV showMargin:whichMargin shown:NO];
		[subEV showMargin:whichMargin shown:NO];
	}
	else
	{
		[mainEV showMargin:whichMargin shown:YES];
		[subEV showMargin:whichMargin shown:YES];
	}
}

// NppBigSwitch.cpp:4207-4222 — the five NPPM_INTERNAL_FOLDSYMBOL* messages.
- (void)setFoldSymbolStyle:(folderStyle)style
{
	[_viewManager.mainEditor setMakerStyle:style];
	[_viewManager.subEditor setMakerStyle:style];
}

// NppBigSwitch.cpp:3632-3669 — NPPM_INTERNAL_ENABLECHANGEHISTORY. The flag is
// derived from _svp by the per-view method (the handler's own computation); the
// handler's function-static stopActionUntilNextSession is a single state for the
// whole main window, so it lives here. Its three enableCommand(IDM_SEARCH_
// CHANGED_*/IDM_SEARCH_CLEAR_CHANGE_HISTORY, …, MENU) calls have no port
// counterpart to push: the port's menu is query-based, and validateMenuItem:
// answers those three from the very same two _svp flags.
- (void)applyChangeHistoryEnabled
{
	static bool stopActionUntilNextSession = false;

	const ScintillaViewParams& svp = nppSharedSvp();
	const BOOL changeHistoryOn = svp._isChangeHistoryMarginEnabled
	                          || svp._isChangeHistoryIndicatorEnabled;

	if (stopActionUntilNextSession)
		return;

	NppEditorView *mainEV = _viewManager.mainEditor;
	NppEditorView *subEV = _viewManager.subEditor;
	[mainEV applyChangeHistoryState];
	[subEV applyChangeHistoryState];

	if (!changeHistoryOn)
		stopActionUntilNextSession = true;
}

// NppBigSwitch.cpp:2020-2026 — NPPM_SETEDITORBORDEREDGE (lParam == 1).
- (void)setEditorBorderEdge:(BOOL)withBorderEdge
{
	[_viewManager.mainEditor setBorderEdge:withBorderEdge];
	[_viewManager.subEditor setBorderEdge:withBorderEdge];
}

// ---- Phase 54: the Editing 1 / Editing 2 page messages --------------------

// NppBigSwitch.cpp:2005-2011 — NPPM_SETSMOOTHFONT.
- (void)applySmoothFont
{
	const int param = nppSharedSvp()._doSmoothFont ? SC_EFF_QUALITY_LCD_OPTIMIZED
	                                               : SC_EFF_QUALITY_DEFAULT;
	[_viewManager.mainEditor execute:SCI_SETFONTQUALITY withW:(uptr_t)param];
	[_viewManager.subEditor execute:SCI_SETFONTQUALITY withW:(uptr_t)param];
}

// NppBigSwitch.cpp:2127-2133 — NPPM_INTERNAL_SETCARETBLINKRATE.
- (void)applyCaretBlinkRate
{
	const int blinkRate = NppParameters::getInstance().getNppGUI()._caretBlinkRate;
	[_viewManager.mainEditor execute:SCI_SETCARETPERIOD withW:(uptr_t)blinkRate];
	[_viewManager.subEditor execute:SCI_SETCARETPERIOD withW:(uptr_t)blinkRate];
}

// NppBigSwitch.cpp:1977-2003 — NPPM_INTERNAL_SETCARETWIDTH.
- (void)applyCaretWidth
{
	const int caretWidth = NppParameters::getInstance().getNppGUI()._caretWidth;
	[_viewManager.mainEditor applyCaretWidthStyle:caretWidth];
	[_viewManager.subEditor applyCaretWidthStyle:caretWidth];
}

// NppBigSwitch.cpp:2013-2018 — NPPM_INTERNAL_CARETLINEFRAME.
- (void)applyCaretLineFrameWidth:(NSInteger)width
{
	[_viewManager.mainEditor execute:SCI_SETCARETLINEFRAME withW:(uptr_t)width];
	[_viewManager.subEditor execute:SCI_SETCARETLINEFRAME withW:(uptr_t)width];
}

// NppBigSwitch.cpp:4151-4172 — NPPM_INTERNAL_HILITECURRENTLINE, verbatim: the
// element colour (or reset) + the frame width, which the handler derives from
// the mode itself (frame width only in FRAME mode).
- (void)applyHiliteCurrentLine
{
	const ScintillaViewParams& svp = nppSharedSvp();

	// NppParameters::getCurLineHilitingColour (Parameters.cpp:2082-2088).
	COLORREF bgColour = static_cast<COLORREF>(-1);
	const NppStyle* pStyle = nppGlobalStylerArray().findByName("Current line background colour");
	if (pStyle)
		bgColour = pStyle->_bgColor;

	const sptr_t frameWidth = (svp._currentLineHiliteMode == LINEHILITE_FRAME)
	                        ? svp._currentLineFrameWidth : 0;

	for (NppEditorView *ev : { _viewManager.mainEditor, _viewManager.subEditor })
	{
		if (svp._currentLineHiliteMode != LINEHILITE_NONE)
			[ev setElementColour:SC_ELEMENT_CARET_LINE_BACK color:bgColour];
		else
			[ev execute:SCI_RESETELEMENTCOLOUR withW:SC_ELEMENT_CARET_LINE_BACK];

		[ev execute:SCI_SETCARETLINEFRAME withW:(uptr_t)frameWidth];
	}
}

// NppBigSwitch.cpp:2028-2040 — NPPM_INTERNAL_VIRTUALSPACE.
- (void)applyVirtualSpace
{
	int virtualSpaceOptions = SCVS_RECTANGULARSELECTION;
	if (nppSharedSvp()._virtualSpace)
		virtualSpaceOptions |= SCVS_USERACCESSIBLE | SCVS_NOWRAPLINESTART;

	[_viewManager.mainEditor execute:SCI_SETVIRTUALSPACEOPTIONS withW:(uptr_t)virtualSpaceOptions];
	[_viewManager.subEditor execute:SCI_SETVIRTUALSPACEOPTIONS withW:(uptr_t)virtualSpaceOptions];
}

// NppBigSwitch.cpp:2042-2048 — NPPM_INTERNAL_SCROLLBEYONDLASTLINE.
- (void)applyScrollBeyondLastLine
{
	const bool endAtLastLine = !nppSharedSvp()._scrollBeyondLastLine;
	[_viewManager.mainEditor execute:SCI_SETENDATLASTLINE withW:endAtLastLine ? 1 : 0];
	[_viewManager.subEditor execute:SCI_SETENDATLASTLINE withW:endAtLastLine ? 1 : 0];
}

// NppBigSwitch.cpp:2744-2761 — NPPM_INTERNAL_LINECUTCOPYWITHOUTSELECTION. The
// Windows handler's enableCommand(IDM_EDIT_CUT/COPY, …, MENU | TOOLBAR) has no
// push counterpart here: validateMenuItem:/commandState: answer both from
// svp._lineCopyCutWithoutSelection live (the single enablement source). The
// toolbar cells are the one cached half, refreshed by the same notification
// the command tail posts.
- (void)applyLineCopyCutWithoutSelection
{
	[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
	                                                    object:self];
}

// NppBigSwitch.cpp:2763-2769 — NPPM_INTERNAL_DISABLESELECTEDTEXTDRAGDROP.
- (void)applyDisableSelectedTextDragDrop
{
	const BOOL enabled = nppSharedSvp()._disableSelectedTextDragDrop ? 0 : 1;
	[_viewManager.mainEditor execute:SCI_SETDRAGDROPENABLED withW:(uptr_t)enabled];
	[_viewManager.subEditor execute:SCI_SETDRAGDROPENABLED withW:(uptr_t)enabled];
}

// NppBigSwitch.cpp:2050-2083 — NPPM_INTERNAL_CHANGESELECTTEXTFORGROUND. The
// styler lookup reads the same global table (the reference's
// getMiscStylerArray IS _widgetStyleArray, Parameters.h:1537).
- (void)applySelectedTextForeground
{
	COLORREF selectColorFore = black;
	const NppStyle* pStyle = nppGlobalStylerArray().findByName("Selected text colour");
	if (pStyle)
		selectColorFore = pStyle->_fgColor;

	for (NppEditorView *ev : { _viewManager.mainEditor, _viewManager.subEditor })
	{
		if (nppSharedSvp()._selectedTextForegroundSingleColor)
		{
			[ev setElementColour:SC_ELEMENT_SELECTION_TEXT color:selectColorFore];
			[ev setElementColour:SC_ELEMENT_SELECTION_INACTIVE_TEXT color:selectColorFore];
			[ev setElementColour:SC_ELEMENT_SELECTION_ADDITIONAL_TEXT color:selectColorFore];
		}
		else
		{
			[ev execute:SCI_RESETELEMENTCOLOUR withW:SC_ELEMENT_SELECTION_TEXT];
			[ev execute:SCI_RESETELEMENTCOLOUR withW:SC_ELEMENT_SELECTION_INACTIVE_TEXT];
			[ev execute:SCI_RESETELEMENTCOLOUR withW:SC_ELEMENT_SELECTION_ADDITIONAL_TEXT];
		}
	}

	// :2078-2081 — syncWithSelFgSingleColorCtrl while the Style Configurator
	// exists (WordStyleDlg.cpp:1184-1196): the port's _configStyleDlg member
	// is only assigned by the doDialog command, so non-nil is the reference's
	// isCreated().
	if (_configStyleDlg)
		[_configStyleDlg syncWithSelFgSingleColorCtrl];
}

// NppBigSwitch.cpp:4196-4205 — NPPM_INTERNAL_LWDEF/LWALIGN/LWINDENT (the
// per-view setWrapMode, ScintillaEditView.h:412-416).
- (void)applyLineWrapMethod
{
	const lineWrapMethod method = nppSharedSvp()._lineWrapMethod;
	[_viewManager.mainEditor setWrapMode:method];
	[_viewManager.subEditor setWrapMode:method];
}

// NppBigSwitch.cpp:2119-2125 — NPPM_INTERNAL_SETMULTISELECTION.
- (void)applyMultiSelection
{
	const BOOL on = nppSharedSvp()._multiSelection ? 1 : 0;
	[_viewManager.mainEditor execute:SCI_SETMULTIPLESELECTION withW:(uptr_t)on];
	[_viewManager.subEditor execute:SCI_SETMULTIPLESELECTION withW:(uptr_t)on];
}

// NppBigSwitch.cpp:3611-3616 — NPPM_INTERNAL_CRLFFORMCHANGED.
- (void)applyCrlfFormChanged
{
	[_viewManager.mainEditor setCRLF:-1];
	[_viewManager.subEditor setCRLF:-1];
}

// NppBigSwitch.cpp:3618-3629 — NPPM_INTERNAL_NPCFORMCHANGED.
- (void)applyNpcFormChanged
{
	[_viewManager.mainEditor setNpcAndCcUniEOL:-1];
	[_viewManager.subEditor setNpcAndCcUniEOL:-1];

	if (nppSharedSvp()._npcShow)
		[_findDialog updateFinderScintillaForNpc:YES];
}

// NppBigSwitch.cpp:2097-2117 — NPPM_INTERNAL_SETNPC.
- (void)applySetNpcFromIncludeCcCtrl:(BOOL)fromIncludeCcUniEolCtrl
{
	const ScintillaViewParams& svp = nppSharedSvp();
	if (fromIncludeCcUniEolCtrl || svp._npcIncludeCcUniEol)
	{
		const BOOL isShown = svp._ccUniEolShow ? YES : NO;
		[_viewManager.mainEditor showCcUniEol:isShown];
		[_viewManager.subEditor showCcUniEol:isShown];
	}

	if (!fromIncludeCcUniEolCtrl)
	{
		const BOOL isShown = svp._npcShow ? YES : NO;
		[_viewManager.mainEditor showNpc:isShown];
		[_viewManager.subEditor showNpc:isShown];
		[_findDialog updateFinderScintillaForNpc:NO];
	}
}

// NppBigSwitch.cpp:3687-3709 — NPPM_INTERNAL_CRLFLAUNCHSTYLECONF /
// NPPM_INTERNAL_NPCLAUNCHSTYLECONF: command(IDM_LANGSTYLE_CONFIG_DLG) then
// goToSection on the (now created) dialog.
- (void)openStyleConfigSection:(const wchar_t *)sectionNames
{
	[self command:IDM_LANGSTYLE_CONFIG_DLG];
	[[self styleConfigDialog] goToSection:sectionNames];
}

// ScintillaEditView.cpp:844 (WM_RBUTTONDOWN) — see the header note: the
// Windows read is live, the port's push.
- (void)applyRightClickKeepsSelection
{
	const BOOL keep = nppSharedSvp()._rightClickKeepsSelection ? YES : NO;
	_viewManager.mainEditor.rightClickKeepsSelection = keep;
	_viewManager.subEditor.rightClickKeepsSelection = keep;
}

// ScintillaEditView.cpp:684 (WM_CHAR) — see the header note.
- (void)applyNpcNoInputC0
{
	const BOOL block = nppSharedSvp()._npcNoInputC0 ? YES : NO;
	_viewManager.mainEditor.noInputC0 = block;
	_viewManager.subEditor.noInputC0 = block;
}

// NppBigSwitch.cpp:3891-3949 — NPPM_INTERNAL_EDGEMULTISETSIZE.
- (void)applyEdgeMultiSetSize
{
	[_viewManager.mainEditor applyEdgeMultiSetSize];
	[_viewManager.subEditor applyEdgeMultiSetSize];
}

// NppBigSwitch.cpp:4075-4092 — NPPM_INTERNAL_UPDATETEXTZONEPADDING.
- (void)updateTextZonePadding
{
	// Phase 104 — the handler's distraction-free branch (NppBigSwitch.cpp:
	// 4078-4085), reachable at last: while Distraction Free is on, the
	// ACTIVE view's margins are the computed padding, not the SVP's, and
	// the reference touches no other view here (:4086-4091's both-views
	// branch is the else).
	if (_beforeSpecialView._isDistractionFree)
	{
		NppEditorView *ev = [_viewManager editView];
		const int paddingLen = NppParameters::getInstance().getSVP()
		                           .getDistractionFreePadding((int)ev.bounds.size.width);
		[ev execute:SCI_SETMARGINLEFT withW:0 withL:paddingLen];
		[ev execute:SCI_SETMARGINRIGHT withW:0 withL:paddingLen];
		return;
	}
	[_viewManager.mainEditor updateTextZonePadding];
	[_viewManager.subEditor updateTextZonePadding];
}

// preferenceDlg.cpp:3162 (the border-width slider) — ::SendMessage(
// ::GetParent(_hParent), WM_SIZE, 0, 0), whose document-area half is the
// DocTabView::reSizeTo inset.
- (void)relayoutDocumentArea
{
	[_viewManager relayoutPanes];
}

// ---------------------------------------------------------------------------
// Phase 58 — the clickable-link seams (NppBigSwitch.cpp)
// ---------------------------------------------------------------------------

// NppBigSwitch.cpp:4045-4071 — NPPM_INTERNAL_UPDATECLICKABLELINKS, verbatim.
// The Cloud page's Enable checkbox posts 1 (clear everything — the buffers
// keep their scans until the next scan pass) or 0 (re-scan both views with
// the allowClickableLink guards). The reference's view-pointer form (the
// ScintillaEditView WM_KEYUP + GoToLineDlg sites) is served on the port by
// the SCN_PAINTED bridge's linkTriggered flag instead of a window message.
- (void)updateClickableLinks:(NSInteger)wParam
{
	if (wParam == 1)
	{
		[_viewManager removeAllHotSpot];
		return;
	}

	const int urlAction = static_cast<int>(NppParameters::getInstance().getNppGUI()._styleURL);
	if (urlAction != urlDisable)
	{
		if (_viewManager.editView.getCurrentBuffer->allowClickableLink())
			[_viewManager addHotSpot:nil]; // nil = the active view (reference default argument)

		Buffer *nonActiveBuf = [_viewManager.nonEditView getCurrentBuffer];
		if (nonActiveBuf && nonActiveBuf->allowClickableLink())
			[_viewManager addHotSpot:_viewManager.nonEditView];
	}
}

// NppBigSwitch.cpp:3671-3677 — NPPM_INTERNAL_CLEANBRACEMATCH, verbatim.
- (void)cleanBraceMatch
{
	[_viewManager.mainEditor execute:SCI_SETHIGHLIGHTGUIDE withW:0];
	[_viewManager.subEditor execute:SCI_SETHIGHLIGHTGUIDE withW:0];
	[_viewManager.mainEditor execute:SCI_BRACEBADLIGHT withW:(uptr_t)-1];
	[_viewManager.subEditor execute:SCI_BRACEBADLIGHT withW:(uptr_t)-1];
}

// NppBigSwitch.cpp:3680-3684 — NPPM_INTERNAL_CLEANSMARTHILITING, verbatim.
- (void)cleanSmartHiliting
{
	[_viewManager.mainEditor clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_SMART];
	[_viewManager.subEditor clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_SMART];
}

// NppBigSwitch.cpp:4103-4121 — NPPM_INTERNAL_DOCMODIFIEDBYREPLACEALL: the
// replace-all ran on the active buffer, its text changed under the caret —
// re-scan the links. Then the tail's NPPN_GLOBALMODIFIED, whose hwndFrom is the
// message's wParam — i.e. the BUFFER that changed, not a window. That is the
// reference's own spelling (a plugin reading hwndFrom here gets a BufferID), so
// the port passes it through unchanged.
- (void)docModifiedByReplaceAllForBuffer:(Buffer *)buf
{
	Buffer *currentBuf = [_viewManager.editView getCurrentBuffer];
	if (buf == currentBuf)
	{
		const int urlAction = static_cast<int>(NppParameters::getInstance().getNppGUI()._styleURL);
		if (urlAction != urlDisable && currentBuf->allowClickableLink())
			[_viewManager addHotSpot:nil];
	}

	NppPluginsNotifyFrom(NPPN_GLOBALMODIFIED, buf, 0);
}

// ---------------------------------------------------------------------------
// Phase 38 — the Style Configurator's refresh messages + the theme importer
// ---------------------------------------------------------------------------

// Notepad_plus::addNppComponents (Notepad_plus.cpp:2962-2996) + the
// IDM_SETTING_IMPORTSTYLETHEMES handler (NppCommands.cpp:3454-3477): pick the
// .xml style themes, copy them into the themes dir, register the new names
// with ThemeSwitcher and append the entry to an open Style Configurator.
// Tier-2: the reference copies into nppPath/themes (the install dir, writable
// on Windows); the macOS install dir is the read-only app bundle, so the
// copies land in the settings dir's themes/ — exactly where the boot scan
// looks first and where writeStyles redirects bundled-theme edits. The
// Windows dialog's "Notepad++ style theme (*.xml)" filter label becomes the
// panel's message (NSOpenPanel has no filter combo).
- (void)importStyleThemes
{
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	panel.message = @"Textoryx style theme";
	panel.prompt = @"Open";
	panel.allowsMultipleSelection = YES;
	panel.canChooseFiles = YES;
	panel.canChooseDirectories = NO;
	// The reference's ".xml" filter (setExtFilter) -> UTType, the same
	// pattern as the session-file filter (Phase 24, :11402).
	UTType *xmlType = [UTType typeWithFilenameExtension:@"xml"];
	if (xmlType)
		panel.allowedContentTypes = @[ xmlType ];
	panel.allowsOtherFileTypes = NO;
	if ([panel runModal] != NSModalResponseOK)
		return;

	std::wstring destDirName = nppAppDefaults()._userPath;
	pathAppend(destDirName, L"themes/");
	if (!nppDoesDirectoryExist(destDirName.c_str()))
		static_cast<void>(::mkdir(wstring2string(destDirName).c_str(), 0755));

	std::vector<std::wstring> copiedFiles;
	for (NSURL *url in panel.URLs)
	{
		NSString *srcPath = url.path;
		if (!srcPath || ![NSFileManager.defaultManager fileExistsAtPath:srcPath])
			continue;

		const std::wstring src = string2wstring(srcPath.UTF8String);
		std::wstring destName = destDirName;
		pathAppend(destName, nppPathFindFileName(src));
		if (src == destName)
			continue;                       // ::CopyFile onto itself fails

		NSString *dstPath = [NSString stringWithUTF8String:wstring2string(destName).c_str()];
		NSError *err = nil;
		[NSFileManager.defaultManager removeItemAtPath:dstPath error:NULL];   // bFailIfExists = FALSE
		if (![NSFileManager.defaultManager copyItemAtPath:srcPath toPath:dstPath error:&err])
			continue;
		copiedFiles.push_back(destName);
	}

	NppParameters& nppParams = NppParameters::getInstance();
	ThemeSwitcher& themeSwitcher = nppParams.getThemeSwitcher();
	for (const std::wstring& copiedFile : copiedFiles)
	{
		const std::wstring themeName(ThemeSwitcher::getThemeFromXmlFileName(copiedFile.c_str()));
		if (!themeSwitcher.themeNameExists(themeName.c_str()))
		{
			themeSwitcher.addThemeFromXml(copiedFile);
			if (_configStyleDlg)            // _configStyleDlg.isCreated()
				[_configStyleDlg addLastThemeEntry];
		}
	}
}

// WM_UPDATESCINTILLAS (NppBigSwitch.cpp:2592-2620) — the styler tables just
// changed: re-lex both views (defineDocType), re-apply the global styles,
// re-paint the tab bars from the theme and restyle the Search results panel.
// Tier-2 deltas: the clickable-link hotspot pass rides the link chapter, and
// updateFinderScintilla's _findersOfFinder loop covers the single panel the
// port models; drawDocumentMapColoursFromStylerArray (Notepad_plus.cpp:6780)
// and the autocomplete/docking-panel recolouring + the doChangePanel dark-mode
// branch are the Tier-3 dark-mode chapter.
- (void)updateScintillasThemeChange:(BOOL)themeChanged
{
	for (int whichOne = MAIN_VIEW; whichOne <= SUB_VIEW; ++whichOne)
	{
		NppEditorView *ev = [_viewManager editViewForView:whichOne];
		if (!ev)
			continue;
		Buffer *buf = [ev getCurrentBuffer];
		[ev defineDocType:buf ? buf->getLangType() : L_TEXT];
		[ev performGlobalStyles];
	}

	// NppBigSwitch.cpp:2603-2611 — the styler reset re-draws the default
	// foreground, so the links' indicator value (SC_INDICFLAG_VALUEFORE reads
	// it at draw time) and the hot-spots themselves are refreshed right after
	// the global styles, before the finder and the tab colours.
	{
		const int urlAction = static_cast<int>(NppParameters::getInstance().getNppGUI()._styleURL);
		if (urlAction != urlDisable)
		{
			for (int whichOne = MAIN_VIEW; whichOne <= SUB_VIEW; ++whichOne)
			{
				NppEditorView *ev = [_viewManager editViewForView:whichOne];
				Buffer *buf = ev ? [ev getCurrentBuffer] : nil;
				if (buf && buf->allowClickableLink())
					[_viewManager addHotSpot:ev];
			}
		}
	}

	// drawTabbarColoursFromStylerArray (:2617) — the live theme's tab colours.
	[NppTabBarView drawTabbarColoursFromStylerArray];

	// drawDocumentMapColoursFromStylerArray (:2619) — the new theme's "Document
	// map" style, immediately after the tab colours. The class colours change
	// even when no map exists; the map's own re-lex is the last hop of this
	// handler (:2695-2696, below).
	[self drawDocumentMapColoursFromStylerArray];

	// NppBigSwitch.cpp:2621-2627 — refresh the live "Default Style" colors
	// (UserLangContainer::startAtTheme seeds the UDL styler popup from them,
	// Phase 39), then the autocomplete recolour pair :2626-2631 —
	// drawAutocompleteColoursFromTheme + AutoCompletion::drawAutocomplete on
	// both views (Phase 40; the Tier-3 dark chapter rides the Phase-55 seam).
	{
		const NppStyle *pStyle = NppParameters::getInstance().getGlobalStylers().findByID(STYLE_DEFAULT);
		if (pStyle)
		{
			NppParameters::getInstance().setCurrentDefaultFgColor(pStyle->_fgColor);
			NppParameters::getInstance().setCurrentDefaultBgColor(pStyle->_bgColor);
		}
	}
	[self drawAutocompleteColoursFromTheme];

	// _findReplaceDlg.updateFinderScintilla() + redraw() (:2613-2615).
	NppSearchResultWindow *finder = _findDialog.finderPanel;
	[finder setFinderStyle];

	// NppBigSwitch.cpp:2695-2696 — `if (_pDocMap) _pDocMap->setSyntaxHiliting();`
	// OUTSIDE the doChangePanel block: every WM_UPDATESCINTILLAS re-lexes the
	// map, and with no isClosed/isVisible guard a hidden map follows too.
	[self docMapSyntaxRefresh];

	// NppBigSwitch.cpp:2633-2690 — the doChangePanel block, which the reference
	// runs BEFORE the doc-map hop above; the port keeps the map re-lex first
	// because the panel pass can re-enter the tree views. Only a theme change
	// (TRUE) takes it — a plain WM_UPDATESCINTILLAS leaves the panels alone.
	if (themeChanged)
		[self applyThemeDefaultColoursToPanels];

	// NppBigSwitch.cpp:2698-2703 — "Notify plugins of update to styles xml", the
	// last act of WM_UPDATESCINTILLAS: NPPN_WORDSTYLESUPDATED, idFrom the ACTIVE
	// view's current buffer.
	NppPluginsNotify(NPPN_WORDSTYLESUPDATED,
	                 reinterpret_cast<uintptr_t>([_viewManager.editView getCurrentBufferID]));
}

// Notepad_plus.cpp:2871-2944 setupColorSampleBitmapsOnMainMenuItems — the
// colour samples carried by the Mark-style and tab-colour menu items
// (WM_UPDATEMAINMENUBITMAPS, and the boot call at Notepad_plus.cpp:549).
// Tier-2: ::SetMenuItemBitmaps(MF_BYCOMMAND) addresses the flat Win32 menu;
// the port resolves the command ids across the menu tree, which is what the
// reference means (its items all live in submenus). The _menuItemClrBitmaps
// HBITMAP cache is dropped — NSImage creation is cheap and the items own the
// images (the checked/unchecked bitmap pair has no Cocoa analogue).
- (void)setupColorSampleBitmapsOnMainMenuItems
{
	struct BitmapOnStyleMenuItemInfo {
		NSInteger firstOfThisColorMenuId;
		int styleIndic;
		std::vector<NSInteger> sameColorMenuIds;
	};

	static const BitmapOnStyleMenuItemInfo bitmapOnStyleMenuItemsInfo[] = {
		{ IDM_SEARCH_GONEXTMARKER5, SCE_UNIVERSAL_FOUND_STYLE_EXT5, { IDM_SEARCH_MARKALLEXT5, IDM_SEARCH_MARKONEEXT5, IDM_SEARCH_UNMARKALLEXT5, IDM_SEARCH_GOPREVMARKER5, IDM_SEARCH_STYLE5TOCLIP } },
		{ IDM_SEARCH_GONEXTMARKER4, SCE_UNIVERSAL_FOUND_STYLE_EXT4, { IDM_SEARCH_MARKALLEXT4, IDM_SEARCH_MARKONEEXT4, IDM_SEARCH_UNMARKALLEXT4, IDM_SEARCH_GOPREVMARKER4, IDM_SEARCH_STYLE4TOCLIP } },
		{ IDM_SEARCH_GONEXTMARKER3, SCE_UNIVERSAL_FOUND_STYLE_EXT3, { IDM_SEARCH_MARKALLEXT3, IDM_SEARCH_MARKONEEXT3, IDM_SEARCH_UNMARKALLEXT3, IDM_SEARCH_GOPREVMARKER3, IDM_SEARCH_STYLE3TOCLIP } },
		{ IDM_SEARCH_GONEXTMARKER2, SCE_UNIVERSAL_FOUND_STYLE_EXT2, { IDM_SEARCH_MARKALLEXT2, IDM_SEARCH_MARKONEEXT2, IDM_SEARCH_UNMARKALLEXT2, IDM_SEARCH_GOPREVMARKER2, IDM_SEARCH_STYLE2TOCLIP } },
		{ IDM_SEARCH_GONEXTMARKER1, SCE_UNIVERSAL_FOUND_STYLE_EXT1, { IDM_SEARCH_MARKALLEXT1, IDM_SEARCH_MARKONEEXT1, IDM_SEARCH_UNMARKALLEXT1, IDM_SEARCH_GOPREVMARKER1, IDM_SEARCH_STYLE1TOCLIP } },
		{ IDM_SEARCH_GONEXTMARKER_DEF, SCE_UNIVERSAL_FOUND_STYLE, { IDM_SEARCH_GOPREVMARKER_DEF, IDM_SEARCH_MARKEDTOCLIP } }
	};

	NppParameters& nppParam = NppParameters::getInstance();
	NppStyleArray& styleArray = nppParam.getMiscStylerArray();

	for (size_t j = 0; j < sizeof(bitmapOnStyleMenuItemsInfo) / sizeof(bitmapOnStyleMenuItemsInfo[0]); ++j)
	{
		const NppStyle *pStyle = styleArray.findByID(bitmapOnStyleMenuItemsInfo[j].styleIndic);
		if (pStyle == nullptr)
			continue;

		// The reference gives the "first" item the checked + unchecked
		// bitmaps and the related ones only the checked bitmap; a Cocoa menu
		// item has one image, so all of them get the same swatch.
		std::vector<NSInteger> ids = bitmapOnStyleMenuItemsInfo[j].sameColorMenuIds;
		ids.push_back(bitmapOnStyleMenuItemsInfo[j].firstOfThisColorMenuId);
		for (NSInteger menuId : ids)
			[self _setSwatchImageForColour:pStyle->_bgColor onMenuItemWithTag:menuId];
	}

	// "Adds tab color icons" (:2934-2943) — the saturated variant, exactly
	// like the tab popups' feed (NppNotification.cpp:1167).
	for (int i = 0; i < TAB_COLORS_COUNT; ++i)
	{
		const COLORREF color = nppParam.getIndividualTabColor(i,
			NppDarkMode::isEnabled(), true);
		[self _setSwatchImageForColour:color onMenuItemWithTag:IDM_VIEW_TAB_COLOUR_1 + i];
	}
}

// generateSolidColourMenuItemIcon + ::SetMenuItemBitmaps for one command id
// (see -_solidColourSwatch: for the Tier-3 square stand-in).
- (void)_setSwatchImageForColour:(COLORREF)colour onMenuItemWithTag:(NSInteger)tag
{
	NSImage *bitmap = [self _solidColourSwatch:[NSColor colorWithSRGBRed:GetRValue(colour) / 255.0
							     green:GetGValue(colour) / 255.0
							      blue:GetBValue(colour) / 255.0
							     alpha:1]];
	for (NSUInteger index = NppMenuIndexFile; index <= NppMenuIndexHelp; ++index)
		[self _applyImage:bitmap toItemsWithTag:tag inMenu:[self menuForIndex:index]];
}

// The port's MF_BYCOMMAND walk: menu items are tagged with their command id
// (_addItemTo:title:cmdID:), and the target items live in submenus.
- (void)_applyImage:(NSImage *)image toItemsWithTag:(NSInteger)tag inMenu:(nullable NSMenu *)menu
{
	if (!menu)
		return;
	for (NSMenuItem *item in menu.itemArray)
	{
		if (item.tag == tag)
			item.image = image;
		[self _applyImage:image toItemsWithTag:tag inMenu:item.submenu];
	}
}

// ---------------------------------------------------------------------------
// Phase 31 — the digest-dialog member accessors (lazy member creation; the
// reference's member objects exist from startup but create their window on
// the first doDialog — same observable lifetime).
// ---------------------------------------------------------------------------

// The Generate/Generate-from-files command -> hashType (md5Dlgs.h:24).
static NppHashType NppHashTypeForCommand(NSInteger cmdID)
{
	switch (cmdID)
	{
		case IDM_TOOL_MD5_GENERATE:
		case IDM_TOOL_MD5_GENERATEFROMFILE:
			return NppHashMD5;
		case IDM_TOOL_SHA1_GENERATE:
		case IDM_TOOL_SHA1_GENERATEFROMFILE:
			return NppHashSHA1;
		case IDM_TOOL_SHA256_GENERATE:
		case IDM_TOOL_SHA256_GENERATEFROMFILE:
			return NppHashSHA256;
		default:
			return NppHashSHA512;
	}
}

- (NppHashFromTextDialog *)hashFromTextDialog:(NSInteger)cmdID
{
	switch (NppHashTypeForCommand(cmdID))
	{
		case NppHashMD5:
			if (!_md5FromTextDlg)
				_md5FromTextDlg = [[NppHashFromTextDialog alloc] init];
			return _md5FromTextDlg;
		case NppHashSHA1:
			if (!_sha1FromTextDlg)
				_sha1FromTextDlg = [[NppHashFromTextDialog alloc] init];
			return _sha1FromTextDlg;
		case NppHashSHA256:
			if (!_sha2FromTextDlg)
				_sha2FromTextDlg = [[NppHashFromTextDialog alloc] init];
			return _sha2FromTextDlg;
		default:
			if (!_sha512FromTextDlg)
				_sha512FromTextDlg = [[NppHashFromTextDialog alloc] init];
			return _sha512FromTextDlg;
	}
}

- (NppHashFromFilesDialog *)hashFromFilesDialog:(NSInteger)cmdID
{
	switch (NppHashTypeForCommand(cmdID))
	{
		case NppHashMD5:
			if (!_md5FromFilesDlg)
				_md5FromFilesDlg = [[NppHashFromFilesDialog alloc] init];
			return _md5FromFilesDlg;
		case NppHashSHA1:
			if (!_sha1FromFilesDlg)
				_sha1FromFilesDlg = [[NppHashFromFilesDialog alloc] init];
			return _sha1FromFilesDlg;
		case NppHashSHA256:
			if (!_sha2FromFilesDlg)
				_sha2FromFilesDlg = [[NppHashFromFilesDialog alloc] init];
			return _sha2FromFilesDlg;
		default:
			if (!_sha512FromFilesDlg)
				_sha512FromFilesDlg = [[NppHashFromFilesDialog alloc] init];
			return _sha512FromFilesDlg;
	}
}

- (nullable NppDebugInfoDialog *)debugInfoDialog
{
	return _debugInfoDlg;
}

- (nullable NppCmdLineArgsDialog *)cmdLineArgsDialog
{
	return _cmdLineArgsDlg;
}

// Phase 32 — the GoToLineDlg accessor (declared readonly in the header).
- (nullable NppGoToLineDialog *)goToLineDialog
{
	return _goToLineDlg;
}

// Phase 60 — the RunDlg accessor (declared readonly in the header).
- (nullable NppRunDialog *)runDialog
{
	return _runDlg;
}

// ---------------------------------------------------------------------------
// Toolbar-side queries (NppToolbarView): the TOOLBAR branch of enableCommand
// + TB_CHECKBUTTON, and the GetMenuString tooltip lookup.
// ---------------------------------------------------------------------------
- (void)commandState:(NSInteger)cmdID enabled:(BOOL *)enabled checked:(BOOL *)checked
{
	// The validateMenuItem: switch is the single enablement+check source
	// (dynamicCheckMenuAndTB/checkDocState/... port); probe it with an
	// ephemeral item exactly like AppKit does when a menu opens.
	NSMenuItem *probe = [[NSMenuItem alloc] initWithTitle:@""
	                                               action:@selector(nppInvoke:)
	                                        keyEquivalent:@""];
	probe.target = self;
	probe.tag = cmdID;
	probe.state = NSControlStateValueOff;
	const BOOL en = [self validateMenuItem:probe] == YES;
	if (enabled)
		*enabled = en;
	if (checked)
		*checked = probe.state == NSControlStateValueOn;
}

// GetMenuString(m, cmd, MF_BYCOMMAND) over the full menu tree (the 13
// top-level menus, submenu-deep) — first match wins like Windows' search.
static NSString *NppMenuStringForCmd(NSMenu *menu, NSInteger cmd)
{
	for (NSMenuItem *item in menu.itemArray)
	{
		if (item.tag == cmd && item.action != nil)
			return item.title;
		if (item.submenu)
		{
			NSString *t = NppMenuStringForCmd(item.submenu, cmd);
			if (t)
				return t;
		}
	}
	return nil;
}

- (NSString *)commandTooltip:(NSInteger)cmdID
{
	for (NSUInteger i = 0; i <= NppMenuIndexHelp; ++i)
	{
		NSString *t = NppMenuStringForCmd([self menuForIndex:i], cmdID);
		if (t)
			return t;
	}
	return nil;
}

// getNameStrFromCmd (shortcut.cpp:455-514), the GetMenuString branch: the
// reference reads the main menu's item text for the id and cuts it at the '\t'
// that precedes the accelerator, dropping the '&' quick keys. The port's menu
// titles are built from the same English strings with neither marker (see
// _buildLanguageMenu / _buildEncodingMenu), so the stored title *is* the
// stripped string and the same first-match-by-id search applies.
- (NSString *)nameStrForCommand:(NSInteger)cmdID
{
	return [self commandTooltip:cmdID];
}

// NppParameters::langTypeToCommandID (Parameters.cpp:8555-8812) — the public
// door to the Phase-13 table this file keeps.
- (NSInteger)commandIdForLangType:(LangType)langType
{
	return nppLangTypeToCommandID(langType);
}

// ---------------------------------------------------------------------------
// Phase 56 — the Default Directory / Recent Files History / Language /
// Indentation / Highlighting pages' main-window messages (NppBigSwitch.cpp).
// ---------------------------------------------------------------------------

// NPPM_INTERNAL_REFRESHWORKDIR (NppBigSwitch.cpp:4094-4101) — verbatim: the
// active buffer's directory, through the setWorkingDir policy
// (Notepad_plus.cpp:7351-7364, ported as NppParameters::setWorkingDir).
- (void)refreshWorkingDir
{
	Buffer *buf = [_viewManager.editView getCurrentBuffer];
	std::wstring path = buf ? buf->getFullPathName() : std::wstring();
	pathRemoveFileSpec(path);
	NppParameters::getInstance().setWorkingDir(path.c_str());
}

// NPPM_INTERNAL_SETTING_HISTORY_SIZE (NppBigSwitch.cpp:3885-3889).
- (void)applyRecentFileHistorySize
{
	if (_lastRecentFileList)
		_lastRecentFileList->setUserMaxNbLRF(NppParameters::getInstance().getNbMaxRecentFile());
}

// NPPM_INTERNAL_RECENTFILELIST_UPDATE (NppBigSwitch.cpp:3957-3961) — the
// eager HMENU tear-and-rebuild is the port's menuNeedsUpdate: pass, so the
// message's whole job here is waking the File menu up (Tier-2).
- (void)updateRecentFileListMenu
{
	[self _rebuildFileMenuRecentRegion:[self menuForIndex:NppMenuIndexFile]];
}

// NPPM_INTERNAL_SET_TAB_SETTINGS (NppBigSwitch.cpp:3951-3955) — the active
// view only, with the active buffer's own Lang (the reference's
// _pEditView->getCurrentBuffer()->getCurrentLang()).
- (void)applyTabSettingsToActiveView
{
	NppEditorView *view = [_viewManager editView];
	Buffer *buf = [view getCurrentBuffer];
	[view setTabSettings:buf ? buf->getCurrentLang() : nullptr];
}

// NPPM_INTERNAL_SETWORDCHARS (NppBigSwitch.cpp:2090-2095) — both views, in the
// reference's order. ScintillaEditView::setWordChars (ScintillaEditView.cpp:
// 1649-1657) reads _isWordCharDefault/_customWordChars itself, so the Delimiter
// page only has to write the model and send this.
- (void)applyWordCharsToBothViews
{
	[[_viewManager editViewForView:MAIN_VIEW] setWordChars];
	[[_viewManager editViewForView:SUB_VIEW] setWordChars];
}

// NPPM_INTERNAL_CLEARINDICATOR (NppBigSwitch.cpp:3572-3576).
- (void)clearSmartHighlightIndicator
{
	[_viewManager.editView clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_SMART];
}

// NPPM_INTERNAL_CLEARINDICATORTAGMATCH (:3578-3583) — both tag styles.
- (void)clearTagMatchIndicators
{
	NppEditorView *view = [_viewManager editView];
	[view clearIndicator:SCE_UNIVERSAL_TAGMATCH];
	[view clearIndicator:SCE_UNIVERSAL_TAGATTR];
}

// NPPM_INTERNAL_CLEARINDICATORTAGATTR (:3585-3589).
- (void)clearTagAttrIndicator
{
	[_viewManager.editView clearIndicator:SCE_UNIVERSAL_TAGATTR];
}

// NPPM_INTERNAL_SQLBACKSLASHESCAPE (NppBigSwitch.cpp:4472-4502) — the sweep
// over every open buffer of both views. The reference parks each document on
// _invisibleEditView, writes the lexer property, and only re-runs
// defineDocType(L_SQL) when that buffer is the view's active one (so the
// styling of a hidden document is not rebuilt for nothing). The port's
// _invisibleEditView is FileManager's scratch view (the mapping this file
// already uses for macro playback), and its defineDocType half is the
// NppEditorView seam -[NppEditorView defineDocType:].
- (void)applySqlBackslashEscapeToOpenFiles
{
	const bool kbBackSlash =
		NppParameters::getInstance().getNppGUI()._backSlashIsEscapeCharacterForSql;

	ScintillaEditView *scratch = MainFileManager.getScratchView();
	if (!scratch)
		return;
	const uptr_t oldDoc = (uptr_t)scratch->execute(SCI_GETDOCPOINTER, 0, 0);
	Buffer *const oldBuf = scratch->getCurrentBuffer();

	NppDocTabModel *const tabs[] = { [_viewManager docTabForView:MAIN_VIEW],
	                                 [_viewManager docTabForView:SUB_VIEW] };
	NppEditorView *const views[] = { [_viewManager editViewForView:MAIN_VIEW],
	                                 [_viewManager editViewForView:SUB_VIEW] };

	for (size_t v = 0; v < 2; ++v)
	{
		NppDocTabModel *const docTab = tabs[v];
		if (!docTab)
			continue;
		for (size_t i = 0, len = docTab->nbItem(); i < len; ++i)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(docTab->getBufferByIndex(i));
			if (!pBuf || pBuf->getLangType() != L_SQL)
				continue;

			scratch->execute(SCI_SETDOCPOINTER, 0,
			                 reinterpret_cast<sptr_t>(pBuf->getDocument()));
			scratch->setCurrentBuffer(pBuf);
			scratch->execute(SCI_SETPROPERTY,
			                 reinterpret_cast<uptr_t>("sql.backslash.escapes"),
			                 reinterpret_cast<sptr_t>(kbBackSlash ? "1" : "0"));

			if (views[v] && pBuf == [views[v] getCurrentBuffer])
				[views[v] defineDocType:L_SQL];
		}
	}

	scratch->execute(SCI_SETDOCPOINTER, 0, (sptr_t)oldDoc);
	scratch->setCurrentBuffer(oldBuf);
}

// preferenceDlg.cpp:5030-5036 — the Language page's DeleteMenu/InsertMenu/
// DrawMenuBar. The port's Language menu is model-driven (menuForIndex: builds
// it on demand and caches it), so dropping the cached menu is the whole of the
// surgery: the next build re-reads _excludedLangList, which the page has just
// updated (Tier-2, docs/PLATFORM_MAPPING.md).
- (void)invalidateLanguageMenu
{
	[_menuCache removeObjectForKey:@(NppMenuIndexLanguage)];
}

// ---------------------------------------------------------------------------
// Notepad_plus::command (NppCommands.cpp:157) — the IDM_ dispatch.
// Cases whose machinery has not landed are kept as documented stubs so the
// switch mirrors the Windows shape.
// ---------------------------------------------------------------------------
// The wrapper posts the post-command refresh (Windows runs the check*
// refresh right after the WM_COMMAND handler, e.g. NppCommands.cpp:394
// "if (fileClose()) checkDocState();"); the toolbar subscribes, the menus
// re-validate on their own every open.
- (void)command:(NSInteger)cmdID
{
	[self _command:cmdID];
	[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
	                                                  object:self
	                                                userInfo:@{ @"cmdID" : @(cmdID) }];
}

- (void)_command:(NSInteger)cmdID
{
	// NppCommands.cpp:4404-4412 — the two plugin ranges come first, before the
	// Window-menu MRU ids: the flat command list (the menu id is ID_PLUGINS_CMD
	// + the index into PluginsManager::_pluginsCommands, assigned by
	// addInMenuFromPMIndex), then the ids NPPM_ALLOCATECMDID handed out, which
	// are not commands at all but numbers a plugin asked to own and now wants
	// back as a WM_COMMAND (the reference relays the message to every plugin's
	// messageProc, pluginsManager.cpp:735).
	if (cmdID >= ID_PLUGINS_CMD && cmdID < ID_PLUGINS_CMD_LIMIT)
	{
		if (_pluginsManager)
			_pluginsManager->runPluginCommand(static_cast<size_t>(cmdID - ID_PLUGINS_CMD));
		return;
	}
	if (_pluginsManager && _pluginsManager->inDynamicRange(static_cast<int>(cmdID)))
	{
		// WM_COMMAND is 0x0111 (winuser.h) — the number a Windows plugin's
		// messageProc tests for. The port keeps the number for exactly that
		// reason (Tier-2, docs/PLATFORM_MAPPING.md): the relay is the port's,
		// but the message id a plugin recognizes is the reference's.
		_pluginsManager->relayNppMessages(kNppWmCommand, static_cast<WPARAM>(cmdID), 0);
		return;
	}

	// NppCommands.cpp:4413 — the Window-menu MRU range is checked after the
	// plugin ranges (Phase 64) and before the recording-macro tail; the ids
	// are tab positions, so activateDoc(id - IDM_WINDOW_MRU_FIRST).
	if (cmdID >= IDM_WINDOW_MRU_FIRST && cmdID <= IDM_WINDOW_MRU_LIMIT)
	{
		[_viewManager activateDoc:static_cast<size_t>(cmdID - IDM_WINDOW_MRU_FIRST)];
		return;
	}
	// NppCommands.cpp:4417 — the "▼" menu-bar drop list ids are tab positions
	// too (bounded by the current tab count).
	if (cmdID >= IDM_DROPLIST_MRU_FIRST &&
	    cmdID < IDM_DROPLIST_MRU_FIRST + static_cast<NSInteger>([_viewManager docTab]->nbItem()))
	{
		[_viewManager activateDoc:static_cast<size_t>(cmdID - IDM_DROPLIST_MRU_FIRST)];
		return;
	}

	switch (cmdID)
	{
		case IDM_FILE_NEW:
			[self fileNew];
			break;

		case IDM_FILE_CLOSE:
			// NppCommands.cpp:394 — if (fileClose()) checkDocState();
			// checkDocState()'s enablement refresh needs no AppKit counterpart
			// (validateMenuItem: runs on every menu open; the title refresh
			// rides notifyBufferActivated inside doClose).
			[self fileClose:BUFFER_INVALID curView:-1];
			break;

		case IDM_FILE_EXIT:
			// NppCommands.cpp:473 — ::PostMessage(hwnd, WM_CLOSE, 0, 0). The full quit
			// flow (save-prompts-then-quit, session save, TAB_QUITONEMPTY) arrived with
			// Phase 24 as applicationShouldTerminate: -> quitSessionTail, so the seam
			// asks for exactly that.
			//
			// Phase 70 is why it is no longer [_window performClose:]. performClose: is
			// WM_SYSCOMMAND/SC_CLOSE — the close BOX, which MinimizeToTray can send to
			// the tray; WM_CLOSE is a different message and never consults the
			// preference. With the seam installed the command asks the question the
			// reference asks, and the fallback keeps a harness that installs no seam
			// working the way it did before.
			if (_postCloseMessageHandler != nil)
				_postCloseMessageHandler();
			else
				[_window performClose:nil];
			break;

		case IDM_FILE_OPEN:
			// fileOpen (NppIO.cpp:2390) — NSOpenPanel + doOpen per pick.
			[self fileOpen];
			break;

		case IDM_FILE_OPEN_FOLDER:
		{
			// NppCommands.cpp:228-239 — openInExplorerAndSelect (Common.cpp:
			// 2525) + the ERROR_FILE_NOT_FOUND fallback ShellExecuteW
			// ("explore", parent_path). Tier-3: Finder reveal =
			// activateFileViewerSelectingURLs (selects the file, like
			// SHOpenFolderAndSelectItems); "open the folder without
			// selecting" = openURL on the parent. An untitled buffer gives
			// an empty path: the reference's ShellExecuteW("") fails with no
			// visible effect (the fallback result is unchecked), so the port
			// no-ops too.
			const wchar_t *fullPath = [_viewManager.editView getCurrentBuffer]->getFullPathName();
			NSString *path = fullPath && *fullPath ? NppNSStringFromW(fullPath) : nil;
			if (!path)
				break;
			if ([[NSFileManager defaultManager] fileExistsAtPath:path])
				[NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:path] ]];
			else
			{
				NSString *parent = path.stringByDeletingLastPathComponent;
				if (parent.length && [[NSFileManager defaultManager] fileExistsAtPath:parent])
					[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:parent]];
			}
			break;
		}

		case IDM_FILE_OPEN_CMD:
		{
			// Command(L"%COMSPEC%").run(hwnd, "$(CURRENT_DIRECTORY)")
			// (NppCommands.cpp:241-246, RunDlg.cpp:207-262). Tier-3: macOS
			// has no console host bound to the file system; the native
			// equivalent opens Terminal.app at the buffer's directory
			// (openURLs:withApplicationAtURL: — a folder opened in Terminal
			// drops an interactive shell already cd'd into it, like the
			// reference's ShellExecute cwd). A launch failure keeps the
			// reference's "ShellExecute - ERROR" box layout (:244-259).
			[self openShellInCurrentDirectory:nil];
			break;
		}

		case IDM_FILE_OPEN_POWERSHELL:
		{
			// NppCommands.cpp:248-271 — HKLM PowerShell Shell Ids lookup,
			// silent return when the key or value is missing. Tier-3: pwsh
			// is a regular binary — probe the install locations instead
			// (NppFindPwsh); no pwsh maps to the key-not-found return.
			NSString *psPath = NppFindPwsh();
			if (psPath.length == 0)
				break;
			[self openShellInCurrentDirectory:psPath];
			break;
		}

		case IDM_FILE_OPEN_DEFAULT_VIEWER:
		{
			// NppCommands.cpp:297-323 — ShellExecute(open, path) opens the
			// file with its default handler; NSWorkspace openURL is the
			// native equivalent ("same effect as double-clicking"). The
			// <=32 failure branch keeps the reference's box layout (the
			// GetLastErrorAsString lead-in maps to the native error text —
			// including the reference's missing separator before "An attempt
			// was made...").
			const wchar_t *fullPath = [_viewManager.editView getCurrentBuffer]->getFullPathName();
			NSString *path = NppNSStringFromW(fullPath ? fullPath : L"");
			if (![NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path]])
			{
				// ShellExecute result codes: 2 = SE_ERR_FNF, 31 =
				// SE_ERR_NOASSOC — the port derives the same two from the
				// file system state.
				int errCode = [[NSFileManager defaultManager] fileExistsAtPath:path] ? 31 : 2;
				NSString *msg = [NSString stringWithFormat:
					@"An attempt was made to execute the below command."
					"\n----------------------------------------------------------"
					"\nCommand: %@"
					"\nError Code: %d"
					"\n----------------------------------------------------------", path, errCode];
				[self messageBoxOk:msg title:@"ShellExecute - ERROR"];
			}
			break;
		}

		case IDM_FILE_CONTAININGFOLDERASWORKSPACE:
		{
			// NppCommands.cpp:273-295 — the current document's directory becomes
			// a root, and the panel is opened first when it does not exist yet
			// (the recursive command(IDM_VIEW_FILEBROWSER), which brings the
			// config.xml roots in). NPPM_GETFULLCURRENTPATH/
			// NPPM_GETCURRENTDIRECTORY read the active buffer: an untitled one
			// gives two empty strings, so the folder list holds "" and
			// addRootFolder's doesDirectoryExist("") guard adds nothing (the
			// panel still opens).
			Buffer *buf = [_viewManager.editView getCurrentBuffer];
			const wchar_t *fullPath = buf != nullptr ? buf->getFullPathName() : L"";
			const std::wstring currentFile = (fullPath != nullptr) ? std::wstring(fullPath) : std::wstring();
			const std::wstring currentDir = currentFile.empty()
				? std::wstring()
				: NppWFromNSString(NppNSStringFromW(currentFile).stringByDeletingLastPathComponent);

			if (_fileBrowser == nil)
				[self command:IDM_VIEW_FILEBROWSER];

			std::vector<std::wstring> folders;
			folders.push_back(currentDir);
			[self launchFileBrowser:folders selectedItemPath:currentFile fromScratch:NO roots:nullptr];
			break;
		}

		case IDM_FILE_OPENFOLDERASWORKSPACE:
		{
			// NppCommands.cpp:325-360 — the folder chooser, then the first-
			// launch / re-open dance and addRootFolder. The SelectFolderFrom-
			// BrowserString prompt is the localization phase's (english.xml
			// default verbatim here).
			std::wstring folderPath = [self folderBrowserWithTitle:
				@"Select a folder to add in Folder as Workspace panel"];
			if (folderPath.empty())
				break;

			if (_fileBrowser == nil)   // first launch, check in params to open folders
			{
				std::vector<std::wstring> dummy;
				[self launchFileBrowser:dummy selectedItemPath:std::wstring() fromScratch:NO roots:nullptr];
				if (_fileBrowser == nil)
					return;   // problem — the reference's early return
			}
			else
			{
				if (_fileBrowser.isClosed)
				{
					[_fileBrowser display];
					// checkMenuItem + _toolBar.setCheck (NppCommands.cpp:343-344)
					// — one port-side flag (see commandState:).
					_fileBrowserMenuChecked = YES;
					_fileBrowser.isClosed = NO;
				}
			}
			[_fileBrowser addRootFolder:folderPath];
			break;
		}

		case IDM_FILE_RELOAD:
			// fileReload → doReload (NppIO.cpp:2427/:588).
			[self fileReload];
			break;

		case IDM_FILE_SAVE:
			// fileSave (NppIO.cpp:1768) — Phase 20.
			[self fileSave:BUFFER_INVALID];
			break;

		case IDM_FILE_SAVEAS:
			// fileSaveAs(id, false) (NppIO.cpp:1994) — Phase 20.
			[self fileSaveAs:BUFFER_INVALID isSaveCopy:NO];
			break;

		case IDM_FILE_SAVECOPYAS:
			// fileSaveAs(id, true) (NppIO.cpp:1994) — Phase 20.
			[self fileSaveAs:BUFFER_INVALID isSaveCopy:YES];
			break;

		case IDM_FILE_SAVEALL:
			[self fileSaveAll];
			break;

		case IDM_FILE_RENAME:
			// NppCommands.cpp:405 — fileRename() (no checkDocState after).
			[self fileRename:BUFFER_INVALID];
			break;

		case IDM_FILE_CLOSEALL:
			// NppCommands.cpp:409-412 — fileCloseAll(isSnapshotMode, false);
			// snapshot mode is off (factory + no config.xml — Phase 43).
			// NppCommands.cpp:410 — fileCloseAll(isSnapshotMode(), false):
			// the command hands the snapshot flag to doDeleteBackup (close
			// deletes the backups), no NoBackupDoSaveFile prompts.
			[self fileCloseAllDeletingBackup:nppAppDefaults().isSnapshotMode() isSnapshotMode:NO];
			break;

		case IDM_FILE_CLOSEALL_BUT_CURRENT:
			// NppCommands.cpp:417-418
			[self fileCloseAllButCurrent];
			break;

		case IDM_FILE_CLOSEALL_BUT_PINNED:
			// NppCommands.cpp:422-423 (no save prompts — see the method)
			[self fileCloseAllButPinned];
			break;

		case IDM_FILE_CLOSEALL_TOLEFT:
			// NppCommands.cpp:427-428
			[self fileCloseAllToLeft];
			break;

		case IDM_FILE_CLOSEALL_TORIGHT:
			// NppCommands.cpp:432-433
			[self fileCloseAllToRight];
			break;

		case IDM_FILE_CLOSEALL_UNCHANGED:
			// NppCommands.cpp:437-438
			[self fileCloseAllUnchanged];
			break;

		case IDM_FILE_DELETE:
			// NppCommands.cpp:399-401 — if (fileDelete()) checkDocState();
			// (the refresh is the post-command notification).
			[self fileDelete:BUFFER_INVALID];
			break;

		// ---- Recent-file block (Phase 21) ---------------------------------
		// The three commands the runtime-inserted recent rows carry
		// (LastRecentFileList::updateMenu NppIO…lastRecentFileList.cpp:112-
		// 114); their ids live in the Edit id range (menuCmdID.h:126-127)
		// but the rows sit in the File popup. Bodies: NppCommands.cpp:4075-
		// 4094 + 4285-4294.

		case IDM_OPEN_ALL_RECENT_FILE:
		{
			// NppCommands.cpp:4075 — open oldest→newest, activate the last
			// one that opened (each doOpen also drops the path from the
			// list, so the loop reads downward by index).
			if (!_lastRecentFileList)
				break;
			BufferID lastOne = BUFFER_INVALID;
			int size = _lastRecentFileList->getSize();
			for (int i = size - 1; i >= 0; i--)
			{
				BufferID test = [self doOpen:_lastRecentFileList->getIndex(i)];
				if (test != BUFFER_INVALID)
					lastOne = test;
			}
			if (lastOne != BUFFER_INVALID)
			{
				[_viewManager switchToFile:lastOne];
			}
			break;
		}

		case IDM_CLEAN_RECENT_FILE_LIST:
			// NppCommands.cpp:4092 — LastRecentFileList::clear().
			if (_lastRecentFileList)
				_lastRecentFileList->clear();
			break;

		// ---- The tray popup (Phase 70) ----------------------------------
		// The rows of IDR_SYSTRAYPOPUP_MENU (Notepad_plus.rc:1377-1387) and the
		// middle click's "New and Paste" (NppBigSwitch.cpp:3194-3198). Bodies:
		// NppCommands.cpp:4223-4282. Four of them open with the same three lines
		// (ShowWindow + showFloatingContainers(true) + restoreMinimizeDialogs) and
		// only two of the four add the WM_SIZE — that asymmetry is the reference's,
		// and none of the four removes the tray icon, so the icon survives a
		// "New"/"Open..." pick until a left click or "Close Tray Icon" takes it.

		case IDM_SYSTRAYPOPUP_ACTIVATE:
			// :4235-4244 — show, restore the dialogs, then the WM_SIZE that
			// "make window fit (specially to show tool bar. Fixed issue #2600)".
			[self showWindowFromTray];
			[self docMapMainResized];
			break;

		case IDM_SYSTRAYPOPUP_NEWDOC:
			// :4223-4233 — show and fileNew. No WM_SIZE: #2600's fix never came to
			// this case, so a hidden-then-New window keeps whatever layout it had.
			[self showWindowFromTray];
			[self fileNew];
			break;

		case IDM_SYSTRAYPOPUP_NEW_AND_PASTE:
		{
			// :4246-4261 — show, then reuse the current tab if it is still an
			// empty untitled buffer (the reference tests the buffer, not a flag),
			// and paste into it either way. No WM_SIZE either.
			[self showWindowFromTray];
			Buffer *buf = [_viewManager.editView getCurrentBuffer];
			if (buf == nullptr || !buf->isUntitled() || buf->docLength() != 0)
				[self fileNew];
			[self command:IDM_EDIT_PASTE];
			break;
		}

		case IDM_SYSTRAYPOPUP_OPENFILE:
			// :4263-4275 — show, WM_SIZE, then the Open panel.
			[self showWindowFromTray];
			[self docMapMainResized];
			[self fileOpen];
			break;

		case IDM_SYSTRAYPOPUP_CLOSE:
			// :4277-4282 — "Close Tray Icon". The prelaunch flag goes FIRST, so the
			// WM_CLOSE below cannot be re-routed to SC_MINIMIZE by the branch at
			// NppBigSwitch.cpp:2936-2939; then the icon goes; then the app quits
			// only if its window was invisible. A visible window keeps running:
			// this row closes the tray, not the program.
			self.isPrelaunch = NO;
			[_pTrayIco doTrayIcon:NppTrayIconRemove];
			if (![_window isVisible] && _postCloseMessageHandler != nil)
				_postCloseMessageHandler();
			break;

		case IDM_FILE_RESTORELASTCLOSEDFILE:
		{
			// NppCommands.cpp:4285 — reopen the newest recent file.
			if (!_lastRecentFileList)
				break;
			const std::wstring lastOpenedFullPath = _lastRecentFileList->getFirstItem();
			if (!lastOpenedFullPath.empty())
			{
				BufferID lastOpened = [self doOpen:lastOpenedFullPath];
				if (lastOpened != BUFFER_INVALID)
					[_viewManager switchToFile:lastOpened];
			}
			break;
		}

		case IDM_FILE_LOADSESSION:
			// NppCommands.cpp — fileLoadSession(NULL): the Load Session panel
			// (Phase 24).
			[self fileLoadSession:nil];
			break;

		case IDM_FILE_SAVESESSION:
			// fileSaveSession(NULL): the Save Session panel (Phase 24).
			[self fileSaveSessionPanel];
			break;

		case IDM_FILE_PRINT:
			// NppCommands.cpp:469-470 — filePrint(true): the print dialog
			// first (Phase 59).
			[self filePrint:YES];
			break;

		case IDM_FILE_PRINTNOW:
			// NppCommands.cpp:465-466 — filePrint(false): PD_RETURNDEFAULT,
			// straight to the default printer, no dialog (Phase 59). The
			// reference's Print Now also ignores the selection there
			// (Printer.cpp:202).
			[self filePrint:NO];
			break;

		case IDM_VIEW_GOTO_ANOTHER_VIEW:
			[_viewManager docGotoAnotherEditView:TransferMove];
			[_viewManager checkSyncState];	// NppCommands.cpp:3550 (WM_SIZE → AppKit layout)
			break;

		case IDM_VIEW_CLONE_TO_ANOTHER_VIEW:
			[_viewManager docGotoAnotherEditView:TransferClone];
			[_viewManager checkSyncState];	// :3556
			break;

		case IDM_VIEW_SWITCHTO_OTHER_VIEW:
			[_viewManager focusOnAnotherView];
			break;

		case IDM_VIEW_ZOOM_SYNC:
		{
			// NppCommands.cpp:2786.
			ScintillaViewParams &svp = nppSharedSvp();
			svp._zoomSync = !svp._zoomSync;
			if (svp._zoomSync)
				[_viewManager syncZoom];
			break;
		}

		// ---- Edit menu (NppCommands.cpp) -----------------------------------
		case IDM_EDIT_UNDO:
			// NppCommands.cpp:477 — execute(WM_UNDO) (≡ SCI_UNDO). The
			// checkClipboard()/checkUndoState() refresh is AppKit's
			// validateMenuItem: (runs on every menu open).
			[_viewManager.editView performUndo];
			break;

		case IDM_EDIT_REDO:
			[_viewManager.editView performRedo];	// :486
			break;

		case IDM_EDIT_CUT:
		{
			// NppCommands.cpp:495 — focused-edit-view branch (the "else"
			// branch targets other controls — find-results panel etc., their
			// phases).
			NppEditorView *ev = _viewManager.editView;
			if ([ev hasSelection])					// Cut normally
				[ev execute:SCI_CUT];				// WM_CUT ≡ SCI_CUT
			else if (nppSharedSvp()._lineCopyCutWithoutSelection)			// Cut the entire line with EOL
			{
				[ev execute:SCI_COPYALLOWLINE];
				[ev execute:SCI_LINEDELETE];
			}
			break;
		}

		case IDM_EDIT_COPY:
		{
			// NppCommands.cpp:517 — same shape (the finder branch: Phase 22).
			NppEditorView *ev = _viewManager.editView;
			if ([ev hasSelection])
				[ev execute:SCI_COPY];				// WM_COPY ≡ SCI_COPY
			else if (nppSharedSvp()._lineCopyCutWithoutSelection)
				[ev execute:SCI_COPYALLOWLINE];		// whole line w/ EOL for later paste
			break;
		}

		case IDM_EDIT_COPY_LINK:
		{
			// NppCommands.cpp:542-550 — copy the URL under the caret: take the
			// URL_INDIC range around the caret, select it, copy, restore the
			// caret (checkClipboard()'s port equivalent is AppKit's
			// validateMenuItem: refresh, as in the IDM_EDIT_UNDO note above).
			size_t startPos = 0, endPos = 0, curPos = 0;
			NppEditorView *ev = _viewManager.editView;
			if ([ev getIndicatorRange:URL_INDIC from:&startPos to:&endPos cur:&curPos])
			{
				[ev execute:SCI_SETSEL withW:(uptr_t)startPos withL:(sptr_t)endPos];
				[ev execute:SCI_COPY];				// WM_COPY ≡ SCI_COPY
				[ev execute:SCI_SETSEL withW:(uptr_t)curPos withL:(sptr_t)curPos];
			}
			break;
		}

		case IDM_EDIT_PASTE:
			// NppCommands.cpp:639 — the multi-selection paste path
			// (pasteToMultiSelection) joins the column-mode infrastructure
			// phase; single-selection paste is the plain SCI_PASTE.
			[_viewManager.editView execute:SCI_PASTE];
			break;

		case IDM_EDIT_DELETE:
			[_viewManager.editView execute:SCI_CLEAR];	// :1445 (WM_CLEAR)
			break;

		case IDM_EDIT_SELECTALL:
			[_viewManager.editView execute:SCI_SELECTALL];	// :2062
			break;

		case IDM_EDIT_BEGINENDSELECT:
		case IDM_EDIT_BEGINENDSELECT_COLUMNMODE:
		{
			// NppCommands.cpp:925 — the CheckMenuItem/EnableMenuItem pair is
			// validateMenuItem: here (state + "other item greyed while
			// started"); the kind lives on the view (ScintillaEditView.h:334).
			[_viewManager.editView beginOrEndSelect:cmdID == IDM_EDIT_BEGINENDSELECT_COLUMNMODE];
			break;
		}

		case IDM_EDIT_INSERT_DATETIME_SHORT:
		case IDM_EDIT_INSERT_DATETIME_LONG:
			[self editInsertDateTime:cmdID == IDM_EDIT_INSERT_DATETIME_LONG];
			break;

		case IDM_EDIT_INSERT_DATETIME_CUSTOMIZED:
			// getDateTimeStrFrom(_dateTimeFormat) — NppCommands.cpp:205-220
			// (no dialog: the format lives on the Preference MISC page,
			// Phase 52; the insertion itself lands here in Phase 31).
			[self editInsertDateTimeCustomized];
			break;

		case IDM_EDIT_FULLPATHTOCLIP:
		case IDM_EDIT_FILENAMETOCLIP:
		case IDM_EDIT_CURRENTDIRTOCLIP:
		{
			// NppCommands.cpp:1515 — verbatim (str2Clipboard → NSPasteboard).
			Buffer *buf = [_viewManager.editView getCurrentBuffer];
			if (cmdID == IDM_EDIT_FULLPATHTOCLIP)
			{
				nppStr2Clipboard(buf->getFullPathName());
			}
			else if (cmdID == IDM_EDIT_CURRENTDIRTOCLIP)
			{
				std::wstring dir(buf->getFullPathName());
				pathRemoveFileSpec(dir);
				nppStr2Clipboard(dir);
			}
			else
			{
				nppStr2Clipboard(buf->getFileName());
			}
			break;
		}

		case IDM_EDIT_COPY_ALL_NAMES:
		case IDM_EDIT_COPY_ALL_PATHS:
		{
			// NppCommands.cpp:1537 — verbatim (buf2Clipboard body inlined,
			// Common.cpp:1063; the dedup guard for clones is kept).
			std::vector<NppDocTabModel *> docTabs;
			if ([_viewManager viewVisible:MAIN_VIEW])
				docTabs.push_back([_viewManager docTabForView:MAIN_VIEW]);
			if ([_viewManager viewVisible:SUB_VIEW])
				docTabs.push_back([_viewManager docTabForView:SUB_VIEW]);
			std::vector<Buffer *> buffers;
			for (NppDocTabModel *docTab : docTabs)
			{
				for (size_t i = 0, len = docTab->nbItem(); i < len; ++i)
				{
					BufferID bufID = docTab->getBufferByIndex(i);
					Buffer *buf = MainFileManager.getBufferByID(bufID);
					// Don't add duplicates because a buffer might be cloned in other view.
					if (docTabs.size() < 2 ||
					    std::find(buffers.begin(), buffers.end(), buf) == buffers.end())
						buffers.push_back(buf);
				}
			}

			// buf2Clipboard (Common.cpp:1063) — verbatim.
			const std::wstring crlf = L"\r\n";
			std::wstring selection;
			for (Buffer *buf : buffers)
			{
				if (buf)
				{
					const wchar_t *fileName = cmdID == IDM_EDIT_COPY_ALL_PATHS
						? buf->getFullPathName() : buf->getFileName();
					if (fileName)
						selection += fileName;
				}
				if (!selection.empty() && !(selection.size() >= 2 &&
				    selection.compare(selection.size() - 2, 2, crlf) == 0))
					selection += crlf;
			}
			if (!selection.empty())
				nppStr2Clipboard(selection);
			break;
		}

		case IDM_DOCLIST_FILESCLOSE:
		case IDM_DOCLIST_FILESCLOSEOTHERS:
			// NppCommands.cpp:367-380 — the multi-file popup's close commands
			// (Document List, Phase 46); body in the DocumentList category.
			[self docListCloseFiles:cmdID == IDM_DOCLIST_FILESCLOSEOTHERS];
			break;

		case IDM_DOCLIST_COPYNAMES:
		case IDM_DOCLIST_COPYPATHS:
			// NppCommands.cpp:382-391 — the popup's two copy commands; body
			// in the DocumentList category (Phase 46).
			[self docListCopyFiles:cmdID == IDM_DOCLIST_COPYPATHS];
			break;

		case IDM_EDIT_INS_TAB:
		case IDM_EDIT_RMV_TAB:
		{
			// NppCommands.cpp:2067 — verbatim.
			NppEditorView *ev = _viewManager.editView;
			const bool forwards = cmdID == IDM_EDIT_INS_TAB;
			const size_t selStartPos = (size_t)[ev execute:SCI_GETSELECTIONSTART];
			const size_t lineNumber = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selStartPos];
			const size_t nbSelections = (size_t)[ev execute:SCI_GETSELECTIONS];
			const size_t selEndPos = (size_t)[ev execute:SCI_GETSELECTIONEND];
			const size_t selEndLineNumber = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selEndPos];
			if ((nbSelections > 1) || (lineNumber != selEndLineNumber))
			{
				// multiple-selection or multi-line selection; use Scintilla
				// SCI_TAB / SCI_BACKTAB behavior
				[ev execute:(forwards ? SCI_TAB : SCI_BACKTAB)];
			}
			else
			{
				// zero-length selection (simple single caret) or selected
				// text is all on single line — Notepad++'s own way
				const size_t currentIndent = (size_t)[ev execute:SCI_GETLINEINDENTATION withW:(uptr_t)lineNumber];
				const intptr_t indentDelta = [ev execute:SCI_GETTABWIDTH];
				intptr_t newIndent = static_cast<intptr_t>(currentIndent) + (forwards ? indentDelta : -indentDelta);
				if (newIndent < 0)
					newIndent = 0;
				[ev setLineIndent:lineNumber indent:static_cast<size_t>(newIndent)];
			}
			break;
		}

		case IDM_EDIT_UPPERCASE:
			[_viewManager.editView convertSelectedTextToUpperCase];	// :2171
			break;

		case IDM_EDIT_LOWERCASE:
			[_viewManager.editView convertSelectedTextToLowerCase];	// :2174
			break;

		case IDM_EDIT_PROPERCASE_FORCE:
			[_viewManager.editView convertSelectedTextToNewerCase:PROPERCASE_FORCE];		// :2177
			break;

		case IDM_EDIT_PROPERCASE_BLEND:
			[_viewManager.editView convertSelectedTextToNewerCase:PROPERCASE_BLEND];		// :2180
			break;

		case IDM_EDIT_SENTENCECASE_FORCE:
			[_viewManager.editView convertSelectedTextToNewerCase:SENTENCECASE_FORCE];	// :2183
			break;

		case IDM_EDIT_SENTENCECASE_BLEND:
			[_viewManager.editView convertSelectedTextToNewerCase:SENTENCECASE_BLEND];	// :2186
			break;

		case IDM_EDIT_INVERTCASE:
			[_viewManager.editView convertSelectedTextToNewerCase:INVERTCASE];			// :2189
			break;

		case IDM_EDIT_RANDOMCASE:
			[_viewManager.editView convertSelectedTextToNewerCase:RANDOMCASE];			// :2192
			break;

		case IDM_EDIT_DUP_LINE:
			[_viewManager.editView execute:SCI_LINEDUPLICATE];		// :2093
			break;

		case IDM_EDIT_REMOVE_CONSECUTIVE_DUP_LINES:
			// :2097 — removeDuplicateLines + undo batch.
			[_viewManager.editView beginUndoAction];
			[self removeDuplicateLines];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_EDIT_REMOVE_ANY_DUP_LINES:
			// :2103.
			[_viewManager.editView beginUndoAction];
			[_viewManager.editView removeAnyDuplicateLines];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_EDIT_SPLIT_LINES:
		{
			// NppCommands.cpp:2109 — verbatim (the EDGE_MULTILINE edge comes
			// from svp._edgeMultiColumnPos, factory default off).
			NppEditorView *ev = _viewManager.editView;
			if ([ev execute:SCI_GETSELECTIONS] == 1)
			{
				const std::pair<size_t, size_t> lineRange = [ev getSelectionLinesRange:-1];
				const size_t anchorPos = (size_t)[ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lineRange.first];
				const size_t caretPos = (size_t)[ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)lineRange.second];
				[ev execute:SCI_SETSELECTION withW:(uptr_t)caretPos withL:(sptr_t)anchorPos];
				[ev execute:SCI_TARGETFROMSELECTION];
				const intptr_t edgeMode = [ev execute:SCI_GETEDGEMODE];
				if (edgeMode == EDGE_NONE)
				{
					[ev execute:SCI_LINESSPLIT withW:0];
				}
				else
				{
					const intptr_t textWidth = [ev execute:SCI_TEXTWIDTH withW:STYLE_DEFAULT withL:(sptr_t)"P"];
					intptr_t edgeCol = [ev execute:SCI_GETEDGECOLUMN];
					if (edgeMode == EDGE_MULTILINE)
					{
						ScintillaViewParams &svp = nppSharedSvp();
						if (!svp._edgeMultiColumnPos.empty())
							edgeCol = static_cast<intptr_t>(svp._edgeMultiColumnPos.back()); // the LAST edge column specified by the user
					}
					++edgeCol;  // compensate for zero-based column number
					[ev execute:SCI_LINESSPLIT withW:(uptr_t)(textWidth * edgeCol)];
				}
			}
			break;
		}

		case IDM_EDIT_JOIN_LINES:
		{
			// NppCommands.cpp:2140 — verbatim.
			NppEditorView *ev = _viewManager.editView;
			const std::pair<size_t, size_t> lineRange = [ev getSelectionLinesRange:-1];
			if (lineRange.first != lineRange.second)
			{
				const size_t anchorPos = (size_t)[ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lineRange.first];
				const size_t caretPos = (size_t)[ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)lineRange.second];
				[ev execute:SCI_SETSELECTION withW:(uptr_t)caretPos withL:(sptr_t)anchorPos];
				[ev execute:SCI_TARGETFROMSELECTION];
				[ev execute:SCI_LINESJOIN];
			}
			break;
		}

		case IDM_EDIT_LINE_UP:
			[_viewManager.editView currentLinesUp];		// :2154
			break;

		case IDM_EDIT_LINE_DOWN:
			[_viewManager.editView currentLinesDown];	// :2158
			break;

		case IDM_EDIT_BLANKLINEABOVECURRENT:
			[_viewManager.editView insertNewLineAboveCurrentLine];	// :1084
			break;

		case IDM_EDIT_BLANKLINEBELOWCURRENT:
			[_viewManager.editView insertNewLineBelowCurrentLine];	// :1090
			break;

		case IDM_EDIT_REMOVEEMPTYLINES:
		case IDM_EDIT_REMOVEEMPTYLINESWITHBLANK:
		{
			// NppCommands.cpp:2162-2174 — verbatim (command_mutex is a
			// Tier-4 drop: single-threaded UI dispatch).
			NppEditorView *ev = _viewManager.editView;
			[ev beginUndoAction];
			[self removeEmptyLine:cmdID == IDM_EDIT_REMOVEEMPTYLINESWITHBLANK];
			[ev endUndoAction];
			break;
		}

		case IDM_EDIT_BLOCK_COMMENT:
			[self doBlockComment:cm_toggle];
			break;

		case IDM_EDIT_BLOCK_COMMENT_SET:
			[self doBlockComment:cm_comment];
			break;

		case IDM_EDIT_BLOCK_UNCOMMENT:
			[self doBlockComment:cm_uncomment];
			break;

		case IDM_EDIT_STREAM_COMMENT:
			[self doStreamComment];	// NppCommands.cpp:2129 → Notepad_plus.cpp:5838
			break;

		case IDM_EDIT_STREAM_UNCOMMENT:
			// undoStreamComment (Notepad_plus.cpp:9014) — the flexible
			// multi-level stream uncomment, verbatim (Phase 31); dispatch
			// calls it with the default tryBlockComment = true.
			[self undoStreamComment:YES];
			break;

		case IDM_EDIT_TRIMTRAILING:
			// NppCommands.cpp:2222-2230 — verbatim (mutex Tier-4).
			[_viewManager.editView beginUndoAction];
			[self doTrim:lineTail];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_EDIT_TRIMLINEHEAD:
			// :2232-2240
			[_viewManager.editView beginUndoAction];
			[self doTrim:lineHeader];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_EDIT_TRIM_BOTH:
			// :2242-2250
			[_viewManager.editView beginUndoAction];
			[self doTrim:lineBoth];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_FORMAT_TODOS:
		case IDM_FORMAT_TOUNIX:
		case IDM_FORMAT_TOMAC:
		{
			// NppCommands.cpp:2979 — verbatim (EOL Conversion popup).
			EolType newFormat = (cmdID == IDM_FORMAT_TODOS)
				? EolType::windows
				: (cmdID == IDM_FORMAT_TOUNIX) ? EolType::unix : EolType::macos;

			Buffer *buf = [_viewManager.editView getCurrentBuffer];

			if (!buf->isReadOnly())
			{
				buf->setEolFormat(newFormat);
				[_viewManager.editView execute:SCI_CONVERTEOLS withW:static_cast<uptr_t>(buf->getEolFormat())];
			}
			break;
		}

		case IDM_EDIT_EOL2WS:
			// NppCommands.cpp:2252-2256 — BEGIN/ENDUNDO + eol2ws
			// (Notepad_plus.cpp:1771; the block-selection bail lives in the
			// helper, so the undo pair wraps it exactly like the reference).
			[_viewManager.editView beginUndoAction];
			[self eol2ws];
			[_viewManager.editView endUndoAction];
			break;

		case IDM_EDIT_TRIMALL:
		{
			// NppCommands.cpp:2257-2267 — verbatim (mutex Tier-4): trim
			// both, then join EOLs when the document was whole-selected or
			// doTrim left a real selection standing.
			NppEditorView *ev = _viewManager.editView;
			[ev beginUndoAction];
			const bool isEntireDoc = [ev execute:SCI_GETANCHOR] == [ev execute:SCI_GETCURRENTPOS];
			[self doTrim:lineBoth];
			if (isEntireDoc || [ev execute:SCI_GETANCHOR] != [ev execute:SCI_GETCURRENTPOS])
				[self eol2ws];
			[ev endUndoAction];
			break;
		}

		case IDM_EDIT_TAB2SW:
			[self wsTabConvert:tab2Space];			// NppCommands.cpp:2275
			break;

		case IDM_EDIT_SW2TAB_LEADING:
			[self wsTabConvert:space2TabLeading];	// :2278
			break;

		case IDM_EDIT_SW2TAB_ALL:
			[self wsTabConvert:space2TabAll];		// :2281
			break;

		case IDM_EDIT_TOGGLEREADONLY:
		{
			// NppCommands.cpp:2247 — verbatim.
			Buffer *buf = [_viewManager.editView getCurrentBuffer];
			buf->setUserReadOnly(!buf->getUserReadOnly());
			break;
		}

		case IDM_EDIT_SETREADONLYFORALLDOCS:
			[self changeReadOnlyUserModeForAllOpenedTabs:true];	// :2253
			break;

		case IDM_EDIT_CLEARREADONLYFORALLDOCS:
			[self changeReadOnlyUserModeForAllOpenedTabs:false];	// :2258
			break;

		case IDM_EDIT_TOGGLESYSTEMREADONLY:
			// toggleReadOnlyFlagFromFileAttributes (Common.cpp:1710) — the
			// POSIX write-bit flip (NppCommands.cpp:2306-2331, Phase 31).
			[self toggleSystemReadOnly];
			break;

		case IDM_EDIT_SORTLINES_LEXICOGRAPHIC_ASCENDING:
		case IDM_EDIT_SORTLINES_LEXICOGRAPHIC_DESCENDING:
		case IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_ASCENDING:
		case IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_DESCENDING:
		case IDM_EDIT_SORTLINES_INTEGER_ASCENDING:
		case IDM_EDIT_SORTLINES_INTEGER_DESCENDING:
		case IDM_EDIT_SORTLINES_DECIMALCOMMA_ASCENDING:
		case IDM_EDIT_SORTLINES_DECIMALCOMMA_DESCENDING:
		case IDM_EDIT_SORTLINES_DECIMALDOT_ASCENDING:
		case IDM_EDIT_SORTLINES_DECIMALDOT_DESCENDING:
		case IDM_EDIT_SORTLINES_REVERSE_ORDER:
		case IDM_EDIT_SORTLINES_RANDOMLY:
		case IDM_EDIT_SORTLINES_LENGTH_ASCENDING:
		case IDM_EDIT_SORTLINES_LENGTH_DESCENDING:
			[self sortLinesCurrent:cmdID];	// NppCommands.cpp:936
			break;

		case IDM_EDIT_SORTLINES_LOCALE_ASCENDING:
		case IDM_EDIT_SORTLINES_LOCALE_DESCENDING:
			// SortLocale (MISC/Common/SortLocale.cpp) — the Tier-3 native
			// collation mapping (CFStringCompareWithOptionsAndLocale for the
			// LCMapStringEx sort keys, docs/PLATFORM_MAPPING.md), Phase 31.
			[self sortLinesLocale:cmdID];
			break;

		case IDM_EDIT_MULTISELECTALL:
		case IDM_EDIT_MULTISELECTALLMATCHCASE:
		case IDM_EDIT_MULTISELECTALLWHOLEWORD:
		case IDM_EDIT_MULTISELECTALLMATCHCASEWHOLEWORD:
		{
			// NppCommands.cpp:2336 — verbatim (the body is pure Scintilla:
			// search flags + MULTIPLESELECTADDEACH over the whole document;
			// no Finder involvement — the earlier "Phase 22" note was wrong).
			NppEditorView *ev = _viewManager.editView;
			_multiSelectFlag = cmdID == IDM_EDIT_MULTISELECTALL ? 0 :
				(cmdID == IDM_EDIT_MULTISELECTALLMATCHCASE ? SCFIND_MATCHCASE :
					(cmdID == IDM_EDIT_MULTISELECTALLWHOLEWORD ? SCFIND_WHOLEWORD : SCFIND_MATCHCASE | SCFIND_WHOLEWORD));

			// Don't use hasSelection() because when multi-selection is active
			// and main selection has no selection, it will cause an infinite
			// loop on SCI_MULTIPLESELECTADDEACH. See
			// https://github.com/notepad-plus-plus/notepad-plus-plus/pull/14330#issuecomment-1797080251
			const bool hasSelection = [ev execute:SCI_GETSELECTIONSTART] != [ev execute:SCI_GETSELECTIONEND];
			if (!hasSelection)
				[ev expandWordSelection];

			[ev execute:SCI_TARGETWHOLEDOCUMENT];

			// Firstly do a selection of the word on which the cursor is
			[ev execute:SCI_SETSEARCHFLAGS withW:_multiSelectFlag];
			[ev execute:SCI_MULTIPLESELECTADDEACH];
			break;
		}

		case IDM_EDIT_MULTISELECTNEXT:
		case IDM_EDIT_MULTISELECTNEXTMATCHCASE:
		case IDM_EDIT_MULTISELECTNEXTWHOLEWORD:
		case IDM_EDIT_MULTISELECTNEXTMATCHCASEWHOLEWORD:
		{
			// NppCommands.cpp:2360 — verbatim.
			NppEditorView *ev = _viewManager.editView;
			_multiSelectFlag = cmdID == IDM_EDIT_MULTISELECTNEXT ? 0 :
				(cmdID == IDM_EDIT_MULTISELECTNEXTMATCHCASE ? SCFIND_MATCHCASE :
					(cmdID == IDM_EDIT_MULTISELECTNEXTWHOLEWORD ? SCFIND_WHOLEWORD : SCFIND_MATCHCASE | SCFIND_WHOLEWORD));

			[ev execute:SCI_TARGETWHOLEDOCUMENT];
			[ev execute:SCI_SETSEARCHFLAGS withW:_multiSelectFlag];
			[ev execute:SCI_MULTIPLESELECTADDNEXT];
			break;
		}

		case IDM_EDIT_MULTISELECTUNDO:
		{
			// NppCommands.cpp:2375 — verbatim.
			NppEditorView *ev = _viewManager.editView;
			const sptr_t n = [ev execute:SCI_GETSELECTIONS];
			if (n > 0)
				[ev execute:SCI_DROPSELECTIONN withW:(uptr_t)(n - 1)];
			break;
		}

		case IDM_EDIT_MULTISELECTSSKIP:
		{
			// NppCommands.cpp:2383 — verbatim.
			NppEditorView *ev = _viewManager.editView;
			[ev execute:SCI_TARGETWHOLEDOCUMENT];
			[ev execute:SCI_SETSEARCHFLAGS withW:_multiSelectFlag]; // use the last used flag to select the next one
			[ev execute:SCI_MULTIPLESELECTADDNEXT];

			const sptr_t n = [ev execute:SCI_GETSELECTIONS];
			if (n > 1)
				[ev execute:SCI_DROPSELECTIONN withW:(uptr_t)(n - 2)];
			break;
		}

		case IDM_EDIT_COLUMNMODETIP:
			// NppCommands.cpp:1922 — the tip message box, verbatim text.
			[self messageBoxOk:@"There are 3 ways to switch to column-select mode:\n\n"
			                    "1. (Keyboard and Mouse)  Hold Alt while left-click dragging\n\n"
			                    "2. (Keyboard only)  Hold Alt+Shift while using arrow keys\n\n"
			                    "3. (Keyboard or Mouse)\n"
			                    "      Put caret at desired start of column block position, then\n"
			                    "       execute \"Begin/End Select in Column Mode\" command;\n"
			                    "      Move caret to desired end of column block position, then\n"
			                    "       execute \"Begin/End Select in Column Mode\" command again"
			                 title:@"Column Mode Tip"];
			break;

		case IDM_EDIT_COLUMNMODE:
		{
			// Phase 30 — NppCommands.cpp:1939-1946: ColumnEditorDlg.doDialog
			// on the member object (create on first use). Tier-4 drop: the
			// isFirstTime changeDlgLang("ColumnEditor") localization hook.
			if (!_colEditorDlg)
			{
				_colEditorDlg = [[NppColumnEditorDialog alloc] init];
				_colEditorDlg.viewManager = _viewManager;
			}
			[_colEditorDlg doDialog];
			break;
		}

		case IDM_EDIT_CHAR_PANEL:
		{
			// NppCommands.cpp:1096-1111 — the toggle. Like the Clipboard History
			// it reads isClosed() (not isVisible()), and it keeps ONLY
			// checkMenuItem: the reference has no _toolBar.setCheck for this
			// command (no toolbar button) and no IDM_VIEW_SWITCHTO_ command.
			// Note the reference's order on the open branch — checkMenuItem(TRUE)
			// runs BEFORE launchAnsiCharPanel(), the opposite of the Document
			// Map's, and the two are kept as written.
			if (_ansiCharPanel != nil && !_ansiCharPanel.isClosed)
			{
				[_ansiCharPanel display:NO];
				_ansiCharPanel.isClosed = YES;
				_ansiCharPanelMenuChecked = NO;
			}
			else
			{
				_ansiCharPanelMenuChecked = YES;
				[self launchAnsiCharPanel];
				_ansiCharPanel.isClosed = NO;
			}
			break;
		}

		case IDM_EDIT_CLIPBOARDHISTORY_PANEL:
		{
			// NppCommands.cpp:1113-1128 — the toggle. isClosed() (not
			// isVisible()) decides, so a panel the container hid behind another
			// right-container panel's tab still closes. This is also the
			// DMN_CLOSE hop (clipboardHistoryPanel.cpp:376-380): the caption's
			// close button posts it and the branch above hides the panel and
			// clears the menu/toolbar check. Unlike the Project Panel there is
			// no checkIfNeedSave (the history is not a document) and no
			// IDM_VIEW_SWITCHTO_ command (the reference has none for this panel).
			if (_clipboardHistory != nil && !_clipboardHistory.isClosed)
			{
				[_clipboardHistory display:NO];
				_clipboardHistory.isClosed = YES;
				_clipboardHistoryMenuChecked = NO;
			}
			else
			{
				_clipboardHistoryMenuChecked = YES;
				[self launchClipboardHistory];
				_clipboardHistory.isClosed = NO;
			}
			break;
		}

		// The auto-completion family (NppCommands.cpp:3879-3901) — Phase 40.
		// Each case is the reference's Notepad_plus:: wrapper, which resolves
		// the serving AutoCompletion (isFromPrimary) and calls through; the
		// port resolves the same instance in autoCompletionForActiveView.
		case IDM_EDIT_AUTOCOMPLETE:
			// Notepad_plus::showAutoComp — the API (function) list.
			[self autoCompletionForActiveView]->showApiComplete();
			break;

		case IDM_EDIT_AUTOCOMPLETE_CURRENTFILE:
			// Notepad_plus::autoCompFromCurrentFile — the call site passes no
			// argument, so the header default autoInsert = true applies
			// (Notepad_plus.h:618): a single match is inserted directly.
			[self autoCompletionForActiveView]->showWordComplete(true);
			break;

		case IDM_EDIT_AUTOCOMPLETE_PATH:
			// Notepad_plus::showPathCompletion — the directory listing.
			[self autoCompletionForActiveView]->showPathCompletion();
			break;

		case IDM_EDIT_FUNCCALLTIP:
			// Notepad_plus::showFunctionComp — the calltip (Phase 42 body).
			[self autoCompletionForActiveView]->showFunctionComplete();
			break;

		case IDM_EDIT_FUNCCALLTIP_PREVIOUS:
			// showFunctionNextHint(false) -> callTipClick(1)
			[self autoCompletionForActiveView]->callTipClick(1);
			break;

		case IDM_EDIT_FUNCCALLTIP_NEXT:
			// showFunctionNextHint(true) -> callTipClick(2)
			[self autoCompletionForActiveView]->callTipClick(2);
			break;

		case IDM_EDIT_PASTE_AS_HTML:
		case IDM_EDIT_PASTE_AS_RTF:
			// Paste HTML/RTF Content (NppCommands.cpp:895-923) — Tier-3: the
			// registered "HTML Format"/"Rich Text Format" formats map to the
			// public.html/public.rtf pasteboard types, raw payload verbatim
			// (the reference does no CF_HTML fragment extraction either).
			[self pasteAsRichContent:cmdID == IDM_EDIT_PASTE_AS_HTML];
			break;

		case IDM_EDIT_COPY_BINARY:
		case IDM_EDIT_CUT_BINARY:
		{
			// Phase 29 — NppCommands.cpp:555-636: the selection's RAW bytes
			// (SCI_GETSELTEXT) as CF_TEXT + the byte count in the custom
			// "Notepad++ Binary Length" format (clipboardFormats.h:23).
			// Tier-2 mapping: OpenClipboard/EmptyClipboard/SetClipboardData →
			// NSPasteboard; CF_TEXT → public.data (bytes, no encoding
			// assumed); CF_NPPTEXTLEN → NppBinaryLengthPasteboardType with
			// the same unsigned-long payload.
			NppEditorView *ev = _viewManager.editView;
			NSData *bytes = [ev selectedBytes];
			if (bytes.length == 0)
				break;						// if (!textLen) return; (:559)

			// CF_TEXT → public.data (no NSPasteboardType constant for raw
			// bytes; the UTI identifier string is the pasteboard type).
			const NSPasteboardType rawData = @"public.data";
			NSPasteboard *pb = NSPasteboard.generalPasteboard;
			[pb clearContents];
			[pb setData:bytes forType:rawData];
			const unsigned long textLen = static_cast<unsigned long>(bytes.length);
			[pb setData:[NSData dataWithBytes:&textLen length:sizeof(textLen)]
			          forType:NppBinaryLengthPasteboardType];

			if (cmdID == IDM_EDIT_CUT_BINARY)
				[ev replaceSelWith:@""];	// :632 — SCI_REPLACESEL ""
			break;
		}

		case IDM_EDIT_PASTE_BINARY:
		{
			// NppCommands.cpp:665-705 — CF_TEXT availability → the pasteboard
			// must carry data or text; with the custom length present the
			// bytes go in byte-exact (REPLACESEL "" + ADDTEXT(safeLen),
			// safeLen = min(stored, actual)), without it the whole string is
			// REPLACESEL'd (foreign clipboard content, :697).
			NppEditorView *ev = _viewManager.editView;
			NSPasteboard *pb = NSPasteboard.generalPasteboard;
			NSData *payload = [pb dataForType:@"public.data"];   // public.data == CF_TEXT
			if (!payload)
			{
				// CF_TEXT equivalent for foreign sources: the text
				// representation's UTF-8 bytes (Tier-2).
				const NSString *str = [pb stringForType:NSPasteboardTypeString];
				if (!str)
					break;
				payload = [str dataUsingEncoding:NSUTF8StringEncoding];
			}

			const NSData *lenData = [pb dataForType:NppBinaryLengthPasteboardType];
			if (lenData.length >= sizeof(unsigned long))
			{
				unsigned long storedLen = 0;
				[lenData getBytes:&storedLen length:sizeof(storedLen)];
				const unsigned long safeLen =
					storedLen <= payload.length ? storedLen
					                            : static_cast<unsigned long>(payload.length);
				[ev replaceSelWith:@""];
				[ev addBytes:static_cast<const char *>(payload.bytes) length:safeLen];
			}
			else
			{
				// the NUL-terminated bytes == the reference's lpchar
				std::vector<char> buf(payload.length + 1, '\0');
				memcpy(buf.data(), payload.bytes, payload.length);
				[ev execute:SCI_REPLACESEL withW:0 withL:(sptr_t)(const void *)buf.data()];
			}
			break;
		}

		case IDM_EDIT_OPENSELECTEDFILETOEDIT:
		case IDM_EDIT_OPENSELECTEDFILEFOLDERINEXPLORER:
			// open selected path (NppCommands.cpp:761-843) — Tier-3: Finder
			// reveal / doOpen in this instance, Phase 31.
			[self openSelectedPathToEdit:cmdID == IDM_EDIT_OPENSELECTEDFILETOEDIT];
			break;

		case IDM_EDIT_REDACT_SELECTION:
			// Redact Selection (NppCommands.cpp:711-759) — per-character █/●
			// mask, Shift toggles the symbol, verbatim.
			[self redactSelection];
			break;

		case IDM_EDIT_SEARCHONINTERNET:
		{
			// NppCommands.cpp:845-886 — verbatim (the engine table lives in
			// searchEngineUrlForWord:, the se_bing→DuckDuckGo quirk kept).
			NppEditorView *ev = _viewManager.editView;
			if ([ev execute:SCI_GETSELECTIONS] != 1) // Multi-Selection || Column mode || no selection
				break;

			// $(CURRENT_WORD) — NPPM_GETCURRENTWORD = the selection or the
			// word under the caret (getSelectedTextToWChar semantics).
			NSString *word = [ev getSelectedTextToNSString:YES selCharNumber:nil];
			NppOpenURL([self searchEngineUrlForWord:word]);
			break;
		}

		case IDM_EDIT_CHANGESEARCHENGINE:
			// Phase 51 — NppCommands.cpp:888-893: command(IDM_SETTING_PREFERENCE)
			// then showDialogByName(L"SearchEngine") — the *internal* name, which is
			// what getIndexFromName (preferenceDlg.cpp:560-572) matches, so the
			// dialog lands on the Search Engine page, not on the list's title.
			[self command:IDM_SETTING_PREFERENCE];
			[[self preferenceDialog] showDialogByName:@"SearchEngine"];
			break;

		// ---- Search menu (NppCommands.cpp) ---------------------------------
		case IDM_SEARCH_FIND:
		{
			// NppCommands.cpp:1590-1604 (FIND branch) — create-on-demand,
			// show on the Find tab, then fill the field from the selection
			// per the Search settings.
			[_findDialog doDialog:FIND_DLG toShow:YES];
			[_findDialog setSearchTextWithSettings];
			break;
		}

		case IDM_SEARCH_REPLACE:
		{
			// NppCommands.cpp:1561-1575 (REPLACE branch) — create-on-demand on
			// the Replace tab, then fill the field from the selection per the
			// Search settings. (⌘H — the host's Ctrl+H — stays omitted: it is
			// macOS Hide, the documented accelerator convention.)
			[_findDialog doDialog:REPLACE_DLG toShow:YES];
			[_findDialog setSearchTextWithSettings];
			break;
		}

		case IDM_SEARCH_MARK:
		{
			// NppCommands.cpp:1561-1582 (shared FIND/REPLACE/MARK case) —
			// doDialog(MARK_DLG) + setSearchTextWithSettings. The tab's
			// enableMarkFunc runs inside doDialog (Phase 27).
			[_findDialog doDialog:MARK_DLG toShow:YES];
			[_findDialog setSearchTextWithSettings];
			break;
		}

		case IDM_SEARCH_FINDINFILES:
		{
			// NppCommands.cpp:1584 → NPPM_LAUNCHFINDINFILESDLG (NppBigSwitch):
			// doDialog(FINDINFILES_DLG) + setSearchTextWithSettings. The FiF
			// tab's enableFindInFilesFunc runs inside doDialog (Phase 28).
			[_findDialog doDialog:FINDINFILES_DLG toShow:YES];
			[_findDialog setSearchTextWithSettings];
			break;
		}

		case IDM_SEARCH_FINDINCREMENT:
			// NppCommands.cpp:1589 — the incremental search bar (Phase 27).
			// The AppDelegate owns the band (shell layout); the block is
			// FindIncrementDlg::display()/the accelerator re-entry (:6700).
			if (_incrementalSearchToggle)
				_incrementalSearchToggle();
			break;

		case IDM_SEARCH_FINDNEXT:
		case IDM_SEARCH_FINDPREV:
		{
			// NppCommands.cpp:1606-1638 — options + last text from the dialog
			// (no-op until the dialog exists, the isCreated() guard).
			if (_findDialog.isCreated)
			{
				FindOption op = *_findDialog.getCurrentOptions;
				if ((cmdID == IDM_SEARCH_FINDPREV) && (op._searchType == FindRegex)
				    && !NppParameters::getInstance().regexBackward4PowerUser())
				{
					// regex upward search is disabled for non-power users:
					// regexBackwardMsgBox (:1616) — Phase 26 live (OK opens/
					// focuses the Find dialog; the search itself stays no-action).
					[_findDialog regexBackwardMsgBox];
				}
				else
				{
					op._whichDirection = (cmdID == IDM_SEARCH_FINDNEXT ? DIR_DOWN : DIR_UP);
					const std::wstring s = _findDialog.getText2search;
					FindStatus status = FSNoMessage;
					[_findDialog processFindNext:s.c_str() options:&op status:&status
					                findNextType:FINDNEXTTYPE_FINDNEXT];
					if (status == FSEndReached)
						[_findDialog setStatusbarMessage:FIND_STATUS_END_REACHED_TEXT status:FSEndReached];
					else if (status == FSTopReached)
						[_findDialog setStatusbarMessage:FIND_STATUS_TOP_REACHED_TEXT status:FSTopReached];
				}
			}
			break;
		}

		case IDM_SEARCH_SETANDFINDNEXT:
		case IDM_SEARCH_SETANDFINDPREV:
		{
			// NppCommands.cpp:1641-1676 — first time creates the dialog
			// hidden (doDialog(FIND_DLG, ..., false)); take the selection
			// into the field, force normal mode, search.
			const bool isFirstTime = !_findDialog.isCreated;
			if (isFirstTime)
				[_findDialog doDialog:FIND_DLG toShow:NO];

			const std::wstring str = [_findDialog setSearchTextWithSettings];
			if (str.empty())
				break;

			FindOption op = *_findDialog.getCurrentOptions;
			op._searchType = FindNormal;
			op._whichDirection = (cmdID == IDM_SEARCH_SETANDFINDNEXT ? DIR_DOWN : DIR_UP);

			FindStatus status = FSNoMessage;
			[_findDialog processFindNext:str.c_str() options:&op status:&status
			                findNextType:FINDNEXTTYPE_FINDNEXT];
			if (status == FSEndReached)
				[_findDialog setStatusbarMessage:FIND_STATUS_END_REACHED_TEXT status:FSEndReached];
			else if (status == FSTopReached)
				[_findDialog setStatusbarMessage:FIND_STATUS_TOP_REACHED_TEXT status:FSTopReached];
			break;
		}

		case IDM_SEARCH_VOLATILE_FINDNEXT:
		case IDM_SEARCH_VOLATILE_FINDPREV:
		{
			// NppCommands.cpp:1698-1724 — the selection, searched with a
			// fresh default FindOption (case-off/word-off/wrap/normal); the
			// dialog itself is not opened (the dialog object may be created
			// but the window stays hidden until a real Find).
			NSString *sel = [[_viewManager.editView getSelectedTextToNSString:NO selCharNumber:nil] copy];
			const std::wstring str = sel ? string2wstring(std::string([sel UTF8String])) : std::wstring();
			if (str.empty())
				break;

			FindOption op;
			op._isMatchCase = false;
			op._isWholeWord = false;
			op._isWrapAround = true;
			op._searchType = FindNormal;
			op._whichDirection = (cmdID == IDM_SEARCH_VOLATILE_FINDNEXT ? DIR_DOWN : DIR_UP);

			FindStatus status = FSNoMessage;
			[_findDialog processFindNext:str.c_str() options:&op status:&status
			                findNextType:FINDNEXTTYPE_FINDNEXT];
			if (status == FSEndReached)
				[_findDialog setStatusbarMessage:FIND_STATUS_END_REACHED_TEXT status:FSEndReached];
			else if (status == FSTopReached)
				[_findDialog setStatusbarMessage:FIND_STATUS_TOP_REACHED_TEXT status:FSTopReached];
			break;
		}

		case IDM_SEARCH_GOTONEXTFOUND:
			// NppCommands.cpp:1677 — the dialog forwards to the Finder
			// (_pFinder guard: no-op before the panel's first creation).
			[_findDialog gotoNextFoundResult:0];
			break;

		case IDM_SEARCH_GOTOPREVFOUND:
			// NppCommands.cpp:1682 — direction -1.
			[_findDialog gotoNextFoundResult:-1];
			break;

		case IDM_FOCUS_ON_FOUND_RESULTS:
		{
			// NppCommands.cpp:1688-1696 (F7) — focus already on the Search
			// results panel? back to the current edit view : else focusOn-
			// Finder. The port's GetFocus() test is the responder-chain
			// check on the panel (hasKeyboardFocus); focusOnFinder is a
			// no-op until the panel exists (the reference's _pFinder guard).
			NppSearchResultWindow *finder = _findDialog.finderPanel;
			if (finder && [finder hasKeyboardFocus])
				[_viewManager.editView grabFocus];   // switchEditViewTo(currentView())
			else
				[_findDialog focusOnFinder];
			break;
		}

		case IDM_SEARCH_GOTOLINE:
		{
			// Phase 32 — NppCommands.cpp:1904-1910: GoToLineDlg.doDialog on
			// the member object (create on first use). Tier-4 drops: the
			// isFirstTime changeDlgLang("GoToLine") localization hook and
			// the isRTL create flag (localization deferred).
			if (!_goToLineDlg)
			{
				_goToLineDlg = [[NppGoToLineDialog alloc] init];
				_goToLineDlg.viewManager = _viewManager;
			}
			[_goToLineDlg doDialog];
			break;
		}

		case IDM_SEARCH_FINDCHARINRANGE:
		{
			// Phase 29 — NppCommands.cpp:1913: FindCharsInRangeDlg.doDialog
			// on the member object (StaticDialog::display semantics).
			if (!_findCharsInRangeDlg)
			{
				_findCharsInRangeDlg = [[NppFindCharsInRangeDialog alloc] init];
				_findCharsInRangeDlg.viewManager = _viewManager;
			}
			[_findCharsInRangeDlg showDialog];
			break;
		}

		case IDM_SEARCH_CHANGED_PREV:
		case IDM_SEARCH_CHANGED_NEXT:
			// changedHistoryGoTo (Notepad_plus.cpp:9385) — marker scan +
			// wrap-around + the _muteSounds-gated beep, verbatim (Phase 31).
			[self changedHistoryGoTo:cmdID];
			break;

		case IDM_SEARCH_CLEAR_CHANGE_HISTORY:
			// clearChangesHistory (Notepad_plus.cpp:9355) — current view.
			[self clearChangesHistory:[_viewManager currentView]];
			break;

		case IDM_SEARCH_MARKALLEXT1:
		case IDM_SEARCH_MARKALLEXT2:
		case IDM_SEARCH_MARKALLEXT3:
		case IDM_SEARCH_MARKALLEXT4:
		case IDM_SEARCH_MARKALLEXT5:
		{
			// Phase 29 — NppCommands.cpp:1726-1751 "Style All Occurrences of
			// Token Using Nth Style": the selection (word-expanded at the
			// caret), FindReplaceDlg::markAll (:3377-3388) options from the
			// GUIConfig "MarkAll" chapter, whole-document scan through the
			// engine's ProcessMarkAllExt branch (FindReplaceDlg.cpp:3808-3818
			// + the :3474-3479 scope override, both in nppProcessAll/npp-
			// ProcessRange).
			const NSInteger styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				((cmdID - IDM_SEARCH_MARKALLEXT1) / 2);   // the ids step by 2
							// (menuCmdID.h:221-229), the SCE constants descend (SciLexer.h:2385-2389)
			NppEditorView *ev = _viewManager.editView;
			const NSString *text = [ev getSelectedTextToNSString:YES selCharNumber:nullptr];
			if (text.length == 0)
				break;
			const NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
			FindOption markAllOpt;
			markAllOpt._isMatchCase = nppGUI._markAllCaseSensitive;
			markAllOpt._isWholeWord = nppGUI._markAllWordOnly;
			markAllOpt._str2Search = string2wstring(std::string([text UTF8String]));
			nppProcessAll([ev nppEngine], ProcessMarkAllExt, &markAllOpt, true,
			              nullptr, nullptr, nullptr, static_cast<int>(styleID));
			break;
		}

		case IDM_SEARCH_MARKONEEXT1:
		case IDM_SEARCH_MARKONEEXT2:
		case IDM_SEARCH_MARKONEEXT3:
		case IDM_SEARCH_MARKONEEXT4:
		case IDM_SEARCH_MARKONEEXT5:
		{
			// NppCommands.cpp:1753 — verbatim (styleID = the EXT indicator
			// matching the item).
			const NSInteger styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				(cmdID - IDM_SEARCH_MARKONEEXT1);   // the EXT constants descend (SciLexer.h)
			NppEditorView *ev = _viewManager.editView;
			Sci_CharacterRangeFull range = [ev getSelection];
			if (range.cpMin == range.cpMax)
			{
				const sptr_t caretPos = [ev execute:SCI_GETCURRENTPOS];
				range.cpMin = [ev execute:SCI_WORDSTARTPOSITION withW:(uptr_t)caretPos withL:1];
				range.cpMax = [ev execute:SCI_WORDENDPOSITION withW:(uptr_t)caretPos withL:1];
			}
			if (range.cpMax > range.cpMin)
			{
				[ev execute:SCI_SETINDICATORCURRENT withW:(uptr_t)styleID];
				[ev execute:SCI_INDICATORFILLRANGE withW:(uptr_t)range.cpMin withL:(sptr_t)(range.cpMax - range.cpMin)];
			}
			break;
		}

		case IDM_SEARCH_UNMARKALLEXT1:
		case IDM_SEARCH_UNMARKALLEXT2:
		case IDM_SEARCH_UNMARKALLEXT3:
		case IDM_SEARCH_UNMARKALLEXT4:
		case IDM_SEARCH_UNMARKALLEXT5:
			// NppCommands.cpp:1786 — clearIndicator(styleID).
			[_viewManager.editView clearIndicator:(SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				((cmdID - IDM_SEARCH_UNMARKALLEXT1) / 2))];   // the ids step by 2 (:222-231),
							// the SCE constants descend (SciLexer.h:2385-2389)
			break;

		case IDM_SEARCH_CLEARALLMARKS:
		{
			// NppCommands.cpp:1858.
			NppEditorView *ev = _viewManager.editView;
			[ev clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_EXT1];
			[ev clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_EXT2];
			[ev clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_EXT3];
			[ev clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_EXT4];
			[ev clearIndicator:SCE_UNIVERSAL_FOUND_STYLE_EXT5];
			break;
		}

		case IDM_SEARCH_GONEXTMARKER1:
		case IDM_SEARCH_GONEXTMARKER2:
		case IDM_SEARCH_GONEXTMARKER3:
		case IDM_SEARCH_GONEXTMARKER4:
		case IDM_SEARCH_GONEXTMARKER5:
			[self goToNextIndicator:(SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				(cmdID - IDM_SEARCH_GONEXTMARKER1)) isWrap:true];	// :1808, EXT consts descend
			break;

		case IDM_SEARCH_GONEXTMARKER_DEF:
			[self goToNextIndicator:SCE_UNIVERSAL_FOUND_STYLE isWrap:true];	// :1813
			break;

		case IDM_SEARCH_GOPREVMARKER1:
		case IDM_SEARCH_GOPREVMARKER2:
		case IDM_SEARCH_GOPREVMARKER3:
		case IDM_SEARCH_GOPREVMARKER4:
		case IDM_SEARCH_GOPREVMARKER5:
			[self goToPreviousIndicator:(SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				(cmdID - IDM_SEARCH_GOPREVMARKER1)) isWrap:true];	// :1833, EXT consts descend
			break;

		case IDM_SEARCH_GOPREVMARKER_DEF:
			[self goToPreviousIndicator:SCE_UNIVERSAL_FOUND_STYLE isWrap:true];	// :1838
			break;

		case IDM_SEARCH_STYLE1TOCLIP:
		case IDM_SEARCH_STYLE2TOCLIP:
		case IDM_SEARCH_STYLE3TOCLIP:
		case IDM_SEARCH_STYLE4TOCLIP:
		case IDM_SEARCH_STYLE5TOCLIP:
			// NppCommands.cpp:1868 — markedTextToClipboard(EXTn).
			[_viewManager.editView markedTextToClipboard:(SCE_UNIVERSAL_FOUND_STYLE_EXT1 -
				(cmdID - IDM_SEARCH_STYLE1TOCLIP)) doAll:NO];   // EXT consts descend
			break;

		case IDM_SEARCH_ALLSTYLESTOCLIP:
			[_viewManager.editView markedTextToClipboard:-1 doAll:YES];	// :1893
			break;

		case IDM_SEARCH_MARKEDTOCLIP:
			[_viewManager.editView markedTextToClipboard:SCE_UNIVERSAL_FOUND_STYLE doAll:NO];	// :1898
			break;

		case IDM_SEARCH_GOTOMATCHINGBRACE:
		case IDM_SEARCH_SELECTMATCHINGBRACES:
		{
			// NppCommands.cpp:1948 — verbatim.
			intptr_t braceAtCaret = -1;
			intptr_t braceOpposite = -1;
			[self findMatchingBracePos:&braceAtCaret opposite:&braceOpposite];

			if (braceOpposite != -1)
			{
				NppEditorView *ev = _viewManager.editView;
				if (cmdID == IDM_SEARCH_GOTOMATCHINGBRACE)
					[ev execute:SCI_GOTOPOS withW:(uptr_t)braceOpposite];
				else
					[ev execute:SCI_SETSEL
					          withW:(uptr_t)std::min<intptr_t>(braceAtCaret, braceOpposite)
					          withL:(sptr_t)(std::max<intptr_t>(braceAtCaret, braceOpposite) + 1)]; // +1 so the ending brace is included

				// Update Scintilla's knowledge about what column the caret is
				// in, so that if user does up/down arrow as first navigation
				// after the brace-match operation, the caret doesn't jump to
				// an unexpected column.
				[ev execute:SCI_CHOOSECARETX];
			}
			break;
		}

		case IDM_SEARCH_TOGGLE_BOOKMARK:
			[self bookmarkToggle:-1];	// :1970 (Notepad_plus.h:580)
			break;

		case IDM_SEARCH_NEXT_BOOKMARK:
			[self bookmarkNext:true];	// :1974
			break;

		case IDM_SEARCH_PREV_BOOKMARK:
			[self bookmarkNext:false];	// :1978
			break;

		case IDM_SEARCH_CLEAR_BOOKMARKS:
			[_viewManager.editView execute:SCI_MARKERDELETEALL withW:MARK_BOOKMARK];	// :1982
			break;

		case IDM_SEARCH_CUTMARKEDLINES:
		{
			// NppCommands.cpp:2393 → cutMarkedLines (Notepad_plus.cpp).
			NppEditorView *ev = _viewManager.editView;
			const intptr_t lastLine = [ev lastZeroBasedLineNumber];
			std::wstring globalStr = L"";

			[ev beginUndoAction];
			for (intptr_t i = lastLine ; i >= 0 ; i--)
			{
				if ([self bookmarkPresent:i])
				{
					std::wstring currentStr = [self getMarkedLine:(size_t)i] + globalStr;
					globalStr = currentStr;

					[self deleteMarkedline:(size_t)i];
				}
			}
			[ev endUndoAction];
			nppStr2Clipboard(globalStr);
			break;
		}

		case IDM_SEARCH_COPYMARKEDLINES:
		{
			// copyMarkedLines — verbatim.
			NppEditorView *ev = _viewManager.editView;
			std::wstring globalStr = L"";
			for (intptr_t i = [ev lastZeroBasedLineNumber]; i >= 0; i--)
			{
				if ([self bookmarkPresent:i])
				{
					std::wstring currentStr = [self getMarkedLine:(size_t)i] + globalStr;
					globalStr = currentStr;
				}
			}
			nppStr2Clipboard(globalStr);
			break;
		}

		case IDM_SEARCH_PASTEMARKEDLINES:
		{
			// pasteToMarkedLines — CF_UNICODETEXT read maps to the
			// NSPasteboard string.
			NSString *clip = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
			if (!clip)
				break;
			const std::wstring clipboardStr = string2wstring(clip.UTF8String ?: "");

			NppEditorView *ev = _viewManager.editView;
			const intptr_t lastLine = [ev lastZeroBasedLineNumber];

			[ev beginUndoAction];
			for (intptr_t i = lastLine; i >= 0; i--)
			{
				if ([self bookmarkPresent:i])
					[self replaceMarkedline:(size_t)i str:clipboardStr];
			}
			[ev endUndoAction];
			break;
		}

		case IDM_SEARCH_DELETEMARKEDLINES:
		case IDM_SEARCH_DELETEUNMARKEDLINES:
		{
			// deleteMarkedLines(isMarked) — verbatim.
			const bool isMarked = cmdID == IDM_SEARCH_DELETEMARKEDLINES;
			NppEditorView *ev = _viewManager.editView;
			const intptr_t lastLine = [ev lastZeroBasedLineNumber];

			[ev beginUndoAction];
			for (intptr_t i = lastLine; i >= 0; i--)
			{
				if ([self bookmarkPresent:i] == isMarked)
					[self deleteMarkedline:(size_t)i];
			}
			[ev endUndoAction];
			break;
		}

		case IDM_SEARCH_INVERSEMARKS:
		{
			// inverseMarks — verbatim.
			NppEditorView *ev = _viewManager.editView;
			const intptr_t lastLine = [ev lastZeroBasedLineNumber];
			for (intptr_t i = 0; i <= lastLine; ++i)
			{
				if ([self bookmarkPresent:i])
					[self bookmarkDelete:(size_t)i];
				else
					[self bookmarkAdd:i];
			}
			break;
		}

		// ---- View menu (Phase 13, NppCommands.cpp:2417-2930 + 1300-1420 +
		// 3540-3550) --------------------------------------------------------

		case IDM_VIEW_ALWAYSONTOP:
		{
			// NppCommands.cpp:2417 — SetWindowPos HWND_TOPMOST/NOTOPMOST maps
			// to the NSWindow level (documented Tier-2 mapping).
			const BOOL onTop = _window.level != NSFloatingWindowLevel;
			_window.level = onTop ? NSFloatingWindowLevel : NSNormalWindowLevel;
			break;
		}

		case IDM_VIEW_FULLSCREENTOGGLE:
		{
			// NppCommands.cpp:2483 — the guard is live since Phase 104:
			// Distraction Free composes the reference's own full-screen, so
			// while it is on, this command is inert. NSWindow's own
			// full-screen mechanism remains the native equivalent of
			// Windows' fullScreenToggle() (WS_EX style dance) — the Phase-45
			// mapping, unchanged.
			if (!_beforeSpecialView._isDistractionFree)
				[_window toggleFullScreen:nil];
			break;
		}

		case IDM_VIEW_POSTIT:
			// NppCommands.cpp:2490 — inert while Distraction Free is on;
			// Distraction Free composes Post-It (see distractionFreeToggle).
			if (!_beforeSpecialView._isDistractionFree)
				[self postItToggle];
			break;

		case IDM_VIEW_DISTRACTIONFREE:
		{
			// NppCommands.cpp:2496-2502 — the guard, verbatim: the command
			// toggles only when all three states agree. The port reads the
			// reference's own full-screen state off the window on the "off"
			// side: the reference blocks Distraction Free while its custom
			// full-screen is on, and this port's full-screen is NSWindow's
			// (the Phase-45 mapping), so NSWindow.isFullScreen is that state
			// here.
			if ((_beforeSpecialView._isDistractionFree && _beforeSpecialView._isFullScreen && _beforeSpecialView._isPostIt) ||
				(!_beforeSpecialView._isDistractionFree && !_beforeSpecialView._isFullScreen && !_beforeSpecialView._isPostIt && !((_window.styleMask & NSWindowStyleMaskFullScreen) != 0)))
				[self distractionFreeToggle];
			break;
		}

		case IDM_VIEW_IN_FIREFOX:
		case IDM_VIEW_IN_CHROME:
		case IDM_VIEW_IN_EDGE:
		case IDM_VIEW_IN_IE:
		{
			// NppCommands.cpp:2504 — the HKLM "App Paths" lookup maps to the
			// bundle identifier of the named browser (Tier-2 native mapping);
			// the missing-browser branch is the same message box.
			Buffer *curBuf = [_viewManager.editView getCurrentBuffer];
			if (curBuf->isUntitled())
				break;

			NSString *bundleId = nil;
			if (cmdID == IDM_VIEW_IN_FIREFOX)      bundleId = @"org.mozilla.firefox";
			else if (cmdID == IDM_VIEW_IN_CHROME)  bundleId = @"com.google.Chrome";
			else if (cmdID == IDM_VIEW_IN_EDGE)    bundleId = @"com.microsoft.edgemac";
			else                                   bundleId = @"com.microsoft.InternetExplorer";

			NSString *path = [NSString stringWithUTF8String:wstring2string(curBuf->getFullPathName()).c_str()];
			NSURL *url = [NSURL fileURLWithPath:path];

			NSWorkspace *ws = NSWorkspace.sharedWorkspace;
			NSURL *appURL = [ws URLForApplicationWithBundleIdentifier:bundleId];
			if (appURL)
			{
				NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
				cfg.arguments = @[path];
				cfg.activates = YES;
				[ws openURLs:@[url] withApplicationAtURL:appURL configuration:cfg
					completionHandler:^(NSRunningApplication *app, NSError *error) { (void)app; (void)error; }];
			}
			else
			{
				// The Windows Edge branch falls back to the UWP shell: path;
				// with no WinRT on macOS all four browsers share the "not
				// found" box (documented delta).
				[self messageBoxOk:@"Application cannot be found in your system."
				             title:@"View Current File in Browser"];
			}
			break;
		}

		case IDM_VIEW_TAB_SPACE:
		{
			// NppCommands.cpp:2573 — the menu check is the state source on
			// Windows; here validateMenuItem: derives the check from the same
			// view query staticCheckMenuAndTB uses, so toggling off the query
			// is the identical round trip. The IDM_VIEW_ALL_CHARACTERS
			// re-check needs no call (validateMenuItem: recomputes it).
			const BOOL isChecked = ![_viewManager.editView isShownSpaceAndTab];
			[_viewManager.mainEditor showWSAndTab:isChecked];
			[_viewManager.subEditor showWSAndTab:isChecked];
			nppSharedSvp()._whiteSpaceShow = isChecked ? YES : NO;
			break;
		}

		case IDM_VIEW_EOL:
		{
			// NppCommands.cpp:2591 — verbatim.
			const BOOL isChecked = ![_viewManager.editView isShownEol];
			[_viewManager.mainEditor showEOL:isChecked];
			[_viewManager.subEditor showEOL:isChecked];
			nppSharedSvp()._eolShow = isChecked ? YES : NO;
			break;
		}

		case IDM_VIEW_NPC:
		{
			// NppCommands.cpp:2609 — svp flag first: showNpc's
			// setNpcAndCcUniEOL reads it. findReplaceDlg.updateFinderScintilla-
			// ForNpc joins Phase 25.
			const BOOL isChecked = ![_viewManager.editView isShownNpc];
			nppSharedSvp()._npcShow = isChecked ? YES : NO;
			[_viewManager.mainEditor showNpc:isChecked];
			[_viewManager.subEditor showNpc:isChecked];
			break;
		}

		case IDM_VIEW_NPC_CCUNIEOL:
		{
			// NppCommands.cpp:2632 — verbatim incl. the ErrorList /
			// EscapeSequence ANSI-control-sequence style visibility.
			const BOOL isChecked = ![_viewManager.editView isShownCcUniEol];
			nppSharedSvp()._ccUniEolShow = isChecked ? YES : NO;
			[_viewManager.mainEditor showCcUniEol:isChecked];
			[_viewManager.subEditor showCcUniEol:isChecked];

			NppEditorView *pViews[] = { _viewManager.mainEditor, _viewManager.subEditor };
			for (NppEditorView *pView : pViews)
			{
				Buffer *pBuf = [pView getCurrentBuffer];
				// ErrorList and EscapeSequence both need to set visiblity of ANSI control sequences based on View setting
				if (pBuf->getLangType() == L_ERRORLIST)
				{
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ withL:(sptr_t)isChecked];
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ_UNKNOWN withL:(sptr_t)isChecked];
				}
				else if (pBuf->getLangType() == L_ESCSEQ)
				{
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_IDENTIFIER withL:(sptr_t)isChecked];
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_UNKNOWN withL:(sptr_t)isChecked];
				}
			}
			break;
		}

		case IDM_VIEW_ALL_CHARACTERS:
		{
			// NppCommands.cpp:2672 — the four sub-flags + both views + the
			// lexer style visibility walk, verbatim.
			const BOOL isChecked = ![_viewManager.editView isShownNpc] ||
			                       ![_viewManager.editView isShownCcUniEol] ||
			                       ![_viewManager.editView isShownSpaceAndTab] ||
			                       ![_viewManager.editView isShownEol] ? YES : NO;

			ScintillaViewParams &svp = nppSharedSvp();
			svp._whiteSpaceShow = isChecked ? YES : NO;
			svp._eolShow = isChecked ? YES : NO;
			svp._npcShow = isChecked ? YES : NO;
			svp._ccUniEolShow = isChecked ? YES : NO;

			[_viewManager.mainEditor showInvisibleChars:isChecked];
			[_viewManager.subEditor showInvisibleChars:isChecked];

			NppEditorView *pViews[] = { _viewManager.mainEditor, _viewManager.subEditor };
			for (NppEditorView *pView : pViews)
			{
				Buffer *pBuf = [pView getCurrentBuffer];
				// ErrorList and EscapeSequence both need to set visiblity of ANSI control sequences based on View setting
				if (pBuf->getLangType() == L_ERRORLIST)
				{
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ withL:(sptr_t)isChecked];
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ_UNKNOWN withL:(sptr_t)isChecked];
				}
				else if (pBuf->getLangType() == L_ESCSEQ)
				{
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_IDENTIFIER withL:(sptr_t)isChecked];
					[pView execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_UNKNOWN withL:(sptr_t)isChecked];
				}
			}
			break;
		}

		case IDM_VIEW_INDENT_GUIDE:
		{
			// NppCommands.cpp:2714 — the toggle reads the active view, then
			// both views get the new state and svp records it.
			[_viewManager.mainEditor showIndentGuideLine:![_viewManager.editView isShownIndentGuide]];
			[_viewManager.subEditor showIndentGuideLine:![_viewManager.editView isShownIndentGuide]];
			nppSharedSvp()._indentGuideLineShow = [_viewManager.editView isShownIndentGuide] ? YES : NO;
			break;
		}

		case IDM_VIEW_WRAP:
		{
			// NppCommands.cpp:2726 — ViewMoveAtWrappingDisableFix: saving the
			// view position before disabling wrap needs no extra restore hook
			// here (the SCN_PAINTED wrap-restore join is Phase 16+).
			const BOOL isWrapped = ![_viewManager.editView isWrap];
			if (!isWrapped)
			{
				[_viewManager.mainEditor saveCurrentPos];
				[_viewManager.subEditor saveCurrentPos];
			}
			[_viewManager.mainEditor wrap:isWrapped];
			[_viewManager.subEditor wrap:isWrapped];
			nppSharedSvp()._doWrap = isWrapped ? YES : NO;
			// NppCommands.cpp:2745-2749 — the map goes back to full width and is
			// then re-sized to the wrap ratio (the same pair launchDocMap runs).
			[self docMapWrapRefresh];
			break;
		}

		case IDM_VIEW_WRAP_SYMBOL:
		{
			// NppCommands.cpp:2752 — verbatim.
			[_viewManager.mainEditor showWrapSymbol:![_viewManager.editView isWrapSymbolVisible]];
			[_viewManager.subEditor showWrapSymbol:![_viewManager.editView isWrapSymbolVisible]];
			nppSharedSvp()._wrapSymbolShow = [_viewManager.editView isWrapSymbolVisible] ? YES : NO;
			break;
		}

		case IDM_VIEW_HIDELINES:
			[_viewManager.editView hideLines];	// NppCommands.cpp:2764
			break;

		case IDM_VIEW_ZOOMIN:
			[_viewManager.editView execute:SCI_ZOOMIN];	// NppCommands.cpp:2768
			[_viewManager syncZoom];
			break;

		case IDM_VIEW_ZOOMOUT:
			[_viewManager.editView execute:SCI_ZOOMOUT];	// :2773
			[_viewManager syncZoom];
			break;

		case IDM_VIEW_ZOOMRESTORE:
			//Zoom factor of 0 points means default view
			[_viewManager.editView execute:SCI_SETZOOM withW:0];	// :2778
			[_viewManager syncZoom];
			break;

		case IDM_VIEW_SYNSCROLLV:
			[_viewManager toggleSynScrollV];	// NppCommands.cpp:2797
			break;

		case IDM_VIEW_SYNSCROLLH:
			[_viewManager toggleSynScrollH];	// :2815
			break;

		case IDM_VIEW_FOLD_CURRENT:
		case IDM_VIEW_UNFOLD_CURRENT:
		{
			// NppCommands.cpp:2429 — the auto-toggle preference
			// (_enableFoldCmdToggable) picks the direction from the current
			// fold state.
			const BOOL isToggleEnabled =
				NppParameters::getInstance().getNppGUI()._enableFoldCmdToggable ? YES : NO;
			BOOL mode = (cmdID == IDM_VIEW_FOLD_CURRENT) ? fold_collapse : fold_expand;

			if (isToggleEnabled)
			{
				const BOOL isFolded = [_viewManager.editView isCurrentLineFolded];
				mode = isFolded ? fold_expand : fold_collapse;
			}

			[_viewManager.editView foldCurrentPos:mode];
			break;
		}

		case IDM_VIEW_FOLDALL:
		case IDM_VIEW_UNFOLDALL:
		{
			// NppCommands.cpp:2447 — the _isFolding re-entrancy guard exists
			// so the doc map / panels ignore the fold notifications; the port
			// has no such consumer yet (the map is driven from here, not from a
			// notification), so the walk runs directly.
			const BOOL doCollapse = (cmdID == IDM_VIEW_FOLDALL) ? fold_collapse : fold_expand;
			[_viewManager.editView foldAll:doCollapse];
			// NppCommands.cpp:2449-2452 — the same flag goes to the map: the
			// reference hands `doCollapse` to both foldAll calls, with no
			// visibility guard, so a hidden map is folded too and reopening it
			// shows the folded document.
			[self docMapFoldAll:doCollapse ? YES : NO];
			break;
		}

		case IDM_VIEW_FOLD_1:
		case IDM_VIEW_FOLD_2:
		case IDM_VIEW_FOLD_3:
		case IDM_VIEW_FOLD_4:
		case IDM_VIEW_FOLD_5:
		case IDM_VIEW_FOLD_6:
		case IDM_VIEW_FOLD_7:
		case IDM_VIEW_FOLD_8:
			[_viewManager.editView foldLevel:(int)(cmdID - IDM_VIEW_FOLD - 1) expand:fold_collapse];	// :2456
			break;

		case IDM_VIEW_UNFOLD_1:
		case IDM_VIEW_UNFOLD_2:
		case IDM_VIEW_UNFOLD_3:
		case IDM_VIEW_UNFOLD_4:
		case IDM_VIEW_UNFOLD_5:
		case IDM_VIEW_UNFOLD_6:
		case IDM_VIEW_UNFOLD_7:
		case IDM_VIEW_UNFOLD_8:
			[_viewManager.editView foldLevel:(int)(cmdID - IDM_VIEW_UNFOLD - 1) expand:fold_expand];	// :2466
			break;

		// ---- Tab submenu (NppCommands.cpp:1307-1443, 3540-3550) ------------

		case IDM_VIEW_TAB_COLOUR_NONE:
		case IDM_VIEW_TAB_COLOUR_1:
		case IDM_VIEW_TAB_COLOUR_2:
		case IDM_VIEW_TAB_COLOUR_3:
		case IDM_VIEW_TAB_COLOUR_4:
		case IDM_VIEW_TAB_COLOUR_5:
		{
			// NppCommands.cpp:1307 — color_id = (id - COLOUR_NONE) - 1 (NONE ->
			// -1 removes the colour); applied to the ACTIVE view's current tab
			// buffer (DocTabView::setIndividualTabColour -> Buffer::setDocColorID).
			// NppCommands.cpp:1320-1323 — _pDocumentListPanel->setItemColor
			// (Phase 46).
			const int color_id = (int)((cmdID - IDM_VIEW_TAB_COLOUR_NONE) - 1);
			const int current_index = _viewManager.docTab->getCurrentTabIndex();
			BufferID buffer_id = _viewManager.docTab->getBufferByIndex((size_t)current_index);
			Buffer *buf = MainFileManager.getBufferByID(buffer_id);
			if (buf)
				buf->setDocColorId(color_id);
			// :1320-1323 — setItemColor runs even for a null buffer, like the
			// reference's unconditional call (Panel::setItemColor finds the
			// rows by buffer_id itself).
			[self docListUpdateColor:buffer_id];
			break;
		}

		case IDM_VIEW_TAB1:
		case IDM_VIEW_TAB2:
		case IDM_VIEW_TAB3:
		case IDM_VIEW_TAB4:
		case IDM_VIEW_TAB5:
		case IDM_VIEW_TAB6:
		case IDM_VIEW_TAB7:
		case IDM_VIEW_TAB8:
		case IDM_VIEW_TAB9:
		{
			// NppCommands.cpp:1327 — index is 0-based from IDM_VIEW_TAB1; no
			// buffer at that index selects the very last tab instead.
			const int index = (int)cmdID - IDM_VIEW_TAB1;
			NppDocTabModel *pDocTab = [_viewManager docTab];
			BufferID buf = pDocTab->getBufferByIndex(static_cast<size_t>(index));
			if (buf == BUFFER_INVALID)
			{
				const int last_index = static_cast<int>(pDocTab->nbItem()) - 1;
				if (last_index > 0)
					[_viewManager switchToFile:pDocTab->getBufferByIndex(static_cast<size_t>(last_index))];
			}
			else
			{
				[_viewManager switchToFile:buf];
			}
			break;
		}

		case IDM_VIEW_TAB_START:
		case IDM_VIEW_TAB_END:
		{
			// NppCommands.cpp:1355 — verbatim.
			NppDocTabModel *pDocTab = [_viewManager docTab];
			size_t index = cmdID == IDM_VIEW_TAB_START ? 0 : pDocTab->nbItem() - 1;
			[_viewManager switchToFile:pDocTab->getBufferByIndex(index)];
			break;
		}

		case IDM_VIEW_TAB_NEXT:
		{
			// NppCommands.cpp:1363 — verbatim (loop around at the end).
			NppDocTabModel *pDocTab = [_viewManager docTab];
			const int current_index = pDocTab->getCurrentTabIndex();
			const int last_index = static_cast<int>(pDocTab->nbItem()) - 1;
			if (current_index < last_index)
				[_viewManager switchToFile:pDocTab->getBufferByIndex(static_cast<size_t>(current_index + 1))];
			else
				[_viewManager switchToFile:pDocTab->getBufferByIndex(0)]; // Loop around.
			break;
		}

		case IDM_VIEW_TAB_PREV:
		{
			// NppCommands.cpp:1378 — verbatim (loop around at the start).
			NppDocTabModel *pDocTab = [_viewManager docTab];
			const int current_index = pDocTab->getCurrentTabIndex();
			if (current_index > 0)
				[_viewManager switchToFile:pDocTab->getBufferByIndex(static_cast<size_t>(current_index - 1))];
			else
			{
				const int last_index = static_cast<int>(pDocTab->nbItem()) - 1;
				[_viewManager switchToFile:pDocTab->getBufferByIndex(static_cast<size_t>(last_index))]; // Loop around.
			}
			break;
		}

		case IDM_VIEW_TAB_MOVEFORWARD:
		case IDM_VIEW_TAB_MOVEBACKWARD:
		{
			// NppCommands.cpp:1393 — Windows reads both TCITEMs, refuses the
			// move across a pin boundary and shifts the pair with SETITEM
			// pairs; NppDocTabModel::exchangeTabItemData is the same move
			// (adjacent, so identical to the drag-reorder rotation), and the
			// pin check + move + new active index are 1:1 (the model re-checks
			// the boundary like the Windows TabBar.cpp helper does).
			// NPPM_INTERNAL_DOCORDERCHANGED (NppCommands.cpp:1441) — both its
			// halves (the Document List update and the NPPN_DOCORDERCHANGED
			// notify) ride -docListUpdateTabOrder below.
			NppDocTabModel *pDocTab = [_viewManager docTab];
			const int currentTabIndex = pDocTab->getCurrentTabIndex();
			const int lastTabIndex = static_cast<int>(pDocTab->nbItem()) - 1;
			int newTabIndex = currentTabIndex;

			if (cmdID == IDM_VIEW_TAB_MOVEFORWARD)
			{
				if (currentTabIndex >= lastTabIndex)
					break;
				++newTabIndex;
			}
			else
			{
				if (currentTabIndex < 1)
					break;
				--newTabIndex;
			}

			Buffer *chosenBuf = MainFileManager.getBufferByID(pDocTab->getBufferByIndex(static_cast<size_t>(currentTabIndex)));
			Buffer *shiftBuf = MainFileManager.getBufferByID(pDocTab->getBufferByIndex(static_cast<size_t>(newTabIndex)));
			if (chosenBuf->isPinned() != shiftBuf->isPinned())
				break;

			pDocTab->exchangeTabItemData(currentTabIndex, newTabIndex);
			// NppCommands.cpp:1441 — NPPM_INTERNAL_DOCORDERCHANGED after the
			// move: the Document List and the NPPN_DOCORDERCHANGED notify both
			// ride -docListUpdateTabOrder (Phase 46 + 64).
			[self docListUpdateTabOrder];
			break;
		}

		case IDM_VIEW_GOTO_START:
		{
			[_viewManager docTab]->tabToStart();	// NppCommands.cpp:3541
			// The reference's tabToStart loop posts NPPM_INTERNAL_
			// DOCORDERCHANGED per swap (TabBar.cpp:1938); one updateTabOrder
			// after the rotation lands the same order (Phase 46).
			[self docListUpdateTabOrder];
			break;
		}

		case IDM_VIEW_GOTO_END:
		{
			[_viewManager docTab]->tabToEnd();		// :3545
			[self docListUpdateTabOrder];			// see GOTO_START above
			break;
		}

		case IDM_PINTAB:
		{
			// NppCommands.cpp:4296 — the menu command synthesizes a
			// TCN_TABPINNED for the CURRENT tab of the active view; the
			// handler (NppNotification.cpp:890) moves the tab to the pinned/
			// unpinned end and flips the flag — same body the tab-bar pin
			// button takes (AppDelegate tabBar:didTogglePinTab:).
			NppDocTabModel *pDocTab = [_viewManager docTab];
			const int index = pDocTab->getCurrentTabIndex();
			Buffer *buf = MainFileManager.getBufferByID(pDocTab->getBufferByIndex((size_t)index));
			if (!buf)
				break;
			const bool isPinned = buf->isPinned();
			if (!isPinned)
				pDocTab->tabToStart(index);
			else
				pDocTab->tabToEnd(index);
			buf->setPinned(!isPinned);
			// NPPM_INTERNAL_DOCORDERCHANGED — the tabToStart/tabToEnd loops
			// post it per swap in the reference (TabBar.cpp:1938); one call
			// after the rotation is equivalent (Phase 46).
			[self docListUpdateTabOrder];
			// tabToStart/tabToEnd end with setActiveTab (TabBar.cpp:501/520),
			// which fires TCN_SELCHANGE → activateBuffer: the moved tab
			// becomes the active document. tabToStart returns early (no
			// setActiveTab) when the tab is already at 0; tabToEnd always
			// reaches it, so the activation is conditional on the same.
			const bool setActive = isPinned || index > 0;
			if (setActive && pDocTab->activeBuffer() != BUFFER_INVALID)
				[_viewManager activateBuffer:pDocTab->activeBuffer() whichOne:[_viewManager currentView]];
			break;
		}

		case IDM_VIEW_SUMMARY:
		{
			// NppCommands.cpp:2836-2912 — verbatim port: the file's own
			// facts when it has one, the document's counts always, one
			// localized box. The reference's darkMessageBoxW is the port's
			// messageBoxOk:title: (NSAlert follows the app's appearance, so
			// the dark-mode box the reference themes is the box the port
			// draws); its getLocalizedStrFromID is nppLocalizedStr, the same
			// seam Buffer.cpp's tab titles go through.
			Buffer *curBuf = [_viewManager.editView getCurrentBuffer];
			int64_t fileLen = curBuf->getFileLength();

			// localization for summary date
			NativeLangSpeaker *pNativeSpeaker = NppParameters::getInstance().getNativeLangSpeaker();
			if (pNativeSpeaker)
			{
				std::wstring characterNumber = L"";

				if (fileLen != -1)
				{
					std::wstring filePathLabel = nppLocalizedStr(L"summary-filepath", L"Full file path: ");
					std::wstring fileCreateTimeLabel = nppLocalizedStr(L"summary-filecreatetime", L"Created: ");
					std::wstring fileModifyTimeLabel = nppLocalizedStr(L"summary-filemodifytime", L"Modified: ");

					characterNumber += filePathLabel;
					characterNumber += curBuf->getFullPathName();
					characterNumber += L"\r";

					characterNumber += fileCreateTimeLabel;
					characterNumber += curBuf->getFileTime(Buffer::ft_created);
					characterNumber += L"\r";

					characterNumber += fileModifyTimeLabel;
					characterNumber += curBuf->getFileTime(Buffer::ft_modified);
					characterNumber += L"\r";
				}
				std::wstring nbCharLabel = nppLocalizedStr(L"summary-nbchar", L"Characters (without line endings): ");
				std::wstring nbWordLabel = nppLocalizedStr(L"summary-nbword", L"Words: ");
				std::wstring nbLineLabel = nppLocalizedStr(L"summary-nbline", L"Lines: ");
				std::wstring nbByteLabel = nppLocalizedStr(L"summary-nbbyte", L"Document length: ");
				std::wstring nbSelLabel1 = nppLocalizedStr(L"summary-nbsel1", L" selected characters (");
				std::wstring nbSelLabel2 = nppLocalizedStr(L"summary-nbsel2", L" bytes) in ");
				std::wstring nbRangeLabel = nppLocalizedStr(L"summary-nbrange", L" ranges");

				UniMode um = curBuf->getUnicodeMode();
				size_t nbChar = [self getCurrentDocCharCount:um];
				int nbWord = [self wordCount];
				size_t nbLine = (size_t)[_viewManager.editView execute:SCI_GETLINECOUNT];
				size_t nbByte = (size_t)[_viewManager.editView execute:SCI_GETLENGTH];
				size_t nbSel = [self getSelectedCharNumber:um];
				size_t nbSelByte = [self getSelectedBytes];
				size_t nbRange = [self getSelectedAreas];

				characterNumber += nbCharLabel;
				characterNumber += commafyInt(nbChar).c_str();
				characterNumber += L"\r";

				characterNumber += nbWordLabel;
				characterNumber += commafyInt(nbWord).c_str();
				characterNumber += L"\r";

				characterNumber += nbLineLabel;
				characterNumber += commafyInt(nbLine).c_str();
				characterNumber += L"\r";

				characterNumber += nbByteLabel;
				characterNumber += commafyInt(nbByte).c_str();
				characterNumber += L"\r";

				characterNumber += commafyInt(nbSel).c_str();
				characterNumber += nbSelLabel1;
				characterNumber += commafyInt(nbSelByte).c_str();
				characterNumber += nbSelLabel2;
				characterNumber += commafyInt(nbRange).c_str();
				characterNumber += nbRangeLabel;
				characterNumber += L"\r";

				std::wstring summaryLabel = nppLocalizedStr(L"summary", L"Summary");

				[self messageBoxOk:NppNSStringFromW(characterNumber)
							 title:NppNSStringFromW(summaryLabel)];
			}
		}
		break;

		case IDM_VIEW_DOC_MAP:
		{
			// NppCommands.cpp:1249-1270 — the toggle. The close branch needs
			// BOTH hops: display(false) hides the panel but, because
			// DocumentMap::display's override calls _vzDlg.display() with no
			// argument (documentMap.h:110-113), it does not hide the view-zone
			// overlay — vzDlgDisplay(false) (:1254) is what does. Then the
			// menu AND the toolbar check go off (the toolbar has a docMap
			// button, NppToolbarView.mm's "docMap" entry). The open branch
			// checks AFTER the launch, and only if the panel exists — the
			// reference's `if (_pDocMap)` guards the early-out its launch can
			// take (isTransparentAvailable, Tier-4 here).
			if (_docMap != nil && !_docMap.isClosed)
			{
				[_docMap display:NO];
				[_docMap vzDlgDisplay:NO];
				_docMap.isClosed = YES;
				_docMapMenuChecked = NO;
			}
			else
			{
				[self launchDocMap];
				if (_docMap != nil)
				{
					_docMapMenuChecked = YES;
					_docMap.isClosed = NO;
				}
			}
			break;
		}

		case IDM_VIEW_PROJECT_PANEL_1:
		case IDM_VIEW_PROJECT_PANEL_2:
		case IDM_VIEW_PROJECT_PANEL_3:
		{
			// NppCommands.cpp:1167-1197 — the three independent toggles. The
			// first command for a panel launches it; afterwards isClosed() (not
			// isVisible()) decides, and closing asks the panel for its unsaved
			// workspace first: a Cancelled prompt leaves the panel open and
			// checked. This is also the DMN_CLOSE hop (ProjectPanel.cpp:671-677)
			// — the panel's close button posts the same command.
			const NSInteger idx = cmdID - IDM_VIEW_PROJECT_PANEL_1;
			NppProjectPanel *panel = _projectPanels[idx];
			if (panel == nil)
			{
				[self launchProjectPanel:cmdID panelIndex:idx];
			}
			else if (!panel.isClosed)
			{
				if ([panel checkIfNeedSave])
				{
					// IsChild(panel, GetFocus()) → SetFocus(_pEditView) — the
					// keyboard focus is only pulled back to the editor when the
					// panel held it (Tier-3: see ownsKeyboardFocus).
					if ([panel ownsKeyboardFocus])
					{
						NppEditorView *ev = [_viewManager editView];
						if (ev != nil)
							[[ev editorContentView].window makeFirstResponder:[ev editorContentView]];
					}
					[panel display:NO];
					panel.isClosed = YES;
					_projectPanelMenuChecked[idx] = NO;
					[self checkProjectMenuItem];
				}
			}
			else
			{
				[self launchProjectPanel:cmdID panelIndex:idx];
			}
			break;
		}

		case IDM_VIEW_SWITCHTO_PROJECT_PANEL_1:
		case IDM_VIEW_SWITCHTO_PROJECT_PANEL_2:
		case IDM_VIEW_SWITCHTO_PROJECT_PANEL_3:
		{
			// NppCommands.cpp:1199-1207 — Switch To never closes: it always
			// takes the launch path (which re-runs openWorkSpace on a live
			// panel), with the panel's own command id.
			const NSInteger idx = cmdID - IDM_VIEW_SWITCHTO_PROJECT_PANEL_1;
			[self launchProjectPanel:IDM_VIEW_PROJECT_PANEL_1 + idx panelIndex:idx];
			break;
		}

		case IDM_VIEW_FILEBROWSER:
		case IDM_VIEW_SWITCHTO_FILEBROWSER:
		{
			// NppCommands.cpp:1211-1247 — the shared toggle/Switch-To pair.
			// The first launch reads config.xml's roots (fromScratch = true, so
			// a stale tree is wiped first) and the remembered selected item.
			// Afterwards the two commands differ only in the close half: Switch
			// To never closes, it falls through to the re-open branch, which
			// relaunches the display without grabbing focus (the reference has
			// no grabFocus here, unlike Function List's Switch-To at :1275).
			// This is also the DMN_CLOSE hop (fileBrowser.cpp:571-574): the
			// panel's close button posts IDM_VIEW_FILEBROWSER, and the branch
			// above then hides it and clears the menu/toolbar check.
			if (_fileBrowser == nil)   // first launch, check in params to open folders
			{
				NppParameters &nppParam = NppParameters::getInstance();
				std::vector<std::wstring> dummy;   // use nppParam.getFileBrowserRoots() instead
				[self launchFileBrowser:dummy
				       selectedItemPath:nppParam.getFileBrowserSelectedItemPath()
				           fromScratch:YES
				                 roots:&nppParam.getFileBrowserRoots()];
				if (_fileBrowser != nil)
				{
					_fileBrowserMenuChecked = YES;
					_fileBrowser.isClosed = NO;
				}
			}
			else
			{
				if (!_fileBrowser.isClosed && cmdID != IDM_VIEW_SWITCHTO_FILEBROWSER)
				{
					[_fileBrowser display:NO];
					_fileBrowser.isClosed = YES;
					_fileBrowserMenuChecked = NO;
				}
				else
				{
					std::vector<std::wstring> dummy;
					[self launchFileBrowser:dummy selectedItemPath:std::wstring()
					           fromScratch:NO roots:nullptr];
					_fileBrowserMenuChecked = YES;
					_fileBrowser.isClosed = NO;
				}
			}
			break;
		}

		case IDM_VIEW_SWITCHTO_FUNC_LIST:
		{
			// NppCommands.cpp:1271-1286 — a visible panel only takes the focus,
			// a hidden one is launched first (and counts as reopened, so the
			// menu/toolbar check goes on).
			if (_funcList != nil && _funcList.isVisible)
			{
				[_funcList grabFocus];
			}
			else
			{
				_funcListMenuChecked = YES;
				[self launchFunctionList];
				_funcList.isClosed = NO;
			}
			break;
		}

		case IDM_VIEW_FUNC_LIST:
		{
			// NppCommands.cpp:1288-1303 — the toggle. isClosed() (not
			// isVisible()) decides, so a panel hidden by another panel's tab
			// still closes rather than reopens.
			if (_funcList != nil && !_funcList.isClosed)
			{
				[_funcList display:NO];
				_funcList.isClosed = YES;
				_funcListMenuChecked = NO;
			}
			else
			{
				_funcListMenuChecked = YES;
				[self launchFunctionList];
				_funcList.isClosed = NO;
			}
			break;
		}

		case IDM_VIEW_SWITCHTO_DOCLIST:
		{
			// NppCommands.cpp:1129-1143 — a visible panel only takes the
			// focus, a hidden one is launched first (and counts as reopened,
			// so the menu/toolbar check goes on).
			if (_docList != nil && _docList.isVisible)
			{
				[_docList grabFocus];
			}
			else
			{
				_docListMenuChecked = YES;
				[self launchDocumentList];
				_docList.isClosed = NO;
			}
			break;
		}

		case IDM_VIEW_DOCLIST:
		{
			// NppCommands.cpp:1145-1163 — the toggle. isClosed() (not
			// isVisible()) decides, so a panel hidden by another panel's tab
			// still closes rather than reopens. This is also the DMN_CLOSE
			// hop (VerticalFileSwitcher.cpp:333-337): the panel's close
			// button posts it, and the branch above then just hides the
			// panel and clears the menu/toolbar check.
			if (_docList != nil && !_docList.isClosed)
			{
				[_docList display:NO];
				_docList.isClosed = YES;
				_docListMenuChecked = NO;
			}
			else
			{
				_docListMenuChecked = YES;
				[self launchDocumentList];
				_docList.isClosed = NO;
			}
			break;
		}

		case IDM_EDIT_RTL:
		case IDM_EDIT_LTR:
		{
			// NppCommands.cpp:4096 — the "already in that direction" beep maps
			// to NSSound beep (no Windows MessageBeep); the wrap/unwrap mirror
			// fix is ported verbatim.
			const BOOL toRTL = (cmdID == IDM_EDIT_RTL) ? YES : NO;
			const BOOL isRTL = [_viewManager.editView isTextDirectionRTL];

			if ((toRTL && isRTL) || (!toRTL && !isRTL))
			{
				// NppCommands.cpp:4105-4106 — the beep is gated on the MISC
				// muteSounds preference (NppGUI._muteSounds, Parameters.h:796).
				if (!NppParameters::getInstance().getNppGUI()._muteSounds)
					NSBeep();	// ::MessageBeep(MB_OK) → the AppKit system beep
				break;
			}

			[_viewManager.editView changeTextDirection:toRTL];

			// Wrap then !wrap to fix problem of mirror characters
			const BOOL isWrapped = [_viewManager.editView isWrap];
			[_viewManager.editView wrap:!isWrapped];
			[_viewManager.editView wrap:isWrapped];

			// NppCommands.cpp:4118-4121 — the map mirrors too (after the wrap
			// pair, the reference's own order).
			[self docMapChangeTextDirection:toRTL];
			break;
		}

		case IDM_VIEW_MONITORING:
		{
			// NppCommands.cpp:2913 — verbatim; the watcher thread is the
			// NppFileMonitor port (Phase 22).
			Buffer *curBuf = [_viewManager.editView getCurrentBuffer];
			if (curBuf->isMonitoringOn())
			{
				[self monitoringStartOrStopAndUpdateUI:curBuf starting:NO];
			}
			else
			{
				const wchar_t *longFileName = curBuf->getFullPathName();
				if (nppDoesFileExist(longFileName))
				{
					if (curBuf->isDirty())
					{
						// DocTooDirtyToMonitor (MB_OK) — verbatim.
						[self monitoringConfirmBox:@"The document is dirty. Please save the modification before monitoring it."
						                     title:@"Monitoring problem"];
					}
					else
					{
						// "Monitoring firstly for making monitoring icon"
						[self monitoringStartOrStopAndUpdateUI:curBuf starting:YES];
						[self createMonitoringForBuffer:curBuf];	// createMonitoringThread (Notepad_plus.cpp:9240)
					}
				}
				else
				{
					// DocNoExistToMonitor (MB_OK) — verbatim.
					[self monitoringConfirmBox:@"The file should exist to be monitored."
					                     title:@"Monitoring problem"];
				}
			}
			break;
		}

		// ---- Encoding menu (NppCommands.cpp:2999-3432) ---------------------

		case IDM_FORMAT_ANSI:
		case IDM_FORMAT_UTF_8:
		case IDM_FORMAT_UTF_16BE:
		case IDM_FORMAT_UTF_16LE:
		case IDM_FORMAT_AS_UTF_8:
		{
			// NppCommands.cpp:3000 — verbatim. On macOS the system codepage is
			// always UTF-8 (nppIsCurrentSystemCodepageUTF8), so ANSI keeps the
			// Windows UTF-8-beta early-out and the item is disabled too
			// (Notepad_plus.cpp:727-731).
			if (nppIsCurrentSystemCodepageUTF8() && cmdID == IDM_FORMAT_ANSI)
				break;

			Buffer *buf = [_viewManager.editView getCurrentBuffer];

			UniMode originalUm = buf->getUnicodeMode();
			int originalEncoding = buf->getEncoding();

			UniMode um;
			bool shouldBeDirty = true;
			switch (cmdID)
			{
				case IDM_FORMAT_AS_UTF_8:
					shouldBeDirty = originalUm != uni8Bit;
					um = uniUTF8_NoBOM;
					break;

				case IDM_FORMAT_UTF_8:
					um = uniUTF8;
					break;

				case IDM_FORMAT_UTF_16BE:
					um = uni16BE;
					break;

				case IDM_FORMAT_UTF_16LE:
					um = uni16LE;
					break;

				default: // IDM_FORMAT_ANSI
					shouldBeDirty = originalUm != uniUTF8_NoBOM;
					um = uni8Bit;
			}

			if (originalEncoding != -1)
			{
				// NppCommands.cpp:3042-3096 — the codepage branch. A document that
				// carries a code page cannot change unicode mode in place: the bytes
				// on disk have to be re-read, so the two Windows prompts come first,
				// then setEncoding(-1) + the new mode + fileReload().
				NppEditorView *ev = _viewManager.editView;

				if (buf->isDirty())
				{
					// SaveCurrentModifWarning (MB_YESNO) — verbatim.
					if ([self messageBoxYesNo:@"You should save the current modification.\rAll the saved modifications cannot be undone.\r\rContinue?"
					                    title:@"Save Current Modification"] == IDYES)
					{
						[self fileSave:BUFFER_INVALID];
						[ev execute:SCI_EMPTYUNDOBUFFER];
					}
					else
						return;
				}

				if ([ev execute:SCI_CANUNDO] != 0)
				{
					// LoseUndoAbilityWarning (MB_YESNO) — the same text, new caption.
					if ([self messageBoxYesNo:@"You should save the current modification.\rAll the saved modifications cannot be undone.\r\rContinue?"
					                    title:@"Lose Undo Ability Warning"] != IDYES)
						return;
				}

				buf->setEncoding(-1);

				if (um == uni8Bit)
				{
					// Windows: SCI_SETCODEPAGE with CP_ACP unless the system codepage
					// is already UTF-8. macOS' system codepage IS UTF-8
					// (nppIsCurrentSystemCodepageUTF8 — the same adaptation that greys
					// IDM_FORMAT_ANSI), so only the SC_CP_UTF8 branch is reachable.
					[ev execute:SCI_SETCODEPAGE withW:(uptr_t)SC_CP_UTF8];
				}
				else
					buf->setUnicodeMode(um);

				MainFileManager.disableAutoDetectEncoding4Loading();
				[self fileReload];
				MainFileManager.enableAutoDetectEncoding4Loading();
			}
			else if (originalUm != um)
			{
				buf->setUnicodeMode(um);
				if (shouldBeDirty)
					buf->setDirty(true);
			}
			break;
		}

		// Encoding ▸ Character sets — the 49 "assign this code page to the
		// current document" commands (NppCommands.cpp:3107-3207). The command id
		// is not a code page: `index = id - IDM_FORMAT_ENCODE` is the position in
		// EncodingMapper's encodings[] table (NppCommands.cpp:3155-3158), which is
		// why the table's order is load-bearing ("Don't change the order",
		// EncodingMapper.cpp:22) and why the 3 disabled rows stay in it — they hold
		// the offsets of every row after them (the reference's rc simply omits those
		// 3 MENUITEMs; ISO 8859-10 is even still there, commented out).
		//
		// Assigning a code page is a RELOAD, not a re-decode: the buffer keeps its
		// bytes on disk, Notepad++ re-reads them declaring that code page (hence the
		// two "you should save" prompts and `disableAutoDetectEncoding4Loading()` —
		// without it the auto-detector would overrule the user's choice).
		case IDM_FORMAT_ENCODE ... IDM_FORMAT_KOI8R_CYRILLIC:
		{
			const int index = (int)cmdID - IDM_FORMAT_ENCODE;

			const EncodingMapper& em = EncodingMapper::getInstance();
			const int encoding = em.getEncodingFromIndex(index);
			if (encoding == -1)
				return;	// the 3 disabled rows: nothing to assign

			NppEditorView *ev = _viewManager.editView;
			Buffer *buf = [ev getCurrentBuffer];

			if (buf->isDirty())
			{
				// SaveCurrentModifWarning (MB_YESNO) — verbatim.
				if ([self messageBoxYesNo:@"You should save the current modification.\rAll the saved modifications cannot be undone.\r\rContinue?"
				                    title:@"Save Current Modification"] == IDYES)
				{
					[self fileSave:BUFFER_INVALID];
					[ev execute:SCI_EMPTYUNDOBUFFER];
				}
				else
					return;
			}

			if ([ev execute:SCI_CANUNDO] != 0)
			{
				// LoseUndoAbilityWarning (MB_YESNO) — the same text, new caption.
				if ([self messageBoxYesNo:@"You should save the current modification.\rAll the saved modifications cannot be undone.\r\rContinue?"
				                    title:@"Lose Undo Ability Warning"] != IDYES)
					return;
			}

			if (!buf->isDirty())
			{
				buf->setEncoding(encoding);
				// The reference forces uniUTF8_NoBOM here: Scintilla always holds the
				// text as UTF-8, the code page describes the FILE (Buffer.cpp's
				// uni8Bit + _encoding pair, and NppEditorView.mm's BufferChangeUnicode
				// branch, which keeps the view on SC_CP_UTF8).
				buf->setUnicodeMode(uniUTF8_NoBOM);

				MainFileManager.disableAutoDetectEncoding4Loading();
				[self fileReload];
				MainFileManager.enableAutoDetectEncoding4Loading();
			}
			break;
		}

		case IDM_FORMAT_CONV2_ANSI:
		case IDM_FORMAT_CONV2_AS_UTF_8:
		case IDM_FORMAT_CONV2_UTF_8:
		case IDM_FORMAT_CONV2_UTF_16BE:
		case IDM_FORMAT_CONV2_UTF_16LE:
		{
			// NppCommands.cpp:3211 — verbatim, including the Windows early
			// `return`s: every branch except the uni8Bit fall-through leaves
			// the clipboard round-trip below unexecuted (the port returns out
			// of command: where Windows returns out of the handler). The
			// uni8Bit branch performs Windows' clipboard round trip (copy all
			// → clear → set the new mode → paste): Scintilla re-encodes on
			// paste. Under the UTF-8 system adaptation the byte conversion is
			// the identity, and the clipboard is restored afterwards exactly
			// like Windows. IDM_FORMAT_CONV2_ANSI is the one branch that
			// reaches the round trip with a non-8Bit mode (its Windows
			// `break`), but the item is disabled under the UTF-8 system
			// (Notepad_plus.cpp:730), so the path is unreachable here.
			int idEncoding = -1;
			Buffer *buf = [_viewManager.editView getCurrentBuffer];
			UniMode um = buf->getUnicodeMode();
			int encoding = buf->getEncoding();

			switch (cmdID)
			{
				case IDM_FORMAT_CONV2_ANSI:
				{
					if (encoding != -1)
					{
						// do nothing
						return;
					}
					else
					{
						if (um == uni8Bit)
							return;

						// set scintilla to ANSI
						idEncoding = IDM_FORMAT_ANSI;
					}
					break;
				}
				case IDM_FORMAT_CONV2_AS_UTF_8:
				{
					if (encoding != -1)
					{
						buf->setDirty(true);
						buf->setUnicodeMode(uniUTF8_NoBOM);
						buf->setEncoding(-1);
						return;
					}

					idEncoding = IDM_FORMAT_AS_UTF_8;
					if (um == uniUTF8_NoBOM)
						return;

					if (um != uni8Bit)
					{
						[self command:idEncoding];
						[_viewManager.editView execute:SCI_EMPTYUNDOBUFFER];
						return;
					}
					break;
				}
				case IDM_FORMAT_CONV2_UTF_8:
				{
					if (encoding != -1)
					{
						buf->setDirty(true);
						buf->setUnicodeMode(uniUTF8);
						buf->setEncoding(-1);
						return;
					}

					idEncoding = IDM_FORMAT_UTF_8;
					if (um == uniUTF8)
						return;

					if (um != uni8Bit)
					{
						[self command:idEncoding];
						[_viewManager.editView execute:SCI_EMPTYUNDOBUFFER];
						return;
					}
					break;
				}
				case IDM_FORMAT_CONV2_UTF_16BE:
				{
					if (encoding != -1)
					{
						buf->setDirty(true);
						buf->setUnicodeMode(uni16BE);
						buf->setEncoding(-1);
						return;
					}

					idEncoding = IDM_FORMAT_UTF_16BE;
					if (um == uni16BE)
						return;

					if (um != uni8Bit)
					{
						[self command:idEncoding];
						[_viewManager.editView execute:SCI_EMPTYUNDOBUFFER];
						return;
					}
					break;
				}
				case IDM_FORMAT_CONV2_UTF_16LE:
				{
					if (encoding != -1)
					{
						buf->setDirty(true);
						buf->setUnicodeMode(uni16LE);
						buf->setEncoding(-1);
						return;
					}

					idEncoding = IDM_FORMAT_UTF_16LE;
					if (um == uni16LE)
						return;

					if (um != uni8Bit)
					{
						[self command:idEncoding];
						[_viewManager.editView execute:SCI_EMPTYUNDOBUFFER];
						return;
					}
					break;
				}
			}

			if (idEncoding != -1)
			{
				NppEditorView *ev = _viewManager.editView;

				// try to save the current clipboard text content 1st
				// (OpenClipboard/GetClipboardData(CF_UNICODETEXT) → the
				// NSPasteboard string)
				NSString *savedClipboard = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];

				[ev saveCurrentPos];

				// NppCommands.cpp:3366-3368 — "we do not want to track & show
				// the next Clipboard op": the panel's own guard covers the
				// COPYRANGE below, and the reference restores whatever state it
				// found (trackClipboardOps answers with the previous one).
				BOOL bPreviousCHPanelTrackingState = YES;
				if (_clipboardHistory != nil)
					bPreviousCHPanelTrackingState = [_clipboardHistory trackClipboardOps:NO];

				// Cut all text
				const size_t docLen = static_cast<size_t>([ev execute:SCI_GETLENGTH]);
				[ev execute:SCI_COPYRANGE withW:0 withL:(sptr_t)docLen];
				[ev execute:SCI_CLEARALL];

				// NppCommands.cpp:3374-3376 — restore.
				if (_clipboardHistory != nil)
					[_clipboardHistory trackClipboardOps:bPreviousCHPanelTrackingState];

				// Change to the proper buffer, save buffer status
				[self command:idEncoding];

				// Paste the text, restore buffer status
				[ev execute:SCI_PASTE];
				[ev restoreCurrentPosPreStep];

				// Restore the previous Clipboard data if any (SetClipboardData
				// / EmptyClipboard → clearContents + write-back)
				NSPasteboard *pb = NSPasteboard.generalPasteboard;
				[pb clearContents];
				if (savedClipboard)
					[pb setString:savedClipboard forType:NSPasteboardTypeString];

				//Do not free anything, EmptyClipboard does that
				[ev execute:SCI_EMPTYUNDOBUFFER];

				// The "save" point is on dirty state, so let's memorize it
				buf->setSavePointDirty(true);
			}
			break;
		}

		// ---- Language menu (NppCommands.cpp:3930-4041) ---------------------

		case IDM_LANG_TEXT:
		case IDM_LANG_PHP:
		case IDM_LANG_C:
		case IDM_LANG_CPP:
		case IDM_LANG_CS:
		case IDM_LANG_OBJC:
		case IDM_LANG_JAVA:
		case IDM_LANG_ASM:
		case IDM_LANG_HTML:
		case IDM_LANG_XML:
		case IDM_LANG_JS:
		case IDM_LANG_JSON:
		case IDM_LANG_JSON5:
		case IDM_LANG_ASP:
		case IDM_LANG_JSP:
		case IDM_LANG_CSS:
		case IDM_LANG_PERL:
		case IDM_LANG_PYTHON:
		case IDM_LANG_LUA:
		case IDM_LANG_BATCH:
		case IDM_LANG_PASCAL:
		case IDM_LANG_MAKEFILE:
		case IDM_LANG_INI:
		case IDM_LANG_ASCII:
		case IDM_LANG_RC:
		case IDM_LANG_TEX:
		case IDM_LANG_FORTRAN:
		case IDM_LANG_FORTRAN_77:
		case IDM_LANG_BASH:
		case IDM_LANG_FLASH:
		case IDM_LANG_NSIS:
		case IDM_LANG_TCL:
		case IDM_LANG_LISP:
		case IDM_LANG_SCHEME:
		case IDM_LANG_DIFF:
		case IDM_LANG_PROPS:
		case IDM_LANG_PS:
		case IDM_LANG_RUBY:
		case IDM_LANG_SMALLTALK:
		case IDM_LANG_VHDL:
		case IDM_LANG_KIX:
		case IDM_LANG_AU3:
		case IDM_LANG_CAML:
		case IDM_LANG_ADA:
		case IDM_LANG_VERILOG:
		case IDM_LANG_MATLAB:
		case IDM_LANG_HASKELL:
		case IDM_LANG_INNO:
		case IDM_LANG_CMAKE:
		case IDM_LANG_YAML:
		case IDM_LANG_COBOL:
		case IDM_LANG_D:
		case IDM_LANG_GUI4CLI:
		case IDM_LANG_POWERSHELL:
		case IDM_LANG_R:
		case IDM_LANG_COFFEESCRIPT:
		case IDM_LANG_BAANC:
		case IDM_LANG_SREC:
		case IDM_LANG_IHEX:
		case IDM_LANG_TEHEX:
		case IDM_LANG_SWIFT:
		case IDM_LANG_ASN1:
		case IDM_LANG_AVS:
		case IDM_LANG_BLITZBASIC:
		case IDM_LANG_PUREBASIC:
		case IDM_LANG_FREEBASIC:
		case IDM_LANG_CSOUND:
		case IDM_LANG_ERLANG:
		case IDM_LANG_ESCRIPT:
		case IDM_LANG_FORTH:
		case IDM_LANG_LATEX:
		case IDM_LANG_MMIXAL:
		case IDM_LANG_NIM:
		case IDM_LANG_NNCRONTAB:
		case IDM_LANG_OSCRIPT:
		case IDM_LANG_REBOL:
		case IDM_LANG_REGISTRY:
		case IDM_LANG_RUST:
		case IDM_LANG_SPICE:
		case IDM_LANG_TXT2TAGS:
		case IDM_LANG_VISUALPROLOG:
		case IDM_LANG_TYPESCRIPT:
		case IDM_LANG_SQL:
		case IDM_LANG_MSSQL:
		case IDM_LANG_VB:
		case IDM_LANG_GDSCRIPT:
		case IDM_LANG_HOLLYWOOD:
		case IDM_LANG_GOLANG:
		case IDM_LANG_RAKU:
		case IDM_LANG_TOML:
		case IDM_LANG_SAS:
		case IDM_LANG_ERRORLIST:
		case IDM_LANG_ESCSEQ:
		case IDM_LANG_STTXT:
		case IDM_LANG_USER:
		{
			// NppCommands.cpp:4014 — setLanguage + langHasBeenSetFromMenu.
			[self setLanguage:nppMenuID2LangType((int)cmdID)];

			Buffer *buffer = [_viewManager.editView getCurrentBuffer];
			buffer->langHasBeenSetFromMenu();
			// NppCommands.cpp:4021-4025 — the map re-lexes for the new language
			// (no visibility guard: a hidden map follows).
			[self docMapSyntaxRefresh];
			break;
		}

		case IDM_LANG_USER_DLG:
		{
			// NppCommands.cpp:1995-2062 — the toolbar/menu toggle. Create on
			// first use (+ the docked re-show); afterwards the four
			// dock/visible branches. Tier-3: the reference's
			// _pMainSplitter hide/recreate + _pMainWindow bookkeeping is the
			// docking manager's container show/hide (display: drives it).
			// The verbatim check quirk: checked when hidden.
			bool isUDDlgVisible = false;

			NppUserDefineDialog *udd = [self udlDialog];
			if (!udd.isCreated)
			{
				[udd doDialog];
				if (_isUDDocked)
					[udd performDockButton];   // WM_COMMAND IDC_DOCK_BUTTON
			}
			else
			{
				isUDDlgVisible = udd.isVisible;
				// docked+visible -> hide; docked+hidden -> reshow;
				// undocked -> display toggle (all four are a toggle).
				[udd display:!isUDDlgVisible];
			}

			_udDlgMenuChecked = !isUDDlgVisible;   // checkMenuItem + setCheck
			[self updateUserDefineDlgStatus];
			break;
		}

		case IDM_LANG_OPENUDLDIR:
		{
			// NppCommands.cpp:4048 — ShellExecute on the UDL folder → Finder.
			// The folder itself is the config directory (Phase 21); until then
			// the app support directory Windows creates first.
			NSString *udlDir = NppAppSupportDirectory();
			[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:udlDir]];
			break;
		}

		case IDM_LANG_UDLCOLLECTION_PROJECT_SITE:
			// NppCommands.cpp:4054 — ShellExecute an URL → the default browser.
			NppOpenURL(@"https://github.com/notepad-plus-plus/userDefinedLanguages");
			break;

		// ---- Tools menu (NppCommands.cpp:3603-3730) ------------------------

		case IDM_TOOL_MD5_GENERATE:
		case IDM_TOOL_SHA1_GENERATE:
		case IDM_TOOL_SHA256_GENERATE:
		case IDM_TOOL_SHA512_GENERATE:
		{
			// NppCommands.cpp:3585-3681 — doDialog on the member
			// HashFromTextDlg (the per-type title lands on first create);
			// the isFirstTime changeDlgLang hop is Tier-4 (Phase 61).
			[[self hashFromTextDialog:cmdID] doDialogWithHashType:NppHashTypeForCommand(cmdID)];
			break;
		}

		case IDM_TOOL_MD5_GENERATEFROMFILE:
		case IDM_TOOL_SHA1_GENERATEFROMFILE:
		case IDM_TOOL_SHA256_GENERATEFROMFILE:
		case IDM_TOOL_SHA512_GENERATEFROMFILE:
		{
			// NppCommands.cpp:3594-3681 — the member HashFromFilesDlg (the
			// SHA-512 title keeps the reference's "SHA-1" typo, md5Dlgs.cpp:
			// 316-321).
			[[self hashFromFilesDialog:cmdID] doDialogWithHashType:NppHashTypeForCommand(cmdID)];
			break;
		}

		case IDM_TOOL_MD5_GENERATEINTOCLIPBOARD:
		case IDM_TOOL_SHA1_GENERATEINTOCLIPBOARD:
		case IDM_TOOL_SHA256_GENERATEINTOCLIPBOARD:
		case IDM_TOOL_SHA512_GENERATEINTOCLIPBOARD:
			[self toolsHashSelectionIntoClipboard:cmdID];	// NppCommands.cpp:3603
			break;

		// ---- Window menu (NppCommands.cpp:4042, 4125-4214, 4413) -----------

		case IDC_PREV_DOC:
		case IDC_NEXT_DOC:
		{
			// NppCommands.cpp:4042 — the task-list branch (_doTaskList,
			// factory default false) is Phase 45; the plain walk is verbatim.
			[_viewManager activateNextDoc:(cmdID == IDC_NEXT_DOC) ? dirDown : dirUp];
			// NppCommands.cpp:4070-4071 — the case's tail: _isFolding stays a
			// dormant flag (documented above), _linkTriggered re-arms the
			// hot-spot re-scan on the next paint (Phase 58).
			_viewManager.linkTriggered = YES;
			break;
		}

		case IDM_WINDOW_WINDOWS:
		{
			// NppCommands.cpp:4125-4130 — a fresh WindowsDlg per invocation
			// (the reference's stack object), modal until EndDialog. The
			// WDN_NOTIFY pair runs as direct calls (NppBigSwitch.cpp:4512+).
			NppWindowsDialog *windowsDlg =
				[[NppWindowsDialog alloc] initWithViewManager:_viewManager dispatcher:self];
			[windowsDlg doDialog];
			break;
		}

		case IDM_WINDOW_SORT_FN_ASC:
		case IDM_WINDOW_SORT_FN_DSC:
		case IDM_WINDOW_SORT_FP_ASC:
		case IDM_WINDOW_SORT_FP_DSC:
		case IDM_WINDOW_SORT_FT_ASC:
		case IDM_WINDOW_SORT_FT_DSC:
		case IDM_WINDOW_SORT_FS_ASC:
		case IDM_WINDOW_SORT_FS_DSC:
		case IDM_WINDOW_SORT_FD_ASC:
		case IDM_WINDOW_SORT_FD_DSC:
			[self windowSortBy:cmdID];
			break;

		case IDM_SETTING_OPENPLUGINSDIR:
		{
			// NppCommands.cpp:3493-3500 — ShellExecute(NULL, NULL,
			// getPluginRootDir(), ...): the plugin home folder, opened in the
			// file browser (Tier-3: openURL on the folder, the port's
			// counterpart of ShellExecute's "open a directory"). The root is
			// the boot's <userPath>/plugins (Parameters.cpp:1329-1330 mapped,
			// docs/PLATFORM_MAPPING.md); the reference's NULL/empty guard is
			// kept, so before the boot (or without a root) nothing opens.
			const std::wstring &root = nppAppDefaults()._pluginRootDir;
			if (!root.empty())
			{
				[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:NppNSStringFromW(root)]];
			}
			break;
		}

		case IDM_SETTING_PLUGINADM:
		{
			// NppCommands.cpp:3481-3490 — doDialog on the member object (create on
			// first use), and on that first time only the localization pass and
			// updateList(). Tier-4 drop: changePluginsAdminDlgLang, the NativeLang-
			// Speaker hook (the port's localization phase ships english.xml only,
			// and the dialog's labels are already the .rc / localization-default
			// English strings).
			const BOOL isFirstTime = ![_pluginsAdminDlg isCreated];
			NppPluginsAdminDialog *dlg = [self pluginsAdminDialog];
			[dlg doDialog];
			if (isFirstTime)
				[dlg updateList];
			break;
		}

		case IDM_SETTING_IMPORTPLUGIN:
			// NppCommands.cpp:3434-3452 — addNppPlugins + the restart box.
			[self importPlugins];
			break;

		// ---- Settings / Macro / Run / Help stubs ---------------------------

		// NppCommands.cpp:3502-3512 — the three Shortcut Mapper commands are one
		// case block: the dialog is a stack object built for the tab the command
		// asked for, its modal dialog box runs, and it is destroyed on the way out
		// (the caller ignores both EndDialog codes). The editor writes the model,
		// the accelerator table and shortcuts.xml as it goes (NppShortcutMapper), so
		// nothing needs to be read back here.
		case IDM_SETTING_SHORTCUT_MAPPER:
		case IDM_SETTING_SHORTCUT_MAPPER_MACRO:
		case IDM_SETTING_SHORTCUT_MAPPER_RUN:
		{
			GridState st = cmdID == IDM_SETTING_SHORTCUT_MAPPER_MACRO ? STATE_MACRO
			           : cmdID == IDM_SETTING_SHORTCUT_MAPPER_RUN ? STATE_USER : STATE_MENU;
			NppShortcutMapperDialog *sm = [[NppShortcutMapperDialog alloc] initWithInitialState:st];
			sm.dispatcher = self;
			// PORT SEAM (Phase-45 suite): the block drives the dialog instead of the
			// modal loop running it.
			if (_shortcutMapperHandler)
				_shortcutMapperHandler(sm);
			else
				[sm runModal];
			break;
		}

		case IDM_SETTING_PREFERENCE:
		{
			// Phase 51 — NppCommands.cpp:3514-3524: doDialog on the member object
			// (its window is created on the first call only), then the isFirstTime
			// _nativeLangSpeaker.changePreferenceDlgLang(_preference) hook.
			// Tier-4 drop: that hook is the NativeLangSpeaker port (Phase 61); the
			// renameDialogTitle machinery it drives is ported and ready.
			NppPreferenceDialog *pref = [self preferenceDialog];
			pref.dispatcher = self;
			[pref doDialog];
			break;
		}

		case IDM_SETTING_EDITCONTEXTMENU:
		{
			// NppCommands.cpp:3526-3539 — the warning box, then open the user's
			// contextMenu.xml and switch to it. The file is read once, at boot
			// (Parameters.cpp:1731-1746 → the resolve seam), and nothing in the
			// program ever rewrites it, so an edit only takes effect after a
			// restart — which is exactly what the box says.
			//
			// Phase 72: the box is the speaker's ("ContextMenuXmlEditWarning",
			// english.xml:1492-1493 — the pack's wording wins over the C++
			// literal, as the reference's messageBox() always does; the pack says
			// "popup context menu." where the literal says "…on edit zone.\r"),
			// and the file it opens is the one the boot chapter generated from
			// CONTEXTMENU_XML_CONTENT when the user had none.
			NppParameters& nppParams = NppParameters::getInstance();

			std::wstring boxTitle, boxMsg;
			NativeLangSpeaker *spk = nppParams.getNativeLangSpeaker();
			if (!spk || !spk->getMsgBoxLang("ContextMenuXmlEditWarning", boxTitle, boxMsg))
			{
				boxTitle = L"Editing contextMenu";
				boxMsg = L"Editing contextMenu.xml allows you to modify your Textoryx popup context menu on edit zone.\rYou have to restart your Textoryx to take effect after modifying contextMenu.xml.";
			}
			NSString *msg = NppNSStringFromW(boxMsg);
			NSString *boxTitleNS = NppNSStringFromW(boxTitle);
			if (self.editContextMenuWarningHandler)
				self.editContextMenuWarningHandler(msg, boxTitleNS);
			else
				[self messageBoxOk:msg title:boxTitleNS];

			// doOpen(path) — the reference's defaults: not recursive, and NOT
			// read-only (the user is about to edit the file), current encoding.
			// switchToFile follows unconditionally, as in the reference; the port
			// guards the invalid id inside -switchToFile: (NppViewManager.mm:978).
			NppFileTime noTime{};
			BufferID bufID = [self doOpen:nppParams.getContextMenuPath()
			                  isRecursive:NO
			                   isReadOnly:NO
			                     encoding:-1
			                 backupFileName:nullptr
			                      timestamp:noTime];
			[_viewManager switchToFile:bufID];
			break;
		}

		case IDM_LANGSTYLE_CONFIG_DLG:
		{
			// Phase 38 — NppCommands.cpp:3903-3918: nothing at all while the
			// styler document failed to load, else doDialog on the member
			// object (create on first use). Tier-4 drop: the isFirstTime
			// changeConfigLang(_configStyleDlg.getHSelf()) hook.
			if (!NppParameters::getInstance().isStylerDocLoaded())
				break;
			_configStyleDlg = [self styleConfigDialog];
			[_configStyleDlg doDialog];
			break;
		}

		case IDM_SETTING_IMPORTSTYLETHEMES:
			// Phase 38 — NppCommands.cpp:3454-3477 (see -importStyleThemes).
			[self importStyleThemes];
			break;

		case IDM_MACRO_STARTRECORDINGMACRO:
		case IDM_MACRO_STOPRECORDINGMACRO:
		case IDC_EDIT_TOGGLEMACRORECORDING:
			// NppCommands.cpp:1449-1479 — one handler for all three ids: STOP
			// when a recording is running (SCI_STOPRECORD + the cursor reset on
			// both views + the Run-Macro list refresh), START otherwise (the
			// recording cursor, _macro.clear(), SCI_STARTRECORD on both views),
			// then _recordingSaved = false and checkMacroState().
			[self macroRecorder].toggleRecording();
			break;

		case IDM_MACRO_PLAYBACKRECORDEDMACRO:
			// NppCommands.cpp:1481-1486 — playback only while not recording.
			[self macroRecorder].playbackRecordedMacro();
			break;

		case IDM_MACRO_SAVECURRENTMACRO:
			// NppCommands.cpp:1505-1514 — addCurrentMacro() (the Shortcut popup
			// for the recorded chain; on OK the MacroShortcut joins NppParameters'
			// macro list + the Macro menu's dynamic region and shortcuts.xml is
			// marked dirty), then _recordingSaved = true + the Run-Macro dialog's
			// list refresh + checkMacroState().
			if ([self addCurrentMacro])
			{
				[self macroRecorder]._recordingSaved = true;
				[_runMacroDlg initMacroList];	// nil = the reference's !isCreated() bail
				[self macroStateChanged];
			}
			break;

		case IDM_MACRO_RUNMULTIMACRODLG:
			// NppCommands.cpp:1488-1503 — the dialog is only offered while not
			// recording (the reference's `if (!_recordingMacro)` fall-through:
			// recording, the command does nothing at all). doDialog creates the
			// window on first use and reloads the macro list on every later
			// showing (issue #4526). changeDlgLang("MultiMacro") is Tier-4
			// (localization, Phase 61). The Run button's playback loop is
			// -runMacroFromDialog (WM_MACRODLGRUNMACRO, NppBigSwitch.cpp:1683).
			if (![self macroRecorder]._recordingMacro)
				[[self runMacroDialog] doDialog];
			break;

		case IDM_EXECUTE:
		{
			// NppCommands.cpp:2953-2961 — create on first use, then doDialog
			// (RunDlg.cpp:523-532: create + goToCenter + SetFocus on the combo).
			// Phase 61: the isFirstTime changeDlgLang("Run") hop now runs (the
			// speaker renames the title/caption/buttons from the pack); the
			// isRTL create flag stays Tier-4 (AppKit dialogs follow the system).
			const BOOL isFirstTime = (_runDlg == nil);	// !_runDlg.isCreated()
			if (!_runDlg)
				_runDlg = [[NppRunDialog alloc] init];
			_runDlg.host = self;
			[_runDlg doDialog];
			if (isFirstTime)
				[_runDlg applyLocalizedLang];
			break;
		}

		case IDM_EXECUTE_VALIDATE_SHORTCUTSXML:
			// NppCommands.cpp:2962-2976 — the "I reviewed the file" answer to the
			// integrity warning: re-hash shortcuts.xml on disk and store the
			// digest (the config writer runs at exit, before saveConfig_xml).
			[self validateShortcutsXml];
			break;

		case IDM_CMDLINEARGUMENTS:
			// CmdLineArgsDlg (NppCommands.cpp:3809-3813) — member object,
			// COMMAND_ARG_HELP text (AboutDlg.cpp:706-750, verbatim).
			if (!_cmdLineArgsDlg)
				_cmdLineArgsDlg = [[NppCmdLineArgsDialog alloc] init];
			[_cmdLineArgsDlg doDialog];
			break;

		case IDM_HOMESWEETHOME:
			NppOpenURL(@"https://notepad-plus-plus.org/");	// NppCommands.cpp:3792
			break;

		case IDM_PROJECTPAGE:
			NppOpenURL(@"https://github.com/notepad-plus-plus/notepad-plus-plus/");	// :3797
			break;

		case IDM_ONLINEDOCUMENT:
			NppOpenURL(@"https://npp-user-manual.org/");	// :3802
			break;

		case IDM_FORUM:
			NppOpenURL(@"https://community.notepad-plus-plus.org/");	// :3816
			break;

		case IDM_UPDATE_NPP:
		case IDM_CONFUPDATERPROXY:
		{
			// NppCommands.cpp:3821-3877 — the shared case, verbatim. The
			// reference's first branch (Windows <= XP: the "XpUpdaterProblem"
			// box offering the download page) is Tier-4: this platform has
			// never been XP, so the reference's `else` branch is always the
			// one taken, and it is what is ported here.
			//
			// "Set Updater Proxy..." has no dialog in this codebase — GUP
			// owns it (the reference launches `gup.exe -options`, whose
			// settings live in <updater>\gupOptions.xml, per the comment at
			// NppCommands.cpp:3864); the port launches the same parameter at
			// the same helper, and without a helper it does what the
			// reference does with no helper: nothing observable.
			const NppParameters& nppParams = NppParameters::getInstance();
			const nppupdater::Paths updaterPaths =
				nppupdater::pathsFrom(nppAppDefaults()._nppPath);

			// needsElevation4Access(updaterDir, true) — the reference still
			// computes it for the proxy road ("proxy settings storage is
			// .\updater\gupOptions.xml", NppCommands.cpp:3864); Tier-4: the
			// answer can only choose the `runas` verb, which does not exist
			// here, but it is still computed and passed, exactly as there.
			bool isElevationRequired = false;
			std::wstring param;
			if (cmdID == IDM_CONFUPDATERPROXY)
			{
				param = L"-options";
				isElevationRequired =
					nppupdater::needsElevation4Access(updaterPaths.dir, true);
			}
			else
			{
				nppParams.buildGupParams(param);
				param += L" -verbose";
			}

			// Phase 103: hand the helper the app's current AppKit appearance so
			// its dialog matches the app's palette, not the system's (the helper
			// is a separate process and cannot inherit it otherwise).
			param += L" -appearance=";
			param += nppCurrentAppearanceToken();

			// The signature gate, then the fire-and-forget launch — the
			// reference runs both unconditionally (checkModule answers true
			// in Debug, its own escape; a missing helper makes ShellExecute
			// fail silently, and posix_spawn fails the same way here).
			const bool helperLaunched =
				nppupdater::runManual(updaterPaths, param, isElevationRequired);

			// Textoryx's one deviation on this road, and it exists because the
			// reference's behaviour would be a lie here. The helper is a Windows
			// binary (NppUpdater's Tier-4), so the reference's item — which asked
			// notepad-plus-plus.org for the newest release and offered to install
			// it — would have a Textoryx menu row downloading a Windows installer
			// for a different program, or, as today, doing nothing at all. A dead
			// row is the worse of the two: the row says "Update Textoryx", so when
			// there is no helper to launch it opens this product's own releases
			// page instead. The ported road above still runs first and still wins
			// whenever a helper is present and signed, so the reference's shape is
			// intact — this is the tail, not a replacement. "Set Updater Proxy..."
			// is excluded: proxy settings belong to a helper, and with no helper
			// there is nothing to show, exactly as the reference documents.
			if (!helperLaunched && cmdID == IDM_UPDATE_NPP)
				NppOpenURL(NppNSStringFromW(NppReleasesUrl));
			break;
		}

		case IDM_DEBUGINFO:
			// DebugInfoDlg (NppCommands.cpp:3740-3747) — member object; the
			// build dump lands on first open, the command line refreshes on
			// every doDialog (AboutDlg.cpp:689-703).
			if (!_debugInfoDlg)
			{
				_debugInfoDlg = [[NppDebugInfoDialog alloc] init];
				// Notepad_plus.cpp:812 — the reference's DebugInfoDlg::init takes
				// the loaded plugin names, read once when the dialog is built
				// (the plugin list is final after the boot's scan). Tier-3: the
				// version in each row is the bundle's CFBundleShortVersionString,
				// not the DLL's file version (see getLoadedPluginNames).
				_debugInfoDlg.loadedPluginNames = _pluginsManager != nullptr
					? NppNSStringFromW(_pluginsManager->getLoadedPluginNames()) : @"";
			}
			[_debugInfoDlg doDialog];
			break;

		case IDM_ABOUT:
		{
			// NppCommands.cpp:3749-3789 — the selection "quote" easter egg.
			// A selection whose text names a quote (case-insensitively, via
			// nppGetQuoteIndexFrom) types it into a fresh document instead of
			// opening the About dialog; "Get them all!!!" is the reference's -2
			// (showAllQuotes — an empty body there, empty here). Both roads
			// return without the dialog, and the noEasterEggs.xml marker
			// (NppCommands.cpp:3769-3781) suppresses the typing but NOT the
			// return, so a marked install does nothing at all on a known name.
			// Only an empty selection or an unknown name reaches the panel.
			NppEditorView *ev = _viewManager.editView;
			bool doAboutDlg = false;
			const auto textLen = [ev execute:SCI_GETSELTEXT];	// (0,0): the selection's byte count
			if (textLen <= 0)
				doAboutDlg = true;

			if (!doAboutDlg)
			{
				int iQuote = -1;
				const std::wstring authorW = string2wstring(
					[[ev getSelectedTextToNSString:YES selCharNumber:nullptr] UTF8String] ?: "");
				if (!authorW.empty())
					iQuote = nppGetQuoteIndexFrom(authorW.c_str());

				if (iQuote == -1)
					doAboutDlg = true;
				else if (iQuote == -2)
				{
					// qa/phase102: which road the selection took. The harness
					// reads these; production never looks at the environment.
					if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE102"] != nil)
						NSLog(@"p102: about-path=all");
					if (!nppNoEasterEggsMarkerExists())
						[NppGhostTyping showAllQuotes];
					return;
				}
				if (iQuote != -1)
				{
					if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE102"] != nil)
					{
						NSLog(@"p102: about-path=quote");
						NSLog(@"p102: about-index=%d", iQuote);
					}
					if (!nppNoEasterEggsMarkerExists())
						[NppGhostTyping showQuoteFromIndex:iQuote dispatcher:self];
					return;
				}
			}

			if (doAboutDlg)
			{
				if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE102"] != nil)
					NSLog(@"p102: about-path=dialog");
				// The reference shows its About through StaticDialog::create with
				// the main window as parent (AboutDlg.cpp:246-252,
				// StaticDialog.cpp:500), so it is owned: it cannot be pushed
				// behind the frame. This panel is AppKit's object, so there is no
				// dialog-side line to attach it from — diff the visible windows
				// around the order and attach the one that appeared.
				NSMutableSet<NSNumber *> *visibleBefore = [NSMutableSet set];
				for (NSWindow *w in NSApplication.sharedApplication.windows)
					if (w.isVisible)
						[visibleBefore addObject:@(w.windowNumber)];
				// The panel composes its line as `Version <application version>
				// (<build version>)`, and both bundle fields carry the PORT's release,
				// so passing nil rendered `Version 1.0.0 (1.0.0)` — true, meaningless,
				// and it spent the one place a user looks to learn what this is a port
				// of. The parenthetical is therefore handed the other fact instead:
				// `Version 1.0.0 (Notepad++ Port 8.9.9.1)`. Neither half is typed here;
				// they come from NppPortVersion and versionProductString(), which is
				// what makes the line survive a rebase and a release cut independently.
				const std::wstring portedFrom
					= std::wstring(NppPortedFromLabel)
					  + string2wstring(NppCore::versionProductString());
				// `orderFrontStandardAboutPanel:` takes a SENDER, not options — passing
				// a dictionary there compiles, runs and does nothing, which is how this
				// first attempt failed while looking correct in the source. The
				// options-taking selector is `...WithOptions:`.
				[NSApplication.sharedApplication
					orderFrontStandardAboutPanelWithOptions:@{
						NSAboutPanelOptionApplicationVersion
							: NppNSStringFromW(NppPortVersion),
						NSAboutPanelOptionVersion : NppNSStringFromW(portedFrom)}];
				for (NSWindow *w in NSApplication.sharedApplication.windows)
					if (w.isVisible && ![visibleBefore containsObject:@(w.windowNumber)])
						NppOwnDialogToMainWindow(w);
			}
			break;
		}

		default:
			// NppCommands.cpp:4309 — the recent-file row ids (allocated by
			// LastRecentFileList::popFirstAvailableID from the
			// IDM_FILEMENU_LASTONE + 1 base): open the row's file and switch
			// to it. doOpen drops the path from the list; the File menu
			// rebuilds its region on the next open.
			if (_lastRecentFileList &&
			    cmdID > IDM_FILEMENU_LASTONE &&
			    cmdID < (IDM_FILEMENU_LASTONE + _lastRecentFileList->getMaxNbLRF() + 1))
			{
				BufferID lastOpened = [self doOpen:_lastRecentFileList->getItem((int)cmdID)];
				if (lastOpened != BUFFER_INVALID)
				{
					[_viewManager switchToFile:lastOpened];
				}
				return;
			}
			// NppCommands.cpp:4317-4327 — the dynamic UDL items
			// (IDM_LANG_USER+1 .. IDM_LANG_USER_LIMIT): GetMenuString gives
			// the language name, the current buffer takes (L_USER, name);
			// the BufferChangeLanguage notify re-lexes the view, and the map
			// re-lexes through the reference's own setSyntaxHiliting (:4322-4326).
			if (cmdID > IDM_LANG_USER && cmdID < IDM_LANG_USER_LIMIT)
			{
				const std::wstring langName = NppWFromNSString([self commandTooltip:cmdID]);
				[_viewManager.editView getCurrentBuffer]->setLangType(L_USER, langName.c_str());
				[self docMapSyntaxRefresh];
				return;
			}
			// NppCommands.cpp:4328-4334 (id >= IDM_LANG_EXTERNAL &&
			// id <= IDM_LANG_EXTERNAL_LIMIT: setLanguage + the map's
			// setSyntaxHiliting) has no branch here because the range is empty:
			// no external lexer registers a language, so IDM_LANG_EXTERNAL..
			// IDM_LANG_EXTERNAL_LIMIT never gets a menu item (see
			// nppMenuID2LangType's nppLEnd = L_EXTERNAL, NppCommandDispatcher.mm
			// :760-766). The branch joins the external-lexer phase.
			// NppCommands.cpp:4336-4392 — the saved shortcuts.xml commands. The
			// integrity gate is the reference's own "-- shortcuts.xml security
			// validation --" block and it runs *before* the command, on both
			// halves of the range; a failed check `return`s, which also skips the
			// recording tail below (a blocked macro never joins a chain that is
			// being recorded).
			if (cmdID >= ID_MACRO && cmdID < ID_MACRO_LIMIT)
			{
				if (![self shortcutsXmlIntegrityOk])
					return;

				const size_t i = static_cast<size_t>(cmdID - ID_MACRO);
				std::vector<MacroShortcut>& theMacros = NppParameters::getInstance().getMacroList();
				if (i >= theMacros.size())
					return;
				[self macroRecorder].macroPlayback(theMacros[i].getMacro());
				return;
			}
			if (cmdID >= ID_USER_CMD && cmdID < ID_USER_CMD_LIMIT)
			{
				// NppCommands.cpp:4394-4408 — a Run-menu user command: the row's
				// <Command> text becomes a Command and runs (the same
				// -runCommandText: the dialog's Run button uses, so the $(...)
				// expansion, the ShellExecute seam and the failure box are
				// shared). The reference copies the row out of the vector first
				// (`UserCommand ucmd = theUserCmds[i]`), which the const view
				// here does not need.
				if (![self shortcutsXmlIntegrityOk])
					return;

				const size_t i = static_cast<size_t>(cmdID - ID_USER_CMD);
				const std::vector<UserCommand>& theUserCommands =
					NppParameters::getInstance().getUserCommandList();
				if (i >= theUserCommands.size())
					return;
				// string2wstring(ucmd.getCmd(), CP_UTF8) — the row's UTF-8 text.
				[self runCommandText:NppNSStringFromW(string2wstring(theUserCommands[i].getCmd()))];
				return;
			}
			// MRU window ids are handled before the switch (WindowsMenu range
			// check); commands of later phases (panels 45, plugins 47 …) fall
			// through silently, like an unhandled id on Windows before its
			// case lands.
			break;
	}

	// NppCommands.cpp:4423-4649 — the tail of Notepad_plus::command(), after the
	// whole switch: while a macro is being recorded the ids of the recorded
	// group are appended to the chain as menu-command steps (the Cut/Copy/Paste/
	// Line-up/Line-down group is skipped, their Scintilla messages are recorded
	// by SCN_MACRORECORD instead, and the three date/time inserters drop the two
	// text steps they left in the chain). Like the reference, the commands whose
	// case returned early above are not recorded.
	[self macroRecorder].recordCommand(static_cast<int>(cmdID));
}

// ---------------------------------------------------------------------------
// File command bodies
// ---------------------------------------------------------------------------

// Notepad_plus::fileNew (NppIO.cpp:2416) — verbatim.
- (void)fileNew
{
	BufferID newBufID = MainFileManager.newEmptyDocument();
	if (newBufID != BUFFER_INVALID)
	{
		[_viewManager loadBufferIntoView:newBufID whichOne:[_viewManager currentView] dontClose:YES]; // true, because we want multiple new files if possible
		[_viewManager switchToFile:newBufID];
	}
}


// ---------------------------------------------------------------------------
// Phase 70 — minimize to tray
// ---------------------------------------------------------------------------

// The reference's three construction sites for _pTrayIco (Notepad_plus.cpp:520-524,
// Notepad_plus_Window.cpp:205-208, NppBigSwitch.cpp:3126-3131) all build the same
// object: loadTrayIcon + `new trayIconControler(hwnd, IDI_M30ICON,
// NPPM_INTERNAL_MINIMIZED_TRAY, icon, L"")`. Only the third one is lazy, so only the
// third needs a helper; the other two call this and then decide whether to ADD.
//
// The callback is the reference's NPPM_INTERNAL_MINIMIZED_TRAY (wParam is the message
// id itself, lParam the mouse message), here a block because there is no window
// procedure to post to.
- (NppStatusItemController *)_trayIconOrCreate
{
	if (_pTrayIco == nil)
	{
		_pTrayIco = [[NppStatusItemController alloc] init];
		__weak NppCommandDispatcher *weakSelf = self;
		_pTrayIco.clickHandler = ^(NppTrayClick click) {
			[NppCommandDispatcher _trayClicked:click on:weakSelf];
		};
		// The LoadMenu half of the right click: the rows, then the language pass.
		// -trayMenu is idempotent about the rows (it fills them once) and re-runs
		// changeLangTrayIconContexMenu every time, which is the reference's split
		// between the rc and nativeLang.
		_pTrayIco.menuBuilder = ^{
			NppCommandDispatcher *aself = weakSelf;
			if (aself != nil)
				(void)[aself trayMenu];
		};
	}
	return _pTrayIco;
}

// The tray icon's entire click behaviour: NppBigSwitch.cpp:3170-3217, the
// NPPM_INTERNAL_MINIMIZED_TRAY handler. Its `case WM_LBUTTONDBLCLK:` is commented out
// at :3181, so a double click is two single clicks on Windows too and there is no
// fourth case to port.
//
// Static with an explicit receiver: the controller's block must not keep the
// dispatcher alive, and ObjC blocks capture `self` strongly by default, so the
// reference's "the window owns the tray icon" lifetime would otherwise turn into a
// cycle here.
+ (void)_trayClicked:(NppTrayClick)click on:(NppCommandDispatcher *)disp
{
	if (disp == nil)
		return;

	// Gated diagnostics for the harness (qa/phase70): which of the three clicks arrived,
	// and what the dispatcher could see when it arrived. The three clicks are the whole
	// feature, and a menu-bar item gives a script no way to say which one it sent.
	if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE70"] != nil)
		NSLog(@"p70-qa: dispatcher got click %ld (prelaunch=%d inTray=%d hidden=%lu)",
		      (long)click, disp.isPrelaunch, disp->_pTrayIco != nil && disp->_pTrayIco.isInTray,
		      (unsigned long)disp->_sysTrayHiddenHwnd.count);

	switch (click)
	{
		case NppTrayClickLeftUp:
		{
			// :3177-3192 — the restore, in the reference's own order.
			[disp->_viewManager.editView grabFocus];	// _pEditView->grabFocus()
			[disp showWindowFromTray];
			// The -systemtray instance keeps its icon forever: it has no other way
			// to come back, since its window never really closes (WM_CLOSE goes to
			// SC_MINIMIZE) and the Dock tile is gone while it is hidden.
			if (!disp.isPrelaunch)
				[disp->_pTrayIco doTrayIcon:NppTrayIconRemove];
			[disp docMapMainResized];			// ::SendMessage(WM_SIZE, 0, 0)
			break;
		}

		case NppTrayClickMiddleUp:
			// :3194-3198 — "New and Paste", the same command the menu row carries.
			[disp command:IDM_SYSTRAYPOPUP_NEW_AND_PASTE];
			break;

		case NppTrayClickRightUp:
			// :3200-3216 — the popup, which the controller has already put up (its
			// TrackPopupMenu half). The reference's SetForegroundWindow +
			// PostMessage(WM_NULL) pair is the Win32 dance that makes a tracked
			// menu dismiss when the user clicks elsewhere; an NSMenu does that on
			// its own, so nothing is left to do and the branch is not a stub.
			break;
	}
}

// Notepad_plus_Window.cpp:203-208 — the -systemtray startup, the second of the three
// trayIconControler sites and the only one that adds the icon immediately. The window
// itself was created with showCmd = SW_HIDE (:137-139), so the caller (the port's
// Notepad_plus_Window counterpart) simply never orders the frame front.
- (void)addTrayIconForPrelaunch
{
	[self _trayIconOrCreate];
	[_pTrayIco doTrayIcon:NppTrayIconAdd];
}

// The three lines every tray handler opens with:
//
//   ShowWindow(hwnd, nppGUI._isMaximized ? SW_MAXIMIZE : SW_SHOW)
//   _dockingManager.showFloatingContainers(true)
//   restoreMinimizeDialogs()
//
// (NppCommands.cpp:4229-4231, :4238-4240, :4250-4252, :4267-4269, and
// NppBigSwitch.cpp:3183-3187). The WM_SIZE that two of the callers add afterwards is
// deliberately NOT folded in here — see the two call sites that name it.
- (void)showWindowFromTray
{
	// SW_SHOW: the AppDelegate seam (the window plus the activation policy). The
	// reference's _isMaximized ternary has no port counterpart — see the header.
	if (_showFromTrayHandler != nil)
		_showFromTrayHandler();
	// Phase 89 — the dialogs the hide detached come back into the frame's child
	// list, which is what puts them above it again (NppOwnedDialog.h). Doing it
	// here, after the frame is shown, mirrors the reference: the owned window
	// never left the screen, it only stopped being ordered above a window that
	// was not on the screen.
	NppReattachOwnedDialogsToFrame();
	[_docking showFloatingContainers:YES];
	[self restoreMinimizeDialogs];
}

// The two lines doOpen adds on its own way back in, at NppIO.cpp:319-328 (the buffer
// it was asked for is already open) and :491-500 (the file it just loaded). Both are
// the same block:
//
//   if (_pTrayIco) { if (_pTrayIco->isInTray()) {
//       ::ShowWindow(_pPublicInterface->getHSelf(), SW_SHOW);
//       if (!_pPublicInterface->isPrelaunch()) _pTrayIco->doTrayIcon(REMOVE);
//       ::SendMessage(_pPublicInterface->getHSelf(), WM_SIZE, 0, 0);
//   } }
//
// Not showWindowFromTray, and deliberately so: this block touches neither the floating
// containers nor _sysTrayHiddenHwnd, so a file opened into a hidden instance brings the
// window back with its dialogs still hidden and its floating panels still hidden. That
// asymmetry is the reference's — the doOpen pair is four lines shorter than the popup's
// three-line opening — and it is why a second instance handing a file to a hidden first
// one shows the window but not the Find dialog that was hidden with it.
- (void)showWindowFromOpen
{
	if (_pTrayIco == nil || !_pTrayIco.isInTray)
		return;

	// SW_SHOW, through the same seam the popup's handlers use.
	if (_showFromTrayHandler != nil)
		_showFromTrayHandler();

	// Phase 89 — the dialogs the tray hide detached come back into the frame's
	// child list, exactly as in showWindowFromTray. This is not the reference
	// bringing hidden dialogs back (which the four lines above deliberately do
	// not do): these never went anywhere, the reference's owned windows stay on
	// the screen while its owner is hidden, and the re-attach only restores the
	// ordering they had before the hide.
	NppReattachOwnedDialogsToFrame();

	// The -systemtray instance keeps its icon: its window can never really close, so
	// the icon is the only way back once this file is done with.
	if (!_isPrelaunch)
		[_pTrayIco doTrayIcon:NppTrayIconRemove];

	// The WM_SIZE of the two handlers that have one — doOpen is the other.
	[self docMapMainResized];
}

// WM_SYSCOMMAND's tray branch, NppBigSwitch.cpp:3118-3141, verbatim:
//
//   if (((toTray == sta_minimize || toTray == sta_minimize_close || isPrelaunch())
//        && wParam == SC_MINIMIZE) ||
//       ((toTray == sta_close || toTray == sta_minimize_close) && wParam == SC_CLOSE))
//   {
//       if (!_pTrayIco) { loadTrayIcon(...); _pTrayIco = new trayIconControler(...); }
//       _pTrayIco->doTrayIcon(ADD);
//       _dockingManager.showFloatingContainers(false);
//       minimizeDialogs();
//       ::ShowWindow(hwnd, SW_HIDE);
//       return TRUE;
//   }
//   ... return ::DefWindowProc(hwnd, message, wParam, lParam);
//
// Note what the condition means in the four preference states: "Minimize" catches
// only the minimize button (plus every -systemtray instance), "Close" only the close
// button, "Minimize and Close" both, and "Do nothing" (sta_none, the default) leaves
// the tray alone entirely — the window minimizes and closes like any window, and the
// only tray object that exists is the one Notepad_plus.cpp:520-524 built but never
// showed.
- (BOOL)traySysCommand:(NSInteger)sc
{
	const NppGUI & nppgui = NppParameters::getInstance().getNppGUI();
	const int toTray = nppgui._isMinimizedToTray;

	const BOOL minimizeToTray = (toTray == sta_minimize || toTray == sta_minimize_close ||
	                             self.isPrelaunch) && sc == NppScMinimize;
	const BOOL closeToTray = (toTray == sta_close || toTray == sta_minimize_close) &&
	                         sc == NppScClose;
	if (!minimizeToTray && !closeToTray)
		return NO;					// the reference's DefWindowProc fall-through

	[self _trayIconOrCreate];		// :3126-3131 — the lazy construction site
	[_pTrayIco doTrayIcon:NppTrayIconAdd];
	[_docking showFloatingContainers:NO];
	[self minimizeDialogs];
	// Phase 89 — the frame's SW_HIDE (:3138) must not bury the owned dialogs:
	// on Windows an owned window survives its owner's hiding (that is exactly
	// why the reference needs the minimizeDialogs() list above, and why the
	// dialogs missing from it visibly stay on screen). AppKit hides a child
	// window with its parent, so the visible ones leave the child list here and
	// come back in showWindowFromTray / showWindowFromOpen. The dialogs
	// themselves are remembered by NppOwnedDialog.mm, not stashed here.
	NppDetachVisibleOwnedDialogs();
	if (_hideToTrayHandler != nil)
		_hideToTrayHandler();		// ::ShowWindow(hwnd, SW_HIDE)
	return YES;
}

// NppBigSwitch.cpp:3103-3118 — NPPM_INTERNAL_RESTOREFROMMINIMIZED. The reference
// answers TRUE after re-sending itself the tray's WM_LBUTTONUP, and FALSE when there
// is no tray state to leave, which is also the case where `_pTrayIco` exists but was
// never shown (the MinimizeToTray preference alone builds the object at
// Notepad_plus.cpp:520-524 without adding the icon).
- (BOOL)restoreFromMinimized
{
	if (_pTrayIco != nil && _pTrayIco.isInTray)
	{
		[NppCommandDispatcher _trayClicked:NppTrayClickLeftUp on:self];
		return YES;
	}
	return NO;
}

// The two read-only views of the tray. Both ivars keep the reference's names, so
// auto-synthesis would have quietly backed the properties with fresh empty ones —
// `trayIcon` would always have answered nil and `sysTrayHiddenWindows` always empty.
// Explicit getters bind them to the members they describe.
- (NppStatusItemController *)trayIcon
{
	return _pTrayIco;                     // Notepad_plus.h:419
}

- (NSArray<NSWindow *> *)sysTrayHiddenWindows
{
	// Notepad_plus.h:451 — std::vector<HWND> _sysTrayHiddenHwnd.
	return [_sysTrayHiddenHwnd copy] ?: @[];
}

// Notepad_plus.cpp:8688-8704 — the ordered list, verbatim, and verbatim incomplete.
// Two things about it are worth keeping in mind, because both look like bugs and both
// are the reference's:
//
//   * The list has 15 entries but Notepad_plus has 19 modeless dialogs of this kind:
//     the SHA-1 and SHA-512 pairs (Notepad_plus.h:357-360) are not in it, so those two
//     windows stay on screen when Notepad++ goes to the tray and their MD5/SHA-2
//     siblings do not. Ported as-is, and the suite pins it.
//   * The list's second entry, _aboutDlg, has no port counterpart: the port's
//     IDM_ABOUT is AppKit's standard About panel (Tier-3, see the case at
//     NppCommandDispatcher.mm), a window AppKit creates and owns rather than a
//     ported StaticDialog. The port's list is the reference's 15 minus that one.
//
// The gate is the reference's `pDlg->isCreated() && pDlg->isVisible()`: a dialog whose
// window has never been built answers nil (isCreated() false) and is skipped, and one
// that exists but is hidden is skipped too — and crucially is NOT remembered, so
// restoreMinimizeDialogs will not bring back a dialog the user had closed.
- (void)minimizeDialogs
{
	if (_sysTrayHiddenHwnd == nil)
		_sysTrayHiddenHwnd = [NSMutableArray array];

	// getHSelf() for each entry, in the reference's order.
	NSMutableArray<NSWindow *> *candidates = [NSMutableArray array];
	void (^add)(NSWindow *) = ^(NSWindow *w) { if (w != nil) [candidates addObject:w]; };
	add(_findDialog.window);			// _findReplaceDlg
	add(_debugInfoDlg.window);			// _debugInfoDlg
	add(_runDlg.window);				// _runDlg
	add(_goToLineDlg.window);			// _goToLineDlg
	add(_colEditorDlg.window);			// _colEditorDlg
	add(_configStyleDlg.window);		// _configStyleDlg
	add(_prefDlg.window);				// _preference
	add(_pluginsAdminDlg.window);		// _pluginsAdminDlg
	add(_findCharsInRangeDlg.window);	// _findCharsInRangeDlg
	add(_md5FromFilesDlg.window);		// _md5FromFilesDlg
	add(_md5FromTextDlg.window);		// _md5FromTextDlg
	add(_sha2FromFilesDlg.window);		// _sha2FromFilesDlg
	add(_sha2FromTextDlg.window);		// _sha2FromTextDlg
	add(_runMacroDlg.window);			// _runMacroDlg

	for (NSWindow *w in candidates)
	{
		if (!w.isVisible)
			continue;
		[w orderOut:nil];				// pDlg->display(false)
		[_sysTrayHiddenHwnd addObject:w];
	}
}

// Notepad_plus.cpp:8706-8714 — back to front, erasing as it goes: the reference walks
// the vector from the end and erases each entry, so the LAST dialog it hid is the
// FIRST one back. SW_SHOW, not SW_SHOWNA or makeKey: the dialogs come back without
// stealing focus from the editor, which is what the restore's grabFocus was for.
- (void)restoreMinimizeDialogs
{
	for (NSInteger i = (NSInteger)_sysTrayHiddenHwnd.count - 1; i >= 0; --i)
	{
		[_sysTrayHiddenHwnd[(NSUInteger)i] orderFront:nil];	// ::ShowWindow(SW_SHOW)
		[_sysTrayHiddenHwnd removeObjectAtIndex:i];
	}
}

// The tray popup, in the reference's own sequence (NppBigSwitch.cpp:3201-3216):
//
//   hmenu = LoadMenu(IDR_SYSTRAYPOPUP_MENU);  hTray = GetSubMenu(hmenu, 0);
//   _nativeLangSpeaker.changeLangTrayIconContexMenu(hTray);
//   SetForegroundWindow(hwnd);  TrackPopupMenu(hTray, TPM_LEFTALIGN, p.x, p.y, 0, hwnd, NULL);
//   PostMessage(hwnd, WM_NULL, 0, 0);  DestroyMenu(hmenu);
//
// Windows builds the HMENU fresh on every right click and throws it away afterwards,
// so the localization pass has to run every time; AppKit's NSMenu is not disposable in
// that way, so the port builds the rows once and re-applies the localization on every
// showing. The result is identical, because the localization pass is the only thing
// that could differ between two showings — the rows themselves are rc constants.
//
// Tier-2 (docs/PLATFORM_MAPPING.md, "Tray icon"): the popup is a system-drawn NSMenu
// rather than the port's owner-drawn NppMenuPopupController, because it hangs off an
// NSStatusItem in the menu bar — chrome the port does not own and cannot draw. The
// rows, their ids, their order and their separators are the rc's.
- (NSMenu *)trayMenu
{
	NSMenu *menu = [self _trayIconOrCreate].trayMenu;
	if (menu.numberOfItems == 0)
	{
		// IDR_SYSTRAYPOPUP_MENU's single "Popup" submenu (rc:1377-1387). The six
		// rows carry their Windows ids as the NSMenuItem tag, like every other port
		// menu, and the mnemonic lookup _addItemTo: does is inert here — it feeds
		// the owner-drawn popups, and the system draws this one.
		[self _addItemTo:menu title:@"Activate"         cmdID:IDM_SYSTRAYPOPUP_ACTIVATE];
		[menu addItem:[NSMenuItem separatorItem]];
		[self _addItemTo:menu title:@"New"              cmdID:IDM_SYSTRAYPOPUP_NEWDOC];
		[self _addItemTo:menu title:@"New and Paste"    cmdID:IDM_SYSTRAYPOPUP_NEW_AND_PASTE];
		[self _addItemTo:menu title:@"Open..."          cmdID:IDM_SYSTRAYPOPUP_OPENFILE];
		[self _addItemTo:menu title:@"Find in Files..." cmdID:IDM_SEARCH_FINDINFILES];
		[menu addItem:[NSMenuItem separatorItem]];
		[self _addItemTo:menu title:@"Close Tray Icon"  cmdID:IDM_SYSTRAYPOPUP_CLOSE];
	}

	// changeLangTrayIconContexMenu (localization.cpp:610-634) over the seam: the
	// <Menu><TrayIcon> rows of nativeLang, ModifyMenu(MF_BYCOMMAND) by command id.
	// The port's TrayMenuLangTarget had no caller before this phase — the tray was
	// the reason the function was Tier-4, not the XML or the engine.
	//
	// The reference's ModifyMenu does nothing when the id is not in the menu, which
	// is the `itemWithTag:` nil test below.
	NativeLangSpeaker *spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (spk != nullptr)
	{
		TrayMenuLangTarget target;
		target.setCommandTitle = [menu](int cmd, const std::wstring &title) {
			NSMenuItem *item = [menu itemWithTag:cmd];
			if (item != nil)
				item.title = NppNSStringFromW(title);
		};
		spk->changeLangTrayIconContexMenu(target);
	}
	return menu;
}

// Notepad_plus::fileClose (NppIO.cpp:1139) — single-document close. The
// snapshot-mode backup flag (Phase 24, factory on) decides whether the
// buffer's backup file is deleted with it — cloned buffers keep it (the
// other view still needs it).
- (BOOL)fileClose:(BufferID)id curView:(int)curView
{
	BufferID bufferID = id;
	if (id == BUFFER_INVALID)
		bufferID = [_viewManager.editView getCurrentBufferID];
	Buffer *buf = MainFileManager.getBufferByID(bufferID);

	int viewToClose = [_viewManager currentView];
	if (curView != -1)
		viewToClose = curView;

	// Determine if it's a cloned buffer
	NppDocTabModel *nonCurrentTab = [_viewManager docTabForView:[_viewManager otherFromView:viewToClose]];
	bool isCloned = nonCurrentTab->getIndexByBuffer(bufferID) != -1;

	if ((buf->isUntitled() && buf->docLength() == 0) || isCloned)
	{
		// Do nothing
	}
	else if (buf->isDirty())
	{
		const wchar_t* fileNamePath = buf->getFullPathName();
		const NSInteger res = [self doSaveOrNot:fileNamePath];

		if (res == NSAlertFirstButtonReturn)	// IDYES
		{
			if (![self fileSave:bufferID])	// if (!fileSave(id)) return false;
				return NO;
		}
		else if (res == NSAlertThirdButtonReturn)	// IDCANCEL
		{
			return NO;	//cancel aborts closing
		}
		// else NSAlertSecondButtonReturn (IDNO) we continue
	}

	bool isSnapshotMode = nppAppDefaults().isSnapshotMode();	// NppIO.cpp:1178 — snapshot mode is factory ON (Parameters.h:871), gated by RememberLastSession + no -nosession
	bool doDeleteBackup = isSnapshotMode;
	if (isSnapshotMode && isCloned)	// if Buffer is cloned then we don't delete backup file
		doDeleteBackup = false;

	[_viewManager doClose:bufferID whichOne:viewToClose doDeleteBackup:doDeleteBackup];
	return YES;
}

// ---------------------------------------------------------------------------
// Phase 19 — file open/reload (NppIO.cpp port). Windows mechanisms and their
// documented macOS counterparts (docs/PLATFORM_MAPPING.md):
//   * CustomFileDialog (IFileOpenDialog COM) -> NSOpenPanel (native).
//   * resolveLinkFile (.lnk) -> Tier-4 dropped: macOS aliases are resolved
//     by the system at the NSOpenPanel/Finder/openURLs layer, the paths that
//     reach doOpen are already the targets.
//   * isWin32NamespacePrefixedFileName ("\\?\") / GetLongPathName (8.3) ->
//     Tier-4 dropped (no raw namespace, no short names on APFS).
//   * isUnsupportedFileName -> nppIsUnsupportedFileName (NppCommon, PATH_MAX
//     + no reserved-device names — documented there).
//   * _lastRecentFileList.remove / fileLoadSession / workspace-file drop ->
//     session phases (21/45).
//   * isFileSession/isFileWorkspace -> the factory-defined extensions are
//     empty (""), so both return false today, exactly like a fresh Windows
//     config.xml; the branches land with the session phase (21).
//   * NPPN_FILEBEFORELOAD / FILEBEFOREOPEN / FILEOPENED / SNAPSHOTDIRTYFILE-
//     LOADED / FILELOADFAILED — wired in Phase 64 (see the notify calls below).
//   * monitoringStartOrStopAndUpdateUI/createMonitoringThread (isMonitoring-
//     Mode) -> file-change monitoring phase (21+, factory default off).
//   * globbing / directory-open expansion (getMatchedFileNames, FindFirst-
//     File recursion) -> documented gap: NSOpenPanel only yields files;
//     folder drops land with the session/recent phase (21).
//   * tray-icon restore (isInTray) -> Phase 70, see showWindowFromOpen.
// ---------------------------------------------------------------------------

// std::wstring -> NSString (UTF-32 wchar_t -> UTF-8 -> NSString).
static NSString *NppNSStringFromW(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

static std::wstring NppWFromNSString(NSString *s)
{
	if (!s)
		return std::wstring();
	const char *u8 = [s UTF8String];
	return u8 ? string2wstring(std::string(u8)) : std::wstring();
}

// Notepad_plus::isFileSession (NppIO.cpp:2435) — the user-defined session
// extension (NppGUI::_definedSessionExt): factory empty, so nothing is a
// "session file" until Preferences defines one (config feed Phase 43).
// PathFindExtension + _wcsicmp -> last-dot scan + ASCII case fold.
- (BOOL)isFileSession:(const std::wstring &)fileName
{
	const std::wstring &definedSessionExt = nppAppDefaults()._definedSessionExt;
	if (definedSessionExt.empty())
		return NO;

	std::wstring fncp = fileName;
	const size_t slash = fncp.find_last_of(L"/\\");
	const size_t dot = fncp.find_last_of(L'.');
	const std::wstring ext = (dot != std::wstring::npos && (slash == std::wstring::npos || dot > slash))
	                             ? fncp.substr(dot) : L"";

	std::wstring usrSessionExt;
	if (definedSessionExt[0] != L'.')
		usrSessionExt += L".";
	usrSessionExt += definedSessionExt;

	return _wcsicmp(ext.c_str(), usrSessionExt.c_str()) == 0 ? YES : NO;
}

// Notepad_plus::doOpen (NppIO.cpp:213) — single-file open/focus. The 1-arg
// form is the plain open; the full form carries the snapshot-mode pair
// (loadSession passes a session entry's backupFilePath + recorded
// timestamp, NppIO.cpp:2541/2547/2696/2698).
- (BufferID)doOpen:(const std::wstring &)fileName
{
	NppFileTime noTime{};
	return [self doOpen:fileName isRecursive:NO isReadOnly:NO encoding:-1 backupFileName:nullptr timestamp:noTime];
}

- (BufferID)doOpen:(const std::wstring &)fileName
       isRecursive:(BOOL)isRecursive
        isReadOnly:(BOOL)isReadOnly
          encoding:(int)encoding
    backupFileName:(const wchar_t *)backupFileName
         timestamp:(NppFileTime)fileNameTimestamp
{
	(void)isRecursive; // folder recursion (folder-as-workspace) — Phase 47+
	(void)fileNameTimestamp; // consumed by the snapshot loadFile below
	// Windows caps input at MAX_PATH; the port uses the APFS limit (see
	// nppIsUnsupportedFileName for the full Tier-1/Tier-4 breakdown).
	if (fileName.size() >= PATH_MAX - 1)
		return BUFFER_INVALID;

	std::wstring targetFileName = fileName;
	// resolveLinkFile (.lnk) — Tier-4: alias resolution happens at the
	// NSOpenPanel/NSWorkspace layer before we ever see the path.
	// isRawFileName ("\\?\") — Tier-4: always false on macOS.

	if (nppIsUnsupportedFileName(targetFileName))
	{
		// OpenFileError: text 'Cannot open file "$STR_REPLACE$".' / title "ERROR"
		[self messageBoxOk:[NSString stringWithFormat:@"Cannot open file \"%@\".", NppNSStringFromW(targetFileName)]
		             title:@"ERROR"];
		return BUFFER_INVALID;
	}

	// GetFullPathName + GetLongPathName (~) -> nppGetFullPathName (lexical).
	std::wstring longFileName = nppGetFullPathName(targetFileName);

	// NppIO.cpp:291 — a snapshot load only happens when the session's backup
	// file actually exists; if it vanished (deleted from outside) the
	// reference silently falls back to the plain-open path.
	const bool isSnapshotMode = backupFileName != nullptr && nppDoesFileExist(backupFileName);
	const bool longFileNameExists = nppDoesFileExist(longFileName.c_str());
	if (isSnapshotMode && !longFileNameExists) // UNTITLED — the "file" only
		longFileName = targetFileName;         // exists as a snapshot backup

	// NppIO.cpp:297 — opening a file removes it from the recent list (it is
	// no longer a "recently closed" path); no-op when absent. Runs even when
	// the dedup below re-activates an existing tab, exactly like Windows.
	if (_lastRecentFileList)
		_lastRecentFileList->remove(longFileName.c_str());

	// "fileName" could be:
	// 1. full file path to open or create
	// 2. "new N" or whatever renamed from "new N" to switch to
	// 3. a file name with relative path to open or create
	// Search case 1 & 2 firstly
	BufferID foundBufID = MainFileManager.getBufferFromName(targetFileName.c_str());

	// if case 1 & 2 not found, search case 3
	if (foundBufID == BUFFER_INVALID)
	{
		std::wstring fileName2Find = longFileName;
		foundBufID = MainFileManager.getBufferFromName(fileName2Find.c_str());
	}

	// If we found the document, then we don't open the existing doc. We return
	// the found buffer ID instead. NppIO.cpp:319-328 adds the tray's unhide here:
	// asking a hidden instance for a file it already has is exactly the case the
	// reference brings the window back for, and it is the reason the branch sits
	// BEFORE the return rather than after it.
	if (foundBufID != BUFFER_INVALID && !isSnapshotMode)
	{
		[self showWindowFromOpen];
		return foundBufID;
	}

	// NppIO.cpp:331 — a file whose extension matches the user-defined session
	// extension opens as a session instead. isFileSession is false until
	// Preferences defines one (factory _definedSessionExt is empty). The
	// workspace-file branch (isFileWorkspace) lands with Project Panels (47).
	if ([self isFileSession:longFileName] && longFileNameExists)
	{
		[self fileLoadSession:NppNSStringFromW(longFileName)];
		return BUFFER_INVALID;
	}

	bool globbing = (std::wcschr(longFileName.c_str(), L'*') || std::wcschr(longFileName.c_str(), L'?'));

	if (!isSnapshotMode) // if not backup mode, or backupfile path is invalid
	{
		if (!nppDoesFileExist(longFileName.c_str()) && !nppDoesDirectoryExist(longFileName.c_str()) && !globbing)
		{
			std::wstring longFileDir(longFileName);
			pathRemoveFileSpec(longFileDir);

			bool isCreateFileSuccessful = false;
			if (nppDoesDirectoryExist(longFileDir.c_str()))
			{
				// CreateNewFileOrNot: '"$STR_REPLACE$" doesn't exist. Create
				// it?' / "Create new file" — MB_YESNO -> NSAlert Yes/No.
				NSAlert *alert = [[NSAlert alloc] init];
				alert.messageText = @"Create new file";
				[alert addButtonWithTitle:@"Yes"];
				[alert addButtonWithTitle:@"No"];
				[alert setInformativeText:[NSString stringWithFormat:@"\"%@\" doesn't exist. Create it?",
				                            NppNSStringFromW(longFileName)]];
				if ([alert runModal] == NSAlertFirstButtonReturn /*IDYES*/)
				{
					bool isOK = MainFileManager.createEmptyFile(longFileName.c_str());
					if (isOK)
					{
						isCreateFileSuccessful = true;
					}
					else
					{
						// CreateNewFileError: 'Cannot create the file
						// "$STR_REPLACE$".' / "Create new file" — MB_OK.
						[self messageBoxOk:[NSString stringWithFormat:@"Cannot create the file \"%@\".",
						                            NppNSStringFromW(longFileName)]
						             title:@"Create new file"];
					}
				}
			}
			else
			{
				// OpenFileNoFolderError fallback string (verbatim):
				// '"<file>" cannot be opened:\nFolder "<dir>" doesn't exist.'
				[self messageBoxOk:[NSString stringWithFormat:@"\"%@\" cannot be opened:\nFolder \"%@\" doesn't exist.",
				                            NppNSStringFromW(longFileName), NppNSStringFromW(longFileDir)]
				             title:@"Cannot open file"];
			}

			if (!isCreateFileSuccessful)
				return BUFFER_INVALID;
		}
	}

	// NPPN_FILEBEFORELOAD (NppIO.cpp:433-438) — "Notify plugins that current
	// file is about to load; plugins can should use this notification to filter
	// SCN_MODIFIED" (the reference's own comment, verbatim). idFrom 0: the file
	// has no buffer yet, which is why the reference spells the payload as zero
	// rather than a path.
	NppPluginsNotify(NPPN_FILEBEFORELOAD, 0);

	if (encoding == -1)
		encoding = MainFileManager.getHtmlXmlEncoding(longFileName.c_str());

	BufferID buffer = BUFFER_INVALID;
	if (isSnapshotMode)
	{
		// The snapshot branch: FileManager::loadFile reads the content from
		// the backup file (Phase-20 port already supports the parameter
		// pair) and records the original timestamp for the "file changed on
		// disk" comparison. NPPN_SNAPSHOTDIRTYFILELOADED: plugins (59).
		buffer = MainFileManager.loadFile(longFileName.c_str(), static_cast<Document>(NULL),
		                                  encoding, backupFileName, fileNameTimestamp);
		if (buffer != BUFFER_INVALID)
		{
			// NppIO.cpp:452-458 — "To notify plugins that a snapshot dirty file
			// is loaded on startup". The reference's own quirk is kept: this
			// second struct has hwndFrom == 0, not the Notepad_plus window the
			// other file notifications carry, so a plugin that tests hwndFrom
			// sees nothing here — hence NppPluginsNotifyFrom with a null handle.
			NppPluginsNotifyFrom(NPPN_SNAPSHOTDIRTYFILELOADED, nullptr,
			                     reinterpret_cast<uintptr_t>(buffer));
			buffer->setLoadedDirty(true);
		}
	}
	else
	{
		buffer = MainFileManager.loadFile(longFileName.c_str(), static_cast<Document>(NULL), encoding);

		// NppIO.cpp:464-469 — `-monitoringMode` (NppParameters::isMonitoringMode,
		// set from the command line at Notepad_plus_Window.cpp:177-178): every file
		// this process opens starts a monitor, not only the ones the command line
		// named (`-monitor`, which loadCommandlineParams applies per file). Phase 68
		// is the phase that can turn the flag on, so the branch it feeds is wired
		// here — the same two calls the monitoring command makes (Phase 21's
		// monitoringStartOrStopAndUpdateUI + createMonitoringForBuffer).
		if (buffer != BUFFER_INVALID && NppParameters::getInstance().isMonitoringMode())
		{
			[self monitoringStartOrStopAndUpdateUI:MainFileManager.getBufferByID(buffer) starting:YES];
			[self createMonitoringForBuffer:MainFileManager.getBufferByID(buffer)];
		}
	}

	if (buffer != BUFFER_INVALID)
	{
		_isFileOpening = YES;

		Buffer *buf = MainFileManager.getBufferByID(buffer);

		// if file is read only, we set the view read only (reference comment,
		// verbatim) — the isReadOnly parameter is driven by the session load
		// (userReadOnly entries, NppIO.cpp:2700+).
		if (isReadOnly)
			buf->setUserReadOnly(true);

		// NPPN_FILEBEFOREOPEN (NppIO.cpp:484-487) — the freshly loaded buffer is
		// the payload. The reference reuses its one scnN, so hwndFrom is still
		// the Notepad_plus window (NppPluginsNotify's handle).
		NppPluginsNotify(NPPN_FILEBEFOREOPEN, reinterpret_cast<uintptr_t>(buffer));

		[_viewManager loadBufferIntoView:buffer whichOne:[_viewManager currentView]];

		// NppIO.cpp:491-500 — the tray's unhide, right after the buffer lands in the
		// view and before the recent-list bookkeeping: a file opened into a hidden
		// instance shows the window again, and takes the icon off the bar unless this
		// instance was started with -systemtray.
		[self showWindowFromOpen];

		// NppIO.cpp:501-502 — PathRemoveFileSpec
		// feeds the recent-files list (Phase 21); _linkTriggered re-arms the
		// hot-spot re-scan for the freshly opened buffer (Phase 58).
		_viewManager.linkTriggered = YES;

		_isFileOpening = NO;

		// NPPN_FILEOPENED (NppIO.cpp:505-507) — the same struct, still carrying
		// the buffer id. Then NppIO.cpp:508-510 (Phase 46): the Document List
		// takes the opened buffer with the reference's currentView() argument
		// (the active view, not a fixed one).
		NppPluginsNotify(NPPN_FILEOPENED, reinterpret_cast<uintptr_t>(buffer));
		// Phase 110 — the bridge provider gets the same notification the native
		// plugins just got: NPPN_FILEOPENED, broadcast to every live stub. The
		// native loader above is untouched; this is the second provider's ear.
		[NppPluginBridge.shared notifyDocumentOpened];
		[self docListNewItem:buffer view:[_viewManager currentView]];

		return buffer;
	}

	// NppIO.cpp:561-574 — the load failed. The reference's else branch clears
	// _isFileOpening (the success branch above does the same, and the flag is
	// only ever raised around the load) and sends NPPN_FILELOADFAILED. Its idFrom
	// is the quirk: this branch never assigns it, so the struct still carries
	// NPPN_FILEBEFORELOAD's 0 — a plugin cannot tell WHICH file failed, which is
	// exactly what Windows sends. (The branch's OpenFileError box is the
	// pre-existing Phase-19 gap for a general load failure, so the notify is the
	// only part added here.)
	_isFileOpening = NO;
	NppPluginsNotify(NPPN_FILELOADFAILED, 0);

	if (globbing || nppDoesDirectoryExist(targetFileName.c_str()))
	{
		// getMatchedFileNames (FindFirstFile recursion) + the >200-files
		// confirmation: documented gap — folder/glob expansion arrives with
		// the session/recent phase (21); NSOpenPanel never yields these.
	}
	return BUFFER_INVALID;
}

// Notepad_plus::fileOpen (NppIO.cpp:2390) — the Open command.
- (void)fileOpen
{
	// CustomFileDialog (title = localized IDM_FILE_OPEN "Open", ext filter
	// "All types" .*, multi-select) -> NSOpenPanel. setFileOpenSaveDlgFilters
	// (the config.xml filter combo) is Phase 21.
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	panel.message = @"Open";
	panel.prompt = @"Open";
	panel.allowsMultipleSelection = YES;
	panel.canChooseFiles = YES;
	panel.canChooseDirectories = NO;	// Windows' dialog filters to files;
										// folder-open is the Phase-21 gap
	panel.allowsOtherFileTypes = YES;

	if ([panel runModal] != NSModalResponseOK)
		return;

	BufferID lastOpened = BUFFER_INVALID;
	for (NSURL *url in panel.URLs)
	{
		std::wstring path = string2wstring(std::string([[url path] UTF8String]));
		BufferID test = [self doOpen:path];
		if (test != BUFFER_INVALID)
			lastOpened = test;
	}

	if (lastOpened != BUFFER_INVALID)
		[_viewManager switchToFile:lastOpened];
}

// Notepad_plus::dropFiles (Notepad_plus.cpp:4704) — WM_DROPFILES port.
// Windows resolves the drop point to a child window (editor or tab strip of
// either view) and switches the active view accordingly; on macOS the drag
// destination (editor view / tab bar, both per-pane NSViews) reports the
// pane directly. The MAX_PATH-sized DragQueryFile buffers disappear with the
// API; NSURL paths are already decoded. The tray/foreground restore the reference
// does here is doOpen's (Phase 70) — dropFiles opens through doOpen, which carries it.
- (void)dropURLs:(NSArray<NSURL *> *)urls intoView:(int)whichOne
{
	if (whichOne == MAIN_VIEW || whichOne == SUB_VIEW)
		[_viewManager switchEditViewTo:whichOne];

	// Split into folders vs. (existing or to-be-created) files, verbatim rule:
	// doesDirectoryExist -> folderPaths, everything else -> filePaths
	// (Notepad_plus.cpp:4719-4744). Two details of that loop are ported, because
	// both are behaviour:
	//   * a folder's path gets the platform separator appended (the reference
	//     appends L'\\' at :4734) — launchFileBrowser's addRootFolder strips it
	//     again (NppFolderAsWorkspacePanel.mm:1361-1363, itself a port of
	//     FileBrowser.cpp), so what matters is that the string the reference
	//     hands on is the string this port hands on;
	//   * "not enough space for the trailing backslash, try next" (:4732-4734):
	//     a path already at MAX_PATH (260) is DROPPED from the folder list, not
	//     opened as a file. The port keeps NPP_MAX_PATH for this cap because the
	//     cap is the behaviour (NppConstants.h).
	// The files branch re-reads the unmodified path, exactly as the reference
	// re-queries DragQueryFile there.
	std::vector<std::wstring> filePaths;
	std::vector<std::wstring> folderPaths;
	for (NSURL *url in urls)
	{
		NSString *path = [url path];
		if (!path)
			continue;

		std::wstring pathDropped = NppWFromNSString(path);
		BOOL isDir = NO;
		if ([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir] && isDir)
		{
			const size_t len = pathDropped.length();
			if (len > 0 && pathDropped[len - 1] != L'/')
			{
				if (len + 1 >= size_t(NPP_MAX_PATH))
					continue; // not enough space for the trailing separator, try next
				pathDropped += L'/';
			}
			folderPaths.push_back(pathDropped);
		}
		else
		{
			filePaths.push_back(pathDropped);
		}
	}

	const bool isOldMode = nppAppDefaults()._isFolderDroppedOpenFiles;

	if (filePaths.empty() && folderPaths.empty())
	{
		// invalid paths, do nothing
	}
	else if (isOldMode || folderPaths.empty()) // old mode or new mode + only files
	{
		BufferID lastOpened = BUFFER_INVALID;
		for (const std::wstring &path : filePaths)
		{
			BufferID test = [self doOpen:path];
			if (test != BUFFER_INVALID)
				lastOpened = test;
		}

		if (lastOpened != BUFFER_INVALID)
			[_viewManager switchToFile:lastOpened];
	}
	else if (!isOldMode && !folderPaths.empty() && !filePaths.empty()) // new mode && both folders & files
	{
		// DroppingFolderAsProjectModeWarning (MB_OK | MB_APPLMODAL) — verbatim.
		[self messageBoxOk:@"You can only drop files or folders but not both, because you're in dropping Folder as Project mode.\r"
		                   "You have to enable \"Open all files of folder instead of launching Folder as Workspace on folder dropping\" in \"Default Directory\" section of Preferences dialog to make this operation work."
		             title:@"Invalid action"];
	}
	else if (!isOldMode && !folderPaths.empty() && filePaths.empty()) // new mode && only folders
	{
		// Notepad_plus.cpp:4779-4784 — launchFileBrowser(folderPaths, emptyStr):
		// the dropped folders become Folder as Workspace roots (fromScratch
		// false, so an existing tree keeps its roots and addRootFolder's dedup
		// guard decides what is new).
		[self launchFileBrowser:folderPaths selectedItemPath:std::wstring()
		           fromScratch:NO roots:nullptr];
	}

	// Notepad_plus.cpp:4787-4796 — the tail, which every branch above falls
	// through to (the two early returns at :4712 and :4754 are the exceptions,
	// and neither is reachable here: the view is chosen by the caller and the
	// list is already split). DragFinish has no counterpart (the port's list is
	// an NSArray the runtime owns). "May not work for Win2k, but OK for lower
	// versions / how to drop a file to an iconic window?" is the reference's own
	// comment about the restore it performs here.
	//   IsIconic -> ShowWindow(SW_RESTORE)  ->  deminiaturize:
	//   SetForegroundWindow                 ->  activate + makeKeyAndOrderFront
	if ([_window isMiniaturized])
		[_window deminiaturize:nil];
	[NSApp activateIgnoringOtherApps:YES];
	[_window makeKeyAndOrderFront:nil];
}

// The same rule, reached from the paths that arrive as strings rather than as a
// drag: the handoff payload and the suite. whichOne == -1 is the reference's
// "do not change the current Notepad++ edit-view" branch (dropFiles' hit test
// found neither editor nor tab strip).
- (void)dropPaths:(const std::vector<std::wstring> &)paths
{
	NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:paths.size()];
	for (const std::wstring &path : paths)
		[urls addObject:[NSURL fileURLWithPath:NppNSStringFromW(path)]];
	[self dropURLs:urls intoView:-1];
}

// Notepad_plus::loadCommandlineParams (Notepad_plus.cpp:7104-7200) — Phase 68.
// Every rule of that function is here in its order: the session-file shortcut
// (only when the list holds exactly ONE file), the -openFoldersAsWorkspace
// early return (the caller feeds the list to launchFileBrowser once the panels
// are restored), then per file: doOpen, the language or UDL, the cursor jump,
// the monitoring start; and finally switchToFile on the last one opened.
- (std::vector<std::wstring>)loadCommandlineParams:(const std::wstring &)commandLine
										cmdParams:(const CmdLineParamsDTO *)pCmdParams
{
	if (pCmdParams == nullptr || commandLine.empty())
		return std::vector<std::wstring>();

	const CmdLineParams full = [self cmdLineParamsFromDTO:*pCmdParams];
	return [self loadCommandlineParams:commandLine fullParams:full];
}

- (std::vector<std::wstring>)loadCommandlineParams:(const std::wstring &)commandLine
										fullParams:(const CmdLineParams &)cmdLineParams
{
	if (commandLine.empty())
		return std::vector<std::wstring>();

	NppParameters& nppParams = NppParameters::getInstance();
	const NppGUI& nppGUI = nppParams.getNppGUI();
	FileNameStringSplitter fnss(commandLine.c_str());

	// loading file as session file is allowed only when there is only one file
	if (cmdLineParams._isSessionFile && fnss.size() == 1)
	{
		Session session2Load;
		const wchar_t* sessionFileName = fnss.getFileName(0);
		if (nppParams.loadSession(session2Load, sessionFileName))
		{
			const bool isSnapshotMode = false;

			// "Only the first launch remembers the session" (winmain.cpp:866-868)
			// is what makes a session opened into a SECOND instance a private
			// one: the reference records the file as this instance's session only
			// in the multiInstOnSession mode, so this instance's exit-time save
			// writes back to the file the user opened rather than to the shared
			// session.xml.
			if (nppGUI._multiInstSetting == multiInstOnSession)
				nppParams.setLoadedSessionFilePath(sessionFileName);
			[self loadSession:session2Load isSnapshotMode:isSnapshotMode ? YES : NO
				userCreatedSessionName:NppNSStringFromW(sessionFileName)];
		}
		return std::vector<std::wstring>();
	}

	LangType lt = cmdLineParams._langType;
	std::wstring udl = cmdLineParams._udlName;
	intptr_t lineNumber = cmdLineParams._line2go;
	intptr_t columnNumber = cmdLineParams._column2go;
	intptr_t positionNumber = cmdLineParams._pos2go;
	bool recursive = cmdLineParams._isRecursive;
	bool readOnly = cmdLineParams._isReadOnly;
	bool monitorFiles = cmdLineParams._monitorFiles;

	if (cmdLineParams._openFoldersAsWorkspace)
	{
		// All the filepath in argument will be used as folder in workspace
		// call launchFileBrowser later with fnss
		return fnss.getFileNames();
	}

	BufferID lastOpened = BUFFER_INVALID;
	for (int i = 0, len = fnss.size(); i < len ; ++i)
	{
		const wchar_t *pFn = fnss.getFileName(i);
		if (!pFn) return std::vector<std::wstring>();

		BufferID bufID = [self doOpen:pFn
						  isRecursive:recursive ? YES : NO
						   isReadOnly:readOnly ? YES : NO
							 encoding:-1
					   backupFileName:nullptr
							timestamp:NppFileTime{}];
		if (bufID == BUFFER_INVALID)	//cannot open file
			continue;

		lastOpened = bufID;
		Buffer* pBuf = MainFileManager.getBufferByID(bufID);

		if (!udl.empty())
		{
			pBuf->setLangType(L_USER, udl.c_str());
		}
		else if (lt != L_EXTERNAL && lt < nppLEnd)
		{
			pBuf->setLangType(lt);
		}

		if (lineNumber >= 0 || positionNumber >= 0)
		{
			//we have to move the cursor manually
			const int iView = [_viewManager currentView];	//store view since fileswitch can cause it to change
			[_viewManager switchToFile:bufID];	//switch to the file. No deferred loading, but this way we can easily move the cursor to the right position

			NppEditorView *editView = _viewManager.editView;
			if (positionNumber >= 0)
			{
				if (positionNumber > 0)
				{
					// make sure not jumping into the middle of a multibyte character
					// or into the middle of a CR/LF pair for Windows files
					const intptr_t before = (intptr_t)[editView execute:SCI_POSITIONBEFORE withW:(uptr_t)positionNumber];
					positionNumber = (intptr_t)[editView execute:SCI_POSITIONAFTER withW:(uptr_t)before];
				}
				[editView execute:SCI_GOTOPOS withW:(uptr_t)positionNumber];
			}
			else if (columnNumber < 0)
			{
				[editView execute:SCI_GOTOLINE withW:(uptr_t)(lineNumber - 1)];
			}
			else
			{
				const intptr_t pos = (intptr_t)[editView execute:SCI_FINDCOLUMN
														  withW:(uptr_t)(lineNumber - 1)
														  withL:(uptr_t)(columnNumber - 1)];
				[editView execute:SCI_GOTOPOS withW:(uptr_t)pos];
			}

			// The centering is the C++ engine's own scrollPosToCenter
			// (ScintillaEditView.cpp:4108), reached through -nppEngine, the port's
			// documented bridge to the vendored class (NppEditorView.h:508).
			[editView nppEngine]->scrollPosToCenter((size_t)[editView execute:SCI_GETCURRENTPOS]);

			[_viewManager switchEditViewTo:iView];	//restore view
		}

		if (monitorFiles)
		{
			[self monitoringStartOrStopAndUpdateUI:pBuf starting:YES];
			[self createMonitoringForBuffer:pBuf];
		}
	}
	if (lastOpened != BUFFER_INVALID)
	{
		[_viewManager switchToFile:lastOpened];
	}

	return fnss.getFileNames();
}

// The POD back to the struct. The DTO is deliberately smaller than CmdLineParams
// (Parameters.h:600-637 copies only what the receiver reads), so the fields it
// does not carry stay at the struct's defaults — which is also what the
// reference gets, since its body only reads DTO members.
- (CmdLineParams)cmdLineParamsFromDTO:(const CmdLineParamsDTO &)dto
{
	CmdLineParams p;
	p._isReadOnly = dto._isReadOnly;
	p._isNoSession = dto._isNoSession;
	p._isSessionFile = dto._isSessionFile;
	p._isRecursive = dto._isRecursive;
	p._openFoldersAsWorkspace = dto._openFoldersAsWorkspace;
	p._monitorFiles = dto._monitorFiles;
	p._line2go = dto._line2go;
	p._column2go = dto._column2go;
	p._pos2go = dto._pos2go;
	p._langType = dto._langType;
	p._udlName = dto._udlName;
	p._pluginMessage = dto._pluginMessage;
	return p;
}

// winmain.cpp:905-925, performed on the receiver's side. The sender would have
// done IsZoomed -> SW_MAXIMIZE, IsIconic -> SW_RESTORE and SetForegroundWindow
// itself if it could reach another process's window; it cannot, so the first
// instance performs the same three steps when a handoff lands.
//
// Phase 70 makes the order the reference's rather than an approximation of it:
// winmain.cpp:909 sends NPPM_INTERNAL_RESTOREFROMMINIMIZED and reads its answer,
// and only `if (!isInSystemTray)` (:911) does it look at IsZoomed/IsIconic.
// SetForegroundWindow (:924) is outside that if, so it runs either way — which is
// why the activate below is unconditional.
- (void)restoreForHandoff
{
	// winmain.cpp:909 — the tray restore, answered by NppBigSwitch.cpp:3103-3118.
	if (![self restoreFromMinimized] && [_window isMiniaturized])
		[_window deminiaturize:nil];

	// winmain.cpp:924 — ::SetForegroundWindow(hNotepad_plus), both branches.
	[NSApp activateIgnoringOtherApps:YES];
	[_window makeKeyAndOrderFront:nil];
}

// NppIO.cpp:2891-2905 — the multi-instance branch of fileLoadSession: open the
// session in a SECOND instance instead of this one.
- (BOOL)relaunchWithSessionFile:(NSString *)sessionFileName
{
	// ::GetModuleFileName(NULL, ...) -> the running executable; the *application*
	// that contains it is what ShellExecute("open", nppFullPath, args) launches.
	NSURL *appURL = [NSBundle mainBundle].bundleURL;
	if (appURL == nil)
		return NO;

	NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
	// The reference's argument string, as argv (Tier-2: macOS hands an
	// already-cut command line — see NppCmdLine.h).
	cfg.arguments = @[ @"-multiInst", @"-nosession", @"-openSession", sessionFileName ];
	cfg.createsNewApplicationInstance = YES;   // exactly what -multiInst means here
	cfg.activates = YES;                       // SW_SHOW
	cfg.promptsUserIfNeeded = NO;              // ShellExecute does not ask

	__block BOOL launched = NO;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[[NSWorkspace sharedWorkspace] openApplicationAtURL:appURL
										 configuration:cfg
									 completionHandler:^(NSRunningApplication *app, NSError *error) {
		(void)error;
		// "ShellExecute(...) > (HINSTANCE)32" — the request was accepted.
		launched = (app != nil);
		dispatch_semaphore_signal(done);
	}];
	dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)));
	return launched ? YES : NO;
}

// Notepad_plus::fileReload (NppIO.cpp:2427) — the Reload command.
- (BOOL)fileReload
{
	NppEditorView *ev = _viewManager.editView;
	BufferID buf = [ev getCurrentBufferID];
	return [self doReload:buf alert:buf->isDirty() ? YES : NO];
}

// Notepad_plus::clearChangesHistory (Notepad_plus.cpp:6058) — body on the
// given view. checkUndoState()'s trailing enablement refresh needs no AppKit
// counterpart (validateMenuItem: re-runs on every menu open).
static void NppClearChangesHistory(NppEditorView *view)
{
	const intptr_t pos = [view execute:SCI_GETCURRENTPOS];
	const intptr_t chFlags = [view execute:SCI_GETCHANGEHISTORY];

	[view execute:SCI_EMPTYUNDOBUFFER];
	[view execute:SCI_SETCHANGEHISTORY withW:SC_CHANGE_HISTORY_DISABLED];
	[view execute:SCI_SETCHANGEHISTORY withW:(uptr_t)chFlags];
	[view execute:SCI_GOTOPOS withW:(uptr_t)pos];
}

// Notepad_plus::doReload (NppIO.cpp:588) — reload from disk. The document
// swap-out/swap-in around reloadBuffer keeps Scintilla from restyling the
// whole document (reference comment kept); the modeventmask dance and
// save/restoreCurrentPos are the same calls on the same seam.
- (BOOL)doReload:(BufferID)id alert:(BOOL)alert
{
	if (alert)
	{
		// DocReloadWarning (MB_YESNO | MB_ICONEXCLAMATION | MB_APPLMODAL):
		// "Are you sure you want to reload the current file and lose the
		// changes made in Notepad++?" / "Reload"
		NSAlert *confirm = [[NSAlert alloc] init];
		confirm.messageText = @"Reload";
		[confirm addButtonWithTitle:@"Yes"];
		[confirm addButtonWithTitle:@"No"];
		[confirm setInformativeText:@"Are you sure you want to reload the current file and lose the changes made in Textoryx?"];
		confirm.alertStyle = NSAlertStyleWarning;	// MB_ICONEXCLAMATION
		if ([confirm runModal] != NSAlertFirstButtonReturn /*IDYES*/)
			return NO;
	}

	// In order to prevent Scintilla from restyling the entire document,
	// an empty Document is inserted during reload if needed.
	NppEditorView *mainEV = _viewManager.mainEditor;
	NppEditorView *subEV = _viewManager.subEditor;
	bool mainVisible = ([mainEV getCurrentBufferID] == id);
	bool subVisible = ([subEV getCurrentBufferID] == id);
	const unsigned long MODEVENTMASK_ON = nppScintillaModEventMask();
	if (mainVisible)
	{
		[mainEV saveCurrentPos];
		[mainEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_OFF];
		[mainEV execute:SCI_SETDOCPOINTER withW:0 withL:0];
		[mainEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_ON];
	}

	if (subVisible)
	{
		[subEV saveCurrentPos];
		[subEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_OFF];
		[subEV execute:SCI_SETDOCPOINTER withW:0 withL:0];
		[subEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_ON];
	}

	if (!mainVisible && !subVisible)
		return MainFileManager.reloadBufferDeferred(id);

	bool res = MainFileManager.reloadBuffer(id);
	Buffer *pBuf = MainFileManager.getBufferByID(id);
	if (mainVisible)
	{
		[mainEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_OFF];
		[mainEV execute:SCI_SETDOCPOINTER withW:0 withL:static_cast<sptr_t>(pBuf->getDocument())];
		[mainEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_ON];
		[mainEV restoreCurrentPosPreStep];
	}

	if (subVisible)
	{
		[subEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_OFF];
		[subEV execute:SCI_SETDOCPOINTER withW:0 withL:static_cast<sptr_t>(pBuf->getDocument())];
		[subEV execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_ON];
		[subEV restoreCurrentPosPreStep];
	}

	const ScintillaViewParams &svp = nppSharedSvp();

	// Once reload is complete, activate buffer which will take care of
	// many settings such as update status bar, clickable link etc.
	if ((([_viewManager currentView] == MAIN_VIEW) && mainVisible) ||
	    (([_viewManager currentView] == SUB_VIEW) && subVisible))
	{
		[_viewManager activateBuffer:id whichOne:[_viewManager currentView] force:YES];

		if (svp._isChangeHistoryMarginEnabled || svp._isChangeHistoryIndicatorEnabled)
			NppClearChangesHistory(_viewManager.editView);	// clearChangesHistory(currentView())
	}
	else
	{
		// handle also the less usual case when the reloaded buffer is not in
		// the current active view
		int originalActiveView = [_viewManager currentView];
		BufferID originalActiveBufferID = BUFFER_INVALID;
		if (mainVisible)
		{
			originalActiveBufferID = [subEV getCurrentBufferID];
			[_viewManager activateBuffer:id whichOne:MAIN_VIEW force:YES];
		}
		else
		{
			originalActiveBufferID = [mainEV getCurrentBufferID];
			[_viewManager activateBuffer:id whichOne:SUB_VIEW force:YES];
		}
		[_viewManager activateBuffer:originalActiveBufferID whichOne:originalActiveView force:YES]; // set back the original

		if (svp._isChangeHistoryMarginEnabled || svp._isChangeHistoryIndicatorEnabled)
			NppClearChangesHistory([_viewManager editViewForView:[_viewManager otherView]]);	// clearChangesHistory(otherView())
	}

	return res ? YES : NO;
}

// Notepad_plus::doSaveOrNot (Notepad_plus.cpp:2587) single-file branch
// (:2607-2621) — Phase 61: the box's strings ride the speaker first
// (getDoSaveOrNotStrings, localization.cpp:1191-1226), else the built-in
// English, then $STR_REPLACE$ <- fn. MB_YESNOCANCEL | MB_ICONQUESTION |
// MB_APPLMODAL → Yes/No/Cancel warning alert, app-modal via runModal (the
// Win32 MessageBox equivalent); the button labels are the system's (the pack
// localizes only the title + message here — the Yes/No/Cancel items in the
// multi-file DoSaveOrNotBox). Phase 71 makes the reference's prelude gate
// live: during a forced session end the box answers Cancel, never delaying
// the shutdown (the restore-from-tray half stays inert — the port has no
// tray, Phase 60).
- (NSInteger)doSaveOrNot:(const wchar_t *)fn
{
	// Notepad_plus.cpp:2588-2590 — verbatim.
	if (NppParameters::getInstance().isEndSessionCritical())
		return IDCANCEL; // simulate Esc-key or Cancel-button as there should not be any big delay / code-flow block (reference comment, verbatim)

	// Windows: std::wstring title, msg; if (!getDoSaveOrNotStrings(...)) { title =
	// L"Save"; msg = L"Save file \"$STR_REPLACE$\" ?"; } then
	// msg = stringReplace(msg, L"$STR_REPLACE$", fn).
	std::wstring title, msg;
	NativeLangSpeaker *spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (!spk || !spk->getDoSaveOrNotStrings(title, msg))
	{
		title = L"Save";
		msg = L"Save file \"$STR_REPLACE$\" ?";
	}
	msg = stringReplace(msg, L"$STR_REPLACE$", std::wstring(fn));

	// NppNSStringFromW (UTF-32 -> UTF-8 hop) — a unichar* reinterpret would
	// truncate to half the length (the wchar_t NUL bytes end the string).
	NSString *msgNS = NppNSStringFromW(msg);
	NSString *titleNS = NppNSStringFromW(title);

	// Phase 23 suite seam: the batched-close/fileClose prompts run under the
	// handler when installed (nil in normal use).
	if (_fileOpsConfirmHandler)
		return _fileOpsConfirmHandler(msgNS, titleNS);

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = msgNS;
	[alert addButtonWithTitle:@"Yes"];		// NSAlertFirstButtonReturn  == IDYES
	[alert addButtonWithTitle:@"No"];		// NSAlertSecondButtonReturn == IDNO
	[alert addButtonWithTitle:@"Cancel"];	// NSAlertThirdButtonReturn  == IDCANCEL
	alert.alertStyle = NSAlertStyleWarning;	// macOS has no question-mark icon; warning is the closest

	return [alert runModal];
}

// ---------------------------------------------------------------------------
// Phase 20 — the save pipeline (NppIO.cpp port). Windows mechanisms and
// their documented macOS counterparts (docs/PLATFORM_MAPPING.md):
//   * CustomFileDialog (IFileSaveDialog COM) -> NSSavePanel (native).
//   * GetLastErrorAsString(GetLastError()) -> strerror(errno) (Tier-3:
//     POSIX error strings, same role in the box).
//   * ERROR_ACCESS_DENIED -> UAC "runas" elevated save + the
//     "launch Notepad++ in Administrator mode" dialogs -> Tier-4 dropped:
//     macOS has no per-save elevation re-exec; the failure is reported as
//     the locked/protected file advice instead (documented gap).
//   * CopyFileEx/SHCreateDirectory/PathFindFileName -> NSFileManager copy /
//     recursive createDirectory / NSString lastPathComponent.
//   * ExpandEnvironmentStrings (%VAR%) -> Tier-3 dropped: no %VAR% path
//     convention on macOS (custom backup dirs arrive literal with Phase 21).
//   * _lastRecentFileList add/remove -> recent-files list: Phase 21.
//   * NPPN_FILEBEFORESAVE / NPPN_FILESAVED -> wired in Phase 64 (both sit in
//     -doSave:filename:isCopy:, NppIO.cpp:695-712).
//   * _pFuncList->reload() -> Function List panel: Phase 34.
//   * NppGUI._fileAutoDetection pause around the dialog -> ✅ Phase 22
//     (cdDisabled around the panel, restored after — NppIO.cpp:2033-2044).
//   * setFileOpenSaveDlgFilters language filter combo + "Append extension"
//     checkbox -> need the langs.model.xml extension tables (Phase 35) and
//     config.xml (21); the panel stays unrestricted like the factory
//     "All types .*" filter state.
// ---------------------------------------------------------------------------

// messageBoxOk: + MB_ICONWARNING (the reference's warning-icon boxes).
- (void)messageBoxWarning:(NSString *)text title:(NSString *)title
{
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = title;
	alert.informativeText = text;
	[alert addButtonWithTitle:@"OK"];
	alert.alertStyle = NSAlertStyleWarning;	// MB_ICONWARNING
	[alert runModal];
}

// Notepad_plus::doSave (NppIO.cpp:681).
- (BOOL)doSave:(BufferID)id filename:(const wchar_t *)filename isCopy:(BOOL)isCopy
{
	const int index = MainFileManager.getBufferIndexByID(id);
	if (index == -1)
	{
		// BufferInvalidWarning (MB_OK | MB_ICONWARNING) — verbatim.
		[self messageBoxWarning:@"Cannot save: Buffer is invalid." title:@"Save failed"];
		return NO;
	}

	// NppIO.cpp:695-712 — the save pair, both only for a real save (a "Save a
	// Copy" is not a file event a plugin should see), and NPPN_FILESAVED is sent
	// straight after saveBuffer, BEFORE the result is inspected: a failed save
	// still notifies, because the reference does. Kept verbatim, quirk included.
	if (!isCopy)
		NppPluginsNotify(NPPN_FILEBEFORESAVE, reinterpret_cast<uintptr_t>(id));

	const SavingStatus res = MainFileManager.saveBuffer(id, filename, isCopy ? true : false);
	const int savedErrno = errno;	// GetLastError() equivalent, captured now

	if (!isCopy)
		NppPluginsNotify(NPPN_FILESAVED, reinterpret_cast<uintptr_t>(id));

	// The four save-failure boxes, and Phase 71's end-session gate over
	// them: in the reference the first, second and fourth branches ride
	// _nativeLangSpeaker.messageBox (NppIO.cpp:714-750), whose universal
	// isEndSessionCritical() gate (localization.cpp:1495) answers Cancel
	// without showing anything, and the third is a direct darkMessageBoxW
	// with its own explicit gate — "can we report to the user?"
	// (NppIO.cpp:732). The port's alerts are direct NSAlerts, so the same
	// net rule — a forced session end shows no save-failure box — is one
	// gate over the box-only chain. The branches themselves are verbatim.
	if (res != SavingStatus::SaveOK &&
	    !NppParameters::getInstance().isEndSessionCritical())
	{
		if (res == SavingStatus::FullReadOnlySavingForbidden)
		{
			// FullReadOnlySavingForbidden (MB_OK) — verbatim.
			[self messageBoxOk:@"Cannot save file.\nThe Textoryx full read-only saving forbidden mode prevented the file from being saved."
			              title:@"Save failed"];
		}
		else if (res == SavingStatus::NotEnoughRoom)
		{
			// NotEnoughRoom4Saving (MB_OK) — verbatim.
			[self messageBoxOk:@"Failed to save file.\nIt seems there's not enough space on disk to save file. Your file is not saved."
			              title:@"Save failed"];
		}
		else if (res == SavingStatus::SaveWritingFailed)
		{
			// SaveWritingFailed (MB_OK | MB_ICONWARNING): the reference shows
			// the raw GetLastError() text; the port shows the POSIX error
			// string.
			[self messageBoxWarning:[NSString stringWithUTF8String:strerror(savedErrno)]
			                  title:@"Save failed"];
		}
		else if (res == SavingStatus::SaveOpenFailed)
		{
			Buffer *buf = MainFileManager.getBufferByID(id);
			if (buf->isFromNetwork())
			{
				// FileLockedWarning (MB_OK | MB_ICONWARNING) — verbatim. Dead on
				// local volumes like the Windows branch (nppPathIsNetworkPath).
				[self messageBoxWarning:@"Please check whether the network where the file is located is connected."
				                  title:@"Save failed"];
			}
			else
			{
				// Windows: admin instance -> FileLockedWarning; else the
				// "launch Notepad++ in Administrator mode" YES/NO elevation flow.
				// Tier-4: no elevation path on macOS — the locked-file advice.
				[self messageBoxWarning:@"Please check whether if this file is opened in another program."
				                  title:@"Save failed"];
			}
		}
	}

	// NppIO.cpp:843-846 — a successful save reparses the open Function List
	// panel (the file on disk may have changed names/content since the parse).
	[self funcListReload];

	return res == SavingStatus::SaveOK;
}

// Notepad_plus::fileSave (NppIO.cpp:1768).
- (BOOL)fileSave:(BufferID)bufferID
{
	if (bufferID == BUFFER_INVALID)
		bufferID = [_viewManager.editView getCurrentBufferID];

	Buffer *buf = MainFileManager.getBufferByID(bufferID);

	if (!buf->isDirty())
		return NO;

	if (buf->isReadOnly()) //cannot save if readonly in Notepad++ or in Windows
	{
		// ReadOnlyFileCannotBeSaved (MB_OK | MB_ICONWARNING) — verbatim,
		// $STR_REPLACE$ = the full path.
		[self messageBoxWarning:[NSString stringWithFormat:@"\"%@\"\nThe file is read-only and cannot be saved.\nPlease remove read-only then save your file.",
		                          NppNSStringFromW(buf->getFullPathName())]
		                  title:@"Save Failed - File is Read-Only"];
		return NO;
	}

	if (buf->isUntitled())
		return [self fileSaveAs:bufferID isSaveCopy:NO];

	// Backup before saving (NppIO.cpp:1795-1878; nppAppDefaults() is the
	// NppParameters/NppGUI seam — Phase 21 feeds _backup/_useDir/_backupDir).
	const NppAppDefaults &ad = nppAppDefaults();
	const BackupFeature backup = ad._backup;

	if (backup != bak_none && !buf->isLargeFile())
	{
		const wchar_t *fn = buf->getFullPathName();
		NSString *fnNS = NppNSStringFromW(fn);
		NSString *name = [fnNS lastPathComponent];		// ::PathFindFileName
		NSMutableString *fn_bak = [NSMutableString string];

		if (ad._useDir && !ad._backupDir.empty())
		{
			// Get the custom directory, make sure it has a trailing slash
			[fn_bak appendString:NppNSStringFromW(ad._backupDir)];
			if (![fn_bak hasSuffix:@"/"])
				[fn_bak appendString:@"/"];
		}
		else
		{
			// Get the current file's directory
			[fn_bak appendString:[fnNS stringByDeletingLastPathComponent]];
			[fn_bak appendString:@"/"];

			// If verbose, save it in a sub folder
			if (backup == bak_verbose)
			{
				[fn_bak appendString:@"nppBackup/"];
			}
		}

		// Make sure the directory exists (::SHCreateDirectory -> recursive)
		if (![[NSFileManager defaultManager] fileExistsAtPath:fn_bak])
		{
			[[NSFileManager defaultManager] createDirectoryAtPath:fn_bak
			                          withIntermediateDirectories:YES
			                                           attributes:nil
			                                                error:nil];
		}

		// Determine what to name the backed-up file
		if (backup == bak_simple)
		{
			[fn_bak appendString:name];
			[fn_bak appendString:@".bak"];
		}
		else if (backup == bak_verbose)
		{
			time_t ltime = time(0);
			const struct tm *today = localtime(&ltime);
			if (today)
			{
				constexpr int temBufLen = 32;
				wchar_t tmpbuf[temBufLen] = {};
				wcsftime(tmpbuf, temBufLen, L"%Y-%m-%d_%H%M%S", today);

				[fn_bak appendString:name];
				[fn_bak appendString:@"."];
				[fn_bak appendString:NppNSStringFromW(tmpbuf)];
				[fn_bak appendString:@".bak"];
			}
		}

		NSError *copyError = nil;
		if (![[NSFileManager defaultManager] copyItemAtPath:fnNS toPath:fn_bak error:&copyError])
		{
			// FileBackupFailed (MB_YESNO | MB_ICONERROR) — verbatim; IDNO
			// aborts the save.
			NSAlert *alert = [[NSAlert alloc] init];
			alert.messageText = @"File Backup Failed";
			[alert setInformativeText:[NSString stringWithFormat:@"The previous version of the file could not be saved into the backup directory at \"%@\".\n\nDo you want to save the current file anyway?", fn_bak]];
			[alert addButtonWithTitle:@"Yes"];	// NSAlertFirstButtonReturn == IDYES
			[alert addButtonWithTitle:@"No"];		// NSAlertSecondButtonReturn == IDNO -> abort
			alert.alertStyle = NSAlertStyleCritical;	// MB_ICONERROR
			if ([alert runModal] == NSAlertSecondButtonReturn /*IDNO*/)
			{
				return NO;
			}
		}
	}

	return [self doSave:bufferID filename:buf->getFullPathName() isCopy:NO];
}

// The process-wide "last directory the Save dialog used" — the shell's
// per-dialog-class MRU in the reference (IFileSaveDialog SetFolder-less
// default); persisted with config.xml in Phase 21.
static NSString *s_lastUsedSaveDir = nil;

// ---------------------------------------------------------------------------
// Phase 101 — the extension the Save dialog puts on the name.
//
// The reference's save dialog is `CustomFileDialog` (IFileSaveDialog), and it
// carries the file's type in a control the panel has and NSSavePanel has not got
// an equivalent of: the "Save as type" combo. `Notepad_plus::fileSaveAs` fills it
// (`setFileOpenSaveDlgFilters`, NppIO.cpp:1026-1105 — "All types" at index 0, then
// one entry per language, each built by `exts2Filters` from that language's
// `ext=` list in langs.model.xml plus the user's `userExt=` from stylers.xml) and
// selects the entry for the buffer's own language (`setExtIndex(langTypeIndex + 1)`,
// NppIO.cpp:2007-2011). What that selection then does to the name is three lines of
// CustomFileDialog.cpp:
//
//   hasExt(name)        :101  — "does the typed name already carry a dot"
//   get1stExt(extSpec)  :71   — the first `.ext` of a "*.c;.cpp;.h" spec
//   replaceExt(name,ext):89   — drop whatever was after the last dot, append this one
//
// and they are applied in two places: when the user changes the combo
// (`onTypeChange` → `changeExt`, :293-295) and when the dialog is confirmed
// (`onPreFileOk`, :503-536 — "Add file extension if missing", but only when the
// typed name is not a folder). So on Windows, saving an unnamed document — whose
// name is `new 1` and whose language is Text File, whose filter is `*.txt` —
// produces `new 1.txt`, and typing `notes` produces `notes.txt` while typing
// `notes.py` is left alone. That is the behaviour the owner asked for; it was
// missing here because the port's panel had no combo, so nothing ever owned the
// extension and the file was written with the bare tab name (`new 1`, with no
// extension at all — which is why it also never got a language: the extension is
// how `Buffer::setFileName` decides the lexer, NppIO.cpp/Buffer.cpp:317-336).
//
// The port has no combo to select, so it applies the SAME rule to the SAME name
// with the SAME three helpers, using the entry the reference would have selected.
// Two consequences worth stating: the extension is visible in the name field from
// the start (macOS' panel has no other place to show the type), and the
// "Append extension" checkbox (enableFileTypeCheckbox, NppIO.cpp:2059 — whose
// remembered state is `NppGUI::_setSaveDlgExtFiltToAllTypes`) is not ported, so the
// dialog always behaves as the checked default the reference ships with.
// ---------------------------------------------------------------------------

// Notepad_plus::exts2Filters (NppIO.cpp:969-1023) — "txt log" into
// "*.txt;*.log". Verbatim, including the `maxExtsLen` cut that replaces the tail of
// a long list with " ..." (the save dialog passes 40, NppIO.cpp:1072).
static std::wstring nppExts2Filters(const std::wstring &exts, int maxExtsLen)
{
	std::wstring filters;
	wchar_t aExt[NPP_MAX_PATH] = { '\0' };	// Windows MAX_PATH, NppConstants.h:401
	int j = 0;
	bool stop = false;

	for (size_t i = 0, len = exts.length(); i < len && j < NPP_MAX_PATH - 1; ++i)
	{
		if (exts[i] == L' ')
		{
			if (!stop)
			{
				aExt[j] = L'\0';
				stop = true;

				if (aExt[0])
				{
					filters += L"*.";
					filters += aExt;
					filters += L";";
				}
				j = 0;

				if (maxExtsLen != -1 && i >= static_cast<size_t>(maxExtsLen))
				{
					filters += L" ... ";
					break;
				}
			}
		}
		else
		{
			aExt[j] = exts[i];
			stop = false;
			++j;
		}
	}

	if (j > 0)
	{
		aExt[j] = L'\0';
		if (aExt[0])
		{
			filters += L"*.";
			filters += aExt;
			filters += L";";
		}
	}

	// remove the last ';'
	if (!filters.empty())
		filters = filters.substr(0, filters.length() - 1);
	return filters;
}

// CustomFileDialog::_impl::get1stExt (CustomFileDialog.cpp:66-86) — the first
// extension of a "*.c;.cpp;.h" spec, dot included; empty when the spec has none
// (the "All types" entry is ".*", which `changeExt` refuses below).
static std::wstring nppGet1stExt(const std::wstring &extSpec)
{
	const size_t pos = extSpec.find(L'.');
	if (pos != std::wstring::npos)
	{
		const size_t posEnd = extSpec.find(L';', pos + 1);
		if (posEnd != std::wstring::npos)
			return extSpec.substr(pos, posEnd - pos);
		return extSpec.substr(pos);
	}
	return std::wstring();
}

// CustomFileDialog::_impl::hasExt (:101-104) — any dot counts, which is why
// ".gitignore" and "file.1" are both treated as already carrying an extension.
static bool nppHasExt(const std::wstring &name)
{
	return name.find_last_of(L'.') != std::wstring::npos;
}

// CustomFileDialog::_impl::replaceExt (:88-100) — drop the old extension, put this
// one on. Refuses an empty ext, exactly as the reference does.
static bool nppReplaceExt(std::wstring &name, const std::wstring &ext)
{
	if (!name.empty() && !ext.empty())
	{
		const size_t posNameExt = name.find_last_of(L'.');
		if (posNameExt != std::wstring::npos)
			name.erase(posNameExt);
		name += ext;
		return true;
	}
	return false;
}

// CustomFileDialog::_impl::changeExt (:459-468) — the extension of filter number
// `extIndex`, applied to the name, refusing the ".*" wildcard. Here the index is
// always the one entry the reference would have selected, so the filter table is
// replaced by that entry's own extension list.
static bool nppChangeExt(std::wstring &name, const std::wstring &extList)
{
	if (extList.empty())
		return false;
	const std::wstring ext = nppGet1stExt(nppExts2Filters(extList, 40));
	if (ext.ends_with(L".*"))
		return false;
	return nppReplaceExt(name, ext);
}

// The buffer's language's extension list, in the shape the reference builds it in
// setFileOpenSaveDlgFilters (NppIO.cpp:1052-1070): the language's `ext=` from
// langs.model.xml, then the user's `userExt=` from stylers.xml after a space. A
// language with no entry — L_USER, whose extensions live in the .udl.xml files and
// which langs.model.xml does not list at all, so the reference's walk never finds
// it either — answers empty, and an empty answer means "no extension is added".
static std::wstring nppLangExtList(LangType langType)
{
	NppParameters& nppParam = NppParameters::getInstance();
	Lang *l = nppParam.getLangFromID(langType);
	if (!l)
		return std::wstring();

	std::wstring list;
	const wchar_t *defList = l->getDefaultExtList();
	if (defList)
		list += defList;

	NppLexerStylerArray &lsa = nppParam.getLStylerArray();
	NppLexerStyler *pLS = lsa.getLexerStylerByName(l->getLangName());
	if (pLS)
	{
		const wchar_t *userList = pLS->getLexerUserExt();
		if (userList && *userList)
		{
			if (!list.empty())
				list += L' ';
			list += userList;
		}
	}
	return list;
}

// Notepad_plus::fileSaveAs (NppIO.cpp:1994).
- (BOOL)fileSaveAs:(BufferID)bufferID isSaveCopy:(BOOL)isSaveCopy
{
	if (bufferID == BUFFER_INVALID)
		bufferID = [_viewManager.editView getCurrentBufferID];

	Buffer *buf = MainFileManager.getBufferByID(bufferID);

	const std::wstring origPathname = buf->getFullPathName();
	const bool wasUntitled = buf->isUntitled();

	// CustomFileDialog -> NSSavePanel. Title = the localized menu strings
	// ("Save As"/"Save a Copy As", no ellipsis — getNativeLangMenuString).
	//
	// Phase 101 — the name the panel opens with carries the extension the
	// reference's filter combo owns (see the block above). `setDefFileName` gets the
	// bare name on Windows (NppIO.cpp:2009) because the combo beside it says the
	// type; NSSavePanel has no such place, so the type goes into the name — which is
	// what the reference's dialog ends up writing anyway ("Add file extension if
	// missing", CustomFileDialog.cpp:519-521). A name that already carries a dot is
	// left exactly as it is: the reference only ever touches a name with no
	// extension (hasExt, :101), so "Makefile" gets ".mak" and "notes.txt" does not
	// get a second one.
	const std::wstring saveDlgExtList = nppLangExtList(buf->getLangType());
	std::wstring defFileName = buf->getFileName();
	if (!nppHasExt(defFileName))
		nppChangeExt(defFileName, saveDlgExtList);

	NSSavePanel *panel = [NSSavePanel savePanel];
	panel.title = isSaveCopy ? @"Save a Copy As" : @"Save As";
	panel.nameFieldStringValue = NppNSStringFromW(defFileName);
	panel.canCreateDirectories = YES;
	panel.allowsOtherFileTypes = YES;	// "All types .*" (setExtFilter)

	// Initial directory: the buffer's own directory, else the last dialog
	// directory, else home (Tier-3: IFileDialog's shell MRU; the config.xml
	// _openSaveDir policy lands with Phase 21).
	NSString *initDir = nil;
	if (!wasUntitled)
		initDir = [NppNSStringFromW(origPathname) stringByDeletingLastPathComponent];
	if (initDir.length == 0)
		initDir = s_lastUsedSaveDir;
	if (initDir.length > 0)
		panel.directoryURL = [NSURL fileURLWithPath:initDir];

	// Disable file autodetection before opening save dialog to prevent
	// use-after-delete bug (NppIO.cpp:2033-2044, Phase 22).
	auto &defaults = nppAppDefaults();
	const int cdBefore = defaults._fileAutoDetection;
	defaults._fileAutoDetection = cdDisabled;

	// PORT SEAM (Phase-101 suite, see NppCommandDispatcher.h): the panel answered by
	// a block. The answer is resolved against the directory the panel was pointed at,
	// because that is what panel.URL is when the real panel comes back; an absolute
	// answer is taken as the whole path, which is what a real panel does with a name
	// the user typed with a "/" in it.
	NSModalResponse panelResult = NSModalResponseOK;
	NSURL *panelURL = nil;
	if (self.saveAsPanelHandler)
	{
		NSString *typed = self.saveAsPanelHandler(panel.nameFieldStringValue);
		if (typed.length == 0)
			panelResult = NSModalResponseCancel;
		else if ([typed hasPrefix:@"/"])
			panelURL = [NSURL fileURLWithPath:typed];
		else
			panelURL = [(panel.directoryURL ?: [NSURL fileURLWithPath:NSHomeDirectory()])
				URLByAppendingPathComponent:typed];
	}
	else
	{
		panelResult = [panel runModal];
		panelURL = panel.URL;
	}

	// Remember the selected state (_setSaveDlgExtFiltToAllTypes — the
	// "Append extension" checkbox, Phase 35) — nothing to remember yet.

	// Enable file autodetection again.
	defaults._fileAutoDetection = cdBefore;

	if (panelResult != NSModalResponseOK)
	{
		// cancel button is pressed -> checkModifiedDocument(true)
		// (Notepad_plus.cpp:4800): "this will trigger buffer updates".
		MainFileManager.checkFilesystemChanges(true);
		return NO;
	}

	// onPreFileOk (CustomFileDialog.cpp:503-536) — the second half of the rule, and
	// the one that catches a name the user typed himself: "Add file extension if
	// missing", with the reference's two refusals — a name that already has a dot is
	// left alone, and a name that turns out to be a folder is left alone too
	// (`doesDirectoryExist(getAbsPath(fileName))`, :517). The panel is free to append
	// the extension on its own (it knows the type it was opened with); when it does,
	// the name has a dot by the time it gets here and this changes nothing.
	NSURL *chosenURL = panelURL;
	const std::wstring leaf = string2wstring(std::string([[chosenURL lastPathComponent] UTF8String]));
	BOOL chosenIsDir = NO;
	if ([[NSFileManager defaultManager] fileExistsAtPath:chosenURL.path isDirectory:&chosenIsDir] &&
	    chosenIsDir)
	{
		// The reference's folder branch: the name is a place, not a document.
	}
	else
	{
		std::wstring extended = leaf;
		if (!nppHasExt(extended) && nppChangeExt(extended, saveDlgExtList))
			chosenURL = [[chosenURL URLByDeletingLastPathComponent]
				URLByAppendingPathComponent:NppNSStringFromW(extended)];
	}

	const std::wstring fn = string2wstring(std::string([chosenURL.path UTF8String]));

	// Remember the selected directory (shell MRU equivalent).
	s_lastUsedSaveDir = [chosenURL.path stringByDeletingLastPathComponent];

	// "Hold Shift while pressing Save to open the copy after saving"
	// (CustomFileDialog.cpp:864 GetKeyState(VK_SHIFT)) — the Save button of
	// the panel == the OK return; the modifier state is read at that moment.
	const BOOL openTheCopyAfterSaveAsCopy =
		isSaveCopy && (NSEvent.modifierFlags & NSEventModifierFlagShift) != 0;

	// cannot save, other view has buffer already open -> activate it
	// (both (_pDocTab/_pNonDocTab) views are checked, NppIO.cpp:2047-2049).
	BufferID other = [_viewManager docTab]->findBufferByName(fn.c_str());
	if (other == BUFFER_INVALID)
		other = [_viewManager docTabForView:[_viewManager otherView]]->findBufferByName(fn.c_str());

	if (other != BUFFER_INVALID && other->getID() != bufferID->getID())
	{
		// FileAlreadyOpenedInNpp (MB_OK | MB_ICONSTOP) — verbatim.
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = @"ERROR";
		alert.informativeText = @"The file is already opened in Textoryx.";
		[alert addButtonWithTitle:@"OK"];
		alert.alertStyle = NSAlertStyleCritical;	// MB_ICONSTOP
		[alert runModal];
		[_viewManager switchToFile:other];
		return NO;
	}

	const BOOL res = [self doSave:bufferID filename:fn.c_str() isCopy:isSaveCopy];

	// NppIO.cpp:2056-2067 — the old path becomes a recent file (renamed
	// away), and the new path leaves the recent list if it was there (it is
	// now open). The add is NOT guarded by res (reference quirk — a failed
	// Save As still forgets the old name); the remove only runs on success.
	if (!wasUntitled && !isSaveCopy)
	{
		if (_lastRecentFileList)
			_lastRecentFileList->add(origPathname.c_str());
	}

	if (res && !isSaveCopy)
	{
		if (_lastRecentFileList)
			_lastRecentFileList->remove(fn.c_str());
	}

	if (res && isSaveCopy && openTheCopyAfterSaveAsCopy)
	{
		BufferID bid = [self doOpen:fn];
		if (bid != BUFFER_INVALID)
		{
			[_viewManager switchToFile:bid];
		}
	}

	return res;
}

// ---------------------------------------------------------------------------
// Phase 21 — recent-file history + config.xml (lastRecentFileList.cpp /
// Parameters.cpp ports). Windows mechanisms and their documented macOS
// counterparts (docs/PLATFORM_MAPPING.md):
//   * %APPDATA%\Notepad++ -> ~/Library/Application Support/Textoryx
//     (Tier-2, NppAppDefaults._userPath, resolved in AppDelegate).
//   * LastRecentFileList's HMENU plumbing (initMenu CreatePopupMenu,
//     updateMenu InsertMenu/RemoveMenu, switchMode) -> Tier-4 replaced: the
//     in-window menu bar re-reads the NSMenu model on every open, so the
//     File-menu recent region is rebuilt there (_rebuildFileMenuRecentRegion
//     reproduces the updateMenu layout including the submenu-mode quirk).
//   * Accelerator::updateFullMenu after updateMenu -> no-op (our accelerator
//     table is static per item; recent rows carry none on Windows either).
//   * NativeLangSpeaker menu strings for the three fixed rows -> English
//     fallbacks verbatim from lastRecentFileList.cpp:100-107 (l10n Phase 61).
//   * _checkHistoryFiles (drop dead entries at startup) -> GUIConfig field,
//     factory default false, Phase 43; all loaded entries are added.
// ---------------------------------------------------------------------------

// Notepad_plus::init :680-692 — runs after NppParameters::load() so the
// constructor picks up the config.xml nbMaxFile and the loaded _LRFileList
// feeds the model. idBase = IDM_FILEMENU_LASTONE + 1 (initMenu :682).
- (void)initRecentFileList
{
	NppParameters& nppParam = NppParameters::getInstance();
	_lastRecentFileList = std::make_unique<LastRecentFileList>();
	_lastRecentFileList->init(IDM_FILEMENU_LASTONE + 1, nppParam.putRecentFileInSubMenu());
	_lastRecentFileList->setLangEncoding(NativeLangSpeaker::getLangEncoding());	// reference: _nativeLangSpeaker.getLangEncoding() (Phase 61 — the speaker's CP_UTF8 constant)
	_viewManager.recentFileList = _lastRecentFileList.get();

	for (int i = 0; i < nppParam.getNbLRFile(); ++i)
	{
		std::wstring *stdStr = nppParam.getLRFile(i);
		// nppGUI._checkHistoryFiles && !doesFileExist -> skip: GUIConfig
		// field (factory false, Phase 43); add everything like a fresh
		// Windows config.xml does.
		_lastRecentFileList->add(stdStr->c_str());
	}
}

// NppBigSwitch.cpp:3030-3036 — the Phase-21 slice of the quit tail:
// saveLRFL (writeRecentFileHistorySettings + writeHistory per item, newest
// last so the load order is right) + saveConfig_xml. The other quit-time
// writes (session 24, shortcuts 44, FindHistory 25, the rest of GUIConfig
// 51-54) join their phases.
- (void)saveRecentFilesOnQuit
{
	if (_lastRecentFileList)
		_lastRecentFileList->saveLRFL();
	NppParameters::getInstance().saveConfig_xml();
}

// setLock (NppBigSwitch.cpp:2971-2978 quit guard) — also used around the
// startup self-test suite (documented QA seam): suite closes must not write
// test paths into the user's recent-file history.
- (void)setRecentFileListLocked:(BOOL)lock
{
	if (_lastRecentFileList)
		_lastRecentFileList->setLock(lock ? true : false);
}

// switchMode (lastRecentFileList.cpp:48) — flip flat/submenu; the eager
// HMENU tear-and-rebuild is replaced by the region rebuild on next open.
- (void)toggleRecentFileSubMenuMode
{
	if (_lastRecentFileList)
		_lastRecentFileList->switchMode();
}

- (NSInteger)recentFileListSize
{
	return _lastRecentFileList ? _lastRecentFileList->getSize() : 0;
}

- (NSInteger)recentFileListUserMax
{
	return _lastRecentFileList ? _lastRecentFileList->getUserMaxNbLRF() : 0;
}

- (NSString *)recentFilePathAt:(int)index
{
	if (!_lastRecentFileList || index < 0 || index >= _lastRecentFileList->getSize())
		return nil;
	return [NSString stringWithUTF8String:
		wstring2string(_lastRecentFileList->getIndex(index)).c_str()];
}

- (void)addRecentFilePath:(NSString *)path
{
	if (!_lastRecentFileList || path == nil)
		return;
	std::wstring w = string2wstring(std::string([path UTF8String]));
	_lastRecentFileList->add(w.c_str());
}

// LastRecentFileList::updateMenu (lastRecentFileList.cpp:86) as an NSMenu
// rebuild — runs on every File-menu open (the owner-drawn renderer reads
// the live model; NppMenuPopupController invokes menuNeedsUpdate: — the
// Windows WM_INITMENUPOPUP equivalent). Layout = the reference's
// InsertMenu/RemoveMenu sequence traced exactly. The rc File popup is 23
// entries with "Exit" at index 22 == IDM_FILEMENU_EXISTCMDPOSITION (the
// _posBase initMenu hands LastRecentFileList::initMenu at
// Notepad_plus.cpp:682) and the rc separator above it at 21:
//   flat, size>0:  the block [sep, Restore, OpenAll, Empty, sep] inserts
//                 at posBase+0..+4 (:110-115), the rows at posBase+j
//                 (:149-157) land above it:
//                 ... PrintNow | sep(21) | rows | sep | Restore | OpenAll |
//                 Empty | sep | Exit.
//   flat, size==0: block removed (:124-131) -> plain 23 entries.
//   submenu, size>0: the same block lives in the "Recent Files" popup
//                 (updateMenu builds it into the popup's HMENU at 0..4,
//                 rows at 0+j); popup parent at posBase + a separator
//                 after it (:120-121).
//   submenu, size==0: parent + sep removed; the detached popup is
//                 unreachable dead weight on Windows.
// Windows edits the live HMENU eagerly on every add/remove; rebuilding at
// open time is the behavioural equivalent (Tier-2, header comment above).
- (void)_rebuildFileMenuRecentRegion:(NSMenu *)menu
{
	if (!_lastRecentFileList)
		return;

	// posBase = the "Exit" row (IDM_FILEMENU_EXISTCMDPOSITION). Windows'
	// RemoveMenu pass (:124-131) drops the previously built dynamic
	// region = everything between the rc prefix and Exit; rebuild from
	// the static 23 entries on every open.
	const NSInteger posBase = IDM_FILEMENU_EXISTCMDPOSITION;
	const int size = _lastRecentFileList->getSize();
	const bool subMenu = _lastRecentFileList->isSubMenuMode();

	while ((NSInteger)menu.numberOfItems > posBase + 1)
		[menu removeItemAtIndex:posBase];

	if (size == 0)
	{
		// Empty branch (:124-131): block + parent removed, the menu is the
		// plain 23 rc entries again.
		return;
	}

	NppParameters& nppParam = NppParameters::getInstance();

	// The three fixed rows (updateMenu :95-107; English fallbacks verbatim
	// — NativeLangSpeaker seam lands Phase 61).
	NSMenuItem *(^fixedRow)(NSString *, NSInteger) = ^NSMenuItem *(NSString *title, NSInteger cmd) {
		NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:title
		                                            action:@selector(nppInvoke:)
		                                     keyEquivalent:@""];
		it.target = self;
		it.tag = cmd;
		return it;
	};

	// The block built into the File menu (flat) or the popup (submenu
	// mode): [sep, Restore, OpenAll, Empty, sep] then the recent rows
	// inserted above it — the reference's insert order (updateMenu
	// :110-115 + :149-157), which lands the rows on top.
	NSMenu *target = menu;
	NSInteger insertBase = posBase;
	if (subMenu)
	{
		// updateMenu :88 builds the block into the popup's own HMENU at
		// 0..4, the rows at 0+j (popup = rows | sep | Restore | OpenAll |
		// Empty | sep).
		target = [[NSMenu alloc] initWithTitle:@"Recent Files"];
		insertBase = 0;
	}

	[target insertItem:[NSMenuItem separatorItem] atIndex:insertBase];
	[target insertItem:fixedRow(@"Restore Recent Closed File", IDM_FILE_RESTORELASTCLOSEDFILE) atIndex:insertBase + 1];
	[target insertItem:fixedRow(@"Open All Recent Files", IDM_OPEN_ALL_RECENT_FILE) atIndex:insertBase + 2];
	[target insertItem:fixedRow(@"Empty Recent Files List", IDM_CLEAN_RECENT_FILE_LIST) atIndex:insertBase + 3];
	[target insertItem:[NSMenuItem separatorItem] atIndex:insertBase + 4];
	for (int j = 0; j < size; ++j)
	{
		[target insertItem:[self _recentRowAt:j customLength:nppParam.getRecentFileCustomLength()]
		         atIndex:insertBase + j];
	}

	if (subMenu)
	{
		// updateMenu :120-121: parent at posBase (above Exit) + a separator
		// after it -> ... sep(21) | Recent Files | sep | Exit.
		NSMenuItem *parent = [[NSMenuItem alloc] initWithTitle:@"Recent Files"
		                                                action:nil
		                                         keyEquivalent:@""];
		parent.submenu = target;
		NppMenuItemSetMnemonic(parent, 0);	// "&Recent Files" (updateMenu :101)
		[menu insertItem:parent atIndex:posBase];
		[menu insertItem:[NSMenuItem separatorItem] atIndex:posBase + 1];
	}
}

// One recent row: BuildMenuFileName(customLength, pos, path) numbered
// "1. ..." (updateMenu :154, default ordinal=true), tag = the row's
// allocated menu id (popFirstAvailableID slot).
- (NSMenuItem *)_recentRowAt:(int)pos customLength:(int)customLength
{
	NSString *label = nppBuildMenuFileName(customLength, static_cast<unsigned int>(pos),
	                                       _lastRecentFileList->getIndex(pos), true);
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:label
	                                              action:@selector(nppInvoke:)
	                                       keyEquivalent:@""];
	item.target = self;
	item.tag = _lastRecentFileList->getId(pos);
	// BuildMenuFileName's ordinal prefix is "&1: ..." — the digit is the
	// access key (same as the Window-menu MRU rows).
	NppMenuItemSetMnemonic(item, 0);
	return item;
}

// ---------------------------------------------------------------------------
// Phase-12 command helpers (Windows counterparts named at each body)
// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Phase-12 command helpers (Windows counterparts named at each body)
// ---------------------------------------------------------------------------

// Notepad_plus.cpp:168-205 — GetLocalTime + GetDateFormatEx/GetTimeFormatEx
// map to NSDateFormatter with the user's locale (DATE_SHORTDATE/DATE_LONGDATE
// ↔ short/long date style). TIME_NOSECONDS: the Windows flag renders the
// time without seconds — the locale's short time pattern already has no
// seconds, so it is the exact equivalent. The default order is TIME + " " +
// DATE (Microsoft Notepad behaviour), reversed when
// nppAppDefaults()._dateTimeReverseDefaultOrder (field added here to the
// NppAppDefaults surface, Parameters.h NppGUI default false).
- (void)editInsertDateTime:(BOOL)isLong
{
	NSDate *now = [NSDate date];
	NSLocale *locale = [NSLocale currentLocale];

	NSDateFormatter *dateFmt = [[NSDateFormatter alloc] init];
	dateFmt.dateStyle = isLong ? NSDateFormatterLongStyle : NSDateFormatterShortStyle;
	dateFmt.timeStyle = NSDateFormatterNoStyle;
	dateFmt.locale = locale;

	NSDateFormatter *timeFmt = [[NSDateFormatter alloc] init];
	timeFmt.dateStyle = NSDateFormatterNoStyle;
	timeFmt.timeStyle = NSDateFormatterShortStyle;	// TIME_NOSECONDS
	timeFmt.locale = locale;

	NSString *dateStr = [dateFmt stringFromDate:now];
	NSString *timeStr = [timeFmt stringFromDate:now];

	NSString *dateTimeStr = nppAppDefaults()._dateTimeReverseDefaultOrder
		? [NSString stringWithFormat:@"%@ %@", dateStr, timeStr]	// DATE + TIME
		: [NSString stringWithFormat:@"%@ %@", timeStr, dateStr];	// TIME + DATE (default)

	NppEditorView *ev = _viewManager.editView;
	[ev execute:SCI_BEGINUNDOACTION];
	[ev replaceSelWith:@""];						// SCI_REPLACESEL, ""
	[ev addGenericText:dateTimeStr];				// addGenericText — UTF-8 aware
	[ev execute:SCI_ENDUNDOACTION];
}

// Native equivalent of the Win32 MessageBox(text, title, MB_OK | style)
// used by the Column Mode Tip and the SortingError boxes.
// A MB_YESNO box, the counterpart of the reference's
// `_nativeLangSpeaker.messageBox(…, MB_YESNO)`. Both of the encoding commands'
// warnings use it ("SaveCurrentModifWarning" and "LoseUndoAbilityWarning",
// NppCommands.cpp:3167/3184) — same text, different caption, exactly as the
// reference writes them. The fileOps seam answers when a suite installed it, so
// the two prompts are testable without a human in the loop; the seam speaks the
// NSAlert button-return convention (kYes/kNo, the same one the p23/p24 suites
// use), so both that and a literal IDYES are accepted here.
- (NSInteger)messageBoxYesNo:(NSString *)text title:(NSString *)title
{
	const NSInteger answer = _fileOpsConfirmHandler
		? _fileOpsConfirmHandler(text, title)
		: [self _runYesNoAlert:text title:title];

	return (answer == NSAlertFirstButtonReturn || answer == IDYES) ? IDYES : IDNO;
}

// The real two-button box behind messageBoxYesNo:title:.
- (NSInteger)_runYesNoAlert:(NSString *)text title:(NSString *)title
{
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = text;
	[alert addButtonWithTitle:@"Yes"];			// NSAlertFirstButtonReturn == IDYES
	[alert addButtonWithTitle:@"No"];			// NSAlertSecondButtonReturn == IDNO
	alert.alertStyle = NSAlertStyleWarning;		// MB_ICONQUESTION has no macOS twin
	return [alert runModal];
}

// GetMenuString(_mainMenuHandle, cmdID, MF_BYCOMMAND) — the reference reads a
// command's own menu label back out of the main menu, which is how the status
// bar's encoding part gets "Big5" or "KOI8-U" instead of a name Notepad++ made
// up (Notepad_plus.cpp:3305-3320). The port's items carry their command id in
// `tag` (set by _addItemTo:title:cmdID:), so the lookup is a walk by tag.
// Win32 appends the accelerator text after a '\t' and the reference strips it;
// AppKit keeps the key equivalent out of the title, so the strip is a no-op
// here — kept anyway, because the two functions should do the same thing.
- (NSString *)menuTitleForCommandId:(NSInteger)cmdID
{
	__block NSString *found = nil;
	void (^walk)(NSMenu *);
	__block void (^walkBlock)(NSMenu *) = nil;
	walk = ^(NSMenu *menu) {
		for (NSMenuItem *it in menu.itemArray)
		{
			if (found)
				return;
			if (it.tag == cmdID && !found)
			{
				NSString *s = it.title ?: @"";
				const NSRange tab = [s rangeOfString:@"\t"];
				found = tab.location == NSNotFound ? s : [s substringToIndex:tab.location];
				return;
			}
			if (it.submenu)
				walkBlock(it.submenu);
		}
	};
	walkBlock = walk;
	// The dispatcher's own top-level menus are the port's main menu (Windows reads
	// _mainMenuHandle), so they are searched first: a launch that runs with the minimal
	// system menu bar — a suite launch, or a headless one — still answers the lookup,
	// because the answer is about the menu the rc declares, not about which menu bar
	// happens to be installed right now.
	for (NSMenu *menu in _menuCache.allValues)
	{
		if (found)
			break;
		walk(menu);
	}
	if (!found && NSApp.mainMenu)
		walk(NSApp.mainMenu);
	return found;
}

- (void)messageBoxOk:(NSString *)text title:(NSString *)title
{
	if (self.messageBoxOkNoticeHandler)
	{
		self.messageBoxOkNoticeHandler(text, title);
		return;
	}
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = title;
	alert.informativeText = text;
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
}

// Notepad_plus.cpp:1321 replaceInOpenedFiles (the WM_REPLACEALL_INOPENEDDOC
// body, NppBigSwitch.cpp:482) — Replace All in All Opened Documents. The
// reference parks each buffer's document on _invisibleEditView, wraps the
// per-buffer processAll(ProcessReplaceAll, isEntireDoc) in an undo group and
// accumulates the count; cloned (sub-view) documents and read-only buffers
// are skipped. PORT notes: the scratch view is the reference's
// _invisibleEditView merged into FileManager's _pscratchTilla (see the
// scratchEditor property); setCodePageForInvisibleView (:1343) is a Tier-4
// no-op (documents are always SC_CP_UTF8, Phase 10); the options are copied
// from the dialog (_env — the engine's _regexEmptyStringFound out-flag lands
// on the copy, only the Phase-27 Count/Mark tooltips read it); a buffer that
// actually changed is marked dirty directly — the reference reaches
// setDirty through the invisible view's SCN_SAVEPOINTLEFT branch
// (NppNotification.cpp:110-116), which the port's scratch-view filter
// (editorScintillaNotification) deliberately does not mirror.
- (void)replaceInOpenedFiles
{
	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!scratch)
		return;

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));
	Buffer *const oldBuf = scratch->getCurrentBuffer();

	FindOption env = *_findDialog.getCurrentOptions;

	int nbTotal = 0;
	const bool isEntireDoc = true;
	bool hasInvalidRegExpr = false;

	NppDocTabModel *const mainTab = [_viewManager docTabForView:MAIN_VIEW];
	NppDocTabModel *const tabs[] = { mainTab, [_viewManager docTabForView:SUB_VIEW] };

	for (NppDocTabModel *docTab : tabs) {
		if (!docTab)
			continue;
		for (size_t i = 0, len = docTab->nbItem(); i < len; ++i) {
			const BufferID bufId = docTab->getBufferByIndex(i);

			if (docTab != mainTab && mainTab && mainTab->getIndexByBuffer(bufId) != -1)
				continue;                            // cloned doc — already done (:1369-1373)

			Buffer *pBuf = FileManager::getInstance().getBufferByID(bufId);
			if (!pBuf || pBuf->isReadOnly())
				continue;

			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));
			scratch->setCurrentBuffer(pBuf);

			scratch->execute(SCI_BEGINUNDOACTION);
			const int nb = nppProcessAll(scratch, ProcessReplaceAll, &env, isEntireDoc);
			scratch->execute(SCI_ENDUNDOACTION);

			if (nb == FIND_INVALID_REGULAR_EXPRESSION) {
				hasInvalidRegExpr = true;
				break;
			}
			nbTotal += nb;
			if (nb > 0)
				pBuf->setDirty(true);                // see the PORT note above
		}
		if (hasInvalidRegExpr)
			break;
	}

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));
	scratch->setCurrentBuffer(oldBuf);

	if (hasInvalidRegExpr) {
		[_findDialog setStatusbarMessageWithRegExprErr:scratch];
		return;
	}

	// enableCommand(IDM_FILE_SAVEALL, …) (:1412) — the port's menu items are
	// always enabled (the handlers guard), nothing to flip.
	std::wstring result;
	if (nbTotal == 1)
		result = L"Replace in Opened Files: 1 occurrence was replaced.";
	else
		result = stringReplace(L"Replace in Opened Files: $INT_REPLACE$ occurrences were replaced.",
		                       L"$INT_REPLACE$", std::to_wstring(nbTotal));
	[_findDialog setStatusbarMessage:result status:FSMessage];
}

#pragma mark - Phase 28: Find in Files / Replace in Files (Notepad_plus.cpp:1946-2560)

// The shared Progress panel (see the ivar note): the reference's stack
// objects are per-flow, the panel's open() re-runs the reset, so one
// instance serves every flow (the window is never on screen twice — the
// flows are synchronous and never overlap).
- (NppProgressPanel *)progressPanelForSearch
{
	if (!_progressPanel)
		_progressPanel = [[NppProgressPanel alloc] init];
	return _progressPanel;
}

// The open() hop, honoring progressPanelSuppressed (see the header): the
// suite/QA hosts keep the panel unopened, and an unopened panel is inert
// like the reference's Progress with _hwnd == NULL (isCancelled false,
// every setter a no-op — FindReplaceDlg.h:652 + .cpp:7062/7078).
- (void)openProgressPanel:(NppProgressPanel *)progress header:(const wchar_t *)header
{
	if (_progressPanelSuppressed)
		return;
	[progress openWithHeader:header parent:_window];
}

// Notepad_plus.cpp:2000 createFilelistForFiles — the discovery walk with
// the "Discovering file candidates..." panel + the MatchedFileNameProgress
// 20 Hz/cancel throttle (:1902, inlined below like the port's callback
// contract in NppFinder.h:319). Tier-3: the reference's worker thread for
// the progress window is replaced by the panel's modal-session pump (the
// search loop stays on the UI thread, exactly like the reference's frozen
// main thread — only the panel stays responsive).
- (BOOL)createFilelistForFiles:(std::vector<SearchCandidate> &)fileNames
{
	const std::wstring dir2Search = [_findDialog dir2Search];
	if (dir2Search.empty() || !nppDoesDirectoryExist(dir2Search.c_str()))
		return false;

	std::vector<std::wstring> patterns2Match;
	[_findDialog getAndValidatePatterns:patterns2Match];

	const bool isRecursive = [_findDialog isRecursive];
	const bool isInHiddenDir = [_findDialog isInHiddenDir];

	NppProgressPanel *progress = [self progressPanelForSearch];
	[self openProgressPanel:progress header:L"Discovering file candidates..."];   // discover-file-candidates-title
	[progress setInfo:L"" hits:0];

	__block auto lastUpdate = std::chrono::steady_clock::now();   // __block — the callback
	const NppMatchedFileNameProgress matchedFileNameProgress =
		^bool(const wchar_t *currentPath, int nbFound) {
			// MatchedFileNameProgress::report (:1922) — due() → cancel? →
			// setInfo + noteUpdated.
			if (std::chrono::steady_clock::now() - lastUpdate < std::chrono::milliseconds(50))
				return true;
			if ([progress isCancelled])
				return false;
			[progress setInfo:currentPath hits:nbFound];
			lastUpdate = std::chrono::steady_clock::now();
			return true;
		};

	nppGetMatchedFileNames(dir2Search.c_str(), 0, patterns2Match, fileNames,
	                       isRecursive, isInHiddenDir, matchedFileNameProgress);

	// :2019 — the reference evaluates !progress.isCancelled() while the
	// window is still open (the stack object's ~Progress closes it after
	// the return expression), so the flag is read before the port's close.
	const BOOL cancelled = [progress isCancelled];
	[progress close];

	return !cancelled;
}

// Notepad_plus.cpp:2051 replaceInFiles. Tier-4: replaceInFiles_mutex
// (:2049) guards the reference's worker-thread era; the port's flows all
// run on the UI thread, so the mutex would be inert.
- (void)replaceInFiles
{
	std::vector<SearchCandidate> fileList;
	if (![self createFilelistForFiles:fileList])
		return;

	std::vector<std::wstring> fileNames;
	fileNames.reserve(fileList.size());
	for (const auto &file : fileList)
		fileNames.push_back(file._path);

	[self replaceInFilelist:fileNames];
}

// Notepad_plus.cpp:2091 replaceInFilelist — the scratch-view replace loop.
// The reference parks each file's document on _invisibleEditView (the port's
// scratchEditor, see the replaceInOpenedFiles notes), replaces, and saves a
// buffer that actually changed. setCodePageForInvisibleView (:2128) is a
// Tier-4 no-op (documents are always SC_CP_UTF8).
- (void)replaceInFilelist:(std::vector<std::wstring> &)fileNames
{
	int nbTotal = 0;

	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!scratch)
		return;                                  // PORT guard (window-less host)

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));
	Buffer *const oldBuf = scratch->getCurrentBuffer();   // :2097 — manual restore pair

	NppProgressPanel *progress = [self progressPanelForSearch];
	const size_t filesCount = fileNames.size();
	size_t filesPerPercent = 1;

	if (filesCount > 1)
	{
		if (filesCount >= 200)
			filesPerPercent = filesCount / 100;

		[self openProgressPanel:progress header:L"Replace In Files progress..."];   // replace-in-files-progress-title
	}

	bool hasInvalidRegExpr = false;

	const NppGUI& nppGUI = NppParameters::getInstance().getNppGUI();
	FindOption env = *_findDialog.getCurrentOptions;
	NppSearchResultWindow *finder = _findDialog.finderPanel;   // replaceInFiles writes no
	NppFinderSink *sink = finder ? [finder engineSink] : nullptr;   // results — kept 1:1 null-safe

	for (size_t i = 0, updateOnCount = filesPerPercent; i < filesCount; ++i)
	{
		if ([progress isCancelled]) break;

		bool closeBuf = false;

		BufferID id = nppGUI._fif_ignoreunsavedChangesInOpenedFiles
		            ? BUFFER_INVALID
		            : FileManager::getInstance().getBufferFromName(fileNames.at(i).c_str());

		if (id == BUFFER_INVALID)
		{
			id = FileManager::getInstance().loadFile(fileNames.at(i).c_str());
			closeBuf = true;
		}

		if (id != BUFFER_INVALID)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(id);
			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));
			scratch->setCurrentBuffer(pBuf);

			const int nbReplaced = nppProcessAll(scratch, ProcessReplaceAll, &env, true,
			                                     nullptr, sink, fileNames.at(i).c_str());
			if (nbReplaced == FIND_INVALID_REGULAR_EXPRESSION)
			{
				hasInvalidRegExpr = true;
				// :2150 — the reference breaks without closing this buffer;
				// kept verbatim (the buffer leaks like the original's early
				// break: closeBuf is handled below only on the normal path).
				break;
			}
			nbTotal += nbReplaced;
			if (nbReplaced)
				FileManager::getInstance().saveBuffer(id, pBuf->getFullPathName());

			if (closeBuf)
				FileManager::getInstance().closeBuffer(id, scratch);
		}

		if (i == updateOnCount)
		{
			updateOnCount += filesPerPercent;
			[progress setPercent:(int)((i * 100) / filesCount) fileName:fileNames.at(i).c_str() hits:nbTotal];
		}
		else
			[progress setInfo:fileNames.at(i).c_str() hits:nbTotal];
	}

	[progress close];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));
	scratch->setCurrentBuffer(oldBuf);

	std::wstring result;
	if (nbTotal == 1)
		result = L"Replace in Files: 1 occurrence was replaced.";
	else
		result = stringReplace(L"Replace in Files: $INT_REPLACE$ occurrences were replaced.",
		                       L"$INT_REPLACE$", std::to_wstring(nbTotal));

	if (hasInvalidRegExpr)
		[_findDialog setStatusbarMessageWithRegExprErr:scratch];
	else
		[_findDialog setStatusbarMessage:result status:FSMessage];
}

// Notepad_plus.cpp:2268 findInFiles.
- (BOOL)findInFiles
{
	std::vector<SearchCandidate> fileNames;
	if (![self createFilelistForFiles:fileNames])
		return false;

	return [self findInFilelist:fileNames];
}

// Notepad_plus.cpp:2291 findInFilelist — the walker results into the
// Finder panel. The opened-buffer branch reuses the live document (edits
// included) unless "ignore unsaved changes" is on (_fif_ignoreunsaved-
// ChangesInOpenedFiles, :2336); everything else loads into the shared
// search scratch document (:2324 createSearchDocument). setCodePageFor-
// InvisibleView is the documented Tier-4 no-op; the SCI_SETCODEPAGE(0)
// (:2365) is kept for 1:1 (always UTF-8 in the port anyway).
- (BOOL)findInFilelist:(std::vector<SearchCandidate> &)fileNames
{
	int nbTotal = 0;

	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!scratch)
		return false;                            // PORT guard (window-less host)

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));

	[_findDialog beginNewFilesSearch];

	NppProgressPanel *progress = [self progressPanelForSearch];
	const size_t filesCount = fileNames.size();
	if (filesCount > 1)
		[self openProgressPanel:progress header:L"Find In Files progress..."];   // find-in-files-progress-title

	const bool isEntireDoc = true;
	bool hasInvalidRegExpr = false;

	const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
	FindOption env = *_findDialog.getCurrentOptions;
	NppFinderSink *sink = [_findDialog.finderPanel engineSink];

	Document scratchDoc = FileManager::getInstance().createSearchDocument();

	// MatchedFileNameProgress throttle (:2325/:2382 — due()/noteUpdated
	// around setPercent; the panel pump runs inside setPercent).
	auto lastUpdate = std::chrono::steady_clock::now();

	for (size_t i = 0; i < filesCount; ++i)
	{
		if ([progress isCancelled]) break;

		const wchar_t *filePath = fileNames.at(i)._path.c_str();

		BufferID id = nppGui._fif_ignoreunsavedChangesInOpenedFiles
		            ? BUFFER_INVALID
		            : FileManager::getInstance().getBufferFromName(filePath);

		if (id != BUFFER_INVALID)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(id);
			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));

			const int nb = nppProcessAll(scratch, ProcessFindAll, &env, isEntireDoc,
			                             nullptr, sink, filePath);
			if (nb == FIND_INVALID_REGULAR_EXPRESSION)
			{
				hasInvalidRegExpr = true;
				break;
			}
			nbTotal += nb;
		}
		else if (scratchDoc)
		{
			if (scratch->execute(SCI_GETDOCPOINTER) != scratchDoc)
				scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(scratchDoc));

			SearchLoadResult loaded = FileManager::getInstance().loadFileContentForSearch(
				{ scratchDoc, filePath, fileNames.at(i)._size, scratch });
			if (loaded._ok)
			{
				scratch->execute(SCI_SETCODEPAGE, 0);   // :2365 (Tier-4 no-op, kept)

				const int nb = nppProcessAll(scratch, ProcessFindAll, &env, isEntireDoc,
				                             nullptr, sink, filePath);
				if (nb == FIND_INVALID_REGULAR_EXPRESSION)
				{
					hasInvalidRegExpr = true;
					break;
				}
				nbTotal += nb;
			}
		}

		if (std::chrono::steady_clock::now() - lastUpdate >= std::chrono::milliseconds(50))
		{
			[progress setPercent:(int)((i * 100) / filesCount) fileName:filePath hits:nbTotal];
			lastUpdate = std::chrono::steady_clock::now();
		}
	}

	[progress close];

	[_findDialog finishFilesSearch:nbTotal countSearched:(int)filesCount
	     searchedEntireNotSelection:isEntireDoc];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));
	FileManager::getInstance().releaseSearchDocument(scratchDoc);

	[_findDialog putFindResult:nbTotal];

	if (hasInvalidRegExpr)
	{
		[_findDialog setStatusbarMessageWithRegExprErr:scratch];
		return false;
	}

	if (nbTotal > 0 && !nppGui._findDlgAlwaysVisible)
		[_findDialog hideWindow];              // _findReplaceDlg.display(false)

	return true;
}

// Phase 29 — "Find in these search results..." (NPPM_INTERNAL_FINDINFINDERDLG
// FindReplaceDlg.cpp:6505-6513 → NppBigSwitch.cpp:562-578 doDialog): the
// dialog remembers the source panel; Find All runs the flow below (its
// WM_FINDALL_INCURRENTFINDER, NppBigSwitch.cpp:510-518).
- (void)findInFinderFromPanel:(NppSearchResultWindow *)panel
{
	if (!_findInFinderDlg)
	{
		_findInFinderDlg = [[NppFindInFinderDialog alloc] init];
		__weak NppCommandDispatcher *wself = self;
		_findInFinderDlg.findAllHandler = ^(NppSearchResultWindow *source, FindOption *opt) {
			[wself findInFinderFilesFrom:source options:opt];
		};
	}
	[_findInFinderDlg showDialogForSourcePanel:panel];
}

// Notepad_plus.cpp:2183-2266 findInFinderFiles (Phase 29, the
// WM_FINDALL_INCURRENTFINDER body NppBigSwitch.cpp:510-518): the source
// panel's result files scanned into a NEW volatile finder panel
// (createFinder, FindReplaceDlg.cpp:4065 — the volatileFinderCreator seam),
// the "Search only in found lines" filter through the source panel's
// engine gate. The scratch-view mechanics mirror findInFilelist (the
// reference's two flows differ only in op, sink, gate and the opened-buffer
// branch lacking the nb accumulation order).
- (void)findInFinderFilesFrom:(NppSearchResultWindow *)source options:(FindOption *)opt
{
	if (!source || !opt)
		return;

	NppSearchResultWindow *dest = [_findDialog createVolatileFinder];
	if (!dest)
		return;

	int nbTotal = 0;

	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!scratch)
		return;                                  // PORT guard (window-less host)

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));

	const std::vector<std::wstring> fileNames = [source getResultFilePaths:false];

	[dest beginNewFilesSearchWithSearchName:opt->_str2Search.c_str()];

	NppProgressPanel *progress = [self progressPanelForSearch];
	const size_t filesCount = fileNames.size();
	if (filesCount > 1)
		[self openProgressPanel:progress header:L"Find In Files progress..."];   // :2198-2202

	const NppGUI &nppGui = NppParameters::getInstance().getNppGUI();
	NppFinderSink *sink = [dest engineSink];
	const NppFinderGate *gate = [source engineGate];

	Document scratchDoc = FileManager::getInstance().createSearchDocument();

	// MatchedFileNameProgress throttle (:2210/:2252-2256).
	auto lastUpdate = std::chrono::steady_clock::now();

	for (size_t i = 0; i < filesCount; ++i)
	{
		if ([progress isCancelled]) break;       // :2214

		const wchar_t *filePath = fileNames.at(i).c_str();

		BufferID id = nppGui._fif_ignoreunsavedChangesInOpenedFiles
		            ? BUFFER_INVALID             // :2218
		            : FileManager::getInstance().getBufferFromName(filePath);

		int nb = 0;
		if (id != BUFFER_INVALID)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(id);
			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));
			nb = nppProcessAll(scratch, ProcessFindInFinder, opt, true,
			                   nullptr, sink, filePath, -1, gate);
		}
		else if (scratchDoc)
		{
			if (scratch->execute(SCI_GETDOCPOINTER) != scratchDoc)
				scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(scratchDoc));

			SearchLoadResult loaded = FileManager::getInstance().loadFileContentForSearch(
				{ scratchDoc, filePath, -1, scratch });
			if (loaded._ok)
			{
				scratch->execute(SCI_SETCODEPAGE, 0);   // :2237 (Tier-4 no-op, kept)
				nb = nppProcessAll(scratch, ProcessFindInFinder, opt, true,
				                   nullptr, sink, filePath, -1, gate);
			}
		}

		if (nb == FIND_INVALID_REGULAR_EXPRESSION)
			break;                                 // :2247

		nbTotal += nb;

		if (std::chrono::steady_clock::now() - lastUpdate >= std::chrono::milliseconds(50))
		{
			[progress setPercent:(int)((i * 100) / filesCount) fileName:filePath hits:nbTotal];
			lastUpdate = std::chrono::steady_clock::now();
		}
	}
	[progress close];

	const bool searchedInSelection = false;      // :2257-2258
	[dest finishFilesSearch:nbTotal countSearched:(int)filesCount
     searchedEntireNotSelection:!searchedInSelection findOptions:opt];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));
	FileManager::getInstance().releaseSearchDocument(scratchDoc);
}

// NPPM_INTERNAL_REMOVEFINDER (FindReplaceDlg.cpp:6409-6416) — "Close these
// search results": volatile panels only (DMMHIDE + setClosed(true); the
// object stays owned app-side like the reference's _findersOfFinder). The
// port's removeDockablePanel: is the tab-removing counterpart.
- (void)removeFinderPanel:(NppSearchResultWindow *)panel
{
	if ([panel canBeVolatiled])
		[_docking removeDockablePanel:panel];
}

// Notepad_plus.cpp:2405 findInOpenedFiles — every document in both tab
// bars (clones searched once — the sub-tab skips buffers the main tab
// owns). WM_FINDALL_INOPENEDDOC ignores the return value (:2455).
- (void)findInOpenedFiles
{
	int nbTotal = 0;

	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!scratch)
		return;                                  // PORT guard (window-less host)

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));

	const bool isEntireDoc = true;
	bool hasInvalidRegExpr = false;

	[_findDialog beginNewFilesSearch];

	FindOption env = *_findDialog.getCurrentOptions;
	NppFinderSink *sink = [_findDialog.finderPanel engineSink];

	size_t nbUniqueBuffers = 0;

	NppDocTabModel *const mainTab = [_viewManager docTabForView:MAIN_VIEW];
	if (mainTab)
	{
		for (size_t i = 0, len = mainTab->nbItem(); i < len; ++i)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(mainTab->getBufferByIndex(i));
			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));

			const int nb = nppProcessAll(scratch, ProcessFindAll, &env, isEntireDoc,
			                             nullptr, sink, pBuf->getFullPathName());
			if (nb == FIND_INVALID_REGULAR_EXPRESSION)
			{
				hasInvalidRegExpr = true;
				break;
			}
			nbTotal += nb;
		}

		nbUniqueBuffers = mainTab->nbItem();     // :2443
	}

	NppDocTabModel *const subTab = [_viewManager docTabForView:SUB_VIEW];
	if (!hasInvalidRegExpr && subTab)
	{
		for (size_t i = 0, len2 = subTab->nbItem(); i < len2; ++i)
		{
			Buffer *pBuf = FileManager::getInstance().getBufferByID(subTab->getBufferByIndex(i));
			if (mainTab && mainTab->getIndexByBuffer(pBuf) != -1)
				continue;                        // clone — already searched (:2452)

			scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));

			const int nb = nppProcessAll(scratch, ProcessFindAll, &env, isEntireDoc,
			                             nullptr, sink, pBuf->getFullPathName());
			if (nb == FIND_INVALID_REGULAR_EXPRESSION)
			{
				hasInvalidRegExpr = true;
				break;
			}
			nbTotal += nb;
			++nbUniqueBuffers;
		}
	}

	[_findDialog finishFilesSearch:nbTotal countSearched:(int)nbUniqueBuffers
	     searchedEntireNotSelection:isEntireDoc];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));

	[_findDialog putFindResult:nbTotal];

	if (hasInvalidRegExpr)
	{
		[_findDialog setStatusbarMessageWithRegExprErr:scratch];
		return;
	}

	if (nbTotal > 0)
	{
		const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		if (!nppGui._findDlgAlwaysVisible)
			[_findDialog hideWindow];
	}
}

// Notepad_plus.cpp:2505 findInCurrentFile — the current document into the
// panel; !isEntireDoc searches the main selection (restored onto the
// scratch view, :2528-2537; a whole-document selection degrades to
// isEntireDoc, :2535).
- (BOOL)findInCurrentFile:(BOOL)isEntireDoc
{
	int nbTotal = 0;

	NppEditorView *currentView = _viewManager.editView;
	Buffer *pBuf = currentView ? [currentView getCurrentBuffer] : nullptr;
	NppEditorView *scratchView = _scratchEditor;
	ScintillaEditView *scratch = scratchView ? [scratchView nppEngine] : nullptr;
	if (!pBuf || !scratch)
		return false;                            // PORT guard (window-less host)

	// Remember the selection before switching view (:2510 getSelection).
	const Sci_CharacterRangeFull mainSelection = [currentView nppEngine]->getSelection();

	const Document oldDoc = static_cast<Document>(scratch->execute(SCI_GETDOCPOINTER));

	[_findDialog beginNewFilesSearch];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(pBuf->getDocument()));

	if (!isEntireDoc)
	{
		const auto docLength = scratch->execute(SCI_GETLENGTH);

		if ((mainSelection.cpMin > 0) || (mainSelection.cpMax < docLength))
		{
			scratch->execute(SCI_SETSELECTIONSTART, mainSelection.cpMin);
			scratch->execute(SCI_SETSELECTIONEND, mainSelection.cpMax);
		}
		else
		{
			isEntireDoc = true;
		}
	}

	FindOption env = *_findDialog.getCurrentOptions;
	NppFinderSink *sink = [_findDialog.finderPanel engineSink];
	bool hasInvalidRegExpr = false;

	const int nb = nppProcessAll(scratch, ProcessFindAll, &env, isEntireDoc,
	                             nullptr, sink, pBuf->getFullPathName());
	if (nb == FIND_INVALID_REGULAR_EXPRESSION)
		hasInvalidRegExpr = true;
	else
		nbTotal += nb;

	[_findDialog finishFilesSearch:nbTotal countSearched:1
	     searchedEntireNotSelection:isEntireDoc];

	scratch->execute(SCI_SETDOCPOINTER, 0, reinterpret_cast<sptr_t>(oldDoc));

	[_findDialog putFindResult:nbTotal];

	if (hasInvalidRegExpr)
	{
		[_findDialog setStatusbarMessageWithRegExprErr:scratch];
		return false;
	}

	if (nbTotal > 0)
	{
		const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		if (!nppGui._findDlgAlwaysVisible)
			[_findDialog hideWindow];
	}

	return true;
}

// ---- Phase 30 — blank operations (Notepad_plus.cpp:1428-1830) ---------------

// Notepad_plus.cpp:1713 doTrim() — verbatim. The reference's
// _findReplaceDlg.processAll(ProcessReplaceAll, &env, isEntireDoc) maps to
// the nppProcessAll seam (Phase 28); its read-only guard + "Replace All:
// Cannot replace text. The current document is read only." status message
// (FindReplaceDlg.cpp:3401-3407) lives on this side of the seam, matching
// the NppFindDialog precedent — the tail (first-visible-line restore,
// selection restore when nothing changed) still runs after the bail,
// exactly like the reference.
- (void)doTrim:(npp_trim_op)whichPart
{
	NppEditorView *ev = _viewManager.editView;
	ScintillaEditView *engine = [ev nppEngine];

	// whichPart : line head or line tail or line both
	FindOption env;
	if (whichPart == lineHeader)
	{
		env._str2Search = L"^[\\t ]+";
	}
	else if (whichPart == lineTail)
	{
		env._str2Search = L"[\\t ]+$";
	}
	else if (whichPart == lineBoth)
	{
		env._str2Search = L"^[\\t ]+|[\\t ]+$";
	}
	else
		return;
	env._str4Replace = L"";
	env._searchType = FindRegex;
	const intptr_t mainSelAnchor = [ev execute:SCI_GETANCHOR];
	const intptr_t mainSelCaretPos = [ev execute:SCI_GETCURRENTPOS];
	const bool isEntireDoc = (mainSelAnchor == mainSelCaretPos);
	const intptr_t docLength = [ev execute:SCI_GETLENGTH];
	const intptr_t firstVisibleLine = [ev execute:SCI_GETFIRSTVISIBLELINE];

	// block selection is not supported
	if (([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_RECTANGLE) || ([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_THIN))
		return;

	// auto-expand of partially selected lines
	if (!isEntireDoc)
	{
		env._isInSelection = !isEntireDoc;
		intptr_t startPos = [ev execute:SCI_GETSELECTIONSTART];
		const intptr_t startLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)startPos];
		intptr_t endPos = [ev execute:SCI_GETSELECTIONEND];
		const intptr_t endLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];

		if (startPos != [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)startLine])
			startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)startLine];

		if (endPos != [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)endLine] && endPos < [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)endLine])
			endPos = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)endLine];

		[ev execute:SCI_SETSEL withW:(uptr_t)startPos withL:endPos];
	}

	if (engine->getCurrentBuffer() && engine->getCurrentBuffer()->isReadOnly())
	{
		// FindReplaceDlg::processAll's guard (see header comment): the
		// localized find-status-replaceall-readonly string.
		[_findDialog setStatusbarMessage:L"Replace All: Cannot replace text. The current document is read only."
		                          status:FSNotFound];
	}
	else
	{
		nppProcessAll(engine, ProcessReplaceAll, &env, isEntireDoc);
	}

	// keep the view, replacing in a selection scrolls to it
	[ev execute:SCI_SETFIRSTVISIBLELINE withW:(uptr_t)firstVisibleLine];

	// restore original selection if nothing has changed
	if (!isEntireDoc && (docLength == [ev execute:SCI_GETLENGTH]))
	{
		[ev execute:SCI_SETANCHOR withW:(uptr_t)mainSelAnchor];
		[ev execute:SCI_SETCURRENTPOS withW:(uptr_t)mainSelCaretPos];
	}
}

// Notepad_plus.cpp:1771 eol2ws() — verbatim.
- (void)eol2ws
{
	NppEditorView *ev = _viewManager.editView;
	const bool isEntireDoc = ([ev execute:SCI_GETANCHOR] == [ev execute:SCI_GETCURRENTPOS]);

	// block selection is not supported
	if (([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_RECTANGLE) || ([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_THIN))
		return;

	[ev execute:(isEntireDoc ? SCI_TARGETWHOLEDOCUMENT : SCI_TARGETFROMSELECTION)];
	[ev execute:SCI_LINESJOIN];
}

// Notepad_plus.cpp:1783 removeEmptyLine() — verbatim. The Boost regex engine
// (Phase 26) supports the atomic group in the blank-contained pattern, and
// the POSIX tail search runs through the core seam's searchInTarget/
// replaceTarget pair (SCI_SETSEARCHFLAGS SCFIND_REGEXP|SCFIND_POSIX kept).
// The read-only guard mirrors doTrim's (the reference's processAll bail);
// on a read-only document the tail replaceTarget is also blocked by the
// view's SCI_SETREADONLY state, like Windows.
- (void)removeEmptyLine:(BOOL)isBlankContained
{
	NppEditorView *ev = _viewManager.editView;
	ScintillaEditView *engine = [ev nppEngine];

	// whichPart : line head or line tail
	FindOption env;
	if (isBlankContained)
	{
		env._str2Search = L"^(?>[\\t ]*[\\r\\n]+)+";
	}
	else
	{
		env._str2Search = L"^[\\r\\n]+";
	}
	env._str4Replace = L"";
	env._searchType = FindRegex;
	const intptr_t mainSelStart = [ev execute:SCI_GETSELECTIONSTART];
	const intptr_t mainSelEnd = [ev execute:SCI_GETSELECTIONEND];
	const intptr_t mainSelLength = mainSelEnd - mainSelStart;
	const bool isEntireDoc = mainSelLength == 0;
	env._isInSelection = !isEntireDoc;

	if (engine->getCurrentBuffer() && engine->getCurrentBuffer()->isReadOnly())
	{
		[_findDialog setStatusbarMessage:L"Replace All: Cannot replace text. The current document is read only."
		                          status:FSNotFound];
	}
	else
	{
		nppProcessAll(engine, ProcessReplaceAll, &env, isEntireDoc);
	}

	// remove the last line if it's an empty line.
	const intptr_t lastLineDoc = [ev execute:SCI_GETLINECOUNT] - 1;
	const wchar_t* str2Search = isBlankContained ? L"[\\r\\n]+^[\\t ]*$|^[\\t ]+$" : L"[\\r\\n]+^$";
	intptr_t startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(lastLineDoc - 1)];
	intptr_t endPos = [ev execute:SCI_GETLENGTH];
	if (!isEntireDoc)
	{
		startPos = [ev execute:SCI_GETSELECTIONSTART];
		endPos = [ev execute:SCI_GETSELECTIONEND];
		const intptr_t endLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];
		if (endPos != ([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)endLine] + [ev execute:SCI_LINELENGTH withW:(uptr_t)endLine]))
			return;
	}
	[ev execute:SCI_SETSEARCHFLAGS withW:(uptr_t)(SCFIND_REGEXP | SCFIND_POSIX)];
	const intptr_t posFound = engine->searchInTarget(str2Search, std::wcslen(str2Search), startPos, endPos);
	if (posFound >= 0)
		engine->replaceTarget(L"", posFound, endPos);
}

// Notepad_plus.cpp:1428 wsTabConvert() — verbatim, including the reference's
// caret-tracking quirks (the inner space2Tab branches use `i <=
// currentPosInLine` while the loop tail uses `i < currentPosInLine`, and the
// tab2Space branch counts the replacing spaces). Tier-4 dropped: the raw
// new/delete pairs stay (same lifetimes), the SCI_GETTARGETTEXT buffer dance
// stays.
- (void)wsTabConvert:(npp_space_tab)whichWay
{
	NppEditorView *ev = _viewManager.editView;

	// block selection is not supported
	if (([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_RECTANGLE) || ([ev execute:SCI_GETSELECTIONMODE] == SC_SEL_THIN))
		return;

	const intptr_t tabWidth = [ev execute:SCI_GETTABWIDTH];
	const intptr_t currentPos = [ev execute:SCI_GETCURRENTPOS];
	const intptr_t currentLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)currentPos];
	const intptr_t currentPosInLine = currentPos - [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)currentLine];

	intptr_t startLine = 0;
	intptr_t endLine = [ev lastZeroBasedLineNumber];
	intptr_t endLineCorrect = endLine;
	intptr_t dataLength = [ev execute:SCI_GETLENGTH] + 1;
	const intptr_t mainSelAnchor = [ev execute:SCI_GETANCHOR];
	const bool isEntireDoc = (mainSelAnchor == currentPos);

	// restore original selection if nothing has changed
	auto restoreSelection = [ev, mainSelAnchor, currentPos, isEntireDoc]()
	{
		if (!isEntireDoc)
		{
			[ev execute:SCI_SETANCHOR withW:(uptr_t)mainSelAnchor];
			[ev execute:SCI_SETCURRENTPOS withW:(uptr_t)currentPos];
		}
	};

	// auto-expand of partially selected lines
	if (!isEntireDoc)
	{
		intptr_t startPos = [ev execute:SCI_GETSELECTIONSTART];
		startLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)startPos];
		intptr_t endPos = [ev execute:SCI_GETSELECTIONEND];
		endLine = endLineCorrect = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];

		if (startPos != [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)startLine])
			startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)startLine];

		if (endPos == [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)endLine])
			endLineCorrect = endLine - 1;
		else if (endPos < [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)endLine])
			endPos = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)endLine];

		dataLength = endPos - startPos + 1;
		[ev execute:SCI_SETSEL withW:(uptr_t)startPos withL:endPos];
	}

	if (dataLength < 2)
	{
		restoreSelection();
		return;
	}

	intptr_t changeDataCount = 0;
	intptr_t newCurrentPos = 0;
	std::vector<intptr_t> folding;

	[ev execute:SCI_BEGINUNDOACTION];

	for (intptr_t idx = startLine; idx < endLineCorrect + 1; ++idx)
	{
		const intptr_t startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)idx];
		const intptr_t endPos = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)idx];
		dataLength = endPos - startPos + 1;

		char * source = new char[dataLength];
		if (source == NULL)
			continue;

		source[dataLength - 1] = '\0'; // make sure to have correct data termination
		[ev execute:SCI_SETTARGETRANGE withW:(uptr_t)startPos withL:endPos];
		[ev execute:SCI_GETTARGETTEXT withW:0 withL:(sptr_t)source];

		intptr_t count = 0;
		intptr_t column = 0;
		intptr_t tabStop = tabWidth - 1;   // remember, counting from zero !
		bool onlyLeading = false;

		if (whichWay == tab2Space)
		{
			// count how many tabs are there
			for (const char * ch = source; *ch; ++ch)
			{
				if (*ch == '\t')
					++count;
			}
			if (count == 0)
			{
				delete [] source;
				continue;
			}
		}
		// allocate tabwidth-1 chars extra per tab, just to be safe
		const size_t newLen = dataLength + count * (tabWidth - 1) + 1;
		char * destination = new char[newLen];
		if (destination == NULL)
		{
			delete [] source;
			continue;
		}
		char * dest = destination;
		intptr_t changeDataLineCount = 0;

		switch (whichWay)
		{
			case tab2Space:
			{
				// rip through each line of the file
				for (int i = 0; source[i] != '\0'; ++i)
				{
					if (source[i] == '\t')
					{
						const intptr_t insertTabs = tabWidth - (column % tabWidth);
						for (int j = 0; j < insertTabs; ++j)
						{
							*dest++ = ' ';
							changeDataCount++;
							changeDataLineCount++;
							if (idx == currentLine && i < currentPosInLine)
								++newCurrentPos;
						}
						column += insertTabs;
					}
					else
					{
						*dest++ = source[i];
						if (idx == currentLine && i < currentPosInLine)
							++newCurrentPos;
						if ((source[i] == '\n') || (source[i] == '\r'))
							column = 0;
						else if ((source[i] & 0xC0) != 0x80)  // UTF_8 support: count only bytes that don't start with 10......
							++column;
					}
				}
				*dest = '\0';
				break;
			}
			case space2TabLeading:
			{
				onlyLeading = true;
			}
			[[fallthrough]];
			case space2TabAll:
			{
				bool nextChar = false;
				int counter = 0;
				bool nonSpaceFound = false;
				for (int i = 0; source[i] != '\0'; ++i)
				{
					if (nonSpaceFound == false)
					{
						while (source[i + counter] == ' ')
						{
							if ((column + counter) == tabStop)
							{
								tabStop += tabWidth;
								if (counter >= 1)        // counter is counted from 0, so counter >= max-1
								{
									*dest++ = '\t';
									changeDataCount++;
									changeDataLineCount++;
									i += counter;
									column += counter + 1;
									counter = 0;
									nextChar = true;
									if (idx == currentLine && i <= currentPosInLine)
										++newCurrentPos;
									break;
								}
								else if (source[i + 1] == ' ' || source[i + 1] == '\t')  // if followed by space or TAB, convert even a single space to TAB
								{
									*dest++ = '\t';
									changeDataCount++;
									changeDataLineCount++;
									i++;
									column += 1;
									counter = 0;
									if (idx == currentLine && i <= currentPosInLine)
										++newCurrentPos;
								}
								else       // single space, don't convert it to TAB
								{
									*dest++ = source[i];
									column += 1;
									counter = 0;
									nextChar = true;
									if (idx == currentLine && i <= currentPosInLine)
										++newCurrentPos;
									break;
								}
							}
							else
								++counter;
						}

						if (nextChar == true)
						{
							nextChar = false;
							continue;
						}

						if (source[i] == ' ' && source[i + counter] == '\t') // spaces "absorbed" by a TAB on the right
						{
							*dest++ = '\t';
							changeDataCount++;
							changeDataLineCount++;
							i += counter;
							column = tabStop + 1;
							tabStop += tabWidth;
							counter = 0;
							if (idx == currentLine && i <= currentPosInLine)
								++newCurrentPos;
							continue;
						}
					}

					if (onlyLeading == true && nonSpaceFound == false)
						nonSpaceFound = true;

					if (source[i] == '\n' || source[i] == '\r')
					{
						*dest++ = source[i];
						column = 0;
						tabStop = tabWidth - 1;
						nonSpaceFound = false;
					}
					else if (source[i] == '\t')
					{
						*dest++ = source[i];
						column = tabStop + 1;
						tabStop += tabWidth;
						counter = 0;
					}
					else
					{
						*dest++ = source[i];
						counter = 0;
						if ((source[i] & 0xC0) != 0x80)   // UTF_8 support: count only bytes that don't start with 10......
						{
							++column;

							if (column > 0 && column % tabWidth == 0)
								tabStop += tabWidth;
						}
					}

					if (idx == currentLine && i < currentPosInLine)
						++newCurrentPos;
				}
				*dest = '\0';
				break;
			}
		}

		if (([ev execute:SCI_GETFOLDLEVEL withW:(uptr_t)idx] & SC_FOLDLEVELHEADERFLAG))
			if ([ev execute:SCI_GETFOLDEXPANDED withW:(uptr_t)idx] == 0)
				folding.push_back(idx);

		if (changeDataLineCount)
			[ev execute:SCI_REPLACETARGET withW:(uptr_t)-1 withL:(sptr_t)destination];

		// clean up
		delete [] source;
		delete [] destination;
	}

	[ev execute:SCI_ENDUNDOACTION];

	if (changeDataCount)
	{
		if (!isEntireDoc)
		{
			const intptr_t selStart = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)startLine];
			const intptr_t selEnd = endLineCorrect != endLine
				? [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)endLine]
				: [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)endLine];
			[ev execute:SCI_SETSEL withW:(uptr_t)selStart withL:selEnd];
		}
		else
			[ev execute:SCI_GOTOPOS withW:(uptr_t)([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)currentLine] + newCurrentPos)];

		for (size_t i = 0; i < folding.size(); ++i)
			[ev fold:folding[i] mode:false notify:YES];   // ScintillaEditView.h:622 default notify
	}
	else
		restoreSelection();
}

// Notepad_plus.cpp:1823 removeDuplicateLines — verbatim (consecutive runs).
- (void)removeDuplicateLines
{
	NppEditorView *ev = _viewManager.editView;
	const intptr_t mainSelAnchor = [ev execute:SCI_GETANCHOR];
	const intptr_t mainSelCaretPos = [ev execute:SCI_GETCURRENTPOS];
	const bool isEntireDoc = (mainSelAnchor == mainSelCaretPos);

	intptr_t startLine = 0;
	intptr_t endLine = [ev lastZeroBasedLineNumber];

	if (!isEntireDoc)
	{
		const intptr_t startPos = [ev execute:SCI_GETSELECTIONSTART];
		startLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)startPos];
		intptr_t endPos = [ev execute:SCI_GETSELECTIONEND];
		endLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];
		if (endPos == [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)endLine])
			endLine -= 1;
	}

	if (startLine == endLine)
		return;

	intptr_t firstMatchLineNr = 0;
	intptr_t lastMatchLineNr = 0;
	std::wstring firstMatchLineStr;
	std::wstring lastMatchLineStr;

	for (intptr_t i = startLine; i <= endLine; i++)
	{
		if (firstMatchLineStr.empty())
		{
			firstMatchLineNr = lastMatchLineNr = i;
			firstMatchLineStr = [ev getLine:static_cast<size_t>(i)];
			continue;
		}
		else
			lastMatchLineStr = [ev getLine:static_cast<size_t>(i)];

		if (firstMatchLineStr == lastMatchLineStr)
		{
			lastMatchLineNr = i;
			if (i != endLine)
				continue;
		}

		if (firstMatchLineNr != lastMatchLineNr)
		{
			const intptr_t startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(firstMatchLineNr + 1)];
			const intptr_t endPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lastMatchLineNr]
				+ [ev execute:SCI_LINELENGTH withW:(uptr_t)lastMatchLineNr];
			[ev execute:SCI_DELETERANGE withW:(uptr_t)startPos
			          withL:(sptr_t)(endPos - startPos)];
			const intptr_t removedLines = lastMatchLineNr - firstMatchLineNr;
			i -= removedLines;
			endLine -= removedLines;
		}

		firstMatchLineStr = lastMatchLineStr;
		firstMatchLineNr = lastMatchLineNr = i;
	}
}

// Notepad_plus.h:559-592 — the bookmark inline family (MARK_BOOKMARK).
- (BOOL)bookmarkPresent:(intptr_t)lineno
{
	if (lineno == -1)
		lineno = [_viewManager.editView getCurrentLineNumber];
	const sptr_t state = [_viewManager.editView execute:SCI_MARKERGET withW:(uptr_t)lineno];
	return (state & (1 << MARK_BOOKMARK)) != 0;
}

- (void)bookmarkAdd:(intptr_t)lineno
{
	if (lineno == -1)
		lineno = [_viewManager.editView getCurrentLineNumber];
	if (![self bookmarkPresent:lineno])
		[_viewManager.editView execute:SCI_MARKERADD withW:(uptr_t)lineno withL:MARK_BOOKMARK];
}

- (void)bookmarkDelete:(size_t)lineno
{
	if (lineno == static_cast<size_t>(-1))
		lineno = static_cast<size_t>([_viewManager.editView getCurrentLineNumber]);
	while ([self bookmarkPresent:static_cast<intptr_t>(lineno)])
		[_viewManager.editView execute:SCI_MARKERDELETE withW:(uptr_t)lineno withL:MARK_BOOKMARK];
}

- (void)bookmarkToggle:(intptr_t)lineno
{
	if (lineno == -1)
		lineno = [_viewManager.editView getCurrentLineNumber];
	if ([self bookmarkPresent:lineno])
		[self bookmarkDelete:static_cast<size_t>(lineno)];
	else
		[self bookmarkAdd:lineno];
}

// Notepad_plus.cpp:5334 bookmarkNext — verbatim.
- (void)bookmarkNext:(BOOL)forwardScan
{
	NppEditorView *ev = _viewManager.editView;
	size_t lineno = static_cast<size_t>([ev getCurrentLineNumber]);
	unsigned int sci_marker = SCI_MARKERNEXT;
	size_t lineStart = lineno + 1;	// Scan starting from next line
	intptr_t lineRetry = 0;			// If not found, try from the beginning
	if (!forwardScan)
	{
		lineStart = lineno - 1;		// Scan starting from previous line
		lineRetry = [ev execute:SCI_GETLINECOUNT];	// If not found, try from the end
		sci_marker = SCI_MARKERPREVIOUS;
	}
	intptr_t nextLine = [ev execute:sci_marker withW:(uptr_t)lineStart
	                          withL:(sptr_t)(1 << MARK_BOOKMARK)];
	if (nextLine < 0)
		nextLine = [ev execute:sci_marker withW:(uptr_t)lineRetry
		                 withL:(sptr_t)(1 << MARK_BOOKMARK)];

	if (nextLine < 0)
		return;

	[ev execute:SCI_ENSUREVISIBLEENFORCEPOLICY withW:(uptr_t)nextLine];
	[ev execute:SCI_GOTOLINE withW:(uptr_t)nextLine];
	[ev execute:SCI_CHOOSECARETX];
}

// The 10 "Bookmark" MENUITEMs (Notepad_plus.rc:731-740) — the Search menu
// submenu and the SCN_MARGINRIGHTCLICK popup share this builder.
- (void)_populateBookmarkItems:(NSMenu *)bookmark
{
	[self _addItemTo:bookmark title:@"Toggle Bookmark"      cmdID:IDM_SEARCH_TOGGLE_BOOKMARK];
	[self _addItemTo:bookmark title:@"Next Bookmark"        cmdID:IDM_SEARCH_NEXT_BOOKMARK];
	[self _addItemTo:bookmark title:@"Previous Bookmark"    cmdID:IDM_SEARCH_PREV_BOOKMARK];
	[self _addItemTo:bookmark title:@"Clear All Bookmarks"  cmdID:IDM_SEARCH_CLEAR_BOOKMARKS];
	[self _addItemTo:bookmark title:@"Cut Bookmarked Lines" cmdID:IDM_SEARCH_CUTMARKEDLINES];
	[self _addItemTo:bookmark title:@"Copy Bookmarked Lines" cmdID:IDM_SEARCH_COPYMARKEDLINES];
	[self _addItemTo:bookmark title:@"Paste to (Replace) Bookmarked Lines" cmdID:IDM_SEARCH_PASTEMARKEDLINES];
	[self _addItemTo:bookmark title:@"Remove Bookmarked Lines" cmdID:IDM_SEARCH_DELETEMARKEDLINES];
	[self _addItemTo:bookmark title:@"Remove Non-Bookmarked Lines" cmdID:IDM_SEARCH_DELETEUNMARKEDLINES];
	[self _addItemTo:bookmark title:@"Inverse Bookmarks"    cmdID:IDM_SEARCH_INVERSEMARKS];
}

// SCN_MARGINRIGHTCLICK (NppNotification.cpp:179-203) — the submenu the
// reference TrackPopups at the cursor ("search-bookmark" menu position);
// the AppDelegate handler tracks it through NppMenuPopupController.
- (NSMenu *)bookmarkPopup
{
	NSMenu *popup = [[NSMenu alloc] initWithTitle:@"Bookmark"];
	[self _populateBookmarkItems:popup];
	return popup;
}

// Notepad_plus.cpp:3175 getMarkedLine — getGenericText over the whole line.
- (std::wstring)getMarkedLine:(size_t)ln
{
	NppEditorView *ev = _viewManager.editView;
	const sptr_t lineLen = [ev execute:SCI_LINELENGTH withW:(uptr_t)ln];
	const sptr_t lineBegin = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)ln];
	return [ev getGenericTextAsString:(size_t)lineBegin end:(size_t)(lineBegin + lineLen)];
}

// Notepad_plus.cpp:3141 deleteMarkedline — verbatim.
- (void)deleteMarkedline:(size_t)ln
{
	NppEditorView *ev = _viewManager.editView;
	const sptr_t lineLen = [ev execute:SCI_LINELENGTH withW:(uptr_t)ln];
	const sptr_t lineBegin = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)ln];

	[self bookmarkDelete:ln];
	[ev replaceTarget:L"" from:(size_t)lineBegin to:(size_t)(lineBegin + lineLen)];
}

// Notepad_plus.cpp:3167 replaceMarkedline — verbatim.
- (void)replaceMarkedline:(size_t)ln str:(const std::wstring &)str
{
	NppEditorView *ev = _viewManager.editView;
	const sptr_t lineBegin = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)ln];
	const sptr_t lineEnd = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)ln];

	[ev replaceTarget:str from:(size_t)lineBegin to:(size_t)lineEnd];
}

// Notepad_plus.cpp:3188 findMatchingBracePos — verbatim.
- (void)findMatchingBracePos:(intptr_t *)braceAtCaret opposite:(intptr_t *)braceOpposite
{
	NppEditorView *ev = _viewManager.editView;
	const intptr_t caretPos = [ev execute:SCI_GETCURRENTPOS];
	*braceAtCaret = -1;
	*braceOpposite = -1;
	wchar_t charBefore = '\0';

	const intptr_t lengthDoc = [ev execute:SCI_GETLENGTH];

	if ((lengthDoc > 0) && (caretPos > 0))
	{
		charBefore = wchar_t([ev execute:SCI_GETCHARAT withW:(uptr_t)(caretPos - 1)]);
	}
	// Priority goes to character before caret
	if (charBefore && std::wcschr(L"[](){}", charBefore))
	{
		*braceAtCaret = caretPos - 1;
	}

	if (lengthDoc > 0 && (*braceAtCaret < 0))
	{
		// No brace found so check other side
		wchar_t charAfter = wchar_t([ev execute:SCI_GETCHARAT withW:(uptr_t)caretPos]);
		if (charAfter && std::wcschr(L"[](){}", charAfter))
		{
			*braceAtCaret = caretPos;
		}
	}
	if (*braceAtCaret >= 0)
		*braceOpposite = [ev execute:SCI_BRACEMATCH withW:(uptr_t)*braceAtCaret];
}

// Notepad_plus.cpp:6100 goToNextIndicator — verbatim. _disableSmartHiliteTmp
// (NppGUI) is set on Windows to suppress the smart highlighter while the
// user walks the marks; the smart highlighter lands with Phase 26, the flag
// write is kept for parity once NppGUI gains the field (documented).
- (BOOL)goToNextIndicator:(NSInteger)indicID2Search isWrap:(BOOL)isWrap
{
	NppEditorView *ev = _viewManager.editView;
	size_t position = static_cast<size_t>([ev execute:SCI_GETCURRENTPOS]);
	const size_t docLen = [ev getCurrentDocLen];

	bool isInIndicator = [ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:(sptr_t)position] != 0;
	size_t posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)position]);
	size_t posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)position]);

	// pre-condition
	if ((posStart == 0) && (posEnd == docLen - 1))
		return false;

	if (posEnd >= docLen)
	{
		if (!isWrap)
			return false;

		isInIndicator = [ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:(sptr_t)(docLen - 1)] != 0;
		posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)(docLen - 1)]);
	}

	if (isInIndicator) // try to get out of indicator
	{
		posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)posEnd]);

		if (posEnd >= docLen)
		{
			if (!isWrap)
				return false;
			posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)0]);
		}
	}
	const size_t newPos = posEnd;
	posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)newPos]);
	posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)newPos]);

	// found
	if ([ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:(sptr_t)posStart])
	{
		const size_t currentline = static_cast<size_t>([ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)posEnd]);
		[ev execute:SCI_ENSUREVISIBLE withW:(uptr_t)currentline];	// make sure target line is unfolded

		[ev execute:SCI_SETSEL withW:(uptr_t)posStart withL:(sptr_t)posEnd];
		[ev execute:SCI_SCROLLCARET];
		return true;
	}
	return false;
}

// Notepad_plus.cpp:6047 goToPreviousIndicator — verbatim.
- (BOOL)goToPreviousIndicator:(NSInteger)indicID2Search isWrap:(BOOL)isWrap
{
	NppEditorView *ev = _viewManager.editView;
	const intptr_t position = [ev execute:SCI_GETCURRENTPOS];
	const size_t docLen = [ev getCurrentDocLen];

	bool isInIndicator = [ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:position] != 0;
	size_t posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:position]);
	size_t posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:position]);

	// pre-condition
	if ((posStart == 0) && (posEnd == docLen - 1))
		return false;

	if (posStart <= 0)
	{
		if (!isWrap)
			return false;

		isInIndicator = [ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:(sptr_t)(docLen - 1)] != 0;
		posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)(docLen - 1)]);
	}

	if (isInIndicator) // try to get out of indicator
	{
		posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)(posStart - 1)]);
		if (posStart <= 0)
		{
			if (!isWrap)
				return false;
			posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)(docLen - 1)]);
		}
	}

	const size_t newPos = posStart - 1;
	posStart = static_cast<size_t>([ev execute:SCI_INDICATORSTART withW:(uptr_t)indicID2Search withL:(sptr_t)newPos]);
	posEnd = static_cast<size_t>([ev execute:SCI_INDICATOREND withW:(uptr_t)indicID2Search withL:(sptr_t)newPos]);

	// found
	if ([ev execute:SCI_INDICATORVALUEAT withW:(uptr_t)indicID2Search withL:(sptr_t)posStart])
	{
		const size_t currentline = static_cast<size_t>([ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)posEnd]);
		[ev execute:SCI_ENSUREVISIBLE withW:(uptr_t)currentline];	// make sure target line is unfolded

		[ev execute:SCI_SETSEL withW:(uptr_t)posEnd withL:(sptr_t)posStart];
		[ev execute:SCI_SCROLLCARET];
		return true;
	}
	return false;
}

// Notepad_plus.cpp:9564 changeReadOnlyUserModeForAllOpenedTabs — verbatim
// (both views' tab models; the FullReadOnlySavingForbidden safety guard is
// kept — the flag is Phase 14 plumbing, factory default false).
- (void)changeReadOnlyUserModeForAllOpenedTabs:(BOOL)ro
{
	std::vector<NppDocTabModel *> docTabs;
	if ([_viewManager viewVisible:MAIN_VIEW])
		docTabs.push_back([_viewManager docTabForView:MAIN_VIEW]);
	if ([_viewManager viewVisible:SUB_VIEW])
		docTabs.push_back([_viewManager docTabForView:SUB_VIEW]);
	for (NppDocTabModel *docTab : docTabs)
	{
		for (size_t i = 0; i < docTab->nbItem(); ++i)
		{
			BufferID id = docTab->getBufferByIndex(i);
			if (id != BUFFER_INVALID)
			{
				Buffer *buf = MainFileManager.getBufferByID(id);
				if (buf != nullptr)
					buf->setUserReadOnly(ro);
			}
		}
	}
}

// NppCommands.cpp:936 — the sort-lines family, verbatim (sorter selection,
// rectangle columns, SortingError box). The LOCALE pair rides SortLocale
// (Win32 collation) and lands with the Phase-13 leftovers (documented).
- (void)sortLinesCurrent:(NSInteger)cmdID
{
	NppEditorView *ev = _viewManager.editView;
	size_t fromLine = 0, toLine = 0;
	size_t fromColumn = 0, toColumn = 0;

	bool hasLineSelection = false;
	if ([ev execute:SCI_GETSELECTIONS] > 1)
	{
		if ([ev execute:SCI_SELECTIONISRECTANGLE] || [ev execute:SCI_GETSELECTIONMODE] == SC_SEL_THIN)
		{
			const size_t rectSelAnchor = static_cast<size_t>([ev execute:SCI_GETRECTANGULARSELECTIONANCHOR]);
			const size_t rectSelCaret = static_cast<size_t>([ev execute:SCI_GETRECTANGULARSELECTIONCARET]);
			const size_t anchorLine = static_cast<size_t>([ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)rectSelAnchor]);
			const size_t caretLine = static_cast<size_t>([ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)rectSelCaret]);
			fromLine = std::min<size_t>(anchorLine, caretLine);
			toLine = std::max<size_t>(anchorLine, caretLine);
			const size_t anchorLineOffset = rectSelAnchor - static_cast<size_t>([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)anchorLine])
				+ static_cast<size_t>([ev execute:SCI_GETRECTANGULARSELECTIONANCHORVIRTUALSPACE]);
			const size_t caretLineOffset = rectSelCaret - static_cast<size_t>([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)caretLine])
				+ static_cast<size_t>([ev execute:SCI_GETRECTANGULARSELECTIONCARETVIRTUALSPACE]);
			fromColumn = std::min<size_t>(anchorLineOffset, caretLineOffset);
			toColumn = std::max<size_t>(anchorLineOffset, caretLineOffset);
		}
		else
		{
			return;
		}
	}
	else
	{
		const intptr_t selStart = [ev execute:SCI_GETSELECTIONSTART];
		const intptr_t selEnd = [ev execute:SCI_GETSELECTIONEND];
		hasLineSelection = selStart != selEnd;
		if (hasLineSelection)
		{
			const std::pair<size_t, size_t> lineRange = [ev getSelectionLinesRange:-1];
			// One single line selection is not allowed.
			if (lineRange.first == lineRange.second)
			{
				return;
			}
			fromLine = lineRange.first;
			toLine = lineRange.second;
		}
		else
		{
			// No selection.
			fromLine = 0;
			toLine = static_cast<size_t>([ev execute:SCI_GETLINECOUNT]) - 1;
		}
	}

	const bool isDescending = cmdID == IDM_EDIT_SORTLINES_LEXICOGRAPHIC_DESCENDING ||
	                          cmdID == IDM_EDIT_SORTLINES_INTEGER_DESCENDING ||
	                          cmdID == IDM_EDIT_SORTLINES_DECIMALCOMMA_DESCENDING ||
	                          cmdID == IDM_EDIT_SORTLINES_DECIMALDOT_DESCENDING ||
	                          cmdID == IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_DESCENDING ||
	                          cmdID == IDM_EDIT_SORTLINES_LENGTH_DESCENDING;

	[ev execute:SCI_BEGINUNDOACTION];
	std::unique_ptr<ISorter> pSorter;
	if (cmdID == IDM_EDIT_SORTLINES_LEXICOGRAPHIC_DESCENDING || cmdID == IDM_EDIT_SORTLINES_LEXICOGRAPHIC_ASCENDING)
		pSorter = std::make_unique<LexicographicSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_DESCENDING || cmdID == IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_ASCENDING)
		pSorter = std::make_unique<LexicographicCaseInsensitiveSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_INTEGER_DESCENDING || cmdID == IDM_EDIT_SORTLINES_INTEGER_ASCENDING)
		pSorter = std::make_unique<IntegerSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_DECIMALCOMMA_DESCENDING || cmdID == IDM_EDIT_SORTLINES_DECIMALCOMMA_ASCENDING)
		pSorter = std::make_unique<DecimalCommaSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_DECIMALDOT_DESCENDING || cmdID == IDM_EDIT_SORTLINES_DECIMALDOT_ASCENDING)
		pSorter = std::make_unique<DecimalDotSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_LENGTH_ASCENDING || cmdID == IDM_EDIT_SORTLINES_LENGTH_DESCENDING)
		pSorter = std::make_unique<LineLengthSorter>(isDescending, fromColumn, toColumn);
	else if (cmdID == IDM_EDIT_SORTLINES_REVERSE_ORDER)
		pSorter = std::make_unique<ReverseSorter>(isDescending, fromColumn, toColumn);
	else
		pSorter = std::make_unique<RandomSorter>(isDescending, fromColumn, toColumn);

	try {
		[ev sortLines:fromLine toLine:toLine sorter:pSorter.get()];
	}
	catch (size_t &failedLineIndex) {
		const size_t lineNo = 1 + fromLine + failedLineIndex;

		// messageBox("SortingError", …, MB_OK | MB_ICONINFORMATION |
		// MB_APPLMODAL) — verbatim English fallback (localization Phase 61).
		[self messageBoxOk:[NSString stringWithFormat:
		              @"Unable to perform numeric sorting due to line %zu.", lineNo]
		             title:@"Sorting Error"];
	}
	[ev execute:SCI_ENDUNDOACTION];

	if (hasLineSelection) // there was 1 selection, so we restore it
	{
		const intptr_t posStart = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)fromLine];
		const intptr_t posEnd = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)toLine];
		[ev execute:SCI_SETSELECTIONSTART withW:(uptr_t)posStart];
		[ev execute:SCI_SETSELECTIONEND withW:(uptr_t)posEnd];
	}
}

// Notepad_plus.cpp:5531 doBlockComment — normal (line-symbol) mode verbatim.
// The "advanced" mode (block-comment symbols used per-line, e.g. /* */)
// needs the user-def-lang keyword lists (Phase 36) — for the built-in
// lexers the comment-start/end pair is known but the Windows advanced
// branch only triggers for L_USER languages, so normal mode covers parity
// here. Returns whether any change was made (Windows bool).
- (BOOL)doBlockComment:(npp_comment_mode)currCommentMode
{
	NppEditorView *ev = _viewManager.editView;
	Buffer *buf = [ev getCurrentBuffer];
	// Avoid side-effects (e.g. cursor moves number of comment-characters)
	// when file is read-only.
	if (buf->isReadOnly())
		return false;

	const char *commentLineSymbol = buf->getCommentLineSymbol();
	const char *commentStart = buf->getCommentStart();
	const char *commentEnd = buf->getCommentEnd();

	// StreamToBlockComment: If there is no line-comment symbol, try the
	// block comment:
	if (!commentLineSymbol || !commentLineSymbol[0])
	{
		if (commentStart && commentStart[0] && commentEnd && commentEnd[0])
			[self doStreamComment];	// (the Windows fallthrough calls doStreamComment)
		return false;
	}

	// advCommentStart/advCommentEnd (Windows advanced per-line block-comment
	// mode) are only used when the language is L_USER — Phase 36.
	std::string commentLine(commentLineSymbol);

	const std::string aSpace = " ";
	std::string commentLineSpace(commentLineSymbol);
	commentLineSpace += aSpace;

	intptr_t nComments = 0;
	intptr_t nUncomments = 0;

	size_t selectionStart = static_cast<size_t>([ev execute:SCI_GETSELECTIONSTART]);
	size_t selectionEnd = static_cast<size_t>([ev execute:SCI_GETSELECTIONEND]);
	const intptr_t caretPosition = [ev execute:SCI_GETCURRENTPOS];
	// checking if caret is located in _beginning_ of selected block
	const bool move_caret = caretPosition < selectionEnd;

	// if there is no selection?
	if (selectionEnd <= selectionStart)
	{
		const intptr_t selLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selectionStart];
		selectionStart = static_cast<size_t>([ev execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)selLine]);
		selectionEnd = static_cast<size_t>([ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)selLine]);
	}

	const intptr_t selStartLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selectionStart];
	const intptr_t selEndLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selectionEnd];

	[ev beginUndoAction];

	for (intptr_t i = selStartLine; i <= selEndLine; ++i)
	{
		const intptr_t lineStart = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)i];
		const intptr_t lineEnd = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)i];

		// Windows trims the line buffer then compares from the indent
		// position — reading from the indent position here is equivalent.
		const intptr_t lineIndent = [ev execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)i];
		const std::string trimmed = wstring2string(
			[ev getGenericTextAsString:(size_t)lineIndent end:(size_t)(lineEnd + 1)]);

		if (currCommentMode == cm_uncomment || currCommentMode == cm_toggle)
		{
			// line already commented with the line symbol?
			if (trimmed.compare(0, commentLine.length(), commentLine) == 0)
			{
				// remove the symbol (and one optional following space)
				size_t len = commentLine.length();
				if (trimmed.size() > len && trimmed[len] == aSpace[0])
					++len;
				const size_t removeAt = static_cast<size_t>(lineIndent);
				[ev execute:SCI_DELETERANGE withW:(uptr_t)removeAt withL:(sptr_t)len];

				// selection bookkeeping (Windows): shift the maintained
				// selection bounds by the removed length
				if (i == selStartLine)
				{
					if (selectionStart > static_cast<size_t>(lineIndent) + len)
						selectionStart -= len;
					else if (selectionStart > static_cast<size_t>(lineIndent))
						selectionStart = static_cast<size_t>(lineIndent);
				}
				if (i == selEndLine) // last selected line
				{
					if (selectionEnd > static_cast<size_t>(lineIndent) + len)
						selectionEnd -= len;
					else if (selectionEnd > static_cast<size_t>(lineIndent))
					{
						selectionEnd = static_cast<size_t>(lineIndent);
						if (lineIndent == lineStart && i != selStartLine)
							++selectionEnd; // avoid caret return in this case
					}
				}
				else // every iteration except the last selected line
					selectionEnd -= len;

				++nUncomments;
				continue;
			}
			if (currCommentMode == cm_toggle)
			{
				// not commented → fall through to comment below
			}
			else // cm_uncomment only: nothing matched, keep going
				continue;
		}

		if (currCommentMode == cm_comment || currCommentMode == cm_toggle)
		{
			if (lineStart == lineEnd)
			{
				// empty line: insert the symbol at the line start
				[ev execute:SCI_INSERTTEXT withW:(uptr_t)lineStart
				          withL:(sptr_t)commentLine.c_str()];
			}
			else
			{
				// insert "symbol " at the first non-blank character
				[ev execute:SCI_INSERTTEXT withW:(uptr_t)lineIndent
				          withL:(sptr_t)commentLineSpace.c_str()];
			}

			const intptr_t len = lineStart == lineEnd
				? static_cast<intptr_t>(commentLine.length())
				: static_cast<intptr_t>(commentLineSpace.length());

			if (i == selStartLine)
			{
				if (selectionStart >= static_cast<size_t>(lineIndent))
					selectionStart += len;
			}
			if (i == selEndLine)
			{
				if (selectionEnd >= static_cast<size_t>(lineIndent))
					selectionEnd += len;
			}
			else
				selectionEnd += len;

			++nComments;
		}
	}

	// Windows: caret/selection restore (move_caret branch), then the
	// toggle decision is done by the counts (all commented → did work).
	if (move_caret)
	{
		// moving caret to the beginning of selected block
		[ev execute:SCI_GOTOPOS withW:(uptr_t)selectionEnd];
		[ev execute:SCI_SETCURRENTPOS withW:(uptr_t)selectionStart];
	}
	else
	{
		[ev execute:SCI_SETSEL withW:(uptr_t)selectionStart withL:(sptr_t)selectionEnd];
	}
	[ev endUndoAction];

	// undoStreamComment: If there were no block-comments to un-comment try
	// uncommenting of stream-comment (Notepad_plus.cpp:5830-5834 — joined in
	// Phase 31, when undoStreamComment landed; the old port returned the
	// count-based verdict here instead).
	if (currCommentMode == cm_uncomment && nUncomments == 0)
		return [self undoStreamComment:NO] ? YES : NO;
	return YES;
}

// Notepad_plus.cpp:5838 doStreamComment — verbatim (standard lexer branch;
// the L_USER keyword extraction joins Phase 36).
- (void)doStreamComment
{
	NppEditorView *ev = _viewManager.editView;
	Buffer *buf = [ev getCurrentBuffer];
	// Avoid side-effects (e.g. cursor moves number of comment-characters)
	// when file is read-only.
	if (buf->isReadOnly())
		return;

	// L_USER user-def-lang comment keywords join the user-def phase (36);
	// the built-in lexers carry the symbols in the language table.
	const char *commentLineSymbol = buf->getCommentLineSymbol();
	const char *commentStart = buf->getCommentStart();
	const char *commentEnd = buf->getCommentEnd();

	// BlockToStreamComment: If there is no stream-comment symbol, try the
	// block comment:
	if (!commentStart || !commentStart[0] || !commentEnd || !commentEnd[0])
	{
		if (commentLineSymbol && commentLineSymbol[0])
			[self doBlockComment:cm_comment];
		return;
	}

	std::string start_comment(commentStart);
	std::string end_comment(commentEnd);
	std::string white_space(" ");

	start_comment += white_space;
	white_space += end_comment;
	end_comment = white_space;
	const size_t start_comment_length = start_comment.length();
	size_t selectionStart = static_cast<size_t>([ev execute:SCI_GETSELECTIONSTART]);
	size_t selectionEnd = static_cast<size_t>([ev execute:SCI_GETSELECTIONEND]);
	const intptr_t caretPosition = [ev execute:SCI_GETCURRENTPOS];
	// checking if caret is located in _beginning_ of selected block
	const bool move_caret = caretPosition < selectionEnd;

	// if there is no selection?
	if (selectionEnd <= selectionStart)
	{
		const intptr_t selLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)selectionStart];
		selectionStart = static_cast<size_t>([ev execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)selLine]);
		selectionEnd = static_cast<size_t>([ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)selLine]);
	}

	[ev beginUndoAction];
	[ev execute:SCI_INSERTTEXT withW:(uptr_t)selectionStart withL:(sptr_t)start_comment.c_str()];
	selectionEnd += start_comment_length;
	selectionStart += start_comment_length;
	[ev execute:SCI_INSERTTEXT withW:(uptr_t)selectionEnd withL:(sptr_t)end_comment.c_str()];

	if (move_caret)
	{
		// moving caret to the beginning of selected block
		[ev execute:SCI_GOTOPOS withW:(uptr_t)selectionEnd];
		[ev execute:SCI_SETCURRENTPOS withW:(uptr_t)selectionStart];
	}
	else
	{
		[ev execute:SCI_SETSEL withW:(uptr_t)selectionStart withL:(sptr_t)selectionEnd];
	}
	[ev endUndoAction];
}

// ---------------------------------------------------------------------------
// Phase-13 command helpers
// ---------------------------------------------------------------------------

// Notepad_plus::setLanguage (Notepad_plus.cpp:4122) — verbatim. The shared-
// document special case detaches the sub view from the document, changes the
// language on the main view's buffer, then reattaches (the Windows trick to
// avoid re-lexing through the second view's notification path).
- (void)setLanguage:(LangType)langType
{
	const unsigned long MODEVENTMASK_ON = nppScintillaModEventMask();
	NppEditorView *sub = _viewManager.subEditor;

	if ([_viewManager bothActive] &&
	    [_viewManager.mainEditor getCurrentBufferID] == [sub getCurrentBufferID])
	{
		// Add logic to prevent changing a language when a document is shared between two views
		// If so, release one document

		[sub saveCurrentPos];
		intptr_t subPrev = [sub execute:SCI_GETDOCPOINTER];
		[sub execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_OFF];
		[sub execute:SCI_SETDOCPOINTER withW:0 withL:0];
		[sub execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_ON];

		[_viewManager.mainEditor getCurrentBuffer]->setLangType(langType);

		[sub execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_OFF];
		[sub execute:SCI_SETDOCPOINTER withW:0 withL:subPrev];
		[sub execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_ON];
		[sub maintainStateForNpc];
		[sub setCRLF:-1];
		[sub restoreCurrentPosPreStep];
	}
	else
	{
		[_viewManager.editView getCurrentBuffer]->setLangType(langType);
	}

	[_viewManager.editView restoreHiddenLines];
}

// NppCommands.cpp:3603-3730 — "Generate from selection into clipboard". The
// MD5/SHA implementations (MISC/md5 + MISC/sha*) map to CommonCrypto: the
// same input bytes (SCI_GETSELTEXT's UTF-8 buffer, strlen bytes hashed) and
// the same lowercase "%02x" hex text on the clipboard.
- (void)toolsHashSelectionIntoClipboard:(NSInteger)cmdID
{
	NppEditorView *ev = _viewManager.editView;
	if ([ev execute:SCI_GETSELECTIONS] != 1)
		return;

	const size_t selectionStart = (size_t)[ev execute:SCI_GETSELECTIONSTART];
	const size_t selectionEnd = (size_t)[ev execute:SCI_GETSELECTIONEND];

	const intptr_t strLen = static_cast<intptr_t>(selectionEnd - selectionStart);
	if (!strLen)
		return;

	std::vector<char> selectedStr(static_cast<size_t>(strLen) + 1, '\0');
	[ev execute:SCI_GETSELTEXT withW:0 withL:(sptr_t)(uintptr_t)selectedStr.data()];
	const size_t strSize = std::strlen(selectedStr.data());

	unsigned char hash[CC_SHA512_DIGEST_LENGTH] = {};
	size_t hashLen = 0;

	// CC_MD5 is deprecated in the macOS SDK for *security* use; the port must
	// keep producing the identical checksum Windows' bundled MD5 does, so the
	// declaration stays (checksum context only).
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	switch (cmdID)
	{
		case IDM_TOOL_MD5_GENERATEINTOCLIPBOARD:
			CC_MD5(selectedStr.data(), (CC_LONG)strSize, hash);
			hashLen = CC_MD5_DIGEST_LENGTH;
			break;

		case IDM_TOOL_SHA1_GENERATEINTOCLIPBOARD:
			CC_SHA1(selectedStr.data(), (CC_LONG)strSize, hash);
			hashLen = CC_SHA1_DIGEST_LENGTH;
			break;

		case IDM_TOOL_SHA256_GENERATEINTOCLIPBOARD:
			CC_SHA256(selectedStr.data(), (CC_LONG)strSize, hash);
			hashLen = CC_SHA256_DIGEST_LENGTH;
			break;

		case IDM_TOOL_SHA512_GENERATEINTOCLIPBOARD:
			CC_SHA512(selectedStr.data(), (CC_LONG)strSize, hash);
			hashLen = CC_SHA512_DIGEST_LENGTH;
			break;

		default:
			return;
	}
#pragma clang diagnostic pop

	// wsprintf(hashStr + i * 2, L"%02x", hash[i]) — lowercase hex, no
	// separators, exactly like md5.h's digestChars.
	static const wchar_t kHex[] = L"0123456789abcdef";
	std::wstring hashStr;
	hashStr.reserve(hashLen * 2);
	for (size_t i = 0; i < hashLen; ++i)
	{
		hashStr.push_back(kHex[hash[i] >> 4]);
		hashStr.push_back(kHex[hash[i] & 0x0f]);
	}

	nppStr2Clipboard(hashStr);
}

// WindowsDlg.cpp:92 NumericStringEquivalence + :151 BufferEquivalent — the
// natural-order "Sort By" comparators moved to NppWindowsSorters.h in
// Phase 31 (shared with the WindowsDlg port's header-click sorting).

// The menu "Sort By" commands (NppCommands.cpp:4132-4214) run the dialog's
// sort() + doSort() pair without showing the dialog: stable_sort of the index
// map (WindowsDlg.cpp:1190), then the WDT_SORT body (NppBigSwitch.cpp:4559)
// — setBuffer(i, tempBufs[Items[i]]) + activateBuffer — and the doSort tail
// (WDT_ACTIVATE for the current tab's new position, WindowsDlg.cpp:1154).
- (void)windowSortBy:(NSInteger)cmdID
{
	NppDocTabModel *pDocTab = [_viewManager docTab];
	const size_t count = pDocTab->nbItem();
	if (count == 0)
		return;

	int columnID;
	bool reverseSort;
	switch (cmdID)
	{
		case IDM_WINDOW_SORT_FN_ASC: columnID = 0; reverseSort = false; break;	// sortFileNameASC
		case IDM_WINDOW_SORT_FN_DSC: columnID = 0; reverseSort = true;  break;
		case IDM_WINDOW_SORT_FP_ASC: columnID = 1; reverseSort = false; break;	// sortFilePathASC
		case IDM_WINDOW_SORT_FP_DSC: columnID = 1; reverseSort = true;  break;
		case IDM_WINDOW_SORT_FT_ASC: columnID = 2; reverseSort = false; break;	// sortFileTypeASC
		case IDM_WINDOW_SORT_FT_DSC: columnID = 2; reverseSort = true;  break;
		case IDM_WINDOW_SORT_FS_ASC: columnID = 3; reverseSort = false; break;	// sortFileSizeASC
		case IDM_WINDOW_SORT_FS_DSC: columnID = 3; reverseSort = true;  break;
		case IDM_WINDOW_SORT_FD_ASC: columnID = 4; reverseSort = false; break;	// sortDateTimeASC
		default:                     columnID = 4; reverseSort = true;  break;	// IDM_WINDOW_SORT_FD_DSC
	}

	// refreshMap — a fresh dialog holds the identity map.
	std::vector<int> idxMap(count);
	for (size_t i = 0; i < count; ++i)
		idxMap[i] = static_cast<int>(i);

	// sort() — WindowsDlg.cpp:1190.
	std::stable_sort(idxMap.begin(), idxMap.end(), NppBufferEquivalent(pDocTab, columnID, reverseSort));

	// doSort() → WDT_SORT.
	const int currrentTabIndex = pDocTab->getCurrentTabIndex();
	if (count != pDocTab->nbItem())	//sanity check, if mismatch just abort
		return;

	std::vector<BufferID> tempBufs;
	for (size_t i = 0; i < count; ++i)
		tempBufs.push_back(pDocTab->getBufferByIndex(i));

	for (size_t i = 0; i < count; ++i)
		pDocTab->setBuffer(i, tempBufs[idxMap[i]]);

	[_viewManager activateBuffer:pDocTab->getBufferByIndex(static_cast<size_t>(pDocTab->getCurrentTabIndex()))
	                    whichOne:[_viewManager currentView]];

	// NPPM_INTERNAL_DOCORDERCHANGED (NppBigSwitch.cpp:4577) — the Document List
	// and the NPPN_DOCORDERCHANGED notify both ride -docListUpdateTabOrder
	// (Phase 46 + 64).
	[self docListUpdateTabOrder];

	// doSort tail (WindowsDlg.cpp:1180-1193): the WDT_SORT handler leaves
	// nmdlg.processed false (NppBigSwitch.cpp:4562 — no processed = TRUE),
	// so the map is NOT rebuilt to identity: the current tab's new position
	// is found in the sorted map and re-activated through WDT_ACTIVATE
	// (activateDoc). (Finding it in an identity map would activate the
	// buffer that landed at the old index instead — fixed in Phase 31 while
	// the WindowsDlg port made the exact semantics available.)
	std::vector<int>::iterator it = std::find(idxMap.begin(), idxMap.end(), currrentTabIndex);
	NSInteger newPosition = -1;
	if (it != idxMap.end())
		newPosition = static_cast<NSInteger>(it - idxMap.begin());
	if (newPosition >= 0)
		[_viewManager activateDoc:static_cast<size_t>(newPosition)];
}

// Phase 44 — the Macro menu's dynamic region: DynamicMenu::createMenu
// (Parameters.cpp:976-1037) as the Tier-2 menu rebuild NppDynamicMenu.h
// documents, plus the separator Notepad_plus.cpp:556 puts at posBase - 1.
//
// The rc region is the five static items (Notepad_plus.rc:1309-1316), so
// posBase 6 (Notepad_plus.cpp:553) starts exactly one item after them: index 5
// is the separator, 6 and up the macros. The reference's clearMenu
// (Parameters.cpp:963-974) deletes _posBase .. _posBase + nbTopItem + 1 and
// leaves that separator in place; the port drops the whole tail and re-adds it,
// which lands on the same menu either way (createMenu is the only thing that
// ever wrote into the region).
- (void)_rebuildMacroMenuDynamicRegion:(NSMenu *)menu
{
	// Notepad_plus.cpp:553-558 — the attach that records the geometry the
	// rebuild reads. Re-run on every open because the port's loadShortcutsXml()
	// (the suite re-runs load()) resets the model, while the reference attaches
	// once, after the single load of the process.
	static constexpr unsigned int kMacroPosBase = 6;
	NppParameters& nppParam = NppParameters::getInstance();
	DynamicMenu& macroMenu = nppParam.getMacroMenuItems();
	if (macroMenu.getPosBase() != kMacroPosBase)
	{
		macroMenu.attach(kMacroPosBase, IDM_SETTING_SHORTCUT_MAPPER_MACRO,
		                 L"Modify Shortcut/Delete Macro...");
	}

	// The five rc items stay; everything from posBase - 1 on is the region.
	static constexpr NSUInteger kMacroStaticCount = 5;
	while (menu.numberOfItems > kMacroStaticCount)
		[menu removeItemAtIndex:menu.numberOfItems - 1];

	const size_t nb = macroMenu.size();
	if (macroMenu.getTopLevelItemNumber() < 1)
		return;

	// Notepad_plus.cpp:556 — `if (nbMacroTopLevelItem >= 1) InsertMenu(hMacroMenu,
	// macroPosBase - 1, MF_BYPOSITION, (UINT)-1, 0)`. addCurrentMacro's own
	// "no separator yet, add one" (Notepad_plus.cpp:5970) is the same row, so the
	// model-driven rebuild covers both paths.
	[menu addItem:[NSMenuItem separatorItem]];

	// createMenu (Parameters.cpp:976-1029), the folder runs and the no-two-
	// separators-in-a-row rule included. A <Macro> may carry FolderName (the
	// shipped shortcuts.xml documents it), and _cmdID 0 rows are the reference's
	// separator rows — both are reproduced here even though feedMacros currently
	// produces neither, because the same model type feeds the Run menu (Phase 57).
	//
	// The reference inserts each top-level row at _posBase + i, where i is the
	// *model* index: a folder group takes one menu row but several model rows, so
	// that index is always at or past the rows emitted so far — appending is the
	// same menu, and it is what AppKit's add APIs do (insertItemAtIndex: would
	// throw past the end).
	bool lastIsSep = false;
	NSMenu *parentFolder = nil;
	std::wstring currentParentFolderStr;
	for (size_t i = 0; i < nb; ++i)
	{
		const MenuItemUnit& item = macroMenu.getItemFromIndex(i);

		if (item._parentFolderName.empty())
		{
			currentParentFolderStr.clear();
			parentFolder = nil;
		}
		else if (item._parentFolderName != currentParentFolderStr)
		{
			currentParentFolderStr = item._parentFolderName;
			NSString *folderName = NppNSStringFromW(currentParentFolderStr);
			NSMenuItem *holder = [menu addItemWithTitle:folderName action:nil keyEquivalent:@""];
			holder.enabled = YES;	// a disabled holder never opens its submenu
			parentFolder = [[NSMenu alloc] initWithTitle:folderName];
			[holder setSubmenu:parentFolder];
		}

		if (parentFolder)
		{
			// InsertMenu(hParentFolder, j++, flag, ...) — the folder's rows go in
			// in model order, which appending reproduces (:995-999).
			[self _addItemTo:parentFolder title:NppNSStringFromW(item._itemName)
			           cmdID:static_cast<NSInteger>(item._cmdID)];
			lastIsSep = false;
		}
		else if ((i == 0 || i == nb - 1) && item._cmdID == 0)
		{
			lastIsSep = true;
		}
		else if (item._cmdID != 0)
		{
			// _addItemTo: adds the key equivalent from the dynamic accelerator
			// table, which is the port's rendering of toMenuItemString()'s
			// "\tCtrl+Alt+K" suffix (Accelerator::updateMenuItemByCommand,
			// shortcut.cpp:869-879).
			[self _addItemTo:menu title:NppNSStringFromW(item._itemName)
			           cmdID:static_cast<NSInteger>(item._cmdID)];
			lastIsSep = false;
		}
		else if (!lastIsSep)
		{
			[menu addItem:[NSMenuItem separatorItem]];
			lastIsSep = true;
		}
		else // last item is separator and current item is separator (:1026-1028)
		{
			lastIsSep = true;
		}
	}

	// Parameters.cpp:1031-1035 — the tail of createMenu: the separator at
	// _posBase + i, then
	// `InsertMenu(_hMenu, _posBase + i + 2, MF_BYCOMMAND, _lastCmd, _lastCmdLabel)`
	// for "Modify Shortcut/Delete Macro...". MF_BYCOMMAND looks _lastCmd
	// (IDM_SETTING_SHORTCUT_MAPPER_MACRO) up in THIS popup and that command lives
	// in the Settings menu, so the insert always fails: on Windows the Macro menu
	// really does end with a bare separator. Kept verbatim — the failed insert is
	// simply not performed here (Tier-2). Same in addCurrentMacro
	// (Notepad_plus.cpp:5980, the same MF_BYCOMMAND on the same id).
	if (nb > 0)
		[menu addItem:[NSMenuItem separatorItem]];
}

// Notepad_plus.cpp:563-570 + Parameters.cpp:976-1037 — the Run popup's saved
// user commands (Phase 60). The Run menu mirrors the Macro menu's region item
// for item, including the tail: the rc has 3 items and runPosBase is 4, so the
// "nbTopLevelItem >= 1" separator lands at the end of the static region and
// createMenu's rows are appended after it.
- (void)_rebuildRunMenuDynamicRegion:(NSMenu *)menu
{
	// Notepad_plus.cpp:570 — the attach that records the geometry the rebuild
	// reads (re-run on every open, see the Macro menu's note).
	static constexpr unsigned int kRunPosBase = 4;
	NppParameters& nppParam = NppParameters::getInstance();
	DynamicMenu& runMenu = nppParam.getRunMenuItems();
	if (runMenu.getPosBase() != kRunPosBase)
	{
		runMenu.attach(kRunPosBase, IDM_SETTING_SHORTCUT_MAPPER_RUN,
		               L"Modify Shortcut/Delete Command...");
	}

	// The three rc items stay; everything from posBase - 1 on is the region.
	static constexpr NSUInteger kRunStaticCount = 3;
	while (menu.numberOfItems > kRunStaticCount)
		[menu removeItemAtIndex:menu.numberOfItems - 1];

	const size_t nb = runMenu.size();
	if (runMenu.getTopLevelItemNumber() < 1)
		return;

	// Notepad_plus.cpp:567-568 (and RunDlg.cpp:432-435, the same separator when
	// the region was still empty) — one separator before the first command.
	[menu addItem:[NSMenuItem separatorItem]];

	// createMenu, the folder runs and the no-two-separators-in-a-row rule
	// included — see _rebuildMacroMenuDynamicRegion for the line-by-line
	// reading. A shortcuts.xml <Command> may carry FolderName, and a _cmdID 0
	// row is the reference's separator row; both are reproduced here.
	bool lastIsSep = false;
	NSMenu *parentFolder = nil;
	std::wstring currentParentFolderStr;
	for (size_t i = 0; i < nb; ++i)
	{
		const MenuItemUnit& item = runMenu.getItemFromIndex(i);

		if (item._parentFolderName.empty())
		{
			currentParentFolderStr.clear();
			parentFolder = nil;
		}
		else if (item._parentFolderName != currentParentFolderStr)
		{
			currentParentFolderStr = item._parentFolderName;
			NSString *folderName = NppNSStringFromW(currentParentFolderStr);
			NSMenuItem *holder = [menu addItemWithTitle:folderName action:nil keyEquivalent:@""];
			holder.enabled = YES;
			parentFolder = [[NSMenu alloc] initWithTitle:folderName];
			[holder setSubmenu:parentFolder];
		}

		if (parentFolder)
		{
			[self _addItemTo:parentFolder title:NppNSStringFromW(item._itemName)
			           cmdID:static_cast<NSInteger>(item._cmdID)];
			lastIsSep = false;
		}
		else if ((i == 0 || i == nb - 1) && item._cmdID == 0)
		{
			lastIsSep = true;
		}
		else if (item._cmdID != 0)
		{
			[self _addItemTo:menu title:NppNSStringFromW(item._itemName)
			           cmdID:static_cast<NSInteger>(item._cmdID)];
			lastIsSep = false;
		}
		else if (!lastIsSep)
		{
			[menu addItem:[NSMenuItem separatorItem]];
			lastIsSep = true;
		}
		else // last item is separator and current item is separator (:1026-1028)
		{
			lastIsSep = true;
		}
	}

	// Parameters.cpp:1031-1035 — the tail: the separator at _posBase + i, then
	// the MF_BYCOMMAND insert of "Modify Shortcut/Delete Command...". That id
	// lives in the Settings menu, so the insert always fails and the Run menu
	// really does end with a bare separator on Windows. Kept verbatim (Tier-2),
	// exactly like the Macro menu's tail — and RunDlg.cpp:449 is the same call.
	if (nb > 0)
		[menu addItem:[NSMenuItem separatorItem]];
}

// ---------------------------------------------------------------------------
// Menu construction — IDR_M30_MENU (Notepad_plus.rc) + accelerateMenu
// ---------------------------------------------------------------------------

// MENUINDEX_* (resource.h:790-802): File Edit Search View Encoding Language
// Settings Tools Macro Run Plugins Window ?
- (NSMenu *)menuForIndex:(NSUInteger)index
{
	NSMenu *cached = _menuCache[@(index)];
	if (cached)
		return cached;

	NSMenu *menu = nil;
	switch (index)
	{
		case NppMenuIndexFile: menu = [self _buildFileMenu]; break;
		case NppMenuIndexEdit: menu = [self _buildEditMenu]; break;
		case NppMenuIndexSearch: menu = [self _buildSearchMenu]; break;
		case NppMenuIndexView: menu = [self _buildViewMenu]; break;
		case NppMenuIndexEncoding: menu = [self _buildEncodingMenu]; break;
		case NppMenuIndexLanguage: menu = [self _buildLanguageMenu]; break;
		case NppMenuIndexSettings: menu = [self _buildSettingsMenu]; break;
		case NppMenuIndexTools: menu = [self _buildToolsMenu]; break;
		case NppMenuIndexMacro: menu = [self _buildMacroMenu]; break;
		case NppMenuIndexRun: menu = [self _buildRunMenu]; break;
		case NppMenuIndexPlugins: menu = [self _buildPluginsMenu]; break;
		case NppMenuIndexWindow: menu = [self _buildWindowMenu]; break;
		case NppMenuIndexHelp: menu = [self _buildHelpMenu]; break;
		default:
			return nil;
	}
	_menuCache[@(index)] = menu;
	return menu;
}

// WindowsMenu::initPopupMenu (WindowsDlg.cpp:1339) — the Window menu's
// "Recent Window" placeholder is replaced by the document items before every
// open: BuildMenuFileName(60, pos, name, true) + the dirty '*', checked on
// the active tab, ids IDM_WINDOW_MRU_FIRST + pos (activateDoc(pos)). The
// count is capped by the id range (MRU_LIMIT - MRU_FIRST + 1 = 40), like
// Windows' nMaxDoc.
- (void)menuNeedsUpdate:(NSMenu *)menu
{
	// Phase 21: the File menu's recent-file region (LastRecentFileList::
	// updateMenu Tier-2 equivalent — see _rebuildFileMenuRecentRegion).
	if ([menu.title isEqualToString:@"File"])
	{
		[self _rebuildFileMenuRecentRegion:menu];
		return;
	}

	// Phase 44: the Macro menu's saved-macro region (DynamicMenu::createMenu
	// Tier-2 equivalent — see _rebuildMacroMenuDynamicRegion).
	if ([menu.title isEqualToString:@"Macro"])
	{
		[self _rebuildMacroMenuDynamicRegion:menu];
		return;
	}

	// Phase 60: the Run menu's saved user-command region (the same
	// DynamicMenu::createMenu Tier-2 equivalent, see
	// _rebuildRunMenuDynamicRegion).
	if ([menu.title isEqualToString:@"Run"])
	{
		[self _rebuildRunMenuDynamicRegion:menu];
		return;
	}

	// Phase 64: the Plugins popup's plugin region — the Tier-2 counterpart of
	// the reference's persistent _hPluginsMenu (PluginsManager::initMenu builds
	// it once into the HMENU; the port rebuilds it from the model the same call
	// produced, see -rebuildPluginsMenuRegion:).
	if ([menu.title isEqualToString:@"Plugins"])
	{
		[self rebuildPluginsMenuRegion:menu];
		return;
	}

	if (![menu.title isEqualToString:@"Window"])
		return;

	// Keep the rc prefix — Sort By popup, "Windows...", separator — and
	// rebuild the tail (Windows' RemoveMenu + AppendMenu pair).
	while (menu.numberOfItems > 3)
		[menu removeItemAtIndex:menu.numberOfItems - 1];
	if (menu.numberOfItems < 3)
		[menu addItem:[NSMenuItem separatorItem]];

	NppDocTabModel *pDocTab = [_viewManager docTab];
	const int curDoc = pDocTab->getCurrentTabIndex();
	const size_t nMaxDoc = IDM_WINDOW_MRU_LIMIT - IDM_WINDOW_MRU_FIRST + 1;
	size_t nDoc = pDocTab->nbItem();
	nDoc = std::min<size_t>(nDoc, nMaxDoc);

	for (size_t pos = 0; pos < nDoc; ++pos)
	{
		BufferID bufID = pDocTab->getBufferByIndex(pos);
		Buffer *buf = MainFileManager.getBufferByID(bufID);

		NSString *label = nppBuildMenuFileName(60, static_cast<unsigned int>(pos), buf->getFileName(), true);
		if (buf->isDirty())
			label = [label stringByAppendingString:@"*"];	// Visual Studio-style dirty mark

		NSMenuItem *item = [menu addItemWithTitle:label action:@selector(nppInvoke:) keyEquivalent:@""];
		item.target = self;
		item.tag = IDM_WINDOW_MRU_FIRST + static_cast<NSInteger>(pos);
		// BuildMenuFileName's ordinal prefix is "&1: ..." — the digit is the
		// access key (index 0 of the displayed label).
		NppMenuItemSetMnemonic(item, 0);
		item.state = (static_cast<int>(pos) == curDoc) ? NSControlStateValueOn : NSControlStateValueOff;
	}
}

- (nullable NSMenu *)menuBarView:(NppMenuBarView *)menuBar menuForIndex:(NSUInteger)index
{
	return [self menuForIndex:index];
}

// "＋"/"✕" menu-bar right shortcuts: the rc wires them straight to
// IDM_FILE_NEW / IDM_FILE_CLOSE (WM_COMMAND of the menu item).
- (void)menuBarView:(NppMenuBarView *)menuBar didInvokeCommand:(NSInteger)cmdID
{
	[self command:cmdID];
}

// "▼" — the open-documents drop list (WindowsDlg.cpp:1339, isDropListMenu):
// the .rc placeholder "Recent Window" (GRAYED) is replaced by the doc items
// before every open — BuildMenuFileName(60, pos, name, false) ("&name": the
// first character is the access key), '*' when dirty, checked on the active
// tab, ids IDM_DROPLIST_MRU_FIRST + pos.
- (nullable NSMenu *)dropListMenuForMenuBarView:(NppMenuBarView *)menuBar
{
	NppDocTabModel *pDocTab = [_viewManager docTab];
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"▼"];

	const size_t nDoc = pDocTab->nbItem();
	if (nDoc == 0)
	{
		// rc placeholder (never reached in practice — Windows always keeps
		// one buffer open, but the .rc ships it and the port mirrors it).
		NSMenuItem *ph = [menu addItemWithTitle:@"Recent Window" action:nil keyEquivalent:@""];
		ph.enabled = NO;
		return menu;
	}

	const int curDoc = pDocTab->getCurrentTabIndex();
	for (size_t pos = 0; pos < nDoc; ++pos)
	{
		BufferID bufID = pDocTab->getBufferByIndex(pos);
		Buffer *buf = MainFileManager.getBufferByID(bufID);

		NSString *label = nppBuildMenuFileName(60, static_cast<unsigned int>(pos), buf->getFileName(), false);
		if (buf->isDirty())
			label = [label stringByAppendingString:@"*"];	// Visual Studio-style dirty mark

		NSMenuItem *item = [menu addItemWithTitle:label action:@selector(nppInvoke:) keyEquivalent:@""];
		item.target = self;
		item.tag = IDM_DROPLIST_MRU_FIRST + static_cast<NSInteger>(pos);
		NppMenuItemSetMnemonic(item, 0);		// "&name" prefix
		item.state = (static_cast<int>(pos) == curDoc) ? NSControlStateValueOn : NSControlStateValueOff;
	}
	return menu;
}

// Adds one rc MENUITEM: label 1:1 (mnemonics stripped), IDM_ id as tag,
// target/action wired to the dispatcher, accelerator from the table (the
// item draws "⌘N" etc. exactly where Windows appends "\tCtrl+N"). The rc
// access-key underline position rides along via the generated table.
- (NSMenuItem *)_addItemTo:(NSMenu *)menu title:(NSString *)title cmdID:(NSInteger)cmdID
{
	NSMenuItem *item = [menu addItemWithTitle:title action:@selector(nppInvoke:) keyEquivalent:@""];
	item.target = self;
	item.tag = cmdID;
	NppMenuItemSetMnemonic(item, nppMenuMnemonicIndexForCmd(cmdID));
	if (const NppAccel *a = accelForCommand(static_cast<NSUInteger>(cmdID)))
	{
		item.keyEquivalent = a->key;
		item.keyEquivalentModifierMask = menuItemKeyMask(a->mods);
	}
	return item;
}

- (NSMenu *)_popupInMenu:(NSMenu *)menu title:(NSString *)title
{
	// rc POPUP: a submenu-bearing item (Windows fills the label with the
	// "&" stripped, same as MENUITEM). POPUPs carry no command id, so the
	// mnemonic is looked up by the displayed label.
	NSMenuItem *holder = [menu addItemWithTitle:title action:nil keyEquivalent:@""];
	NppMenuItemSetMnemonic(holder, nppMenuMnemonicIndexForPopupTitle(title));
	NSMenu *sub = [[NSMenu alloc] initWithTitle:title];
	holder.submenu = sub;
	return sub;
}

// ---------------------------------------------------------------------------
// Phase 15 — tab bar popups
// ---------------------------------------------------------------------------

// generateSolidColourMenuItemIcon (the tab popup's colour swatches) —
// Tier-3: a small filled square instead of the Win32 bitmap.
- (NSImage *)_solidColourSwatch:(NSColor *)color
{
	const NSSize sz = NSMakeSize(14, 14);
	NSImage *img = [[NSImage alloc] initWithSize:sz];
	[img lockFocus];
	[color setFill];
	NSRectFill(NSMakeRect(0.5, 0.5, sz.width - 1, sz.height - 1));
	[[NSColor colorWithSRGBRed:0.5 green:0.5 blue:0.5 alpha:1] set];
	NSFrameRect(NSMakeRect(0.5, 0.5, sz.width - 1, sz.height - 1));
	[img unlockFocus];
	return img;
}

// NppNotification.cpp:1090-1245 — the tab popup, in the reference's own order:
// ONE of two item lists (the user's tabContextMenu.xml when it resolved, the
// built-in default otherwise) → ContextMenu::create → changeLangTabContextMenu
// → the colour swatches → the enable/check tail. The reference builds the
// popup once and keeps it (`if (!_tabPopupMenu.isCreated())`); the port
// rebuilds it per right-click (AppKit's pull model, the Phase-15 mapping), so
// the two branches and the shared tail live in one function here.
- (NSMenu *)tabContextMenu
{
	NppParameters& nppParam = NppParameters::getInstance();

	// :1115-1162 — the item list. Phase 72: the custom branch is live, so a
	// tabContextMenu.xml whose names resolve replaces the default list
	// exactly as it does on Windows (the same ContextMenu::create, quirks
	// included — see NppContextMenuBuilder.h).
	NSMenu *menu = nppParam.hasCustomTabContextMenu()
	             ? nppContextMenuFromItems(nppParam.getTabContextMenuItems(), self,
	                                       @selector(nppInvoke:), NO)
	             : [self _buildDefaultTabContextMenu];

	// :1166 — changeLangTabContextMenu(_tabPopupMenu.getMenuHandle()). The
	// leaf rows are renamed by command id (ModifyMenu MF_BYCOMMAND searches
	// the whole popup, so the folder contents are included); the five folder
	// heads are renamed by position, and only while no custom file is in play
	// (localization.cpp:522 — the position belongs to the default layout).
	// With the built-in English pack the pass is a no-op: NativeLangSpeaker::init
	// drops english.xml (localization.cpp:171-176 — the boot calls it with
	// loadIfEnglish = false), so `_nativeLang` is null and the labels the
	// builder carries are what Windows shows — "Rename" and "Print", without
	// the "..." the language file spells. Only switching the language at
	// runtime (Notepad_plus.cpp:7446, init(doc, true)) makes it live.
	[self _applyTabContextMenuLang:menu];

	// :1168-1183 — the colour icons, set by command id on whichever popup was
	// built (a custom file that carries the ids gets the swatches too).
	for (int i = 0; i < TAB_COLORS_COUNT; ++i)
	{
		NSMenuItem *it = s_itemWithTag(menu, IDM_VIEW_TAB_COLOUR_1 + i);
		if (it)
			it.image = [self _solidColourSwatch:[NppTabBarView individualTabColorForIndex:i saturated:YES]];
	}

	// :1201-1245 — the enableItem/checkItem set and the Pin/Unpin title swap.
	// Tier-2 (docs/PLATFORM_MAPPING.md, unchanged since Phase 15): the enable
	// and check halves are validateMenuItem:, which AppKit runs over the popup
	// at display time; the title swap is the one the language file cannot do.
	//
	// Pin/Unpin (NppNotification.cpp:1222-1243) — the tab pin state of the
	// ACTIVE view's current buffer (the right-click already selected the
	// clicked tab and switched the view).
	Buffer *buf = [_viewManager.editView getCurrentBuffer];
	if (buf && buf->isPinned())
	{
		for (NSMenuItem *it in menu.itemArray)
			if (it.tag == IDM_PINTAB)
				it.title = @"Unpin Tab";
	}
	return menu;
}

// NppNotification.cpp:1121-1162 — the built-in default tab popup: the 39
// MenuItemUnit rows (34 items + 5 separators) with their five FolderName runs,
// which ContextMenu::create turns into the 17 top-level rows with 5/6/3/7/6
// submenu entries. Labels are the MenuItemUnit defaults
// (changeLangTabContextMenu localizes the same strings from localization.cpp
// on Windows — the -_applyTabContextMenuLang: call above is that step).
//
// Enablement/checking: Windows copies the main menu state at popup
// creation and then applies the explicit enableItem/checkItem overrides
// (:1201-1245). macOS: auto-validation runs the same validateMenuItem:
// switch (the main menu's single enablement source) at display time —
// the rules are identical for every id the overrides touch (SAVE,
// TOGGLEREADONLY, TOGGLESYSTEMREADONLY, DELETE/RELOAD/open-folder set
// (isFileExisting), OPEN_DEFAULT_VIEWER (isAssoCommandExisting),
// GOTO/CLONE/NEW-INSTANCE/SAVEAS/RENAME (checkDocState), PINTAB
// (TAB_PINBUTTON)), so the only build-time work left is the two things
// validateMenuItem: cannot express: the colour swatch bitmaps (the shared
// tail above) and the Pin/Unpin title swap.
- (NSMenu *)_buildDefaultTabContextMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Tab Context"];

	[self _addItemTo:menu title:@"Close" cmdID:IDM_FILE_CLOSE];

	NSMenu *closeMulti = [self _popupInMenu:menu title:@"Close Multiple Tabs"];
	[self _addItemTo:closeMulti title:@"Close All BUT This"      cmdID:IDM_FILE_CLOSEALL_BUT_CURRENT];
	[self _addItemTo:closeMulti title:@"Close All BUT Pinned"    cmdID:IDM_FILE_CLOSEALL_BUT_PINNED];
	[self _addItemTo:closeMulti title:@"Close All to the Left"   cmdID:IDM_FILE_CLOSEALL_TOLEFT];
	[self _addItemTo:closeMulti title:@"Close All to the Right"  cmdID:IDM_FILE_CLOSEALL_TORIGHT];
	[self _addItemTo:closeMulti title:@"Close All Unchanged"     cmdID:IDM_FILE_CLOSEALL_UNCHANGED];

	[self _addItemTo:menu title:@"Pin Tab" cmdID:IDM_PINTAB];
	[self _addItemTo:menu title:@"Save"    cmdID:IDM_FILE_SAVE];
	[self _addItemTo:menu title:@"Save As..." cmdID:IDM_FILE_SAVEAS];

	NSMenu *openInto = [self _popupInMenu:menu title:@"Open into"];
	[self _addItemTo:openInto title:@"Open Containing Folder in Explorer"     cmdID:IDM_FILE_OPEN_FOLDER];
	[self _addItemTo:openInto title:@"Open Containing Folder in cmd"          cmdID:IDM_FILE_OPEN_CMD];
	[self _addItemTo:openInto title:@"Open Containing Folder in PowerShell"   cmdID:IDM_FILE_OPEN_POWERSHELL];
	[self _addItemTo:openInto title:@"Open Containing Folder as Workspace"    cmdID:IDM_FILE_CONTAININGFOLDERASWORKSPACE];
	[openInto addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:openInto title:@"Open in Default Viewer" cmdID:IDM_FILE_OPEN_DEFAULT_VIEWER];

	[self _addItemTo:menu title:@"Rename"               cmdID:IDM_FILE_RENAME];
	[self _addItemTo:menu title:@"Move to Recycle Bin"  cmdID:IDM_FILE_DELETE];
	[self _addItemTo:menu title:@"Reload"               cmdID:IDM_FILE_RELOAD];
	[self _addItemTo:menu title:@"Print"                cmdID:IDM_FILE_PRINT];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Read-Only in Textoryx"           cmdID:IDM_EDIT_TOGGLEREADONLY];
	[self _addItemTo:menu title:@"Read-Only Attribute in Windows"  cmdID:IDM_EDIT_TOGGLESYSTEMREADONLY];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *copyClip = [self _popupInMenu:menu title:@"Copy to Clipboard"];
	[self _addItemTo:copyClip title:@"Copy Full File Path"    cmdID:IDM_EDIT_FULLPATHTOCLIP];
	[self _addItemTo:copyClip title:@"Copy Filename"          cmdID:IDM_EDIT_FILENAMETOCLIP];
	[self _addItemTo:copyClip title:@"Copy Current Dir. Path" cmdID:IDM_EDIT_CURRENTDIRTOCLIP];

	NSMenu *moveDoc = [self _popupInMenu:menu title:@"Move Document"];
	[self _addItemTo:moveDoc title:@"Move to Start"        cmdID:IDM_VIEW_GOTO_START];
	[self _addItemTo:moveDoc title:@"Move to End"          cmdID:IDM_VIEW_GOTO_END];
	[moveDoc addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:moveDoc title:@"Move to Other View"   cmdID:IDM_VIEW_GOTO_ANOTHER_VIEW];
	[self _addItemTo:moveDoc title:@"Clone to Other View"  cmdID:IDM_VIEW_CLONE_TO_ANOTHER_VIEW];
	[self _addItemTo:moveDoc title:@"Move to New Instance" cmdID:IDM_VIEW_GOTO_NEW_INSTANCE];
	[self _addItemTo:moveDoc title:@"Open in New Instance" cmdID:IDM_VIEW_LOAD_IN_NEW_INSTANCE];

	NSMenu *applyColor = [self _popupInMenu:menu title:@"Apply Color to Tab"];
	for (int i = 0; i < TAB_COLORS_COUNT; ++i)
	{
		// the saturated colour icons (NppNotification.cpp:1150-1165) go on in
		// tabContextMenu's shared tail — by command id, so a custom popup with
		// the same ids gets them too.
		[self _addItemTo:applyColor
		           title:[NSString stringWithFormat:@"Apply Color %d", i + 1]
		           cmdID:IDM_VIEW_TAB_COLOUR_1 + i];
	}
	[self _addItemTo:applyColor title:@"Remove Color" cmdID:IDM_VIEW_TAB_COLOUR_NONE];

	return menu;
}

- (NSMenu *)tabDropPopup
{
	// NppNotification.cpp:794-806 — the TCN_TABDROPPEDOUTSIDE popup when the
	// tab was released over its own edit view.
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Tab Drop"];
	[self _addItemTo:menu title:@"Move to Other View"  cmdID:IDM_VIEW_GOTO_ANOTHER_VIEW];
	[self _addItemTo:menu title:@"Clone to Other View" cmdID:IDM_VIEW_CLONE_TO_ANOTHER_VIEW];
	return menu;
}

// ---------------------------------------------------------------------------
// Phase 72 — the two popups the user's XML files describe.
//
// Windows sources: Notepad_plus.cpp:708-717 + 735-758 (the boot seam),
// NppBigSwitch.cpp:2174-2215 (WM_CONTEXTMENU), NppCommands.cpp:3526-3539
// (IDM_SETTING_EDITCONTEXTMENU), ContextMenu.cpp:36-131 (the builder, in
// NppContextMenuBuilder.mm), localization.cpp:478-531 (the language rename).
// ---------------------------------------------------------------------------

// NSMenu itemWithTag: searches only the menu's own items; the reference's
// ModifyMenu/CheckMenuItem/EnableMenuItem/SetMenuItemBitmaps(MF_BYCOMMAND)
// calls search the whole popup tree, so the port's by-command touches on a
// popup are recursive (the same helper the AppDelegate's QA harness keeps).
static NSMenuItem *s_itemWithTag(NSMenu *menu, NSInteger tag)
{
	for (NSMenuItem *item in menu.itemArray)
	{
		if (item.tag == tag)
			return item;
		if (item.submenu)
		{
			NSMenuItem *found = s_itemWithTag(item.submenu, tag);
			if (found)
				return found;
		}
	}
	return nil;
}

// localization.cpp:478-531 — changeLangTabContextMenu over the popup that was
// just built (the reference's call is NppNotification.cpp:1166). The two
// targets are its two ModifyMenu calls:
//
//   ModifyMenu(hCM, cmd, MF_BYCOMMAND, cmd, name)  — the leaf rows, found
//       anywhere in the tree (hence the recursive s_itemWithTag);
//   ModifyMenu(hCM, pos, MF_BYPOSITION, 0, name)   — the five folder heads, by
//       TOP-LEVEL position, and only while no tabContextMenu.xml is in play
//       (localization.cpp:522: with the user's own file the position belongs to
//       the default layout, so the rename would title the wrong row and the
//       user's FolderName is left alone).
//
// A language pack's label carries its access key as '&', which ModifyMenu
// consumes as the underline; nppSplitMenuMnemonic is the Tier-2 form of the
// same information (title + NSMenuItem mnemonic index).
- (void)_applyTabContextMenuLang:(NSMenu *)menu
{
	NativeLangSpeaker* spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (!spk)
		return;

	TabMenuLangTarget cm;
	cm.setCommandTitle = [menu](int cmd, const std::wstring& title) {
		NSMenuItem *it = s_itemWithTag(menu, cmd);
		if (!it)
			return;
		const std::pair<std::wstring, NSInteger> label = nppSplitMenuMnemonic(title);
		it.title = NppNSStringFromW(label.first);
		if (label.second >= 0)
			NppMenuItemSetMnemonic(it, label.second);
	};
	cm.setSubMenuTitleAtPos = [menu](int pos, const std::wstring& title) {
		// ModifyMenu on a position the popup does not have fails silently, and
		// so does this.
		if (pos < 0 || pos >= static_cast<NSInteger>(menu.numberOfItems))
			return;
		NSMenuItem *it = [menu itemAtIndex:static_cast<NSInteger>(pos)];
		const std::pair<std::wstring, NSInteger> label = nppSplitMenuMnemonic(title);
		it.title = NppNSStringFromW(label.first);
		if (label.second >= 0)
			NppMenuItemSetMnemonic(it, label.second);
	};
	spk->changeLangTabContextMenu(cm);
}

// Notepad_plus.cpp:708-717 + 735-758 — "Main menu is loaded, now load editor
// context menu items". The two files name their commands the way the menu
// reads (`<Item MenuEntryName="Edit" MenuItemName="Copy"/>`), so they can only
// be resolved once the menus exist: the reference calls this from init, right
// after the menu build and the plugin-menu section, and so is the AppDelegate.
//
// `titles` is the menu bar's own title array — the root node's item names,
// which is what the reference's _mainMenuHandle carries (the port's menu bar is
// a view, not an HMENU: NppMenuTree.h is the handle view the walkers read).
- (void)resolveContextMenusWithMenuBarTitles:(NSArray<NSString *> *)titles
{
	NppParameters& nppParam = NppParameters::getInstance();

	std::unique_ptr<NppMenuNode> mainMenu = nppMainMenuTree(self, titles);
	std::unique_ptr<NppMenuNode> pluginsMenu = nppPluginsMenuTree(self);

	// :709 + :712 — the edit-zone file, then the tab file. Both are resolved
	// against the Plugins popup too (the PluginEntryName rows), which is why
	// the reference puts this after its plugin menu section (:694-695) and the
	// AppDelegate after -runPluginsMenuModelPass.
	nppParam.getContextMenuFromXmlTree(*mainMenu, pluginsMenu.get());
	nppParam.getContextMenuFromXmlTree(*mainMenu, pluginsMenu.get(), false);

	// :714-717 — with a resolved contextMenu.xml, Scintilla shows no popup of
	// its own on EITHER view, so the right-click reaches the main window (here:
	// -editZoneContextMenuRequested:, which is the WM_CONTEXTMENU port).
	if (nppParam.hasCustomContextMenu())
	{
		for (int gid : { MAIN_VIEW, SUB_VIEW })
		{
			NppEditorView *v = [_viewManager editViewForView:gid];
			[v execute:SCI_USEPOPUP withW:SC_POPUP_NEVER withL:0];
		}
	}

	// :735-758 — "Update Scintilla context menu strings (translated)": every
	// item whose file gave no ItemNameAs takes the main menu's own label
	// (GetMenuString MF_BYCOMMAND, then purgeMenuItemString cuts the
	// accelerator tail and the '&'). -commandTooltip: is that search over the
	// port's 13 popups. The two loops are the reference's two loops.
	for (std::vector<MenuItemUnit>* items : { &nppParam.getContextMenuItems(),
	                                          &nppParam.getTabContextMenuItems() })
	{
		for (MenuItemUnit& item : *items)
		{
			if (!item._itemName.empty())
				continue;
			NSString *t = [self commandTooltip:static_cast<NSInteger>(item._cmdID)];
			item._itemName = purgeMenuItemString(t ? NppWFromNSString(t).c_str() : L"");
		}
	}
}

// ContextMenu::create over the resolved edit-zone list (NppBigSwitch.cpp:2192).
- (NSMenu *)editContextMenuWithCopyLink:(BOOL)copyLink
{
	return nppContextMenuFromItems(NppParameters::getInstance().getContextMenuItems(),
	                               self, @selector(nppInvoke:), copyLink);
}

// NppBigSwitch.cpp:2174-2215 — WM_CONTEXTMENU whose wParam is one of the two
// edit views. The reference's other two roads (the taskbar-button flag it
// clears once, and every other window's menu falling through to DefWindowProc)
// have no counterpart: the notification only ever arrives for a click inside
// an editor, and the port's other popups (the tab bar, the tray, the docked
// panels) each own their own menu.
- (void)editZoneContextMenuRequested:(NSNotification *)note
{
	NppEditorView *view = [note.object isKindOfClass:[NppEditorView class]]
	                    ? (NppEditorView *)note.object : nil;
	if (!view)
		return;

	// :2183-2186 — switchEditViewTo(the view the message came from). A
	// right-click does not change AppKit's first responder, so the hop the
	// reference's message pump performs has to be made here (Tier-3).
	if (view == [_viewManager editViewForView:MAIN_VIEW])
		[_viewManager switchEditViewTo:MAIN_VIEW];
	else if (view == [_viewManager editViewForView:SUB_VIEW])
		[_viewManager switchEditViewTo:SUB_VIEW];

	// :2191 — "Copy link" instead of "Copy": nothing selected and a URL sits
	// under the caret. The content view's rightMouseDown: has already collapsed
	// the selection to the click point (Scintilla's own WM_RBUTTONDOWN does the
	// same before WM_CONTEXTMENU arrives), and hasSelection is the port's
	// getSelectedTextCount() == 0.
	size_t linkStart = 0, linkEnd = 0, linkCur = 0;
	const BOOL copyLink = ![view hasSelection]
	                    && [view getIndicatorRange:URL_INDIC from:&linkStart to:&linkEnd cur:&linkCur];

	NSMenu *menu = [self editContextMenuWithCopyLink:copyLink ? YES : NO];

	// :2194-2206 — display at the cursor, and the keyboard case (a -1,-1 point)
	// at the caret. Tier-3: AppKit delivers every right-click — mouse,
	// trackpad, Control-click or the Contexts key — with a pointer position, so
	// there is no -1,-1 to test against; -trackContextMenu:inWindow: pops at
	// the current event, which is the reference's mouse case. The notification
	// is posted synchronously from rightMouseDown:, so NSApp.currentEvent (what
	// the tracker reads) is the click the notification carried.
	[NppMenuPopupController trackContextMenu:menu inWindow:_window];
}

// Notepad_plus.rc:445-486 — the File popup, item-for-item: 23 entries,
// the rc separator above "Exit" at index 21 and Exit at 22 ==
// IDM_FILEMENU_EXISTCMDPOSITION (menuCmdID.h:71-83, the _posBase initMenu
// hands LastRecentFileList::initMenu at Notepad_plus.cpp:682). The runtime
// recent-file block inserts AT posBase on every open (Phase 21 —
// menuNeedsUpdate: drives _rebuildFileMenuRecentRegion; the block carries
// its own trailing separators, the static one at 21 never moves).
- (NSMenu *)_buildFileMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"File"];
	menu.delegate = self;	// Phase 21 — recent-file region on every open

	[self _addItemTo:menu title:@"New"                     cmdID:IDM_FILE_NEW];
	[self _addItemTo:menu title:@"Open..."                 cmdID:IDM_FILE_OPEN];

	NSMenu *openFolder = [self _popupInMenu:menu title:@"Open Containing Folder"];
	[self _addItemTo:openFolder title:@"Explorer"          cmdID:IDM_FILE_OPEN_FOLDER];
	[self _addItemTo:openFolder title:@"cmd"               cmdID:IDM_FILE_OPEN_CMD];
	[self _addItemTo:openFolder title:@"PowerShell"        cmdID:IDM_FILE_OPEN_POWERSHELL];
	[openFolder addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:openFolder title:@"Folder as Workspace" cmdID:IDM_FILE_CONTAININGFOLDERASWORKSPACE];

	[self _addItemTo:menu title:@"Open in Default Viewer"  cmdID:IDM_FILE_OPEN_DEFAULT_VIEWER];
	[self _addItemTo:menu title:@"Open Folder as Workspace..." cmdID:IDM_FILE_OPENFOLDERASWORKSPACE];
	[self _addItemTo:menu title:@"Reload from Disk"        cmdID:IDM_FILE_RELOAD];
	[self _addItemTo:menu title:@"Save"                    cmdID:IDM_FILE_SAVE];
	[self _addItemTo:menu title:@"Save As..."              cmdID:IDM_FILE_SAVEAS];
	[self _addItemTo:menu title:@"Save a Copy As..."       cmdID:IDM_FILE_SAVECOPYAS];
	[self _addItemTo:menu title:@"Save All"                cmdID:IDM_FILE_SAVEALL];
	[self _addItemTo:menu title:@"Rename..."               cmdID:IDM_FILE_RENAME];
	[self _addItemTo:menu title:@"Close"                   cmdID:IDM_FILE_CLOSE];
	[self _addItemTo:menu title:@"Close All"               cmdID:IDM_FILE_CLOSEALL];

	NSMenu *closeMultiple = [self _popupInMenu:menu title:@"Close Multiple Documents"];
	[self _addItemTo:closeMultiple title:@"Close All but Active Document" cmdID:IDM_FILE_CLOSEALL_BUT_CURRENT];
	[self _addItemTo:closeMultiple title:@"Close All but Pinned Documents" cmdID:IDM_FILE_CLOSEALL_BUT_PINNED];
	[self _addItemTo:closeMultiple title:@"Close All to the Left"  cmdID:IDM_FILE_CLOSEALL_TOLEFT];
	[self _addItemTo:closeMultiple title:@"Close All to the Right" cmdID:IDM_FILE_CLOSEALL_TORIGHT];
	[self _addItemTo:closeMultiple title:@"Close All Unchanged"    cmdID:IDM_FILE_CLOSEALL_UNCHANGED];

	[self _addItemTo:menu title:@"Move to Recycle Bin"     cmdID:IDM_FILE_DELETE];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Load Session..."         cmdID:IDM_FILE_LOADSESSION];
	[self _addItemTo:menu title:@"Save Session..."         cmdID:IDM_FILE_SAVESESSION];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Print..."                cmdID:IDM_FILE_PRINT];
	[self _addItemTo:menu title:@"Print Now"               cmdID:IDM_FILE_PRINTNOW];
	[menu addItem:[NSMenuItem separatorItem]];
	// 23 entries (the rc + Phase-11 suite): separator at 21, "Exit" at 22
	// == IDM_FILEMENU_EXISTCMDPOSITION — LastRecentFileList::updateMenu
	// inserts its recent-file block AT 22 (InsertMenu MF_BYPOSITION pushes
	// Exit down; the separator at 21 stays).
	[self _addItemTo:menu title:@"Exit"                    cmdID:IDM_FILE_EXIT];

	return menu;
}

// Notepad_plus.rc:746-871 — the View popup, item-for-item: 37 top-level
// entries (4 special-view items, 9 popups/separators, the fold group, the
// panel group, sync scroll, text direction, monitoring). Accel labels come
// from winKeyDefs (Parameters.cpp:315-406) through _addItemTo:.
- (NSMenu *)_buildViewMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"View"];

	[self _addItemTo:menu title:@"Always on Top"           cmdID:IDM_VIEW_ALWAYSONTOP];
	[self _addItemTo:menu title:@"Toggle Full Screen Mode" cmdID:IDM_VIEW_FULLSCREENTOGGLE];
	[self _addItemTo:menu title:@"Post-It"                 cmdID:IDM_VIEW_POSTIT];
	[self _addItemTo:menu title:@"Distraction Free Mode"   cmdID:IDM_VIEW_DISTRACTIONFREE];

	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *viewIn = [self _popupInMenu:menu title:@"View Current File in"];
	[self _addItemTo:viewIn title:@"Firefox"               cmdID:IDM_VIEW_IN_FIREFOX];
	[self _addItemTo:viewIn title:@"Chrome"                cmdID:IDM_VIEW_IN_CHROME];
	[self _addItemTo:viewIn title:@"Edge"                  cmdID:IDM_VIEW_IN_EDGE];
	[self _addItemTo:viewIn title:@"IE"                    cmdID:IDM_VIEW_IN_IE];

	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *showSymbol = [self _popupInMenu:menu title:@"Show Symbol"];
	[self _addItemTo:showSymbol title:@"Show Space and Tab"                     cmdID:IDM_VIEW_TAB_SPACE];
	[self _addItemTo:showSymbol title:@"Show End of Line"                       cmdID:IDM_VIEW_EOL];
	[self _addItemTo:showSymbol title:@"Show Non-Printing Characters"           cmdID:IDM_VIEW_NPC];
	[self _addItemTo:showSymbol title:@"Show Control Characters & Unicode EOL"  cmdID:IDM_VIEW_NPC_CCUNIEOL];
	[self _addItemTo:showSymbol title:@"Show All Characters"                    cmdID:IDM_VIEW_ALL_CHARACTERS];
	[showSymbol addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:showSymbol title:@"Show Indent Guide"                      cmdID:IDM_VIEW_INDENT_GUIDE];
	[self _addItemTo:showSymbol title:@"Show Wrap Symbol"                       cmdID:IDM_VIEW_WRAP_SYMBOL];

	NSMenu *zoom = [self _popupInMenu:menu title:@"Zoom"];
	[self _addItemTo:zoom title:@"Zoom In (Ctrl+Mouse Wheel Up)"    cmdID:IDM_VIEW_ZOOMIN];
	[self _addItemTo:zoom title:@"Zoom Out (Ctrl+Mouse Wheel Down)" cmdID:IDM_VIEW_ZOOMOUT];
	[self _addItemTo:zoom title:@"Restore Default Zoom"             cmdID:IDM_VIEW_ZOOMRESTORE];
	[zoom addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:zoom title:@"Synchronize Across Views"         cmdID:IDM_VIEW_ZOOM_SYNC];

	NSMenu *moveClone = [self _popupInMenu:menu title:@"Move/Clone Current Document"];
	[self _addItemTo:moveClone title:@"Move to Other View"          cmdID:IDM_VIEW_GOTO_ANOTHER_VIEW];
	[self _addItemTo:moveClone title:@"Clone to Other View"         cmdID:IDM_VIEW_CLONE_TO_ANOTHER_VIEW];
	[self _addItemTo:moveClone title:@"Move to New Instance"        cmdID:IDM_VIEW_GOTO_NEW_INSTANCE];
	[self _addItemTo:moveClone title:@"Open in New Instance"        cmdID:IDM_VIEW_LOAD_IN_NEW_INSTANCE];

	NSMenu *tab = [self _popupInMenu:menu title:@"Tab"];
	[self _addItemTo:tab title:@"1st Tab"                           cmdID:IDM_VIEW_TAB1];
	[self _addItemTo:tab title:@"2nd Tab"                           cmdID:IDM_VIEW_TAB2];
	[self _addItemTo:tab title:@"3rd Tab"                           cmdID:IDM_VIEW_TAB3];
	[self _addItemTo:tab title:@"4th Tab"                           cmdID:IDM_VIEW_TAB4];
	[self _addItemTo:tab title:@"5th Tab"                           cmdID:IDM_VIEW_TAB5];
	[self _addItemTo:tab title:@"6th Tab"                           cmdID:IDM_VIEW_TAB6];
	[self _addItemTo:tab title:@"7th Tab"                           cmdID:IDM_VIEW_TAB7];
	[self _addItemTo:tab title:@"8th Tab"                           cmdID:IDM_VIEW_TAB8];
	[self _addItemTo:tab title:@"9th Tab"                           cmdID:IDM_VIEW_TAB9];
	[tab addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:tab title:@"First Tab"                         cmdID:IDM_VIEW_TAB_START];
	[self _addItemTo:tab title:@"Last Tab"                          cmdID:IDM_VIEW_TAB_END];
	[self _addItemTo:tab title:@"Next Tab"                          cmdID:IDM_VIEW_TAB_NEXT];
	[self _addItemTo:tab title:@"Previous Tab"                      cmdID:IDM_VIEW_TAB_PREV];
	[tab addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:tab title:@"Move to Start"                     cmdID:IDM_VIEW_GOTO_START];
	[self _addItemTo:tab title:@"Move to End"                       cmdID:IDM_VIEW_GOTO_END];
	[self _addItemTo:tab title:@"Move Tab Forward"                  cmdID:IDM_VIEW_TAB_MOVEFORWARD];
	[self _addItemTo:tab title:@"Move Tab Backward"                 cmdID:IDM_VIEW_TAB_MOVEBACKWARD];
	[tab addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:tab title:@"Apply Color 1"                     cmdID:IDM_VIEW_TAB_COLOUR_1];
	[self _addItemTo:tab title:@"Apply Color 2"                     cmdID:IDM_VIEW_TAB_COLOUR_2];
	[self _addItemTo:tab title:@"Apply Color 3"                     cmdID:IDM_VIEW_TAB_COLOUR_3];
	[self _addItemTo:tab title:@"Apply Color 4"                     cmdID:IDM_VIEW_TAB_COLOUR_4];
	[self _addItemTo:tab title:@"Apply Color 5"                     cmdID:IDM_VIEW_TAB_COLOUR_5];
	[self _addItemTo:tab title:@"Remove Color"                      cmdID:IDM_VIEW_TAB_COLOUR_NONE];

	[self _addItemTo:menu title:@"Word wrap"                        cmdID:IDM_VIEW_WRAP];
	[self _addItemTo:menu title:@"Focus on Another View"            cmdID:IDM_VIEW_SWITCHTO_OTHER_VIEW];
	[self _addItemTo:menu title:@"Hide Lines"                       cmdID:IDM_VIEW_HIDELINES];

	[menu addItem:[NSMenuItem separatorItem]];

	[self _addItemTo:menu title:@"Fold All"                         cmdID:IDM_VIEW_FOLDALL];
	[self _addItemTo:menu title:@"Unfold All"                       cmdID:IDM_VIEW_UNFOLDALL];
	[self _addItemTo:menu title:@"Fold Current Level"               cmdID:IDM_VIEW_FOLD_CURRENT];
	[self _addItemTo:menu title:@"Unfold Current Level"             cmdID:IDM_VIEW_UNFOLD_CURRENT];

	NSMenu *foldLevel = [self _popupInMenu:menu title:@"Fold Level"];
	[self _addItemTo:foldLevel title:@"1"                           cmdID:IDM_VIEW_FOLD_1];
	[self _addItemTo:foldLevel title:@"2"                           cmdID:IDM_VIEW_FOLD_2];
	[self _addItemTo:foldLevel title:@"3"                           cmdID:IDM_VIEW_FOLD_3];
	[self _addItemTo:foldLevel title:@"4"                           cmdID:IDM_VIEW_FOLD_4];
	[self _addItemTo:foldLevel title:@"5"                           cmdID:IDM_VIEW_FOLD_5];
	[self _addItemTo:foldLevel title:@"6"                           cmdID:IDM_VIEW_FOLD_6];
	[self _addItemTo:foldLevel title:@"7"                           cmdID:IDM_VIEW_FOLD_7];
	[self _addItemTo:foldLevel title:@"8"                           cmdID:IDM_VIEW_FOLD_8];

	NSMenu *unfoldLevel = [self _popupInMenu:menu title:@"Unfold Level"];
	[self _addItemTo:unfoldLevel title:@"1"                         cmdID:IDM_VIEW_UNFOLD_1];
	[self _addItemTo:unfoldLevel title:@"2"                         cmdID:IDM_VIEW_UNFOLD_2];
	[self _addItemTo:unfoldLevel title:@"3"                         cmdID:IDM_VIEW_UNFOLD_3];
	[self _addItemTo:unfoldLevel title:@"4"                         cmdID:IDM_VIEW_UNFOLD_4];
	[self _addItemTo:unfoldLevel title:@"5"                         cmdID:IDM_VIEW_UNFOLD_5];
	[self _addItemTo:unfoldLevel title:@"6"                         cmdID:IDM_VIEW_UNFOLD_6];
	[self _addItemTo:unfoldLevel title:@"7"                         cmdID:IDM_VIEW_UNFOLD_7];
	[self _addItemTo:unfoldLevel title:@"8"                         cmdID:IDM_VIEW_UNFOLD_8];

	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Summary..."                       cmdID:IDM_VIEW_SUMMARY];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *panels = [self _popupInMenu:menu title:@"Project Panels"];
	[self _addItemTo:panels title:@"Project Panel 1"                cmdID:IDM_VIEW_PROJECT_PANEL_1];
	[self _addItemTo:panels title:@"Project Panel 2"                cmdID:IDM_VIEW_PROJECT_PANEL_2];
	[self _addItemTo:panels title:@"Project Panel 3"                cmdID:IDM_VIEW_PROJECT_PANEL_3];

	[self _addItemTo:menu title:@"Folder as Workspace"              cmdID:IDM_VIEW_FILEBROWSER];
	[self _addItemTo:menu title:@"Document Map"                     cmdID:IDM_VIEW_DOC_MAP];
	[self _addItemTo:menu title:@"Document List"                    cmdID:IDM_VIEW_DOCLIST];
	[self _addItemTo:menu title:@"Function List"                    cmdID:IDM_VIEW_FUNC_LIST];

	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Synchronize Vertical Scrolling"   cmdID:IDM_VIEW_SYNSCROLLV];
	[self _addItemTo:menu title:@"Synchronize Horizontal Scrolling" cmdID:IDM_VIEW_SYNSCROLLH];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Text Direction RTL"               cmdID:IDM_EDIT_RTL];
	[self _addItemTo:menu title:@"Text Direction LTR"               cmdID:IDM_EDIT_LTR];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Monitoring (tail -f)"             cmdID:IDM_VIEW_MONITORING];

	return menu;
}

// Notepad_plus.rc:872-997 — the Encoding popup: 5 unicode-mode items, the
// "Character sets" popup (16 letter groups, 46 codepage items), separator,
// 5 "Convert to ..." items. The runtime radio check is checkUnicodeMenuItems
// (Notepad_plus.cpp:5408) — validateMenuItem:.
- (NSMenu *)_buildEncodingMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Encoding"];

	[self _addItemTo:menu title:@"ANSI"                             cmdID:IDM_FORMAT_ANSI];
	[self _addItemTo:menu title:@"UTF-8"                            cmdID:IDM_FORMAT_AS_UTF_8];
	[self _addItemTo:menu title:@"UTF-8-BOM"                        cmdID:IDM_FORMAT_UTF_8];
	[self _addItemTo:menu title:@"UTF-16 BE BOM"                    cmdID:IDM_FORMAT_UTF_16BE];
	[self _addItemTo:menu title:@"UTF-16 LE BOM"                    cmdID:IDM_FORMAT_UTF_16LE];

	NSMenu *charsets = [self _popupInMenu:menu title:@"Character sets"];

	NSMenu *arabic = [self _popupInMenu:charsets title:@"Arabic"];
	[self _addItemTo:arabic title:@"ISO 8859-6"                     cmdID:IDM_FORMAT_ISO_8859_6];
	[self _addItemTo:arabic title:@"OEM 720"                        cmdID:IDM_FORMAT_DOS_720];
	[self _addItemTo:arabic title:@"Windows-1256"                   cmdID:IDM_FORMAT_WIN_1256];

	NSMenu *baltic = [self _popupInMenu:charsets title:@"Baltic"];
	[self _addItemTo:baltic title:@"ISO 8859-4"                     cmdID:IDM_FORMAT_ISO_8859_4];
	[self _addItemTo:baltic title:@"ISO 8859-13"                    cmdID:IDM_FORMAT_ISO_8859_13];
	[self _addItemTo:baltic title:@"OEM 775"                        cmdID:IDM_FORMAT_DOS_775];
	[self _addItemTo:baltic title:@"Windows-1257"                   cmdID:IDM_FORMAT_WIN_1257];

	NSMenu *celtic = [self _popupInMenu:charsets title:@"Celtic"];
	[self _addItemTo:celtic title:@"ISO 8859-14"                    cmdID:IDM_FORMAT_ISO_8859_14];

	NSMenu *cyrillic = [self _popupInMenu:charsets title:@"Cyrillic"];
	[self _addItemTo:cyrillic title:@"ISO 8859-5"                   cmdID:IDM_FORMAT_ISO_8859_5];
	[self _addItemTo:cyrillic title:@"KOI8-R"                       cmdID:IDM_FORMAT_KOI8R_CYRILLIC];
	[self _addItemTo:cyrillic title:@"KOI8-U"                       cmdID:IDM_FORMAT_KOI8U_CYRILLIC];
	[self _addItemTo:cyrillic title:@"Macintosh"                    cmdID:IDM_FORMAT_MAC_CYRILLIC];
	[self _addItemTo:cyrillic title:@"OEM 855"                      cmdID:IDM_FORMAT_DOS_855];
	[self _addItemTo:cyrillic title:@"OEM 866"                      cmdID:IDM_FORMAT_DOS_866];
	[self _addItemTo:cyrillic title:@"Windows-1251"                 cmdID:IDM_FORMAT_WIN_1251];

	NSMenu *centraleur = [self _popupInMenu:charsets title:@"Central European"];
	[self _addItemTo:centraleur title:@"OEM 852"                    cmdID:IDM_FORMAT_DOS_852];
	[self _addItemTo:centraleur title:@"Windows-1250"               cmdID:IDM_FORMAT_WIN_1250];

	NSMenu *chinese = [self _popupInMenu:charsets title:@"Chinese"];
	[self _addItemTo:chinese title:@"Big5 (Traditional)"            cmdID:IDM_FORMAT_BIG5];
	[self _addItemTo:chinese title:@"GB2312 (Simplified)"           cmdID:IDM_FORMAT_GB2312];

	NSMenu *easterneur = [self _popupInMenu:charsets title:@"Eastern European"];
	[self _addItemTo:easterneur title:@"ISO 8859-2"                 cmdID:IDM_FORMAT_ISO_8859_2];

	NSMenu *greek = [self _popupInMenu:charsets title:@"Greek"];
	[self _addItemTo:greek title:@"ISO 8859-7"                      cmdID:IDM_FORMAT_ISO_8859_7];
	[self _addItemTo:greek title:@"OEM 737"                         cmdID:IDM_FORMAT_DOS_737];
	[self _addItemTo:greek title:@"OEM 869"                         cmdID:IDM_FORMAT_DOS_869];
	[self _addItemTo:greek title:@"Windows-1253"                    cmdID:IDM_FORMAT_WIN_1253];

	NSMenu *hebrew = [self _popupInMenu:charsets title:@"Hebrew"];
	[self _addItemTo:hebrew title:@"ISO 8859-8"                     cmdID:IDM_FORMAT_ISO_8859_8];
	[self _addItemTo:hebrew title:@"OEM 862"                        cmdID:IDM_FORMAT_DOS_862];
	[self _addItemTo:hebrew title:@"Windows-1255"                   cmdID:IDM_FORMAT_WIN_1255];

	NSMenu *japanese = [self _popupInMenu:charsets title:@"Japanese"];
	[self _addItemTo:japanese title:@"Shift-JIS"                    cmdID:IDM_FORMAT_SHIFT_JIS];

	NSMenu *korean = [self _popupInMenu:charsets title:@"Korean"];
	[self _addItemTo:korean title:@"Windows 949"                    cmdID:IDM_FORMAT_KOREAN_WIN];
	[self _addItemTo:korean title:@"EUC-KR"                         cmdID:IDM_FORMAT_EUC_KR];

	NSMenu *northeur = [self _popupInMenu:charsets title:@"North European"];
	[self _addItemTo:northeur title:@"OEM 861 : Icelandic"          cmdID:IDM_FORMAT_DOS_861];
	[self _addItemTo:northeur title:@"OEM 865 : Nordic"             cmdID:IDM_FORMAT_DOS_865];

	NSMenu *thai = [self _popupInMenu:charsets title:@"Thai"];
	[self _addItemTo:thai title:@"TIS-620"                          cmdID:IDM_FORMAT_TIS_620];

	NSMenu *turkish = [self _popupInMenu:charsets title:@"Turkish"];
	[self _addItemTo:turkish title:@"ISO 8859-3"                    cmdID:IDM_FORMAT_ISO_8859_3];
	[self _addItemTo:turkish title:@"ISO 8859-9"                    cmdID:IDM_FORMAT_ISO_8859_9];
	[self _addItemTo:turkish title:@"OEM 857"                       cmdID:IDM_FORMAT_DOS_857];
	[self _addItemTo:turkish title:@"Windows-1254"                  cmdID:IDM_FORMAT_WIN_1254];

	NSMenu *westerneur = [self _popupInMenu:charsets title:@"Western European"];
	[self _addItemTo:westerneur title:@"ISO 8859-1"                 cmdID:IDM_FORMAT_ISO_8859_1];
	[self _addItemTo:westerneur title:@"ISO 8859-15"                cmdID:IDM_FORMAT_ISO_8859_15];
	[self _addItemTo:westerneur title:@"OEM 850"                    cmdID:IDM_FORMAT_DOS_850];
	[self _addItemTo:westerneur title:@"OEM 858"                    cmdID:IDM_FORMAT_DOS_858];
	[self _addItemTo:westerneur title:@"OEM 860 : Portuguese"       cmdID:IDM_FORMAT_DOS_860];
	[self _addItemTo:westerneur title:@"OEM 863 : French"           cmdID:IDM_FORMAT_DOS_863];
	[self _addItemTo:westerneur title:@"OEM-US : CP437"             cmdID:IDM_FORMAT_DOS_437];
	[self _addItemTo:westerneur title:@"Windows-1252"               cmdID:IDM_FORMAT_WIN_1252];

	NSMenu *vietnamese = [self _popupInMenu:charsets title:@"Vietnamese"];
	[self _addItemTo:vietnamese title:@"Windows-1258"               cmdID:IDM_FORMAT_WIN_1258];

	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Convert to ANSI"                  cmdID:IDM_FORMAT_CONV2_ANSI];
	[self _addItemTo:menu title:@"Convert to UTF-8"                 cmdID:IDM_FORMAT_CONV2_AS_UTF_8];
	[self _addItemTo:menu title:@"Convert to UTF-8-BOM"             cmdID:IDM_FORMAT_CONV2_UTF_8];
	[self _addItemTo:menu title:@"Convert to UTF-16 BE BOM"         cmdID:IDM_FORMAT_CONV2_UTF_16BE];
	[self _addItemTo:menu title:@"Convert to UTF-16 LE BOM"         cmdID:IDM_FORMAT_CONV2_UTF_16LE];

	return menu;
}

// Notepad_plus.rc:1102-1265 — the compact (A–Z) Language popup. Windows
// carries two Language resources and picks one at runtime through
// NppGUI::_isLangMenuCompact (Parameters.h:812, factory default true →
// this layout); the flat alternative is Phase 43's Preferences work. The
// rc quirks are kept as-is: "KIXtart" sits outside the J popup, and XML and
// YAML are top-level items.
- (NSMenu *)_buildLanguageMenu
{
	// The two rc resources (see _buildLanguageMenuFlat). Both go through the
	// excluded-language pass below, exactly as Windows runs it on whichever
	// resource its init kept.
	if (![self languageMenuIsCompactAtLaunch])
	{
		NSMenu *flat = [self _buildLanguageMenuFlat];
		[self _applyExcludedLanguagesToLanguageMenu:flat compact:NO];
		return flat;
	}

	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Language"];

	[self _addItemTo:menu title:@"None (Normal Text)"               cmdID:IDM_LANG_TEXT];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *pa = [self _popupInMenu:menu title:@"A"];
	[self _addItemTo:pa title:@"ActionScript"                       cmdID:IDM_LANG_FLASH];
	[self _addItemTo:pa title:@"Ada"                                cmdID:IDM_LANG_ADA];
	[self _addItemTo:pa title:@"ASN.1"                              cmdID:IDM_LANG_ASN1];
	[self _addItemTo:pa title:@"ASP"                                cmdID:IDM_LANG_ASP];
	[self _addItemTo:pa title:@"Assembly"                           cmdID:IDM_LANG_ASM];
	[self _addItemTo:pa title:@"AutoIt"                             cmdID:IDM_LANG_AU3];
	[self _addItemTo:pa title:@"AviSynth"                           cmdID:IDM_LANG_AVS];

	NSMenu *pb = [self _popupInMenu:menu title:@"B"];
	[self _addItemTo:pb title:@"BaanC"                              cmdID:IDM_LANG_BAANC];
	[self _addItemTo:pb title:@"Batch"                              cmdID:IDM_LANG_BATCH];
	[self _addItemTo:pb title:@"Blitzbasic"                         cmdID:IDM_LANG_BLITZBASIC];

	NSMenu *pc = [self _popupInMenu:menu title:@"C"];
	[self _addItemTo:pc title:@"C"                                  cmdID:IDM_LANG_C];
	[self _addItemTo:pc title:@"C#"                                 cmdID:IDM_LANG_CS];
	[self _addItemTo:pc title:@"C++"                                cmdID:IDM_LANG_CPP];
	[self _addItemTo:pc title:@"Caml"                               cmdID:IDM_LANG_CAML];
	[self _addItemTo:pc title:@"CMake"                              cmdID:IDM_LANG_CMAKE];
	[self _addItemTo:pc title:@"COBOL"                              cmdID:IDM_LANG_COBOL];
	[self _addItemTo:pc title:@"CSound"                             cmdID:IDM_LANG_CSOUND];
	[self _addItemTo:pc title:@"CoffeeScript"                       cmdID:IDM_LANG_COFFEESCRIPT];
	[self _addItemTo:pc title:@"CSS"                                cmdID:IDM_LANG_CSS];

	NSMenu *pd = [self _popupInMenu:menu title:@"D"];
	[self _addItemTo:pd title:@"D"                                  cmdID:IDM_LANG_D];
	[self _addItemTo:pd title:@"Diff"                               cmdID:IDM_LANG_DIFF];

	NSMenu *pe = [self _popupInMenu:menu title:@"E"];
	[self _addItemTo:pe title:@"Erlang"                             cmdID:IDM_LANG_ERLANG];
	[self _addItemTo:pe title:@"ErrorList"                          cmdID:IDM_LANG_ERRORLIST];
	[self _addItemTo:pe title:@"Escape Sequence (ANSI)"             cmdID:IDM_LANG_ESCSEQ];
	[self _addItemTo:pe title:@"ESCRIPT"                            cmdID:IDM_LANG_ESCRIPT];

	NSMenu *pf = [self _popupInMenu:menu title:@"F"];
	[self _addItemTo:pf title:@"Forth"                              cmdID:IDM_LANG_FORTH];
	[self _addItemTo:pf title:@"Fortran (free form)"                cmdID:IDM_LANG_FORTRAN];
	[self _addItemTo:pf title:@"Fortran (fixed form)"               cmdID:IDM_LANG_FORTRAN_77];
	[self _addItemTo:pf title:@"Freebasic"                          cmdID:IDM_LANG_FREEBASIC];

	NSMenu *pg = [self _popupInMenu:menu title:@"G"];
	[self _addItemTo:pg title:@"GDScript"                           cmdID:IDM_LANG_GDSCRIPT];
	[self _addItemTo:pg title:@"Go"                                 cmdID:IDM_LANG_GOLANG];
	[self _addItemTo:pg title:@"Gui4Cli"                            cmdID:IDM_LANG_GUI4CLI];

	NSMenu *ph = [self _popupInMenu:menu title:@"H"];
	[self _addItemTo:ph title:@"Haskell"                            cmdID:IDM_LANG_HASKELL];
	[self _addItemTo:ph title:@"Hollywood"                          cmdID:IDM_LANG_HOLLYWOOD];
	[self _addItemTo:ph title:@"HTML"                               cmdID:IDM_LANG_HTML];

	NSMenu *pi = [self _popupInMenu:menu title:@"I"];
	[self _addItemTo:pi title:@"INI file"                           cmdID:IDM_LANG_INI];
	[self _addItemTo:pi title:@"Inno Setup"                         cmdID:IDM_LANG_INNO];
	[self _addItemTo:pi title:@"Intel HEX"                          cmdID:IDM_LANG_IHEX];

	NSMenu *pj = [self _popupInMenu:menu title:@"J"];
	[self _addItemTo:pj title:@"Java"                               cmdID:IDM_LANG_JAVA];
	[self _addItemTo:pj title:@"JavaScript"                         cmdID:IDM_LANG_JS];
	[self _addItemTo:pj title:@"JSON"                               cmdID:IDM_LANG_JSON];
	[self _addItemTo:pj title:@"JSON5"                              cmdID:IDM_LANG_JSON5];
	[self _addItemTo:pj title:@"JSP"                                cmdID:IDM_LANG_JSP];

	[self _addItemTo:menu title:@"KIXtart"                          cmdID:IDM_LANG_KIX];

	NSMenu *pl = [self _popupInMenu:menu title:@"L"];
	[self _addItemTo:pl title:@"LaTeX"                              cmdID:IDM_LANG_LATEX];
	[self _addItemTo:pl title:@"LISP"                               cmdID:IDM_LANG_LISP];
	[self _addItemTo:pl title:@"Lua"                                cmdID:IDM_LANG_LUA];

	NSMenu *pm = [self _popupInMenu:menu title:@"M"];
	[self _addItemTo:pm title:@"Makefile"                           cmdID:IDM_LANG_MAKEFILE];
	[self _addItemTo:pm title:@"Matlab"                             cmdID:IDM_LANG_MATLAB];
	[self _addItemTo:pm title:@"Microsoft Transact-SQL"             cmdID:IDM_LANG_MSSQL];
	[self _addItemTo:pm title:@"MMIXAL"                             cmdID:IDM_LANG_MMIXAL];
	[self _addItemTo:pm title:@"MS-DOS Style"                       cmdID:IDM_LANG_ASCII];

	NSMenu *pn = [self _popupInMenu:menu title:@"N"];
	[self _addItemTo:pn title:@"Nim"                                cmdID:IDM_LANG_NIM];
	[self _addItemTo:pn title:@"Nncrontab"                          cmdID:IDM_LANG_NNCRONTAB];
	[self _addItemTo:pn title:@"NSIS"                               cmdID:IDM_LANG_NSIS];

	NSMenu *po = [self _popupInMenu:menu title:@"O"];
	[self _addItemTo:po title:@"Objective-C"                        cmdID:IDM_LANG_OBJC];
	[self _addItemTo:po title:@"OScript"                            cmdID:IDM_LANG_OSCRIPT];

	NSMenu *pp = [self _popupInMenu:menu title:@"P"];
	[self _addItemTo:pp title:@"Pascal"                             cmdID:IDM_LANG_PASCAL];
	[self _addItemTo:pp title:@"Perl"                               cmdID:IDM_LANG_PERL];
	[self _addItemTo:pp title:@"PHP"                                cmdID:IDM_LANG_PHP];
	[self _addItemTo:pp title:@"PostScript"                         cmdID:IDM_LANG_PS];
	[self _addItemTo:pp title:@"PowerShell"                         cmdID:IDM_LANG_POWERSHELL];
	[self _addItemTo:pp title:@"Properties"                         cmdID:IDM_LANG_PROPS];
	[self _addItemTo:pp title:@"Purebasic"                          cmdID:IDM_LANG_PUREBASIC];
	[self _addItemTo:pp title:@"Python"                             cmdID:IDM_LANG_PYTHON];

	NSMenu *pr = [self _popupInMenu:menu title:@"R"];
	[self _addItemTo:pr title:@"R"                                  cmdID:IDM_LANG_R];
	[self _addItemTo:pr title:@"Raku"                               cmdID:IDM_LANG_RAKU];
	[self _addItemTo:pr title:@"REBOL"                              cmdID:IDM_LANG_REBOL];
	[self _addItemTo:pr title:@"Registry"                           cmdID:IDM_LANG_REGISTRY];
	[self _addItemTo:pr title:@"Resource file"                      cmdID:IDM_LANG_RC];
	[self _addItemTo:pr title:@"Ruby"                               cmdID:IDM_LANG_RUBY];
	[self _addItemTo:pr title:@"Rust"                               cmdID:IDM_LANG_RUST];

	NSMenu *ps = [self _popupInMenu:menu title:@"S"];
	[self _addItemTo:ps title:@"SAS"                                cmdID:IDM_LANG_SAS];
	[self _addItemTo:ps title:@"Shell"                              cmdID:IDM_LANG_BASH];
	[self _addItemTo:ps title:@"Scheme"                             cmdID:IDM_LANG_SCHEME];
	[self _addItemTo:ps title:@"Smalltalk"                          cmdID:IDM_LANG_SMALLTALK];
	[self _addItemTo:ps title:@"Spice"                              cmdID:IDM_LANG_SPICE];
	[self _addItemTo:ps title:@"SQL"                                cmdID:IDM_LANG_SQL];
	[self _addItemTo:ps title:@"Structured Text"                    cmdID:IDM_LANG_STTXT];
	[self _addItemTo:ps title:@"Swift"                              cmdID:IDM_LANG_SWIFT];
	[self _addItemTo:ps title:@"S-Record"                           cmdID:IDM_LANG_SREC];

	NSMenu *pt = [self _popupInMenu:menu title:@"T"];
	[self _addItemTo:pt title:@"TCL"                                cmdID:IDM_LANG_TCL];
	[self _addItemTo:pt title:@"Tektronix extended HEX"             cmdID:IDM_LANG_TEHEX];
	[self _addItemTo:pt title:@"TeX"                                cmdID:IDM_LANG_TEX];
	[self _addItemTo:pt title:@"TOML"                               cmdID:IDM_LANG_TOML];
	[self _addItemTo:pt title:@"txt2tags"                           cmdID:IDM_LANG_TXT2TAGS];
	[self _addItemTo:pt title:@"TypeScript"                         cmdID:IDM_LANG_TYPESCRIPT];

	NSMenu *pv = [self _popupInMenu:menu title:@"V"];
	[self _addItemTo:pv title:@"Visual Basic"                       cmdID:IDM_LANG_VB];
	[self _addItemTo:pv title:@"Visual Prolog"                      cmdID:IDM_LANG_VISUALPROLOG];
	[self _addItemTo:pv title:@"VHDL"                               cmdID:IDM_LANG_VHDL];
	[self _addItemTo:pv title:@"Verilog"                            cmdID:IDM_LANG_VERILOG];

	[self _addItemTo:menu title:@"XML"                              cmdID:IDM_LANG_XML];
	[self _addItemTo:menu title:@"YAML"                             cmdID:IDM_LANG_YAML];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *udl = [self _popupInMenu:menu title:@"User Defined Language"];
	[self _addItemTo:udl title:@"Define your language..."           cmdID:IDM_LANG_USER_DLG];
	[self _addItemTo:udl title:@"Open User Defined Language folder..." cmdID:IDM_LANG_OPENUDLDIR];
	[self _addItemTo:udl title:@"Notepad++ User Defined Languages Collection" cmdID:IDM_LANG_UDLCOLLECTION_PROJECT_SITE];

	[self _addItemTo:menu title:@"User-Defined"                     cmdID:IDM_LANG_USER];

	[self _applyExcludedLanguagesToLanguageMenu:menu compact:YES];
	return menu;
}

// Notepad_plus.rc:998-1101 — the *flat* (non-compact) Language popup: the same
// languages, no A–Z popups, and the three User Defined Language entries
// top-level instead of in a popup. The rc's own item order differs from the
// compact one in two places and both are kept verbatim: the flat list orders
// "LISP, LaTeX, Lua" (the compact L popup is "LaTeX, LISP, Lua") and
// "Verilog, VHDL, Visual Basic, Visual Prolog" (the compact V popup is
// "Visual Basic, Visual Prolog, VHDL, Verilog").
- (NSMenu *)_buildLanguageMenuFlat
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Language"];

	struct { NSString *title; NSInteger cmdID; } const items[] = {
		{ @"None (Normal Text)",             IDM_LANG_TEXT },
		{ @"ActionScript",                   IDM_LANG_FLASH },
		{ @"Ada",                            IDM_LANG_ADA },
		{ @"ASN.1",                          IDM_LANG_ASN1 },
		{ @"ASP",                            IDM_LANG_ASP },
		{ @"Assembly",                       IDM_LANG_ASM },
		{ @"AutoIt",                         IDM_LANG_AU3 },
		{ @"AviSynth",                       IDM_LANG_AVS },
		{ @"BaanC",                          IDM_LANG_BAANC },
		{ @"Batch",                          IDM_LANG_BATCH },
		{ @"Blitzbasic",                     IDM_LANG_BLITZBASIC },
		{ @"C",                              IDM_LANG_C },
		{ @"C#",                             IDM_LANG_CS },
		{ @"C++",                            IDM_LANG_CPP },
		{ @"Caml",                           IDM_LANG_CAML },
		{ @"CMake",                          IDM_LANG_CMAKE },
		{ @"COBOL",                          IDM_LANG_COBOL },
		{ @"CSound",                         IDM_LANG_CSOUND },
		{ @"CoffeeScript",                   IDM_LANG_COFFEESCRIPT },
		{ @"CSS",                            IDM_LANG_CSS },
		{ @"D",                              IDM_LANG_D },
		{ @"Diff",                           IDM_LANG_DIFF },
		{ @"Erlang",                         IDM_LANG_ERLANG },
		{ @"ErrorList",                      IDM_LANG_ERRORLIST },
		{ @"Escape Sequence (ANSI)",         IDM_LANG_ESCSEQ },
		{ @"ESCRIPT",                        IDM_LANG_ESCRIPT },
		{ @"Forth",                          IDM_LANG_FORTH },
		{ @"Fortran (free form)",            IDM_LANG_FORTRAN },
		{ @"Fortran (fixed form)",           IDM_LANG_FORTRAN_77 },
		{ @"Freebasic",                      IDM_LANG_FREEBASIC },
		{ @"GDScript",                       IDM_LANG_GDSCRIPT },
		{ @"Go",                             IDM_LANG_GOLANG },
		{ @"Gui4Cli",                        IDM_LANG_GUI4CLI },
		{ @"Haskell",                        IDM_LANG_HASKELL },
		{ @"Hollywood",                      IDM_LANG_HOLLYWOOD },
		{ @"HTML",                           IDM_LANG_HTML },
		{ @"INI file",                       IDM_LANG_INI },
		{ @"Inno Setup",                     IDM_LANG_INNO },
		{ @"Intel HEX",                      IDM_LANG_IHEX },
		{ @"Java",                           IDM_LANG_JAVA },
		{ @"JavaScript",                     IDM_LANG_JS },
		{ @"JSON",                           IDM_LANG_JSON },
		{ @"JSON5",                          IDM_LANG_JSON5 },
		{ @"JSP",                            IDM_LANG_JSP },
		{ @"KIXtart",                        IDM_LANG_KIX },
		{ @"LISP",                           IDM_LANG_LISP },
		{ @"LaTeX",                          IDM_LANG_LATEX },
		{ @"Lua",                            IDM_LANG_LUA },
		{ @"Makefile",                       IDM_LANG_MAKEFILE },
		{ @"Matlab",                         IDM_LANG_MATLAB },
		{ @"Microsoft Transact-SQL",         IDM_LANG_MSSQL },
		{ @"MMIXAL",                         IDM_LANG_MMIXAL },
		{ @"MS-DOS Style",                   IDM_LANG_ASCII },
		{ @"Nim",                            IDM_LANG_NIM },
		{ @"Nncrontab",                      IDM_LANG_NNCRONTAB },
		{ @"NSIS",                           IDM_LANG_NSIS },
		{ @"Objective-C",                    IDM_LANG_OBJC },
		{ @"OScript",                        IDM_LANG_OSCRIPT },
		{ @"Pascal",                         IDM_LANG_PASCAL },
		{ @"Perl",                           IDM_LANG_PERL },
		{ @"PHP",                            IDM_LANG_PHP },
		{ @"PostScript",                     IDM_LANG_PS },
		{ @"PowerShell",                     IDM_LANG_POWERSHELL },
		{ @"Properties",                     IDM_LANG_PROPS },
		{ @"Purebasic",                      IDM_LANG_PUREBASIC },
		{ @"Python",                         IDM_LANG_PYTHON },
		{ @"R",                              IDM_LANG_R },
		{ @"Raku",                           IDM_LANG_RAKU },
		{ @"REBOL",                          IDM_LANG_REBOL },
		{ @"Registry",                       IDM_LANG_REGISTRY },
		{ @"Resource file",                  IDM_LANG_RC },
		{ @"Ruby",                           IDM_LANG_RUBY },
		{ @"Rust",                           IDM_LANG_RUST },
		{ @"SAS",                            IDM_LANG_SAS },
		{ @"Shell",                          IDM_LANG_BASH },
		{ @"Scheme",                         IDM_LANG_SCHEME },
		{ @"Smalltalk",                      IDM_LANG_SMALLTALK },
		{ @"Spice",                          IDM_LANG_SPICE },
		{ @"SQL",                            IDM_LANG_SQL },
		{ @"Structured Text",                IDM_LANG_STTXT },
		{ @"Swift",                          IDM_LANG_SWIFT },
		{ @"S-Record",                       IDM_LANG_SREC },
		{ @"TCL",                            IDM_LANG_TCL },
		{ @"Tektronix extended HEX",         IDM_LANG_TEHEX },
		{ @"TeX",                            IDM_LANG_TEX },
		{ @"TOML",                           IDM_LANG_TOML },
		{ @"txt2tags",                       IDM_LANG_TXT2TAGS },
		{ @"TypeScript",                     IDM_LANG_TYPESCRIPT },
		{ @"Verilog",                        IDM_LANG_VERILOG },
		{ @"VHDL",                           IDM_LANG_VHDL },
		{ @"Visual Basic",                   IDM_LANG_VB },
		{ @"Visual Prolog",                  IDM_LANG_VISUALPROLOG },
		{ @"XML",                            IDM_LANG_XML },
		{ @"YAML",                           IDM_LANG_YAML },
	};

	[self _addItemTo:menu title:items[0].title cmdID:items[0].cmdID];
	[menu addItem:[NSMenuItem separatorItem]];
	for (const auto &it : items)
	{
		if (it.cmdID == IDM_LANG_TEXT)
			continue;   // already added, above the separator
		[self _addItemTo:menu title:it.title cmdID:it.cmdID];
	}

	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Define your language..." cmdID:IDM_LANG_USER_DLG];
	[self _addItemTo:menu title:@"Open User Defined Language folder..." cmdID:IDM_LANG_OPENUDLDIR];
	[self _addItemTo:menu title:@"Notepad++ User Defined Languages Collection"
	              cmdID:IDM_LANG_UDLCOLLECTION_PROJECT_SITE];
	[self _addItemTo:menu title:@"User-Defined" cmdID:IDM_LANG_USER];
	return menu;
}

// -[NSMenu itemWithTag:] is not used here because the search has to be
// depth-first over the compact menu's popups *and* report misses the way
// GetMenuString/DeleteMenu do on a command id that is not in the menu (the
// reference's excluded row for a language whose item was already removed).
- (nullable NSMenuItem *)_itemWithTag:(NSInteger)tag inMenu:(NSMenu *)menu
{
	for (NSMenuItem *item in menu.itemArray)
	{
		if (item.tag == tag)
			return item;
		if (item.submenu)
		{
			NSMenuItem *found = [self _itemWithTag:tag inMenu:item.submenu];
			if (found)
				return found;
		}
	}
	return nil;
}

// Notepad_plus.cpp:637-660 — the hidden-language pass. Windows reads each
// excluded language's menu string back off the menu (GetMenuString, which is
// where _excludedLangList[i]._langName and ._cmdID come from — the config
// reader leaves both empty), deletes the item, and then prunes the A–Z popups
// the deletions emptied. The port builds the menu from the same model, so the
// same three steps run over the built NSMenu; the two fields are filled here
// for the same reason the reference fills them (Preferences ▸ Language's
// "Disabled items" list reads _langName).
- (void)_applyExcludedLanguagesToLanguageMenu:(NSMenu *)langMenu compact:(BOOL)compact
{
	NppParameters &nppParam = NppParameters::getInstance();
	std::vector<LangMenuItem> &excluded = nppParam.getNppGUI()._excludedLangList;
	if (excluded.empty())
		return;

	for (LangMenuItem &lmi : excluded)
	{
		const NSInteger cmdID = nppLangTypeToCommandID(lmi._langType);
		lmi._cmdID = (int)cmdID;
		lmi._langName = L"";
		NSMenuItem *item = [self _itemWithTag:cmdID inMenu:langMenu];
		if (item)
		{
			lmi._langName = NppWFromNSString(item.title);
			[item.menu removeItem:item];   // DeleteMenu(cmdID, MF_BYCOMMAND)
		}
	}

	if (compact)
	{
		// "remove any submenus that became empty after exclusion" (:652-662),
		// walking backwards like the reference's loop.
		for (NSInteger i = (NSInteger)langMenu.numberOfItems - 1; i >= 0; --i)
		{
			NSMenu *sub = [langMenu itemAtIndex:i].submenu;
			if (sub && sub.numberOfItems == 0)
				[langMenu removeItemAtIndex:i];   // RemoveMenu + DestroyMenu
		}
	}
}

- (void)setLangMenuCompactAtLaunchSnapshot:(NSInteger)snapshot
{
	_langMenuCompactAtLaunch = snapshot;
}

// Notepad_plus.cpp:278-282 — the launch-time pick, latched (see the ivar).
- (BOOL)languageMenuIsCompactAtLaunch
{
	if (_langMenuCompactAtLaunch < 0)
	{
		_langMenuCompactAtLaunch =
			NppParameters::getInstance().getNppGUI()._isLangMenuCompact ? 1 : 0;
	}
	return _langMenuCompactAtLaunch != 0;
}

// Notepad_plus.rc:1266-1279 — the Settings popup (7 entries).
- (NSMenu *)_buildSettingsMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Settings"];

	[self _addItemTo:menu title:@"Preferences..."                   cmdID:IDM_SETTING_PREFERENCE];
	[self _addItemTo:menu title:@"Style Configurator..."            cmdID:IDM_LANGSTYLE_CONFIG_DLG];
	[self _addItemTo:menu title:@"Shortcut Mapper..."               cmdID:IDM_SETTING_SHORTCUT_MAPPER];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *import = [self _popupInMenu:menu title:@"Import"];
	[self _addItemTo:import title:@"Import plugin(s)..."            cmdID:IDM_SETTING_IMPORTPLUGIN];
	[self _addItemTo:import title:@"Import style theme(s)..."       cmdID:IDM_SETTING_IMPORTSTYLETHEMES];

	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Edit Popup ContextMenu"           cmdID:IDM_SETTING_EDITCONTEXTMENU];

	return menu;
}

// Notepad_plus.rc:1281-1307 — the Tools popup: 4 hash popups × 3 items.
- (NSMenu *)_buildToolsMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Tools"];

	struct { NSString *name; NSInteger generate; NSInteger fromFile; NSInteger intoClipboard; } const groups[] = {
		{ @"MD5",     IDM_TOOL_MD5_GENERATE,    IDM_TOOL_MD5_GENERATEFROMFILE,    IDM_TOOL_MD5_GENERATEINTOCLIPBOARD },
		{ @"SHA-1",   IDM_TOOL_SHA1_GENERATE,   IDM_TOOL_SHA1_GENERATEFROMFILE,   IDM_TOOL_SHA1_GENERATEINTOCLIPBOARD },
		{ @"SHA-256", IDM_TOOL_SHA256_GENERATE, IDM_TOOL_SHA256_GENERATEFROMFILE, IDM_TOOL_SHA256_GENERATEINTOCLIPBOARD },
		{ @"SHA-512", IDM_TOOL_SHA512_GENERATE, IDM_TOOL_SHA512_GENERATEFROMFILE, IDM_TOOL_SHA512_GENERATEINTOCLIPBOARD },
	};

	for (const auto &g : groups)
	{
		NSMenu *popup = [self _popupInMenu:menu title:g.name];
		[self _addItemTo:popup title:@"Generate..."                            cmdID:g.generate];
		[self _addItemTo:popup title:@"Generate from files..."                 cmdID:g.fromFile];
		[self _addItemTo:popup title:@"Generate from selection into clipboard" cmdID:g.intoClipboard];
	}

	return menu;
}

// Notepad_plus.rc:1309-1316 — the Macro popup (5 items).
- (NSMenu *)_buildMacroMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Macro"];
	menu.delegate = self;	// Phase 44 — the saved-macro region on every open

	[self _addItemTo:menu title:@"Start Recording"                  cmdID:IDM_MACRO_STARTRECORDINGMACRO];
	[self _addItemTo:menu title:@"Stop Recording"                   cmdID:IDM_MACRO_STOPRECORDINGMACRO];
	[self _addItemTo:menu title:@"Playback"                         cmdID:IDM_MACRO_PLAYBACKRECORDEDMACRO];
	[self _addItemTo:menu title:@"Save Current Recorded Macro..."   cmdID:IDM_MACRO_SAVECURRENTMACRO];
	[self _addItemTo:menu title:@"Run a Macro Multiple Times..."    cmdID:IDM_MACRO_RUNMULTIMACRODLG];

	return menu;
}

// Notepad_plus.rc:1318-1322 — the Run popup (3 entries).
- (NSMenu *)_buildRunMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Run"];
	menu.delegate = self;	// Phase 60 — the saved user-command region on every open

	[self _addItemTo:menu title:@"Run..."                           cmdID:IDM_EXECUTE];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Validate shortcuts.xml"           cmdID:IDM_EXECUTE_VALIDATE_SHORTCUTSXML];

	return menu;
}

// Notepad_plus.rc:1325-1327 — the Plugins popup. The rc content is the single
// "Open Plugins Folder..." row; PluginsManager::initMenu (Phase 64) inserts the
// plugin submenus at position 0, so on Windows the rc row ends up LAST, after
// every plugin and after the separator initMenu puts at 0 too. The port's menu
// bar rebuilds the popup on every open (its Tier-2 counterpart of the
// reference's persistent HMENU), so the same final order comes out of
// -rebuildPluginsMenuRegion: — which is why the rc row is not added here: the
// rebuild owns the whole popup, and it appends this row exactly where Windows
// leaves it.
- (NSMenu *)_buildPluginsMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Plugins"];

	// Notepad_plus.rc:1325-1327 — the popup's one static row. It is built in
	// (not only by the update pass) so the menu is never observed empty: the
	// reference's HMENU carries the row from the first moment, and anything that
	// reads the popup without opening it — the suites, the accessibility tree —
	// must see the same thing Windows shows.
	[self _addItemTo:menu title:@"Open Plugins Folder..." cmdID:IDM_SETTING_OPENPLUGINSDIR];

	menu.delegate = self;	// Phase 64 — the plugin region on every open
	return menu;
}

// Notepad_plus.rc:1330-1347 — the Window popup. "Recent Window" is the
// rc's GRAYED placeholder (IDM_WINDOW_MRU_FIRST); WindowsMenu::
// initPopupMenu (WindowsDlg.cpp:1339) replaces it with the document items
// before every open — here the menuNeedsUpdate: delegate.
- (NSMenu *)_buildWindowMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Window"];

	NSMenu *sortBy = [self _popupInMenu:menu title:@"Sort By"];
	[self _addItemTo:sortBy title:@"Name A to Z"                    cmdID:IDM_WINDOW_SORT_FN_ASC];
	[self _addItemTo:sortBy title:@"Name Z to A"                    cmdID:IDM_WINDOW_SORT_FN_DSC];
	[self _addItemTo:sortBy title:@"Path A to Z"                    cmdID:IDM_WINDOW_SORT_FP_ASC];
	[self _addItemTo:sortBy title:@"Path Z to A"                    cmdID:IDM_WINDOW_SORT_FP_DSC];
	[self _addItemTo:sortBy title:@"Type A to Z"                    cmdID:IDM_WINDOW_SORT_FT_ASC];
	[self _addItemTo:sortBy title:@"Type Z to A"                    cmdID:IDM_WINDOW_SORT_FT_DSC];
	[self _addItemTo:sortBy title:@"Content Length Ascending"       cmdID:IDM_WINDOW_SORT_FS_ASC];
	[self _addItemTo:sortBy title:@"Content Length Descending"      cmdID:IDM_WINDOW_SORT_FS_DSC];
	[self _addItemTo:sortBy title:@"Modified Time Ascending"        cmdID:IDM_WINDOW_SORT_FD_ASC];
	[self _addItemTo:sortBy title:@"Modified Time Descending"       cmdID:IDM_WINDOW_SORT_FD_DSC];

	[self _addItemTo:menu title:@"Windows..."                       cmdID:IDM_WINDOW_WINDOWS];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenuItem *mru = [self _addItemTo:menu title:@"Recent Window"  cmdID:IDM_WINDOW_MRU_FIRST];
	mru.enabled = NO;	// rc GRAYED until the first menuNeedsUpdate:

	menu.delegate = self;
	return menu;
}

// Notepad_plus.rc:1350-1364 — the "?" (Help) popup, 11 entries.
- (NSMenu *)_buildHelpMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"?"];

	[self _addItemTo:menu title:@"Command Line Arguments..."        cmdID:IDM_CMDLINEARGUMENTS];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Notepad++ Home"                   cmdID:IDM_HOMESWEETHOME];
	[self _addItemTo:menu title:@"Notepad++ Project Page"           cmdID:IDM_PROJECTPAGE];
	[self _addItemTo:menu title:@"Notepad++ Online User Manual"     cmdID:IDM_ONLINEDOCUMENT];
	[self _addItemTo:menu title:@"Notepad++ Community (Forum)"      cmdID:IDM_FORUM];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Update Textoryx"                  cmdID:IDM_UPDATE_NPP];
	[self _addItemTo:menu title:@"Set Updater Proxy..."             cmdID:IDM_CONFUPDATERPROXY];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Debug Info..."                    cmdID:IDM_DEBUGINFO];
	[self _addItemTo:menu title:@"About Textoryx"                   cmdID:IDM_ABOUT];

	// Notepad_plus.cpp:572-581 — the updater rows live in the rc but are
	// deleted at menu-init time when there is no helper (or the
	// disableNppAutoUpdate.xml marker forbids updating): the two commands
	// go by id, then the separator that preceded them goes by position —
	// after the two deletions the separators have collapsed so position 7
	// holds the one that followed them, and DeleteMenu(hHelpMenu, 7,
	// MF_BYPOSITION) drops it, leaving the 9-entry help menu of a
	// /noUpdater install. The port deletes the same three rows by position
	// (the two commands are at 7 and 8 of the full menu, and the separator
	// after them is then 7 again), the same net result; the reference's
	// DrawMenuBar refresh is AppKit's own job.
	{
		const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		if (!nppGui._doesExistUpdater || NppParameters::getInstance().isNppAutoUpdateDisabled())
		{
			[menu removeItemAtIndex:8];	// IDM_CONFUPDATERPROXY
			[menu removeItemAtIndex:7];	// IDM_UPDATE_NPP
			[menu removeItemAtIndex:7];	// the separator they left behind
		}
	}

	return menu;
}

// ---------------------------------------------------------------------------
// Notepad_plus.rc:487-644 — the Edit popup, item-for-item (structure,
// labels, submenu order, separators). Accel labels come from the winKeyDefs
// table through _addItemTo:. Windows-reserved accels are omitted from the
// table (⌘Q toggle-comment :185, ⌘H — none here; Ctrl+Ins/Shift+Ins have no
// Mac key) — the items still exist, just without the key glyph, documented
// in PLATFORM_MAPPING.
- (NSMenu *)_buildEditMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Edit"];

	// Windows shows no accel for Undo/Redo (winKeyDefs commented out at
	// :141-142 — Scintilla handles Ctrl+Z/Y itself); same here — ⌘Z/⇧⌘Z
	// reach Scintilla through the Cocoa responder chain instead.
	[self _addItemTo:menu title:@"Undo"                     cmdID:IDM_EDIT_UNDO];
	[self _addItemTo:menu title:@"Redo"                     cmdID:IDM_EDIT_REDO];
	[menu addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:menu title:@"Cut"                      cmdID:IDM_EDIT_CUT];
	[self _addItemTo:menu title:@"Copy"                     cmdID:IDM_EDIT_COPY];
	[self _addItemTo:menu title:@"Paste"                    cmdID:IDM_EDIT_PASTE];
	[self _addItemTo:menu title:@"Delete"                   cmdID:IDM_EDIT_DELETE];
	[self _addItemTo:menu title:@"Select All"               cmdID:IDM_EDIT_SELECTALL];
	[self _addItemTo:menu title:@"Begin/End Select"         cmdID:IDM_EDIT_BEGINENDSELECT];
	[self _addItemTo:menu title:@"Begin/End Select in Column Mode" cmdID:IDM_EDIT_BEGINENDSELECT_COLUMNMODE];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *insert = [self _popupInMenu:menu title:@"Insert"];
	[self _addItemTo:insert title:@"Date Time (short)"      cmdID:IDM_EDIT_INSERT_DATETIME_SHORT];
	[self _addItemTo:insert title:@"Date Time (long)"       cmdID:IDM_EDIT_INSERT_DATETIME_LONG];
	[self _addItemTo:insert title:@"Date Time (customized)" cmdID:IDM_EDIT_INSERT_DATETIME_CUSTOMIZED];

	NSMenu *copyClip = [self _popupInMenu:menu title:@"Copy to Clipboard"];
	[self _addItemTo:copyClip title:@"Copy Current Full File path" cmdID:IDM_EDIT_FULLPATHTOCLIP];
	[self _addItemTo:copyClip title:@"Copy Current Filename" cmdID:IDM_EDIT_FILENAMETOCLIP];
	[self _addItemTo:copyClip title:@"Copy Current Dir. Path" cmdID:IDM_EDIT_CURRENTDIRTOCLIP];
	[copyClip addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:copyClip title:@"Copy All Filenames"   cmdID:IDM_EDIT_COPY_ALL_NAMES];
	[self _addItemTo:copyClip title:@"Copy All File Paths"  cmdID:IDM_EDIT_COPY_ALL_PATHS];

	NSMenu *indent = [self _popupInMenu:menu title:@"Indent"];
	[self _addItemTo:indent title:@"Increase Line Indent"   cmdID:IDM_EDIT_INS_TAB];
	[self _addItemTo:indent title:@"Decrease Line Indent"   cmdID:IDM_EDIT_RMV_TAB];

	NSMenu *convertCase = [self _popupInMenu:menu title:@"Convert Case to"];
	[self _addItemTo:convertCase title:@"UPPERCASE"         cmdID:IDM_EDIT_UPPERCASE];
	[self _addItemTo:convertCase title:@"lowercase"         cmdID:IDM_EDIT_LOWERCASE];
	[self _addItemTo:convertCase title:@"Proper Case"       cmdID:IDM_EDIT_PROPERCASE_FORCE];
	[self _addItemTo:convertCase title:@"Proper Case (blend)" cmdID:IDM_EDIT_PROPERCASE_BLEND];
	[self _addItemTo:convertCase title:@"Sentence case"     cmdID:IDM_EDIT_SENTENCECASE_FORCE];
	[self _addItemTo:convertCase title:@"Sentence case (blend)" cmdID:IDM_EDIT_SENTENCECASE_BLEND];
	[self _addItemTo:convertCase title:@"iNVERT cASE"       cmdID:IDM_EDIT_INVERTCASE];
	[self _addItemTo:convertCase title:@"ranDOm CasE"       cmdID:IDM_EDIT_RANDOMCASE];

	NSMenu *lineOps = [self _popupInMenu:menu title:@"Line Operations"];
	[self _addItemTo:lineOps title:@"Duplicate Current Line" cmdID:IDM_EDIT_DUP_LINE];
	[self _addItemTo:lineOps title:@"Remove Duplicate Lines" cmdID:IDM_EDIT_REMOVE_ANY_DUP_LINES];
	[self _addItemTo:lineOps title:@"Remove Consecutive Duplicate Lines" cmdID:IDM_EDIT_REMOVE_CONSECUTIVE_DUP_LINES];
	[self _addItemTo:lineOps title:@"Split Lines"           cmdID:IDM_EDIT_SPLIT_LINES];
	[self _addItemTo:lineOps title:@"Join Lines"            cmdID:IDM_EDIT_JOIN_LINES];
	[self _addItemTo:lineOps title:@"Move Up Current Line"  cmdID:IDM_EDIT_LINE_UP];
	[self _addItemTo:lineOps title:@"Move Down Current Line" cmdID:IDM_EDIT_LINE_DOWN];
	[self _addItemTo:lineOps title:@"Remove Empty Lines"    cmdID:IDM_EDIT_REMOVEEMPTYLINES];
	[self _addItemTo:lineOps title:@"Remove Empty Lines (Containing Blank characters)" cmdID:IDM_EDIT_REMOVEEMPTYLINESWITHBLANK];
	[self _addItemTo:lineOps title:@"Insert Blank Line Above Current" cmdID:IDM_EDIT_BLANKLINEABOVECURRENT];
	[self _addItemTo:lineOps title:@"Insert Blank Line Below Current" cmdID:IDM_EDIT_BLANKLINEBELOWCURRENT];
	[self _addItemTo:lineOps title:@"Reverse Line Order"    cmdID:IDM_EDIT_SORTLINES_REVERSE_ORDER];
	[self _addItemTo:lineOps title:@"Randomize Line Order"  cmdID:IDM_EDIT_SORTLINES_RANDOMLY];
	[lineOps addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:lineOps title:@"Sort Lines Lexicographically Ascending" cmdID:IDM_EDIT_SORTLINES_LEXICOGRAPHIC_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines Lex. Ascending Ignoring Case" cmdID:IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines In Locale Order Ascending" cmdID:IDM_EDIT_SORTLINES_LOCALE_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Integers Ascending" cmdID:IDM_EDIT_SORTLINES_INTEGER_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Decimals (Comma) Ascending" cmdID:IDM_EDIT_SORTLINES_DECIMALCOMMA_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Decimals (Dot) Ascending" cmdID:IDM_EDIT_SORTLINES_DECIMALDOT_ASCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines By Length Ascending" cmdID:IDM_EDIT_SORTLINES_LENGTH_ASCENDING];
	[lineOps addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:lineOps title:@"Sort Lines Lexicographically Descending" cmdID:IDM_EDIT_SORTLINES_LEXICOGRAPHIC_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines Lex. Descending Ignoring Case" cmdID:IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines In Locale Order Descending" cmdID:IDM_EDIT_SORTLINES_LOCALE_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Integers Descending" cmdID:IDM_EDIT_SORTLINES_INTEGER_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Decimals (Comma) Descending" cmdID:IDM_EDIT_SORTLINES_DECIMALCOMMA_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines As Decimals (Dot) Descending" cmdID:IDM_EDIT_SORTLINES_DECIMALDOT_DESCENDING];
	[self _addItemTo:lineOps title:@"Sort Lines By Length Descending" cmdID:IDM_EDIT_SORTLINES_LENGTH_DESCENDING];

	NSMenu *comment = [self _popupInMenu:menu title:@"Comment/Uncomment"];
	[self _addItemTo:comment title:@"Toggle Single Line Comment" cmdID:IDM_EDIT_BLOCK_COMMENT];
	[self _addItemTo:comment title:@"Single Line Comment"   cmdID:IDM_EDIT_BLOCK_COMMENT_SET];
	[self _addItemTo:comment title:@"Single Line Uncomment" cmdID:IDM_EDIT_BLOCK_UNCOMMENT];
	[self _addItemTo:comment title:@"Block Comment"         cmdID:IDM_EDIT_STREAM_COMMENT];
	[self _addItemTo:comment title:@"Block Uncomment"       cmdID:IDM_EDIT_STREAM_UNCOMMENT];

	NSMenu *autocomplete = [self _popupInMenu:menu title:@"Auto-Completion"];
	[self _addItemTo:autocomplete title:@"Function Completion" cmdID:IDM_EDIT_AUTOCOMPLETE];
	[self _addItemTo:autocomplete title:@"Word Completion" cmdID:IDM_EDIT_AUTOCOMPLETE_CURRENTFILE];
	[self _addItemTo:autocomplete title:@"Function Parameters Hint" cmdID:IDM_EDIT_FUNCCALLTIP];
	[self _addItemTo:autocomplete title:@"Function Parameters Previous Hint" cmdID:IDM_EDIT_FUNCCALLTIP_PREVIOUS];
	[self _addItemTo:autocomplete title:@"Function Parameters Next Hint" cmdID:IDM_EDIT_FUNCCALLTIP_NEXT];
	[self _addItemTo:autocomplete title:@"Path Completion" cmdID:IDM_EDIT_AUTOCOMPLETE_PATH];

	NSMenu *eolConv = [self _popupInMenu:menu title:@"EOL Conversion"];
	[self _addItemTo:eolConv title:@"Windows (CR LF)"       cmdID:IDM_FORMAT_TODOS];
	[self _addItemTo:eolConv title:@"Unix (LF)"             cmdID:IDM_FORMAT_TOUNIX];
	[self _addItemTo:eolConv title:@"Macintosh (CR)"        cmdID:IDM_FORMAT_TOMAC];

	NSMenu *blankOps = [self _popupInMenu:menu title:@"Blank Operations"];
	[self _addItemTo:blankOps title:@"Trim Trailing Space"  cmdID:IDM_EDIT_TRIMTRAILING];
	[self _addItemTo:blankOps title:@"Trim Leading Space"   cmdID:IDM_EDIT_TRIMLINEHEAD];
	[self _addItemTo:blankOps title:@"Trim Leading and Trailing Space" cmdID:IDM_EDIT_TRIM_BOTH];
	[self _addItemTo:blankOps title:@"EOL to Space"         cmdID:IDM_EDIT_EOL2WS];
	[self _addItemTo:blankOps title:@"Trim both and EOL to Space" cmdID:IDM_EDIT_TRIMALL];
	[blankOps addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:blankOps title:@"TAB to Space"         cmdID:IDM_EDIT_TAB2SW];
	[self _addItemTo:blankOps title:@"Space to TAB (All)"   cmdID:IDM_EDIT_SW2TAB_ALL];
	[self _addItemTo:blankOps title:@"Space to TAB (Leading)" cmdID:IDM_EDIT_SW2TAB_LEADING];

	NSMenu *pasteSpecial = [self _popupInMenu:menu title:@"Paste Special"];
	[self _addItemTo:pasteSpecial title:@"Paste HTML Content" cmdID:IDM_EDIT_PASTE_AS_HTML];
	[self _addItemTo:pasteSpecial title:@"Paste RTF Content" cmdID:IDM_EDIT_PASTE_AS_RTF];
	[pasteSpecial addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:pasteSpecial title:@"Copy Binary Content" cmdID:IDM_EDIT_COPY_BINARY];
	[self _addItemTo:pasteSpecial title:@"Cut Binary Content" cmdID:IDM_EDIT_CUT_BINARY];
	[self _addItemTo:pasteSpecial title:@"Paste Binary Content" cmdID:IDM_EDIT_PASTE_BINARY];

	NSMenu *onSelection = [self _popupInMenu:menu title:@"On Selection"];
	[self _addItemTo:onSelection title:@"Open File" cmdID:IDM_EDIT_OPENSELECTEDFILETOEDIT];
	[self _addItemTo:onSelection title:@"Open Containing Folder in Explorer" cmdID:IDM_EDIT_OPENSELECTEDFILEFOLDERINEXPLORER];
	[onSelection addItem:[NSMenuItem separatorItem]];
	// rc "&Redact Selection █ (Shift: ●)" — mnemonic stripped, glyphs kept.
	[self _addItemTo:onSelection title:@"Redact Selection █ (Shift: ●)" cmdID:IDM_EDIT_REDACT_SELECTION];
	[onSelection addItem:[NSMenuItem separatorItem]];
	[self _addItemTo:onSelection title:@"Search on Internet" cmdID:IDM_EDIT_SEARCHONINTERNET];
	[self _addItemTo:onSelection title:@"Change Search Engine..." cmdID:IDM_EDIT_CHANGESEARCHENGINE];

	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *msAll = [self _popupInMenu:menu title:@"Multi-select All"];
	[self _addItemTo:msAll title:@"Ignore Case & Whole Word" cmdID:IDM_EDIT_MULTISELECTALL];
	[self _addItemTo:msAll title:@"Match Case Only" cmdID:IDM_EDIT_MULTISELECTALLMATCHCASE];
	[self _addItemTo:msAll title:@"Match Whole Word Only" cmdID:IDM_EDIT_MULTISELECTALLWHOLEWORD];
	[self _addItemTo:msAll title:@"Match Case & Whole Word" cmdID:IDM_EDIT_MULTISELECTALLMATCHCASEWHOLEWORD];

	NSMenu *msNext = [self _popupInMenu:menu title:@"Multi-select Next"];
	[self _addItemTo:msNext title:@"Ignore Case & Whole Word" cmdID:IDM_EDIT_MULTISELECTNEXT];
	[self _addItemTo:msNext title:@"Match Case Only" cmdID:IDM_EDIT_MULTISELECTNEXTMATCHCASE];
	[self _addItemTo:msNext title:@"Match Whole Word Only" cmdID:IDM_EDIT_MULTISELECTNEXTWHOLEWORD];
	[self _addItemTo:msNext title:@"Match Case & Whole Word" cmdID:IDM_EDIT_MULTISELECTNEXTMATCHCASEWHOLEWORD];

	[self _addItemTo:menu title:@"Undo the Latest Added Multi-Select" cmdID:IDM_EDIT_MULTISELECTUNDO];
	[self _addItemTo:menu title:@"Skip Current & Go to Next Multi-select" cmdID:IDM_EDIT_MULTISELECTSSKIP];
	[menu addItem:[NSMenuItem separatorItem]];

	[self _addItemTo:menu title:@"Column Mode..."           cmdID:IDM_EDIT_COLUMNMODETIP];
	[self _addItemTo:menu title:@"Column Editor..."         cmdID:IDM_EDIT_COLUMNMODE];
	[self _addItemTo:menu title:@"Character Panel"          cmdID:IDM_EDIT_CHAR_PANEL];
	[self _addItemTo:menu title:@"Clipboard History"        cmdID:IDM_EDIT_CLIPBOARDHISTORY_PANEL];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *readOnly = [self _popupInMenu:menu title:@"Read-Only in Textoryx"];
	[self _addItemTo:readOnly title:@"Read-Only on Current Document" cmdID:IDM_EDIT_TOGGLEREADONLY];
	[self _addItemTo:readOnly title:@"Read-Only for All Documents" cmdID:IDM_EDIT_SETREADONLYFORALLDOCS];
	[self _addItemTo:readOnly title:@"Clear Read-Only for All Documents" cmdID:IDM_EDIT_CLEARREADONLYFORALLDOCS];

	// rc "Read-Only Attribute in Windows" — the file R-bit; the label keeps
	// the Windows wording 1:1 (the command maps to the POSIX mode bit).
	[self _addItemTo:menu title:@"Read-Only Attribute in Windows" cmdID:IDM_EDIT_TOGGLESYSTEMREADONLY];

	return menu;
}

// Notepad_plus.rc:646-741 — the Search popup, item-for-item.
- (NSMenu *)_buildSearchMenu
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Search"];

	[self _addItemTo:menu title:@"Find..."                  cmdID:IDM_SEARCH_FIND];
	[self _addItemTo:menu title:@"Find in Files..."         cmdID:IDM_SEARCH_FINDINFILES];
	[self _addItemTo:menu title:@"Find Next"                cmdID:IDM_SEARCH_FINDNEXT];
	[self _addItemTo:menu title:@"Find Previous"            cmdID:IDM_SEARCH_FINDPREV];
	[self _addItemTo:menu title:@"Select and Find Next"     cmdID:IDM_SEARCH_SETANDFINDNEXT];
	[self _addItemTo:menu title:@"Select and Find Previous" cmdID:IDM_SEARCH_SETANDFINDPREV];
	[self _addItemTo:menu title:@"Find (Volatile) Next"     cmdID:IDM_SEARCH_VOLATILE_FINDNEXT];
	[self _addItemTo:menu title:@"Find (Volatile) Previous" cmdID:IDM_SEARCH_VOLATILE_FINDPREV];
	[self _addItemTo:menu title:@"Replace..."               cmdID:IDM_SEARCH_REPLACE];
	[self _addItemTo:menu title:@"Incremental Search"       cmdID:IDM_SEARCH_FINDINCREMENT];
	[self _addItemTo:menu title:@"Search Results Window"    cmdID:IDM_FOCUS_ON_FOUND_RESULTS];
	[self _addItemTo:menu title:@"Next Search Result"       cmdID:IDM_SEARCH_GOTONEXTFOUND];
	[self _addItemTo:menu title:@"Previous Search Result"   cmdID:IDM_SEARCH_GOTOPREVFOUND];
	[self _addItemTo:menu title:@"Go to..."                 cmdID:IDM_SEARCH_GOTOLINE];
	[self _addItemTo:menu title:@"Go to Matching Brace"     cmdID:IDM_SEARCH_GOTOMATCHINGBRACE];
	// The rc label is "Select All In-betw&een {} [] or ()": the `&` is the access
	// key, not a character of the label, so it lives in the mnemonic table
	// (NppMenuMnemonics.h: 43053 -> 18) and the displayed title must not carry it.
	// Found by qa/phase78: it was the one label of 581 where the marker had been
	// copied into the string instead of stripped from it, so the menu showed
	// "In-betw&een" where Windows shows "In-between" with the `e` underlined.
	[self _addItemTo:menu title:@"Select All In-between {} [] or ()" cmdID:IDM_SEARCH_SELECTMATCHINGBRACES];
	// rc "Mar&k..." — mnemonic "&" before the k: stripped → "Mark...".
	[self _addItemTo:menu title:@"Mark..."                  cmdID:IDM_SEARCH_MARK];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *changeHistory = [self _popupInMenu:menu title:@"Change History"];
	[self _addItemTo:changeHistory title:@"Go to Next Change" cmdID:IDM_SEARCH_CHANGED_NEXT];
	[self _addItemTo:changeHistory title:@"Go to Previous Change" cmdID:IDM_SEARCH_CHANGED_PREV];
	[self _addItemTo:changeHistory title:@"Clear Change History" cmdID:IDM_SEARCH_CLEAR_CHANGE_HISTORY];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *styleAll = [self _popupInMenu:menu title:@"Style All Occurrences of Token"];
	[self _addItemTo:styleAll title:@"Using 1st Style"      cmdID:IDM_SEARCH_MARKALLEXT1];
	[self _addItemTo:styleAll title:@"Using 2nd Style"      cmdID:IDM_SEARCH_MARKALLEXT2];
	[self _addItemTo:styleAll title:@"Using 3rd Style"      cmdID:IDM_SEARCH_MARKALLEXT3];
	[self _addItemTo:styleAll title:@"Using 4th Style"      cmdID:IDM_SEARCH_MARKALLEXT4];
	[self _addItemTo:styleAll title:@"Using 5th Style"      cmdID:IDM_SEARCH_MARKALLEXT5];

	NSMenu *styleOne = [self _popupInMenu:menu title:@"Style One Token"];
	[self _addItemTo:styleOne title:@"Using 1st Style"      cmdID:IDM_SEARCH_MARKONEEXT1];
	[self _addItemTo:styleOne title:@"Using 2nd Style"      cmdID:IDM_SEARCH_MARKONEEXT2];
	[self _addItemTo:styleOne title:@"Using 3rd Style"      cmdID:IDM_SEARCH_MARKONEEXT3];
	[self _addItemTo:styleOne title:@"Using 4th Style"      cmdID:IDM_SEARCH_MARKONEEXT4];
	[self _addItemTo:styleOne title:@"Using 5th Style"      cmdID:IDM_SEARCH_MARKONEEXT5];

	NSMenu *clearStyle = [self _popupInMenu:menu title:@"Clear Style"];
	[self _addItemTo:clearStyle title:@"Clear 1st Style"    cmdID:IDM_SEARCH_UNMARKALLEXT1];
	[self _addItemTo:clearStyle title:@"Clear 2nd Style"    cmdID:IDM_SEARCH_UNMARKALLEXT2];
	[self _addItemTo:clearStyle title:@"Clear 3rd Style"    cmdID:IDM_SEARCH_UNMARKALLEXT3];
	[self _addItemTo:clearStyle title:@"Clear 4th Style"    cmdID:IDM_SEARCH_UNMARKALLEXT4];
	[self _addItemTo:clearStyle title:@"Clear 5th Style"    cmdID:IDM_SEARCH_UNMARKALLEXT5];
	[self _addItemTo:clearStyle title:@"Clear all Styles"   cmdID:IDM_SEARCH_CLEARALLMARKS];

	NSMenu *jumpUp = [self _popupInMenu:menu title:@"Jump Up"];
	[self _addItemTo:jumpUp title:@"1st Style"              cmdID:IDM_SEARCH_GOPREVMARKER1];
	[self _addItemTo:jumpUp title:@"2nd Style"              cmdID:IDM_SEARCH_GOPREVMARKER2];
	[self _addItemTo:jumpUp title:@"3rd Style"              cmdID:IDM_SEARCH_GOPREVMARKER3];
	[self _addItemTo:jumpUp title:@"4th Style"              cmdID:IDM_SEARCH_GOPREVMARKER4];
	[self _addItemTo:jumpUp title:@"5th Style"              cmdID:IDM_SEARCH_GOPREVMARKER5];
	[self _addItemTo:jumpUp title:@"Find Mark Style"        cmdID:IDM_SEARCH_GOPREVMARKER_DEF];

	NSMenu *jumpDown = [self _popupInMenu:menu title:@"Jump Down"];
	[self _addItemTo:jumpDown title:@"1st Style"            cmdID:IDM_SEARCH_GONEXTMARKER1];
	[self _addItemTo:jumpDown title:@"2nd Style"            cmdID:IDM_SEARCH_GONEXTMARKER2];
	[self _addItemTo:jumpDown title:@"3rd Style"            cmdID:IDM_SEARCH_GONEXTMARKER3];
	[self _addItemTo:jumpDown title:@"4th Style"            cmdID:IDM_SEARCH_GONEXTMARKER4];
	[self _addItemTo:jumpDown title:@"5th Style"            cmdID:IDM_SEARCH_GONEXTMARKER5];
	[self _addItemTo:jumpDown title:@"Find Mark Style"      cmdID:IDM_SEARCH_GONEXTMARKER_DEF];

	NSMenu *copyStyled = [self _popupInMenu:menu title:@"Copy Styled Text"];
	[self _addItemTo:copyStyled title:@"1st Style"          cmdID:IDM_SEARCH_STYLE1TOCLIP];
	[self _addItemTo:copyStyled title:@"2nd Style"          cmdID:IDM_SEARCH_STYLE2TOCLIP];
	[self _addItemTo:copyStyled title:@"3rd Style"          cmdID:IDM_SEARCH_STYLE3TOCLIP];
	[self _addItemTo:copyStyled title:@"4th Style"          cmdID:IDM_SEARCH_STYLE4TOCLIP];
	[self _addItemTo:copyStyled title:@"5th Style"          cmdID:IDM_SEARCH_STYLE5TOCLIP];
	[self _addItemTo:copyStyled title:@"All Styles"         cmdID:IDM_SEARCH_ALLSTYLESTOCLIP];
	[self _addItemTo:copyStyled title:@"Find Mark Style"    cmdID:IDM_SEARCH_MARKEDTOCLIP];
	[menu addItem:[NSMenuItem separatorItem]];

	NSMenu *bookmark = [self _popupInMenu:menu title:@"Bookmark"];
	[self _populateBookmarkItems:bookmark];
	[menu addItem:[NSMenuItem separatorItem]];

	[self _addItemTo:menu title:@"Find characters in range..." cmdID:IDM_SEARCH_FINDCHARINRANGE];

	return menu;
}

// ---------------------------------------------------------------------------
// Enablement — Notepad_plus::dynamicCheckMenuAndTB (Notepad_plus.cpp:2771-
// 2829) + checkDocState/checkUndoState, through the AppKit validation hook
// (WM_INITMENUPOPUP runs dynamicCheckMenuAndTB before every popup on
// Windows; AppKit calls validateMenuItem: the same moment). Items the
// Windows function never touches stay enabled (the default here).
// ---------------------------------------------------------------------------
- (BOOL)validateMenuItem:(NSMenuItem *)item
{
	if (item.action != @selector(nppInvoke:))
		return YES;	// submenu parents etc.

	const NSInteger cmd = item.tag;

	// Phase 64 — a plugin command is always enabled. Windows never calls
	// EnableMenuItem for the ID_PLUGINS_CMD block (the enableCommand switch,
	// NppCommands.cpp:1832-4300, has no plugin case), and an allocated dynamic
	// id is not a menu row at all — both stay live whatever the editor state,
	// including with no buffer. The check state is a different store: the
	// reference's CheckMenuItem(_hPluginsMenu, …) writes the HMENU itself
	// (initMenu's _init2Check pass, plus NPPM_SETMENUITEMCHECK), which the
	// rebuild re-applies from -pluginMenuChecks (Tier-2, the port's menu is
	// rebuilt rather than kept).
	if (_pluginsManager && (cmd >= ID_PLUGINS_CMD && cmd < ID_PLUGINS_CMD_LIMIT))
	{
		item.state = [self isPluginCommandChecked:cmd]
			? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 70 — the tray popup's rows are always live. Windows runs no enablement
	// pass over it at all: WM_INITMENUPOPUP (NppBigSwitch.cpp:3990-3994) only calls
	// _windowsMenu.initPopupMenu, and enableCommand's switch has no IDM_SYSTRAYPOPUP_*
	// case, so all six rows are clickable in every editor state — including the one
	// that matters, the window hidden in the tray. AppKit's automatic validation would
	// grey them out with the `!curBuf` answer below, so the popup gets the same answer
	// the plugin block above gives. The test is the menu, not the ids, because the
	// popup's sixth row is IDM_SEARCH_FINDINFILES — the same id the Search menu carries,
	// and that one is subject to the normal rules.
	if (_pTrayIco != nil && item.menu == _pTrayIco.trayMenu)
		return YES;

	Buffer *curBuf = [_viewManager.editView getCurrentBuffer];
	if (!curBuf)
		return NO;

	// checkLangsMenu(-1) (Notepad_plus.cpp:2980, run from checkDocState :2799)
	// — doCheck over the Language popup: exactly the item whose id
	// langTypeToCommandID resolves to carries the check, every other item in
	// the IDM_LANG_* block is unchecked (the Settings "Style Configurator" id
	// IDM_LANG + 1 sits in the same block but can never match a language id,
	// so it stays unchecked like Windows leaves it). The user-language name
	// scan (IDM_LANG_USER..IDM_LANG_USER_LIMIT) joins with the UDL phase (39).
	if (cmd > IDM_LANG && cmd <= IDM_LANG_USER_LIMIT)
	{
		// checkLangsMenu(-1) + the UDL-name scan (Notepad_plus.cpp:2980-3008,
		// Phase 39): a (L_USER, name) buffer checks the dynamic menu item
		// whose title equals the name; no match falls back to the plain
		// "User-Defined" check (the reference's doCheck tail).
		NSInteger checkedId = nppLangTypeToCommandID(curBuf->getLangType());
		if (checkedId == IDM_LANG_USER && curBuf->isUserDefineLangExt())
		{
			const std::wstring udlName = curBuf->getUserDefineLangName();
			for (NSInteger i = IDM_LANG_USER + 1; i <= IDM_LANG_USER_LIMIT; ++i)
			{
				NSString *t = [self commandTooltip:i];
				if (t && NppWFromNSString(t) == udlName)
				{
					checkedId = i;
					break;
				}
			}
		}
		item.state = (cmd == checkedId)
			? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 39 — the User Define Language toggle carries the reference's
	// checkMenuItem store (checked while hidden, unchecked by the close
	// handler — NppCommands.cpp:2058 + NppBigSwitch.cpp:477-479, verbatim
	// quirk).
	if (cmd == IDM_LANG_USER_DLG)
	{
		item.state = _udDlgMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 41 — View > Function List carries the reference's checkMenuItem +
	// _toolBar.setCheck store (NppCommands.cpp:1280-1282/1294-1296/1300-1301);
	// the toolbar button reads the same answer through commandState:.
	if (cmd == IDM_VIEW_FUNC_LIST)
	{
		item.state = _funcListMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 46 — View > Document List carries the reference's checkMenuItem +
	// _toolBar.setCheck store (NppCommands.cpp:1136-1137/1152-1153/1159-1160);
	// the toolbar button reads the same answer through commandState:.
	if (cmd == IDM_VIEW_DOCLIST)
	{
		item.state = _docListMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 47 — View > Folder as Workspace carries the reference's checkMenuItem
	// + _toolBar.setCheck store (NppCommands.cpp:1222-1223/1233-1234/1241-1242);
	// the toolbar button reads the same answer through commandState:.
	if (cmd == IDM_VIEW_FILEBROWSER)
	{
		item.state = _fileBrowserMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 49 — Edit > Clipboard History carries the reference's checkMenuItem +
	// _toolBar.setCheck store (NppCommands.cpp:1119/1123); the toolbar reads the
	// same answer through commandState:.
	if (cmd == IDM_EDIT_CLIPBOARDHISTORY_PANEL)
	{
		item.state = _clipboardHistoryMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 50 — View > Document Map carries the reference's checkMenuItem +
	// _toolBar.setCheck store (NppCommands.cpp:1257-1258/1263-1264); the toolbar's
	// "docMap" button reads the same answer through commandState:.
	if (cmd == IDM_VIEW_DOC_MAP)
	{
		item.state = _docMapMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 50 — Edit > Character Panel carries ONLY the reference's
	// checkMenuItem store (NppCommands.cpp:1102/1107): the toolbar has no
	// Character Panel button, so there is no second half to keep in step.
	if (cmd == IDM_EDIT_CHAR_PANEL)
	{
		item.state = _ansiCharPanelMenuChecked ? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	// Phase 48 — the three View > Project Panel N items carry the reference's
	// checkMenuItem + _toolBar.setCheck store (NppCommands.cpp:1189-1191/
	// 1202-1204, launchProjectPanel :7914-7916); checkProjectMenuItem folds the
	// three answers into the View parent submenu's check (Notepad_plus.cpp:
	// 7832-7869), and the Find dialog's project checkmarks read the same state
	// through commandState: (FindReplaceDlg.cpp:4987).
	if (cmd >= IDM_VIEW_PROJECT_PANEL_1 && cmd <= IDM_VIEW_PROJECT_PANEL_3)
	{
		item.state = _projectPanelMenuChecked[cmd - IDM_VIEW_PROJECT_PANEL_1]
			? NSControlStateValueOn : NSControlStateValueOff;
		return YES;
	}

	switch (cmd)
	{
		case IDM_SEARCH_FINDNEXT:
		case IDM_SEARCH_FINDPREV:
			// Notepad_plus.cpp:704-705 — disabled at startup; FindReplaceDlg::
			// doDialog (FindReplaceDlg.cpp:5085-5086) enables them once the
			// Find dialog exists (Phase 25).
			return _findDialog.isCreated ? YES : NO;

		case IDM_SEARCH_CHANGED_PREV:
		case IDM_SEARCH_CHANGED_NEXT:
		case IDM_SEARCH_CLEAR_CHANGE_HISTORY:
			// NppBigSwitch.cpp:3664-3666 — the NPPM_INTERNAL_ENABLECHANGEHISTORY
			// handler's enableCommand trio, the only thing that ever touches
			// these three (Notepad_plus_Window.cpp:343 sends the message at
			// startup, the Preferences page on every toggle). The port's menu is
			// query-based, so the same two _svp flags answer it here.
			return (nppSharedSvp()._isChangeHistoryMarginEnabled
			        || nppSharedSvp()._isChangeHistoryIndicatorEnabled) ? YES : NO;

		case IDM_FILE_SAVE:
			return curBuf->isDirty();	// :2771

		case IDM_FILE_SAVEALL:
		{
			// :2753-2766 isSeveralDirty: current dirty, else scan the whole
			// buffer set — getNbDirtyBuffers (Buffer.cpp:881) is the same
			// scan; fileSaveAll's own gate (NppIO.cpp:1959-1962) sums the
			// per-view dirty counts (getNbDirtyBuffer, NppIO.cpp:1939).
			return MainFileManager.getNbDirtyBuffers() >= 1 ? YES : NO;
		}

		case IDM_FILE_DELETE:
			// :2790-2795 isFileExisting (the 1000 ms network timeout of the
			// Windows call is dropped — documented in NppFileStatus.h).
			// Phase 23: fileDelete only works on an existing file.
			return nppDoesFileExist(curBuf->getFullPathName()) ? YES : NO;

		case IDM_FILE_OPEN_CMD:
		case IDM_FILE_OPEN_POWERSHELL:
		case IDM_FILE_OPEN_FOLDER:
		case IDM_FILE_RELOAD:
		case IDM_FILE_CONTAININGFOLDERASWORKSPACE:
			// :2790-2795 isFileExisting (the 1000 ms network timeout of the
			// Windows call is dropped — documented in NppFileStatus.h)
			return nppDoesFileExist(curBuf->getFullPathName()) ? YES : NO;

		case IDM_FILE_OPEN_DEFAULT_VIEWER:
			// :2797 — registry-association check via NSWorkspace
			return (nppDoesFileExist(curBuf->getFullPathName()) &&
			        NppHasDefaultViewer(curBuf->getFullPathName())) ? YES : NO;

		case IDM_FILE_SAVEAS:
			// :2815-2816 — Rename split off below with Phase 23: the
			// reference enables Rename for every reachable buffer (an
			// existing file renames on disk, a deleted/renamed tab gets the
			// tab-only rename dialog — NppIO.cpp:2117-2118). isInaccessible
			// buffers are placeholders (Phase 24), never dirty here.
			return !curBuf->isInaccessible() ? YES : NO;

		case IDM_FILE_RENAME:
			return YES;

		// Phase 23: the Close All family has NO enablement anywhere in the
		// reference (checkDocState :2751-2830 and the tab context menu do
		// not touch IDM_FILE_CLOSEALL*) — always enabled, so no case here
		// and the default YES below applies. The batched handlers cope with
		// being invoked with a single document (fileCloseAll leaves "new 1").

		case IDM_VIEW_GOTO_ANOTHER_VIEW:
		case IDM_VIEW_CLONE_TO_ANOTHER_VIEW:
			return !curBuf->isInaccessible() ? YES : NO;	// :2828-2829

		case IDM_VIEW_ZOOM_SYNC:
		{
			// :2786 checkMenuItem(IDM_VIEW_ZOOM_SYNC, svp._zoomSync) +
			// checkSyncState :2860 enableCommand(..., canDoSync, MENU) — with
			// the sub view hidden the item is greyed (and the flag reset by
			// checkSyncState on the view-switch paths).
			const BOOL canDoSync = [_viewManager viewVisible:MAIN_VIEW] && [_viewManager viewVisible:SUB_VIEW];
			item.state = nppSharedSvp()._zoomSync ? NSControlStateValueOn : NSControlStateValueOff;
			return canDoSync ? YES : NO;
		}

		// ---- Edit menu (Phase 12) -----------------------------------------

		case IDM_EDIT_UNDO:
			return [_viewManager.editView canUndo] ? YES : NO;	// checkUndoState :2936

		case IDM_EDIT_REDO:
			return [_viewManager.editView canRedo] ? YES : NO;	// :2937

		case IDM_EDIT_CUT:
		case IDM_EDIT_COPY:
		{
			// checkClipboard (Notepad_plus.cpp:2712): both stay enabled when
			// svp._lineCopyCutWithoutSelection (factory default true — the
			// whole line is cut/copied without a selection).
			if (nppSharedSvp()._lineCopyCutWithoutSelection)
				return YES;
			return [_viewManager.editView hasSelection] ? YES : NO;
		}

		case IDM_EDIT_PASTE:
			// checkClipboard :2733 canPaste
			return [_viewManager.editView execute:SCI_CANPASTE] != 0 ? YES : NO;

		case IDM_EDIT_DELETE:
			// checkClipboard :2734 hasSelection
			return [_viewManager.editView hasSelection] ? YES : NO;

		case IDM_EDIT_UPPERCASE:
		case IDM_EDIT_LOWERCASE:
		case IDM_EDIT_PROPERCASE_FORCE:
		case IDM_EDIT_PROPERCASE_BLEND:
		case IDM_EDIT_SENTENCECASE_FORCE:
		case IDM_EDIT_SENTENCECASE_BLEND:
		case IDM_EDIT_INVERTCASE:
		case IDM_EDIT_RANDOMCASE:
			// checkClipboard :2735-2742 hasSelection (MENU only)
			return [_viewManager.editView hasSelection] ? YES : NO;

		case IDM_EDIT_REDACT_SELECTION:
		{
			// checkClipboard :2744 — !fileReadOnly && !userReadOnly &&
			// hasSelection
			bool canRedact = !curBuf->getFileReadOnly() && !curBuf->getUserReadOnly()
				&& [_viewManager.editView hasSelection];
			return canRedact ? YES : NO;
		}

		case IDM_EDIT_TOGGLEREADONLY:
		{
			// checkDocState :2768-2772 — enable + check
			bool doEnable = !(curBuf->isMonitoringOn() || curBuf->getFileReadOnly() ||
			                  nppAppDefaults()._isFullReadOnlySavingForbidden);
			item.state = curBuf->getUserReadOnly() ? NSControlStateValueOn : NSControlStateValueOff;
			return doEnable ? YES : NO;
		}

		case IDM_EDIT_SETREADONLYFORALLDOCS:
		case IDM_EDIT_CLEARREADONLYFORALLDOCS:
			// checkDocState :2773-2776
			return !(curBuf->isMonitoringOn() ||
			         nppAppDefaults()._isFullReadOnlySavingForbidden) ? YES : NO;

		case IDM_EDIT_TOGGLESYSTEMREADONLY:
		{
			// checkDocState :2817-2826 — untitled/inaccessible: unchecked +
			// disabled; otherwise checked with the file R-bit.
			if (curBuf->isInaccessible() || curBuf->isUntitled())
			{
				item.state = NSControlStateValueOff;
				return NO;
			}
			item.state = curBuf->getFileReadOnly() ? NSControlStateValueOn : NSControlStateValueOff;
			return YES;
		}

		case IDM_FORMAT_TODOS:
			// enableConvertMenuItems (Notepad_plus.cpp:6064)
			return curBuf->getEolFormat() != EolType::windows ? YES : NO;

		case IDM_FORMAT_TOUNIX:
			return curBuf->getEolFormat() != EolType::unix ? YES : NO;

		case IDM_FORMAT_TOMAC:
			return curBuf->getEolFormat() != EolType::macos ? YES : NO;

		case IDM_EDIT_BEGINENDSELECT:
		case IDM_EDIT_BEGINENDSELECT_COLUMNMODE:
		{
			// NppCommands.cpp:925-933 — the started item carries the check,
			// the twin is greyed while a Begin/End Select is in flight.
			const BOOL started = [_viewManager.editView beginEndSelectedIsStarted];
			const NSInteger kind = [_viewManager.editView beginSelectKind];
			const BOOL isThis = (cmd == IDM_EDIT_BEGINENDSELECT) ? (kind == 1) : (kind == 2);
			item.state = (started && isThis) ? NSControlStateValueOn : NSControlStateValueOff;
			if (!started)
				return YES;
			return isThis ? YES : NO;
		}

		// ---- View menu (Phase 13) ------------------------------------------

		case IDM_VIEW_TAB_SPACE:
			// staticCheckMenuAndTB (Notepad_plus.cpp:5369) — the live view
			// queries are the check sources; none of these items is ever
			// disabled.
			item.state = [_viewManager.editView isShownSpaceAndTab] ? NSControlStateValueOn : NSControlStateValueOff;
			return YES;

		case IDM_VIEW_EOL:
			item.state = [_viewManager.editView isShownEol] ? NSControlStateValueOn : NSControlStateValueOff;	// :5370
			return YES;

		case IDM_VIEW_NPC:
			item.state = [_viewManager.editView isShownNpc] ? NSControlStateValueOn : NSControlStateValueOff;	// :5371
			return YES;

		case IDM_VIEW_NPC_CCUNIEOL:
			item.state = [_viewManager.editView isShownCcUniEol] ? NSControlStateValueOn : NSControlStateValueOff;	// :5372
			return YES;

		case IDM_VIEW_ALL_CHARACTERS:
		{
			// :5366 + :5373 — all four sub-flags on.
			NppEditorView *ev = _viewManager.editView;
			const BOOL allShow = [ev isShownSpaceAndTab] && [ev isShownEol] &&
			                     [ev isShownNpc] && [ev isShownCcUniEol];
			item.state = allShow ? NSControlStateValueOn : NSControlStateValueOff;
			return YES;
		}

		case IDM_VIEW_INDENT_GUIDE:
			item.state = [_viewManager.editView isShownIndentGuide] ? NSControlStateValueOn : NSControlStateValueOff;	// :5378
			return YES;

		case IDM_VIEW_WRAP:
			item.state = [_viewManager.editView isWrap] ? NSControlStateValueOn : NSControlStateValueOff;	// :5383
			return YES;

		case IDM_VIEW_WRAP_SYMBOL:
			item.state = [_viewManager.editView isWrapSymbolVisible] ? NSControlStateValueOn : NSControlStateValueOff;	// :5385
			return YES;

		case IDM_VIEW_IN_FIREFOX:
		case IDM_VIEW_IN_CHROME:
		case IDM_VIEW_IN_IE:
		case IDM_VIEW_IN_EDGE:
			// checkDocState :2796-2799 — isFileExisting
			return nppDoesFileExist(curBuf->getFullPathName()) ? YES : NO;

		case IDM_VIEW_MONITORING:
		{
			// checkDocState :2807-2809 — untitled documents cannot be watched.
			item.state = curBuf->isMonitoringOn() ? NSControlStateValueOn : NSControlStateValueOff;
			return !curBuf->isUntitled() ? YES : NO;
		}

		case IDM_VIEW_GOTO_NEW_INSTANCE:
		case IDM_VIEW_LOAD_IN_NEW_INSTANCE:
			// checkDocState :2826-2827 — the second enableCommand pair is the
			// effective one (it supersedes :2771).
			return !(curBuf->isInaccessible() || curBuf->isDirty() || curBuf->isUntitled()) ? YES : NO;

		case IDM_VIEW_SYNSCROLLV:
		case IDM_VIEW_SYNSCROLLH:
		{
			// checkSyncState (Notepad_plus.cpp:2850) — enabled only while both
			// views are visible; the flags are reset on the view-switch paths
			// (checkSyncState), so an unchecked-while-hidden item is 1:1.
			const BOOL canDoSync = [_viewManager viewVisible:MAIN_VIEW] && [_viewManager viewVisible:SUB_VIEW];
			const BOOL on = (cmd == IDM_VIEW_SYNSCROLLV) ? [_viewManager isSynScrollV]
			                                             : [_viewManager isSynScrollH];
			item.state = (canDoSync && on) ? NSControlStateValueOn : NSControlStateValueOff;
			return canDoSync ? YES : NO;
		}

		// ---- Encoding menu (Phase 13) --------------------------------------

		case IDM_FORMAT_ANSI:
		case IDM_FORMAT_AS_UTF_8:
		case IDM_FORMAT_UTF_8:
		case IDM_FORMAT_UTF_16BE:
		case IDM_FORMAT_UTF_16LE:
		{
			// Notepad_plus.cpp:727-731 — under the UTF-8 system codepage (the
			// macOS state, nppIsCurrentSystemCodepageUTF8) ANSI is disabled
			// for the whole session.
			if (nppIsCurrentSystemCodepageUTF8() && cmd == IDM_FORMAT_ANSI)
			{
				item.state = NSControlStateValueOff;
				return NO;
			}

			// checkUnicodeMenuItems (Notepad_plus.cpp:5408) — the radio check.
			if (curBuf->getEncoding() == -1)
			{
				// um → id, the same switch as Windows. With ANSI grayed the
				// radio range starts at IDM_FORMAT_UTF_8, so a uni8Bit buffer
				// leaves every item unchecked (CheckMenuRadioItem ignores an
				// id outside [first,last]).
				int id = -1;
				switch (curBuf->getUnicodeMode())
				{
					case uniUTF8       : id = IDM_FORMAT_UTF_8; break;
					case uni16BE       : id = IDM_FORMAT_UTF_16BE; break;
					case uni16LE       : id = IDM_FORMAT_UTF_16LE; break;
					case uniUTF8_NoBOM : id = IDM_FORMAT_AS_UTF_8; break;
					case uni8Bit       : id = nppIsCurrentSystemCodepageUTF8() ? -1 : IDM_FORMAT_ANSI; break;
					default            : break;	// uni7Bit/uni16*_NoBOM/uniEnd: all unchecked
				}
				item.state = (id != -1 && cmd == id) ? NSControlStateValueOn : NSControlStateValueOff;
				return YES;
			}

			// encoding is used: the codepage item carries the check (doCheck
			// unchecks this group), and the group stays enabled.
			item.state = NSControlStateValueOff;
			return YES;
		}

		case IDM_FORMAT_CONV2_ANSI:
			// Notepad_plus.cpp:730 — the ANSI half of the "UTF-8 system" pair.
			return nppIsCurrentSystemCodepageUTF8() ? NO : YES;

		// Encoding ▸ Character sets (checkUnicodeMenuItems' "encoding is used"
		// branch, Notepad_plus.cpp:5443-5458): the item whose id is
		// IDM_FORMAT_ENCODE + getIndexFromEncoding(buf->getEncoding()) carries the
		// check, everything else in the Encoding menu is unchecked (doCheck(-1)/
		// doCheck(id) clears the group first, which is the 5 unicode items' case
		// above). The range ends at KOI8R_CYRILLIC — the block's last id, offset 48
		// (menuCmdID.h:477), one past KOI8U at 47.
		//
		// Nothing in the reference ever disables them: no enableCommand/checkDocState
		// branch touches the range, so a document can always be re-declared, and the
		// 3 table rows with no code page have no menu item at all rather than a
		// greyed one.
		case IDM_FORMAT_ENCODE ... IDM_FORMAT_KOI8R_CYRILLIC:
		{
			const int encoding = curBuf->getEncoding();
			if (encoding == -1)
			{
				// No code page in use: the unicode-mode items carry the check.
				item.state = NSControlStateValueOff;
				return YES;
			}
			const int index = EncodingMapper::getInstance().getIndexFromEncoding(encoding);
			item.state = (index != -1 && cmd == IDM_FORMAT_ENCODE + index)
				? NSControlStateValueOn : NSControlStateValueOff;
			return YES;
		}

		// ---- Tab colours -----------------------------------------------------

		case IDM_VIEW_TAB_COLOUR_NONE:
		case IDM_VIEW_TAB_COLOUR_1:
		case IDM_VIEW_TAB_COLOUR_2:
		case IDM_VIEW_TAB_COLOUR_3:
		case IDM_VIEW_TAB_COLOUR_4:
		case IDM_VIEW_TAB_COLOUR_5:
			// No enableCommand branch in dynamicCheckMenuAndTB — the items
			// are always enabled (NppCommands.cpp:1307 applies the colour to
			// the current tab; the swatch bitmaps arrive with the context
			// menu / dynamicCheckMenuAndTB:2943 equivalent).
			return YES;

		case IDM_PINTAB:
			// The tab context menu only (no rc entry) — enableItem(IDM_PINTAB,
			// _tabStatus & TAB_PINBUTTON) (NppNotification.cpp:1245).
			return (nppAppDefaults()._tabStatus & TAB_PINBUTTON) ? YES : NO;

		// ---- Macro menu (checkMacroState, Notepad_plus.cpp:2837-2848) -------

		case IDM_MACRO_STARTRECORDINGMACRO:
			// enableCommand(IDM_MACRO_STARTRECORDINGMACRO, !_recordingMacro)
			return [self macroRecorder].startRecordingEnabled() ? YES : NO;

		case IDM_MACRO_STOPRECORDINGMACRO:
			// enableCommand(IDM_MACRO_STOPRECORDINGMACRO, _recordingMacro)
			return [self macroRecorder].stopRecordingEnabled() ? YES : NO;

		case IDM_MACRO_PLAYBACKRECORDEDMACRO:
			// !_macro.empty() && !_recordingMacro
			return [self macroRecorder].playbackEnabled() ? YES : NO;

		case IDM_MACRO_SAVECURRENTMACRO:
			// !_macro.empty() && !_recordingMacro && !_recordingSaved
			return [self macroRecorder].saveCurrentEnabled() ? YES : NO;

		case IDM_MACRO_RUNMULTIMACRODLG:
			// (!_macro.empty() && !_recordingMacro) || !getMacroList().empty()
			// (both halves are live since Phase 44 — macroListEmpty() reads the
			// real saved-macro list)
			return [self macroRecorder].runMultiMacroEnabled() ? YES : NO;

		default:
			return YES;
	}
}


// ===========================================================================
// Phase 22 — File Status Auto-Detection + tail-follow monitoring.
// (Public API declared in the NppCommandDispatcher(FileStatus) header
// category; implemented in the main block because the monitor table is an
// ivar.)
// ===========================================================================

// Notepad_plus::createMonitoringThread (Notepad_plus.cpp:9240) — Tier-4
// replacement: instead of CreateThread(monitorFileOnChange) with
// CReadDirectoryChanges + CReadFileChanges + a manual-reset event, one
// NppFileMonitor (FSEvents stream + 250 ms poll on a serial queue). The two
// PostMessage tails map to the callbacks:
//   NPPM_INTERNAL_RELOADSCROLLTOEND (NppBigSwitch.cpp:2505) -> buf->reload()
//   NPPM_INTERNAL_STOPMONITORING    (:2512)                 -> stop + UI update
- (void)createMonitoringForBuffer:(Buffer *)pBuf
{
	if (_monitors.find(pBuf) != _monitors.end())
		return;	// one watcher per buffer (Windows: one thread per start)

	NppFileMonitor *mon = [[NppFileMonitor alloc]
		initWithBuffer:pBuf
		      onReload:^(Buffer *buf) { buf->reload(); }
		        onStop:^(Buffer *buf) { [self monitoringStartOrStopAndUpdateUI:buf starting:NO]; }];
	_monitors[pBuf] = mon;
	[mon start];
}

- (NSInteger)monitoringWatchCount
{
	return static_cast<NSInteger>(_monitors.size());
}

// NppBigSwitch.cpp:2493 (the WM_ACTIVATEAPP :2488 post is the
// NSApplicationDidBecomeActiveNotification observer in AppDelegate).
- (void)checkDocStatus
{
	const int fad = nppAppDefaults()._fileAutoDetection;
	if (fad != cdDisabled)
	{
		const bool bCheckOnlyCurrentBuffer = (fad & cdEnabled4CurrentFile) ? true : false;
		[self checkModifiedDocument:bCheckOnlyCurrentBuffer];
		return;
	}
}

// Notepad_plus::checkModifiedDocument (Notepad_plus.cpp:4800) — "this will
// trigger buffer updates. If the status changes, Notepad++ will be informed
// and can do its magic".
- (void)checkModifiedDocument:(bool)bCheckOnlyCurrentBuffer
{
	MainFileManager.checkFilesystemChanges(bCheckOnlyCurrentBuffer);
}

// MB_OK boxes of the monitoring flow (DocTooDirtyToMonitor /
// DocNoExistToMonitor, NppCommands.cpp:2926/2943) routed through the
// Phase-22 test seam when installed.
- (void)monitoringConfirmBox:(NSString *)text title:(NSString *)title
{
	if (_fileStatusConfirmHandler)
	{
		_fileStatusConfirmHandler(text, title);
		return;
	}
	[self messageBoxOk:text title:title];
}

// Notepad_plus::monitoringStartOrStopAndUpdateUI (Notepad_plus.cpp:9225).
// checkMenuItem + _toolBar.setCheck ride the port's state model: both read
// isMonitoringOn through validateMenuItem:/commandState:, and the refresh
// notification below is the post-command pass Windows runs after WM_COMMAND.
- (void)monitoringStartOrStopAndUpdateUI:(Buffer *)pBuf starting:(BOOL)isStarting
{
	if (!pBuf)
		return;

	if (isStarting)
		pBuf->startMonitoring();
	else
	{
		pBuf->stopMonitoring();

		// The Windows thread exits when stopMonitoring() sets the buffer's
		// event (monitorFileOnChange tail, NppIO.cpp:153-156): stop the
		// stream/timer and drop the watcher.
		auto it = _monitors.find(pBuf);
		if (it != _monitors.end())
		{
			[it->second stop];
			_monitors.erase(it);
		}
	}

	pBuf->setUserReadOnly(isStarting ? true : false);

	[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
	                                                  object:self
	                                                userInfo:@{ @"cmdID" : @(IDM_VIEW_MONITORING) }];
}

// Notepad_plus::prepareBufferChangedDialog (Notepad_plus.cpp:6789) — show the
// window if minimized, then switch to the changed file before the box opens.
- (void)prepareBufferChangedDialog:(Buffer *)buffer
{
	if (_window.miniaturized)
		[_window deminiaturize:nil];	// IsIconic + SW_RESTORE

	// switch to the file that changed
	NppDocTabModel *tab = _viewManager.docTab;
	int index = tab ? tab->getIndexByBuffer(buffer->getID()) : -1;
	int iView = [_viewManager currentView];
	if (index == -1)
		iView = [_viewManager otherView];
	[_viewManager activateBuffer:buffer->getID() whichOne:iView];

	// The WM_LBUTTONDOWN/UP + SCI_SETSEL dance (a Win32 lost-mouse/flicker
	// guard around the modal box) — Tier-4 dropped: AppKit keeps the editor
	// responder across a modal panel (documented).
}

// Notepad_plus::doReloadOrNot (Notepad_plus.cpp:2652) — verbatim texts.
// MB_YESNO | MB_DEFBUTTON2 | MB_APPLMODAL | MB_ICONEXCLAMATION when dirty /
// MB_YESNO | MB_APPLMODAL | MB_ICONQUESTION when clean. Returns IDYES/IDNO.
- (NSInteger)doReloadOrNot:(const wchar_t *)fn dirty:(BOOL)dirty
{
	NSString *text = dirty
		? [NSString stringWithFormat:@"\"%@\"\n\nThis file has been modified by another program.\nDo you want to reload it and lose the changes made in Textoryx?",
		   NppNSStringFromW(std::wstring(fn))]
		: [NSString stringWithFormat:@"\"%@\"\n\nThis file has been modified by another program.\nDo you want to reload it?",
		   NppNSStringFromW(std::wstring(fn))];

	if (_fileStatusConfirmHandler)
		return _fileStatusConfirmHandler(text, @"Reload");

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Reload";		// MB_DEFBUTTON2 / icons per branch
	[alert addButtonWithTitle:@"Yes"];
	[alert addButtonWithTitle:@"No"];
	[alert setInformativeText:text];
	if (dirty)
	{
		alert.alertStyle = NSAlertStyleWarning;		// MB_ICONEXCLAMATION
		// MB_DEFBUTTON2 — "No" is the default: move the Return key to it.
		alert.buttons[0].keyEquivalent = @"";
		alert.buttons[1].keyEquivalent = @"\r";
	}
	return [alert runModal] == NSAlertFirstButtonReturn ? 6 /*IDYES*/ : 7 /*IDNO*/;
}

// Notepad_plus::doCloseOrNot (Notepad_plus.cpp:2672) — verbatim.
// MB_YESNO | MB_ICONQUESTION | MB_APPLMODAL. Returns IDYES/IDNO.
- (NSInteger)doCloseOrNot:(const wchar_t *)fn
{
	NSString *text = [NSString stringWithFormat:@"The file \"%@\" doesn't exist anymore.\nKeep this file in editor?",
	                  NppNSStringFromW(std::wstring(fn))];

	if (_fileStatusConfirmHandler)
		return _fileStatusConfirmHandler(text, @"Keep non existing file");

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Keep non existing file";
	[alert addButtonWithTitle:@"Yes"];
	[alert addButtonWithTitle:@"No"];
	[alert setInformativeText:text];
	return [alert runModal] == NSAlertFirstButtonReturn ? 6 /*IDYES*/ : 7 /*IDNO*/;
}

// Notepad_plus::notifyBufferChanged's BufferChangeStatus switch
// (Notepad_plus.cpp:6823-6940) — "Only event that applies to non-active
// Buffers": runs for any buffer, before the active-view guard.
- (void)handleBufferFileStatus:(Buffer *)buffer mainActive:(BOOL)mainActive subActive:(BOOL)subActive
{
	const int fileAutoDetection = nppAppDefaults()._fileAutoDetection;

	switch (buffer->getStatus())
	{
		case DOC_UNNAMED:		// nothing todo
		case DOC_REGULAR:		// nothing todo
		case DOC_INACCESSIBLE:	// nothing todo
			break;

		case DOC_MODIFIED:	// ask for reloading
		{
			// Incremental find re-init (_incrementFindDlg) — Phase 25.

			// Since it is being monitored DOC_NEEDRELOAD is going to handle the change.
			if (buffer->isMonitoringOn())
				break;

			bool autoUpdate = (fileAutoDetection & cdAutoUpdate) ? true : false;
			if (!autoUpdate || buffer->isDirty())
			{
				[self prepareBufferChangedDialog:buffer];

				// Then we ask user to update
				if ([self doReloadOrNot:buffer->getFullPathName() dirty:buffer->isDirty()] == 6 /*IDYES*/)
				{
					buffer->setInaccessibility(false);	// it's accessible in any way
				}
				else
				{
					// Since the file content has changed but the user doesn't want to
					// reload it, set state to dirty — the buffer is no longer
					// synchronized with the file on disk.
					buffer->setDirty(true);
					buffer->setUnsync(true);
					break;	// abort
				}
			}
			// Set _isLoadedDirty false so when the document clean state is reached
			// the icon will be set to blue; the buffer is synchronized again.
			buffer->setLoadedDirty(false);
			buffer->setUnsync(false);

			[self doReload:buffer->getID() alert:NO];
			if (mainActive || subActive)
				[_viewManager performPostReload:(mainActive ? MAIN_VIEW : SUB_VIEW)];

			break;
		}

		case DOC_NEEDRELOAD:	// by the tail-follow monitor (NppFileMonitor)
		{
			// Incremental find re-init — Phase 25.

			[self doReload:buffer->getID() alert:NO];

			// not only test main view
			if (buffer == [_viewManager.mainEditor getCurrentBuffer])
			{
				[_viewManager.mainEditor setPositionRestoreNeeded:NO];
				[_viewManager.mainEditor execute:SCI_DOCUMENTEND];
			}
			// but also test sub-view, because the buffer could be cloned
			if (buffer == [_viewManager.subEditor getCurrentBuffer])
			{
				[_viewManager.subEditor setPositionRestoreNeeded:NO];
				[_viewManager.subEditor execute:SCI_DOCUMENTEND];
			}

			break;
		}

		case DOC_DELETED:	// ask for keep
		{
			[self prepareBufferChangedDialog:buffer];

			// NppIO.cpp:2837-2842 — the file vanished from disk and the user was
			// asked: NPPN_FILEDELETED with the buffer, before the keep/close box.
			NppPluginsNotify(NPPN_FILEDELETED, reinterpret_cast<uintptr_t>(buffer->getID()));

			// The placeholder branch (isInaccessible && isPlaceHolderEnabled —
			// session-absent files, NppIO.cpp:2838-2847) is Phase 24; factory
			// placeholder mode is off, so the keep/close box is live.
			bool doCloseDoc = [self doCloseOrNot:buffer->getFullPathName()] == 7 /*IDNO*/;
			if (doCloseDoc)
			{
				// close in both views, doing current view last since that has
				// to remain opened (snapshot mode: Phase 24, factory off)
				[_viewManager doClose:buffer->getID() whichOne:[_viewManager otherView]];
				[_viewManager doClose:buffer->getID() whichOne:[_viewManager currentView]];
				return;
			}
			else
			{
				// buffer in Notepad++ is not synchronized anymore with the file on disk
				buffer->setUnsync(true);
			}

			break;
		}
	}
}

// ---------------------------------------------------------------------------
// Phase 23 — the batched file operations (NppIO.cpp:1204-1767/1907-2000/
// 2097/2346 + Notepad_plus.cpp:2587-2700). Windows → Cocoa mapping for the
// four custom boxes (docs/PLATFORM_MAPPING.md):
//   * DoSaveOrNotBox (IDD_DOSAVEORNOTBOX, 5 buttons) -> NSAlert with five
//     buttons; NSAlert lays them out right-to-left in add order, the
//     reference DEFPUSHBUTTON "Yes" is the NSAlert default button.
//   * DoSaveAllBox (IDD_DOSAVEALLBOX, Yes/Always yes/No) -> NSAlert; the
//     window-close/Esc path (reference IDCANCEL -> "not confirmed") maps to
//     the escape-bound "No" — same outcome.
//   * doDeleteOrNot / doSaveOrNot single (MessageBox) -> NSAlert (the
//     established Tier-1 mapping, see doSaveOrNot: above).
//   * StringDlg (Rename Current Tab) -> NppStringInputPanel (its own file).
// Button-return convention for the new code (and the fileOpsConfirmHandler
// seam): NSAlert constants, mapped IDYES=First, IDNO=Second, IDCANCEL=Third,
// IDRETRY("Yes to all"/"Always yes")=Fourth for the 5-button box / Second
// for the 3-button Save All box (add order), IDIGNORE("No to all")=Fifth.
// The reference's isSnapshotMode parameters are factory-off (session
// snapshot is Phase 24, config.xml Phase 43), so the NoBackupDoSaveFile
// branches of fileCloseAll stay dormant; the plugin notifications
// (NPPN_FILEBEFORE*/FILERENAME*/FILEDELETE*) are wired (Phase 64).
// ---------------------------------------------------------------------------

// NppIO.cpp:64 — characters the Rename-Current-Tab field must never accept
// (StringDlg's CustomEditProc filter).
static const std::wstring filenameReservedChars = L"<>:\"/\\|\?*\t";

// AppKit names only the first three NSAlert button returns (1000..1002);
// the 4th/5th buttons of the five-button DoSaveOrNotBox ("Yes to all" /
// "No to all") return the next values of the same sequence.
enum : NSInteger { NSAlertFourthButtonReturn = 1003, NSAlertFifthButtonReturn = 1004 };

// NppIO.cpp:1939 getNbDirtyBuffer(view) — dirty count of one view's tab.
static size_t nppNbDirtyInView(NppDocTabModel *tab)
{
	size_t count = 0;
	for (size_t i = 0; i < tab->nbItem(); ++i)
	{
		if (MainFileManager.getBufferByID(tab->getBufferByIndex(i))->isDirty())
			++count;
	}
	return count;
}

#pragma mark - FileOps (Phase 23)

// MB_OK boxes of the batched file ops (the two "Rename failed" boxes and
// "Delete File failed") — routed through the fileOps seam when installed
// (same pattern as the Phase-22 monitoringConfirmBox).
- (void)fileOpsConfirmBox:(NSString *)text title:(NSString *)title
{
	if (_fileOpsConfirmHandler)
	{
		_fileOpsConfirmHandler(text, title);
		return;
	}
	[self messageBoxOk:text title:title];
}

// Notepad_plus::doSaveOrNot (Notepad_plus.cpp:2587) — both branches. The
// single-file branch is the Phase-19 method above (plain 3-button box, the
// reference grays nothing because it shows a plain MessageBox instead).
- (NSInteger)doSaveOrNot:(const wchar_t *)fn isMulti:(BOOL)isMulti
{
	if (!isMulti)
		return [self doSaveOrNot:fn];

	// Multi: DoSaveOrNotBox — same "Save file "X" ?" text (its changeLang
	// default), five buttons; IDRETRY/IDIGNORE enabled (isMulti).
	NSString *msg = [NSString stringWithFormat:@"Save file \"%@\" ?", NppNSStringFromW(std::wstring(fn))];
	if (_fileOpsConfirmHandler)
		return _fileOpsConfirmHandler(msg, @"Save");

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = msg;
	[alert addButtonWithTitle:@"Yes"];			// IDYES
	[alert addButtonWithTitle:@"No"];			// IDNO
	[alert addButtonWithTitle:@"Cancel"];		// IDCANCEL
	[alert addButtonWithTitle:@"Yes to all"];	// IDRETRY
	[alert addButtonWithTitle:@"No to all"];	// IDIGNORE
	alert.alertStyle = NSAlertStyleWarning;
	return [alert runModal];
}

// Notepad_plus::doSaveAll (Notepad_plus.cpp:2633) — the DoSaveAllBox.
// Button order verbatim (Yes / Always yes / No); "Always yes" is the
// IDRETRY role (fileSaveAllConfirm clears _saveAllConfirm on it).
- (NSInteger)doSaveAll
{
	NSString *msg = @"Are you sure you want to save all modified documents?\n\n"
	                @"Choose \"Always Yes\" if you don't want to see this dialog again.\n"
	                @"You can re-activate this dialog in Preferences later.";
	if (_fileOpsConfirmHandler)
		return _fileOpsConfirmHandler(msg, @"Save");

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = msg;
	[alert addButtonWithTitle:@"Yes"];			// IDYES
	[alert addButtonWithTitle:@"Always yes"];	// IDRETRY
	[alert addButtonWithTitle:@"No"];			// IDNO (also the Esc/close path)
	alert.alertStyle = NSAlertStyleWarning;
	return [alert runModal];
}

// Notepad_plus::fileSaveAllConfirm (NppIO.cpp:1907).
- (BOOL)fileSaveAllConfirm
{
	bool confirmed = false;

	if (nppAppDefaults()._saveAllConfirm)
	{
		NSInteger answer = [self doSaveAll];

		if (answer == NSAlertFirstButtonReturn)	// IDYES
			confirmed = true;

		if (answer == NSAlertSecondButtonReturn)	// IDRETRY — "Always yes"
		{
			nppAppDefaults()._saveAllConfirm = false;
			// The reference also unchecks the Preferences ▸ MISC
			// "Enable save all confirm dialog" checkbox
			// (IDC_CHECK_SAVEALLCONFIRM) — the Preferences dialog is
			// Phase 43; the in-memory flag is what gates the box.
			confirmed = true;
		}
	}
	else
	{
		confirmed = true;
	}

	return confirmed ? YES : NO;
}

// Notepad_plus::fileSaveAll (NppIO.cpp:1958).
- (BOOL)fileSaveAll
{
	size_t nbDirty = nppNbDirtyInView([_viewManager docTabForView:MAIN_VIEW])
	               + nppNbDirtyInView([_viewManager docTabForView:SUB_VIEW]);

	if (!nbDirty)
		return NO;

	Buffer *curBuf = [_viewManager.editView getCurrentBuffer];
	if (nbDirty == 1 && curBuf->isDirty())
	{
		[self fileSave:curBuf->getID()];
	}
	else if ([self fileSaveAllConfirm])
	{
		// Save every document of every visible view — fileSave skips the
		// clean ones; an untitled dirty buffer gets its Save-As panel,
		// cancelling it just skips that buffer (the reference ignores the
		// fileSave result here).
		if ([_viewManager viewVisible:MAIN_VIEW])
		{
			NppDocTabModel *tab = [_viewManager docTabForView:MAIN_VIEW];
			for (size_t i = 0; i < tab->nbItem(); ++i)
				[self fileSave:tab->getBufferByIndex(i)];
		}

		if ([_viewManager viewVisible:SUB_VIEW])
		{
			NppDocTabModel *tab = [_viewManager docTabForView:SUB_VIEW];
			for (size_t i = 0; i < tab->nbItem(); ++i)
				[self fileSave:tab->getBufferByIndex(i)];
		}

		// checkDocState() (NppIO.cpp:1987) — the post-command refresh is the
		// port's notification pulse; the command wrapper posts it too, this
		// covers direct calls.
		[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
		                                                  object:self
	                                                userInfo:@{ @"cmdID" : @(IDM_FILE_SAVEALL) }];
	}
	return YES;
}

// Notepad_plus::fileCloseAll (NppIO.cpp:1204). The command Close All passes
// fileCloseAll(isSnapshotMode, false) (NppCommands.cpp:410) — doDeleteBackup
// is the snapshot flag there; the quit path passes
// fileCloseAll(false, isSnapshotMode) — the arguments swap on purpose: in
// snapshot mode the quit close must not delete backups (they are the crash
// recovery), but dirty buffers whose backup vanished get the
// NoBackupDoSaveFile box instead of the plain save prompt.
- (BOOL)fileCloseAllDeletingBackup:(BOOL)doDeleteBackup
{
	return [self fileCloseAllDeletingBackup:doDeleteBackup isSnapshotMode:NO];
}

- (BOOL)fileCloseAllDeletingBackup:(BOOL)doDeleteBackup isSnapshotMode:(BOOL)isSnapshotMode
{
	bool noSaveToAll = false;
	bool saveToAll = false;

	// first check if we need to save any file — main view, then the sub
	// view's buffers not already seen (the reference's uniqueBuffers set).
	std::unordered_set<BufferID> uniqueBuffers;
	NppDocTabModel *mainTab = [_viewManager docTabForView:MAIN_VIEW];

	for (size_t i = 0; i < mainTab->nbItem() && !noSaveToAll; ++i)
	{
		BufferID id = mainTab->getBufferByIndex(i);
		Buffer *buf = MainFileManager.getBufferByID(id);
		uniqueBuffers.insert(id);

		if (buf->isUntitled() && buf->docLength() == 0)
		{
			// Do nothing
		}
		else if (buf->isDirty())
		{
			if (isSnapshotMode)
			{
				// NppIO.cpp:1230-1258 — snapshot mode: no save prompt for
				// healthy backups (the snapshot already holds the data);
				// only warn when the backup file was deleted from outside.
				if (buf->getBackupFileName().empty() ||
				    !nppDoesFileExist(buf->getBackupFileName().c_str()))
				{
					// warning user and save it if user want it. (reference comment)
					[_viewManager activateBuffer:id whichOne:MAIN_VIEW];
					if (![_viewManager activateBuffer:id whichOne:SUB_VIEW])
						[_viewManager switchEditViewTo:MAIN_VIEW];

					// NoBackupDoSaveFile (verbatim; \r line breaks kept):
					NSString *msg = [NSString stringWithFormat:@"Your backup file cannot be found (deleted from outside).\rSave it otherwise your data will be lost\rDo you want to save file \"%@\" ?",
					                 NppNSStringFromW(buf->getFullPathName())];
					NSInteger res = 0;
					if (_fileOpsConfirmHandler)
						res = _fileOpsConfirmHandler(msg, @"Save");	// suite seam (nil in normal use)
					else
					{
						NSAlert *alert = [[NSAlert alloc] init];
						alert.messageText = msg;
						[alert addButtonWithTitle:@"Yes"];		// IDYES
						[alert addButtonWithTitle:@"No"];		// IDNO — keep going, data loss accepted
						[alert addButtonWithTitle:@"Cancel"];	// IDCANCEL — abort the whole procedure
						alert.alertStyle = NSAlertStyleWarning;
						res = [alert runModal];
					}

					if (res == NSAlertFirstButtonReturn)
					{
						if (![self fileSave:id])
							return NO;						// abort entire procedure
					}
					else if (res == NSAlertThirdButtonReturn)
						return NO;
				}
			}
			else
			{
				[_viewManager activateBuffer:id whichOne:MAIN_VIEW];
				if (![_viewManager activateBuffer:id whichOne:SUB_VIEW])
					[_viewManager switchEditViewTo:MAIN_VIEW];

				NSInteger res = saveToAll
					? NSAlertFirstButtonReturn
					: [self doSaveOrNot:buf->getFullPathName() isMulti:(MainFileManager.getNbDirtyBuffers() > 1)];

				if (res == NSAlertFirstButtonReturn)		// IDYES
				{
					if (![self fileSave:id])
						return NO;							// abort entire procedure
				}
				else if (res == NSAlertThirdButtonReturn)	// IDCANCEL
				{
					return NO;
				}
				else if (res == NSAlertFifthButtonReturn)	// IDIGNORE
				{
					noSaveToAll = true;
				}
				else if (res == NSAlertFourthButtonReturn)	// IDRETRY — yes to all
				{
					if (![self fileSave:id])
						return NO;
					saveToAll = true;
				}
			}
		}
	}

	NppDocTabModel *subTab = [_viewManager docTabForView:SUB_VIEW];
	for (size_t i = 0; i < subTab->nbItem() && !noSaveToAll; ++i)
	{
		BufferID id = subTab->getBufferByIndex(i);
		if (uniqueBuffers.find(id) != uniqueBuffers.end())
			continue;	// already asked through the main view

		Buffer *buf = MainFileManager.getBufferByID(id);
		if (buf->isUntitled() && buf->docLength() == 0)
		{
			// Do nothing
		}
		else if (buf->isDirty())
		{
			if (isSnapshotMode)
			{
				if (buf->getBackupFileName().empty() ||
				    !nppDoesFileExist(buf->getBackupFileName().c_str()))
				{
					[_viewManager activateBuffer:id whichOne:SUB_VIEW];
					[_viewManager switchEditViewTo:SUB_VIEW];

					NSString *msg = [NSString stringWithFormat:@"Your backup file cannot be found (deleted from outside).\rSave it otherwise your data will be lost\rDo you want to save file \"%@\" ?",
					                 NppNSStringFromW(buf->getFullPathName())];
					NSInteger res = 0;
					if (_fileOpsConfirmHandler)
						res = _fileOpsConfirmHandler(msg, @"Save");
					else
					{
						NSAlert *alert = [[NSAlert alloc] init];
						alert.messageText = msg;
						[alert addButtonWithTitle:@"Yes"];
						[alert addButtonWithTitle:@"No"];
						[alert addButtonWithTitle:@"Cancel"];
						alert.alertStyle = NSAlertStyleWarning;
						res = [alert runModal];
					}

					if (res == NSAlertFirstButtonReturn)
					{
						if (![self fileSave:id])
							return NO;
					}
					else if (res == NSAlertThirdButtonReturn)
						return NO;
				}
			}
			else
			{
				[_viewManager activateBuffer:id whichOne:SUB_VIEW];
				[_viewManager switchEditViewTo:SUB_VIEW];

				NSInteger res = saveToAll
					? NSAlertFirstButtonReturn
					: [self doSaveOrNot:buf->getFullPathName() isMulti:(MainFileManager.getNbDirtyBuffers() > 1)];

				if (res == NSAlertFirstButtonReturn)		// IDYES
				{
					if (![self fileSave:id])
						return NO;
				}
				else if (res == NSAlertThirdButtonReturn)	// IDCANCEL
				{
					return NO;
				}
				else if (res == NSAlertFifthButtonReturn)	// IDIGNORE
				{
					noSaveToAll = true;
				}
				else if (res == NSAlertFourthButtonReturn)	// IDRETRY
				{
					if (![self fileSave:id])
						return NO;
					saveToAll = true;
				}
			}
		}
	}

	// Then start closing, inactive view first so the active is left open
	// (closing the last tab of a view leaves its "new N" — doClose's own
	// behaviour, so the current view ends with exactly one document).
	if ([_viewManager bothActive])
	{
		const int other = [_viewManager otherView];
		NppDocTabModel *nonTab = [_viewManager docTabForView:other];
		[_viewManager activateBuffer:nonTab->getBufferByIndex(0) whichOne:other];
		for (int i = static_cast<int>(nonTab->nbItem()) - 1; i >= 0; --i)
			[_viewManager doClose:nonTab->getBufferByIndex(i) whichOne:other doDeleteBackup:doDeleteBackup];
	}

	const int cur = [_viewManager currentView];
	NppDocTabModel *curTab = [_viewManager docTabForView:cur];
	[_viewManager activateBuffer:curTab->getBufferByIndex(0) whichOne:cur];
	for (int i = static_cast<int>(curTab->nbItem()) - 1; i >= 0; --i)
		[_viewManager doClose:curTab->getBufferByIndex(i) whichOne:cur doDeleteBackup:doDeleteBackup];

	return YES;
}

// Notepad_plus::fileCloseAllGiven (NppIO.cpp:1402) — the shared prompt-then-
// close engine of the Close Multiple Tabs family.
- (BOOL)fileCloseAllGiven:(const std::vector<BufferViewInfo> &)fileInfos
{
	bool noSaveToAll = false;
	bool saveToAll = false;
	std::vector<BufferViewInfo> buffersToClose;

	// Count the number of dirty files (drives the 5-button multi box).
	size_t nbDirtyFiles = 0;
	for (const auto &i : fileInfos)
	{
		if (MainFileManager.getBufferByID(i._bufID)->isDirty())
			++nbDirtyFiles;
	}

	for (const auto &i : fileInfos)
	{
		Buffer *buf = MainFileManager.getBufferByID(i._bufID);

		if ((buf->isUntitled() && buf->docLength() == 0) || noSaveToAll || !buf->isDirty())
		{
			// Do nothing, these documents are already ready to close
			buffersToClose.push_back(i);
		}
		else if (buf->isDirty() && !noSaveToAll)
		{
			if ([_viewManager currentView] == MAIN_VIEW)
			{
				[_viewManager activateBuffer:i._bufID whichOne:MAIN_VIEW];
				if (![_viewManager activateBuffer:i._bufID whichOne:SUB_VIEW])
					[_viewManager switchEditViewTo:MAIN_VIEW];
			}
			else
			{
				[_viewManager activateBuffer:i._bufID whichOne:SUB_VIEW];
				[_viewManager switchEditViewTo:SUB_VIEW];
			}

			// Do you want to save: First=Yes, Fourth=Yes to All, Second=No,
			// Fifth=No To All, Third=Cancel (see the mapping note above).
			NSInteger res = saveToAll
				? NSAlertFirstButtonReturn
				: [self doSaveOrNot:buf->getFullPathName() isMulti:(nbDirtyFiles > 1)];

			if (res == NSAlertFirstButtonReturn || res == NSAlertFourthButtonReturn)	// IDYES/IDRETRY
			{
				if (![self fileSave:i._bufID])
					break;	// Abort entire procedure, but close whatever processed so far
				buffersToClose.push_back(i);
				if (res == NSAlertFourthButtonReturn)
					saveToAll = true;
			}
			else if (res == NSAlertSecondButtonReturn || res == NSAlertFifthButtonReturn)	// IDNO/IDIGNORE
			{
				buffersToClose.push_back(i);
				if (res == NSAlertFifthButtonReturn)
					noSaveToAll = true;
			}
			else if (res == NSAlertThirdButtonReturn)	// IDCANCEL
			{
				break;
			}
		}
	}

	// Now we close (snapshot flag dropped — factory-off).
	for (const auto &i : buffersToClose)
		[_viewManager doClose:i._bufID whichOne:i._iView doDeleteBackup:nppAppDefaults().isSnapshotMode()];

	return YES;
}

// Notepad_plus::fileCloseAllToLeft (NppIO.cpp:1487).
- (BOOL)fileCloseAllToLeft
{
	// Indexes go high to low: closing one index shifts the smaller ones.
	NppDocTabModel *tab = [_viewManager docTabForView:[_viewManager currentView]];
	const int cur = [_viewManager currentView];
	std::vector<BufferViewInfo> bufsToClose;
	for (int i = tab->getCurrentTabIndex() - 1; i >= 0; i--)
		bufsToClose.push_back(BufferViewInfo(tab->getBufferByIndex(i), cur));
	return [self fileCloseAllGiven:bufsToClose];
}

// Notepad_plus::fileCloseAllToRight (NppIO.cpp:1499).
- (BOOL)fileCloseAllToRight
{
	NppDocTabModel *tab = [_viewManager docTabForView:[_viewManager currentView]];
	const int cur = [_viewManager currentView];
	const int iActive = tab->getCurrentTabIndex();
	std::vector<BufferViewInfo> bufsToClose;
	for (int i = static_cast<int>(tab->nbItem()) - 1; i > iActive; i--)
		bufsToClose.push_back(BufferViewInfo(tab->getBufferByIndex(i), cur));
	return [self fileCloseAllGiven:bufsToClose];
}

// Notepad_plus::fileCloseAllButPinned (NppIO.cpp:1512) — keeps the pinned
// prefix of each view's tab bar (the pin mechanism pins to the start;
// TabBarPlus keeps pinned tabs contiguous). No save prompts beyond
// fileCloseAllGiven's.
- (void)fileCloseAllButPinned
{
	std::vector<BufferViewInfo> bufsToClose;

	for (int view = MAIN_VIEW; view <= SUB_VIEW; ++view)
	{
		NppDocTabModel *tab = [_viewManager docTabForView:view];
		int iPinned = -1;
		for (int j = 0; j < static_cast<int>(tab->nbItem()); ++j)
		{
			if (MainFileManager.getBufferByID(tab->getBufferByIndex(j))->isPinned())
				iPinned++;
			else
				break;
		}
		for (int i = static_cast<int>(tab->nbItem()) - 1; i > iPinned; i--)
			bufsToClose.push_back(BufferViewInfo(tab->getBufferByIndex(i), view));
	}

	[self fileCloseAllGiven:bufsToClose];
}

// Notepad_plus::fileCloseAllUnchanged (NppIO.cpp:1547).
- (BOOL)fileCloseAllUnchanged
{
	NppDocTabModel *tab = [_viewManager docTabForView:[_viewManager currentView]];
	const int cur = [_viewManager currentView];
	std::vector<BufferViewInfo> bufsToClose;
	for (int i = static_cast<int>(tab->nbItem()) - 1; i >= 0; i--)
	{
		BufferID id = tab->getBufferByIndex(i);
		Buffer *buf = MainFileManager.getBufferByID(id);
		if ((buf->isUntitled() && buf->docLength() == 0) || !buf->isDirty())
			bufsToClose.push_back(BufferViewInfo(id, cur));
	}
	return [self fileCloseAllGiven:bufsToClose];
}

// Notepad_plus::fileCloseAllButCurrent (NppIO.cpp:1566) — the only member
// that defers closing until every prompt passed (an abort closes the
// already-answered ones right to left, then stops).
- (BOOL)fileCloseAllButCurrent
{
	BufferID current = [_viewManager.editView getCurrentBufferID];
	const int activeViewID = [_viewManager currentView];
	int active = [_viewManager docTabForView:[_viewManager currentView]]->getCurrentTabIndex();
	bool noSaveToAll = false;
	bool saveToAll = false;
	std::vector<unsigned int> mainSaveOpIndex, subSaveOpIndex;

	NppDocTabModel *mainTab = [_viewManager docTabForView:MAIN_VIEW];
	NppDocTabModel *subTab = [_viewManager docTabForView:SUB_VIEW];

	// first check if we need to save any file (current buffer excluded)
	for (size_t i = 0; i < mainTab->nbItem() && !noSaveToAll; ++i)
	{
		BufferID id = mainTab->getBufferByIndex(i);
		if (id == current)
			continue;

		Buffer *buf = MainFileManager.getBufferByID(id);
		if (buf->isUntitled() && buf->docLength() == 0)
		{
			// Do nothing
		}
		else if (buf->isDirty())
		{
			[_viewManager activateBuffer:id whichOne:MAIN_VIEW];
			if (![_viewManager activateBuffer:id whichOne:SUB_VIEW])
				[_viewManager switchEditViewTo:MAIN_VIEW];

			NSInteger res = -1;
			if (saveToAll)
			{
				res = NSAlertFirstButtonReturn;	// IDYES
			}
			else
			{
				// the current file should not be counted (it stays open)
				size_t nbDirtyFiles = MainFileManager.getNbDirtyBuffers();
				nbDirtyFiles -= MainFileManager.getBufferByID(current)->isDirty() ? 1 : 0;
				res = [self doSaveOrNot:buf->getFullPathName() isMulti:(nbDirtyFiles > 1)];
			}

			if (res == NSAlertFirstButtonReturn)	// IDYES
			{
				if ([self fileSave:id])
					mainSaveOpIndex.push_back(static_cast<unsigned int>(i));
				else
					res = NSAlertThirdButtonReturn;	// about to abort (IDCANCEL)
			}
			else if (res == NSAlertSecondButtonReturn)	// IDNO
			{
				mainSaveOpIndex.push_back(static_cast<unsigned int>(i));
			}
			else if (res == NSAlertFifthButtonReturn)	// IDIGNORE
			{
				noSaveToAll = true;
			}
			else if (res == NSAlertFourthButtonReturn)	// IDRETRY
			{
				if (![self fileSave:id])
					return NO;	// Abort entire procedure.
				saveToAll = true;
			}

			if (res == NSAlertThirdButtonReturn)	// IDCANCEL
			{
				for (auto j = static_cast<int>(mainSaveOpIndex.size()) - 1; j >= 0; --j)
					[_viewManager doClose:mainTab->getBufferByIndex(mainSaveOpIndex[j]) whichOne:MAIN_VIEW doDeleteBackup:nppAppDefaults().isSnapshotMode()];
				return NO;
			}
		}
	}

	for (size_t i = 0; i < subTab->nbItem() && !noSaveToAll; ++i)
	{
		BufferID id = subTab->getBufferByIndex(i);
		if (id == current)
			continue;

		Buffer *buf = MainFileManager.getBufferByID(id);
		if (buf->isUntitled() && buf->docLength() == 0)
		{
			// Do nothing
		}
		else if (buf->isDirty())
		{
			[_viewManager activateBuffer:id whichOne:SUB_VIEW];
			[_viewManager switchEditViewTo:SUB_VIEW];

			NSInteger res = -1;
			if (saveToAll)
			{
				res = NSAlertFirstButtonReturn;	// IDYES
			}
			else
			{
				size_t nbDirtyFiles = MainFileManager.getNbDirtyBuffers();
				nbDirtyFiles -= MainFileManager.getBufferByID(current)->isDirty() ? 1 : 0;
				res = [self doSaveOrNot:buf->getFullPathName() isMulti:(nbDirtyFiles > 1)];
			}

			if (res == NSAlertFirstButtonReturn)	// IDYES
			{
				if ([self fileSave:id])
					subSaveOpIndex.push_back(static_cast<unsigned int>(i));
				else
					res = NSAlertThirdButtonReturn;
			}
			else if (res == NSAlertSecondButtonReturn)	// IDNO
			{
				subSaveOpIndex.push_back(static_cast<unsigned int>(i));
			}
			else if (res == NSAlertFifthButtonReturn)	// IDIGNORE
			{
				noSaveToAll = true;
			}
			else if (res == NSAlertFourthButtonReturn)	// IDRETRY
			{
				if (![self fileSave:id])
					return NO;
				saveToAll = true;
			}

			if (res == NSAlertThirdButtonReturn)	// IDCANCEL
			{
				for (auto j = static_cast<int>(mainSaveOpIndex.size()) - 1; j >= 0; --j)
					[_viewManager doClose:mainTab->getBufferByIndex(mainSaveOpIndex[j]) whichOne:MAIN_VIEW doDeleteBackup:nppAppDefaults().isSnapshotMode()];
				for (auto j = static_cast<int>(subSaveOpIndex.size()) - 1; j >= 0; --j)
					[_viewManager doClose:subTab->getBufferByIndex(subSaveOpIndex[j]) whichOne:SUB_VIEW doDeleteBackup:nppAppDefaults().isSnapshotMode()];
				return NO;
			}
		}
	}

	// We may have to restore previous view after saving new files
	[_viewManager switchEditViewTo:activeViewID];

	// Then start closing, inactive view first so the active is left open
	if ([_viewManager bothActive])
	{
		const int viewNo = [_viewManager otherView];
		NppDocTabModel *nonTab = [_viewManager docTabForView:viewNo];
		[_viewManager activateBuffer:nonTab->getBufferByIndex(0) whichOne:viewNo];
		for (int i = static_cast<int>(nonTab->nbItem()) - 1; i >= 0; --i)
			[_viewManager doClose:nonTab->getBufferByIndex(i) whichOne:viewNo doDeleteBackup:nppAppDefaults().isSnapshotMode()];
	}

	const int viewNo = [_viewManager currentView];
	NppDocTabModel *curTab = [_viewManager docTabForView:viewNo];
	size_t nbItems = curTab->nbItem();
	[_viewManager activateBuffer:curTab->getBufferByIndex(0) whichOne:viewNo];

	// After activateBuffer() the user may have been asked keep-or-close for
	// a deleted first tab — recount and adjust the protected index.
	size_t newNbItems = curTab->nbItem();
	if (nbItems > newNbItems)
		active -= 1;	// the 1st tab has been removed

	for (int i = static_cast<int>(newNbItems) - 1; i >= 0; --i)
	{
		if (i == active)	// don't close the active index
			continue;
		[_viewManager doClose:curTab->getBufferByIndex(i) whichOne:viewNo doDeleteBackup:nppAppDefaults().isSnapshotMode()];
	}
	return YES;
}

// Notepad_plus::doDeleteOrNot (Notepad_plus.cpp:2683) — verbatim text.
// Tier-2 wording note: "Recycle Bin" is what the reference says and what the
// port's menu item says; the operation itself lands in the Finder Trash
// (docs/PLATFORM_MAPPING.md).
- (NSInteger)doDeleteOrNot:(const wchar_t *)fn
{
	NSString *msg = [NSString stringWithFormat:
		@"The file \"%@\"\nwill be moved to your Recycle Bin and this document will be closed.\nContinue?",
		NppNSStringFromW(std::wstring(fn))];
	if (_fileOpsConfirmHandler)
		return _fileOpsConfirmHandler(msg, @"Delete file");

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = msg;
	[alert addButtonWithTitle:@"OK"];		// IDOK
	[alert addButtonWithTitle:@"Cancel"];	// IDCANCEL (Esc path too)
	alert.alertStyle = NSAlertStyleWarning;
	return [alert runModal];
}

// Notepad_plus::fileDelete (NppIO.cpp:2346) — Move to Recycle Bin.
- (BOOL)fileDelete:(BufferID)id
{
	BufferID bufferID = id;
	if (id == BUFFER_INVALID)
		bufferID = [_viewManager.editView getCurrentBufferID];

	Buffer *buf = MainFileManager.getBufferByID(bufferID);
	const wchar_t *fileNamePath = buf->getFullPathName();

	bool goAhead = ([self doDeleteOrNot:fileNamePath] == NSAlertFirstButtonReturn);	// IDOK

	if (goAhead)
	{
		// NppIO.cpp:2352-2382 — the delete triple, all three on the same struct
		// with the buffer id: BEFORE the delete, FAILED when deleteFile fails
		// (and nothing else runs — the buffer stays open), then DELETED after the
		// two doClose calls.
		NppPluginsNotify(NPPN_FILEBEFOREDELETE, reinterpret_cast<uintptr_t>(bufferID));

		if (!MainFileManager.deleteFile(bufferID))
		{
			[self fileOpsConfirmBox:@"Delete File failed" title:@"Delete File"];
			NppPluginsNotify(NPPN_FILEDELETEFAILED, reinterpret_cast<uintptr_t>(bufferID));
			return NO;
		}

		// Closing through doClose gives the reference's side effects for
		// free: monitoring stop (NppIO.cpp:910-916) and the recent-file
		// add (:946-954 — the deleted path is added, the reference marks
		// missing entries in the Recent menu). Each doClose brings its own
		// NPPN_FILEBEFORECLOSE/FILECLOSED pair with it, as on Windows.
		[_viewManager doClose:bufferID whichOne:MAIN_VIEW doDeleteBackup:nppAppDefaults().isSnapshotMode()];
		[_viewManager doClose:bufferID whichOne:SUB_VIEW doDeleteBackup:nppAppDefaults().isSnapshotMode()];

		NppPluginsNotify(NPPN_FILEDELETED, reinterpret_cast<uintptr_t>(bufferID));
		return YES;
	}
	return NO;
}

// Notepad_plus::fileRename (NppIO.cpp:2097). Existing file: the Rename save
// dialog (CustomFileDialog -> NSSavePanel) + FileManager::moveFile. No file
// (deleted / renamed tab): the Rename-Current-Tab StringDlg port.
- (BOOL)fileRename:(BufferID)bufferID
{
	if (bufferID == BUFFER_INVALID)
		bufferID = [_viewManager.editView getCurrentBufferID];

	Buffer *buf = MainFileManager.getBufferByID(bufferID);

	// The reference declares its one notification struct at the top of fileRename
	// (NppIO.cpp:2104-2107): code NPPN_FILEBEFORERENAME, idFrom the buffer,
	// hwndFrom the Notepad_plus window. Both branches below re-send that same
	// struct (with the code changed), so the payload is the buffer the whole
	// function works on for every one of the rename notifications.
	const uintptr_t nppnIdFrom = reinterpret_cast<uintptr_t>(bufferID);

	bool success = false;
	std::wstring oldFileNamePath = buf->getFullPathName();
	bool isFileExisting = nppDoesFileExist(oldFileNamePath.c_str());

	if (isFileExisting)
	{
		// Suite seam: the Rename save panel is scripted (nil = Cancel).
		NSString *chosen = nil;
		if (_fileOpsConfirmHandler)
		{
			chosen = _fileOpsRenameAnswer;
		}
		else
		{
			NSSavePanel *panel = [NSSavePanel savePanel];
			panel.title = @"Rename";	// getNativeLangMenuString(IDM_FILE_RENAME)
			panel.nameFieldStringValue = NppNSStringFromW(std::wstring(buf->getFileName()));
			panel.canCreateDirectories = YES;
			panel.allowsOtherFileTypes = YES;	// "All types .*" (setExtFilter)
			NSString *dir = [NppNSStringFromW(oldFileNamePath) stringByDeletingLastPathComponent];
			if (dir.length > 0)
				panel.directoryURL = [NSURL fileURLWithPath:dir];
			chosen = [panel runModal] == NSModalResponseOK ? [panel.URL path] : nil;
		}

		if (chosen != nil)
		{
			const std::wstring fn = string2wstring(std::string([chosen UTF8String]));

			// NppIO.cpp:2128-2132 — NPPN_FILEBEFORERENAME once the name was
			// chosen and BEFORE the move; then the move's result decides the
			// second notify: NPPN_FILERENAMED on success, NPPN_FILERENAMECANCEL
			// when the move failed. A dismissed dialog (empty name) notifies
			// nothing at all, which the reference's `if (!fn.empty())` gives.
			NppPluginsNotify(NPPN_FILEBEFORERENAME, nppnIdFrom);
			success = MainFileManager.moveFile(bufferID, fn.c_str()) ? true : false;
			NppPluginsNotify(success ? NPPN_FILERENAMED : NPPN_FILERENAMECANCEL, nppnIdFrom);

			if (success)
			{
				// The reference repaints via the menu-close focus change; the
				// port posts its refresh.
				[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
				                                                  object:self
				                                                userInfo:@{ @"cmdID" : @(IDM_FILE_RENAME) }];
			}
		}
	}
	else
	{
		// We are just going to rename the tab nothing else.
		NSString *title = @"Rename Current Tab";		// tabrename-title
		NSString *label = @"New name";					// tabrename-newname

		NSString *entered = nil;
		if (_fileOpsConfirmHandler)
		{
			// Suite seam: button from the handler, field text from
			// fileOpsInputAnswer (the reference StringDlg returns both).
			if (_fileOpsConfirmHandler(label, title) != NSAlertFirstButtonReturn)
				return NO;								// Cancel -> null wchar_t*
			entered = _fileOpsInputAnswer;
			if (entered == nil)
				return NO;
		}
		else
		{
			NppStringInputPanel *strDlg = [[NppStringInputPanel alloc]
				initWithTitle:L"Rename Current Tab"
			            label:L"New name"
			          initial:buf->getFileName()
			        maxLength:langNameLenMax - 1
			  restrictedChars:filenameReservedChars.c_str()];
			entered = [strDlg runModal];
			if (entered == nil)
				return NO;
		}

		std::wstring tabNewName = string2wstring(std::string([entered UTF8String]));

		if (oldFileNamePath == tabNewName)	// No change but user clicks on OK
			return NO;

		std::wstring tabNewNameStr = tabNewName;
		trim(tabNewNameStr);	// No leading and trailing space allowed

		BufferID sameNamedBufferId = [_viewManager docTabForView:[_viewManager currentView]]->findBufferByName(tabNewNameStr.c_str());
		if (sameNamedBufferId == BUFFER_INVALID)
			sameNamedBufferId = [_viewManager docTabForView:[_viewManager otherView]]->findBufferByName(tabNewNameStr.c_str());

		if (sameNamedBufferId != BUFFER_INVALID)
		{
			[self fileOpsConfirmBox:@"The specified name is already in use on another tab." title:@"Rename failed"];
		}
		else if (tabNewNameStr.empty())
		{
			[self fileOpsConfirmBox:@"The specified name cannot be empty, or it cannot contain only space(s) or TAB(s)." title:@"Rename failed"];
		}
		else	// The change will be done here
		{
			// NppIO.cpp:2182-2188 — the same pair around the tab rename: BEFORE
			// the name changes, then RENAMED. The untitled-tab branch has no
			// cancel notification (the reference sends the pair only).
			NppPluginsNotify(NPPN_FILEBEFORERENAME, nppnIdFrom);
			buf->setFileName(tabNewNameStr.c_str());
			buf->setUntitledTabRenamedStatus(true);
			NppPluginsNotify(NPPN_FILERENAMED, nppnIdFrom);
			success = true;

			// The snapshot-mode backup rename (NppIO.cpp:2183-2197) is
			// dormant — snapshot mode is factory-off (Phase 24/43).

			// Tab bar repaint pulse (reference: the focus/WM_SIZE repaint
			// after the dialog closes; the command wrapper posts the same).
			[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
			                                                  object:self
			                                                userInfo:@{ @"cmdID" : @(IDM_FILE_RENAME) }];
		}
	}

	return success ? YES : NO;
}

// ---------------------------------------------------------------------------
// Phase 104 — the special-view state, the restore button, the two toggles,
// and the Summary computation. Notepad_plus.h:383 (_beforeSpecialView) and
// :426 (_restoreButton) are the two members; the toggles are the ports of
// Notepad_plus.cpp:6301-6495 (postItToggle, distractionFreeToggle); the
// Summary helpers are Notepad_plus.cpp:4444-4598. The reference's
// fullScreenToggle() has no separate port: this port's IDM_VIEW_FULLSCREENTOGGLE
// is NSWindow's own full-screen (the Phase-45 mapping), and Distraction Free —
// which composes the reference's CUSTOM full-screen with Post-It — therefore
// owns its window state here instead of composing two toggles that cannot
// compose on this platform. Every end state is the reference's; the one
// structural deviation (DF unwinds in one pass instead of via two toggles'
// disable branches) is named in distractionFreeToggle and in the phase entry.
// ---------------------------------------------------------------------------

- (const NppVisibleGUIConf *)beforeSpecialView
{
	return &_beforeSpecialView;
}

- (NppRestoreButton *)restoreButtonOrCreate
{
	if (_restoreButton == nil)
	{
		_restoreButton = [[NppRestoreButton alloc] init];
		// lesDlgs.cpp:82 — ::SendMessage(_hParent, WM_COMMAND, cmd, 0): the
		// command the button's status bits chose goes to the dispatcher, which
		// is the parent. __weak because the dispatcher owns the button and the
		// button's block would otherwise keep the dispatcher alive (the same
		// reason the Phase-70 tray click is a class method).
		__weak NppCommandDispatcher *weakSelf = self;
		_restoreButton.onClick = ^(int cmdID) { [weakSelf command:cmdID]; };
	}
	return _restoreButton;
}

// The reference positions the button twice, and the two positions are the two
// modes': full-screen sits it flush in the top-right corner (right - w, top,
// Notepad_plus.cpp:6228-6230), Post-It two button widths in from the right and
// one point below the top (right - w - w, top + 1, :6360-6363 — and the
// composed Distraction Free ends at Post-It's position, :6292-6298). Windows'
// y runs down from the top; the button window's origin is the bottom-left, so
// "one point below the top" is the frame's max-Y less the button's height less
// one. The x formulas are the same in both coordinate systems (both left-origin).
- (void)placeRestoreButton:(BOOL)postItStyle
{
	NSWindow *button = _restoreButton.window;
	if (button == nil || _window == nil)
		return;
	const NSRect nRect = _window.frame;	    // GetWindowRect(main)
	const NSSize bSize = button.frame.size; // GetWindowRect(button)
	const CGFloat w = bSize.width;
	const CGFloat h = bSize.height;
	const CGFloat x = postItStyle ? (NSMaxX(nRect) - w - w) : (NSMaxX(nRect) - w);
	const CGFloat y = postItStyle ? (nRect.origin.y + nRect.size.height - h - 1)
	                              : (nRect.origin.y + nRect.size.height - h);
	[button setFrameOrigin:NSMakePoint(x, y)];
}

// Notepad_plus.cpp:6301-6410 — postItToggle, verbatim in behaviour. The four
// chrome facts the reference records (always-on-top, tab bar, status bar, menu)
// are read off the port's window level and the chrome flags; the WS_POPUP +
// HWND_TOPMOST dance is the style mask + the always-on-top dispatch (the
// Phase-45 mapping of SetWindowPos HWND_TOPMOST to NSFloatingWindowLevel). The
// reference's _isFullScreen guard reads NSWindow.isFullScreen here: the port's
// full-screen is the OS's, and inside a full-screen space the OS owns the
// window's presentation, so the borderless conversion and the menu/toolbar
// hiding are skipped exactly where the reference skips them.
- (void)postItToggle
{
	if (!_beforeSpecialView._isPostIt)	// PostIt disabled, enable it
	{
		// get current status before switch to postIt — check these always
		// (:6305-6315)
		_beforeSpecialView._isAlwaysOnTop = (_window.level == NSFloatingWindowLevel);
		_beforeSpecialView._isTabbarShown = !nppChromeIsHidden(NppChromeTabBar);
		_beforeSpecialView._isStatusbarShown = !nppChromeIsHidden(NppChromeStatusBar);
		if (_beforeSpecialView._isStatusbarShown)
			nppChromeSetHidden(NppChromeStatusBar, YES);
		if (_beforeSpecialView._isTabbarShown)
			nppChromeSetHidden(NppChromeTabBar, YES);
		if (!_beforeSpecialView._isAlwaysOnTop)
			[self command:IDM_VIEW_ALWAYSONTOP];	// the reference's WM_COMMAND (:6313)

		// Only check these if not fullscreen (:6316-6330)
		const BOOL nativeFS = ((_window.styleMask & NSWindowStyleMaskFullScreen) != 0);
		int bs = buttonStatus_postit;
		if (nativeFS)
		{
			bs |= buttonStatus_fullscreen;
		}
		else
		{
			_beforeSpecialView._isMenuShown = !nppChromeIsHidden(NppChromeMenu);
			if (_beforeSpecialView._isMenuShown)
				nppChromeSetHidden(NppChromeMenu, YES);
			// Hide rebar — the port's one toolbar band stands in for
			// _rebarTop/_rebarBottom.
			nppChromeSetHidden(NppChromeToolbar, YES);
		}
		[[self restoreButtonOrCreate] setButtonStatus:bs];

		// PostIt! (:6336-6364) — the borderless half of the dance. The
		// topmost half needs no step: the always-on-top dispatch above already
		// put the window at NSFloatingWindowLevel.
		if (!nativeFS)
		{
			_beforeSpecialView._preStyleMask = _window.styleMask;
			_window.styleMask = NSWindowStyleMaskBorderless;
		}

		// show restore button (:6366-6378), at Post-It's corner. The owned
		// window (addChildWindow:ordered:) is the port's counterpart of the
		// reference's parent-owned ButtonDlg — it keeps the button above the
		// frame whatever the frame's level (NppRestoreButton.h).
		[[self restoreButtonOrCreate] doDialog];
		if ([[self restoreButtonOrCreate] window].parentWindow == nil && _window != nil)
			[_window addChildWindow:[[self restoreButtonOrCreate] window] ordered:NSWindowAbove];
		[self placeRestoreButton:YES];

		[_viewManager.editView grabFocus];
	}
	else	//PostIt enabled, disable it (:6370-6408)
	{
		[[self restoreButtonOrCreate] setButtonStatus:buttonStatus_postit ^ [[self restoreButtonOrCreate] getButtonStatus]];
		[[self restoreButtonOrCreate] display:NO];

		const BOOL nativeFS = ((_window.styleMask & NSWindowStyleMaskFullScreen) != 0);
		// Setup GUI — the reference gates the menu/rebar restore on
		// !_isFullScreen; the port reads the same question off the window.
		if (!nativeFS)
		{
			//only change the these parts of GUI if not already done by fullscreen
			if (_beforeSpecialView._isMenuShown)
				nppChromeSetHidden(NppChromeMenu, NO);
			//Show rebar
			nppChromeSetHidden(NppChromeToolbar, NO);
		}
		//Do this GUI config always
		if (_beforeSpecialView._isStatusbarShown)
			nppChromeSetHidden(NppChromeStatusBar, NO);
		if (_beforeSpecialView._isTabbarShown)
			nppChromeSetHidden(NppChromeTabBar, NO);
		if (!_beforeSpecialView._isAlwaysOnTop)
			[self command:IDM_VIEW_ALWAYSONTOP];

		// restore window style if not fullscreen (:6400-6408). The NOTOPMOST
		// half needs no step: the dispatch above returns the level to normal.
		if (!nativeFS)
			_window.styleMask = _beforeSpecialView._preStyleMask;
	}

	_beforeSpecialView._isPostIt = !_beforeSpecialView._isPostIt;
	// The reference's WM_SIZE tail (:6410) re-runs the layout after the style
	// change; the port's window lays out on the style-mask write itself and the
	// frame has not moved, so there is nothing to re-run.
}

// Notepad_plus.cpp:6414-6496 — distractionFreeToggle. The reference opens with
// fullScreenToggle(); postItToggle(); and lets their disable branches unwind
// the window; the port owns the whole window state here and unwinds it in one
// pass (the structural deviation named above). The reference's full-screen
// maximises to the monitor's bounds (rcMonitor, :6177-6181); the port's native
// equivalent is the screen's visibleFrame — the reference's HWND_TOP already
// yields to the Windows taskbar, and this port's menu bar and Dock float above
// the window the same way, so visibleFrame is that yield (a documented Tier-2
// mapping: the port does not cover the system menu bar, which no macOS app does
// outside true full-screen).
- (void)distractionFreeToggle
{
	const ScintillaViewParams& svp = NppParameters::getInstance().getSVP();
	NppEditorView *ev = [_viewManager editView];	// _pEditView — the active view
	int paddingLeft = 0;
	int paddingRight = 0;

	if (_beforeSpecialView._isDistractionFree) // disable it
	{
		// restore another view if 2 views mode was on (:6422-6426)
		if (_beforeSpecialView._was2ViewModeOn)
		{
			[_viewManager showView:[_viewManager otherView]];
			_beforeSpecialView._was2ViewModeOn = false;
		}

		// restore dockable panels (:6428-6434)
		for (NppDockingContainerView *cont : _beforeSpecialView._pVisibleDockingContainers)
			[cont doDialog:YES];
		_beforeSpecialView._pVisibleDockingContainers.clear();
		[_docking resize];

		// restore padding (:6436-6438)
		paddingLeft = svp._paddingLeft;
		paddingRight = svp._paddingRight;

		// The port's one-pass unwind of the reference's fullScreenToggle +
		// postItToggle disable branches (:6237-6299, :6370-6408): chrome,
		// always-on-top, frame, style — in the reference's own order.
		if (_beforeSpecialView._isMenuShown)
			nppChromeSetHidden(NppChromeMenu, NO);
		nppChromeSetHidden(NppChromeToolbar, NO);
		if (_beforeSpecialView._isStatusbarShown)
			nppChromeSetHidden(NppChromeStatusBar, NO);
		if (_beforeSpecialView._isTabbarShown)
			nppChromeSetHidden(NppChromeTabBar, NO);
		if (!_beforeSpecialView._isAlwaysOnTop)
			[self command:IDM_VIEW_ALWAYSONTOP];
		_window.styleMask = _beforeSpecialView._preStyleMask;
		if (_beforeSpecialView._hasWinFrame)
			[_window setFrame:_beforeSpecialView._winFrame display:YES];

		// hide restore button (:6446-6449)
		[[self restoreButtonOrCreate] setButtonStatus:0];
		[[self restoreButtonOrCreate] display:NO];
	}
	else // enable it
	{
		// The reference's fullScreenToggle() + postItToggle() enable halves
		// (:6155-6236, :6303-6368), in their own order: record, hide chrome,
		// topmost. The reference hides menu+rebar in the full-screen half and
		// status bar+tab bar in the Post-It half; all four go here.
		_beforeSpecialView._isAlwaysOnTop = (_window.level == NSFloatingWindowLevel);
		_beforeSpecialView._isTabbarShown = !nppChromeIsHidden(NppChromeTabBar);
		_beforeSpecialView._isStatusbarShown = !nppChromeIsHidden(NppChromeStatusBar);
		if (_beforeSpecialView._isStatusbarShown)
			nppChromeSetHidden(NppChromeStatusBar, YES);
		if (_beforeSpecialView._isTabbarShown)
			nppChromeSetHidden(NppChromeTabBar, YES);
		if (!_beforeSpecialView._isAlwaysOnTop)
			[self command:IDM_VIEW_ALWAYSONTOP];
		_beforeSpecialView._isMenuShown = !nppChromeIsHidden(NppChromeMenu);
		if (_beforeSpecialView._isMenuShown)
			nppChromeSetHidden(NppChromeMenu, YES);
		nppChromeSetHidden(NppChromeToolbar, YES);

		// check if 2 views mode is on (:6455-6463)
		const int other = [_viewManager otherView];
		if ([_viewManager viewVisible:other])
		{
			[_viewManager hideView:other];
			_beforeSpecialView._was2ViewModeOn = true;
		}
		else
		{
			_beforeSpecialView._was2ViewModeOn = false;
		}

		// check if any dockable panel is visible (:6465-6479)
		_beforeSpecialView._pVisibleDockingContainers.clear();
		for (NppDockingContainerView *cont in [_docking containerInfo])
		{
			if (cont.contVisible)
				_beforeSpecialView._pVisibleDockingContainers.push_back(cont);
		}
		for (NppDockingContainerView *cont : _beforeSpecialView._pVisibleDockingContainers)
			[cont doDialog:NO];
		[_docking resize];

		// The reference's full-screen half (:6155-6236): save the window,
		// WS_POPUP it, SetWindowPos it to the monitor's bounds. The port saves
		// the frame, borderlesses the window, and fills the screen's
		// visibleFrame. The layout pass after the frame change is what makes
		// the editor's width the maximised width before the padding is computed
		// from it — the reference's SetWindowPos updates the Scintilla window's
		// width synchronously, the port's autoresizing layout needs the pass.
		_beforeSpecialView._preStyleMask = _window.styleMask;
		_beforeSpecialView._winFrame = _window.frame;
		_beforeSpecialView._hasWinFrame = true;
		NSScreen *screen = _window.screen ?: NSScreen.mainScreen;
		_window.styleMask = NSWindowStyleMaskBorderless;
		[_window setFrame:screen.visibleFrame display:YES];
		[_window layoutIfNeeded];
		[_window displayIfNeeded];

		// set padding (:6481-6482) — from the maximised view's width
		paddingLeft = paddingRight = svp.getDistractionFreePadding((int)[ev bounds].size.width);

		// The reference sets the button's status to Distraction Free alone
		// (:6486 — overwriting the FullScreen|Post-It bits the two toggles left;
		// the click handler reads the Distraction Free bit first, so the
		// overwrite is the reference's own behaviour, kept), and sets the three
		// state flags the composed toggles would have set.
		_beforeSpecialView._isFullScreen = true;
		_beforeSpecialView._isPostIt = true;
		[[self restoreButtonOrCreate] setButtonStatus:buttonStatus_distractionFree];
		[[self restoreButtonOrCreate] doDialog];
		if ([[self restoreButtonOrCreate] window].parentWindow == nil && _window != nil)
			[_window addChildWindow:[[self restoreButtonOrCreate] window] ordered:NSWindowAbove];
		// The composed state's final button position is Post-It's
		// (fullScreenToggle's tail re-positions it there while Post-It is on,
		// :6292-6298).
		[self placeRestoreButton:YES];

		[_viewManager.editView grabFocus];
	}

	_beforeSpecialView._isDistractionFree = !_beforeSpecialView._isDistractionFree;

	// set Distraction Free Mode paddin or restore the normal padding
	// (:6493-6495 — the reference's own typo kept)
	[ev execute:SCI_SETMARGINLEFT withW:0 withL:paddingLeft];
	[ev execute:SCI_SETMARGINRIGHT withW:0 withL:paddingRight];
}

// Notepad_plus.cpp:4446-4489 — getSelectedCharNumber, verbatim. The UTF-8
// branch walks each selection's lines counting characters (skipping the
// continuation bytes of a multi-byte character via utflen); the other modes
// count the selection's byte span minus its line-ending bytes, doubling for the
// two-byte-per-character modes.
- (size_t)getSelectedCharNumber:(UniMode)u
{
	NppEditorView *ev = [_viewManager editView];
	size_t result = 0;
	size_t numSel = (size_t)[ev execute:SCI_GETSELECTIONS];
	if (u == uniUTF8 || u == uniUTF8_NoBOM)
	{
		for (size_t i = 0; i < numSel; ++i)
		{
			size_t line1 = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)[ev execute:SCI_GETSELECTIONNSTART withW:i]];
			size_t line2 = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)[ev execute:SCI_GETSELECTIONNEND withW:i]];
			for (size_t j = line1; j <= line2; ++j)
			{
				size_t stpos = (size_t)[ev execute:SCI_GETLINESELSTARTPOSITION withW:j];
				if ((intptr_t)stpos != INVALID_POSITION)
				{
					size_t endpos = (size_t)[ev execute:SCI_GETLINESELENDPOSITION withW:j];
					for (size_t pos = stpos; pos < endpos; ++pos)
					{
						unsigned char c = 0xf0 & (unsigned char)[ev execute:SCI_GETCHARAT withW:pos];
						if (c >= 0xc0)
							pos += utflen[(c & 0x30) >>  4];
						++result;
					}
				}
			}
		}
	}
	else
	{
		for (size_t i = 0; i < numSel; ++i)
		{
			size_t stpos = (size_t)[ev execute:SCI_GETSELECTIONNSTART withW:i];
			size_t endpos = (size_t)[ev execute:SCI_GETSELECTIONNEND withW:i];
			result += (endpos - stpos);
			size_t line1 = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:stpos];
			size_t line2 = (size_t)[ev execute:SCI_LINEFROMPOSITION withW:endpos];
			line2 -= line1;
			if ((int)[ev execute:SCI_GETEOLMODE] == SC_EOL_CRLF) line2 *= 2;
			result -= line2;
		}
		if (u != uni8Bit && u != uni7Bit) result *= 2;
	}
	return result;
}

// Notepad_plus.cpp:4511-4548 — getCurrentDocCharCount, verbatim. The non-UTF-8
// branch is the document's byte length minus its line-ending bytes; the UTF-8
// branch walks the whole buffer counting characters (countUtf8Characters, above)
// and skips the end-of-line bytes. The reference's OpenMP parallel branch has
// no port counterpart — this port ships no OpenMP, and the count is the same
// whichever thread does it.
- (size_t)getCurrentDocCharCount:(UniMode)u
{
	NppEditorView *ev = [_viewManager editView];
	if (u != uniUTF8 && u != uniUTF8_NoBOM)
	{
		size_t numLines = (size_t)[ev execute:SCI_GETLINECOUNT];
		intptr_t result = (intptr_t)[ev execute:SCI_GETLENGTH];
		size_t lines = numLines==0?0:numLines-1;
		if ((int)[ev execute:SCI_GETEOLMODE] == SC_EOL_CRLF) lines *= 2;
		result -= (intptr_t)lines;
		return (result < 0) ? 0 : (size_t)result;
	}
	else
	{
		// Note that counting is not well defined for invalid UTF-8 characters.
		// This method is O(filelength) regardless of the number of characters we count (due to SCI_GETCHARACTERPOINTER);
		// it would not be appropriate for counting characters in a small selection.
		size_t endpos = (size_t)[ev execute:SCI_GETLENGTH];
		const unsigned char* buf = (const unsigned char*)[ev execute:SCI_GETCHARACTERPOINTER]; // Scintilla doc said the pointer can be invalidated by any other "execute"
		return countUtf8Characters(buf, 0, endpos);
	}
}

// Notepad_plus.cpp:4575-4581 — getSelectedAreas, verbatim. Zero or one
// selection answers 0 (empty) or 1; a rectangle counts as one area however many
// lines it spans; otherwise the selection count is the area count.
- (size_t)getSelectedAreas
{
	NppEditorView *ev = [_viewManager editView];
	size_t numSel = (size_t)[ev execute:SCI_GETSELECTIONS];
	if (numSel == 1) // either 0 or 1 selection
		return ((size_t)[ev execute:SCI_GETSELECTIONNSTART withW:0] == (size_t)[ev execute:SCI_GETSELECTIONNEND withW:0]) ? 0 : 1;
	return ((int)[ev execute:SCI_SELECTIONISRECTANGLE]) ? 1 : numSel;
}

// Notepad_plus.cpp:4583-4590 — getSelectedBytes, verbatim: the sum of the
// selections' byte spans.
- (size_t)getSelectedBytes
{
	NppEditorView *ev = [_viewManager editView];
	size_t numSel = (size_t)[ev execute:SCI_GETSELECTIONS];
	size_t result = 0;
	for (size_t i = 0; i < numSel; ++i)
		result += ((size_t)[ev execute:SCI_GETSELECTIONNEND withW:i] - (size_t)[ev execute:SCI_GETSELECTIONNSTART withW:i]);
	return result;
}

// Notepad_plus.cpp:4592-4598 — wordCount, verbatim: the reference's regex, run
// through the port's Count-All engine half (nppProcessAll, the port of
// FindReplaceDlg::processAll) over the active view. The reference's literal
// carries a real tab byte and a run of escaped backslashes; the port's copy is
// byte-identical to the reference's (substituted from Notepad_plus.cpp:4595).
- (int)wordCount
{
	FindOption env;
	env._str2Search = L"[^ 	\\\\.,;:!?()+\\r\\n\\-\\*/=\\]\\[{}&~\"'`|@$%<>\\^]+";
	env._searchType = FindRegex;
	return nppProcessAll([_viewManager.editView nppEngine], ProcessCountAll, &env, true);
}

@end


// ---------------------------------------------------------------------------
// Phase 31 — the full NppCommands batch (docs/PHASE_LOG.md). The NppCommands.cpp
// cases that were orphaned stubs after their host phases closed: File shell
// actions (:228-323), open-selected-path (:761-843), locale sort (:1069-1082 +
// MISC/Common/SortLocale.cpp), stream uncomment (:2222 + Notepad_plus.cpp:
// 9014-9223), paste as HTML/RTF (:895-923), redact (:711-759), search on
// internet (:845-886), change-history navigation (:1986-1993 + Notepad_plus.
// cpp:9355-9460), toggle system read-only (:2306-2331 + Common.cpp:1710) and
// Insert Date Time customized (:205-220 + Common.cpp:1574-1675).
// Windows mechanisms and their documented macOS counterparts
// (docs/PLATFORM_MAPPING.md):
//   * openInExplorerAndSelect / ShellExecute("explore") -> Finder reveal via
//     activateFileViewerSelectingURLs: / openURL: (Tier-3).
//   * Command(%COMSPEC%|psPath).run(hwnd, $(CURRENT_DIRECTORY)) -> Terminal.app
//     opened at the buffer directory; pwsh through a one-shot .command script
//     (Tier-3; no TCC prompt, no console host).
//   * ShellExecute(open, file) -> NSWorkspace openURL: (Tier-2).
//   * LCMapStringEx(LCMAP_SORTKEY | LINGUISTIC_IGNORECASE | SORT_DIGITSASNUMBERS
//     | NORM_LINGUISTIC_CASING) sort keys -> CFStringCompareWithOptionsAndLocale
//     (kCFCompareLocalized | kCFCompareCaseInsensitive | kCFCompareNumeric)
//     precomputed per line, same stable_sort (Tier-3 — the same user-locale
//     linguistic order, numeric-aware, case-insensitive).
//   * RegisterClipboardFormat("HTML Format"/"Rich Text Format") -> the
//     public.html / public.rtf pasteboard types (Tier-3; the raw payload is
//     inserted verbatim, exactly like the reference's SCI_REPLACESEL of the
//     locked HGLOBAL — no CF_HTML fragment extraction exists there either).
//   * GetKeyState(VK_SHIFT) -> NSEvent.modifierFlags shift bit (Tier-2).
//   * GetFileAttributes/SetFileAttributes R-bit -> stat/chmod write-bit flip
//     (Tier-2; the UAC elevated-retry invokeNppUacOp is Tier-4 — the failure
//     path keeps the reference's non-admin advice box, "administrator"
//     reading as the super-user on macOS).
//   * ExpandEnvironmentStringsW(%VAR%) -> ~ and $VAR/${VAR} expansion
//     (Tier-3 — macOS shell spelling of the same mechanism).
//   * ShellExecute of a second notepad++.exe instance (open-selected-file) ->
//     Tier-3: doOpen in the current instance (the app is single-instance by
//     design; multi-instance plumbing is Tier-4, so the file opens the way a
//     Finder double-click opens it).
//   * command_mutex around the locale sort -> Tier-4 dropped (the main queue
//     serializes dispatch — same protection, Phase 22 decision).
// ---------------------------------------------------------------------------

@implementation NppCommandDispatcher (ShellActions)

// Common.cpp:2525 openInExplorerAndSelect's ERROR_FILE_NOT_FOUND probe —
// doesPathExist (Common.cpp:2256) minus the timeout thread (Tier-4, see
// NppFileStatus.h).
static BOOL nppDoesPathExist(const wchar_t *path)
{
	NppFileAttributeData attributes{};
	attributes.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	nppGetFileAttributesEx(path, attributes);
	return attributes.dwFileAttributes != NPP_INVALID_FILE_ATTRIBUTES;
}

// ExpandEnvironmentStringsW (RunDlg.cpp:220/226, NppCommands.cpp:776) —
// Tier-3: the macOS spellings of the same mechanism: a leading ~ (home) and
// $NAME / ${NAME} environment references. %NAME% stays literal (no Windows
// environment syntax on macOS — documented in PLATFORM_MAPPING).
static NSString *nppExpandEnvironmentStrings(NSString *str)
{
	if (str.length == 0)
		return str;
	if ([str hasPrefix:@"~"])
		str = [NSHomeDirectory() stringByAppendingString:[str substringFromIndex:1]];

	NSRange search = NSMakeRange(0, 0);
	while (true)
	{
		NSRange dollar = [str rangeOfString:@"$" options:0 range:search];
		if (dollar.location == NSNotFound)
			break;
		size_t i = NSMaxRange(dollar);
		bool braced = i < str.length && [str characterAtIndex:i] == '{';
		if (braced)
			i++;
		size_t nameStart = i;
		while (i < str.length)
		{
			unichar c = [str characterAtIndex:i];
			bool isNameChar = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
			                  (c >= '0' && c <= '9') || c == '_';
			if (!isNameChar)
				break;
			i++;
		}
		NSString *name = [str substringWithRange:NSMakeRange(nameStart, i - nameStart)];
		size_t closeLen = 0;
		if (braced)
		{
			if (i < str.length && [str characterAtIndex:i] == '}')
				closeLen = 1;
			else
				name = @"";	// malformed ${ — treat as no variable
		}
		const char *val = name.length ? getenv(name.UTF8String) : nullptr;
		if (!val)
		{
			search = NSMakeRange(i + closeLen, 0);
			continue;
		}
		str = [str stringByReplacingCharactersInRange:NSMakeRange(dollar.location, i + closeLen - dollar.location)
		                                   withString:[NSString stringWithUTF8String:val] ?: @""];
		search = NSMakeRange(dollar.location + strlen(val), 0);
	}
	return str;
}

NSString *NppFindPwsh(void)
{
	// The HKLM PowerShell Shell Ids "Path" value (NppCommands.cpp:250-267)
	// maps to the pwsh binary probe; the reference caches the lookup in a
	// static buffer, miss included — cached here too.
	static NSString *psPath = nil;
	if (psPath == nil)
	{
		psPath = @"";
		for (NSString *candidate in @[ @"/usr/local/bin/pwsh", @"/opt/homebrew/bin/pwsh" ])
		{
			if ([[NSFileManager defaultManager] isExecutableFileAtPath:candidate])
			{
				psPath = candidate;
				break;
			}
		}
	}
	return psPath;
}

// The .command payload the pwsh action drops into the temp dir: Terminal
// executes .command files in a fresh window — the closest no-permission
// stand-in for "run pwsh with this directory as cwd".
NSString *NppPwshLaunchScriptContent(NSString *dir, NSString *pwshPath)
{
	// POSIX single-quoted shell escaping.
	auto shq = [](NSString *s) {
		return [@"'" stringByAppendingString:
			[[s stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"] stringByAppendingString:@"'"]];
	};
	return [NSString stringWithFormat:@"#!/bin/sh\ncd %@ || exit 1\nexec %@\n", shq(dir), shq(pwshPath)];
}

- (void)openShellInCurrentDirectory:(nullable NSString *)launchCommand
{
	// $(CURRENT_DIRECTORY) — NPPM_GETCURRENTDIRECTORY (NppBigSwitch.cpp:
	// 1210+, PathRemoveFileSpec on the buffer path). An untitled buffer
	// gives the empty string there; ShellExecute's empty-cwd call lands on
	// the process working directory — the port mirrors that with
	// currentDirectoryPath.
	Buffer *buf = [_viewManager.editView getCurrentBuffer];
	const wchar_t *fullPath = buf->getFullPathName();
	NSString *dir = (fullPath && *fullPath)
		? NppNSStringFromW(fullPath).stringByDeletingLastPathComponent
		: NSFileManager.defaultManager.currentDirectoryPath;

	[self nppOpenShellInDir:dir launchCommand:launchCommand];
}

// ---- Phase 47 (Folder as Workspace panel) ---------------------------------

// The shared Terminal/pwsh launcher: the current-buffer variant above (the
// Phase 31 File > Open CMD/PowerShell here commands) and the panel's
// "CMD here"/"PowerShell here" items both drive it. `dir` is the working
// directory; launchCommand non-nil = pwsh, run through a one-shot .command
// script (NppPwshLaunchScriptContent).
- (void)nppOpenShellInDir:(NSString *)dir launchCommand:(nullable NSString *)launchCommand
{
	NSWorkspace *ws = NSWorkspace.sharedWorkspace;
	NSURL *terminalURL = [ws URLForApplicationWithBundleIdentifier:@"com.apple.Terminal"];
	if (!terminalURL)
	{
		// Command::run's ShellExecute-ERROR box (RunDlg.cpp:244-259) —
		// error code 2 = SE_ERR_FNF (the app to launch does not exist).
		[self messageBoxOk:[NSString stringWithFormat:
			@"The application “Terminal” could not be found."
			@"An attempt was made to execute the below command."
			"\n----------------------------------------------------------"
			"\nCommand: %@"
			"\nArguments: "
			"\nError Code: 2"
			"\n----------------------------------------------------------",
			launchCommand ?: @"%COMSPEC%"]
		              title:@"ShellExecute - ERROR"];
		return;
	}

	NSURL *target = nil;
	if (launchCommand)
	{
		// pwsh: one-shot .command script (see NppPwshLaunchScriptContent).
		NSString *scriptPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"Textoryx Shell.command"];
		NSError *writeErr = nil;
		if (![NppPwshLaunchScriptContent(dir, launchCommand) writeToFile:scriptPath
				atomically:YES encoding:NSUTF8StringEncoding error:&writeErr])
		{
			[self messageBoxOk:[NSString stringWithFormat:
				@"%@An attempt was made to execute the below command."
				"\n----------------------------------------------------------"
				"\nCommand: %@"
				"\nArguments: "
				"\nError Code: %ld"
				"\n----------------------------------------------------------",
				writeErr.localizedDescription ?: @"", launchCommand, (long)writeErr.code]
			              title:@"ShellExecute - ERROR"];
			return;
		}
		::chmod(scriptPath.fileSystemRepresentation, 0755);
		target = [NSURL fileURLWithPath:scriptPath];
	}
	else
		target = [NSURL fileURLWithPath:dir];

	NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
	cfg.activates = YES;
	NSString *cmdText = launchCommand ?: @"%COMSPEC%";
	[ws openURLs:@[ target ] withApplicationAtURL:terminalURL configuration:cfg
		completionHandler:^(NSRunningApplication *app, NSError *error) {
			(void)app;
			if (!error)
				return;
			dispatch_async(dispatch_get_main_queue(), ^{
				// The reference prepends GetLastErrorAsString() — the native
				// error description takes its place, missing separator
				// included (the reference's own layout bug, kept verbatim).
				[self messageBoxOk:[NSString stringWithFormat:
					@"%@An attempt was made to execute the below command."
					"\n----------------------------------------------------------"
					"\nCommand: %@"
					"\nArguments: "
					"\nError Code: %ld"
					"\n----------------------------------------------------------",
					error.localizedDescription ?: @"", cmdText, (long)error.code]
				              title:@"ShellExecute - ERROR"];
			});
		}];
}

// Explorer here (fileBrowser.cpp:852-877) — a directory opens in Finder
// (ShellExecute "explore"), a file is revealed (openInExplorerAndSelect), the
// parent opened on the ERROR_FILE_NOT_FOUND fallback.
- (void)revealPathInFinder:(const std::wstring &)path
{
	// fileBrowser.cpp:859 fs::is_directory -> the POSIX directory test.
	const bool isFolder = nppDoesDirectoryExist(path.c_str());
	NSString *nsPath = NppNSStringFromW(path);
	if (isFolder)
	{
		[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:nsPath]];
	}
	else
	{
		if ([[NSFileManager defaultManager] fileExistsAtPath:nsPath])
			[NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:nsPath] ]];
		else
		{
			NSString *parent = nsPath.stringByDeletingLastPathComponent;
			if (parent.length && [[NSFileManager defaultManager] fileExistsAtPath:parent])
				[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:parent]];
		}
	}
}

// CMD here (fileBrowser.cpp:879-894) — Terminal.app at the directory.
- (void)openShellInDirectory:(const std::wstring &)dir
{
	[self nppOpenShellInDir:NppNSStringFromW(dir) launchCommand:nil];
}

// PowerShell here (fileBrowser.cpp:895-917) — the registry "Path" lookup maps
// to the pwsh probe (NppFindPwsh); a miss is the reference's early return
// (no-op, no box).
- (void)openPowerShellInDirectory:(const std::wstring &)dir
{
	NSString *psPath = NppFindPwsh();
	if (psPath.length == 0)
		return;   // the reference returns when the registry value is not found
	[self nppOpenShellInDir:NppNSStringFromW(dir) launchCommand:psPath];
}

// Find in Files (fileBrowser.cpp:938-944 → NPPM_LAUNCHFINDINFILESDLG): open the
// FiF tab and set its directory field (setFindReplaceFolderFilter).
- (void)findInFilesInDirectory:(const std::wstring &)dir
{
	[_findDialog doDialog:FINDINFILES_DLG toShow:YES];
	[_findDialog setSearchTextWithSettings];
	[_findDialog setFindInFilesDirFilter:dir.c_str() filters:nullptr];
}

// The addRootFolder guard box (fileBrowser.cpp:1087-1093) — the reference's
// messageBox("FolderAsWorspaceSubfolderExists", ...) with the $STR_REPLACE$
// substitution and the (misspelled) title, verbatim.
- (void)messageBoxSubfolderExists:(const std::wstring &)folderPath
{
	// english.xml FolderAsWorspaceSubfolderExists (the misspelled key is the
	// reference's; the body carries $STR_REPLACE$ = the folder path).
	NSString *text = [NSString stringWithFormat:
		@"A sub-folder of the folder you want to add exists.\r"
		@"Please remove its root from the panel before you add folder \"%@\".",
		NppNSStringFromW(folderPath)];
	if (self.subfolderExistsHandler)
	{
		// PORT SEAM (Phase-47 suite) — the box is not shown; addRootFolder still
		// returns without adding the root, exactly like the modal path.
		self.subfolderExistsHandler(text, @"Folder as Workspace adding folder problem");
		return;
	}
	[self messageBoxOk:text title:@"Folder as Workspace adding folder problem"];
}

// folderBrowser (Common.cpp:226) — the reference's CustomFileDialog folder
// picker (title = the caller's string, no edit-control seed here, so no initial
// directory). Tier-3: the native directory chooser, the same mapping the Find
// in Files "Browse…" button uses (NppFindDialog.mm browseFolderClicked:).
- (std::wstring)folderBrowserWithTitle:(NSString *)title
{
	// Tier-3: CustomFileDialog::pickFolder -> NSOpenPanel in directories-only
	// mode (the Find in Files "Browse…" button's mapping, NppFindDialog.mm:
	// browseFolderClicked:). The reference's edit-control seed / write-back
	// (outputCtrlID) is unused by these callers.
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseDirectories:YES];
	[panel setCanChooseFiles:NO];
	[panel setAllowsMultipleSelection:NO];
	[panel setCanCreateDirectories:YES];
	[panel setMessage:title];
	if ([panel runModal] != NSModalResponseOK || panel.URL.path.length == 0)
		return std::wstring();   // pickFolder()'s empty result on cancel
	return string2wstring(std::string(panel.URL.path.UTF8String ?: ""));
}

// NPPM_GETFILENAMEATCURSOR (NppBigSwitch.cpp:1150-1208) — verbatim: the
// selected text (or the word under the caret when empty), kept when it
// contains a slash; else the enclosing token of the current line between the
// reference's start/end delimiter sets.
- (NSString *)filenameAtCursor
{	NppEditorView *ev = _viewManager.editView;
	NSString *str = [ev getSelectedTextToNSString:YES selCharNumber:nil];

	bool hasSlash = false;
	for (NSUInteger i = 0; i < str.length; ++i)
	{
		unichar c = [str characterAtIndex:i];
		if (c == L'\\' || c == L'/')
		{
			hasSlash = true;
			break;
		}
	}
	if (!hasSlash)
	{
		// it's not a full file name so try to find the beginning and ending
		// of it (the reference works on its MAX_PATH line buffer, reading
		// past the text as NULs — the NSString bounds checks below are the
		// same behavior with real bounds).
		const size_t lineNumber = (size_t)[ev getCurrentLineNumber];
		const intptr_t col = [ev execute:SCI_GETCURRENTPOS] - [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lineNumber];
		std::wstring strLine = [ev getLine:lineNumber];

		// find the start
		intptr_t start = col;
		const wchar_t *delimiters = L" \t[(\"<>";
		while (start > 0 && (start >= (intptr_t)strLine.size() ||
		                     ::wcschr(delimiters, strLine[(size_t)start]) == nullptr))
			start--;

		if (start < (intptr_t)strLine.size() && ::wcschr(delimiters, strLine[(size_t)start]) != nullptr)
			start++;

		// find the end
		intptr_t end = col;
		delimiters = L" \t:()[]<>\"\r\n";
		while (end < (intptr_t)strLine.size() && strLine[(size_t)end] != 0 &&
		       ::wcschr(delimiters, strLine[(size_t)end]) == nullptr)
			end++;

		const size_t fromPos = std::min<size_t>(std::max<intptr_t>(start, 0), strLine.size());
		const size_t toPos = std::min<size_t>(std::max<intptr_t>(end, (intptr_t)fromPos), strLine.size());
		str = NppNSStringFromW(strLine.substr(fromPos, toPos - fromPos));	// lstrcpyn semantics
	}
	return str;
}

- (void)openSelectedPathToEdit:(BOOL)toEdit
{
	// NppCommands.cpp:761-843 — verbatim flow.
	NppEditorView *ev = _viewManager.editView;
	if ([ev execute:SCI_GETSELECTIONS] != 1) // Multi-Selection || Column mode || no selection
		return;

	NSString *currentWord = [self filenameAtCursor];
	std::wstring fullTargetPath = string2wstring(std::string([nppExpandEnvironmentStrings(currentWord) UTF8String]));

	if (!nppDoesPathExist(fullTargetPath.c_str()))
	{
		// Concatenate relative path — NPPM_GETCURRENTDIRECTORY
		// (PathRemoveFileSpec on the buffer path). An untitled buffer gives
		// the empty string; the reference would then build "\word" (a
		// drive-root path that never resolves — the box below). The port
		// keeps the word as-is in that case: same observable outcome (the
		// path does not exist), without inventing a root-relative path.
		Buffer *buf = [ev getCurrentBuffer];
		const wchar_t *fullPath = buf->getFullPathName();
		std::wstring currentDir = (fullPath && *fullPath)
			? string2wstring(std::string(NppNSStringFromW(fullPath).stringByDeletingLastPathComponent.UTF8String))
			: std::wstring();
		if (!currentDir.empty())
		{
			fullTargetPath = currentDir;
			fullTargetPath += L'/';
			fullTargetPath += string2wstring(std::string([currentWord UTF8String]));
		}
	}

	if (!toEdit)
	{
		// IDM_EDIT_OPENSELECTEDFILEFOLDERINEXPLORER — doesPathExist gate.
		if (!nppDoesPathExist(fullTargetPath.c_str()))
		{
			// FilePathNotFoundWarning — verbatim text.
			[self messageBoxOk:@"The path you're trying to open doesn't exist." title:@"Open Path"];
			return;
		}

		// canonicalPath.lexically_normal() -> NSString standardizedPath.
		NSString *canonicalPath = NppNSStringFromW(fullTargetPath).stringByStandardizingPath;
		if ([[NSFileManager defaultManager] fileExistsAtPath:canonicalPath])
			[NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:canonicalPath] ]];
		else
		{
			NSString *parent = canonicalPath.stringByDeletingLastPathComponent;
			if (parent.length && [[NSFileManager defaultManager] fileExistsAtPath:parent])
				[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:parent]];
		}
	}
	else
	{
		// IDM_EDIT_OPENSELECTEDFILETOEDIT — doesFileExist gate (a directory
		// selection is NOT enough here, unlike the folder variant).
		if (!nppDoesFileExist(fullTargetPath.c_str()))
		{
			// FilePathNotFoundWarning — same box as the folder variant.
			[self messageBoxOk:@"The path you're trying to open doesn't exist." title:@"Open Path"];
			return;
		}

		// The reference ShellExecutes a second notepad++.exe instance with
		// the quoted path (NppCommands.cpp:836-840). Tier-3: single-instance
		// app model (multi-instance is Tier-4) — doOpen + switchToFile in
		// this instance (the new instance would display the file; the
		// switchToFile is the fileOpen tail, NppIO.cpp:2410-2413).
		BufferID opened = [self doOpen:fullTargetPath];
		if (opened != BUFFER_INVALID)
			[_viewManager switchToFile:opened];
	}
}

// NppCommands.cpp:845-886 — the engine URL table, verbatim (the se_bing
// branch sharing the DuckDuckGo URL is the reference's own quirk, kept).
- (NSString *)searchEngineUrlForWord:(NSString *)word
{
	const NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	std::wstring url;
	if (nppGUI._searchEngineChoice == NppGUI::se_custom)
	{
		url = nppGUI._searchEngineCustom;
		url.erase(std::remove_if(url.begin(), url.end(), [](wchar_t x) { return std::iswspace(x) != 0; }),
		          url.end());

		auto httpPos = url.find(L"http://");
		auto httpsPos = url.find(L"https://");

		if (url.empty() || (httpPos != 0 && httpsPos != 0)) // if string is not a url (for launching only browser)
			url = L"https://www.google.com/search?q=$(CURRENT_WORD)";
	}
	else if (nppGUI._searchEngineChoice == NppGUI::se_duckDuckGo || nppGUI._searchEngineChoice == NppGUI::se_bing)
		url = L"https://duckduckgo.com/?q=$(CURRENT_WORD)";
	else if (nppGUI._searchEngineChoice == NppGUI::se_google)
		url = L"https://www.google.com/search?q=$(CURRENT_WORD)";
	else if (nppGUI._searchEngineChoice == NppGUI::se_yahoo)
		url = L"https://search.yahoo.com/search?q=$(CURRENT_WORD)";
	else if (nppGUI._searchEngineChoice == NppGUI::se_stackoverflow)
		url = L"https://stackoverflow.com/search?q=$(CURRENT_WORD)";

	// $(CURRENT_WORD) — NPPM_GETCURRENTWORD (NppBigSwitch.cpp:1120-1124 =
	// the selection or the caret word). Tier-3: the word is percent-encoded
	// (ShellExecute passed it raw and the browser tolerated spaces; NSURL
	// would reject them).
	NSMutableString *urlStr = [NSMutableString stringWithString:NppNSStringFromW(url)];
	NSString *encoded = [word stringByAddingPercentEncodingWithAllowedCharacters:
		[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"]]
		?: @"";
	[urlStr replaceOccurrencesOfString:@"$(CURRENT_WORD)" withString:encoded options:0 range: NSMakeRange(0, urlStr.length)];
	return urlStr;
}

// Notepad_plus.cpp:9385-9460 changedHistoryGoTo — verbatim marker scan.
- (void)changedHistoryGoTo:(NSInteger)idGoTo
{
	NppEditorView *ev = _viewManager.editView;

	int mask = (1 << SC_MARKNUM_HISTORY_REVERTED_TO_ORIGIN) |
	           (1 << SC_MARKNUM_HISTORY_SAVED) |
	           (1 << SC_MARKNUM_HISTORY_MODIFIED) |
	           (1 << SC_MARKNUM_HISTORY_REVERTED_TO_MODIFIED);

	intptr_t line = -1;
	intptr_t blockIndicator = [ev getCurrentLineNumber];
	intptr_t lastLine = [ev execute:SCI_GETLINECOUNT];

	if (idGoTo == IDM_SEARCH_CHANGED_NEXT)		// Next.
	{
		intptr_t currentLine = blockIndicator;

		// Start from currentLine (not currentLine + 1) in case currentLine is not-changed and the next line IS changed. lastLine is at least *1*.
		for (intptr_t i = currentLine; i < lastLine; i++)
		{
			if ([ev execute:SCI_MARKERGET withW:(uptr_t)i] & mask)
			{
				if (i != blockIndicator)		// Changed-line found in a different block.
				{
					line = i;
					break;
				}
				else
				{
					blockIndicator++;
				}
			}
		}

		if (line == -1)		// Wrap around.
		{
			intptr_t endRange = currentLine + 1;		//	"+ 1": currentLine might be *0*.
			for (intptr_t i = 0; i < endRange; i++)
			{
				if ([ev execute:SCI_MARKERGET withW:(uptr_t)i] & mask)
				{
					line = i;
					break;
				}
			}
		}
	}
	else	// Prev.
	{
		while (true)
		{
			line = [ev execute:SCI_MARKERPREVIOUS withW:(uptr_t)blockIndicator withL:mask];
			// "line == -1": no changed-line found. "line != blockIndicator": changed-line found in a different block.
			if (line == -1 || line != blockIndicator)
				break;
			else
				blockIndicator--;
		}

		if (line == -1)	// Wrap around.
		{
			line = [ev execute:SCI_MARKERPREVIOUS withW:(uptr_t)(lastLine - 1) withL:mask];
		}
	}

	if (line != -1)
	{
		[ev execute:SCI_ENSUREVISIBLEENFORCEPOLICY withW:(uptr_t)line];
		[ev execute:SCI_GOTOLINE withW:(uptr_t)line];
	}
	else
	{
		bool isSilent = nppAppDefaults()._muteSounds;

		if (!isSilent)
			NSBeep();	// ::MessageBeep(MB_ICONEXCLAMATION)
	}
}

// Notepad_plus.cpp:9355-9382 clearChangesHistory — EMPTYUNDOBUFFER + the
// SETCHANGEHISTORY off/on pair re-arms Scintilla's modify-number bookkeeping
// (the markers repaint empty). The other view's redraw() prevents the cloned
// document glitch.
- (void)clearChangesHistory:(int)iView
{
	NppEditorView *ev = [_viewManager editViewForView:(iView == SUB_VIEW ? SUB_VIEW : MAIN_VIEW)]
		?: _viewManager.editView;

	const intptr_t pos = [ev execute:SCI_GETCURRENTPOS];
	const intptr_t chFlags = [ev execute:SCI_GETCHANGEHISTORY];

	[ev execute:SCI_EMPTYUNDOBUFFER];
	[ev execute:SCI_SETCHANGEHISTORY withW:SC_CHANGE_HISTORY_DISABLED];
	[ev execute:SCI_SETCHANGEHISTORY withW:(uptr_t)chFlags];
	[ev execute:SCI_GOTOPOS withW:(uptr_t)pos];

	// checkUndoState() — the port's undo/redo enablement refreshes through
	// the AppKit validation hook on the next menu open (its Phase-16 note).

	NppEditorView *other = [_viewManager editViewForView:(iView == MAIN_VIEW ? SUB_VIEW : MAIN_VIEW)];
	[other setNeedsDisplay:YES];	// pAnotherView->redraw() — cloned-document glitch guard
}

// MISC/Common/SortLocale.cpp:28-318 — the locale-aware line sort. The
// LCMapStringEx(LCMAP_SORTKEY|...) key bytes become precomputed
// CFStringCompareWithOptionsAndLocale comparisons (Tier-3 — same total
// order the sort keys encode: localized, case-insensitive, digits-as-
// numbers); everything else — range collection, missingEOL/EOL handling,
// stable_sort, write-back, selection restore, the Result strings — is
// verbatim.
- (void)sortLinesLocale:(NSInteger)cmdID
{
	const bool descending = cmdID == IDM_EDIT_SORTLINES_LOCALE_DESCENDING;
	NppEditorView *ev = _viewManager.editView;

	// SortLocale defaults (SortLocale.h:33-37): localeName empty (user
	// default — CFLocaleCopyCurrent), caseSensitive false (→
	// LINGUISTIC_IGNORECASE), digitsAsNumbers true (→ SORT_DIGITSASNUMBERS),
	// diacritics and symbols respected (no ignore flags).
	CFLocaleRef userLocale = CFLocaleCopyCurrent();
	const CFOptionFlags compareOpts = kCFCompareLocalized | kCFCompareCaseInsensitive | kCFCompareNumerically;

	// SortLocale.cpp:20-23 Result set; dispatch (NppCommands.cpp:1075) shows
	// a box only for a non-zero status — sortNothing (status 0) stays silent.
	struct Result { NSInteger status; NSString *message; bool isError; };
	const Result sortNothing{ 0, @"Nothing to sort.", false };
	const Result warnMultiple{ 1, @"Sorting multiple selections is not supported.", false };
	const Result errorUnknown{ 2, @"The reason the sort failed cannot be determined.", true };
	Result outcome{ 0, nil, false };

	intptr_t lines = 0, startPos = 0, topLine = 0, endPos = 0, bottomLine = 0;
	bool rectangular = false;
	bool noselection = false;
	bool forward = true;
	bool missingEOL = false;

	// Set:
	//    rectangular = true for rectangular and thin selections; false all other times
	//    noselection = true if nothing was selected; false all other times
	//    forward = false if caret is less than anchor; true all other times
	//    missingEOL = true if selection ends includes last line of document with no terminating line ending; otherwise false
	//    topLine and bottomLine = line indices to be sorted, bottomLine included
	//    startPos and endPos = text range of all lines to be sorted, endPos not included
	//    lines = number of lines to be sorted
	switch ([ev execute:SCI_GETSELECTIONMODE])
	{
		case SC_SEL_THIN :
		case SC_SEL_RECTANGLE:
			lines = [ev execute:SCI_GETSELECTIONS];
			if (lines < 2) { outcome = sortNothing; break; }
			if ([ev execute:SCI_GETSELECTIONEMPTY]) noselection = true;
			rectangular = true;
			{
				intptr_t rsa = [ev execute:SCI_GETRECTANGULARSELECTIONANCHOR];
				intptr_t rsc = [ev execute:SCI_GETRECTANGULARSELECTIONCARET];
				forward = rsc > rsa;
				topLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)(forward ? rsa : rsc)];
				bottomLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)(forward ? rsc : rsa)];
			}
			startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)topLine];
			if (bottomLine == [ev execute:SCI_GETLINECOUNT] - 1)  // selection ends on last line of document
			{
				endPos = [ev execute:SCI_GETLENGTH];
				missingEOL = true;
			}
			else
			{
				endPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(bottomLine + 1)];
			}
			break;

		default:
			if ([ev execute:SCI_GETSELECTIONS] != 1) { outcome = warnMultiple; break; }
			intptr_t anchor = [ev execute:SCI_GETANCHOR];
			intptr_t caret = [ev execute:SCI_GETCURRENTPOS];
			if (anchor == caret)
			{
				noselection = true;
				topLine = startPos = 0;
				bottomLine = [ev execute:SCI_GETLINECOUNT] - 1;
				endPos = [ev execute:SCI_GETLENGTH];
				if ([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)bottomLine] == endPos)  // last line is empty; don't sort it
					bottomLine--;
				else  // last line of document is not empty (no line ending)
					missingEOL = true;
			}
			else
			{
				forward = anchor < caret;
				topLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)(forward ? anchor : caret)];
				startPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)topLine];
				endPos = forward ? caret : anchor;
				bottomLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];
				if ([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)bottomLine] == endPos)  // selection ends at beginning of a line
				{
					bottomLine--;
				}
				else if (bottomLine == [ev execute:SCI_GETLINECOUNT] - 1)  // selection ends in last line of document, with no line ending
				{
					missingEOL = true;
					endPos = [ev execute:SCI_GETLENGTH];
				}
				else  // move end position to include line ending
				{
					endPos = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(bottomLine + 1)];
				}
			}
			lines = bottomLine - topLine + 1;
			if (lines < 2) { outcome = sortNothing; break; }
	}

	if (outcome.message)
	{
		// NppCommands.cpp:1075-1080 — nativeLangSpeaker.messageBox of the
		// Result only when result.status != 0 (sortNothing returns quietly);
		// title "Sort not performed" for the warning, "Sort Failed" for
		// errors.
		if (outcome.status != 0)
			[self messageBoxSortResult:outcome.message error:outcome.isError];
		CFRelease(userLocale);
		return;
	}

	// Extensive memory allocation which follows is enclosed in a try block, so
	// failures can be intercepted (SortLocale.cpp:124-274). No changes are
	// made to the Scintilla document within the try block.
	std::string sortedText;
	intptr_t cpAnchor = 0, cpCaret = 0, vsAnchor = 0, vsCaret = 0, lnCaret = 0;
	try {
		struct SortLine {
			NSString *key = nil;		// Tier-3 stand-in for the LCMapStringEx key bytes
			std::string content;
			intptr_t index = 0;
			bool appendEOL = false;
		};
		std::vector<SortLine> sortLines((size_t)lines);
		if (missingEOL) sortLines.back().appendEOL = true;

		intptr_t cpNextLine = endPos;
		for (intptr_t n = lines - 1; n >= 0; --n)
		{
			SortLine& sl = sortLines[(size_t)n];
			intptr_t lineStart = 0, keyStart = 0, keyLength = 0;
			if (rectangular)
			{
				sl.index = forward ? n : lines - 1 - n;
				lineStart = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(topLine + n)];
				keyStart = [ev execute:SCI_GETSELECTIONNSTART withW:(uptr_t)sl.index];
				keyLength =
					(noselection ? [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)(topLine + n)]
					             : [ev execute:SCI_GETSELECTIONNEND withW:(uptr_t)sl.index])
					- keyStart;
			}
			else
			{
				sl.index = n;
				lineStart = keyStart = [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(topLine + n)];
				keyLength = [ev execute:SCI_GETLINEENDPOSITION withW:(uptr_t)(topLine + n)] - keyStart;
			}
			const intptr_t lineLength = cpNextLine - lineStart;
			cpNextLine = lineStart;

			std::wstring contentW = [ev getGenericTextAsString:(size_t)lineStart end:(size_t)(lineStart + lineLength)];
			sl.content = wstring2string(contentW);
			std::wstring keyW = [ev getGenericTextAsString:(size_t)keyStart end:(size_t)(keyStart + keyLength)];
			if (!keyW.empty())
				sl.key = NppNSStringFromW(keyW);
		}

		std::string docEOL;
		if (missingEOL)
		{
			intptr_t eolMode = [ev execute:SCI_GETEOLMODE];
			docEOL = eolMode == SC_EOL_CR ? "\r" : eolMode == SC_EOL_LF ? "\n" : "\r\n";
		}

		// Tier-3 comparator: CFStringCompareWithOptionsAndLocale (localized,
		// case-insensitive, digits-as-numbers) replaces the byte-wise
		// LCMapStringEx sort-key compare; stable_sort keeps the reference's
		// tie order.
		auto keyLess = [compareOpts, userLocale](const SortLine& a, const SortLine& b) {
			if (!a.key)
				return b.key != nil;
			if (!b.key)
				return false;
			CFComparisonResult r = CFStringCompareWithOptionsAndLocale((__bridge CFStringRef)a.key,
			                                                           (__bridge CFStringRef)b.key,
			                                                           CFRangeMake(0, (CFIndex)a.key.length),
			                                                           compareOpts, userLocale);
			return r == kCFCompareLessThan;
		};
		if (descending)
			std::stable_sort(sortLines.begin(), sortLines.end(), [keyLess](const SortLine& a, const SortLine& b) { return keyLess(b, a); });
		else
			std::stable_sort(sortLines.begin(), sortLines.end(), keyLess);

		sortedText.reserve((size_t)(endPos - startPos) + docEOL.length());
		for (SortLine& sl : sortLines)
		{
			sortedText.append(sl.content);
			if (sl.appendEOL) sortedText.append(docEOL);
		}

		if (missingEOL)  // if we added a line ending, remove line ending from last line of sorted text
		{
			if (sortedText.back() == '\n') sortedText.pop_back();
			if (sortedText.back() == '\r') sortedText.pop_back();
		}

		// Before updating Scintilla, get information we will need to restore the selection (as best we can)
		if (rectangular)
		{
			intptr_t ixTop = sortLines.front().index;
			intptr_t ixBottom = sortLines.back().index;
			intptr_t ixAnchor = forward ? ixTop : ixBottom;
			intptr_t ixCaret = forward ? ixBottom : ixTop;
			cpAnchor = [ev execute:SCI_GETSELECTIONNANCHOR withW:(uptr_t)ixAnchor];
			vsAnchor = [ev execute:SCI_GETSELECTIONNANCHORVIRTUALSPACE withW:(uptr_t)ixAnchor];
			cpCaret = [ev execute:SCI_GETSELECTIONNCARET withW:(uptr_t)ixCaret];
			vsCaret = [ev execute:SCI_GETSELECTIONNCARETVIRTUALSPACE withW:(uptr_t)ixCaret];
			cpAnchor -= [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)cpAnchor]];
			cpCaret -= [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)[ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)cpCaret]];
		}
		else if (noselection)
		{
			cpCaret = [ev execute:SCI_GETCURRENTPOS];
			lnCaret = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)cpCaret];
			cpCaret -= [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lnCaret];
			for (intptr_t n = 0; n < lines; ++n) if (sortLines[(size_t)n].index == lnCaret)
			{
				lnCaret = n;
				break;
			}
		}
	}
	catch (const std::exception& e)
	{
		// SortLocale.cpp:256-269 — { MB_ICONERROR, "SortLocaleExcept", what() },
		// errorUnknown when what() carries nothing.
		const char *what = e.what();
		outcome = (what && *what)
			? Result{ 2, [NSString stringWithUTF8String:what], true }
			: errorUnknown;
	}
	catch (...)
	{
		outcome = errorUnknown;
	}

	if (outcome.message)
	{
		if (outcome.status != 0)
			[self messageBoxSortResult:outcome.message error:outcome.isError];
		CFRelease(userLocale);
		return;
	}

	// Update Scintilla and restore position or selection
	[ev execute:SCI_SETTARGETRANGE withW:(uptr_t)startPos withL:(sptr_t)endPos];
	[ev execute:SCI_SETSTATUS withW:0];
	[ev execute:SCI_REPLACETARGET withW:(uptr_t)sortedText.length() withL:(sptr_t)sortedText.data()];
	int replaceStatus = (int)[ev execute:SCI_GETSTATUS];
	[ev execute:SCI_SETSTATUS withW:0];
	if (replaceStatus != SC_STATUS_OK && replaceStatus < SC_STATUS_WARN_START)
	{
		// SortLocale.cpp:283-298 — the two Scintilla failure messages take
		// the exception Result path ("SortLocaleExcept"); the WM_SETREDRAW
		// hang-guard is Tier-4 (no Win32 redraw queue).
		outcome = { 2, [NSString stringWithUTF8String:replaceStatus == SC_STATUS_BADALLOC
			? "Scintilla ran out of memory while updating the document."
			: "Scintilla was unable to update the document."], true };
	}

	CFRelease(userLocale);

	if (outcome.message)
	{
		[self messageBoxSortResult:outcome.message error:outcome.isError];
		return;
	}

	if (rectangular)
	{
		cpAnchor += [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(forward ? topLine : bottomLine)];
		cpCaret += [ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)(forward ? bottomLine : topLine)];
		[ev execute:SCI_SETRECTANGULARSELECTIONANCHOR withW:(uptr_t)cpAnchor];
		[ev execute:SCI_SETRECTANGULARSELECTIONCARET withW:(uptr_t)cpCaret];
		[ev execute:SCI_SETRECTANGULARSELECTIONANCHORVIRTUALSPACE withW:(uptr_t)vsAnchor];
		[ev execute:SCI_SETRECTANGULARSELECTIONCARETVIRTUALSPACE withW:(uptr_t)vsCaret];
	}
	else if (noselection)
		[ev execute:SCI_GOTOPOS withW:(uptr_t)([ev execute:SCI_POSITIONFROMLINE withW:(uptr_t)lnCaret] + cpCaret)];
	else if (forward)
		[ev execute:SCI_SETSEL withW:(uptr_t)[ev execute:SCI_GETTARGETSTART] withL:(sptr_t)[ev execute:SCI_GETTARGETEND]];
	else
		[ev execute:SCI_SETSEL withW:(uptr_t)[ev execute:SCI_GETTARGETEND] withL:(sptr_t)[ev execute:SCI_GETTARGETSTART]];
}

- (void)messageBoxSortResult:(NSString *)message error:(BOOL)isError
{
	// NppCommands.cpp:1075-1080 — result.status | MB_OK | MB_APPLMODAL;
	// the tagName ("SortLocaleNothing"/"SortLocaleMultiple"/
	// "SortLocaleExcept"/"SortLocaleUnknown") is the localization key and
	// lands with Phase 61.
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = isError ? @"Sort Failed" : @"Sort not performed";
	alert.informativeText = message;
	if (isError)
		alert.alertStyle = NSAlertStyleCritical;	// MB_ICONERROR
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
}

// ScintillaEditView.cpp:2899 searchInTarget — verbatim (a reversed target
// range is the backward search).
static intptr_t nppSearchInTarget(NppEditorView *ev, const std::string_view &text2Find, size_t fromPos, size_t toPos)
{
	[ev execute:SCI_SETTARGETRANGE withW:fromPos withL:(sptr_t)toPos];
	return [ev execute:SCI_SEARCHINTARGET withW:text2Find.length() withL:(sptr_t)text2Find.data()];
}

// ScintillaEditView.cpp getGenericText(char*, len, from, to) — read the
// [from,to) bytes into the buffer (comment symbols are ASCII; the UTF-8
// round trip is identity for them).
static void nppGetGenericTextBytes(NppEditorView *ev, char *buf, int bufLen, intptr_t from, intptr_t to)
{
	buf[0] = '\0';
	if (from < 0 || to <= from)
		return;
	std::string a = wstring2string([ev getGenericTextAsString:(size_t)from end:(size_t)to]);
	const size_t n = std::min<size_t>(a.size(), (size_t)(bufLen - 1));
	::memcpy(buf, a.data(), n);
	buf[n] = '\0';
}

// Notepad_plus.cpp:9014-9223 undoStreamComment — verbatim. The flexible
// multi-level stream uncomment: each pass of the do/while peels one
// stream-comment pair found around the selection start, around the
// selection end, or inside the selection, until none is left.
- (BOOL)undoStreamComment:(BOOL)tryBlockComment
{
	const char *commentStart = nullptr;
	const char *commentEnd = nullptr;
	const char *commentLineSymbol = nullptr;

	bool retVal = false;

	NppEditorView *ev = _viewManager.editView;
	Buffer *buf = [ev getCurrentBuffer];
	//-- Avoid side-effects (e.g. cursor moves number of comment-characters) when file is read-only.
	if (buf->isReadOnly())
		return false;
	// L_USER pulls its symbols from the UDL keyword list — joins the user-
	// defined phase (39), same gate as doStreamComment (its :6271 note).
	if (buf->getLangType() == L_USER)
		return false;

	commentLineSymbol = buf->getCommentLineSymbol();
	commentStart = buf->getCommentStart();
	commentEnd = buf->getCommentEnd();

	// BlockToStreamComment: If there is no stream-comment symbol and we came not from doBlockComment, try the block comment:
	if (!commentStart || !commentStart[0] || !commentEnd || !commentEnd[0])
	{
		if (commentLineSymbol && commentLineSymbol[0] && tryBlockComment)
			return [self doBlockComment:cm_uncomment];
		else
			return false;
	}

	std::string start_comment(commentStart);
	std::string end_comment(commentEnd);
	std::string white_space(" ");
	size_t start_comment_length = start_comment.length();
	size_t end_comment_length = end_comment.length();

	[ev execute:SCI_BEGINUNDOACTION];

	// do as long as stream-comments are within selection
	do
	{
		intptr_t selectionStart = [ev execute:SCI_GETSELECTIONSTART];
		intptr_t selectionEnd = [ev execute:SCI_GETSELECTIONEND];
		intptr_t caretPosition = [ev execute:SCI_GETCURRENTPOS];
		intptr_t docLength = [ev execute:SCI_GETLENGTH];

		// checking if caret is located in _beginning_ of selected block
		bool move_caret = caretPosition < selectionEnd;

		//-- Note: The caretPosition is either at selectionEnd or at selectionStart!! selectionStart is always before (smaller) than selectionEnd!!

		//-- First, search all start_comment and end_comment before and after the selectionStart and selectionEnd position.
		const int iSelStart = 0, iSelEnd = 1;
		const size_t N_CMNT = 2;
		intptr_t posStartCommentBefore[N_CMNT], posEndCommentBefore[N_CMNT], posStartCommentAfter[N_CMNT], posEndCommentAfter[N_CMNT];
		bool blnStartCommentBefore[N_CMNT], blnEndCommentBefore[N_CMNT], blnStartCommentAfter[N_CMNT], blnEndCommentAfter[N_CMNT];
		intptr_t posStartComment = -1, posEndComment = -1;
		intptr_t selectionStartMove = 0, selectionEndMove = 0;

		//-- Directly use Scintilla-Functions
		//   rather than _findReplaceDlg.processFindNext()which does not return the find-position and is not quiet!
		const int flags = SCFIND_WORDSTART;
		[ev execute:SCI_SETSEARCHFLAGS withW:(uptr_t)flags];
		//-- Find all start- and end-comments before and after the selectionStart position.
		//-- Direction DIR_UP ---
		posStartCommentBefore[iSelStart] = nppSearchInTarget(ev, start_comment, (size_t)selectionStart, 0);
		(posStartCommentBefore[iSelStart] == -1 ? blnStartCommentBefore[iSelStart] = false : blnStartCommentBefore[iSelStart] = true);
		posEndCommentBefore[iSelStart] = nppSearchInTarget(ev, end_comment, (size_t)selectionStart, 0);
		(posEndCommentBefore[iSelStart] == -1 ? blnEndCommentBefore[iSelStart] = false : blnEndCommentBefore[iSelStart] = true);
		//-- Direction DIR_DOWN ---
		posStartCommentAfter[iSelStart] = nppSearchInTarget(ev, start_comment, (size_t)selectionStart, (size_t)docLength);
		(posStartCommentAfter[iSelStart] == -1 ? blnStartCommentAfter[iSelStart] = false : blnStartCommentAfter[iSelStart] = true);
		posEndCommentAfter[iSelStart] = nppSearchInTarget(ev, end_comment, (size_t)selectionStart, (size_t)docLength);
		(posEndCommentAfter[iSelStart] == -1 ? blnEndCommentAfter[iSelStart] = false : blnEndCommentAfter[iSelStart] = true);

		//-- Check, if selectionStart or selectionEnd is within a stream comment -----
		//   or if the selection includes a complete stream-comment!! ----------------

		//-- First, check if there is a stream-comment around the selectionStart position:
		if ((blnStartCommentBefore[iSelStart] && blnEndCommentAfter[iSelStart])
			&& (!blnEndCommentBefore[iSelStart] || (posStartCommentBefore[iSelStart] >= posEndCommentBefore[iSelStart]))
			&& (!blnStartCommentAfter[iSelStart] || (posEndCommentAfter[iSelStart] <= posStartCommentAfter[iSelStart])))
		{
			posStartComment = posStartCommentBefore[iSelStart];
			posEndComment = posEndCommentAfter[iSelStart];
		}
		else //-- Second, check if there is a stream-comment around the selectionEnd position:
		{
			//-- Find all start- and end-comments before and after the selectionEnd position.
			//-- Direction DIR_UP ---
			posStartCommentBefore[iSelEnd] = nppSearchInTarget(ev, start_comment, (size_t)selectionEnd, 0);
			(posStartCommentBefore[iSelEnd] == -1 ? blnStartCommentBefore[iSelEnd] = false : blnStartCommentBefore[iSelEnd] = true);
			posEndCommentBefore[iSelEnd] = nppSearchInTarget(ev, end_comment, (size_t)selectionEnd, 0);
			(posEndCommentBefore[iSelEnd] == -1 ? blnEndCommentBefore[iSelEnd] = false : blnEndCommentBefore[iSelEnd] = true);
			//-- Direction DIR_DOWN ---
			posStartCommentAfter[iSelEnd] = nppSearchInTarget(ev, start_comment, (size_t)selectionEnd, (size_t)docLength);
			(posStartCommentAfter[iSelEnd] == -1 ? blnStartCommentAfter[iSelEnd] = false : blnStartCommentAfter[iSelEnd] = true);
			posEndCommentAfter[iSelEnd] = nppSearchInTarget(ev, end_comment, (size_t)selectionEnd, (size_t)docLength);
			(posEndCommentAfter[iSelEnd] == -1 ? blnEndCommentAfter[iSelEnd] = false : blnEndCommentAfter[iSelEnd] = true);

			if ((blnStartCommentBefore[iSelEnd] && blnEndCommentAfter[iSelEnd])
				&& (!blnEndCommentBefore[iSelEnd] || (posStartCommentBefore[iSelEnd] >= posEndCommentBefore[iSelEnd]))
				&& (!blnStartCommentAfter[iSelEnd] || (posEndCommentAfter[iSelEnd] <= posStartCommentAfter[iSelEnd])))
			{
				posStartComment = posStartCommentBefore[iSelEnd];
				posEndComment = posEndCommentAfter[iSelEnd];
			}
			//-- Third, check if there is a stream-comment within the selected area:
			else if ((blnStartCommentAfter[iSelStart] && (posStartCommentAfter[iSelStart] < selectionEnd))
				&& (blnEndCommentBefore[iSelEnd] && (posEndCommentBefore[iSelEnd] > selectionStart)))
			{
				//-- If there are more than one stream-comment within the selection, take the first one after selectionStart!!
				posStartComment = posStartCommentAfter[iSelStart];
				posEndComment = posEndCommentAfter[iSelStart];
			}
			//-- Finally, if there is no stream-comment, return
			else
			{
				[ev execute:SCI_ENDUNDOACTION];
				return retVal ? YES : NO;
			}
		}

		//-- Ok, there are valid start-comment and valid end-comment around the caret-position.
		//   Now, un-comment stream-comment:
		retVal = true;
		intptr_t startCommentLength = static_cast<intptr_t>(start_comment_length);
		intptr_t endCommentLength = static_cast<intptr_t>(end_comment_length);

		//-- First delete end-comment, so that posStartCommentBefore does not change!
		//-- Get character before end-comment to decide, if there is a white character before the end-comment, which will be removed too!
		char charbuf[10]{};
		nppGetGenericTextBytes(ev, charbuf, 10, posEndComment - 1, posEndComment);
		if (::strncasecmp(charbuf, white_space.c_str(), white_space.length()) == 0)
		{
			endCommentLength += 1;
			posEndComment -= 1;
		}
		//-- Delete end stream-comment string ---------
		[ev execute:SCI_BEGINUNDOACTION];
		[ev execute:SCI_SETSEL withW:(uptr_t)posEndComment withL:(sptr_t)(posEndComment + endCommentLength)];
		[ev execute:SCI_REPLACESEL withW:0 withL:(sptr_t)"" ];

		//-- Get character after start-comment to decide, if there is a white character after the start-comment, which will be removed too!
		nppGetGenericTextBytes(ev, charbuf, 10, posStartComment + startCommentLength, posStartComment + startCommentLength + 1);
		if (::strncasecmp(charbuf, white_space.c_str(), white_space.length()) == 0)
			startCommentLength += 1;

		//-- Delete starting stream-comment string ---------
		[ev execute:SCI_SETSEL withW:(uptr_t)posStartComment withL:(sptr_t)(posStartComment + startCommentLength)];
		[ev execute:SCI_REPLACESEL withW:0 withL:(sptr_t)"" ];
		[ev execute:SCI_ENDUNDOACTION];

		//-- Reset selection before calling the routine
		//-- Determine selection movement
		//   selectionStart
		if (selectionStart > posStartComment)
		{
			if (selectionStart >= posStartComment + startCommentLength)
				selectionStartMove = -static_cast<intptr_t>(startCommentLength);
			else
				selectionStartMove = -static_cast<intptr_t>(selectionStart - posStartComment);
		}
		else
			selectionStartMove = 0;

		//   selectionEnd
		if (selectionEnd >= posEndComment + endCommentLength)
			selectionEndMove = -static_cast<intptr_t>(startCommentLength + endCommentLength);
		else if (selectionEnd <= posEndComment)
			selectionEndMove = -static_cast<intptr_t>(startCommentLength);
		else
			selectionEndMove = -static_cast<intptr_t>(startCommentLength + (selectionEnd - posEndComment));

		//-- Reset selection of text without deleted stream-comment-string
		if (move_caret)
		{
			// moving caret to the beginning of selected block
			[ev execute:SCI_GOTOPOS withW:(uptr_t)(selectionEnd + selectionEndMove)];
			[ev execute:SCI_SETCURRENTPOS withW:(uptr_t)(selectionStart + selectionStartMove)];
		}
		else
		{
			[ev execute:SCI_SETSEL withW:(uptr_t)(selectionStart + selectionStartMove) withL:(sptr_t)(selectionEnd + selectionEndMove)];
		}
	} while (1); //do as long as stream-comments are within selection
}

// NppCommands.cpp:895-923 — Paste HTML/RTF Content. Tier-3: the registered
// "HTML Format"/"Rich Text Format" clipboard formats map to the
// public.html/public.rtf pasteboard types; the raw payload goes into the
// selection exactly like the reference's SCI_REPLACESEL of the locked
// HGLOBAL (there is no CF_HTML fragment extraction and no RTF stripping in
// the reference either).
- (void)pasteAsRichContent:(BOOL)isHtml
{
	NppEditorView *ev = _viewManager.editView;
	NSPasteboard *pb = NSPasteboard.generalPasteboard;
	NSString *type = isHtml ? NSPasteboardTypeHTML : NSPasteboardTypeRTF;
	NSData *data = [pb dataForType:type];
	if (!data)
		return;	// !IsClipboardFormatAvailable

	// The reference passes the HGLOBAL bytes as a NUL-terminated char* —
	// everything up to the first NUL. UTF-8 first (the HTML Format payload
	// is UTF-8), Latin-1 as the byte-preserving fallback.
	NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
	if (!text)
		text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
	if (!text)
		return;
	const NSRange nul = [text rangeOfString:@"\0"];
	if (nul.location != NSNotFound)
		text = [text substringToIndex:nul.location];

	[ev replaceSelWith:text];
}

// NppCommands.cpp:711-759 — Redact Selection, verbatim: one mask symbol per
// character of every selection (newlines kept), one undo group. The Shift
// variant (● instead of █) reads the live modifier flags (GetKeyState).
- (void)redactSelection
{
	NppEditorView *ev = _viewManager.editView;
	[ev execute:SCI_BEGINUNDOACTION];

	const int selCount = (int)[ev execute:SCI_GETSELECTIONS];
	const bool useBullet = ([NSEvent modifierFlags] & NSEventModifierFlagShift) != 0;

	const int codePage = (int)[ev execute:SCI_GETCODEPAGE];
	const bool isUnicode = (codePage == SC_CP_UTF8);

	std::string maskSymbol;
	if (isUnicode)
		maskSymbol = useBullet ? "\xE2\x97\x8F" : "\xE2\x96\x88"; // ● or █ (UTF-8)
	else
		maskSymbol = useBullet ? "." : "#";

	for (int i = 0; i < selCount; ++i)
	{
		const intptr_t start = [ev execute:SCI_GETSELECTIONNSTART withW:(uptr_t)i];
		const intptr_t end = [ev execute:SCI_GETSELECTIONNEND withW:(uptr_t)i];
		const int charCount = (int)[ev execute:SCI_COUNTCHARACTERS withW:(uptr_t)start withL:(sptr_t)end];

		if (charCount > 0)
		{
			std::string maskStr;

			for (int j = 0; j < charCount; ++j)
			{
				// Get byte position of the jth character, starting from "start"
				const intptr_t bytePos = [ev execute:SCI_POSITIONRELATIVE withW:(uptr_t)start withL:j];
				const char aChar = (char)[ev execute:SCI_GETCHARAT withW:(uptr_t)bytePos];

				if (aChar == '\r' || aChar == '\n')
					maskStr += aChar;
				else
					maskStr += maskSymbol;
			}

			[ev execute:SCI_SETTARGETRANGE withW:(uptr_t)start withL:(sptr_t)end];
			[ev execute:SCI_REPLACETARGET withW:(uptr_t)-1 withL:(sptr_t)maskStr.c_str()];
		}
	}

	[ev execute:SCI_ENDUNDOACTION];
}

// Common.cpp:1708-1749 toggleReadOnlyFlagFromFileAttributes — the R-bit is
// the write-bit group on POSIX (Tier-2, same notion NppFileStatus.h's
// read-only detection uses). The ERROR_ACCESS_DENIED elevated-retry
// (invokeNppUacOp, #UAC-SETFILEATTRIBUTES#) is Tier-4: a plain failure is
// reported, the reference's non-admin advice box is the error path.
BOOL NppToggleReadOnlyFlagFromFileAttributes(const wchar_t *fileFullPath, BOOL *isChangedToReadOnly)
{
	const std::string path = wstring2string(fileFullPath ? fileFullPath : L"");
	if (path.empty())
	{
		errno = ENOENT;
		return NO;
	}

	struct stat attributes{};
	if (::stat(path.c_str(), &attributes) != 0 || S_ISDIR(attributes.st_mode))
		return NO;

	const mode_t writeBits = S_IWUSR | S_IWGRP | S_IWOTH;
	mode_t toggled = attributes.st_mode;
	if (toggled & writeBits)
		toggled &= ~writeBits;
	else
		toggled |= writeBits;

	if (::chmod(path.c_str(), toggled) != 0)
		return NO;	// errno carries the reason

	*isChangedToReadOnly = (toggled & writeBits) == 0;
	return YES;
}

// NppCommands.cpp:2306-2331 — Toggle Read-Only Attribute. The _isAdministrator
// split is Tier-4: no elevated process mode on macOS, so the failure path is
// the reference's non-admin branch (NoAdminRight2ChangeReadOnlyFileAttribute,
// "administrator" reading as the super-user).
- (void)toggleSystemReadOnly
{
	Buffer *buf = [_viewManager.editView getCurrentBuffer];
	BOOL isSysReadOnly = NO;
	if (NppToggleReadOnlyFlagFromFileAttributes(buf->getFullPathName(), &isSysReadOnly))
	{
		buf->setFileReadOnly(isSysReadOnly);
	}
	else
	{
		[self messageBoxWarning:@"Please run Textoryx as administrator to change the file attributes."
		                  title:@"Changing file read-only attribute failed"];
	}
	// The menu checkmark + status bar R/O padlock refresh through the AppKit
	// validation hook / the post-command notification (checkDocState
	// :2817-2826 equivalent).
}

// Common.cpp:1574-1635 — escapeTimeFormat/unescapeTimeFormat/getMiddayString
// (anonymous namespace there; file-static here), verbatim.
static const wchar_t nppTimeFmtEscapeChar = 0x1;
static const wchar_t nppMiddayFormat[] = L"tt";

static bool nppEscapeTimeFormat(std::wstring &format)
{
	bool modified = false;
	for (auto &ch : format)
	{
		if (ch == nppMiddayFormat[0])
		{
			ch = nppTimeFmtEscapeChar;
			modified = true;
		}
	}
	return modified;
}

static void nppUnescapeTimeFormat(std::wstring &format, const std::wstring &midday)
{
	if (midday.empty())
	{
		auto it = std::remove(format.begin(), format.end(), nppTimeFmtEscapeChar);
		if (it != format.end())
			format.erase(it, format.end());
	}
	else
	{
		size_t i = 0;
		while ((i = format.find(nppTimeFmtEscapeChar, i)) != std::wstring::npos)
		{
			if (i + 1 < format.size() && format[i + 1] == nppTimeFmtEscapeChar)
			{
				// 'tt' => AM/PM
				format.erase(i, std::size(nppMiddayFormat) - 1);
				format.insert(i, midday);
				i += midday.length();
			}
			else
			{
				// 't' => A/P
				format[i] = midday[0];
				i++;
			}
		}
	}
}

// Windows (GetDate/TimeFormatEx) pattern tokens -> ICU/NSDateFormatter. The
// two alphabets agree for M/H/h/m/s but differ for the year and day letters
// (Windows YYYY = four-digit year vs the ICU week-year; Windows DD =
// day-of-month vs the ICU day-of-year) and the weekday spellings (ddd/dddd
// <-> EEE/EEEE). Quoted literals ('...' / "...") are copied verbatim — both
// grammars quote the same way. The 0x1 escape sentinel is not in the token
// set and passes through untouched.
static std::wstring nppWindowsTimeFmtToIcu(const std::wstring &fmt)
{
	std::wstring out;
	for (size_t i = 0; i < fmt.size(); )
	{
		const wchar_t ch = fmt[i];
		if (ch == L'\'' || ch == L'"')	// quoted literal — verbatim
		{
			size_t j = fmt.find(ch, i + 1);
			j = (j == std::wstring::npos) ? fmt.size() - 1 : j;
			out.append(fmt, i, j - i + 1);
			i = j + 1;
			continue;
		}
		if (ch == L'y' || ch == L'Y' || ch == L'd' || ch == L'D')
		{
			size_t j = i;
			while (j < fmt.size() && fmt[j] == ch)
				++j;
			const size_t n = j - i;
			if (ch == L'd' || ch == L'D')
			{
				if (n == 3)
					out += L"EEE";
				else if (n >= 4)
					out += L"EEEE";
				else
					out.append(n, L'd');
			}
			else
				out.append(n, L'y');	// y/yy/yyy/yyyy (ICU reads them alike)
			i = j;
			continue;
		}
		out += ch;
		++i;
	}
	return out;
}

// Common.cpp:1579-1590 getMiddayString + :1637-1675 getDateTimeStrFrom.
// Tier-3: GetTimeFormatEx (time letters) feeding GetDateFormatEx (date
// letters) over the same buffer becomes a single NSDateFormatter pass — the
// Windows pattern letters are first mapped to their ICU spellings (see
// nppWindowsTimeFmtToIcu); the t/tt escape dance is kept verbatim because
// ICU reads 'a' (not 't') as the AM/PM field. A rejected pattern (nil
// format) maps to the reference's ret == 0 → empty result.
std::wstring NppGetDateTimeStrFrom(const std::wstring &dateTimeFormat, NSDate *date)
{
	// 1. Escape 'tt' that means AM/PM or 't' that means A/P.
	// This is needed to avoid conflict with 'M' date format that stands for month.
	std::wstring newFormat = dateTimeFormat;
	const bool hasMiddayFormat = nppEscapeTimeFormat(newFormat);

	// 2/3. Format time and date in one pass.
	NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
	fmt.locale = NSLocale.currentLocale;
	fmt.dateFormat = NppNSStringFromW(nppWindowsTimeFmtToIcu(newFormat));
	if (!fmt.dateFormat)
		return {};	// ICU rejected the pattern — the reference's ret == 0

	std::wstring buffer = string2wstring(std::string([[fmt stringFromDate:date] UTF8String] ?: ""));

	if (hasMiddayFormat)
	{
		// 4. Now format only the AM/PM string.
		NSDateFormatter *middayFmt = [[NSDateFormatter alloc] init];
		middayFmt.locale = NSLocale.currentLocale;
		middayFmt.dateFormat = @"a";	// GetTimeFormatEx's "tt"
		const std::wstring midday = string2wstring(std::string([[middayFmt stringFromDate:date] UTF8String] ?: ""));
		std::wstring result = buffer;
		nppUnescapeTimeFormat(result, midday);
		return result;
	}
	return buffer;
}

// NppCommands.cpp:205-220 — Insert Date Time (customized).
- (void)editInsertDateTimeCustomized
{
	NppEditorView *ev = _viewManager.editView;
	const std::wstring dateTimeStr = NppGetDateTimeStrFrom(nppAppDefaults()._dateTimeFormat, NSDate.date);

	[ev execute:SCI_BEGINUNDOACTION];
	[ev replaceSelWith:@""];						// SCI_REPLACESEL, ""
	[ev addGenericText:NppNSStringFromW(dateTimeStr)];	// addGenericText
	[ev execute:SCI_ENDUNDOACTION];
}

@end


// ---------------------------------------------------------------------------
// Phase 24 — sessions (docs/PHASE_LOG.md). NppIO.cpp:2483-3006 +
// Notepad_plus.cpp:6590 + NppBigSwitch.cpp:992/2936-3060. Windows
// mechanisms and their documented macOS counterparts (docs/PLATFORM_MAPPING.md):
//   * CustomFileDialog -> NSOpenPanel/NSSavePanel (native).
//   * multi-instance re-exec (ShellExecute -multiInst -openSession) ->
//     Tier-4 dropped: no multi-instance mode on macOS, and the factory
//     _multiInstSetting (multiInstNormal) does not take that branch anyway.
//   * LockWindowUpdate -> Tier-4 dropped: the modal close prompts already
//     serialize user input.
//   * SetWindowLong/GetMenuString lang-name lookups -> the nppLangMenuTitles
//     table above (same strings, see its comment).
//   * _invisibleEditView bookmark walks -> FileManager::bufferBookmarkLines/
//     addBookmarkLines (same scratch-document-pointer trick, NppCore).
//   * _mainDocTab.setIndividualTabColour -> Phase 38 (the port's tab model
//     has no per-tab colour yet; the session.xml tabColourId attribute
//     round-trips untouched in the meantime).
//   * launchFileBrowser / Document List reload / saveProjectPanelsParams ->
//     their phases (47/45/47); the NPPN_* notifications of this path (the
//     DOC_DELETED FILEDELETED and the close pair) are wired (Phase 64).
// ---------------------------------------------------------------------------

@implementation NppCommandDispatcher (Session)

// Notepad_plus::getCurrentOpenedFiles (Notepad_plus.cpp:6590) — snapshot the
// live tabs into a Session. The reference parks every buffer through the
// hidden _invisibleEditView to collect its bookmark markers; the port runs
// the identical walk on the FileManager scratch view (NppCore).
- (void)getCurrentOpenedFiles:(Session &)session includeUntitledDoc:(BOOL)includeUntitledDoc
{
	NppEditorView *mainEditView = [_viewManager editViewForView:MAIN_VIEW];
	NppEditorView *subEditView = [_viewManager editViewForView:SUB_VIEW];
	[mainEditView saveCurrentPos];	// save position so it'll be correct in the session (reference comment)
	[subEditView saveCurrentPos];	// both views

	session._activeView = (size_t)[_viewManager currentView];
	session._activeMainIndex = (size_t)[_viewManager docTabForView:MAIN_VIEW]->getCurrentTabIndex();
	session._activeSubIndex = (size_t)[_viewManager docTabForView:SUB_VIEW]->getCurrentTabIndex();

	static constexpr size_t nbElem = 2;
	for (size_t k = 0; k < nbElem; ++k)
	{
		NppDocTabModel *tab = [_viewManager docTabForView:k == 0 ? MAIN_VIEW : SUB_VIEW];
		NppEditorView *editView = k == 0 ? mainEditView : subEditView;
		size_t activeIndex = k == 0 ? session._activeMainIndex : session._activeSubIndex;
		std::vector<sessionFileInfo> *viewFiles = k == 0 ? &session._mainViewFiles : &session._subViewFiles;

		for (size_t i = 0, len = tab->nbItem(); i < len; ++i)
		{
			BufferID bufID = tab->getBufferByIndex(i);
			Buffer *buf = MainFileManager.getBufferByID(bufID);

			if (buf->isUntitled() && buf->docLength() == 0)
				continue;

			if (!includeUntitledDoc && !nppDoesFileExist(buf->getFullPathName()))
				continue;

			std::wstring languageName = nppGetLangFromMenu(buf);
			// The hidden-language (_excludedLangList) fallback needs the
			// Preferences "hide main menu" feature — Phase 43.

			sessionFileInfo sfi(buf->getFullPathName(), languageName.c_str(), buf->getEncoding(),
			                    buf->getUserReadOnly(), buf->isPinned(), buf->isUntitledTabRenamed(),
			                    buf->getPosition([editView nppEngine]),
			                    buf->getBackupFileName().c_str(), buf->getLastModifiedFileTimestamp(),
			                    buf->getMapPosition());

			sfi._isMonitoring = buf->isMonitoringOn();
			sfi._individualTabColour = -1;	// DocTabView::getIndividualTabColourId — Phase 38
			sfi._isRTL = buf->isRTL();

			sfi._marks = MainFileManager.bufferBookmarkLines(bufID);

			if (i == activeIndex)
				[editView getCurrentFoldStates:sfi._foldStates];
			else
				sfi._foldStates = buf->getHeaderLineState([editView nppEngine]);

			viewFiles->push_back(sfi);
		}
	}
}

// Notepad_plus::loadSession (NppIO.cpp:2494) — open every entry of a parsed
// session. Verbatim control flow, including the reference's use of the
// previous iteration's lastOpened when an absent entry already has a buffer
// (a duplicate placeholder from earlier in this very load keeps its
// attributes applied — not a bug to "fix" here).
- (BOOL)loadSession:(Session &)session isSnapshotMode:(BOOL)isSnapshotMode userCreatedSessionName:(NSString *)userCreatedSessionName
{
	NppParameters& nppParam = NppParameters::getInstance();
	NppViewManager *vm = _viewManager;

	nppParam.setTheWarningHasBeenGiven(false);

	std::wstring userSessionW;
	if (userCreatedSessionName)
		userSessionW = string2wstring(userCreatedSessionName.UTF8String);
	const wchar_t* userSessionName = userSessionW.empty() ? nullptr : userSessionW.c_str();

	bool allSessionFilesLoaded = true;
	BufferID lastOpened = BUFFER_INVALID;
	[vm showView:MAIN_VIEW];
	[vm switchEditViewTo:MAIN_VIEW];	// open files in main (reference comment)

	int mainIndex2Update = -1;
	NppEditorView *mainEditView = [vm editViewForView:MAIN_VIEW];
	NppDocTabModel *mainTab = [vm docTabForView:MAIN_VIEW];

	// no session (reference comment)
	if (!session.nbMainFiles() && !session.nbSubFiles())
	{
		Buffer *buf = [vm.editView getCurrentBuffer];
		// The native-speaker RTL defaults are not ported (bidi language
		// packs — Phase 38); the buffer's own flag still drives the view.
		[mainEditView changeTextDirection:buf->isRTL() ? YES : NO];
		return YES;
	}

	for (size_t i = 0; i < session.nbMainFiles(); )
	{
		const wchar_t *pFn = session._mainViewFiles[i]._fileName.c_str();

		if ([self isFileSession:session._mainViewFiles[i]._fileName])
		{
			session._mainViewFiles.erase(session._mainViewFiles.begin() + (ptrdiff_t)i);
			continue;	// skip session files, not supporting recursive sessions or embedded workspace files (reference comment; workspace files — Phase 47)
		}

		if (nppDoesFileExist(pFn))
		{
			if (isSnapshotMode && !session._mainViewFiles[i]._backupFilePath.empty())
				lastOpened = [self doOpen:session._mainViewFiles[i]._fileName isRecursive:NO isReadOnly:NO
		                          encoding:session._mainViewFiles[i]._encoding
		                      backupFileName:session._mainViewFiles[i]._backupFilePath.c_str()
		                           timestamp:session._mainViewFiles[i]._originalFileLastModifTimestamp];
			else
				lastOpened = [self doOpen:session._mainViewFiles[i]._fileName];
		}
		else if (isSnapshotMode && nppDoesFileExist(session._mainViewFiles[i]._backupFilePath.c_str()))
		{
			// The original file vanished but its snapshot survived — open
			// the backup content under the original name (dirty).
			lastOpened = [self doOpen:session._mainViewFiles[i]._fileName isRecursive:NO isReadOnly:NO
		                      encoding:session._mainViewFiles[i]._encoding
		                  backupFileName:session._mainViewFiles[i]._backupFilePath.c_str()
		                       timestamp:session._mainViewFiles[i]._originalFileLastModifTimestamp];
		}
		else
		{
			BufferID foundBufID = MainFileManager.getBufferFromName(pFn);
			if (foundBufID == BUFFER_INVALID)
				lastOpened = nppAppDefaults()._keepSessionAbsentFileEntries
				               ? MainFileManager.newPlaceholderDocument(pFn, MAIN_VIEW, userSessionName)
				               : BUFFER_INVALID;
		}

		if (lastOpened != BUFFER_INVALID)
		{
			[vm showView:MAIN_VIEW];
			const wchar_t* pLn = nullptr;
			LangType langTypeToSet = L_TEXT;
			Buffer *buf = MainFileManager.getBufferByID(lastOpened);

			if (!buf->isLargeFile())
			{
				pLn = session._mainViewFiles[i]._langName.c_str();

				int id = nppGetLangFromMenuName(pLn);
				if (!id)	// it could be due to the hidden language from the sub-menu "Languages" (reference comment)
				{
					// _excludedLangList lookup — Preferences Phase 43; the
					// language stays L_TEXT, exactly like the reference's
					// "not in the exclude list either" outcome.
				}
				else if (id != IDM_LANG_USER)
					langTypeToSet = nppMenuID2LangType(id);

				if (langTypeToSet == L_EXTERNAL)
					langTypeToSet = (LangType)(id - IDM_LANG_EXTERNAL + L_EXTERNAL);
			}

			if (session._mainViewFiles[i]._foldStates.size() > 0)
			{
				if (buf == [mainEditView getCurrentBuffer])	// current document
					mainIndex2Update = (int)i;				// set folding state after the loop
				else
					buf->setHeaderLineState(session._mainViewFiles[i]._foldStates, [mainEditView nppEngine]);
			}

			buf->setPosition(session._mainViewFiles[i], [mainEditView nppEngine]);
			buf->setMapPosition(session._mainViewFiles[i]._mapPos);
			buf->setLangType(langTypeToSet, pLn);
			if (session._mainViewFiles[i]._encoding != -1)
				buf->setEncoding(session._mainViewFiles[i]._encoding);

			buf->setUserReadOnly(session._mainViewFiles[i]._isUserReadOnly ||
			                     nppAppDefaults()._isFullReadOnly ||
			                     nppAppDefaults()._isFullReadOnlySavingForbidden);

			buf->setPinned(session._mainViewFiles[i]._isPinned);

			buf->setUntitledTabRenamedStatus(session._mainViewFiles[i]._isUntitledTabRenamed);

			if (isSnapshotMode && !session._mainViewFiles[i]._backupFilePath.empty() &&
			    nppDoesFileExist(session._mainViewFiles[i]._backupFilePath.c_str()))
				buf->setDirty(true);

			buf->setRTL(session._mainViewFiles[i]._isRTL);
			if (i == 0 && session._activeMainIndex == 0)
				[mainEditView changeTextDirection:buf->isRTL() ? YES : NO];

			// _mainDocTab.setIndividualTabColour — Phase 38 (see header).

			// Force in the document so we can add the markers; Don't use
			// default methods because of performance (reference comment) —
			// the port's scratch-view walk does the same on the Document.
			if (!session._mainViewFiles[i]._marks.empty())
				MainFileManager.addBookmarkLines(lastOpened, session._mainViewFiles[i]._marks);

			++i;
		}
		else
		{
			session._mainViewFiles.erase(session._mainViewFiles.begin() + (ptrdiff_t)i);
			allSessionFilesLoaded = false;
		}
	}

	if (mainIndex2Update != -1)
	{
		// _isFolding re-entrancy guard: its consumer (the SCN_FOLD* dispatch)
		// is not ported yet — Phase 30+.
		[mainEditView syncFoldStateWith:session._mainViewFiles[(size_t)mainIndex2Update]._foldStates];
	}

	[vm showView:SUB_VIEW];
	[vm switchEditViewTo:SUB_VIEW];	// open files in sub (reference comment)
	int subIndex2Update = -1;
	NppEditorView *subEditView = [vm editViewForView:SUB_VIEW];
	NppDocTabModel *subTab = [vm docTabForView:SUB_VIEW];

	bool shouldQueryMainViewForClones = (session.nbMainFiles() > 0);	// only if it has real docs/tabs (reference comment)

	for (size_t k = 0; k < session.nbSubFiles(); )
	{
		const wchar_t *pFn = session._subViewFiles[k]._fileName.c_str();

		if ([self isFileSession:session._subViewFiles[k]._fileName])
		{
			session._subViewFiles.erase(session._subViewFiles.begin() + (ptrdiff_t)k);
			continue;
		}

		if (nppDoesFileExist(pFn) || (isSnapshotMode && nppDoesFileExist(session._subViewFiles[k]._backupFilePath.c_str())))
		{
			// check if already open in main. If so, clone (reference comment)
			BufferID clonedBuf = BUFFER_INVALID;
			if (shouldQueryMainViewForClones)
				clonedBuf = mainTab->findBufferByName(pFn);

			if (clonedBuf != BUFFER_INVALID)
			{
				[vm loadBufferIntoView:clonedBuf whichOne:SUB_VIEW];
				lastOpened = clonedBuf;
			}
			else
			{
				if (isSnapshotMode && !session._subViewFiles[k]._backupFilePath.empty())
					lastOpened = [self doOpen:session._subViewFiles[k]._fileName isRecursive:NO isReadOnly:NO
			                          encoding:session._subViewFiles[k]._encoding
			                      backupFileName:session._subViewFiles[k]._backupFilePath.c_str()
			                           timestamp:session._subViewFiles[k]._originalFileLastModifTimestamp];
				else
					lastOpened = [self doOpen:session._subViewFiles[k]._fileName];
			}
		}
		else
		{
			BufferID foundBufID = MainFileManager.getBufferFromName(pFn);
			if (foundBufID == BUFFER_INVALID)
				lastOpened = nppAppDefaults()._keepSessionAbsentFileEntries
				               ? MainFileManager.newPlaceholderDocument(pFn, SUB_VIEW, userSessionName)
				               : BUFFER_INVALID;
		}

		if (lastOpened != BUFFER_INVALID)
		{
			[vm showView:SUB_VIEW];
			if ([vm canHideView:MAIN_VIEW])
				[vm hideView:MAIN_VIEW];

			const wchar_t *pLn = session._subViewFiles[k]._langName.c_str();
			int id = nppGetLangFromMenuName(pLn);
			LangType typeToSet = L_TEXT;

			if (id != 0)
				typeToSet = nppMenuID2LangType(id);
			if (typeToSet == L_EXTERNAL)
				typeToSet = (LangType)(id - IDM_LANG_EXTERNAL + L_EXTERNAL);

			Buffer *buf = MainFileManager.getBufferByID(lastOpened);

			// Set fold states (reference comment)
			if (session._subViewFiles[k]._foldStates.size() > 0)
			{
				if (buf == [subEditView getCurrentBuffer])
					subIndex2Update = (int)k;
				else
					buf->setHeaderLineState(session._subViewFiles[k]._foldStates, [subEditView nppEngine]);
			}

			buf->setPosition(session._subViewFiles[k], [subEditView nppEngine]);
			buf->setMapPosition(session._subViewFiles[k]._mapPos);
			if (typeToSet == L_USER)
			{
				if (wcscmp(pLn, L"User Defined") == 0)
					pLn = L"";	// default user defined (reference comment)
			}
			buf->setLangType(typeToSet, pLn);
			buf->setEncoding(session._subViewFiles[k]._encoding);
			buf->setUserReadOnly(session._subViewFiles[k]._isUserReadOnly ||
			                     nppAppDefaults()._isFullReadOnly ||
			                     nppAppDefaults()._isFullReadOnlySavingForbidden);
			buf->setPinned(session._subViewFiles[k]._isPinned);
			buf->setUntitledTabRenamedStatus(session._subViewFiles[k]._isUntitledTabRenamed);

			if (isSnapshotMode && !session._subViewFiles[k]._backupFilePath.empty() &&
			    nppDoesFileExist(session._subViewFiles[k]._backupFilePath.c_str()))
				buf->setDirty(true);

			buf->setRTL(session._subViewFiles[k]._isRTL);

			// _subDocTab.setIndividualTabColour — Phase 38.

			if (!session._subViewFiles[k]._marks.empty())
				MainFileManager.addBookmarkLines(lastOpened, session._subViewFiles[k]._marks);

			++k;
		}
		else
		{
			session._subViewFiles.erase(session._subViewFiles.begin() + (ptrdiff_t)k);
			allSessionFilesLoaded = false;
		}
	}

	if (subIndex2Update != -1)
		[subEditView syncFoldStateWith:session._subViewFiles[(size_t)subIndex2Update]._foldStates];

	[mainEditView restoreCurrentPosPreStep];
	[subEditView restoreCurrentPosPreStep];

	if (session._activeMainIndex < session._mainViewFiles.size())
	{
		const wchar_t* fileName = session._mainViewFiles[session._activeMainIndex]._fileName.c_str();
		BufferID buf = mainTab->findBufferByName(fileName);
		if (buf != BUFFER_INVALID)
			[vm activateBuffer:buf whichOne:MAIN_VIEW];
	}

	if (session._activeSubIndex < session._subViewFiles.size())
	{
		const wchar_t* fileName = session._subViewFiles[session._activeSubIndex]._fileName.c_str();
		BufferID buf = subTab->findBufferByName(fileName);
		if (buf != BUFFER_INVALID)
			[vm activateBuffer:buf whichOne:SUB_VIEW];
	}

	if ((session.nbSubFiles() > 0) && (session._activeView == MAIN_VIEW || session._activeView == SUB_VIEW))
		[vm switchEditViewTo:(int)session._activeView];
	else
		[vm switchEditViewTo:MAIN_VIEW];

	if ([vm canHideView:[vm otherView]])
		[vm hideView:[vm otherView]];
	else if ([vm canHideView:[vm currentView]])
		[vm hideView:[vm currentView]];

	[vm checkSyncState];

	// NppIO.cpp:2827-2828 — _pDocumentListPanel->reload() (Phase 46): the
	// null guard only, a closed-but-alive panel reloads too.
	[self docListReload];

	// NppIO.cpp:2830-2836 — a user-created session's roots force the Folder as
	// Workspace panel open (launchFileBrowser with fromScratch = true and the
	// session's own roots + selected item). The null-guarded Document List
	// reload above is the neighbouring hop.
	if (userCreatedSessionName != nil && !session._fileBrowserRoots.empty())
	{
		// If the session is user's created session but not session.xml, we force
		// to launch Folder as Workspace and add roots (reference comment,
		// NppIO.cpp:2832).
		std::vector<std::wstring> dummy;   // use nppParam.getFileBrowserRoots() instead
		[self launchFileBrowser:dummy
		       selectedItemPath:session._fileBrowserSelectedItem
		           fromScratch:YES
		                 roots:&session._fileBrowserRoots];
	}

	// Especially File status auto-detection set on "Enable for all opened
	// files" + "Remember inaccessible files" + placeholders created: the
	// placeholders have no file to detect, so run the status check for all
	// of them manually (reference comment, NppIO.cpp:2832-2847).
	if (nppAppDefaults()._keepSessionAbsentFileEntries && nppParam.theWarningHasBeenGiven() &&
	    nppParam.isPlaceHolderEnabled() &&
	    (nppAppDefaults()._fileAutoDetection & cdEnabled4AllFiles))
		[self checkModifiedDocument:false];

	return allSessionFilesLoaded ? YES : NO;
}

// Notepad_plus::loadLastSession (NppIO.cpp:2483) — the startup call.
- (void)loadLastSession
{
	NppParameters& nppParams = NppParameters::getInstance();
	Session lastSession = nppParams.getSession();
	bool isSnapshotMode = nppAppDefaults().isSnapshotMode();
	// _isFolding guard — consumer Phase 30+ (see loadSession).
	[self loadSession:lastSession isSnapshotMode:isSnapshotMode ? YES : NO userCreatedSessionName:nil];
}

// Notepad_plus::fileLoadSession (NppIO.cpp:2852) — the Load Session command.
- (BOOL)fileLoadSession:(NSString *)fn
{
	bool result = false;
	std::wstring sessionFileName;

	if (fn == nil)
	{
		// CustomFileDialog (title = IDM_FILE_LOADSESSION "Load Session", the
		// user-defined session-extension filter when set + "All types") ->
		// NSOpenPanel single-select.
		NSOpenPanel *panel = [NSOpenPanel openPanel];
		panel.message = @"Load Session";
		panel.prompt = @"Load Session";
		panel.allowsMultipleSelection = NO;
		panel.canChooseDirectories = NO;
		panel.canCreateDirectories = YES;

		const std::wstring &ext = nppAppDefaults()._definedSessionExt;
		if (!ext.empty())
		{
			std::wstring sessionExt = ext;
			if (sessionExt[0] != L'.')
				sessionExt.insert(sessionExt.begin(), L'.');
			UTType *sessionType = [UTType typeWithFilenameExtension:NppNSStringFromW(sessionExt.substr(1))];
			if (sessionType)
			{
				panel.allowedContentTypes = @[sessionType];
				panel.allowsOtherFileTypes = YES;	// "All types" stays reachable
			}
		}

		if ([panel runModal] == NSModalResponseOK && panel.URL.path)
			sessionFileName = string2wstring(panel.URL.path.UTF8String);
	}
	else
	{
		const std::wstring wfn = string2wstring(fn.UTF8String);
		if (nppDoesFileExist(wfn.c_str()))
			sessionFileName = wfn;
	}

	if (!sessionFileName.empty())
	{
		bool isEmptyNpp = false;
		NppDocTabModel *mainTab = [_viewManager docTabForView:MAIN_VIEW];
		NppDocTabModel *subTab = [_viewManager docTabForView:SUB_VIEW];
		if (mainTab->nbItem() == 1 && subTab->nbItem() == 1)
		{
			Buffer *buf1 = MainFileManager.getBufferByID(mainTab->getBufferByIndex(0));
			Buffer *buf2 = MainFileManager.getBufferByID(subTab->getBufferByIndex(0));
			isEmptyNpp = (!buf1->isDirty() && buf1->isUntitled() && !buf2->isDirty() && buf2->isUntitled());
		}

		// The multi-instance branch (re-exec a second Notepad++ with
		// -multiInst -nosession -openSession) is Tier-4 dropped: macOS runs
		// one app instance by convention, and the factory multi-installing
		// setting does not take that branch on Windows either. The session
		// always loads into this window (the reference's else branch).
		(void)isEmptyNpp;

		Session session2Load;
		if (NppParameters::getInstance().loadSession(session2Load, sessionFileName.c_str()))
		{
			const bool isSnapshotMode = false;	// reference comment: "const bool isSnapshotMode = false"
			result = [self loadSession:session2Load isSnapshotMode:isSnapshotMode ? YES : NO
			         userCreatedSessionName:NppNSStringFromW(sessionFileName)] ? true : false;
			// multiInstOnSession setLoadedSessionFilePath — multi-instance mode
			// is not ported (Tier-4 above), so that sub-branch is unreachable.
		}
	}

	return result ? YES : NO;
}

// Notepad_plus::fileSaveSession (NppIO.cpp:2967) — the Save Session panel:
// title "Save Session", the session-extension filter when defined, and the
// "Save Folder as Workspace" checkbox (NppIO.cpp:2988 localized id
// "session-save-folder-as-workspace"). The checkbox mirrors the File Browser
// being open (NppIO.cpp:2982).
// Notepad_plus::filePrint (Notepad_plus.cpp:2576-2585) — verbatim: the
// selection pair, the Printer init, the doPrint. The reference's
// _nativeLangSpeaker.isRTL() is Tier-4 (Phase 61): the port's speaker always
// answers false, which is what the reference's English speaker answers too.
- (void)filePrint:(BOOL)showDialog
{
	NppPrinter *printer = [[NppPrinter alloc] init];
	// The StartDoc-failure box goes through the dispatcher's messageBoxOk
	// seam (the reference's NativeLangSpeaker::messageBox, Printer.cpp:187).
	__weak NppCommandDispatcher *weakSelf = self;
	printer.messageBoxHandler = ^(NSString *text, NSString *title) {
		[weakSelf messageBoxOk:text title:title];
	};

	NppEditorView *ev = _viewManager.editView;
	const size_t startPos = static_cast<size_t>([ev execute:SCI_GETSELECTIONSTART]);
	const size_t endPos = static_cast<size_t>([ev execute:SCI_GETSELECTIONEND]);

	[printer initForEditView:ev showDialog:showDialog startPos:startPos endPos:endPos isRTL:NO];
	[printer doPrint];
}

- (NSString *)fileSaveSessionPanel
{
	NSSavePanel *panel = [NSSavePanel savePanel];
	panel.message = @"Save Session";
	panel.prompt = @"Save Session";

	const std::wstring &ext = nppAppDefaults()._definedSessionExt;
	if (!ext.empty())
	{
		std::wstring sessionExt = ext;
		if (sessionExt[0] != L'.')
			sessionExt.insert(sessionExt.begin(), L'.');
		UTType *sessionType = [UTType typeWithFilenameExtension:NppNSStringFromW(sessionExt.substr(1))];
		if (sessionType)
		{
			panel.allowedContentTypes = @[sessionType];
			panel.allowsOtherFileTypes = YES;	// "All types" filter (reference adds it too)
		}
	}

	// NppIO.cpp:2982 — `isCheckboxActive = _pFileBrowser && !_pFileBrowser->
	// isClosed()`, read before the dialog opens (the label is the localization
	// phase's; english.xml's "Save Folder as Workspace" default verbatim).
	const BOOL isCheckboxActive = (_fileBrowser != nil && !_fileBrowser.isClosed);
	NSButton *checkbox = [NSButton checkboxWithTitle:@"Save Folder as Workspace"
	                                          target:nil action:nil];
	checkbox.state = isCheckboxActive ? NSControlStateValueOn : NSControlStateValueOff;
	panel.accessoryView = checkbox;

	if ([panel runModal] == NSModalResponseOK && panel.URL.path)
		return [self fileSaveSessionToPath:panel.URL.path
		              includeFileBrowser:checkbox.state == NSControlStateValueOn];

	return nil;
}

// Notepad_plus::fileSaveSession (NppIO.cpp:2921) — the explicit variant. The
// reference's (nbFile, fileNames) list form is driven only by NPPM_SAVESESSION
// (Phase 86), whose case builds the list itself because every file in it is
// named by the plugin; this variant always captures the live session.
- (NSString *)fileSaveSessionToPath:(NSString *)sessionFile2save includeFileBrowser:(BOOL)includeFileBrowser
{
	if (sessionFile2save && sessionFile2save.length > 0)
	{
		Session currentSession;
		// NppIO.cpp:2935 — the default-argument call, includeUntitledDoc FALSE:
		// what is written is what exists on disk (Notepad_plus.cpp:6616-6618).
		// Both of the reference's internal captures pass true instead
		// (NppBigSwitch.cpp:1000, :2965), and this class's two copies of those
		// captures do too; a session the USER asked to save is not one of them.
		[self getCurrentOpenedFiles:currentSession includeUntitledDoc:NO];

		currentSession._includeFileBrowser = includeFileBrowser ? true : false;

		// NppIO.cpp:2938-2958 — the embed needs an open panel; a closed (or
		// absent) one leaves the roots empty even when the box was checked.
		if (includeFileBrowser && _fileBrowser != nil && !_fileBrowser.isClosed)
		{
			currentSession._fileBrowserSelectedItem = [_fileBrowser getSelectedItemPath];

			std::vector<std::wstring> expandedPaths = [_fileBrowser getExpandedPathsFromFaW];
			std::vector<std::wstring> roots = [_fileBrowser getRoots];
			for (std::wstring &rootFileName : roots)
			{
				FileBrowserRootsInfo rootInfo(rootFileName);

				for (const std::wstring &i : expandedPaths)
				{
					std::wstring lowerExpandedPath = stringToLower(i);
					std::wstring lowerRoot = stringToLower(rootFileName);
					if (lowerExpandedPath.rfind(lowerRoot, 0) == 0)
						rootInfo._expandedPaths.insert(i);
				}
				currentSession._fileBrowserRoots.push_back(rootInfo);
			}
		}

		const std::wstring wpath = string2wstring(sessionFile2save.UTF8String);
		NppParameters::getInstance().writeSession(currentSession, wpath.c_str());
		return sessionFile2save;
	}
	return nil;
}

// Notepad_plus::saveSession (NppIO.cpp:2997) — write the given session to
// session.xml.
- (void)saveSession:(const Session &)session
{
	NppParameters::getInstance().writeSession(session);
}

// Notepad_plus::saveCurrentSession (NppIO.cpp:3003) — posts
// NPPM_INTERNAL_SAVECURRENTSESSION; the handler body (NppBigSwitch.cpp:992-
// 1004) is inlined. Called on the main thread only (the snapshot timer hops
// to main before backupCurrentBuffer, which triggers this).
- (void)saveCurrentSession
{
	if (nppAppDefaults()._rememberLastSession && !nppAppDefaults()._isCmdlineNosessionActivated)
	{
		Session currentSession;
		[self getCurrentOpenedFiles:currentSession includeUntitledDoc:YES];
		NppParameters::getInstance().writeSession(currentSession);
	}
}

// The WM_CLOSE handler's session tail (NppBigSwitch.cpp:2955-3060) — the
// quit sequence from the snapshot backup through the session.xml write.
// Returns NO when a close prompt was cancelled (the app keeps running, the
// reference's "return 0; // abort quitting"). applicationShouldTerminate:
// drives it and maps the result to NSTerminateCancel/NSTerminateNow.
// Deferred reference steps join their phases: NPPN_BEFORESHUTDOWN/SHUTDOWN
// (59) and the tray icon (70), saveProjectPanelsParams (48), saveColumnEditor-
// Params (56), full-screen/post-it (54/56), saveScintillasZoom (30),
// saveShortcuts (45), saveGUIParams (43), saveFindHistory (25),
// saveUserDefineLangs (38), cloud settings (Tier-4). saveFileBrowserParam (47)
// runs below.
- (BOOL)quitSessionTail
{
	NppParameters& nppParam = NppParameters::getInstance();
	const bool isSnapshotMode = nppAppDefaults().isSnapshotMode();

	// NppBigSwitch.cpp:2944-2949 — NPPN_BEFORESHUTDOWN is the very first act of
	// the WM_CLOSE branch, before the snapshot backup and before any document is
	// closed: a plugin still sees every buffer here, and this is its last chance
	// to object (the CANCELSHUTDOWN below is the "it did" path).
	NppPluginsNotify(NPPN_BEFORESHUTDOWN, 0);

	// NppBigSwitch.cpp:2949-2951 — the tray icon goes next, before the snapshot backup
	// and before a single document closes. This is the one place a quit always takes
	// the icon: WM_CLOSE never consults MinimizeToTray, so File > Exit and ⌘Q both
	// arrive here whatever the preference says, and "Close Tray Icon" has already
	// removed it itself (NppCommands.cpp:4278) — the reference's REMOVE on a hidden
	// icon answers OPERATION_INCOHERENT and changes nothing, so asking twice is safe.
	// The abort path at :2984-2999 puts the WINDOW back but not the icon, and the port
	// does the same.
	if (_pTrayIco != nil)
		[_pTrayIco doTrayIcon:NppTrayIconRemove];

	if (isSnapshotMode)
	{
		// LockWindowUpdate(hwnd) — Tier-4 (see category header).
		MainFileManager.backupCurrentBuffer();
	}

	Session currentSession;
	// The reference skips the capture for (monoInst && !rememberLastSession);
	// multi-instance mode is not ported, so the capture always runs.
	[self getCurrentOpenedFiles:currentSession includeUntitledDoc:YES];

	if (nppAppDefaults()._rememberLastSession)
	{
		// Lock the recent file list so it isn't populated with opened files
		// Causing them to show on restart even though they are loaded by
		// session (reference comment, verbatim)
		if (_lastRecentFileList)
			_lastRecentFileList->setLock(true);
	}

	// NppBigSwitch.cpp:2973-2975 — _isAttemptingCloseOnQuit raised around the
	// close-all: addHotSpot's first guard (Notepad_plus.cpp:3698) stays armed
	// while buffers close under the quit flow, TAB_QUITONEMPTY's doClose
	// branch (still deferred) reads the same flag.
	_viewManager.attemptingCloseOnQuit = YES;
	BOOL allClosed = [self fileCloseAllDeletingBackup:NO isSnapshotMode:isSnapshotMode ? YES : NO];
	_viewManager.attemptingCloseOnQuit = NO;

	if (nppAppDefaults()._rememberLastSession)
	{
		if (_lastRecentFileList)
			_lastRecentFileList->setLock(false);
	}

	// saveProjectPanelsParams (NppBigSwitch.cpp:2980, Phase 48), then
	// saveFileBrowserParam (:2981, Phase 47) and saveColumnEditorParams (:2982,
	// Phase 30) run before the "cancelled by user" bail exactly like the
	// reference — all three mutate the live config tree, persisted by
	// saveConfig_xml below. Only saveProjectPanelsParams can flip allClosed (a
	// Cancelled workspace-save prompt cancels the quit); the other two results
	// are not tested, like the reference.
	if (![self saveProjectPanelsParams])
		allClosed = NO;
	[self saveFileBrowserParam];
	NppParameters::getInstance().writeColumnEditorSettings();

	if (!allClosed)
	{
		// NppBigSwitch.cpp:2984-3002 — "cancelled by user" (the reference's
		// comment): NPPN_CANCELSHUTDOWN, and the quit aborts — but only when
		// the session is not ending under force. Phase 71 makes the
		// isEndSessionCritical() half of the reference's condition live
		// (AppDelegate's SIGTERM road): a forced session end does not
		// negotiate, it falls through to "from this point on the Notepad++
		// exit is inevitable" even with a buffer left unclosed — the
		// snapshot backups already hold the data. The reference's
		// snapshot LockWindowUpdate(NULL) and its "restore the hidden
		// window" branch: the tray half is Phase 70 (see quitSessionTail
		// below), the snapshot half stays Tier-4.
		if (!nppParam.isEndSessionCritical())
		{
			NppPluginsNotify(NPPN_CANCELSHUTDOWN, 0);
			return NO;	// abort quitting
		}
	}

	// from this point on the Notepad++ exit is inevitable (reference comment).
	// g_bNppExitFlag: the port's snapshot timer stops in
	// applicationShouldTerminate: before replying NSTerminateNow.

	// NppBigSwitch.cpp:3012-3019 — NPPN_SHUTDOWN, after the special-view and
	// global-override restores (Tier-4 for the port: full-screen/Post-It modes
	// and the Global Override dialog are not ported) and before the config is
	// written, so a plugin's last words still land in the files this tail saves.
	// The reference's own note on PluginsManager::notify: after this code the
	// plugins are gone, so a plugin must not talk to the host afterwards —
	// NppPluginsManager's _noMoreNotification latch is that rule.
	NppPluginsNotify(NPPN_SHUTDOWN, 0);

	// saveShortcuts (NppBigSwitch.cpp:3020-3026) — "saving shortcuts.xml: it
	// should be done before \"saveGUIParams\" for recalculeting its HMAC to save
	// in config.xml" (reference comment). writeShortcuts() replaces the file's
	// <Macros> section when the model is dirty and re-hashes the bytes it wrote
	// into _shortcutsXmlHmacInConfig, which the GUIConfig writer below stores.
	NppParameters::getInstance().writeShortcuts();

	// saveGUIParams (Find window slice) + saveFindHistory — the reference's
	// NppBigSwitch.cpp:3028-3029 order (writeGUIParams, writeFindHistory,
	// then writeRecentFileHistorySettings/writeHistory, then saveConfig_xml).
	// Phase 25: the dialog snapshots its combo lists into the live
	// FindHistory; both writers mutate the in-memory config tree, which
	// saveRecentFilesOnQuit persists below.
	[_findDialog saveFindHistory];
	NppParameters::getInstance().writeFindWindowPosition();
	NppParameters::getInstance().writeFinderConfig();	// Phase 28 (same writeGUIParams step)
	// Phase 31 — the "searchEngine" + "insertDateTime" GUIConfig chapters
	// (writeGUIParams, Parameters.cpp:6966-6975/7022-7031 read sides; the
	// writers mirror the writeFinderConfig slice of the same step).
	NppParameters::getInstance().writeSearchEngineConfig();
	NppParameters::getInstance().writeInsertDateTimeConfig();
	// Phase 51 — the StatusBar + MenuBar + DialogFont GUIConfig chapters
	// (writeGUIParams, Parameters.cpp:7723-7727 / :8048-8052 / :8055-8060): the
	// three Preferences ▸ General settings, which the reference persists only
	// here (the dialog itself just applies them live). The MISC chapter joins
	// the same step for its Phase-51 hideMenuRightShortcuts attribute
	// (Parameters.cpp:8165).
	NppParameters::getInstance().writeStatusBarConfig();
	NppParameters::getInstance().writeMenuBarConfig();
	NppParameters::getInstance().writeDialogFontConfig();
	// Phase 54 — the Caret GUIConfig chapter (writeGUIParams, Parameters.cpp:
	// 8062-8068): Preferences ▸ Editing 1's Width combo + Blink rate slider,
	// which the reference likewise persists only at exit.
	NppParameters::getInstance().writeCaretConfig();
	// Phase 55 — the DarkMode GUIConfig chapter (writeGUIParams, Parameters.cpp:
	// 8221-8270). The chapter is the only place the enable flag, the tone, the
	// Customized palette and the per-theme toolbar/tab-bar defaults persist, and
	// createXmlTreeFromGUIParams writes it right after Caret's slice; the page
	// itself only applies things live (the Style Configurator's setThemeName is
	// the reference's one other caller, mirrored by NppStyleConfigDialog).
	NppParameters::getInstance().writeDarkModeConfig();
	// Phase 56 — the seven GUIConfig chapters the Default Directory / Recent
	// Files History / Language / Indentation / Highlighting pages edit. The
	// reference writes them all inside createXmlTreeFromGUIParams
	// (Parameters.cpp:7871 CheckHistoryFiles, :7884 MaintainIndent, :7892
	// TagsMatchHighLight, :7931 langsExcluded, :8074 openSaveDir, :8060
	// TabSetting and the SmartHighLight slice at :8210); like the chrome
	// chapters above, the port splits that rebuild into the per-chapter writers
	// and calls them here, because the pages only apply their settings live.
	// The History chapter itself (writeRecentFileHistorySettings + per-item
	// writeHistory) is the saveLRFL() call below, which is the reference's own
	// door for it (lastRecentFileList.cpp:272).
	NppParameters::getInstance().writeCheckHistoryFilesConfig();
	NppParameters::getInstance().writeMaintainIndentConfig();
	NppParameters::getInstance().writeTagsMatchHighLightConfig();
	NppParameters::getInstance().writeSmartHighLightConfig();
	NppParameters::getInstance().writeLangsExcludedConfig();
	NppParameters::getInstance().writeTabSettingConfig();
	NppParameters::getInstance().writeOpenSaveDirConfig();
	// Phase 57 — the eight GUIConfig chapters the Print / Backup /
	// Auto-Completion / Delimiter pages edit, in the reference's own
	// createXmlTreeFromGUIParams order: RememberLastSession :7897,
	// KeepSessionAbsentFileEntries :7901, Print :7939-7945, Backup :7947-7957,
	// auto-completion :7998-8011, auto-insert :8013-8031, wordCharList
	// :8095-8101 and delimiterSelection :8103-8110. The last two of those four
	// pairs are the writers Phase 40 shipped but never wired up — the
	// Auto-Completion page is what makes them live: the page mutates the same
	// NppGUI fields they read, and the reference persists them at exit only.
	NppParameters::getInstance().writeRememberLastSessionConfig();
	NppParameters::getInstance().writeKeepSessionAbsentFileEntriesConfig();
	NppParameters::getInstance().writePrintConfig();
	NppParameters::getInstance().writeBackupConfig();
	NppParameters::getInstance().writeAutoCompleteConfig();
	NppParameters::getInstance().writeAutoInsertConfig();
	NppParameters::getInstance().writeWordCharListConfig();
	NppParameters::getInstance().writeDelimiterSelectionConfig();
	// Phase 58 — the fifteen GUIConfig chapters the Searching / Multi-Instance
	// & Date / Performance / Cloud & Link / MISC pages edit, in the reference's
	// createXmlTreeFromGUIParams order: noUpdate :7810, Auto-detection :7840,
	// TrayIcon :7875, DetectEncoding :7907, SaveAllConfirm :7912, TaskList
	// :7960, MRU :7964, URL :7969, uriCustomizedSchemes :7976, sessionExt
	// :8034, workspaceExt :8041, titleBar :8081, largeFileRestriction :8112,
	// multiInst :8129 (the writer Phase 41 shipped but never wired up — the
	// Multi-Instance page is what makes it live) and Searching :8169. Like the
	// chapters above the pages only apply their settings live, so the
	// reference's exit-time writeGUIParams rebuild is the port's only writer.
	NppParameters::getInstance().writeNoUpdateConfig();
	NppParameters::getInstance().writeAutoDetectionConfig();
	NppParameters::getInstance().writeTrayIconConfig();
	NppParameters::getInstance().writeDetectEncodingConfig();
	NppParameters::getInstance().writeSaveAllConfirmConfig();
	NppParameters::getInstance().writeTaskListConfig();
	NppParameters::getInstance().writeMRUConfig();
	NppParameters::getInstance().writeURLConfig();
	NppParameters::getInstance().writeUriCustomizedSchemesConfig();
	NppParameters::getInstance().writeSessionExtConfig();
	NppParameters::getInstance().writeWorkspaceExtConfig();
	NppParameters::getInstance().writeTitleBarConfig();
	NppParameters::getInstance().writeLargeFileRestrictionConfig();
	NppParameters::getInstance().writeMultiInstConfig();
	NppParameters::getInstance().writeSearchingConfig();
	// Phase 53 — the ToolBar + TabBar GUIConfig chapters (writeGUIParams,
	// Parameters.cpp:7676-7720 / :7730-7752). saveGUIParams first copies the
	// live band state into the fields (Notepad_plus.cpp:985-986:
	// _toolbarShow = the rebar band's visibility, _tbIconInfo._tbIconSet =
	// ToolBar::getState()); the dialog itself only applies things live. The
	// band lives in the App layer, so the sync runs through the block the
	// AppDelegate installs.
	if (self.toolbarExitSync)
		self.toolbarExitSync();
	NppParameters::getInstance().writeToolBarConfig();
	NppParameters::getInstance().writeTabBarConfig();
	// Phase 52 — the ScintillaPrimaryView chapter (writeGUIParams' last step,
	// Parameters.cpp:8296 → writeScintillaParams :7490-7627) and the
	// NewDocDefaultSettings chapter (:7917-7930, part of the same
	// createXmlTreeFromGUIParams rebuild). Like the three chrome chapters above
	// the reference writes them at exit only: Preferences ▸
	// Margins/Border/Edge and ▸ New Document apply to the live objects and
	// nothing else persists them.
	NppParameters::getInstance().writeScintillaParams();
	NppParameters::getInstance().writeNewDocDefaultSettings();
	NppParameters::getInstance().writeMiscConfig();
	// The "shortcutsXmlHMAC" GUIConfig chapter (writeGUIParams, Parameters.cpp:
	// 8196-8202) — Phase 44, the pair of the writeShortcuts() call above.
	NppParameters::getInstance().writeShortcutsXmlHMACConfig();
	NppParameters::getInstance().writeFindHistory();

	// saveLRFL + saveConfig_xml (the Phase-21 slice of the same tail).
	[self saveRecentFilesOnQuit];

	if (!self.nppSessionSavedAtExit)
	{
		self.nppSessionSavedAtExit = YES;	// prevents emptying of the session.xml file on another quit attempt (reference comment)

		if (nppAppDefaults()._rememberLastSession && !nppAppDefaults()._isCmdlineNosessionActivated)
			[self saveSession:currentSession];

		// saving session.xml into loaded session if a saved session is loaded
		// (reference comment) — the user-created session file stays current.
		const std::wstring loadedSessionFilePath = nppParam.getLoadedSessionFilePath();
		if (!loadedSessionFilePath.empty() && nppDoesFileExist(loadedSessionFilePath.c_str()))
			nppParam.writeSession(currentSession, loadedSessionFilePath.c_str());
	}

	// NppBigSwitch.cpp:3061-3073 — Phase 58: "write settings on cloud if
	// enabled, if the settings files don't exist", right after the session
	// block. A fresh cloud choice (the Cloud & Link page wrote choice +
	// _cloudPath) copies the five settings documents into the folder once; a
	// failure is the reference's SettingsOnCloudError box (the
	// SettingsOnCloudError nativeLang key joins in Phase 61) plus the choice
	// removal, verbatim.
	if (!nppParam.getNppGUI()._cloudPath.empty() && nppParam.isCloudPathChanged())
	{
		const bool isOK = nppParam.writeSettingsFilesOnCloudForThe1stTime(nppParam.getNppGUI()._cloudPath);
		if (!isOK)
		{
			[self messageBoxOk:@"It seems the path of settings on cloud is set on a read only drive,\n"
			                    "or on a folder needed privilege right for writing access.\n"
			                    "Your settings on cloud will be canceled. Please reset a coherent value via Preference dialog."
			                 title:@"Settings on Cloud"];
			nppParam.removeCloudChoice();
		}
	}

	// NppBigSwitch.cpp:3081-3089 — the staged Plugins Admin work fires here,
	// after every file this tail writes has been written and the window is
	// gone: setWingupFullPath/Params/Dir (staged by pluginsAdmin.cpp:367-376
	// when install/remove deferred itself to exit) hand the helper the same
	// one-way Process::run(shouldDoUAC()) the reference issues — no signature
	// gate on this road, none exists there either. Phase 71 makes the
	// isEndSessionCritical() half live (a machine going down must not start
	// an installer) and the trio live; with no helper shipped the trio stays
	// empty, which is why the Phase-65 Trash-based deletion remains the
	// no-helper road (see NppPluginsAdminDialog).
	if (!nppParam.isEndSessionCritical())
	{
		const std::wstring wingupFullPath = nppParam.getWingupFullPath();
		if (!wingupFullPath.empty())
		{
			nppupdater::runProcess(wingupFullPath, nppParam.getWingupParams(),
			                       nppParam.getWingupDir(), nppParam.shouldDoUAC());
		}
	}

	return YES;
}

@end

// ---------------------------------------------------------------------------
// Phase 39 — Udl category (see NppCommandDispatcher.h).
// ---------------------------------------------------------------------------
@implementation NppCommandDispatcher (Udl)

- (NppUserDefineDialog *)udlDialog
{
	// The static ScintillaEditView::_userDefineDlg (ScintillaEditView.cpp:68,
	// init :383) — one instance for the app lifetime, window on first use.
	if (!_udDialog)
		_udDialog = [[NppUserDefineDialog alloc] initWithDispatcher:self
		                                                 editorView:[_viewManager editView]];
	return _udDialog;
}

// ---------------------------------------------------------------------------
// The Language-menu chapter.
// ---------------------------------------------------------------------------

// Notepad_plus.cpp:668-675 — udlpos = count-1 (before "User-Defined"),
// MF_BYPOSITION, ids IDM_LANG_USER + i + 1.
- (void)udlMenuAddAllEntries
{
	NppParameters& nppParam = NppParameters::getInstance();
	NSMenu *langMenu = [self menuForIndex:NppMenuIndexLanguage];
	if (!langMenu)
		return;

	const NSInteger udlpos = (NSInteger)langMenu.numberOfItems - 1;
	for (int i = 0, len = nppParam.getNbUserLang(); i < len; ++i)
	{
		const UserLangContainer *userLangContainer = nppParam.getULCFromIndex(i);
		NSMenuItem *item = [langMenu insertItemWithTitle:NppNSStringFromW(userLangContainer->getName())
		                                         action:@selector(nppInvoke:)
		                                      keyEquivalent:@""
		                                            atIndex:udlpos + i];
		item.target = self;
		item.tag = IDM_LANG_USER + i + 1;
	}
}

// InsertMenu(hLangMenu, beforeTag, MF_BYCOMMAND, ...) — insert before the
// item carrying beforeTag; a missing beforeTag fails silently, like Win32.
- (void)udlMenuInsertNamed:(NSString *)name beforeTag:(NSInteger)beforeTag withTag:(NSInteger)newTag
{
	NSMenu *langMenu = [self menuForIndex:NppMenuIndexLanguage];
	if (!langMenu)
		return;

	for (NSUInteger i = 0; i < langMenu.numberOfItems; ++i)
	{
		if ([langMenu itemAtIndex:i].tag == beforeTag)
		{
			NSMenuItem *item = [langMenu insertItemWithTitle:name
			                                          action:@selector(nppInvoke:)
			                                       keyEquivalent:@""
			                                             atIndex:(NSInteger)i];
			item.target = self;
			item.tag = newTag;
			return;
		}
	}
}

// RemoveMenu(hLangMenu, tag, MF_BYCOMMAND).
- (void)udlMenuRemoveItemWithTag:(NSInteger)tag
{
	NSMenu *langMenu = [self menuForIndex:NppMenuIndexLanguage];
	if (!langMenu)
		return;

	for (NSUInteger i = 0; i < langMenu.numberOfItems; ++i)
	{
		if ([langMenu itemAtIndex:i].tag == tag)
		{
			[langMenu removeItemAtIndex:i];
			return;
		}
	}
}

// ModifyMenu(hLangMenu, tag, MF_BYCOMMAND | MF_STRING, tag, newName).
- (void)udlMenuRenameItemWithTag:(NSInteger)tag toName:(NSString *)name
{
	NSMenu *langMenu = [self menuForIndex:NppMenuIndexLanguage];
	if (!langMenu)
		return;

	for (NSMenuItem *item in langMenu.itemArray)
	{
		if (item.tag == tag)
		{
			item.title = name;
			return;
		}
	}
}

// ---------------------------------------------------------------------------
// WM_REMOVE_USERLANG / WM_RENAME_USERLANG (NppBigSwitch.cpp:439-473) — the
// buffer sweeps, verbatim (including the empty-name guards).
// ---------------------------------------------------------------------------

- (void)udlLanguageRemoved:(const wchar_t *)removedName
{
	if (!removedName || !removedName[0])
		return;

	const std::wstring name{removedName};

	// loop through buffers and reset the language (L_USER, L"") if (L_USER, name)
	for (size_t i = 0; i < MainFileManager.getNbBuffers(); ++i)
	{
		Buffer *buf = MainFileManager.getBufferByIndex(i);
		if (buf->getLangType() == L_USER && name == buf->getUserDefineLangName())
			buf->setLangType(L_USER, L"");
	}
}

- (void)udlLanguageRenamedFrom:(const wchar_t *)oldName to:(const wchar_t *)newName
{
	if (!oldName || !oldName[0] || !newName || !newName[0])
		return;

	const std::wstring oldName2{oldName};
	const std::wstring newName2{newName};

	// loop through buffers and reset the language (L_USER, newName) if (L_USER, oldName)
	for (size_t i = 0; i < MainFileManager.getNbBuffers(); ++i)
	{
		Buffer *buf = MainFileManager.getBufferByIndex(i);
		if (buf->getLangType() == L_USER && oldName2 == buf->getUserDefineLangName())
			buf->setLangType(L_USER, newName2.c_str());
	}
}

// ---------------------------------------------------------------------------
// State + persistence bookkeeping.
// ---------------------------------------------------------------------------

// saveGUIParams' status computation (Notepad_plus.cpp:989-991), Tier-2 run
// per event instead of at exit: (dock?UDD_DOCKED:0)|(visible?UDD_SHOW:0).
- (void)updateUserDefineDlgStatus
{
	int uddStatus = 0;
	if (_isUDDocked)
		uddStatus |= UDD_DOCKED;
	if (_udDialog && _udDialog.isVisible)
		uddStatus |= UDD_SHOW;

	NppParameters& nppParam = NppParameters::getInstance();
	nppParam.getNppGUI()._userDefineDlgStatus = uddStatus;
	nppParam.writeUserDefineDlgConfig();
	nppParam.saveConfig_xml();
}

- (void)udlVisibilityChanged
{
	[self updateUserDefineDlgStatus];
}

// dockUserDlg/undockUserDlg (Notepad_plus.cpp:5077-5130) — the dialog's
// changeStyle already reparented through the docking manager (Tier-3); the
// dispatcher keeps the _isUDDocked mirror + the config chapter. The
// splitter create/destroy + WM_SIZE reflow is the container's resize.
- (void)udlDockChanged:(BOOL)docked
{
	_isUDDocked = docked;
	[self updateUserDefineDlgStatus];
}

// WM_CLOSE_USERDEFINE_DLG (NppBigSwitch.cpp:475-481) — uncheck the menu /
// toolbar entry (the store validateMenuItem: reads).
- (void)udlDialogClosed
{
	_udDlgMenuChecked = NO;
}

// create/save-as/rename/remove/import + close — the UDL dirty flag + the
// UserDefineDlg chapter, Tier-2 immediate (the reference writes at exit).
- (void)udlStructuralChange
{
	NppParameters::getInstance().writeNeed2SaveUDL();
	[self updateUserDefineDlgStatus];
}

// Notepad_plus.cpp:836-860 — the boot restore (the getUserDefineDlg() call
// at :838 always materializes the instance, even for hide & undocked).
- (void)restoreUserDefineDlgFromConfig
{
	const int uddStatus = NppParameters::getInstance().getNppGUI()._userDefineDlgStatus;
	NppUserDefineDialog *udd = [self udlDialog];

	switch (uddStatus)
	{
		case UDD_SHOW:   // show & undocked
			[udd doDialog];
			break;

		case UDD_DOCKED:   // hide & docked
			_isUDDocked = YES;
			break;

		case (UDD_SHOW | UDD_DOCKED):   // show & docked
			[udd doDialog];
			[udd performDockButton];   // WM_COMMAND IDC_DOCK_BUTTON
			break;

		default:   // hide & undocked
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// Phase 40 — Auto-completion (docs/PHASE_LOG.md). The AutoCompletion engine
// itself is NppCore (NppAutoCompletion.cpp); this category is the
// Notepad_plus-side plumbing: the _autoCompleteMain/_autoCompleteSub pair
// with the isFromPrimary selection rule, the NppNotification.cpp SCN_*
// entry points, the setLanguage refresh and the list colouring chapter.
// ---------------------------------------------------------------------------
@implementation NppCommandDispatcher (AutoCompletion)

// GetSysColor (Tier-2, docs/PLATFORM_MAPPING.md Phase 40): the reference's
// default-branch colours come from the Windows theme (COLOR_WINDOW /
// COLOR_WINDOWTEXT / COLOR_HIGHLIGHT / COLOR_HIGHLIGHTTEXT, read by
// PlatWin.cxx's ListBoxX::Draw); the macOS equivalents are the AppKit text
// and selection dynamic colours, which follow the system appearance and
// accent the same way.
static COLORREF NppAutoCompSysColor(NSColor *color)
{
	NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	return RGB((unsigned char)std::lround([rgb redComponent] * 255.0),
	           (unsigned char)std::lround([rgb greenComponent] * 255.0),
	           (unsigned char)std::lround([rgb blueComponent] * 255.0));
}

- (AutoCompletion *)autoCompletionForMainView:(BOOL)mainView
{
	// Notepad_plus.cpp:189-190 builds both instances in the constructor;
	// the port constructs them lazily over the engine seam (the views —
	// and their engines — exist from window init, long before the first
	// completion request, and the self-test suite can drive either half).
	if (mainView)
	{
		if (!_autoCompMain)
			_autoCompMain = std::make_unique<AutoCompletion>([_viewManager.mainEditor nppEngine]);
		return _autoCompMain.get();
	}
	if (!_autoCompSub)
		_autoCompSub = std::make_unique<AutoCompletion>([_viewManager.subEditor nppEngine]);
	return _autoCompSub.get();
}

- (AutoCompletion *)autoCompletionForActiveView
{
	// Notepad_plus.cpp:5462/5468/5476/5483/5491 —
	// isFromPrimary = (_pEditView == &_mainEditView).
	return [self autoCompletionForMainView:(_viewManager.currentView == MAIN_VIEW)];
}

- (void)autoCompletionCharAdded:(NSInteger)character inView:(NppEditorView *)view
{
	// NppNotification.cpp:207 — if (!notifyView) return FALSE. The port's
	// notification bridge only reaches here for the two real editors; the
	// scratch view's notifications hit the reference's "wrong scintilla"
	// break, so anything that is not main/sub is dropped.
	if (!view)
		return;

	// NppNotification.cpp:209 — !_recordingMacro && !_playingBackMacro: while a
	// macro is recorded or replayed the typed-character services stay out of the
	// way (auto-indent, matched pairs, auto-completion). During playback the
	// text-inserting steps re-raise this very notification (shortcut.cpp:1090-
	// 1107), and the flag is what keeps that second pass inert.
	// :211-213 — maintainIndentation() (the "MaintainIndent" auto-indent
	// feature) is its own deferred chapter.
	if (const NppMacroRecorder &macro = [self macroRecorder]; macro._recordingMacro || macro._playingBackMacro)
		return;

	const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();

	// :214 — the reference tests the ACTIVE view's buffer while the serving
	// instance is the NOTIFYING view's one (isFromPrimary); mirrored here.
	// (The port adds the null-buffer guard the Windows build never needs —
	// its active view always has a buffer.)
	Buffer *currentBuf = [_viewManager.editView getCurrentBuffer];
	if (currentBuf && currentBuf->allowAutoCompletion())
	{
		AutoCompletion* autoC = [self autoCompletionForMainView:(view == _viewManager.mainEditor)];
		bool isColumnMode = [view execute:SCI_GETSELECTIONS] > 1; // Multi-Selection || Column mode
		if (nppGui._matchedPairConf.hasAnyPairsPair() && !isColumnMode)
			autoC->insertMatchedChars(static_cast<int>(character), nppGui._matchedPairConf);
		autoC->update(static_cast<int>(character));
	}
}

- (void)autoCompletionUpdateUIInView:(NppEditorView *)view
{
	// NppNotification.cpp:508-509 — the isFromPrimary pair + update(0).
	// AutoCompletion::update early-returns on a 0 character (its first
	// line, AutoCompletion.cpp:1049), so this is the reference's inert
	// call kept 1:1 — the calltip refresh ✅42 added (FunctionCallTip)
	// sits behind that same early-out, so UI updates never re-show it.
	if (!view)
		return;
	[self autoCompletionForMainView:(view == _viewManager.mainEditor)]->update(0);
}

- (void)autoCompletionCallTipClickInView:(NppEditorView *)view direction:(NSUInteger)direction
{
	// NppNotification.cpp:625-632 — nmhdr.position carries the click
	// quadrant (1 = up arrow, 2 = down arrow / body).
	if (!view)
		return;
	[self autoCompletionForMainView:(view == _viewManager.mainEditor)]->callTipClick(direction);
}

- (void)autoCompletionSelectionInView:(NppEditorView *)view
					 completionMethod:(NSInteger)completionMethod
{
	if (!view)
		return;

	const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();

	// if autocompletion is disabled and it is triggered manually, then both
	// ENTER & TAB will insert the selection (NppNotification.cpp:640-643)
	if (nppGui._autocStatus == NppGUI::AutocStatus::autoc_none)
		return;

	if (completionMethod == SC_AC_NEWLINE && !nppGui._autocInsertSelectedUseENTER)
	{
		[view execute:SCI_AUTOCCANCEL];
		[view execute:SCI_NEWLINE];
	}

	if (completionMethod == SC_AC_TAB && !nppGui._autocInsertSelectedUseTAB)
	{
		[view execute:SCI_AUTOCCANCEL];
		[view execute:SCI_TAB];
	}
}

- (void)autoCompletionSetLanguage:(LangType)lang inMainView:(BOOL)mainView
{
	// Notepad_plus.cpp:6995/6997 (BufferChangeLanguage) and :7032/:7037
	// (notifyBufferActivated) — the per-view instance follows the buffer
	// that view shows.
	[self autoCompletionForMainView:mainView]->setLanguage(lang);
}

- (void)drawAutocompleteColoursFromTheme
{
	// The call-site block both recolor entries run: Notepad_plus::init
	// :483-494 and updateScintillasThemeChange (NppBigSwitch.cpp:2621-2631)
	// read the live STYLE_DEFAULT colours, feed them to
	// drawAutocompleteColoursFromTheme (below) and then run the
	// AutoCompletion::drawAutocomplete pair on both views.
	const NppStyle *pStyle = NppParameters::getInstance().getGlobalStylers().findByID(STYLE_DEFAULT);
	if (pStyle)
		[self drawAutocompleteColoursFromTheme:pStyle->_fgColor bgColor:pStyle->_bgColor];

	// _pEditView / _pNonEditView — the active + inactive views (the list
	// colours are per-Scintilla-instance state on both platforms).
	AutoCompletion::drawAutocomplete([_viewManager.editView nppEngine]);
	AutoCompletion::drawAutocomplete([_viewManager.nonEditView nppEngine]);
}

// Notepad_plus::drawAutocompleteColoursFromTheme (Notepad_plus.cpp:
// 6726-6776) — verbatim, GetSysColor mapped to the AppKit equivalents
// (NppAutoCompSysColor above).
- (void)drawAutocompleteColoursFromTheme:(COLORREF)fgColor bgColor:(COLORREF)bgColor
{
	if (bgColor == 0xFFFFFF)
	{
		// default colors from PlatWin.cxx void ListBoxX::Draw(DRAWITEMSTRUCT
		// *pDrawItem) — GetSysColor mapped to the AppKit equivalents.
		COLORREF autocompleteBg = NppAutoCompSysColor(NSColor.textBackgroundColor);
		COLORREF selectedBg = NppAutoCompSysColor(NSColor.selectedContentBackgroundColor);
		COLORREF autocompleteText = NppAutoCompSysColor(NSColor.textColor);
		COLORREF selectedText = NppAutoCompSysColor(NSColor.selectedTextColor);

		AutoCompletion::setColour(autocompleteBg, AutoCompletion::AutocompleteColorIndex::autocompleteBg);
		AutoCompletion::setColour(selectedBg, AutoCompletion::AutocompleteColorIndex::selectedBg);
		AutoCompletion::setColour(autocompleteText, AutoCompletion::AutocompleteColorIndex::autocompleteText);
		AutoCompletion::setColour(selectedText, AutoCompletion::AutocompleteColorIndex::selectedText);

		// default colors from CallTip.cxx CallTip::CallTip() noexcept
		COLORREF colourBG = bgColor;
		COLORREF colourUnSel = RGB(0x80, 0x80, 0x80);
		COLORREF colourSel = RGB(0, 0, 0x80);

		AutoCompletion::setColour(colourBG, AutoCompletion::AutocompleteColorIndex::calltipBg);
		AutoCompletion::setColour(colourUnSel, AutoCompletion::AutocompleteColorIndex::calltipText);
		AutoCompletion::setColour(colourSel, AutoCompletion::AutocompleteColorIndex::calltipHighlight);
	}
	else
	{
		int rbv = GetRValue(bgColor);
		int gbv = GetGValue(bgColor);
		int bbv = GetBValue(bgColor);

		int rfv = GetRValue(fgColor);
		int gfv = GetGValue(fgColor);
		int bfv = GetBValue(fgColor);

		COLORREF bgDarker = RGB(rbv - 20 <= 0 ? 0 : rbv - 20, gbv - 20 <= 0 ? 0 : gbv - 20, bbv - 20 <= 0 ? 0 : bbv - 20);

		if (bgColor == RGB(0, 0, 0)) // if the bg is pure black
			bgDarker = RGB(20, 20, 20); // make bgDarker lighter for distinguishing between both

		COLORREF fgDarker = RGB(rfv - 20 <= 0 ? 0 : rfv - 20, gfv - 20 <= 0 ? 0 : gfv - 20, bfv - 20 <= 0 ? 0 : bfv - 20);
		COLORREF fgLigher = RGB(rfv + 20 >= 255 ? 255 : rfv + 20, gfv + 20 >= 255 ? 255 : gfv + 20, bfv + 20 >= 255 ? 255 : bfv + 20);

		AutoCompletion::setColour(bgDarker, AutoCompletion::AutocompleteColorIndex::autocompleteBg);
		AutoCompletion::setColour(bgColor, AutoCompletion::AutocompleteColorIndex::selectedBg);
		AutoCompletion::setColour(fgDarker, AutoCompletion::AutocompleteColorIndex::autocompleteText);
		AutoCompletion::setColour(fgColor, AutoCompletion::AutocompleteColorIndex::selectedText);

		AutoCompletion::setColour(bgDarker, AutoCompletion::AutocompleteColorIndex::calltipBg);
		AutoCompletion::setColour(fgDarker, AutoCompletion::AutocompleteColorIndex::calltipText);
		AutoCompletion::setColour(fgLigher, AutoCompletion::AutocompleteColorIndex::calltipHighlight);
	}
}

@end

// ===========================================================================
// Phase 41 — the Function List panel.
// (Public API declared in the NppCommandDispatcher(FunctionList) header
// category; the panel is an ivar of the main implementation, same pattern as
// the AutoCompletion category above.)
// ===========================================================================

@implementation NppCommandDispatcher (FunctionList)

// Notepad_plus::launchFunctionList (Notepad_plus.cpp:7976-8020). The reference
// news FunctionListPanel(IDD_FUNCLIST_PANEL), inits it with
// (_hInst, _hParent, &_pEditView), fills the DockedWidgetData block
// (uMask/pszModuleName/dlgID/pszName + the tab icon) and registers it with
// NPPM_DMMREGASDCKDLG before handing it the editor's default colours; the port
// maps that to the panel object + NppDockingManager registerDockablePanel:.
// The NPPM_MODELESSDIALOG remove (7986) is a pure Win32 message-loop detail
// (Tier-4: the panel is a view, not a modal dialog).
- (NppFunctionListPanel *)functionListPanel
{
	return _funcList;
}

- (void)launchFunctionList
{
	if (_funcList == nil)
	{
		_funcList = [[NppFunctionListPanel alloc] init];
		_funcList.viewManager = _viewManager;
		_funcList.docking = _docking;
		_funcList.dispatcher = self;

		// NPPM_DMMREGASDCKDLG (:8010) — the panel joins the container its
		// DWS_DF_CONT_RIGHT default picks (no persisted docking state yet).
		[_docking registerDockablePanel:_funcList];

		// :8012-8016 — the trees follow the editor's default colours.
		NppParameters &nppParam = NppParameters::getInstance();
		[_funcList setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[_funcList setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}

	// :8019 — display() (NPPM_DMMSHOW). The reload the reference gets from
	// DMN_SWITCHIN runs in the panel's panelSwitchedIn.
	[_funcList display];
}

// The reload guard of notifyBufferChanged (:6998-7001), notifyBufferActivated
// (:7077-7081) and doSave (NppIO.cpp:843-846) — identical in all three.
- (void)funcListReload
{
	if (_funcList != nil && !_funcList.isClosed && _funcList.isVisible)
		[_funcList reload];
}

// NppNotification.cpp:504-505 — SCN_UPDATEUI marks the caret line's function.
- (void)funcListMarkEntry
{
	if (_funcList != nil && !_funcList.isClosed && _funcList.isVisible)
		[_funcList markEntry];
}

// NppBigSwitch.cpp:2638-2643 — NPPM_INTERNAL_REFRESHDARKMODE on the panel: the
// new theme's default colours, then the tree-image refresh (the dark/light
// triplets resolve through getTreeViewStyle() — nppTreeViewImage, Phase 55).
- (void)funcListRefreshThemeColours
{
	if (_funcList == nil)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	[_funcList setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
	[_funcList setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	[_funcList refreshDarkMode];
}

// NppBigSwitch.cpp:787-797 — NPPM_INTERNAL_EXPORTFUNCLISTANDQUIT:
//
//	if (_pFuncList && (!_pFuncList->isClosed()))
//	{
//		_pFuncList->setClosed(false);
//		_pFuncList->serialize();
//	}
//	return true;                       (the caller then quits)
//
// The reference works on the existing panel only (it never launches one), and
// serialize() writes <file>.result.json from the parsed _foundFuncInfos. The
// -export=functionList cmdline flag that sets doFunctionListExport() is parsed
// by winmain's FLAG_ table, which is the Phase-65 seam, so on macOS this is
// reachable only through the seam's own caller (the self-test drives it).
- (BOOL)funcListExportAndQuit
{
	// NppBigSwitch.cpp:788-797 — the handler's five steps, in order: the menu item
	// and the toolbar button go to their checked state, the panel is launched,
	// opened, serialized, and the process is asked to exit. Phase 68 is the phase
	// that makes this reachable for real (`-export=functionList` used to be
	// self-test-only), so the two steps the earlier slice was missing — launching a
	// panel that does not exist yet and the quit — are here.
	//
	// The reference's launchFunctionList() is not the IDM_VIEW_FUNC_LIST toggle
	// (which would CLOSE an open panel); it is the create-and-show half, which is
	// what the toggle's else-branch does, so that is what is called here.
	_funcListMenuChecked = YES;
	if (_funcList == nil || _funcList.isClosed)
		[self launchFunctionList];
	if (_funcList == nil)
		return NO;
	_funcList.isClosed = NO;
	const BOOL serialized = [_funcList serialize] ? YES : NO;

	// The exit is a PostMessage, i.e. it happens after the current message is done;
	// the port's run loop reaches it the same way (dispatch_async to the main
	// queue), so a caller of this method still gets its answer first.
	dispatch_async(dispatch_get_main_queue(), ^{
		[self command:IDM_FILE_EXIT];
	});
	return serialized ? YES : NO;
}

// NppBigSwitch.cpp:800-805 — NPPM_INTERNAL_PRNTANDQUIT, the `-quickPrint` tail
// (winmain.cpp:745, applied at Notepad_plus_Window.cpp:449-450):
//
//	::PostMessage(_hSelf, WM_COMMAND, IDM_FILE_PRINTNOW, 0);
//	::PostMessage(_hSelf, WM_COMMAND, IDM_FILE_EXIT, 0);
//
// PORT SEAM — the print step. The reference's first post is the silent print: no
// dialog, the system default printer, paper out. This port refuses to do that on a
// flag's word: the machine on the other end of the default printer is a real
// device, and a `-quickPrint` that arrives through a file association, a handoff
// or a scripted launch must never put paper through it (the port's print QA renders
// through NppPrinter's renderPDFToPath:/renderPNGsToDir: instead — see
// docs/PLATFORM_MAPPING.md's printing chapter and the Phase-59 notes).
//
// So the seam is the print step, and the default is "declined": the flag's OTHER
// effects stay exactly as the reference's — the window is hidden before the files
// load (Notepad_plus_Window.cpp:192-194), the run is a private instance with no
// session (winmain.cpp:846-852), and the exit is posted. A host that really wants
// the print installs the handler (AppDelegate does, for a QA run that redirects the
// output to a file), and the suite drives the seam with a handler of its own so the
// plumbing — both steps, in order, exactly once — is proven without a printer.
- (void)printAndExit
{
	if (_printNowHandler)
		_printNowHandler();
	else
		NSLog(@"NppCmdLine: -quickPrint's print step declined (no NPPM_INTERNAL_PRNTANDQUIT handler installed; "
		      @"the port never sends a flag-initiated job to the default printer). The exit still runs.");

	dispatch_async(dispatch_get_main_queue(), ^{
		[self command:IDM_FILE_EXIT];
	});
}

@end


// ===========================================================================
// Phase 46 — the Document List panel (WinControls/VerticalFileSwitcher/
// VerticalFileSwitcher.{h,cpp} + VerticalFileSwitcherListView.{h,cpp} +
// Notepad_plus::launchDocumentListPanel). The dispatcher plays the Notepad_plus
// role: it owns the one live panel (the reference's _pDocumentListPanel,
// Notepad_plus.h:441) and the checkMenuItem store the two View commands
// maintain (NppCommands.cpp:1128-1170). Every `if (_pDocumentListPanel)` item
// hook of the reference is one docList* method below, no-op while the panel
// has never been launched — the reference's own null guard.
// ===========================================================================
@implementation NppCommandDispatcher (DocumentList)

// Notepad_plus::_pDocumentListPanel — nil until the first IDM_VIEW_DOCLIST
// (NppCommands.cpp:1137-1141 news VerticalFileSwitcher(IDD_DOC_SWITCHER)).
- (NppDocListPanel *)documentListPanel
{
	return _docList;
}

// Notepad_plus::launchDocumentListPanel (Notepad_plus.cpp:7619-7671):
//
//	if (_pDocumentListPanel == NULL)
//	{
//		_pDocumentListPanel = new VerticalFileSwitcher(IDD_DOC_SWITCHER);
//		HIMAGELIST hImgLst = _mainDocTab.getImgLst(tabIconSet);   // :7635
//		_pDocumentListPanel->init(hInst, getHSelf(), hImgLst);    // :7637
//		DockedWidgetData data{};  // uMask = DWS_DF_CONT_LEFT | DWS_ICONTAB |
//		                          // DWS_USEOWNDARKMODE, pszName = the
//		                          // "Document List" caption, hIcoTab =
//		                          // loadPanelIcon(IDR_DOCLIST_ICO*) (:7641-7652)
//		SendMessage(NPPM_DMMREGASDCKDLG, 0, (LPARAM)&data);       // :7654
//		_pDocumentListPanel->setBackgroundColor(currentDefaultBgColor);   // :7668
//		_pDocumentListPanel->setForegroundColor(currentDefaultFgColor);   // :7669
//	}
//	display(_pDocumentListPanel);                                  // :7671
//
// The Windows image-list argument is the main tab bar's own status-icon set
// (tb_saved..tb_monitored); the macOS panel loads the same pixels from
// Resources/tabbar through imageNamed:, so init() has no port parameter
// (Tier-4). The DockedWidgetData block lives in the panel's panelDockData
// (DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE, doclist-panel icon).
- (void)launchDocumentList
{
	if (_docList == nil)
	{
		_docList = [[NppDocListPanel alloc] init];
		_docList.viewManager = _viewManager;
		_docList.docking = _docking;
		_docList.dispatcher = self;

		// Notepad_plus.cpp:7637 — init(hInst, getHSelf(), hImgLst), one step
		// after the new and before the docking registration: the dialog is
		// created and the first initList runs (the reference's own order).
		[_docList initPanel];

		// NPPM_DMMREGASDCKDLG — the panel joins the container its
		// DWS_DF_CONT_LEFT default picks (no persisted docking state yet).
		[_docking registerDockablePanel:_docList];

		// :7668-7669 — the rows take the editor's default colours.
		NppParameters &nppParam = NppParameters::getInstance();
		[_docList setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[_docList setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}

	// :7671 — display() (NPPM_DMMSHOW). The reload the reference gets from
	// DMN_SWITCHIN runs in the panel's panelSwitchedIn.
	[_docList display];
}

// NppIO.cpp:508-510 — doOpen, right after NPPN_FILEOPENED. The reference
// passes currentView(); the caller (doOpen) resolved it the same way.
- (void)docListNewItem:(BufferID)bufferID view:(int)iView
{
	if (_docList != nil)
		[_docList newItem:bufferID view:iView];
}

// NppIO.cpp:920-947 + Notepad_plus.cpp:4952-4954 — doClose's two closeItem
// calls and the clean-untitled close inside loadBufferIntoView.
- (void)docListCloseItem:(BufferID)bufferID view:(int)iView
{
	if (_docList != nil)
		[_docList closeItem:bufferID view:iView];
}

// Notepad_plus.cpp:7067-7070 — notifyBufferActivated (currentView() argument,
// resolved by the caller).
- (void)docListActivateItem:(BufferID)bufferID view:(int)iView
{
	if (_docList != nil)
		[_docList activateItem:bufferID view:iView];
}

// Notepad_plus.cpp:6963-6965 — notifyBufferChanged, before the active-view
// guard (so a buffer no view shows still refreshes its row).
- (void)docListUpdateIcon:(Buffer *)buf
{
	if (_docList != nil)
		[_docList setItemIconStatus:buf];
}

// Notepad_plus.cpp:5257-5261 (docGotoAnotherEditView) + NppCommands.cpp:
// 1320-1323 (the Tab Colour submenu) — setItemColor(buffer_id); the reference
// passes the BufferID, which is the Buffer pointer.
- (void)docListUpdateColor:(Buffer *)buf
{
	if (_docList != nil)
		[_docList setItemColor:buf];
}

// NppBigSwitch.cpp:770-776 — NPPM_INTERNAL_DOCORDERCHANGED (tab drag, wheel
// move, pin move, MOVEFORWARD/BACKWARD and the Sort dialog all post it).
- (void)docListUpdateTabOrder
{
	if (_docList != nil)
		[_docList updateTabOrder];

	// NppBigSwitch.cpp:772-785 — the same internal message carries the plugin
	// notify after the Document List update. Both payloads are the reference's
	// own quirks, kept verbatim: hwndFrom is the message's lParam, which every
	// sender passes as the CURRENT TAB INDEX (not a window), and idFrom is the
	// active view's current buffer.
	NppDocTabModel *docTab = [_viewManager docTab];
	NppPluginsNotifyFrom(NPPN_DOCORDERCHANGED,
	                     reinterpret_cast<void *>(static_cast<uintptr_t>(docTab->getCurrentTabIndex())),
	                     reinterpret_cast<uintptr_t>([_viewManager.editView getCurrentBufferID]));
}

// NppIO.cpp:2827-2828 — the session-load tail. The reference guards on null
// only: a closed-but-alive panel reloads too.
- (void)docListReload
{
	if (_docList != nil)
		[_docList panelReload];
}

// NppBigSwitch.cpp:2653-2656 — NPPM_INTERNAL_REFRESHDARKMODE on the panel:
// the new theme's editor default colours, then the dark-mode redraw seam
// (the uxtheme group-band colours themselves join Phase 55).
- (void)docListRefreshThemeColours
{
	if (_docList == nil)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	[_docList setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
	[_docList setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	[_docList refreshDarkMode];
}

// NppCommands.cpp:367-380 — the multi-file popup's Close/Close Other Files.
//
//	if (_pDocumentListPanel)
//	{
//		vector<BufferViewInfo> bufs2Close =
//			_pDocumentListPanel->getSelectedFiles(id == IDM_DOCLIST_FILESCLOSEOTHERS);
//		fileCloseAllGiven(bufs2Close);
//		if (id == IDM_DOCLIST_FILESCLOSEOTHERS)
//			_pDocumentListPanel->activateItem(_pEditView->getCurrentBufferID(), currentView());
//	}
//
// `reverse` is the getSelectedFiles flag: YES = "everything EXCEPT the
// selection" (the Close Other Files reading).
- (void)docListCloseFiles:(BOOL)reverse
{
	if (_docList == nil)
		return;

	const std::vector<BufferViewInfo> bufs2Close = [_docList getSelectedFiles:reverse ? YES : NO];
	[self fileCloseAllGiven:bufs2Close];

	if (reverse)
	{
		// Get current buffer and its view (reference comment, :375).
		[_docList activateItem:[_viewManager.editView getCurrentBufferID]
		                  view:[_viewManager currentView]];
	}
}

// NppCommands.cpp:382-391 — the popup's Copy Names / Copy Full Paths:
//
//	std::vector<Buffer*> buffers;
//	auto files = _pDocumentListPanel->getSelectedFiles(false);
//	for (auto&& sel : files)
//		buffers.push_back(MainFileManager.getBufferByID(sel._bufID));
//	buf2Clipboard(buffers, id == IDM_DOCLIST_COPYPATHS, _hSelf);
//
// buf2Clipboard (Common.cpp:1063) is the same body the IDM_EDIT_COPY_ALL_NAMES
// case already inlines (name or full path per buffer, CRLF-separated, trailing
// CRLF trimmed); the _hSelf argument only feeds a Windows MessageBox on the
// clipboard-lock retry (Tier-4).
- (void)docListCopyFiles:(BOOL)pathnames
{
	if (_docList == nil)
		return;

	std::vector<Buffer *> buffers;
	for (const BufferViewInfo &sel : [_docList getSelectedFiles:NO])
		buffers.push_back(MainFileManager.getBufferByID(sel._bufID));

	const std::wstring crlf = L"\r\n";
	std::wstring selection;
	for (Buffer *buf : buffers)
	{
		if (buf)
		{
			const wchar_t *fileName = pathnames
				? buf->getFullPathName() : buf->getFileName();
			if (fileName)
				selection += fileName;
		}
		if (!selection.empty() && !(selection.size() >= 2 &&
		    selection.compare(selection.size() - 2, 2, crlf) == 0))
			selection += crlf;
	}
	if (!selection.empty())
		nppStr2Clipboard(selection);
}

@end


// ===========================================================================
// Phase 47 — the Folder as Workspace panel (WinControls/FileBrowser/
// fileBrowser.{h,cpp} (1936 lines) + WinControls/TreeView/ (858 + 154 lines) +
// Notepad_plus::launchFileBrowser / saveFileBrowserParam). Notepad_plus-side
// surface: Notepad_plus.h:437 (_pFileBrowser), Notepad_plus.cpp:7758-7830
// (launchFileBrowser), :1048-1059 (saveFileBrowserParam), NppCommands.cpp:
// 273-295/325-360/1211-1247 (the four commands), NppIO.cpp:2830-2836
// (user-created-session roots) + :2921-2965 (fileSaveSession's embed) and
// NppBigSwitch.cpp:2981 (the quit tail). See NppFolderAsWorkspacePanel.h for
// the panel's own mapping.
// ===========================================================================

@implementation NppCommandDispatcher (FolderAsWorkspace)

// Notepad_plus::_pFileBrowser — nil until the first launch (the reference's
// `if (_pFileBrowser == nullptr)` first-launch tests).
- (NppFolderAsWorkspacePanel *)folderAsWorkspacePanel
{
	return _fileBrowser;
}

// Notepad_plus::launchFileBrowser (Notepad_plus.cpp:7758-7830). The reference
// news FileBrowser, inits it (WM_INITDIALOG: the toolbar band, the 4 popup
// menus, the tree + its 5-icon image list), fills the DockedWidgetData block
// (DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
// IDM_VIEW_FILEBROWSER, the IDR_FILEBROWSER_ICO* tab icon, the localized
// FolderAsWorkspace/PanelTitle name) and registers it with NPPM_DMMREGASDCKDLG
// before handing over the editor's default colours. The NPPM_MODELESSDIALOG
// remove (:7770) is a pure Win32 message-loop detail (Tier-4: the panel is a
// view, not a modal dialog).
- (void)launchFileBrowser:(const std::vector<std::wstring> &)folders
         selectedItemPath:(const std::wstring &)selectedItemPath
               fromScratch:(BOOL)fromScratch
                     roots:(nullable std::vector<FileBrowserRootsInfo> *)pFileBrowserRoots
{
	if (_fileBrowser == nil)
	{
		_fileBrowser = [[NppFolderAsWorkspacePanel alloc] init];
		_fileBrowser.viewManager = _viewManager;
		_fileBrowser.docking = _docking;
		_fileBrowser.dispatcher = self;

		// FileBrowser::init — the dialog is created (the interface is built in
		// -init here, one step before the docking registration, the reference's
		// own order).
		[_fileBrowser initPanel];

		// NPPM_DMMREGASDCKDLG (:7787) — the panel joins the container its
		// DWS_DF_CONT_LEFT default picks (no persisted docking state yet).
		[_docking registerDockablePanel:_fileBrowser];

		// :7791-7794 — the tree takes the editor's default colours.
		NppParameters &nppParam = NppParameters::getInstance();
		[_fileBrowser setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[_fileBrowser setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}

	if (fromScratch)
		[_fileBrowser deleteAllFromTree];

	if (pFileBrowserRoots != nullptr)
	{
		for (FileBrowserRootsInfo &i : *pFileBrowserRoots)
			[_fileBrowser addRootFolder:i._root expandedPaths:&i._expandedPaths];
	}
	else
	{
		for (const std::wstring &i : folders)
			[_fileBrowser addRootFolder:i];
	}

	[_fileBrowser display];
	[_fileBrowser selectItemFromPath:selectedItemPath];

	// :7826-7829 — the launch always leaves the panel open and checked.
	_fileBrowserMenuChecked = YES;
	_fileBrowser.isClosed = NO;
}

// Notepad_plus::saveFileBrowserParam (Notepad_plus.cpp:1048-1059) — the WM_CLOSE
// tail hop (NppBigSwitch.cpp:2981). No panel, nothing to save: true.
- (BOOL)saveFileBrowserParam
{
	if (_fileBrowser == nil)
		return YES;   // nothing to save so true is returned

	const std::vector<std::wstring> rootPaths = [_fileBrowser getRoots];
	const std::wstring selectedItemPath = [_fileBrowser getSelectedItemPath];
	const std::vector<std::wstring> expandedPaths = [_fileBrowser getExpandedPathsFromFaW];
	std::unordered_set<std::wstring> transportPaths(expandedPaths.begin(), expandedPaths.end());
	return NppParameters::getInstance().writeFileBrowserSettings(rootPaths, selectedItemPath, transportPaths)
		? YES : NO;
}

@end


// ===========================================================================
// Phase 48 — the Project Panels (WinControls/ProjectPanel/ProjectPanel.{h,cpp}
// + WinControls/TreeView/ + the Notepad_plus-side surface). Windows sources:
// Notepad_plus.h:434-436, Notepad_plus.cpp:1026-1045/2023-2046/2072-2081/
// 2277-2289/7832-7920, NppCommands.cpp:1167-1207, NppBigSwitch.cpp:526-530/
// 548-559.
// ===========================================================================
@implementation NppCommandDispatcher (ProjectPanel)

// Notepad_plus::_pProjectPanel_1..3 — nil until that panel's first launch.
- (nullable NppProjectPanel *)projectPanelAtIndex:(NSInteger)panelID
{
	return (panelID >= 0 && panelID < 3) ? _projectPanels[panelID] : nil;
}

// Notepad_plus::launchProjectPanel (Notepad_plus.cpp:7871-7920) — the first
// command for a panel news it, docks it LEFT and paints the tree with the
// editor's default colours; every later command (and every Switch To) only
// re-opens the persisted workspace file. Both paths end by displaying the
// panel, checking the command + the View submenu and clearing isClosed.
- (void)launchProjectPanel:(NSInteger)cmdID panelIndex:(NSInteger)panelID
{
	if (panelID < 0 || panelID > 2)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	NppProjectPanel *panel = _projectPanels[panelID];

	if (panel == nil)
	{
		panel = [[NppProjectPanel alloc] init];
		_projectPanels[panelID] = panel;
		panel.viewManager = _viewManager;
		panel.docking = _docking;
		panel.dispatcher = self;
		panel.panelID = panelID;

		// :7899-7901 — setPanelTitle(getAttrNameStr(PM_PROJECTPANELTITLE,
		// "ProjectManager", "PanelTitle") + L" " + to_wstring(panelID + 1));
		// the localized label joins Phase 61. Set before initPanel, whose
		// toolbar band reads it.
		panel.panelTitle = [NSString stringWithFormat:@"%@ %ld",
		                    PM_PROJECTPANELTITLE, (long)(panelID + 1)];

		// :7876 — setWorkSpaceFilePath(nppParam.getWorkSpaceFilePath(panelID))
		// precedes create(), because WM_INITDIALOG is what opens the file.
		[panel setWorkSpaceFilePath:nppParam.getWorkSpaceFilePath((int)panelID)];

		// ProjectPanel::init + create (:7875-7877) — the interface, then the
		// docking registration.
		[panel initPanel];

		// NPPM_DMMREGASDCKDLG (:7902) — DWS_DF_CONT_LEFT | DWS_ICONTAB |
		// DWS_USEOWNDARKMODE, data.pszName = getPanelTitle(), the tab icon and
		// data.dlgID = cmdID all come from the panel's NppDockablePanel surface.
		[_docking registerDockablePanel:panel];

		// :7903-7906 — the tree takes the editor's default colours.
		[panel setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[panel setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}
	else
	{
		// :7913 — the non-forced openWorkSpace: a modified panel pointing at
		// another file asks first, and a declined answer leaves the tree as it
		// is (openWorkSpace's own keep-current branch).
		[panel openWorkSpace:nppParam.getWorkSpaceFilePath((int)panelID)];
	}

	[panel display];                                    // :7915

	// :7916-7918 — checkMenuItem(cmdID, true) (the store validateMenuItem:
	// answers from; the toolbar's _toolBar.setCheck has no counterpart here —
	// the reference sets no toolbar button for the panels) +
	// checkProjectMenuItem() + setClosed(false).
	_projectPanelMenuChecked[panelID] = YES;
	[self checkProjectMenuItem];
	panel.isClosed = NO;
}

// Notepad_plus::checkProjectMenuItem (Notepad_plus.cpp:7832-7869) — the FIRST
// View submenu that carries one of the three panel items is checked when any
// one of them is. Tier-3: GetSubMenu/GetMenuItemCount/GetMenuItemID/GetMenuState
// over NSMenu's itemArray; the three items' MF_CHECKED bit is the
// _projectPanelMenuChecked store (validateMenuItem: fills real items from the
// same store, so both spellings agree).
- (void)checkProjectMenuItem
{
	NSMenu *viewMenu = [self menuForIndex:NppMenuIndexView];
	if (viewMenu == nil)
		return;

	for (NSMenuItem *it in viewMenu.itemArray)
	{
		const NSMenu *subMenu = [it submenu];
		if (subMenu == nil)
			continue;

		BOOL found = NO;
		BOOL checked = NO;
		for (NSMenuItem *subIt in [subMenu itemArray])
		{
			const NSInteger cmd = [subIt tag];
			if (cmd < IDM_VIEW_PROJECT_PANEL_1 || cmd > IDM_VIEW_PROJECT_PANEL_3)
				continue;
			found = YES;
			if (_projectPanelMenuChecked[cmd - IDM_VIEW_PROJECT_PANEL_1])
				checked = YES;
		}

		if (found)
		{
			it.state = checked ? NSControlStateValueOn : NSControlStateValueOff;
			break;
		}
	}
}

// Notepad_plus::saveProjectPanelsParams (Notepad_plus.cpp:1026-1045) — the quit
// tail hop (NppBigSwitch.cpp:2980). Every live panel answers checkIfNeedSave
// first (a Cancelled prompt stops the quit), its workspace file path goes to
// NppParameters, and the <ProjectPanels> chapter is rewritten.
- (BOOL)saveProjectPanelsParams
{
	NppParameters &nppParams = NppParameters::getInstance();

	for (NSInteger i = 0; i < 3; ++i)
	{
		NppProjectPanel *panel = _projectPanels[i];
		if (panel == nil)
			continue;
		if (![panel checkIfNeedSave])
			return NO;
		nppParams.setWorkSpaceFilePath((int)i, [panel getWorkSpaceFilePath]);
	}
	return nppParams.writeProjectPanelsSettings() ? YES : NO;
}

// NPPM_INTERNAL_FINDINPROJECTS (NppBigSwitch.cpp:548-559) — the panel's "Find
// in Projects..." command: the dialog goes to the FIP tab, "Find what" gets the
// clipboard/selection seed, and the three checkmarks take the caller's bitmask.
// (changeFindReplaceDlgLang on the first creation is the localization hop,
// Phase 61 — the labels are compiled-in English here.)
- (void)findInProjectsWithMask:(NSInteger)msk
{
	[_findDialog doDialog:FINDINPROJECTS_DLG toShow:YES];
	[_findDialog setSearchTextWithSettings];
	[_findDialog setProjectCheckmarks:NULL mask:msk];
}

// Notepad_plus::createFilelistForProjects (Notepad_plus.cpp:2023-2046) — the
// checked-and-open panels each contribute their workspace's files, matched
// against the dialog's filter patterns. false = nothing was selected.
- (BOOL)createFilelistForProjects:(std::vector<std::wstring> &)fileNames
{
	std::vector<std::wstring> patterns2Match;
	[_findDialog getAndValidatePatterns:patterns2Match];

	const BOOL isChecked[3] = { [_findDialog isProjectPanel_1],
	                            [_findDialog isProjectPanel_2],
	                            [_findDialog isProjectPanel_3] };

	BOOL somethingIsSelected = NO;   // at least one Project Panel is open and checked
	for (NSInteger i = 0; i < 3; ++i)
	{
		NppProjectPanel *panel = _projectPanels[i];
		if (isChecked[i] && panel != nil && !panel.isClosed)
		{
			[panel enumWorkSpaceFiles:NULL patterns:patterns2Match fileNames:fileNames];
			somethingIsSelected = YES;
		}
	}
	return somethingIsSelected;
}

// Notepad_plus::findInProjects (Notepad_plus.cpp:2277-2289) — WM_FINDINPROJECTS.
// The project files have no line anchor, hence the -1 line numbers.
- (BOOL)findInProjects
{
	std::vector<std::wstring> projectFiles;
	if (![self createFilelistForProjects:projectFiles])
		return NO;

	std::vector<SearchCandidate> fileNames;
	fileNames.reserve(projectFiles.size());
	for (auto &&path : projectFiles)
		fileNames.push_back(SearchCandidate{ std::move(path), -1 });

	return [self findInFilelist:fileNames];
}

// Notepad_plus::replaceInProjects (Notepad_plus.cpp:2072-2081) — WM_REPLACE-
// INPROJECTS. Tier-4: replaceInFiles_mutex (:2049) guards the reference's
// worker-thread era; the port's flows all run on the UI thread. The result is
// the reference's "the list was empty" answer; the message handler ignores it.
- (BOOL)replaceInProjects
{
	std::vector<std::wstring> fileNames;
	if (![self createFilelistForProjects:fileNames])
		return NO;

	[self replaceInFilelist:fileNames];
	return YES;
}

@end


// ===========================================================================
// Phase 49 — the Clipboard History panel (WinControls/ClipboardHistory/
// clipboardHistoryPanel.{h,cpp} + clipboardFormats.h +
// Notepad_plus::launchClipboardHistoryPanel). The dispatcher plays the
// Notepad_plus role: it owns the one live panel (the reference's
// _pClipboardHistoryPanel, Notepad_plus.h:440) and the checkMenuItem/
// _toolBar.setCheck store the toggle maintains (NppCommands.cpp:1113-1128).
// The panel is never destroyed (the reference's only delete is
// Notepad_plus.cpp:249), which is what keeps the clipboard viewer chain —
// here the changeCount poll — recording while the panel is hidden.
// ===========================================================================
@implementation NppCommandDispatcher (ClipboardHistory)

// Notepad_plus::_pClipboardHistoryPanel — nil until the first
// IDM_EDIT_CLIPBOARDHISTORY_PANEL (NppCommands.cpp:1113 news nothing; the
// launch below does, exactly like Notepad_plus.cpp:7575-7577).
- (NppClipboardHistoryPanel *)clipboardHistoryPanel
{
	return _clipboardHistory;
}

// Notepad_plus::launchClipboardHistoryPanel (Notepad_plus.cpp:7572-7617):
//
//	if (!_pClipboardHistoryPanel)
//	{
//		_pClipboardHistoryPanel = new ClipboardHistoryPanel();                 // :7577
//		_pClipboardHistoryPanel->init(hInst, getHSelf(), &_pEditView);         // :7579
//		DockedWidgetData data{};   // uMask = DWS_DF_CONT_RIGHT | DWS_ICONTAB |
//		                           // DWS_USEOWNDARKMODE, pszName = the
//		                           // "Clipboard History" caption, hIconTab =
//		                           // loadPanelIcon(IDR_CLIPBOARDPANEL_ICO*) (:7584)
//		SendMessage(NPPM_MODELESSDIALOG, MODELESSDIALOGREMOVE, ...);           // :7586
//		data.dlgID = IDM_EDIT_CLIPBOARDHISTORY_PANEL;                          // :7597
//		SendMessage(NPPM_DMMREGASDCKDLG, 0, (LPARAM)&data);                    // :7608
//		_pClipboardHistoryPanel->setBackgroundColor(currentDefaultBgColor);    // :7611
//		_pClipboardHistoryPanel->setForegroundColor(currentDefaultFgColor);    // :7612
//	}
//	_pClipboardHistoryPanel->display();                                        // :7615
//
// The MODELESSDIALOGREMOVE hop is Tier-4: it takes the panel out of the main
// window's modeless-dialog list, which drives the Windows accelerator/isDialog
// table — the port's menu/key-equivalent routing has no such list (the same
// mapping the Function List / Document List / Folder as Workspace / Project
// Panel launches make). The DockedWidgetData block lives in the panel's own
// NppDockablePanel methods.
- (void)launchClipboardHistory
{
	if (_clipboardHistory == nil)
	{
		_clipboardHistory = [[NppClipboardHistoryPanel alloc] init];
		_clipboardHistory.viewManager = _viewManager;
		_clipboardHistory.docking = _docking;
		_clipboardHistory.dispatcher = self;

		// Notepad_plus.cpp:7579 — init(hInst, getHSelf(), &_pEditView), one step
		// after the new and before the docking registration: WM_INITDIALOG
		// (:317-326) joins the clipboard viewer chain and builds the list view
		// (the reference's own order).
		[_clipboardHistory initPanel];

		// NPPM_DMMREGASDCKDLG — the panel joins the container its
		// DWS_DF_CONT_RIGHT default picks (no persisted docking state yet).
		[_docking registerDockablePanel:_clipboardHistory];

		// :7610-7612 — the rows take the editor's default colours.
		NppParameters &nppParam = NppParameters::getInstance();
		[_clipboardHistory setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[_clipboardHistory setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}

	// :7615 — display() (NPPM_DMMSHOW).
	[_clipboardHistory display];
}

// NppBigSwitch.cpp:2658-2662 (NPPM_INTERNAL_REFRESHDARKMODE on the panel) +
// Notepad_plus.cpp:8766-8769 (refreshDarkMode) — the panel takes the new
// theme's editor default colours.
- (void)clipboardHistoryRefreshThemeColours
{
	if (_clipboardHistory == nil)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	[_clipboardHistory setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
	[_clipboardHistory setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	[_clipboardHistory refreshDarkMode];
}

// NppCommands.cpp:3366-3376 — the CONV2 encoding commands' guard, exposed for
// the suite (the command itself calls the panel directly, exactly like the
// reference's `if (_pClipboardHistoryPanel)` pair). This is the same
// trackClipboardOps, answered with the previous state.
- (BOOL)clipboardHistoryTrackOps:(BOOL)bTrack
{
	if (_clipboardHistory == nil)
		return YES;
	return [_clipboardHistory trackClipboardOps:bTrack];
}

@end


// ===========================================================================
// Phase 50 — the Document Map panel + the Document Peeker popup
// (WinControls/DocumentMap/documentMap.{h,cpp} + documentSnapshot.{h,cpp} +
// Notepad_plus::launchDocMap). The dispatcher plays the Notepad_plus role: it
// owns the one live map (_pDocMap) and the one live peeker
// (Notepad_plus.h:367 _documentPeeker), it keeps the checkMenuItem/_toolBar
// .setCheck store the toggle maintains (NppCommands.cpp:1251-1270), and it is
// the place the ~15 _pDocMap-> call sites in the reference reach.
// ===========================================================================
@implementation NppCommandDispatcher (DocumentMap)

// Notepad_plus::_pDocMap — nil until the first IDM_VIEW_DOC_MAP.
- (NppDocumentMapPanel *)documentMapPanel
{
	return _docMap;
}

// Notepad_plus::_documentPeeker — Notepad_plus.h:367's member object. The
// reference's object exists from startup and only its WINDOW is lazy
// (documentSnapshot.cpp:59-62 `if (!isCreated()) create(IDD_DOCUMENTSNAPSHOT)`),
// so the port's nil-until-first-hover object is the same observable state:
// every hop that reaches it before a hover (saveCurrentSnapshot's
// `if (_pPeekerView)`, StaticDialog::display's `if (isCreated())`) is a no-op
// there and a nil message here. The object arrives in -docMapPeekTab:inBar:,
// the one place that can create the window.
- (NppDocumentPeeker *)documentPeeker
{
	return _documentPeeker;
}

// Notepad_plus::launchDocMap (Notepad_plus.cpp:7922-7975):
//
//	if (!_pDocMap)
//	{
//		_pDocMap = new DocumentMap();                                                 // :7938
//		_pDocMap->init(hInst, getHSelf(), &_pEditView);                               // :7939
//		DockedWidgetData data{};   // uMask = DWS_DF_CONT_RIGHT | DWS_ICONTAB |
//		                           // DWS_USEOWNDARKMODE, pszName = the "Document Map"
//		                           // caption, pszAddInfo = DM_NOFOCUSWHILECLICKING
//		                           // CAPTION (documentMap.h:95-103), hIconTab =
//		                           // loadPanelIcon(IDR_DOCMAP_ICO*) (:7942)
//		SendMessage(NPPM_MODELESSDIALOG, MODELESSDIALOGREMOVE, ...);                  // :7944
//		data.dlgID = IDM_VIEW_DOC_MAP;                                                // :7953
//		SendMessage(NPPM_DMMREGASDCKDLG, 0, (LPARAM)&data);                           // :7965
//	}
//	_pDocMap->initWrapMap();   // :7968 — the map starts un-wrapped, full width
//	_pDocMap->wrapMap();       // :7969 — and is sized down if the editor wraps
//	_pDocMap->display();       // :7970
//	_pEditView->grabFocus();   // :7972 — the editor keeps the keyboard
//
// Two reference details are kept as they are. The MODELESSDIALOGREMOVE hop is
// Tier-4 (the port's menu/key-equivalent routing has no modeless-dialog list —
// the same mapping every other internal panel launch makes). And the launch
// takes NO colours: unlike the Function List / Document List / Clipboard
// History panels, the map is a Scintilla view, so it gets its colours from
// defineDocType (setSyntaxHiliting), not from setCurrentDefaultFg/BgColor.
//
// The reference's first statement is Tier-4:
//
//	if (!nppParam.isTransparentAvailable()) { message box; return; }   // :7925-7934
//
// — a Win32 layered-window capability probe (it tests the
// WS_EX_LAYERED/SetLayeredWindowAttributes the view-zone overlay needs, and is
// false on Windows 2000 and earlier: hence "Prehistoric system detected").
// macOS composites every view with an alpha, so the probe is always true and
// the message box is unreachable; the check is therefore not ported, and the
// launch cannot fail.
- (void)launchDocMap
{
	if (_docMap == nil)
	{
		_docMap = [[NppDocumentMapPanel alloc] init];
		_docMap.viewManager = _viewManager;
		_docMap.docking = _docking;
		_docMap.dispatcher = self;

		// Notepad_plus.cpp:7939 — init(hInst, getHSelf(), &_pEditView), one step
		// after the new and before the docking registration: WM_INITDIALOG
		// (:370-399) creates the map's Scintilla view and the overlay.
		[_docMap initPanel];

		// NPPM_DMMREGASDCKDLG — the panel joins the container its
		// DWS_DF_CONT_RIGHT default picks (no persisted docking state yet).
		[_docking registerDockablePanel:_docMap];
	}

	// :7968-7969 — the reference's launch always re-inits and re-computes the
	// wrap, even for a live panel: the editor's width or zoom may have changed
	// since the panel was last shown.
	[_docMap initWrapMap];
	[_docMap wrapMap];

	// :7970 — display() (NPPM_DMMSHOW, plus the overlay).
	[_docMap display];

	// :7972 — the editor keeps the keyboard. Tier-3: the reference's IsChild
	// guard is not needed (the port's grabFocus is the plain SetFocus hop, and a
	// docked panel that never takes first responder cannot be holding it).
	[_viewManager.editView grabFocus];
}

// NppNotification.cpp:164-166 (SCN_MARGINCLICK on the folder margin) + :683-684
// (the fold click) — `_pDocMap->fold(lineClick, _pEditView->isFolded(lineClick))`.
// The second argument is the editor's state AFTER its own marginClick ran, so
// the map is told to do the same thing the editor just did.
- (void)docMapFold:(size_t)line foldOrNot:(BOOL)foldOrNot
{
	if (_docMap == nil)
		return;
	[_docMap fold:line foldOrNot:foldOrNot];
}

// NppCommands.cpp:2449-2452 — View > Fold All / Unfold All. No visibility guard
// in the reference: any live map follows, even a hidden one.
- (void)docMapFoldAll:(BOOL)mode
{
	if (_docMap == nil)
		return;
	[_docMap foldAll:mode];
}

// NppCommands.cpp:2745-2749 — the wrap toggle.
- (void)docMapWrapRefresh
{
	if (_docMap == nil)
		return;
	[_docMap initWrapMap];
	[_docMap wrapMap];
}

// Notepad_plus.cpp:5062-5065 — doSwitchView's `_pDocMap->initWrapMap()`. The
// active view is now a different window with a different width, so the map's
// wrap bookkeeping is stale; only initWrapMap runs here (no wrapMap), which is
// what the reference does.
- (void)docMapViewSwitched
{
	if (_docMap == nil)
		return;
	[_docMap initWrapMap];
}

// NppCommands.cpp:4022-4025 (the Language menu), :4322-4326 (a dynamic UDL
// item), :4330-4334 (an external-language item) and NppBigSwitch.cpp:2695-2696
// (the theme change) — all four are `if (_pDocMap) _pDocMap->setSyntaxHiliting();`
// with no visibility guard, so a hidden map re-lexes too.
- (void)docMapSyntaxRefresh
{
	if (_docMap == nil)
		return;
	[_docMap setSyntaxHiliting];
}

// NppCommands.cpp:4118-4121 — Edit > RTL / LTR.
- (void)docMapChangeTextDirection:(BOOL)toRTL
{
	if (_docMap == nil)
		return;
	[_docMap changeTextDirection:toRTL];
}

// NppNotification.cpp:619-623 — the tail of the SCN_PAINTED case:
//
//	if (_pDocMap && (!_pDocMap->isClosed()) && _pDocMap->isVisible()
//	    && !_pDocMap->isTemporarilyShowing())
//	{ _pDocMap->wrapMap(); _pDocMap->scrollMap(); }
//
// All four guards, including isTemporarilyShowing: while the pointer rests on
// another tab, the map is showing THAT buffer, and following the editor would
// overwrite the peek.
- (void)docMapPainted
{
	if (_docMap == nil || _docMap.isClosed || !_docMap.isVisible
	    || _docMap.isTemporarilyShowing)
		return;
	[_docMap wrapMap];
	[_docMap scrollMap];
}

// Notepad_plus.cpp:7072-7076 — notifyBufferActivated:
// `if (_pDocMap && (!_pDocMap->isClosed()) && _pDocMap->isVisible())`.
- (void)docMapReloadOnBufferActivated
{
	if (_docMap == nil || _docMap.isClosed || !_docMap.isVisible)
		return;
	[_docMap reloadMap];
	[_docMap setSyntaxHiliting];
}

// NppBigSwitch.cpp:832-836 — WM_SIZE. The reference's WM_MOVING (:858-865) also
// calls doMove; that hop needs no port (the overlay is a subview, so it moves
// with the window — see NppDocumentMapPanel.mm -doMove).
- (void)docMapMainResized
{
	if (_docMap == nil)
		return;
	[_docMap doMove];
	[_docMap reloadMap];
}

// Notepad_plus.cpp:6780-6787 — the "Document map" widget style's two colours,
// which the stylers.xml of the active theme may override (the model's own entry
// is fgColor="FF8000" bgColor="FFFFFF", stylers.model.xml:2031, which is also
// ViewZoneDlg's two C++ defaults). The `static_cast<long>(...) != -1` test is
// the "this slot has a colour" gate every drawXXXColoursFromStylerArray uses.
- (void)drawDocumentMapColoursFromStylerArray
{
	NppStyleArray &globalStyles = NppParameters::getInstance().getGlobalStylers();
	NppStyle *docMap = globalStyles.findByName(wstring2string(VIEWZONE_DOCUMENTMAP));
	// Tier-2 in the != -1 test: the reference's `long` is 32-bit, so an unset
	// COLORREF (0xFFFFFFFF) casts to -1 and the slot is skipped. On macOS long is
	// 64-bit and the same cast yields 4294967295, so the gate would never trip —
	// int32_t is the width the reference's test actually has.
	if (docMap && static_cast<int32_t>(docMap->_fgColor) != -1)
		[NppViewZoneView setColour:docMap->_fgColor forIndex:NppViewZoneColourFocus];
	if (docMap && static_cast<int32_t>(docMap->_bgColor) != -1)
		[NppViewZoneView setColour:docMap->_bgColor forIndex:NppViewZoneColourFrost];
}

// NppNotification.cpp:691-752 — TCN_MOUSEHOVERING / TCN_MOUSEHOVERSWITCHING.
// The two document-peek preferences are independent, and both compare the
// hovered buffer against BOTH views' current buffers ("if hover on other tab"),
// so hovering the other view's active tab peeks nothing.
- (void)docMapPeekTab:(int)index inBar:(NppTabBarView *)bar
{
	NppParameters &nppParam = NppParameters::getInstance();
	const bool doPeekOnTab = nppParam.getNppGUI()._isDocPeekOnTab;
	const bool doPeekOnMap = nppParam.getNppGUI()._isDocPeekOnMap;
	if (!doPeekOnTab && !doPeekOnMap)
		return;

	NppDocTabModel *model = [_viewManager docTabForView:bar.viewIndex];
	if (model == nullptr || index < 0)
		return;

	const BufferID id = model->getBufferByIndex((size_t)index);
	Buffer *pBuf = MainFileManager.getBufferByID(id);
	if (pBuf == nullptr)
		return;

	const Buffer *currentBufMain = [_viewManager.mainEditor getCurrentBuffer];
	const Buffer *currentBufSub = [_viewManager.subEditor getCurrentBuffer];
	const BOOL isOtherTab = (pBuf != currentBufMain && pBuf != currentBufSub);

	// NppEditorView *notifyView — the reference's notifyView is the active view
	// of the window the notification came from (NppNotification.cpp's
	// isFromPrimary/isFromSecondary pick), NOT the hovered tab's view.
	NppEditorView *notifyView = [_viewManager editViewForView:bar.viewIndex];

	if (doPeekOnTab)
	{
		if (isOtherTab)
		{
			// :711-717 — TabCtrl_GetItemRect + ClientToScreen of the tab's
			// bottom-left. AppKit screen coordinates for the port, and the
			// popup's goTo: documents the y flip.
			const NSRect tab = [bar tabRectAtIndex:(NSInteger)index];
			const NSRect inWindow = [bar convertRect:tab toView:nil];
			const NSRect onScreen = [bar.window convertRectToScreen:inWindow];
			const NSPoint p = NSMakePoint(NSMinX(onScreen), NSMinY(onScreen));
			// The reference's member object plus its lazy window
			// (documentSnapshot.cpp:59-62) — this is the one hop that can make
			// either, and docPeekOnTab is off by default, so most sessions never
			// get here at all.
			if (_documentPeeker == nil)
				_documentPeeker = [[NppDocumentPeeker alloc] init];
			// :720 — pTabDocView->getScintillaEditView(), the bar's own view.
			[_documentPeeker doDialogAt:p buf:pBuf
			               fromEditView:[_viewManager editViewForView:bar.viewIndex]];
		}
		else
		{
			// :724 — hovering the active tab hides the popup.
			[_documentPeeker display:NO];
		}
	}

	if (doPeekOnMap && _docMap != nil && !_docMap.isClosed && _docMap.isVisible)
	{
		if (isOtherTab)
		{
			[_docMap showInMapTemporarily:pBuf fromEditView:notifyView];
			[_docMap setSyntaxHiliting];
		}
		else
		{
			[_docMap reloadMap];
			[_docMap setSyntaxHiliting];
		}
		// :750 — the flag that stops SCN_PAINTED from undoing the peek.
		[_docMap setTemporarilyShowing:YES];
	}
}

// NppNotification.cpp:758-777 — TCN_MOUSELEAVING. The peeker is hidden on the
// preference alone (no panel guard), the map is restored through the full
// visibility chain.
- (void)docMapPeekEnded
{
	NppParameters &nppParam = NppParameters::getInstance();

	if (nppParam.getNppGUI()._isDocPeekOnTab)
		[_documentPeeker display:NO];

	if (nppParam.getNppGUI()._isDocPeekOnMap && _docMap != nil
	    && !_docMap.isClosed && _docMap.isVisible)
	{
		[_docMap reloadMap];
		[_docMap setSyntaxHiliting];
		[_docMap setTemporarilyShowing:NO];
	}
}

// NppNotification.cpp:935 — TCN_SELCHANGE's "save map position before switch to
// a new document", before switchEditViewTo (so _pEditView is still the outgoing
// view). The Document Peeker owns the writer; the Document Map reads the same
// MapPosition back through showInMapTemporarily.
- (void)documentPeekerSaveSnapshot
{
	if (_documentPeeker == nil)
		return;
	// The reference's peeker is a member object, so saveCurrentSnapshot always
	// runs — but its body is `if (_pPeekerView)`, and that view exists only
	// after the first hover. The port's lazily-created object is the same thing:
	// nothing was ever peeked, so there is nothing to save.
	[_documentPeeker saveCurrentSnapshot:[_viewManager editView]];
}

@end


// ===========================================================================
// Phase 50 — the ASCII Codes Insertion panel
// (WinControls/AnsiCharPanel/ansiCharPanel.{h,cpp} + asciiListView.{h,cpp} +
// Notepad_plus::launchAnsiCharPanel). Same Notepad_plus-role split as the other
// panels: the dispatcher owns _pAnsiCharPanel and the toggle's checkMenuItem
// store, the panel owns the 256-row list and the two inserts.
// ===========================================================================
@implementation NppCommandDispatcher (AnsiCharPanel)

// Notepad_plus::_pAnsiCharPanel — nil until the first launch.
- (NppAnsiCharPanel *)ansiCharPanel
{
	return _ansiCharPanel;
}

// Notepad_plus::launchAnsiCharPanel (:7710-7754):
//
//	if (!_pAnsiCharPanel)
//	{
//		_pAnsiCharPanel = new AnsiCharPanel();                                        // :7715
//		_pAnsiCharPanel->init(hInst, getHSelf(), &_pEditView);                        // :7716
//		DockedWidgetData data{};   // uMask = DWS_DF_CONT_RIGHT | DWS_ICONTAB |
//		                           // DWS_USEOWNDARKMODE, create(..., isRTL) with the
//		                           // NativeLangSpeaker's RTL flag (:7721-7722),
//		                           // hIconTab = loadPanelIcon(IDR_ASCIIPANEL_ICO*)
//		SendMessage(NPPM_MODELESSDIALOG, MODELESSDIALOGREMOVE, ...);                  // :7728
//		data.dlgID = IDM_EDIT_CHAR_PANEL;                                             // :7735
//		SendMessage(NPPM_DMMREGASDCKDLG, 0, (LPARAM)&data);                           // :7744
//		_pAnsiCharPanel->setBackgroundColor(currentDefaultBgColor);                   // :7749
//		_pAnsiCharPanel->setForegroundColor(currentDefaultFgColor);                   // :7750
//	}
//	_pAnsiCharPanel->display();                                                       // :7753
//
// The MODELESSDIALOGREMOVE hop is Tier-4 (every internal panel launch makes the
// same mapping). `create(..., isRTL)` is the RTL dialog mirroring Win32 does for
// right-to-left language packs — Tier-4 here: the port's localization/RTL dialog
// work is Phase 61, and the reference's own isRTL comes from the language pack.
- (void)launchAnsiCharPanel
{
	if (_ansiCharPanel == nil)
	{
		_ansiCharPanel = [[NppAnsiCharPanel alloc] init];
		_ansiCharPanel.viewManager = _viewManager;
		_ansiCharPanel.docking = _docking;
		_ansiCharPanel.dispatcher = self;

		// Notepad_plus.cpp:7716 — init(hInst, getHSelf(), &_pEditView):
		// WM_INITDIALOG (ansiCharPanel.cpp:53-81) adds the six columns, builds
		// the list and fills the 256 rows for the active encoding.
		[_ansiCharPanel initPanel];

		// NPPM_DMMREGASDCKDLG.
		[_docking registerDockablePanel:_ansiCharPanel];

		// :7746-7750 — the rows take the editor's default colours.
		NppParameters &nppParam = NppParameters::getInstance();
		[_ansiCharPanel setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
		[_ansiCharPanel setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	}

	// :7753 — display() (NPPM_DMMSHOW).
	[_ansiCharPanel display];
}

// NppBigSwitch.cpp:2645-2650 — the theme change's colour pair (this panel has no
// NPPM_INTERNAL_REFRESHDARKMODE SendMessage, unlike the tree-view panels).
- (void)ansiCharPanelRefreshThemeColours
{
	if (_ansiCharPanel == nil)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	[_ansiCharPanel setBackgroundColor:nppParam.getCurrentDefaultBgColor()];
	[_ansiCharPanel setForegroundColor:nppParam.getCurrentDefaultFgColor()];
	[_ansiCharPanel refreshDarkMode];
}

// ---------------------------------------------------------------------------
// Phase 55 — the two fan-outs the dark-mode engine drives.
// ---------------------------------------------------------------------------

// NppBigSwitch.cpp:2633-2690 — the doChangePanel (theme change) block of
// WM_UPDATESCINTILLAS: recompute the tree-view style from the NEW theme's
// default background, push that default fg/bg into every internal panel that
// reads them, and send NPPM_INTERNAL_REFRESHDARKMODE with lParam=TRUE
// ("refreshOnlyTreeView") to the four tree owners, then latch
// g_treeViewStylePrev so the next comparison has a baseline.
//
// The reference guards every entry with `pStyle &&` (the STYLE_DEFAULT lookup
// at :2622), so a theme without a Default Style leaves all panels untouched.
- (void)applyThemeDefaultColoursToPanels
{
	NppDarkMode::calculateTreeViewStyle();

	const NppStyle *pStyle = NppParameters::getInstance().getGlobalStylers()
		.findByID(STYLE_DEFAULT);
	if (!pStyle)
		return;

	const COLORREF bg = pStyle->_bgColor;
	const COLORREF fg = pStyle->_fgColor;

	// :2640-2646 — Function List (colours + the tree-view style on BOTH trees).
	if (_funcList != nil)
	{
		[_funcList setBackgroundColor:bg];
		[_funcList setForegroundColor:fg];
		[_funcList refreshDarkMode];
	}
	// :2648-2652 — Character Panel: colours only, its run_dlgProc has no
	// REFRESHDARKMODE case at all (ListView.cpp reads isThemeDark() live).
	if (_ansiCharPanel != nil)
	{
		[_ansiCharPanel setBackgroundColor:bg];
		[_ansiCharPanel setForegroundColor:fg];
	}
	// :2654-2658 — Document List: colours only, same reason.
	if (_docList != nil)
	{
		[_docList setBackgroundColor:bg];
		[_docList setForegroundColor:fg];
	}
	// :2660-2664 — Clipboard History: colours only.
	if (_clipboardHistory != nil)
	{
		[_clipboardHistory setBackgroundColor:bg];
		[_clipboardHistory setForegroundColor:fg];
	}
	// :2666-2688 — the three Project Panels + Folder as Workspace: colours plus
	// the tree-view style.
	for (int i = 0; i < 3; ++i)
	{
		if (_projectPanels[i] == nil)
			continue;
		[_projectPanels[i] setBackgroundColor:bg];
		[_projectPanels[i] setForegroundColor:fg];
		[_projectPanels[i] refreshDarkMode];
	}
	if (_fileBrowser != nil)
	{
		[_fileBrowser setBackgroundColor:bg];
		[_fileBrowser setForegroundColor:fg];
		[_fileBrowser refreshDarkMode];
	}

	NppDarkMode::updateTreeViewStylePrev();
}

// Notepad_plus.cpp:8723-8766 — the NPPM_INTERNAL_REFRESHDARKMODE fan-out over
// the docking panels during a dark-mode switch. Those messages carry lParam 0,
// the "theme the child controls + swap the panel toolbar's image list" branch
// (functionListPanel.cpp:913-925): AppKit's appearance does the first half for
// every standard control (Tier-1), and -refreshDarkMode re-runs the second
// (the two-entry toolbar vector + the tree triplet).
//
// The panels' default fg/bg are NOT re-read here — unlike the theme-change
// block above, a dark-mode switch leaves the theme's colours alone.
- (void)refreshDarkModePanels
{
	for (int i = 0; i < 3; ++i)
	{
		if (_projectPanels[i] != nil)
			[_projectPanels[i] refreshDarkMode];
	}
	if (_funcList != nil)
		[_funcList refreshDarkMode];
	if (_fileBrowser != nil)
		[_fileBrowser refreshDarkMode];
	if (_ansiCharPanel != nil)
		[_ansiCharPanel refreshDarkMode];
	if (_docList != nil)
		[_docList refreshDarkMode];
	if (_clipboardHistory != nil)
		[_clipboardHistory refreshDarkMode];
}

// Notepad_plus.cpp:2808-2809 — doTabChanged's
// `if (_pAnsiCharPanel) _pAnsiCharPanel->switchEncoding();`. No isClosed or
// isVisible guard in the reference: a hidden panel still re-builds its rows, so
// reopening it shows the new encoding's characters.
- (void)ansiCharPanelSwitchEncoding
{
	if (_ansiCharPanel == nil)
		return;
	[_ansiCharPanel switchEncoding];
}

@end


// ===========================================================================
// Phase 43 — the macro recording engine (NppCore's NppMacroRecorder + the
// Notepad_plus-side surface). Windows sources: Notepad_plus.h:389-392,
// NppCommands.cpp:83-154/1449-1514/4423-4649, NppNotification.cpp:538-575,
// NppBigSwitch.cpp:1640-1681, Notepad_plus.cpp:2840-2848.
// ===========================================================================
// ---------------------------------------------------------------------------
// The Run dialog (Phase 60) — see the header's (Run) category.
// ---------------------------------------------------------------------------
@implementation NppCommandDispatcher (Run)

// RunDlg::run + Command::run (RunDlg.cpp:166-190 + 202-262) — the one place a
// command line is executed, shared by the Run dialog's Run button (RunDlg.cpp:
// 402) and the Run menu's user commands (NppCommands.cpp:4404-4405). The
// expansion, the ShellExecute seam and the failure text are the NppCore
// pipeline (NppRunCommand.h); what is added here is the live editor as the
// $(...) provider and the reference's box.
- (BOOL)runCommandText:(NSString *)cmdLine
{
	const npp::Command command(NppWFromNSString(cmdLine));
	const npp::NppEditorVarProvider vars(_viewManager.editView);
	const npp::NppMacShellProvider shell;

	const npp::CommandResult res = command.run(vars, shell);
	if (res.failed())
	{
		// NppDarkMode::darkMessageBoxW(hWnd, msg, L"ShellExecute - ERROR",
		// MB_ICONINFORMATION | MB_APPLMODAL) (:258) — Tier-1: an info NSAlert.
		[self messageBoxOk:NppNSStringFromW(res.errorText) title:@"ShellExecute - ERROR"];
	}
	return !res.failed();
}

// RunDlg.cpp:413-457 IDC_BUTTON_SAVE — the Shortcut popup for the combo's text,
// then the model half of the answer. The three InsertMenu calls of the reference
// (the leading separator when the region was empty, the new row, and the tail
// pair) are the menu's job on the port: -rebuildRunMenuDynamicRegion derives the
// whole region from the model on the next open, and the tail insert fails on
// Windows anyway (Tier-2, NppDynamicMenu.h).
- (BOOL)addUserCommandFromText:(NSString *)cmdLine
{
	NppParameters& nppParams = NppParameters::getInstance();
	std::vector<UserCommand>& theUserCmds = nppParams.getUserCommandList();

	const int nbCmd = static_cast<int>(theUserCmds.size());
	const int cmdID = ID_USER_CMD + nbCmd;

	DynamicMenu& runMenu = nppParams.getRunMenuItems();
	// The reference uses nbTopLevelItem to position its InsertMenu calls
	// (RunDlg.cpp:430-449). The port's Run menu derives the whole region from the
	// model on the next open, so the count needs no reader here — it is kept
	// because the reference reads it before the model changes (the same note as
	// -addCurrentMacro).
	const int nbTopLevelItem = runMenu.getTopLevelItemNumber();
	(void)nbTopLevelItem;

	// wstring2string(cmd, CP_UTF8) (:426) — the row stores UTF-8, like the
	// shortcuts.xml writer reads it back.
	const std::string cmdUtf8 = wstring2string(NppWFromNSString(cmdLine));
	UserCommand uc(Shortcut(), cmdUtf8.c_str(), cmdID);

	// if (uc.doDialog() != -1) — the modal Shortcut popup, through the same seam
	// and dialog as addCurrentMacro (0 = OK, -1 = Cancel).
	if (_shortcutPopupHandler)
	{
		if (_shortcutPopupHandler(&uc) == -1)
			return false;
	}
	else
	{
		NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:&uc];
		if ([dlg runModal] == -1)
			return false;
	}

	theUserCmds.push_back(uc);
	runMenu.push_back(MenuItemUnit(cmdID, string2wstring(uc.getName())));
	[self updateAccelerators];	// getAccelerator()->updateShortcuts() (:452)
	nppParams.setShortcutDirty();
	return true;
}

@end

@implementation NppCommandDispatcher (Macro)

// The four Notepad_plus members + the engine. Built on first use (the reference
// has them as plain members of the one Notepad_plus instance; the port has no
// Notepad_plus object, the dispatcher plays that role). The host shim borrows
// the dispatcher — the dispatcher owns both objects, so it always outlives them.
- (NppMacroRecorder &)macroRecorder
{
	if (!_macroRecorder)
	{
		_macroHost = std::make_unique<NppDispatcherMacroHost>(self);
		_macroRecorder = std::make_unique<NppMacroRecorder>(*_macroHost);
	}
	return *_macroRecorder;
}

// NPPM_GETCURRENTMACROSTATUS (NppBigSwitch.cpp:1640-1647) — the plugin message
// answers MacroStatus as an int, so the enum value is the wire format.
- (NSInteger)macroStatus
{
	return static_cast<NSInteger>([self macroRecorder].macroStatus());
}

// FindReplaceDlg.cpp:2012 — the Find dialog's per-WM_COMMAND recording gate.
- (BOOL)isMacroRecording
{
	return [self macroRecorder].macroStatus() == MacroStatus::RecordInProgress ? YES : NO;
}

// NppNotification.cpp:538-575 — SCN_MACRORECORD. Like the reference the route
// is not filtered by view: both editors carry SCI_STARTRECORD while a recording
// runs (NppCommands.cpp:1472-1473) and every other view has it off, so the
// notifications that arrive are exactly the ones Windows would record.
- (void)recordMacroRecordMessage:(NSInteger)message
						 wParam:(NSUInteger)wParam
						 lParam:(NSInteger)lParam
{
	[self macroRecorder].recordMacroRecord(static_cast<int>(message),
	                                       static_cast<uptr_t>(wParam),
	                                       static_cast<sptr_t>(lParam));
}

// NppBigSwitch.cpp:1668-1675 — WM_FRSAVE_INT.
- (void)recordSavedSnRInt:(NSInteger)cmd value:(NSInteger)lParam
{
	[self macroRecorder].recordSavedSnRInt(static_cast<int>(cmd), static_cast<sptr_t>(lParam));
}

// NppBigSwitch.cpp:1677-1681 — WM_FRSAVE_STR. The reference sends the UTF-8
// form of the dialog's std::wstring (wstring2string(..., CP_UTF8)); the port's
// std::string is UTF-8 end to end, so wstring2string is the same conversion.
- (void)recordSavedSnRStr:(NSInteger)cmd value:(const std::wstring &)strValue
{
	[self macroRecorder].recordSavedSnRStr(static_cast<int>(cmd), wstring2string(strValue).c_str());
}

// checkMacroState (Notepad_plus.cpp:2840-2848) pushes five enablements onto the
// menu items and the toolbar buttons. AppKit revalidates the menu items through
// validateMenuItem: on every menu open, so only the toolbar needs to be woken
// up (NppCommandDidDispatchNotification is the port's "the Windows check*
// passes run after WM_COMMAND" trigger, Phase 14).
- (void)macroStateChanged
{
	[NSNotificationCenter.defaultCenter postNotificationName:NppCommandDidDispatchNotification
	                                                  object:self
	                                                userInfo:nil];
}

// _mainEditView / _subEditView (NppCommands.cpp:1456-1473 touches both views
// for every start/stop/cursor call).
- (ScintillaEditView *)macroViewEngineForView:(int)whichOne
{
	return [[_viewManager editViewForView:whichOne] nppEngine];
}

// _pEditView — the active view, the one playback replays the chain on.
- (ScintillaEditView *)macroActiveEngine
{
	return [_viewManager.editView nppEngine];
}

// _invisibleEditView — FileManager's scratch view (Buffer.h:182-184, the port's
// off-screen view since Phase 24), borrowed by macroPlayback to close the undo
// actions of the documents the chain touched (NppCommands.cpp:130-147).
- (ScintillaEditView *)macroScratchEngine
{
	return MainFileManager.getScratchView();
}

// shortcut.cpp:1097-1106 — the ::SendMessage(WM_NOTIFY, SCN_CHARADDED) a
// text-inserting step implies. nmhdr.hwndFrom is the view the step ran on; the
// reference resolves it to _mainEditView/_subEditView and its
// NppNotification.cpp:207 "if (!notifyView) return FALSE" drops every other
// sender, mirrored here.
- (void)macroCharAdded:(ScintillaEditView *)fromView character:(unsigned int)character
{
	NppEditorView *mainEd = _viewManager.mainEditor;
	NppEditorView *subEd = _viewManager.subEditor;
	NppEditorView *view = nil;
	if ([mainEd nppEngine] == fromView)
		view = mainEd;
	else if ([subEd nppEngine] == fromView)
		view = subEd;
	if (!view)
		return;

	[self autoCompletionCharAdded:static_cast<NSInteger>(character) inView:view];
}

// NppCommands.cpp:123 — the mtSavedSnR step. The reference hands the step's
// UTF-8 string to the dialog as a std::wstring (string2wstring(..., CP_UTF8)); the
// dialog is the one member object that exists from init, like _findReplaceDlg.
- (void)macroExecSavedCommand:(NSInteger)cmd
					 intValue:(NSUInteger)intValue
				  stringValue:(const std::string &)stringValue
{
	[_findDialog execSavedCommand:static_cast<int>(cmd)
						 intValue:static_cast<uptr_t>(intValue)
					  stringValue:string2wstring(stringValue)];
}

// ---------------------------------------------------------------------------
// Phase 44 — the saved macros (shortcuts.xml's <Macro> chapter).
// ---------------------------------------------------------------------------

// RunMacroDlg.h:34-49 — doDialog's isCreated() branch. The reference's
// _runMacroDlg member exists from Notepad_plus's constructor but its window is
// only created when the command first runs; the port creates the object there
// too, which is why a nil _runMacroDlg elsewhere means "not created" (see the
// ivar note).
- (NppRunMacroDialog *)runMacroDialog
{
	if (!_runMacroDlg)
		_runMacroDlg = [[NppRunMacroDialog alloc] initWithHost:self];
	return _runMacroDlg;
}

// NppCommands.cpp:1463/1510 — _runMacroDlg.initMacroList().
- (void)refreshRunMacroDialogList
{
	[_runMacroDlg initMacroList];
}

// The "-- shortcuts.xml security validation --" block (NppBigSwitch.cpp:
// 1687-1736). The reference duplicates the whole block verbatim at
// NppCommands.cpp:4338-4386 for the ID_MACRO/ID_USER_CMD range; the port shares
// one predicate between the two call sites (Tier-1: same question, same answer,
// and both still `return` without running the command).
//
// The two boxes are NativeLangSpeaker::messageBox(..., MB_OK) with the
// speaker's own English defaults (the localization table is Phase 61) —
// Tier-2 NSAlert via messageBoxOk: (see PLATFORM_MAPPING).
- (BOOL)shortcutsXmlIntegrityOk
{
	NppParameters& nppParams = NppParameters::getInstance();
	NppGUI& nppGUI = nppParams.getNppGUI();
	NppFileTime noTime{};

	// If HMAC is absent from config.xml, force user enable security validation,
	// and generate and save HMAC in config.xml (reference comment)
	if (nppGUI._shortcutsXmlHmacInConfig.empty())
	{
		// Open shortcuts.xml in read-only for user to review (reference comment)
		BufferID shortcutsBufId = [self doOpen:nppParams.getShortcutsPath()
		                          isRecursive:NO
		                           isReadOnly:YES
		                             encoding:-1
		                       backupFileName:nullptr
		                            timestamp:noTime];
		if (shortcutsBufId != BUFFER_INVALID)
		{
			[_viewManager switchToFile:shortcutsBufId];

			// "ShortcutsXmlHMACMissing" — Phase 61: the speaker resolves the box
			// from the loaded pack (getMsgBoxLang, localization.cpp:1313-1338),
			// else the built-in English; the reference's messageBox() runs the same
			// resolution before its darkMessageBoxW (the port's NSAlert seam below
			// is its Tier-1 counterpart).
			std::wstring boxTitle, boxMsg;
			NativeLangSpeaker *spk = nppParams.getNativeLangSpeaker();
			if (!spk || !spk->getMsgBoxLang("ShortcutsXmlHMACMissing", boxTitle, boxMsg))
			{
				boxTitle = L"Security Warning";
				boxMsg = L"The security information for shortcuts.xml is missing in config.xml.\r\rFor security reasons, the integrity of shortcuts.xml will be checked. To run your customized command, please review the opened shortcuts.xml. If the file content is OK, use \"Validate shortcuts.xml\" from the \"Run\" menu to confirm it.";
			}
			NSString *msg = NppNSStringFromW(boxMsg);
			NSString *boxTitleNS = NppNSStringFromW(boxTitle);
			if (self.shortcutsXmlWarningHandler)
				self.shortcutsXmlWarningHandler(msg, boxTitleNS);
			else
				[self messageBoxOk:msg title:boxTitleNS];
		}
		return NO;
	}

	// If HMAC is present, calculate shortcuts.xml HMAC and compare with the one
	// from config.xml (reference comment)
	if (nppGUI._shortcutsOnDiskHmac != nppGUI._shortcutsXmlHmacInConfig)
	{
		// if they don't match, it means shortcuts.xml could be tampered with, so
		// show warning message and calculate shortcuts.xml HMAC (reference comment)

		// Open shortcuts.xml in read-only for user to review (reference comment)
		BufferID shortcutsBufId = [self doOpen:nppParams.getShortcutsPath()
		                          isRecursive:NO
		                           isReadOnly:YES
		                             encoding:-1
		                       backupFileName:nullptr
		                            timestamp:noTime];
		if (shortcutsBufId != BUFFER_INVALID)
		{
			[_viewManager switchToFile:shortcutsBufId];

			// "ShortcutsXmlTampered" — Phase 61: the speaker resolves the box
			// from the loaded pack (getMsgBoxLang), else the built-in English.
			std::wstring boxTitle, boxMsg;
			NativeLangSpeaker *spk = nppParams.getNativeLangSpeaker();
			if (!spk || !spk->getMsgBoxLang("ShortcutsXmlTampered", boxTitle, boxMsg))
			{
				boxTitle = L"Security Warning";
				boxMsg = L"The shortcuts.xml file appears to have been modified manually.\r\rFor security reasons, please review the opened shortcuts.xml. If the file content is OK, use \"Validate shortcuts.xml\" from the \"Run\" menu to confirm it.";
			}
			NSString *msg = NppNSStringFromW(boxMsg);
			NSString *boxTitleNS = NppNSStringFromW(boxTitle);
			if (self.shortcutsXmlWarningHandler)
				self.shortcutsXmlWarningHandler(msg, boxTitleNS);
			else
				[self messageBoxOk:msg title:boxTitleNS];
		}
		return NO;
	}

	// else if they match, it means shortcuts.xml is safe (reference comment)
	return YES;
}

// WM_MACRODLGRUNMACRO (NppBigSwitch.cpp:1683-1825) — the dialog's Run button.
// Verbatim, including the blocking: Windows pumps no messages while this loop
// runs, so the UI is frozen for the whole playback (Tier-1 note — a native
// "run it in the background" would change when the caret, the text and the undo
// stack are observable between the runs, so the port does not improve on it).
- (void)runMacroFromDialog
{
	NppMacroRecorder& macro = [self macroRecorder];
	if (macro._recordingMacro)	// if we're not currently recording, then playback the recorded keystrokes (reference comment)
		return;

	if (![self shortcutsXmlIntegrityOk])
		return;

	NppParameters& nppParam = NppParameters::getInstance();
	ScintillaEditView* pEditView = [self macroActiveEngine];

	const int times = [_runMacroDlg isMulti] ? [_runMacroDlg times] : -1;

	int counter = 0;
	intptr_t lastLine = pEditView->execute(SCI_GETLINECOUNT) - 1;
	intptr_t currLine = [_viewManager.editView getCurrentLineNumber];
	const int indexMacro = [_runMacroDlg macro2Exec];
	intptr_t deltaLastLine = 0;
	intptr_t deltaCurrLine = 0;
	bool cursorMovedUp = false;

	Macro m = macro._macro;

	if (indexMacro != -1)
	{
		std::vector<MacroShortcut>& ms = nppParam.getMacroList();
		m = ms[static_cast<size_t>(indexMacro)].getMacro();
	}

	// to be able to roll back all the possible macro-steps changes at once, no
	// matter how many times the current macro will be played, we need to
	// establish HERE the list of the macro playback affected docs intended for
	// the ending undo actions later and also close HERE all the opened undo
	// actions of the docs (we do not use here an explicit begin undo action
	// call, the macroPlayback() func handles all the needed undo action
	// openings) (reference comment)
	std::vector<Document> docs4EndUA;

	for (;;)
	{
		macro.macroPlayback(m, &docs4EndUA);
		++counter;
		if (times >= 0)
		{
			if (counter >= times)
				break;
		}
		else // run until eof (reference comment)
		{
			if (counter > 2 && cursorMovedUp != (deltaCurrLine < 0) && deltaLastLine >= 0)
			{
				// the current line must be monotonically increasing or monotonically
				// decreasing. Otherwise we don't know that the loop will end,
				// unless the number of lines is decreasing with every iteration.
				// (reference comment)
				break;
			}
			cursorMovedUp = deltaCurrLine < 0;
			deltaLastLine = pEditView->execute(SCI_GETLINECOUNT) - 1 - lastLine;
			deltaCurrLine = [_viewManager.editView getCurrentLineNumber] - currLine;

			if ((deltaCurrLine == 0)	// line no. not changed? (reference comment)
				&& (deltaLastLine >= 0))  // and no lines removed? (reference comment)
				break; // exit (reference comment)

			// Update the line count, but only if the number of lines remaining is
			// shrinking. Otherwise, the macro playback may never end. (reference comment)
			if (deltaLastLine < deltaCurrLine)
				lastLine += deltaLastLine;

			// save current line (reference comment)
			currLine += deltaCurrLine;

			// eof? (reference comment)
			if ((currLine > lastLine) || (currLine < 0)
				|| ((deltaCurrLine == 0) && (currLine == 0) && ((deltaLastLine >= 0) || cursorMovedUp)))
			{
				break;
			}
		}
	}

	// handle all the affected docs undo actions closing (reference comment)
	ScintillaEditView* scratch = [self macroScratchEngine];
	Document invisSciDoc = scratch->execute(SCI_GETDOCPOINTER); // store the view's original doc (reference comment)
	while (!docs4EndUA.empty())
	{
		Document doc = docs4EndUA.back();
		if (MainFileManager.getBufferFromDocument(doc) == BUFFER_INVALID)
		{
			// affected doc no longer exists (a macro step closed its associated
			// Notepad++ tab/buffer), the ending undo action is not needed (until
			// Notepad++ supports tab/buffer closing undo) (reference comment)
		}
		else
		{
			// complete the open undo action for existing doc object (reference comment)
			scratch->execute(SCI_SETDOCPOINTER, 0, doc);
			scratch->execute(SCI_ENDUNDOACTION);
		}
		docs4EndUA.pop_back();
	}
	scratch->execute(SCI_SETDOCPOINTER, 0, invisSciDoc); // restore (reference comment)
}

// Notepad_plus::addCurrentMacro (Notepad_plus.cpp:5954-5993) — the Shortcut
// popup for the chain the recorder holds. ms.init(_hinst, _hself) is not ported
// (NppShortcut.h: the model keeps no instance/window handle, the popup is built
// around the model instead of the other way round).
- (BOOL)addCurrentMacro
{
	NppParameters& nppParams = NppParameters::getInstance();
	std::vector<MacroShortcut>& theMacros = nppParams.getMacroList();

	const int nbMacro = static_cast<int>(theMacros.size());

	DynamicMenu& macroMenu = nppParams.getMacroMenuItems();
	const int nbTopLevelItem = macroMenu.getTopLevelItemNumber();
	// The reference uses nbTopLevelItem to position its three InsertMenu calls
	// (the separator pair + the new row at posBase + nbTopLevelItem,
	// Notepad_plus.cpp:5967-5985). The port's Macro menu derives the whole region
	// from the model on the next open (-rebuildMacroMenuDynamicRegion), so the
	// count needs no reader here — it is kept because the reference reads it
	// before the model changes, which is the number this function reasons about.
	(void)nbTopLevelItem;
	const unsigned long cmdID = ID_MACRO + static_cast<unsigned long>(nbMacro);
	MacroShortcut ms(Shortcut(), [self macroRecorder]._macro, static_cast<int>(cmdID));

	// if (ms.doDialog() != -1) — the modal Shortcut popup (Tier-1: NSApp
	// runModalForWindow:, 0 = OK, -1 = Cancel, the same two results).
	// The suite seam of the fileOpsConfirmHandler family (Phase 23): installed,
	// the handler edits the shortcut and answers for the popup, so the model path
	// below is reachable without a modal loop.
	if (_shortcutPopupHandler)
	{
		if (_shortcutPopupHandler(&ms) == -1)
			return false;
	}
	else
	{
		NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:&ms];
		if ([dlg runModal] == -1)
			return false;
	}

	// The reference's InsertMenu block (Notepad_plus.cpp:5967-5983) — the
	// separator pair plus the "Modify Shortcut/Delete Macro..." row it adds when
	// the region was still empty — is the menu's job on the port: the model
	// change below is everything the Macro menu's rebuild on the next open reads
	// (Tier-2, NppDynamicMenu.h). The row it inserts is IDM_SETTING_SHORTCUT_
	// MAPPER_MACRO, the Shortcut Mapper's Macro tab (Phase 45).
	theMacros.push_back(ms);
	macroMenu.push_back(MenuItemUnit(cmdID, string2wstring(ms.getName())));
	[self updateAccelerators];	// _accelerator.updateShortcuts()
	nppParams.setShortcutDirty();
	return true;
}

// IDM_EXECUTE_VALIDATE_SHORTCUTSXML (NppCommands.cpp:2962-2976) — verbatim.
// The digest lands in the live NppGUI; writeShortcutsXmlHMACConfig turns it into
// the config.xml entry and the quit tail writes it (NppBigSwitch.cpp:3023-3036,
// "it should be done before saveGUIParams for recalculeting its HMAC").
- (void)validateShortcutsXml
{
	NppParameters& nppParams = NppParameters::getInstance();

	// Read back the file content as bytes (reference comment)
	const std::string fileContent = getFileContent(nppParams.getShortcutsPath().c_str());

	// Compute HMAC (reference comment)
	const std::string machineGUID = getMachineGUID();
	const std::string hmac = computeHMAC(machineGUID, fileContent);

	// Store in config.xml (reference comment)
	nppParams.getNppGUI()._shortcutsXmlHmacInConfig = hmac;
}

// Accelerator::updateShortcuts (shortcut.cpp:709-838) — the one table, rebuilt
// from the model (see the namespace note above). The Phase-44 name of this seam
// was -updateMacroAccelerators, when only the macro rows were user-assignable;
// from Phase 45 on it is the whole table, so it is called updateAccelerators.
- (void)updateAccelerators
{
	rebuildAccelTable();
	[self refreshMenuAccelerators];
}

// Accelerator::updateFullMenu (shortcut.cpp:840-868) — see the header. Windows
// rewrites the item *string* (updateMenuItemByCommand's ModifyMenu with
// csc.toMenuItemString()), which is why a cleared row removes the "\tCtrl+K"
// suffix and a re-bound row replaces it while the name, the check mark and the
// enabled state stay (the reference's MF_CHECKED/MF_DISABLED round-trip). The
// port keeps the accelerator out of the title, so the same three outcomes come
// from the two properties below, and only for the commands that have a row:
// ModifyMenu on an unknown command id does nothing on Windows either.
- (void)refreshMenuAccelerators
{
	for (NSMenu *menu in _menuCache.allValues)
		refreshMenuAcceleratorsIn(menu);
}

// Notepad_plus::updateCommandShortcuts (Notepad_plus.cpp:9266-9298) — the two
// names + the Category of every built-in shortcut row. Windows reads both off
// _mainMenuHandle; the port reads the same strings off its own menu tree
// (-commandTooltip: is GetMenuString(MF_BYCOMMAND) over the 13 menus), so the
// Shortcut Editor's grid shows what the menu shows and the category column is
// the menu the command lives in (Tier-2, docs/PLATFORM_MAPPING.md).
//
// The two NativeLangSpeaker lookups at the top of the reference's loop
// (getNativeLangMenuString / getShortcutNameString) are the language-file names:
// Tier-4 until Phase 61, both answer empty, which is what the reference does with
// no language file loaded — so the menu string and then the row's own name win,
// in the reference's own priority order.
- (void)updateCommandShortcuts
{
	NppParameters& nppParam = NppParameters::getInstance();

	for (CommandShortcut& csc : nppParam.getUserShortcuts())
	{
		// Phase 61 — the reference reads both names off the speaker
		// (Notepad_plus.cpp:9273/9275): getNativeLangMenuString(id) for the menu
		// name and getShortcutNameString(id) for the grid name. With the speaker
		// disabled (English built in) or the pack missing the id, both answer
		// empty and the menu-tree fallback below runs — exactly the reference's
		// English behaviour.
		NativeLangSpeaker* spk = nppParam.getNativeLangSpeaker();
		std::wstring localizedMenuName = spk
			? spk->getNativeLangMenuString(static_cast<int>(csc.getID()))
			: std::wstring();
		std::wstring menuName = localizedMenuName;
		std::wstring shortcutName = spk
			? spk->getShortcutNameString(static_cast<int>(csc.getID()))
			: std::wstring();

		if (menuName.length() == 0)
		{
			NSString *t = [self commandTooltip:static_cast<NSInteger>(csc.getID())];
			if (t)
				menuName = purgeMenuItemString(NppWFromNSString(t).c_str(), true);
			else
				menuName = csc.getShortcutName();
		}

		if (shortcutName.length() == 0)
		{
			if (localizedMenuName.length() > 0)
				shortcutName = localizedMenuName;
			else if (csc.getShortcutName()[0])
				shortcutName = csc.getShortcutName();
			else
				shortcutName = menuName;
		}

		csc.setName(wstring2string(menuName).c_str(), wstring2string(shortcutName).c_str());

		csc.setCategoryFromMenu();
	}
}

// ScintillaAccelerator::updateKeys (shortcut.cpp:1122-1149) on both editor views
// (Notepad_plus.cpp:769-776 registers _mainEditView + _subEditView as its two
// Scintillas; the port's two views are the view manager's pair, visible or not).
// The reference's updateMenuItemByID tail is the menu text of the row's command —
// the port's menus read the model on every open (Tier-2).
- (void)updateScintillaKeys
{
	NppParameters& nppParam = NppParameters::getInstance();
	const std::vector<ScintillaKeyMap> & map = nppParam.getScintillaKeyList();
	const size_t mapSize = map.size();

	NppViewManager *vm = _viewManager;
	NppEditorView *views[] = { [vm editViewForView:MAIN_VIEW], [vm editViewForView:SUB_VIEW] };
	for (NppEditorView *view : views)
	{
		if (!view)
			continue;

		[view execute:SCI_CLEARALLCMDKEYS];
		for (int32_t j = static_cast<int32_t>(mapSize) - 1; j >= 0; j--) //reverse order, top of the list has highest priority (reference comment)
		{
			const ScintillaKeyMap skm = map[static_cast<size_t>(j)];
			if (skm.isEnabled())
			{	//no validating, scintilla accepts more keys (reference comment)
				const size_t size = skm.getSize();
				for (size_t index = 0; index < size; ++index)
					[view execute:SCI_ASSIGNCMDKEY withW:skm.toKeyDef(index) withL:skm.getScintillaKeyID()];
			}
		}
	}
}

// ---------------------------------------------------------------------------
// Phase 61 — the localization engine's app-side half.
// ---------------------------------------------------------------------------

// Notepad_plus ctor :195-206 + the RTL feed Buffer.cpp:134 reads. The three
// boot steps the reference runs once after NppParameters::load(): build the
// single NativeLangSpeaker from getNativeLang(), seed the LocalizationSwitcher's
// file name from it, and register the speaker into NppParameters. The English
// quirk is the engine's: init() with loadIfEnglish=false (the default) nulls a
// english.xml document, so a shipped-English install leaves the speaker
// disabled and every getter answers the built-in default — exactly the
// reference's state. The LocalizationSwitcher scan (the combo's list) is the
// window-init half and lives in AppDelegate (-bootstrapLocalizationSwitcher).
- (void)bootstrapNativeLang
{
	NppParameters& nppParam = NppParameters::getInstance();

	if (!_nativeLangSpeaker)
		_nativeLangSpeaker = std::make_unique<NativeLangSpeaker>();
	_nativeLangSpeaker->init(nppParam.getNativeLang());

	const std::string& fn = _nativeLangSpeaker->getFileName();
	if (!fn.empty())
		nppParam.getLocalizationSwitcher().setFileName(fn.c_str());
	nppParam.setNativeLangSpeaker(_nativeLangSpeaker.get());

	// The RTL flags the edit-zone gate reads (Buffer.cpp:134 / NppIO.cpp:2513
	// seams — the port feeds them through NppAppDefaults).
	nppAppDefaults()._isRTL = _nativeLangSpeaker->isRTL();
	nppAppDefaults()._isEditZoneRTL = _nativeLangSpeaker->isEditZoneRTL();
}

// changeMenuLang (localization.cpp:378-467) over the live menus: the Entries
// pass renames the top-level titles (the menu bar — through the block
// AppDelegate installs), the Commands pass renames by command id (a recursive
// tag search over every dropdown), and the SubEntries pass walks the
// GetSubMenu(x)->(y)->(z) positions. The reference's ModifyMenu targets a
// popup item whose uID it ignores, so the ports of those only set the title;
// the mnemonic '&' is consumed the same way the bar does it.
- (void)applyLocalizedMenuLang
{
	NativeLangSpeaker* spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (!spk)
		return;

	// The sink blocks capture self directly: they run synchronously inside
	// changeMenuLang and die with this frame.
	MenuLangTarget menu;
	menu.setTopLevelTitle = ^(int pos, const std::wstring& title)
	{
		if (self.topLevelTitleHandler)
			self.topLevelTitleHandler(pos, NppNSStringFromW(title));
	};
	menu.setCommandTitle = ^(int cmd, const std::wstring& title)
	{
		for (NSUInteger i = 0; i <= (NSUInteger)NppMenuIndexHelp; ++i)
		{
			NSMenu *top = [self menuForIndex:i];
			if (top)
				[self _applyLocalizedCommandTitleInMenu:top cmd:cmd
		                             title:NppConsumeMenuMnemonics(NppNSStringFromW(title))];
		}
	};
	menu.setSubMenuTitle = ^bool(int x, int y, int z, const std::wstring& title)
	{
		if (x < 0 || x > (int)NppMenuIndexHelp)
			return false;                                  // GetSubMenu(menuHandle, x)
		NSMenu *hSubMenu = [self menuForIndex:(NSUInteger)x];
		if (!hSubMenu)
			return false;
		if (y < 0 || (NSUInteger)y >= hSubMenu.numberOfItems)
			return false;
		NSMenuItem *itemY = [hSubMenu itemAtIndex:(NSUInteger)y];
		if (!itemY.submenu)
			return false;                                  // GetSubMenu(hSubMenu, y)
		NSMenu *hSubMenu2 = itemY.submenu;
		NSMenu *hMenu = hSubMenu;
		NSInteger pos = y;
		if (z != -1)
		{
			if (z < 0 || (NSUInteger)z >= hSubMenu2.numberOfItems)
				return false;
			if (![hSubMenu2 itemAtIndex:(NSUInteger)z].submenu)
				return false;                              // GetSubMenu(hSubMenu2, z)
			hMenu = hSubMenu2;
			pos = z;
		}
		if ((NSUInteger)pos >= hMenu.numberOfItems)
			return false;
		[hMenu itemAtIndex:(NSUInteger)pos].title =
			NppConsumeMenuMnemonics(NppNSStringFromW(title));
		return true;
	};

	spk->changeMenuLang(menu);
}

// ModifyMenu(hMainMenu, id, MF_BYCOMMAND, id, name) — the recursive search
// Win32 runs over the whole menu tree; command ids are unique, so the first
// tag match is the one renamed and the search stops there.
- (void)_applyLocalizedCommandTitleInMenu:(NSMenu *)menu cmd:(NSInteger)cmd title:(NSString *)title
{
	for (NSMenuItem *item in menu.itemArray)
	{
		if (item.tag == cmd)
		{
			item.title = title;
			return;
		}
		if (item.submenu)
			[self _applyLocalizedCommandTitleInMenu:item.submenu cmd:cmd title:title];
	}
}

// NPPM_INTERNAL_RELOADNATIVELANG (NppBigSwitch.cpp:1025-1037) →
// Notepad_plus::reloadLang (:7431-7569), in the reference's order: re-load the
// pack, re-init the speaker with loadIfEnglish = true (the combo switch keeps
// English active), feed the RTL flags, re-translate the main menu, reset the
// shortcut-name map, refresh the shortcut rows + accelerators, re-seed the
// recent-file list's encoding, and re-translate the created Run dialog. The
// Scintilla context-menu strings, the tab-popup menus and the remaining
// created dialogs join as their localization seams land (the port's tab menu
// is built on demand and the reference's isCreated() gate skips it when closed,
// so a reload never forces one open); the plugin notification half runs when
// the caller asks for it (-reloadNativeLangNotifyingPlugins:, NPPN_NATIVELANGCHANGED).
- (void)reloadNativeLang
{
	// The reference's FALSE case (preferenceDlg.cpp:934) — reload, no plugin.
	[self reloadNativeLangNotifyingPlugins:NO];
}

- (void)reloadNativeLangNotifyingPlugins:(BOOL)doNotif
{
	NppParameters& nppParam = NppParameters::getInstance();

	if (!nppParam.reloadLang())
		return;
	NppXml::Document nativeLangDocRoot = nppParam.getNativeLang();
	if (nativeLangDocRoot == nullptr)
		return;

	if (_nativeLangSpeaker)
	{
		_nativeLangSpeaker->init(nativeLangDocRoot, true);
		nppAppDefaults()._isRTL = _nativeLangSpeaker->isRTL();
		nppAppDefaults()._isEditZoneRTL = _nativeLangSpeaker->isEditZoneRTL();

		[self applyLocalizedMenuLang];
		_nativeLangSpeaker->resetShortcutMenuNameMap();
	}

	[self updateCommandShortcuts];
	[self updateAccelerators];

	if (_lastRecentFileList)
		_lastRecentFileList->setLangEncoding(NativeLangSpeaker::getLangEncoding());

	// The created-dialog pass (:7496-7561). The Run dialog is the one this
	// phase owns (Phase 60's known gap); the others keep their documented
	// hooks until their localization seams land.
	if (_runDlg && _runDlg.isWindowVisible)
		[_runDlg applyLocalizedLang];

	// NppBigSwitch.cpp:1028-1038 — the message's doNotif half, after the whole
	// reload: NPPN_NATIVELANGCHANGED, idFrom 0.
	if (doNotif)
		NppPluginsNotify(NPPN_NATIVELANGCHANGED, 0);
}

@end

// ---------------------------------------------------------------------------
// Phase 64 — the plugin host: the NppData handles, the NPPM_* dispatcher, the
// Plugins menu region and the check store
// ---------------------------------------------------------------------------

namespace
{
	// resource.h:25 — VERSION_INTERNAL_VALUE ("8.991"), the string
	// NPPM_GETNPPVERSION parses (NppBigSwitch.cpp:1578-1640). The port reports
	// the reference version it implements rather than a version of its own:
	// plugins gate features on this number (`if (HIWORD(v) >= 8) …`), so
	// answering the port's own release would turn off features the port does
	// implement — the parity-breaking kind of difference (docs/PLUGIN_API.md
	// §7.5). One home for the number: NppCore::versionInternalString().
	// Phase 65: the value is the shared nppReportedVersionString() (NppAppDefaults),
	// because the same number now also drives the plugin index's compatibility
	// arithmetic (pluginsAdmin.cpp:895-899).
	const std::wstring &kNppVersionValue = nppReportedVersionString();

	// The reference's two string-answer shapes, both of which answer through
	// lParam and both of which treat wParam == 0 as "assume the std::wstring buffer
	// is large enough" (the reference's own retro-compat comments):
	//
	//   * NppBigSwitch.cpp:1096-1106 (the path family) — too long answers FALSE
	//     and copies nothing, otherwise a plain lstrcpy;
	//   * NppBigSwitch.cpp:1135-1149 (the word/line pair) — lstrcpyn into a
	//     buffer that is strictly longer than the string, FALSE otherwise.
	//
	// lstrcpyn(dst, src, n) copies at most n-1 characters and always
	// NUL-terminates; the reference's own gate means it never actually truncates.
	//
	// The null-lParam guard is the port's one deviation: the reference would
	// fault inside lstrcpy, and a plugin that crashes the host is not a
	// behaviour worth porting (the port answers FALSE, Tier-2).
	LRESULT NppPluginAnswerString(const wchar_t *src, WPARAM wParam, LPARAM lParam, bool bounded)
	{
		wchar_t *dst = reinterpret_cast<wchar_t *>(lParam);
		if (dst == nullptr)
			return FALSE;

		if (wParam == 0)
		{
			wcscpy(dst, src);
			return TRUE;
		}

		const size_t limit = static_cast<size_t>(wParam);
		if (wcslen(src) >= limit)
			return FALSE;

		if (bounded)
		{
			// lstrcpyn — bounded and NUL-terminated (the copy above would be
			// identical here, the gate already proved it fits; spelled out so
			// the two reference shapes stay distinguishable).
			wcsncpy(dst, src, limit - 1);
			dst[limit - 1] = L'\0';
		}
		else
		{
			wcscpy(dst, src);
		}
		return TRUE;
	}

	// The RUNCOMMAND_USER answers. The reference reaches them with
	// ::SendMessage(hwnd, RUNCOMMAND_USER + var, ...) — and NppBigSwitch.cpp:1071
	// -1242 is that message's handler, so the $(...) tokens a Run command uses
	// and the NPPM_GETFULLCURRENTPATH-family a plugin uses are the same code.
	// NppEditorVarProvider is that handler, ported for the print header/footer
	// (Phase 59) and the Run dialog (Phase 60); this helper runs it into the
	// reference's widest buffer (CURRENTWORD_MAXLENGTH) so the caller can apply
	// the message's own wParam gate on top.
	std::wstring NppPluginVarAnswer(NppEditorView *ev, int varId)
	{
		wchar_t str[CURRENTWORD_MAXLENGTH] = { L'\0' };
		if (ev != nullptr)
			npp::NppEditorVarProvider(ev).stringFor(varId, str, CURRENTWORD_MAXLENGTH);
		return str;
	}

	// PluginsMenuTarget (NppPluginsManager.h) — the seam behind the reference's
	// ::InsertMenu / ::CheckMenuItem calls (PluginsManager.cpp:580-611). The
	// reference writes once into the HMENU it keeps for the process; the port's
	// in-window menu bar rebuilds the Plugins popup from the model on every
	// open, so this target renders NSMenu rows instead — the same rows, the same
	// positions, the same command ids.
	//
	// The rows are built exactly like every other row of the menu bar
	// (-_addItemTo:title:cmdID:): action -nppInvoke:, target the dispatcher, the
	// command id in the tag. That is what makes a plugin command reach
	// -_command: with its ID_PLUGINS_CMD + n id, and what lets
	// -validateMenuItem: answer its enablement and its check state.
	class NppPluginsMenuTarget final : public PluginsMenuTarget
	{
	public:
		NppPluginsMenuTarget(NSMenu *menu, NppCommandDispatcher *owner)
			: _menu(menu), _owner(owner) {}

		// InsertMenu(_hPluginsMenu, i, MF_BYPOSITION | MF_POPUP, hMenu, name).
		void *insertPopupAt(size_t pos, const std::wstring &title) override
		{
			// The popup's name is the plugin's getName() answer, and InsertMenu
			// consumes its mnemonic '&' like every other menu text.
			NSString *name = NppConsumeMenuMnemonics(NppNSStringFromW(title));
			NSMenuItem *holder = [[NSMenuItem alloc] initWithTitle:name action:nil keyEquivalent:@""];
			NSMenu *popup = [[NSMenu alloc] initWithTitle:name];
			[holder setSubmenu:popup];
			[_menu insertItem:holder atIndex:clamped(_menu, pos)];
			return (__bridge void *)popup;
		}

		// InsertMenu(_hPluginsMenu, i, MF_BYPOSITION | MF_SEPARATOR, 0, L"").
		void insertSeparatorAt(size_t pos) override
		{
			[_menu insertItem:[NSMenuItem separatorItem] atIndex:clamped(_menu, pos)];
		}

		// InsertMenu(_pluginMenu, j, MF_BYPOSITION | MF_SEPARATOR, 0, L"") — the
		// _pFunc == NULL row of the plugin's own list.
		void insertSeparatorIn(void *popup, size_t pos) override
		{
			NSMenu *menu = (__bridge NSMenu *)popup;
			[menu insertItem:[NSMenuItem separatorItem] atIndex:clamped(menu, pos)];
		}

		void insertItemAt(size_t pos, int cmdID, const std::wstring &title) override
		{
			insertRow(_menu, pos, cmdID, title);
		}

		// InsertMenu(_pluginMenu, j, MF_BYPOSITION, cmdID, itemName).
		void insertItemIn(void *popup, size_t pos, int cmdID, const std::wstring &title) override
		{
			insertRow((__bridge NSMenu *)popup, pos, cmdID, title);
		}

		// CheckMenuItem(_hPluginsMenu, cmdID, MF_BYCOMMAND | MF_CHECKED). The
		// reference writes the persistent menu; the port records the state, which
		// -validateMenuItem: answers from on every open (the reference's next
		// menu open reads back the same state from its HMENU).
		void checkItem(int cmdID) override
		{
			[_owner setPluginCommand:cmdID checked:YES];
		}

	private:
		// MF_BYPOSITION past the end is the end (Win32 clamps the position).
		static NSInteger clamped(NSMenu *menu, size_t pos)
		{
			return MIN(static_cast<NSInteger>(pos), static_cast<NSInteger>(menu.numberOfItems));
		}

		void insertRow(NSMenu *menu, size_t pos, int cmdID, const std::wstring &title)
		{
			// The reference's row text is "name\tCtrl+Alt+S" — addInMenuFromPMIndex
			// appends the shortcut after a tab (PluginsManager.cpp:600-601),
			// because Windows menu text carries the accelerator. On macOS the
			// keyEquivalent property renders it natively, and
			// refreshMenuAcceleratorsIn already writes it from the same
			// PluginCmdShortcut rows (the Phase-45 accelerator table iterates
			// getPluginCommandList), so the tab suffix is dropped here instead of
			// being drawn as a literal tab (Tier-2, docs/PLATFORM_MAPPING.md).
			const std::wstring itemName = title.substr(0, title.find(L'\t'));

			NSMenuItem *item = [[NSMenuItem alloc]
				 initWithTitle:NppConsumeMenuMnemonics(NppNSStringFromW(itemName))
			            action:@selector(nppInvoke:)
			     keyEquivalent:@""];
			item.target = _owner;
			item.tag = cmdID;
			if (const NppAccel *a = accelForCommand(static_cast<NSUInteger>(cmdID)))
			{
				item.keyEquivalent = a->key;
				item.keyEquivalentModifierMask = menuItemKeyMask(a->mods);
			}
			[menu insertItem:item atIndex:clamped(menu, pos)];
		}

		NSMenu *__unsafe_unretained _menu;
		NppCommandDispatcher *__unsafe_unretained _owner;
	};
} // namespace

@implementation NppCommandDispatcher (Plugins)

- (NppPluginsManager *)pluginsManager
{
	return _pluginsManager;
}

- (void)setPluginsManager:(NppPluginsManager *)manager
{
	_pluginsManager = manager;

	// The checks belong to the plugin set they were asked for. On Windows that is
	// automatic: NPPM_SETMENUITEMCHECK is a CheckMenuItem(MF_BYCOMMAND) inside the
	// plugin's own submenu (NppBigSwitch.cpp:3301-3306), and the submenu — every
	// tick in it — is destroyed when the plugin is unloaded, so a tick can neither
	// outlive its plugin nor be seen by the plugin that is handed the same
	// ID_PLUGINS_CMD + n next. The port keeps the ticks in a set keyed by command
	// id instead, because a native menu is rebuilt from the model rather than kept
	// for the process (Tier-2, docs/PLATFORM_MAPPING.md), so the lifetime has to be
	// stated: a new manager means a new plugin set, and the old set's ticks go with
	// it. See -resetPluginMenuChecksForRebuiltMenu for the same rule at the pass
	// that rebuilds the rows.
	[_pluginMenuChecks removeAllObjects];
}

- (NppPluginsAdminDialog *)pluginsAdminDialog
{
	if (_pluginsAdminDlg == nil)
		_pluginsAdminDlg = [[NppPluginsAdminDialog alloc] initWithDispatcher:self];
	return _pluginsAdminDlg;
}

- (void)setPluginsAdminDialog:(NppPluginsAdminDialog *)dialog
{
	_pluginsAdminDlg = dialog;
}

- (BOOL)pluginAdminEnabled
{
	return _pluginAdminEnabled;
}

- (void)setPluginAdminEnabled:(BOOL)enabled
{
	_pluginAdminEnabled = enabled;
}

// ---------------------------------------------------------------------------
// Phase 65 — the plugin importer
// ---------------------------------------------------------------------------

// Notepad_plus::addNppPlugins (Notepad_plus.cpp:7304-7349) + the
// IDM_SETTING_IMPORTPLUGIN handler (NppCommands.cpp:3434-3452).
//
// The reference picks .dll files (its filter, NppCommands.cpp:3437-3438) and
// writes each one into its OWN folder under the plugin root:
// <root>\<name>\<name>.dll, creating the folder when needed, overwriting an
// existing file (::CopyFile(..., FALSE)). That per-plugin folder is how a
// single-file plugin gets a home for its own data files — and it is the shape
// the reference's own loader scans for (<name>\<name>.dll,
// PluginsManager.cpp:361-368).
//
// Tier-2 (docs/PLATFORM_MAPPING.md): a macOS plugin is a <Name>.bundle
// DIRECTORY, and the port's loader reads <root>/<Name>.bundle (the documented
// mapping of that scan, NppPluginsManager.cpp:94-144). A bundle already carries
// its own folder, so the import writes the package flat into the root and the
// same overwrite rule applies: an existing package of the same name is replaced,
// never merged. A selection that is not a .bundle package is skipped — the
// reference's panel cannot offer anything but .dll in the first place.
//
// Returns the destination paths, which is what the reference's copiedFiles
// vector is: its caller only ever asks for its size.
- (NSArray<NSString *> *)importPluginPackagesFromURLs:(NSArray<NSURL *> *)urls
{
	std::wstring destDirName = nppAppDefaults()._pluginRootDir;
	if (destDirName.empty())
		return @[];

	// ::CreateDirectory when the root is missing (:7317-7320)
	if (!nppDoesDirectoryExist(destDirName.c_str()))
		static_cast<void>(::mkdir(wstring2string(destDirName).c_str(), 0755));

	NSMutableArray<NSString *> *copied = [NSMutableArray array];
	for (NSURL *url in urls)
	{
		NSString *srcPath = url.path;
		if (!srcPath || ![NSFileManager.defaultManager fileExistsAtPath:srcPath])
			continue;

		const std::wstring name = nppPathFindFileName(string2wstring(srcPath.UTF8String));
		static const std::wstring bundleSuffix = L".bundle";
		if (name.size() <= bundleSuffix.size() ||
		    name.compare(name.size() - bundleSuffix.size(), bundleSuffix.size(), bundleSuffix) != 0)
			continue;

		std::wstring destName = destDirName;
		pathAppend(destName, name);
		const std::wstring src = string2wstring(srcPath.UTF8String);
		if (src == destName)
			continue;                       // copying a package onto itself fails

		NSString *dstPath = [NSString stringWithUTF8String:wstring2string(destName).c_str()];
		NSError *err = nil;
		// bFailIfExists = FALSE: the reference overwrites, so the old package goes
		// first (a directory copy would otherwise merge into it).
		[NSFileManager.defaultManager removeItemAtPath:dstPath error:NULL];
		if (![NSFileManager.defaultManager copyItemAtPath:srcPath toPath:dstPath error:&err])
			continue;
		[copied addObject:[NSString stringWithUTF8String:wstring2string(destName).c_str()]];
	}
	return copied;
}

// The Settings menu's "Import Plugin(s)...". The panel is the reference's
// CustomFileDialog with its single ".dll / Notepad++ plugin" filter; the port's
// filter is the .bundle package, and NSOpenPanel expresses a filter as content
// types rather than a combo box (Tier-2), so the filter's NAME becomes the
// panel's message — the same choice -importStyleThemes documents.
- (void)importPlugins
{
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	panel.message = @"Textoryx plugin";
	panel.prompt = @"Open";
	panel.allowsMultipleSelection = YES;
	panel.canChooseFiles = YES;
	panel.canChooseDirectories = YES;		// a .bundle IS a directory
	UTType *bundleType = [UTType typeWithFilenameExtension:@"bundle"];
	if (bundleType)
		panel.allowedContentTypes = @[ bundleType ];
	panel.allowsOtherFileTypes = NO;
	if ([panel runModal] != NSModalResponseOK)
		return;

	NSArray<NSString *> *copiedFiles = [self importPluginPackagesFromURLs:panel.URLs];

	// Tell users to restart Notepad++ to load plugin (NppCommands.cpp:3441-3450) —
	// the NativeLangSpeaker's NeedToRestartToLoadPlugins box, MB_OK | MB_APPLMODAL,
	// only when something was actually copied. Tier-2: NSAlert for the box.
	if (copiedFiles.count)
	{
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = @"Textoryx needs to be relaunched";
		[alert addButtonWithTitle:@"OK"];
		[alert setInformativeText:@"You have to restart Textoryx to load plugins you installed."];
		[alert runModal];
	}
}

- (void)installPluginHost
{
	if (_pluginsManager == nullptr)
		return;

	// The free-function doorway first: NppPluginNppHandle() answers the handles
	// below, and it can only do that once the host pair is registered.
	NppPluginsSetHost(_pluginsManager, self);

	// Notepad_plus.cpp:529-536 — _pluginsManager.init(nppData), whose three
	// handles are the Notepad_plus window and the two Scintilla views. The port
	// hands over the objects that answer what a plugin sends to those handles
	// (docs/PLUGIN_API.md §7.3), and _sendMessage is the trampoline that routes
	// them (NppPluginSendMessage).
	NppData nppData{};
	nppData._nppHandle = NppPluginNppHandle();
	nppData._scintillaMainHandle = NppPluginScintillaHandle(MAIN_VIEW);
	nppData._scintillaSecondHandle = NppPluginScintillaHandle(SUB_VIEW);
	nppData._sendMessage = &NppPluginSendMessage;
	_pluginsManager->init(nppData);
}

- (void)runPluginsMenuModelPass
{
	if (_pluginsManager == nullptr)
		return;

	// The throwaway menu: the insertions are rendered here and dropped, because
	// the popup the user opens is rebuilt from the model
	// (-rebuildPluginsMenuRegion:). enablePluginAdmin is Notepad_plus.cpp:538's
	// initFromJson() answer, which the boot records (setPluginAdminEnabled:);
	// true is what adds the reference's "Plugins Admin..." row
	// (PluginsManager.cpp:628-633).
	// The rows are about to be built again, so the ticks drawn on the previous set
	// go first (see -resetPluginMenuChecksForRebuiltMenu). The loaded plugins'
	// _init2Check rows are re-marked during the pass itself.
	[self resetPluginMenuChecksForRebuiltMenu];

	NSMenu *scratch = [[NSMenu alloc] initWithTitle:@"Plugins"];
	NppPluginsMenuTarget target(scratch, self);
	_pluginsManager->initMenu(target, _pluginAdminEnabled ? true : false);

	// The live popup gets the same rows now, not on its first open: the
	// reference's initMenu builds them straight into the HMENU
	// (Notepad_plus.cpp:539), so a plugin's rows exist from the first moment —
	// for the user, for the accessibility tree, and for anything that reads the
	// menu without opening it.
	[self rebuildPluginsMenuRegion:[self menuForIndex:NppMenuIndexPlugins]];
}

// Empties the plugin check store. The reference has nothing to empty: it builds
// the plugin menu exactly once per process (Notepad_plus.cpp:695), so the ticks
// and the rows they are drawn on are created together and destroyed together, and
// there is no moment where a tick could be left pointing at somebody else's
// command. This pass is that once-per-process moment for the port, so the store
// is rebuilt with the rows.
- (void)resetPluginMenuChecksForRebuiltMenu
{
	[_pluginMenuChecks removeAllObjects];
}

- (void)rebuildPluginsMenuRegion:(NSMenu *)menu
{
	// Notepad_plus.rc:1327 puts the single "Open Plugins Folder..." row in the
	// popup, and initMenu then inserts its separator at position 0 (before that
	// row) and every plugin submenu before the separator, so the final Windows
	// order is
	//
	//   <plugin submenu>, <plugin submenu>, …, separator, Open Plugins Folder...
	//
	// With no plugins loaded the separator is never inserted and the popup is
	// just the rc row — the state the reference's Plugins menu shows today.
	//
	// The rebuild is whole-menu (the port's Tier-2 replacement for the reference
	// keeping _hPluginsMenu for the process): clear, re-render the rows initMenu
	// handed out, then append the rc row where Windows leaves it. renderMenuInto
	// renders nothing for an empty plugin list, which is what makes the no-plugin
	// popup come out right without a special case here.
	[menu removeAllItems];

	if (_pluginsManager != nullptr)
	{
		NppPluginsMenuTarget target(menu, self);
		_pluginsManager->renderMenuInto(target);
	}

	// Phase 111 — the bridge provider's rows: one submenu per live bridged
	// plugin, its commands as rows, additions beside the native group and
	// never replacements for it. With no bridge.json (or no live stub) this
	// loop adds nothing and the popup is exactly the surface the comments
	// above describe — which is why the parity surface gates stay green
	// without a bridge present.
	for (NSDictionary *prov in [NppPluginBridge.shared providers])
	{
		if (![prov[@"alive"] boolValue])
			continue;
		NSArray<NSString *> *names = prov[@"names"];
		if (names.count == 0)
			continue;
		NSMenu *submenu = [[NSMenu alloc] initWithTitle:prov[@"name"]];
		NSMenuItem *sub = [[NSMenuItem alloc] initWithTitle:prov[@"name"]
	                                                 action:nil keyEquivalent:@""];
		sub.submenu = submenu;
		for (NSUInteger i = 0; i < names.count; ++i)
		{
			NSString *nm = names[i];
			if (nm.length == 0)
			{
				[submenu addItem:[NSMenuItem separatorItem]];
				continue;
			}
			NSInteger synth = NPP_BRIDGE_CMD_BASE
			                + (NSInteger)[prov[@"slot"] integerValue] * 0x10000
			                + (NSInteger)i;
			NSMenuItem *item = [self _addItemTo:submenu title:nm cmdID:synth];
			if ([self isPluginCommandChecked:synth])
				item.state = NSControlStateValueOn;
		}
		[menu addItem:sub];
	}

	// The "Plugins Admin..." row, when the index loaded (PluginsManager.cpp:
	// 628-633 — the row and a separator, inserted after the leading separator
	// initMenu adds for the plugin submenus). Windows' final order is
	//
	//   <submenu>, …, separator, Plugins Admin..., separator, Open Plugins Folder...
	//
	// and with no plugins at all the leading separator is never inserted, so the
	// popup starts at "Plugins Admin..." — both reproduced by the sequence here.
	if (_pluginAdminEnabled)
	{
		[self _addItemTo:menu title:@"Plugins Admin..." cmdID:IDM_SETTING_PLUGINADM];
		[menu addItem:[NSMenuItem separatorItem]];
	}

	[self _addItemTo:menu title:@"Open Plugins Folder..." cmdID:IDM_SETTING_OPENPLUGINSDIR];

	// Phase 111 QA seam: with NPP_QA_MENU_DUMP=Plugins the rebuilt popup's
	// rows go to stderr, titles and check states included, so a harness
	// measures the live menu model from outside the process — the same
	// surface the owner-drawn popup draws from, read where it is built.
	if (getenv("NPP_QA_MENU_DUMP") && strcmp(getenv("NPP_QA_MENU_DUMP"), "Plugins") == 0)
	{
		// One unambiguous line per row: depth, then the title, then the state.
		// Submenu rows carry their submenu's title in a separate field so a
		// harness can never confuse a submenu title with a row title.
		for (NSMenuItem *item in menu.itemArray)
		{
			fprintf(stderr, "p111 row: depth=0 title=%s%s\n",
			        item.title.UTF8String ?: "",
			        item.state == NSControlStateValueOn ? " checked=1" : " checked=0");
			if (item.submenu)
				for (NSMenuItem *sub in item.submenu.itemArray)
					fprintf(stderr, "p111 row: depth=1 menu=%s title=%s%s\n",
					        item.title.UTF8String ?: "", sub.title.UTF8String ?: "",
					        sub.state == NSControlStateValueOn ? " checked=1" : " checked=0");
		}
	}
}

- (void)bridgeCheckChanged:(NSNotification *)note
{
	NSInteger cmd = [note.userInfo[@"cmd"] integerValue];
	BOOL checked = [note.userInfo[@"checked"] boolValue];
	[self setPluginCommand:cmd checked:checked];
}

- (void)markPluginCommandChecked:(NSInteger)cmdID
{
	[self setPluginCommand:cmdID checked:YES];
}

- (void)setPluginCommand:(NSInteger)cmdID checked:(BOOL)checked
{
	if (checked)
		[_pluginMenuChecks addObject:@(cmdID)];
	else
		[_pluginMenuChecks removeObject:@(cmdID)];
}

- (BOOL)isPluginCommandChecked:(NSInteger)cmdID
{
	return [_pluginMenuChecks containsObject:@(cmdID)];
}

- (void)notifyPlugins:(unsigned int)code idFrom:(uintptr_t)idFrom
{
	NppPluginsNotify(code, idFrom);
}

// ---------------------------------------------------------------------------
// Phase 86 — the two helpers the plugin message block needs
// ---------------------------------------------------------------------------

// Notepad_plus.cpp's fileRenameUntitledPluginAPI rejects the characters the
// Rename dialog rejects, and the set is NppIO.cpp:64's
// `filenameReservedChars`, verbatim: L"<>:\"/\\|\?*\t". It is a contract with
// the plugin, not a statement about this filesystem — a name the Windows
// program refuses has to be refused here too, or the same plugin behaves
// differently on the two.
static const std::wstring kFilenameReservedChars = L"<>:\"/\\|\?*\t";

// Notepad_plus::fileRenameUntitledPluginAPI (NppIO.cpp:2270-2343), reached only
// by NPPM_SETUNTITLEDLINE below. "We are just going to rename the tab nothing
// else" is the reference's own comment, and it is why the function is short: no
// file is touched, no buffer is re-keyed, the recent-file list is not told.
//
// The snapshot-mode tail renames the backup file with the tab, because a
// snapshot-mode backup is named after the tab and would otherwise be orphaned
// under the old name. Windows does ReplaceFile() when the destination exists
// and MoveFileEx(MOVEFILE_REPLACE_EXISTING) otherwise; NSFileManager's pair is
// remove-then-move, which is the same two outcomes on a case-sensitive volume
// and the same single move in the ordinary case.
//
// Neither program refreshes the tab's own text here — the label follows on the
// next tab refresh, which is what the reference's silent return means.
static bool nppRenameUntitledTab(NppViewManager *vm, BufferID id,
                                 const wchar_t *tabNewName)
{
	if (tabNewName == nullptr) return false;

	BufferID bufferID = id;
	if (id == BUFFER_INVALID)
		bufferID = [vm.editView getCurrentBufferID];

	const int bufferIndex = MainFileManager.getBufferIndexByID(bufferID);
	if (bufferIndex == -1) return false;

	Buffer *buf = MainFileManager.getBufferByIndex(static_cast<size_t>(bufferIndex));
	if (buf == nullptr || !buf->isUntitled()) return false;

	std::wstring tabNewNameStr(tabNewName);
	trim(tabNewNameStr);	// "No leading and trailing space allowed"

	if (tabNewNameStr.empty()) return false;
	if (tabNewNameStr.length() > static_cast<size_t>(langNameLenMax - 1)) return false;
	if (tabNewNameStr.find_first_of(kFilenameReservedChars) != std::wstring::npos)
		return false;

	// _pDocTab then _pNonDocTab — the current view first, then the other.
	BufferID sameNamedBufferId =
		[vm docTabForView:[vm currentView]]->findBufferByName(tabNewNameStr.c_str());
	if (sameNamedBufferId == BUFFER_INVALID)
	{
		sameNamedBufferId =
			[vm docTabForView:[vm otherFromView:[vm currentView]]]
				->findBufferByName(tabNewNameStr.c_str());
	}
	if (sameNamedBufferId != BUFFER_INVALID) return false;

	NppPluginsNotify(NPPN_FILEBEFORERENAME, reinterpret_cast<uintptr_t>(bufferID));

	const std::wstring oldName = buf->getFullPathName();
	buf->setFileName(tabNewNameStr.c_str());

	NppPluginsNotify(NPPN_FILERENAMED, reinterpret_cast<uintptr_t>(bufferID));

	buf->setUntitledTabRenamedStatus(true);

	if (nppAppDefaults().isSnapshotMode())
	{
		const std::wstring oldBackUpFileName = buf->getBackupFileName();
		if (oldBackUpFileName.empty()) return true;

		std::wstring newBackUpFileName = oldBackUpFileName;
		newBackUpFileName.replace(newBackUpFileName.rfind(oldName), oldName.length(),
		                          tabNewNameStr);

		NSFileManager *fm = [NSFileManager defaultManager];
		NSString *dst = NppNSStringFromW(newBackUpFileName);
		if (nppDoesFileExist(newBackUpFileName.c_str()))
			[fm removeItemAtPath:dst error:nil];	// ReplaceFile's overwrite
		[fm moveItemAtPath:NppNSStringFromW(oldBackUpFileName) toPath:dst error:nil];

		buf->setBackupFileName(newBackUpFileName);
	}

	return true;
}

// Notepad_plus::process's plugin half (NppBigSwitch.cpp:532-4380). The
// reference's structure is a giant switch whose cases answer with `return`, and
// a tail every other message falls through to:
//
//	_pluginsManager.relayNppMessages(message, wParam, lParam);
//	return result;                       // result stays FALSE
//
// So a message Notepad_plus answers itself is never relayed, while an unhandled
// one — including anything a plugin invents, and the WM_COMMAND of the
// NPPM_ALLOCATECMDID range — reaches every plugin's messageProc and answers 0,
// DefWindowProc's answer. The same shape is reproduced here: every case below
// returns, and the tail is the relay. One case does both, because the reference
// does: NPPM_RELOADFILE sets `result` and `break`s instead of returning, so it
// is relayed to every plugin AND answers the reload's own outcome.
- (intptr_t)pluginMessage:(unsigned int)message handle:(void *)handle
				   wParam:(uintptr_t)wParam lParam:(intptr_t)lParam
{
	(void)handle;	// the reference's runProc only ever serves its own window

	NppViewManager *const vm = _viewManager;
	NppEditorView *const ev = vm.editView;		// _pEditView
	NppPluginsManager *const pm = _pluginsManager;

	switch (message)
	{
		// ---- the buffer family (NppBigSwitch.cpp:588-700, 2558) --------------
		case NPPM_GETBUFFERLANGTYPE:
		{
			if (!wParam)
				return -1;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return -1;

			return MainFileManager.getBufferByID(id)->getLangType();
		}

		case NPPM_SETBUFFERLANGTYPE:
		{
			// The reference's own range test: no user-defined language and no
			// external lexer through this message (lParam == L_USER or
			// L_EXTERNAL answers FALSE — a plugin cannot pick a language the
			// user defined, which is the reference's rule, kept).
			if (!wParam || lParam < L_TEXT || lParam >= L_EXTERNAL || lParam == L_USER)
				return FALSE;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return FALSE;

			MainFileManager.getBufferByID(id)->setLangType(static_cast<LangType>(lParam));
			return TRUE;
		}

		case NPPM_GETBUFFERENCODING:
		{
			if (!wParam)
				return -1;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return -1;

			return MainFileManager.getBufferByID(id)->getUnicodeMode();
		}

		case NPPM_SETBUFFERENCODING:
		{
			if (!wParam)
				return FALSE;
			if (lParam < uni8Bit || lParam >= uniEnd)
				return FALSE;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return FALSE;

			Buffer *b = MainFileManager.getBufferByID(id);
			// "do not allow to change the encoding if the file has any content"
			// (the reference's comment, :641) — only a fresh unnamed, unmodified
			// buffer can be re-encoded.
			if (b->getStatus() != DOC_UNNAMED || b->isDirty())
				return FALSE;

			b->setUnicodeMode(static_cast<UniMode>(lParam));
			return TRUE;
		}

		case NPPM_GETBUFFERFORMAT:
		{
			if (!wParam)
				return -1;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return -1;

			return static_cast<LRESULT>(MainFileManager.getBufferByID(id)->getEolFormat());
		}

		case NPPM_SETBUFFERFORMAT:
		{
			if (!wParam)
				return FALSE;

			// convertIntToFormatType(lParam, EolType::unknown) (Parameters.cpp:
			// 9341-9365) — only the three real formats are accepted; everything
			// else is EolType::unknown, which the reference asserts on and
			// answers FALSE. The reference's assert is a debug build's only, so
			// the FALSE is the whole behaviour here.
			const EolType newFormat = lParam == static_cast<LPARAM>(EolType::windows) ? EolType::windows
			                      : lParam == static_cast<LPARAM>(EolType::macos)   ? EolType::macos
			                      : lParam == static_cast<LPARAM>(EolType::unix)    ? EolType::unix
			                      : EolType::unknown;
			if (newFormat == EolType::unknown)
				return FALSE;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return FALSE;

			MainFileManager.getBufferByID(id)->setEolFormat(newFormat);
			return TRUE;
		}

		case NPPM_GETBUFFERIDFROMPOS:
		{
			// NppBigSwitch.cpp:680-694 — the view is chosen by lParam, and an
			// out-of-range tab (or an unknown view) is BUFFER_INVALID, never a
			// crash. The ids are returned through the integer, which is what the
			// reference's reinterpret_cast does.
			NppDocTabModel *docTab = nullptr;
			if (lParam == MAIN_VIEW)
				docTab = [vm docTabForView:MAIN_VIEW];
			else if (lParam == SUB_VIEW)
				docTab = [vm docTabForView:SUB_VIEW];
			else
				return reinterpret_cast<LRESULT>(BUFFER_INVALID);

			if (static_cast<size_t>(wParam) < docTab->nbItem())
				return reinterpret_cast<LRESULT>(docTab->getBufferByIndex(wParam));

			return reinterpret_cast<LRESULT>(BUFFER_INVALID);
		}

		case NPPM_GETCURRENTBUFFERID:
			return reinterpret_cast<LRESULT>([ev getCurrentBufferID]);

		case NPPM_GETFULLPATHFROMBUFFERID:
		{
			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return FALSE;

			wchar_t *dst = reinterpret_cast<wchar_t *>(lParam);
			if (dst == nullptr)
				return FALSE;	// the reference would fault; see the helper

			return MainFileManager.getFileNameFromBuffer(id, dst);
		}

		// NppBigSwitch.cpp:807-812 — a plugin's way to turn the updater off
		// for the rest of the session (Phase 71). The internal sibling
		// NPPM_INTERNAL_DISABLEAUTOUPDATE (:3722-3728, the reference's
		// internal-message family) has no sender in the reference and no
		// ported message (the port's internal family is Tier-2 direct calls,
		// NppNotepadPlusMsgs.h:16).
		case NPPM_DISABLEAUTOUPDATE:
		{
			NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
			nppGui._autoUpdateOpt._doAutoUpdate = NppGUI::autoupdate_disabled;
			return TRUE;
		}

		// ---- the open / save family (NppBigSwitch.cpp:579, 733-765) ----------
		case NPPM_DOOPEN:
		{
			// doOpen(lParam), then switchToFile when the open produced a buffer.
			// The reference `break`s on the failure path, which reaches the
			// relay tail; failing here answers 0 either way, so the visible
			// difference is only that a failed open is not relayed.
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			if (path == nullptr)
				return FALSE;

			BufferID id = [self doOpen:path];
			if (id != BUFFER_INVALID)
				return [vm switchToFile:id] ? TRUE : FALSE;
			return FALSE;
		}

		case NPPM_SWITCHTOFILE:
		{
			// NppBigSwitch.cpp:733-739 — a name lookup, then switchToFile.
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			if (path == nullptr)
				return FALSE;

			BufferID id = MainFileManager.getBufferFromName(path);
			if (id != BUFFER_INVALID)
				return [vm switchToFile:id] ? TRUE : FALSE;
			return FALSE;
		}

		case NPPM_SAVECURRENTFILE:
			// fileSave() — the current buffer, no "Save As" panel for a file
			// that already has a name (NppBigSwitch.cpp:741-744).
			return [self fileSave:nil] ? TRUE : FALSE;

		case NPPM_SAVEALLFILES:
			return [self fileSaveAll] ? TRUE : FALSE;

		// ---- the current-document answers (NppBigSwitch.cpp:1057-1250, 1862) -
		case NPPM_GETCURRENTDOCINDEX:
		{
			// A hidden view has no current index (-1), the reference's guard.
			const int whichOne = (lParam == SUB_VIEW) ? SUB_VIEW : MAIN_VIEW;
			if (![vm viewVisible:whichOne])
				return -1;
			return [vm docTabForView:whichOne]->getCurrentTabIndex();
		}

		case NPPM_GETCURRENTVIEW:
			return [vm currentView];	// _activeView

		case NPPM_GETCURRENTLINE:
			return [ev getCurrentLineNumber];

		case NPPM_GETCURRENTCOLUMN:
			return [ev getCurrentColumnNumber];

		case NPPM_GETCURRENTSCINTILLA:
		{
			// NppBigSwitch.cpp:1250-1263 — which of the two edit views has the
			// focus, out through lParam.
			int *id = reinterpret_cast<int *>(lParam);
			if (!id)
				return FALSE;

			*id = [vm currentView];	// MAIN_VIEW / SUB_VIEW, the reference's -1
									// "cannot happen" branch needs no twin here
			return TRUE;
		}

		case NPPM_GETCURRENTLANGTYPE:
		{
			if (!lParam)
				return FALSE;

			Buffer *curBuf = [ev getCurrentBuffer];
			*reinterpret_cast<LangType *>(lParam) = curBuf ? curBuf->getLangType() : L_TEXT;
			return TRUE;
		}

		case NPPM_SETCURRENTLANGTYPE:
		{
			Buffer *curBuf = [ev getCurrentBuffer];
			if (!curBuf)
				return FALSE;
			curBuf->setLangType(static_cast<LangType>(lParam));
			return TRUE;
		}

		case NPPM_GETNBOPENFILES:
		{
			// NppBigSwitch.cpp:1281-1290 — the two views' tab counts, summed or
			// per view; an unknown lParam answers 0.
			const size_t nbPrimary = [vm docTabForView:MAIN_VIEW]->nbItem();
			const size_t nbSecond = [vm docTabForView:SUB_VIEW]->nbItem();
			if (lParam == ALL_OPEN_FILES)
				return static_cast<LRESULT>(nbPrimary + nbSecond);
			if (lParam == PRIMARY_VIEW)
				return static_cast<LRESULT>(nbPrimary);
			if (lParam == SECOND_VIEW)
				return static_cast<LRESULT>(nbSecond);
			return 0;
		}

		case NPPM_GETFULLCURRENTPATH:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::FULL_CURRENT_PATH).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETCURRENTDIRECTORY:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::CURRENT_DIRECTORY).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETFILENAME:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::FILE_NAME).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETNAMEPART:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::NAME_PART).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETEXTPART:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::EXT_PART).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETNPPDIRECTORY:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::NPP_DIRECTORY).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETNPPFULLFILEPATH:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::NPP_FULL_FILE_PATH).c_str(),
			                             wParam, lParam, false);

		case NPPM_GETCURRENTWORD:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::CURRENT_WORD).c_str(),
			                             wParam, lParam, true);

		case NPPM_GETCURRENTLINESTR:
			return NppPluginAnswerString(NppPluginVarAnswer(ev, npp::CURRENT_LINESTR).c_str(),
			                             wParam, lParam, true);

		// ---- the language names (NppBigSwitch.cpp:3730-3744) -----------------
		case NPPM_GETLANGUAGENAME:
		case NPPM_GETLANGUAGEDESC:
		{
			// getLangDesc(wParam, true) and getLangDesc(wParam, false) — the
			// short and the long name, both with the L_USER " - <udl>" suffix the
			// reference builds from the CURRENT buffer's UDL name (:3031-3038),
			// whatever language was asked about. The answer is the string length;
			// the string goes to lParam when lParam is non-null, with no size
			// check at all (the reference's lstrcpy), which is why the port keeps
			// only the null guard.
			const std::wstring udl = [ev getCurrentBuffer] &&
			                         [ev getCurrentBuffer]->isUserDefineLangExt()
				? [ev getCurrentBuffer]->getUserDefineLangName() : std::wstring();
			const std::wstring answer = message == NPPM_GETLANGUAGENAME
				? nppGetLangName(static_cast<LangType>(wParam), udl)
				: nppGetLangDesc(static_cast<LangType>(wParam), udl);

			if (lParam)
				wcscpy(reinterpret_cast<wchar_t *>(lParam), answer.c_str());
			return static_cast<LRESULT>(answer.length());
		}

		// ---- the paths (NppBigSwitch.cpp:3324-3352) --------------------------
		case NPPM_GETPLUGINSCONFIGDIR:
		case NPPM_GETPLUGINHOMEPATH:
		{
			// The reference's two dirs, now the port's two dirs:
			//   * NPPM_GETPLUGINSCONFIGDIR answers getUserPluginConfDir()
			//     (NppBigSwitch.cpp:3326) — %APPDATA%\Notepad++\plugins\Config
			//     (Parameters.cpp:1350-1358), the per-user folder plugin settings
			//     live in and the folder the plugin index is read from. The port's
			//     is <userPath>/plugins/Config.
			//   * NPPM_GETPLUGINHOMEPATH answers getPluginRootDir() (:3343) — the
			//     scan root the packages live in. Windows: <install>\plugins;
			//     Tier-3: <userPath>/plugins, because a macOS app bundle is
			//     code-sealed (docs/PLATFORM_MAPPING.md, docs/PLUGIN_API.md §7.1).
			// The answer's shape is the reference's: lParam==0 asks for the length,
			// otherwise the string is copied only when it FITS (a strict length
			// check, then lstrcpy — the port's wcsncpy with the same bound), and the
			// copy answers TRUE "for the retro-compatibility" (the reference's
			// comment).
			const std::wstring &dir = message == NPPM_GETPLUGINSCONFIGDIR
				? nppAppDefaults()._pluginConfigDir : nppAppDefaults()._pluginRootDir;
			if (lParam != 0)
			{
				if (dir.length() >= static_cast<size_t>(wParam))
					return 0;
				wcsncpy(reinterpret_cast<wchar_t *>(lParam), dir.c_str(),
				        static_cast<size_t>(wParam) - 1);
				reinterpret_cast<wchar_t *>(lParam)[static_cast<size_t>(wParam) - 1] = L'\0';
				return TRUE;	// "for the retro-compatibility" (the reference's comment)
			}
			return static_cast<LRESULT>(dir.length());
		}

		// ---- the status bar (NppBigSwitch.cpp:1878-1897) ---------------------
		case NPPM_SETSTATUSBAR:
		{
			// The text goes into the part wParam names; only the six known parts
			// are accepted, anything else is FALSE. The port's NppStatusPart*
			// values are the same six numbers (NppStatusBarView.h), so wParam is
			// the part index. The bar is the AppDelegate's view, so the write
			// goes through the seam block (-statusBarTextHandler).
			const wchar_t *str2set = reinterpret_cast<const wchar_t *>(lParam);
			if (str2set == nullptr || str2set[0] == L'\0')
				return FALSE;

			switch (wParam)
			{
				case STATUSBAR_DOC_TYPE:
				case STATUSBAR_DOC_SIZE:
				case STATUSBAR_CUR_POS:
				case STATUSBAR_EOF_FORMAT:
				case STATUSBAR_UNICODE_TYPE:
				case STATUSBAR_TYPING_MODE:
					if (self.statusBarTextHandler)
						self.statusBarTextHandler(static_cast<NSInteger>(wParam), NppNSStringFromW(str2set));
					return TRUE;
				default:
					return FALSE;
			}
		}

		// ---- the menus (NppBigSwitch.cpp:1899-1907, 3301-3306, 1067) ---------
		case NPPM_GETMENUHANDLE:
		{
			// NppBigSwitch.cpp:1899-1907, branch for branch. The reference hands
			// out an HMENU; the port hands out the object that *is* that menu,
			// which is the same decision NppData::_nppHandle already makes — the
			// dispatcher is that handle, opaque to the plugin
			// (NppPluginMessages.h:42-47, docs/PLUGIN_API.md §7.3).
			//
			//   NPPPLUGINMENU  the Plugins popup: the object NppMenuPopupController
			//                    tracks when the user opens Plugins, and the port's
			//                    counterpart of GetSubMenu(hMenu, MENUINDEX_PLUGINS)
			//                    the reference hands back (PluginsManager.cpp:623).
			//   NPPMAINMENU    the menu bar: -nppMainMenuHandle, the counterpart of
			//                    ::GetMenu(hwnd) (Notepad_plus.cpp:278), whose thirteen
			//                    submenus are the thirteen live popups.
			//   anything else  the reference's NULL — the one branch whose answer is
			//                    the same number on both programs.
			//
			// What the answer is not is an HMENU. This platform has no
			// GetMenuItemCount to call on it and the port ships no Win32 menu
			// function, so a Windows plugin cannot link against the value and a
			// port-native plugin walks it with AppKit; -tag is the IDM_/IDM_ command
			// id on every row, which is what GetMenuItemID answers there. The one
			// half of the reference's contract this port does NOT match is recorded
			// in docs/PLUGIN_API.md §7.5: the reference builds its plugin rows once
			// per process, so an AppendMenu survives, while this port rebuilds the
			// popup from the model before every open
			// (-rebuildPluginsMenuRegion:), so rows a plugin inserts do not.
			if (wParam == NPPPLUGINMENU)
				return reinterpret_cast<LRESULT>([self menuForIndex:NppMenuIndexPlugins]);
			else if (wParam == NPPMAINMENU)
				return reinterpret_cast<LRESULT>([self nppMainMenuHandle]);
			else
				return static_cast<LRESULT>(NULL);
		}

		case NPPM_MENUCOMMAND:
		{
			// NppBigSwitch.cpp:1067-1071 — a command through the same funnel the
			// menu uses, so a plugin can drive every built-in command.
			[self command:static_cast<NSInteger>(lParam)];
			return TRUE;
		}

		case NPPM_SETMENUITEMCHECK:
		{
			// NppBigSwitch.cpp:3301-3306 — CheckMenuItem(_mainMenuHandle, …) plus
			// the toolbar's setCheck. A plugin command id goes to the plugin
			// check store, which -validateMenuItem: answers from and the rebuild
			// re-applies. A built-in id is dropped: the port's built-in rows
			// derive their state from the model (validateMenuItem: asks the
			// feature), and the reference's own write is re-derived on the next
			// enableCommand pass anyway, so the two agree at the next open. The
			// answer is the reference's unconditional TRUE either way.
			const NSInteger cmdID = static_cast<NSInteger>(wParam);
			if (cmdID >= ID_PLUGINS_CMD && cmdID < ID_PLUGINS_CMD_LIMIT)
				[self setPluginCommand:cmdID checked:lParam != 0];
			return TRUE;
		}

		// ---- the document actions (NppBigSwitch.cpp:1519, 3309, 3468) --------
		case NPPM_ACTIVATEDOC:
		{
			// NppBigSwitch.cpp:1519-1540 — an out-of-range view keeps the current
			// one, then the tab is activated in that view. (The shared
			// NPPM_TRIGGERTABBARCONTEXTMENU branch is the reference's internal
			// one — it synthesizes an NM_RCLICK; not a plugin surface.)
			const int whichView = (wParam != MAIN_VIEW && wParam != SUB_VIEW)
				? [vm currentView] : static_cast<int>(wParam);
			[vm switchEditViewTo:whichView];
			[vm activateDoc:static_cast<size_t>(lParam)];
			return TRUE;
		}

		case NPPM_MAKECURRENTBUFFERDIRTY:
		{
			Buffer *curBuf = [ev getCurrentBuffer];
			if (!curBuf)
				return FALSE;	// the reference has no buffer here either
			curBuf->setDirty(true);
			return TRUE;
		}

		case NPPM_GETBOOKMARKID:
			return MARK_BOOKMARK;	// :3468-3471

		// ---- the version (NppBigSwitch.cpp:1578-1640) ------------------------
		case NPPM_GETNPPVERSION:
		{
			// The reference's parse, verbatim: split VERSION_INTERNAL_VALUE at
			// the first '.', zero-pad the tail to three digits when wParam is
			// TRUE (its ADD_ZERO_PADDING), and pack the halves with MAKELONG —
			// so HIWORD is the major version and LOWORD the tail, 8.991 →
			// 0x000803DF.
			const wchar_t *verStr = kNppVersionValue.c_str();
			wchar_t mainVerStr[16] = { L'\0' };
			wchar_t auxVerStr[16] = { L'\0' };
			bool isDot = false;
			int j = 0;
			int k = 0;
			for (int i = 0; verStr[i]; ++i)
			{
				if (verStr[i] == L'.')
					isDot = true;
				else if (!isDot)
					mainVerStr[j++] = verStr[i];
				else
					auxVerStr[k++] = verStr[i];
			}
			mainVerStr[j] = L'\0';
			auxVerStr[k] = L'\0';

			if (wParam == TRUE)
			{
				const size_t nbDigit = wcslen(auxVerStr);
				if (nbDigit > 0 && nbDigit <= 3)
				{
					if (nbDigit == 2)
					{
						auxVerStr[2] = L'0';
						auxVerStr[3] = L'\0';
					}
					else if (nbDigit == 1)
					{
						auxVerStr[1] = L'0';
						auxVerStr[2] = L'0';
						auxVerStr[3] = L'\0';
					}
				}
			}

			int mainVer = 0;
			int auxVer = 0;
			if (mainVerStr[0])
				mainVer = _wtoi(mainVerStr);
			if (auxVerStr[0])
				auxVer = _wtoi(auxVerStr);

			return (static_cast<LRESULT>(auxVer) & 0xFFFF)
			     | ((static_cast<LRESULT>(mainVer) & 0xFFFF) << 16);	// MAKELONG
		}

		// ---- the plugin manager's own services (NppBigSwitch.cpp:1057, 3406,
		//      3410-3436, 3876) -------------------------------------------------
		case NPPM_GETSHORTCUTBYCMDID:
		{
			if (pm == nullptr)
				return FALSE;
			return pm->getShortcutByCmdID(static_cast<int>(wParam),
			                              reinterpret_cast<ShortcutKey *>(lParam)) ? TRUE : FALSE;
		}

		case NPPM_REMOVESHORTCUTBYCMDID:
		{
			if (pm == nullptr)
				return FALSE;
			return pm->removeShortcutByCmdID(static_cast<int>(wParam)) ? TRUE : FALSE;
		}

		case NPPM_MSGTOPLUGIN:
			// :3406-3409 — to the ONE plugin whose name is in the
			// MindParam's parentName, not a broadcast.
			return (pm != nullptr && pm->relayPluginMessages(message, wParam, lParam)) ? TRUE : FALSE;

		case NPPM_ALLOCATESUPPORTED_DEPRECATED:
			// The reference answers TRUE: allocation is always supported.
			return TRUE;

		case NPPM_ALLOCATECMDID:
		case NPPM_ALLOCATEMARKER:
		case NPPM_ALLOCATEINDICATOR:
		{
			if (!lParam || pm == nullptr)
				return FALSE;

			int *start = reinterpret_cast<int *>(lParam);
			if (message == NPPM_ALLOCATECMDID)
				return pm->allocateCmdID(static_cast<int>(wParam), start) ? TRUE : FALSE;
			if (message == NPPM_ALLOCATEMARKER)
				return pm->allocateMarker(static_cast<int>(wParam), start) ? TRUE : FALSE;
			return pm->allocateIndicator(static_cast<int>(wParam), start) ? TRUE : FALSE;
		}

		// ===================================================================
		// Phase 86 — the rest of the plugin message surface
		// (NppBigSwitch.cpp's remaining cases; docs/PLUGIN_API.md §7.8)
		// ===================================================================
		//
		// Every case below has its mechanism already in this tree, which is what
		// §7.8's four rows marked "portable" claimed in Phase 62 and what the
		// audit now counts rather than believes: 49 messages served before this
		// block, 96 after. What is deliberately NOT here is not an oversight
		// either — docs/PLUGIN_API.md §7.8 and `qa/phase83/audit.py messages`
		// name the rest message by message, with the reason each one waits.
		//
		// qa/phase86 is the proof, and it is not a dispatch test: a real plugin
		// bundle, loaded by the real loader, asks every one of these of a real
		// host and writes the answers to a file the harness compares row by row.
		// A case that returns the reference's failure value for the wrong reason
		// reads the same in a log and differently in that file.

		// ---- the four bars (NppBigSwitch.cpp:3473-3556) ----------------------
		//
		// The reference is not uniform about what these four answer, and the
		// port follows it element by element rather than tidying it:
		//
		//   HIDETABBAR   → the hidden-ness as it was   (its `oldVal` is TAB_HIDE)
		//   HIDEMENU     → the hidden-ness as it was   (`isHidden`, GetMenu == NULL)
		//   HIDETOOLBAR  → the VISIBLE state as it was (`currentStatus`, getIDVisible)
		//   HIDESTATUSBAR→ the VISIBLE state as it was (`oldVal`, _statusBarShow)
		//
		// A plugin that compares the two answers of a pair — hide, then ask —
		// therefore sees a different sign for two of the four, on both programs.
		// "Fixing" that here would make the port disagree with the Windows
		// program about the same call, which is the one thing a port of a
		// published ABI may not do.
		case NPPM_HIDETABBAR:
		{
			const BOOL hide = (lParam != 0);
			const BOOL oldVal = nppChromeIsHidden(NppChromeTabBar);
			if (hide != oldVal)
				nppChromeSetHidden(NppChromeTabBar, hide);
			return oldVal;
		}

		case NPPM_ISTABBARHIDDEN:
			// (nppGUI._tabStatus & TAB_HIDE) != 0 — the flag, not the view.
			return nppChromeIsHidden(NppChromeTabBar);

		case NPPM_HIDETOOLBAR:
		{
			const BOOL show = (lParam != TRUE);
			const BOOL currentStatus = !nppChromeIsHidden(NppChromeToolbar);
			if (show != currentStatus)
				nppChromeSetHidden(NppChromeToolbar, show ? NO : YES);
			return currentStatus;	// the visible state — see the note above
		}

		case NPPM_ISTOOLBARHIDDEN:
			// !getIDVisible(REBAR_BAR_TOOLBAR) — the live band.
			return nppChromeIsHidden(NppChromeToolbar);

		case NPPM_HIDEMENU:
		{
			const BOOL hide = (lParam == TRUE);
			const BOOL isHidden = nppChromeIsHidden(NppChromeMenu);
			if (hide != isHidden)
				nppChromeSetHidden(NppChromeMenu, hide);
			return isHidden;
		}

		case NPPM_ISMENUHIDDEN:
			// ::GetMenu(hwnd) == NULL — the live menu, not _menuBarShow.
			return nppChromeIsHidden(NppChromeMenu);

		case NPPM_HIDESTATUSBAR:
		{
			const BOOL show = (lParam != TRUE);
			const BOOL oldVal = !nppChromeIsHidden(NppChromeStatusBar);
			if (show != oldVal)
				nppChromeSetHidden(NppChromeStatusBar, show ? NO : YES);
			return oldVal;	// the visible state — see the note above
		}

		case NPPM_ISSTATUSBARHIDDEN:
			// !nppGUI._statusBarShow — the flag.
			return nppChromeIsHidden(NppChromeStatusBar);

		case NPPM_GETTOOLBARICONSETCHOICE:
			// _toolBar.getState() (:3296-3299) — which of the five icon sets the
			// toolbar is drawing (TB_SMALL, TB_LARGE, TB_SMALL2, TB_LARGE2,
			// TB_STANDARD), the number a plugin picks its own toolbar bitmap
			// from. Note it does NOT say whether the toolbar is visible: hiding
			// the band goes through the rebar's getIDVisible/setIDVisible and
			// never calls setState, so a hidden toolbar still answers with its
			// icon set on both programs. The port's same state is the ToolBar
			// chapter's value, which the Preferences dialog's apply writes and
			// applyToolbarIconSet: draws from (AppDelegate.mm).
			return static_cast<LRESULT>(nppAppDefaults()._tbIconInfo._tbIconSet);

		// ---- the Document List (NppBigSwitch.cpp:3880-3912) ------------------
		//
		// §7.8 excused these four with "the Document List panel is not ported
		// yet". It has been since Phase 46; the row was stale, and the panel is
		// the dispatcher's own `_docList`, so all four are ordinary here.
		case NPPM_SHOWDOCLIST:
		{
			if (lParam != 0)
			{
				if (_docList == nil || ![_docList isVisible])
					[self launchDocumentList];
			}
			else if (_docList != nil)
			{
				// _pDocumentListPanel->display(false) — the reference leaves the
				// panel created and hides it; the port's own View-menu handler
				// does the same two steps (display:NO + isClosed, above), and the
				// menu tick follows the panel, as it does there.
				[_docList display:NO];
				_docList.isClosed = YES;
				_docListMenuChecked = NO;
			}
			return TRUE;
		}

		case NPPM_ISDOCLISTSHOWN:
			if (_docList == nil)
				return FALSE;
			return [_docList isVisible] ? TRUE : FALSE;

		case NPPM_DOCLISTDISABLEPATHCOLUMN:
		case NPPM_DOCLISTDISABLEEXTCOLUMN:
		{
			// One handler for both, the columns chosen by `message` — and note
			// the write is `isOff == TRUE`, so ANY non-zero, non-one value means
			// "not off". That is the reference's, kept: lParam 2 enables.
			NppGUI &gui = NppParameters::getInstance().getNppGUI();
			const BOOL isOff = (static_cast<intptr_t>(lParam) == 1);
			if (message == NPPM_DOCLISTDISABLEEXTCOLUMN)
				gui._fileSwitcherWithoutExtColumn = (isOff != NO);
			else
				gui._fileSwitcherWithoutPathColumn = (isOff != NO);

			// "if (_pDocumentListPanel) _pDocumentListPanel->reload();" — a
			// panel that was never opened needs nothing, which is the
			// reference's `else // nothing to do`.
			if (_docList != nil)
				[_docList reload];
			return TRUE;
		}

		// ---- dark mode (NppBigSwitch.cpp:3771-3800) --------------------------
		case NPPM_ISDARKMODEENABLED:
			// NppDarkMode::isEnabled() — the engine's flag, which Phase 55 made
			// the port's truth (the reference's is what its own subclassing
			// engine resolved; this is the same resolved state).
			return NppDarkMode::isEnabled() ? TRUE : FALSE;

		case NPPM_GETDARKMODECOLORS:
		{
			// The size check is the ABI version check: a plugin passes the
			// sizeof it compiled against, and a mismatch answers FALSE rather
			// than writing a struct it half understands. NppDarkMode::Colors in
			// NppCore is the reference's twelve fields in order, so the number
			// matches a Windows plugin's too.
			if (static_cast<size_t>(wParam) != sizeof(NppDarkMode::Colors))
				return static_cast<LRESULT>(false);

			NppDarkMode::Colors *colors = reinterpret_cast<NppDarkMode::Colors *>(lParam);

			// A null struct answers FALSE, and this comment exists because the
			// fall-through reading is tempting: `if (currentColors != NULL)` has
			// no else, and the two cases under it are the editor's default colour
			// queries, so a reader who stops at that `if`'s closing brace
			// concludes the caller picks up a colour. It does not — the case ends
			// in `return static_cast<LRESULT>(false);`, after that brace
			// (`NppBigSwitch.cpp:3776-3801`), and that is what a plugin gets. The
			// first draft of this case took the fall-through reading and answered
			// the background colour; `qa/phase86` caught it only once its probe
			// row was read against the reference instead of off the port.
			if (colors == nullptr)
				return static_cast<LRESULT>(false);

			colors->background       = NppDarkMode::getBackgroundColor();
			colors->softerBackground = NppDarkMode::getCtrlBackgroundColor();
			colors->hotBackground    = NppDarkMode::getHotBackgroundColor();
			colors->pureBackground   = NppDarkMode::getDlgBackgroundColor();
			colors->errorBackground  = NppDarkMode::getErrorBackgroundColor();
			colors->text             = NppDarkMode::getTextColor();
			colors->darkerText       = NppDarkMode::getDarkerTextColor();
			colors->disabledText     = NppDarkMode::getDisabledTextColor();
			colors->linkText         = NppDarkMode::getLinkTextColor();
			colors->edge             = NppDarkMode::getEdgeColor();
			colors->hotEdge          = NppDarkMode::getHotEdgeColor();
			colors->disabledEdge     = NppDarkMode::getDisabledEdgeColor();
			return static_cast<LRESULT>(true);
		}

		// ---- the editor's own state (NppBigSwitch.cpp:3766, 3386-3405,
		//      2005-2031, 3828-3834, 3433-3461, 4141-4149) ---------------------
		case NPPM_ISAUTOINDENTON:
			// The reference returns NppGUI::_maintainIndent, which is an
			// AutoIndentMode enum, not a bool (Parameters.h:767): 0 none,
			// 1 advanced, 2 basic. A plugin testing `!= 0` reads "on".
			return static_cast<LRESULT>(NppParameters::getInstance().getNppGUI()._maintainIndent);

		case NPPM_GETLINENUMBERWIDTHMODE:
			return nppSharedSvp()._lineNumberMarginDynamicWidth
				? static_cast<LRESULT>(LINENUMWIDTH_DYNAMIC)
				: static_cast<LRESULT>(LINENUMWIDTH_CONSTANT);

		case NPPM_SETLINENUMBERWIDTHMODE:
		{
			if (lParam != LINENUMWIDTH_DYNAMIC && lParam != LINENUMWIDTH_CONSTANT)
				return FALSE;

			nppSharedSvp()._lineNumberMarginDynamicWidth = (lParam == LINENUMWIDTH_DYNAMIC);
			// The reference's re-apply is `SendMessage(hwnd,
			// NPPM_INTERNAL_LINENUMBER, 0, 0)` (:3394), and that handler
			// (NppBigSwitch.cpp:4174-4190) TOGGLES the margin: hasMarginShown →
			// hide, else show. It is the only sender that message has in the
			// whole reference, so the plugin-visible behaviour really is "set the
			// mode and flip the margin". Kept verbatim, bug included: a plugin
			// that calls this twice hides the user's line-number margin on both
			// programs, and a port that "fixed" it would disagree with the
			// Windows program on screen. qa/phase86 pins the flip.
			[self toggleMarginShown:NppMarginLineNumber];
			return TRUE;
		}

		case NPPM_SETSMOOTHFONT:
		{
			// The message does NOT write a preference — it drives the two views
			// and returns TRUE (Preferences ▸ "Smooth and anti-aliased font
			// state" is a different write, and applySmoothFont above is its
			// re-apply). So the plugin's choice is not persisted here either,
			// which is the reference's behaviour, not an omission.
			const uptr_t param = (lParam == 0) ? SC_EFF_QUALITY_DEFAULT
			                                   : SC_EFF_QUALITY_LCD_OPTIMIZED;
			[_viewManager.mainEditor execute:SCI_SETFONTQUALITY withW:param];
			[_viewManager.subEditor execute:SCI_SETFONTQUALITY withW:param];
			return TRUE;
		}

		case NPPM_SETEDITORBORDEREDGE:
			// `withBorderEdge = (lParam == 1)` — exactly 1, like the DocList
			// pair above: any other value means "no edge".
			[self setEditorBorderEdge:(lParam == 1) ? YES : NO];
			return TRUE;

		case NPPM_GETEDITORDEFAULTFOREGROUNDCOLOR:
		case NPPM_GETEDITORDEFAULTBACKGROUNDCOLOR:
			// The theme engine's current defaults (the Style Configurator's
			// "Default Style" fg/bg, resolved per theme by Phase 37/55) — the
			// same two members the reference reads at :3828-3834.
			return static_cast<LRESULT>(message == NPPM_GETEDITORDEFAULTFOREGROUNDCOLOR
				? NppParameters::getInstance().getCurrentDefaultFgColor()
				: NppParameters::getInstance().getCurrentDefaultBgColor());

		case NPPM_GETTABCOLORID:
		{
			// :3433-3461 — the view is chosen by wParam with the ACTIVE view as
			// the fallback, tabIndex -1 means "the current tab", and anything
			// out of range answers -1 ("no color (or unknown)"). The colour
			// itself is Buffer::getDocColorId, which the tab bar and the
			// Document List already paint from.
			const int view = static_cast<int>(wParam);
			int tabIndex = static_cast<int>(lParam);

			NppDocTabModel *dt = [vm docTabForView:[vm currentView]];
			if (view == MAIN_VIEW)
				dt = [vm docTabForView:MAIN_VIEW];
			else if (view == SUB_VIEW)
				dt = [vm docTabForView:SUB_VIEW];

			if (tabIndex == -1)
				tabIndex = dt->getCurrentTabIndex();

			if (tabIndex >= 0 && tabIndex < static_cast<int>(dt->nbItem()))
			{
				Buffer *b = MainFileManager.getBufferByID(dt->getBufferByIndex(tabIndex));
				if (b != nullptr)
					return static_cast<LRESULT>(b->getDocColorId());
			}
			return -1;
		}

		case NPPM_GETFILENAMEATCURSOR:
		{
			// :1150-1208, whose whole text half the port already owns as
			// -filenameAtCursor (Phase 31, from the same reference function).
			// What the reference adds around it is the buffer protocol: too
			// small is FALSE and writes nothing, big enough is lstrcpyn(str,
			// wParam) — at most wParam-1 characters plus the terminator.
			const NSString *name = [self filenameAtCursor];
			const std::wstring w = name != nil ? string2wstring(name.UTF8String) : std::wstring();
			if (w.length() >= static_cast<size_t>(wParam))
				return FALSE;

			wchar_t *dst = reinterpret_cast<wchar_t *>(lParam);
			if (dst != nullptr)
			{
				const size_t n = std::min(w.length(), static_cast<size_t>(wParam) - 1);
				wcsncpy(dst, w.c_str(), n);
				dst[n] = L'\0';
			}
			return TRUE;
		}

		case NPPM_ADDSCNMODIFIEDFLAGS:
		{
			// :4141-4149 — add to the ONE mask, then re-read the whole thing and
			// hand it to both views, so two plugins asking for different flags
			// both get theirs and neither can shrink the other's.
			nppAddScintillaModEventMask(static_cast<unsigned long>(lParam));
			const uptr_t mask = static_cast<uptr_t>(nppScintillaModEventMask());
			[_viewManager.mainEditor execute:SCI_SETMODEVENTMASK withW:mask];
			[_viewManager.subEditor execute:SCI_SETMODEVENTMASK withW:mask];
			return TRUE;
		}

		// ---- the two encoders (NppBigSwitch.cpp:1443-1512) -------------------
		//
		// §7.8 called these "the raw-SCI_* encoders … Scintilla needs no codec
		// here". They are not codecs: ENCODESCI rewrites the document as UTF-8
		// and DECODESCI rewrites it as the buffer's code page, and each answers
		// the encoding it ended at. That is a Tier delta rather than a no-op,
		// though, because the port's Scintilla is UTF-8 internally on every
		// buffer (docs/PLATFORM_MAPPING.md, "SCI_SETCODEPAGE"): the rewrite the
		// reference performs is the state this port is permanently in. So the
		// port keeps the two answers and the buffer's state change — ENCODESCI
		// sets the mode and dirties the document, DECODESCI changes nothing —
		// and skips the text rewrite and the SCI_EMPTYUNDOBUFFER that goes with
		// it. Dropping a user's undo history to rewrite identical bytes is the
		// reference's flaw, not its behaviour.
		case NPPM_DECODESCI:
		{
			NppEditorView *view = (wParam == MAIN_VIEW) ? _viewManager.mainEditor
			                      : (wParam == SUB_VIEW) ? _viewManager.subEditor : nullptr;
			if (view == nullptr)
				return -1;

			Buffer *buf = [view getCurrentBuffer];
			if (buf == nullptr)
				return -1;
			return static_cast<LRESULT>(buf->getUnicodeMode());
		}

		case NPPM_ENCODESCI:
		{
			NppEditorView *view = (wParam == MAIN_VIEW) ? _viewManager.mainEditor
			                      : (wParam == SUB_VIEW) ? _viewManager.subEditor : nullptr;
			if (view == nullptr)
				return -1;

			Buffer *buf = [view getCurrentBuffer];
			if (buf == nullptr)
				return -1;

			// The reference's answer is whatever its detector found, and the
			// detector is not trivial: a document of plain ASCII answers uni7Bit
			// (5), a document with any non-ASCII character answers
			// uniUTF8_NoBOM (4), a document holding an embedded NUL answers
			// uni8Bit (0) — "For detection, we'll say that NUL means not UTF8"
			// (Utf8_16.cpp:55). Answering uniUTF8 here would be the plausible
			// wrong number, so the port runs the reference's own converter over
			// the view's bytes (nppDetectTextEncoding, NppAppDefaults.h).
			//
			// What the port skips is the rewrite around it: the reference reads
			// the text, decodes it and writes it back with SCI_EMPTYUNDOBUFFER
			// (1497-1507). The port's Scintilla holds UTF-8 for every buffer
			// (docs/PLATFORM_MAPPING.md, SCI_SETCODEPAGE), so that rewrite would
			// write identical bytes and take the user's undo history down with
			// it. The answer, the buffer's new mode and the dirty flag — the
			// three things a plugin can observe — are all kept. A plugin that
			// calls this and then saves writes the file, as it does there.
			const intptr_t len = [view execute:SCI_GETTEXTLENGTH];
			std::vector<char> text(static_cast<size_t>(len) + 1, '\0');
			[view execute:SCI_GETTEXT withW:(uptr_t)(len + 1)
			          withL:(sptr_t)reinterpret_cast<intptr_t>(text.data())];

			const UniMode um = nppDetectTextEncoding(text.data(), static_cast<size_t>(len));
			buf->setUnicodeMode(um);
			buf->setDirty(true);
			return static_cast<LRESULT>(um);
		}

		// ---- the macro engine (NppBigSwitch.cpp:1640-1647) -------------------
		case NPPM_GETCURRENTMACROSTATUS:
			// The four-way test in the same order: recording, playing back,
			// then an empty _macro to split Idle from RecordingStopped. -macroStatus
			// is Phase 43's port of exactly that, and the enum value is the wire
			// format (NppMacro.h:55 = the reference's MacroStatus).
			return [self macroStatus];

		// ---- paths and the running program (NppBigSwitch.cpp:1649-1663,
		//      765-769, 4123-4138, 1855-1860, 3866-3874, 3355-3384) ------------
		case NPPM_GETCURRENTCMDLINE:
		{
			// The verbatim command line, which Phase 69 stores for exactly this
			// purpose (NppParameters._cmdLineString) and the handoff forwards.
			// The answer is the length; a buffer too small answers 0 and writes
			// nothing (the reference's `return 0`, not the length).
			const std::wstring &cmd = NppParameters::getInstance().getCmdLineString();
			if (lParam != 0)
			{
				if (cmd.length() >= static_cast<size_t>(wParam))
					return 0;
				wcscpy(reinterpret_cast<wchar_t *>(lParam), cmd.c_str());
			}
			return static_cast<LRESULT>(cmd.length());
		}

		case NPPM_GETCURRENTNATIVELANGENCODING:
			// 65001 — the reference's own constant for every language pack
			// (localization.h:115), because every localization xml is UTF-8.
			// Not a Tier delta: the number is the same on both programs.
			return NativeLangSpeaker::getLangEncoding();

		case NPPM_GETNATIVELANGFILENAME:
		{
			// The one string answer in the surface that is BYTES, not wide
			// characters — the reference's `char*`/`strcpy` signature, kept, so
			// a plugin's buffer sizing agrees with the Windows program's.
			if (_nativeLangSpeaker == nullptr)
				return 0;
			const std::string fn = _nativeLangSpeaker->getFileName();
			if (lParam != 0)
			{
				if (fn.length() >= static_cast<size_t>(wParam))
					return 0;
				strcpy(reinterpret_cast<char *>(lParam), fn.c_str());
			}
			return static_cast<LRESULT>(fn.length());
		}

		case NPPM_GETNBUSERLANG:
		{
			// The count, and the FIRST menu id of the user-defined block in
			// lParam when the plugin asks for it — a plugin builds its own
			// "run this UDL" commands from that base.
			if (lParam)
				*reinterpret_cast<int *>(lParam) = IDM_LANG_USER;
			return NppParameters::getInstance().getNbUserLang();
		}

		case NPPM_GETAPPDATAPLUGINSALLOWED:
		{
			// The reference answers TRUE when it is not in doLocal mode, i.e.
			// when plugins may be loaded from %LOCALAPPDATA%\Notepad++\plugins.
			// The port has no install-side plugin folder at all — a code-sealed
			// bundle cannot hold one — so its ONE plugin root IS the user-side
			// folder, which is the "allowed" branch permanently (see
			// bootstrapPlugins and docs/PLUGIN_API.md §7.1). TRUE is the right
			// answer, not a permissive default.
			return TRUE;
		}

		case NPPM_GETNPPSETTINGSDIRPATH:
		{
			// getUserPath() — the folder config.xml lives in, which is what
			// -settingsDir chose when it was given and ~/Library/Application
			// Support/Notepad++ otherwise. Same two-call shape as the command
			// line above: length, or 0 when the buffer cannot hold it.
			const std::wstring path = nppAppDefaults()._userPath;
			if (lParam != 0)
			{
				if (path.length() >= static_cast<size_t>(wParam))
					return 0;
				wcscpy(reinterpret_cast<wchar_t *>(lParam), path.c_str());
			}
			return static_cast<LRESULT>(path.length());
		}

		case NPPM_GETSETTINGSONCLOUDPATH:
		{
			// NppGUI::_cloudPath (Preferences ▸ Cloud, Phase 58) — empty when no
			// cloud folder is set, which is the reference's answer too, and the
			// reason "0" here means "no cloud path" rather than "buffer too
			// small": the length is returned either way when lParam is 0.
			const std::wstring path = NppParameters::getInstance().getNppGUI()._cloudPath;
			if (lParam != 0)
			{
				if (path.length() >= static_cast<size_t>(wParam))
					return 0;
				wcscpy(reinterpret_cast<wchar_t *>(lParam), path.c_str());
			}
			return static_cast<LRESULT>(path.length());
		}

		// ---- the two dialogs (NppBigSwitch.cpp:532-545, 1520-1540) -----------
		case NPPM_LAUNCHFINDINFILESDLG:
		{
			// The one message the reference itself says cannot be a WM_COMMAND
			// ("due to the number of parameters (2)"), and the same three steps
			// IDM_SEARCH_FINDINFILES runs above, then the two fields.
			// setFindInFilesDirFilter skips a null argument, which is the
			// reference's setFindReplaceFolderFilter rule.
			[_findDialog doDialog:FINDINFILES_DLG toShow:YES];
			[_findDialog setSearchTextWithSettings];
			[_findDialog setFindInFilesDirFilter:reinterpret_cast<const wchar_t *>(wParam)
			                             filters:reinterpret_cast<const wchar_t *>(lParam)];
			return TRUE;
		}

		case NPPM_TRIGGERTABBARCONTEXTMENU:
		{
			// NPPM_ACTIVATEDOC's body, then the tab popup: the reference
			// synthesizes an NM_RCLICK from the view's tab control and its own
			// WM_NOTIFY handler opens tabContextMenu.xml's menu
			// (focusWndProc → ContextMenu::create). The port's equivalent of
			// that whole path is the delegate's one line for a real right-click
			// — switch to the bar's view, track the dispatcher's tab menu.
			//
			// Tracking blocks, exactly as the Windows menu loop does while the
			// mouse is held on the popup: a plugin that calls this gets a modal
			// menu and no answer until it is dismissed, on both programs.
			const int whichView = (wParam != MAIN_VIEW && wParam != SUB_VIEW)
				? [vm currentView] : static_cast<int>(wParam);
			[vm switchEditViewTo:whichView];
			[vm activateDoc:static_cast<size_t>(lParam)];

			[NppMenuPopupController trackContextMenu:[self tabContextMenu]
			                            inWindow:_window];
			return TRUE;
		}

		// ---- document position (NppBigSwitch.cpp:2519-2554) ------------------
		case NPPM_GETPOSFROMBUFFERID:
		{
			// The packed answer: the view in the top two bits (MAIN_VIEW 0 or
			// SUB_VIEW 1, each `<< 30`) and the tab index in the rest, so
			// `view = ret >> 30` and `index = ret & 0x3FFFFFFF`. The search
			// order follows lParam's priority view, and a buffer open in both
			// views answers the priority one.
			const BufferID id = reinterpret_cast<BufferID>(wParam);
			const int first = (lParam == SUB_VIEW) ? SUB_VIEW : MAIN_VIEW;
			const int second = (first == SUB_VIEW) ? MAIN_VIEW : SUB_VIEW;

			for (const int which : { first, second })
			{
				const int i = [vm docTabForView:which]->getIndexByBuffer(id);
				if (i != -1)
				{
					long view = which;
					view <<= 30;
					return view | i;
				}
			}
			return -1;
		}

		// ---- save and reload (NppBigSwitch.cpp:701-765, 3463-3467) -----------
		case NPPM_RELOADBUFFERID:
		{
			if (!wParam)
				return FALSE;

			BufferID id = reinterpret_cast<BufferID>(wParam);
			if (MainFileManager.getBufferIndexByID(id) == -1)
				return FALSE;

			return [self doReload:id alert:(lParam != 0)] ? TRUE : FALSE;
		}

		case NPPM_RELOADFILE:
		{
			if (!lParam)
				return FALSE;

			// GetLongPathName for a path containing '~' (:721-724) is a Windows
			// 8.3-name repair with no macOS counterpart — POSIX paths are
			// already the long names, and '~' is an ordinary character here.
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			LRESULT result = FALSE;
			const BufferID id = MainFileManager.getBufferFromName(path);
			if (id != BUFFER_INVALID)
				result = [self doReload:id alert:(wParam != 0)] ? TRUE : FALSE;

			// The reference does not `return` here — it sets `result` and
			// `break`s, which drops to the end of process() where the message is
			// relayed to every plugin's messageProc before the answer is
			// returned. So this is the ONE published message that both answers
			// and relays: a plugin watching document activity sees a reload
			// another plugin asked for, and still gets the real result. The
			// port's tail always answers FALSE, so the relay is done here and
			// the answer returned directly.
			if (pm != nullptr)
				pm->relayNppMessages(message, wParam, lParam);
			return result;
		}

		case NPPM_SAVEFILE:
		{
			// Notepad_plus::fileSaveSpecific (NppIO.cpp:1886-1905) — the current
			// view's tab first, then the other, then FALSE. The name is matched
			// case-insensitively on the full path (DocTabView::findBufferByName).
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			if (path == nullptr)
				return FALSE;

			BufferID idToSave = [vm docTabForView:MAIN_VIEW]->findBufferByName(path);
			if (idToSave == BUFFER_INVALID)
				idToSave = [vm docTabForView:SUB_VIEW]->findBufferByName(path);

			if (idToSave == BUFFER_INVALID)
				return FALSE;

			[self fileSave:idToSave];
			[self checkDocStatus];
			return TRUE;
		}

		case NPPM_SAVECURRENTFILEAS:
		{
			// :746-756 — the CURRENT buffer, saved to the given name, as a copy
			// when wParam is TRUE. No dialog: doSave writes the name it is
			// given. A null filename is FALSE before anything else happens.
			const wchar_t *filename = reinterpret_cast<const wchar_t *>(lParam);
			if (filename == nullptr)
				return FALSE;

			const BufferID currentBufferID = [ev getCurrentBufferID];
			return [self doSave:currentBufferID filename:filename
			             isCopy:(wParam == TRUE)] ? TRUE : FALSE;
		}

		case NPPM_SETUNTITLEDNAME:
			// Notepad_plus::fileRenameUntitledPluginAPI (NppIO.cpp:2270-2343),
			// ported beside these cases as nppRenameUntitledTab: the tab's name
			// only, the two notifications included, and the snapshot-mode backup
			// file renamed with it.
			return nppRenameUntitledTab(vm, reinterpret_cast<BufferID>(wParam),
			                            reinterpret_cast<const wchar_t *>(lParam))
				? TRUE : FALSE;

		// ---- sessions (NppBigSwitch.cpp:1395-1441, 1909-1928) ----------------
		case NPPM_GETNBSESSIONFILES:
		{
			// :1395-1413 — wParam is an OUT BOOL the reference clears first and
			// sets only when the file parses; lParam names the file. An empty or
			// null path answers 0 with the flag left false, and a file that does
			// not parse does the same: the flag is how a plugin tells "no files"
			// from "not a session file".
			size_t nbSessionFiles = 0;
			const wchar_t *sessionFileName = reinterpret_cast<const wchar_t *>(lParam);
			BOOL *pbIsValidXML = reinterpret_cast<BOOL *>(wParam);
			if (pbIsValidXML)
				*pbIsValidXML = false;

			if (sessionFileName != nullptr && sessionFileName[0] != L'\0')
			{
				Session session2Load;
				if (NppParameters::getInstance().loadSession(session2Load, sessionFileName, true))
				{
					if (pbIsValidXML)
						*pbIsValidXML = true;
					nbSessionFiles = session2Load.nbMainFiles() + session2Load.nbSubFiles();
				}
			}
			return static_cast<LRESULT>(nbSessionFiles);
		}

		case NPPM_GETSESSIONFILES:
		{
			// :1415-1441 — the plugin passes an array of its OWN buffers
			// (wParam) and the file name (lParam); the main view's files come
			// first, then the sub view's, and the reference writes into each row
			// without checking that the row exists. That is the plugin's job —
			// it is expected to have called NPPM_GETNBSESSIONFILES first — and
			// the port does not add a bound the reference does not have.
			const wchar_t *sessionFileName = reinterpret_cast<const wchar_t *>(lParam);
			wchar_t **sessionFileArray = reinterpret_cast<wchar_t **>(wParam);

			if (sessionFileName == nullptr || sessionFileName[0] == L'\0')
				return FALSE;

			Session session2Load;
			if (!NppParameters::getInstance().loadSession(session2Load, sessionFileName, true))
				return FALSE;

			size_t i = 0;
			for (; i < session2Load.nbMainFiles(); )
			{
				const wchar_t *pFn = session2Load._mainViewFiles[i]._fileName.c_str();
				wcscpy(sessionFileArray[i++], pFn);
			}
			for (size_t j = 0, len = session2Load.nbSubFiles(); j < len; ++j)
			{
				const wchar_t *pFn = session2Load._subViewFiles[j]._fileName.c_str();
				wcscpy(sessionFileArray[i++], pFn);
			}
			return TRUE;
		}

		case NPPM_LOADSESSION:
			// :1909-1913 — fileLoadSession, and TRUE whatever it did: the
			// reference answers TRUE even for a file that will not parse (the
			// user gets the error box, the plugin gets TRUE). Kept.
		{
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			[self fileLoadSession:path != nullptr
				? NppNSStringFromW(std::wstring(path)) : nil];
			return TRUE;
		}

		case NPPM_SAVECURRENTSESSION:
			// :1915-1918 — fileSaveSession(0, NULL, path): the LIVE session,
			// written to the path, and the answer is the path itself as a
			// wchar_t* (the reference's `(LRESULT)fileSaveSession(...)` — a
			// pointer, not a bool, which is why the plugin-facing signature says
			// wchar_t*). NULL when the path was empty.
		{
			const wchar_t *path = reinterpret_cast<const wchar_t *>(lParam);
			if (path == nullptr || path[0] == L'\0')
				return 0;

			// The reference's case is one call: fileSaveSession(0, NULL, path)
			// (:1918), i.e. the explicit variant with no list and the default
			// includeFileBrowser — so the port drives its own home for that
			// function rather than repeating its body here. The default matters
			// twice over: no Folder-as-Workspace chapter is written, and the
			// session capture is the default-argument getCurrentOpenedFiles
			// (NppIO.cpp:2935), includeUntitledDoc FALSE — so a tab that has
			// never been saved is NOT written, and neither is a file some other
			// program deleted from under us. The rule there is "does the path
			// exist" (Notepad_plus.cpp:6616-6618), not "is it untitled". The two
			// internal captures in this class pass YES because the reference's
			// two internal captures do (NppBigSwitch.cpp:1000, :2965).
			NSString *written = [self fileSaveSessionToPath:NppNSStringFromW(std::wstring(path))
			                             includeFileBrowser:NO];

			// The answer is the wchar_t* the caller passed, not a copy and not a
			// bool: the reference's `(LRESULT)fileSaveSession(...)` hands back
			// the path pointer, which is why the documented plugin-facing
			// signature says wchar_t*. NULL when the write did not happen.
			return written != nil ? reinterpret_cast<LRESULT>(path) : 0;
		}

		case NPPM_SAVESESSION:
		{
			// :1920-1928 — the EXPLICIT list form: sessionInfo{nbFile, files,
			// sessionFilePathName} on lParam. fileSaveSession's list branch
			// (NppIO.cpp:2921-2965) keeps only the files that exist, puts them
			// all in the main view, and writes; the answer is the path or NULL.
			if (lParam == 0)
				return 0;

			sessionInfo *pSi = reinterpret_cast<sessionInfo *>(lParam);
			if (pSi->sessionFilePathName == nullptr || pSi->sessionFilePathName[0] == L'\0')
				return 0;

			Session currentSession;
			// The reference's `for (size_t i = 0; i < nbFile; ++i)` over an int
			// length: the conversion is its own, and a plugin that hands a
			// negative length overruns on both programs, so the port adds no
			// check the reference does not have.
			for (size_t i = 0, len = static_cast<size_t>(pSi->nbFile); i < len; ++i)
			{
				if (pSi->files != nullptr && pSi->files[i] != nullptr
				    && nppDoesFileExist(pSi->files[i]))
					currentSession._mainViewFiles.push_back(
						sessionFileInfo(std::wstring(pSi->files[i])));
			}
			NppParameters::getInstance().writeSession(currentSession,
			                                          pSi->sessionFilePathName);
			return reinterpret_cast<LRESULT>(pSi->sessionFilePathName);
		}

		// ---- the plugin-facing docking surface (NppBigSwitch.cpp:3221-3282) ----
		// Phase 88. The reference's six docking cases all name the panel either by
		// the handle the plugin made or by its name; here the handle is the NSView*
		// a plugin hands over as DockedWidgetData.hClient, and the container adopts
		// that view the way DockingCont.cpp:126-136 re-parents the window. The seam
		// and the alternative it was chosen over are recorded in
		// docs/PLATFORM_MAPPING.md row 33.
		case NPPM_DMMSHOW:
		case NPPM_DMMHIDE:
		{
			// :3221-3231 — showDockableDlg(hDlg, SW_SHOW | SW_HIDE). The reference
			// answers TRUE whether or not any container holds that handle: the
			// lookup loop (:715-726) simply finds nothing. Same here — the answer
			// reports that the message was handled, not that a panel moved.
			[_docking showDockableWidgetForHandle:reinterpret_cast<void *>(lParam)
			                              visible:(message == NPPM_DMMSHOW)];
			return TRUE;
		}

		case NPPM_DMMUPDATEDISPINFO:
		{
			// :3233-3238 — IsWindowVisible(hDlg) first, then updateContainerInfo.
			// The visibility test lives inside -updateContainerInfoForHandle:,
			// because deciding it needs the widget the handle names.
			[_docking updateContainerInfoForHandle:reinterpret_cast<void *>(lParam)];
			return TRUE;
		}

		case NPPM_DMMREGASDCKDLG:
		{
			// :3240-3249 — getIntegralDockingData(*pData, iCont, isVisible) then
			// createDockableDlg(*pData, iCont, isVisible), which is exactly what
			// -registerDockablePanel: does for this program's own panels
			// (NppDockingManager.mm:319-346). The record arrives as the plugin's
			// own DockedWidgetData; the manager's adapter turns it into the panel the
			// framework docks and keeps the plugin's strings as the pointers it was
			// given — the reference's `*pTbData = data` (DockingCont.cpp:121-123)
			// does the same, which is why a later edit of pszAddInfo plus
			// NPPM_DMMUPDATEDISPINFO repaints on both programs.
			DockedWidgetData *pData = reinterpret_cast<DockedWidgetData *>(lParam);
			if (pData == nullptr)
				return TRUE;   // :3242 dereferences it; a port may not follow NULL

			// hClient NULL is not a crash on Windows — SetParent(NULL, …) and
			// GetWindowRect(NULL, …) just fail, and the container ends up with a
			// record that has no client to position. There is nothing to adopt
			// here, so the panel is not created; the answer stays TRUE, because the
			// reference's answer never depended on the panel appearing.
			if (pData->hClient == nullptr)
				return TRUE;

			[_docking registerPluginDockedWidgetData:*pData];
			return TRUE;
		}

		case NPPM_DMMVIEWOTHERTAB:
		{
			// :3251-3255 — showDockableDlg(pszName, SW_SHOW): the same
			// showDockedWidget the handle form reaches, found by name
			// (case-sensitive lstrcmp, last row wins — DockingCont.cpp:178-190).
			const wchar_t *name = reinterpret_cast<const wchar_t *>(lParam);
			if (name != nullptr && *name != L'\0')
				[_docking showDockablePanelNamed:NppNSStringFromW(std::wstring(name))
				                         visible:YES];
			return TRUE;
		}

		case NPPM_DMMGETPLUGINHWNDBYNAME:
		{
			// :3257-3282 — lParam is the module name and required (the reference's
			// first test answers NULL without it), wParam an optional panel name.
			// The answer is the handle: the NSView* that plugin registered, which is
			// the value the plugin can send back to NPPM_DMMSHOW & friends.
			const wchar_t *moduleName = reinterpret_cast<const wchar_t *>(lParam);
			if (moduleName == nullptr)
				return static_cast<LRESULT>(NULL);

			const wchar_t *windowName = reinterpret_cast<const wchar_t *>(wParam);
			void *h = [_docking clientHandleForPanelName:
				            (windowName != nullptr && *windowName != L'\0')
				            ? NppNSStringFromW(std::wstring(windowName)) : nil
				                            moduleName:NppNSStringFromW(std::wstring(moduleName))];
			return reinterpret_cast<LRESULT>(h);
		}

		default:
			break;
	}

	// The tail of Notepad_plus::process (NppBigSwitch.cpp:4599) — every message
	// that did not answer with `return` is relayed to every plugin's
	// messageProc, the sender included (the reference's loop does not skip it),
	// and the answer stays FALSE. This is the channel the NPPM_ALLOCATECMDID
	// range comes back on, and the reason a plugin can watch another plugin's
	// calls.
	if (pm != nullptr)
		pm->relayNppMessages(message, wParam, lParam);
	return FALSE;
}

@end

// ---------------------------------------------------------------------------
// NppCommandDispatcher (MenuSurface) — Phase 87: the bar as one walkable object
// ---------------------------------------------------------------------------

// Here rather than with the file's other includes for the same reason the code
// below is: the documents cite this file by line number, and an insert at the
// top would move every one of them.
#include <objc/runtime.h>	// objc_get/setAssociatedObject

// The key the bar hangs off the dispatcher by. A category cannot add an ivar, and
// the bar is per-dispatcher state: the suite builds throwaway dispatchers to read
// a menu without disturbing the window's (AppDelegate.mm's menu checks hand
// `disp` around), and one process-wide bar would hand such a dispatcher a menu
// whose submenus are the real dispatcher's popups.
static const void *kNppMainMenuHandleKey = &kNppMainMenuHandleKey;

@implementation NppCommandDispatcher (MenuSurface)

- (NSMenu *)nppMainMenuHandle
{
	// ::GetMenu(hwnd) (Notepad_plus.cpp:278) answers the bar the window carries,
	// and the reference then walks it with GetSubMenu(hMenu, MENUINDEX_*) at
	// Notepad_plus.cpp:552, :563, :577, :583 and :678 — Macro, Run, Help, Language
	// and File. The port's bar is a view, so this object is what plays that role
	// for anything that has to walk the menu structure: thirteen items in
	// MENUINDEX_* order, each carrying the live popup the bar itself would track.
	NSMenu *bar = objc_getAssociatedObject(self, kNppMainMenuHandleKey);
	if (bar == nil)
	{
		bar = [[NSMenu alloc] initWithTitle:@"Textoryx"];
		// The rows are structure, not commands. The popups' own items carry the
		// tags, the key equivalents and the validation; this bar only holds the
		// tree, so AppKit is not asked to decide whether a top-level title is
		// enabled (there is no action for it to validate here on either program).
		bar.autoenablesItems = NO;
		objc_setAssociatedObject(self, kNppMainMenuHandleKey, bar,
		                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}

	// The submenus are pointed at the live popups on every call, not once at
	// creation: -menuForIndex: drops the Language popup from its cache when the
	// language changes and builds a new object, so a bar wired once would keep
	// handing out a popup the user no longer sees. The reference has no such
	// moment — its Language popup is emptied and refilled in place, so its
	// GetSubMenu answer stays valid for the process — and re-pointing here is
	// what makes the same promise about this port's answer.
	for (NSUInteger i = NppMenuIndexFile; i <= NppMenuIndexHelp; ++i)
	{
		NSMenu *popup = [self menuForIndex:i];
		NSString *title = (popup != nil) ? [popup title] : @"";
		// The guard is not decoration: -[NSMenu itemAtIndex:] does not answer nil
		// for an index past the end, it raises NSInternalInconsistencyException
		// ("index < [_itemArray count]"). On the first pass the bar is empty, so
		// the question is asked before it can be answered.
		NSMenuItem *item = i < [bar numberOfItems] ? [bar itemAtIndex:i] : nil;
		if (item == nil)
			item = [bar addItemWithTitle:title action:NULL keyEquivalent:@""];
		else
			[item setTitle:title];
		if ([item submenu] != popup)
			[item setSubmenu:popup];
	}
	return bar;
}

@end
