// NppProbePlugin.cpp — Phase 86's probe plugin (qa/phase86).
//
// This is the phase's proof, and it is deliberately not a dispatch test. The 48
// messages Phase 86 adds all answer something, and a case that answers the
// reference's failure value for the wrong reason looks exactly like a case that
// works in a log the host wrote about itself. So nothing here trusts the host's
// own bookkeeping: a real plugin bundle, found by the real loader, mapped by the
// real dlopen path, handed the real NPPN_READY, calls every message this phase
// added against a real host and writes down what came back. The harness compares
// that file with the expected table, row by row.
//
// Why a plugin and not the suite: every one of these messages reaches the host
// through NppData._sendMessage, the trampoline setInfo handed over. That is the
// only path a plugin has, it is the path this phase is about, and the suite's
// headless host has no chrome, no panels and no document — half of these
// messages would answer "nothing is hidden" there whether the seam worked or not.
//
// Each row is one question the reference's body can be read to answer, and
// qa/phase86/expected.txt is that reading. Several rows exist only to pin a
// disagreement the port keeps on purpose: the four HIDE* messages answer with
// opposite signs for two of the four; NPPM_SETLINENUMBERWIDTHMODE flips the
// line-number margin because of the reference's own toggle bug; a null dark-mode
// struct answers the editor's background colour because the reference's case
// falls through into the next one. A port that "fixed" any of those would
// disagree with the Windows program about the same call.
//
// The bundle is installed nowhere permanent: run.sh builds it into the sandbox's
// plugins folder and deletes the sandbox afterwards.
//
// Env (all set by run.sh):
//   NPP_QA_PHASE86_REPORT  the file to write rows to (required)
//   NPP_QA_PHASE86_MODE    "probe" (default) or "menu" (the blocking tab popup)
//   NPP_QA_PHASE86_CFG     the -settingsDir the host was launched with
//   NPP_QA_PHASE86_A       the first document's path (open, tab 0, 7-bit ASCII,
//                          whose first line is B's path)
//   NPP_QA_PHASE86_B       the second document's path (open, tab 1)
//   NPP_QA_PHASE86_MISSING a path that does not exist on disk
//
// The "menu" mode needs one language feature beyond C++ and one system header:
// blocks, for the deferred trigger explained at the end of runProbe. No host
// header and no AppKit — the four published headers are still the whole
// interface.

#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <string>
#include <vector>
#include <dispatch/dispatch.h>

// The four headers a plugin includes, and nothing host-side. That is part of
// what the probe tests: if the published headers did not carry enough to call
// these messages, the phase's documentation would be wrong, not the host.
#include "NppPluginInterface.h"    // NppData, FuncItem, the six exports
#include "NppNotepadPlusMsgs.h"    // the NPPM_* / NPPN_* ids, sessionInfo
#include "menuCmdID.h"             // the IDM_* commands NPPM_MENUCOMMAND takes
#include "Scintilla.h"             // the SCI_* messages the probe reads back

