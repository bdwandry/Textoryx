// NppMacro.cpp — the recorded-macro step + the recording/playback engine.
// See NppMacro.h for the Windows sources and the platform mapping.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppMacro.h"

#include <algorithm>

#include "NppFindCommandIds.h"
#include "menuCmdID.h"
#include "NppScintillaEditView.h"

using namespace std;

// ---------------------------------------------------------------------------
// recordedMacroStep (shortcut.h:283-306 / shortcut.cpp:881-1109)
// ---------------------------------------------------------------------------

// shortcut.cpp:881-921 — verbatim. The messages listed here carry their text in
// lParam; SCN_MACRORECORD hands that pointer over only for the duration of the
// notification, so the step copies it into _sParameter and drops the pointer.
// The four Find/Replace ids are the saved-command stream's string steps
// (mtSavedSnR is built by the other ctor, but the classification list is shared
// — a hand-written shortcuts.xml macro step with one of these ids and a string
// lParam is treated the same way).
recordedMacroStep::recordedMacroStep(int iMessage, uptr_t wParam, uptr_t lParam)
	: _message(iMessage), _wParameter(wParam), _lParameter(lParam), _macroType(mtUseLParameter)
{
	if (_lParameter)
	{
		switch (_message)
		{
			case SCI_SETTEXT :
			case SCI_REPLACESEL :
			case SCI_REPLACETARGET :
			case SCI_REPLACETARGETRE :
			case SCI_SEARCHINTARGET :
			case SCI_ADDTEXT :
			case SCI_ADDSTYLEDTEXT :
			case SCI_INSERTTEXT :
			case SCI_APPENDTEXT :
			case SCI_SETWORDCHARS :
			case SCI_SETWHITESPACECHARS :
			case SCI_SETSTYLINGEX :
			case SCI_TEXTWIDTH :
			case SCI_STYLESETFONT :
			case SCI_SEARCHNEXT :
			case SCI_SEARCHPREV :
			case IDFINDWHAT:
			case IDREPLACEWITH:
			case IDD_FINDINFILES_DIR_COMBO:
			case IDD_FINDINFILES_FILTERS_COMBO:
			{
				const char *ch = reinterpret_cast<const char *>(_lParameter);
				_sParameter = ch;
				_macroType = mtUseSParameter;
				_lParameter = 0;
			}
			break;

			default : // for all other messages, use _lParameter "as is"
				break;
		}
	}
}

