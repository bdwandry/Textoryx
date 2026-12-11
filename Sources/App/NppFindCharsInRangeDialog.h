// NppFindCharsInRangeDialog.h — port of FindCharsInRangeDlg
// (WinControls/FindCharsInRange/FindCharsInRange.{h,cpp} + findCharsInRange.rc):
// the modeless "Find Characters in Range..." dialog (Search menu, rc:743
// IDM_SEARCH_FINDCHARINRANGE) scanning the document for a byte in a
// 0–255 range (Non-ASCII 128–255 / ASCII 0–127 / custom).
//
// The scan itself is nppFindCharInRange (NppCore, FindCharsInRange.cpp:166
// verbatim); the dialog keeps the rc layout (DLU ×1.5), the radio-driven
// enable matrix (:108-125) and the "Range Value problem" box (:141-145).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog goToCenter + WS_POPUP|WS_CAPTION|WS_SYSMENU -> titled
//     non-resizable NSWindow centered on show; close box = IDCANCEL.
//   * EM_LIMITTEXT 3 + ES_NUMBER + ES_CENTER -> number formatter + 3-digit
//     delegate filter + centered field.
//   * WM_CTLCOLORSTATIC enable-tint on the "–" label (the reference tints
//     the static instead of EnableWindow-ing it — blurry text, :70-78) ->
//     textColor swap (disabled label color when Custom range is off).
//   * NppDarkMode theming -> system appearance (inherent).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppViewManager;

NS_ASSUME_NONNULL_BEGIN

@interface NppFindCharsInRangeDialog : NSObject <NSWindowDelegate, NSTextFieldDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// The editor seam (the reference's *_ppEditView double pointer).
@property (nonatomic, weak) NppViewManager *viewManager;

// The reference's only window; shown/hidden like StaticDialog::display.
- (void)showDialog;
- (void)hideWindow;
- (BOOL)isVisible;

// Suite/QA seams: the three range radios + the two range fields + the
// direction/wrap controls, and the Find action (ID_FINDCHAR_NEXT). findNow
// returns the found byte position or -1 (the reference swallows this; the
// suite checks it).
@property (nonatomic, readonly) NSButton *nonAsciiRadio;
@property (nonatomic, readonly) NSButton *asciiRadio;
@property (nonatomic, readonly) NSButton *customRadio;
@property (nonatomic, readonly) NSTextField *rangeStartField;
@property (nonatomic, readonly) NSTextField *rangeEndField;
@property (nonatomic, readonly) NSButton *dirUpRadio;
@property (nonatomic, readonly) NSButton *dirDownRadio;
@property (nonatomic, readonly) NSButton *wrapCheck;
// The radio group actions (WM_COMMAND :108-125 normalization + enable
// matrix) — public for the suite, the buttons target them in the UI.
- (void)rangeRadioChanged:(NSButton *)sender;
- (void)directionRadioChanged:(NSButton *)sender;
- (NSInteger)findNow;

// Range Value problem box (FindCharRangeValueError, :141-145) — the modal
// seam (Phase 19/20 convention): when set, called INSTEAD of the NSAlert
// (the suite counts the hits; the YES tail stays on the real path).
@property (nonatomic, copy, nullable) void (^rangeErrorHandler)(void);

@end

NS_ASSUME_NONNULL_END
