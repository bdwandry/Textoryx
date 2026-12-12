// NppOwnedDialog.h — the Windows owned-dialog z-order, on Cocoa windows.
//
// Windows reference: every dialog Notepad++ shows is built with the Notepad++
// window as its dialog parent — StaticDialog::create passes _hParent to
// ::CreateDialogParam (StaticDialog.cpp:500), and _hParent is the main window
// for every dialog the commands open (AboutDlg.cpp:246-252 is one doDialog
// taking that path; the modeless Find/Replace dialog is built the same way).
// For a top-level dialog window that parent is the OWNER, and the Win32 rule
// for owned windows is absolute: an owned window is always above its owner in
// the z-order, and it moves and dies with the owner. So on the reference,
// clicking the Notepad++ frame while a dialog is open cannot put the dialog
// behind the frame — the dialog stays where the user left it, in front, and
// rides along when the frame moves.
//
// The Cocoa counterpart of that rule is a child window:
// -[NSWindow addChildWindow:ordered:] keeps the child above the parent even
// when the parent is clicked, and moves it with the parent (AppKit, "Child
// Windows and Windows That Float"). Without it a modeless dialog here is an
// ordinary same-level window: the first click on the main window raises the
// frame above the dialog and the dialog disappears behind it — the behaviour
// reported by the user on 2026-12-12 for every dialog opened from the
// in-window menu bar.
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// Attach `dialog` as a child of the port's one main window, so it keeps the
// owned-dialog z-order: above the main window always, moving with it. Call it
// after the dialog has been ordered front (a child window is placed above its
// parent at attach time, so the two orders agree). Re-attaching an already
// attached window is a no-op, so a dialog whose show method runs on every
// open can call this every time.
//
// Every dialog attached here is remembered, which is what lets the frame put
// its dialogs back after AppKit has taken them away — see
// NppReattachOwnedDialogsToFrame().
//
// Does nothing while the app delegate is not up (unit contexts) or when
// handed the main window itself.
FOUNDATION_EXPORT void NppOwnDialogToMainWindow(NSWindow *dialog);

// The tray's road off screen — ShowWindow(SW_HIDE) (NppBigSwitch.cpp:3138) —
// must NOT take the owned dialogs with it: on Windows an owned window is not
// hidden with its owner, which is why the reference needs its own
// minimizeDialogs() list at all, and why the dialogs missing from that list
// (the upstream bug the p70 suite check pins) visibly stay on screen. AppKit
// hides a child window with its parent, so the tray's road detaches the
// visible ones for the duration of the hide.
//
// NppDetachVisibleOwnedDialogs detaches every visible child and returns them in
// the parent's child order; dialogs the tray had already hidden stay attached —
// they are ordered out, so the parent's hide cannot take them further down, and
// restoreMinimizeDialogs' orderFront brings them back still above the frame.
//
// The yellow button needs the same call for the same reason. Measured 2026-12-12
// with every hook this phase adds turned off: the tile takes the child windows
// with it — the dialog goes into the Dock and comes back BELOW the frame — and
// with the detach it stays on the desktop, which is where the reference leaves
// it. The detach is then what loses the ownership, and NppReattachOwnedDialogs-
// ToFrame below is what wins it back on the way out of the tile.
FOUNDATION_EXPORT NSArray<NSWindow *> *NppDetachVisibleOwnedDialogs(void);

// Re-attach every remembered dialog that is on screen, above the frame. This is
// the frame's way of saying "I am back" after either road off screen, and it is
// why the dialogs are remembered here rather than stashed by the caller: the
// detaching that keeps them out of the tile is what removes them from the
// frame's child list, so a restore that wanted to walk `childWindows` would
// find nothing to walk. The registry is the only thing that survives the trip.
//
// Two rules the callers depend on. Only what is on screen is re-attached — a
// dialog the tray hid with minimizeDialogs(), or one the user closed while the
// frame was away, stays hidden (the reference's restoreMinimizeDialogs gate,
// Notepad_plus.cpp:8708). And the attach is unconditional, so a dialog AppKit
// still has as a child is re-placed above the frame rather than skipped: the
// restore raises the owner, and the child-above rule does not follow that raise
// (measured: a dialog attached from -windowDidDeminiaturize: is in the child
// list and still under the frame, and it is above it one pass of the main queue
// later).
FOUNDATION_EXPORT void NppReattachOwnedDialogsToFrame(void);

NS_ASSUME_NONNULL_END
