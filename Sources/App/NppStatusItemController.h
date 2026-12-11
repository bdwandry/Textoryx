// NppStatusItemController.h — the trayIconControler port (Phase 70).
//
// Windows source: PowerEditor/src/WinControls/TrayIcon/trayIconControler.{h,cpp}
// (100 lines in total), plus the icon loader Notepad_plus_Window.h:67-69.
//
// What the Windows class is: a NOTIFYICONDATA and three operations on it. The ctor
// fills the struct (NIF_ICON | NIF_MESSAGE | NIF_TIP, the callback message, the tip),
// doTrayIcon(ADD|REMOVE) calls Shell_NotifyIcon and flips _isIconShown, reAddTrayIcon
// deletes-then-adds after the shell lost the icon, and isInTray() answers the flag.
// That is the whole class — the behaviour lives in the message handlers that read the
// callback (NppBigSwitch.cpp:3170-3217) and in the tray menu's command handlers
// (NppCommands.cpp:4223-4282). This port keeps the same split: the controller is dumb,
// and the dispatcher (the Notepad_plus counterpart) owns what a click does.
//
// The macOS mechanism (docs/PLATFORM_MAPPING.md, "Tray icon"): NSStatusItem on
// NSStatusBar. The mapping of each member:
//
//   NOTIFYICONDATA.hWnd + uCallbackMessage  ->  the click handler block below. Windows
//       posts a message to the main window with the mouse button in lParam. AppKit gives
//       a status item one action, and only the left click produces it; the right and
//       middle clicks come from a local event monitor scoped to the item's own window.
//       Three Windows mouse messages in, three NppTrayClick values out, the same three
//       cases the reference handles.
//   NOTIFYICONDATA.uID (IDI_M30ICON)        ->  nothing. It only exists because Win32
//       needs to identify which of a window's icons a callback refers to.
//   NOTIFYICONDATA.hIcon (SM_CXSMICON)      ->  the application icon at the status
//       bar's own height. The reference loads IDI_M30ICON — the app icon, not a
//       separate asset — at the small-icon system metrics (Notepad_plus_Window.h:67-69).
//   NOTIFYICONDATA.szTip                    ->  button.toolTip, left unset: all three
//       construction sites in the reference pass L"" (Notepad_plus_Window.cpp:207,
//       NppBigSwitch.cpp:3132, Notepad_plus.cpp:523) and nothing ever sets a tip, so
//       the reference shows no tooltip and the port must not invent one.
//   Shell_NotifyIcon(NIM_ADD|NIM_DELETE)    ->  statusItemWithLength: / removeStatusItem:
//   WM_TASKBARCREATED (explorer.exe restart) ->  reAddTrayIcon, below.
//
// Tier-1 drops, both because the failure they guard against has no macOS form: the
// notify-icon id (above), and NIM_SETVERSION/NOTIFYICON_VERSION, which the reference
// never uses either (no NIM_SETVERSION, and no NIF_INFO balloon anywhere in it).

#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

// trayIconControler.h:22-27 — ADD/REMOVE are NIM_ADD/NIM_DELETE, and the two error
// codes doTrayIcon can answer. The values are the reference's, so a log line or a
// suite check can say "2 == OPERATION_INCOHERENT" and mean the same thing on both
// platforms.
enum NppTrayIconOperation : NSInteger {
	NppTrayIconAdd = 0,      // NIM_ADD
	NppTrayIconRemove = 2,   // NIM_DELETE
};
enum NppTrayIconResult : NSInteger {
	NppTrayIconOk = 0,
	NppTrayIconIncorrectOperation = 1,   // INCORRECT_OPERATION
	NppTrayIconOperationIncoherent = 2,  // OPERATION_INCOHERENT
};

// WM_SYSCOMMAND's wParam values the tray branch tests — winuser.h's SC_CLOSE and
// SC_MINIMIZE, the only two NppBigSwitch.cpp:3124-3125 compares against. The port has
// no winuser.h, and keeping the Windows values means the ported condition reads like
// the reference's instead of reinventing it.
enum NppSysCommand : NSInteger {
	NppScMinimize = 0xF020,  // SC_MINIMIZE
	NppScClose = 0xF060,     // SC_CLOSE
};

