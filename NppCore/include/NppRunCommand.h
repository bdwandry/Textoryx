// NppRunCommand.h — the Run dialog's command pipeline (Phase 60).
//
// Windows sources: PowerEditor/src/WinControls/StaticDialog/RunDlg/RunDlg.h:40-58
// (the Command class) and RunDlg.cpp:46-93 (extractArgs) + :202-262
// (Command::run). The $(...) expansion half of the pipeline was already ported
// in Phase 59 (NppInternalVars.h), and %NAME%/$NAME expansion is the Tier-3
// nppExpandEnvironmentStringsW (NppCommon.h) — this file is the rest: the split
// into "program to run" + "arguments", the buffer pipeline that expands both,
// and the ShellExecute call with its failure-box text.
//
// Why the pipeline lives in NppCore: every step of it is pure string work with
// a documented failure table, so the suite can pin it (extractArgs' quirks, the
// truncation rules, the error text) without a window or a process. Only the
// last step touches the platform, and it goes through the NppShellProvider
// seam below — the same shape Phase 59 used for the variable provider.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * ::ExpandEnvironmentStringsW(src, dst, n) → nppExpandEnvironmentStringsW
//     (Tier-3) behind npp::expandEnvironmentStrings() below, which keeps the
//     API's three return cases (0 = failure, n = stored length including the
//     terminator, n > dstLen = too small and nothing stored).
//   * ::ShellExecute(hWnd, L"open", cmd, args, cwd, SW_SHOW) → the
//     NppShellProvider seam (Tier-2, implemented in Sources/App).
//   * GetLastErrorAsString (Common.cpp:1139-1160, FormatMessageW) →
//     npp::shellExecuteErrorText() below (Tier-3: the message text per
//     ShellExecute return code, since macOS has no FormatMessage table).
//   * HINSTANCE (the > 32 success test, RunDlg.cpp:240-244) → int, same test.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <string>
#include <vector>

#include "NppInternalVars.h"	// npp::NppVarProvider, CURRENTWORD_MAXLENGTH

namespace npp
{
	// shellapi.h — the ShellExecute return codes RunDlg.cpp:244-258 can
	// surface. They double as the Win32 error codes the reference hands to
	// FormatMessageW, which is why the text table is keyed by them.
	enum ShellExecuteResult
	{
		SE_ERR_FNF          = 2,	// file not found
		SE_ERR_PNF          = 3,	// path not found
		SE_ERR_ACCESSDENIED = 5,	// access denied
		SE_ERR_OOM          = 8,	// out of memory
		SE_ERR_BADFORMAT    = 11,	// bad format (the empty-command answer)
		SE_ERR_SHAREFAIL    = 26,	// share fail
		SE_ERR_NOASSOC      = 31,	// no association (the unresolvable answer)
	};

	// Anything above this is success: "If the function succeeds, it returns a
	// value greater than 32" (the MSDN lines RunDlg.cpp:240-243 quote).
	constexpr int kShellExecuteSuccessAbove = 32;

	// Common.cpp:1139-1160 GetLastErrorAsString — Tier-3: the FormatMessageW
	// text of the codes above, with the trailing "\r\n" FormatMessage appends.
	// The two the port can actually reach (SE_ERR_BADFORMAT for an empty
	// command, SE_ERR_NOASSOC for an unresolvable one) are the reference's own
	// answers, captured from the live app (qa/phase60/ref-err-empty.png and
	// ref-err-fnf.png: "Bad format." and "General failure.").
	std::wstring shellExecuteErrorText(int errorCode);

	// shellapi.h CommandLineToArgvW — the split a child process sees. Windows
	// hands the target the argument *string* and the C runtime splits it with
	// these rules; NSTask takes argv, so the port splits it the same way
	// (Tier-3):
	//   * whitespace outside quotes separates arguments;
	//   * 2n backslashes before a quote → n backslashes, the quote toggles
	//     quoting;
	//   * 2n+1 backslashes before a quote → n backslashes + one literal quote;
	//   * backslashes before anything else are literal.
	std::vector<std::wstring> commandLineToArgv(const std::wstring &cmdLine);

	// ExpandEnvironmentStringsW's buffer semantics over the Tier-3 expander
	// (NppCommon.h): 0 = failure, otherwise the stored length *including* the
	// terminator. When the buffer is too small Windows stores nothing and
	// reports the size it needed — which is what the reference's
	// `nbTchar >= MAX_PATH` branch then trims around.
	int expandEnvironmentStrings(const wchar_t *src, wchar_t *dst, size_t dstLen);

	// The ShellExecute seam. hWnd is only the owner window (the port's window
	// layer keeps that reference itself), so the seam carries the three strings
	// the reference's call forwards. The answer is the ShellExecute return
	// code: > 32 launched, 2..32 is one of the codes above.
	struct NppShellProvider
	{
		virtual ~NppShellProvider() = default;
		virtual int openWith(const wchar_t *cmd, const wchar_t *args,
		                     const wchar_t *cwd) const = 0;
	};

	// Everything RunDlg.cpp:202-262 computes, so the caller can show the box.
	// The reference shows it inside run(); the port hands the text over, which
	// is what the dispatcher's messageBoxOk seam consumes.
	struct CommandResult
	{
		int shellCode = kShellExecuteSuccessAbove + 1;	// success until proven otherwise
		std::wstring cmd2Exec;
		std::wstring args2Exec;
		std::wstring errorText;		// the box body, empty when the launch worked

		bool failed() const { return shellCode <= kShellExecuteSuccessAbove; }
	};

	// RunDlg.h:40-58 Command. _cmdLine is the reference's member of the same
	// name: the dialog's combo text, or a saved user command's <Command> text.
	class Command
	{
	public:
		explicit Command(const std::wstring &cmdLine) : _cmdLine(cmdLine) {}

		const std::wstring &cmdLine() const { return _cmdLine; }
		void setCmdLine(const std::wstring &cmdLine) { _cmdLine = cmdLine; }

		// Command::run(hWnd) — the cwd the dialog and the Run menu pass is "."
		// (RunDlg.cpp:204), i.e. the process's own working directory.
		CommandResult run(const NppVarProvider &vars, const NppShellProvider &shell,
		                  const wchar_t *cwd = L".") const;

	private:
		std::wstring _cmdLine;
	};

	// RunDlg.cpp:46-93 (Command::extractArgs, the class-private static) —
	// verbatim, including the quirks:
	//  * the scan stops at the first space outside quotes, so a quoted program
	//    path keeps its spaces and everything after it becomes the arguments;
	//  * both outputs are capped by the smaller of the two buffer lengths
	//    (`shortest`), and the argument copy runs to `cmdEntierLen` *inclusive*
	//    — it copies the terminator too, then trims trailing spaces;
	//  * a program that fills the whole input leaves args[0] = '\0'.
	void extractArgs(wchar_t *cmd2Exec, size_t cmd2ExecLen, wchar_t *args,
	                 size_t argsLen, const wchar_t *cmdEntier);

} // namespace npp
