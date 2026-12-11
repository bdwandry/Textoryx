// NppDarkMode.h — the dark-mode engine (Phase 55), ported from
// PowerEditor/src/NppDarkMode.h + the portable half of NppDarkMode.cpp
// (Windows reference, GPL-3.0, Copyright (c) 2021 adzm / Adam D. Walling).
//
// WHAT THE ENGINE IS
// On Windows the engine is two things bolted together: (a) a palette/state
// machine — a 12-colour `Colors` set in seven built-in tones plus a user
// "Customized" one, an enable flag, a follow-the-OS flag, and per-theme
// toolbar/tab-bar icon defaults; and (b) roughly 4500 lines of Win32 plumbing
// that repaints every foreign control by hand (SetWindowSubclass on buttons,
// combo boxes, list views, tab controls, edit controls, toolbars, tooltips;
// undocumented uxtheme/uxmintheme ordinals for the app-wide dark flag;
// DwmSetWindowAttribute for the title bar; WM_CTLCOLOR* return brushes).
//
// Part (a) is pure data and arithmetic and is ported here VERBATIM — every
// hex value, every tone offset, every branch, every quirk. Part (b) has no
// macOS counterpart because it does not need one: AppKit owns the control
// palette and switches the whole process between the Aqua and Dark Aqua
// appearances through NSApplication.appearance (see PLATFORM_MAPPING.md,
// row "Dark mode → NSAppearance"). The port therefore keeps the engine's
// *state and colours* and lets AppKit do the repainting; the colours that
// Notepad++'s own owner-drawn surfaces consume (the menu-bar strip, the
// toolbar band, the tab bar, the status bar, the panels, the Scintilla
// views) are handed out by the accessors below exactly as the reference
// hands them out of getTheme()._colors.
//
// FUNCTION-BY-FUNCTION MAPPING (the Win32 half, Tier-mapped):
//   initDarkMode()            -> same job: pull the config into the runtime
//                                options, seed the accent colours, resolve the
//                                follow-the-OS flag. The Windows registry read
//                                (isDarkModeReg, the AppsUseLightTheme DWORD)
//                                becomes the process's effective appearance;
//                                IsHighContrast() becomes
//                                NSWorkspace.accessibilityDisplayShouldIncreaseContrast.
//   refreshDarkMode(hwnd,fr)  -> refreshDarkMode(forceRefresh) here answers
//                                "did the enable flag change?"; the caller
//                                (NppCommandDispatcher refreshDarkMode:) then
//                                runs Notepad_plus::refreshDarkMode
//                                (Notepad_plus.cpp:8717-8880) as a notification
//                                fan-out instead of 20 ::SendMessage calls.
//   setDarkMode/allowDarkModeForApp/setTitleBarThemeColor/setDarkTitleBar/
//   setDarkScrollBar/setDarkTooltips/setDarkExplorerTheme/setDarkListView/
//   disableVisualStyle/setBorder/subclass*/theme*/autoSubclassAndTheme*/
//   paintRoundRect*/darkMessageBoxW/darkChooseColorW/WM_SETBUTTONIDEALSIZE
//                             -> Tier-1: NSApplication.appearance + AppKit's
//                                own control rendering. Nothing to call.
//   onCtlColor*(HDC)          -> the CtlColor triples below: the reference
//                                answers WM_CTLCOLOR* with SetTextColor +
//                                SetBkColor + a brush; the port's owner-drawn
//                                surfaces get the same two colours plus the
//                                "was it handled" flag and apply them to the
//                                NSString attributes / the fill they draw.
//   getBackgroundBrush()/get*Pen()
//                             -> Tier-2: GDI HBRUSH/HPEN have no macOS
//                                analogue; getThemeColors() feeds
//                                nppDarkModeColorFromCOLORREF() at paint time.
//   getAccentColor()          -> the Windows accent (DwmGetColorizationColor)
//                                becomes NSColor.controlAccentColor, fed in by
//                                the App layer through setAccentColorSource();
//                                the HLS lightening on top is verbatim.
//   isWindows10()/isWindows11()/getWindowsBuildNumber()/isExperimentalActive()/
//   isExperimentalSupported()/isDarkModeReg()
//                             -> the platform gates. On macOS the dark
//                                appearance has existed since 10.14 and needs
//                                no experimental opt-in, so the support gates
//                                answer YES and the build number is the macOS
//                                version; the registry read is the appearance
//                                query in setAccentColorSource's companion
//                                systemUsesDarkMode().
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

