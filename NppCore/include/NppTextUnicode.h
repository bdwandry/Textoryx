// NppTextUnicode.h — macOS port of the Win32 `IsTextUnicode()` heuristic.
//
// Windows reference usage (Utf8_16_Read::determineEncoding, copied verbatim):
//
//     INT uniTest = IS_TEXT_UNICODE_STATISTICS;
//     ... IsTextUnicode(m_pBuf, (int32_t)m_nLen, &uniTest) ...
//
// Notepad++ uses exactly one flag: IS_TEXT_UNICODE_STATISTICS — "analysis of
// the distribution of odd zero (0x00) and non-zero characters", i.e. a
// heuristic that UTF-16 little-endian text of mostly-BMP code points has
// mostly-zero high bytes. Win32's implementation is an undocumented
// black-box heuristic; there is no macOS API that offers it, so this is the
// native equivalent (docs/PORTING_MAP.md §4 Tier 3).
//
// Ported heuristic (documented, conservative — false negatives are safe,
// they just fall through to the UTF-8/ANSI detection path below, exactly as
// on Windows when IsTextUnicode returns FALSE):
//   * length even, >= 2
//   * no 0x0000 code unit (true NUL in UTF-16 ⇒ not text)
//   * ≥ 95 % of the high bytes (odd offsets, UTF-16LE) are 0x00
#pragma once

#include <cstddef>
#include <cstdint>

// Win32 flag constant used by the ported code (winnls.h value).
#ifndef IS_TEXT_UNICODE_STATISTICS
#define IS_TEXT_UNICODE_STATISTICS 0x00000080
#endif

namespace NppText
{
	// Equivalent of IsTextUnicode(buf, len, &flags) for the STATISTICS flag.
	// `flags` is in/out like the Win32 API; only IS_TEXT_UNICODE_STATISTICS is
	// honored — other flags report "not supported" by returning 0 (FALSE).
	int IsTextUnicode(const unsigned char *buffer, int length, int *flags);

	// Convenience: pure statistics test (the one Notepad++ needs).
	bool isTextUnicodeStatistics(const unsigned char *buffer, size_t length);
}
