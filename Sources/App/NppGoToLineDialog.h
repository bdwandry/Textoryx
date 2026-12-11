// NppGoToLineDialog.h — port of GoToLineDlg
// (ScintillaComponent/GoToLineDlg.{h,cpp} + IDD_GOLINE, Notepad_plus.rc:1472-
// 1488): the modeless "Go To..." dialog (Search menu / ⌘G, NppCommands.cpp:
// 1904-1910, and the status-bar Ln/Col double-click, NppNotification.cpp:
// 1000). Jumps the caret to a 1-based line number or a byte offset, the two
// modes switched by the Line/Offset radios; "You are here" / "You can't go
// further than" track the caret and the document live (updateStatusBars calls
// updateLinesNumbers while the dialog is visible — Notepad_plus.cpp:4698-4701).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog create/display + goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) +
//     the DM_REPOSITION of every display(true) -> titled non-resizable
//     NSWindow centered on every show; close box = display(false).
//   * ES_NUMBER go-field -> NSFormatter digit filter (isPartialStringValid:,
//     the NppFindCharsInRangeDialog precedent); ES_READONLY "You are here"
//     field -> bordered non-editable NSTextField.
//   * SetFocus(ID_GOLINE_EDIT) -> makeFirstResponder: on the go field.
//   * The IDOK-tail SCN_PAINTED/LINKTRIGGERED parent notification
//     (GoToLineDlg.cpp:121-126) -> Tier-4 deferred (plugin notification —
//     Phase 59+); the plugin side has no consumer yet.
//   * NppDarkMode theming -> system appearance (inherent).
//   * isFirstTime changeDlgLang("GoToLine") (NppCommands.cpp:1908-1909) ->
//     Tier-4 drop (localization deferred).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppViewManager;

NS_ASSUME_NONNULL_BEGIN

@interface NppGoToLineDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// The editor seam (the reference's ScintillaEditView **_ppEditView).
@property (nonatomic, weak) NppViewManager *viewManager;

// doDialog (GoToLineDlg.h:41-49) — create on first use (the dispatcher owns
// that), then display(true): updateLinesNumbers + focus + re-center.
- (void)doDialog;
// display(false) (GoToLineDlg.h:50-66) — hide AND clean the go field.
- (void)hideWindow;
- (BOOL)isWindowVisible;

// ---- control seams (suite + QA) ---------------------------------------------
@property (nonatomic, readonly) NSButton *lineRadio;			// IDC_RADIO_GOTOLINE
@property (nonatomic, readonly) NSButton *offsetRadio;			// IDC_RADIO_GOTOOFFSET
@property (nonatomic, readonly) NSTextField *currentField;	// ID_CURRLINE_EDIT
@property (nonatomic, readonly) NSTextField *goField;			// ID_GOLINE_EDIT
@property (nonatomic, readonly) NSTextField *lastLineStatic;	// ID_LASTLINE
@property (nonatomic, readonly) NSButton *goButton;			// IDOK "Go"
@property (nonatomic, readonly) NSButton *cancelButton;		// IDCANCEL
- (NSString *)windowTitle;

// enum mode {go2line, go2offsset} (GoToLineDlg.h:71) — YES in offset mode.
@property (nonatomic, readonly) BOOL isOffsetMode;
- (void)radioChanged:(NSButton *)sender;	// WM_COMMAND :131-146

// updateLinesNumbers (GoToLineDlg.cpp:163-183) — also driven by
// updateStatusBar while the dialog is visible (Notepad_plus.cpp:4698-4701).
- (void)updateLinesNumbers;

// IDOK (GoToLineDlg.cpp:89-127) / IDCANCEL (:84-87) — the buttons target
// these; public for the suite (the suite calls them with a nil sender).
- (void)goClicked:(nullable id)sender;
- (void)cancelClicked:(nullable id)sender;

// getLine (GoToLineDlg.h:80-89) — the wcstoll base-10 read of the go field,
// empty -> -1; public for the suite.
- (long long)getLine;

@end

NS_ASSUME_NONNULL_END
