// NppAboutInfoDialogs.h — port of the two Help-menu info dialogs from
// WinControls/AboutDlg/AboutDlg.{h,cpp} + Notepad_plus.rc:
//   * NppDebugInfoDialog    — DebugInfoDlg (IDD_DEBUGINFOBOX, "Debug Info",
//     IDM_DEBUGINFO, NppCommands.cpp:3740): the build/environment dump with
//     the live "Command Line:" refresh (refreshDebugInfo, AboutDlg.cpp:689)
//     and "Copy debug info to clipboard".
//   * NppCmdLineArgsDialog  — CmdLineArgsDialog (IDD_COMMANDLINEARGSBOX,
//     "Command Line Arguments", IDM_CMDLINEARGUMENTS, NppCommands.cpp:3809):
//     the static COMMAND_ARG_HELP usage text (AboutDlg.cpp:706-750).
//
// The Debug Info dump keeps every line the Windows dialog prints when the
// port has a real answer for it; Windows-only probes are Tier-4 documented
// (see the .mm header). The usage text stays verbatim — it is the reference
// string, including the Windows spellings of the flags the port maps to
// native behaviour (docs/PLATFORM_MAPPING.md).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog + goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) -> titled
//     non-resizable NSWindow centered on show; close box = IDCANCEL.
//   * EM_SETSEL(0, len-1) select-all display + WM_NEXTDLGCTL focus swap ->
//     NSTextView setSelectedRange + makeFirstResponder (native).
//   * str2Clipboard -> nppStr2Clipboard.
//   * GetModuleFileName -> NSBundle executablePath; GetCommandLineW ->
//     NSProcessInfo arguments re-quoted (Tier-3); IsUserAnAdmin ->
//     geteuid(); GetDeviceCaps/SM_CMONITORS -> NSScreen (Tier-2).
//   * Registry OS probes / AppendDisplayAdaptersInfo / WINE probe /
//     Multi-instance / asNotepad / Cloud Config / WinGUp / Local Conf ->
//     Tier-4 dropped (Windows-only mechanisms; the dump lines are dropped
//     or answered with the port's real state, documented at the build site).
//   * Lucida Console / MS Shell Dlg fonts -> system + fixed-pitch faces.
//   * NppDarkMode -> system appearance (inherent).
//   * changeDlgLang("DebugInfo") -> Tier-4 drop (localization deferred).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// AboutDlg.h:56-77 DebugInfoDlg.
@interface NppDebugInfoDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

// doDialog (AboutDlg.cpp:671-687) — build the static part once (WM_
// INITDIALOG), refresh the command line on every open, center + show.
- (void)doDialog;
- (void)hideWindow;
- (BOOL)isWindowVisible;

@property (nonatomic, readonly) NSTextView *infoEdit;			// IDC_DEBUGINFO_EDIT
@property (nonatomic, readonly) NSButton *clipboardButton;	// IDC_DEBUGINFO_COPYLINK

// The reference's fourth DebugInfoDlg::init argument,
// _pluginsManager.getLoadedPluginNames() (Notepad_plus.cpp:812) — the loaded
// plugins, read once at startup because the plugin list never changes for the
// process. AboutDlg.cpp:597-600 renders it as "Plugins: " followed by the names
// or "none" when the string is empty; getLoadedPluginNames' own layout is one
// "    <name> (<version>)" line per plugin, so the dialog's line becomes a list
// (the reference's, verbatim). Empty is the reference's no-plugin answer.
@property (nonatomic, copy, nullable) NSString *loadedPluginNames;

// The two dump strings (suite seams): the template with the placeholder,
// and the refreshed display text.
- (NSString *)debugInfoString;
- (NSString *)debugInfoDisplay;

// The "Command Line:" value (Tier-3: NSProcessInfo arguments re-quoted,
// the GetCommandLineW equivalent the placeholder is replaced with).
+ (NSString *)commandLineString;

@end

// AboutDlg.h:79-93 CmdLineArgsDlg.
@interface NppCmdLineArgsDialog : NSObject <NSWindowDelegate>
// The dialog's window, nil until it is built (the reference's _hSelf, which its own
// classes reach through Window::getHSelf). Phase 79's dump asks the dialog to build
// itself and then reads its tab order out of the controls without showing it: an
// invisible QA launch has to stay invisible, and a tab order is a fact of the
// template, not of the window being on screen.
- (nullable NSWindow *)window;


// doDialog (AboutDlg.cpp:751-773) — set the COMMAND_ARG_HELP text, center,
// show.
- (void)doDialog;
- (void)hideWindow;
- (BOOL)isWindowVisible;

@property (nonatomic, readonly) NSTextView *argsEdit;			// IDC_COMMANDLINEARGS_EDIT

// COMMAND_ARG_HELP (AboutDlg.cpp:706-750) — verbatim, suite seam.
+ (NSString *)commandArgHelp;

@end

NS_ASSUME_NONNULL_END
