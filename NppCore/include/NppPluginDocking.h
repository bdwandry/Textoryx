// NppPluginDocking.h — the plugin-facing docking record (Phase 88).
//
// Windows source: PowerEditor/src/WinControls/DockingWnd/Docking.h:25-69 — the
// CONT_*/DOCKCONT_MAX container ids, the DWS_* mask the reference documents at
// Docking.h:31-43, and the `DockedWidgetData` (old name `tTbData`) record a
// plugin fills in before it sends NPPM_DMMREGASDCKDLG (NppBigSwitch.cpp:3240-3249).
//
// What is mapped and what is verbatim:
//   * every field keeps the reference's name, order and meaning, including the
//     two the reference marks "internal data, do not use" (rcFloat, iPrevCont) —
//     the host writes those, exactly as the reference does.
//   * `hClient` is the reference's `HWND`, and `HWND` is already the port's
//     opaque-handle typedef (NppPluginInterface.h:31). Here it holds an
//     **`NSView *` the plugin created**: the reference's DockingCont forces the
//     child styles and re-parents the window into the container's client zone
//     (DockingCont.cpp:126-136), and adopting the plugin's view into the
//     container is the same act in AppKit. The plugin keeps drawing into it,
//     sizing it and receiving its events; the host owns the container, the
//     caption and the tab strip around it (docs/PLATFORM_MAPPING.md row 33).
//   * `hIconTab` is the reference's `HICON` and holds an **`NSImage *`** (the
//     16pt tab icon, Docking.h:53 + DockingManager.cpp:568-576, which destroys
//     the icon it was given — here AppKit reference-counts it instead).
//   * `rcFloat` is the reference's `RECT`: {left, top, right, bottom} in the
//     WINDOWS y-down convention, same as NppDockRect (NppDocking.h:105-111).
//   * the DWS_* masks and the DMN_* notification codes are not repeated here —
//     NppDocking.h carries the reference's values once, for both sides.
//
// A plugin that answers the optional NppDockablePanel notification methods on
// its own view receives the DMN_* notifications the reference SendNotify's at
// the plugin's window (DockingManager.cpp:741-749): -panelShouldClose
// (DMN_CLOSE, NO vetoes the close), -panelDockedToContainer: (DMN_DOCK),
// -panelFloatingInContainer: (DMN_FLOAT), -panelSwitchedIn/-panelSwitchedOff
// (DMN_SWITCHIN/DMN_SWITCHOFF) and -panelFloatDropped (DMN_FLOATDROPPED).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <wchar.h>

#include "NppDocking.h"           // NppDockRect, DWS_*, NppDockNotify
#include "NppPluginInterface.h"   // HWND/UINT — the opaque-handle typedefs

// Docking.h:53's icon handle. The port has no icon handle to hand out — its tab
// icon is an `NSImage *` (NppDockablePanel -panelIcon, drawn by the container's
// tab strip at nppDockTabIconSize = 16pt) — so `HICON` is the same opaque
// `void *` the reference's `HWND` became (NppPluginInterface.h:31), and a
// docking plugin passes an `NSImage *` in it or NULL.
typedef void* HICON;

// Docking.h:25-29 — the reference's container ids. NppDocking.h ports the same
// four numbers under the port's own names (NppDockContLeft … NppDockContMax);
// these are the spellings a Windows plugin writes, and both are the same value.
#define CONT_LEFT    0
#define CONT_RIGHT   1
#define CONT_TOP     2
#define CONT_BOTTOM  3
#define DOCKCONT_MAX 4

// The reference's record is C, and its pointers are NULL whenever the plugin does
// not use the field. An Objective-C translation unit has to say the same thing
// out loud — clang warns about every un-annotated pointer in a file once that
// file carries any nullability annotation at all, which this header does for the
// protocol below — while a plain C++ one has no such keyword. So the annotation
// is spelled only where it exists, and the record stays one record.
#ifdef __OBJC__
#  define NPP_DOCK_NULLABLE _Nullable
#else
#  define NPP_DOCK_NULLABLE
#endif

// Docking.h:46-69 — DockedWidgetData (old name tTbData), field for field.
typedef struct DockedWidgetData {            // DockedWidget data (old name: tTbData)
	HWND NPP_DOCK_NULLABLE hClient = nullptr;   // client Window Handle — an NSView *
	const wchar_t* NPP_DOCK_NULLABLE pszName = nullptr;   // name of plugin (shown in window)
	int dlgID = 0;                           // a funcItem provides the function pointer to start a dialog. Please parse here these ID

	// user modifications
	UINT uMask = 0;                          // mask params: look to above defines
	HICON NPP_DOCK_NULLABLE hIconTab = nullptr;   // icon for tabs — an NSImage *
	const wchar_t* NPP_DOCK_NULLABLE pszAddInfo = nullptr;   // for plugin to display additional information

	// internal data, do not use !!! (rcFloat, iPrevCont only)
	NppDockRect rcFloat = {};                // floating position (RECT, y-down)
	int iPrevCont = 0;                       // stores the privious container (toggling between float and dock)

	// REQUIRED: must be set by the plugin, NOT internal data.
	// The plugin's own bundle file name (e.g. L"NppDockProbePlugin.bundle") —
	// not the panel's display title. The port persists it verbatim as the
	// "pluginName" attribute of the <PluginDlg> element in config.xml, exactly
	// as the reference does with the DLL name, and reads it back to re-dock the
	// panel on the next start (Parameters.cpp's <PluginDlg> reader,
	// Notepad_plus::getIntegralDockingData:6562-6587).
	const wchar_t* NPP_DOCK_NULLABLE pszModuleName = nullptr;

} DockedWidgetData, tTbData;

#ifdef __OBJC__
#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// The DMN_* notifications the reference `SendNotify`s at the plugin's window
// (DockingManager.cpp:741-749, dockingResource.h:52-58), declared for the side
// that receives them here: the plugin's own `NSView *`, which is that window
// (docs/PLATFORM_MAPPING.md row 33). Every one is optional — a view that answers
// none gets the reference's `DockingDlgInterface` defaults, which are "allow the
// close, ignore the rest" — and the host asks with -respondsToSelector:, so a
// plugin adopts this protocol or implements whichever methods it wants.
//
// The host's docking framework calls the same six selectors on its own panels
// (NppDockingContainerView.h's NppDockablePanel protocol inherits this one), so
// there is one declaration of them and a plugin cannot drift from the code that
// sends them.
@protocol NppPluginDockNotifications <NSObject>
@optional
// DMN_CLOSE — return NO to keep the panel open. The reference reads the answer
// back out of DWLP_MSGRESULT (DockingManager.cpp:741-748) and only hides the tab
// when it is 0 (DockingCont.cpp:1381).
- (BOOL)panelShouldClose;
// DMN_DOCK — the panel was docked; iCont is the container it landed in, the
// CONT_* value the container's index answers (DockingManager.cpp:690-692, where
// HIWORD(code) carries the index).
- (void)panelDockedToContainer:(NSInteger)iCont;
// DMN_FLOAT — the panel is now in a floating container, iCont its index.
- (void)panelFloatingInContainer:(NSInteger)iCont;
// DMN_SWITCHIN / DMN_SWITCHOFF — another tab of the same container became (or
// stopped being) the visible one.
- (void)panelSwitchedIn;
- (void)panelSwitchedOff;
// DMN_FLOATDROPPED — a layout pass finished: the reference sends it to every tab
// of the container from inside onSize, docked or floating
// (DockingCont.cpp:1346-1366).
- (void)panelFloatDropped;
@end

NS_ASSUME_NONNULL_END
#endif   // __OBJC__
