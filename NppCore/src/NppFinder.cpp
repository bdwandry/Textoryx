// NppFinder.cpp — engine port of the FindReplaceDlg.cpp search core
// (Phase 25: normal + extended search). Line references in comments point
// at the Windows FindReplaceDlg.cpp / ScintillaEditView.cpp originals.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#include "NppFinder.h"

#include <algorithm>
#include <array>
#include <cstring>
#include <memory>

#include <dirent.h>     // nppGetMatchedFileNames (Find in Files discovery, Phase 28)
#include <sys/stat.h>   //

#include "NppCommon.h"      // stringReplace, wstring2string
#include "Scintilla.h"
#include "SciLexer.h"       // SCE_UNIVERSAL_FOUND_STYLE(_INC) — Mark tab indicators (Phase 27)
#include "Buffer.h"         // getCurrentBuffer()->isReadOnly()/setModifiedStatus (processAll)

// ---------------------------------------------------------------------------
// Searching — FindReplaceDlg.cpp:132/225/257, verbatim ports.
// ---------------------------------------------------------------------------

// FindReplaceDlg.cpp:132 — verbatim (the [[fallthrough]] into the unknown-
// sequence branch included: an escape with too few digits is emitted as
// literal backslash + character).
int Searching::convertExtendedToString(const wchar_t * query, wchar_t * result, int length)
{	//query may equal to result, since it always gets smaller
	int i = 0, j = 0;
	int charLeft = length;

	while (i < length)
	{	//because the backslash escape quences always reduce the size of the wstring, no overflow checks have to be made for target, assuming parameters are correct
		wchar_t current = query[i];
		--charLeft;
		if (current == '\\' && charLeft)
		{	//possible escape sequence
			++i;
			--charLeft;
			current = query[i];
			switch(current)
			{
				case 'r':
					result[j] = '\r';
					break;
				case 'n':
					result[j] = '\n';
					break;
				case '0':
					result[j] = '\0';
					break;
				case 't':
					result[j] = '\t';
					break;
				case '\\':
					result[j] = '\\';
					break;
				case 'b':
				case 'd':
				case 'o':
				case 'x':
				case 'u':
				{
					int size = 0, base = 0;
					if (current == 'b')
					{	//11111111
						size = 8; base = 2;
					}
					else if (current == 'o')
					{	//377
						size = 3; base = 8;
					}
					else if (current == 'd')
					{	//255
						size = 3; base = 10;
					}
					else if (current == 'x')
					{	//0xFF
						size = 2; base = 16;
					}
					else if (current == 'u')
					{	//0xCDCD
						size = 4; base = 16;
					}

					if (charLeft >= size)
					{
						int res = 0;
						if (Searching::readBase(query+(i+1), &res, base, size))
						{
							result[j] = static_cast<wchar_t>(res);
							i += size;
							break;
						}
					}
					//not enough chars to make parameter, use default method as fallback
					[[fallthrough]];
				}

				default:
				{	//unknown sequence, treat as regular text
					result[j] = '\\';
					++j;
					result[j] = current;
					break;
				}
			}
		}
		else
		{
			result[j] = query[i];
		}
		++i;
		++j;
	}
	result[j] = 0;
	return j;
}

// FindReplaceDlg.cpp:225 — verbatim.
bool Searching::readBase(const wchar_t * str, int * value, int base, int size)
{
	int i = 0, temp = 0;
	*value = 0;
	wchar_t max = '0' + static_cast<wchar_t>(base) - 1;

	while (i < size)
	{
		wchar_t current = str[i];
		if (current >= 'A')
		{
			current &= 0xdf;
			current -= ('A' - '0' - 10);
		}
		else if (current > '9')
			return false;

		if (current >= '0' && current <= max)
		{
			temp *= base;
			temp += (current - '0');
		}
		else
		{
			return false;
		}
		++i;
	}
	*value = temp;
	return true;
}

// FindReplaceDlg.cpp:257 — verbatim over the view seam.
void Searching::displaySectionCentered(size_t posStart, size_t posEnd, ScintillaEditView * pEditView, bool isDownwards)
{
	// Make sure target lines are unfolded
	pEditView->execute(SCI_ENSUREVISIBLE, pEditView->execute(SCI_LINEFROMPOSITION, posStart));
	pEditView->execute(SCI_ENSUREVISIBLE, pEditView->execute(SCI_LINEFROMPOSITION, posEnd));

	// Jump-scroll to center, if current position is out of view
	pEditView->execute(SCI_SETVISIBLEPOLICY, CARET_JUMPS | CARET_EVEN);
	pEditView->execute(SCI_ENSUREVISIBLEENFORCEPOLICY, pEditView->execute(SCI_LINEFROMPOSITION, isDownwards ? posEnd : posStart));
	// When searching up, the beginning of the (possible multiline) result is important, when scrolling down the end
	pEditView->execute(SCI_GOTOPOS, isDownwards ? posEnd : posStart);
	pEditView->execute(SCI_SETVISIBLEPOLICY, CARET_EVEN);
	pEditView->execute(SCI_ENSUREVISIBLEENFORCEPOLICY, pEditView->execute(SCI_LINEFROMPOSITION, isDownwards ? posEnd : posStart));

	// Adjust so that we see the entire match; primarily horizontally
	pEditView->execute(SCI_SCROLLRANGE, posStart, posEnd);

	// make sure won't start/end the selection in the middle of a multibyte character,
	// or in between a CR/LF pair for Windows files
	// (needed for stale search-results where user has made doc edits after the search)
	if (posStart > 0)
	{
		posStart = pEditView->execute(SCI_POSITIONBEFORE, posStart);
		posStart = pEditView->execute(SCI_POSITIONAFTER, posStart);
	}
	if (posEnd > 0)
	{
		posEnd = pEditView->execute(SCI_POSITIONBEFORE, posEnd);
		posEnd = pEditView->execute(SCI_POSITIONAFTER, posEnd);
	}

	// Move cursor to end of result and select result
	pEditView->execute(SCI_GOTOPOS, posEnd);
	pEditView->execute(SCI_SETANCHOR, posStart);

	// Update Scintilla's knowledge about what column the caret is in, so that if user
	// does up/down arrow as first navigation after the search result is selected,
	// the caret doesn't jump to an unexpected column
	pEditView->execute(SCI_CHOOSECARETX);
}

