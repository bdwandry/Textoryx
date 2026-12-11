// NppFinder.h — macOS port of the Finder engine half of
// PowerEditor/src/ScintillaComponent/FindReplaceDlg.{h,cpp} (Phase 25:
// normal + extended search; the regex/replace/mark/Find-in-Files halves
// arrive with Phases 26-28 and extend this file).
//
// The Windows file is one 7400-line class mixing the dialog UI with the
// search engine; the port splits along the same seam the core already uses
// (NppScintillaEditView.h): everything here is dialog-free engine logic
// over the abstract ScintillaEditView view, so the self-test suites run it
// headless while the App-side NppFindDialog owns only the UI and the
// message strings.
//
// Win32 → Cocoa mapping notes (docs/PLATFORM_MAPPING.md):
//   * Searching::convertExtendedToString / readBase / buildSearchFlags /
//     displaySectionCentered — verbatim ports (FindReplaceDlg.cpp:132/225/
//     257; buildSearchFlags is FindReplaceDlg.h:141 inline).
//   * processFindNext — FindReplaceDlg.cpp:3028 verbatim, minus the dialog
//     members: the status-message/focus side effects return as FindStatus
//     so the dialog layer reproduces them (setStatusMessageNotFound,
//     FSEndReached/FSTopReached strip messages — same strings, built by
//     nppBuildNotFoundMessage below).
//   * isSearchUnicodeCharOnAnsi — Tier-4: the ANSI-codepage case cannot
//     exist (the port's documents are always SC_CP_UTF8, Phase 10), so the
//     predicate is the reference's own false branch.
//   * The Win32 combo-box history helpers (addText2Combo/updateCombo/
//     saveComboHistory/fillComboHistory, FindReplaceDlg.cpp:74/496/516/561)
//     become vector<wstring> operations — NSComboBox and the config.xml
//     FindHistory chapter share this one model (top-of-list == index 0).
//
// This file is part of Notepad++ project
// Copyright (C)2021 Don HO <don.h@free.fr>

// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

#pragma once

#include <functional>
#include <string>
#include <vector>

#include "NppBaseTypes.h"
#include "Buffer.h"               // SearchCandidate (Find in Files discovery, Phase 28)
#include "NppScintillaEditView.h"
#include "BoostRegexSearch.h"  // SCFIND_REGEXP_* bits (FindReplaceDlg.h:25 —
                               // verbatim include; the Scintilla 5.6.9 engine
                               // ignores the upper bits, as on Windows — they
                               // matter to the Boost engine, Phase 26/28)

// FindReplaceDlg.h:48 — verbatim (the regex engine signals it in Phase 26;
// kept so the engine's error branch is 1:1 with the reference today).
#define FIND_INVALID_REGULAR_EXPRESSION -2

// FindReplaceDlg.h:52 — verbatim (the ProcessFindAll batch flush size,
// Phase 28).
#define FINDTEMPSTRING_MAXSIZE 1024*1024

// FindReplaceDlg.h:54 — verbatim.
enum DIALOG_TYPE { FIND_DLG, REPLACE_DLG, FINDINFILES_DLG, FINDINPROJECTS_DLG, MARK_DLG };

// FindReplaceDlg.h:64 — the findAllIn(InWhat) scope selector (Phase 28).
enum InWhat { ALL_OPEN_DOCS, FILES_IN_DIR, CURRENT_DOC, CURR_DOC_SELECTION, FILES_IN_PROJECTS };

// FindReplaceDlg.h:56-57 — verbatim.
#define DIR_DOWN true
#define DIR_UP false

// FindReplaceDlg.h:59-62 — verbatim (the two find wrap notifications, then
// the two Replace ones — processReplace's strip messages, :3329/3333).
#define FIND_STATUS_END_REACHED_TEXT L"Find: Reached document end, first occurrence from the top found."
#define FIND_STATUS_TOP_REACHED_TEXT L"Find:  Reached document beginning, first occurrence from the bottom found."
#define FIND_STATUS_REPLACE_END_REACHED_TEXT L"Replace: Reached document end, started from top."
#define FIND_STATUS_REPLACE_TOP_REACHED_TEXT L"Replace: Reached document beginning, started from bottom."

