// WcharMbcsConvertor.cpp — see WcharMbcsConvertor.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "WcharMbcsConvertor.h"

#include <iconv.h>
#include <string.h>

#include "Scintilla.h"	// SC_CP_UTF8
#include "Utf8.h"		// Utf8::characterStart / isValid (UTF-8 tail check)

// Windows code page → macOS iconv name. Only names macOS `iconv` actually
// resolves (verified with `iconv -l`); the set covers every charset uchardet
// can output plus every EncodingMapper menu code page except the legacy DOS
// pages listed in the header (documented Tier-3 gap).
const char* WcharMbcsConvertor::iconvNameForCodepage(unsigned int codepage)
{
	switch (codepage)
	{
		case 1250: return "windows-1250";
		case 1251: return "windows-1251";
		case 1252: return "windows-1252";
		case 1253: return "windows-1253";
		case 1254: return "windows-1254";
		case 1255: return "windows-1255";
		case 1256: return "windows-1256";
		case 1257: return "windows-1257";
		case 1258: return "windows-1258";
		case 28591: return "ISO-8859-1";
		case 28592: return "ISO-8859-2";
		case 28593: return "ISO-8859-3";
		case 28594: return "ISO-8859-4";
		case 28595: return "ISO-8859-5";
		case 28596: return "ISO-8859-6";
		case 28597: return "ISO-8859-7";
		case 28598: return "ISO-8859-8";
		case 28599: return "ISO-8859-9";
		case 28603: return "ISO-8859-13";
		case 28604: return "ISO-8859-14";
		case 28605: return "ISO-8859-15";
		case 850:  return "CP850";
		case 862:  return "CP862";
		case 866:  return "CP866";
		case 950:  return "BIG5";
		case 936:  return "GB18030";		// superset of GB2312/GBK, as the EncodingMapper alias list implies
		// CP932, not SHIFT-JIS: Windows code page 932 is the MICROSOFT variant, where
		// 0x5C is REVERSE SOLIDUS and 0x7E is TILDE. iconv's SHIFT-JIS/SJIS/MS_KANJI
		// names are the JIS X 0201 table, where those two bytes are YEN SIGN and OVERLINE
		// — so that converter refuses to encode U+005C and U+007E at all, and a Japanese
		// file containing a backslash or a tilde used to come out with '?' in their place.
		// `CP932` is the name macOS iconv gives the Microsoft table, and it round-trips
		// both bytes the way WideCharToMultiByte(932) does. Found by qa/phase76: the
		// corpus compares every code page against Python's `cp932`, a third
		// implementation of the same Microsoft table.
		case 932:  return "CP932";
		case 949:  return "CP949";
		case 51949: return "EUC-KR";
		// CP874, not TIS-620 — the same lesson as CP932 below. TIS-620 leaves 0x80-0x97
		// undefined and iconv's TIS-620 refuses the Thai characters Windows puts there;
		// Windows code page 874 defines them, and iconv's CP874 is that table.
		case 874:  return "CP874";
		case 10007: return "MACCYRILLIC";
		case 21866: return "KOI8-U";
		case 20866: return "KOI8-R";
		case 65001: return "UTF-8";
		default: return nullptr;
	}
}

