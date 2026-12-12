// NppDockingManager.h — the macOS counterpart of DockingManager
// (WinControls/DockingWnd/DockingManager.* : 1,122 lines) + the
// Notepad_plus-side glue for the NPPM_DMM* plugin messages
// (NppBigSwitch.cpp:3221-3282) and the WM_SIZE → reSizeTo chain
// (NppBigSwitch.cpp:830).
//
// Layout model (identical to Windows): the manager's root view fills the
// main client area under the menu/toolbar band and above the status bar
// (getMainClientRect); the four base dock containers sit on the edges, the
// 4pt splitters between them, and the client view (the document split)
// takes the remaining work rect. The arithmetic itself lives in the headless
// NppCore engine (NppDocking.h). Floating containers are extra containers
// (index >= DOCKCONT_MAX) hosted in their own windows.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppDockingContainerView.h"
#include "NppDocking.h"
#include "NppPluginDocking.h"   // Phase 88 — DockedWidgetData, the plugin-facing record

@class NppDockGripper;

NS_ASSUME_NONNULL_BEGIN

@interface NppDockingManager : NSObject

// The manager's root view (flipped) — the shell places it in the document
// area; it hosts the client view, the containers and the splitters.
@property (nonatomic, readonly) NSView *view;
// (*_ppMainWindow) — the document split view placed at the work rect.
@property (nonatomic, strong, readonly) NSView *clientView;

- (instancetype)initWithClientView:(NSView *)clientView NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

// ---- Notepad_plus::init / WM_SIZE chain ------------------------------------
// Notepad_plus.cpp:892-895 — apply the persisted container sizes.
- (void)setDockedContSize:(NSInteger)size forContainer:(NSInteger)iCont;
// Notepad_plus.cpp:1066-1069 — read them back for config.xml (Phase 21).
- (NSInteger)getDockedContSize:(NSInteger)iCont;   // -1 for invalid ids
// NppBigSwitch.cpp:830 — _dockingManager.reSizeTo(getMainClientRect()).
- (void)reSizeToWork;
// DockingManager::resize (:399).
- (void)resize;

// ---- panel registration (DockingManager + NppBigSwitch surface) ------------
// NPPM_DMMREGASDCKDLG (NppBigSwitch.cpp:3243): getIntegralDockingData
// (Notepad_plus.cpp:6562) + createDockableDlg (:565).
- (void)registerDockablePanel:(id<NppDockablePanel>)panel;
// NPPM_DMMSHOW / NPPM_DMMHIDE (:3221-3233).
- (void)showDockablePanel:(id<NppDockablePanel>)panel visible:(BOOL)visible;
- (void)showDockablePanelNamed:(NSString *)name visible:(BOOL)visible;
// NPPM_DMMREMOVE (NppBigSwitch.cpp:3260 → DockingContainer::removeDocked-
// Widget :148) — drop the panel's tab, detach its view and resize the
// layout (Phase 29: "Close these search results" removes a volatile Finder
// panel). The panel object itself is released by its owner.
- (void)removeDockablePanel:(id<NppDockablePanel>)panel;
// NPPM_DMMUPDATEDISPINFO (:3235).
- (void)updateContainerInfo:(id<NppDockablePanel>)panel;
// NPPM_DMMVIEWOTHERTAB (:3251) — showDockableDlg(pszName).
- (void)setActiveTabInContainer:(NSInteger)iCont item:(NSInteger)iItem;
// NppBigSwitch.cpp:3136/3186 — hide/restore float windows (minimize,
// preferences modal loop).
- (void)showFloatingContainers:(BOOL)show;

