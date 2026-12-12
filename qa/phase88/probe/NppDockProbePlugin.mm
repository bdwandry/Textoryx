// NppDockProbePlugin.mm — Phase 88's probe plugin (qa/phase88).
//
// Phase 88 gives a plugin a dockable panel: it hands the host an NSView it made,
// the host docks it into a container whose caption and tab strip the host draws,
// and the six NPPM_DMM* messages then name that panel by the handle the plugin
// kept. A host cannot make that claim about itself. "The case returned TRUE" is
// equally true when nothing was docked, when the view was adopted but never laid
// out, or when the notification went to the wrong object. So the proof is a
// plugin: the real loader finds it, setInfo hands it the real NppData, and
// NPPN_READY tells it to dock two panels and read them back through the messages
// the reference answers.
//
// What each row is a claim about:
//
//   registration  the record the plugin filled in is the record the host docks:
//   reg-*-answers  the message's answer, then the state of the plugin's own view
//                  once the call returns. The view has a superview (the container
//                  adopted it, the counterpart of DockingCont.cpp:136's
//                  SetParent), is in a window, has a size the container gave it,
//                  and is or is not the visible tab — the second panel arrives
//                  hidden because the first is still selected, which is
//                  viewDockedWidget hiding the tab it is replacing before it
//                  selects the new one (DockingCont.cpp:1493-1511).
//   the handle     NPPM_DMMGETPLUGINHWNDBYNAME answers the pointer the plugin
//                  handed over: for a named panel, for a module alone (the
//                  reference's NULL windowName means the first row of that
//                  module), case-insensitively (both of the reference's compares
//                  are _wcsicmp, NppBigSwitch.cpp:3271-3277), and NULL for a name
//                  or a module nobody registered — the reference's NULL, not an
//                  exception and not the last good value.
//   show and hide  NPPM_DMMHIDE and NPPM_DMMSHOW move the plugin's own view, and
//                  the plugin reads its own hidden flag back: the message reached
//                  the panel it named, not merely some panel. A handle nothing
//                  registered is the reference's no-op — answered, and nothing
//                  moved.
//   the live string  pszAddInfo is a pointer the plugin owns (DockingCont.cpp:
//                  121-123 copies the pointer, not the text), so editing it and
//                  sending NPPM_DMMUPDATEDISPINFO changes the caption. A plugin
//                  cannot read the host's caption; the host seam reports it, in
//                  this same file, as at-a-caption.
//   the other tab  NPPM_DMMVIEWOTHERTAB raises a panel by name, which the plugin
//                  observes as its own view becoming visible again and the other
//                  one's not.
//   the DMN_* rows  written by the panel's own view as the notifications arrive,
//                  from anywhere in the run — at registration, on a tab switch,
//                  when the host seam floats the container and docks it again,
//                  and when the close button is pressed. They are why the file
//                  reads as a timeline: the host's before-and-after rows and the
//                  plugin's notification rows interleave in the order they
//                  actually happened.
//
// The view is the plugin's, and so is its drawing: a flat fill and the panel's
// name, which is what a plugin with no content of its own would draw, and enough
// for a screenshot to tell the plugin's pixels from the container's chrome.
//
// Objective-C++ because the seam is an NSView: a plugin that docks a panel on
// this platform writes its view in Objective-C++ for exactly the reason it links
// AppKit. The published headers are still the only host interface this file
// includes — NppPluginDocking.h is the plugin-facing record and the notification
// protocol, and nothing here reaches into Sources/App.
//
// Env (set by run.sh):
//   NPP_QA_PHASE88_REPORT  the file to write rows to (required)
//   NPP_QA_PHASE88_DOCK    left | right | top | bottom — the DWS_DF_CONT_* the
//                          panels ask for. The harness asks for one container on
//                          the first launch and a different one on the second, so
//                          a panel that comes back in the first launch's
//                          container is proof the persisted <PluginDlg> chapter
//                          won, not the default.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <string>

#import <AppKit/AppKit.h>

#include "NppPluginInterface.h"    // NppData, FuncItem, the six exports
#include "NppNotepadPlusMsgs.h"    // NPPM_DMM*, NPPN_READY
#include "NppPluginDocking.h"      // DockedWidgetData, DWS_*, CONT_*, the protocol

