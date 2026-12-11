// NppScintillaEditView.h — the abstract editor-view seam NppCore code talks
// to instead of the Windows `ScintillaEditView` concrete class
// (PowerEditor/src/ScintillaComponent/ScintillaEditView.h).
//
// The Windows class is a ~4000-line wrapper around one Scintilla instance
// plus Win32 plumbing; NppCore may not depend on that (no engine/UI code in
// the core). What the *ported core logic* actually uses of it is tiny:
//   • an identity pointer — Buffer::_referees / getPosition(identifier) use
//     ScintillaEditView* purely as a unique per-view key (as on Windows);
//   • message dispatch — FileManager (scratchTilla) and later phases send
//     SCI_* messages through execute(), Windows ScintillaEditView.h:276.
// This header declares exactly that interface. The App layer implements it
// with a thin C++ adapter around NppEditorView (Sources/App), forwarding to
// the vendored Cocoa frontend's -message:withWParam:lParam: — same engine,
// same message numbers, so every ported call site is verbatim.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <algorithm>
#include <cstddef>
#include <cstring>
#include <string>
#include <string_view>
#include <vector>

#include "NppBaseTypes.h"  // sptr_t / uptr_t
#include "NppColors.h"      // COLORREF (setElementColour, Phase 40)
#include "NppCommon.h"     // wstring2string (searchInTarget UTF-8 conversion)
#include "Scintilla.h"     // SCI_* message constants (vendored 5.6.9 include)

// ScintillaEditView.h:239 — URL hotspot indicator number (FileManager::removeHotSpot).
#define URL_INDIC 8

// ScintillaEditView.h:78 + :80-84 — marker/annotation slots ("20 - 18
// reserved for Notepad++ internal used / 17 - 0 free for plugins"). Phase 24
// needs MARK_BOOKMARK in NppCore (FileManager::bufferBookmarkLines /
// addBookmarkLines, the session.xml <Mark> round trip), so the constants
// live on the seam header like the Windows original; NppEditorView.h keeps
// only the App-side additions (FINDDLG_HIGHLIGHT_INDIC).
inline constexpr int NB_FOLDER_STATE = 7;
inline constexpr int MARK_BOOKMARK = 20;
inline constexpr int MARK_HIDELINESBEGIN = 19;
inline constexpr int MARK_HIDELINESEND = 18;

class ScintillaEditView
{
public:
	virtual ~ScintillaEditView() = default;

	// Windows: LRESULT execute(UINT Msg, WPARAM wParam=0, LPARAM lParam=0) const
	// (ScintillaEditView.h:276). The App adapter forwards to the engine.
	virtual sptr_t execute(int Msg, uptr_t wParam = 0, sptr_t lParam = 0) const = 0;

	// WinControls/Window.h:85 — Window base class virtual:
	// `IsWindowVisible(_hSelf)`. Used by FileManager::nextUntitledNewNumber /
	// getBufferFromName (an untitled buffer only occupies its number when a
	// referee view showing it is visible). Port: window visibility of the
	// adapter's NSView (scratchTilla = false, like Windows' hidden scratch).
	virtual bool isVisible() const = 0;

	// ScintillaEditView.h:337 — convenience used by FileManager (verbatim).
	size_t getCurrentDocLen() const {
		return static_cast<size_t>(execute(SCI_GETLENGTH));
	}

	// ScintillaEditView.cpp:4249 notifyHidelineMarkers — the referee callback
	// of Buffer::setHideLineChanged (Buffer.cpp:781): each view showing the
	// buffer hides/shows the section around `location`. The App adapter
	// forwards to NppEditorView -notifyHidelineMarkers:isHide:location:del:;
	// a view without the hide-lines machinery (none today) keeps the empty
	// default, mirroring the Windows `buf != _currentBuffer` early-out.
	virtual void notifyHidelineMarkers(class Buffer * buf, bool isHide, size_t location, bool del) {
		(void)buf; (void)isHide; (void)location; (void)del;
	}

