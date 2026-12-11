// NppDpiManager.h — port of PowerEditor/src/dpiManagerV2.h/.cpp (8.991).
//
// The Windows model: every chrome metric is authored at USER_DEFAULT_SCREEN_DPI
// (96) and scaled per-window through MulDiv(value, dpi, 96); font heights are
// LOGFONT device units = -MulDiv(pt, dpi, 72); the Accessibility
// TextScaleFactor registry value scales fonts on top of DPI.
//
// macOS mapping (Tier-3, documented): AppKit works in resolution-independent
// points and @2x/@3x assets, so the system DPI is always the 96 baseline —
// `setDpiWithSystem()` therefore pins 96 and the whole surface stays live as
// the scaling seam the ported code calls through (exactly like the reference's
// `_dpiManager.scale(...)` call sites). A future user-facing scale preference
// (Preferences, Phase 51+) just drives setDpi(). `getTextScaleFactor()` has no
// macOS registry — it returns the 100 default through the same seam.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

namespace nppdpi
{

// USER_DEFAULT_SCREEN_DPI (wingdi.h)
inline constexpr unsigned kDefaultScreenDpi = 96;

// Windows MulDiv: (nNumber * nNumerator) / nDenominator, rounded to the
// nearest integer (ties away from zero for the signed inputs used here).
int mulDivRounded(int number, int numerator, int denominator);

// DPIManagerV2::scale/unscale/scaleFont statics (dpiManagerV2.h:91-121).
inline int scale(int x, unsigned toDpi, unsigned fromDpi) { return mulDivRounded(x, static_cast<int>(toDpi), static_cast<int>(fromDpi)); }
inline int scale(int x, unsigned dpi) { return scale(x, dpi, kDefaultScreenDpi); }
inline int unscale(int x, unsigned dpi) { return scale(x, kDefaultScreenDpi, dpi); }
inline int scaleFont(int pt, unsigned dpi) { return -scale(pt, dpi, 72); }

// DPIManagerV2::scaleFontForFactor (dpiManagerV2.h:152-158)
inline int scaleFontForFactor(int pt, unsigned textScaleFactor, unsigned defaultFactor = 100)
{
	return scale(pt, textScaleFactor, defaultFactor);
}

// DPIManagerV2::getTextScaleFactor (dpiManagerV2.cpp:261-274) — HKCU
// Software\Microsoft\Accessibility\TextScaleFactor; no macOS equivalent → 100.
unsigned getTextScaleFactor();

} // namespace nppdpi

class NppDpiManager
{
public:
	// DPIManagerV2::FontType (dpiManagerV2.h:47) — NONCLIENTMETRICS members.
	enum class FontType { menu, status, message, caption, smcaption };

	NppDpiManager() { setDpiWithSystem(); }

	void setDpiWithSystem() { _dpi = nppdpi::kDefaultScreenDpi; }   // see header note
	void setDpi(unsigned newDpi) { _dpi = newDpi; }
	unsigned getDpi() const { return _dpi; }

	int scale(int x) const { return nppdpi::scale(x, _dpi); }
	int unscale(int x) const { return nppdpi::unscale(x, _dpi); }
	int scaleFont(int pt) const { return nppdpi::scaleFont(pt, _dpi); }

	// getDefaultGUIFontForDpi (dpiManagerV2.cpp:195-240) — the
	// NONCLIENTMETRICS font heights at 96 dpi, scaled: Segoe UI 9pt menus /
	// status / message = -12px, caption -12, small caption -11 (Win10 100%).
	// Returns the LOGFONT-style negative pixel height.
	int guiFontHeight(int type) const
	{
		const int base96 = (type == static_cast<int>(FontType::smcaption)) ? 11 : 12;
		return -nppdpi::scale(base96, _dpi);
	}

private:
	unsigned _dpi = nppdpi::kDefaultScreenDpi;
};

// The app-wide instance (the reference attaches one per window; the port has
// a single system scale).
NppDpiManager &nppDpiManager();