// ---- container inspection ---------------------------------------------------
- (NSArray<NppDockingContainerView *> *)containerInfo;   // getContainerInfo
- (nullable NppDockingContainerView *)containerAtIndex:(NSInteger)i;
- (NSInteger)containerIndex:(NppDockingContainerView *)cont;
- (BOOL)doesContExist:(NSInteger)iCont;
- (NSInteger)findEmptyContainerIndex;
// tDockMgr — the rcRegion table (sizes for TOP/BOTTOM = .bottom, for
// LEFT/RIGHT = .right, verbatim quirk).
- (const NppDockRect *)dockRegions;
- (void)getDockInfo:(NppDockRect *)outRegions;
// The manager view's screen rect, y-down (tDockMgr.hWnd → screen origin).
- (NppDockRect)managerScreenRect;
// All currently visible containers' screen rects (the workHitTest guard).
- (std::vector<NppDockRect>)visibleContainerRects;

// ---- DMM_* router (DockingManager::runProc :215-397) ------------------------
- (void)dmmDock:(NppDockingContainerView *)src;      // DMM_DOCK
- (void)dmmFloat:(NppDockingContainerView *)src;     // DMM_FLOAT
- (void)dmmToggleFloatDock:(NppDockingContainerView *)src;  // tab double-click
- (void)dmmDockAll:(NppDockingContainerView *)src;   // DMM_DOCKALL
- (void)dmmFloatAll:(NppDockingContainerView *)src;  // DMM_FLOATALL
- (void)dmmMove:(NppDockingContainerView *)src;      // DMM_MOVE → Gripper
- (BOOL)dmmClose:(NppDockingContainerView *)src;     // DMM_CLOSE (YES = close
                                                     // allowed — DMN_CLOSE)
- (void)dmmMoveSplitter:(NSInteger)iCont offset:(NSInteger)offset; // :292-368

// ---- toggle engine (DockingManager.cpp:772-943, used by the Gripper) --------
- (nullable NppDockingContainerView *)toggleActiveWidget:(NppDockingContainerView *)src
                                                 message:(NppDockMgrMsg)message
                                                    fresh:(BOOL)bNew
                                                floatRect:(nullable const NppDockRect *)rcFloat;
- (nullable NppDockingContainerView *)toggleVisWidget:(NppDockingContainerView *)src
                                              message:(NppDockMgrMsg)message
                                            floatRect:(nullable const NppDockRect *)rcFloat;
- (void)toggleActiveWidget:(NppDockingContainerView *)src toContainer:(NppDockingContainerView *)tgt;
- (void)toggleVisWidget:(NppDockingContainerView *)src toContainer:(NppDockingContainerView *)tgt;

// createDockableDlg core (also used by the toggles): attach a widget record
// to a container index, sending DMN_DOCK/DMN_FLOAT.
- (void)createDockableWidget:(NppDockWidget *)widget container:(NSInteger)iCont visible:(BOOL)isVisible;
// SendNotify (:741) — DMN_* to the panel. Returns 1 (allowed) / 0 (veto).
- (NSInteger)sendNotify:(NppDockWidget *)widget code:(NppDockNotify)code container:(NSInteger)iCont;

// The live grip session (nil while idle) — exposed for the self-test.
@property (nonatomic, readonly, nullable) NppDockGripper *activeGripper;

// focusWndProc port (DockingManager.cpp:36-60 CBT focus hook + DMM_LBUTTONUP
// :271-283): a container's caption draws active when it contains the focused
// window's first responder (IsChild). macOS has no global focus hook — the
// key-window notifications and focusClient() re-run this instead.
- (void)refreshActiveStates;

// ---- the DockingManager chapter (Phase 85) --------------------------------
// Notepad_plus::saveDockingParams (Notepad_plus.cpp:1061-1165) — measure the
// live layout into nppAppDefaults()._dockingData, the struct
// NppParameters::writeDockingManagerConfig serializes. Runs from the
// will-terminate observer this object installs, right before that writer.
- (void)nppDockSaveParams;