	// Lexilla::CreateLexer(lexerNameID) (ScintillaEditView.h:201 pattern —
	// FileManager::loadFileData/reloadBuffer install the language's lexer on
	// the document being ingested). Lexilla is linked at the App target, so
	// the port routes creation through the view seam: the App adapter (all
	// NppEditorViews) returns Lexilla::CreateLexer(name) — nullptr for the
	// empty name (L_TEXT), exactly like the Windows call.
	virtual void* createLexer(const char* lexerNameID) {
		(void)lexerNameID;
		return nullptr;
	}

	// ScintillaEditView.h:341 getSelection — verbatim (main selection of the
	// active view; Sci_CharacterRangeFull from Scintilla.h). Used by the
	// Phase-25 finder engine (processFindNext's search zone, :3077).
	Sci_CharacterRangeFull getSelection() const {
		Sci_CharacterRangeFull crange{};
		crange.cpMin = execute(SCI_GETSELECTIONSTART);
		crange.cpMax = execute(SCI_GETSELECTIONEND);
		return crange;
	}

	// ScintillaEditView::getCurrentBuffer — the buffer currently attached to
	// this view (the App adapter forwards to its NppEditorView; the scratch
	// view's buffer is switched with setCurrentBuffer during Replace All in
	// Opened Documents, Notepad_plus.cpp:1321 replaceInOpenedFiles).
	virtual class Buffer * getCurrentBuffer() const { return nullptr; }

	// ScintillaEditView.h:651 — setCurrentBuffer (verbatim inline): the loop
	// above parks each buffer on the scratch view so getCurrentBuffer() (and
	// the processRange read-only / setModifiedStatus tail behind it) sees the
	// buffer being processed, "for manually setting the buffer, so
	// notifications can be handled properly" (the reference's comment).
	virtual void setCurrentBuffer(class Buffer * buf2set) { (void)buf2set; }

	// ScintillaEditView.cpp:2905 — searchInTarget(const wchar_t*, ...),
	// verbatim: SETTARGETRANGE + SEARCHINTARGET with the text converted to
	// the document codepage. Tier-2: the port's documents are always
	// SC_CP_UTF8 (Phase 10), so WcharMbcsConvertor::wchar2char(cp) reduces
	// to the UTF-8 conversion; the max(lenOfText2Find, strlen) quirk (the
	// reference guards len < byte-length) is kept.
	intptr_t searchInTarget(const wchar_t* text2Find, size_t lenOfText2Find, size_t fromPos, size_t toPos) const
	{
		execute(SCI_SETTARGETRANGE, fromPos, toPos);

		const std::string text2FindA = wstring2string(std::wstring(text2Find));
		const size_t text2FindALen = text2FindA.length();
		const size_t len = (lenOfText2Find > text2FindALen) ? lenOfText2Find : text2FindALen;
		return execute(SCI_SEARCHINTARGET, len, reinterpret_cast<sptr_t>(text2FindA.c_str()));
	}

	// ScintillaEditView.cpp:2941-2970 — replaceTarget / replaceTargetRegExMode
	// (const wchar_t*, fromTargetPos = -1, toTargetPos = -1), verbatim: the
	// optional target re-set, then SCI_REPLACETARGET / SCI_REPLACETARGETRE
	// with length -1 (NUL-terminated) and the codepage-converted text
	// (Tier-2 UTF-8, same note as searchInTarget). SCI_REPLACETARGETRE runs
	// the substitution through the regex engine's SubstituteByPosition —
	// Phase 26: the Boost engine (BoostRegExSearch.cxx), so $0..$9/\1..\9
	// group references behave exactly like the Windows build.
	intptr_t replaceTarget(const wchar_t* str2replace, intptr_t fromTargetPos = -1, intptr_t toTargetPos = -1) const
	{
		if (fromTargetPos != -1 || toTargetPos != -1)
			execute(SCI_SETTARGETRANGE, fromTargetPos, toTargetPos);

		const std::string str2replaceA = wstring2string(std::wstring(str2replace));
		return execute(SCI_REPLACETARGET, static_cast<uptr_t>(-1), reinterpret_cast<sptr_t>(str2replaceA.c_str()));
	}

