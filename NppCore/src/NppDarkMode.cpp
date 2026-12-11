// NppDarkMode.cpp — the portable half of the Windows dark-mode engine
// (Phase 55), from PowerEditor/src/NppDarkMode.cpp (Windows reference,
// GPL-3.0, Copyright (c) 2021 adzm / Adam D. Walling).
//
// Every palette value, tone offset, colour formula, option transition and
// per-theme icon default below is a line-for-line port. The Win32 rendering
// half of the reference file (the ~4500 lines of SetWindowSubclass/uxtheme
// ordinal/DwmSetWindowAttribute/WM_CTLCOLOR plumbing) is not ported because
// AppKit already owns that job — see the header's mapping table and
// docs/PLATFORM_MAPPING.md.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#include "NppDarkMode.h"

#include <cmath>

#include "Parameters.h"

namespace NppDarkMode
{
	// ---------------------------------------------------------------------
	// The palettes (NppDarkMode.cpp:213-334) — verbatim, including the fact
	// that only the black base is literal and the six tones are per-channel
	// arithmetic on it. errorBackground, text, darkerText, disabledText and
	// linkText are deliberately NOT offset; edge gets an extra 0x1C1C1C lift
	// the other channels do not.
	// ---------------------------------------------------------------------

	// black (default)
	static constexpr Colors darkColors{
		HEXRGB(0x202020),   // background
		HEXRGB(0x383838),   // softerBackground
		HEXRGB(0x454545),   // hotBackground
		HEXRGB(0x202020),   // pureBackground
		HEXRGB(0xB00000),   // errorBackground
		HEXRGB(0xE0E0E0),   // textColor
		HEXRGB(0xC0C0C0),   // darkerTextColor
		HEXRGB(0x808080),   // disabledTextColor
		HEXRGB(0xFFFF00),   // linkTextColor
		HEXRGB(0x646464),   // edgeColor
		HEXRGB(0x9B9B9B),   // hotEdgeColor
		HEXRGB(0x484848)    // disabledEdgeColor
	};

	static constexpr int offsetEdge = HEXRGB(0x1C1C1C);

	// red tone
	static constexpr int offsetRed = HEXRGB(0x100000);
	static constexpr Colors darkRedColors{
		darkColors.background + offsetRed,
		darkColors.softerBackground + offsetRed,
		darkColors.hotBackground + offsetRed,
		darkColors.pureBackground + offsetRed,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetRed,
		darkColors.hotEdge + offsetRed,
		darkColors.disabledEdge + offsetRed
	};

	// green tone
	static constexpr int offsetGreen = HEXRGB(0x001000);
	static constexpr Colors darkGreenColors{
		darkColors.background + offsetGreen,
		darkColors.softerBackground + offsetGreen,
		darkColors.hotBackground + offsetGreen,
		darkColors.pureBackground + offsetGreen,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetGreen,
		darkColors.hotEdge + offsetGreen,
		darkColors.disabledEdge + offsetGreen
	};

	// blue tone
	static constexpr int offsetBlue = HEXRGB(0x000020);
	static constexpr Colors darkBlueColors{
		darkColors.background + offsetBlue,
		darkColors.softerBackground + offsetBlue,
		darkColors.hotBackground + offsetBlue,
		darkColors.pureBackground + offsetBlue,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetBlue,
		darkColors.hotEdge + offsetBlue,
		darkColors.disabledEdge + offsetBlue
	};

	// purple tone
	static constexpr int offsetPurple = HEXRGB(0x100020);
	static constexpr Colors darkPurpleColors{
		darkColors.background + offsetPurple,
		darkColors.softerBackground + offsetPurple,
		darkColors.hotBackground + offsetPurple,
		darkColors.pureBackground + offsetPurple,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetPurple,
		darkColors.hotEdge + offsetPurple,
		darkColors.disabledEdge + offsetPurple
	};

