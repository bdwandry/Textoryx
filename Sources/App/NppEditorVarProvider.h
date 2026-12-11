// NppEditorVarProvider.h — the $(INTERNAL_VAR) answers of the live editor
// (Phase 60; Phase 59 kept this class inside NppPrinter.mm).
//
// Windows sources: PowerEditor/src/NppBigSwitch.cpp:1071-1240 — the
// RUNCOMMAND_USER message handlers the reference reaches through
// ::SendMessage(hWnd, RUNCOMMAND_USER + var, wParam, lParam). The engine that
// asks those questions is npp::expandNppEnvironmentStrs (NppInternalVars.h),
// whose HWND parameter this class replaces.
//
// It lives in its own file because it has three users now, not one:
//   * Printer.cpp:270-321 — the print header/footer pipeline (Phase 59,
//     Sources/App/NppPrinter.mm);
//   * RunDlg.cpp:232-236 — the Run dialog's command line (Phase 60,
//     Sources/App/NppRunDialog.mm);
//   * NppCommands.cpp:4405 — a Run-menu user command (Phase 60,
//     Sources/App/NppCommandDispatcher.mm).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Foundation/Foundation.h>

#include "NppInternalVars.h"

@class NppEditorView;

namespace npp
{
	// The provider over the dispatcher's current editor view. The view is not
	// owned (the print runs modal over the live view, and the Run dialog reads
	// it while it is on screen), so the reference is weak-ish in the
	// __unsafe_unretained sense: every user runs on the stack of a call that
	// keeps the view alive.
	class NppEditorVarProvider : public NppVarProvider
	{
	public:
		explicit NppEditorVarProvider(NppEditorView *ev) : _ev(ev) {}

		// NppBigSwitch.cpp:1235-1242 — CURRENT_LINE / CURRENT_COLUMN return
		// their values through the message return.
		intptr_t valueFor(int varId) const override;

		// NppBigSwitch.cpp:1071-1233 — the string answers.
		void stringFor(int varId, wchar_t *buf, size_t bufLen) const override;

	private:
		NppEditorView *__unsafe_unretained _ev;
	};
}
