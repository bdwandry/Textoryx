// NppShortcutDialog.h — the "Shortcut" popup: name + Ctrl/Alt/Shift + key
// (Phase 44).
//
// Windows sources: PowerEditor/src/WinControls/shortcut/shortcut.h:69-176 (the
// Shortcut class *is* the dialog), shortcut.cpp:534-700 (run_dlgProc) and
// shortcut.rc:25-42 (IDD_SHORTCUT_DLG).
//
// The reference derives Shortcut from StaticDialog, so the object that holds a
// macro's name and key combination is also the popup that edits them. The port
// splits the two (Tier-2, see NppShortcut.h): NppShortcut is the model, this
// class is the popup, and it edits the model through a pointer exactly the way
// run_dlgProc edits `this`.
//
// It is a *modal* dialog box on Windows (`Shortcut::doDialog` =
// myCreateDialogBoxIndirectParam → EndDialog 0/-1, and addCurrentMacro tests
// `!= -1`), so the port runs a modal loop and returns the same two numbers.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `myCreateDialogBoxIndirectParam` + `EndDialog` → `[NSApp runModalForWindow:]`
//     + `[NSApp stopModalWithCode:]` (Tier-1: 0 = OK, -1 = Cancel, the same two
//     results the reference's caller tests).
//   * `EM_SETREADONLY` on the name field → `setEditable:NO` (same control).
//   * `CB_ADDSTRING`/`CB_SETCURSEL` on the key list → NSPopUpButton
//     (`CBS_DROPDOWNLIST` = a pull-down, no editable field).
//   * `EN_CHANGE`/`CBN_SELCHANGE` → the control's action/sendAction: wiring.
//   * `NppDarkMode` theming → the system appearance (inherent).
//   * `updateConflictState()` (the "CONFLICT FOUND!" label) → the `conflictProbe`
//     block below: the reference `::SendMessage`s `NPPM_INTERNAL_FINDKEYCONFLICTS`
//     to its parent, which is either the open Shortcut Editor (the mapper answers
//     from its own tables and shows the clash in its info field) or Notepad++
//     itself (which keeps a private ShortcutMapper for the probe alone,
//     NppBigSwitch.cpp:1956-1974). Both are the same block shape; the caller
//     installs whichever one it is.
//   * `changeDlgLang("ShortcutMapperSubDialg")` → Tier-4 drop (localization is
//     Phase 61).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppShortcut.h"

NS_ASSUME_NONNULL_BEGIN

@interface NppShortcutDialog : NSObject

// The model this popup edits (the reference's `this`). Not owned.
- (instancetype)initWithShortcut:(Shortcut *)shortcut;

// WM_INITDIALOG already probes (:582), and the reference knows the parent window
// before doDialog builds the window — so a caller that has the parent's probe hands
// it in here, where it is in place for that first probe. Setting `conflictProbe`
// after init is too late for it: the initial probe would answer for itself, and a
// row shown in the Shortcut Editor would clash with its own key.
- (instancetype)initWithShortcut:(Shortcut *)shortcut
                   conflictProbe:(nullable BOOL (^)(KeyCombo *keyCombo))probe;

// Shortcut::doDialog (shortcut.h:123-125) — 0 = OK, -1 = Cancel.
- (NSInteger)runModal;
// The dialog's window, built by -init and NOT shown by this accessor. Phase 79's dump
// reads a dialog's tab order without opening it (NppChromeAccessibility.h): an
// invisible QA launch has to stay invisible, and the reference's tab order is a fact of
// the template, not of the window being on screen.
- (nullable NSWindow *)window;