	// cyan tone
	static constexpr int offsetCyan = HEXRGB(0x001020);
	static constexpr Colors darkCyanColors{
		darkColors.background + offsetCyan,
		darkColors.softerBackground + offsetCyan,
		darkColors.hotBackground + offsetCyan,
		darkColors.pureBackground + offsetCyan,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetCyan,
		darkColors.hotEdge + offsetCyan,
		darkColors.disabledEdge + offsetCyan
	};

	// olive tone
	static constexpr int offsetOlive = HEXRGB(0x101000);
	static constexpr Colors darkOliveColors{
		darkColors.background + offsetOlive,
		darkColors.softerBackground + offsetOlive,
		darkColors.hotBackground + offsetOlive,
		darkColors.pureBackground + offsetOlive,
		darkColors.errorBackground,
		darkColors.text,
		darkColors.darkerText,
		darkColors.disabledText,
		darkColors.linkText,
		darkColors.edge + offsetEdge + offsetOlive,
		darkColors.hotEdge + offsetOlive,
		darkColors.disabledEdge + offsetOlive
	};

	// customized
	static Colors darkCustomizedColors{ darkColors };

	static ColorTone g_colorToneChoice = blackTone;

	// NppDarkMode.cpp:338-341 — verbatim.
	void setDarkTone(ColorTone colorToneChoice)
	{
		g_colorToneChoice = colorToneChoice;
	}

	ColorTone getDarkTone()
	{
		return g_colorToneChoice;
	}

	// NppDarkMode.cpp:343-361 — the reference's Theme bundles the palette with
	// the GDI brushes and pens built from it. macOS has no GDI objects, so the
	// port's Theme is the palette alone: consumers build their NSColor/NSPen
	// equivalents at paint time from getThemeColors().
	struct Theme
	{
		Colors _colors;

		explicit Theme(const Colors& colors)
			: _colors(colors)
		{}

		void change(const Colors& colors)
		{
			_colors = colors;
		}
	};

	static Theme tDefault(darkColors);
	static Theme tR(darkRedColors);
	static Theme tG(darkGreenColors);
	static Theme tB(darkBlueColors);
	static Theme tP(darkPurpleColors);
	static Theme tC(darkCyanColors);
	static Theme tO(darkOliveColors);

	static Theme tCustom(darkCustomizedColors);

	// NppDarkMode.cpp:371-399 — verbatim (customizedTone AND blackTone AND the
	// default all fall to tDefault, which is why black and Customized share a
	// palette until the user edits one).
	static Theme& getTheme()
	{
		switch (g_colorToneChoice)
		{
			case redTone:
				return tR;

			case greenTone:
				return tG;

			case blueTone:
				return tB;

			case purpleTone:
				return tP;

			case cyanTone:
				return tC;

			case oliveTone:
				return tO;

			case customizedTone:
				return tCustom;

			default:
				return tDefault;
		}
	}

	// The reference's free-standing AdvancedOptions struct (Parameters.h:685)
	// is the port's nested NppGUI::DarkMode::AdvOptions (Phase 38 kept the
	// nesting Phase 38 introduced). Same fields, same order.
	using AdvOptions = NppGUI::DarkMode::AdvOptions;

	static Options _options;			// actual runtime options
	static AdvOptions g_advOptions;

	// The reference's g_darkModeEnabled (DarkMode.h's process-wide flag, set by
	// SetDarkMode and refreshed by handleSettingChange).
	static bool g_darkModeEnabled = false;

	static bool g_isAtLeastWindows10 = false;

	// NppDarkMode.cpp:401-412 — verbatim, including the two side effects: the
	// tone choice and the custom palette are re-seeded from the config on
	// every read, which is what makes the page's live apply work.
	Options configuredOptions()
	{
		const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		Options opt;
		opt.enable = nppGui._darkmode._isEnabled;
		opt.enablePlugin = nppGui._darkmode._isEnabledPlugin;

		g_colorToneChoice = nppGui._darkmode._colorTone;
		tCustom.change(nppGui._darkmode._customColors);

		return opt;
	}

