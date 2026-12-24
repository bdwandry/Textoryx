// main.mm — the process entry point: the winmain.cpp port (Phase 68).
//
// Windows reference: PowerEditor/src/winmain.cpp, wWinMain (:663-1050). macOS
// equivalent: this function, then NSApplication's run loop with AppDelegate as the
// delegate (programmatic, no nib).
//
// What the two halves of wWinMain are, and where the port puts each:
//
//   winmain.cpp                            this file / the port
//   -------------------------------------  -------------------------------------
//   :665  g_nppStartTimePoint              nppMarkProcessStart() (NppCmdLine.h)
//   :667-722  the "Notepad++ UAC OPS"      Tier-4 — see below
//             helper modes
//   :723-727  CreateMutex("nppInstance")   NppInstanceLock (flock, same name)
//   :729-835  parseCommandLine + the       nppParseCmdLine (NppCmdLine.h)
//             flag list + setCmdLineString
//             /setCmdSettingsDir/setTitleBarAdd/setStartWithLocFileName
//   :837      nppParameters.load()         here, AFTER the two above (load() reads
//                                          _cmdSettingsDir, and nativeLang.xml is
//                                          redirected by _startWithLocFileName)
//   :839      NppDarkMode::initDarkMode()  AppDelegate (Phase 55 — it needs the
//                                          port's own GUI state, and the Cocoa
//                                          appearance is read there)
//   :846-869  the multi-instance overrides here
//   :871-887  quotFileNames                nppQuotedFileNames
//   :889-890  SetCurrentDirectory(nppPath) chdir (Tier-2)
//   :892-972  the handoff + return 0       nppSendToFirstInstance + destroyInstance
//   :974+     Notepad_plus_Window init     NSApplication + AppDelegate, whose boot
//                                          consumes nppBootCmdLineParams() in
//                                          Notepad_plus_Window::init's order
//
// The UAC helper modes (winmain.cpp:667-722: a first argument starting with
// "NPPUACOP_" makes the process save/move/create-one file as the elevated helper
// for an unelevated instance, after checking its own parent) are Tier-4: the port
// has no elevation split — a macOS app either runs as the user or is not run at
// all, and the save-failed "launch Notepad++ in Administrator mode" flow is the
// documented Tier-4 seam in NppCommandDispatcher.mm (save-failed). A stray
// "NPPUACOP_*" argument is therefore just an argument here, and lands in the file
// list like any other name, exactly as it would on a Windows build whose UAC
// branch was not entered.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import <Cocoa/Cocoa.h>
#import "AppDelegate.h"

#include <unistd.h>   // chdir (winmain.cpp:889-890)

#include <string>
#include <vector>

#include "NppCore.h"
#include "NppSelfTest.h"
#include "NppBufferSelfTest.h"
#include "NppAppDefaults.h"  // nppAppDefaults() — _userPath/_nppPath (Phase 21/35)
#include "NppCmdLine.h"
#include "NppInstanceHandoff.h"
#include "NppProductName.h"          // NppSettingsFolderName — the settings dir's leaf
#import "NppSettingsMigration.h"     // the carry-over from the port's former name
#include "Parameters.h"
#include "NppCommon.h"
#include "NppUpdater.h"    // Phase 71 — the auto-update roads (winmain.cpp:977-994/1061-1070)
#import "NppCrashRecovery.h" // Phase 71 — the exception tail (winmain.cpp:998-999)