// ---- control seams (suite + QA) ---------------------------------------------
@property (nonatomic, readonly) NSTextField *nameField;		// IDC_NAME_EDIT
@property (nonatomic, readonly) NSButton *ctrlCheck;		// IDC_CTRL_CHECK
@property (nonatomic, readonly) NSButton *altCheck;			// IDC_ALT_CHECK
@property (nonatomic, readonly) NSButton *shiftCheck;		// IDC_SHIFT_CHECK
@property (nonatomic, readonly) NSPopUpButton *keyCombo;	// IDC_KEY_COMBO
@property (nonatomic, readonly) NSButton *okButton;			// IDOK
@property (nonatomic, readonly) NSButton *cancelButton;		// IDCANCEL
@property (nonatomic, readonly) NSTextField *warningStatic;	// IDC_WARNING_STATIC
@property (nonatomic, readonly) NSTextField *conflictStatic;	// IDC_CONFLICT_STATIC
- (NSString *)windowTitle;

// WM_COMMAND (shortcut.cpp:636-700) — the handlers are public so the suite can
// drive them with a nil sender, like a Win32 test posting WM_COMMAND.
- (void)modifierChanged:(nullable id)sender;	// IDC_CTRL/ALT/SHIFT_CHECK
- (void)keySelected:(nullable id)sender;		// CBN_SELCHANGE on IDC_KEY_COMBO
- (void)nameChanged:(nullable id)sender;		// EN_CHANGE on IDC_NAME_EDIT
- (void)okClicked:(nullable id)sender;			// IDOK
- (void)cancelClicked:(nullable id)sender;		// IDCANCEL

// EnableWindow(IDOK, isValid() && (textlen > 0 || !_canModifyName)) — the
// reference recomputes the field length on every WM_COMMAND (:637).
- (BOOL)okShouldBeEnabled;

// NPPM_INTERNAL_FINDKEYCONFLICTS (updateConflictState, shortcut.cpp:518-533) —
// the probe the parent answers: it is handed the combo the popup is about to
// accept and returns whether it clashes. nil means "no probe", which is the
// reference's own answer for a popup whose parent has no tables to test: never
// a conflict. The Shortcut Editor installs a probe that answers from its own
// five tables *and* shows the clash in its info field (ShortcutMapper.cpp:766-
// 785). With no probe installed the popup answers for itself the way
// Notepad_plus does — a private ShortcutMapper that exists only while a probe
// session is open, testing the combo against every row of every tab and never
// skipping one (itemIndexToTest = (size_t)-1, NppBigSwitch.cpp:1964-1973).
@property (nonatomic, copy, nullable) BOOL (^conflictProbe)(KeyCombo *keyCombo);

// updateConflictState(true) — the IDOK/IDCANCEL cleanup message (:670/:675).
// The Shortcut Editor's handler ignores it (its (0,0) form breaks,
// ShortcutMapper.cpp:768-769); the detached-session owner uses it to drop its
// private mapper. Run once per modal session, whatever the exit was.
@property (nonatomic, copy, nullable) void (^conflictProbeCleanup)(void);

// The cleanup itself, exposed for the suite: runModal runs it at the end of
// every modal session, a popup driven through its handlers does not.
- (void)endConflictProbeSession;

// The dropdown's row → VK map (oemVkUsedIDs, filled by WM_INITDIALOG :555-576).
- (const std::vector<UCHAR> &)usedKeyVkIds;

// EndDialog's code of the last run: 0 = OK, -1 = Cancel (the value runModal
// returns; kept so the suite can inspect a run driven through the handlers).
@property (nonatomic, readonly) NSInteger lastDialogResult;

@end

// The detached-session probe helpers (NppBigSwitch.cpp:1956-1974). Both "Shortcut"
// popups send their probe to the same parent, which is why the reference keeps
// exactly one private mapper for them in Notepad_plus; the two functions below
// are that one mapper's whole life cycle, shared by the two popups.
// NppScintillaKeyDialog only probes: its IDOK/IDCANCEL send no cleanup message
// (shortcut.cpp:1347-1357), so the session ends with the Shortcut popup that
// closes it — the reference's own asymmetry.
FOUNDATION_EXPORT BOOL NppDetachedConflictProbe(KeyCombo *keyCombo);
FOUNDATION_EXPORT void NppEndDetachedConflictProbeSession(void);

NS_ASSUME_NONNULL_END
