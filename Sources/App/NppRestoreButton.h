// NppRestoreButton.h — Phase 104. The port of the reference's restore
// button: ButtonDlg (lesDlgs.h:33-59, lesDlgs.cpp:24-97) and its dialog
// resource IDD_BUTTON_DLG (Notepad_plus.rc:1493-1498 — a 12×10-dialog-unit
// WS_POPUP holding one PUSHBUTTON labelled "+", IDC_RESTORE_BUTTON).
//
// The button is how the user leaves Post-It / Distraction Free without a
// menu trip: it floats at the frame's top-right corner while either mode is
// on, and pressing it dispatches the command that leaves the mode the status
// bitmask names (lesDlgs.cpp:58-84 — Distraction Free first, then Post-It
// out of a Post-It+FullScreen pair, then FullScreen, then Post-It).
//
// Two transcriptions, each with its reason:
//
//   • The reference's button is an owned window (StaticDialog::init takes
//     the main HWND as parent, lesDlgs is created with CreateDialogParam's
//     parent), so Windows keeps it above its owner whatever the owner's
//     z-order. The port's counterpart is an owned NSWindow
//     (addChildWindow:ordered: — the mechanism Phase 89's NppOwnedDialog
//     already uses for the same guarantee), so the button rides the frame
//     the way an owned window rides on Windows. One side effect the
//     reference does not have: a macOS child window follows the frame when
//     the frame moves, where the reference's owned window stays where it
//     was put. Neither program lets the user drag a borderless frame, so
//     the difference is unreachable in practice; the port keeps the
//     native behaviour rather than re-implementing the stuck-button one.
//
//   • The dialog is 12×10 dialog units at 8 pt MS Shell Dlg — roughly
//     18×13 px on Windows at 96 dpi. The port's button is 18×13 pt, the
//     same size in the two programs' own unit systems; the "+" keeps the
//     resource's glyph (AGENTS.md: never invent a glyph).
//
// The borderless window answers canBecomeKeyWindow with YES for the reason
// NppDockFloatWindow answers it (NppDockingContainerView.mm:140-141): a
// borderless NSWindow is not key by default, and a button whose window
// cannot become key eats the click that activates it.

#ifndef NppRestoreButton_h
#define NppRestoreButton_h

#import <AppKit/AppKit.h>

// The owned window the button lives in. Borderless, shadowless (the
// reference's WS_POPUP dialog without WS_THICKFRAME has no frame shadow),
// and key-capable.
@interface NppRestoreButtonWindow : NSWindow
@end

@interface NppRestoreButton : NSObject
{
	NppRestoreButtonWindow *_window;
	int _buttonStatus;	// lesDlgs.h:58 — buttonStatus_nada until set
}

// lesDlgs.cpp:58-84 — what the button does when it is pressed: the
// dispatcher picks the command from the status bits and sends it. Set once
// at creation; the reference's ::SendMessage(_hParent, WM_COMMAND, cmd, 0).
@property (nonatomic, copy, nullable) void (^onClick)(int cmdID);

// lesDlgs.h:40-45 — the status accessors, verbatim.
- (int)getButtonStatus;
- (void)setButtonStatus:(int)buttonStatus;

// lesDlgs.cpp:95-97 — doDialog: create the window on first call, then show
// it. The reference's isRTL argument has no counterpart (the port's button
// is a fixed-corner glyph, not a laid-out dialog).
- (void)doDialog;

// lesDlgs.h:47-54 — display(toShow), verbatim including the quirk: asked
// NOT to show, the button shows itself whenever the status still names a
// mode (that is how FullScreen+Post-It keeps the button up when Post-It
// leaves first — fullScreenToggle's :6241-6242 and postItToggle's
// :6372-6373 rely on it).
- (void)display:(BOOL)toShow;

// The window the caller positions (the reference's MoveWindow calls beside
// every doDialog). NSRect in screen coordinates, same space as the main
// window's frame.
- (nullable NSWindow *)window;

@end

#endif /* NppRestoreButton_h */
