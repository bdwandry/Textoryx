// NppMacShellProvider.h — the ShellExecute("open") seam on macOS (Phase 60).
//
// Windows source: RunDlg.cpp:238 — ::ShellExecute(hWnd, L"open", cmd2Exec,
// args2Exec, cwd2Exec, SW_SHOW), whose return code drives the failure box at
// :244-259. The interface it implements is npp::NppShellProvider
// (NppCore/include/NppRunCommand.h).
//
// Tier-2 mapping of the verb "open" (docs/PLATFORM_MAPPING.md). ShellExecute
// dispatches on what the target *is*, and the port asks the same question:
//
//   target                                  Windows                     macOS
//   empty command                           SE_ERR_BADFORMAT (11)      SE_ERR_BADFORMAT (11)
//   "scheme://…"                            registered handler          NSWorkspace openURL:
//   existing directory                      Explorer                    Finder (openURL:)
//   existing .app bundle                    the app                     LaunchServices (openURL:)
//   existing other file                     the associated app          LaunchServices (openURL:)
//   existing executable                     CreateProcess + args        NSTask + argv + cwd
//   bare name on %PATH%                     CreateProcess + args        $PATH lookup + NSTask
//   anything else                           SE_ERR_NOASSOC (31)         SE_ERR_NOASSOC (31)
//
// The two failure codes and their texts are the reference's own answers,
// captured from the live app (qa/phase60/ref-err-empty.png, ref-err-fnf.png).
//
// Documented deltas:
//   * Arguments reach the child only on the executable path. A Windows file
//     association takes a parameter string too, but LaunchServices hands an
//     associated document to its app without argv — the same loss the port's
//     other ShellExecute seams already document (NppCommandDispatcher.mm's
//     NppOpenURL family).
//   * SW_SHOW has no counterpart: a macOS process decides its own activation,
//     and nothing here starts a GUI app minimized. Tier-4 drop.
//   * The launch is asynchronous by nature (NSTask/LaunchServices). The
//     reference's "greater than 32" also only means "the request was accepted",
//     so the port returns the same answer as soon as the task is started; a
//     child that dies afterwards is the child's business, exactly as on Windows.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "NppRunCommand.h"

namespace npp
{
	class NppMacShellProvider : public NppShellProvider
	{
	public:
		// ShellExecute(hWnd, "open", cmd, args, cwd, SW_SHOW). hWnd is left
		// out: the port's window layer owns its own parenting decisions, and
		// NSWorkspace/NSTask take no owner window here.
		int openWith(const wchar_t *cmd, const wchar_t *args,
		             const wchar_t *cwd) const override;
	};
}
