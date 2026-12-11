// NppColourPopup.h — the 48-swatch colour grid popup shown under a colour
// swatch (Phase 34). Windows: PowerEditor/src/WinControls/ColourPicker/
// ColourPopup.{h,cpp} + ColourPopup.rc (IDD_COLOUR_POPUP 132×113 DLU,
// WS_POPUP | WS_BORDER, IDC_COLOUR_LIST owner-draw multi-column listbox
// 8×6 = the 48-entry colourItems table, ColourPopup.cpp:39-50, plus the
// "More Colors..." DEFPUSHBUTTON opening the ChooseColorW full view).
//
// macOS (Tier-3): a borderless key-capable panel with one owner-drawn grid
// view (WM_DRAWITEM ported verbatim: swatch inset -3 + 1px black frame,
// ODA_SELECT 3D border BTNSHADOW top-left / BTN_HIGHLIGHT bottom-right,
// unselected frame COLOR_3DFACE) + an NSButton. The ChooseColorW common
// dialog maps to NSColorPanel (the file-dialog precedent: Win32 common
// dialog → native macOS panel); the 16 "Define Custom Colour" slots of the
// Windows full view have no NSColorPanel counterpart — the config chapter
// (NppGUI::_colorPickerCustomColors) still round-trips verbatim.
//
// Behaviour pinned from the reference:
//   • a grid selection (LBN_SELCHANGE — fires on mouse-down) sends
//     WM_PICKUP_COLOR and hides the popup → here: mouseDown on a swatch
//     fires the pick block and dismisses.
//   • "More Colors..." hides the popup first, then delivers the picked
//     colour to the owner (IDOK, ColourPopup.cpp:222-246) → here: the
//     panel closes the popup, NSColorPanel opens, and the colour is
//     delivered when the panel closes (and only if it changed — the
//     Windows Cancel path sends nothing).
//   • WM_ACTIVATE/WA_INACTIVE destroys the popup (ColourPopup.cpp:263-271)
//     → NSWindowDidResignKeyNotification dismisses; the owner re-creates
//     the popup on every open, like ColourPicker::staticProc.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppColors.h"

#include <array>

NS_ASSUME_NONNULL_BEGIN

@interface NppColourPopup : NSObject

// ColourPopup.cpp:39-50 — the 48-entry grid table, verbatim order and
// values (including the reference's duplicated RGB(64,0,64) pair at
// indices 38/39 — a real quirk, kept).
+ (const std::array<COLORREF, 48>&)colorItems;

// ColourPopup ctor: the initial colour feeds ChooseColor's CC_RGBINIT.
- (instancetype)initWithColour:(COLORREF)colour;

// WM_PICKUP_COLOR to the owner (the ColourPicker swatch).
@property (nonatomic, copy, nullable) void (^onPick)(COLORREF colour);

// The reference anchor (ColourPicker.cpp:129-137): the popup's top-left
// lands at the swatch's client point (left+2, bottom) converted to screen
// coordinates — i.e. flush under the control, 2px inset horizontally.
// controlRect is the swatch frame in window coordinates.
- (void)popupBelowRect:(NSRect)controlRect inWindow:(NSWindow *)window;

// Window::display(false) + destroy (the WA_INACTIVE path).
- (void)dismiss;

@property (nonatomic, readonly) BOOL isVisible;
@property (nonatomic, readonly) COLORREF colour;

// The grid pick path (LBN_SELCHANGE body): feeds onPick and dismisses.
// Exposed for the self-test suite (the mouse path calls it).
- (void)pickIndex:(NSInteger)index;

// The "More Colors..." path (IDOK body): closes the popup and opens the
// native colour panel seeded with the current colour. Exposed for the
// self-test suite (the button target calls it).
- (void)showMoreColours;

@end

NS_ASSUME_NONNULL_END
