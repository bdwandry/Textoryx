// NppPluginInterface.h — the Notepad++ plugin ABI (Phase 63).
//
// Windows source: PowerEditor/src/MISC/PluginsManager/PluginInterface.h:28-72.
// The six exports + NppData/FuncItem/ShortcutKey, mapped for macOS:
//   * the reference's three HWNDs become opaque void* handles — the host's main
//     controller plus the two editor views; a plugin only ever hands them back
//     through _sendMessage (or Scintilla's own SCI_* path, already portable).
//   * the Win32 message scalars get their natural macOS equivalents; the
//     reference's ::SendMessage(_nppHandle, NPPM_X, w, l) becomes the
//     NppData._sendMessage trampoline (the host implements it as a doorway into
//     the same dispatch the built-in menu uses).
//   * __declspec(dllexport) is unnecessary — a macOS plugin's exports are plain
//     extern "C" symbols with default visibility, resolved by dlsym.
//   * wchar_t stays wchar_t (UTF-32 on macOS); FuncItem/ShortcutKey keep their
//     exact field names + order so Windows plugin source compiles here.
//
// The NPPM_*/NPPN_* message + notification ids are a separate concern (the
// integration phase): the loader here only passes their numeric values through.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstdint>

#include "Scintilla.h"   // SCNotification (the notification the host broadcasts)

// The reference's Win32 handles + message scalars, with their macOS equivalents.
typedef void*         HWND;       // an opaque handle (the reference's three)
typedef unsigned int  UINT;       // 32-bit, same as Win32
typedef uintptr_t     WPARAM;
typedef intptr_t      LPARAM;
typedef intptr_t      LRESULT;
typedef bool          BOOL;       // the port is bool-native; isUnicode answers true
typedef unsigned char UCHAR;

#ifndef TRUE
#define TRUE  true
#endif
#ifndef FALSE
#define FALSE false
#endif

// PluginInterface.h:30-35 — the handles setInfo receives, plus the macOS
// _sendMessage trampoline (the reference's ::SendMessage).
struct NppData
{
	HWND _nppHandle = nullptr;
	HWND _scintillaMainHandle = nullptr;
	HWND _scintillaSecondHandle = nullptr;
	LRESULT (*_sendMessage)(HWND handle, UINT msg, WPARAM wParam, LPARAM lParam) = nullptr;
};

// PluginInterface.h:28-40 — the function-pointer shapes the host dlsym's.
typedef const wchar_t* (*PFUNCGETNAME)();
typedef void (*PFUNCSETINFO)(NppData);
typedef void (*PFUNCPLUGINCMD)();
typedef void (*PBENOTIFIED)(SCNotification*);
typedef LRESULT (*PMESSAGEPROC)(UINT Message, WPARAM wParam, LPARAM lParam);
typedef BOOL (*PFUNCISUNICODE)();

// PluginInterface.h:43-49.
struct ShortcutKey
{
	bool _isCtrl = false;
	bool _isAlt = false;
	bool _isShift = false;
	UCHAR _key = 0;
};

// PluginInterface.h:51-60.
const int menuItemSize = 64;
struct FuncItem
{
	wchar_t _itemName[menuItemSize] = { '\0' };
	PFUNCPLUGINCMD _pFunc = nullptr;   // NULL ⇒ a separator row
	int _cmdID = 0;                    // the host fills this in (ID_PLUGINS_CMD + n)
	bool _init2Check = false;
	ShortcutKey *_pShKey = nullptr;
};

// PluginInterface.h:62.
typedef FuncItem* (*PFUNCGETFUNCSARRAY)(int*);

// The six exports a plugin provides (PluginInterface.h:65-72) — on Windows
// these carry __declspec(dllexport); on macOS they are plain extern "C" symbols
// with default visibility, resolved by dlsym. ALL SIX are required: the
// reference null-checks each before use (PluginsManager.cpp:141-172), and a
// missing isUnicode — or one answering false — is its "This ANSI plugin is not
// compatible with your Unicode Notepad++." rejection (:142-143). getFuncsArray
// must also return a non-empty FuncItem array (:171-172).
