// NppCmdLine.cpp — the command-line parser (winmain.cpp:100-425 + 744-887).
// Phase 68. See NppCmdLine.h for the tier mapping and the reason each rule
// exists; this file is the reference's code with the Win32 calls replaced by the
// port's own (docs/PLATFORM_MAPPING.md):
//
//   lstrcmp(a, b)                     -> a == b (both are exact, case-sensitive)
//   PathIsRelative(p)                 -> p[0] != '/' (POSIX: one test is the
//                                         whole answer — there is no drive
//                                         letter and no UNC prefix to consider)
//   GetFullPathName(p, MAX_PATH, ...) -> nppGetFullPathName(p) (lexical, cwd
//                                         based, no symlink resolution)
//   getDriveLetter() + ':'            -> Tier-1 drop: a rooted path is already
//                                         absolute on POSIX, so the branch that
//                                         prefixes a drive has nothing to do
//   NppParameters::getLangIDFromStr   -> the port's own (Phase 35, verbatim)
//   NppParameters::getLocPathFromStr  -> the table at the bottom of this file
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppCmdLine.h"

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cwchar>
#include <stdexcept>

#include "FileNameStringSplitter.h"   // NPP_MAX_PATH
#include "NppCommon.h"                // nppGetFullPathName, stringToLower, stringReplace, string2wstring
#include "NppProductName.h"           // NppProductName — the name the loading-time box gives

// The three Win32 string helpers the reference's code is written with. The
// port's core deliberately does not define them process-wide — the opt-in
// NppCore/include/wincompat layer does that for migrating plugins
// (docs/PLUGIN_MIGRATION.md §3) and the core has no reason to shadow the SDK
// names; these three are file-local so the ported functions below keep the
// reference's exact shape. lstrcmp is the exact, case-sensitive compare
// (lstrcmpi, the linguistic one, is not used here and is deliberately not
// defined).
static size_t lstrlen(const wchar_t* s) { return std::wcslen(s); }
static wchar_t* lstrcpy(wchar_t* dest, const wchar_t* src) { return std::wcscpy(dest, src); }
static int lstrcmp(const wchar_t* a, const wchar_t* b) { return std::wcscmp(a, b); }

// Windows LONG — the type CmdLineParams::_point's members are read through
// (winmain.cpp:799-800). The port's NppDockPoint members are `long` already.
typedef long LONG;

// ---------------------------------------------------------------------------
// parseCommandLine — winmain.cpp:117-200, verbatim (see the header for what the
// three quoting states mean). `new`/`delete[]` become a std::vector<wchar_t> so
// the buffer is exception-safe; the algorithm, including the
// `cmdLinePtr[i] = 0` zapping that turns the single allocation into a token
// list of overlapping C strings, is unchanged.
// ---------------------------------------------------------------------------
void parseCommandLine(const wchar_t* commandLine, ParamVector& paramVector)
{
	if (!commandLine)
		return;

	std::vector<wchar_t> buf(lstrlen(commandLine) + 1);
	wchar_t* cmdLine = buf.data();
	lstrcpy(cmdLine, commandLine);

	wchar_t* cmdLinePtr = cmdLine;

	bool isBetweenFileNameQuotes = false;
	bool isStringInArg = false;
	bool isInWhiteSpace = true;

	int zArg = 0; // for "-z" argument: Causes Notepad++ to ignore the next command line argument (a single word, or a phrase in quotes).
	              // The only intended and supported use for this option is for the Notepad Replacement syntax.

	bool shouldBeTerminated = false; // If "-z" argument has been found, zArg value will be increased from 0 to 1.
	                                 // then after processing next argument of "-z", zArg value will be increased from 1 to 2.
	                                 // when zArg == 2 shouldBeTerminated will be set to true - it will trigger the treatment which consider the rest as a argument, with or without white space(s).

	size_t commandLength = lstrlen(cmdLinePtr);
	std::vector<wchar_t *> args;
	for (size_t i = 0; i < commandLength && !shouldBeTerminated; ++i)
	{
		switch (cmdLinePtr[i])
		{
			case '\"': //quoted filename, ignore any following whitespace
			{
				if (!isStringInArg && !isBetweenFileNameQuotes && i > 0 && cmdLinePtr[i-1] == '=')
				{
					isStringInArg = true;
				}
				else if (isStringInArg)
				{
					isStringInArg = false;
				}
				else if (!isBetweenFileNameQuotes)	//" will always be treated as start or end of param, in case the user forgot to add an space
				{
					args.push_back(cmdLinePtr + i + 1);	//add next param(since zero terminated original, no overflow of +1)
					isBetweenFileNameQuotes = true;
					cmdLinePtr[i] = 0;

					if (zArg == 1)
					{
						++zArg; // zArg == 2
					}
				}
				else //if (isBetweenFileNameQuotes)
				{
					isBetweenFileNameQuotes = false;
					//because we don't want to leave in any quotes in the filename, remove them now (with zero terminator)
					cmdLinePtr[i] = 0;
				}
				isInWhiteSpace = false;
			}
			break;

			case '\t': //also treat tab as whitespace
			case ' ':
			{
				isInWhiteSpace = true;
				if (!isBetweenFileNameQuotes && !isStringInArg)
				{
					cmdLinePtr[i] = 0;		//zap spaces into zero terminators, unless its part of a filename

					size_t argsLen = args.size();
					if (argsLen > 0 && lstrcmp(args[argsLen-1], L"-z") == 0)
						++zArg; // "-z" argument is found: change zArg value from 0 (initial) to 1
				}
			}
			break;

			default: //default wchar_t, if beginning of word, add it
			{
				if (!isBetweenFileNameQuotes && !isStringInArg && isInWhiteSpace)
				{
					args.push_back(cmdLinePtr + i);	//add next param
					if (zArg == 2)
					{
						shouldBeTerminated = true; // stop the processing, and keep the rest string as it in the vector
					}

					isInWhiteSpace = false;
				}
			}
			break;
		}
	}
	paramVector.assign(args.begin(), args.end());
}

