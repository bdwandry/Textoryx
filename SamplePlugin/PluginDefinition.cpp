// PluginDefinition.cpp — STEP 3 and STEP 4 of the example plugin (Phase 66).
//
// The plugin's own logic: the command table, the five command bodies, the
// notification reaction and the settings file. Everything the plugin does to
// Notepad++ goes through the two helpers below, which are the whole of the
// port's calling convention:
//
//   nppData._sendMessage(nppData._nppHandle, NPPM_x, w, l)   — the host
//   nppData._sendMessage(viewHandle,         SCI_x,  w, l)   — a document
//
// which is the reference's ::SendMessage(nppData._nppHandle, ...) and
// ::SendMessage(_curScintilla, ...) with the trampoline in place of the window
// procedure (docs/PLUGIN_API.md §7.3). Nothing here links against the host, and
// nothing here includes a platform header — the one AppKit call in the plugin is
// showMessageDialog(), in NppSamplePlugin.mm.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "PluginDefinition.h"

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cwchar>
#include <string>

//
// The plugin data that Notepad++ needs
//
FuncItem funcItem[nbFunc];

//
// The data of Notepad++ that you can use in your plugin commands
//
NppData nppData;

// The host's two dirs come back as wchar_t, which is what the message contract
// says, and the file APIs take bytes. A Windows plugin gets this for free from
// the wide file APIs or from the reference's own helpers; a plugin that stays
// portable encodes, and UTF-8 is what the port's folders are named in. Declared
// in the header, because the .mm needs it for the same reason.
std::string nppSampleToUtf8(const std::wstring &w)
{
	std::string out;
	out.reserve(w.size() * 2);
	for (size_t i = 0; i < w.size(); ++i)
	{
		unsigned int cp = static_cast<unsigned short>(w[i]);
		if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < w.size())
		{
			const unsigned int low = static_cast<unsigned short>(w[i + 1]);
			if (low >= 0xDC00 && low <= 0xDFFF)
			{
				cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
				++i;
			}
		}

		if (cp < 0x80)
			out += static_cast<char>(cp);
		else if (cp < 0x800)
		{
			out += static_cast<char>(0xC0 | (cp >> 6));
			out += static_cast<char>(0x80 | (cp & 0x3F));
		}
		else if (cp < 0x10000)
		{
			out += static_cast<char>(0xE0 | (cp >> 12));
			out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
			out += static_cast<char>(0x80 | (cp & 0x3F));
		}
		else
		{
			out += static_cast<char>(0xF0 | (cp >> 18));
			out += static_cast<char>(0x80 | ((cp >> 12) & 0x3F));
			out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
			out += static_cast<char>(0x80 | (cp & 0x3F));
		}
	}
	return out;
}

