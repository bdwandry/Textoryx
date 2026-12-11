// NppDockingSplitterView.h — the macOS counterpart of DockingSplitter
// (WinControls/DockingWnd/DockingSplitter.* : 250 lines). A 4pt-wide strip
// (SPLITTER_WIDTH, Docking.h:79) between a dock container and the work area:
// COLOR_3DFACE background, IDC_SIZEWE/IDC_SIZENS cursor, and while dragging
// it feeds the mouse delta into DockingManager::runProc DMM_MOVE_SPLITTER
// (offset = old − new in the y-down Windows convention, verbatim sign).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface NppDockingSplitterView : NSView

// DMS_HORIZONTAL (top/bottom splitters) vs DMS_VERTICAL (left/right).
@property (nonatomic, readonly) BOOL horizontal;
// CONT_* index this splitter belongs to (the DMM_MOVE_SPLITTER target).
@property (nonatomic) NSInteger containerIndex;
// weak back-pointer to the DockingManager (dmmMoveSplitter:offset:).
@property (nonatomic, weak) id manager;

- (instancetype)initWithHorizontal:(BOOL)horizontal NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