#include "NppColors.h"        // COLORREF, RGB, GetRValue/GetGValue/GetBValue
#include "NppAppDefaults.h"   // TbIconInfo (the per-theme toolbar defaults)

// NppDarkMode.cpp:81-88 — verbatim. Converts a natural #RRGGBB literal into
// the little-endian COLORREF layout 0x00BBGGRR.
inline constexpr COLORREF HEXRGB(unsigned int rrggbb)
{
	// from 0xRRGGBB like natural #RRGGBB
	// to the little-endian 0xBBGGRR
	return
		((rrggbb & 0xFF0000) >> 16) |
		((rrggbb & 0x00FF00)) |
		((rrggbb & 0x0000FF) << 16);
}

namespace NppDarkMode
{
	// NppDarkMode.h:28-42 — verbatim field order and meaning.
	struct Colors
	{
		COLORREF background = 0;
		COLORREF softerBackground = 0; // ctrl background color
		COLORREF hotBackground = 0;
		COLORREF pureBackground = 0;   // dlg background color
		COLORREF errorBackground = 0;
		COLORREF text = 0;
		COLORREF darkerText = 0;
		COLORREF disabledText = 0;
		COLORREF linkText = 0;
		COLORREF edge = 0;
		COLORREF hotEdge = 0;
		COLORREF disabledEdge = 0;
	};

	// NppDarkMode.h:44-48 — verbatim.
	struct Options
	{
		bool enable = false;
		bool enablePlugin = false;
	};

	// NppDarkMode.h:66-75 — verbatim values (customizedTone is 32).
	enum ColorTone {
		blackTone  = 0,
		redTone    = 1,
		greenTone  = 2,
		blueTone   = 3,
		purpleTone = 4,
		cyanTone   = 5,
		oliveTone  = 6,
		customizedTone = 32
	};

	// NppDarkMode.h:77-82 — verbatim.
	enum class TreeViewStyle
	{
		classic = 0,
		light = 1,
		dark = 2
	};

	// The WM_CTLCOLOR* answer (NppDarkMode.h:233-239). `handled` is the
	// "isEnabled() was false, so the reference returned FALSE and Windows kept
	// its own colours" case: the port's surface paints its normal AppKit
	// colours then. text/background are the SetTextColor/SetBkColor pair.
	struct CtlColor
	{
		bool handled = false;
		COLORREF text = 0;
		COLORREF background = 0;
	};

	// --- palette + state -------------------------------------------------
	// NppDarkMode.cpp:214-331 — the seven tone palettes. The six toned ones
	// are ARITHMETIC on the black base (per-channel offsets, and the edge gets
	// an extra 0x1C1C1C lift); only black and Customized are literal.
	Colors getDarkModeDefaultColors(ColorTone colorTone = blackTone);
	void setDarkTone(ColorTone colorToneChoice);
	ColorTone getDarkTone();
	void changeCustomTheme(const Colors& colors);

	COLORREF getBackgroundColor();
	COLORREF getCtrlBackgroundColor();
	COLORREF getHotBackgroundColor();
	COLORREF getDlgBackgroundColor();
	COLORREF getErrorBackgroundColor();
	COLORREF getTextColor();
	COLORREF getDarkerTextColor();
	COLORREF getDisabledTextColor();
	COLORREF getLinkTextColor();
	COLORREF getEdgeColor();
	COLORREF getHotEdgeColor();
	COLORREF getDisabledEdgeColor();

