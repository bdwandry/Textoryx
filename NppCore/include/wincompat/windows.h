// windows.h — the Win32 *names* a Notepad++ plugin's source expects, for the
// macOS port's opt-in migration layer (docs/PLUGIN_MIGRATION.md §3).
//
// **This file is opt-in by construction.** It lives in `NppCore/include/wincompat/`
// and is found only by a target that puts that directory on its header search
// path — the port's own build never does, and neither should a plugin that has
// been rewritten the native way (see SamplePlugin/, which includes
// NppPluginInterface.h directly and needs no shim).
//
// The rule this file obeys is the port's design principle 4
// (docs/PLATFORM_MAPPING.md, "No shims for behaviour"): it satisfies **compile-time
// names that provably carry no Win32 behaviour** — the message scalars, the
// calling-convention and export decorations, the `TCHAR`/`TEXT()` pair, and the
// three pure string helpers whose Windows behaviour is `wcscpy`/`wcslen`/`memset`.
//
// It deliberately does **not** provide:
//
//   * any Win32 **function** — `MessageBox`, `GetModuleFileName`, `SetTimer`,
//     `PostMessage`, `LoadLibrary`, `GetTempPath`, `FindFirstFile`, `_tfopen`,
//     `ShellExecute`, `CreateProcess`, `GetEnvironmentVariable`, …
//     A plugin that calls one gets a compile error naming the function, and
//     §5 of the guide maps that name to its macOS equivalent. That is the whole
//     migration surface, listed by the compiler rather than by a grep the author
//     may get wrong.
//   * any `WM_*` id the port does not actually deliver. The port delivers
//     exactly two through a plugin's `messageProc`: `WM_COMMAND` (the
//     `NPPM_ALLOCATECMDID` range) and `NPPM_MSGTOPLUGIN` (targeted), plus every
//     `NPPM_*` the host does not answer (the broadcast tail). Defining
//     `WM_COPYDATA` or `WM_TIMER` here would let a `case` compile that can never
//     fire — a silent bug instead of a compile error. §6 is the honest list of
//     what a `messageProc` sees.
//   * `<windows.h>`'s types that only exist to talk to the window manager
//     (`WNDCLASS`, `MSG`, `PAINTSTRUCT`, `HFONT`, `HDC`, …). A plugin holding
//     those is holding a window it no longer has; §7 says what replaced it.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <wchar.h>

// ---------------------------------------------------------------------------
// The decorations. MSVC-only spellings that carry no meaning for the Mach-O
// object file: the export list comes from `extern "C"` + default visibility and
// the host resolves the names with dlsym (docs/PLUGIN_API.md §7.2), so all of
// these are nothing at all here.
// ---------------------------------------------------------------------------
#define __cdecl
#define __stdcall
#define __fastcall
#define __thiscall
#define WINAPI
#define CALLBACK
#define APIENTRY
#define API_EXPORT

// `__declspec(dllexport)` is the whole reason a Windows plugin needs a .def file
// or this decoration; a Mach-O dylib exports its default-visibility C symbols on
// its own. `__declspec(dllimport)`/`__declspec(noinline)` go the same way.
#define __declspec(x)

// The SAL annotations plugin sources inherit from the SDK headers.
#define IN
#define OUT
#define _In_
#define _Out_
#define _In_opt_
#define _Out_opt_
#define _Inout_
#define _Reserved_
#define _Check_return_
#define _Must_inspect_result_

#ifndef UNREFERENCED_PARAMETER
	#define UNREFERENCED_PARAMETER(p) ((void)(p))
#endif