// ---------------------------------------------------------------------------
// processFindNext — FindReplaceDlg.cpp:3028, verbatim structure. The dialog
// side effects (setStatusMessageNotFound + focus, NppParameters macro state)
// return as FindStatus for NppFindDialog; the engine-visible behaviour
// (target, flags, wrap, selection, calltip) is 1:1.
// ---------------------------------------------------------------------------

bool processFindNext(ScintillaEditView * pEditView, const wchar_t* txt2find,
	const FindOption* pOptions, FindStatus* oFindStatus,
	FindNextType findNextType, MatchPosition* pMatch)
{
	if (oFindStatus)
		*oFindStatus = FSFound;

	if (!txt2find || !txt2find[0])
		return false;

	// FindReplaceDlg.cpp:3041 — Tier-4: always false on the port (UTF-8
	// documents only), kept for the reference's control flow.
	if (nppIsSearchUnicodeCharOnAnsi(pEditView, txt2find))
	{
		if (oFindStatus)
			*oFindStatus = FSNotFound;
		return false;
	}

	pEditView->execute(SCI_CALLTIPCANCEL);

	int stringSizeFind = static_cast<int>(std::wcslen(txt2find));
	std::unique_ptr<wchar_t[]> pText = std::make_unique<wchar_t[]>(stringSizeFind + 1);
	std::wcscpy(pText.get(), txt2find);

	if (pOptions->_searchType == FindExtended)
	{
		stringSizeFind = Searching::convertExtendedToString(txt2find, pText.get(), stringSizeFind);
	}

	intptr_t docLength = pEditView->execute(SCI_GETLENGTH);
	Sci_CharacterRangeFull cr = pEditView->getSelection();

	//The search "zone" is relative to the selection, so search happens 'outside'
	intptr_t startPosition = cr.cpMax;
	intptr_t endPosition = docLength;

	if (pOptions->_whichDirection == DIR_UP)
	{
		//When searching upwards, start is the lower part, end the upper, for backwards search
		startPosition = cr.cpMax - 1;
		endPosition = 0;
	}

	if (FirstIncremental == pOptions->_incrementalType)
	{
		// the text to find is modified so use the current position
		startPosition = cr.cpMin;
		endPosition = docLength;

		if (pOptions->_whichDirection == DIR_UP)
		{
			//When searching upwards, start is the lower part, end the upper, for backwards search
			startPosition = cr.cpMax;
			endPosition = 0;
		}
	}
	else if (NextIncremental == pOptions->_incrementalType)
	{
		// text to find is not modified, so use current position +1
		startPosition = cr.cpMin + 1;
		endPosition = docLength;

		if (pOptions->_whichDirection == DIR_UP)
		{
			//When searching upwards, start is the lower part, end the upper, for backwards search
			startPosition = cr.cpMax - 1;
			endPosition = 0;
		}
	}

	int flags = Searching::buildSearchFlags(pOptions);
	switch (findNextType)
	{
		case FINDNEXTTYPE_FINDNEXT:
			flags |= SCFIND_REGEXP_EMPTYMATCH_ALL | SCFIND_REGEXP_SKIPCRLFASONE;
		break;

		case FINDNEXTTYPE_REPLACENEXT:
			flags |= SCFIND_REGEXP_EMPTYMATCH_NOTAFTERMATCH | SCFIND_REGEXP_SKIPCRLFASONE;
			break;

		case FINDNEXTTYPE_FINDNEXTFORREPLACE:
			flags |= SCFIND_REGEXP_EMPTYMATCH_ALL | SCFIND_REGEXP_EMPTYMATCH_ALLOWATSTART | SCFIND_REGEXP_SKIPCRLFASONE;
			break;
	}

	intptr_t start, end;
	intptr_t posFind;

	// Never allow a zero length match in the middle of a line end marker
	if (pEditView->execute(SCI_GETCHARAT, startPosition - 1) == '\r'
		&& pEditView->execute(SCI_GETCHARAT, startPosition) == '\n')
	{
		flags = (flags & ~SCFIND_REGEXP_EMPTYMATCH_MASK) | SCFIND_REGEXP_EMPTYMATCH_NONE;
	}

	pEditView->execute(SCI_SETSEARCHFLAGS, flags);

	posFind = pEditView->searchInTarget(pText.get(), stringSizeFind, startPosition, endPosition);
	if (posFind == -1) //no match found in target, check if a new target should be used
	{
		if (pOptions->_isWrapAround)
		{
			//when wrapping, use the rest of the document (entire document is usable)
			if (pOptions->_whichDirection == DIR_DOWN)
			{
				startPosition = 0;
				endPosition = docLength;
				if (oFindStatus)
					*oFindStatus = FSEndReached;
			}
			else
			{
				startPosition = docLength;
				endPosition = 0;
				if (oFindStatus)
					*oFindStatus = FSTopReached;
			}

			//new target, search again
			posFind = pEditView->searchInTarget(pText.get(), stringSizeFind, startPosition, endPosition);
		}

		if (posFind == -1)
		{ // not found
			if (oFindStatus)
				*oFindStatus = FSNotFound;
			//failed, or failed twice with wrap — the reference composes the
			//"Find: Can't find the text ..." message + focus here; the port
			//returns FSNotFound and the dialog reproduces both (it holds the
			//dialog options the reference uses for the pebkac hint).
			return false;
		}
	}
	else if (posFind == FIND_INVALID_REGULAR_EXPRESSION)
	{ // error — regex engine status (Phase 26); unreachable for normal/extended
		return false;
	}

	start = posFind;
	end = pEditView->execute(SCI_GETTARGETEND);

	// to make sure the found result is visible:
	// prevent recording of absolute positioning commands issued in the process
	// (the reference's STATUSBAR "cleared" message is dialog state — the strip is
	// cleared by the dialog, and so is the macro-record resume below).
	pEditView->execute(SCI_STOPRECORD);
	Searching::displaySectionCentered(start, end, pEditView, pOptions->_whichDirection == DIR_DOWN);
	// Show a calltip for a zero length match
	if (start == end)
	{
		const std::string msg = "^ zero length match";
		pEditView->execute(SCI_CALLTIPSHOW, start, reinterpret_cast<sptr_t>(msg.c_str()));
	}
	// The MacroStatus::RecordInProgress resume (FindReplaceDlg.cpp:3221-3224) is
	// the dialog's — it asks Notepad_plus through NPPM_GETCURRENTMACROSTATUS, so
	// it lives in -[NppFindDialog processFindNext:options:status:findNextType:]
	// right after this function returns (Phase 43).

	if (pMatch)
	{
		pMatch->start = start;
		pMatch->end = end;
	}

	return true;
}

