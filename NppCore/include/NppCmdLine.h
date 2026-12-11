// NppCmdLine.h — the command-line chapter (PowerEditor/src/winmain.cpp:100-425
// + 729-835), Phase 68.
//
// winmain.cpp is the reference's first hundred lines of behaviour: it turns the
// process's command line into a CmdLineParams struct plus a file list, and that
// pair decides everything about the run — whether this process becomes the
// instance the user sees or hands its files to the one that already is
// (NppInstanceHandoff.h), which files open and how (`-ro`, `-l`, `-udl=`, `-n`,
// `-c`, `-p`, `-r`, `-monitor`, `-openSession`, `-openFoldersAsWorkspace`),
// whether the session is restored, whether plugins load, whether the tab bar
// shows, where the window goes, and what the title bar says.
//
// Tier mapping (docs/PLATFORM_MAPPING.md):
//   * `GetCommandLineW`/`__wargv` -> `argv` (Tier-2). Windows hands the process
//     ONE string and `parseCommandLine` below is the tokenizer that cuts it;
//     macOS hands an already-cut argv, so the port's live entry point is
//     `nppCmdLineTokens`, and the tokenizer is kept verbatim because its rules
//     are the ones a Notepad++ command line means (`-settingsDir="d:\my dir\"`,
//     `-z` swallowing the next argument, `/P` becoming `-quickPrint`). The suite
//     tests both halves so the two entry points agree.
//   * `-systemtray` (`_isPreLaunch`) -> Tier-4: the port has no system tray
//     (Phase 70), so the flag is parsed and stored but there is nothing to
//     pre-launch into.
//   * `-quickPrint` (`_doPrintAndExit`) -> parsed and stored; the print-and-quit
//     run itself is the port's Phase 59 engine (see the dispatcher's
//     NPPM_INTERNAL_PRNTANDQUIT handler).
//   * `-qn=`/`-qt=`/`-qf=`/`-qSpeed` -> parsed into `_easterEggName`/
//     `_quoteType`/`_ghostTypingSpeed` exactly as the reference does, but the
//     ghost-typing feature those feed (Notepad_plus::showQuote + the
//     easterEgg.xml table, Notepad_plus_Window.cpp:361-415) is not in the port
//     yet, so the three fields stay unread. Documented in
//     docs/PORTING_MAP.md as its own follow-up.
//   * `-L` (`_localizationPath`) -> Tier-2: the reference maps a browser
//     language code to a localization file via NppParameters::getLocPathFromStr;
//     the port's LocalizationSwitcher (Phase 61) is the same table, so
//     `nppLocPathFromLangCode` below is the port's twin of that lookup.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <chrono>
#include <string>
#include <vector>

#include "Parameters.h"   // CmdLineParams, CmdLineParamsDTO, LangType, NppParameters

// winmain.cpp:99 — the parsed token list.
typedef std::vector<std::wstring> ParamVector;

