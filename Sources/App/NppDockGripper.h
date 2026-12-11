// NppDockGripper.h — the macOS counterpart of the Gripper
// (WinControls/DockingWnd/Gripper.* : 937 lines): the drag session started by
// DMM_MOVE (caption drag = whole container, tab drag = one tab) with the
// dotted preview rectangle and the dock/float drop hit-tests.
//
// Windows drives it with a hidden message window + a global low-level mouse
// hook (hookProcMouse :52 forwards WM_MOUSEMOVE/WM_LBUTTONUP, hookProcKeyboard
// :74 forwards VK_ESCAPE). The macOS port runs NSEvent local + global monitors
// — the exact hook equivalent (local = events into our app, global = events
// into other apps under the cursor) — over a click-through overlay panel: the
// layered color-key overlay window of createOverlayWindow (:514) becomes a
// transparent, ignoresMouseEvents NSPanel (Tier-3 mapping in
// PLATFORM_MAPPING.md). The session is non-blocking, like the reference
// startGrip returning while the hook keeps driving.
//
// Coordinate convention: every point/rect here is WINDOWS screen space
// (y down, drag rects stored {x, y, w, h} — the ShrinkRcToSize form).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppDocking.h"

@class NppDockingContainerView;
@class NppDockingManager;

NS_ASSUME_NONNULL_BEGIN

@interface NppDockGripper : NSObject

// startGrip (Gripper.cpp:90) + create (:216) — snapshots the dock info,
// computes the mouse offset, reads the tab information and installs the hook
// monitors. Returns immediately (hook-driven, like the reference).
+ (void)startGripWithContainer:(NppDockingContainerView *)cont
                       manager:(NppDockingManager *)mgr;

// The live session (nil while idle) — mirrors the hWndServer global.
+ (nullable instancetype)activeGripper;

// ---- hook-driven entry points (runProc :151) -------------------------------
// onMove (:270) — getMousePoints + doTabReordering + drawRectangle.
- (void)onMoveAtScreenPoint:(NppDockPoint)pt;
// onButtonUp (:284) — hit-test + toggle/drop.
- (void)onButtonUpAtScreenPoint:(NppDockPoint)pt;
// DMM_CANCEL_MOVE (:176) — ESC: erase the preview, no drop.
- (void)cancel;

// ---- state exposed for the self-test ----------------------------------------
@property (nonatomic, readonly) BOOL dragging;
// _startMovingFromTab — the drag began on a tab strip (initTabInformation
// (:909) takes it from the container), which is what makes a drop onto another
// container move just that one panel instead of the whole container.
@property (nonatomic, readonly) BOOL startMovingFromTab;
// The current preview rect (screen, y-down, {x, y, w, h} — _rcPrev).
@property (nonatomic, readonly) NppDockRect previewRect;
// contHitTest (:808) / workHitTest (:833) — the container dropped onto,
// NULL = free float.
- (nullable NppDockingContainerView *)contHitTest:(NppDockPoint)pt;
- (nullable NppDockingContainerView *)workHitTest:(NppDockPoint)pt regionRect:(nullable NppDockRect *)rc;
// getMovingRect (:731) — the preview rect for pt.
- (NppDockRect)movingRectAtScreenPoint:(NppDockPoint)pt;

@end

NS_ASSUME_NONNULL_END