// ---------------------------------------------------------------------------
// processAll / processRange — FindReplaceDlg.cpp:3397/3478 (Phase 26). The
// Count/Replace All scan loop. See the header note for the explicit-view
// port deviation and what stays on the dialog side.
// ---------------------------------------------------------------------------

int nppProcessRange(ScintillaEditView * pEditView, ProcessOperation op, FindReplaceInfo & findReplaceInfo,
                    FindOption * pOptions, std::vector<MatchPosition> * pMatches,
                    NppFinderSink * pFinder, const wchar_t * pFileName,
                    int colourStyleID, const NppFinderGate * pSourceGate)
{
	int nbProcessed = 0;

	if (!pEditView)
		return 0;

	if ((op == ProcessReplaceAll) && pEditView->getCurrentBuffer() && pEditView->getCurrentBuffer()->isReadOnly())
		return nbProcessed;

	if (findReplaceInfo._startRange == findReplaceInfo._endRange)
		return nbProcessed;

	if (!pOptions)
		return nbProcessed;

	const wchar_t* txt2find = pOptions->_str2Search.c_str();
	intptr_t stringSizeFind = static_cast<intptr_t>(std::wcslen(txt2find));
	std::unique_ptr<wchar_t[]> pTextFind = std::make_unique<wchar_t[]>(stringSizeFind + 1);
	std::wcscpy(pTextFind.get(), txt2find);

	if (!pTextFind[0])
		return nbProcessed;

	std::unique_ptr<wchar_t[]> pTextReplace;
	if (op == ProcessReplaceAll)
	{
		const wchar_t* txt2replace = pOptions->_str4Replace.c_str();
		const intptr_t stringSizeReplace = static_cast<intptr_t>(std::wcslen(txt2replace));
		pTextReplace = std::make_unique<wchar_t[]>(stringSizeReplace + 1);
		std::wcscpy(pTextReplace.get(), txt2replace);
	}

	// (the reference re-reads the combos when FindReplaceInfo carries no
	// text — the port always passes the texts through FindOption, the
	// dialog-side equivalent of the GetDlgItem fallback.)

	if (pOptions->_searchType == FindExtended)
	{
		stringSizeFind = Searching::convertExtendedToString(pTextFind.get(), pTextFind.get(), static_cast<int>(stringSizeFind));
		if (op == ProcessReplaceAll)
			Searching::convertExtendedToString(pTextReplace.get(), pTextReplace.get(),
			                                   static_cast<int>(std::wcslen(pTextReplace.get())));
	}

	bool isRegExp = pOptions->_searchType == FindRegex;
	intptr_t flags = Searching::buildSearchFlags(pOptions) | SCFIND_REGEXP_SKIPCRLFASONE;

	// Allow empty matches, but not immediately after previous match, so Count and Mark All
	// (like Replace All and Find All already do) don't silently skip zero-length matches.
	if (op == ProcessReplaceAll || op == ProcessFindAll || op == ProcessCountAll || op == ProcessMarkAll)
		flags |= SCFIND_REGEXP_EMPTYMATCH_NOTAFTERMATCH;

	// :3605 — "if marking, check if purging is needed": the Purge-for-each-
	// search checkbox (Mark tab) clears the previous marks before the scan.
	// (colourStyleID == -1 in the reference = the Mark-tab path; the
	// ProcessMarkAllExt colour call sites (Phase 29) never purge.)
	if (op == ProcessMarkAll && pOptions->_doPurge)
		nppClearMarks(pEditView, *pOptions);

	// :3619-3622 — the ProcessFindAll output locals (Phase 28): the file
	// header is written once per call, the hits batch into a 1 MiB string.
	// indexBuffer (:3623) is the ProcessFindInFinder gate cursor (Phase 29).
	bool findAllFileNameAdded = false;
	std::unique_ptr<std::string> text2AddUtf8(new std::string());
	size_t indexBuffer = 0;

	//Initial range for searching
	pEditView->execute(SCI_SETSEARCHFLAGS, flags);

	while (true)
	{
		const intptr_t targetStart = pEditView->searchInTarget(pTextFind.get(), stringSizeFind,
		                                                       findReplaceInfo._startRange, findReplaceInfo._endRange);

		// If we've not found anything, just break out of the loop
		if (targetStart == -1)
			break;

		if (targetStart == FIND_INVALID_REGULAR_EXPRESSION)
			return FIND_INVALID_REGULAR_EXPRESSION;

		const intptr_t targetEnd = pEditView->execute(SCI_GETTARGETEND);

		if (targetEnd > findReplaceInfo._endRange)
		{
			//we found a result but outside our range, therefore do not process it
			break;
		}

		if (pMatches)
		{
			MatchPosition match;
			match.start = targetStart;
			match.end = targetEnd;
			pMatches->push_back(match);
		}

		const intptr_t foundTextLen = targetEnd - targetStart;
		intptr_t replaceDelta = 0;
		bool processed = true;

		switch (op)
		{
			case ProcessFindAll:
			{
				// :3658-3705 — the Search Result panel output (Phase 28),
				// verbatim (the pFindersInfo->_pFileName hop becomes the
				// documented pFileName parameter; the static _pFinder hop
				// becomes the NppFinderSink).
				if (!pFinder)
					break;

				const wchar_t *hitFileName = pFileName ? pFileName : L"";

				if (!findAllFileNameAdded)	//add new filetitle in hits if we haven't already
				{
					pFinder->addFileNameTitle(hitFileName);
					findAllFileNameAdded = true;
				}

				const intptr_t totalLineNumber = pEditView->execute(SCI_GETLINECOUNT);
				const intptr_t lineNumber = pEditView->execute(SCI_LINEFROMPOSITION, targetStart);
				intptr_t lend = pEditView->execute(SCI_GETLINEENDPOSITION, lineNumber);
				const intptr_t lstart = pEditView->execute(SCI_POSITIONFROMLINE, lineNumber);
				intptr_t nbChar = lend - lstart;

				// use the static buffer
				wchar_t lineBuf[SC_SEARCHRESULT_LINEBUFFERMAXLENGTH]{};

				if (nbChar > SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 3)
				{
					lend = lstart + SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 4;
					nbChar = SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 4;
				}

				intptr_t start_mark = targetStart - lstart;
				intptr_t end_mark = targetEnd - lstart;

				pEditView->getGenericText(lineBuf, SC_SEARCHRESULT_LINEBUFFERMAXLENGTH, lstart, lend, &start_mark, &end_mark, &nbChar);

				lineBuf[nbChar++] = '\r';
				lineBuf[nbChar++] = '\n';

				SearchResultMarkingLine srml;
				srml._segmentPostions.push_back(std::pair<intptr_t, intptr_t>(start_mark, end_mark));
				text2AddUtf8->append(pFinder->foundLine(FoundInfo(targetStart, targetEnd,
				                                                  static_cast<size_t>(lineNumber) + 1, hitFileName),
				                                       srml, lineBuf, static_cast<size_t>(nbChar),
				                                       static_cast<size_t>(totalLineNumber)));

				if (text2AddUtf8->length() > FINDTEMPSTRING_MAXSIZE)
				{
					pFinder->addText(text2AddUtf8->c_str(), text2AddUtf8->length());
					text2AddUtf8->clear();
				}
				break;
			}

			case ProcessReplaceAll:
			{
				intptr_t replacedLength;
				if (isRegExp)
					replacedLength = pEditView->replaceTargetRegExMode(pTextReplace.get());
				else
					replacedLength = pEditView->replaceTarget(pTextReplace.get());

				replaceDelta = replacedLength - foundTextLen;
				break;
			}

			case ProcessCountAll:
			{
				if (foundTextLen == 0 && pOptions->_searchType == FindRegex)
					pOptions->_regexEmptyStringFound = true;

				break;
			}

			case ProcessMarkAll:
			{
				// :3773 — the Mark tab. Zero-length matches are possible (e.g.
				// "^$"), but Scintilla gets upset on INDICATORFILLRANGE with
				// length 0, so only a positive length fills the indicator; a
				// regex zero-length match only raises the _regexEmptyStringFound
				// flag (the status strip's "matches empty strings" reason).
				if (foundTextLen > 0)
				{
					pEditView->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE);
					pEditView->execute(SCI_INDICATORFILLRANGE, targetStart, foundTextLen);
				}
				else if (foundTextLen == 0 && pOptions->_searchType == FindRegex)
				{
					pOptions->_regexEmptyStringFound = true;
				}

				if (pOptions->_doMarkLine)
				{
					// "Bookmark line" — MARK_BOOKMARK on every line the match
					// touches. For a zero-length match "targetEnd - 1" would be
					// the line *before* targetStart (or underflow at doc start),
					// so fall back to the start line in that case.
					const intptr_t lineNumber = pEditView->execute(SCI_LINEFROMPOSITION, targetStart);
					const intptr_t lineNumberEnd = (foundTextLen > 0)
					                             ? pEditView->execute(SCI_LINEFROMPOSITION, targetEnd - 1)
					                             : lineNumber;

					for (intptr_t i = lineNumber; i <= lineNumberEnd; ++i)
					{
						const intptr_t state = pEditView->execute(SCI_MARKERGET, i);
						if (!(state & (1 << MARK_BOOKMARK)))
							pEditView->execute(SCI_MARKERADD, i, MARK_BOOKMARK);
					}
				}
				break;
			}

			case ProcessMarkAll_IncSearch:
			{
				// :3830 — the incremental search bar's "Highlight all": the
				// SCE_UNIVERSAL_FOUND_STYLE_INC indicator, zero-length guarded
				// (see the ProcessMarkAll comment).
				if (foundTextLen > 0)
				{
					pEditView->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE_INC);
					pEditView->execute(SCI_INDICATORFILLRANGE, targetStart, foundTextLen);
				}
				break;
			}

			case ProcessMarkAllExt:
			{
				// :3808-3818 (Phase 29) — "Style All Occurrences of Token
				// Using Nth Style": the EXT indicator instead of the Mark
				// tab's SCE_UNIVERSAL_FOUND_STYLE, zero-length guarded the
				// same way (SCI_INDICATORFILLRANGE with length 0 is
				// undefined). No Bookmark-line path, no purge.
				if (foundTextLen > 0)
				{
					pEditView->execute(SCI_SETINDICATORCURRENT, colourStyleID);
					pEditView->execute(SCI_INDICATORFILLRANGE, targetStart, foundTextLen);
				}
				break;
			}

			case ProcessFindInFinder:
			{
				// :3707-3759 (Phase 29) — "Find in these search results":
				// the ProcessFindAll grammar written into the DESTINATION
				// sink (pFinder), gated by the SOURCE panel's line list
				// when "Search only in found lines" is on. The reference's
				// pFindersInfo hop becomes the documented sink + gate
				// params; the line window is read before the gate (the
				// gate needs the line number).
				if (!pFinder || !pSourceGate)
					break;

				const wchar_t *hitFileName = pFileName ? pFileName : L"";

				const intptr_t totalLineNumber = pEditView->execute(SCI_GETLINECOUNT);
				const intptr_t lineNumber = pEditView->execute(SCI_LINEFROMPOSITION, targetStart);
				intptr_t lend = pEditView->execute(SCI_GETLINEENDPOSITION, lineNumber);
				const intptr_t lstart = pEditView->execute(SCI_POSITIONFROMLINE, lineNumber);
				intptr_t nbChar = lend - lstart;

				// use the static buffer
				wchar_t lineBuf[SC_SEARCHRESULT_LINEBUFFERMAXLENGTH]{};

				if (nbChar > SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 3)
				{
					lend = lstart + SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 4;
					nbChar = SC_SEARCHRESULT_LINEBUFFERMAXLENGTH - 4;
				}

				intptr_t start_mark = targetStart - lstart;
				intptr_t end_mark = targetEnd - lstart;

				pEditView->getGenericText(lineBuf, SC_SEARCHRESULT_LINEBUFFERMAXLENGTH, lstart, lend, &start_mark, &end_mark, &nbChar);

				lineBuf[nbChar++] = '\r';
				lineBuf[nbChar++] = '\n';

				SearchResultMarkingLine srml;
				srml._segmentPostions.push_back(std::pair<intptr_t, intptr_t>(start_mark, end_mark));

				processed = (!pOptions->_isMatchLineNumber) ||
				            pSourceGate->canFind(hitFileName, static_cast<size_t>(lineNumber) + 1, &indexBuffer);
				if (processed)
				{
					if (!findAllFileNameAdded)	//add new filetitle in hits if we haven't already
					{
						pFinder->addFileNameTitle(hitFileName);
						findAllFileNameAdded = true;
					}

					text2AddUtf8->append(pFinder->foundLine(FoundInfo(targetStart, targetEnd,
					                                                  static_cast<size_t>(lineNumber) + 1, hitFileName),
					                                       srml, lineBuf, static_cast<size_t>(nbChar),
					                                       static_cast<size_t>(totalLineNumber)));

					if (text2AddUtf8->length() > FINDTEMPSTRING_MAXSIZE)
					{
						pFinder->addText(text2AddUtf8->c_str(), text2AddUtf8->length());
						text2AddUtf8->clear();
					}
				}
				break;
			}

			// ProcessHighLightAll — the dialog's "highlight matches while
			// open" runs its own visible-lines loop through
			// FINDDLG_HIGHLIGHT_INDIC (NppFindDialog updateMatchHighlighting,
			// :5106+); the engine op stays unused, falling through the
			// reference's default case.
			default:
				return nbProcessed;
		}

		if (processed) ++nbProcessed;

		// After the processing of the last string occurrence the search loop should be stopped
		// This helps to avoid the endless replacement during the EOL ("$") searching
		if (targetStart + foundTextLen == findReplaceInfo._endRange)
			break;

		findReplaceInfo._startRange = targetStart + foundTextLen + replaceDelta;		//search from result onwards
		findReplaceInfo._endRange += replaceDelta;									//adjust end of range in case of replace
	}

	// :3873-3901 — the ProcessFindAll/ProcessFindInFinder tail (Phase 28/29):
	// flush the pending batch into the Search Result panel (the Find-Finder
	// flow flushes into the DESTINATION panel — the sink already is it) and
	// record the file's hit count (" (N hits)" into the file header).
	if (nbProcessed > 0 && (op == ProcessFindAll || op == ProcessFindInFinder) && pFinder)
	{
		pFinder->addText(text2AddUtf8->c_str(), text2AddUtf8->length());
		text2AddUtf8->clear();
		pFinder->addFileHitCount(nbProcessed);
	}

	return nbProcessed;
}