namespace {

// The symbol margin, the one Notepad++ reserves for markers (bookmark,
// hide-lines): ScintillaEditView::_SC_MARGE_SYMBOL, read at
// Notepad_plus.cpp:356-357, and NppMarginSymbol on the port (NppEditorView.h:215).
constexpr uintptr_t kSymbolMargin = 1;

// The settings file's name inside the per-user plugin config dir. On Windows a
// plugin builds this with a '\\' (Tier-2, docs/PLATFORM_MAPPING.md: the port's
// dirs are POSIX paths, and NPPM_GETPLUGINSCONFIGDIR answers with them).
constexpr const char *kSettingsFileName = "/NppSamplePlugin.ini";

// The plugin's own state, the part that survives a session — see loadSettings /
// saveSettings for the file it lives in.
//
// The three shortcuts are Ctrl+Alt+Shift + a letter, which is the modifier set
// Notepad++ leaves almost untouched on both platforms — a plugin that takes
// Ctrl+Alt+S steals Save As, and the plugin's row wins the collision because the
// accelerator table is rebuilt with the plugin rows last (shortcut.cpp:709-838).
// The port renders Windows Ctrl as ⌘ and Alt as ⌥, so these three read ⌘⌥⇧D,
// ⌘⌥⇧C and ⌘⌥⇧W in the menu.
ShortcutKey gDocInfoShortcut  = { true, true, true, 'D' };   // Ctrl+Alt+Shift+D
ShortcutKey gWatcherShortcut  = { true, true, true, 'C' };   // Ctrl+Alt+Shift+C
ShortcutKey gWriteCfgShortcut = { true, true, true, 'W' };   // Ctrl+Alt+Shift+W

bool gCaretWatcherOn = false;
int gWatcherMarker = -1;      // NPPM_ALLOCATEMARKER's answer, allocated once
int gRunCount = 0;            // how many times the settings file was written

// The two ways a plugin talks. The reference's plugins write
// ::SendMessage(handle, msg, w, l); the port's write the same three arguments to
// the trampoline setInfo handed over (NppData's fourth field, the one the port
// adds to PluginInterface.h:30-35). Checking the pointer costs nothing and is
// the habit the reference's own plugins have with their handles.
LRESULT toHost(UINT message, WPARAM wParam = 0, LPARAM lParam = 0)
{
	return nppData._sendMessage ? nppData._sendMessage(nppData._nppHandle, message, wParam, lParam) : 0;
}

LRESULT toView(HWND view, UINT message, WPARAM wParam = 0, LPARAM lParam = 0)
{
	return view && nppData._sendMessage
		? nppData._sendMessage(view, message, wParam, lParam) : 0;
}

// The view that has the focus, the reference's own three-step idiom: ask
// NPPM_GETCURRENTSCINTILLA which, then pick the handle it names. -1 means "no
// view" (NppBigSwitch.cpp:1250-1263), and every plugin that reads a document has
// to handle it: a plugin command can run while no view is showing.
HWND currentView()
{
	int which = -1;
	if (!toHost(NPPM_GETCURRENTSCINTILLA, 0, reinterpret_cast<LPARAM>(&which)))
		return nullptr;
	if (which == -1)
		return nullptr;
	return which == 0 ? nppData._scintillaMainHandle : nppData._scintillaSecondHandle;
}

// NPPM_GETPLUGINSCONFIGDIR's documented two-call shape (Notepad_plus_msgs.h:
// 362-370): the first call passes lParam == 0 and gets the length, the second
// allocates that length + 1 and gets the path. The dir is the per-user one —
// %APPDATA%\Notepad++\plugins\Config on Windows, <userPath>/plugins/Config here
// (Parameters.cpp:1350-1358, Tier-3 in docs/PLATFORM_MAPPING.md) — and the host
// creates it at boot, so a plugin writes into a folder that exists.
std::wstring hostDir(UINT message)
{
	const int len = static_cast<int>(toHost(message, 0, 0));
	if (len <= 0)
		return std::wstring();

	std::wstring dir(static_cast<size_t>(len) + 1, L'\0');
	if (!toHost(message, static_cast<WPARAM>(dir.size()),
	            reinterpret_cast<LPARAM>(&dir[0])))
		return std::wstring();

	dir.resize(wcslen(dir.c_str()));
	return dir;
}

std::wstring pluginConfigDir()
{
	return hostDir(NPPM_GETPLUGINSCONFIGDIR);
}

// The marker the caret watcher owns, allocated once from the plugin marker range
// (NPPM_ALLOCATEMARKER, PluginsManager.cpp:812-822). Allocating on first use
// rather than at load is deliberate: the plugin marker range is finite
// (MARKER_PLUGINS..MARKER_PLUGINS_LIMIT), so a plugin takes what it needs when a
// document actually exists to mark.
int watcherMarker()
{
	if (gWatcherMarker >= 0)
		return gWatcherMarker;

	int start = -1;
	if (toHost(NPPM_ALLOCATEMARKER, 1, reinterpret_cast<LPARAM>(&start)) && start >= 0)
		gWatcherMarker = start;
	return gWatcherMarker;
}

// Put the margin's own mask, plus or minus the plugin's marker bit. Reading the
// mask first is not decoration: SCI_SETMARGINMASKN replaces it, and the margin
// already carries Notepad++'s bookmark marker. A plugin that writes a bare
// 1 << marker there switches the bookmarks off, and the user finds out the way
// users find out.
void showMarkerInMargin(HWND view, int marker, bool show)
{
	const uintptr_t bit = static_cast<uintptr_t>(1) << static_cast<unsigned>(marker);
	const uintptr_t mask = static_cast<uintptr_t>(toView(view, SCI_GETMARGINMASKN, kSymbolMargin));
	const uintptr_t next = show ? (mask | bit) : (mask & ~bit);
	if (next != mask)
		toView(view, SCI_SETMARGINMASKN, kSymbolMargin, static_cast<LPARAM>(next));
}

// The readout itself: the caret position in the status bar, and the marker on
// the caret's line. Called on every SCN_UPDATEUI while the watcher is on, which
// is why it stays to a handful of messages and one sprintf.
void refreshCaretReadout()
{
	const HWND view = currentView();
	if (view == nullptr)
		return;

	int line = 0, column = 0;
	toHost(NPPM_GETCURRENTLINE, 0, reinterpret_cast<LPARAM>(&line));
	toHost(NPPM_GETCURRENTCOLUMN, 0, reinterpret_cast<LPARAM>(&column));

	const int marker = watcherMarker();
	if (marker >= 0)
	{
		toView(view, SCI_MARKERDELETEALL, static_cast<WPARAM>(marker), 0);
		showMarkerInMargin(view, marker, true);
		toView(view, SCI_MARKERDEFINE, static_cast<WPARAM>(marker),
		       static_cast<LPARAM>(SC_MARK_SHORTARROW));
		toView(view, SCI_MARKERADD, static_cast<WPARAM>(line), static_cast<LPARAM>(marker));
	}

	wchar_t text[128] = { L'\0' };
	swprintf(text, sizeof(text) / sizeof(*text),
	         L"NppSamplePlugin - Ln %d, Col %d", line + 1, column + 1);
	toHost(NPPM_SETSTATUSBAR, STATUSBAR_CUR_POS, reinterpret_cast<LPARAM>(text));
}

// Take the marker back: the line goes clean and the margin mask loses the bit,
// which is the part users would otherwise never get back.
void clearCaretReadout()
{
	const HWND view = currentView();
	if (view == nullptr || gWatcherMarker < 0)
		return;

	toView(view, SCI_MARKERDELETEALL, static_cast<WPARAM>(gWatcherMarker), 0);
	showMarkerInMargin(view, gWatcherMarker, false);
}

} // namespace