	intptr_t replaceTargetRegExMode(const wchar_t* re, intptr_t fromTargetPos = -1, intptr_t toTargetPos = -1) const
	{
		if (fromTargetPos != -1 || toTargetPos != -1)
			execute(SCI_SETTARGETRANGE, fromTargetPos, toTargetPos);

		const std::string reA = wstring2string(std::wstring(re));
		return execute(SCI_REPLACETARGETRE, static_cast<uptr_t>(-1), reinterpret_cast<sptr_t>(reA.c_str()));
	}

	// ScintillaEditView.cpp:2758-2780 — getGenericText(wchar_t*, destlen,
	// start, end, mstart, mend, outLen), the ProcessFindAll result-line
	// extraction (Phase 28). Tier-2 UTF-8 (same note as searchInTarget):
	// the reference reads the bytes then converts via
	// WcharMbcsConvertor::char2wchar(cp, mstart, mend); the port converts
	// the marker offsets with the UTF-8 prefix counter
	// (nppUtf8OffsetsToWcharOffsets) and the text with string2wstring.
	// The reference's truncation (lenW >= destlen -> destlen - 1) and the
	// outLen output are kept verbatim.
	void getGenericText(wchar_t* dest, size_t destlen, size_t start, size_t end,
	                    intptr_t* mstart, intptr_t* mend, intptr_t* outLen = nullptr) const
	{
		size_t nbChar = end - start;
		if (nbChar == 0)
		{
			dest[0] = L'\0';
			return;
		}

		std::string destA(nbChar, '\0');
		Sci_TextRangeFull tr;
		tr.chrg.cpMin = static_cast<Sci_PositionCR>(start);
		tr.chrg.cpMax = static_cast<Sci_PositionCR>(end);
		tr.lpstrText = destA.data();
		execute(SCI_GETTEXTRANGEFULL, 0, reinterpret_cast<sptr_t>(&tr));

		if (mstart && mend)
			nppUtf8OffsetsToWcharOffsets(destA.c_str(), static_cast<int>(nbChar), mstart, mend);

		const std::wstring destW = string2wstring(destA);
		size_t lenW = destW.size();
		if (lenW >= destlen)
			lenW = destlen - 1;
		for (size_t i = 0; i < lenW; ++i)
			dest[i] = destW[i];
		dest[lenW] = L'\0';

		if (outLen)
			*outLen = static_cast<intptr_t>(lenW);
	}

	// ---------------------------------------------------------------------
	// Phase 40 additions — the primitives AutoCompletion.cpp talks to
	// (ScintillaEditView.h:290-348 + .cpp:2717/2899/2941/2977).
	// ---------------------------------------------------------------------

	// ScintillaEditView.cpp:2717-2724 — getText(char*, start, end), verbatim.
	void getText(char* dest, size_t start, size_t end) const
	{
		Sci_TextRangeFull tr{};
		tr.chrg.cpMin = static_cast<Sci_PositionCR>(start);
		tr.chrg.cpMax = static_cast<Sci_PositionCR>(end);
		tr.lpstrText = dest;
		execute(SCI_GETTEXTRANGEFULL, 0, reinterpret_cast<sptr_t>(&tr));
	}

	// ScintillaEditView.cpp:2747-2752 — getGenericText(char*, destlen, start,
	// end), verbatim. Tier-2: strncpy_s(..., _TRUNCATE) has no libc
	// equivalent; the bounded copy below is the same contract (at most
	// destlen - 1 bytes, always NUL-terminated).
	void getGenericText(char* dest, size_t destlen, size_t start, size_t end) const
	{
		std::vector<char> buffer(end - start + 1, '\0');
		getText(buffer.data(), start, end);

		const size_t n = std::min(destlen - 1, strlen(buffer.data()));
		for (size_t i = 0; i < n; ++i)
			dest[i] = buffer[i];
		dest[n] = '\0';
	}

