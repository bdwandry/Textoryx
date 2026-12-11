// NppScintillaKeyDialog.h — the Scintilla-commands tab's "Shortcut" popup: the
// list of a command's key combinations plus the CTRL/ALT/SHIFT + key editor that
// adds, replaces and removes one of them (Phase 45).
//
// Windows sources: PowerEditor/src/WinControls/shortcut/shortcut.h:209-296 (the
// ScintillaKeyMap class *is* the dialog), shortcut.cpp:1235-1430 (run_dlgProc)
// and shortcut.rc:44-66 (IDD_SHORTCUTSCINT_DLG).
//
// The same split as NppShortcutDialog (Tier-2, docs/PLATFORM_MAPPING.md):
// ScintillaKeyMap is the model, this class is its popup, and the model it edits
// is the one the Shortcut Editor handed over — the reference edits `this`.
//
// One detail of the reference is worth spelling out, because it decides what
// "the current settings" means here (shortcut.cpp:1188 — "This procedure uses
// _keyCombo as a temp. variable to store current settings which can then later
// be applied (by pressing OK)"): the object's own `_keyCombo` is *not* one of
// the combinations, it is the scratch the checkboxes and the key list edit, and
// Apply writes it into the list row the user selected. The port keeps that
// scratch here (`scratchKeyCombo`), since the model's `_keyCombo` is a
// protected member of a class the popup no longer derives from, and the model
// row list is what the popup mutates. The three consequences the port keeps
// verbatim:
//   * `validateDialog` reads the *scratch's* validity and the *scratch-or-list*
//     enabled state (shortcut.cpp:1181-1195: `isValid()` and `isEnabled()` both
//     look at `_keyCombo` first), so Add/Apply/Remove light up as the reference
//     does while the user is mid-edit, not from the saved rows alone.
//   * OK clears the scratch before it closes (:1347-1351) and Cancel does not
//     (:1353-1356). The port's model keeps the scratch clear for both, which is
//     the state the reference's own object is in from its constructor on; the
//     residue a Cancel leaves on Windows is invisible (only the row list is
//     written back, and `ScintillaKeyMap::operator==` compares rows only).
//   * OK/Cancel send no conflict-cleanup message (unlike the Shortcut popup's
//     IDOK/IDCANCEL, :670/:675), so the shared private probe mapper of a
//     Scintilla popup stays until a Shortcut popup ends the session.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `myCreateDialogBoxIndirectParam` + `EndDialog` → `[NSApp runModalForWindow:]`
//     + `[NSApp stopModalWithCode:]` (0 = OK, -1 = Cancel, the same two numbers
//     `ScintillaKeyMap::doDialog`'s caller tests, ShortcutMapper.cpp:1075).
//   * LISTBOX IDC_LIST_KEYS (LBS_NOINTEGRALHEIGHT | WS_VSCROLL) → a single-column
//     view-based NSTableView in an NSScrollView; `LB_ADDSTRING`/`LB_INSERTSTRING`
//     + `LB_DELETESTRING` (the reference's "replace one row" idiom,
//     updateListItem, :1228-1233) → the same two steps on the popup's own row
//     array, `LB_SETCURSEL` → `selectRowIndexes:`, `LB_GETCURSEL` →
//     selectedRowIndexes (LB_ERR → -1).
//   * `CB_SETCURSEL` in showCurrentSettings (:1213-1226) → the same row number,
//     which is the *namedKeyArray* index the reference uses: every entry it can
//     reach by that loop has a non-empty name, and the empty-named rows the
//     dropdown leaves out are all at the tail of the table, so the two index
//     spaces agree for every key the list can hold.
//   * NppDarkMode / NativeLangSpeaker / WM_DPICHANGED → Phases 55/58 and the
//     port's own window placement.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppShortcut.h"

NS_ASSUME_NONNULL_BEGIN

@interface NppScintillaKeyDialog : NSObject

// The model this popup edits (the reference's `this`). Not owned.
- (instancetype)initWithScintillaKeyMap:(ScintillaKeyMap *)scintillaKeyMap;

// WM_INITDIALOG validates, and validating probes (:1277 → updateConflictState), so
// the parent's probe has to be in place before the window is built — the reference
// knows the parent before doDialog creates the window. See NppShortcutDialog's
// matching initializer.
- (instancetype)initWithScintillaKeyMap:(ScintillaKeyMap *)scintillaKeyMap
                          conflictProbe:(nullable BOOL (^)(KeyCombo *keyCombo))probe;