namespace
{

// winmain.cpp:892-972's sender half, in the port's words. The reference's sender
// registers a message-only window (NppIpcSenderWnd) so the receiver has a handle
// to challenge with WM_COPYDATA back; the port's client connection is the
// equivalent — the kernel tells the receiver which process is on the other end of
// the socket, and the same digest challenge runs over the same three payloads.
//
// The messages are the reference's three, in its order (winmain.cpp:957-959):
// the DTO, the raw command line, the quoted file list. The reference sends them
// only when there is something to do (params.size() > 0 || a -pluginMessage=), and
// the restore-and-foreground it performs before that (its own IsZoomed/IsIconic/
// SetForegroundWindow calls, plus NPPM_INTERNAL_RESTOREFROMMINIMIZED for the tray)
// cannot cross a process boundary here, so it travels as the port's own
// COPYDATA_RESTORE frame — always sent, because the reference performs it
// unconditionally once the first instance's window has been found.
std::vector<NppHandoffMessage> nppHandoffMessages(const CmdLineParams& cmdLineParams,
                                                  const std::wstring& quotFileNames,
                                                  size_t nbFiles)
{
	std::vector<NppHandoffMessage> messages;
	messages.push_back(NppHandoffMessage::fromU32(COPYDATA_RESTORE, 0));

	if (nbFiles > 0 || !cmdLineParams._pluginMessage.empty())
	{
		const CmdLineParamsDTO dto = CmdLineParamsDTO::FromCmdLineParams(cmdLineParams);
		messages.push_back(NppHandoffMessage::fromPod(COPYDATA_PARAMS, dto));
		// winmain.cpp:941-944 sends cmdLineString — the full line stored at :729,
		// which nppParseCmdLine stored in NppParameters for exactly this moment.
		messages.push_back(NppHandoffMessage::fromWideString(COPYDATA_FULL_CMDLINE,
		                                                     NppParameters::getInstance().getCmdLineString()));
		messages.push_back(NppHandoffMessage::fromWideString(COPYDATA_FILENAMESW, quotFileNames));
	}
	return messages;
}

// Parameters.cpp:1404-1424's box (the invalid -settingsDir= path), which the
// reference shows with NppDarkMode::darkMessageBoxW because the localized speaker
// does not exist yet at that point. The port's seam is
// NppParameters::setPlainMessageBoxHandler; this is the host implementation,
// installed before load() runs. Tier-2: NSAlert with a non-wrapping text field,
// which is what a win32 MessageBox with an MB_OK icon-less box looks like; the
// dark-mode styling the reference adds is Phase 55's and is not applied to a box
// that exists before the app's appearance is resolved.
// A wstring -> NSString for the box that exists before any app-layer helper is
// reachable (the app layer has its own NppNSStringFromW, in a different
// translation unit).
NSString *NppNSStringFromW(const std::wstring& w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

void nppShowPlainMessageBox(const std::wstring& text, const std::wstring& title)
{
	@autoreleasepool
	{
		NSTextField* field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 460, 120)];
		[field setEditable:NO];
		[field setBordered:NO];
		[field setBezeled:NO];
		[field setDrawsBackground:NO];
		[field setSelectable:YES];
		[[field cell] setWraps:YES];   // NSTextField's wrapping lives on its cell
		[field setAlignment:NSTextAlignmentLeft];
		[field setStringValue:NppNSStringFromW(text)];
		field.font = [NSFont systemFontOfSize:NSFont.systemFontSize];

		NSAlert* alert = [[NSAlert alloc] init];
		[alert setMessageText:NppNSStringFromW(title)];
		[alert setInformativeText:@""];
		[alert addButtonWithTitle:@"OK"];   // MB_OK
		[alert setAccessoryView:field];
		[alert runModal];
	}
}

} // namespace