	static COLORREF cAccentDark = g_cDefaultSecondaryDark;
	static COLORREF cAccentLight = g_cDefaultSecondaryLight;

	// NppDarkMode.cpp:423-441 — verbatim. NOTE the Win32 argument order:
	// ColorRGBToHLS(rgb, &hue, &luminance, &saturation) and
	// ColorHLSToRGB(hue, luminance, saturation), so `l` is the luminance and
	// `s` the saturation here too.
	COLORREF adjustClrLightness(COLORREF clr, bool useDark)
	{
		int h = 0;
		int s = 0;
		int l = 0;
		nppColorRGBToHLS(clr, &h, &l, &s);

		constexpr double lightnessThreshold = 50.0 - 3.0;
		if (NppDarkMode::calculatePerceivedLightness(clr) < lightnessThreshold)
		{
			s -= 20;
			l += 50;
			return useDark ? nppColorHLSToRGB(h, l, s) : clr;
		}
		else
		{
			s += 20;
			l -= 50;
			return useDark ? clr : nppColorHLSToRGB(h, l, s);
		}
	}

	// NppDarkMode.cpp:443-462 — the reference pulls the Windows colorization
	// colour out of DwmGetColorizationColor, derives the two accent colours
	// with adjustClrLightness and falls back to the g_cDefaultSecondary pair
	// when the call fails. The port's accent source is
	// NSColor.controlAccentColor, which the App layer hands over through
	// setAccentColorSource() (Tier-3 substitute, PLATFORM_MAPPING); 0 means
	// "no source", i.e. the reference's failure path. Keeping the source here
	// (instead of the source read itself) is what lets initDarkMode() re-run
	// the derivation the way the reference's initAccentColor() does, rather
	// than wiping the accent back to the defaults on every re-init.
	static COLORREF g_accentSource = 0;

	static void initAccentColor()
	{
		if (g_accentSource != 0)
		{
			cAccentDark = NppDarkMode::adjustClrLightness(g_accentSource, true);
			cAccentLight = NppDarkMode::adjustClrLightness(g_accentSource, false);
			return;
		}

		cAccentDark = g_cDefaultSecondaryDark;
		cAccentLight = g_cDefaultSecondaryLight;
	}

	void setAccentColorSource(COLORREF accent)
	{
		g_accentSource = accent;
		initAccentColor();
	}

	void resetAccentColorSource()
	{
		g_accentSource = 0;
		initAccentColor();
	}

	// The follow-the-OS pair. Windows reads
	// HKCU\...\Themes\Personalize\AppsUseLightTheme (isDarkModeReg); macOS
	// reports it through NSApp.effectiveAppearance, which the App layer polls
	// at init and on every NSApp appearance change.
	static bool g_systemUsesDarkMode = false;
	static bool g_isHighContrast = false;

	void setSystemUsesDarkMode(bool dark) { g_systemUsesDarkMode = dark; }
	bool systemUsesDarkMode() { return g_systemUsesDarkMode; }
	void setHighContrast(bool highContrast) { g_isHighContrast = highContrast; }
	bool isHighContrast() { return g_isHighContrast; }

	// The Win32 GetSysColor stand-ins the light branch of onCtlColor* uses.
	static COLORREF g_sysSurfaceColor = HEXRGB(0xF0F0F0); // COLOR_3DFACE
	static COLORREF g_sysWindowText = HEXRGB(0x000000);   // COLOR_WINDOWTEXT
	static COLORREF g_sysGrayText = HEXRGB(0x6D6D6D);     // COLOR_GRAYTEXT
	static COLORREF g_sysHotLink = HEXRGB(0x0066CC);      // COLOR_HOTLIGHT #0066CC