namespace {

// MAIN_VIEW / SUB_VIEW (NppConstants.h:64-65) are host-side definitions; the
// reference's own plugins pass the same literals, so the probe does too rather
// than including a header it has no business including.
constexpr WPARAM kMainView = 0;
constexpr WPARAM kSubView = 1;

// The UniMode answers as numbers: the enum lives host-side and a plugin sees
// integers. uni7Bit = 5 and uniUTF8_NoBOM = 4 are the two the reference's
// detector answers for the documents this probe drives.
constexpr long kUni7Bit = 5;
constexpr long kUniUtf8NoBom = 4;

// NppDarkMode::Colors, field for field, as a plugin declares it: twelve
// COLORREFs, no padding, 48 bytes. The size is the ABI check, so the probe's own
// number is what makes NPPM_GETDARKMODECOLORS answer at all — if the host's
// struct were a different size, the call below would answer FALSE and the row
// would say so.
struct DarkColorsProbe
{
	std::uint32_t background;
	std::uint32_t softerBackground;
	std::uint32_t hotBackground;
	std::uint32_t pureBackground;
	std::uint32_t errorBackground;
	std::uint32_t text;
	std::uint32_t darkerText;
	std::uint32_t disabledText;
	std::uint32_t linkText;
	std::uint32_t edge;
	std::uint32_t hotEdge;
	std::uint32_t disabledEdge;
};

NppData g_host;
std::FILE *g_report = nullptr;

// What the notification channel and the relay brought in.
bool g_sawFileBeforeRename = false;
bool g_sawFileRenamed = false;
int g_reloadFileRelays = 0;
int g_tabBarQueryRelays = 0;

// ---------------------------------------------------------------------------
// the report
// ---------------------------------------------------------------------------

void row(const std::string &key, const std::string &value)
{
	if (g_report == nullptr)
		return;
	std::fprintf(g_report, "%s %s\n", key.c_str(), value.c_str());
	std::fflush(g_report);
}

void rowNum(const std::string &key, long value)
{
	row(key, std::to_string(value));
}

void rowBool(const std::string &key, bool value)
{
	row(key, value ? "1" : "0");
}

const char *envStr(const char *name)
{
	const char *v = std::getenv(name);
	return v != nullptr ? v : "";
}

// UTF-8 in, wchar_t out. The harness's paths are ASCII and this is the whole
// conversion; a path with a non-ASCII character would show up as a failing row,
// which is the right way for a QA harness to be wrong.
std::wstring wide(const char *utf8)
{
	std::wstring out;
	for (const unsigned char *p = reinterpret_cast<const unsigned char *>(utf8);
	     p != nullptr && *p != '\0'; ++p)
		out.push_back(static_cast<wchar_t>(*p));
	return out;
}

std::string narrow(const std::wstring &w)
{
	std::string out;
	for (const wchar_t c : w)
		out.push_back(c < 128 ? static_cast<char>(c) : '?');
	return out;
}

// ---------------------------------------------------------------------------
// the two ways a plugin talks to the host
// ---------------------------------------------------------------------------

LRESULT toHost(UINT message, WPARAM wParam = 0, LPARAM lParam = 0)
{
	return g_host._sendMessage != nullptr
		? g_host._sendMessage(g_host._nppHandle, message, wParam, lParam) : 0;
}

LRESULT toView(HWND view, UINT message, WPARAM wParam = 0, LPARAM lParam = 0)
{
	return (view != nullptr && g_host._sendMessage != nullptr)
		? g_host._sendMessage(view, message, wParam, lParam) : 0;
}

// The reference's three-step idiom for "the view with the focus"
// (NppBigSwitch.cpp:1250-1263). -1 means no view, and every plugin must handle it.
HWND currentView()
{
	int which = -1;
	if (!toHost(NPPM_GETCURRENTSCINTILLA, 0, reinterpret_cast<LPARAM>(&which)))
		return nullptr;
	if (which == -1)
		return nullptr;
	return which == 0 ? g_host._scintillaMainHandle : g_host._scintillaSecondHandle;
}

// The documented two-call shape for the string answers: lParam 0 asks for the
// length, then the caller hands a buffer of length + 1.
std::wstring hostWide(UINT message, WPARAM wParam = 0)
{
	const int len = static_cast<int>(toHost(message, wParam, 0));
	if (len <= 0)
		return std::wstring();

	std::wstring buf(static_cast<size_t>(len) + 1, L'\0');
	toHost(message, static_cast<WPARAM>(buf.size()), reinterpret_cast<LPARAM>(buf.data()));
	buf.resize(::wcslen(buf.c_str()));
	return buf;
}

// The messages that answer a path for a GIVEN buffer (NPPM_GETFULLPATHFROMBUFFERID
// and its siblings) have no length form at all: the reference lstrcps the string
// into whatever lParam says, so the caller must bring a buffer. 4096 is more than
// any path the harness builds.
std::wstring hostPathForBuffer(UINT message, uintptr_t bufferId)
{
	std::wstring buf(4096, L'\0');
	if (!toHost(message, static_cast<WPARAM>(bufferId), reinterpret_cast<LPARAM>(buf.data())))
		return std::wstring();
	buf.resize(::wcslen(buf.c_str()));
	return buf;
}

// NPPM_GETNATIVELANGFILENAME is the one string answer in the surface that is
// bytes rather than wide characters — the reference's char*/strcpy signature.
std::string hostBytes(UINT message, WPARAM wParam = 0)
{
	const int len = static_cast<int>(toHost(message, wParam, 0));
	if (len <= 0)
		return std::string();

	std::string buf(static_cast<size_t>(len) + 1, '\0');
	toHost(message, static_cast<WPARAM>(buf.size()), reinterpret_cast<LPARAM>(buf.data()));
	buf.resize(::strlen(buf.c_str()));
	return buf;
}

// A writable wchar_t buffer holding a path, for the messages whose argument the
// API declares non-const.
struct WPath
{
	explicit WPath(const std::string &utf8) : w(wide(utf8.c_str()))
	{
		w.push_back(L'\0');
	}
	wchar_t *data() { return w.data(); }
	const std::wstring &str() const { return w; }
	std::wstring w;
};

// The path family (NppBigSwitch.cpp:1096-1106: NPPM_GETFULLCURRENTPATH,
// CURRENT_DIRECTORY, FILE_NAME, NAME_PART, EXTPART and the buffer-id siblings)
// has NO length form: wParam is the buffer's size (0 meaning "assume it fits")
// and the answer is TRUE/FALSE, so the caller must bring a buffer and read the
// string out of it. Only the family whose body ends in `return str.length()` —
// the dirs, the command line, the language file, the language names — is the
// two-call shape hostWide above implements. Confusing the two is the classic way
// a plugin reads an empty path, so the probe uses both shapes and this comment
// says which message needs which. 4096 is more than any path the harness builds.
std::wstring hostFixedWide(UINT message, WPARAM wParam = 0)
{
	std::wstring buf(4096, L'\0');
	if (!toHost(message, wParam, reinterpret_cast<LPARAM>(buf.data())))
		return std::wstring();
	buf.resize(::wcslen(buf.c_str()));
	return buf;
}

bool fileContainsCount(const std::string &path, const std::string &needle, int expectedCount)
{
	std::FILE *f = std::fopen(path.c_str(), "rb");
	if (f == nullptr)
		return expectedCount == 0;

	std::string all;
	char chunk[4096];
	size_t n = 0;
	while ((n = std::fread(chunk, 1, sizeof(chunk), f)) > 0)
		all.append(chunk, n);
	std::fclose(f);

	int count = 0;
	for (size_t at = all.find(needle); at != std::string::npos; at = all.find(needle, at + 1))
		++count;
	return count == expectedCount;
}

bool fileExists(const std::string &path)
{
	std::FILE *f = std::fopen(path.c_str(), "rb");
	if (f == nullptr)
		return false;
	std::fclose(f);
	return true;
}

// ---------------------------------------------------------------------------
// the probe, in the order it runs
// ---------------------------------------------------------------------------
//
// The order is part of the design. The chrome block restores everything it
// hides. The document blocks activate tab 0 before they read anything. The
// session block loads a session, which replaces the tabs, so it comes before the
// file block reads them. The untitled-tab block runs last because it leaves a
// third tab open. And the one message that blocks — NPPM_TRIGGERTABBARCONTEXT-
// MENU, a modal menu on both programs — is only called in "menu" mode, after
// every other row is written and flushed, because the harness captures the
// popup and then kills the process.

// Make A the current document, by name. NPPM_SWITCHTOFILE is the reference's own
// "show me this path" message (NppBigSwitch.cpp:731-738: getBufferFromName, then
// switchToFile), and a probe that activates by name survives whatever order the
// tabs happen to be in. That matters here: the position block moves A to the other
// view and back, and coming back re-adds the tab, so a probe that activated tab 0
// would silently switch documents halfway through the run — which is exactly what
// the first version of this probe did, and exactly the kind of mistake a dispatch
// test cannot make but a real plugin can.
void switchToA()
{
	WPath a(envStr("NPP_QA_PHASE86_A"));
	toHost(NPPM_SWITCHTOFILE, 0, reinterpret_cast<LPARAM>(a.data()));
}

// Where the session actually stands, at the start of each block. These rows are
// not decoration: the first run of this probe found the wrong document under the
// cursor, and rows that say how many tabs each view has and which path is the
// current one are what turn "a row is wrong" into "the row went wrong here".
// The paths are the harness's own sandbox paths, so the rows are as deterministic
// as every other row.
void stateRows(const char *stage)
{
	const std::string tag(stage);
	rowNum("STATE_" + tag + "_NB_MAIN",
	       static_cast<long>(toHost(NPPM_GETNBOPENFILES, 0, PRIMARY_VIEW)));
	rowNum("STATE_" + tag + "_NB_SUB",
	       static_cast<long>(toHost(NPPM_GETNBOPENFILES, 0, SECOND_VIEW)));
	rowNum("STATE_" + tag + "_ACTIVE_VIEW", static_cast<long>(toHost(NPPM_GETCURRENTVIEW)));
	row("STATE_" + tag + "_CUR_PATH", narrow(hostFixedWide(NPPM_GETFULLCURRENTPATH)));
}

void probeChrome()
{
	// The four bars before anything is touched. Factory: all four visible.
	row("CHROME_BEFORE",
	    std::to_string(static_cast<long>(toHost(NPPM_ISTOOLBARHIDDEN))) + " " +
	    std::to_string(static_cast<long>(toHost(NPPM_ISMENUHIDDEN))) + " " +
	    std::to_string(static_cast<long>(toHost(NPPM_ISSTATUSBARHIDDEN))) + " " +
	    std::to_string(static_cast<long>(toHost(NPPM_ISTABBARHIDDEN))));

	// The toolbar: HIDETOOLBAR answers the VISIBLE state as it was, so the hide
	// answers 1 and the show answers 0.
	rowNum("HIDETOOLBAR_HIDE", static_cast<long>(toHost(NPPM_HIDETOOLBAR, 0, TRUE)));
	rowNum("ISTOOLBARHIDDEN_AFTER_HIDE", static_cast<long>(toHost(NPPM_ISTOOLBARHIDDEN)));
	// Hidden already, asked to hide again: the reference's bail answers the state
	// as it now is, which under this message's sign convention is 0.
	rowNum("HIDETOOLBAR_HIDE_AGAIN", static_cast<long>(toHost(NPPM_HIDETOOLBAR, 0, TRUE)));
	rowNum("HIDETOOLBAR_SHOW", static_cast<long>(toHost(NPPM_HIDETOOLBAR, 0, FALSE)));
	rowNum("ISTOOLBARHIDDEN_RESTORED", static_cast<long>(toHost(NPPM_ISTOOLBARHIDDEN)));

	// The menu: HIDEMENU answers the HIDDEN state as it was — the opposite sign,
	// from the case two below it in the same switch.
	rowNum("HIDEMENU_HIDE", static_cast<long>(toHost(NPPM_HIDEMENU, 0, TRUE)));
	rowNum("ISMENUHIDDEN_AFTER_HIDE", static_cast<long>(toHost(NPPM_ISMENUHIDDEN)));
	rowNum("HIDEMENU_HIDE_AGAIN", static_cast<long>(toHost(NPPM_HIDEMENU, 0, TRUE)));
	rowNum("HIDEMENU_SHOW", static_cast<long>(toHost(NPPM_HIDEMENU, 0, FALSE)));
	rowNum("ISMENUHIDDEN_RESTORED", static_cast<long>(toHost(NPPM_ISMENUHIDDEN)));

	// The status bar: the visible-state convention again.
	rowNum("HIDESTATUSBAR_HIDE", static_cast<long>(toHost(NPPM_HIDESTATUSBAR, 0, TRUE)));
	rowNum("ISSTATUSBARHIDDEN_AFTER_HIDE", static_cast<long>(toHost(NPPM_ISSTATUSBARHIDDEN)));
	rowNum("HIDESTATUSBAR_HIDE_AGAIN", static_cast<long>(toHost(NPPM_HIDESTATUSBAR, 0, TRUE)));
	rowNum("HIDESTATUSBAR_SHOW", static_cast<long>(toHost(NPPM_HIDESTATUSBAR, 0, FALSE)));
	rowNum("ISSTATUSBARHIDDEN_RESTORED", static_cast<long>(toHost(NPPM_ISSTATUSBARHIDDEN)));

	// The tab bar: the hidden-state convention.
	rowNum("HIDETABBAR_HIDE", static_cast<long>(toHost(NPPM_HIDETABBAR, 0, 1)));
	rowNum("ISTABBARHIDDEN_AFTER_HIDE", static_cast<long>(toHost(NPPM_ISTABBARHIDDEN)));
	rowNum("HIDETABBAR_HIDE_AGAIN", static_cast<long>(toHost(NPPM_HIDETABBAR, 0, 1)));
	rowNum("HIDETABBAR_SHOW", static_cast<long>(toHost(NPPM_HIDETABBAR, 0, 0)));
	rowNum("ISTABBARHIDDEN_RESTORED", static_cast<long>(toHost(NPPM_ISTABBARHIDDEN)));

	// The icon set is NOT the visibility: NPPM_GETTOOLBARICONSETCHOICE answers
	// which set is drawn, and hiding the band never calls setState, so the two
	// answers are the same number. TB_STANDARD = 4 is the factory's choice.
	rowNum("TOOLBAR_ICONSET", static_cast<long>(toHost(NPPM_GETTOOLBARICONSETCHOICE)));
	toHost(NPPM_HIDETOOLBAR, 0, TRUE);
	rowNum("TOOLBAR_ICONSET_WHEN_HIDDEN",
	       static_cast<long>(toHost(NPPM_GETTOOLBARICONSETCHOICE)));
	toHost(NPPM_HIDETOOLBAR, 0, FALSE);
}

void probeDocumentList()
{
	rowNum("DOCLIST_SHOWN_BEFORE", static_cast<long>(toHost(NPPM_ISDOCLISTSHOWN)));
	rowNum("DOCLIST_SHOW_RET", static_cast<long>(toHost(NPPM_SHOWDOCLIST, 0, 1)));
	rowNum("DOCLIST_SHOWN_AFTER_SHOW", static_cast<long>(toHost(NPPM_ISDOCLISTSHOWN)));
	rowNum("DOCLIST_HIDE_RET", static_cast<long>(toHost(NPPM_SHOWDOCLIST, 0, 0)));
	rowNum("DOCLIST_SHOWN_AFTER_HIDE", static_cast<long>(toHost(NPPM_ISDOCLISTSHOWN)));

	// Both column flags answer TRUE whatever the value: the message's whole
	// contract is the write, and the write is `isOff == TRUE`, so 2 means "not
	// off". The returns are all that is observable from a plugin; the == 1 rule
	// is pinned by the case's reading (NppBigSwitch.cpp:3809-3825).
	rowNum("DOCLIST_DISABLE_EXT_1", static_cast<long>(toHost(NPPM_DOCLISTDISABLEEXTCOLUMN, 0, 1)));
	rowNum("DOCLIST_DISABLE_EXT_2", static_cast<long>(toHost(NPPM_DOCLISTDISABLEEXTCOLUMN, 0, 2)));
	rowNum("DOCLIST_DISABLE_EXT_0", static_cast<long>(toHost(NPPM_DOCLISTDISABLEEXTCOLUMN, 0, 0)));
	rowNum("DOCLIST_DISABLE_PATH_1", static_cast<long>(toHost(NPPM_DOCLISTDISABLEPATHCOLUMN, 0, 1)));
	rowNum("DOCLIST_DISABLE_PATH_0", static_cast<long>(toHost(NPPM_DOCLISTDISABLEPATHCOLUMN, 0, 0)));
}

void probeDarkMode()
{
	// The answer is the engine's resolved state, which follows the appearance the
	// user is in — so the row pins the SHAPE (a bool, never a bitfield or a
	// surprise), and the harness's expected table calls the value itself ANY. The
	// colour rows below are what carry the weight, and they are judgements rather
	// than numbers so the table holds in either appearance.
	const long dark = static_cast<long>(toHost(NPPM_ISDARKMODEENABLED));
	rowNum("DARKMODE_ENABLED", dark);
	rowBool("DARKMODE_ENABLED_IS_A_BOOL", dark == 0 || dark == 1);

	DarkColorsProbe colors;
	const long size = static_cast<long>(sizeof(DarkColorsProbe));
	rowNum("DARKMODE_COLORS_PROBE_SIZE", size);

	// The size is the ABI version: a wrong size answers FALSE and writes nothing.
	::memset(&colors, 0, sizeof(colors));
	rowNum("DARKMODE_COLORS_SMALL_SIZE", static_cast<long>(
		toHost(NPPM_GETDARKMODECOLORS, static_cast<WPARAM>(size - 1),
		       reinterpret_cast<LPARAM>(&colors))));
	rowBool("DARKMODE_COLORS_SMALL_SIZE_WROTE_NOTHING",
	        std::memcmp(&colors, "\0\0\0\0", 4) == 0);

	::memset(&colors, 0, sizeof(colors));
	rowNum("DARKMODE_COLORS_OK", static_cast<long>(
		toHost(NPPM_GETDARKMODECOLORS, static_cast<WPARAM>(size),
		       reinterpret_cast<LPARAM>(&colors))));

	// Every field written: a struct that came back half-filled would mean the
	// port's Colors is not the reference's twelve, in order. At least the text
	// and the edge colours differ from 0 in either appearance.
	const std::uint32_t *field = reinterpret_cast<const std::uint32_t *>(&colors);
	int filled = 0;
	for (int i = 0; i < 12; ++i)
		if (field[i] != 0)
			++filled;
	rowBool("DARKMODE_COLORS_ALL_TWELVE_FIELDS_FILLED", filled == 12);

	// Right size, null struct. The reference's `if (currentColors != NULL)` has
	// no else, and the two cases under it are the editor's default colour
	// queries, so the fall-through reading says the caller picks up a colour. It
	// does not: the case ends in `return static_cast<LRESULT>(false);`, after
	// that brace (`NppBigSwitch.cpp:3776-3801`). Two rows rather than one,
	// because the useful half is that the answer is not the colour the
	// fall-through would have handed back — pinning 0 alone would not say which
	// of the two readings the port took. Both are appearance-independent, so
	// neither depends on which theme the host is drawing.
	const long nullAnswer = static_cast<long>(
		toHost(NPPM_GETDARKMODECOLORS, static_cast<WPARAM>(size), 0));
	const long bg = static_cast<long>(toHost(NPPM_GETEDITORDEFAULTBACKGROUNDCOLOR));
	rowBool("DARKMODE_COLORS_NULL_ANSWERS_FALSE", nullAnswer == 0);
	rowBool("DARKMODE_COLORS_NULL_ANSWER_NOT_A_COLOUR", nullAnswer != bg);
}

void probeViewState()
{
	HWND view = currentView();

	// Auto indent: the reference returns the AutoIndentMode, not a bool, so a
	// plugin testing != 0 reads "on". autoIndent_advanced = 1 is the factory
	// value (Parameters.h:767).
	rowNum("ISAUTOINDENTON", static_cast<long>(toHost(NPPM_ISAUTOINDENTON)));

	// The line-number margin width, and the quirk that rides along with setting
	// it: the reference's SET sends NPPM_INTERNAL_LINENUMBER, whose only handler
	// TOGGLES the margin, so every accepted call flips it. A plugin sees the flip
	// as the margin's WIDTH (hiding the margin takes the width to 0 and leaves the
	// type alone — the type is what the margin draws when it has room), and the
	// restore below flips it back a third time.
	rowNum("LINENUM_MODE_BEFORE", static_cast<long>(toHost(NPPM_GETLINENUMBERWIDTHMODE)));
	rowNum("LINENUM_MARGIN_BEFORE", static_cast<long>(toView(view, SCI_GETMARGINWIDTHN, 0)));
	rowNum("LINENUM_SET_INVALID", static_cast<long>(toHost(NPPM_SETLINENUMBERWIDTHMODE, 0, 3)));
	rowNum("LINENUM_MARGIN_AFTER_INVALID",
	       static_cast<long>(toView(view, SCI_GETMARGINWIDTHN, 0)));

	rowNum("LINENUM_SET_1", static_cast<long>(
		toHost(NPPM_SETLINENUMBERWIDTHMODE, 0, LINENUMWIDTH_DYNAMIC)));
	rowNum("LINENUM_MARGIN_AFTER_1", static_cast<long>(toView(view, SCI_GETMARGINWIDTHN, 0)));
	rowNum("LINENUM_MODE_AFTER_1", static_cast<long>(toHost(NPPM_GETLINENUMBERWIDTHMODE)));

	rowNum("LINENUM_SET_2", static_cast<long>(
		toHost(NPPM_SETLINENUMBERWIDTHMODE, 0, LINENUMWIDTH_CONSTANT)));
	rowNum("LINENUM_MARGIN_AFTER_2", static_cast<long>(toView(view, SCI_GETMARGINWIDTHN, 0)));
	rowNum("LINENUM_MODE_AFTER_2", static_cast<long>(toHost(NPPM_GETLINENUMBERWIDTHMODE)));

	toHost(NPPM_SETLINENUMBERWIDTHMODE, 0, LINENUMWIDTH_DYNAMIC);
	rowNum("LINENUM_MODE_RESTORED", static_cast<long>(toHost(NPPM_GETLINENUMBERWIDTHMODE)));
	rowNum("LINENUM_MARGIN_RESTORED", static_cast<long>(toView(view, SCI_GETMARGINWIDTHN, 0)));

	// Smooth font: the message drives the two views and writes no preference, so
	// SCI_GETFONTQUALITY is the whole answer (SC_EFF_QUALITY_DEFAULT = 0,
	// SC_EFF_QUALITY_LCD_OPTIMIZED = 3).
	rowNum("SMOOTHFONT_0_RET", static_cast<long>(toHost(NPPM_SETSMOOTHFONT, 0, 0)));
	rowNum("SMOOTHFONT_QUALITY_0", static_cast<long>(toView(view, SCI_GETFONTQUALITY)));
	rowNum("SMOOTHFONT_1_RET", static_cast<long>(toHost(NPPM_SETSMOOTHFONT, 0, 1)));
	rowNum("SMOOTHFONT_QUALITY_1", static_cast<long>(toView(view, SCI_GETFONTQUALITY)));

	// The border edge: `withBorderEdge = (lParam == 1)`, so 2 means "no edge".
	// TRUE either way — the row is the write's contract, not the answer's.
	rowNum("BORDER_EDGE_1", static_cast<long>(toHost(NPPM_SETEDITORBORDEREDGE, 0, 1)));
	rowNum("BORDER_EDGE_2", static_cast<long>(toHost(NPPM_SETEDITORBORDEREDGE, 0, 2)));
	rowNum("BORDER_EDGE_0", static_cast<long>(toHost(NPPM_SETEDITORBORDEREDGE, 0, 0)));

	// The theme's two defaults. The numbers belong to the theme, so the rows
	// that carry meaning are the relationship ones: they differ from each other,
	// and the dark-mode fallthrough above compares one of them.
	const long fg = static_cast<long>(toHost(NPPM_GETEDITORDEFAULTFOREGROUNDCOLOR));
	const long bg = static_cast<long>(toHost(NPPM_GETEDITORDEFAULTBACKGROUNDCOLOR));
	rowBool("EDITOR_DEFAULT_FG_DIFFERS_FROM_BG", fg != bg);

	// Tab colours: no tab is coloured in this session, so every question — the
	// current tab (-1), an out-of-range index, the other view, and a view that is
	// neither (which falls back to the active view, as the reference's `pDt`
	// default does) — answers -1, "no color (or unknown)".
	rowNum("TABCOLOR_CURRENT", static_cast<long>(toHost(NPPM_GETTABCOLORID, kMainView, -1)));
	rowNum("TABCOLOR_OUT_OF_RANGE", static_cast<long>(toHost(NPPM_GETTABCOLORID, kMainView, 999)));
	rowNum("TABCOLOR_OTHER_VIEW", static_cast<long>(toHost(NPPM_GETTABCOLORID, kSubView, 0)));
	rowNum("TABCOLOR_UNKNOWN_VIEW_INDEX0", static_cast<long>(toHost(NPPM_GETTABCOLORID, 7, 0)));

	// The filename at cursor. A's first line holds B's path (the harness wrote
	// it), so with the caret inside that path the answer is the path itself.
	switchToA();
	toView(view, SCI_SETSEL, 3, 3);
	std::wstring nameBuf(1024, L'\0');
	rowNum("FILENAME_AT_CURSOR_RET", static_cast<long>(
		toHost(NPPM_GETFILENAMEATCURSOR, static_cast<WPARAM>(nameBuf.size()),
		       reinterpret_cast<LPARAM>(nameBuf.data()))));
	nameBuf.resize(::wcslen(nameBuf.c_str()));
	rowBool("FILENAME_AT_CURSOR_IS_B", nameBuf == wide(envStr("NPP_QA_PHASE86_B")));

	// Too small answers FALSE and writes nothing — the reference's own rule, and
	// the reason a plugin must call twice.
	std::wstring smallBuf(1024, L'\0');
	smallBuf[0] = L'x';
	smallBuf[1] = L'y';
	rowNum("FILENAME_AT_CURSOR_TOO_SMALL", static_cast<long>(
		toHost(NPPM_GETFILENAMEATCURSOR, 2, reinterpret_cast<LPARAM>(smallBuf.data()))));
	rowBool("FILENAME_AT_CURSOR_TOO_SMALL_WROTE_NOTHING",
	        smallBuf[0] == L'x' && smallBuf[1] == L'y');

	// SCN_MODIFIED flags: the host ORs the request into the one mask and hands
	// the whole thing to both views, so one plugin's request cannot shrink
	// another's. SC_MOD_CONTAINER (0x40000) is the bit this probe asks for,
	// because it is the bit the message exists for: a container-mode plugin gets
	// its own actions back as one `SCN_MODIFIED` per action rather than one per
	// keystroke. The mask is runtime state only — the reference's
	// `_sintillaModEventMask` (Parameters.h:2010) is never written to config.xml —
	// so asking for it here cannot leak into another launch.
	const long kContainerBit = 0x40000;
	const long maskBefore = static_cast<long>(toView(view, SCI_GETMODEVENTMASK));
	rowNum("MODMASK_BEFORE", maskBefore);
	rowNum("MODMASK_ADD_RET", static_cast<long>(
		toHost(NPPM_ADDSCNMODIFIEDFLAGS, 0, kContainerBit)));
	const long maskAfter = static_cast<long>(toView(view, SCI_GETMODEVENTMASK));
	rowBool("MODMASK_ADDED_BIT", (maskAfter & kContainerBit) != 0);
	rowBool("MODMASK_KEPT_OLD_BITS", (maskAfter & maskBefore) == maskBefore);
	rowBool("MODMASK_IS_EXACTLY_OR", maskAfter == (maskBefore | kContainerBit));
	rowBool("MODMASK_SECOND_VIEW_SAME",
	        static_cast<long>(toView(g_host._scintillaSecondHandle, SCI_GETMODEVENTMASK))
		        == maskAfter);
}

void probeEncoders()
{
	switchToA();

	// DECODESCI answers the buffer's mode as the LOADER left it, not as the bytes
	// read: A is pure 7-bit ASCII, so `Utf8_16_Read` detects uni7Bit (5) — and
	// `FileManager::resolveLoadedEncoding` (Buffer.cpp:1165-1174) then turns that
	// into uniUTF8_NoBOM (4), because `_openAnsiAsUtf8` is true
	// (Parameters.h:500). The answer is therefore 4. The row below is the one that
	// says so; the first draft of this comment claimed 5, reading the detector's
	// number where the message answers the buffer's.
	rowNum("DECODE_MAIN_BEFORE", static_cast<long>(toHost(NPPM_DECODESCI, kMainView)));
	rowBool("DECODE_MAIN_BEFORE_IS_NOT_7BIT",
	        static_cast<long>(toHost(NPPM_DECODESCI, kMainView)) != kUni7Bit);

	// ENCODESCI answers what the detector found in the view's bytes, and that
	// detector is not "always UTF-8": pure 7-bit text is uni7Bit.
	rowNum("ENCODE_MAIN_ASCII", static_cast<long>(toHost(NPPM_ENCODESCI, kMainView)));

	// Put a non-ASCII character in the document and ask again: the same message
	// on the same buffer answers a different number, which is the clearest
	// evidence the port runs a detector rather than returning a constant.
	const char *text = "caf\xc3\xa9\n";
	toView(currentView(), SCI_SETTEXT, 0, reinterpret_cast<LPARAM>(text));
	rowNum("ENCODE_MAIN_UTF8", static_cast<long>(toHost(NPPM_ENCODESCI, kMainView)));
	rowBool("ENCODE_MAIN_UTF8_IS_UTF8_NOBOM",
	        static_cast<long>(toHost(NPPM_ENCODESCI, kMainView)) == kUniUtf8NoBom);
	// And the buffer's mode really changed: DECODESCI now answers the number
	// ENCODESCI returned, which is the reference's setUnicodeMode(um).
	rowNum("DECODE_MAIN_AFTER_ENCODE", static_cast<long>(toHost(NPPM_DECODESCI, kMainView)));

	// A view that is neither of the two answers -1, on both messages.
	rowNum("ENCODE_BAD_VIEW", static_cast<long>(toHost(NPPM_ENCODESCI, 7)));
	rowNum("DECODE_BAD_VIEW", static_cast<long>(toHost(NPPM_DECODESCI, 7)));

	// Put the document back the way the harness wrote it, so the file-level
	// messages below see what they expect. (This reload is one of the three
	// NPPM_RELOADFILE calls; the relay row counts only the pair below it.)
	WPath a(envStr("NPP_QA_PHASE86_A"));
	toHost(NPPM_RELOADFILE, 0, reinterpret_cast<LPARAM>(a.data()));
}

void probeMacro()
{
	// MacroStatus::Idle — nothing is being recorded or played back.
	rowNum("MACRO_STATUS", static_cast<long>(toHost(NPPM_GETCURRENTMACROSTATUS)));
}

void probePathsAndProgram()
{
	const std::string cfg = envStr("NPP_QA_PHASE86_CFG");
	const std::string a = envStr("NPP_QA_PHASE86_A");

	const std::wstring cmd = hostWide(NPPM_GETCURRENTCMDLINE);
	rowBool("CMDLINE_HAS_SETTINGS_DIR", narrow(cmd).find(cfg) != std::string::npos);
	rowBool("CMDLINE_HAS_FIRST_FILE", narrow(cmd).find(a) != std::string::npos);

	// Every language pack is UTF-8, on both programs.
	rowNum("NATIVELANG_ENCODING", static_cast<long>(toHost(NPPM_GETCURRENTNATIVELANGENCODING)));

	// The one byte-string answer in the surface. With the default (English)
	// language there is no language pack file at all: the reference's speaker
	// answers the empty string, and so does this host — which is what the row
	// says, and why the length form is the one a plugin must handle first.
	const std::string langFile = hostBytes(NPPM_GETNATIVELANGFILENAME);
	rowNum("NATIVELANG_FILENAME_LENGTH_WITH_DEFAULT_PACK",
	       static_cast<long>(toHost(NPPM_GETNATIVELANGFILENAME, 0, 0)));
	rowBool("NATIVELANG_FILENAME_EMPTY_WITH_DEFAULT_PACK", langFile.empty());

	// A fresh sandbox has no user-defined languages, and the first menu id is the
	// constant a plugin builds its own "run this UDL" commands from.
	int firstUserLangId = 0;
	rowNum("NBUSERLANG_COUNT", static_cast<long>(
		toHost(NPPM_GETNBUSERLANG, 0, reinterpret_cast<LPARAM>(&firstUserLangId))));
	rowBool("NBUSERLANG_FIRST_ID_IS_IDM_LANG_USER", firstUserLangId == IDM_LANG_USER);

	// The port has no install-side plugin folder at all — a code-sealed bundle
	// cannot hold one — so its one plugin root IS the user-side folder: the
	// "allowed" branch, permanently.
	rowNum("APPDATAPLUGINSALLOWED", static_cast<long>(toHost(NPPM_GETAPPDATAPLUGINSALLOWED)));

	// The settings dir, which is what -settingsDir chose.
	const std::wstring settingsDir = hostWide(NPPM_GETNPPSETTINGSDIRPATH);
	rowBool("SETTINGSDIR_IS_THE_SANDBOX", settingsDir == wide(cfg.c_str()));

	// A buffer that cannot hold the string answers 0, not the length — the
	// reference's `return 0`, which a plugin must not read as "empty path".
	std::wstring tiny(8, L'\0');
	tiny[0] = L'x';
	tiny[1] = L'y';
	rowNum("SETTINGSDIR_TOO_SMALL_RETURNS", static_cast<long>(
		toHost(NPPM_GETNPPSETTINGSDIRPATH, 2, reinterpret_cast<LPARAM>(tiny.data()))));
	rowBool("SETTINGSDIR_TOO_SMALL_UNCHANGED", tiny[0] == L'x' && tiny[1] == L'y');

	// No cloud folder in a fresh sandbox; the length is 0 either way.
	rowNum("CLOUDPATH_LENGTH_WHEN_UNSET", static_cast<long>(
		toHost(NPPM_GETSETTINGSONCLOUDPATH, 0, 0)));
	rowBool("CLOUDPATH_EMPTY", hostWide(NPPM_GETSETTINGSONCLOUDPATH).empty());

	// The plugin root is under the settings dir — the sandbox really is the
	// host's settings dir, which is also how this bundle got loaded.
	const std::wstring pluginHome = hostWide(NPPM_GETPLUGINHOMEPATH);
	rowBool("PLUGINHOME_IS_UNDER_SETTINGS_DIR",
	        narrow(pluginHome).rfind(narrow(settingsDir), 0) == 0);
}

void probeFindInFiles()
{
	// The one message the reference says cannot be a WM_COMMAND "due to the
	// number of parameters (2)": it opens the Find in Files tab and fills both
	// fields. lParam 0 leaves the filter field alone, which is the reference's
	// setFindReplaceFolderFilter rule.
	static std::wstring dir;
	dir = wide(envStr("NPP_QA_PHASE86_CFG"));
	dir.push_back(L'\0');
	rowNum("FINDINFILES_LAUNCH_RET", static_cast<long>(
		toHost(NPPM_LAUNCHFINDINFILESDLG, reinterpret_cast<WPARAM>(dir.data()), 0)));
}

void probePosition()
{
	switchToA();

	const uintptr_t buf = static_cast<uintptr_t>(toHost(NPPM_GETCURRENTBUFFERID));
	rowBool("CURRENT_BUFFERID_IS_REAL", buf != 0);

	// The packed answer: the view in the top two bits, the index in the rest.
	const long packed = static_cast<long>(toHost(NPPM_GETPOSFROMBUFFERID, buf, kMainView));
	rowNum("POS_MAIN_VIEW", (packed >> 30) & 0x3);
	rowNum("POS_MAIN_INDEX", packed & 0x3FFFFFFF);

	// The priority view only decides which of two hits wins; a buffer that lives
	// only in the main view still answers the main view when the sub view is
	// given priority.
	rowNum("POS_PRIORITY_SUB_STILL_MAIN",
	       (static_cast<long>(toHost(NPPM_GETPOSFROMBUFFERID, buf, kSubView)) >> 30) & 0x3);

	// A buffer that is nowhere: -1, the documented "not open".
	rowNum("POS_UNKNOWN_BUFFER", static_cast<long>(
		toHost(NPPM_GETPOSFROMBUFFERID, 0x1, kMainView)));

	// And now really move it. The View menu's "Move to Other View" row is the
	// only route a plugin has to the second view, and after it the same question
	// answers SUB_VIEW with the same index.
	toHost(NPPM_MENUCOMMAND, 0, IDM_VIEW_GOTO_ANOTHER_VIEW);
	const long moved = static_cast<long>(toHost(NPPM_GETPOSFROMBUFFERID, buf, kMainView));
	rowNum("POS_AFTER_MOVE_VIEW", (moved >> 30) & 0x3);
	rowNum("POS_AFTER_MOVE_INDEX", moved & 0x3FFFFFFF);
	rowNum("POS_AFTER_MOVE_PRIORITY_SUB_VIEW",
	       (static_cast<long>(toHost(NPPM_GETPOSFROMBUFFERID, buf, kSubView)) >> 30) & 0x3);

	toHost(NPPM_MENUCOMMAND, 0, IDM_VIEW_GOTO_ANOTHER_VIEW);
	const long back = static_cast<long>(toHost(NPPM_GETPOSFROMBUFFERID, buf, kMainView));
	rowNum("POS_AFTER_MOVE_BACK", (back >> 30) & 0x3);
	// The index it lands on: docGotoAnotherEditView re-adds the tab, so a document
	// that was tab 0 comes back as a LATER tab of the view. Worth pinning — it is
	// the reason every document block addresses A by name instead of by index.
	rowNum("POS_AFTER_MOVE_BACK_INDEX", back & 0x3FFFFFFF);
}

void probeSessions()
{
	const std::string cfg = envStr("NPP_QA_PHASE86_CFG");
	const std::string a = envStr("NPP_QA_PHASE86_A");
	const std::string missing = envStr("NPP_QA_PHASE86_MISSING");
	const std::string saveCur = cfg + "/session-current.xml";
	const std::string saveList = cfg + "/session-list.xml";
	const std::string notXml = cfg + "/not-a-session.txt";

	// NPPM_SAVECURRENTSESSION: the live session, and the answer is the path
	// pointer the caller passed — the reference's (LRESULT) cast, which is why
	// the documented plugin-facing signature says wchar_t*.
	WPath pathSaveCur(saveCur);
	const long savedRet = static_cast<long>(
		toHost(NPPM_SAVECURRENTSESSION, 0, reinterpret_cast<LPARAM>(pathSaveCur.data())));
	rowBool("SESSION_SAVECURRENT_ANSWERS_THE_PATH",
	        savedRet == static_cast<long>(reinterpret_cast<intptr_t>(pathSaveCur.data())));
	rowBool("SESSION_SAVECURRENT_FILE_EXISTS", fileExists(saveCur));
	// Two documents open and both are on disk, so both are in the file and
	// nothing else is: the capture is the reference's default-argument call,
	// includeUntitledDoc FALSE, whose rule is "does the path exist".
	rowBool("SESSION_SAVECURRENT_HAS_BOTH_FILES", fileContainsCount(saveCur, "<File ", 2));
	rowBool("SESSION_SAVECURRENT_NULL_PATH_ANSWERS_NULL",
	        static_cast<long>(toHost(NPPM_SAVECURRENTSESSION, 0, 0)) == 0);

	// NPPM_SAVESESSION: an explicit list, one file of which does not exist. The
	// reference keeps only the ones that do (NppIO.cpp:2928-2932).
	WPath pathList(saveList);
	WPath fileA(a);
	WPath fileB(missing);
	wchar_t *files[2] = { fileA.data(), fileB.data() };
	sessionInfo si;
	si.sessionFilePathName = pathList.data();
	si.nbFile = 2;
	si.files = files;
	const long listRet = static_cast<long>(
		toHost(NPPM_SAVESESSION, 0, reinterpret_cast<LPARAM>(&si)));
	rowBool("SESSION_SAVE_ANSWERS_THE_PATH",
	        listRet == static_cast<long>(reinterpret_cast<intptr_t>(pathList.data())));
	rowBool("SESSION_SAVE_KEEPS_EXISTING_ONLY", fileContainsCount(saveList, "<File ", 1));
	rowBool("SESSION_SAVE_NULL_STRUCT_ANSWERS_NULL",
	        static_cast<long>(toHost(NPPM_SAVESESSION, 0, 0)) == 0);

	// Reading a session file back: the count and the validity flag, which is how
	// a plugin tells "no files" from "not a session file".
	BOOL valid = true;
	rowNum("SESSION_GETNB_FILES", static_cast<long>(
		toHost(NPPM_GETNBSESSIONFILES, reinterpret_cast<WPARAM>(&valid),
		       reinterpret_cast<LPARAM>(pathList.data()))));
	rowBool("SESSION_GETNB_VALID", valid != 0);

	// The plugin's own array of buffers. The reference writes into each row
	// without checking that the row exists — the plugin is expected to have asked
	// for the count first, and this probe did.
	std::vector<std::wstring> rows(4, std::wstring(4096, L'\0'));
	std::vector<wchar_t *> ptrs;
	for (std::wstring &r : rows)
		ptrs.push_back(r.data());
	rowNum("SESSION_GETFILES_RET", static_cast<long>(
		toHost(NPPM_GETSESSIONFILES, reinterpret_cast<WPARAM>(ptrs.data()),
		       reinterpret_cast<LPARAM>(pathList.data()))));
	// The rows are the plugin's own buffers, which stay 4096 wchar_t long: the
	// host writes the string into them and does not resize the caller's std::wstring,
	// so the comparison is the C string, not the container.
	row("SESSION_GETFILES_FIRST", narrow(rows[0].c_str()));
	rowBool("SESSION_GETFILES_FIRST_IS_A",
	        ::wcscmp(rows[0].c_str(), wide(a.c_str()).c_str()) == 0);
	rowBool("SESSION_GETFILES_ONLY_ONE_ROW_WRITTEN",
	        ::wcslen(rows[1].c_str()) == 0 && ::wcslen(rows[2].c_str()) == 0);

	// A file that is not a session: 0 files, flag left false. The error box the
	// reference would show is suppressed for these two messages on both programs
	// (loadSession's third argument, which the cases pass as true).
	std::FILE *nf = std::fopen(notXml.c_str(), "wb");
	if (nf != nullptr)
	{
		std::fputs("this is not xml at all\n", nf);
		std::fclose(nf);
	}
	WPath pathNotXml(notXml);
	valid = true;
	rowNum("SESSION_GETNB_NOTXML", static_cast<long>(
		toHost(NPPM_GETNBSESSIONFILES, reinterpret_cast<WPARAM>(&valid),
		       reinterpret_cast<LPARAM>(pathNotXml.data()))));
	rowBool("SESSION_GETNB_NOTXML_VALID", valid != 0);

	// An empty path: the reference's guard, count 0, flag still false.
	valid = true;
	std::wstring empty(1, L'\0');
	rowNum("SESSION_GETNB_EMPTY_PATH", static_cast<long>(
		toHost(NPPM_GETNBSESSIONFILES, reinterpret_cast<WPARAM>(&valid),
		       reinterpret_cast<LPARAM>(empty.data()))));
	rowBool("SESSION_GETNB_EMPTY_PATH_VALID", valid != 0);

	// NPPM_LOADSESSION answers TRUE whatever file it was given — a file that
	// will not parse gives the user an error box and the plugin TRUE. Only the
	// valid one is driven here, because that box is modal on both programs and a
	// probe must not sit in it.
	// What is pinned is the ANSWER: the reference's case calls fileLoadSession and
	// answers TRUE whatever the file did, so a plugin never learns whether the
	// session parsed. (What loadSession then does with the tabs is Phase 24's
	// behaviour, certified by its own harness, not this message's.)
	rowNum("SESSION_LOAD_RET", static_cast<long>(
		toHost(NPPM_LOADSESSION, 0, reinterpret_cast<LPARAM>(pathList.data()))));
}

void probeFiles()
{
	const std::string a = envStr("NPP_QA_PHASE86_A");
	const std::string missing = envStr("NPP_QA_PHASE86_MISSING");
	const std::string asPath = std::string(envStr("NPP_QA_PHASE86_CFG")) + "/saved-as.txt";

	switchToA();

	// NPPM_RELOADBUFFERID: the current buffer, no alert. 0 answers FALSE, and so
	// does an id the file manager does not know — the reference's own guard.
	const uintptr_t buf = static_cast<uintptr_t>(toHost(NPPM_GETCURRENTBUFFERID));
	rowNum("RELOAD_BUFFERID_RET", static_cast<long>(toHost(NPPM_RELOADBUFFERID, buf, 0)));
	rowNum("RELOAD_BUFFERID_ZERO", static_cast<long>(toHost(NPPM_RELOADBUFFERID, 0, 0)));

	// NPPM_RELOADFILE is the one published message that both answers and relays:
	// the reference sets `result` and `break`s, so the tail of process() relays
	// it to every plugin's messageProc before the answer is returned. This probe
	// IS one of those plugins, so its own counter is the witness — and it is a
	// delta, because the encoder block reloaded once before.
	const int relaysBefore = g_reloadFileRelays;
	WPath pathA(a);
	WPath pathMissing(missing);
	rowNum("RELOADFILE_RET", static_cast<long>(
		toHost(NPPM_RELOADFILE, 0, reinterpret_cast<LPARAM>(pathA.data()))));
	rowNum("RELOADFILE_MISSING_RET", static_cast<long>(
		toHost(NPPM_RELOADFILE, 0, reinterpret_cast<LPARAM>(pathMissing.data()))));
	rowNum("RELOADFILE_RELAY_COUNT", g_reloadFileRelays - relaysBefore);
	rowNum("RELOADFILE_NULL_PATH_RET", static_cast<long>(toHost(NPPM_RELOADFILE, 0, 0)));

	// A message the host answers is never relayed — the tail only runs for the
	// ones it does not. NPPM_ISTABBARHIDDEN is answered, so this stays 0.
	toHost(NPPM_ISTABBARHIDDEN);
	rowNum("ISTABBARHIDDEN_RELAY_COUNT", g_tabBarQueryRelays);

	// NPPM_SAVEFILE: fileSaveSpecific — the current view's tab first, then the
	// other, then FALSE. The name is the full path.
	WPath saveA(a);
	rowNum("SAVEFILE_RET", static_cast<long>(
		toHost(NPPM_SAVEFILE, 0, reinterpret_cast<LPARAM>(saveA.data()))));
	WPath saveMissing(missing);
	rowNum("SAVEFILE_MISSING_RET", static_cast<long>(
		toHost(NPPM_SAVEFILE, 0, reinterpret_cast<LPARAM>(saveMissing.data()))));

	// NPPM_SAVECURRENTFILEAS with isCopy TRUE: the file is written and the buffer
	// keeps its own name, which is what makes the next row meaningful.
	WPath saveAs(asPath);
	rowNum("SAVECURRENTFILEAS_COPY_RET", static_cast<long>(
		toHost(NPPM_SAVECURRENTFILEAS, TRUE, reinterpret_cast<LPARAM>(saveAs.data()))));
	rowBool("SAVECURRENTFILEAS_FILE_EXISTS", fileExists(asPath));
	rowBool("SAVECURRENTFILEAS_BUFFER_KEPT_NAME",
	        hostFixedWide(NPPM_GETFULLCURRENTPATH) == wide(a.c_str()));
	rowNum("SAVECURRENTFILEAS_NULL_NAME", static_cast<long>(
		toHost(NPPM_SAVECURRENTFILEAS, TRUE, 0)));
}

void probeUntitledTab()
{
	const std::string a = envStr("NPP_QA_PHASE86_A");

	// A named file's buffer is not untitled, so the message refuses it before
	// anything else — the reference's `!buf->isUntitled()`.
	const uintptr_t fileBuf = static_cast<uintptr_t>(toHost(NPPM_GETCURRENTBUFFERID));
	WPath goodName("probe-named");
	rowNum("SETUNTITLEDNAME_ON_FILE_BUFFER", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, fileBuf, reinterpret_cast<LPARAM>(goodName.data()))));
	rowBool("SETUNTITLEDNAME_FILE_BUFFER_KEPT_NAME",
	        hostFixedWide(NPPM_GETFULLCURRENTPATH) == wide(a.c_str()));

	// A real untitled tab, through the same funnel a plugin's menu row uses.
	toHost(NPPM_MENUCOMMAND, 0, IDM_FILE_NEW);
	const uintptr_t untitledBuf = static_cast<uintptr_t>(toHost(NPPM_GETCURRENTBUFFERID));
	rowBool("NEW_TAB_IS_A_DIFFERENT_BUFFER", untitledBuf != fileBuf);

	// The untitled label is the reference's "new " plus a number, and the tab's
	// "full path" is that label — which is why the rename below is observable at
	// all from a plugin.
	const std::wstring before = hostPathForBuffer(NPPM_GETFULLPATHFROMBUFFERID, untitledBuf);
	rowBool("UNTITLED_NAME_IS_A_NEW_TAB", before.compare(0, 4, L"new ") == 0);

	// The four rejections, in the reference's order: empty after trimming, too
	// long, a reserved character, and a name another tab already has.
	WPath spaces("   ");
	rowNum("SETUNTITLEDNAME_SPACES", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf, reinterpret_cast<LPARAM>(spaces.data()))));

	WPath longName(std::string(64, 'x'));
	rowNum("SETUNTITLEDNAME_TOOLONG", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf, reinterpret_cast<LPARAM>(longName.data()))));

	WPath reservedName("probe:tab");
	rowNum("SETUNTITLEDNAME_RESERVED_CHAR", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf,
		       reinterpret_cast<LPARAM>(reservedName.data()))));

	// The accepted one, with the two notifications the reference sends around the
	// write. The trailing spaces are trimmed by the host, so the tab's name is
	// exactly what the probe asked for minus the padding.
	WPath newName("  probe-tab  ");
	rowNum("SETUNTITLEDNAME_OK", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf, reinterpret_cast<LPARAM>(newName.data()))));
	rowBool("SETUNTITLEDNAME_FILEBEFORERENAME_SEEN", g_sawFileBeforeRename);
	rowBool("SETUNTITLEDNAME_FILERENAMED_SEEN", g_sawFileRenamed);
	row("SETUNTITLEDNAME_NAME_AFTER", narrow(
		hostPathForBuffer(NPPM_GETFULLPATHFROMBUFFERID, untitledBuf)));

	// The duplicate: the tab now HAS that name, so the same call finds it and
	// refuses.
	WPath again("probe-tab");
	rowNum("SETUNTITLEDNAME_DUPLICATE", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf, reinterpret_cast<LPARAM>(again.data()))));

	// A null name is the reference's very first refusal.
	rowNum("SETUNTITLEDNAME_NULL", static_cast<long>(
		toHost(NPPM_SETUNTITLEDNAME, untitledBuf, 0)));

	switchToA();
}