	void setBackgroundColor(COLORREF c);
	void setCtrlBackgroundColor(COLORREF c);
	void setHotBackgroundColor(COLORREF c);
	void setDlgBackgroundColor(COLORREF c);
	void setErrorBackgroundColor(COLORREF c);
	void setTextColor(COLORREF c);
	void setDarkerTextColor(COLORREF c);
	void setDisabledTextColor(COLORREF c);
	void setLinkTextColor(COLORREF c);
	void setEdgeColor(COLORREF c);
	void setHotEdgeColor(COLORREF c);
	void setDisabledEdgeColor(COLORREF c);

	// The whole active palette at once — the port's replacement for the
	// reference's get*Brush()/get*Pen() GDI accessors, and what the public
	// NPPM_GETDARKMODECOLORS hands to plugins.
	Colors getThemeColors();

	// --- colour maths ----------------------------------------------------
	// NppDarkMode.cpp:691-703 — verbatim (l = 240 - l in Win32 HLS space).
	COLORREF invertLightness(COLORREF c);
	// NppDarkMode.cpp:711-729 — verbatim (the WCAG relative-luminance curve).
	double calculatePerceivedLightness(COLORREF c);
	// NppDarkMode.cpp:423-441 — the accent lightening, verbatim.
	COLORREF adjustClrLightness(COLORREF clr, bool useDark);
	COLORREF getAccentColor(bool useDark);
	COLORREF getAccentColor();

	// The App layer feeds the OS accent here (Windows:
	// DwmGetColorizationColor, NppDarkMode.cpp:443-462; macOS:
	// NSColor.controlAccentColor) and the two derived colours are recomputed
	// exactly as the reference derives them. The source is remembered, so the
	// initAccentColor() re-run inside initDarkMode() (:470) re-derives from it
	// instead of dropping back to the defaults on every re-init.
	void setAccentColorSource(COLORREF accent);
	// The reference's failure branch: no colorization colour -> both defaults
	// (NppConstants.h:319-321).
	void resetAccentColorSource();

	// --- options + the enable machinery ----------------------------------
	void initDarkMode();
	// True when the enable flag flipped (the reference's `supportedChanged`);
	// the caller refreshes whenever this is true OR forceRefresh is true.
	bool refreshDarkMode(bool forceRefresh);

	bool isEnabled();
	bool isEnabledForPlugins();
	// The reference's runtime options snapshot (NppDarkMode.cpp:407-418):
	// reads NppGUI._darkmode, sets the tone and re-seeds the custom palette.
	Options configuredOptions();

	// "Follow Windows" (rc IDC_RADIO_DARKMODE_FOLLOWWINDOWS) — the macOS
	// equivalent is "follow the system appearance".
	bool isWindowsModeEnabled();
	void setWindowsMode(bool enable);
	// The registry read (NppDarkMode.cpp: isDarkModeReg, AppsUseLightTheme) ->
	// the system appearance. Fed by the App layer at init/refresh.
	void setSystemUsesDarkMode(bool dark);
	bool systemUsesDarkMode();
	// NppDarkMode.cpp: IsHighContrast() -> fed by the App layer from
	// NSWorkspace.accessibilityDisplayShouldIncreaseContrast.
	void setHighContrast(bool highContrast);
	bool isHighContrast();

	// The platform gate the page reads (rc:185 enable + the "is the OS dark
	// mode even available" test). macOS always supports it.
	bool isWindows10();
	bool isWindows11();
	// The reference's g_darkModeEnabled: the process-wide dark flag that
	// setDarkMode() last applied, refreshed from the OS by handleSettingChange.
	// The page's "Follow" radio computes enable = Dark-checked
	// || (follow && isExperimentalActive()) (preferenceDlg.cpp:2719).
	bool isExperimentalActive();
	bool isExperimentalSupported();