//
// Initialize your plugin data here
// It will be called while plugin loading
//
// The template's body is empty for the same reason this one nearly is: at this
// point the plugin has no handles yet (the bundle's initializer runs before the
// host calls setInfo), so anything that talks to Notepad++ belongs in setInfo's
// path instead — which is where loadSettings() is called from.
//
void pluginInit()
{
}

//
// Here you can do the clean up, save the parameters (if any) for the next session
//
void pluginCleanUp()
{
	saveSettings();
	commandMenuCleanUp();
}

//
// Initialization of your plugin commands
// You should fill your plugins commands here
//
void commandMenuInit()
{
	//--------------------------------------------//
	//-- STEP 3. CUSTOMIZE YOUR PLUGIN COMMANDS --//
	//--------------------------------------------//
	// with function :
	// setCommand(int index,                      // zero based number to indicate the order of command
	//            const wchar_t *commandName,     // the command name that you want to see in plugin menu
	//            PFUNCPLUGINCMD functionPointer, // the symbol of function (function pointer) associated with this command. The body should be defined below. See Step 4.
	//            ShortcutKey *shortcut,          // optional. Define a shortcut to trigger this command
	//            bool check0nInit                // optional. Make this menu item be checked visually
	//            );
	//
	// The first two rows are the template's, unchanged in name and behaviour.
	setCommand(kRowHello, L"Hello Textoryx", hello, nullptr, false);
	setCommand(kRowHelloDialog, L"Hello (with dialog)", helloDialog, nullptr, false);

	// A separator row. setCommand refuses a NULL _pFunc the way the template
	// does, so the row is written directly: the host turns a NULL _pFunc into
	// MF_BYPOSITION | MF_SEPARATOR (PluginsManager.cpp:597-601), and it is still
	// one of the nbFunc rows — it just never gets a command id.
	funcItem[kRowSeparator]._itemName[0] = L'\0';
	funcItem[kRowSeparator]._pFunc = nullptr;
	funcItem[kRowSeparator]._init2Check = false;
	funcItem[kRowSeparator]._pShKey = nullptr;

	// The three rows the port adds, one per half of the API beyond "run a menu
	// command": the document, the notifications, the config dir.
	setCommand(kRowDocumentInfo, L"&Document Info", documentInfo, &gDocInfoShortcut, false);

	// The checked-at-load case: the host reads _init2Check when it builds the
	// menu and checks the row (PluginsManager.cpp:621-622), so a plugin that
	// restores a toggle from its settings file shows it, instead of looking off
	// while behaving as if it were on.
	setCommand(kRowCaretWatcher, L"&Caret Watcher", toggleCaretWatcher, &gWatcherShortcut,
	           gCaretWatcherOn);
	setCommand(kRowWriteConfig, L"&Write Config File", writeConfigFile, &gWriteCfgShortcut, false);
}