int nppProcessAll(ScintillaEditView * pEditView, ProcessOperation op, FindOption * pOptions,
                  bool isEntire, std::vector<MatchPosition> * pMatches,
                  NppFinderSink * pFinder, const wchar_t * pFileName,
                  int colourStyleID, const NppFinderGate * pSourceGate)
{
	if (op == ProcessReplaceAll && pEditView->getCurrentBuffer() && pEditView->getCurrentBuffer()->isReadOnly())
		return 0;

	if (!pOptions)
		return 0;

	const wchar_t* txt2find = pOptions->_str2Search.c_str();
	const wchar_t* txt2replace = pOptions->_str4Replace.c_str();

	// If txt2find contains non-ANSI characters and document type is ANSI, search cannot match
	if (nppIsSearchUnicodeCharOnAnsi(pEditView, txt2find))
		return 0;

	// If txt2replace contains non-ANSI characters and document type is ANSI, the match cannot be replaced
	if (nppIsSearchUnicodeCharOnAnsi(pEditView, txt2replace))
		return 0;

	// Turn OFF all the notification of modification (SCN_MODIFIED) for the sake of performance
	const sptr_t notifFlag = pEditView->execute(SCI_GETMODEVENTMASK);
	pEditView->execute(SCI_SETMODEVENTMASK, 0);

	const Sci_CharacterRangeFull cr = pEditView->getSelection();
	const size_t docLength = static_cast<size_t>(pEditView->execute(SCI_GETLENGTH));

	// Default :
	//        direction : down
	//        begin at : 0
	//        end at : end of doc
	size_t startPosition = 0;
	size_t endPosition = docLength;

	bool direction = pOptions->_whichDirection;

	//first try limiting scope by direction
	if (direction == DIR_UP)
	{
		startPosition = 0;
		endPosition = static_cast<size_t>(cr.cpMax);
	}
	else
	{
		startPosition = static_cast<size_t>(cr.cpMin);
		endPosition = docLength;
	}

	//then adjust scope if the full document needs to be changed
	if (op == ProcessCountAll && pOptions->_isInSelection)
	{
		startPosition = static_cast<size_t>(cr.cpMin);
		endPosition = static_cast<size_t>(cr.cpMax);
	}
	else if (pOptions->_isWrapAround || isEntire)	//entire document needs to be scanned
	{
		startPosition = 0;
		endPosition = docLength;
	}

	//then readjust scope if the selection override is active and allowed
	if ((pOptions->_isInSelection) && ((op == ProcessMarkAll) || ((op == ProcessReplaceAll || op == ProcessFindAll) && (!isEntire))))
		//if selection limiter and either mark all or replace all or find all w/o entire document override
	{
		startPosition = static_cast<size_t>(cr.cpMin);
		endPosition = static_cast<size_t>(cr.cpMax);
	}

	// :3474-3479 (Phase 29) — "Style All Occurrences of Token" always scans
	// the whole document, whatever the selection/direction left behind.
	if ((op == ProcessMarkAllExt) && (colourStyleID != -1))
	{
		startPosition = 0;
		endPosition = docLength;
	}

	FindReplaceInfo findReplaceInfo;
	findReplaceInfo._txt2find = txt2find;
	findReplaceInfo._txt2replace = txt2replace;
	findReplaceInfo._startRange = static_cast<intptr_t>(startPosition);
	findReplaceInfo._endRange = static_cast<intptr_t>(endPosition);

	const int nbProcessed = nppProcessRange(pEditView, op, findReplaceInfo, pOptions, pMatches, pFinder,
	                                        pFileName, colourStyleID, pSourceGate);

	// Turn ON the notifications after operations
	pEditView->execute(SCI_SETMODEVENTMASK, notifFlag);
	if (op == ProcessReplaceAll && nbProcessed > 0) // All the notification of modification (SCN_MODIFIED) were removed during the operations, so we set modified status true here
	{
		Buffer* buf = pEditView->getCurrentBuffer();
		if (buf)
			buf->setModifiedStatus(true);
		// NPPM_INTERNAL_DOCMODIFIEDBYREPLACEALL (tab/status/Save-All refresh)
		// is the caller's (dialog / replaceInOpenedFiles) — see the header.
	}

	if (nbProcessed == FIND_INVALID_REGULAR_EXPRESSION)
		return FIND_INVALID_REGULAR_EXPRESSION;

	if (nbProcessed > 0 && op == ProcessReplaceAll && pOptions->_isInSelection)
	{
		const size_t newDocLength = static_cast<size_t>(pEditView->execute(SCI_GETLENGTH));
		endPosition += newDocLength - docLength;
		pEditView->execute(SCI_SETSELECTION, endPosition, startPosition);
		pEditView->execute(SCI_SCROLLRANGE, startPosition, endPosition);
		// The reference unchecks + disables the In-selection box here when
		// the re-selected zone came out empty (startPosition == endPosition)
		// — the checkbox is the dialog's, it reproduces that tail.
	}
	return nbProcessed;
}