// FindReplaceDlg.h:77-78 — verbatim.
enum SearchIncrementalType { NotIncremental, FirstIncremental, NextIncremental };
enum SearchType { FindNormal, FindExtended, FindRegex };

// FindReplaceDlg.h:235 — verbatim.
enum FindStatus { FSFound, FSNotFound, FSTopReached, FSEndReached, FSMessage, FSNoMessage, FSWarning, FSResetCount };

// FindReplaceDlg.h:237 — verbatim.
enum FindNextType {
	FINDNEXTTYPE_FINDNEXT,
	FINDNEXTTYPE_REPLACENEXT,
	FINDNEXTTYPE_FINDNEXTFORREPLACE
};

// FindReplaceDlg.h:158 — verbatim.
struct FindOption
{
	// In
	bool _isWholeWord = true;
	bool _isMatchCase = true;
	bool _isWrapAround = true;
	bool _whichDirection = DIR_DOWN;
	SearchIncrementalType _incrementalType = NotIncremental;
	SearchType _searchType = FindNormal;
	bool _doPurge = false;
	bool _doMarkLine = false;
	bool _isInSelection = false;
	std::wstring _str2Search;
	std::wstring _str4Replace;
	std::wstring _filters;
	std::wstring _directory;
	bool _isRecursive = true;
	bool _isInHiddenDir = false;
	bool _isProjectPanel_1 = false;
	bool _isProjectPanel_2 = false;
	bool _isProjectPanel_3 = false;
	bool _dotMatchesNewline = false;
	bool _isMatchLineNumber = false; // always false for main search

	// Out
	bool _regexEmptyStringFound = false; // used only for status bar tooltip display on countAll & markAll operations
};

// FindReplaceDlg.h:113 — MatchPosition (the found range out-parameter),
// verbatim: intptr_t with -1 defaults so callers can tell "no match" from
// a match at position 0 (the incremental bar's nth/total lookup).
struct MatchPosition
{
	intptr_t start = -1;
	intptr_t end = -1;
};

// FindReplaceDlg.h:83 — ProcessOperation, verbatim. Phase 26 drives
// ProcessReplaceAll + ProcessCountAll, Phase 27 ProcessMarkAll (Mark tab) +
// ProcessMarkAll_IncSearch (incremental search bar); the FindAll/HighLightAll/
// FindInFinder branches land with their phases (28 the result panel) — they
// currently fall through the engine's default case exactly like the
// reference's unknown-operation path (return).
enum ProcessOperation { ProcessFindAll, ProcessReplaceAll, ProcessCountAll, ProcessMarkAll, ProcessHighLightAll, ProcessMarkAll_IncSearch, ProcessMarkAllExt, ProcessFindInFinder };

// FindReplaceDlg.h:243 — FindReplaceInfo, verbatim (the scan range pair
// processRange advances during replacement).
struct FindReplaceInfo
{
	const wchar_t *_txt2find = nullptr;
	const wchar_t *_txt2replace = nullptr;
	intptr_t _startRange = -1;
	intptr_t _endRange = -1;
};

// FindReplaceDlg.h:66 — FoundInfo, verbatim (one hit line in the Search
// Result panel: the document ranges of every hit on that line, the 1-based
// document line number, the file path).
struct FoundInfo {
	FoundInfo(intptr_t start, intptr_t end, size_t lineNumber, const wchar_t *fullPath)
		: _lineNumber(lineNumber), _fullPath(fullPath) {
		_ranges.push_back(std::pair<intptr_t, intptr_t>(start, end));
	}
	std::vector<std::pair<intptr_t, intptr_t>> _ranges;
	size_t _lineNumber = 0;
	std::wstring _fullPath;
};