//
// Here you can do the clean up (especially for the shortcut)
//
void commandMenuCleanUp()
{
	// The ShortcutKey objects are statics, so there is nothing to deallocate —
	// a plugin that news them (the template's other habit) must delete them here,
	// because the host keeps the pointers in its shortcut list until it exits.
}

//
// This function help you to initialize your plugin commands
//
bool setCommand(size_t index, const wchar_t *cmdName, PFUNCPLUGINCMD pFunc,
                ShortcutKey *sk, bool check0nInit)
{
	if (index >= static_cast<size_t>(nbFunc))
		return false;

	if (!pFunc)
		return false;

	wcsncpy(funcItem[index]._itemName, cmdName, menuItemSize - 1);
	funcItem[index]._itemName[menuItemSize - 1] = L'\0';
	funcItem[index]._pFunc = pFunc;
	funcItem[index]._init2Check = check0nInit;
	funcItem[index]._pShKey = sk;

	return true;
}

//----------------------------------------------//
//-- STEP 4. DEFINE YOUR ASSOCIATED FUNCTIONS --//
//----------------------------------------------//

// The template's hello(), verbatim in shape: a new document through the same
// funnel the File menu uses, the view that has the focus, then the text.
// SCI_SETTEXT still takes a char* — Scintilla's own API is byte-based, which is
// why the reference's comment says "Scintilla control has no Unicode mode".
void hello()
{
	toHost(NPPM_MENUCOMMAND, 0, IDM_FILE_NEW);

	const HWND view = currentView();
	if (view == nullptr)
		return;

	toView(view, SCI_SETTEXT, 0, reinterpret_cast<LPARAM>("Hello, Textoryx!"));
}

// The template's helloDlg(): MessageBox(NULL, TEXT("Hello, Notepad++!"),
// TEXT("Notepad++ plugin template"), MB_OK). The port's counterpart is an
// app-modal NSAlert (Tier-1, docs/PLATFORM_MAPPING.md) — same three strings, same
// one button, same "blocks until dismissed".
void helloDialog()
{
	showMessageDialog(L"Hello, Textoryx!", L"Textoryx Sample Plugin");
}

// Read the document and the host, and put the summary where the user sees it.
// Every message here is one the port answers (docs/PLUGIN_API.md §7.7).
void documentInfo()
{
	const HWND view = currentView();
	if (view == nullptr)
		return;

	// NPPM_GETNPPVERSION with wParam TRUE is the reference's ADD_ZERO_PADDING:
	// HIWORD is the major version, LOWORD the zero-padded tail (NppBigSwitch.cpp:
	// 1578-1640), so 8.991 answers 0x000803DF.
	const LRESULT packed = toHost(NPPM_GETNPPVERSION, TRUE);
	const int major = static_cast<int>((packed >> 16) & 0xFFFF);
	const int tail = static_cast<int>(packed & 0xFFFF);

	const LRESULT lines = toView(view, SCI_GETLINECOUNT);
	const LRESULT length = toView(view, SCI_GETTEXTLENGTH);

	int langType = 0;
	toHost(NPPM_GETCURRENTLANGTYPE, 0, reinterpret_cast<LPARAM>(&langType));
	wchar_t langName[80] = { L'\0' };
	toHost(NPPM_GETLANGUAGENAME, static_cast<WPARAM>(langType),
	       reinterpret_cast<LPARAM>(langName));
	if (langName[0] == L'\0')
		wcscpy(langName, L"unknown");

	wchar_t text[256] = { L'\0' };
	// Two Darwin habits a Windows plugin author gets for free nowhere else, both
	// of them silent (docs/PLATFORM_MAPPING.md, the wide-format-string rows):
	//   * %s in a wide format string takes a char* here, and %ls takes the
	//     wchar_t*. Windows' swprintf makes %s wide, so code ported as written
	//     prints the first character of every wide argument and stops there.
	//   * a wide format string containing a character the process's C locale
	//     cannot encode — an em dash is enough — makes swprintf fail outright and
	//     leaves the buffer empty. A plugin must not "fix" that with setlocale(),
	//     which is process-wide state the host owns, so the format strings stay
	//     ASCII. The settings file below is narrow UTF-8 and keeps its em dash.
	swprintf(text, sizeof(text) / sizeof(*text),
	         L"NppSamplePlugin - %ls, %ld lines, %ld chars, Textoryx %d.%d",
	         langName, static_cast<long>(lines), static_cast<long>(length), major, tail);

	// The status bar is shared: Notepad++'s own refreshers rewrite every part at
	// the next document change, on Windows exactly as here. A plugin's status-bar
	// text is a note, not a widget — which is why this row ends with a note.
	toHost(NPPM_SETSTATUSBAR, STATUSBAR_DOC_TYPE, reinterpret_cast<LPARAM>(text));
}

