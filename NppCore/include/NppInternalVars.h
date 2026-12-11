// NppInternalVars.h — the $(INTERNAL_VAR) expansion engine (Phase 59).
//
// Windows sources: WinControls/StaticDialog/RunDlg/RunDlg.cpp:99-122 (whichVar)
// and :124-190 (expandNppEnvironmentStrs), the RunDlg.h:24-38 constants, and
// the RUNCOMMAND_USER message ids of Notepad_plus_msgs.h:1042-1054. The
// reference keeps these two functions in RunDlg.cpp because the Run dialog was
// their first user; Printer.cpp:270/279/288/303/312/321 (the print header and
// footer pipeline) is the other caller, and the port's Run dialog (IDM_RUN,
// whose menu is Phase 24, dialog not ported yet) will be the third. The engine
// therefore lives in NppCore, where both callers reach it without a dialog.
//
// The HWND parameter becomes the NppVarProvider seam below: the reference
// resolves every variable through ::SendMessage(hWnd, RUNCOMMAND_USER + var,
// ...), whose handlers live in NppBigSwitch.cpp:1071-1240; the port's provider
// implements those handlers directly (Sources/App/NppPrinter.mm's
// NppEditorVarProvider is the one implementation so far).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <cstdint>

// RunDlg.h:24 — CURRENTWORD_MAXLENGTH (the INTERNET_MAX_URL_LENGTH-ish cap the
// NPPM_GETCURRENTWORD/NPPM_GETCURRENTLINESTR handlers size their buffers with).
#define CURRENTWORD_MAXLENGTH 2048

namespace npp
{

	// Notepad_plus_msgs.h:1042-1054 — the RUNCOMMAND_USER variable ids, verbatim
	// values (RUNCOMMAND_USER + id is the reference's message number).
	enum NppInternalVarId
	{
		VAR_NOT_RECOGNIZED = 0,
		FULL_CURRENT_PATH  = 1,
		CURRENT_DIRECTORY  = 2,
		FILE_NAME          = 3,
		NAME_PART          = 4,
		EXT_PART           = 5,
		CURRENT_WORD       = 6,
		NPP_DIRECTORY      = 7,
		CURRENT_LINE       = 8,
		CURRENT_COLUMN     = 9,
		NPP_FULL_FILE_PATH = 10,
		GETFILENAMEATCURSOR = 11,
		CURRENT_LINESTR    = 12
	};

	// The SendMessage seam. The reference's expandNppEnvironmentStrs asks the
	// Notepad_plus window two kinds of questions per recognized variable
	// (NppBigSwitch.cpp:1071-1240):
	//
	//   ::SendMessage(hWnd, RUNCOMMAND_USER + var, 0, 0)                    — the
	//     numeric answers (CURRENT_LINE, CURRENT_COLUMN return the value);
	//   ::SendMessage(hWnd, RUNCOMMAND_USER + var, CURRENTWORD_MAXLENGTH,
	//               (LPARAM)expandedStr)                                     — the
	//     string answers (the path family, CURRENT_WORD, the NPP directory
	//     pair, CURRENT_LINESTR copy into the buffer and return BOOL).
	//
	// A too-small buffer answers FALSE and leaves the buffer untouched
	// (NppBigSwitch.cpp:1096-1103/1140-1148/1223-1231), so stringFor leaves
	// buf untouched in that case too.
	struct NppVarProvider
	{
		virtual ~NppVarProvider() = default;

		// wParam = lParam = 0 — the value-returning messages. Only CURRENT_LINE
		// and CURRENT_COLUMN are ever asked this way (RunDlg.cpp:161-165).
		virtual intptr_t valueFor(int varId) const = 0;

		// wParam = bufLen, lParam = buf — the buffer-filling messages.
		virtual void stringFor(int varId, wchar_t *buf, size_t bufLen) const = 0;
	};

	// RunDlg.cpp:99-122 — verbatim (lstrcmp is the case-sensitive compare, so
	// wcscmp is the same question; the eleven names live in the .cpp).
	int whichVar(const wchar_t *str);

	// RunDlg.cpp:124-190 — verbatim, including the quirks:
	//  * an unrecognized name or an unclosed "$(" rewinds i to the '$' and
	//    copies just that one character, so the outer ++i rescans "$(...)"
	//    literally and the token passes through unchanged;
	//  * the "$(" scan runs to wcslen(strSrc) (the whole remainder), and the
	//    outer loop bound is the length taken at entry;
	//  * the name buffer is MAX_PATH wide (260), the expanded value buffer
	//    CURRENTWORD_MAXLENGTH (2048), and the destination writes stop at
	//    strDestLen - 1, then the terminator lands at j.
	void expandNppEnvironmentStrs(const wchar_t *strSrc, wchar_t *stringDest,
	                              size_t strDestLen, const NppVarProvider &provider);

} // namespace npp