// shortcut.cpp:923-1058 — verbatim ("code comes from Scintilla's Editor.cxx:
// void Editor::NotifyMacroRecord(...)"). Everything not listed is filtered out
// at playback ("Filter out all others like display changes").
bool recordedMacroStep::isMacroable() const
{
	switch (_message)
	{
		case SCI_REPLACESEL: // (<unused>, const char *text)
		case SCI_ADDTEXT:    // (int length, const char *s)
		case SCI_INSERTTEXT: // (int pos, const char *text)
		case SCI_APPENDTEXT: // (int length, const char *s)
		case SCI_SEARCHNEXT: // (int searchFlags, const char *text)
		case SCI_SEARCHPREV: // (int searchFlags, const char *text)
		{
			if (_macroType == mtUseSParameter)
				return true;
			else
				return false;
		}

		case SCI_GOTOLINE:   // (int line)
		case SCI_GOTOPOS:    // (int position)
		case SCI_SETSELECTIONMODE:  // (int mode)
		case SCI_CUT:
		case SCI_COPY:
		case SCI_PASTE:
		case SCI_CLEAR:
		case SCI_CLEARALL:
		case SCI_SELECTALL:
		case SCI_SEARCHANCHOR:
		case SCI_LINEDOWN:
		case SCI_LINEDOWNEXTEND:
		case SCI_PARADOWN:
		case SCI_PARADOWNEXTEND:
		case SCI_LINEUP:
		case SCI_LINEUPEXTEND:
		case SCI_PARAUP:
		case SCI_PARAUPEXTEND:
		case SCI_CHARLEFT:
		case SCI_CHARLEFTEXTEND:
		case SCI_CHARRIGHT:
		case SCI_CHARRIGHTEXTEND:
		case SCI_WORDLEFT:
		case SCI_WORDLEFTEXTEND:
		case SCI_WORDRIGHT:
		case SCI_WORDRIGHTEXTEND:
		case SCI_WORDPARTLEFT:
		case SCI_WORDPARTLEFTEXTEND:
		case SCI_WORDPARTRIGHT:
		case SCI_WORDPARTRIGHTEXTEND:
		case SCI_WORDLEFTEND:
		case SCI_WORDLEFTENDEXTEND:
		case SCI_WORDRIGHTEND:
		case SCI_WORDRIGHTENDEXTEND:
		case SCI_HOME:
		case SCI_HOMEEXTEND:
		case SCI_LINEEND:
		case SCI_LINEENDEXTEND:
		case SCI_HOMEWRAP:
		case SCI_HOMEWRAPEXTEND:
		case SCI_LINEENDWRAP:
		case SCI_LINEENDWRAPEXTEND:
		case SCI_DOCUMENTSTART:
		case SCI_DOCUMENTSTARTEXTEND:
		case SCI_DOCUMENTEND:
		case SCI_DOCUMENTENDEXTEND:
		case SCI_STUTTEREDPAGEUP:
		case SCI_STUTTEREDPAGEUPEXTEND:
		case SCI_STUTTEREDPAGEDOWN:
		case SCI_STUTTEREDPAGEDOWNEXTEND:
		case SCI_PAGEUP:
		case SCI_PAGEUPEXTEND:
		case SCI_PAGEDOWN:
		case SCI_PAGEDOWNEXTEND:
		case SCI_EDITTOGGLEOVERTYPE:
		case SCI_CANCEL:
		case SCI_DELETEBACK:
		case SCI_TAB:
		case SCI_BACKTAB:
		case SCI_FORMFEED:
		case SCI_VCHOME:
		case SCI_VCHOMEEXTEND:
		case SCI_VCHOMEWRAP:
		case SCI_VCHOMEWRAPEXTEND:
		case SCI_VCHOMEDISPLAY:
		case SCI_VCHOMEDISPLAYEXTEND:
		case SCI_DELWORDLEFT:
		case SCI_DELWORDRIGHT:
		case SCI_DELWORDRIGHTEND:
		case SCI_DELLINELEFT:
		case SCI_DELLINERIGHT:
		case SCI_LINECOPY:
		case SCI_LINECUT:
		case SCI_LINEDELETE:
		case SCI_LINETRANSPOSE:
		case SCI_LINEDUPLICATE:
		case SCI_LOWERCASE:
		case SCI_UPPERCASE:
		case SCI_LINESCROLLDOWN:
		case SCI_LINESCROLLUP:
		case SCI_DELETEBACKNOTLINE:
		case SCI_HOMEDISPLAY:
		case SCI_HOMEDISPLAYEXTEND:
		case SCI_LINEENDDISPLAY:
		case SCI_LINEENDDISPLAYEXTEND:
		case SCI_LINEDOWNRECTEXTEND:
		case SCI_LINEUPRECTEXTEND:
		case SCI_CHARLEFTRECTEXTEND:
		case SCI_CHARRIGHTRECTEXTEND:
		case SCI_HOMERECTEXTEND:
		case SCI_VCHOMERECTEXTEND:
		case SCI_LINEENDRECTEXTEND:
		case SCI_PAGEUPRECTEXTEND:
		case SCI_PAGEDOWNRECTEXTEND:
		case SCI_SELECTIONDUPLICATE:
		case SCI_COPYALLOWLINE:
		case SCI_VERTICALCENTRECARET:
		case SCI_MOVESELECTEDLINESUP:
		case SCI_MOVESELECTEDLINESDOWN:
		case SCI_SCROLLTOSTART:
		case SCI_SCROLLTOEND:
		case SCI_SETVIRTUALSPACEOPTIONS:
		case SCI_SETCARETLINEBACKALPHA:
		case SCI_NEWLINE:
		{
			if (_macroType == mtUseLParameter)
				return true;
			else
				return false;
		}

		// Filter out all others like display changes.
		default:
			return false;
	}
}