static NppData g_npp{};
static const wchar_t kModule[] = L"NppDockProbePlugin.bundle";

// The two panels. A carries the tab icon and the live pszAddInfo; B vetoes
// DMN_CLOSE, which is the branch the host's close button has to honour.
static constexpr int kDlgA = 48001;
static constexpr int kDlgB = 48002;
static const wchar_t kNameA[] = L"Phase 88 Probe";
static const wchar_t kNameB[] = L"Phase 88 Probe B";

// pszAddInfo is the plugin's own storage, and the host is expected to follow the
// pointer again on every caption pass — so this is a buffer, not a literal.
static wchar_t g_addInfoA[32] = L"first";

// Rows. The host seam appends to the same file with its own writer, so every row
// is opened, written and closed on its own: an ordering two writers agree on
// needs no shared handle and no buffering.
static void qaRow(const std::string &key, const std::string &value)
{
	const char *path = std::getenv("NPP_QA_PHASE88_REPORT");
	if (path == nullptr || path[0] == '\0')
		return;
	std::FILE *f = std::fopen(path, "ab");
	if (f == nullptr)
		return;
	std::fprintf(f, "%s %s\n", key.c_str(), value.c_str());
	std::fclose(f);
}

static void qaRowBool(const std::string &key, bool v) { qaRow(key, v ? "1" : "0"); }

static LRESULT send(UINT msg, WPARAM w, LPARAM l)
{
	return g_npp._sendMessage(g_npp._nppHandle, msg, w, l);
}

// The plugin's side of a dockable panel: it draws itself, and it answers the
// notifications the reference SendNotify's at the plugin's window. The host owns
// the frame it is asked to draw into and asks it for nothing else.
@interface NppDockProbeView : NSView <NppPluginDockNotifications>
@property (nonatomic, copy) NSString *who;         // "a" | "b" — the row key
@property (nonatomic, assign) BOOL vetoesClose;    // DMN_CLOSE's answer
// The three notifications that arrive on every layout and every tab change are
// counted, not streamed: DockingCont.cpp:1346-1366 sends DMN_FLOATDROPPED to
// every tab's client window from inside onSize, docked or floating, so a panel
// gets one per layout pass, and how many passes a launch runs depends on how the
// window happens to settle. The claim "the notification reached the plugin's
// view" needs one row, and the plugin asks these counters around the actions it
// takes itself, where the answer is a fact about this message rather than about
// how many times the shell resized.
@property (nonatomic, assign) NSInteger switchedInCount;
@property (nonatomic, assign) NSInteger switchedOffCount;
@property (nonatomic, assign) NSInteger floatDroppedCount;
@end

@implementation NppDockProbeView

- (void)drawRect:(NSRect)dirty
{
	[[NSColor colorWithSRGBRed:0.10 green:0.32 blue:0.55 alpha:1.0] set];
	NSRectFill(dirty);

	const NSString *t = [@"probe " stringByAppendingString:_who];
	[t drawAtPoint:NSMakePoint(6, 6)
	    withAttributes:@{ NSFontAttributeName : [NSFont systemFontOfSize:11],
	                      NSForegroundColorAttributeName : NSColor.whiteColor }];
}

// ---- the DMN_* rows, written as they arrive -------------------------------
// The value is the container index the notification carries for dock and float
// (MAKELONG(DMN_DOCK, iCont) — HIWORD), and 1 for the rest.
- (void)panelDockedToContainer:(NSInteger)iCont
{
	qaRow([NSString stringWithFormat:@"dmn-%@-dock", _who].UTF8String,
	      std::to_string((long long)iCont));
}

- (void)panelFloatingInContainer:(NSInteger)iCont
{
	qaRow([NSString stringWithFormat:@"dmn-%@-float", _who].UTF8String,
	      std::to_string((long long)iCont));
}

- (void)panelSwitchedIn
{
	++_switchedInCount;
}

- (void)panelSwitchedOff
{
	++_switchedOffCount;
}

- (void)panelFloatDropped
{
	++_floatDroppedCount;
}

