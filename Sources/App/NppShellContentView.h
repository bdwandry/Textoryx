// NppShellContentView.h — the window's content view: the Windows main-window
// client area (menu bar strip on top, the rest = document area/toolbar/etc.
// as they land) plus the accelerator pre-pass.
//
// Accelerators: Windows dispatches menu accelerators in
// Notepad_plus_Window::run_message_loop before any key handling (the
// accelerator table is consulted, then the IDM_ command posts). AppKit's
// matching slot is -performKeyEquivalent:, which every key event receives
// before first-responder keyDown — the shell view consults the same
// NppAcceleratorCommandForEvent table and dispatches through
// NppCommandDispatcher. (The in-window menus are not the system menu bar,
// so AppKit would install no key equivalents by itself — this mirrors
// Windows exactly.)
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppMenuBarView.h"
#import "NppCommandDispatcher.h"

NS_ASSUME_NONNULL_BEGIN

@interface NppShellContentView : NSView

// menuBar pins to the top edge (Windows menu bar position); toolbar sits
// directly below it (Windows: the rebar band under the menu), statusBar
// pins to the BOTTOM edge (Windows: the status control at the bottom of the
// client area), content fills the remaining client area (Windows:
// getMainClientRect — client rect minus rebar top and status bar height).
- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar
                        toolbar:(nullable NSView *)toolbar
                      statusBar:(nullable NSView *)statusBar
                        content:(NSView *)content NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar toolbar:(nullable NSView *)toolbar content:(NSView *)content;
- (instancetype)initWithMenuBar:(NppMenuBarView *)menuBar content:(NSView *)content;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, strong, readonly) NppMenuBarView *menuBar;
@property (nonatomic, strong, readonly, nullable) NSView *toolbar;
@property (nonatomic, strong, readonly, nullable) NSView *statusBar;

// Re-stack the bands (also runs on toolbar height changes — Windows
// NppBigSwitch.cpp:821 MoveWindow(_rebarTop...) + reposition after
// ToolBar::reset) and with the status bar's visibility (NPPM_HIDESTATUSBAR
// — NppBigSwitch.cpp:3545 display + WM_SIZE re-stack).
- (void)relayoutBars;

// Phase 27 — the incremental search band (NppIncrementalSearchBar, the
// FindIncrementDlg port). The Windows build docks it as a ReBar band of its
// own row (REBAR_BAR_SEARCH, RBBS_BREAK): the bottom rebar by default, the
// top rebar when FindHistory._incrementalSearchBarAtTop (NPPM_INTERNAL_
// INCSEARCHBARPOSITION, NppBigSwitch.cpp:2771). The shell lays the band out
// full width at the matching edge (bottom: above the status bar; top: below
// the toolbar) while it is visible, and the document area gives up its
// height (the rebar's band row).
- (void)setIncrementalSearchBar:(nullable NSView *)bar;
@property (nonatomic, strong, readonly, nullable) NSView *incrementalSearchBar;

// The IDM_ switch for accelerator hits; set once the dispatcher exists
// (layout happens before the command machinery in the boot order).
@property (nonatomic, weak, nullable) NppCommandDispatcher *dispatcher;

@end

NS_ASSUME_NONNULL_END