// FindReplaceDlg.cpp:4928 — clearMarks, verbatim (minus the trailing strip
// clear — see the header). getSelection + the two marker/indicator paths.
void nppClearMarks(ScintillaEditView * pEditView, const FindOption & opt)
{
	if (!pEditView)
		return;

	if (opt._isInSelection)
	{
		const Sci_CharacterRangeFull cr = pEditView->getSelection();

		pEditView->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE);
		pEditView->execute(SCI_INDICATORCLEARRANGE, cr.cpMin, cr.cpMax - cr.cpMin);

		if (opt._doMarkLine)
		{
			const intptr_t lineNumber = pEditView->execute(SCI_LINEFROMPOSITION, cr.cpMin);
			const intptr_t lineNumberEnd = pEditView->execute(SCI_LINEFROMPOSITION, cr.cpMax - 1);

			for (intptr_t i = lineNumber; i <= lineNumberEnd; ++i)
			{
				const intptr_t state = pEditView->execute(SCI_MARKERGET, i);
				if (state & (1 << MARK_BOOKMARK))
					pEditView->execute(SCI_MARKERDELETE, i, MARK_BOOKMARK);
			}
		}
	}
	else
	{
		pEditView->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE);
		pEditView->execute(SCI_INDICATORCLEARRANGE, 0, pEditView->getCurrentDocLen());

		if (opt._doMarkLine)
			pEditView->execute(SCI_MARKERDELETEALL, MARK_BOOKMARK);
	}
}