	// NppDarkMode.cpp:772-786 — the WM_SETTINGCHANGE handler. On macOS the App
	// layer calls it when the system appearance flips (and the page's Follow
	// radio calls it with isFromBtn = true, exactly like
	// preferenceDlg.cpp:2708).
	void handleSettingChange(bool isFromBtn);
	// NppDarkMode.cpp setDarkMode(useDark, fixDarkScrollbar) — the
	// undocumented process-wide flag. Tier-1: the App layer's
	// [NSApp setAppearance:] is the real application; this records the state
	// the reference's g_darkModeEnabled records.
	void setDarkMode(bool useDark);

	std::wstring getThemeName();
	void setThemeName(const std::wstring& newThemeName);

	// --- the per-theme toolbar / tab-bar defaults -------------------------
	// NppDarkMode.cpp:582-680 — verbatim. These are the mirrors Phase 53 left
	// for this phase: the Toolbar and Tab Bar pages write through them so the
	// dark and light themes keep their own icon set.
	TbIconInfo getToolbarIconInfo(bool useDark);
	TbIconInfo getToolbarIconInfo();
	void setToolbarIconSet(int state2Set, bool useDark);
	void setToolbarIconSet(int state2Set);
	void setToolbarFluentColor(FluentColor color2Set, bool useDark);
	void setToolbarFluentColor(FluentColor color2Set);
	void setToolbarFluentMonochrome(bool setMonochrome, bool useDark);
	void setToolbarFluentMonochrome(bool setMonochrome);
	void setToolbarFluentCustomColor(COLORREF color, bool useDark);
	void setToolbarFluentCustomColor(COLORREF color);
	int getTabIconSet(bool useDark);
	void setTabIconSet(bool useAltIcons, bool useDark);
	bool useTabTheme();
	void initAdvancedOptions();
	// NppDarkMode.cpp:668-674 — copies the runtime advanced options back into
	// NppGUI._darkmode._advOptions; the config writer calls it first.
	void setAdvancedOptions();

	// --- the tree-view style (the "is the editor background dark?" test) --
	// NppDarkMode.cpp:4342-4380 — verbatim, g_middleGrayRange = 2.0.
	void calculateTreeViewStyle();
	void updateTreeViewStylePrev();
	TreeViewStyle getTreeViewStyle();
	TreeViewStyle getTreeViewStylePrev();
	bool isThemeDark();

	// --- the WM_CTLCOLOR* family -----------------------------------------
	CtlColor onCtlColor();
	CtlColor onCtlColorCtrl();
	CtlColor onCtlColorDlg();
	CtlColor onCtlColorError();
	CtlColor onCtlColorDlgStaticText(bool isTextEnabled);
	CtlColor onCtlColorDlgLinkText(bool isTextEnabled = true);
	// The list-box variant (NppDarkMode.cpp:754-769) needs to know whether the
	// control is an enabled list, a combo-owned list or a disabled list; the
	// reference derives it from GWL_STYLE + IsWindowEnabled + the experimental
	// flag. The port's callers pass the same three facts.
	CtlColor onCtlColorListbox(bool isComboBox, bool isEnabledControl);

	// The Win32 COLOR_3DFACE / COLOR_WINDOWTEXT / COLOR_GRAYTEXT /
	// COLOR_HOTLIGHT stand-ins the light branch of onCtlColor* returns through
	// GetSysColor. Fed by the App layer from the current NSColor system
	// colours so the light path stays appearance-correct too.
	void setSystemUISurfaceColor(COLORREF c);
	COLORREF getSystemUISurfaceColor();
	void setSystemUIColors(COLORREF windowText, COLORREF grayText, COLORREF hotLink);
	COLORREF getSystemWindowTextColor();
	COLORREF getSystemGrayTextColor();
	COLORREF getSystemHotLinkColor();
}
