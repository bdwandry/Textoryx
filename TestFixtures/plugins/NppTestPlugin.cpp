// NppTestPlugin.cpp — the plugin fixture of the Phase-63 loader tests.
//
// A real loadable plugin: it exports exactly the six symbols the reference ABI
// requires (PluginInterface.h:65-72) and nothing else, so the loader's genuine
// dlopen + dlsym path is exercised end to end — not a mocked one. It also keeps
// a small record of what the host did to it, which the suite reads back through
// test-only exports (extra exports are harmless: the loader never looks them up).
//
// Two failure modes are selectable at load time through NPP_TEST_PLUGIN_MODE,
// so one dylib covers the rejections the fake-symbol seam cannot reach:
//   "ansi"        isUnicode answers false  → the ANSI-plugin rejection
//   "empty-funcs" getFuncsArray answers 0  → the FuncItems rejection
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include <cstdlib>
#include <cstring>

#include "NppPluginInterface.h"

namespace {

// What the host did, in the order it did it (the loader's call sequence is part
// of the ABI: PluginsManager.cpp:141-172).
char gCallOrder[1024] = "";
NppData gNppData;
int gSetInfoCalls = 0;
int gNotifyCalls = 0;
int gMessageProcCalls = 0;
UINT gLastMessage = 0;
WPARAM gLastWParam = 0;
LPARAM gLastLParam = 0;
LRESULT gTrampolineResult = -12345;

// Phase 64 — the notification details. The host's fan-out is the whole plugin
// surface for a plugin that watches the editor, so the suite needs to see the
// code AND the two header fields of the last notification, plus a per-code
// count (the fan-out sites are checked by code, not by total).
unsigned int gLastNotifyCode = 0;
void* gLastNotifyHwndFrom = nullptr;
uintptr_t gLastNotifyIdFrom = 0;
uintptr_t gLastNotifyWParam = 0;
uintptr_t gLastNotifyPosition = 0;
unsigned int gNotifyCodes[256] = {};
int gNotifyCodeCount = 0;

bool modeIs(const char* mode)
{
	const char* env = getenv("NPP_TEST_PLUGIN_MODE");
	return env && strcmp(env, mode) == 0;
}

void note(const char* what)
{
	if (strlen(gCallOrder) + strlen(what) + 1 < sizeof(gCallOrder))
	{
		strcat(gCallOrder, what);
		strcat(gCallOrder, ",");
	}
}

// The command table: two commands and the separator between them (a NULL
// _pFunc is the reference's separator row, PluginsManager.cpp:598-601). The
// first is pre-checked and carries a shortcut, so the menu phase has both to
// build from.
ShortcutKey gShortcut = { true, false, true, 'J' };   // Ctrl+Shift+J

FuncItem gFuncItems[3] = {
	{ L"&Test Command One", nullptr, 0, true,  &gShortcut },
	{ L"",                   nullptr, 0, false, nullptr },   // the separator row
	{ L"Test Command &Two",  nullptr, 0, false, nullptr },
};

void commandOne() { note("cmd1"); }
void commandTwo() { note("cmd2"); }

} // namespace