	// ScintillaEditView.h:348-354 — getWordToCurrentPos(char*, strLen),
	// verbatim (the UTF-8 byte length of the word-from-caret run).
	void getWordToCurrentPos(char* str, intptr_t strLen) const
	{
		const auto caretPos = execute(SCI_GETCURRENTPOS);
		const auto startPos = execute(SCI_WORDSTARTPOSITION, caretPos, true);

		str[0] = '\0';
		if ((caretPos - startPos) < strLen)
			getGenericText(str, strLen, startPos, caretPos);
	}

	// ScintillaEditView.cpp:2899-2903 — searchInTarget(const std::string_view&,
	// from, to), verbatim (the byte view goes to the engine untouched — the
	// regex word scan of AutoCompletion::getWordArray depends on it).
	intptr_t searchInTarget(const std::string_view& text2Find, size_t fromPos, size_t toPos) const
	{
		execute(SCI_SETTARGETRANGE, fromPos, toPos);
		return execute(SCI_SEARCHINTARGET, text2Find.length(), reinterpret_cast<sptr_t>(text2Find.data()));
	}

	// ScintillaEditView.cpp:2941-2952 — replaceTarget(const std::string&, ...),
	// the char flavour of the wchar_t one above (Tier-2 UTF-8: the reference
	// converts through WcharMbcsConvertor, the document is always UTF-8).
	intptr_t replaceTarget(const std::string& str2replace, intptr_t fromTargetPos = -1, intptr_t toTargetPos = -1) const
	{
		if (fromTargetPos != -1 || toTargetPos != -1)
			execute(SCI_SETTARGETRANGE, fromTargetPos, toTargetPos);

		return execute(SCI_REPLACETARGET, static_cast<uptr_t>(-1), reinterpret_cast<sptr_t>(str2replace.c_str()));
	}

	// ScintillaEditView.h:697 — setElementColour(element, color | 0xFF000000),
	// verbatim (AutoCompletion::drawAutocomplete's SC_ELEMENT_LIST quartet).
	void setElementColour(int element, COLORREF color) const
	{
		execute(SCI_SETELEMENTCOLOUR, element, color | 0xFF000000);
	}

	// ScintillaEditView.cpp:2975-2979 — showAutoCompletion: SCI_AUTOCSHOW plus
	// the dark-mode list restyle. Tier-3 seam: setDarkAutoCompletion() is the
	// NppDarkMode::setDarkAutoCompletion() hook (Phase 55 — the macOS list
	// colours ride SC_ELEMENT_LIST, which drawAutocomplete already sets).
	virtual void showAutoCompletion(size_t lenEntered, const std::string& list) const
	{
		execute(SCI_AUTOCSHOW, lenEntered, reinterpret_cast<sptr_t>(list.c_str()));
		setDarkAutoCompletion();
	}

	// NppDarkMode::setDarkAutoCompletion() (ScintillaEditView.cpp:3480-3483) =
	// setDarkAutoCompletion(hAutoComplete, hFontmain) = setDarkListView +
	// setDarkTooltips (NppDarkMode.cpp:1200-1206). Tier-1: the appearance switch
	// re-themes the autocomplete list and its tooltips, and the port re-feeds the
	// list's colours through -[NppCommandDispatcher
	// drawAutocompleteColoursFromTheme] (SCI_AUTOCSETFORE/BACK,
	// NppBigSwitch.cpp:2628-2630), so the hook stays empty.
	virtual void setDarkAutoCompletion() const {}

	// ---------------------------------------------------------------------
	// Phase 41 additions — the primitives FunctionListPanel.cpp talks to
	// (ScintillaEditView.h:523 + .cpp:4108).
	// ---------------------------------------------------------------------

	// ScintillaEditView.h:523-525 — scroll(column, line), verbatim.
	void scroll(intptr_t column, intptr_t line)
	{
		execute(SCI_LINESCROLL, column, line);
	}

	// ScintillaEditView.h:506-508 — getCurrentLineNumber, verbatim (the
	// markEntry (:402) caret-line read).
	intptr_t getCurrentLineNumber() const
	{
		return execute(SCI_LINEFROMPOSITION, execute(SCI_GETCURRENTPOS));
	}

