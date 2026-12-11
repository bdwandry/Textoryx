// NppDarkModeSupport.mm — the macOS half of the dark-mode engine (Phase 55).
// See NppDarkModeSupport.h for the Win32 → macOS mapping table.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppDarkModeSupport.h"

#import "NppDarkMode.h"
#import "NppAppDefaults.h"   // nppAppDefaults()._tbIconInfo (the classic gate)
#import "Parameters.h"

NSNotificationName const NppDarkModeDidChangeNotification = @"NppDarkModeDidChange";
NSString *const NppDarkModeResetStyleKey = @"resetStyle";

NSColor *nppDarkModeNSColor(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h) — red in the LOW byte.
	const CGFloat r = static_cast<CGFloat>(GetRValue(c)) / 255.0;
	const CGFloat g = static_cast<CGFloat>(GetGValue(c)) / 255.0;
	const CGFloat b = static_cast<CGFloat>(GetBValue(c)) / 255.0;
	return [NSColor colorWithSRGBRed:r green:g blue:b alpha:1.0];
}

// COLORREF from an NSColor, resolved in sRGB so the round trip through the
// engine's palette is stable (the same space the SCI_ colours use).
static COLORREF nppCOLORREFFromNSColor(NSColor *color)
{
	NSColor *srgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	if (srgb == nil)
		return 0;

	CGFloat r = 0, g = 0, b = 0, a = 0;
	[srgb getRed:&r green:&g blue:&b alpha:&a];
	return RGB(static_cast<unsigned char>(lround(r * 255.0)),
	           static_cast<unsigned char>(lround(g * 255.0)),
	           static_cast<unsigned char>(lround(b * 255.0)));
}

// The system's own dark-mode flag. Windows reads
// HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize\
// AppsUseLightTheme (NppDarkMode.cpp:788-802, "dark mode is 0, light mode is
// 1"); macOS stores the same fact as the AppleInterfaceStyle global default,
// which is ABSENT in light mode and "Dark" in dark mode. Reading the default
// rather than NSApp.effectiveAppearance matters here: the port can PIN the
// appearance (the Light/Dark radios), and the follow-the-system mode must keep
// reporting what the SYSTEM says, not what the pin says.
static bool nppSystemUsesDarkMode(void)
{
	NSString *style = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleInterfaceStyle"];
	return style != nil && [style caseInsensitiveCompare:@"Dark"] == NSOrderedSame;
}

void nppDarkModeFeedSystemState(void)
{
	NppDarkMode::setSystemUsesDarkMode(nppSystemUsesDarkMode());

	// IsHighContrast() -> the accessibility "increase contrast" setting, which
	// is exactly the Windows condition the reference guards the follow-mode
	// resolution with (NppDarkMode.cpp:487).
	NppDarkMode::setHighContrast(
		NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast);

	// initAccentColor() (NppDarkMode.cpp:443-462): the Windows colorization
	// colour -> NSColor.controlAccentColor, then the reference's own
	// adjustClrLightness derivation inside setAccentColorSource.
	NSColor *accent = NSColor.controlAccentColor;
	if (accent != nil)
		NppDarkMode::setAccentColorSource(nppCOLORREFFromNSColor(accent));
	else
		NppDarkMode::resetAccentColorSource();

	// The GetSysColor stand-ins the light branch of onCtlColor* answers with
	// (COLOR_3DFACE / COLOR_WINDOWTEXT / COLOR_GRAYTEXT / COLOR_HOTLIGHT). The
	// port's LIGHT theme is the Windows palette everywhere — every dialog
	// surface ported so far paints #F0F0F0/#F5F5F5 faces with the Windows text
	// greys — so the light branch feeds the same Windows values rather than
	// AppKit's, which is both the 1:1 answer and independent of which
	// appearance happens to be current. COLOR_HOTLIGHT is #0066CC.
	NppDarkMode::setSystemUISurfaceColor(HEXRGB(0xF0F0F0));
	NppDarkMode::setSystemUIColors(HEXRGB(0x000000), HEXRGB(0x6D6D6D), HEXRGB(0x0066CC));
}

void nppDarkModeHandleSettingChange(BOOL isFromButton)
{
	nppDarkModeFeedSystemState();
	NppDarkMode::handleSettingChange(isFromButton != NO);
}

