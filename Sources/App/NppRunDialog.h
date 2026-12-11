// NppRunDialog.h — the "Run..." dialog (Phase 60).
//
// Windows sources: PowerEditor/src/WinControls/StaticDialog/RunDlg/RunDlg.h
// (63) and RunDlg.cpp (532), with RunDlg.rc:27-58 (IDD_RUN_DLG + the
// IDR_RUN_DLG_MENU_VARIABLES popup) and RunDlg_rc.h:20-27 (the ids). The menu
// entry is IDM_EXECUTE (Notepad_plus.rc:1320, F5 — Parameters.cpp:487), handled
// at NppCommands.cpp:2953-2961.
//
// What the dialog is: one editable combo, a "..." file browser, a "+" that
// drops the eleven $(INTERNAL_VAR) names, and Run / Save... / Cancel. Run
// expands the line (NppRunCommand.h) and launches it; Save... turns it into a
// Run-menu user command through the same Shortcut popup the Shortcut Mapper
// uses. It is modeless: created once, hidden by Cancel, reopened by the menu,
// and the combo's history survives those cycles because it is the control's
// own list, not a file — this build has no RunHistory chapter (the reference
// reads and writes none; RunDlg.cpp is the only writer and it only calls
// CB_ADDSTRING).
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `StaticDialog::create(IDD_RUN_DLG)` + `ShowWindow` + `goToCenter` → a
//     titled NSWindow created on first use, ordered front and re-centred on
//     every show (the port's modeless-dialog convention, NppGoToLineDialog).
//     `isRTL` is Tier-4 dropped (Phase 61).
//   * `COMBOBOX CBS_DROPDOWN | CBS_SORT | CBS_AUTOHSCROLL | WS_VSCROLL` →
//     `NSComboBox`. CB_FINDSTRINGEXACT is case-insensitive, so the lookup is
//     caseInsensitiveCompare: and CBS_SORT insertion picks the sorted index by
//     hand (NSComboBox never sorts). CB_SETCURSEL → selectItemAtIndex:, which
//     is the same "field shows the item" answer.
//   * `GetDlgItemText(..., MAX_PATH)` → the combo value capped at 259 chars.
//   * `TrackPopupMenu(TPM_LEFTALIGN, rcButton.right, rcButton.top)` →
//     `popUpMenuPositioningItem:atLocation:inView:` at the button's top-right
//     corner, the same anchor. The `PostMessage(WM_NULL)` that follows it has
//     no counterpart (it exists to end the Win32 modal menu loop).
//   * `IDC_BUTTON_FILE_BROWSER` → `CustomFileDialog` (the port's shared
//     NSOpenPanel seam) with the rc's "Executable File" filter; the four
//     Windows extensions are kept and the two macOS spellings of "executable"
//     are added to them (Tier-3 — see the .mm). A picked path containing a
//     space is quoted, exactly like :468-477.
//   * `IDC_BUTTON_SAVE` → `UserCommand(Shortcut(), cmd, cmdID).doDialog()` →
//     the port's NppShortcutDialog over the same model (Phase 44), and the
//     model/menu half of the answer is the dispatcher's addUserCommandFromText:.
//   * `IDOK` → `Command::run(_hParent)` (NppRunCommand.h) through the
//     dispatcher's runCommandText:, so the Run menu's user commands share it.
//   * `Command::run`'s `darkMessageBoxW(..., L"ShellExecute - ERROR",
//     MB_ICONINFORMATION)` → the dispatcher's messageBoxOk: (Tier-1).
//   * `NppDarkMode` theming → the system appearance (inherent);
//     `changeDlgLang("Run")` → Tier-4 drop (Phase 61).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Cocoa/Cocoa.h>

@class NppCommandDispatcher;

NS_ASSUME_NONNULL_BEGIN

@interface NppRunDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// _hParent (the dispatcher): runCommandText: for the command line,
// messageBoxOk:title: for the ShellExecute failure box, and
// addUserCommandFromText: for the Save... button.
@property (nonatomic, weak, nullable) NppCommandDispatcher *host;

// RunDlg::doDialog(isRTL) (:523-532) — create on first call, then centre and
// focus the combo. The reference's caller also runs changeDlgLang the first
// time; that is the Phase-61 localization hook.
- (void)doDialog;

- (void)hideWindow;				// display(false) — IDCANCEL and the close box
- (BOOL)isWindowVisible;

// ---- control seams (suite + QA) ---------------------------------------------
@property (nonatomic, readonly) NSComboBox *commandCombo;		// IDC_COMBO_RUN_PATH
@property (nonatomic, readonly) NSButton *fileBrowserButton;	// IDC_BUTTON_FILE_BROWSER
@property (nonatomic, readonly) NSButton *variablesButton;		// IDC_BUTTON_VARIABLES
@property (nonatomic, readonly) NSButton *saveButton;			// IDC_BUTTON_SAVE
@property (nonatomic, readonly) NSButton *runButton;			// IDOK
@property (nonatomic, readonly) NSButton *cancelButton;			// IDCANCEL
- (NSString *)windowTitle;

// Phase 61 — the reference's changeDlgLang("Run") (RunDlg.cpp relanguage; the
// caller NppCommands.cpp:2958 runs it on first create, and
// Notepad_plus::reloadLang :7508 re-runs it while the dialog is open). The
// engine walks the "Run" section of the loaded pack and renames the title, the
// group caption (id 1903), Run (1), Cancel (2) and Save... (1904); with the
// speaker disabled (English built in) it is a no-op, exactly the reference.
- (void)applyLocalizedLang;

// The combo's two list operations (RunDlg.cpp:506-521) — CB_FINDSTRINGEXACT /
// CB_ADDSTRING (sorted) / CB_SETCURSEL and CB_DELETESTRING. Public because the
// suite drives them directly, and because the QA hook reads the list back.
- (void)addTextToCombo:(NSString *)txt2Add;
- (void)removeTextFromCombo:(NSString *)txt2Remove;

// insertVariable (:264-312) — appends "$(NAME)" for the popup's row id
// (0 = FULL_CURRENT_PATH ... 10 = CURRENT_LINESTR, RunDlg.rc:46-56). An id
// outside that range changes nothing, like the reference's default case.
- (void)insertVariable:(NSInteger)id;

// WM_COMMAND (:380-501) — public so the suite can drive them with a nil sender.
- (void)runClicked:(nullable id)sender;			// IDOK
- (void)cancelClicked:(nullable id)sender;		// IDCANCEL
- (void)saveClicked:(nullable id)sender;			// IDC_BUTTON_SAVE
- (void)browseClicked:(nullable id)sender;		// IDC_BUTTON_FILE_BROWSER
- (void)variablesClicked:(nullable id)sender;		// IDC_BUTTON_VARIABLES
- (void)variableMenuItem:(NSMenuItem *)sender;		// IDM_RUN_DLG_VARMENU_*

// The Variables popup (IDR_RUN_DLG_MENU_VARIABLES) — built once, the eleven
// rows in rc order with the tab-separated descriptions. Exposed for the suite.
@property (nonatomic, readonly) NSMenu *variablesMenu;

@end

NS_ASSUME_NONNULL_END
