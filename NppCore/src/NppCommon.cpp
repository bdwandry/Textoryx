// NppCommon.cpp — see NppCommon.h. Bodies copied verbatim from
// PowerEditor/src/MISC/Common/Common.cpp (GPL-3.0) where the Windows
// original is platform-independent; documented native ports otherwise.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppCommon.h"

#include "NppBaseTypes.h"  // _wcsicmp (isInList, Common.cpp:337 _wcsicmp)
#include "NppFileStatus.h" // nppDoesFileExist (getFileContent, Common.cpp:86)
#include <cstdio>          // fopen/fread/fclose (getFileContent, Common.cpp:99-127)
#include <cstring>         // strlen (writeFileContent, Common.cpp:176)
#include <algorithm>       // std::transform (stringToUpper, Common.cpp:813)
#include <cwchar>
#include <cerrno>
#include <stdexcept>
#include <string_view>
#include <sstream>   // commafyInt (Common.cpp:74 std::wstringstream)
#include <locale>    // getSysLocale std::locale("") (Common.cpp:941)
#include <cwctype>   // std::towlower (nppPathMatchSpec case folding)

#include <xlocale.h>   // wcstod_l (stodLocale)

#include <fcntl.h>
#include <unistd.h>
#include <limits.h>  // PATH_MAX (nppIsUnsupportedFileName)
#include <cstdlib>   // free (getcwd(nullptr, 0) in nppGetFullPathName)

// Windows Common.cpp:1551-1571 — verbatim.
int nbDigitsFromNbLines(size_t nbLines)
{
	int nbDigits = 0; // minimum number of digit should be 4
	if (nbLines < 10) nbDigits = 1;
	else if (nbLines < 100) nbDigits = 2;
	else if (nbLines < 1000) nbDigits = 3;
	else if (nbLines < 10000) nbDigits = 4;
	else if (nbLines < 100000) nbDigits = 5;
	else if (nbLines < 1000000) nbDigits = 6;
	else // rare case
	{
		nbDigits = 7;
		nbLines /= 10000000;

		while (nbLines)
		{
			nbLines /= 10;
			++nbDigits;
		}
	}
	return nbDigits;
}

// --- String conversions ------------------------------------------------------
// Windows Common.cpp implements these via WideCharToMultiByte/MultiByteTo-
// WideChar (CP_UTF8). macOS port: UTF-32 (wchar_t) <-> UTF-8, hand-rolled
// (no Win32 codepage machinery). Lone surrogates cannot exist in UTF-32, so
// the conversion is total.

std::wstring string2wstring(const std::string& rString)
{
	std::wstring out;
	out.reserve(rString.size());

	const unsigned char* p = reinterpret_cast<const unsigned char*>(rString.data());
	const unsigned char* end = p + rString.size();
	while (p < end)
	{
		const unsigned char c = *p;
		if (c < 0x80)
		{
			out += static_cast<wchar_t>(c);
			++p;
		}
		else if ((c & 0xE0) == 0xC0 && p + 1 < end)
		{
			const wchar_t cp = ((c & 0x1Fu) << 6) | (p[1] & 0x3Fu);
			out += cp;
			p += 2;
		}
		else if ((c & 0xF0) == 0xE0 && p + 2 < end)
		{
			const wchar_t cp = ((c & 0x0Fu) << 12) | ((p[1] & 0x3Fu) << 6) | (p[2] & 0x3Fu);
			out += cp;
			p += 3;
		}
		else if ((c & 0xF8) == 0xF0 && p + 3 < end)
		{
			const wchar_t cp = ((c & 0x07u) << 18) | ((p[1] & 0x3Fu) << 12) |
			                   ((p[2] & 0x3Fu) << 6) | (p[3] & 0x3Fu);
			out += cp;
			p += 4;
		}
		else
		{
			++p; // skip malformed byte (Windows WideCharToMultiByte drops invalid
			     // sequences with WC_ERR_INVALID_CHARS unset)
		}
	}
	return out;
}