// shortcut.cpp:1060-1109 — verbatim.
void recordedMacroStep::PlayBack(NppMacroHost& host, ScintillaEditView* pEditView) const
{
	if (_macroType == mtMenuCommand)
	{
		// ::SendMessage(pNotepad->getHSelf(), WM_COMMAND, _wParameter, 0)
		host.macroMenuCommand(static_cast<int>(_wParameter));
	}
	else
	{
		// Ensure it's macroable message before send it
		if (!isMacroable())
			return;

		if (_macroType == mtUseSParameter)
		{
			// The reference's commented-out WideCharToMultiByte block
			// (:1074-1080) stayed commented upstream: the stored string is
			// handed to Scintilla as it is. Same here (Tier-2 — the port stores
			// and replays the same UTF-8 bytes the Windows build does).
			pEditView->execute(_message, _wParameter, reinterpret_cast<sptr_t>(_sParameter.c_str()));
		}
		else
		{
			pEditView->execute(_message, _wParameter, _lParameter);
		}

		// If text content has been modified in Scintilla,
		// then notify Notepad++
		if ((_message == SCI_SETTEXT)
			|| (_message == SCI_REPLACESEL)
			|| (_message == SCI_ADDTEXT)
			|| (_message == SCI_ADDSTYLEDTEXT)
			|| (_message == SCI_INSERTTEXT)
			|| (_message == SCI_APPENDTEXT))
		{
			// scnN.ch = _sParameter.at(0) with scnN.ch unsigned int: on Windows
			// char is signed, so a first byte >= 0x80 sign-extends. Spelled out
			// here (aarch64 char is unsigned) to keep the reference's value;
			// every consumer of ch (maintainIndentation, insertMatchedChars,
			// AutoCompletion::update) only acts on ASCII anyway.
			unsigned int ch = 0;
			if (!_sParameter.empty())
				ch = static_cast<unsigned int>(static_cast<int>(static_cast<signed char>(_sParameter.at(0))));

			// ::SendMessage(pNotepad->getHSelf(), WM_NOTIFY, 0, &scnN) with
			// nmhdr.code = SCN_CHARADDED and nmhdr.hwndFrom = the view.
			host.macroCharAdded(pEditView, ch);
		}
	}
}

// ---------------------------------------------------------------------------
// NppMacroRecorder — the Notepad_plus state + the recording/playback functions
// ---------------------------------------------------------------------------

// NppBigSwitch.cpp:1640-1647 — NPPM_GETCURRENTMACROSTATUS, verbatim.
MacroStatus NppMacroRecorder::macroStatus() const
{
	if (_recordingMacro)
		return MacroStatus::RecordInProgress;
	if (_playingBackMacro)
		return MacroStatus::PlayingBack;
	return (_macro.empty()) ? MacroStatus::Idle : MacroStatus::RecordingStopped;
}

// NppCommands.cpp:1449-1479 — the IDM_MACRO_STARTRECORDINGMACRO /
// IDM_MACRO_STOPRECORDINGMACRO / IDC_EDIT_TOGGLEMACRORECORDING branch.
// SCI_SETCURSOR (2386) is Scintilla's legacy MSW cursor hint: the vendored
// frontend stores it as cursorMode and asks the platform window for that cursor
// (Editor.cxx:8582 / PlatCocoa.mm:1662), the value 9 is out of the SC_CURSOR*
// table on both platforms, so the recording "cursor" is whatever the frontend
// falls back to (Tier-3, docs/PLATFORM_MAPPING.md).
void NppMacroRecorder::toggleRecording()
{
	ScintillaEditView* mainView = _host.macroMainView();
	ScintillaEditView* subView = _host.macroSubView();

	if (_recordingMacro)
	{
		// STOP !!!
		mainView->execute(SCI_STOPRECORD);
		subView->execute(SCI_STOPRECORD);

		mainView->execute(SCI_SETCURSOR, static_cast<uptr_t>(SC_CURSORNORMAL));
		subView->execute(SCI_SETCURSOR, static_cast<uptr_t>(SC_CURSORNORMAL));

		_recordingMacro = false;
		// _runMacroDlg.initMacroList() — the Run-Macro dialog's list refresh
		// (the host's NppRunMacroDialog since Phase 44).
		_host.macroListRefreshed();
	}
	else
	{
		mainView->execute(SCI_SETCURSOR, 9);
		subView->execute(SCI_SETCURSOR, 9);
		_macro.clear();

		// START !!!
		mainView->execute(SCI_STARTRECORD);
		subView->execute(SCI_STARTRECORD);
		_recordingMacro = true;
	}
	_recordingSaved = false;
	_host.macroStateChanged();
}

