/* windows.h — macOS build shim (NOT a Win32 API emulation).
 *
 * Why this exists:
 *   Notepad++'s User Defined Language lexer `lexilla/lexers/LexUser.cxx`
 *   (`lmUserDefine`, the UDL engine) begins with `#include <windows.h>`, but
 *   an audit of the file (Phase 3) proves it uses **no Win32 API** — the only
 *   symbol it needs from that header is `NULL`; everything else is STL and
 *   Scintilla. Windows builds satisfy it with the real SDK header.
 *
 * Porting strategy (documented in docs/PORTING_MAP.md §"windows.h shim"):
 *   Keep the vendored `LexUser.cxx` byte-for-byte identical to the Windows
 *   source for auditability, and satisfy the include on macOS with this shim,
 *   which provides exactly what the file uses. No Win32 behaviour is faked.
 *
 * If future ported code ever needs real Win32 services, port that code to its
 * native macOS equivalent instead of growing this shim.
 *
 * Symbols provided (each audited against the actual usage in LexUser.cxx):
 *   • NULL            — via <cstddef>
 *   • _itoa           — MSVC CRT int→string (used at LexUser.cxx:1243-1252 for
 *                       building "userDefine.nesting.NN" property names).
 *                       Semantics mirrored: signed for radix 10, unsigned
 *                       otherwise, lowercase digits.
 */
#pragma once

#include <cstddef> /* NULL, size_t, ptrdiff_t */

/* MSVC CRT `_itoa(value, buffer, radix)` — faithful portable equivalent. */
static inline char *_itoa(int value, char *str, int radix)
{
	if (!str)
		return str;
	if (radix < 2 || radix > 36)
		radix = 10;

	char *p = str;
	unsigned long long u;
	if (radix == 10 && value < 0) {
		*p++ = '-';
		u = 0ULL - static_cast<unsigned long long>(static_cast<long long>(value));
	} else {
		u = static_cast<unsigned long long>(static_cast<unsigned int>(value));
	}

	char tmp[24];
	int n = 0;
	do {
		const unsigned long long d = u % static_cast<unsigned long long>(radix);
		tmp[n++] = static_cast<char>(d < 10ULL ? '0' + d : 'a' + (d - 10ULL));
		u /= static_cast<unsigned long long>(radix);
	} while (u != 0ULL);
	while (n > 0)
		*p++ = tmp[--n];
	*p = '\0';
	return str;
}
