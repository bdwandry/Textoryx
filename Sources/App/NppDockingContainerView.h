// NppDockingContainerView.h — the macOS counterpart of DockingCont
// (WinControls/DockingWnd/DockingCont.* : 1,946 lines). A container hosts one
// or more dockable panels: an owner-drawn Windows caption bar (18pt, navy
// COLOR_ACTIVECAPTION while active / #F0F0F0 + etched frame while inactive,
// 12pt CloseUp/CloseDown button), an owner-drawn bottom tab strip (TCS_BOTTOM
// | TCS_OWNERDRAWFIXED — selected tab = icon + title + the 4px orange
// RGB(250,170,60) bottom bar, unselected tabs = icon only) and the client
// area holding the active panel's content view.
//
// Docked containers are children of the NppDockingManager view; floating
// containers live in their own NSWindow (the WS_POPUP|WS_CAPTION|WS_THICKFRAME
// |WS_MAXIMIZEBOX|WS_EX_TOOLWINDOW equivalent — the in-window caption is
// hidden while floating, exactly like DockingCont::doDialog hiding IDC_BTN_
// CAPTION). The view is FLIPPED so every rect computation runs in the
// Windows y-down convention 1:1.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppDocking.h"

@class NppDockWidget;
@class NppDockingContainerView;
@class NppDockingManager;

NS_ASSUME_NONNULL_BEGIN

// The panel a container docks (the macOS identity of DockedWidgetData.hClient
// + the DockingDlgInterface side). Panels arrive in their own phases
// (Function List 41, DocList 46, FAW 47, DocMap 48, ClipHistory 49 …); the
// Phase-17 test vehicle is NppDemoDockPanel.
@protocol NppDockablePanel <NSObject>
// The panel's content view — the client window the container positions
// (IDC_CLIENT_TAB child).
- (NSView *)panelContentView;
// pszName — the caption / tab title.
- (NSString *)panelName;
@optional
// dlgID — the IDM_ command that opens the panel (0 for test panels).
- (NSInteger)panelDlgID;
// pszModuleName — L"notepad++" for internal panels (NPP_INTERNAL_FUNCTION_STR).
- (NSString *)panelModuleName;
// uMask — the DWS_* flags for the first registration.
- (NSUInteger)panelUMask;
// hIconTab — the 16pt tab icon (DWS_ICONTAB).
- (nullable NSImage *)panelIcon;
// pszAddInfo — caption suffix behind " - " (DWS_ADDINFO); the
// DM_NOFOCUSWHILECLICKINGCAPTION marker suppresses focusClient on caption
// clicks.
- (NSString *)panelAddInfo;
// The default floating rect (Windows: GetWindowRect of the freshly created
// panel window). Default when unimplemented: 400x300.
- (NSRect)panelDefaultFloatRect;
// ---- DMN_* notifications (dockingResource.h:52-58) ------------------------
// DMN_CLOSE — YES = allow the close (the SendNotify DWLP_MSGRESULT).
- (BOOL)panelShouldClose;
// DMN_DOCK / DMN_FLOAT (HIWORD(code) = the target container index).
- (void)panelDockedToContainer:(NSInteger)iCont;
- (void)panelFloatingInContainer:(NSInteger)iCont;
// DMN_SWITCHIN / DMN_SWITCHOFF (tab switch inside the container).
- (void)panelSwitchedIn;
- (void)panelSwitchedOff;
// DMN_FLOATDROPPED — layout pass finished (the reference sends it per onSize).
- (void)panelFloatDropped;
@end

// One docked widget: the DockedWidgetData block + the panel side.
@interface NppDockWidget : NSObject
{
@public
	NppDockedWidgetData _data;   // the verbatim data record
}
@property (nonatomic, strong) id<NppDockablePanel> panel;
@property (nonatomic, strong) NSView *contentView;   // panelContentView
@end

@interface NppDockingContainerView : NSView

@property (nonatomic, weak) NppDockingManager *manager;
@property (nonatomic, readonly) BOOL isFloating;
// Floating containers host in their own window (nil while docked).
@property (nonatomic, readonly, nullable) NSWindow *floatWindow;

- (instancetype)initWithFloating:(BOOL)floating NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