// The checkable row. The check itself is the host's: NPPM_SETMENUITEMCHECK sets
// or clears it from lParam (NppBigSwitch.cpp:3301-3306), and the row is drawn
// from that state the next time the menu opens.
void toggleCaretWatcher()
{
	gCaretWatcherOn = !gCaretWatcherOn;

	if (gCaretWatcherOn)
	{
		// The first on-switch allocates the marker; from then on the same number
		// is reused, because the host's allocator hands out each id once.
		if (watcherMarker() < 0)
		{
			gCaretWatcherOn = false;
			return;
		}
		refreshCaretReadout();
	}
	else
		clearCaretReadout();

	toHost(NPPM_SETMENUITEMCHECK, static_cast<WPARAM>(funcItem[kRowCaretWatcher]._cmdID),
	       gCaretWatcherOn ? 1 : 0);
}

// The config-dir idiom, which is the reason almost every real plugin has a
// settings file: NPPM_GETPLUGINSCONFIGDIR for a folder the host owns and creates,
// a file inside it that survives Notepad++'s upgrade and reinstall, and the
// plugin's own format.
void writeConfigFile()
{
	++gRunCount;
	saveSettings();

	const std::wstring dir = pluginConfigDir();
	wchar_t text[512] = { L'\0' };
	if (dir.empty())
		swprintf(text, sizeof(text) / sizeof(*text),
		         L"NppSamplePlugin - no plugin config dir to write to");
	else
		swprintf(text, sizeof(text) / sizeof(*text),
		         L"NppSamplePlugin - wrote NppSamplePlugin.ini (run %d) to %ls",
		         gRunCount, dir.c_str());
	toHost(NPPM_SETSTATUSBAR, STATUSBAR_DOC_TYPE, reinterpret_cast<LPARAM>(text));
}

//
// The notification reaction. beNotified is the whole reason a plugin can be more
// than a menu item: the host broadcasts every NPPN_* it has and every SCN_* the
// editor produces (NppBigSwitch.cpp:2468-2481), and a plugin picks the ones it
// lives on. Nothing is delivered after NPPN_SHUTDOWN (PluginsManager.cpp:
// 726-730).
//
void onNotification(const SCNotification *notification)
{
	if (notification == nullptr)
		return;

	switch (notification->nmhdr.code)
	{
		case NPPN_READY:
		{
			// The host is up and the session is loaded — the first moment a
			// plugin may talk to the views.
			wchar_t text[192] = { L'\0' };
			swprintf(text, sizeof(text) / sizeof(*text),
			         L"NppSamplePlugin %ls is loaded", NPP_SAMPLE_VERSION);
			toHost(NPPM_SETSTATUSBAR, STATUSBAR_DOC_TYPE, reinterpret_cast<LPARAM>(text));
			break;
		}

		case NPPN_BUFFERACTIVATED:
			if (gCaretWatcherOn)
				refreshCaretReadout();
			break;

		case SCN_UPDATEUI:
			// The editor's own notification: the caret, the selection or the
			// visible area moved. It arrives on the hot path, so the work below
			// stays small — which is the discipline every SCN_* reaction needs.
			if (gCaretWatcherOn)
				refreshCaretReadout();
			break;

		case NPPN_SHUTDOWN:
			// The last notification a plugin ever sees. The settings are saved
			// here and again from shutdown(), because the host's unload path and
			// its shutdown notification are not guaranteed to run in one order.
			// The row's check goes with the feature: the host keeps the menu alive
			// until every plugin is unloaded, so a check it still draws for a
			// feature that has just stopped is a lie on screen. (The message is
			// host-bound, not plugin-bound, so the NPPN_SHUTDOWN latch does not
			// affect it — PluginsManager.cpp:726-730 latches the notifications.)
			gCaretWatcherOn = false;
			clearCaretReadout();
			toHost(NPPM_SETMENUITEMCHECK, static_cast<WPARAM>(funcItem[kRowCaretWatcher]._cmdID), 0);
			saveSettings();
			break;

		default:
			break;
	}
}

