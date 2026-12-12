// AppDelegate.h — owns the main application window.
//
// Windows reference: Notepad_plus_Window.cpp (Notepad_plus_Window::initProposeMainWndSize
// / runInit). The full main-window layout (menu bar, toolbar, tab bar, editor,
// status bar, docking) arrives in Phases 11-18; Phase 1 provides only the shell
// window so the project builds and launches.
#import <Cocoa/Cocoa.h>

// Whether THIS launch should run the port's self-test suite. The suite is a developer
// instrument and never a launch-time behaviour of the application, for two reasons that
// are each enough on their own:
//
//   * it takes ~8 s of every launch and steals frontmost from whatever the user was
//     doing; and
//   * its dialog checks activate the application ~30 times, and macOS answers each
//     activation with a NEW Dock tile. Measured on 2026-12-09 with the system log: one
//     process, one LaunchServices check-in, 25 `SETFRONT` in 450 ms, 20 `Inserting tile
//     … _handleLaunchNotification:` at Dock indexes 19…38, and one coalescing pass
//     (`Removing tiles identical to … _emptyDeleteList()`) — which left 18 blank tiles
//     in the user's Dock for a single running app. A launch therefore owns exactly ONE
//     Dock spot, and only a launch that asks for the suite can churn the Dock at all.
//
// So the suite runs when NPP_QA_SELFTEST=1 is set and NPP_QA_SKIP_SELFTEST is not. The
// call sites are additionally compiled out of every configuration but Debug, so a
// packaged build cannot run it whatever its environment says. See AGENTS.md hard
// constraint 8 and the Phase-73 entry in docs/PHASE_LOG.md.
BOOL NppSelfTestRequested(void);

// Whether this launch must stay out of the Dock entirely: either a harness asked for it
// (NPP_QA_NO_DOCK=1) or the launch runs the self-test suite, whose dialog checks make
// macOS hand the process a Dock tile. ONE predicate, honoured by the starting policy in
// main.mm and by every activation-policy change the tray roads make — see the comment on
// the definition, and the 23 → 41 measurement that forced it.
BOOL NppLaunchStaysOutOfDock(void);

@interface AppDelegate : NSObject <NSApplicationDelegate>

// The port's one main window — the counterpart of the Windows frame every
// dialog is owned by (see NppOwnedDialog.h). The delegate owns and creates
// it; this is the read-only view other code reads it through.
@property (nonatomic, strong, readonly, nullable) NSWindow *mainWindow;

@end