// Notepad_plus::init :884-941 + the Notepad_plus_Window.cpp:311-319 replay —
// open every panel config.xml says was open (honouring the *_KeepState flags
// under -nosession), then restore each container's active tab. The four docked
// sizes are not part of it: -initWithClientView: presets them, the counterpart
// of :892-895.
- (void)nppDockRestoreSavedPanels;

@end

// The application's route to a dockable panel's command, for the boot replay.
// The reference has two: an internal panel's id goes to the main window as
// WM_COMMAND, a plugin panel's to PluginsManager::runPluginCommand
// (Notepad_plus.cpp:929-932). The port's split is the same and lives in
// AppDelegate.mm, where both the dispatcher and the plugin loader are in hand.
void nppDockRunPanelCommand(const std::wstring &pluginName, int internalID);

// ---------------------------------------------------------------------------
// Phase 88 — the plugin-facing docking surface
// ---------------------------------------------------------------------------
// NPPM_DMMREGASDCKDLG (NppBigSwitch.cpp:3240-3249) — the plugin's record becomes
// the panel the framework docks. It is its own category because its implementation
// lives beside the adapter, in NppPluginDockPanel.mm: the plugin-facing side of the
// seam is one file, this header names no plugin-facing class, and an
// @implementation of a category the header declares elsewhere is a warning. The
// method is the reference's pair of calls — getIntegralDockingData then
// createDockableDlg — and -registerDockablePanel: already runs that pair for this
// program's own panels (:319-346).
@interface NppDockingManager (PluginDockRegistration)

- (void)registerPluginDockedWidgetData:(const DockedWidgetData &)data;

@end

// NppBigSwitch.cpp:3221-3282's four cases that name a panel by its handle
// (NPPM_DMMSHOW, NPPM_DMMHIDE, NPPM_DMMUPDATEDISPINFO,
// NPPM_DMMGETPLUGINHWNDBYNAME). On Windows the handle is the HWND the plugin
// made; here it is the NSView* a plugin handed over as DockedWidgetData.hClient
// (docs/PLATFORM_MAPPING.md row 33), so these resolve that pointer rather than a
// window number. A handle nothing owns answers nothing: the reference's loops
// simply find no container, and its DMMGETPLUGINHWNDBYNAME answers NULL.
@interface NppDockingManager (PluginHandles)

// DockingManager::findDockedWidgetByWnd over every container (:715-726's loop) —
// the lookup the three messages below share.
- (nullable NppDockWidget *)dockWidgetForClientHandle:(nullable void *)handle;

// DockingManager::showDockableDlg(HWND, view) (:715-726) — the first container
// holding the widget shows or hides it, and the search stops there. YES when a
// container had it, which is what the caller's TRUE answer rests on.
- (BOOL)showDockableWidgetForHandle:(nullable void *)handle visible:(BOOL)visible;

// DockingManager::updateContainerInfo(HWND) (:191-200), behind the caller's
// IsWindowVisible(hDlg) gate (:3235-3236) — a hidden panel is not repainted.
- (BOOL)updateContainerInfoForHandle:(nullable void *)handle;

// NPPM_DMMGETPLUGINHWNDBYNAME (:3257-3282) — both compares are the reference's
// _wcsicmp, so module and panel names match case-insensitively; a nil panel name
// means "the first row of this module". Answers the plugin's own handle, or nil
// where the reference answers NULL.
- (nullable void *)clientHandleForPanelName:(nullable NSString *)name
                                 moduleName:(NSString *)moduleName;

@end

// ---------------------------------------------------------------------------
// Phase 88 — the QA seam for a plugin-hosted panel
// ---------------------------------------------------------------------------
// Declared, not documented here: see the implementation's header comment for
// what each mode drives. The Phase-84 seam's qa84LogChecks is in a header for the
// same reason — a harness drives this from the other side of the class, and a
// category defined after the boot's call site is not visible to it.
@interface NppDockingManager (PluginPanelQA)

- (void)_qa88Act;

@end

NS_ASSUME_NONNULL_END