// ---------------------------------------------------------------------------
// convertParamsToNotepadStyle — winmain.cpp:202-214, verbatim. Not a case
// fold: the reference compares with lstrcmp against "/p" and "/P" only, so "/P "
// or "/p " (with a trailing space, which cannot happen after the tokenizer) and
// "/Print" are not converted.
// ---------------------------------------------------------------------------
void convertParamsToNotepadStyle(ParamVector& params)
{
	for (auto it = params.begin(); it != params.end(); ++it)
	{
		if (lstrcmp(it->c_str(), L"/p") == 0 || lstrcmp(it->c_str(), L"/P") == 0)
		{
			it->assign(L"-quickPrint");
		}
	}
}

// ---------------------------------------------------------------------------
// stripIgnoredParams — winmain.cpp:415-427, verbatim. "-z" and the argument
// after it disappear; a trailing "-z" with nothing after it is just dropped.
// ---------------------------------------------------------------------------
void stripIgnoredParams(ParamVector & params)
{
	for (auto it = params.begin(); it != params.end(); )
	{
		if (lstrcmp(it->c_str(), L"-z") == 0)
		{
			auto nextIt = std::next(it);
			if ( nextIt != params.end() )
			{
				params.erase(nextIt);
			}
			it = params.erase(it);
		}
		else
		{
			++it;
		}
	}
}

// NppCmdLine.h — the port's own step, and the reason it looks so much like the one
// above is that it is the same problem: an argument convention that is not ours has
// reached argv, and the reference's answer to an unconsumed token ("it is a file") is
// the wrong answer for it. Called after every flag has had its chance to erase itself,
// so anything still standing here is a token no flag claimed; the pair is recognised by
// its value, because YES and NO are what NSUserDefaults writes and what Xcode injects.
void nppStripAppKitArgumentDomainPairs(ParamVector & params)
{
	for (auto it = params.begin(); it != params.end(); )
	{
		// A defaults key: a switch with no path in it. `-C:\dir\f` and `/a/b` are the
		// reference's own switch-with-path shapes and must stay files.
		const bool isDefaultsKey = it->size() > 1
		                           && ((*it)[0] == L'-' || (*it)[0] == L'/')
		                           && it->find_first_of(L"/\\:") == std::wstring::npos;
		const auto nextIt = std::next(it);
		if (isDefaultsKey && nextIt != params.end() && (*nextIt == L"YES" || *nextIt == L"NO"))
		{
			// The first erase's return value is thrown away ON PURPOSE, and the shape of
			// this loop is the reference's (winmain.cpp:415-427) for a reason: erasing the
			// value yields the element after the VALUE, which for a pair at the end of the
			// line is end(), and `erase(end())` is not a no-op — measured 2026-12-11, the
			// first version of this function kept that iterator and died on libc++'s
			// hardening assertion "__position != end() failed: vector::erase(iterator)
			// called with a non-dereferenceable iterator" before the window ever appeared.
			// The key's iterator stays valid across the first erase because it precedes
			// what was removed, so it is the one that gets erased second, and only its
			// return value names where the loop continues.
			params.erase(nextIt);
			it = params.erase(it);
		}
		else
		{
			++it;
		}
	}
}

// ---------------------------------------------------------------------------
// isInList — winmain.cpp:216-228, verbatim, including the erase: a flag that is
// consumed never reaches the file list. (The reference's loop erases and
// returns, so only the first occurrence is consumed — a repeated flag is
// therefore *also* opened as a file named "-ro". Kept.)
// ---------------------------------------------------------------------------
bool isInList(const wchar_t *token2Find, ParamVector& params, bool eraseArg /* = true */)
{
	for (auto it = params.begin(); it != params.end(); ++it)
	{
		if (lstrcmp(token2Find, it->c_str()) == 0)
		{
			if (eraseArg) params.erase(it);
			return true;
		}
	}
	return false;
}