- (BOOL)panelShouldClose
{
	// Both branches are reported: the row says the panel was asked, and its value
	// is the answer. The host seam's close-* and veto-* rows say what the
	// container did with it.
	qaRow([NSString stringWithFormat:@"dmn-%@-close", _who].UTF8String,
	      _vetoesClose ? "0" : "1");
	return _vetoesClose ? NO : YES;
}

@end

// The two panels' views and the records that describe them. Both outlive the
// registration: the host keeps the pointers in the widget record exactly as the
// reference keeps them in DockedWidgetData, and a plugin that freed its own view
// would break here the way it breaks on Windows.
static NppDockProbeView *g_viewA = nil;
static NppDockProbeView *g_viewB = nil;
static DockedWidgetData g_recA;
static DockedWidgetData g_recB;
static NSImage *g_icon = nil;   // hIconTab — an NSImage *, retained by the plugin

// The handle the messages name a panel by, as the host answers it: the value
// NPPM_DMMGETPLUGINHWNDBYNAME returns for that panel, compared by the caller
// against the pointer the plugin handed over as hClient.
static void *sendGetHandle(const wchar_t *windowName, const wchar_t *moduleName)
{
	return reinterpret_cast<void *>(send(NPPM_DMMGETPLUGINHWNDBYNAME,
		reinterpret_cast<WPARAM>(const_cast<wchar_t *>(windowName)),
		reinterpret_cast<LPARAM>(const_cast<wchar_t *>(moduleName))));
}

// The row set every launch that docks a panel writes: the state of the view the
// plugin owns, immediately after the registration returned, plus the two
// notifications the registration itself is supposed to produce — DMN_SWITCHIN for
// the panel that just became the visible tab (DockingCont.cpp:1513-1529 selects
// the new tab) and DMN_FLOATDROPPED from the layout pass that sized it (:1345-1363
// sends it to every tab's client window, docked or not).
static void rowView(NppDockProbeView *v)
{
	const std::string k(v.who.UTF8String);
	qaRow("reg-" + k + "-adopted", std::to_string(v.superview != nil));
	qaRow("reg-" + k + "-window", std::to_string(v.window != nil));
	qaRow("reg-" + k + "-hidden", std::to_string(v.isHidden));
	qaRow("reg-" + k + "-sized",
	      std::to_string(v.frame.size.width > 1 && v.frame.size.height > 1));
	qaRow("reg-" + k + "-switchin", std::to_string(v.switchedInCount > 0));
	qaRow("reg-" + k + "-floatdropped", std::to_string(v.floatDroppedCount > 0));
}

// The default container the harness asks for. The DWS_DF_* bits are only ever
// consulted on a panel's first registration (DockingManager.cpp:595-621), which
// is what makes the second launch's container a statement about config.xml.
static UINT defaultContMask()
{
	const char *d = std::getenv("NPP_QA_PHASE88_DOCK");
	if (d == nullptr)
		return DWS_DF_CONT_LEFT;
	if (std::strcmp(d, "right") == 0)
		return DWS_DF_CONT_RIGHT;
	if (std::strcmp(d, "top") == 0)
		return DWS_DF_CONT_TOP;
	if (std::strcmp(d, "bottom") == 0)
		return DWS_DF_CONT_BOTTOM;
	return DWS_DF_CONT_LEFT;
}