void nppDarkModeApplyAppearance(void)
{
	// The three states the page's top radio group means
	// (preferenceDlg.cpp:2706-2721): Follow -> track the system, Dark -> dark,
	// Light -> light. `nil` is AppKit's "track the system".
	NSAppearance *appearance = nil;
	if (!NppDarkMode::isWindowsModeEnabled())
	{
		appearance = [NSAppearance appearanceNamed:NppDarkMode::isEnabled()
			? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
	}

	[NSApp setAppearance:appearance];

	// The reference's setDarkMode() records the applied state
	// (g_darkModeEnabled), which isExperimentalActive() answers with; the
	// engine already keeps it in step, but the follow-mode path resolves the
	// enable flag from the OS here, so record the truth after applying.
	NppDarkMode::setDarkMode(NppDarkMode::isEnabled());
}

void nppDarkModeBoot(void)
{
	nppDarkModeFeedSystemState();
	NppDarkMode::initDarkMode();
	nppDarkModeApplyAppearance();
}

BOOL nppDarkModeRefresh(BOOL forceRefresh)
{
	nppDarkModeFeedSystemState();

	// NppDarkMode::refreshDarkMode's answer (NppDarkMode.cpp:506-529): refresh
	// when the enable flag flipped or the caller forced it.
	if (!NppDarkMode::refreshDarkMode(forceRefresh != NO))
		return NO;

	nppDarkModeApplyAppearance();

	// Notepad_plus::refreshDarkMode(resetStyle) — the fan-out the reference
	// does with 20 ::SendMessage calls runs as one notification, carrying the
	// message's wParam (NppDarkMode.cpp:528 answers !forceRefresh).
	[[NSNotificationCenter defaultCenter] postNotificationName:NppDarkModeDidChangeNotification
	                                                      object:nil
	                                                    userInfo:@{
		NppDarkModeResetStyleKey: @(forceRefresh ? NO : YES)
	}];
	return YES;
}

NSString *nppDarkModeAppearanceSummary(void)
{
	NSString *appearance = @"system";
	if (!NppDarkMode::isWindowsModeEnabled())
		appearance = NppDarkMode::isEnabled() ? @"darkAqua" : @"aqua";

	return [NSString stringWithFormat:@"appearance=%@ enabled=%d tone=%d follow=%d",
		appearance,
		NppDarkMode::isEnabled() ? 1 : 0,
		static_cast<int>(NppDarkMode::getDarkTone()),
		NppDarkMode::isWindowsModeEnabled() ? 1 : 0];
}

NSString *nppTreeViewImageSuffix(void)
{
	// TreeView::getImageIds (TreeView.cpp:379-407): a TB_STANDARD toolbar means
	// "classic" whatever the style says, and the classic style answers the
	// standard ids too. The port names the three sets
	// `name` / `name-dark` / `name-light`, so the answer is a suffix.
	if (nppAppDefaults()._tbIconInfo._tbIconSet == TB_STANDARD)
		return @"";

	switch (NppDarkMode::getTreeViewStyle())
	{
		case NppDarkMode::TreeViewStyle::light:  return @"-light";
		case NppDarkMode::TreeViewStyle::dark:   return @"-dark";
		case NppDarkMode::TreeViewStyle::classic:
		default:                                 return @"";
	}
}

NSImage *nppTreeViewImage(NSString *baseName)
{
	// loadIcon() failing leaves the previous image list in place in the
	// reference (TreeView.cpp:349-352 returns false); a missing themed asset
	// must never blank a row, so fall back through light to standard.
	NSString *suffixed = [baseName stringByAppendingString:nppTreeViewImageSuffix()];
	NSImage *img = [NSImage imageNamed:suffixed];
	if (img == nil && suffixed.length != baseName.length)
		img = [NSImage imageNamed:[baseName stringByAppendingString:@"-light"]];
	if (img == nil)
		img = [NSImage imageNamed:baseName];
	return img;
}

NSString *nppPanelToolbarArt(NSString *baseName)
{
	return NppDarkMode::isEnabled() ? [baseName stringByAppendingString:@"-dark"]
	                                : baseName;
}

NSImage *nppPanelIcon(NSString *baseName)
{
	NSString *suffix = @"";
	if (nppAppDefaults()._tbIconInfo._tbIconSet != TB_STANDARD)
		suffix = NppDarkMode::isEnabled() ? @"-dark" : @"-light";

	NSImage *img = [NSImage imageNamed:[baseName stringByAppendingString:suffix]];
	return img ?: [NSImage imageNamed:baseName];
}