//
// The receiving half of NPPM_MSGTOPLUGIN. The host found this plugin by its
// module name and hands the payload through untouched, so `info` is whatever the
// two plugins agreed (here: a wchar_t[64] for the version).
//
// Note what the answer means: the host's answer to the *sender* is about
// delivery, not about this function (NppBigSwitch.cpp:3405-3408 relays and
// reports whether a plugin with that module name was found). A plugin that wants
// to report failure has to do it inside the payload.
//
LRESULT onMessageFromPlugin(const CommunicationInfo *info)
{
	if (info == nullptr || info->internalMsg != kSampleMessageGetVersion || info->info == nullptr)
		return FALSE;

	wchar_t *out = reinterpret_cast<wchar_t *>(info->info);
	wcscpy(out, NPP_SAMPLE_VERSION);

	// Tell the user another plugin asked, with the caller's module name — the
	// reason CommunicationInfo carries srcModuleName at all.
	if (info->srcModuleName != nullptr && info->srcModuleName[0] != L'\0')
	{
		wchar_t text[256] = { L'\0' };
		swprintf(text, sizeof(text) / sizeof(*text),
		         L"NppSamplePlugin answered %ls", info->srcModuleName);
		toHost(NPPM_SETSTATUSBAR, STATUSBAR_DOC_TYPE, reinterpret_cast<LPARAM>(text));
	}
	return TRUE;
}

//
// The settings file. Format is the plugin's own business: two keys, plain ASCII,
// one per line — which is what most plugins in the config dir use, and what makes
// them diffable and fixable by hand. The two comment lines are the host's own
// answers to the two dir messages, which makes the file a record of where the
// plugin was told it lives.
//
void loadSettings()
{
	const std::wstring dir = pluginConfigDir();
	if (dir.empty())
		return;

	const std::string path = nppSampleToUtf8(dir) + kSettingsFileName;
	FILE *f = fopen(path.c_str(), "r");
	if (f == nullptr)
		return;

	char line[1024];
	while (fgets(line, sizeof(line), f) != nullptr)
	{
		int value = -1;
		if (sscanf(line, "runs=%d", &value) == 1 && value >= 0)
			gRunCount = value;
		else if (sscanf(line, "watcher=%d", &value) == 1)
			gCaretWatcherOn = value != 0;
	}
	fclose(f);
}

void saveSettings()
{
	const std::wstring dir = pluginConfigDir();
	if (dir.empty())
		return;

	const std::string path = nppSampleToUtf8(dir) + kSettingsFileName;
	FILE *f = fopen(path.c_str(), "w");
	if (f == nullptr)
		return;

	const std::wstring home = hostDir(NPPM_GETPLUGINHOMEPATH);

	fprintf(f, "# NppSamplePlugin — Textoryx's example plugin (a port of Notepad++'s template).\n");
	fprintf(f, "# Written by the plugin into the folder NPPM_GETPLUGINSCONFIGDIR names.\n");
	fprintf(f, "# config dir : %s\n", nppSampleToUtf8(dir).c_str());
	fprintf(f, "# plugin home: %s\n", home.empty() ? "(unknown)" : nppSampleToUtf8(home).c_str());
	fprintf(f, "runs=%d\n", gRunCount);
	fprintf(f, "watcher=%d\n", gCaretWatcherOn ? 1 : 0);
	fclose(f);
}