namespace
{

// One strict iconv pass. Returns true when the whole input converted;
// otherwise false with consumed-input/output-progress reported.
// `capFactor` bounds the output growth: worst case is 3 output bytes per
// input byte for →UTF-8 (GB18030 4-byte sequences map to ≤ 3 UTF-8 bytes),
// 4 for UTF-8→UTF-32 (ASCII 1 -> 4) and 1 for UTF-32→code page (a 4-byte
// code point maps to at most 4 target bytes, GB18030).
bool iconvPass(iconv_t cd, const char* in, size_t inLen, std::string& out,
               size_t* consumedOut, int capFactor = 3)
{
	size_t cap = inLen * static_cast<size_t>(capFactor) + 8;
	out.resize(out.size() + cap);
	size_t outPos = out.size() - cap;

	char* inPtr = const_cast<char*>(in);
	size_t inLeft = inLen;
	char* outPtr = &out[outPos];
	size_t outLeft = cap;

	const size_t r = iconv(cd, &inPtr, &inLeft, &outPtr, &outLeft);
	const size_t consumed = inLen - inLeft;
	if (consumedOut)
		*consumedOut = consumed;
	out.resize(outPos + (cap - outLeft));
	return r != static_cast<size_t>(-1) && inLeft == 0;
}

// Lenient pass (reference: MultiByteToWideChar with flags = 0 — invalid
// bytes become U+FFFD). Converts greedily, replacing each undecodable byte
// with the UTF-8 encoding of U+FFFD.
void iconvLenient(iconv_t cd, const char* in, size_t inLen, std::string& out)
{
	size_t pos = 0;
	while (pos < inLen)
	{
		std::string piece;
		size_t consumed = 0;
		if (iconvPass(cd, in + pos, inLen - pos, piece, &consumed) && !piece.empty())
		{
			out += piece;
			pos += consumed > 0 ? consumed : (inLen - pos);
			continue;
		}
		if (consumed > 0)
		{
			// progress before the failing byte(s)
			out += piece;
			pos += consumed;
			continue;
		}
		// nothing convertible at this offset: one replacement char, skip 1
		out += "\xEF\xBF\xBD";
		++pos;
	}
}

// Lenient UTF-8 -> UTF-32LE (Phase 20 save direction, step 1). Each byte
// iconv cannot decode becomes one U+FFFD — the per-byte replacement
// MultiByteToWideChar(CP_UTF8, flags = 0) performs in the reference's
// char2wchar before wchar2char sees the text.
void utf8ToU32Lenient(iconv_t cd, const char* in, size_t inLen, std::string& out)
{
	size_t pos = 0;
	while (pos < inLen)
	{
		std::string piece;
		size_t consumed = 0;
		if (iconvPass(cd, in + pos, inLen - pos, piece, &consumed, 4) && !piece.empty())
		{
			out += piece;
			pos += consumed > 0 ? consumed : (inLen - pos);
			continue;
		}
		if (consumed > 0)
		{
			out += piece;
			pos += consumed;
			continue;
		}
		// U+FFFD as UTF-32LE (FD FF 00 00), skip the one undecodable byte
		out.push_back(static_cast<char>(0xFD));
		out.push_back(static_cast<char>(0xFF));
		out.push_back('\0');
		out.push_back('\0');
		++pos;
	}
}

// Lenient UTF-32LE -> code page (Phase 20 save direction, step 2). Each
// code point the target cannot represent becomes '?' — the default char
// WideCharToMultiByte(cp, flags = 0) substitutes in the reference's
// wchar2char. '?' (0x3F) is never a lead/continuation byte in the supported
// DBCS codecs (GB18030/BIG5/SHIFT-JIS/CP949 lead bytes are >= 0x81), so the
// substitution can never garble a following sequence. UTF-32LE input is
// always a whole number of code points, so only EILSEQ can stall the pass.
void u32ToCodepageLenient(iconv_t cd, const std::string& u32, std::string& out)
{
	size_t pos = 0;
	while (pos < u32.size())
	{
		std::string piece;
		size_t consumed = 0;
		if (iconvPass(cd, u32.data() + pos, u32.size() - pos, piece, &consumed, 1) && !piece.empty())
		{
			out += piece;
			pos += consumed > 0 ? consumed : (u32.size() - pos);
			continue;
		}
		if (consumed > 0)
		{
			out += piece;
			pos += consumed;
			continue;
		}
		out.push_back('?');	// WideCharToMultiByte default char
		pos += 4;			// one code point
		iconv(cd, nullptr, nullptr, nullptr, nullptr);	// reset shift state
	}
}

} // namespace