// ---------------------------------------------------------------------------
// getParamVal / getParamValFromString — winmain.cpp:230-271, verbatim. The
// glued-value form needs no '=' ("-c12"), the string form matches a prefix and
// returns the remainder; an empty remainder fails WITHOUT consuming the token.
// ---------------------------------------------------------------------------
bool getParamVal(wchar_t c, ParamVector & params, std::wstring & value)
{
	value = L"";
	size_t nbItems = params.size();

	for (size_t i = 0; i < nbItems; ++i)
	{
		const wchar_t * token = params.at(i).c_str();
		if (token[0] == '-' && lstrlen(token) >= 2 && token[1] == c) //dash, and enough chars
		{
			value = (token+2);
			if (value.empty())
				return false;

			params.erase(params.begin() + i);
			return true;
		}
	}
	return false;
}

bool getParamValFromString(const wchar_t *str, ParamVector & params, std::wstring & value)
{
	value = L"";
	size_t nbItems = params.size();

	for (size_t i = 0; i < nbItems; ++i)
	{
		const wchar_t * token = params.at(i).c_str();
		std::wstring tokenStr = token;
		size_t pos = tokenStr.find(str);
		if (pos != std::wstring::npos && pos == 0)
		{
			value = (token + lstrlen(str));
			if (value.empty())
				return false;

			params.erase(params.begin() + i);
			return true;
		}
	}
	return false;
}

// ---------------------------------------------------------------------------
// -l and -L — winmain.cpp:273-289, verbatim. -l's answer is L_EXTERNAL when the
// flag is absent, which is exactly the CmdLineParams default and exactly what
// loadCommandlineParams compares against (`lt != L_EXTERNAL`) before applying a
// language. -L is lowercased and '_' becomes '-' before the lookup, so
// `-Lzh_HANS` and `-Lzh-Hans` are the same request.
// ---------------------------------------------------------------------------
LangType getLangTypeFromParam(ParamVector & params)
{
	std::wstring langStr;
	if (!getParamVal('l', params, langStr))
		return L_EXTERNAL;
	return NppParameters::getLangIDFromStr(langStr.c_str());
}

std::wstring getLocalizationPathFromParam(ParamVector & params)
{
	std::wstring locStr;
	if (!getParamVal('L', params, locStr))
		return L"";
	locStr = stringToLower(stringReplace(locStr, L"_", L"-")); // convert to lowercase format with "-" as separator
	return nppLocPathFromLangCode(locStr);
}

// ---------------------------------------------------------------------------
// getNumberFromParam — winmain.cpp:291-316, verbatim. std::stoll's three
// catch-alls all answer -1, and isParamePresent stays TRUE: the flag was seen,
// its value was junk. winmain.cpp:796-800 stores that -1 into _line2go/_column2go/
// _pos2go, and loadCommandlineParams only acts on a value >= 0, so a junk value
// opens the file without jumping anywhere. -x/-y are the exception: their
// validity flag IS the answer, so -x0 is a real position and -x alone is not.
// ---------------------------------------------------------------------------
intptr_t getNumberFromParam(char paramName, ParamVector & params, bool & isParamePresent)
{
	std::wstring numStr;
	if (!getParamVal(paramName, params, numStr))
	{
		isParamePresent = false;
		return -1;
	}
	isParamePresent = true;

	long long res = -1;
	try {
		res = std::stoll(numStr);
	}
	catch (const std::invalid_argument&) // not a number
	{
		return -1;
	}
	catch (const std::out_of_range&) // number is too large
	{
		return -1;
	}
	catch (...)
	{
		return -1;
	}

	return static_cast<intptr_t>(res);
}

// ---------------------------------------------------------------------------
// -qn= / -qt= / -qf= — winmain.cpp:318-345, verbatim. The three are tried in
// order and the first one present wins; a matched pair of surrounding quotes is
// stripped; -qf's value is made an absolute path (the file is read later, by
// Notepad_plus_Window.cpp:388-415).
// ---------------------------------------------------------------------------
std::wstring getEasterEggNameFromParam(ParamVector & params, unsigned char & type)
{
	std::wstring EasterEggName;
	if (!getParamValFromString(L"-qn=", params, EasterEggName))  // get internal easter egg
	{
		if (!getParamValFromString(L"-qt=", params, EasterEggName)) // get user quote from cmdline argument
		{
			if (!getParamValFromString(L"-qf=", params, EasterEggName)) // get user quote from a content of file
				return L"";
			else
			{
				type = 2; // quote content in file
			}
		}
		else
			type = 1; // commandline quote
	}
	else
		type = 0; // easter egg

	if (EasterEggName.c_str()[0] == '"' && EasterEggName.c_str()[EasterEggName.length() - 1] == '"')
	{
		EasterEggName = EasterEggName.substr(1, EasterEggName.length() - 2);
	}

	if (type == 2)
		EasterEggName = nppRelativeFilePathToFullFilePath(EasterEggName);

	return EasterEggName;
}

