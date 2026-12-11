// NppCommon.h — small platform-independent helpers, ported from
// PowerEditor/src/MISC/Common/Common.cpp (Windows reference, GPL-3.0).
//
// The Windows Common.cpp is a grab-bag of ~1600 lines; only the functions a
// ported phase needs are copied (verbatim bodies), extend as later phases
// require more.
//
// STRING REPRESENTATION (Phase 8 decision, documented in PLATFORM_MAPPING):
// Windows std::wstring is UTF-16; the port keeps std::wstring/wchar_t
// unchanged in shape, which on macOS is UTF-32. All ported code that merely
// copies/compares/positions strings behaves identically; the conversions
// below bridge UTF-32 <-> UTF-8 at OS boundaries (POSIX APIs, file I/O).
// One semantic difference, documented: a non-BMP character counts as 1 unit
// here vs 2 UTF-16 units on Windows (affects only label-truncation lengths).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <algorithm>
#include <cstddef>
#include <iterator>
#include <locale.h>
#include <string>
#include <unordered_set>
#include <utility>
#include <vector>

// Common.cpp:1551 — decimal digit count of a line count (drives the line
// number margin width, see ScintillaEditView::updateLineNumberWidth).
int nbDigitsFromNbLines(size_t nbLines);

// --- String conversions (Windows Common.h:47-48) ---------------------------
// Windows: WideCharToMultiByte/MultiByteToWideChar with a codepage argument.
// macOS port: the ported call sites only ever use the CP_UTF8 default (the
// parameter is kept for signature parity); UTF-32 wstring <-> UTF-8 string.
std::wstring string2wstring(const std::string& rString);
std::string wstring2string(const std::wstring& rwString);

// --- Common.h:192 / Common.cpp:1538 — trim (verbatim body) ------------------
void trim(std::wstring& str);

// --- Common.h:138 / Common.cpp:811-816 — stringToUpper ----------------------
// The Function List search filter (TreeView::searchLeafRecusivelyAndBuildTree)
// compares upper-cased copies of the leaf label and the typed text. The
// reference uppercases with std::toupper(ch, getSysLocale()); the port uses
// std::towupper — the same ASCII mapping, and the system-locale collation of
// the Windows build only adds precomposed-letter cases the C locale leaves
// alone (Tier-2, docs/PLATFORM_MAPPING.md: the filter is a substring test on
// function names, which are ASCII in every shipped rule file).
std::wstring stringToUpper(std::wstring strToConvert);

// --- Common.h:139 / Common.cpp:818-823 — stringToLower ----------------------
// The Shortcut Editor's filter (ShortcutMapper.cpp:228 + 241-242) lowercases
// both the typed text and the row names before matching. Same Tier-2 mapping as
// stringToUpper above: std::towlower instead of the locale-taking form.
std::wstring stringToLower(std::wstring strToConvert);

// --- Path helpers ------------------------------------------------------------
// Windows: Common.h:136 pathAppend (shlwapi PathAppend semantics, '\\') +
// shlwapi PathFindFileName / PathFindExtension / PathIsNetworkPath /
// PathCompactPathEx. macOS port: '/' separators; POSIX path semantics.

// Common.h:136 — append one path component with a single separator between.
std::wstring pathAppend(std::wstring& strDest, const std::wstring& str2append);

// shlwapi PathFindFileNameW — pointer to the file-name part INSIDE path
// (same pointer-into-buffer contract the Windows code relies on).
const wchar_t* nppPathFindFileName(const std::wstring& path);

// shlwapi PathFindExtensionW — pointer to the last '.' of the FILE NAME part
// (or end-of-string when there is none), matching the Windows contract used
// by Buffer::setFileName (`*ext == '.'` then `ext += 1`).
const wchar_t* nppPathFindExtension(const std::wstring& path);

