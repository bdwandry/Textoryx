// NppDarkModeSupport.h — the macOS half of the dark-mode engine (Phase 55).
//
// NppCore's NppDarkMode keeps the reference's palette, tones, options and
// per-theme icon defaults (all verbatim). Everything in that engine is
// platform-neutral; everything the Windows engine does on top of it is
// Win32-specific repainting. This file is the seam where the platform-neutral
// state meets AppKit, and it is deliberately tiny: AppKit's appearance system
// does the work that NppDarkMode.cpp's 4500 lines of subclassing, uxtheme
// ordinals and WM_CTLCOLOR returns do on Windows (docs/PLATFORM_MAPPING.md,
// "Dark mode → NSAppearance").
//
//   setDarkMode / allowDarkModeForApp / setDarkTitleBar / setDarkScrollBar /
//   setDarkTooltips / setDarkExplorerTheme / disableVisualStyle / subclass*…
//     -> nppDarkModeApplyAppearance(): one [NSApp setAppearance:] call drives
//        every standard control, scroll bar, tooltip, menu, title bar and
//        colour picker in the process.
//   isDarkModeReg() (HKCU\...\Themes\Personalize\AppsUseLightTheme)
//     -> the AppleInterfaceStyle global default (the same fact, same
//        "absent means light" convention as the registry's 1 == light).
//   IsHighContrast()
//     -> NSWorkspace.accessibilityDisplayShouldIncreaseContrast.
//   initAccentColor() (DwmGetColorizationColor)
//     -> NSColor.controlAccentColor, then the reference's own HLS lightening.
//   GetSysColor(COLOR_3DFACE / COLOR_WINDOWTEXT / COLOR_GRAYTEXT /
//   COLOR_HOTLIGHT)
//     -> the matching NSColors, fed to the engine so its light branch stays
//        correct under either appearance.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppColors.h"
#include <string>

// The host's current AppKit appearance as a token the updater helper can
// reproduce (Phase 103 palette fix): "aqua" or "darkaqua". The helper is a
// separate process and cannot inherit the app's appearance, so the app hands
// it this at spawn and the helper sets its own NSApp.appearance to match —
// the update dialog then carries the app's palette, not the system's.
inline std::wstring nppCurrentAppearanceToken()
{
	return NSApp.effectiveAppearance.name == NSAppearanceNameDarkAqua
		? std::wstring(L"darkaqua")
		: std::wstring(L"aqua");
}

// Notepad_plus::refreshDarkMode (Notepad_plus.cpp:8717-8880) posts one
// NPPM_INTERNAL_REFRESHDARKMODE at every top-level surface. The port's
// equivalent is this notification: every surface that owns colours AppKit
// cannot switch for it (owner-drawn chrome, custom icon sets, Scintilla
// colours) observes it and re-reads NppDarkMode.
//
// userInfo[NppDarkModeResetStyleKey] carries the message's wParam, i.e.
// `!forceRefresh` (NppDarkMode.cpp:528): YES means the full resetStyle branch
// (panels re-read their theme colours, the toolbar image list is rebuilt, the
// theme xml is resolved), NO the light one (redraw dock captions + the
// modeless dialogs only).
FOUNDATION_EXPORT NSNotificationName const NppDarkModeDidChangeNotification;
FOUNDATION_EXPORT NSString *const NppDarkModeResetStyleKey;

// COLORREF 0x00BBGGRR -> NSColor in the sRGB space, the same conversion the
// vendored Cocoa frontend does for SCI_ colours (PlatCocoa.mm ColourCreate).
NSColor *nppDarkModeNSColor(COLORREF c);

// Pulls the four OS facts the engine needs (system dark flag, high contrast,
// accent colour, the GetSysColor stand-ins) into NppDarkMode. Call before
// initDarkMode() and again on every appearance/contrast change.
void nppDarkModeFeedSystemState(void);

// NppDarkMode::handleSettingChange (NppDarkMode.cpp:892-906). The reference's
// body re-reads the registry and IsHighContrast() itself; the engine's copy
// reads the values THIS layer stores instead, so the re-read has to happen
// first — this is the call sites' one-line equivalent of that.
void nppDarkModeHandleSettingChange(BOOL isFromButton);

// [NSApp setAppearance:] — the Tier-1 replacement for the whole Win32
// dark-renderer. Follow-the-system leaves NSApp.appearance nil (AppKit tracks
// the system itself); otherwise Light pins Aqua and Dark pins DarkAqua,
// exactly the two states the reference's Light/Dark radios mean.
void nppDarkModeApplyAppearance(void);

// Boot: feed the OS state, run NppDarkMode::initDarkMode() (which resolves the
// follow-the-system flag into the enable flag, like
// Notepad_plus_Window::init's dark-mode block) and apply the appearance.
void nppDarkModeBoot(void);

// NppDarkMode::refreshDarkMode + the Notepad_plus::refreshDarkMode fan-out.
// Returns YES when something actually refreshed (the reference's
// `supportedChanged || forceRefresh` answer).
BOOL nppDarkModeRefresh(BOOL forceRefresh);

// One-line summary for the QA hook's log line (appearance name + the engine's
// enable/tone state), never nil.
NSString *nppDarkModeAppearanceSummary(void);

// TreeView::getImageIds (TreeView.cpp:379-407) — the art-name suffix the active
// tree-view style picks: "" for the standard set (which the classic style and a
// TB_STANDARD toolbar both answer), "-dark" and "-light" for the themed sets.
// The port ships every tree triplet under all three names.
NSString *nppTreeViewImageSuffix(void);

// imageNamed: through that suffix, falling back to the light set and then the
// standard one so a missing themed asset never blanks a tree row (the
// reference's loadIcon failure leaves the previous image list in place).
NSImage *nppTreeViewImage(NSString *baseName);

// The panels' TOOLBAR image lists are two-entry vectors chosen with
// `at(NppDarkMode::isEnabled() ? 1 : 0)` (functionListPanel.cpp:913-925, the
// file browser's twin at :252-267) — the port names the two entries `name` and
// `name-dark`, so the answer is a suffix. There is no third set here: unlike
// getIcoID's dock-tab icons, the panel toolbars have no "light theme" variant.
NSString *nppPanelToolbarArt(NSString *baseName);

// Notepad_plus::getIcoID (Notepad_plus.cpp:8896-8903) — the dock-tab/dock-caption
// icon's three-entry choice: a TB_STANDARD toolbar takes at(0) (the standard
// set) whatever the theme, dark mode at(1), everything else at(2). The port
// names them `name`, `name-dark` and `name-light`.
NSImage *nppPanelIcon(NSString *baseName);