// ---------------------------------------------------------------------------
// -qSpeed — winmain.cpp:347-357, verbatim. std::stoi with a null base (so
// "0x2" parses as 0 and then fails the range test), 0 and 4+ both answer -1.
// ---------------------------------------------------------------------------
int getGhostTypingSpeedFromParam(ParamVector & params)
{
	std::wstring speedStr;
	if (!getParamValFromString(L"-qSpeed", params, speedStr))
		return -1;

	int speed = std::stoi(speedStr, 0);
	if (speed <= 0 || speed > 3)
		return -1;

	return speed;
}

// ---------------------------------------------------------------------------
// argv -> tokens. Tier-2: the reference tokenizes a string because Windows
// hands it one; the kernel already cut argv for us, so the port reads argv
// directly and does NOT re-tokenize — re-running the quotes through
// parseCommandLine here would split a legitimate path like "/tmp/my file.txt",
// which argv delivered as one argument on purpose.
// ---------------------------------------------------------------------------
ParamVector nppCmdLineTokens(int argc, const char* const argv[])
{
	ParamVector tokens;
	for (int i = 1; i < argc; ++i)
	{
		if (!argv[i])
			continue;
		tokens.push_back(string2wstring(argv[i]));
	}
	return tokens;
}

// The reference's cmdLineString is pCmdLine — everything after the module name,
// exactly as the shell wrote it (winmain.cpp:741). The port rebuilds that shape
// from argv, quoting a token that contains whitespace so the string reads back
// as the same token list through parseCommandLine.
std::wstring nppCmdLineString(const ParamVector& tokens)
{
	std::wstring line;
	for (size_t i = 0; i < tokens.size(); ++i)
	{
		const std::wstring& t = tokens[i];
		if (i != 0)
			line += L' ';
		if (t.empty())
		{
			line += L"\"\"";
			continue;
		}
		if (t.find_first_of(L" \t") != std::wstring::npos)
		{
			line += L'"';
			line += t;
			line += L'"';
		}
		else
			line += t;
	}
	return line;
}

// ---------------------------------------------------------------------------
// relativeFilePathToFullFilePath — Common.cpp:145-170. Tier-1: the branch that
// prefixes a drive letter to a path starting with '/' or '\\' has nothing to do
// on POSIX, where a leading '/' already is the whole of "absolute".
// ---------------------------------------------------------------------------
std::wstring nppRelativeFilePathToFullFilePath(const std::wstring& path)
{
	if (path.empty())
		return path;

	const bool isRelative = path[0] != L'/';
	if (isRelative)
		return nppGetFullPathName(path);

	return path;
}

// ---------------------------------------------------------------------------
// winmain.cpp:871-887 — the quoted file-name string. Note the exact shape:
// every entry is wrapped in quotes and followed by ONE space, including the
// last one, which is what lets FileNameStringSplitter end its scan cleanly.
// An empty token is skipped (the reference's `if (currentFile[0])`).
// ---------------------------------------------------------------------------
std::wstring nppQuotedFileNames(const ParamVector& files)
{
	std::wstring quotFileNames = L"";
	size_t nbFilesToOpen = files.size();

	for (size_t i = 0; i < nbFilesToOpen; ++i)
	{
		const wchar_t * currentFile = files.at(i).c_str();
		if (currentFile[0])
		{
			//check if relative or full path. Relative paths don't have a colon for driveletter

			quotFileNames += L"\"";
			quotFileNames += nppRelativeFilePathToFullFilePath(files.at(i));
			quotFileNames += L"\" ";
		}
	}
	return quotFileNames;
}

