// NppColourPicker.h — the colour-swatch button that opens the colour grid
// popup (Phase 34). Windows: PowerEditor/src/WinControls/ColourPicker/
// ColourPicker.{h,cpp} — a 25×25 WS_CHILD Button subclass painting its
// client with _currentColour (WM_ERASEBKGND drawBackground, fill + border;
// the "F" label the Button is created with is never painted — the subclass
// eats WM_PAINT), opening the ColourPopup on WM_LBUTTONDOWN/DBLCLK
// anchored at the client (left+2, bottom) point, and on WM_PICKUP_COLOR
// destroying the popup and — only when the colour changed — setting it,
// sending WM_COMMAND(CPN_COLOURPICKED) to the parent and redrawing
// (ColourPicker.cpp:110-203).
//
// macOS (Tier-3): an NSView painting the fill + 1px frame + the disabled
// hatch (drawForeground's HS_FDIAGONAL overlay, white strikeout on dark
// swatches, sum<200 rule verbatim); mouseDown opens the NppColourPopup
// panel; rightMouseDown toggles the enabled/hatch state like the
// reference's WM_RBUTTONDOWN; the CPN_COLOURPICKED parent notification
// becomes the onColourChanged block (the owner embeds the control — no
// window-message hop). Default colour red, verbatim (ColourPicker.h:46).
//
// Consumers in the Windows reference: the Preferences dialog's dark-mode
// pickers (preferenceDlg.h:72,150-155) and the UDL editor; both land in
// later phases (51-54) — the suite drives the control directly meanwhile.
// The WM_ENABLE(FALSE) gray-out (ColourPicker.cpp:194-202, dialog-driven)
// is served by -grayOutForWindowDisable: when those dialogs port.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppColors.h"

@class NppColourPopup;

NS_ASSUME_NONNULL_BEGIN

@interface NppColourPicker : NSView

// ColourPicker.h:46 — default red; the reference dialogs size it 25×25.
- (instancetype)initWithFrame:(NSRect)frameRect;

// ColourPicker.h:32-37 setColour/getColour — plain assignment, no repaint
// (the reference setColour has no InvalidateRect; repaints come from the
// pick handler and the right-click toggle).
@property (nonatomic) COLORREF colour;

// ColourPicker.h:38-39 isEnabled/setEnabled — the WM_RBUTTONDOWN toggle
// and the drawForeground hatch gate.
@property (nonatomic) BOOL isEnabled;

// ColourPicker.cpp:149-151 — when YES the right-click toggle is inert
// (the reference's _disableRightClick, ColourPicker.h:48 default false).
@property (nonatomic) BOOL disableRightClick;

// WM_COMMAND(CPN_COLOURPICKED) to the parent (ColourPicker.cpp:155 and
// :179): fires after the swatch colour changed by a grid/panel pick, or
// after the right-click enabled toggle. Not fired when a pick returns the
// same colour (the reference's `!= clr` gate).
@property (nonatomic, copy, nullable) void (^onColourChanged)(COLORREF colour);

// The ColourPopup instance currently open below this swatch (the reference
// keeps one member, destroy + re-create on every click). Exposed for the
// self-test suite.
@property (nonatomic, readonly, nullable) NppColourPopup *colourPopup;

// Opens the popup (the WM_LBUTTONDOWN/DBLCLK handler; mouseDown calls it).
- (void)openColourPopup;

// WM_ENABLE(wParam == FALSE) (ColourPicker.cpp:194-202): the owning dialog
// grays the swatch to COLOR_3DFACE when its enabling checkbox is off. The
// dark-mode branch (getDlgBackgroundColor) joins the dark-mode phase.
- (void)grayOutForWindowDisable;

// The colour WM_ENABLE(FALSE) paints, for the owners that set the swatch
// themselves — ToolbarSubDlg::enableIconColorPicker (preferenceDlg.cpp:748-764,
// its `useDark` argument) and the Dark Mode page's WM_COMMAND epilogue
// (:2967-2989, its `nppGUI._darkmode._isEnabled` field) both set the colour
// after the gate, so they need the same answer the picker's own handler gives.
// The flag follows whichever of the two the reference reads at that point: the
// engine's isEnabled() latch in WM_ENABLE, the config field in the epilogue.
// COLOR_3DFACE and COLOR_BTNFACE are the same table entry, so on Windows this
// is always "the surface the control sits on"; see the .mm.
+ (COLORREF)disabledColourForDarkMode:(BOOL)isDark;

// The WM_ENABLE gate itself (Phase 38 — the Style Configurator disables a
// picker whose style owns no colour slot for it, WordStyleDlg.cpp:1261/1271).
// NO runs the WM_ENABLE(FALSE) branch above and stops the popup (a disabled
// Win32 control never receives WM_LBUTTONDOWN); YES is the reference's no-op
// TRUE branch — the owner's next setColour restores the swatch, which is why
// the reference (and the port) always sets the colour BEFORE the gate.
// Default YES (a freshly created control is enabled).
@property (nonatomic) BOOL windowEnabled;

@end

NS_ASSUME_NONNULL_END