// FindReplaceDlg.cpp:3622+/3873+ — the ProcessFindAll output sink (Phase 28).
// The reference's processRange calls the static FindReplaceDlg::_pFinder
// directly; the port keeps the engine headless behind this interface, which
// the App-side NppSearchResultWindow implements (and the self-test suite
// mocks). The three writers mirror the Finder methods verbatim; addText is
// the reference's setFinderReadOnly(false) + SCI_ADDTEXT + (true) pair
// (the >1 MiB batch flush and the loop tail).
struct NppFinderSink
{
	virtual ~NppFinderSink() = default;
	// Finder::addFileNameTitle (FindReplaceDlg.cpp:5942) — "  <path>\r\n".
	virtual void addFileNameTitle(const wchar_t* fileName) = 0;
	// Finder::foundLine (:6046) — returns the UTF-8 bytes to append
	// (empty when the hit merges into the previous entry).
	virtual std::string foundLine(const FoundInfo& fi, const SearchResultMarkingLine& miLine,
	                              const wchar_t* foundline, size_t foundLineLen, size_t totalLineNumber) = 0;
	// Finder::addFileHitCount (:5958) — " (N hits)" into the file header.
	virtual void addFileHitCount(int count) = 0;
	// The read-only-off + SCI_ADDTEXT + read-only-on batch write.
	virtual void addText(const char* utf8, size_t len) = 0;
};

// FindReplaceDlg.cpp:787 — the ProcessFindInFinder line gate (Phase 29).
// The reference calls Finder::canFind directly on the source Finder; the
// port keeps the engine headless behind this interface, implemented by the
// App-side NppSearchResultWindow of the source panel (and mocked by the
// suite). "Search only in found lines": a hit is processed only when its
// document line is one of the source results for the same file; the
// indexToStartFrom cursor advances monotonically per file, exactly like
// the reference's per-processRange-call indexBuffer.
struct NppFinderGate
{
	virtual ~NppFinderGate() = default;
	virtual bool canFind(const wchar_t* fileName, size_t lineNumber, size_t* indexToStartFrom) const = 0;
};

// FindReplaceDlg.cpp:3397/3478 — the engine halves of processAll/process-
// Range (Count/Replace All loops). PORT deviation (documented): the view is
// an explicit parameter instead of the dialog's `_ppEditView` double
// pointer — replaceInOpenedFiles (Notepad_plus.cpp:1321) swaps that pointer
// to the scratch view on Windows; the port passes the scratch view here.
// The read-only strip message, the doc-modified UI notification and the
// in-selection checkbox uncheck stay on the dialog/dispatcher side; the
// engine keeps the notification-mask save/restore, the scope arithmetic,
// the loop, the in-selection re-selection + scroll and the
// setModifiedStatus(true) tail verbatim. Returns the processed count or
// FIND_INVALID_REGULAR_EXPRESSION.
int nppProcessAll(ScintillaEditView * pEditView, ProcessOperation op, FindOption * pOptions,
                  bool isEntire, std::vector<MatchPosition> * pMatches = nullptr,
                  NppFinderSink * pFinder = nullptr, const wchar_t * pFileName = nullptr,
                  int colourStyleID = -1, const NppFinderGate * pSourceGate = nullptr);
int nppProcessRange(ScintillaEditView * pEditView, ProcessOperation op, FindReplaceInfo & findReplaceInfo,
                    FindOption * pOptions, std::vector<MatchPosition> * pMatches = nullptr,
                    NppFinderSink * pFinder = nullptr, const wchar_t * pFileName = nullptr,
                    int colourStyleID = -1, const NppFinderGate * pSourceGate = nullptr);

// FindReplaceDlg.cpp:4928 clearMarks — the Mark-tab purge (also run by
// ProcessMarkAll when _doPurge is on): in selection → INDICATORCLEARRANGE
// over the selection (+ MARK_BOOKMARK line deletes when _doMarkLine), else
// whole-document clear (+ MARKERDELETEALL). PORT deviation (documented): the
// reference's trailing setStatusbarMessage(L"", FSNoMessage) stays on the
// dialog side (the strip is UI state).
void nppClearMarks(ScintillaEditView * pEditView, const FindOption & opt);