// ScintillaKeyMap::doDialog (shortcut.h:240-242) — 0 = OK, -1 = Cancel.
- (NSInteger)runModal;
// The dialog's window, built by -init and NOT shown by this accessor. Phase 79's dump
// reads a dialog's tab order without opening it (NppChromeAccessibility.h): an
// invisible QA launch has to stay invisible, and the reference's tab order is a fact of
// the template, not of the window being on screen.
- (nullable NSWindow *)window;


// ---- control seams (suite + QA) ---------------------------------------------
@property (nonatomic, readonly) NSTextField *nameField;		// IDC_NAME_EDIT (read-only)
@property (nonatomic, readonly) NSButton *ctrlCheck;		// IDC_CTRL_CHECK
@property (nonatomic, readonly) NSButton *altCheck;		// IDC_ALT_CHECK
@property (nonatomic, readonly) NSButton *shiftCheck;		// IDC_SHIFT_CHECK
@property (nonatomic, readonly) NSPopUpButton *keyCombo;	// IDC_KEY_COMBO
@property (nonatomic, readonly) NSTableView *listKeys;		// IDC_LIST_KEYS
@property (nonatomic, readonly) NSButton *addButton;		// IDC_BUTTON_ADD
@property (nonatomic, readonly) NSButton *applyButton;		// IDC_BUTTON_APPLY
@property (nonatomic, readonly) NSButton *removeButton;		// IDC_BUTTON_RMVE
@property (nonatomic, readonly) NSButton *okButton;			// IDOK
@property (nonatomic, readonly) NSButton *cancelButton;		// IDCANCEL
@property (nonatomic, readonly) NSTextField *warningStatic;	// IDC_WARNING_STATIC
@property (nonatomic, readonly) NSTextField *conflictStatic;	// IDC_CONFLICT_STATIC
- (NSString *)windowTitle;

// The scratch the checkboxes edit (the reference's `_keyCombo`, see above).
- (KeyCombo)scratchKeyCombo;
- (void)setScratchKeyCombo:(KeyCombo)keyCombo;

// The list (IDC_LIST_KEYS): its rows, and the selected row (-1 = LB_ERR).
- (NSInteger)listRowCount;
- (NSString *)listRowText:(NSInteger)row;
- (NSInteger)selectedListRow;
- (void)selectListRow:(NSInteger)row;

// WM_COMMAND (shortcut.cpp:1326-1425) — public so the suite can drive them with
// a nil sender, like a Win32 test posting WM_COMMAND.
- (void)modifierChanged:(nullable id)sender;	// IDC_CTRL/ALT/SHIFT_CHECK
- (void)keySelected:(nullable id)sender;		// CBN_SELCHANGE on IDC_KEY_COMBO
- (void)listSelectionChanged:(nullable id)sender;	// LBN_SELCHANGE on IDC_LIST_KEYS
- (void)addClicked:(nullable id)sender;			// IDC_BUTTON_ADD
- (void)removeClicked:(nullable id)sender;		// IDC_BUTTON_RMVE
- (void)applyClicked:(nullable id)sender;		// IDC_BUTTON_APPLY
- (void)okClicked:(nullable id)sender;			// IDOK
- (void)cancelClicked:(nullable id)sender;		// IDCANCEL

// validateDialog (shortcut.cpp:1184-1210) — the Add/Apply/Remove enablement,
// the "This will remove shortcut from this command" warning and the conflict
// probe. Public for the suite.
- (void)validateDialog;

// NPPM_INTERNAL_FINDKEYCONFLICTS (the inherited Shortcut::updateConflictState,
// shortcut.cpp:518-533) — the same probe seam as NppShortcutDialog, answering
// for the scratch. With no probe installed the popup asks the shared private
// mapper (NppDetachedConflictProbe).
@property (nonatomic, copy, nullable) BOOL (^conflictProbe)(KeyCombo *keyCombo);

// EndDialog's code of the last run: 0 = OK, -1 = Cancel.
@property (nonatomic, readonly) NSInteger lastDialogResult;

@end

NS_ASSUME_NONNULL_END