	void setSystemUISurfaceColor(COLORREF c) { g_sysSurfaceColor = c; }
	COLORREF getSystemUISurfaceColor() { return g_sysSurfaceColor; }
	void setSystemUIColors(COLORREF windowText, COLORREF grayText, COLORREF hotLink)
	{
		g_sysWindowText = windowText;
		g_sysGrayText = grayText;
		g_sysHotLink = hotLink;
	}
	COLORREF getSystemWindowTextColor() { return g_sysWindowText; }
	COLORREF getSystemGrayTextColor() { return g_sysGrayText; }
	COLORREF getSystemHotLinkColor() { return g_sysHotLink; }

	// ---------------------------------------------------------------------
	// init + refresh (NppDarkMode.cpp:466-531)
	// ---------------------------------------------------------------------

	// The Windows body also: calls initExperimentalDarkMode() (the undocumented
	// uxtheme ordinals — Tier-1, nothing to call), probes ntdll for
	// wine_get_version (g_isWine, which only gates Win32 workarounds), and
	// forces enableWindowsMode off below Windows 10. macOS has supported a
	// dark appearance since 10.14 and needs no opt-in, so isWindows10() is
	// true and that dead branch is kept for shape.
	void initDarkMode()
	{
		_options = configuredOptions();

		initAdvancedOptions();
		initAccentColor();

		g_isAtLeastWindows10 = NppDarkMode::isWindows10();

		if (!g_isAtLeastWindows10)
		{
			g_advOptions._enableWindowsMode = false;
		}
		else if (NppDarkMode::isWindowsModeEnabled())
		{
			NppParameters& nppParam = NppParameters::getInstance();
			NppGUI& nppGUI = nppParam.getNppGUI();
			// Windows: NppDarkMode::isDarkModeReg() && !IsHighContrast()
			nppGUI._darkmode._isEnabled = NppDarkMode::systemUsesDarkMode() && !NppDarkMode::isHighContrast();
			_options.enable = nppGUI._darkmode._isEnabled;
		}

		// NppDarkMode.cpp:501 — setDarkMode(_options.enable, true). The engine
		// records the flag; the App layer's nppDarkModeApplyAppearance() does
		// the real work ([NSApp setAppearance:] — nil = follow the system,
		// Aqua, Dark Aqua).
		setDarkMode(_options.enable);
	}

	// NppDarkMode.cpp:506-529 — verbatim except that the
	// ::SendMessage(hwndRoot, NPPM_INTERNAL_REFRESHDARKMODE, …) tail is the
	// caller's job: this returns the reference's `supportedChanged ||
	// forceRefresh` answer and the dispatcher runs the
	// Notepad_plus::refreshDarkMode fan-out.
	bool refreshDarkMode(bool forceRefresh)
	{
		bool supportedChanged = false;

		auto config = configuredOptions();

		if (_options.enable != config.enable)
		{
			supportedChanged = true;
			_options.enable = config.enable;
			// NppDarkMode.cpp:517 — setDarkMode(_options.enable,
			// _options.enable); the App layer re-applies the NSAppearance from
			// the caller that acts on this return value.
			setDarkMode(_options.enable);
		}

		// other options not supported to change at runtime currently

		if (!supportedChanged && !forceRefresh)
		{
			// nothing to refresh, changes were not supported.
			return false;
		}

		return true;
	}

	// ---------------------------------------------------------------------
	// the option getters (NppDarkMode.cpp:533-566)
	// ---------------------------------------------------------------------

	bool isEnabled()
	{
		return _options.enable;
	}

	bool isEnabledForPlugins()
	{
		return _options.enablePlugin;
	}

	void setDarkMode(bool useDark)
	{
		g_darkModeEnabled = useDark;
	}

	// NppDarkMode.cpp:772-786 — verbatim. The reference's comment notes
	// ShouldAppsUseDarkMode() is unreliable from Windows 10 1903+, so it reads
	// the registry instead; the macOS reading of the same fact is the
	// AppleInterfaceStyle global default, which the App layer feeds into
	// systemUsesDarkMode().
	void handleSettingChange(bool isFromBtn)
	{
		if (!NppDarkMode::isExperimentalSupported())
		{
			return;
		}

		// Windows gates on IsColorSchemeChangeMessage(lParam) || isFromBtn;
		// the port's only caller IS a colour-scheme change or the button.
		if (isFromBtn)
		{
			g_darkModeEnabled = NppDarkMode::systemUsesDarkMode() && !NppDarkMode::isHighContrast();
		}
	}

