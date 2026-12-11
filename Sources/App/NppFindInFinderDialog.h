// NppFindInFinderDialog.h — port of FindInFinderDlg (ScintillaComponent/
// FindReplaceDlg.h:260-279 + .cpp:1097-1240, 5068-5073): the "Find in search
// results" dialog opened from a Search results panel's context menu
// (NPPM_INTERNAL_FINDINFINDERDLG). Find All runs the Find-in-Finder flow
// (findInFinderFiles) against a NEW volatile finder panel, optionally gated
// to the source panel's found lines ("Search only in found lines",
// FindOption::_isMatchLineNumber — the only dialog that ever sets it).
//
// The options are the dialog's own persistent FindOption (FindReplaceDlg.
// h:269, ctor defaults :265-268: matchCase/wholeWord off, line filter on) —
// kept across invocations, never persisted to config.xml.
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * DialogBoxIndirectParam modal loop -> modeless titled NSWindow; the
//     Find All / Close buttons both close it, Find All then runs the flow
//     (the reference EndDialog(-1)s before sending WM_FINDALL_-
//     INCURRENTFINDER, so the window is gone when the scan runs).
//   * CBS_DROPDOWN combo -> editable NSComboBox (the single history entry
//     the rebuilt dialog gets on Windows == the previous search text).
//   * NppDarkMode / DPI / changeDlgLang -> inherent system appearance /
//     Tier-3 no-ops / English defaults (localization phase).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppFinder.h"	// FindOption

@class NppSearchResultWindow;

NS_ASSUME_NONNULL_BEGIN

@interface NppFindInFinderDialog : NSObject <NSWindowDelegate, NSComboBoxDelegate>
// The dialog's window, nil until it is built (the reference's _hSelf, which its own
// classes reach through Window::getHSelf). Phase 79's dump asks the dialog to build
// itself and then reads its tab order out of the controls without showing it: an
// invisible QA launch has to stay invisible, and a tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;


// FindInFinderDlg::_pFinder2Search (doDialog :5068-5073 sets it per show).
@property (nonatomic, weak, readonly, nullable) NppSearchResultWindow *sourcePanel;

// The persistent options (the reference's _options member).
@property (nonatomic, readonly) FindOption *options;

// doDialog equivalent: remember the source panel, initFromOptions, show
// centered (goToCenter SWP_SHOWWINDOW|SWP_NOSIZE, :1142).
- (void)showDialogForSourcePanel:(nullable NppSearchResultWindow *)panel;
- (void)hideWindow;
- (BOOL)isVisible;

// The two halfs of the reference's dialog data flow; public for the suite.
- (void)initFromOptions;   // :1097-1115
- (void)writeOptions;      // :1117-1126
// The Search Mode radio group action (run_dlgProc :1210-1235 enable matrix).
- (void)modeRadioChanged:(NSButton *)sender;
// IDOK (run_dlgProc :1196-1208): writeOptions, close, then the handler.
- (void)performFindAll;

// WM_FINDALL_INCURRENTFINDER hop (NppBigSwitch.cpp:510-518) — installed by
// the dispatcher; called with the source panel and the dialog's options.
@property (nonatomic, copy, nullable) void (^findAllHandler)(NppSearchResultWindow * _Nullable sourcePanel,
                                                             FindOption *options);

// Suite/QA seams (the rc controls).
@property (nonatomic, readonly) NSComboBox *findCombo;              // IDFINDWHAT_FIFOLDER
@property (nonatomic, readonly) NSButton *matchLineNumCheck;        // IDC_MATCHLINENUM_CHECK_FIFOLDER
@property (nonatomic, readonly) NSButton *wholeWordCheck;           // IDWHOLEWORD_FIFOLDER
@property (nonatomic, readonly) NSButton *matchCaseCheck;           // IDMATCHCASE_FIFOLDER
@property (nonatomic, readonly) NSButton *normalRadio;              // IDNORMAL_FIFOLDER
@property (nonatomic, readonly) NSButton *extendedRadio;            // IDEXTENDED_FIFOLDER
@property (nonatomic, readonly) NSButton *regexRadio;               // IDREGEXP_FIFOLDER
@property (nonatomic, readonly) NSButton *dotNLCheck;               // IDREDOTMATCHNL_FIFOLDER

@end

NS_ASSUME_NONNULL_END