// ---------------------------------------------------------------------------
// The flag spellings (winmain.cpp:361-384, verbatim). Every one of them is
// matched exactly as written: the reference compares with lstrcmp, so `-Ro`
// and `-MultiInst` are NOT flags. The *value* flags (`-l`, `-L`, `-c`, `-n`,
// `-p`, `-x`, `-y`) only need their second character to match, and that
// character is compared case-sensitively (getParamVal's `token[1] == c`,
// winmain.cpp:237) — so `-lC++` goes to getLangTypeFromParam (and answers
// L_TEXT, because getLangIDFromStr knows the internal name `cpp`, not `C++`),
// while `-LC++` is the localization flag instead: the locale code `c++`, which
// no row of the 172-code table matches, so it is consumed and does nothing.
// `-l` is asked first (`:764` before `:765`), which is why the two never fight
// over one token.
// ---------------------------------------------------------------------------
inline constexpr const wchar_t FLAG_MULTI_INSTANCE[] = L"-multiInst";
inline constexpr const wchar_t FLAG_NO_PLUGIN[] = L"-noPlugin";
inline constexpr const wchar_t FLAG_READONLY[] = L"-ro"; // for current cmdline file(s) only
inline constexpr const wchar_t FLAG_FULL_READONLY[] = L"-fullReadOnly"; // user still can manually toggle OFF the R/O-state of N++ tabs, so saving of the tab filebuffers is possible
inline constexpr const wchar_t FLAG_FULL_READONLY_SAVING_FORBIDDEN[] = L"-fullReadOnlySavingForbidden"; // user cannot toggle R/O-state of N++ tabs, impossible to save opened tab filebuffers
inline constexpr const wchar_t FLAG_NOSESSION[] = L"-nosession";
inline constexpr const wchar_t FLAG_NOTABBAR[] = L"-notabbar";
inline constexpr const wchar_t FLAG_SYSTRAY[] = L"-systemtray";
inline constexpr const wchar_t FLAG_LOADINGTIME[] = L"-loadingTime";
inline constexpr const wchar_t FLAG_HELP[] = L"--help";
inline constexpr const wchar_t FLAG_ALWAYS_ON_TOP[] = L"-alwaysOnTop";
inline constexpr const wchar_t FLAG_OPENSESSIONFILE[] = L"-openSession";
inline constexpr const wchar_t FLAG_RECURSIVE[] = L"-r";
inline constexpr const wchar_t FLAG_FUNCLSTEXPORT[] = L"-export=functionList";
inline constexpr const wchar_t FLAG_PRINTANDQUIT[] = L"-quickPrint";
inline constexpr const wchar_t FLAG_NOTEPAD_COMPATIBILITY[] = L"-notepadStyleCmdline";
inline constexpr const wchar_t FLAG_OPEN_FOLDERS_AS_WORKSPACE[] = L"-openFoldersAsWorkspace";
inline constexpr const wchar_t FLAG_SETTINGS_DIR[] = L"-settingsDir=";
inline constexpr const wchar_t FLAG_TITLEBAR_ADD[] = L"-titleAdd=";
inline constexpr const wchar_t FLAG_APPLY_UDL[] = L"-udl=";
inline constexpr const wchar_t FLAG_PLUGIN_MESSAGE[] = L"-pluginMessage=";
inline constexpr const wchar_t FLAG_MONITOR_FILES[] = L"-monitor";
inline constexpr const wchar_t FLAG_MONITORING_MODE[] = L"-monitoringMode";

// ---------------------------------------------------------------------------
// The tokenizer (winmain.cpp:117-200). Kept line for line, including the
// three-state quoting machine and the `-z` counter:
//   * a `"` right after `=` opens a "string argument" (so
//     `-settingsDir="c:\my settings\my folder\"` stays ONE token even though it
//     holds spaces and ends in a backslash);
//   * any other `"` opens a quoted file name, and both quotes are ZAPPED, so
//     quotes never reach the file name;
//   * a tab counts as whitespace;
//   * `-z` makes the next argument be skipped entirely, and once
//     `-notepadStyleCmdline -z "C:\WINDOWS\notepad.exe"` has been seen the rest
//     of the line is kept as one argument with its spaces intact (the Notepad
//     compatibility syntax, see the reference's own comment at :100-106).
// ---------------------------------------------------------------------------
void parseCommandLine(const wchar_t* commandLine, ParamVector& paramVector);

// winmain.cpp:202-214 — "/p" and "/P" become "-quickPrint", mirroring Notepad.
// Only reached when -notepadStyleCmdline is present (winmain.cpp:737-740).
void convertParamsToNotepadStyle(ParamVector& params);

// winmain.cpp:415-427 — drops "-z" and the argument that follows it.
void stripIgnoredParams(ParamVector& params);

// Tier-4, and there is no Win32 counterpart to it: AppKit's argument domain, plus
// something Xcode does on the launcher's behalf. macOS hands every process its
// preferences as `-Key Value` pairs in argv (NSUserDefaults reads them back), and Xcode
// injects one into the launch of any bundle that declares CFBundleDocumentTypes:
// `-NSDocumentRevisionsDebugMode YES`. It is in none of ours — not the scheme, not
// project.yml, not the built Info.plist — so it arrives unasked and nobody consumes it.
// The reference has no equivalent of either fact, and its file list is "whatever a flag
// did not consume" (winmain.cpp:871-887), so both tokens walk into
// Notepad_plus::doOpen (NppIO.cpp:363-380), whose directory exists, and the user is
// asked — before the window is up — whether to create "/-NSDocumentRevisionsDebugMode"
// and "/YES". Windows would ask the same two questions of the same two arguments; it
// simply never receives them. So drop the pair, and only the pair: run where every flag
// has already erased itself, so a token still standing here is one no flag claimed, and
// require the value to be exactly YES or NO. `-nosession YES.txt` keeps its file, and an
// unknown switch followed by anything else stays the reference's own leftover file.
// `stripIgnoredParams` above is the same shape for the same reason — somebody else's
// convention reached our argv — and it is the precedent this one follows.
void nppStripAppKitArgumentDomainPairs(ParamVector& params);

