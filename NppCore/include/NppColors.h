// NppColors.h — Notepad++ named colour constants, ported from
// PowerEditor/src/ScintillaComponent/colors.h (Windows reference, GPL-3.0).
//
// BYTE ORDER (critical for 1:1 colours): the Windows file uses the Win32
// RGB() macro, i.e. COLORREF layout 0x00BBGGRR (red in the LOW byte).
// Scintilla's colour messages (SCI_SETELEMENTCOLOUR, SCI_STYLESETFORE,
// SCI_MARKERSET*, SCI_INDICSET*, SCI_SETEDGECOLOUR, …) use that same layout
// on EVERY platform: the engine stores parameters through
// ColourRGBA::FromIpRGB() and ColourRGBA::GetRed() reads the low byte
// (Vendor/scintilla/src/Geometry.h:244), and the Cocoa frontend feeds
// GetRedComponent() to CGColorCreateGenericRGB (Vendor/scintilla/cocoa/
// PlatCocoa.mm:1261). So the constants below are passed to SCI_ messages
// unchanged and render exactly as on Windows — no conversion anywhere.
//
// Only the constants consumed by the Phase-7 editor configuration are
// ported here; the full colors.h array lands with the Phase-37 theming
// engine and Phase-55 dark mode (same rule: verbatim names and values).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <cstdint>

using COLORREF = uint32_t; // Win32-compatible alias (0x00BBGGRR), see header note.

// Win32 RGB() macro as a constexpr function (colors.h relies on it; the
// macOS SDK defines no RGB identifier, so the name is free to reuse and
// keeps ported bodies byte-identical).
inline constexpr COLORREF RGB(unsigned char r, unsigned char g, unsigned char b)
{
	return (uint32_t)r | ((uint32_t)g << 8) | ((uint32_t)b << 16);
}

// Win32 wingdi.h GetRValue/GetGValue/GetBValue macros (Phase 38 — the shlwapi
// HLS conversions in Parameters.h).
inline constexpr unsigned char GetRValue(COLORREF rgb) { return (unsigned char)(rgb & 0xFF); }
inline constexpr unsigned char GetGValue(COLORREF rgb) { return (unsigned char)((rgb >> 8) & 0xFF); }
inline constexpr unsigned char GetBValue(COLORREF rgb) { return (unsigned char)((rgb >> 16) & 0xFF); }

// Win32 windef.h HIWORD/HIBYTE (Phase 38 — the Style Configurator's
// "is this style's colour slot usable?" test, WordStyleDlg.cpp:1246/1265:
// a COLORREF whose top byte is 0xFF means "no colour for this style").
inline constexpr unsigned short HIWORD(uint32_t d) { return (unsigned short)(d >> 16); }
inline constexpr unsigned char  HIBYTE(unsigned short w) { return (unsigned char)(w >> 8); }

// Windows colors.h:20-59 — verbatim names and values (subset).
inline constexpr COLORREF red         = RGB(0xFF, 0x00, 0x00);
inline constexpr COLORREF darkRed     = RGB(0x80, 0x00, 0x00);
inline constexpr COLORREF liteGreen   = RGB(0x00, 0xFF, 0x00);
inline constexpr COLORREF blue        = RGB(0x00, 0x00, 0xFF);
inline constexpr COLORREF black       = RGB(0x00, 0x00, 0x00);
inline constexpr COLORREF white       = RGB(0xFF, 0xFF, 0xFF);
inline constexpr COLORREF darkGrey    = RGB(64,   64,   64);
inline constexpr COLORREF grey        = RGB(128,  128,  128);
inline constexpr COLORREF liteGrey    = RGB(192,  192,  192);
inline constexpr COLORREF veryLiteGrey = RGB(224,  224,  224);
inline constexpr COLORREF yellow      = RGB(0xFF, 0xFF, 0x00);
inline constexpr COLORREF cyan        = RGB(0x00, 0xFF, 0xFF);
inline constexpr COLORREF orange      = RGB(0xFF, 0x80, 0x00);
// Phase 36 (defineDocType indicator defaults, colors.h:20-59).
inline constexpr COLORREF purple      = RGB(0x80, 0x00, 0x80);
inline constexpr COLORREF darkGreen   = RGB(0x00, 0x80, 0x00);

// Change History default colours (colors.h:56-59).
inline constexpr COLORREF midGreen    = RGB(0x00, 0xA0, 0x00); // saved
inline constexpr COLORREF darkCyan    = RGB(0x40, 0xA0, 0xBF); // revert origin
inline constexpr COLORREF yellowGreen = RGB(0xA0, 0xC0, 0x00); // revert modified