static void runProbe()
{
	// The file is created before anything is docked, so the host seam's first
	// append has something to append to; the truncate is the launch's own.
	if (const char *p = std::getenv("NPP_QA_PHASE88_REPORT"))
	{
		if (p[0] != '\0')
		{
			if (std::FILE *f = std::fopen(p, "wb"))
				std::fclose(f);
		}
	}

	const UINT df = defaultContMask();
	qaRow("probe-dock", df == DWS_DF_CONT_RIGHT ? "right"
	      : df == DWS_DF_CONT_TOP ? "top"
	      : df == DWS_DF_CONT_BOTTOM ? "bottom" : "left");

	// The tab icon. DockingManager.cpp:568-576 builds an image list from the HICON
	// it is given and destroys it; here the same 16pt image is drawn from and
	// reference-counted, so the plugin keeps its own reference (the host's read of
	// hIconTab is a bridge, not a retain).
	g_icon = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
	[g_icon lockFocus];
	[[NSColor systemRedColor] setFill];
	NSRectFill(NSMakeRect(2, 2, 12, 12));
	[g_icon unlockFocus];

	g_viewA = [[NppDockProbeView alloc] initWithFrame:NSMakeRect(0, 0, 240, 180)];
	g_viewA.who = @"a";
	g_viewB = [[NppDockProbeView alloc] initWithFrame:NSMakeRect(0, 0, 240, 180)];
	g_viewB.who = @"b";
	g_viewB.vetoesClose = YES;

	g_recA.hClient = (__bridge void *)g_viewA;
	g_recA.pszName = kNameA;
	g_recA.dlgID = kDlgA;
	g_recA.uMask = DWS_ICONTAB | DWS_ADDINFO | df;
	g_recA.hIconTab = (__bridge void *)g_icon;
	g_recA.pszAddInfo = g_addInfoA;
	g_recA.pszModuleName = kModule;

	g_recB.hClient = (__bridge void *)g_viewB;
	g_recB.pszName = kNameB;
	g_recB.dlgID = kDlgB;
	g_recB.uMask = DWS_ADDINFO | df;
	g_recB.pszAddInfo = L"";
	g_recB.pszModuleName = kModule;

	// NPPM_DMMREGASDCKDLG — the record is the lParam, exactly as
	// NppBigSwitch.cpp:3240-3249 reads it.
	qaRowBool("reg-a-answers", send(NPPM_DMMREGASDCKDLG, 0,
		reinterpret_cast<LPARAM>(&g_recA)) != 0);
	rowView(g_viewA);

	qaRowBool("reg-b-answers", send(NPPM_DMMREGASDCKDLG, 0,
		reinterpret_cast<LPARAM>(&g_recB)) != 0);
	rowView(g_viewB);
	// The second panel arrives visible and the first one stops being so:
	// viewDockedWidget hides whichever tab was current before it selects the new
	// one (DockingCont.cpp:1499-1529), so the newest panel is the shown one and
	// the older one gets DMN_SWITCHOFF.
	qaRowBool("reg-a-switchoff", g_viewA.switchedOffCount > 0);

	// The handle. Every compare is the reference's _wcsicmp, and the answer is the
	// plugin's own pointer — the value it can send back to the four messages that
	// name a panel by its handle.
	qaRowBool("byname-a", sendGetHandle(kNameA, kModule) == (__bridge void *)g_viewA);
	qaRowBool("byname-b", sendGetHandle(kNameB, kModule) == (__bridge void *)g_viewB);
	// A NULL windowName asks for the module's first row (:3274-3278), which is A.
	qaRowBool("byname-module-first",
	          sendGetHandle(nullptr, kModule) == (__bridge void *)g_viewA);
	qaRowBool("byname-case",
	          sendGetHandle(L"phase 88 probe", L"nppdockprobeplugin.bundle")
	              == (__bridge void *)g_viewA);
	qaRowBool("byname-unknown-panel", sendGetHandle(L"No such panel", kModule) == nullptr);
	qaRowBool("byname-unknown-module",
	          sendGetHandle(kNameA, L"NppNoSuchPlugin.bundle") == nullptr);
	// :3259-3260 — the module name is required; without it the reference answers
	// NULL without looking at anything else.
	qaRowBool("byname-no-module", sendGetHandle(kNameA, nullptr) == nullptr);

	// The two messages that name the panel by the handle, and the plugin's own
	// reading of what they did to its view. Hiding the visible tab makes the
	// container select another one (DockingCont.cpp:1454-1462), so B is switched
	// in by a message that only named A.
	const NSInteger bInBefore = g_viewB.switchedInCount;
	void *hA = (__bridge void *)g_viewA;
	qaRowBool("hide-answers", send(NPPM_DMMHIDE, 0, reinterpret_cast<LPARAM>(hA)) != 0);
	qaRowBool("hide-hides", g_viewA.isHidden && g_viewA.window != nil);
	qaRowBool("hide-switches-in-b", g_viewB.switchedInCount > bInBefore);

	const NSInteger aInBefore = g_viewA.switchedInCount;
	qaRowBool("show-answers", send(NPPM_DMMSHOW, 0, reinterpret_cast<LPARAM>(hA)) != 0);
	qaRowBool("show-shows", !g_viewA.isHidden && g_viewA.window != nil);
	qaRowBool("show-switches-in-a", g_viewA.switchedInCount > aInBefore);

	// A handle nothing registered is the reference's no-op: the lookup loop finds
	// no container, the panel is untouched, and the message is still answered.
	// "Untouched" is read as the two views keeping the visibility they had, which
	// is the only thing a plugin can observe and the only thing the reference's
	// loop leaves alone.
	const BOOL aWasHidden = g_viewA.isHidden;
	const BOOL bWasHidden = g_viewB.isHidden;
	void *bogus = reinterpret_cast<void *>(static_cast<uintptr_t>(0x1234));
	qaRowBool("bogus-handle-answers",
	          send(NPPM_DMMSHOW, 0, reinterpret_cast<LPARAM>(bogus)) != 0);
	qaRowBool("bogus-handle-untouched",
	          g_viewA.isHidden == aWasHidden && g_viewB.isHidden == bWasHidden);

	// pszAddInfo is the plugin's text, and the host is expected to follow the
	// pointer again rather than use a copy it made at registration. The caption
	// this changes is what the host seam's at-a-caption row reports.
	std::wcscpy(g_addInfoA, L"second");
	qaRowBool("update-answers",
	          send(NPPM_DMMUPDATEDISPINFO, 0, reinterpret_cast<LPARAM>(hA)) != 0);

	// NPPM_DMMVIEWOTHERTAB — raise a panel by name. B was the selected tab when it
	// arrived, so raising A is the move that has to change something, and the two
	// views' hidden flags plus A's switch counter are the proof.
	const NSInteger aInRaised = g_viewA.switchedInCount;
	qaRowBool("othertab-answers", send(NPPM_DMMVIEWOTHERTAB, 0,
		reinterpret_cast<LPARAM>(const_cast<wchar_t *>(kNameA))) != 0);
	qaRowBool("othertab-raises-a", !g_viewA.isHidden && g_viewB.isHidden);
	qaRowBool("othertab-switches-in-a", g_viewA.switchedInCount > aInRaised);
	// A name nobody registered raises nothing (DockingCont.cpp:178-190 finds no
	// record, so showDockableDlg's loop has nothing to show).
	qaRowBool("othertab-unknown-changes-nothing", send(NPPM_DMMVIEWOTHERTAB, 0,
		reinterpret_cast<LPARAM>(const_cast<wchar_t *>(L"No such panel"))) != 0
		&& !g_viewA.isHidden && g_viewB.isHidden);
}

