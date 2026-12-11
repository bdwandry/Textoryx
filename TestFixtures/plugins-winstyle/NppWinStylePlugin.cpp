// NppWinStylePlugin.cpp — STEP 3 + STEP 4 + the six exports of the Phase-67
// migration fixture (NppWinStylePlugin.h carries the migration steps' numbering).
//
// Everything below is what a Windows plugin's own file looks like — the same
// idioms the upstream template uses, the same `::SendMessage(nppData._nppHandle,
// …)` calls, the same `TCHAR` buffers. The only things that changed on the way
// over are the ones the guide lists, and each is marked STEP A…G. The suite's
// Phase-67 block loads the bundle this builds and asserts the guide's claims.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppWinStylePlugin.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

// ---------------------------------------------------------------------------
// STEP B — the ::SendMessage seam (docs/PLUGIN_MIGRATION.md §4)
// ---------------------------------------------------------------------------
// Windows: the host is a window, so a plugin calls the OS function.
// macOS:   the host handed over a function pointer in NppData::_sendMessage, and
// there is no window procedure to message.
//
// A function (not a macro) is what lets `::SendMessage(...)` — the way the
// template spells every call — keep compiling: the `::` looks the name up in the
// global namespace, which is where this is. Three lines, and every existing call
// site in a Windows plugin is then correct, including the ones that address the
// *view* handles instead of the host's.
inline LRESULT SendMessage(HWND h, UINT m, WPARAM w, LPARAM l)
{
	return nppData._sendMessage != nullptr ? nppData._sendMessage(h, m, w, l) : (LRESULT)0;
}

// ---------------------------------------------------------------------------
// The plugin's state
// ---------------------------------------------------------------------------
NppData nppData;
FuncItem funcItem[nbFunc];

int gReadyCount = 0;
int gActivateCount = 0;
int gMsgToPluginCount = 0;
int gRelayCount = 0;
int gCommandCount = 0;
int gRunCount = 0;

// STEP 9 in the guide: Windows' Ctrl+Alt+Shift + a letter that is free on both
// platforms. `_isCtrl` is what becomes ⌘ here, so the two rows read ⌥⇧⌘K and
// ⌥⇧⌘Q — the same three modifiers, the same finger positions.
static ShortcutKey gKeyPing  = { true, true, true, 'K' };
static ShortcutKey gKeyWrite = { true, true, true, 'Q' };

static const char kSettingsFileName[] = "/NppWinStylePlugin.ini";

// ---------------------------------------------------------------------------
// STEP E — the paths (§5.3): the two-call NPPM_GETPLUGINSCONFIGDIR, `/`
// separators, and a wchar_t -> UTF-8 conversion for the C library's calls.
// ---------------------------------------------------------------------------
// The reference's own contract: the first call with str == NULL answers the
// number of wchar_t needed, the second copies into a buffer of that size + 1.
static std::wstring hostDir(UINT message)
{
	const int len = (int)::SendMessage(nppData._nppHandle, message, 0, 0);
	if (len <= 0)
		return std::wstring();

	wchar_t *buf = new wchar_t[static_cast<size_t>(len) + 1];
	buf[0] = L'\0';
	const BOOL ok = ::SendMessage(nppData._nppHandle, message,
	                              static_cast<WPARAM>(len) + 1,
	                              reinterpret_cast<LPARAM>(buf));
	std::wstring out = ok ? buf : std::wstring();
	delete[] buf;
	return out;
}

// wchar_t -> UTF-8. `wcstombs` is the C-library answer, and like `swprintf` it
// works in the C locale: it answers (size_t)-1 for text it cannot encode, so the
// value is checked rather than trusted — the family of trap §8 documents.
static std::string toUtf8(const std::wstring &w)
{
	const size_t needed = wcstombs(nullptr, w.c_str(), 0);
	if (needed == static_cast<size_t>(-1))
		return std::string();

	std::string out(needed + 1, '\0');
	if (wcstombs(&out[0], w.c_str(), needed + 1) == static_cast<size_t>(-1))
		return std::string();
	out.resize(needed);
	return out;
}