// The callback's wParam == NPPM_INTERNAL_MINIMIZED_TRAY + lParam == the mouse message
// (NppBigSwitch.cpp:3170-3217). The reference handles three of them: WM_LBUTTONUP
// restores, WM_MBUTTONUP is "New and Paste", WM_RBUTTONUP pops the menu. Its
// WM_LBUTTONDBLCLK case is commented out (:3181), and a double-click reaches Windows
// as two WM_LBUTTONUP, so nothing is lost by not having a fourth case here either.
enum NppTrayClick : NSInteger {
	NppTrayClickLeftUp = 514,    // WM_LBUTTONUP
	NppTrayClickMiddleUp = 519,  // WM_MBUTTONUP
	NppTrayClickRightUp = 517,   // WM_RBUTTONUP
};

@interface NppStatusItemController : NSObject

// The reference's ctor arguments, minus the two that exist only because Win32 needs
// them (the window to post to, and the icon id). This is the callback: the reference's
// NPPM_INTERNAL_MINIMIZED_TRAY handler, here a block on the main thread.
@property (nonatomic, copy, nullable) void (^clickHandler)(NppTrayClick click);

// isInTray() (trayIconControler.h:34) — the _isIconShown flag, not "is the app hidden".
// They are set and cleared together by the callers, but the flag is what the reference
// reads (NppBigSwitch.cpp:3105, :3182), so this is the flag.
@property (nonatomic, readonly) BOOL isInTray;

// The tray menu (IDR_SYSTRAYPOPUP_MENU, Notepad_plus.rc:1374-1387 + the <Menu>
// <TrayIcon> rows of nativeLang). Built once and owned here; its rows are filled by
// the dispatcher, which is where every other port menu is built. The reference's
// LoadMenu happens on the right click (NppBigSwitch.cpp:3205) and DestroyMenu
// immediately after the popup closes; AppKit's NSMenu is not disposable that way, so
// the port keeps the one instance and re-applies the localization on each showing.
@property (nonatomic, readonly) NSMenu *trayMenu;

// doTrayIcon(op) (trayIconControler.cpp:33-45) — verbatim, including the two refusals:
// an op that is neither ADD nor REMOVE is IncorrectOperation, and ADD while shown or
// REMOVE while hidden is OperationIncoherent. Both are real guards: the reference's
// `_isIconShown = !_isIconShown` would otherwise flip on a no-op Shell_NotifyIcon call.
- (NppTrayIconResult)doTrayIcon:(NppTrayIconOperation)op;

// reAddTrayIcon() (trayIconControler.cpp:47-60) — the WM_TASKBARCREATED half
// (NppBigSwitch.cpp:4585-4593: explorer.exe came back, so the icon the shell was
// holding is gone; delete to be sure it is not duplicated, then add).
//
// Tier-2: macOS has no message that says "the menu bar came back". The failure is real
// in other forms though — the user can ⌘-drag a menu-bar item away, and a WindowServer
// restart drops status items — so the operation is ported, and
// -statusItemDroppedByTheSystem is the question that would trigger it.
//
// Answers -1 when there is no icon to re-add (the reference's own `return -1`), else
// the ADD's result.
- (NSInteger)reAddTrayIcon;

// Whether the held item has lost its window (the condition WM_TASKBARCREATED reports on
// Windows). False when there is no item at all: that is "not shown", not "dropped".
@property (nonatomic, readonly) BOOL statusItemDroppedByTheSystem;

// The reference's WM_RBUTTONUP handler builds the menu it is about to show, right there:
// LoadMenu(IDR_SYSTRAYPOPUP_MENU) + GetSubMenu + changeLangTrayIconContexMenu, then
// TrackPopupMenu, then DestroyMenu (NppBigSwitch.cpp:3205-3213). This is that seam. The
// dispatcher installs it — trayIconControler knows nothing about commands, and the port
// builds every menu in the dispatcher — and -showTrayMenu runs it before putting the menu
// up, so the rows and their language are the ones of THIS showing, not of the last one.
// Without it the menu is the empty NSMenu the controller owns, and a right click shows
// nothing at all (measured: the popup's tracking ended immediately, because there was
// nothing in it to track).
@property (nonatomic, copy, nullable) void (^menuBuilder)(void);

// The right-click branch of the reference's tray callback: TrackPopupMenu at the cursor
// after SetForegroundWindow. Public because the harness drives a real right click through
// the window server AND through this call — the first is the feature, the second is how
// the menu gets shot at a moment of the harness's choosing (qa/phase70/tray_clicker.m).
- (void)showTrayMenu;

// The image the reference loads (loadTrayIcon: IDI_M30ICON at SM_CXSMICON). Exposed for
// the suite: the size is the status bar's own height, and the image is the app icon.
+ (NSImage *)trayIconImage;

@end

NS_ASSUME_NONNULL_END