static void probeRow()
{
}

extern "C" {

BOOL isUnicode(void)
{
	return TRUE;
}

void setInfo(NppData notepadPlusData)
{
	g_npp = notepadPlusData;
}

const wchar_t *getName(void)
{
	return L"Phase 88 Dock Probe";
}

FuncItem *getFuncsArray(int *nbFuncItem)
{
	// One inert row. This probe's proof is the panel it docks at NPPN_READY; the
	// row exists because the loader's contract wants a non-zero count, and a
	// plugin that only docks a panel has nothing else to put in the menu.
	static FuncItem rows[1];
	rows[0]._pFunc = reinterpret_cast<PFUNCPLUGINCMD>(&probeRow);
	swprintf(rows[0]._itemName, menuItemSize, L"Dock Probe (inert)");
	*nbFuncItem = 1;
	return rows;
}

void beNotified(SCNotification *notifyCode)
{
	if (notifyCode == nullptr || notifyCode->nmhdr.code != NPPN_READY)
		return;

	// NPPN_READY is the gate the reference gives a plugin for "the host is
	// queryable now", and the docking manager exists by then: it is built with the
	// shell, before the plugin scan that leads to this notification.
	runProbe();
	std::fprintf(stderr, "p88-qa: dock probe reported\n");
}

void messageProc(WPARAM, LPARAM, LPARAM *)
{
}

}   // extern "C"
