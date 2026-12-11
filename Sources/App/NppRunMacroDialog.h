// NppRunMacroDialog.h — the "Run a Macro Multiple Times" dialog (Phase 44).
//
// Windows sources: PowerEditor/src/WinControls/shortcut/RunMacroDlg.h (62) and
//                 RunMacroDlg.cpp (222), with RunMacroDlg.rc:22-40
//                 (IDD_RUN_MACRO_DLG) and RunMacroDlg_rc.h:21-28 (the ids).
//
// The dialog picks *which* macro runs (the chain in the recorder, or one of the
// saved ones) and *how often* (a fixed count, or until the end of the file), and
// its Run button is what sends WM_MACRODLGRUNMACRO to Notepad++
// (RunMacroDlg.cpp:161-167 → NppBigSwitch.cpp:1683-1825). It is modeless: it is
// created once, hidden by Cancel, and reopened by the menu (doDialog), keeping
// both the run count and the selected row between showings (`_times` and
// `_macroIndex` are members, not field state).
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `StaticDialog::create` + `ShowWindow(SW_SHOW/SW_HIDE)` + `DM_REPOSITION`
//     → a titled NSWindow created once, ordered front on every show and
//     re-centred (the port's modeless-dialog convention, NppGoToLineDialog).
//     The close box is Cancel (hide), like StaticDialog's WM_CLOSE.
//   * `isCreated()` → the dispatcher owns the object lazily, so `initMacroList`
//     on a nil object is the same "not created yet, nothing to refresh" bail
//     RunMacroDlg.h:37 gives (nil messaging is a no-op in Objective-C).
//   * `CB_RESETCONTENT`/`CB_ADDSTRING`/`CB_SETCURSEL` → NSPopUpButton.
//   * `SetDlgItemInt`/`GetDlgItemInt` + `ES_NUMBER` + `EM_LIMITTEXT 4` → an
//     NSTextField with the port's digit formatter and a 4-character cap.
//   * `WM_CTLCOLORSTATIC` + `onCtlColorDlgStaticText(enabled)` — the reference
//     repaints "times" in the disabled text colour instead of calling
//     EnableWindow, because EnableWindow blurs a Win32 static. Tier-2: on macOS
//     the same visual is `setTextColor:` with the secondary/tertiary label
//     colour, so the port changes the colour (no EnableWindow), which is what
//     the reference asks for.
//   * `NppDarkMode` theming → the system appearance (inherent);
//     `changeDlgLang("MultiMacro")` → Tier-4 drop (Phase 61).
//   * `::SendMessage(_hParent, WM_MACRODLGRUNMACRO, 0, 0)` → a direct call to
//     the dispatcher (Tier-1, the same seam as the Find dialog's WM_FRSAVE_*).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppRunMacroDialog : NSObject <NSWindowDelegate, NSTextFieldDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// The _hParent seam (the dispatcher): NPPM_GETCURRENTMACROSTATUS for the list
// and the WM_MACRODLGRUNMACRO run request.
@property (nonatomic, weak, readonly, nullable) NppCommandDispatcher *host;

// StaticDialog::create(IDD_RUN_MACRO_DLG, isRTL) gets _hParent with the window,
// and WM_INITDIALOG's initMacroList already asks the parent for
// NPPM_GETCURRENTMACROSTATUS — so the host is an initializer, not a later
// property write (which would leave the first list fill without one).
- (instancetype)initWithHost:(NppCommandDispatcher *)host;

// doDialog (RunMacroDlg.h:34-49) — first call creates (and through WM_INITDIALOG
// fills the list, sets the count and checks "Run"), later calls refresh the
// macro list (issue #4526 — a shortcut may have been edited since) and show.
- (void)doDialog;
- (void)hideWindow;				// ShowWindow(SW_HIDE) — IDCANCEL and the close box
- (BOOL)isWindowVisible;

// initMacroList (RunMacroDlg.cpp:35-52) — "Current recorded macro" first when
// the recorder is in RecordingStopped, then the saved macros; the selection
// resets to row 0. Public because the recorder calls it on stop and on save
// (NppCommands.cpp:1463/1510).
- (void)initMacroList;

// isMulti / getTimes / getMacro2Exec (RunMacroDlg.h:53-55, .cpp:218-222).
- (BOOL)isMulti;
- (int)times;
- (int)macro2Exec;

// ---- control seams (suite + QA) ---------------------------------------------
@property (nonatomic, readonly) NSPopUpButton *macroCombo;	// IDC_MACRO_COMBO
@property (nonatomic, readonly) NSButton *runMultiRadio;	// IDC_M_RUN_MULTI
@property (nonatomic, readonly) NSButton *runEofRadio;		// IDC_M_RUN_EOF
@property (nonatomic, readonly) NSTextField *timesField;	// IDC_M_RUN_TIMES
@property (nonatomic, readonly) NSTextField *timesStatic;	// IDC_TIMES_STATIC
@property (nonatomic, readonly) NSButton *runButton;		// IDOK
@property (nonatomic, readonly) NSButton *cancelButton;		// IDCANCEL
- (NSString *)windowTitle;

// WM_COMMAND (:135-213) — public so the suite can drive them with a nil sender.
- (void)radioChanged:(nullable id)sender;
- (void)timesChanged:(nullable id)sender;		// EN_CHANGE
- (void)timesLostFocus:(nullable id)sender;		// EN_KILLFOCUS
- (void)macroSelected:(nullable id)sender;		// CBN_SELCHANGE
- (void)runClicked:(nullable id)sender;			// IDOK
- (void)cancelClicked:(nullable id)sender;		// IDCANCEL

@end

NS_ASSUME_NONNULL_END