// FindReplaceDlg.cpp:4577 — the SCI_GETBOOSTREGEXERRMSG payload (see the
// header). g_exceptionMessage is the Boost engine's own record of the last
// regex_error (BoostRegExSearch.cxx:348/354), cleared on every compile
// attempt (BoostRegExSearch.cxx:284) — so non-empty exactly means the last
// compiled pattern was invalid.
std::string nppGetBoostRegexErrMsg()
{
#ifdef SCI_OWNREGEX
	return g_exceptionMessage;
#else
	return std::string();
#endif
}

// ---------------------------------------------------------------------------
// Status-bar message builders (FindReplaceDlg.cpp:2656/4586/71).
// ---------------------------------------------------------------------------

// FindReplaceDlg.cpp:2656 — verbatim (the NativeLangSpeaker English
// fallbacks are the strings here, matching the port's no-localization
// stance of the earlier phases).
std::wstring nppGetScopeInfoForStatusBar(const FindOption *pFindOpt)
{
	std::wstring scope;

	if (pFindOpt->_isInSelection)
	{
		scope += L"in selected text";
	}
	else if (pFindOpt->_isWrapAround)
	{
		scope += L"in entire file";
	}
	else if (pFindOpt->_whichDirection == DIR_UP)
	{
		scope += L"from start-of-file to caret";
	}
	else
	{
		scope += L"from caret to end-of-file";
	}

	return scope;
}

