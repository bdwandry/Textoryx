// NppDemoDockPanel.h — a minimal dockable panel used to exercise the
// Phase-17 docking framework before the real panels arrive (Function List 41,
// DocList 46, FAW 47, DocMap 48, ClipHistory 49). It mirrors the plugin-side
// DockingDlgInterface.h surface: the DockedWidgetData fields the container
// reads (pszName/dlgID/uMask/hIconTab/pszAddInfo) and the DMN_* notifications
// (dockingResource.h:52-58).
//
// The real panels land in their own phases; this one is the reference test
// vehicle (registered behind NPP_QA_DOCK=1).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppDockingContainerView.h"

NS_ASSUME_NONNULL_BEGIN

@interface NppDemoDockPanel : NSObject <NppDockablePanel>

// The DMN_* notification log — the self-test verifies the notification flow
// (switch in/off, dock/float, close) through this.
@property (nonatomic, readonly) NSMutableArray<NSString *> *dmnLog;

// DMN_CLOSE veto switch (panelShouldClose). YES (default) = allow closing.
@property (nonatomic) BOOL allowClose;

// Overrides the reported uMask (DWS_* default-container flags) so the QA
// hook can place the panel in a chosen container.
@property (nonatomic) NSUInteger uMaskOverride;

- (instancetype)initWithName:(NSString *)name NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
