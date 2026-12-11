// NppUserDefineDialog.h — port of the User Define Language dialog cluster
// (ScintillaComponent/UserDefineDialog.{h,cpp} + UserDefineDialog.rc,
// Phase 39): the UserDefineDialog main window (IDD_GLOBAL_USERDEFINE_DLG,
// 490×470 DLU, WS_EX_TOOLWINDOW, caption "User Defined Language v.2.1.0.12")
// with its four child pages (Folder/Default, Keywords Lists, Comment &&
// Number, Operators && Delimiters), the StringDlg prompts (already ported
// as NppStringInputPanel) and the StylerDlg popup (NppUdlStylerDialog).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md, Phase 39 rows):
//   * StaticDialog + ControlsTab + four WS_CHILD dialog pages -> one
//     NSWindow (titled, closable, utility window ~ WS_EX_TOOLWINDOW) whose
//     flipped content view hosts an NSTabView with the four rc template
//     pages laid out at their DLU×1.5 coordinates.
//   * The WS_VSCROLL + WM_VSCROLL/WM_SIZE self-scrolling of the docked
//     state (run_dlgProc :1534-1612) -> Tier-3 drop: the docked panel lives
//     in the docking manager's right container, which sizes it; the
//     content keeps its natural 415-DLU page height.
//   * Dock/Undock (changeStyle :948-994 + WM_DOCK/UNDOCK_USERDEFINE_DLG ->
//     SplitterContainer RIGHT_FIX, Notepad_plus.cpp:5077-5130) -> the live
//     NppDockingManager right container via the NppDockablePanel protocol
//     (Tier-3: the port has no free splitter pane; the container's tab
//     stands in for the splitter half-pane).
//   * Transparency check + trackbar (isTransparentAvailable, layered
//     window alpha) -> NSWindow.alphaValue (percent/100), shown only while
//     undocked, exactly like the reference's dock-hide.
//   * WM_COMMAND/EN_CHANGE/CBN_SELCHANGE routing -> target/action +
//     NSTextViewDelegate; every control carries its reference IDC_* in
//     .tag so the reference's switch(wParam) tables port 1:1.
//   * NppDarkMode theming -> system appearance (inherent).
//   * NativeLangSpeaker label localization -> Tier-4 (Phase 61): the rc
//     default English strings.
//
// The dialog owns the reference's static SharedParametersDialog state:
// _pUserLang (the container being edited — _pCurrentUserLang for combo
// index 0, else the NppParameters entry), _pScintilla (the live preview
// view) and _kwlBuffer. NppEditorView's setUserLexerName(nullptr) preview
// path reads +currentContainer (the reference's static
// ScintillaEditView::_userDefineDlg._pCurrentUserLang).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppDockingContainerView.h"   // NppDockablePanel

@class NppCommandDispatcher;
@class NppEditorView;
class UserLangContainer;   // NppCore/include/Parameters.h (Phase 39)

NS_ASSUME_NONNULL_BEGIN

@interface NppUserDefineDialog : NSObject <NppDockablePanel, NSWindowDelegate>
// The dialog's window, nil until it is built (the reference's _hSelf, which its own
// classes reach through Window::getHSelf). Phase 79's dump asks the dialog to build
// itself and then reads its tab order out of the controls without showing it: an
// invisible QA launch has to stay invisible, and a tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;


// The reference's single dialog instance (static ScintillaEditView::
// _userDefineDlg, created on first IDM_LANG_USER_DLG use and kept alive).
// nullptr until the dispatcher's first -udlDialog call.
+ (nullable instancetype)sharedInstance;

// setUserLexer's `_userDefineDlg._pCurrentUserLang` fallback (the null
// userLangName = "style the dialog's current language" preview path,
// ScintillaEditView.cpp:1103). nullptr while no dialog exists (the
// reference's unset pointer before the first WM_INITDIALOG).
+ (nullable const UserLangContainer *)currentContainer;

// UserDefineDialog::init(hInst, hPere, pSev) — the preview view + the
// dispatcher seam (dock/undock, menu, persistence, WM_*_USERLANG).
- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher
                        editorView:(NppEditorView *)editorView NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

// Window::isCreated / doDialog / display.
@property (nonatomic, readonly) BOOL isCreated;
@property (nonatomic, readonly) BOOL isVisible;
// SharedParametersDialog _status == DOCK.
@property (nonatomic, readonly) BOOL isDocked;

// doDialog(true) + the first show bookkeeping (WM_INITDIALOG build).
- (void)doDialog;
// display(willBeShown) — float window order, or docked container show.
- (void)display:(BOOL)willBeShown;
// WM_COMMAND(IDC_DOCK_BUTTON) — the reference's IDC_DOCK_BUTTON handler
// (transparency hide/restore + changeStyle + WM_DOCK/UNDOCK to the parent).
- (void)performDockButton;
// WM_COMMAND(IDCANCEL) / the close box: WM_CLOSE_USERDEFINE_DLG + display(false).
- (void)closeUserDlg;

// reloadLangCombo / updateDlg / enableLangAndControlsBy — public because
// the dispatcher's boot restore and menu flows drive them.
- (void)reloadLangCombo;
- (void)updateDlg;
- (void)enableLangAndControlsBy:(NSInteger)index;

// The UserLangContainer the combo drives (the reference's
// _pCurrentUserLang — index 0's edit target, also the lexer preview
// fallback).
- (UserLangContainer *)currentUserLang;

// QA seam (NPP_QA_PHASE39 screenshot hook — the goToSection precedent):
// select the rc page (0 Folder & Default .. 3 Operators & Delimiters), and
// open the modal Styler popup (the shot harness SIGKILLs after the capture,
// so blocking in the modal session is fine).
- (void)qaSelectTab:(NSInteger)tabIndex;
- (void)qaOpenStyler:(int)stylerIndex;

@end

NS_ASSUME_NONNULL_END