// winmain.cpp:216-228 — exact-match test that ERASES the first match (so a flag
// cannot also be read as a file name). eraseArg=false is the read-only probe.
bool isInList(const wchar_t *token2Find, ParamVector& params, bool eraseArg = true);

// winmain.cpp:230-249 — a glued value flag: "-c12" yields "12" (token[0] == '-'
// && token[1] == c, value = token + 2). An empty value ("-c") is a failed match
// and the token stays in the list, i.e. it becomes a file named "-c".
bool getParamVal(wchar_t c, ParamVector & params, std::wstring & value);

// winmain.cpp:251-271 — a prefix value flag: "-udl=My Lang" yields "My Lang"
// (and keeps the quotes, which is why every caller strips a matched pair).
bool getParamValFromString(const wchar_t *str, ParamVector & params, std::wstring & value);

// winmain.cpp:273-279 / :281-289 — -l (language name) and -L (localization).
LangType getLangTypeFromParam(ParamVector & params);
std::wstring getLocalizationPathFromParam(ParamVector & params);

// winmain.cpp:291-316 — -n / -c / -p / -x / -y. std::stoll with the reference's
// three catch-alls: a non-number and an out-of-range number both answer -1, and
// isParamePresent still says the flag was seen (that is how -x0/-y0 are valid
// positions while a bare -x is not).
intptr_t getNumberFromParam(char paramName, ParamVector & params, bool & isParamePresent);

// winmain.cpp:318-345 — -qn= / -qt= / -qf=, tried in that order, with the type
// out-parameter (0 easter egg, 1 command-line quote, 2 file content).
std::wstring getEasterEggNameFromParam(ParamVector & params, unsigned char & type);

// winmain.cpp:347-357 — -qSpeed1|2|3; anything else (including 0 and 4) is -1.
int getGhostTypingSpeedFromParam(ParamVector & params);

// ---------------------------------------------------------------------------
// The port's entry points
// ---------------------------------------------------------------------------

// argv -> the token list winmain.cpp would have built from __wargv. Tier-2: no
// re-tokenizing (macOS already cut the line), argv[0] dropped.
ParamVector nppCmdLineTokens(int argc, const char* const argv[]);

// The command line as ONE string, the way the reference stores it in
// NppParameters::setCmdLineString (winmain.cpp:786) and forwards it to the first
// instance as COPYDATA_FULL_CMDLINE. Tokens holding a space are quoted, so the
// string re-reads as the same token list through parseCommandLine.
std::wstring nppCmdLineString(const ParamVector& tokens);

// The whole winmain.cpp:744-835 sequence, in the reference's order: the
// list flags, the value flags, then the numbered flags last ("getNumberFromParam
// should be run at the end, to not consuming the other params", :794). It
// consumes `params` (every flag it recognizes is erased) and leaves the file
// names, exactly as winmain.cpp leaves them for the quotFileNames loop.
//
// It also performs the winmain.cpp side effects on NppParameters:
// setCmdLineString, setCmdSettingsDir (which load() applies as the first
// priority of the user-dir ladder), setTitleBarAdd, setStartWithLocFileName,
// setFunctionListExportBoolean. `isMultiInst` is winmain.cpp:746's
// `-multiInst` answer, BEFORE the `-export=functionList` / `-quickPrint` /
// notepad-style / `multiInst`-preference overrides that winmain.cpp applies
// later (:846-869) — those live in main.mm, next to the instance decision they
// drive.
CmdLineParams nppParseCmdLine(ParamVector& params, NppParameters& nppParameters,
                              bool& isMultiInst);

// winmain.cpp:871-887 — the file list as the quoted string the reference builds
// once and uses three times: as Notepad_plus_Window::init's `cmdLine`, as the
// COPYDATA_FILENAMESW payload, and (via FileNameStringSplitter) as the receiver's
// file list again. Relative paths are made absolute first, and a token that is
// empty is skipped.
std::wstring nppQuotedFileNames(const ParamVector& files);