	// ScintillaEditView.h:692 — setPositionRestoreNeeded. The flag itself is
	// per-view state (the wrap-mode position restore of ScintillaEditView.cpp
	// :2236-2313), so it lives on the App view; the seam only offers the hook
	// scrollPosToCenter needs, mirroring the reference's first statement.
	virtual void setPositionRestoreNeeded(bool val) { (void)val; }

	// ScintillaEditView.cpp:4108-4126 — scrollPosToCenter(pos), verbatim: the
	// middle-visible-line arithmetic and the SCI_LINESCROLL delta are the
	// reference's, byte for byte.
	void scrollPosToCenter(size_t pos)
	{
		setPositionRestoreNeeded(false);

		execute(SCI_GOTOPOS, pos);
		size_t line = static_cast<size_t>(execute(SCI_LINEFROMPOSITION, pos));

		size_t firstVisibleDisplayLine = static_cast<size_t>(execute(SCI_GETFIRSTVISIBLELINE));
		size_t firstVisibleDocLine = static_cast<size_t>(execute(SCI_DOCLINEFROMVISIBLE, firstVisibleDisplayLine));
		size_t nbLine = static_cast<size_t>(execute(SCI_LINESONSCREEN, firstVisibleDisplayLine));
		size_t lastVisibleDocLine = static_cast<size_t>(execute(SCI_DOCLINEFROMVISIBLE, firstVisibleDisplayLine + nbLine));

		size_t middleLine;
		if (line - firstVisibleDocLine < lastVisibleDocLine - line)
			middleLine = firstVisibleDocLine + nbLine/2;
		else
			middleLine = lastVisibleDocLine -  nbLine/2;
		size_t nbLines2scroll =  line - middleLine;
		scroll(0, static_cast<intptr_t>(nbLines2scroll));
		execute(SCI_ENSUREVISIBLEENFORCEPOLICY, line);
	}

	// ---------------------------------------------------------------------
	// Phase 42 additions — the primitives FunctionCallTip.cpp talks to
	// (ScintillaEditView.h:319 + .cpp:2981-3019).
	// ---------------------------------------------------------------------

	// ScintillaEditView.cpp:3014-3021 — getLine(lineNumber, char*, bufferLen),
	// verbatim: the length guard first (a too small buffer leaves the caller's
	// bytes untouched), then SCI_GETLINE. Tier-2 note kept from the reference:
	// "The buffer is not terminated by a 0 character" (Scintilla docs), which
	// is why FunctionCallTip::getCursorFunction zero-fills its 256-byte line
	// buffer before asking for the line.
	void getLine(size_t lineNumber, char* line, size_t lineBufferLen) const
	{
		// make sure the buffer length is enough to get the whole line
		const size_t lineLen = static_cast<size_t>(execute(SCI_LINELENGTH, lineNumber));
		if (lineLen >= lineBufferLen)
			return;

		execute(SCI_GETLINE, lineNumber, reinterpret_cast<sptr_t>(line));
	}

	// ScintillaEditView.cpp:2981-2984 — showCallTip(startPos, def), verbatim.
	// The \001/\002 highlight markers and the trailing description line inside
	// `def` are Scintilla's calltip protocol; the vendored Cocoa frontend
	// draws the calltip in its own borderless panel window
	// (ScintillaCocoa.mm:1195-1216 CreateCallTipWindow) and routes a click on
	// it to SCN_CALLTIPCLICK (ScintillaCocoa.mm:1182-1187), the same pair of
	// behaviours the Win32 calltip window gives Notepad++.
	// Virtual for the App-side window bookkeeping (the Win32 calltip is a
	// child of the editor window — NppEditorView.mm keeps the macOS calltip
	// panel attached to its editor's window the same way).
	virtual void showCallTip(size_t startPos, const std::string& def) const
	{
		execute(SCI_CALLTIPSHOW, startPos, reinterpret_cast<sptr_t>(def.c_str()));
	}
};
