// NppPluginDockPanel.h — the host's side of a plugin's dockable panel
// (Phase 88).
//
// Windows source: DockingDlgInterface.h + the DockedWidgetData the reference
// hands to DockingManager::createDockableDlg (DockingManager.cpp:565-712) after
// NppBigSwitch.cpp:3240-3249 reads it off lParam. The reference's dockable
// thing is a window the *plugin* made, which the container re-parents
// (DockingCont.cpp:126-136); here it is an NSView the plugin made, which the
// container adopts (docs/PLATFORM_MAPPING.md row 33 records why that, and not a
// host-owned bitmap, is the seam).
//
// So this class is the adapter between the two shapes: it turns the C record a
// plugin filled in into the `NppDockablePanel` the docking framework already
// docks, and it forwards the DMN_* notifications the reference SendNotify's at
// the plugin's window (DockingManager.cpp:741-749) to the view that *is* that
// window — the plugin's NSView subclass answers the optional NppDockablePanel
// methods to receive them, and a view that answers nothing gets the reference's
// DockingDlgInterface defaults (allow the close, ignore the rest).
//
// Lifetime, which is the reference's rule and not this port's invention: the
// record's `pszName`/`pszAddInfo`/`pszModuleName` are kept as the pointers the
// plugin passed, because `*pTbData = data` (DockingCont.cpp:121-123) does the
// same and `-updateContainerInfo:` must see a plugin's later edit of
// `pszAddInfo` the way `updateCaption` re-reads the field there. A plugin that
// frees those strings while its panel is docked breaks here exactly as it
// breaks on Windows.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppPluginDocking.h"

#import "NppDockingContainerView.h"

NS_ASSUME_NONNULL_BEGIN

@interface NppPluginDockPanel : NSObject <NppDockablePanel>

// The view the plugin handed over as DockedWidgetData.hClient — the client
// window the container positions, and the handle NPPM_DMMSHOW/NPPM_DMMHIDE/
// NPPM_DMMUPDATEDISPINFO name the panel by and NPPM_DMMGETPLUGINHWNDBYNAME
// answers (NppBigSwitch.cpp:3221-3282).
@property (nonatomic, readonly) NSView *clientView;

// The record, copied field by field as the reference's `*pTbData = data` does.
@property (nonatomic, readonly) DockedWidgetData data;

- (instancetype)initWithDockedWidgetData:(const DockedWidgetData &)data NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