// Common.cpp:145-170 — relativeFilePathToFullFilePath. A path that does not
// start with '/' is resolved lexically against the current directory
// (nppGetFullPathName: no symlink resolution, exactly like GetFullPathName);
// anything else is returned untouched. Tier-1: the reference's other branch,
// which prefixes a drive letter to a path starting with '/' or '\\', has no
// POSIX counterpart — a leading '/' is already the whole of "absolute".
std::wstring nppRelativeFilePathToFullFilePath(const std::wstring& path);

// NppParameters::getLocPathFromStr (Parameters.cpp) — a browser language code
// ("fr", "fr-FR", "zh-Hans") to the localization file to start with, through the
// port's LocalizationSwitcher table. The reference lowercases the code and turns
// '_' into '-' before the lookup (winmain.cpp:281-289); that part is inside
// getLocalizationPathFromParam above, so callers see one step.
std::wstring nppLocPathFromLangCode(const std::wstring& langCode);

// ---------------------------------------------------------------------------
// The parsed command line, from process launch to the window that consumes it
// ---------------------------------------------------------------------------
//
// winmain.cpp keeps cmdLineParams and quotFileNames as locals and passes them to
// Notepad_plus_Window::init(..., cmdLine, cmdLineParams) (winmain.cpp:985) — the
// window's own initialization is what consumes them (Notepad_plus_Window.cpp:87-200
// + 322-336). The port cannot pass them that way: NSApplication owns the launch
// and -applicationDidFinishLaunching: builds the window, so the pair has to
// survive the handoff from main() into the delegate. These two functions are that
// handoff, and the only place the port keeps the parsed line.
//
// The values are written once, by main.mm, before NSApplicationMain runs; the
// delegate reads them. A second instance never gets here (it exits in main.mm, as
// the reference's `return 0` does), and a handoff into a running instance does not
// rewrite them — it re-enters through the receiver, which builds its own
// CmdLineParamsDTO from the wire (NppBigSwitch.cpp:915-960).
void nppSetBootCmdLine(const CmdLineParams& params, const std::wstring& quotFileNames);
const CmdLineParams& nppBootCmdLineParams();
const std::wstring& nppBootCmdLineFileNames();

// ---------------------------------------------------------------------------
// -loadingTime (winmain.cpp:665 + Notepad_plus.cpp:539-541 +
// Notepad_plus_Window.cpp:183-190, 322-328, 418-430)
// ---------------------------------------------------------------------------
//
// The reference measures four things and derives the fifth:
//   g_nppStartTimePoint       — the FIRST statement of wWinMain (winmain.cpp:665)
//   g_pluginsLoadingTime      — around loadPlugins() (Notepad_plus.cpp:539-541)
//   sessionLoadingTime        — around loadLastSession() (Notepad_plus_Window.cpp:183-190)
//   cmdlineParamsLoadingTime  — around loadCommandlineParams() (:322-328)
//   nppInitTime = (now - g_nppStartTimePoint) - plugins - session - cmdline
// so the box's five lines always add up to the wall time since process start, and
// the first line is exactly "everything the three measured phases do not explain"
// — window creation, config.xml, stylers, the panels, the theme.
//
// The port keeps the four values here because the box is a command-line feature
// while the three phases are timed in three different files of the app layer
// (main.mm, -bootstrapPlugins, -loadLastSessionIfRequested, the command-line
// file opening). Durations are accumulated in milliseconds, the unit the box
// prints; the reference's four `= now - start` assignments are single-shot, so
// `add` is the honest spelling for a port that may measure a phase twice (a suite
// run) without losing the reference's arithmetic.
void nppMarkProcessStart();
std::chrono::steady_clock::time_point nppProcessStart();
void nppAddPluginsLoadingTime(std::chrono::milliseconds d);
void nppAddSessionLoadingTime(std::chrono::milliseconds d);
void nppAddCmdlineParamsLoadingTime(std::chrono::milliseconds d);

// The reference's five lines in its own order and wording (the labels are
// hard-coded in Notepad_plus_Window.cpp:422-427, not localized), each value
// through std::chrono::hh_mm_ss of milliseconds — i.e. HH:MM:SS.mmm. The lines are
// joined with \r\n because the port's box is an NSTextField, which needs the
// pair (the reference's std::endl is "\n" for win32's MessageBox, which accepts
// both).
std::wstring nppLoadingTimesText();