// FindReplaceDlg.cpp:4586 — "Find: Can't find the text \"$STR_REPLACE$\""
// with "&" doubled, the search text truncated to 32 (28 + "..."), then the
// scope suffix.
std::wstring nppBuildNotFoundMessage(const std::wstring& textNotFound, const FindOption* pFindOpt)
{
	std::wstring warningMsg = L"Find: Can't find the text \"$STR_REPLACE$\"";
	std::wstring newTxt2find = stringReplace(textNotFound, L"&", L"&&");

	if (newTxt2find.length() > 32) // truncate the search string to display, if the search string is too long
	{
		newTxt2find.erase(28);
		newTxt2find += L"...";
	}

	warningMsg = stringReplace(warningMsg, L"$STR_REPLACE$", newTxt2find);

	warningMsg += L" ";
	warningMsg += nppGetScopeInfoForStatusBar(pFindOpt);

	return warningMsg;
}

// FindReplaceDlg.cpp:71 noFoundPotentialReason — shown when the dialog's
// options are stricter than the most lax mode (the caller's check, mirroring
// FindReplaceDlg.cpp:3180 isTheMostLaxMode).
std::wstring nppBuildNotFoundReason(const FindOption& dialogOptions)
{
	const bool isTheMostLaxMode = dialogOptions._isWrapAround && !dialogOptions._isMatchCase && !dialogOptions._isWholeWord;
	if (isTheMostLaxMode)
		return std::wstring();

	return L"The given occurrence cannot be found. You may have forgotten to check \"Wrap around\" (to ON), \"Match case\" (to OFF), or \"Match whole word only\" (to OFF).";
}

// ---------------------------------------------------------------------------
// Combo history model — FindReplaceDlg.cpp:74 (addText2Combo), :567
// (updateCombo), :523 (saveComboHistory), :496 (fillComboHistory).
// ---------------------------------------------------------------------------

// addText2Combo — CB_FINDSTRINGEXACT(-1) delete-if-present + CB_INSERTSTRING
// 0 + CB_SETCURSEL; empty text is never added.
void nppAddText2History(std::vector<std::wstring>& items, const std::wstring& txt2add)
{
	if (txt2add.empty())
		return;

	auto it = std::find(items.begin(), items.end(), txt2add);
	if (it != items.end())
		items.erase(it);

	items.insert(items.begin(), txt2add);
}

// updateCombo — addText2Combo(getTextFromCombo(hCombo)).
void nppUpdateComboHistory(std::vector<std::wstring>& items, const std::wstring& currentText)
{
	nppAddText2History(items, currentText);
}

// saveComboHistory (FindReplaceDlg.cpp:523) — the reference reads the combo
// top-down, capped at maxcount, with the saveEmpty option pushing the empty
// current text first (that is how a deliberately emptied "Replace with"
// survives a restart).
std::vector<std::wstring> nppSaveComboHistory(const std::vector<std::wstring>& items,
                                              int maxcount, const std::wstring& currentText, bool saveEmpty)
{
	std::vector<std::wstring> strings;

	if (saveEmpty && currentText.empty())
		strings.push_back(std::wstring());

	const int count = std::min<int>(static_cast<int>(items.size()), maxcount);
	for (int i = 0; i < count; ++i)
		strings.push_back(items[i]);

	return strings;
}