// shlwapi PathIsNetworkPathW — Windows: UNC / mapped-drive test. macOS has
// no UNC paths; network shares mount under /Volumes like any local volume
// and are not distinguishable by path alone. Documented Tier-3: always
// false (the flag only drives "created time from backup file" niceties and
// the network-issue logging, both inert on macOS).
bool nppPathIsNetworkPath(const std::wstring& path);

// shlwapi PathCompactPathExW — produce a compacted form of pszSrc that fits
// cchMax characters (including NUL), prefixing ellipsis when truncation is
// needed. Windows truncates by *pixel width* of the current font; the port
// truncates by character count (the API contract callers rely on is the
// character budget — documented Tier-3 adaptation). Returns false when
// compaction is impossible (cchMax < 3).
bool nppPathCompactPathEx(std::wstring& pszDest, const std::wstring& pszSrc, size_t cchMax);

// --- Common.h:38 / Common.cpp:190 — writeLog --------------------------------
// Appends `log2write` as one line to the log file at logFileName (UTF-8
// bytes). Windows body uses CreateFileW/SetFilePointerEx/WriteFile; macOS
// port uses POSIX open/write (same append-a-line semantics).
void writeLog(const wchar_t* logFileName, const char* log2write);

// --- Phase 12 (Edit menu line/text operations) ------------------------------

// --- Common.h:141 / Common.cpp — stringSplit / stringJoin (verbatim bodies) --
// Used by the sortLines / removeAnyDuplicateLines ports (line-vector text
// ops of the Edit menu Line Operations commands).
void stringSplit(const std::wstring& input, const std::wstring& delimiter, std::vector<std::wstring>& output);
void stringJoin(const std::vector<std::wstring>& strings, const std::wstring& separator, std::wstring& joinedString);

// Common.h:145 / Common.cpp:853-880 — str2numberVector (verbatim body). The
// vertical-edge column list is its only caller on both platforms: the
// ScintillaPrimaryView chapter's edgeMultiColumnPos attribute
// (Parameters.cpp:7303) and the Preferences ▸ Margins/Border/Edge edit
// (preferenceDlg.cpp:3319), which filters its input to exactly the characters
// this function accepts (EditNumSpaceProc, preferenceDlg.cpp:1865).
bool str2numberVector(std::wstring str2convert, std::vector<size_t>& numVect);

// Common.h:42 / Common.cpp — tokenizeString (verbatim body, npp* prefix like
// the other Common helpers). The Style Configurator's goToSection splits
// "Language:Style" with it (WordStyleDlg.cpp:977).
std::vector<std::wstring> nppTokenizeString(const std::wstring & tokenString, const char delim);

// Common.h:41 / Common.cpp:364-396 — purgeMenuItemString (verbatim): cut a menu
// string at the '\t' that separates the label from its accelerator text, and drop
// the '&' quick keys unless keepAmpersand. Notepad_plus::updateCommandShortcuts
// feeds it the raw menu string it read off the menu (Notepad_plus.cpp:9281), and
// the DynamicMenu/Run-menu name fills use it too (:743, :756).
std::wstring purgeMenuItemString(const wchar_t* menuItemStr, bool keepAmpersand = false);

// --- Common.h:140 / Common.h:144-145 (verbatim bodies, locale part mapped,
// see NppLocaleCompat.h) — helpers of the vendored Sorters.h numeric sorters.
std::wstring stringReplace(std::wstring subject, const std::wstring& search, const std::wstring& replace);
std::wstring stringTakeWhileAdmissable(const std::wstring& input, const std::wstring& admissable);
double stodLocale(const std::wstring& str, locale_t loc, size_t* idx = nullptr);

// --- Common.h:36 / Common.cpp:72-78 — commafyInt (verbatim; getSysLocale's
// std::locale("")+classic fallback is pure C++, so the thousands separator
// follows the user locale exactly like Windows' system-locale stream). The
// Phase-16 status bar formats length/lines/Ln/Col/Sel through it.
std::wstring commafyInt(size_t n);