void runProbe()
{
	stateRows("START");
	probeChrome();
	stateRows("CHROME");
	probeDocumentList();
	stateRows("DOCLIST");
	probeDarkMode();
	probeViewState();
	stateRows("VIEWSTATE");
	probeEncoders();
	stateRows("ENCODERS");
	probeMacro();
	probePathsAndProgram();
	stateRows("PATHS");
	probeFindInFiles();
	stateRows("FIFO");
	probePosition();
	stateRows("POSITION");
	probeSessions();
	stateRows("SESSIONS");
	probeFiles();
	stateRows("FILES");
	probeUntitledTab();
	stateRows("UNTITLED");

	// The blocking one, last, and only when the harness asked for it — and it
	// cannot be triggered from here, which is the interesting part.
	//
	// NPPM_TRIGGERTABBARCONTEXTMENU is the one message in this surface that does
	// not answer while the user is still looking at it: the reference's
	// TrackPopupMenu and this program's popup controller both run a tracking
	// loop, and the call comes back only when the menu is dismissed. To see that,
	// the menu has to STAY up, and the popup controller closes a menu whose
	// application is not the active one (NppMenuPopupController.mm:620 — the
	// rule behind "click another app, the menu goes away").
	//
	// This handler is running inside applicationDidFinishLaunching. The app has
	// asked to be the active application (AppDelegate.mm:1395) and nothing has
	// answered yet: the activation is an event, and AppKit dispatches events in
	// -[NSApplication run], which has not started. So a menu opened from here
	// opens and closes inside one pass of the launch, and a harness reading the
	// report sees a call that answered immediately — the very failure this step
	// exists to catch. The first two runs of this probe found exactly that, and
	// sleeping or spinning the CoreFoundation run loop here does not help: the
	// spin is not the AppKit event loop.
	//
	// So the probe hands the trigger to the main queue and returns, and the
	// launch finishes. dispatch_after is a public system API, and deferring work
	// to the loop is what a plugin with a modal dialog does on every platform;
	// by the time the block runs, the app is the active application and the menu
	// the message opens is on the screen and stays there.
	if (std::string(envStr("NPP_QA_PHASE86_MODE")) == "menu")
	{
		const std::string reportPath(envStr("NPP_QA_PHASE86_REPORT"));
		::dispatch_after(::dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
		                 ::dispatch_get_main_queue(), ^{
			row("TABMENU_ABOUT_TO_TRIGGER", "1");
			// The harness waits for this line, then ends the process: the call
			// below does not come back until the menu is dismissed, on this
			// program exactly as on the other one, and a harness that waited for
			// it would wait forever.
			std::fprintf(stderr, "p86-qa: about-to-trigger-tab-menu\n");
			std::fflush(stderr);
			toHost(NPPM_TRIGGERTABBARCONTEXTMENU, kMainView, 0);
			// Reaching this line is the failure the harness looks for: it would
			// mean the message answered immediately and no menu was ever up.
			row("TABMENU_RETURNED", "1");
			if (g_report != nullptr)
			{
				std::fflush(g_report);
				std::fclose(g_report);
				g_report = nullptr;
			}
			(void)reportPath;
		});
	}
}