int main(int argc, const char *argv[])
{
	// Unbuffered stderr: the QA harness redirects the log to a file and reads
	// it while the app is idle; block buffering would strand the newest lines.
	setvbuf(stderr, NULL, _IONBF, 0);

	// winmain.cpp:665 — the very first statement of the entry point records the
	// start point every -loadingTime line is measured from.
	nppMarkProcessStart();

	@autoreleasepool
	{
		// ---- 0. the port's own launch checks (no Windows counterpart) ---------
		// Prove the ported C++ core is linked into the app binary.
		NSLog(@"%@ — NppCore linked, C++ ABI OK", @(NppCore::versionString().c_str()));

		// Phase 4: run the ported base-utilities self-test (Utf8, Utf8_16,
		// POSIX_IO_File, keys/menuCmdID data model). Windows has no such test; it
		// guards the port — but only a launch that asks for it, because the suite is
		// a developer instrument and not something the application does to its own
		// launches (AppDelegate.h: NppSelfTestRequested, and the Dock cost its
		// activations have). Compiled out of every configuration but Debug, so a
		// packaged build does not carry the road at all.
		//
		// These two suites stay the FIRST thing the port does, ahead of the
		// winmain.cpp half below, and Phase 68 is the reason that is now written
		// down rather than merely true: NppBufferSelfTest asserts the pre-load
		// state ("the language table is not loaded yet at this point"), and
		// NppSelfTest's shipped-english.xml checks open a bundle-relative path that
		// only resolves while the working directory is still the one the process was
		// started in — winmain.cpp:889-890's SetCurrentDirectory (step 6) replaces
		// it with the module directory, exactly as on Windows. Both expectations are
		// the suites' own, and both are legitimate: the reference's launch checks
		// would likewise see the pre-configured process.
#if DEBUG
		if (NppSelfTestRequested())
		{
			const NppCore::SelfTestResult st = NppCore::selfTest();
			if (st.allPassed())
				NSLog(@"NppCore self-test: ALL %d checks passed ✅", st.passed);
			else
				NSLog(@"NppCore self-test: %d passed, %d FAILED\n%s", st.passed, st.failed, st.report.c_str());

			// Phase 8: Buffer data model / FileManager / file-status port test.
			const NppCore::SelfTestResult bt = NppCore::bufferSelfTest();
			if (bt.allPassed())
				NSLog(@"NppBuffer self-test: ALL %d checks passed ✅", bt.passed);
			else
				NSLog(@"NppBuffer self-test: %d passed, %d FAILED\n%s", bt.passed, bt.failed, bt.report.c_str());
		}
#endif

		// NSApplication from here on. The reference needs no such thing this early
		// (its boxes are plain win32 dialogs), but the port's -settingsDir= box is
		// an NSAlert, and creating the application object is idempotent — the run
		// loop below uses the same instance.
		NSApplication *app = [NSApplication sharedApplication];
		// NPP_QA_NO_DOCK=1 — a QA-only seam (Tier-4), and the reason is the user's
		// Dock, not the app. Every launched instance that is a Regular app gets a
		// Dock tile, and a tile for an instance that dies by signal (or whose exit
		// the Dock misses) stays there until the Dock itself is restarted: a day of
		// harness runs put 17 of them in the user's Dock, and no teardown — not
		// even the app's own clean exit — takes one away again. The one activation
		// policy that never has a tile is Accessory (what a menu-bar-resident app
		// runs as, and the port's own SW_HIDE twin, see -hideMainWindowToTray), so
		// a QA instance runs as that: windows, key handling and popups all still
		// work, the process simply never appears in the Dock. Nothing the user
		// launches sets this variable; the tray road still flips the policy
		// itself, so a QA instance that exercises minimize-to-tray would get a
		// tile back on the way out — qa/phase72 is the model, and qa/phase70 is
		// the harness that must not set it.
		//
		// A launch that asks for the self-test suite gets the seam whether it set the
		// variable or not, and the decision belongs HERE rather than next to the suite
		// itself: the suite activates the application ~30 times, and every activation is
		// a front-application change the Dock answers with a NEW tile — measured
		// 2026-12-09, 25 activations in 450 ms cost the user's Dock 18 blank tiles for
		// one process. Switching to Accessory after the tile exists is what produced
		// those numbers, and so is switching BACK: the activations made while Accessory
		// are not harmless, merely unmaterialized, and becoming Regular again handed
		// every one of them a tile at once (23 → 41). So a suite launch is Accessory from
		// this line to its exit and never has a tile at all.
		//
		// That is the whole invariant, in two halves: a launch that runs the suite has no
		// Dock tile, and a launch that owns a Dock tile never runs the suite — which is
		// every launch a user makes, Regular from here to its exit, exactly one spot.
		// qa/phase73/run.sh measures both halves on every sweep.
		const BOOL qaNoDock = NppLaunchStaysOutOfDock();
		[app setActivationPolicy:qaNoDock ? NSApplicationActivationPolicyAccessory
		                                 : NSApplicationActivationPolicyRegular];

		// ---- 1. the instance mutex (winmain.cpp:723-727) ----------------------
		// Before the command line is even read, so the answer cannot depend on a
		// flag: the reference's mutex is a named kernel object, and the port's is a
		// flock on <instanceDir>/nppInstance.lock (NppInstanceHandoff.h). The lock
		// is held for the lifetime of the process, like the mutex handle.
		//
		// The question is asked the reference's way: winmain.cpp:724-727 clears the
		// error, creates the mutex, and calls this process the second one when — and
		// only when — GetLastError() says ERROR_ALREADY_EXISTS. A mutex it could not
		// create for any OTHER reason leaves TheFirstOne true, and so does a lock file
		// whose folder is missing or unreadable: "someone else is here" and "I could
		// not ask" are different answers, and treating the second as the first would
		// make a launch hand its files to nobody and exit without a window.
		const std::wstring instanceDir = nppInstanceDir();
		std::string instanceError;
		NppInstanceLock instanceLock;
		const bool lockTaken = instanceLock.acquire(instanceDir, &instanceError);
		const bool TheFirstOne = lockTaken || instanceError != "already running";
		if (!lockTaken && TheFirstOne)
		{
			// The reference has nothing to say here (its mutex always comes into
			// existence). The port says it, because "I am the first instance and I
			// still cannot receive" is a state only this side of the port can be in.
			NSLog(@"NppInstance: cannot take the instance lock (%s) — running as the first instance, without a receiver",
			      instanceError.c_str());
		}

		// ---- 2. the command line (winmain.cpp:729-835) ------------------------
		NppParameters& nppParameters = NppParameters::getInstance();
		ParamVector params = nppCmdLineTokens(argc, argv);
		bool isMultiInst = false;
		CmdLineParams cmdLineParams = nppParseCmdLine(params, nppParameters, isMultiInst);

		// ---- 3. the module + user directories, then load() (winmain.cpp:837) --
		// The port's <userPath> derivation lives here rather than in the delegate
		// because load() is the code that consumes it — and, since Phase 68, because
		// -settingsDir= has to be honoured BEFORE the config.xml read
		// (Parameters.cpp:1404-1424, the first priority of the user-dir ladder) and
		// -L before nativeLang.xml is read (winmain.cpp:825-829). Both flags are
		// stored in NppParameters by nppParseCmdLine above.
		//
		// Tier-2 user dir: ~/Library/Application Support/Textoryx (the leaf is
		// NppSettingsFolderName; the folder the port's former name left behind is
		// copied forward just below, before anything reads the new one).
		// (docs/PLATFORM_MAPPING.md). The config.model.xml CopyFile is Tier-4
		// dropped (installer template). Phase 35: _nppPath (Windows getNppPath = the
		// exe folder, where the installer ships langs.model.xml) maps to the bundle's
		// Resources dir.
		{
			NSString *appSupport = NSSearchPathForDirectoriesInDomains(
				NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
			nppAppDefaults()._userPath =
				string2wstring(std::string([appSupport UTF8String])) + L"/" + NppSettingsFolderName;

			// The one-time carry-over from the name this product carried before it
			// was Textoryx: ~/Library/Application Support/Notepad++ becomes
			// .../Textoryx, so config.xml, session.xml, the themes, the plugins and
			// the bookmarks all come forward. It has to happen here — before load()
			// reads config.xml, and before the session restore reads session.xml.
			nppMigrateLegacySettingsDir(
				!nppParameters.getCmdSettingsDir().empty());
			nppAppDefaults()._nppPath =
				string2wstring(std::string([[NSBundle mainBundle] resourcePath].UTF8String ?: ""));
			// Phase 65 — the version the reference reads out of notepad++.exe's
			// file-version resource (Common.cpp:1990-2014) is this string for the
			// port: the same value NPPM_GETNPPVERSION answers, and the number the
			// plugin index's compatibility arithmetic runs on
			// (pluginsAdmin.cpp:895-899, PluginsManager.cpp:345-348). Tier-3.
			nppAppDefaults()._nppVersionString = nppReportedVersionString();

			// The box load() may need (an invalid -settingsDir= path). A headless
			// run keeps the handler too: NSApp exists, so the box is real; the QA
			// harness passes a valid directory, so it never sees it.
			nppParameters.setPlainMessageBoxHandler(&nppShowPlainMessageBox);

			nppParameters.load();
		}

		// ---- 4. the multi-instance overrides (winmain.cpp:846-869) ------------
		// The two "do the work and quit" flags were already handled inside
		// nppParseCmdLine (they force a private instance and no session, so they
		// never disturb a running instance and never save the run into the user's
		// session). What is left is the two the reference applies after load(),
		// because they read config.xml.
		const NppGUI & nppGUI = nppParameters.getNppGUI();

		// winmain.cpp:854-858 — asNotepad.xml: every launch is its own editor, with
		// no tab bar and no session.
		if (nppParameters.asNotepadStyle())
		{
			isMultiInst = true;
			// A Notepad replacement opens one file per process and never shares a
			// session (winmain.cpp:855-858).
			cmdLineParams._isNoTab = true;
			cmdLineParams._isNoSession = true;
		}

		// winmain.cpp:860-869 — the Preferences ▸ Multi-Instance "multiInst" choice:
		// every launch becomes its own instance, and "Only the first launch
		// remembers the session" makes every later one forget the session so their
		// exits cannot overwrite the shared session.xml.
		if (nppGUI._multiInstSetting == multiInst)
		{
			isMultiInst = true;
			// "Only the first launch remembers the session" (winmain.cpp:866-868)
			if (!TheFirstOne)
				const_cast<CmdLineParams&>(cmdLineParams)._isNoSession = true;
		}

		// ---- 5. the file list (winmain.cpp:871-887) ---------------------------
		// Everything a flag wanted has been erased from `params` by now, so what is
		// left is exactly the files the reference would open. Take macOS's own pair out
		// of that list first: the Xcode GUI injects `-NSDocumentRevisionsDebugMode YES`
		// into every launch of a bundle that declares document types, and left in, its
		// two tokens become two documents whose directories exist — which is how the
		// port came to ask its own developer, before its window was even on screen,
		// whether to create "/-NSDocumentRevisionsDebugMode" and "/YES"
		// (Notepad_plus::doOpen, NppIO.cpp:363-380). Measured 2026-12-11; the rule and
		// its limits are argued in NppCmdLine.h.
		nppStripAppKitArgumentDomainPairs(params);
		std::wstring quotFileNames = nppQuotedFileNames(params);

		// ---- 6. the module directory as the working directory -----------------
		// winmain.cpp:889-890 — "force working directory to path of module,
		// preventing lock": a process started from a folder keeps a handle on it,
		// which would stop the user from removing or renaming it. Tier-2: chdir.
		// The port's own "startup directory" is a separate value
		// (NppParameters::_currentDirectory, Parameters.cpp:1170-1172), which the
		// open/save dialogs use and which this does not touch — the reference keeps
		// the same distinction (_currentDirectory is read in the ctor, before this
		// call).
		{
			const std::string nppDir = wstring2string(nppAppDefaults()._nppPath);
			if (!nppDir.empty())
				::chdir(nppDir.c_str());
		}

		// ---- 7. hand the files to the first instance (winmain.cpp:892-972) ----
		if ((!isMultiInst) && (!TheFirstOne))
		{
			std::string reason;
			const bool handedOff = nppSendToFirstInstance(
				instanceDir, nppHandoffMessages(cmdLineParams, quotFileNames, params.size()), &reason);

			if (handedOff)
			{
				// The port's own trace (the reference has nothing to say here — it
				// simply returns): "the second instance is gone, and the files went
				// with it" is the one thing a harness cannot infer from a process that
				// exited 0, since the same exit code also means "crashed quietly".
				NSLog(@"NppInstance: handed %zu file(s) to the first instance and exiting without a window (winmain.cpp:903-940)",
				      params.size());

				// "First of all, destroy static object NppParameters"
				// (winmain.cpp:903) — the second instance must not write config.xml,
				// session.xml or the recent-file list on its way out: the first
				// instance owns that state, and it is still running. destroyInstance()
				// drops every XML document pointer, which is what makes each save*()
				// a no-op (every one of them is guarded by `if (_doc)`).
				nppParameters.destroyInstance();
				return 0;
			}

			// No first instance to talk to, although the lock says one exists: the
			// reference's FindWindow loop gives up after 5 × 100 ms and falls through
			// to creating its own window, and so does the port. The lock stays with
			// the process that holds it (the reference's second CreateMutex call does
			// not take ownership either), and this instance simply cannot receive a
			// handoff later — its socket bind will fail on the live path.
			NSLog(@"NppInstance: handoff failed (%s), continuing as a separate window",
			      reason.c_str());
		}

		// ---- 8. the boot handoff to the window (winmain.cpp:985) --------------
		// The reference hands cmdLine + cmdLineParams to Notepad_plus_Window::init;
		// the port stores them for -applicationDidFinishLaunching:, which consumes
		// them in that function's order (see NppCmdLine.h).
		nppSetBootCmdLine(cmdLineParams, quotFileNames);

		// ---- 8b. the updater road (winmain.cpp:977-994 + 840-849) -------------
		// Phase 71. The reference computes the two helper paths, stores the
		// existence answer into NppGUI::_doesExistUpdater (the Help menu, the
		// Backup page's Auto-updater row and the Debug Info line all read it),
		// checks the helper's signature, and — for the "on startup" mode — hands
		// the whole update to the helper before the first window paints. The
		// helper runs on its own; Notepad++ never waits for it and never learns
		// what happened (Processus.cpp:22-25 is one ShellExecute whose result is
		// dropped).
		//
		// Tier-4 in this road: the reference's `isGtXP` (winmain.cpp:985-986)
		// guards an SSL limitation of XP's security layer — this platform never
		// had it, so that factor is always true and is simply absent, and the
		// signature check's pinned Authenticode identity (see NppUpdater.h).
		const nppupdater::Paths updaterPaths =
			nppupdater::pathsFrom(nppAppDefaults()._nppPath);
		NppGUI& nppGui = nppParameters.getNppGUI();
		const bool isUpExist = nppGui._doesExistUpdater = updaterPaths.exists;
		const bool isSignatureOK = nppupdater::checkModule(updaterPaths.fullPath);

		bool doUpdateNpp = nppGui._autoUpdateOpt._doAutoUpdate != NppGUI::autoupdate_disabled;
		bool updateAtExit = nppGui._autoUpdateOpt._doAutoUpdate == NppGUI::autoupdate_on_exit;

		// winmain.cpp:844-849 — the two "do the work and quit" modes stay
		// silent: -export=functionList and -quickPrint must not launch the
		// updater (the reference's isMultiInst/_isNoSession half of that block
		// already lives in nppParseCmdLine, see section 4's comment).
		if (nppParameters.doFunctionListExport() || nppParameters.doPrintAndExit())
			doUpdateNpp = false;

		if (TheFirstOne && isUpExist && isSignatureOK && doUpdateNpp && !updateAtExit &&
			!nppParameters.isNppAutoUpdateDisabled())
		{
			// Phase 103: the spawn waits for the theme's appearance to be applied
			// (AppDelegate, after -bootstrapThemeSwitcher) so the helper is handed
			// the app's CURRENT appearance and its dialog matches the app's palette
			// instead of the system's. The boot only records that a check is due.
			nppupdater::setStartupUpdaterDue(true);
		}

		// The exit road's boot facts (winmain.cpp:1061-1070 reads the same
		// values after its message loop). The road itself is NOT here:
		// AppKit ends the process inside the terminate: reply — the code
		// after [app run] never runs (measured, qa/phase71 exitlaunch) — so
		// AppDelegate's applicationWillTerminate:, the last application code
		// before that exit(), runs nppupdater::exitRoad(). See ExitFacts in
		// NppUpdater.h for the Tier map.
		nppupdater::setExitFacts({updaterPaths, TheFirstOne, isSignatureOK});

		// ---- 9. the application (winmain.cpp:974+) ----------------------------
		AppDelegate *delegate = [[AppDelegate alloc] init];
		[app setDelegate:delegate];

		// winmain.cpp:998-999 — Win32Exception::installHandler() + MiniDumper,
		// installed right before the message loop the reference wraps in its
		// five catch clauses. The port's run loop is the same loop; the two
		// crash handlers (uncaught Objective-C exception + std::terminate) are
		// its catch family (see NppCrashRecovery.h for the Tier map).
		nppcrash::install();

		[app run];

		// winmain.cpp:1061-1070's counterpart is NOT this tail: AppKit ends
		// the process inside the terminate: reply, so this line is the end
		// of the executable's own code. The exit-time updater road — the
		// reference's post-message-loop block — runs at the end of
		// applicationWillTerminate: (nppupdater::exitRoad, the facts
		// recorded in section 8b; the Tier map in NppUpdater.h).
	}
	return 0;
}