std::string wstring2string(const std::wstring& rwString)
{
	std::string out;
	out.reserve(rwString.size());

	for (const wchar_t wc : rwString)
	{
		const unsigned int cp = static_cast<unsigned int>(wc);
		if (cp < 0x80)
		{
			out += static_cast<char>(cp);
		}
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

// --- Common.cpp:1538-1548 — verbatim ------------------------------------------
void trim(std::wstring& str)
{
	std::wstring::size_type pos = str.find_last_not_of(' ');

	if (pos != std::wstring::npos)
	{
		str.erase(pos + 1);
		pos = str.find_first_not_of(' ');
		if (pos != std::wstring::npos) str.erase(0, pos);
	}
	else str.erase(str.begin(), str.end());
}

// Common.cpp:811-816 — stringToUpper. The reference's
// std::toupper(ch, getSysLocale()) is the same transform over std::towupper
// for the ASCII range the function-list filter runs on (see the header note).
std::wstring stringToUpper(std::wstring strToConvert)
{
	std::transform(strToConvert.begin(), strToConvert.end(), strToConvert.begin(),
		[](auto ch) { return std::towupper(ch); });
	return strToConvert;
}

// Common.cpp:818-823 — stringToLower. Same Tier-2 mapping as stringToUpper
// above (std::towlower for the locale-taking form). The Shortcut Editor's
// filter (ShortcutMapper.cpp:228/241-242) is the caller.
std::wstring stringToLower(std::wstring strToConvert)
{
	std::transform(strToConvert.begin(), strToConvert.end(), strToConvert.begin(),
		[](auto ch) { return std::towlower(ch); });
	return strToConvert;
}

// --- Path helpers --------------------------------------------------------------

// Common.h:136 (pathAppend) — Windows version joins with '\\' and collapses
// duplicate separators; macOS port joins with '/' (documented Tier-3).
std::wstring pathAppend(std::wstring& strDest, const std::wstring& str2append)
{
	if (!strDest.empty() && strDest.back() != L'/')
		strDest += L'/';
	strDest += str2append;
	return strDest;
}

// shlwapi PathFindFileNameW — the file name starts after the last separator.
// Returns a pointer INSIDE path (the Windows contract Buffer relies on:
// `_fileName` points into `_fullPathName`).
const wchar_t* nppPathFindFileName(const std::wstring& path)
{
	const size_t sep = path.find_last_of(L'/');
	return path.c_str() + (sep == std::wstring::npos ? 0 : sep + 1);
}

// shlwapi PathFindExtensionW — last '.' within the file-name part, or the
// terminating NUL when the file name has no extension.
const wchar_t* nppPathFindExtension(const std::wstring& path)
{
	const wchar_t* fn = nppPathFindFileName(path);
	const wchar_t* dot = nullptr;
	for (const wchar_t* p = fn; *p; ++p)
	{
		if (*p == L'.')
			dot = p;
	}
	return dot ? dot : fn + wcslen(fn);
}

bool nppPathIsNetworkPath(const std::wstring&)
{
	// See NppCommon.h: macOS has no UNC/mapped-drive concept to test.
	return false;
}

// shlwapi PathCompactPathExW — Windows yields e.g. "..longname.txt" fitting
// cchMax characters (NUL included, so the result string is at most cchMax-1
// chars — the contract Buffer relies on via `resize(labelLen + 1)` buffers).
// Windows truncates by pixel width; the port truncates by character count
// (documented Tier-3; the caller-visible contract holds). Returns false when
// compaction is impossible (cchMax < 3).
bool nppPathCompactPathEx(std::wstring& pszDest, const std::wstring& pszSrc, size_t cchMax)
{
	if (cchMax < 3)
		return false;

	if (pszSrc.size() + 1 <= cchMax)
	{
		pszDest = pszSrc;
		return true;
	}

	static constexpr std::wstring_view ellipsis = L".."; // Windows uses ".." (2 chars)
	const size_t keep = (cchMax - 1) - ellipsis.size();  // display budget minus the ellipsis
	pszDest = std::wstring(ellipsis) + pszSrc.substr(pszSrc.size() - keep);
	return true;
}

// --- writeLog (Common.cpp:190) — POSIX port -----------------------------------
void writeLog(const wchar_t* logFileName, const char* log2write)
{
	const std::string path = wstring2string(logFileName);
	const int fd = ::open(path.c_str(), O_WRONLY | O_APPEND | O_CREAT, 0644);
	if (fd < 0)
		return;

	std::string line(log2write);
	line += '\n'; // Windows writes "\r\n"; POSIX text convention "\n" (documented)
	::write(fd, line.data(), line.size());
	::close(fd);
}

// --- stringSplit / stringJoin (Common.cpp, verbatim bodies) ------------------
void stringSplit(const std::wstring& input, const std::wstring& delimiter, std::vector<std::wstring>& output)
{
	size_t start = 0U;
	size_t end = input.find(delimiter);
	const size_t delimiterLength = delimiter.length();
	while (end != std::wstring::npos)
	{
		output.push_back(input.substr(start, end - start));
		start = end + delimiterLength;
		end = input.find(delimiter, start);
	}
	output.push_back(input.substr(start, end));
}

// Common.cpp:853-880 — str2numberVector, verbatim (including the two
// accept-everything cases falling through to the same "do nothing" branch and
// the "Don't treat empty string and the number greater than 9999" rule that
// silently drops a 5+ digit token instead of failing the whole string).
bool str2numberVector(std::wstring str2convert, std::vector<size_t>& numVect)
{
	numVect.clear();

	for (auto i : str2convert)
	{
		switch (i)
		{
		case ' ':
		case '0': case '1':	case '2': case '3':	case '4':
		case '5': case '6':	case '7': case '8':	case '9':
		{
			// correct. do nothing
		}
		break;

		default:
			return false;
		}
	}

	std::vector<std::wstring> v;
	stringSplit(str2convert, L" ", v);
	for (const auto& i : v)
	{
		// Don't treat empty string and the number greater than 9999
		if (!i.empty() && i.length() < 5)
		{
			numVect.push_back(std::stoi(i));
		}
	}
	return true;
}

// Common.cpp — tokenizeString, verbatim (the "vector is created on the stack
// and copied on return" comment included).
std::vector<std::wstring> nppTokenizeString(const std::wstring & tokenString, const char delim)
{
	//Vector is created on stack and copied on return
	std::vector<std::wstring> tokens;

	// Skip delimiters at beginning.
	std::wstring::size_type lastPos = tokenString.find_first_not_of(delim, 0);
	// Find first "non-delimiter".
	std::wstring::size_type pos     = tokenString.find_first_of(delim, lastPos);

	while (pos != std::wstring::npos || lastPos != std::wstring::npos)
	{
		// Found a token, add it to the vector.
		tokens.push_back(tokenString.substr(lastPos, pos - lastPos));
		// Skip delimiters.  Note the "not_of"
		lastPos = tokenString.find_first_not_of(delim, pos);
		// Find next "non-delimiter"
		pos = tokenString.find_first_of(delim, lastPos);
	}

	return tokens;
}

void stringJoin(const std::vector<std::wstring>& strings, const std::wstring& separator, std::wstring& joinedString)
{
	size_t length = strings.size();
	for (size_t i = 0; i < length; ++i)
	{
		joinedString += strings.at(i);
		if (i != length - 1)
		{
			joinedString += separator;
		}
	}
}

// --- pathRemoveFileSpec (Common.cpp:135) — POSIX '/' adaptation --------------
std::wstring pathRemoveFileSpec(std::wstring& path)
{
	std::wstring::size_type lastSeparator = path.find_last_of(L'/');
	if (lastSeparator == std::wstring::npos)
	{
		// No directory component — the "directory" of a bare name is empty.
		path.erase();
	}
	else if (lastSeparator == 0)
	{
		// "/x" lives in the root — keep "/" (Windows: "\x" -> "\")
		path.erase(1);
	}
	else
	{
		path.erase(lastSeparator);
	}
	return path;
}

// --- nppGetFullPathName — Win32 GetFullPathName (lexical, see header) --------
std::wstring nppGetFullPathName(const std::wstring& path)
{
	std::wstring in = path;
	if (in.empty())
		return in;

	if (in[0] != L'/')
	{
		// Relative input resolves against the CWD (Windows: the process CWD,
		// including its drive). getcwd(nullptr, 0) mallocs (POSIX).
		char* cwd = getcwd(nullptr, 0);
		if (cwd)
		{
			in = string2wstring(cwd) + L"/" + in;
			free(cwd);
		}
	}

	// Asked of the string the CWD was folded INTO, not of the caller's argument:
	// GetFullPathName("a.txt") answers "<cwd>\a.txt", so a relative input still
	// produces the leading separator — and a ".." that walked past the root
	// disappears with it. Only a getcwd() failure can leave the string relative.
	const bool leading = in[0] == L'/';

	std::wstring cur;
	std::vector<std::wstring> parts;
	const auto flush = [&cur, &parts, leading]() {
		if (cur == L"..")
		{
			if (!parts.empty() && parts.back() != L"..")
				parts.pop_back();
			else if (!leading)
				parts.push_back(L"..");
			// "/.." above the root collapses to the root (GetFullPathName("/..") == "\\")
		}
		else if (!cur.empty() && cur != L".")
			parts.push_back(cur);
		cur.clear();
	};

	for (const wchar_t c : in)
	{
		if (c == L'/')
			flush();
		else
			cur += c;
	}
	flush();

	std::wstring out = leading ? L"/" : std::wstring();
	for (size_t i = 0; i < parts.size(); ++i)
	{
		if (i != 0)
			out += L'/';
		out += parts[i];
	}
	if (out.empty())
		out = leading ? L"/" : L".";
	return out;
}

// --- nppExpandEnvironmentStringsW — Win32 ExpandEnvironmentStringsW (see
// header for the documented Tier-3 rule set) ---------------------------------
std::wstring nppExpandEnvironmentStringsW(const std::wstring& str)
{
	if (str.empty())
		return str;

	std::wstring out = str;
	if (out[0] == L'~')
	{
		const char* home = ::getenv("HOME");
		if (home)
			out = string2wstring(home) + out.substr(1);
	}

	// $NAME and ${NAME}; a malformed ${ (no closing brace) or an unknown name
	// leaves the reference in place, like the Windows API leaving %MISSING%.
	size_t search = 0;
	while (true)
	{
		const size_t dollar = out.find(L'$', search);
		if (dollar == std::wstring::npos)
			break;

		size_t i = dollar + 1;
		const bool braced = i < out.size() && out[i] == L'{';
		if (braced)
			i++;
		const size_t nameStart = i;
		while (i < out.size())
		{
			const wchar_t c = out[i];
			const bool isNameChar = (c >= L'A' && c <= L'Z') || (c >= L'a' && c <= L'z') ||
			                        (c >= L'0' && c <= L'9') || c == L'_';
			if (!isNameChar)
				break;
			i++;
		}
		std::wstring name = out.substr(nameStart, i - nameStart);
		size_t closeLen = 0;
		if (braced)
		{
			if (i < out.size() && out[i] == L'}')
				closeLen = 1;
			else
				name.clear();	// malformed ${ — treat as no variable
		}

		const char* val = name.empty() ? nullptr : ::getenv(wstring2string(name).c_str());
		if (!val)
		{
			search = i + closeLen;
			continue;
		}
		const std::wstring expanded = string2wstring(val);
		out.replace(dollar, i + closeLen - dollar, expanded);
		search = dollar + expanded.size();
	}
	return out;
}

// --- nppIsUnsupportedFileName — Common.cpp:1771 (see NppCommon.h for the
// documented platform adaptations) --------------------------------------------
bool nppIsUnsupportedFileName(const std::wstring& fileName)
{
	bool isUnsupported = true;

	// Windows caps this at MAX_PATH; APFS/POSIX paths run to PATH_MAX.
	if ((fileName.size() > 0) && (fileName.size() < PATH_MAX))
	{
		// Trailing '.'/' ' and the "\\?\" raw-namespace exception are dropped
		// (NTFS rules, Tier-4). The character scan is kept verbatim.
		bool invalidASCIIChar = false;

		for (size_t pos = 0; pos < fileName.size(); ++pos)
		{
			wchar_t c = fileName.at(pos);
			if (c <= 31)
			{
				invalidASCIIChar = true;
			}
			else
			{
				// as this could be also a complete filename with path and there could be also a globbing used,
				// we tolerate here some other reserved Win32-filename chars: /, \, :, ?, *
				switch (c)
				{
					case '<':
					case '>':
					case '"':
					case '|':
						invalidASCIIChar = true;
						break;
				}
			}

			if (invalidASCIIChar)
				break;
		}

		if (!invalidASCIIChar)
		{
			// The reserved-device-name check (CON/PRN/AUX/NUL/COMn/LPTn) is
			// Tier-4 dropped: those are ordinary APFS file names.
			isUnsupported = false;
		}
	}

	return isUnsupported;
}

// --- stringReplace (Common.cpp:826) — verbatim -------------------------------
std::wstring stringReplace(std::wstring subject, const std::wstring& search, const std::wstring& replace)
{
	size_t pos = 0;
	while ((pos = subject.find(search, pos)) != std::wstring::npos)
	{
		subject.replace(pos, search.length(), replace);
		pos += replace.length();
	}
	return subject;
}

// --- commafyInt (Common.cpp:72-78) — verbatim -------------------------------
// getSysLocale (Common.cpp:936-949) is pure C++ (std::locale("") with a
// classic fallback), so it ports unchanged: the imbued stream applies the
// user locale's thousands separator exactly as the Windows build does.
static const std::locale& getSysLocale()
{
	static const auto systemLocale = []()
	{
		try {
			return std::locale("");
		}
		catch (const std::runtime_error&)
		{
			return std::locale::classic();
		}
	}();
	return systemLocale;
}

std::wstring commafyInt(size_t n)
{
	std::wstringstream ss;
	ss.imbue(getSysLocale());
	ss << n;
	return ss.str();
}

// --- nppPathMatchSpec (shlwapi!PathMatchSpecW replacement, Phase 28) --------
// Classic iterative '*'/'?' wildcard match, case-insensitive, with the
// '*' backtracking position (the linear algorithm of fnmatch internals).
static bool pathMatchOne(const std::wstring& name, const std::wstring& spec)
{
	size_t n = 0, s = 0;
	size_t starPos = std::wstring::npos;
	size_t matchAt = 0;
	while (n < name.size())
	{
		if (s < spec.size() && (spec[s] == L'?' || std::towlower(spec[s]) == std::towlower(name[n])))
		{
			++n; ++s;
		}
		else if (s < spec.size() && spec[s] == L'*')
		{
			starPos = s++;
			matchAt = n;
		}
		else if (starPos != std::wstring::npos)
		{
			s = starPos + 1;
			n = ++matchAt;
		}
		else
		{
			return false;
		}
	}
	while (s < spec.size() && spec[s] == L'*')
		++s;
	return s == spec.size();
}

bool nppPathMatchSpec(const std::wstring& fileName, const std::wstring& spec)
{
	// ';' separates alternatives (PathMatchSpec's list form).
	size_t start = 0;
	for (;;)
	{
		size_t end = spec.find(L';', start);
		const size_t len = (end == std::wstring::npos) ? spec.size() - start : end - start;
		const std::wstring one = spec.substr(start, len);

		// The documented catch-all quirk: "*.*" (and "*") matches ANY name.
		if (one == L"*" || one == L"*.*")
			return true;
		if (pathMatchOne(fileName, one))
			return true;
		// "file.*" also matches the dot-less name "file" (file-dialog
		// behaviour of a trailing ".*" spec).
		if (one.size() >= 2 && one.compare(one.size() - 2, 2, L".*") == 0 &&
		    pathMatchOne(fileName, one.substr(0, one.size() - 2)))
			return true;

		if (end == std::wstring::npos)
			break;
		start = end + 1;
	}
	return false;
}

// --- isInList (Common.cpp:326) — verbatim (Phase 35) ------------------------
// One word of a space-separated list, case-insensitive; the 64-char word
// buffer cap (and its "give up" return) is the reference's, kept verbatim.
bool isInList(const wchar_t* token, const wchar_t* list)
{
	if ((!token) || (!list))
		return false;

	static constexpr size_t wordLen = 64;
	const size_t listLen = std::wcslen(list);

	wchar_t word[wordLen] = { L'\0' };
	size_t i = 0;
	size_t j = 0;

	for (; i <= listLen; ++i)
	{
		if ((list[i] == L' ') || (list[i] == L'\0'))
		{
			if (j != 0)
			{
				word[j] = '\0';
				j = 0;

				if (!_wcsicmp(token, word))
					return true;
			}
		}
		else
		{
			word[j] = list[i];
			++j;

			if (j >= wordLen)
				return false;
		}
	}
	return false;
}

// --- matchInList (Common.cpp:1085) — verbatim -------------------------------
bool matchInList(const wchar_t *fileName, const std::vector<std::wstring> & patterns)
{
	bool is_matched = false;
	for (size_t i = 0, len = patterns.size(); i < len; ++i)
	{
		if (patterns[i].length() > 1 && patterns[i][0] == L'!')
		{
			if (nppPathMatchSpec(fileName, patterns[i].c_str() + 1))
				return false;

			continue;
		}

		if (nppPathMatchSpec(fileName, patterns[i].c_str()))
			is_matched = true;
	}
	return is_matched;
}

// --- matchInExcludeDirList (Common.cpp:1104) — verbatim ---------------------
bool matchInExcludeDirList(const wchar_t* dirName, const std::vector<std::wstring>& patterns, size_t level)
{
	for (size_t i = 0, len = patterns.size(); i < len; ++i)
	{
		size_t patterLen = patterns[i].length();

		if (patterLen > 3 && patterns[i][0] == L'!' && patterns[i][1] == L'+' && patterns[i][2] == L'\\') // check for !+\folderPattern: for all levels - search this pattern recursively
		{
			if (nppPathMatchSpec(dirName, patterns[i].c_str() + 3))
				return true;
		}
		else if (patterLen > 2 && patterns[i][0] == L'!' && patterns[i][1] == L'\\') // check for !\folderPattern: exclusive pattern for only the 1st level
		{
			if (level == 1)
				if (nppPathMatchSpec(dirName, patterns[i].c_str() + 2))
					return true;
		}
	}
	return false;
}

// --- allPatternsAreExclusion (Common.cpp:1125) — verbatim -------------------
bool allPatternsAreExclusion(const std::vector<std::wstring>& patterns)
{
	bool oneInclusionPatternFound = false;
	for (size_t i = 0, len = patterns.size(); i < len; ++i)
	{
		if (patterns[i][0] != L'!')
		{
			oneInclusionPatternFound = true;
			break;
		}
	}
	return !oneInclusionPatternFound;
}

// --- nppUtf8OffsetsToWcharOffsets (Common.cpp:490-530 counterpart) ----------
// MultiByteToWideChar(cp, 0, src, b, NULL, 0) == the number of code points
// the first b UTF-8 bytes produce == the number of sequence starts in
// [0, b) (Scintilla guarantees valid UTF-8 in SC_CP_UTF8 documents).
static intptr_t utf8PrefixWcharLen(const char* utf8, intptr_t b)
{
	intptr_t n = 0;
	for (intptr_t i = 0; i < b; ++i)
		if ((static_cast<unsigned char>(utf8[i]) & 0xC0) != 0x80)
			++n;
	return n;
}

void nppUtf8OffsetsToWcharOffsets(const char* utf8, int utf8Len, intptr_t* mstart, intptr_t* mend)
{
	const intptr_t lenW = utf8PrefixWcharLen(utf8, utf8Len);
	const intptr_t mbcsLen2 = utf8Len;
	if (*mstart < mbcsLen2 && *mend <= mbcsLen2)
	{
		*mstart = utf8PrefixWcharLen(utf8, *mstart);
		*mend = utf8PrefixWcharLen(utf8, *mend);
		if (*mstart >= lenW || *mend > lenW)
		{
			*mstart = 0;
			*mend = 0;
		}
	}
}

// --- nppWcharOffsetsToUtf8Offsets (Common.cpp:556-600 counterpart) ----------
static intptr_t utf8LenOfCodepoint(wchar_t c)
{
	const unsigned int u = static_cast<unsigned int>(c);
	if (u < 0x80) return 1;
	if (u < 0x800) return 2;
	if (u < 0x10000) return 3;
	return 4;
}

static intptr_t wcharPrefixUtf8Len(const wchar_t* w, intptr_t n)
{
	intptr_t bytes = 0;
	for (intptr_t i = 0; i < n; ++i)
		bytes += utf8LenOfCodepoint(w[i]);
	return bytes;
}

void nppWcharOffsetsToUtf8Offsets(const wchar_t* w, int wcharLen, intptr_t* mstart, intptr_t* mend)
{
	const intptr_t lenA = wcharPrefixUtf8Len(w, wcharLen);
	const intptr_t wcharLenIn2 = wcharLen;
	if (*mstart < wcharLenIn2 && *mend < wcharLenIn2)
	{
		*mstart = wcharPrefixUtf8Len(w, *mstart);
		*mend = wcharPrefixUtf8Len(w, *mend);
		if (*mstart >= lenA || *mend > lenA)
		{
			*mstart = 0;
			*mend = 0;
		}
	}
}

// --- stringTakeWhileAdmissable (Common.cpp:901) — verbatim -------------------
std::wstring stringTakeWhileAdmissable(const std::wstring& input, const std::wstring& admissable)
{
	// Find first non-admissable character in "input", and remove everything after it.
	size_t idx = input.find_first_not_of(admissable);
	if (idx == std::wstring::npos)
	{
		return input;
	}
	else
	{
		return input.substr(0, idx);
	}
}

// --- stodLocale (Common.cpp:916) — _wcstod_l → POSIX wcstod_l ---------------
// Copied from the std::stod implementation but locale-explicit, exactly like
// the Windows body (the _locale_t parameter is the POSIX locale_t produced
// by NppLocaleCompat.h's _create_locale; loc 0 → plain wcstod, matching the
// body's __MINGW32__ branch).
double stodLocale(const std::wstring& str, locale_t loc, size_t* idx)
{
	const wchar_t* ptr = str.c_str();
	errno = 0;
	wchar_t* eptr;
	double ans = loc ? ::wcstod_l(ptr, &eptr, loc) : ::wcstod(ptr, &eptr);
	if (ptr == eptr)
		throw std::invalid_argument("invalid stod argument");
	if (errno == ERANGE)
		throw std::out_of_range("stod argument out of range");
	if (idx != nullptr)
		*idx = static_cast<size_t>(eptr - ptr);
	return ans;
}

// Common.cpp:80-128 — getFileContent, verbatim apart from the two Tier-2
// adaptations documented in the header (the open call and the dropped alert).
std::string getFileContent(const wchar_t* file2read, bool* pbFailed)
{
	if (pbFailed)
		*pbFailed = false; // reset

	if (!nppDoesFileExist(file2read))
	{
		if (pbFailed)
			*pbFailed = true;
		return "";
	}

	FILE* fp = fopen(wstring2string(std::wstring(file2read)).c_str(), "rb");
	if (!fp)
	{
		if (pbFailed)
			*pbFailed = true;
		return "";
	}

	static constexpr size_t blockSize = 1024 * 4; // 4K is optimal chunk for memory, cache, disk or network
	char data[blockSize];
	std::string wholeFileContent;
	size_t lenFile = 0;
	try {
		do
		{
			lenFile = fread(data, 1, blockSize, fp);
			if (lenFile == 0) break;
			wholeFileContent.append(data, lenFile);
		} while (lenFile > 0);
	}
	catch ([[maybe_unused]] const std::bad_alloc& ex)
	{
		if (pbFailed)
			*pbFailed = true;
		std::string().swap(wholeFileContent); // to immediately release all the allocated memory
	}
	catch (...)
	{
		if (pbFailed)
			*pbFailed = true;
		std::string().swap(wholeFileContent); // to immediately release all the allocated memory
	}

	fclose(fp);
	return wholeFileContent;
}

// Common.cpp:171-177 — writeFileContent, verbatim in behaviour (open-or-create,
// truncate, write the bytes, close).
void writeFileContent(const wchar_t* file2write, const char* content2write)
{
	FILE* fp = fopen(wstring2string(std::wstring(file2write)).c_str(), "wb");
	if (fp)
	{
		fwrite(content2write, 1, strlen(content2write), fp);
		fclose(fp);
	}
}

// Common.cpp:364-396 — purgeMenuItemString, verbatim (lstrlen → wcslen, the only
// platform-dependent call in it). The 64-character cap and the "cut at the first
// tab, then terminate at the written length" order are the reference's.
std::wstring purgeMenuItemString(const wchar_t* menuItemStr, bool keepAmpersand)
{
	static constexpr size_t cleanedNameLen = 64;
	wchar_t cleanedName[cleanedNameLen] = L"";
	size_t j = 0;
	size_t menuNameLen = wcslen(menuItemStr);
	if (menuNameLen >= cleanedNameLen)
		menuNameLen = cleanedNameLen - 1;

	for (size_t k = 0 ; k < menuNameLen ; ++k)
	{
		if (menuItemStr[k] == '\t')
		{
			cleanedName[k] = 0;
			break;
		}
		else
		{
			if (menuItemStr[k] == '&')
			{
				if (keepAmpersand)
					cleanedName[j++] = menuItemStr[k];
				//else skip
			}
			else
				cleanedName[j++] = menuItemStr[k];
		}
	}

	cleanedName[j] = 0;
	return cleanedName;
}