// FindReplaceDlg.cpp:4570 setStatusbarMessageWithRegExprErr — the invalid
// regex error text. Windows routes SCI_GETBOOSTREGEXERRMSG through
// Notepad++'s own addition to the Win32 layer (ScintillaWin.cxx:2264, a
// SCI_GETTEXT-style copy of the Boost engine's global g_exceptionMessage,
// BoostRegExSearch.cxx:274). The port has no Win32 message hop — it reads
// the same global directly (Tier-2, identical data; the BoostRegexLib link
// provides it). Empty string when the last regex search compiled fine.
std::string nppGetBoostRegexErrMsg();

// FindReplaceDlg.h:138 — the Searching statics, verbatim semantics.
class Searching
{
public:
	// FindReplaceDlg.cpp:132 — extended-mode escape expansion (\r \n \0 \t
	// \\ \b## \o### \d### \x## \u####), verbatim. Returns the new length.
	static int convertExtendedToString(const wchar_t * query, wchar_t * result, int length);

	// FindReplaceDlg.cpp:225 — verbatim.
	static bool readBase(const wchar_t * str, int * value, int base, int size);

	// FindReplaceDlg.h:141 — verbatim (Phase 26 lands the regex bits live).
	static int buildSearchFlags(const FindOption * option) {
		return	(option->_isWholeWord ? SCFIND_WHOLEWORD : 0) |
				(option->_isMatchCase ? SCFIND_MATCHCASE : 0) |
				(option->_searchType == FindRegex ? SCFIND_REGEXP|SCFIND_POSIX : 0) |
				((option->_searchType == FindRegex && option->_dotMatchesNewline) ? SCFIND_REGEXP_DOTMATCHESNL : 0);
	}

	// FindReplaceDlg.cpp:257 — scroll the match into view (centered) and
	// select it, verbatim over the view seam.
	static void displaySectionCentered(size_t posStart, size_t posEnd, ScintillaEditView * pEditView, bool isDownwards = true);
};

// FindReplaceDlg.cpp:3028 — the engine half of processFindNext (the dialog
// half is NppFindDialog). Verbatim structure: target from the selection
// edge, SCI_SETSEARCHFLAGS + searchInTarget, wrap-around second pass with
// FSEndReached/FSTopReached, zero-length-match calltip, displaySection-
// Centered on success. NotIncremental + not-found messages return as
// FSNotFound for the caller (the dialog reproduces setStatusMessageNotFound
// + the focus move with nppBuildNotFoundMessage below).
bool processFindNext(ScintillaEditView * pEditView, const wchar_t* txt2find,
	const FindOption* pOptions, FindStatus* oFindStatus,
	FindNextType findNextType = FINDNEXTTYPE_FINDNEXT, MatchPosition* pMatch = nullptr);

// FindReplaceDlg.cpp:3253 isSearchUnicodeCharOnAnsi — Tier-4: the port's
// documents are always SC_CP_UTF8 (Phase 10), so the CP_ACP branch that
// could return true is unreachable; the reference's false branch stands.
inline bool nppIsSearchUnicodeCharOnAnsi(ScintillaEditView * /*pEditView*/, const wchar_t* /*text*/)
{
	return false;
}

// ---- status-bar message builders (FindReplaceDlg.cpp:2640/4586/2656) -----

// FindReplaceDlg.cpp:2656 — scope suffix ("in selected text" / "in entire
// file" / "from start-of-file to caret" / "from caret to end-of-file").
std::wstring nppGetScopeInfoForStatusBar(const FindOption *pFindOpt);

// FindReplaceDlg.cpp:4586 — "Find: Can't find the text "X"" + "&" escaping
// + 32-char truncation + scope suffix; the pebkac hint (the reference's
// tooltip, shown when !isTheMostLaxMode) is appended after the message the
// same way the reference's tooltip carries it.
std::wstring nppBuildNotFoundMessage(const std::wstring& textNotFound, const FindOption* pFindOpt);

// The dialog's own "not found" tooltip/reason line (FindReplaceDlg.cpp:71
// noFoundPotentialReason), shown only when the options are stricter than
// the most lax mode (wrap on, case off, whole-word off).
std::wstring nppBuildNotFoundReason(const FindOption& dialogOptions);