std::string settingsPath()
{
	const std::wstring dir = hostDir(NPPM_GETPLUGINSCONFIGDIR);
	if (dir.empty())
		return std::string();
	return toUtf8(dir) + kSettingsFileName;
}

void loadSettings()
{
	const std::string path = settingsPath();
	if (path.empty())
		return;

	FILE *f = fopen(path.c_str(), "r");
	if (f == nullptr)
		return;

	char line[512];
	while (fgets(line, sizeof(line), f) != nullptr)
	{
		int value = -1;
		if (sscanf(line, "runs=%d", &value) == 1 && value >= 0)
			gRunCount = value;
	}
	fclose(f);
}

void saveSettings()
{
	const std::wstring dir = hostDir(NPPM_GETPLUGINSCONFIGDIR);
	if (dir.empty())
		return;

	const std::string path = toUtf8(dir) + kSettingsFileName;
	FILE *f = fopen(path.c_str(), "w");
	if (f == nullptr)
		return;

	// The two folders the host named, written out so a test can pin both
	// messages without a debugger (the sample plugin does the same thing).
	const std::wstring home = hostDir(NPPM_GETPLUGINHOMEPATH);
	fprintf(f, "# NppWinStylePlugin - the migrated Windows-style fixture.\n");
	fprintf(f, "# config dir : %s\n", toUtf8(dir).c_str());
	fprintf(f, "# plugin home: %s\n", home.empty() ? "(unknown)" : toUtf8(home).c_str());
	fprintf(f, "runs=%d\n", gRunCount);
	fprintf(f, "ready=%d\n", gReadyCount);
	fprintf(f, "activated=%d\n", gActivateCount);
	fprintf(f, "msgtoplugin=%d\n", gMsgToPluginCount);
	fprintf(f, "relay=%d\n", gRelayCount);
	fprintf(f, "wmcommand=%d\n", gCommandCount);
	fclose(f);
}

// A TEXT() literal cannot be assigned to the wchar_t[64] array, and Windows code
// uses lstrcpy for exactly this — one of the three pure helpers the wincompat
// layer maps to its C-library twin (§3).
static void setRowName(FuncItem &item, const TCHAR *name)
{
	lstrcpy(item._itemName, name);
}

static void writeStatus(UINT part, const wchar_t *text)
{
	::SendMessage(nppData._nppHandle, NPPM_SETSTATUSBAR, part, reinterpret_cast<LPARAM>(text));
}

// ---------------------------------------------------------------------------
// STEP 3 — the command bodies
// ---------------------------------------------------------------------------

// The template's own demo command, in Windows idiom: a new document, the current
// view from the host, and text written into it.
static void migratedHello()
{
	::SendMessage(nppData._nppHandle, NPPM_MENUCOMMAND, 0, IDM_FILE_NEW);

	int which = -1;
	if (!::SendMessage(nppData._nppHandle, NPPM_GETCURRENTSCINTILLA, 0,
	                   reinterpret_cast<LPARAM>(&which)) || which == -1)
		return;

	const HWND view = which == 0 ? nppData._scintillaMainHandle
	                             : nppData._scintillaSecondHandle;

	// STEP F (§8): `%ls` for a wide argument in a wide format string, and ASCII
	// literals only — an em dash here would make swprintf fail and leave the
	// buffer empty on Darwin, so the return value is checked too.
	wchar_t text[192] = { L'\0' };
	if (swprintf(text, sizeof(text) / sizeof(*text),
	             TEXT("NppWinStylePlugin %ls: the Windows source, unchanged"),
	             NPP_WINSTYLE_VERSION) <= 0)
		return;

	// STEP G (§5.7): Scintilla's messages are the byte-based half of the
	// contract — SCI_SETTEXT takes UTF-8 `char*` on both platforms, which is why
	// the reference's own template passes a narrow literal here. A wchar_t*
	// compiles (LPARAM swallows any pointer) and Scintilla then stops at the
	// first NUL, so the document ends up holding the single character "N". The
	// wincompat layer cannot help: nothing is missing from the namespace, the
	// argument type is simply wrong. Converting is the author's job.
	const std::string textUtf8 = toUtf8(text);
	if (textUtf8.empty())
		return;

	::SendMessage(view, SCI_SETTEXT, 0, reinterpret_cast<LPARAM>(textUtf8.c_str()));
	writeStatus(STATUSBAR_DOC_TYPE, text);
}

