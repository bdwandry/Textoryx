// NppRunCommand.cpp — see NppRunCommand.h. The line references are
// RunDlg.cpp / Common.cpp / shellapi.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppRunCommand.h"

#include <algorithm>	// std::min (RunDlg.cpp:53)
#include <cstring>
#include <cwctype>
#include <string>

#include "NppCommon.h"	// nppExpandEnvironmentStringsW

namespace npp
{
	namespace
	{
		// The reference's MAX_PATH (Windows 260) — NppCommon.h:235: the port
		// keeps Windows path limits as literals.
		constexpr size_t MAX_PATH = 260;

		bool isCommandLineSpace(wchar_t c)
		{
			return c == L' ' || c == L'\t';
		}
	}

	std::wstring shellExecuteErrorText(int errorCode)
	{
		// Tier-3: the FormatMessageW line the reference's GetLastErrorAsString
		// (Common.cpp:1139-1160) prepends to the box, keyed by the ShellExecute
		// code it passes on. macOS has no such table, so the strings are the
		// Win32 ones — the two the port can reach are the reference's own
		// answers as captured from the live app ("Bad format." / "General
		// failure.", qa/phase60/ref-err-empty.png and ref-err-fnf.png).
		// FormatMessage's text always ends in "\r\n", which the reference's
		// concatenation relies on for the line break after it.
		switch (errorCode)
		{
			case SE_ERR_FNF:          return L"The system cannot find the file specified.\r\n";
			case SE_ERR_PNF:          return L"The system cannot find the path specified.\r\n";
			case SE_ERR_ACCESSDENIED: return L"Access is denied.\r\n";
			case SE_ERR_OOM:          return L"There is not enough memory available to process this command.\r\n";
			case SE_ERR_BADFORMAT:    return L"Bad format.\r\n";
			case SE_ERR_SHAREFAIL:    return L"Not enough disk space.\r\n";
			case SE_ERR_NOASSOC:      return L"General failure.\r\n";
			default:                  return L"(Error code: " + std::to_wstring(errorCode) + L")\r\n";
		}
	}

	std::vector<std::wstring> commandLineToArgv(const std::wstring &cmdLine)
	{
		std::vector<std::wstring> argv;
		std::wstring current;
		bool inQuotes = false;
		bool hasArg = false;
		size_t i = 0;

		while (i < cmdLine.length())
		{
			const wchar_t c = cmdLine[i];

			if (c == L'\\')
			{
				// Count the run, then look at what follows it: only a quote
				// (or the end of the line) gives the backslashes any power.
				size_t numBackslashes = 0;
				while (i + numBackslashes < cmdLine.length() && cmdLine[i + numBackslashes] == L'\\')
					++numBackslashes;

				const size_t next = i + numBackslashes;
				if (next < cmdLine.length() && cmdLine[next] == L'"')
				{
					current.append(numBackslashes / 2, L'\\');
					if (numBackslashes % 2 == 1)
					{
						// An odd run escapes the quote: a literal " , quoting
						// unchanged (so it is an ordinary character here).
						current += L'"';
						i = next + 1;
						hasArg = true;
						continue;
					}
					// Even: the backslashes are literal and the quote starts
					// (or ends) a quoted section — fall through to the quote.
					i = next;
					continue;
				}

				// Backslashes before anything else, or ending the line: literal.
				current.append(numBackslashes, L'\\');
				i = next;
				hasArg = true;
				continue;
			}

			if (c == L'"')
			{
				inQuotes = !inQuotes;
				hasArg = true;		// "" is an empty argument, not no argument
				++i;
				continue;
			}

			if (!inQuotes && isCommandLineSpace(c))
			{
				if (hasArg)
				{
					argv.push_back(current);
					current.clear();
					hasArg = false;
				}
				++i;
				continue;
			}

			current += c;
			hasArg = true;
			++i;
		}

		if (hasArg)
			argv.push_back(current);

		return argv;
	}

	int expandEnvironmentStrings(const wchar_t *src, wchar_t *dst, size_t dstLen)
	{
		if (src == nullptr || dst == nullptr || dstLen == 0)
			return 0;	// the API's failure answer (a NULL parameter)

		const std::wstring out = nppExpandEnvironmentStringsW(std::wstring(src));

		// The stored length always counts the terminator.
		const int needed = static_cast<int>(out.length() + 1);
		if (out.length() >= dstLen)
		{
			// Too small: the API reports the size it needed, and the reference
			// then force-terminates what it believes it was given — so store
			// the truncated form and keep the buffer a valid string.
			wcsncpy(dst, out.c_str(), dstLen - 1);
			dst[dstLen - 1] = L'\0';
			return needed;
		}

		wcscpy(dst, out.c_str());
		return needed;
	}