// ---- combo history model (FindReplaceDlg.cpp:74/496/516/561/523) ---------
// The reference drives these through CB_* messages; the port keeps the
// list as a vector (index 0 = top) so the engine, NSComboBox and the
// config.xml FindHistory chapter share one model with identical order.

// addText2Combo — verbatim semantics: empty text is a no-op; an existing
// exact match is removed first; the text becomes the top item.
void nppAddText2History(std::vector<std::wstring>& items, const std::wstring& txt2add);

// updateCombo — "add what's currently shown" (FindReplaceDlg.cpp:567).
void nppUpdateComboHistory(std::vector<std::wstring>& items, const std::wstring& currentText);

// saveComboHistory (FindReplaceDlg.cpp:516) — snapshot the list for config
// persistence: empty current text is pushed first when saveEmpty; the
// result is capped at maxcount entries.
std::vector<std::wstring> nppSaveComboHistory(const std::vector<std::wstring>& items,
                                              int maxcount, const std::wstring& currentText, bool saveEmpty);

// fillComboHistory (FindReplaceDlg.cpp:496) — seed the list from a loaded
// history: the reference adds the saved strings bottom-up (rbegin→rend,
// each inserted at top), landing the saved order back with strings[0] on
// top, then clears the edit field when the top entry is the empty string
// (the saveEmpty case). Returns the text the combo should display.
std::wstring nppFillComboHistory(std::vector<std::wstring>& items, const std::vector<std::wstring>& strings);

// ---------------------------------------------------------------------------
// Phase 28 — Find in Files file discovery (Notepad_plus.cpp:1946-1998).
// ---------------------------------------------------------------------------

// Notepad_plus.cpp:1946 getMatchedFileNames — the recursive scan, verbatim
// control flow. Tier-3 mapping (PLATFORM_MAPPING): FindFirstFile/FindNextFile
// → opendir/readdir; FILE_ATTRIBUTE_DIRECTORY → stat() S_ISDIR (stat follows
// symlinks — Windows resolves reparse points during path enumeration too, so
// the reference recurses into linked dirs as well); FILE_ATTRIBUTE_HIDDEN →
// the dot-prefixed-name convention (the reference consults the attribute only
// for DIRECTORIES — hidden files are never skipped, kept). "." / ".." skip
// verbatim. Unreadable dir == INVALID_HANDLE_VALUE == skip.
// `progress` stands in for the reference's MatchedFileNameProgress (20 Hz
// throttled UI + cancel, Notepad_plus.cpp:1902-1933): called per entry,
// returning false stops the enumeration. nullptr = headless.
// `dir` must end with the path separator (the dialog appends it, :2461-2464).
using NppMatchedFileNameProgress = std::function<bool(const wchar_t* dir, int nbFound)>;
void nppGetMatchedFileNames(const wchar_t* dir, size_t level, const std::vector<std::wstring>& patterns,
                            std::vector<SearchCandidate>& fileNames, bool isRecursive, bool isInHiddenDir,
                            const NppMatchedFileNameProgress& progress = nullptr);

// ---------------------------------------------------------------------------
// Phase 29 — Find Characters in Range (FindCharsInRange.cpp:166-220)
// ---------------------------------------------------------------------------

// FindCharsInRangeDlg::findCharInRange — the byte-range scan, verbatim:
// the reference matches RAW BYTES (unsigned char 0–255) of the document
// text, so on the port's always-UTF-8 documents Non-ASCII (128–255) hits
// any byte of a multi-byte character — exactly what the reference does on
// a UTF-8 document too (Tier-4 note for the old ANSI codepages).
// `startPos` = SCI_GETCURRENTPOS (the -1 == "from the start/end" and
// "beyond docLen" rules kept). Returns the found byte position, or -1
// (the reference's false); the ENSUREVISIBLE/GOTOPOS/SETSEL navigation
// stays on the dialog side.
intptr_t nppFindCharInRange(const char* content, size_t totalSize, intptr_t startPos,
                            unsigned char beginRange, unsigned char endRange,
                            bool directionDown, bool wrap);
