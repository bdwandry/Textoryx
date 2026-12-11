// NppColumnEditorDialog.h — port of ColumnEditorDlg
// (ScintillaComponent/columnEditor.{h,cpp} + columnEditor.rc): the modeless
// "Column / Multi-Selection Editor" dialog (Edit menu, IDM_EDIT_COLUMNMODE,
// NppCommands.cpp:1939). Inserts either a text string or a numeric series
// (Dec/Hex/Oct/Bin, leading none/zeros/spaces, repeat factor) at the caret
// column of every line, or into every block of a column/multi selection
// through the NppColumnModeInfos machinery (NppEditorView.h).
//
// The persisted state lives in NppParameters::_columnEditParam
// (Parameters.h:1206-1220), mutated live exactly like the reference; the quit
// tail writes it back through writeColumnEditorSettings
// (NppBigSwitch.cpp:2982 saveColumnEditorParams).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog create/display + goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) ->
//     titled non-resizable NSWindow centered on show; close box = IDCANCEL.
//   * EM_SHOWBALLOONTIP + EM_HIDEBALLOONTIP + the two timers
//     (IDT_COL_FLASH_TIMER 250 ms red flash, IDC_COL_BALLONTIP_TIMER 3500 ms
//     tip lifetime) -> a borderless bubble panel anchored under the offending
//     field with the same lifetimes; the red flash becomes the field's
//     background color for the same 250 ms.
//   * WM_CTLCOLREDIT red brush / WM_CTLCOLORSTATIC enable-tint -> background/
//     textColor swaps (the reference's blurry-text workaround, :112-135).
//   * EnableWindow matrix (switchTo) -> NSControl setEnabled matrix.
//   * NppDarkMode theming -> system appearance (inherent).
//   * isFirstTime changeDlgLang("ColumnEditor") (NppCommands.cpp:1943-1944)
//     -> Tier-4 drop (localization deferred).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppConstants.h"   // NumBase
#include "Parameters.h"     // ColumnEditorParam::leadingChoice

@class NppViewManager;

NS_ASSUME_NONNULL_BEGIN

@interface NppColumnEditorDialog : NSObject <NSWindowDelegate, NSTextFieldDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// The editor seam (the reference's *_ppEditView double pointer).
@property (nonatomic, weak) NppViewManager *viewManager;

// columnEditor.h:40-45 doDialog — create on first use, display, then focus
// the Text or Initial-number field per the current radio state.
- (void)doDialog;
- (void)hideWindow;
- (BOOL)isWindowVisible;

// ---- control seams (suite + QA) --------------------------------------------
@property (nonatomic, readonly) NSButton *textRadio;
@property (nonatomic, readonly) NSButton *numRadio;
@property (nonatomic, readonly) NSTextField *textEdit;
@property (nonatomic, readonly) NSButton *decRadio;
@property (nonatomic, readonly) NSButton *hexRadio;
@property (nonatomic, readonly) NSButton *octRadio;
@property (nonatomic, readonly) NSButton *binRadio;
@property (nonatomic, readonly) NSPopUpButton *hexCaseCombo;
@property (nonatomic, readonly) NSTextField *initialField;
@property (nonatomic, readonly) NSTextField *increaseField;
@property (nonatomic, readonly) NSTextField *repeatField;
@property (nonatomic, readonly) NSPopUpButton *leadingCombo;
@property (nonatomic, readonly) NSButton *okButton;

// The reference's protected accessors, public here for the suite.
- (void)switchTo:(BOOL)toText;                       // columnEditor.cpp:589
- (void)mainRadioChanged:(NSButton *)sender;         // WM_COMMAND :290-297
- (void)formatRadioChanged:(NSButton *)sender;       // :298-317
- (void)hexCaseChanged:(NSPopUpButton *)sender;      // :536-556
- (void)leadingChanged:(NSPopUpButton *)sender;      // :524-531
- (NumBase)getFormat;                                // :631
- (NumBase)getHexCase;                               // :644
- (ColumnEditorParam::leadingChoice)getLeading;      // :651
- (void)setNumericFields:(const ColumnEditorParam &)colEditParam;   // :680
- (int)getNumericFieldValueFromText:(NumBase)formatChoice
                               text:(const std::wstring &)str;      // :748
- (BOOL)isCheckedOrNot:(NSButton *)button;           // Window::isCheckedOrNot

// IDOK (columnEditor.cpp:190-417) / IDCANCEL (:184-198) — the buttons target
// these; public for the suite (the suite calls them with a nil sender).
- (void)okClicked:(nullable id)sender;
- (void)cancelClicked:(nullable id)sender;

// Validation observability (sendValidationErrorMessage, :791-847): the suite
// counts flashes and reads the last tip text instead of racing the timers.
@property (nonatomic, readonly) NSUInteger validationErrorCount;
@property (nonatomic, readonly, nullable) NSString *lastValidationErrorText;

@end

NS_ASSUME_NONNULL_END