// ---------------------------------------------------------------------------
// The whole winmain.cpp:744-835 sequence. The order is the reference's and it is
// load-bearing: isInList runs first (so "-ro" is never a file), then the value
// flags, then — per the reference's own comment — the numbered flags last, so
// "-c" cannot eat a file named "-c12"... nor a language named "-l": every one of
// these calls erases what it consumed, and the leftovers are the files.
// ---------------------------------------------------------------------------
CmdLineParams nppParseCmdLine(ParamVector& params, NppParameters& nppParameters,
                              bool& isMultiInst)
{
	CmdLineParams cmdLineParams;

	// winmain.cpp:729 — `std::wstring cmdLineString = pCmdLine` runs BEFORE a
	// single token is consumed, so the stored line is the whole command line and
	// not what the flags leave behind. It is the string COPYDATA_FULL_CMDLINE
	// carries to the first instance (winmain.cpp:941-944) and the one
	// NPPM_GETCMDLINEARGS answers with.
	nppParameters.setCmdLineString(nppCmdLineString(params));

	// winmain.cpp:734-740 — the Notepad-compatibility pre-pass, ahead of the flag
	// list: "-z" and its argument go away first (so the argument cannot be read as
	// a flag), then /P becomes -quickPrint. The flag itself only needs to be
	// consumed: the reference's asNotepadStyle() answer comes from the
	// asNotepad.xml file in the module directory (Parameters.cpp:1174-1178), not
	// from this token, and main.mm applies that override after load().
	stripIgnoredParams(params);
	if (isInList(FLAG_NOTEPAD_COMPATIBILITY, params))
	{
		convertParamsToNotepadStyle(params);
	}

	bool isParamePresent;
	isMultiInst = isInList(FLAG_MULTI_INSTANCE, params);
	bool doFunctionListExport = isInList(FLAG_FUNCLSTEXPORT, params);
	bool doPrintAndQuit = isInList(FLAG_PRINTANDQUIT, params);

	cmdLineParams._displayCmdLineArgs = isInList(FLAG_HELP, params);
	cmdLineParams._isNoTab = isInList(FLAG_NOTABBAR, params);
	cmdLineParams._isNoPlugin = isInList(FLAG_NO_PLUGIN, params);
	cmdLineParams._isReadOnly = isInList(FLAG_READONLY, params);
	cmdLineParams._isFullReadOnly = isInList(FLAG_FULL_READONLY, params);
	cmdLineParams._isFullReadOnlySavingForbidden = isInList(FLAG_FULL_READONLY_SAVING_FORBIDDEN, params);
	cmdLineParams._isNoSession = isInList(FLAG_NOSESSION, params);
	cmdLineParams._isPreLaunch = isInList(FLAG_SYSTRAY, params);
	cmdLineParams._alwaysOnTop = isInList(FLAG_ALWAYS_ON_TOP, params);
	cmdLineParams._showLoadingTime = isInList(FLAG_LOADINGTIME, params);
	cmdLineParams._isSessionFile = isInList(FLAG_OPENSESSIONFILE, params);
	cmdLineParams._isRecursive = isInList(FLAG_RECURSIVE, params);
	cmdLineParams._openFoldersAsWorkspace = isInList(FLAG_OPEN_FOLDERS_AS_WORKSPACE, params);
	cmdLineParams._monitorFiles = isInList(FLAG_MONITOR_FILES, params);
	cmdLineParams._monitoringMode = isInList(FLAG_MONITORING_MODE, params);

	cmdLineParams._langType = getLangTypeFromParam(params);
	cmdLineParams._localizationPath = getLocalizationPathFromParam(params);
	cmdLineParams._easterEggName = getEasterEggNameFromParam(params, cmdLineParams._quoteType);
	cmdLineParams._ghostTypingSpeed = getGhostTypingSpeedFromParam(params);

	std::wstring pluginMessage;
	if (getParamValFromString(FLAG_PLUGIN_MESSAGE, params, pluginMessage))
	{
		if (pluginMessage.length() >= 2 && (pluginMessage.front() == '"' && pluginMessage.back() == '"'))
		{
			pluginMessage = pluginMessage.substr(1, pluginMessage.length() - 2);
		}
		cmdLineParams._pluginMessage = pluginMessage;
	}

	// getNumberFromParam should be run at the end, to not consuming the other params
	cmdLineParams._line2go = getNumberFromParam('n', params, isParamePresent);
	cmdLineParams._column2go = getNumberFromParam('c', params, isParamePresent);
	cmdLineParams._pos2go = getNumberFromParam('p', params, isParamePresent);
	cmdLineParams._point.x = static_cast<LONG>(getNumberFromParam('x', params, cmdLineParams._isPointXValid));
	cmdLineParams._point.y = static_cast<LONG>(getNumberFromParam('y', params, cmdLineParams._isPointYValid));

	// winmain.cpp:788-798 — -settingsDir=. The quotes are stripped here because
	// the tokenizer already zapped them for a *file* argument but not for a
	// value after '=' (isStringInArg keeps them), so a quoted settings dir
	// arrives WITH its quotes on Windows. argv delivers none on macOS; the strip
	// stays, guarded by the same first/last character test, so a directory whose
	// name really begins and ends with a quote is treated the same way here as
	// there.
	std::wstring path;
	if (getParamValFromString(FLAG_SETTINGS_DIR, params, path))
	{
		// path could contain double quotes if path contains white space
		if (path.c_str()[0] == '"' && path.c_str()[path.length() - 1] == '"')
		{
			path = path.substr(1, path.length() - 2);
		}
		nppParameters.setCmdSettingsDir(path);
	}

	// winmain.cpp:800-811 — -titleAdd=
	std::wstring titleBarAdditional;
	if (getParamValFromString(FLAG_TITLEBAR_ADD, params, titleBarAdditional))
	{
		if (titleBarAdditional.length() >= 2)
		{
			if (titleBarAdditional.front() == '"' && titleBarAdditional.back() == '"')
			{
				titleBarAdditional = titleBarAdditional.substr(1, titleBarAdditional.length() - 2);
			}
		}
		nppParameters.setTitleBarAdd(titleBarAdditional);
	}

	// winmain.cpp:813-823 — -udl=
	std::wstring udlName;
	if (getParamValFromString(FLAG_APPLY_UDL, params, udlName))
	{
		if (udlName.length() >= 2)
		{
			if (udlName.front() == '"' && udlName.back() == '"')
			{
				udlName = udlName.substr(1, udlName.length() - 2);
			}
		}
		cmdLineParams._udlName = udlName;
	}

	// winmain.cpp:825-829 — "-L" must reach NppParameters BEFORE load(), because
	// load() is what reads nativeLang.xml and the flag redirects that file.
	if (cmdLineParams._localizationPath != L"")
	{
		// setStartWithLocFileName() should be called before parameters are loaded
		nppParameters.setStartWithLocFileName(cmdLineParams._localizationPath);
	}

	// winmain.cpp:846-852 — the two "do the work and quit" flags also force a
	// private instance and no session, so they never disturb a running one and
	// never save the run into the user's session. The rest of winmain.cpp:854-869
	// (the notepad-style and multiInst-preference overrides) lives in main.mm,
	// next to the instance decision they drive; only the parts that are this
	// function's business are here.
	if (doFunctionListExport || doPrintAndQuit) // export functionlist feature will serialize functionlist on the disk, then exit Notepad++. So it's important to not launch into existing instance, and keep it silent.
	{
		isMultiInst = true;
		cmdLineParams._isNoSession = true;
	}

	nppParameters.setFunctionListExportBoolean(doFunctionListExport);
	nppParameters.setPrintAndExitBoolean(doPrintAndQuit);

	return cmdLineParams;
}