	// The "is this OS new enough / is the hack live" gates. macOS has had a
	// real dark appearance since 10.14 and needs no opt-in, so the support
	// gate is always true (PLATFORM_MAPPING); the active gate is the state
	// above.
	bool isExperimentalActive()
	{
		return g_darkModeEnabled;
	}

	bool isExperimentalSupported()
	{
		return true;
	}

	bool isWindows10()
	{
		return true;
	}

	bool isWindows11()
	{
		return true;
	}

	bool isWindowsModeEnabled()
	{
		return g_advOptions._enableWindowsMode;
	}

	void setWindowsMode(bool enable)
	{
		g_advOptions._enableWindowsMode = enable;
	}

	// NppDarkMode.cpp:569-580 — verbatim.
	void setThemeName(const std::wstring& newThemeName)
	{
		if (NppDarkMode::isEnabled())
			g_advOptions._darkDefaults._xmlFileName = newThemeName;
		else
			g_advOptions._lightDefaults._xmlFileName = newThemeName;
	}

	std::wstring getThemeName()
	{
		auto& theme = NppDarkMode::isEnabled() ? g_advOptions._darkDefaults._xmlFileName : g_advOptions._lightDefaults._xmlFileName;
		return (theme == L"stylers.xml") ? L"" : theme;
	}

	// ---------------------------------------------------------------------
	// the per-theme toolbar / tab-bar defaults (NppDarkMode.cpp:582-680) —
	// the mirrors Phase 53 left behind. Verbatim.
	// ---------------------------------------------------------------------

	TbIconInfo getToolbarIconInfo(bool useDark)
	{
		auto& toolbarInfo = useDark ? g_advOptions._darkDefaults._tbIconInfo
			: g_advOptions._lightDefaults._tbIconInfo;

		if (toolbarInfo._tbCustomColor == 0)
			toolbarInfo._tbCustomColor = NppDarkMode::getAccentColor(useDark);

		return toolbarInfo;
	}

	TbIconInfo getToolbarIconInfo()
	{
		return NppDarkMode::getToolbarIconInfo(NppDarkMode::isEnabled());
	}

	void setToolbarIconSet(int state2Set, bool useDark)
	{
		if (useDark)
			g_advOptions._darkDefaults._tbIconInfo._tbIconSet = static_cast<toolBarStatusType>(state2Set);
		else
			g_advOptions._lightDefaults._tbIconInfo._tbIconSet = static_cast<toolBarStatusType>(state2Set);
	}

	void setToolbarIconSet(int state2Set)
	{
		NppDarkMode::setToolbarIconSet(state2Set, NppDarkMode::isEnabled());
	}

	void setToolbarFluentColor(FluentColor color2Set, bool useDark)
	{
		if (useDark)
			g_advOptions._darkDefaults._tbIconInfo._tbColor = color2Set;
		else
			g_advOptions._lightDefaults._tbIconInfo._tbColor = color2Set;
	}

	void setToolbarFluentColor(FluentColor color2Set)
	{
		NppDarkMode::setToolbarFluentColor(color2Set, NppDarkMode::isEnabled());
	}

	void setToolbarFluentMonochrome(bool setMonochrome, bool useDark)
	{
		if (useDark)
			g_advOptions._darkDefaults._tbIconInfo._tbUseMono = setMonochrome;
		else
			g_advOptions._lightDefaults._tbIconInfo._tbUseMono = setMonochrome;
	}

	void setToolbarFluentMonochrome(bool setMonochrome)
	{
		NppDarkMode::setToolbarFluentMonochrome(setMonochrome, NppDarkMode::isEnabled());
	}