// --- Common.h:96-98 / Common.cpp:1085-1137 — the Find-in-Files filter
// matchers, verbatim (Phase 28). Their PathMatchSpec (shlwapi) is replaced
// by nppPathMatchSpec below.
bool matchInList(const wchar_t *fileName, const std::vector<std::wstring> & patterns);
bool matchInExcludeDirList(const wchar_t* dirName, const std::vector<std::wstring>& patterns, size_t level);
bool allPatternsAreExclusion(const std::vector<std::wstring>& patterns);

// Common.h:49 / Common.cpp:326 — is `token` one of the space-separated words
// of `list` (case-insensitive, 64-char word cap). Phase 35: the language
// extension lookup (NppParameters::getLangFromExt scans a Lang's
// _defaultExtList with it). _wcsicmp is the port's own (NppBaseTypes.h).
bool isInList(const wchar_t* token, const wchar_t* list);

// --- Common.cpp:490-530 / :556-600 — the WcharMbcsConvertor search-overload
// offset side effects (Phase 28, the ProcessFindAll result-line builder).
// The reference converts the in-line marker offsets through
// MultiByteToWideChar/WideCharToMultiByte with the document code page; the
// port's std::wstring is UTF-32 and documents are always SC_CP_UTF8, so the
// conversions are UTF-8 sequence prefix counts (and vice versa). The
// reference's guards and its out-of-range reset (both offsets -> 0) are
// kept verbatim; when the guard fails the offsets pass through unchanged,
// exactly like the reference (the if simply does not run).
void nppUtf8OffsetsToWcharOffsets(const char* utf8, int utf8Len, intptr_t* mstart, intptr_t* mend);
void nppWcharOffsetsToUtf8Offsets(const wchar_t* w, int wcharLen, intptr_t* mstart, intptr_t* mend);

// --- shlwapi!PathMatchSpecW replacement (Tier-3, the Find-in-Files filter
// grammar). Same observable contract:
//   * ';' separates alternative specs — any match wins (the FiF filters are
//     already whitespace-split by cutString; a ';' survives inside a token).
//   * case-insensitive; '*' = any run, '?' = exactly one character.
//   * "*" and "*.*" match ANY name, including dot-less names (Windows
//     documents this "*.* matches all files" behaviour — fnmatch would
//     require the literal dot, so it is special-cased here).
//   * a spec ending in ".*" also matches the dot-less name ("file.*"
//     matches "file" — the file-dialog behaviour).
//   * 8.3 alternate-name matching: Tier-4 dropped (APFS has no short names).
bool nppPathMatchSpec(const std::wstring& fileName, const std::wstring& spec);

// --- Common.h:166 — vecRemoveDuplicates (verbatim template) -------------------
template<typename T> size_t vecRemoveDuplicates(std::vector<T>& vec, bool isSorted = false, bool canSort = false)
{
	if (!isSorted && canSort)
	{
		std::sort(vec.begin(), vec.end());
		isSorted = true;
	}

	if (isSorted)
	{
		typename std::vector<T>::iterator it;
		it = std::unique(vec.begin(), vec.end());
		vec.resize(std::distance(vec.begin(), it));  // unique() does not shrink the vector
	}
	else
	{
		std::unordered_set<T> seen;
		auto newEnd = std::remove_if(vec.begin(), vec.end(), [&seen](const T& value)
			{
				return !seen.insert(value).second;
			});

		vec.erase(newEnd, vec.end());
	}

	return vec.size();
}

// --- Common.h:135 pathRemoveFileSpec — POSIX adaptation (documented Tier-3) --
// The Windows body splits on L'\\' and keeps drive-letter roots ("C:\x.exe"
// becomes "C:\"); the port splits on L'/' and keeps the root ("/x" becomes
// "/"). Same contract: strip the file component in place, return the
// (modified) directory part.
std::wstring pathRemoveFileSpec(std::wstring& path);