// ---------------------------------------------------------------------------
// NppParameters::getLocPathFromStr (Parameters.cpp:5791-5983) — the 172 locale
// codes of the reference's if-chain, as a table. The reference's chain is first
// match wins and its codes are already lowercased with '-' (winmain.cpp:287 does
// that before the call), so a flat exact-match lookup is the same function. An
// unknown code answers the empty string, which getLocalizationPathFromParam
// returns and winmain.cpp:825 then ignores — the localization is not switched.
// ---------------------------------------------------------------------------
std::wstring nppLocPathFromLangCode(const std::wstring& langCode)
{
	if (langCode.empty())
		return std::wstring();

	static const struct { const wchar_t* _code; const wchar_t* _xmlFile; } locTable[] = {
	{ L"en", L"english.xml" }, { L"en-au", L"english.xml" }, { L"en-bz", L"english.xml" },
	{ L"en-ca", L"english.xml" }, { L"en-cb", L"english.xml" }, { L"en-gb", L"english.xml" },
	{ L"en-ie", L"english.xml" }, { L"en-jm", L"english.xml" }, { L"en-nz", L"english.xml" },
	{ L"en-ph", L"english.xml" }, { L"en-tt", L"english.xml" }, { L"en-us", L"english.xml" },
	{ L"en-za", L"english.xml" }, { L"en-zw", L"english.xml" }, { L"af", L"afrikaans.xml" },
	{ L"sq", L"albanian.xml" }, { L"ar", L"arabic.xml" }, { L"ar-dz", L"arabic.xml" },
	{ L"ar-bh", L"arabic.xml" }, { L"ar-eg", L"arabic.xml" }, { L"ar-iq", L"arabic.xml" },
	{ L"ar-jo", L"arabic.xml" }, { L"ar-kw", L"arabic.xml" }, { L"ar-lb", L"arabic.xml" },
	{ L"ar-ly", L"arabic.xml" }, { L"ar-ma", L"arabic.xml" }, { L"ar-om", L"arabic.xml" },
	{ L"ar-qa", L"arabic.xml" }, { L"ar-sa", L"arabic.xml" }, { L"ar-sy", L"arabic.xml" },
	{ L"ar-tn", L"arabic.xml" }, { L"ar-ae", L"arabic.xml" }, { L"ar-ye", L"arabic.xml" },
	{ L"an", L"aragonese.xml" }, { L"az", L"azerbaijani.xml" }, { L"eu", L"basque.xml" },
	{ L"be", L"belarusian.xml" }, { L"bn", L"bengali.xml" }, { L"bs", L"bosnian.xml" },
	{ L"pt-br", L"brazilian_portuguese.xml" }, { L"br-fr", L"breton.xml" },
	{ L"bg", L"bulgarian.xml" }, { L"ca", L"catalan.xml" }, { L"zh-tw", L"taiwaneseMandarin.xml" },
	{ L"zh-hk", L"taiwaneseMandarin.xml" }, { L"zh-sg", L"taiwaneseMandarin.xml" },
	{ L"zh", L"chineseSimplified.xml" }, { L"zh-cn", L"chineseSimplified.xml" },
	{ L"co", L"corsican.xml" }, { L"co-fr", L"corsican.xml" }, { L"hr", L"croatian.xml" },
	{ L"cs", L"czech.xml" }, { L"da", L"danish.xml" }, { L"nl", L"dutch.xml" },
	{ L"nl-be", L"dutch.xml" }, { L"eo", L"esperanto.xml" }, { L"et", L"estonian.xml" },
	{ L"fa", L"farsi.xml" }, { L"fi", L"finnish.xml" }, { L"fr", L"french.xml" },
	{ L"fr-be", L"french.xml" }, { L"fr-ca", L"french.xml" }, { L"fr-fr", L"french.xml" },
	{ L"fr-lu", L"french.xml" }, { L"fr-mc", L"french.xml" }, { L"fr-ch", L"french.xml" },
	{ L"fur", L"friulian.xml" }, { L"gl", L"galician.xml" }, { L"ka", L"georgian.xml" },
	{ L"de", L"german.xml" }, { L"de-at", L"german.xml" }, { L"de-de", L"german.xml" },
	{ L"de-li", L"german.xml" }, { L"de-lu", L"german.xml" }, { L"de-ch", L"german.xml" },
	{ L"el", L"greek.xml" }, { L"gu", L"gujarati.xml" }, { L"he", L"hebrew.xml" },
	{ L"hi", L"hindi.xml" }, { L"hu", L"hungarian.xml" }, { L"id", L"indonesian.xml" },
	{ L"it", L"italian.xml" }, { L"it-ch", L"italian.xml" }, { L"ja", L"japanese.xml" },
	{ L"kn", L"kannada.xml" }, { L"kk", L"kazakh.xml" }, { L"ko", L"korean.xml" },
	{ L"ko-kp", L"korean.xml" }, { L"ko-kr", L"korean.xml" }, { L"ku", L"kurdish.xml" },
	{ L"ky", L"kyrgyz.xml" }, { L"lo", L"lao.xml" }, { L"lo-la", L"lao.xml" },
	{ L"lv", L"latvian.xml" }, { L"lt", L"lithuanian.xml" }, { L"lb", L"luxembourgish.xml" },
	{ L"mk", L"macedonian.xml" }, { L"ms", L"malay.xml" }, { L"ml", L"malayalam.xml" },
	{ L"mr", L"marathi.xml" }, { L"mn", L"mongolian.xml" }, { L"no", L"norwegian.xml" },
	{ L"nb", L"norwegian.xml" }, { L"nn", L"nynorsk.xml" }, { L"oc", L"occitan.xml" },
	{ L"pl", L"polish.xml" }, { L"pt", L"portuguese.xml" }, { L"pt-pt", L"portuguese.xml" },
	{ L"pa", L"punjabi.xml" }, { L"pa-in", L"punjabi.xml" }, { L"ro", L"romanian.xml" },
	{ L"ro-mo", L"romanian.xml" }, { L"ru", L"russian.xml" }, { L"ru-mo", L"russian.xml" },
	{ L"sc", L"sardinian.xml" }, { L"sr", L"serbian.xml" }, { L"sr-cyrl-ba", L"serbianCyrillic.xml" },
	{ L"sr-cyrl-sp", L"serbianCyrillic.xml" }, { L"si", L"sinhala.xml" }, { L"sk", L"slovak.xml" },
	{ L"sl", L"slovenian.xml" }, { L"es", L"spanish.xml" }, { L"es-bo", L"spanish.xml" },
	{ L"es-cl", L"spanish.xml" }, { L"es-co", L"spanish.xml" }, { L"es-cr", L"spanish.xml" },
	{ L"es-do", L"spanish.xml" }, { L"es-ec", L"spanish.xml" }, { L"es-sv", L"spanish.xml" },
	{ L"es-gt", L"spanish.xml" }, { L"es-hn", L"spanish.xml" }, { L"es-mx", L"spanish.xml" },
	{ L"es-ni", L"spanish.xml" }, { L"es-pa", L"spanish.xml" }, { L"es-py", L"spanish.xml" },
	{ L"es-pe", L"spanish.xml" }, { L"es-pr", L"spanish.xml" }, { L"es-es", L"spanish.xml" },
	{ L"es-uy", L"spanish.xml" }, { L"es-ve", L"spanish.xml" }, { L"es-ar", L"spanish_ar.xml" },
	{ L"sv", L"swedish.xml" }, { L"tl", L"tagalog.xml" }, { L"tg-cyrl-tj", L"tajikCyrillic.xml" },
	{ L"ta", L"tamil.xml" }, { L"tt", L"tatar.xml" }, { L"te", L"telugu.xml" },
	{ L"th", L"thai.xml" }, { L"tr", L"turkish.xml" }, { L"uk", L"ukrainian.xml" },
	{ L"ur", L"urdu.xml" }, { L"ur-pk", L"urdu.xml" }, { L"ug-cn", L"uyghur.xml" },
	{ L"uz", L"uzbek.xml" }, { L"uz-cyrl-uz", L"uzbekCyrillic.xml" }, { L"vec", L"venetian.xml" },
	{ L"vi", L"vietnamese.xml" }, { L"vi-vn", L"vietnamese.xml" }, { L"cy-gb", L"welsh.xml" },
	{ L"zu", L"zulu.xml" }, { L"zu-za", L"zulu.xml" }, { L"ne", L"nepali.xml" },
	{ L"nep", L"nepali.xml" }, { L"oc-aranes", L"aranese.xml" }, { L"exy", L"extremaduran.xml" },
	{ L"kab", L"kabyle.xml" }, { L"lij", L"ligurian.xml" }, { L"ga", L"irish.xml" },
	{ L"sgs", L"samogitian.xml" }, { L"yue", L"hongKongCantonese.xml" }, { L"ab", L"abkhazian.xml" },
	{ L"abk", L"abkhazian.xml" },
	};

	for (const auto& entry : locTable)
	{
		if (langCode == entry._code)
			return entry._xmlFile;
	}

	return std::wstring();
}