static void writeConfigFile()
{
	++gRunCount;
	saveSettings();

	const std::wstring dir = hostDir(NPPM_GETPLUGINSCONFIGDIR);
	wchar_t text[320] = { L'\0' };
	if (swprintf(text, sizeof(text) / sizeof(*text),
	             TEXT("NppWinStylePlugin wrote NppWinStylePlugin.ini (run %d) to %ls"),
	             gRunCount, dir.c_str()) > 0)
		writeStatus(STATUSBAR_DOC_TYPE, text);
}

// NPPM_MSGTOPLUGIN to itself. The host matches the module name and hands the
// CommunicationInfo to that plugin's messageProc — and a plugin may name itself,
// which makes this the fixture's own proof of the channel without a second
// plugin loaded.
static void pingPeer()
{
	wchar_t answer[64] = { L'\0' };

	CommunicationInfo ci = {};
	ci.internalMsg = kWinStylePing;
	ci.srcModuleName = NPP_MODULE_NAME;
	ci.info = answer;

	const BOOL delivered =
		::SendMessage(nppData._nppHandle, NPPM_MSGTOPLUGIN,
		              reinterpret_cast<WPARAM>(const_cast<TCHAR *>(NPP_MODULE_NAME)),
		              reinterpret_cast<LPARAM>(&ci));

	wchar_t text[256] = { L'\0' };
	if (swprintf(text, sizeof(text) / sizeof(*text),
	             TEXT("NppWinStylePlugin messageProc: delivered=%d answer=%ls"),
	             delivered ? 1 : 0, answer) > 0)
		writeStatus(STATUSBAR_DOC_TYPE, text);
}

void commandMenuInit()
{
	// The template's STEP 2 filling, unchanged: TEXT() captions, and the NULL
	// _pFunc row the host turns into a separator (counted in nbFunc, excluded
	// from the command count).
	setRowName(funcItem[0], TEXT("&Migrated Hello"));
	funcItem[0]._pFunc = migratedHello;
	funcItem[0]._init2Check = false;
	funcItem[0]._pShKey = nullptr;

	funcItem[1]._itemName[0] = L'\0';
	funcItem[1]._pFunc = nullptr;          // the separator
	funcItem[1]._init2Check = false;
	funcItem[1]._pShKey = nullptr;

	setRowName(funcItem[2], TEXT("&Ping Peer"));
	funcItem[2]._pFunc = pingPeer;
	funcItem[2]._init2Check = false;
	funcItem[2]._pShKey = &gKeyPing;

	setRowName(funcItem[3], TEXT("&Write Config File"));
	funcItem[3]._pFunc = writeConfigFile;
	funcItem[3]._init2Check = false;
	funcItem[3]._pShKey = &gKeyWrite;
}

// ---------------------------------------------------------------------------
// STEP 4 — the notification reaction
// ---------------------------------------------------------------------------
void onNotification(const SCNotification *notification)
{
	switch (notification->nmhdr.code)
	{
		case NPPN_READY:
		{
			++gReadyCount;
			wchar_t text[128] = { L'\0' };
			if (swprintf(text, sizeof(text) / sizeof(*text),
			             TEXT("NppWinStylePlugin %ls is ready"),
			             NPP_WINSTYLE_VERSION) > 0)
				writeStatus(STATUSBAR_DOC_TYPE, text);
			break;
		}

		case NPPN_BUFFERACTIVATED:
			++gActivateCount;
			break;

		case NPPN_SHUTDOWN:
			// The reference's one-way latch: nothing is delivered after this, so
			// the state a plugin wants to keep is written here — and again on
			// unload, which is a different path with no guaranteed order.
			saveSettings();
			break;

		default:
			break;
	}
}