// Win32 GetFullPathName (NppIO.cpp:273 / Buffer.cpp:1019) — POSIX adaptation
// (documented Tier-3): lexical absolute-path normalization only, exactly like
// the Windows API — resolve relative input against the CWD, collapse "." /
// ".." / empty components and trailing separators. No filesystem access and
// no symlink resolution (GetFullPathName is lexical too), which keeps the
// reference's getBufferFromName dedup semantics ("same path string == same
// document"). Windows 8.3 long-path resolution (GetLongPathName) has no
// counterpart — APFS has no short names.
std::wstring nppGetFullPathName(const std::wstring& path);

// Win32 ExpandEnvironmentStringsW — Tier-3 (PLATFORM_MAPPING): the config-value
// / command-line macro expander. Windows expands %NAME% against the process
// environment block; the macOS spelling of the same user intent is a leading ~
// (home) plus $NAME / ${NAME} references, which is what the port expands
// (%NAME% stays literal — no Windows environment syntax on macOS). Unknown
// names are left verbatim, exactly like the Windows API. Parameters.cpp:6886
// (Preferences ▸ Default Directory's _defaultDirExp, Phase 56) is the NppCore
// caller; the App layer's NSString-shaped helper of the same name
// (NppCommandDispatcher.mm, for RunDlg.cpp:220 / NppCommands.cpp:776) applies
// the identical rules to NSString values.
std::wstring nppExpandEnvironmentStringsW(const std::wstring& str);

// Common.cpp:1771 isUnsupportedFileName — Tier-1 port with documented
// platform adaptations (PLATFORM_MAPPING):
//   * MAX_PATH (260) limit -> PATH_MAX (1024): the Windows limit is a
//     Win32-API artifact; APFS allows 1024-byte paths.
//   * trailing '.'/' ' rejection and the raw-namespace ("\\?\") exception:
//     Tier-4 dropped — NTFS forbids those, APFS allows them, and macOS has
//     no raw namespace.
//   * control chars (<= 31) and < > " | are still rejected: NUL is illegal
//     on APFS too, and the rest are part of the Notepad++ filename contract
//     (they sanitize tab labels and command lines alike).
//   * CON/PRN/AUX/NUL/COMn/LPTn reserved-device list: Tier-4 dropped —
//     those names are perfectly ordinary files on APFS.
bool nppIsUnsupportedFileName(const std::wstring& fileName);

// Common.cpp:80-128 — getFileContent: read a whole file as raw bytes. Used by
// the shortcuts.xml integrity check (Parameters.cpp:1692/1706/5100 — the HMAC is
// computed over the file's exact bytes, so this must be a byte read, not a text
// read) and by the "Validate shortcuts.xml" command (NppCommands.cpp:2968).
//
// Tier-2 adaptations (documented in PLATFORM_MAPPING):
//   * `_wfopen(file, L"rb")` -> fopen on the UTF-8 form of the path (macOS has
//     no wide-open; the port's own UTF-32 -> UTF-8 bridge is the same one every
//     other file boundary uses).
//   * the `std::bad_alloc` branch's `MessageBoxW("Notepad++ - getFileContent")`
//     -> dropped: this is the core library, and the caller's HMAC of an empty
//     string never matches the stored one, which is the safe outcome the dialog
//     only explains. Tier-4 (NppCommands.cpp:2968's caller shows the
//     tampered-file box in that case).
std::string getFileContent(const wchar_t* file2read, bool* pbFailed = nullptr);

// Common.cpp:171-177 — writeFileContent: create/truncate and write the given
// bytes (Win32_IO_File's create + writeStr). `NppParameters::generateXmlFromScratch`
// (Parameters.h:2077-2079) is a thin wrapper over it, and that is how the
// shortcuts.xml bootstrap writes SHORTCUT_XML_CONTENT (Parameters.cpp:1688).
// Tier-2: fopen "wb" on the UTF-8 form of the path; a failed open is dropped
// exactly like the reference's `if (file.isOpened())` guard.
void writeFileContent(const wchar_t* file2write, const char* content2write);