// ---------------------------------------------------------------------------
// The launch-to-window handoff (see the header). winmain.cpp passes the pair as
// arguments; the port has to carry it across the NSApplication boundary, so the
// two values live here for the lifetime of the process. The struct is stored by
// value because the reference's CmdLineParams is a value too — copying it is what
// makes the delegate immune to a caller that reuses its ParamVector.
// ---------------------------------------------------------------------------
namespace
{
	CmdLineParams g_bootCmdLineParams;
	std::wstring g_bootCmdLineFileNames;
} // namespace

void nppSetBootCmdLine(const CmdLineParams& params, const std::wstring& quotFileNames)
{
	g_bootCmdLineParams = params;
	g_bootCmdLineFileNames = quotFileNames;
}

const CmdLineParams& nppBootCmdLineParams()
{
	return g_bootCmdLineParams;
}

const std::wstring& nppBootCmdLineFileNames()
{
	return g_bootCmdLineFileNames;
}

// ---------------------------------------------------------------------------
// -loadingTime (see the header for what each value is and why the port adds
// rather than assigns). The box itself is the app layer's — the reference's is
// NppDarkMode::darkMessageBoxW(nullptr, text, L"Notepad++ loading time
// (hh:mm:ss.ms)", MB_OK), whose caption the port reuses verbatim.
// ---------------------------------------------------------------------------
namespace
{
	std::chrono::steady_clock::time_point g_nppStartTimePoint{};   // winmain.cpp:634+665
	std::chrono::milliseconds g_pluginsLoadingTime{};              // Notepad_plus.cpp:102
	std::chrono::milliseconds g_sessionLoadingTime{};              // Notepad_plus_Window.cpp:183
	std::chrono::milliseconds g_cmdlineParamsLoadingTime{};        // Notepad_plus_Window.cpp:321