// NppCommands.cpp:1481-1486 — IDM_MACRO_PLAYBACKRECORDEDMACRO. The macro is
// copied into the by-value parameter of macroPlayback (NppCommands.cpp:83),
// which is what keeps a step that clears _macro from pulling the rug from
// under the loop; the copy is made here instead.
void NppMacroRecorder::playbackRecordedMacro()
{
	if (!_recordingMacro) // if we're not currently recording, then playback the recorded keystrokes
	{
		macroPlayback(_macro);
	}
}

// NppCommands.cpp:83-154 — Notepad_plus::macroPlayback, verbatim. The
// by-value macro parameter (the caller's copy) is kept.
void NppMacroRecorder::macroPlayback(Macro macro, vector<Document>* pDocs4EndUAIn)
{
	_playingBackMacro = true;

	vector<Document>* pDocs4EndUA = nullptr;
	if (pDocs4EndUAIn)
	{
		// continue with the passed param doc list
		pDocs4EndUA = pDocs4EndUAIn;
	}
	else
	{
		// use local doc list
		pDocs4EndUA = new vector<Document>;
		if (!pDocs4EndUA)
			return;
	}

	Document prevSciDoc = 0;
	for (Macro::iterator step = macro.begin(); step != macro.end(); ++step)
	{
		Document curSciDoc = _host.macroActiveView()->getCurrentBuffer()->getDocument();
		if (curSciDoc != prevSciDoc)
		{
			// macro step is going to work with different Scintilla Document object
			// (for which the undo actions are bound)

			if (find(pDocs4EndUA->begin(), pDocs4EndUA->end(), curSciDoc) == pDocs4EndUA->end())
			{
				// not in the list of the macro affected docs so far
				_host.macroActiveView()->execute(SCI_BEGINUNDOACTION); // the macro step will touch another doc, open another undo action
				pDocs4EndUA->push_back(curSciDoc); // store for possible ending undo action later
			}

			prevSciDoc = curSciDoc; // remember the doc switch
		}

		if (step->isScintillaMacro())
			step->PlayBack(_host, _host.macroActiveView());
		else
			// _findReplaceDlg.execSavedCommand(step->_message, step->_lParameter,
			// string2wstring(step->_sParameter, CP_UTF8)) — the port's host
			// widens the UTF-8 step string (Tier-2, see NppMacro.h).
			_host.macroExecSavedCommand(step->_message, step->_lParameter, step->_sParameter);
	}

	if (!pDocs4EndUAIn)
	{
		// handle all the affected docs undo actions closing (for local-only doc list)

		ScintillaEditView* scratch = _host.macroScratchView();
		Document invisSciDoc = scratch->execute(SCI_GETDOCPOINTER); // store the view's original doc
		while (!pDocs4EndUA->empty())
		{
			Document doc = pDocs4EndUA->back();
			if (MainFileManager.getBufferFromDocument(doc) == BUFFER_INVALID)
			{
				// affected doc no longer exists (a macro step closed its associated Notepad++ tab/buffer),
				// the ending undo action is not needed (until Notepad++ supports tab/buffer closing undo)
			}
			else
			{
				// complete the open undo action for existing doc object
				scratch->execute(SCI_SETDOCPOINTER, 0, doc);
				scratch->execute(SCI_ENDUNDOACTION);
			}
			pDocs4EndUA->pop_back();
		}
		scratch->execute(SCI_SETDOCPOINTER, 0, invisSciDoc); // restore

		delete pDocs4EndUA;
		pDocs4EndUA = nullptr;
	}

	_playingBackMacro = false;
}

