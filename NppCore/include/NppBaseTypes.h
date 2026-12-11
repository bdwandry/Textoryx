// NppBaseTypes.h — scalar type & compiler-primitive bridge for ported code.
//
// The Windows sources use SDK scalar typedefs (UCHAR, USHORT, UINT, WORD, DWORD)
// and a few CRT/compiler primitives (_countof, _byteswap_ushort, assert)
// sprinkled through otherwise portable code — on Windows they all arrive
// transitively via <windows.h>/<stdlib.h>. Instead of rewriting those
// occurrences in every ported file (which would break diffability with the
// Windows reference), ported files include this header, which provides
// exactly those names via standard/clang equivalents.
//
// This is a TYPE & PRIMITIVE BRIDGE, not a Win32 API emulation: no Win32
// functions, structs, handles, or calling conventions. Win32 *API* usage is
// ported to native macOS equivalents case-by-case (see docs/PORTING_MAP.md §4
// Tier 3, e.g. IsTextUnicode → NppTextUnicode.h).
#pragma once

#include <cstdint>
#include <cassert>
#include <cwchar>

typedef unsigned char  UCHAR;
typedef unsigned short USHORT;
typedef unsigned short WORD;    // Win32 WORD (minwindef.h) — the same 16-bit type
typedef unsigned int   UINT;
typedef unsigned long  DWORD;   // Win32 DWORD is 32-bit; used only for error codes here

// MSVC CRT `_countof(array)` — element count of a fixed-size C array.
#ifndef _countof
#define _countof(array) (sizeof(array) / sizeof(array[0]))
#endif

// MSVC intrinsic `_byteswap_ushort` — swap bytes of a 16-bit value.
#ifndef _byteswap_ushort
#define _byteswap_ushort(x) static_cast<unsigned short>(__builtin_bswap16(static_cast<unsigned short>(x)))
#endif

// Scintilla platform integer types (Vendor/scintilla/include/Scintilla.h
// defines the *same* typedefs — repeating an identical typedef is legal in
// C++, so a translation unit may see both). Windows Buffer.h gets them via
// the Scintilla headers; NppCore keeps the engine *header* dependency
// optional (Buffer's `Document` handle is an opaque sptr_t on both
// platforms).
#include <cstddef>
typedef intptr_t  sptr_t;
typedef uintptr_t uptr_t;

// MSVC CRT `_wcsicmp` — case-insensitive wide C-string comparison. The
// ported call sites (Buffer::setFileName special-file-name checks etc.)
// compare ASCII file names only ("makefile", "CMakeLists.txt", …), so the
// ASCII-only fold below reproduces the Windows results for every ported
// call site; documented Tier-3 adaptation (MSVC version is locale-aware).
inline int _wcsicmp(const wchar_t* a, const wchar_t* b)
{
	for (; *a && *b; ++a, ++b)
	{
		wchar_t ca = *a, cb = *b;
		if (ca >= L'A' && ca <= L'Z') ca += L'a' - L'A';
		if (cb >= L'A' && cb <= L'Z') cb += L'a' - L'A';
		if (ca != cb)
			return ca < cb ? -1 : 1;
	}
	if (*a) return 1;
	if (*b) return -1;
	return 0;
}

// MSVC CRT `_wcsnicmp` — the bounded twin of _wcsicmp above (used by the
// Phase-58 URL scanner, isUrlSchemeSupported's scheme-token compare). Same
// ASCII-only fold; the MSVC stop conditions are kept: at most n characters,
// and the comparison ends on the first NUL (a NUL on either side, with the
// consumed prefix equal, compares equal).
inline int _wcsnicmp(const wchar_t* a, const wchar_t* b, size_t n)
{
	for (size_t i = 0; i < n; ++i, ++a, ++b)
	{
		wchar_t ca = *a, cb = *b;
		if (ca >= L'A' && ca <= L'Z') ca += L'a' - L'A';
		if (cb >= L'A' && cb <= L'Z') cb += L'a' - L'A';
		if (ca != cb)
			return ca < cb ? -1 : 1;
		if (!ca)
			return 0;
	}
	return 0;
}

// MSVC CRT `_stricmp` — ASCII-only fold, same documented Tier-3 note as
// _wcsicmp above. Call sites: EncodingMapper::isInListA (charset aliases are
// ASCII by definition) and FileManager::detectCodepage ("TIS-620").
inline int _stricmp(const char* a, const char* b)
{
	for (; *a && *b; ++a, ++b)
	{
		char ca = *a, cb = *b;
		if (ca >= 'A' && ca <= 'Z') ca += 'a' - 'A';
		if (cb >= 'A' && cb <= 'Z') cb += 'a' - 'A';
		if (ca != cb)
			return ca < cb ? -1 : 1;
	}
	if (*a) return 1;
	if (*b) return -1;
	return 0;
}

// MSVC CRT `_strnicmp` — the bounded form of the ASCII-only fold above (the
// reference's `_strnicmp(a, b, strlen(needle)) == 0` is a case-insensitive
// prefix test, which is how a plugin command is matched to its module name in
// NppParameters::feedPluginCustomizedCmds, Parameters.cpp:4225).
inline int _strnicmp(const char* a, const char* b, size_t n)
{
	for (size_t i = 0; i < n; ++i)
	{
		char ca = a[i], cb = b[i];
		if (ca >= 'A' && ca <= 'Z') ca += 'a' - 'A';
		if (cb >= 'A' && cb <= 'Z') cb += 'a' - 'A';
		if (ca != cb)
			return ca < cb ? -1 : 1;
		if (!ca) break;
	}
	return 0;
}

// MSVC CRT `_wtoi` — wide C-string to int (FileManager::nextUntitledNewNumber
// parses the trailing number of untitled tab names). POSIX wcstol equivalent;
// both return 0 for non-numeric input (MSVC _wtoi is documented to return 0
// on error — wcstol's errno behavior is ignored, matching).
inline int _wtoi(const wchar_t* s)
{
	return static_cast<int>(wcstol(s, nullptr, 10));
}