	// std::chrono::hh_mm_ss<milliseconds>'s stream form: HH:MM:SS.mmm, zero
	// padded, hours not wrapped past 24 (hh_mm_ss is a modulo formatter, matching
	// the reference exactly for the values a launch can produce).
	std::wstring hhmmss(std::chrono::milliseconds d)
	{
		const auto totalMs = d.count();
		const auto ms = totalMs % 1000;
		const auto totalSec = totalMs / 1000;
		const auto sec = totalSec % 60;
		const auto min = (totalSec / 60) % 60;
		const auto hour = (totalSec / 3600) % 24;

		char buf[64]{};
		std::snprintf(buf, sizeof(buf) - 1, "%02llu:%02llu:%02llu.%03llu",
		              static_cast<unsigned long long>(hour), static_cast<unsigned long long>(min),
		              static_cast<unsigned long long>(sec), static_cast<unsigned long long>(ms));
		return string2wstring(buf);
	}
} // namespace

void nppMarkProcessStart()
{
	g_nppStartTimePoint = std::chrono::steady_clock::now();
}

std::chrono::steady_clock::time_point nppProcessStart()
{
	return g_nppStartTimePoint;
}

void nppAddPluginsLoadingTime(std::chrono::milliseconds d)
{
	g_pluginsLoadingTime += d;
}

void nppAddSessionLoadingTime(std::chrono::milliseconds d)
{
	g_sessionLoadingTime += d;
}

void nppAddCmdlineParamsLoadingTime(std::chrono::milliseconds d)
{
	g_cmdlineParamsLoadingTime += d;
}

std::wstring nppLoadingTimesText()
{
	// Notepad_plus_Window.cpp:421 — the fifth value is the remainder, so the five
	// lines add up to (now - g_nppStartTimePoint).
	const std::chrono::milliseconds total =
		std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - g_nppStartTimePoint);
	const std::chrono::milliseconds nppInitTime =
		total - g_pluginsLoadingTime - g_sessionLoadingTime - g_cmdlineParamsLoadingTime;

	std::wstring text;
	// The reference's first line names itself ("Notepad++ initialization:"); this
	// product names itself, through the seam (NppProductName.h).
	text += std::wstring(NppProductName) + L" initialization: " + hhmmss(nppInitTime) + L"\r\n";
	text += L"Plugins loading: " + hhmmss(g_pluginsLoadingTime) + L"\r\n";
	text += L"Last session loading: " + hhmmss(g_sessionLoadingTime) + L"\r\n";
	text += L"Command line params handling: " + hhmmss(g_cmdlineParamsLoadingTime) + L"\r\n";
	text += L"Total loading time: " + hhmmss(nppInitTime + g_pluginsLoadingTime + g_sessionLoadingTime + g_cmdlineParamsLoadingTime);
	return text;
}