// NppNotification.cpp:538-575 — SCN_MACRORECORD, verbatim.
void NppMacroRecorder::recordMacroRecord(int message, uptr_t wParam, sptr_t lParam)
{
	// Normalize EOL by replacing macro step using SCI_REPLACESEL
	// with lParam representing string of one char with '\n' or '\r'
	// with step using SCI_NEWLINE which is document context aware and will insert correct EOL.
	if (message == SCI_REPLACESEL)
	{
		const auto* ch = reinterpret_cast<char*>(lParam);
		if (ch != nullptr
			&& ch[0] != '\0' // is not ""
			&& ch[1] == '\0' // is length == 1
			&& (ch[0] == '\n' || ch[0] == '\r')) // is EOL
		{
			// Current detected EOL is LF and document has CRLF,
			// previous detected step using SCI_REPLACESEL with CR was already replaced by SCI_NEWLINE.
			// To avoid double newlines, the previous macro step is removed.
			Buffer* buf = _host.macroActiveView()->getCurrentBuffer();
			if (buf != nullptr // the port's guard — the Windows active view always has a buffer
				&& buf->getEolFormat() == EolType::windows
				&& ch[0] == '\n'
				&& !_macro.empty()
				&& _macro.back()._message == SCI_NEWLINE)
			{
				_macro.pop_back();
			}

			_macro.push_back(recordedMacroStep(SCI_NEWLINE, 0, 0, nullptr, 0));
			return;
		}
	}

	_macro.push_back(recordedMacroStep(message, wParam, lParam));
}

// NppBigSwitch.cpp:1668-1675 — WM_FRSAVE_INT.
void NppMacroRecorder::recordSavedSnRInt(int cmd, sptr_t lParam)
{
	_macro.push_back(recordedMacroStep(cmd, 0, static_cast<uptr_t>(lParam), nullptr, recordedMacroStep::mtSavedSnR));
}

// NppBigSwitch.cpp:1677-1681 — WM_FRSAVE_STR.
void NppMacroRecorder::recordSavedSnRStr(int cmd, const char* strValue)
{
	_macro.push_back(recordedMacroStep(cmd, 0, 0, strValue, recordedMacroStep::mtSavedSnR));
}

// Notepad_plus.cpp:2847 — the second half of the RUNMULTIMACRODLG condition is
// "the saved macro list is not empty" (NppParameters::getMacroList, Phase 44).
bool NppMacroRecorder::runMultiMacroEnabled() const
{
	return (!_macro.empty() && !_recordingMacro) || !_host.macroListEmpty();
}