	void setToolbarFluentCustomColor(COLORREF color, bool useDark)
	{
		if (useDark)
			g_advOptions._darkDefaults._tbIconInfo._tbCustomColor = color;
		else
			g_advOptions._lightDefaults._tbIconInfo._tbCustomColor = color;
	}

	void setToolbarFluentCustomColor(COLORREF color)
	{
		NppDarkMode::setToolbarFluentCustomColor(color, NppDarkMode::isEnabled());
	}

	// The tab icon set keeps the reference's asymmetric encoding: turning the
	// Alt-icons box OFF means 2 in the dark theme and 0 in the light one.
	void setTabIconSet(bool useAltIcons, bool useDark)
	{
		if (useDark)
			g_advOptions._darkDefaults._tabIconSet = useAltIcons ? 1 : 2;
		else
			g_advOptions._lightDefaults._tabIconSet = useAltIcons ? 1 : 0;
	}

	int getTabIconSet(bool useDark)
	{
		return useDark ? g_advOptions._darkDefaults._tabIconSet : g_advOptions._lightDefaults._tabIconSet;
	}

	bool useTabTheme()
	{
		return NppDarkMode::isEnabled() ? g_advOptions._darkDefaults._tabUseTheme : g_advOptions._lightDefaults._tabUseTheme;
	}

	void initAdvancedOptions()
	{
		const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		g_advOptions = nppGui._darkmode._advOptions;
	}

	// NppDarkMode.cpp:668-674 — the config writer calls this first so the
	// chapter persists the live runtime copy.
	void setAdvancedOptions()
	{
		NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
		auto& advOpt = nppGui._darkmode._advOptions;

		advOpt = g_advOptions;
	}

	// ---------------------------------------------------------------------
	// the colour maths (NppDarkMode.cpp:691-729) — verbatim
	// ---------------------------------------------------------------------

	COLORREF invertLightness(COLORREF c)
	{
		int h = 0;
		int s = 0;
		int l = 0;
		nppColorRGBToHLS(c, &h, &l, &s);

		l = 240 - l;

		COLORREF invert_c = nppColorHLSToRGB(h, l, s);

		return invert_c;
	}

	// adapted from https://stackoverflow.com/a/56678483
	double calculatePerceivedLightness(COLORREF c)
	{
		auto linearValue = [](double colorChannel) -> double
		{
			colorChannel /= 255.0;
			if (colorChannel <= 0.04045)
				return colorChannel / 12.92;
			return std::pow(((colorChannel + 0.055) / 1.055), 2.4);
		};

		double r = linearValue(static_cast<double>(GetRValue(c)));
		double g = linearValue(static_cast<double>(GetGValue(c)));
		double b = linearValue(static_cast<double>(GetBValue(c)));

		double luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;

		double lightness = (luminance <= 216.0 / 24389.0) ? (luminance * 24389.0 / 27.0) : (std::pow(luminance, (1.0 / 3.0)) * 116.0 - 16.0);
		return lightness;
	}

	COLORREF getAccentColor(bool useDark)
	{
		return useDark ? cAccentDark : cAccentLight;
	}

	COLORREF getAccentColor()
	{
		return getAccentColor(NppDarkMode::isEnabled());
	}

	// ---------------------------------------------------------------------
	// the palette accessors (NppDarkMode.cpp:741-853) — verbatim. The setter
	// reads the CURRENT theme, patches one field and changes that theme in
	// place, so editing a Customized colour mutates tCustom only.
	// ---------------------------------------------------------------------