// ---- widget registry (DockingCont public API) ------------------------------
// createDockedWidget (DockingCont.cpp:119) — attach + view (adds the tab).
- (NppDockWidget *)createDockedWidget:(NppDockWidget *)widget;
// removeDockedWidget (:148) — drop tab + free the record.
- (void)removeDockedWidget:(NppDockWidget *)widget;
- (nullable NppDockWidget *)findDockedWidgetByPanel:(id<NppDockablePanel>)panel;
- (nullable NppDockWidget *)findDockedWidgetByName:(NSString *)name;
// showDockedWidget (:1428) — view/hide one widget.
- (void)showDockedWidget:(NppDockWidget *)widget visible:(BOOL)state;
// updateInfo (:75) — caption refresh when the panel is a member.
- (BOOL)updateInfoForPanel:(id<NppDockablePanel>)panel;

- (void)setActiveTab:(NppDockWidget *)widget;
- (void)setActiveTabAtIndex:(NSInteger)iItem;
- (NSInteger)activeTab;                       // TCM_GETCURSEL
- (nullable NppDockWidget *)dataOfActiveTab;
- (NSArray<NppDockWidget *> *)dataOfAllTabs;  // getDataOfAllTb
- (NSArray<NppDockWidget *> *)dataOfVisibleTabs; // getDataOfVisTb (tab items)
- (BOOL)isTabVisible:(NppDockWidget *)widget;

// doDialog (DockingCont.cpp:85) — create/show/hide; the first call with
// floating:YES turns the container into a floating window.
- (void)doDialog:(BOOL)willBeShown;
- (void)doDialog:(BOOL)willBeShown floating:(BOOL)isFloating;
// reSizeToWH — place a floating container from rcFloat, in the COORDINATE form
// {left, top, right, bottom} that GetWindowRect writes (so the size is
// right-left / bottom-top, not right / bottom).
- (void)reSizeToWH:(const NppDockRect &)rc;

// SetActive (:118) — active/inactive caption.
- (void)setActive:(BOOL)state;

// IsChild equivalent (focusWndProc DockingManager.cpp:56): does the window's
// first responder live inside `view`'s subtree?
+ (BOOL)view:(nullable NSView *)view containsFirstResponderOfWindow:(nullable NSWindow *)win;
// focusClient (:1701) — focus the active panel's content.
- (void)focusClient;
// onSize (:1255) — the WM_SIZE layout pass.
- (void)onSize;

// The container's own visibility (IsWindowVisible semantics).
@property (nonatomic, readonly) BOOL contVisible;

// ---- caption/tab state consumed by the gripper -----------------------------
// startMovingFromTab (:110) — read + clear.
- (BOOL)takeDragFromTab;
// The caption strip this view paints — HIGH_CAPTION across the top, docked or
// floating — and whether it draws active. `captionScreenRect` is the GRIPPER's
// region instead, which follows getCaptionWnd and is the whole window of a
// floating container. Both are exposed for the screenshot harness, which must
// know where the port painted before it can say what landed there.
- (NSRect)captionRect;
- (CGFloat)captionHeight;               // HIGH_CAPTION (DockingCont.h:43)
// The caption's two inner rects, named so the drawing, the hover tooltip and the
// screenshot harness read the same numbers: the text zone (width-19) and the
// close button's box (the 12pt bitmap in the light theme, the 15pt glyph box in
// the dark one).
- (NSRect)captionTextRect;
- (NSRect)captionCloseRect;
- (NSRect)tabStripRect;                 // the IDC_TAB_CONT region, or zero
- (BOOL)isActiveCaption;                // SetActive state
// NPP_QA_PHASE84 (qa/phase84): assert the caption/tab arithmetic against the
// reference's constants and log the result. Not a suite block — see the harness.
- (void)qa84LogChecks;
// Screen rects (y-down, the gripper's Windows coordinate space).
- (NppDockRect)captionScreenRect;   // getCaptionWnd (docked: caption, float: window)
- (NppDockRect)tabStripScreenRect;  // getTabWnd (only meaningful while visible)
- (NppDockRect)windowScreenRect;    // GetWindowRect(_hSelf)
- (BOOL)tabStripShown;              // IsWindowVisible(_hContTab)
// TCM_HITTEST / TCM_GETITEMCOUNT over the tab strip.
- (NSInteger)tabIndexAtScreenPoint:(NppDockPoint)pt;
- (NSInteger)tabItemCount;
- (NSRect)tabRectAtIndex:(NSUInteger)i;      // item rect, container-view coords
// Live tab reordering while dragging (the Gripper's doTabReordering).
- (void)insertTabItem:(NppDockWidget *)widget atIndex:(NSInteger)i;
- (void)removeTabItemAtIndex:(NSInteger)i;
- (void)selectTabVisual:(NSInteger)i;
- (NppDockRect)tabItemScreenRectAtIndex:(NSInteger)i;   // TCM_GETITEMRECT
@end

NS_ASSUME_NONNULL_END