const char* WcharMbcsConvertor::encode(unsigned int fromCodepage, unsigned int toCodepage,
                                      const char* txt2Encode, int lenIn,
                                      int* pLenOut, int* pBytesNotProcessed)
{
	_multiByteStr.clear();
	if (pLenOut)
		*pLenOut = 0;
	if (pBytesNotProcessed)
		*pBytesNotProcessed = 0;
	if (!txt2Encode)
		return nullptr;

	const int lenMbcs = lenIn < 0 ? static_cast<int>(strlen(txt2Encode)) : lenIn;
	if (lenMbcs == 0)
		return _multiByteStr.c_str();

	// Reference encode() == char2wchar(from) + wchar2char(to). Two
	// directions are used by reference callers: the load path always targets
	// SC_CP_UTF8 and the save path (FileManager::saveBuffer) always starts
	// from SC_CP_UTF8.
	if (toCodepage != SC_CP_UTF8)
	{
		if (fromCodepage != SC_CP_UTF8)
		{
			// No reference caller converts codepage→codepage; refuse rather
			// than produce wrong bytes.
			return nullptr;
		}

		// ---- Save direction (Phase 20): UTF-8 document bytes -> codepage ----
		// char2wchar CP_UTF8 branch: a cut multi-byte character at the end of
		// the block is left unprocessed (carried to the next block by the
		// saveBuffer chunk loop) and never reaches the output.
		int bytesNotProcessed = 0;
		const int indexOfLastChar = static_cast<int>(Utf8::characterStart(txt2Encode, lenMbcs - 1));
		if (indexOfLastChar != 0 && !Utf8::isValid(txt2Encode + indexOfLastChar, lenMbcs - indexOfLastChar))
			bytesNotProcessed = lenMbcs - indexOfLastChar;
		const size_t usable = static_cast<size_t>(lenMbcs - bytesNotProcessed);

		const char* toName = iconvNameForCodepage(toCodepage);
		iconv_t cdU32 = toName ? iconv_open("UTF-32LE", "UTF-8") : reinterpret_cast<iconv_t>(-1);
		if (cdU32 == reinterpret_cast<iconv_t>(-1))
		{
			// Documented Tier-3 gap (same policy as the load direction):
			// macOS iconv has no codec for this legacy page — pass the
			// UTF-8 bytes through, the closest behavior to Windows' lossy
			// conversion of data no system codec can map.
			_multiByteStr.assign(txt2Encode, usable);
			if (pLenOut)
				*pLenOut = static_cast<int>(_multiByteStr.size());
			if (pBytesNotProcessed)
				*pBytesNotProcessed = bytesNotProcessed;
			return _multiByteStr.c_str();
		}

		std::string u32;
		utf8ToU32Lenient(cdU32, txt2Encode, usable, u32);
		iconv_close(cdU32);

		iconv_t cd = iconv_open(toName, "UTF-32LE");
		if (cd == reinterpret_cast<iconv_t>(-1))
			_multiByteStr.assign(txt2Encode, usable);	// defensive: same passthrough
		else
		{
			std::string out;
			u32ToCodepageLenient(cd, u32, out);
			iconv_close(cd);
			_multiByteStr = std::move(out);
		}

		if (pLenOut)
			*pLenOut = static_cast<int>(_multiByteStr.size());
		if (pBytesNotProcessed)
			*pBytesNotProcessed = bytesNotProcessed;
		return _multiByteStr.c_str();
	}

	if (fromCodepage == SC_CP_UTF8)
	{
		// Reference char2wchar CP_UTF8 branch: a cut multi-byte character at
		// the end of the block is left unprocessed (carried to the next
		// block); everything else passes through.
		int bytesNotProcessed = 0;
		const int indexOfLastChar = static_cast<int>(Utf8::characterStart(txt2Encode, lenMbcs - 1));
		if (indexOfLastChar != 0 && !Utf8::isValid(txt2Encode + indexOfLastChar, lenMbcs - indexOfLastChar))
			bytesNotProcessed = lenMbcs - indexOfLastChar;
		_multiByteStr.assign(txt2Encode, static_cast<size_t>(lenMbcs - bytesNotProcessed));
		if (pLenOut)
			*pLenOut = static_cast<int>(_multiByteStr.size());
		if (pBytesNotProcessed)
			*pBytesNotProcessed = bytesNotProcessed;
		return _multiByteStr.c_str();
	}

	const char* fromName = iconvNameForCodepage(fromCodepage);
	if (!fromName)
	{
		// Documented Tier-3 gap: macOS iconv has no codec for this legacy
		// page — pass the bytes through (Scintilla renders invalid UTF-8
		// bytes as-is, the closest equivalent to Windows' lossy behavior).
		_multiByteStr.assign(txt2Encode, static_cast<size_t>(lenMbcs));
		if (pLenOut)
			*pLenOut = static_cast<int>(_multiByteStr.size());
		return _multiByteStr.c_str();
	}

	iconv_t cd = iconv_open("UTF-8", fromName);
	if (cd == reinterpret_cast<iconv_t>(-1))
	{
		_multiByteStr.assign(txt2Encode, static_cast<size_t>(lenMbcs));
		if (pLenOut)
			*pLenOut = static_cast<int>(_multiByteStr.size());
		return _multiByteStr.c_str();
	}

	// Strict pass over the whole block.
	std::string out;
	bool ok = iconvPass(cd, txt2Encode, static_cast<size_t>(lenMbcs), out, nullptr);

	int bytesNotProcessed = 0;
	if (!ok)
	{
		// Reference char2wchar: MB_ERR_INVALID_CHARS failed → retry without
		// the last byte; success means the block cut a multi-byte character.
		iconv(cd, nullptr, nullptr, nullptr, nullptr);	// reset shift state
		if (lenMbcs > 1 && iconvPass(cd, txt2Encode, static_cast<size_t>(lenMbcs - 1), out, nullptr))
		{
			bytesNotProcessed = 1;
		}
		else
		{
			// Invalid bytes inside the text: lenient conversion
			// (MultiByteToWideChar(flags = 0) replacement semantics).
			iconv(cd, nullptr, nullptr, nullptr, nullptr);
			out.clear();
			iconvLenient(cd, txt2Encode, static_cast<size_t>(lenMbcs), out);
		}
	}
	iconv_close(cd);

	_multiByteStr = std::move(out);
	if (pLenOut)
		*pLenOut = static_cast<int>(_multiByteStr.size());
	if (pBytesNotProcessed)
		*pBytesNotProcessed = bytesNotProcessed;
	return _multiByteStr.c_str();
}