extern "C" {

// The six ABI exports (PluginInterface.h:65-72).
BOOL isUnicode()
{
	note("isUnicode");
	return modeIs("ansi") ? FALSE : TRUE;
}

void setInfo(NppData nppData)
{
	note("setInfo");
	gNppData = nppData;
	++gSetInfoCalls;
}

const wchar_t* getName()
{
	note("getName");
	return L"Test Plugin";
}

FuncItem* getFuncsArray(int* nbFuncItem)
{
	note("getFuncsArray");
	gFuncItems[0]._pFunc = commandOne;
	gFuncItems[2]._pFunc = commandTwo;
	if (modeIs("empty-funcs"))
	{
		*nbFuncItem = 0;
		return nullptr;
	}
	*nbFuncItem = 3;
	return gFuncItems;
}

void beNotified(SCNotification* notification)
{
	// The order log records the FIRST notification only (the host relays every
	// Scintilla notification too, so this call is hot; the suite reads the codes
	// from gNotifyCodes instead of the order string).
	if (gNotifyCalls == 0)
		note("beNotified");
	++gNotifyCalls;
	if (notification == nullptr)
		return;
	gLastNotifyCode = notification->nmhdr.code;
	gLastNotifyHwndFrom = notification->nmhdr.hwndFrom;
	gLastNotifyIdFrom = notification->nmhdr.idFrom;
	gLastNotifyWParam = notification->wParam;
	gLastNotifyPosition = notification->position;
	if (gNotifyCodeCount < static_cast<int>(sizeof(gNotifyCodes) / sizeof(gNotifyCodes[0])))
		gNotifyCodes[gNotifyCodeCount++] = notification->nmhdr.code;
}

LRESULT messageProc(UINT message, WPARAM wParam, LPARAM lParam)
{
	note("messageProc");
	gLastMessage = message;
	gLastWParam = wParam;
	gLastLParam = lParam;
	++gMessageProcCalls;
	return 42;
}

// ---- test-only probes (the loader never looks these up) ----

const char* testCallOrder()        { return gCallOrder; }
int testSetInfoCalls()             { return gSetInfoCalls; }
int testNotifyCalls()              { return gNotifyCalls; }
int testMessageProcCalls()         { return gMessageProcCalls; }
UINT testLastMessage()             { return gLastMessage; }
WPARAM testLastWParam()            { return gLastWParam; }
LPARAM testLastLParam()            { return gLastLParam; }
int testFuncItemCount()            { return gFuncItems[0]._pFunc && gFuncItems[2]._pFunc ? 3 : -1; }

// Phase 64 — the notification record.
unsigned int testLastNotifyCode()      { return gLastNotifyCode; }
void* testLastNotifyHwndFrom()         { return gLastNotifyHwndFrom; }
uintptr_t testLastNotifyIdFrom()       { return gLastNotifyIdFrom; }
uintptr_t testLastNotifyWParam()       { return gLastNotifyWParam; }
uintptr_t testLastNotifyPosition()     { return gLastNotifyPosition; }
int testNotifyCodeCount()              { return gNotifyCodeCount; }

// How many notifications carried this code (the suite's fan-out checks ask per
// code, because the host relays the editor's own notifications as well).
int testNotifyCallsForCode(unsigned int code)
{
	int n = 0;
	for (int i = 0; i < gNotifyCodeCount; ++i)
		if (gNotifyCodes[i] == code)
			++n;
	return n;
}

// Clear the record, so a check can count from a known point.
void testReset()
{
	gCallOrder[0] = '\0';
	gNotifyCalls = 0;
	gMessageProcCalls = 0;
	gLastMessage = 0;
	gLastWParam = 0;
	gLastLParam = 0;
	gLastNotifyCode = 0;
	gLastNotifyHwndFrom = nullptr;
	gLastNotifyIdFrom = 0;
	gLastNotifyWParam = 0;
	gLastNotifyPosition = 0;
	gNotifyCodeCount = 0;
	gTrampolineResult = -12345;
}

// The plugin's side of the _sendMessage trampoline: send what setInfo received
// and remember what the host answered.
void testSendToHost(UINT message, WPARAM wParam, LPARAM lParam)
{
	if (gNppData._sendMessage)
		gTrampolineResult = gNppData._sendMessage(gNppData._nppHandle, message, wParam, lParam);
}

// Phase 64 — the same through the Scintilla handle, which is how a plugin reads
// the document (the reference's SendMessage(_scintillaMainHandle, SCI_x, ...)).
void testSendToScintillaMain(UINT message, WPARAM wParam, LPARAM lParam)
{
	if (gNppData._sendMessage)
		gTrampolineResult = gNppData._sendMessage(gNppData._scintillaMainHandle, message, wParam, lParam);
}

void testSendToScintillaSecond(UINT message, WPARAM wParam, LPARAM lParam)
{
	if (gNppData._sendMessage)
		gTrampolineResult = gNppData._sendMessage(gNppData._scintillaSecondHandle, message, wParam, lParam);
}

// And through a handle the host knows nothing about — the reference's
// DefWindowProc branch answers 0, so the plugin must see 0.
void testSendToUnknownHandle(UINT message, WPARAM wParam, LPARAM lParam)
{
	if (gNppData._sendMessage)
		gTrampolineResult = gNppData._sendMessage((void *)0xdeadbeefULL, message, wParam, lParam);
}

LRESULT testTrampolineResult()     { return gTrampolineResult; }
void* testNppHandle()              { return gNppData._nppHandle; }
void* testScintillaMainHandle()    { return gNppData._scintillaMainHandle; }
void* testScintillaSecondHandle()  { return gNppData._scintillaSecondHandle; }

} // extern "C"