// ---------------------------------------------------------------------------
// The message scalars — identical to NppPluginInterface.h's, which is what lets
// a translation unit include both (C++ allows a redundant typedef of the same
// type). A plugin that only ever passes these back through _sendMessage never
// notices the difference; one that compares them to Win32 constants will find
// out through §6's list.
// ---------------------------------------------------------------------------
typedef void *        HWND;       // an opaque handle: the host, or one of the two views
typedef void *        HINSTANCE;  // the module handle — never used by the port (see §5)
typedef void *        HMODULE;
typedef void *        HANDLE;
typedef unsigned int  UINT;       // 32-bit, as on Win32
typedef unsigned long DWORD;
typedef unsigned short WORD;
typedef unsigned char BYTE;
typedef unsigned char UCHAR;
typedef long          LONG;
typedef uintptr_t     WPARAM;
typedef intptr_t      LPARAM;
typedef intptr_t      LRESULT;
typedef bool          BOOL;       // the port is bool-native: TRUE/FALSE are its only values
typedef bool          BOOLEAN;

#ifndef TRUE
	#define TRUE  true
#endif
#ifndef FALSE
	#define FALSE false
#endif
#ifndef NULL
	#define NULL  nullptr
#endif

// Win32's own error/no-op values a plugin may compare against.
#define ERROR_SUCCESS   0L
#define ERROR_FILE_NOT_FOUND 2L
#define INVALID_HANDLE_VALUE ((HANDLE)(intptr_t)-1)

// The port's two delivered message ids (NppNotepadPlusMsgs.h:35, :42). WM_USER is
// here because a plugin's own private ids have historically been spelled
// `WM_USER + n`; the port's message base is the same 0x0400.
#define WM_USER    0x0400
#define WM_COMMAND 0x0111

// ---------------------------------------------------------------------------
// TCHAR / TEXT(). The reference has been Unicode-only since 8.0, so TCHAR is
// always wchar_t — and on macOS wchar_t is 4 bytes (UTF-32) where Windows' is 2
// (UTF-16). The port's host side bridges UTF-8 at its edges, so a plugin's
// literal survives the round trip as long as it stays in the C locale's
// encodable range for the format strings (§8, the two swprintf traps).
// ---------------------------------------------------------------------------
typedef wchar_t TCHAR;
#define TEXT(x) L##x
#define _T(x)   L##x
#define _TEXT(x) L##x

// MAX_PATH is 260 on Windows and unbounded here; the value is kept because
// plugins size their path buffers with it, and the port's own code keeps the
// same literal (NppConstants.h:323, :389).
#define MAX_PATH 260

// ---------------------------------------------------------------------------
// The three pure helpers. Win32's behaviour for these *is* the plain C library
// call (no locale, no handle table, no error state), which is the only reason
// they are here at all. The Unicode-only build maps the unsuffixed names to the
// W forms, exactly as `<tchar.h>` does in a Unicode build.
// ---------------------------------------------------------------------------
#ifndef ZeroMemory
	#define ZeroMemory(Destination, Length) memset((Destination), 0, (Length))
#endif

inline wchar_t *lstrcpyW(wchar_t *dst, const wchar_t *src) { return wcscpy(dst, src); }
inline size_t   lstrlenW(const wchar_t *s) { return wcslen(s); }
inline wchar_t *lstrcatW(wchar_t *dst, const wchar_t *src) { return wcscat(dst, src); }
inline int      lstrcmpW(const wchar_t *a, const wchar_t *b) { return wcscmp(a, b); }
#define lstrcpyA lstrcpyW
#define lstrlenA lstrlenW
#define lstrcatA lstrcatW
#define lstrcpy  lstrcpyW
#define lstrlen  lstrlenW
#define lstrcat  lstrcatW
#define lstrcmp  lstrcmpW

// lstrcmpi is NOT here on purpose: Win32's is a linguistic, locale-dependent
// compare, which `wcscasecmp` only approximates. A plugin that needs
// case-insensitive matching has to see the name and decide (docs/
// PLUGIN_MIGRATION.md §5.4).

// `_tcslen`/`_tcscpy`/`_tcscat`/`_stprintf` come from <tchar.h> on Windows; the
// Unicode build maps them to the wide forms, which is what a plugin gets here.
#define _tcslen(s)      wcslen(s)
#define _tcscpy(d, s)   wcscpy((d), (s))
#define _tcscat(d, s)   wcscat((d), (s))
#define _tcsncmp(a,b,n) wcsncmp((a), (b), (n))
#define _stprintf       swprintf