	COLORREF getBackgroundColor()         { return getTheme()._colors.background; }
	COLORREF getCtrlBackgroundColor()     { return getTheme()._colors.softerBackground; }
	COLORREF getHotBackgroundColor()      { return getTheme()._colors.hotBackground; }
	COLORREF getDlgBackgroundColor()      { return getTheme()._colors.pureBackground; }
	COLORREF getErrorBackgroundColor()    { return getTheme()._colors.errorBackground; }
	COLORREF getTextColor()               { return getTheme()._colors.text; }
	COLORREF getDarkerTextColor()         { return getTheme()._colors.darkerText; }
	COLORREF getDisabledTextColor()       { return getTheme()._colors.disabledText; }
	COLORREF getLinkTextColor()           { return getTheme()._colors.linkText; }
	COLORREF getEdgeColor()               { return getTheme()._colors.edge; }
	COLORREF getHotEdgeColor()            { return getTheme()._colors.hotEdge; }
	COLORREF getDisabledEdgeColor()       { return getTheme()._colors.disabledEdge; }

	Colors getThemeColors()               { return getTheme()._colors; }

#define NPP_DARKMODE_SETTER(name, field) \
	void name(COLORREF c) \
	{ \
		Colors clrs = getTheme()._colors; \
		clrs.field = c; \
		getTheme().change(clrs); \
	}

	NPP_DARKMODE_SETTER(setBackgroundColor, background)
	NPP_DARKMODE_SETTER(setCtrlBackgroundColor, softerBackground)
	NPP_DARKMODE_SETTER(setHotBackgroundColor, hotBackground)
	NPP_DARKMODE_SETTER(setDlgBackgroundColor, pureBackground)
	NPP_DARKMODE_SETTER(setErrorBackgroundColor, errorBackground)
	NPP_DARKMODE_SETTER(setTextColor, text)
	NPP_DARKMODE_SETTER(setDarkerTextColor, darkerText)
	NPP_DARKMODE_SETTER(setDisabledTextColor, disabledText)
	NPP_DARKMODE_SETTER(setLinkTextColor, linkText)
	NPP_DARKMODE_SETTER(setEdgeColor, edge)
	NPP_DARKMODE_SETTER(setHotEdgeColor, hotEdge)
	NPP_DARKMODE_SETTER(setDisabledEdgeColor, disabledEdge)

#undef NPP_DARKMODE_SETTER

	// NppDarkMode.cpp:855-881 — verbatim: customizedTone, blackTone and the
	// default all return the BLACK palette, which is why picking "Customized"
	// starts from black.
	Colors getDarkModeDefaultColors(ColorTone colorTone)
	{
		switch (colorTone)
		{
			case NppDarkMode::ColorTone::redTone:
				return darkRedColors;

			case NppDarkMode::ColorTone::greenTone:
				return darkGreenColors;

			case NppDarkMode::ColorTone::blueTone:
				return darkBlueColors;

			case NppDarkMode::ColorTone::purpleTone:
				return darkPurpleColors;

			case NppDarkMode::ColorTone::cyanTone:
				return darkCyanColors;

			case NppDarkMode::ColorTone::oliveTone:
				return darkOliveColors;

			case NppDarkMode::ColorTone::customizedTone:
			case NppDarkMode::ColorTone::blackTone:
			default:
				return darkColors;
		}
	}

	void changeCustomTheme(const Colors& colors)
	{
		tCustom.change(colors);
	}

	// ---------------------------------------------------------------------
	// the tree-view style (NppDarkMode.cpp:4342-4380) — verbatim. The style is
	// derived from the EDITOR background's perceived lightness, not from the
	// dark-mode flag: a user can put a light theme on a dark Notepad++.
	// ---------------------------------------------------------------------

	static TreeViewStyle g_treeViewStylePrev = TreeViewStyle::classic;
	static TreeViewStyle g_treeViewStyle = TreeViewStyle::classic;
	static COLORREF g_treeViewBg = NppParameters::getInstance().getCurrentDefaultBgColor();
	static double g_lightnessTreeView = 50.0;

