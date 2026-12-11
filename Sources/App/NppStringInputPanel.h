// NppStringInputPanel.h — port of the reference StringDlg
// (ScintillaComponent/UserDefineDialog.h:394 + .cpp:1620): the one-line
// text modal (title + static label + edit + OK/Cancel) the reference uses
// for "Rename Current Tab" (NppIO.cpp:2141) and later for Go Line/other
// small prompts.
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * IDD_STRING_DLG template + SetWindowSubclass edit filter (the
//     CustomEditProc that eats restricted characters on key/paste,
//     UserDefineDialog.cpp:1718) -> a small titled NSPanel with a static
//     label + edit + OK/Cancel laid out like the rc template; the character
//     filter lives in controlTextDidChange: (same rule: offending characters
//     never enter the field).
//   * EM_SETLIMITTEXT -> max length enforced in the same delegate.
//   * DEFPUSHBUTTON OK / IDCANCEL -> default button / Escape key equivalent.
//   * WS_SYSMENU close box -> window close button treated as IDCANCEL.
//   * goToCenter -> centered over the app window.
//   * NppDarkMode theming -> system appearance (inherent).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface NppStringInputPanel : NSObject <NSTextFieldDelegate, NSWindowDelegate>

// StringDlg::init equivalents: title = dialog caption, label = the static
// above the edit (e.g. "New name"), initial = text2Set, maxLength = _txtLen
// (0 = unlimited), restrictedChars = characters stripped from input/paste
// (reference filenameReservedChars, NppIO.cpp:64).
- (instancetype)initWithTitle:(const wchar_t *)title
                        label:(const wchar_t *)label
                      initial:(const wchar_t *)initial
                    maxLength:(NSInteger)maxLength
              restrictedChars:(nullable const wchar_t *)restrictedChars;

// StringDlg::doDialog — runs the modal; returns the entered text on OK,
// std::nullopt-style empty optional on Cancel (the reference returns a
// null wchar_t*; callers of fileRename treat nil as "no rename").
- (nullable NSString *)runModal;
// The panel, nil until it is built. Phase 79's dump calls -buildWindow and then reads
// the panel's tab order without opening it (NppChromeAccessibility.h): an invisible QA
// launch has to stay invisible, and the reference's tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;
// StringDlg::create — the panel and its controls, built on every show. -runModal calls
// this; it is separate so the tab order can be read without a modal session.
- (void)buildWindow;


@end

NS_ASSUME_NONNULL_END