// The guide's §6: what a plugin's messageProc actually receives here. Exactly
// three things — NPPM_MSGTOPLUGIN (targeted, matched by module name), WM_COMMAND
// (the NPPM_ALLOCATECMDID range), and the broadcast tail of every NPPM_* the host
// does not answer. No WM_COPYDATA, no WM_TIMER, no WM_DROPFILES: there is no
// window procedure to fan those out of, and the wincompat layer leaves their
// names undefined so a `case` for one is a compile error, not a silent no-op.
static LRESULT onMessageProc(UINT Message, WPARAM wParam, LPARAM lParam)
{
	if (Message == NPPM_MSGTOPLUGIN)
	{
		// The host already matched the module name before calling the right
		// plugin (PluginsManager.cpp:764-800); a plugin still checks, because the
		// same entry point also sees the broadcast tail.
		const wchar_t *dest = reinterpret_cast<const wchar_t *>(wParam);
		if (dest == nullptr || lstrcmpW(dest, NPP_MODULE_NAME) != 0)
			return FALSE;

		CommunicationInfo *ci = reinterpret_cast<CommunicationInfo *>(lParam);
		if (ci == nullptr)
			return FALSE;

		++gMsgToPluginCount;
		if (ci->internalMsg == kWinStylePing && ci->info != nullptr)
			lstrcpy(reinterpret_cast<wchar_t *>(ci->info), NPP_WINSTYLE_VERSION);
		return TRUE;
	}

	if (Message == WM_COMMAND)
	{
		// The dynamic id range comes back as WM_COMMAND (the reference's
		// NppCommands.cpp:4411-4413, the port's kNppWmCommand = 0x0111).
		++gCommandCount;
		return TRUE;
	}

	++gRelayCount;
	return FALSE;
}

// ---------------------------------------------------------------------------
// STEP C — the load/unload hook (§5.1)
// ---------------------------------------------------------------------------
void pluginInit()
{
	// Nothing that needs the host can happen here: setInfo has not run yet. That
	// is true of DllMain on Windows too, which is why the template leaves it empty.
}

void pluginCleanUp()
{
	saveSettings();
}

#ifdef _WIN32
// The Windows half, kept so the diff this file exists to demonstrate is visible:
// on a real migration this block is what the #else below replaces.
BOOL WINAPI DllMain(HINSTANCE hinstDLL, DWORD fdwReason, LPVOID lpvReserved)
{
	if (fdwReason == DLL_PROCESS_ATTACH)
		pluginInit();
	else if (fdwReason == DLL_PROCESS_DETACH)
		pluginCleanUp();
	return TRUE;
}
#else
// macOS: dyld runs these on dlopen / dlclose — the exact pair DllMain's two
// process reasons are. `LPVOID`, `DLL_PROCESS_ATTACH` and the rest of that
// vocabulary are deliberately NOT faked by the wincompat layer: a DllMain that
// compiles and is never called is the trap §5.1 warns about.
__attribute__((constructor)) static void winStyleLoaded()
{
	pluginInit();
}

__attribute__((destructor)) static void winStyleUnloading()
{
	pluginCleanUp();
}
#endif

// ---------------------------------------------------------------------------
// STEP D — the six exports (§5.2)
// ---------------------------------------------------------------------------
// `extern "C"` + default visibility is the whole export mechanism here: a Mach-O
// dylib exports its default-visibility C symbols, and the host resolves them by
// name with dlsym in the reference's order. `__declspec(dllexport)` is the
// no-op macro that lets the Windows spelling stand, and the project's .def file
// is simply deleted.
extern "C" {

__declspec(dllexport) void setInfo(NppData notepadPlusData)
{
	nppData = notepadPlusData;
	loadSettings();
	commandMenuInit();
}

__declspec(dllexport) const wchar_t *getName()
{
	return NPP_PLUGIN_NAME;
}

__declspec(dllexport) FuncItem *getFuncsArray(int *nbFuncItem)
{
	*nbFuncItem = nbFunc;
	return funcItem;
}

__declspec(dllexport) void beNotified(SCNotification *notifyCode)
{
	onNotification(notifyCode);
}

__declspec(dllexport) LRESULT messageProc(UINT Message, WPARAM wParam, LPARAM lParam)
{
	return onMessageProc(Message, wParam, lParam);
}

__declspec(dllexport) BOOL isUnicode()
{
	return TRUE;
}

}
