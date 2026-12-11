// NppHashDialogs.h — port of the Tools-menu digest dialogs
// (ScintillaComponent/../MISC/md5/md5Dlgs.{h,cpp} + md5Dlgs.rc):
//   * NppHashFromTextDialog  — HashFromTextDlg  (IDD_HASHFROMTEXT_DLG,
//     "Generate <algo> digest"): live-hashes the typed text (UTF-8 bytes,
//     md5Dlgs.cpp:367-372) on every keystroke (EN_CHANGE :581-591), or one
//     digest per line when "Treat each line as a separate string" is checked
//     (generateHashPerLine :422-512).
//   * NppHashFromFilesDialog — HashFromFilesDlg (IDD_HASHFROMFILES_DLG,
//     "Generate <algo> digest from files"): the file-browser button hashes
//     every chosen file (full raw bytes), the path edit lists the files and
//     the result edit "<hash>  <fileName>" lines (:122-209).
//
// hashType (md5Dlgs.h:24) doubles as the digest length — the reference's
// "for (int i = 0; i < _ht; i++)" hex loop reads exactly _ht bytes; the port
// keeps the enum values 16/20/32/64 and hashes with CommonCrypto (the
// bundled md5/sha1/sha256/sha512 classes produce identical digests — the
// same mapping toolsHashSelectionIntoClipboard: uses since Phase 23).
//
// The SHA-512 from-files title reads "Generate SHA-1 digest from files" —
// the reference's own copy-paste bug (md5Dlgs.cpp:316-321), kept verbatim.
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog create + goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) -> titled
//     non-resizable NSWindow centered on show; close box / "&Close" =
//     IDCANCEL (display(false)).
//   * EN_CHANGE -> NSTextViewTextDidChangeNotification (live hashing).
//   * ES_MULTILINE|ES_AUTOVSCROLL|WS_VSCROLL|WS_HSCROLL -> NSScrollView +
//     NSTextView; ES_READONLY -> isEditable=NO.
//   * TextEditSelectAllProc (Ctrl+A selects all, :239-275) -> the native
//     text view's selectAll: (inherent).
//   * CustomFileDialog doOpenMultiFilesDlg -> NSOpenPanel
//     allowsMultipleSelection (native).
//   * Courier New dlgFontSize+1 -> NSFont.userFixedPitchFont (Tier-2).
//   * str2Clipboard -> nppStr2Clipboard (NppEditorView.h).
//   * NppDarkMode theming -> system appearance (inherent).
//   * isFirstTime changeDlgLang("MD5FromTextDlg"...) (NppCommands.cpp:3587-
//     3681) -> Tier-4 drop (localization deferred, Phase 61).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// hashType (md5Dlgs.h:24) — the value is the digest length in bytes.
typedef NS_ENUM(NSInteger, NppHashType) {
	NppHashMD5    = 16,
	NppHashSHA1   = 20,
	NppHashSHA256 = 32,
	NppHashSHA512 = 64,
};

// Hex digest ("%02x" per byte, md5Dlgs.cpp:188-189/409-410) over data[0,len);
// shared by both dialogs (also the suite seam for known-answer vectors).
NSString *NppHashHex(NppHashType type, const void *data, size_t len);

// md5Dlgs.h:27-43 HashFromTextDlg.
@interface NppHashFromTextDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// doDialog (md5Dlgs.cpp:650-695) — create (title per type) on first use,
// then center + show; the type is fixed at creation, like the reference's
// one member dialog per menu item.
- (void)doDialogWithHashType:(NppHashType)type;
- (void)hideWindow;
- (BOOL)isWindowVisible;

// The dialog title ("Generate MD5 digest", md5Dlgs.cpp:655-668 — set once
// at create, per type).
- (NSString *)windowTitle;

@property (nonatomic, readonly) NSButton *eachLineCheck;   // IDC_HASH_EACHLINE_CHECK
@property (nonatomic, readonly) NSTextView *textEdit;      // IDC_HASH_TEXT_EDIT
@property (nonatomic, readonly) NSTextView *resultEdit;    // IDC_HASH_RESULT_FOMTEXT_EDIT
@property (nonatomic, readonly) NSButton *clipboardButton;   // IDC_HASH_FROMTEXT_TOCLIPBOARD_BUTTON

// generateHash (md5Dlgs.cpp:359-420) — whole field as UTF-8, one digest;
// empty field clears the result.
- (void)generateHash;
// generateHashPerLine (:422-512) — std::getline split ('\n' rows, trailing
// '\r' peeled), empty rows emit an empty result line, per-line digests
// joined by "\r\n".
- (void)generateHashPerLine;
// eachLineCheck state (isCheckedOrNot, Window.h) — read/write seam.
- (BOOL)isCheckedOrNot;

@end

// md5Dlgs.h:45-61 HashFromFilesDlg.
@interface NppHashFromFilesDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// doDialog (md5Dlgs.cpp:282-333) — create (title + browser-button text per
// type; the SHA-512 title bug kept) on first use, then center + show.
- (void)doDialogWithHashType:(NppHashType)type;
- (void)hideWindow;
- (BOOL)isWindowVisible;

// The dialog title + the browser-button text (md5Dlgs.cpp:297-325 — the
// SHA-512 title keeps the reference's "Generate SHA-1 digest from files"
// typo).
- (NSString *)windowTitle;

@property (nonatomic, readonly) NSButton *fileBrowserButton; // IDC_HASH_FILEBROWSER_BUTTON
@property (nonatomic, readonly) NSTextView *pathEdit;        // IDC_HASH_PATH_EDIT
@property (nonatomic, readonly) NSTextView *resultEdit;      // IDC_HASH_RESULT_EDIT
@property (nonatomic, readonly) NSButton *clipboardButton;     // IDC_HASH_TOCLIPBOARD_BUTTON

// IDC_HASH_FILEBROWSER_BUTTON handler (md5Dlgs.cpp:122-209) with the chosen
// paths handed in (suite seam; the button itself runs the NSOpenPanel).
- (void)hashFiles:(NSArray<NSString *> *)paths;

@end

NS_ASSUME_NONNULL_END