// fillComboHistory (FindReplaceDlg.cpp:496) — the reference iterates
// strings.rbegin()→rend, each addText2Combo inserting at the top: the saved
// order lands back with strings[0] on top. An empty first entry is the
// saveEmpty marker: the edit field shows "" (and the entry is not a list
// item the reference could CB_SETCURSEL anyway).
std::wstring nppFillComboHistory(std::vector<std::wstring>& items, const std::vector<std::wstring>& strings)
{
	items.clear();
	for (auto i = strings.rbegin(); i != strings.rend(); ++i)
		nppAddText2History(items, *i);

	if (!strings.empty() && strings.front().empty())
	{
		// reference: SetWindowText(hCombo, L"") + return — the empty entry is
		// the saveEmpty marker (addText2Combo never lists it), the field shows "".
		return std::wstring();
	}

	if (!items.empty())
		return items.front();	// CB_SETCURSEL 0 — the top item is shown
	return std::wstring();
}

// ---------------------------------------------------------------------------
// Phase 28 — Find in Files file discovery (Notepad_plus.cpp:1946-1998).
// ---------------------------------------------------------------------------

// Notepad_plus.cpp:1946-1998 getMatchedFileNames — the recursive scan,
// verbatim control flow; Win32 mapping per the header comment
// (FindFirstFile/FindNextFile → opendir/readdir, directory == stat()
// S_ISDIR following symlinks like Windows resolves reparse points,
// FILE_ATTRIBUTE_HIDDEN → the dot-prefixed-name convention, dirs only —
// hidden files are never skipped, exactly like the reference).
void nppGetMatchedFileNames(const wchar_t* dir, size_t level, const std::vector<std::wstring>& patterns,
                            std::vector<SearchCandidate>& fileNames, bool isRecursive, bool isInHiddenDir,
                            const NppMatchedFileNameProgress& progress)
{
	level++;

	// (the reference appends L"*.*" to build the FindFirstFile filter —
	// readdir enumerates everything, no filter needed)
	const std::string dirUtf8 = wstring2string(std::wstring(dir));
	DIR* d = opendir(dirUtf8.c_str());
	if (!d)
		return;	// FindFirstFile == INVALID_HANDLE_VALUE → the dir is skipped

	while (const dirent* ent = readdir(d))
	{
		const std::wstring name = string2wstring(std::string(ent->d_name));
		const std::wstring full = std::wstring(dir) + name;

		struct stat st{};
		const bool statOk = (stat(wstring2string(full).c_str(), &st) == 0);
		const bool isDir = statOk && S_ISDIR(st.st_mode);
		const bool isHidden = (!name.empty() && name[0] == L'.');

		if (isDir)
		{
			if (!isInHiddenDir && isHidden)
			{
				// do nothing (the reference's hidden-directory branch)
			}
			else if (isRecursive)
			{
				if ((name != L".") && (name != L"..") &&
				    !matchInExcludeDirList(name.c_str(), patterns, level))
				{
					std::wstring pathDir(full);
					pathDir += L"/";
					nppGetMatchedFileNames(pathDir.c_str(), level, patterns, fileNames, isRecursive, isInHiddenDir, progress);
				}
			}
		}
		else
		{
			if (matchInList(name.c_str(), patterns))
			{
				fileNames.push_back(SearchCandidate{ full, statOk ? static_cast<int64_t>(st.st_size) : -1 });
			}
		}

		if (progress && !progress(dir, static_cast<int>(fileNames.size())))
		{
			break;
		}
	}
	closedir(d);
}

// FindCharsInRangeDlg::findCharInRange (FindCharsInRange.cpp:166-220) — the
// raw byte-range scan, verbatim. The reference reads the whole document into
// a char buffer and matches each byte against [beginRange, endRange]; the
// navigation (ENSUREVISIBLE / GOTOPOS / SETSEL) and the "phrase not found"
// reporting stay on the dialog side (this helper just answers "where").
intptr_t nppFindCharInRange(const char* content, size_t totalSize, intptr_t startPos,
                            unsigned char beginRange, unsigned char endRange,
                            bool directionDown, bool wrap)
{
	// startPos == -1 == "from the start (down) / end (up)" (:169-170).
	if (startPos == -1)
		startPos = directionDown ? 0 : static_cast<intptr_t>(totalSize) - 1;
	if (startPos > static_cast<intptr_t>(totalSize))
		return -1;

	// Forward scan (:180-190): down starts at startPos, up at startPos - 1.
	for (int64_t i = static_cast<int64_t>(startPos) - (directionDown ? 0 : 1);
	     (directionDown) ? i < static_cast<int64_t>(totalSize) : i >= 0;
	     (directionDown) ? (++i) : (--i))
	{
		const unsigned char c = static_cast<unsigned char>(content[i]);
		if (c >= beginRange && c <= endRange)
			return static_cast<intptr_t>(i);
	}

	// Wrap-around second pass (:192-208): restart from the document edge.
	if (wrap)
	{
		for (int64_t i = (directionDown ? 0 : static_cast<int64_t>(totalSize) - 1);
		     (directionDown) ? i < static_cast<int64_t>(totalSize) : i >= 0;
		     (directionDown) ? (++i) : (--i))
		{
			const unsigned char c = static_cast<unsigned char>(content[i]);
			if (c >= beginRange && c <= endRange)
				return static_cast<intptr_t>(i);
		}
	}

	return -1;
}
