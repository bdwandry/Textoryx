// WcharMbcsConvertor.h — macOS port of the Win32 code-page converter
// (MISC/Common/Common.h:61, 8.991). The reference implements it with
// MultiByteToWideChar/WideCharToMultiByte; the documented Tier-3 native
// equivalent here is POSIX iconv (ships with macOS), plus a code-page →
// iconv-name table for the code pages EncodingMapper can produce.
//
// Phase-19 scope: the load path — encode(fromCp, SC_CP_UTF8, ...) with the
// reference's incomplete-multibyte-tail semantics (char2wchar
// MB_ERR_INVALID_CHARS retry → bytesNotProcessed = 1, then the lenient
// pass that replaces invalid bytes like MultiByteToWideChar(flags = 0)).
// The char2wchar/wchar2char search overloads (Find/Replace) arrive with
// Phase 22.
//
// Phase-20 scope adds the save direction — encode(SC_CP_UTF8, toCp, ...):
// the same UTF-8 tail semantics (reference char2wchar CP_UTF8 branch) plus
// code-page output with WideCharToMultiByte(flags = 0) leniency: every
// character the target codec cannot represent becomes '?' (its default
// char), invalid UTF-8 bytes become one U+FFFD each which then becomes '?'.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

class WcharMbcsConvertor final
{
public:
	static WcharMbcsConvertor& getInstance()
	{
		static WcharMbcsConvertor instance;
		return instance;
	}

	// Reference Common.h:76 encode(fromCodepage, toCodepage, txt2Encode,
	// lenIn, pLenOut, pBytesNotProcessed) == char2wchar(from) +
	// wchar2char(to). Supported directions: `from → SC_CP_UTF8` (load,
	// Phase 19) and `SC_CP_UTF8 → to` (save, Phase 20); other combinations
	// (which no reference caller uses) return nullptr. Returns the internal
	// buffer (valid until the next call), sets *pLenOut;
	// *pBytesNotProcessed receives the trailing bytes of a cut multi-byte
	// character (carried to the next block by the load/save chunk loops).
	const char* encode(unsigned int fromCodepage, unsigned int toCodepage,
	                   const char* txt2Encode, int lenIn = -1,
	                   int* pLenOut = nullptr, int* pBytesNotProcessed = nullptr);

	size_t getSizeA() const { return _multiByteStr.size(); }

	// iconv name for a Windows code page; nullptr when macOS iconv has no
	// such converter (legacy DOS pages 437/720/737/775/852/855/857/858/
	// 860/861/863/865/869 — documented Tier-3 gap: encode() then passes the
	// bytes through unconverted, the closest behavior to Windows' lenient
	// conversion of data no system codec can map).
	static const char* iconvNameForCodepage(unsigned int codepage);

private:
	WcharMbcsConvertor() = default;
	~WcharMbcsConvertor() = default;

	WcharMbcsConvertor(const WcharMbcsConvertor&) = delete;
	WcharMbcsConvertor& operator=(const WcharMbcsConvertor&) = delete;
	WcharMbcsConvertor(WcharMbcsConvertor&&) = delete;
	WcharMbcsConvertor& operator=(WcharMbcsConvertor&&) = delete;

	std::string _multiByteStr;	// output buffer (reference: _multiByteStr)
};