	void extractArgs(wchar_t *cmd2Exec, size_t cmd2ExecLen, wchar_t *args,
	                 size_t argsLen, const wchar_t *cmdEntier)
	{
		size_t i = 0;
		bool quoted = false;

		size_t cmdEntierLen = std::wcslen(cmdEntier);

		size_t shortest = std::min(cmd2ExecLen, argsLen);

		if (cmdEntierLen > shortest)
			cmdEntierLen = shortest - 1;

		for (; i < cmdEntierLen; ++i)
		{
			if (cmdEntier[i] == ' ' && !quoted)
				break;

			if (cmdEntier[i] == '"')
				quoted = !quoted;

			cmd2Exec[i] = cmdEntier[i];
		}
		cmd2Exec[i] = '\0';

		if (i < cmdEntierLen)
		{
			for (size_t len = cmdEntierLen; (i < len) && (cmdEntier[i] == ' ') ; ++i);

			if (i < cmdEntierLen)
			{
				for (size_t k = 0, len2 = cmdEntierLen; i <= len2; ++i, ++k)
				{
					args[k] = cmdEntier[i];
				}
			}

			// :82-87 — the trailing-space trim. The reference reads args[l-1]
			// before checking l > 0, which for a command line that ends in a
			// space ("notepad++ ") reads the element before the buffer and,
			// when that happens to be a space, writes one before it too:
			// undefined behaviour on the neighbouring buffer (Common.cpp-level
			// bug, not a documented contract). The port keeps the trim for a
			// non-empty args and skips the out-of-bounds step, which is the
			// only non-corrupting reading of it and the answer the reference
			// produces in practice (the neighbouring buffer is zero-initialised
			// at this point, so its test fails and args stays empty).
			int l = static_cast<int>(std::wcslen(args));
			if (l > 0 && args[l - 1] == ' ')
			{
				for (l -= 2 ; (l > 0) && (args[l] == ' ') ; l--);
				args[l + 1] = '\0';
			}
		}
		else
		{
			args[0] = '\0';
		}
	}

	CommandResult Command::run(const NppVarProvider &vars, const NppShellProvider &shell,
	                           const wchar_t *cwd) const
	{
		CommandResult res;

		constexpr int argsIntermediateLen = static_cast<int>(MAX_PATH * 2);
		constexpr int args2ExecLen = static_cast<int>(CURRENTWORD_MAXLENGTH + MAX_PATH * 2);

		wchar_t cmdPure[MAX_PATH]{};
		wchar_t cmdIntermediate[MAX_PATH]{};
		wchar_t cmd2Exec[MAX_PATH]{};
		wchar_t args[MAX_PATH]{};
		wchar_t argsIntermediate[argsIntermediateLen]{};
		wchar_t args2Exec[args2ExecLen]{};

		extractArgs(cmdPure, MAX_PATH, args, MAX_PATH, _cmdLine.c_str());
		int nbTchar = expandEnvironmentStrings(cmdPure, cmdIntermediate, MAX_PATH);
		if (!nbTchar)
			wcscpy(cmdIntermediate, cmdPure);
		else if (nbTchar >= static_cast<int>(MAX_PATH))
			cmdIntermediate[MAX_PATH - 1] = '\0';

		nbTchar = expandEnvironmentStrings(args, argsIntermediate, argsIntermediateLen);
		if (!nbTchar)
			wcscpy(argsIntermediate, args);
		else if (nbTchar >= argsIntermediateLen)
			argsIntermediate[argsIntermediateLen - 1] = '\0';

		expandNppEnvironmentStrs(cmdIntermediate, cmd2Exec, MAX_PATH, vars);
		expandNppEnvironmentStrs(argsIntermediate, args2Exec, args2ExecLen, vars);

		wchar_t cwd2Exec[MAX_PATH]{};
		expandNppEnvironmentStrs(cwd, cwd2Exec, MAX_PATH, vars);

		res.shellCode = shell.openWith(cmd2Exec, args2Exec, cwd2Exec);
		res.cmd2Exec = cmd2Exec;
		res.args2Exec = args2Exec;

		// :240-259 — "greater than 32" is the success answer, everything else
		// is the box (the reference's darkMessageBoxW, MB_ICONINFORMATION).
		if (res.shellCode <= kShellExecuteSuccessAbove)
		{
			std::wstring errorMsg;
			errorMsg += shellExecuteErrorText(res.shellCode);
			errorMsg += L"An attempt was made to execute the below command.";
			errorMsg += L"\n----------------------------------------------------------";
			errorMsg += L"\nCommand: ";
			errorMsg += cmd2Exec;
			errorMsg += L"\nArguments: ";
			errorMsg += args2Exec;
			errorMsg += L"\nError Code: ";
			errorMsg += std::to_wstring(res.shellCode);
			errorMsg += L"\n----------------------------------------------------------";
			res.errorText = errorMsg;
		}

		return res;
	}

} // namespace npp