	void calculateTreeViewStyle()
	{
		constexpr double g_middleGrayRange = 2.0;

		COLORREF bgColor = NppParameters::getInstance().getCurrentDefaultBgColor();

		if (g_treeViewBg != bgColor || g_lightnessTreeView == 50.0)
		{
			g_lightnessTreeView = calculatePerceivedLightness(bgColor);
			g_treeViewBg = bgColor;
		}

		if (g_lightnessTreeView < (50.0 - g_middleGrayRange))
		{
			g_treeViewStyle = TreeViewStyle::dark;
		}
		else if (g_lightnessTreeView > (50.0 + g_middleGrayRange))
		{
			g_treeViewStyle = TreeViewStyle::light;
		}
		else
		{
			g_treeViewStyle = TreeViewStyle::classic;
		}
	}

	void updateTreeViewStylePrev()
	{
		g_treeViewStylePrev = g_treeViewStyle;
	}

	TreeViewStyle getTreeViewStyle()
	{
		return g_treeViewStyle;
	}

	TreeViewStyle getTreeViewStylePrev()
	{
		return g_treeViewStylePrev;
	}

	bool isThemeDark()
	{
		return g_treeViewStyle == TreeViewStyle::dark;
	}

	// ---------------------------------------------------------------------
	// the WM_CTLCOLOR* family (NppDarkMode.cpp:1046-1160) — the branch logic
	// verbatim, the HDC answer replaced by the CtlColor triple.
	// ---------------------------------------------------------------------

	CtlColor onCtlColor()
	{
		if (!NppDarkMode::isEnabled())
		{
			return CtlColor{};
		}

		return CtlColor{ true, NppDarkMode::getTextColor(), NppDarkMode::getBackgroundColor() };
	}

	CtlColor onCtlColorCtrl()
	{
		if (!NppDarkMode::isEnabled())
		{
			return CtlColor{};
		}

		return CtlColor{ true, NppDarkMode::getTextColor(), NppDarkMode::getCtrlBackgroundColor() };
	}

	CtlColor onCtlColorDlg()
	{
		if (!NppDarkMode::isEnabled())
		{
			return CtlColor{};
		}

		return CtlColor{ true, NppDarkMode::getTextColor(), NppDarkMode::getDlgBackgroundColor() };
	}

	CtlColor onCtlColorError()
	{
		if (!NppDarkMode::isEnabled())
		{
			return CtlColor{};
		}

		return CtlColor{ true, NppDarkMode::getTextColor(), NppDarkMode::getErrorBackgroundColor() };
	}

	CtlColor onCtlColorDlgStaticText(bool isTextEnabled)
	{
		if (!NppDarkMode::isEnabled())
		{
			// ::GetSysColor(isTextEnabled ? COLOR_WINDOWTEXT : COLOR_GRAYTEXT)
			// — handled=NO means "text colour only, keep the surface".
			return CtlColor{ false, isTextEnabled ? g_sysWindowText : g_sysGrayText, 0 };
		}

		return CtlColor{ true,
			isTextEnabled ? NppDarkMode::getTextColor() : NppDarkMode::getDisabledTextColor(),
			NppDarkMode::getDlgBackgroundColor() };
	}

	CtlColor onCtlColorDlgLinkText(bool isTextEnabled)
	{
		if (!NppDarkMode::isEnabled())
		{
			// ::GetSysColor(isTextEnabled ? COLOR_HOTLIGHT : COLOR_GRAYTEXT)
			return CtlColor{ false, isTextEnabled ? g_sysHotLink : g_sysGrayText, 0 };
		}

		return CtlColor{ true,
			isTextEnabled ? NppDarkMode::getLinkTextColor() : NppDarkMode::getDisabledTextColor(),
			NppDarkMode::getDlgBackgroundColor() };
	}

	// NppDarkMode.cpp:754-769 — verbatim, with the GWL_STYLE / IsWindowEnabled
	// probes turned into the two facts the caller already knows.
	CtlColor onCtlColorListbox(bool isComboBox, bool isEnabledControl)
	{
		if ((!isComboBox || !NppDarkMode::isExperimentalActive()))
		{
			if (isEnabledControl)
				return NppDarkMode::onCtlColorCtrl();
			return NppDarkMode::onCtlColorDlg();
		}
		return NppDarkMode::onCtlColor();
	}
}