// NppCommands.cpp:4423-4649 — the tail of Notepad_plus::command(), verbatim:
// while recording, the ids of the first group are appended to the chain as
// menu-command steps, the second group is skipped (their Scintilla messages are
// recorded instead) and the third group drops the two unwanted text steps the
// date/time inserters leave behind.
void NppMacroRecorder::recordCommand(int id)
{
	if (!_recordingMacro)
		return;

	switch (id)
	{
		case IDM_FILE_NEW :
		case IDM_FILE_CLOSE :
		case IDM_FILE_CLOSEALL :
		case IDM_FILE_CLOSEALL_BUT_CURRENT :
		case IDM_FILE_CLOSEALL_BUT_PINNED :
		case IDM_FILE_CLOSEALL_TOLEFT :
		case IDM_FILE_CLOSEALL_TORIGHT :
		case IDM_FILE_CLOSEALL_UNCHANGED :
		case IDM_FILE_SAVE :
		case IDM_FILE_SAVEALL :
		case IDM_FILE_RELOAD :
		case IDM_EDIT_UNDO :
		case IDM_EDIT_REDO :
		case IDM_EDIT_DELETE :
		case IDM_SEARCH_FINDNEXT :
		case IDM_SEARCH_FINDPREV :
		case IDM_SEARCH_SETANDFINDNEXT :
		case IDM_SEARCH_SETANDFINDPREV :
		case IDM_SEARCH_GOTOMATCHINGBRACE :
		case IDM_SEARCH_SELECTMATCHINGBRACES :
		case IDM_SEARCH_TOGGLE_BOOKMARK :
		case IDM_SEARCH_NEXT_BOOKMARK :
		case IDM_SEARCH_PREV_BOOKMARK :
		case IDM_SEARCH_CLEAR_BOOKMARKS :
		case IDM_SEARCH_INVERSEMARKS :
		case IDM_EDIT_SELECTALL :
		case IDM_EDIT_INS_TAB :
		case IDM_EDIT_RMV_TAB :
		case IDM_EDIT_DUP_LINE :
		case IDM_EDIT_REMOVE_CONSECUTIVE_DUP_LINES :
		case IDM_EDIT_REMOVE_ANY_DUP_LINES :
		case IDM_EDIT_TRANSPOSE_LINE :
		case IDM_EDIT_SPLIT_LINES :
		case IDM_EDIT_JOIN_LINES :
		case IDM_EDIT_REMOVEEMPTYLINES :
		case IDM_EDIT_REMOVEEMPTYLINESWITHBLANK :
		case IDM_EDIT_UPPERCASE :
		case IDM_EDIT_LOWERCASE :
		case IDM_EDIT_PROPERCASE_FORCE :
		case IDM_EDIT_PROPERCASE_BLEND :
		case IDM_EDIT_SENTENCECASE_FORCE :
		case IDM_EDIT_SENTENCECASE_BLEND :
		case IDM_EDIT_INVERTCASE :
		case IDM_EDIT_RANDOMCASE :
		case IDM_EDIT_BLOCK_COMMENT :
		case IDM_EDIT_BLOCK_COMMENT_SET :
		case IDM_EDIT_BLOCK_UNCOMMENT :
		case IDM_EDIT_STREAM_COMMENT :
		case IDM_EDIT_TRIMTRAILING :
		case IDM_EDIT_TRIMLINEHEAD :
		case IDM_EDIT_TRIM_BOTH :
		case IDM_EDIT_EOL2WS :
		case IDM_EDIT_TRIMALL :
		case IDM_EDIT_TAB2SW :
		case IDM_EDIT_SW2TAB_ALL :
		case IDM_EDIT_SW2TAB_LEADING :
		case IDM_EDIT_TOGGLEREADONLY :
		case IDM_EDIT_FULLPATHTOCLIP :
		case IDM_EDIT_FILENAMETOCLIP :
		case IDM_EDIT_CURRENTDIRTOCLIP :
		case IDM_EDIT_TOGGLESYSTEMREADONLY :
		case IDM_EDIT_RTL :
		case IDM_EDIT_LTR :
		case IDM_EDIT_BEGINENDSELECT :
		case IDM_EDIT_BEGINENDSELECT_COLUMNMODE :
		case IDM_EDIT_SORTLINES_LEXICOGRAPHIC_ASCENDING :
		case IDM_EDIT_SORTLINES_LEXICOGRAPHIC_DESCENDING :
		case IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_ASCENDING :
		case IDM_EDIT_SORTLINES_LEXICO_CASE_INSENS_DESCENDING :
		case IDM_EDIT_SORTLINES_INTEGER_ASCENDING :
		case IDM_EDIT_SORTLINES_INTEGER_DESCENDING :
		case IDM_EDIT_SORTLINES_DECIMALCOMMA_ASCENDING :
		case IDM_EDIT_SORTLINES_DECIMALCOMMA_DESCENDING :
		case IDM_EDIT_SORTLINES_DECIMALDOT_ASCENDING :
		case IDM_EDIT_SORTLINES_DECIMALDOT_DESCENDING :
		case IDM_EDIT_SORTLINES_REVERSE_ORDER :
		case IDM_EDIT_SORTLINES_RANDOMLY :
		case IDM_EDIT_BLANKLINEABOVECURRENT :
		case IDM_EDIT_BLANKLINEBELOWCURRENT :
		case IDM_VIEW_FULLSCREENTOGGLE :
		case IDM_VIEW_ALWAYSONTOP :
		case IDM_VIEW_WRAP :
		case IDM_VIEW_FOLD_CURRENT :
		case IDM_VIEW_UNFOLD_CURRENT :
		case IDM_VIEW_FOLDALL :
		case IDM_VIEW_UNFOLDALL :
		case IDM_VIEW_FOLD_1 :
		case IDM_VIEW_FOLD_2 :
		case IDM_VIEW_FOLD_3 :
		case IDM_VIEW_FOLD_4 :
		case IDM_VIEW_FOLD_5 :
		case IDM_VIEW_FOLD_6 :
		case IDM_VIEW_FOLD_7 :
		case IDM_VIEW_FOLD_8 :
		case IDM_VIEW_UNFOLD_1 :
		case IDM_VIEW_UNFOLD_2 :
		case IDM_VIEW_UNFOLD_3 :
		case IDM_VIEW_UNFOLD_4 :
		case IDM_VIEW_UNFOLD_5 :
		case IDM_VIEW_UNFOLD_6 :
		case IDM_VIEW_UNFOLD_7 :
		case IDM_VIEW_UNFOLD_8 :
		case IDM_VIEW_GOTO_START :
		case IDM_VIEW_GOTO_END :
		case IDM_VIEW_GOTO_ANOTHER_VIEW :
		case IDM_VIEW_CLONE_TO_ANOTHER_VIEW :
		case IDM_VIEW_GOTO_NEW_INSTANCE :
		case IDM_VIEW_LOAD_IN_NEW_INSTANCE :
		case IDM_VIEW_SYNSCROLLV :
		case IDM_VIEW_SYNSCROLLH :
		case IDM_VIEW_TAB1 :
		case IDM_VIEW_TAB2 :
		case IDM_VIEW_TAB3 :
		case IDM_VIEW_TAB4 :
		case IDM_VIEW_TAB5 :
		case IDM_VIEW_TAB6 :
		case IDM_VIEW_TAB7 :
		case IDM_VIEW_TAB8 :
		case IDM_VIEW_TAB9 :
		case IDM_VIEW_TAB_NEXT :
		case IDM_VIEW_TAB_PREV :
		case IDM_VIEW_TAB_MOVEFORWARD :
		case IDM_VIEW_TAB_MOVEBACKWARD :
		case IDC_PREV_DOC :
		case IDC_NEXT_DOC :
		case IDM_SEARCH_GOPREVMARKER1 :
		case IDM_SEARCH_GOPREVMARKER2 :
		case IDM_SEARCH_GOPREVMARKER3 :
		case IDM_SEARCH_GOPREVMARKER4 :
		case IDM_SEARCH_GOPREVMARKER5 :
		case IDM_SEARCH_GOPREVMARKER_DEF :
		case IDM_SEARCH_GONEXTMARKER1 :
		case IDM_SEARCH_GONEXTMARKER2 :
		case IDM_SEARCH_GONEXTMARKER3 :
		case IDM_SEARCH_GONEXTMARKER4 :
		case IDM_SEARCH_GONEXTMARKER5 :
		case IDM_SEARCH_GONEXTMARKER_DEF :
		case IDM_SEARCH_STYLE1TOCLIP :
		case IDM_SEARCH_STYLE2TOCLIP :
		case IDM_SEARCH_STYLE3TOCLIP :
		case IDM_SEARCH_STYLE4TOCLIP :
		case IDM_SEARCH_STYLE5TOCLIP :
		case IDM_SEARCH_ALLSTYLESTOCLIP :
		case IDM_SEARCH_MARKEDTOCLIP :
		case IDM_SEARCH_VOLATILE_FINDNEXT :
		case IDM_SEARCH_VOLATILE_FINDPREV :
		case IDM_SEARCH_CUTMARKEDLINES :
		case IDM_SEARCH_COPYMARKEDLINES :
		case IDM_SEARCH_PASTEMARKEDLINES :
		case IDM_SEARCH_DELETEMARKEDLINES :
		case IDM_SEARCH_DELETEUNMARKEDLINES :
		case IDM_SEARCH_MARKALLEXT1 :
		case IDM_SEARCH_MARKALLEXT2 :
		case IDM_SEARCH_MARKALLEXT3 :
		case IDM_SEARCH_MARKALLEXT4 :
		case IDM_SEARCH_MARKALLEXT5 :
		case IDM_SEARCH_MARKONEEXT1 :
		case IDM_SEARCH_MARKONEEXT2 :
		case IDM_SEARCH_MARKONEEXT3 :
		case IDM_SEARCH_MARKONEEXT4 :
		case IDM_SEARCH_MARKONEEXT5 :
		case IDM_SEARCH_UNMARKALLEXT1 :
		case IDM_SEARCH_UNMARKALLEXT2 :
		case IDM_SEARCH_UNMARKALLEXT3 :
		case IDM_SEARCH_UNMARKALLEXT4 :
		case IDM_SEARCH_UNMARKALLEXT5 :
		case IDM_SEARCH_CLEARALLMARKS :
		case IDM_FORMAT_TODOS :
		case IDM_FORMAT_TOUNIX :
		case IDM_FORMAT_TOMAC :
		case IDM_VIEW_IN_FIREFOX :
		case IDM_VIEW_IN_CHROME :
		case IDM_VIEW_IN_EDGE :
		case IDM_VIEW_IN_IE :
		case IDM_EDIT_COPY_ALL_NAMES :
		case IDM_EDIT_COPY_ALL_PATHS :
		case IDM_EDIT_MULTISELECTALLWHOLEWORD :
		case IDM_EDIT_MULTISELECTALLMATCHCASEWHOLEWORD :
		case IDM_EDIT_MULTISELECTNEXT :
		case IDM_EDIT_MULTISELECTNEXTMATCHCASE :
		case IDM_EDIT_MULTISELECTNEXTWHOLEWORD :
		case IDM_EDIT_MULTISELECTNEXTMATCHCASEWHOLEWORD :
		case IDM_EDIT_MULTISELECTUNDO :
		case IDM_EDIT_MULTISELECTSSKIP :
		case IDM_EDIT_SORTLINES_LOCALE_ASCENDING :
		case IDM_EDIT_SORTLINES_LOCALE_DESCENDING :
		case IDM_EDIT_SETREADONLYFORALLDOCS :
		case IDM_EDIT_CLEARREADONLYFORALLDOCS :
		case IDM_EDIT_SORTLINES_LENGTH_ASCENDING :
		case IDM_EDIT_SORTLINES_LENGTH_DESCENDING :
		case IDM_EDIT_REDACT_SELECTION :
			_macro.push_back(recordedMacroStep(id));
			break;

		// No need to record the following commands: all they do is execute
		// Scintilla commands, which are recorded instead.
		case IDM_EDIT_CUT:
		case IDM_EDIT_COPY:
		case IDM_EDIT_PASTE:
		case IDM_EDIT_LINE_UP:
		case IDM_EDIT_LINE_DOWN:
			break;

		// The following 3 commands will insert date time string during the recording:
		// SCI_REPLACESEL will be recorded firstly, then SCI_ADDTEXT (for adding date
		// time string). So we erase these 2 unwanted commands for recording these 3
		// following commands.
		case IDM_EDIT_INSERT_DATETIME_SHORT:
		case IDM_EDIT_INSERT_DATETIME_LONG:
		case IDM_EDIT_INSERT_DATETIME_CUSTOMIZED:
		{
			size_t lastIndex = _macro.size();
			if (lastIndex >= 2)
			{
				--lastIndex;
				if (_macro[lastIndex]._message == SCI_ADDTEXT && _macro[lastIndex - 1]._message == SCI_REPLACESEL)
				{
					_macro.erase(_macro.begin() + lastIndex);
					--lastIndex;
					_macro.erase(_macro.begin() + lastIndex);
				}
			}
			_macro.push_back(recordedMacroStep(id));
		}
		break;

		default:
			break;
	}
}