void openReportAndRun()
{
	const char *path = envStr("NPP_QA_PHASE86_REPORT");
	if (path[0] == '\0')
		return;

	g_report = std::fopen(path, "wb");
	if (g_report == nullptr)
		return;

	runProbe();

	// "menu" mode keeps the report open: its last rows come from a block on the
	// main queue, after the launch has finished, and rows written to a closed
	// file are simply gone.
	if (std::string(envStr("NPP_QA_PHASE86_MODE")) == "menu")
		return;

	std::fclose(g_report);
	g_report = nullptr;

	std::fprintf(stderr, "p86-qa: probe reported\n");
	std::fflush(stderr);
}

} // namespace

// ---------------------------------------------------------------------------
// the six exports (PluginInterface.h:65-72)
// ---------------------------------------------------------------------------

extern "C" {

BOOL isUnicode()
{
	return TRUE;
}

void setInfo(NppData notepadPlusData)
{
	g_host = notepadPlusData;
}

const wchar_t *getName()
{
	return L"Phase 86 Probe";
}

// One row, never run by hand — everything is driven by NPPN_READY, because the
// messages this phase adds need a host that has finished booting. The row exists
// because the host refuses a plugin whose command table is empty
// (PluginsManager.cpp:171-172), which is itself worth a witness.
FuncItem g_funcItem[1];

FuncItem *getFuncsArray(int *nbFuncItem)
{
	std::wcscpy(g_funcItem[0]._itemName, L"Phase 86 Probe Report");
	g_funcItem[0]._pFunc = openReportAndRun;
	g_funcItem[0]._init2Check = false;
	g_funcItem[0]._pShKey = nullptr;
	*nbFuncItem = 1;
	return g_funcItem;
}

void beNotified(SCNotification *notifyCode)
{
	if (notifyCode == nullptr)
		return;

	switch (notifyCode->nmhdr.code)
	{
		case NPPN_FILEBEFORERENAME:
			g_sawFileBeforeRename = true;
			break;

		case NPPN_FILERENAMED:
			g_sawFileRenamed = true;
			break;

		case NPPN_READY:
			// The host is booted: the chrome exists, the documents are open, the
			// handles are the live ones. This is the reference's own lifecycle
			// point at which a plugin may ask anything.
			openReportAndRun();
			break;

		default:
			break;
	}
}

// The relay side. NPPM_RELOADFILE is the only published message the host both
// answers and relays, and these counters are the phase's only witness that the
// relay happens — the second one is the same channel's other half, the message
// that must never arrive.
LRESULT messageProc(UINT Message, WPARAM wParam, LPARAM lParam)
{
	(void)wParam;
	(void)lParam;

	if (Message == NPPM_RELOADFILE)
		++g_reloadFileRelays;
	else if (Message == NPPM_ISTABBARHIDDEN)
		++g_tabBarQueryRelays;

	return 0;	// DefWindowProc's answer, the sample plugin's convention
}

} // extern "C"
