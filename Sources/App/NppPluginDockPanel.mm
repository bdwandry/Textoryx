// NppPluginDockPanel.mm — see NppPluginDockPanel.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppPluginDockPanel.h"

#import "NppDockingManager.h"

#include <wchar.h>

#include "NppCommon.h"   // wstring2string — the port's one wchar_t(UTF-32) → UTF-8 path

// DockingManager.cpp:590-593's fallback when the client window has no usable
// rect: the reference's GetWindowRect still answers *something* for a window it
// was given, so the panel never floats at zero size. NppDockingManager's own
// default (-defaultFloatRectForWidget:, the 400x300 the protocol documents) is
// the same number, reached here because this panel does implement the method.
static const CGFloat kPluginPanelDefaultW = 400;
static const CGFloat kPluginPanelDefaultH = 300;

// The reference reads these fields straight out of the record every time it
// needs them (DockingCont.cpp:1597-1640 — updateCaption re-reads pszName and
// pszAddInfo on every caption pass), so nothing here caches them: a plugin that
// edits its pszAddInfo and then sends NPPM_DMMUPDATEDISPINFO is repainted with
// the new text because the pointer is followed again, not because the plugin
// re-registered anything. NULL reads as the empty string, which is also what
// Notepad_plus.cpp:1088's collector skips — a panel with no name is not written
// to the config chapter on either program.
static NSString *PluginW2NS(const wchar_t *w)
{
	if (w == nullptr)
		return @"";
	return [NSString stringWithUTF8String:wstring2string(std::wstring(w)).c_str()];
}

@implementation NppPluginDockPanel

- (instancetype)initWithDockedWidgetData:(const DockedWidgetData &)data
{
	self = [super init];
	if (self)
	{
		_data = data;
		_clientView = (__bridge NSView *)data.hClient;
	}
	return self;
}

// The client window the container positions (DockingCont.cpp:136's SetParent
// target — here the view -createDockedWidget: adds to the container's client
// host, NppDockingContainerView.mm:271).
- (NSView *)panelContentView
{
	return _clientView;
}

- (NSString *)panelName
{
	return PluginW2NS(_data.pszName);
}

- (NSInteger)panelDlgID
{
	return _data.dlgID;
}

// pszModuleName — the plugin's own bundle name, persisted verbatim as the
// <PluginDlg pluginName=""> attribute (Docking.h:60-67). NULL reads as the empty
// string, and that is what the reference keeps too: DockingCont.cpp:121-123
// copies the pointer, so an unset REQUIRED field is an empty pluginName there
// and a row the next start cannot match. The fallback to the internal-panels
// string belongs to -registerDockablePanel: and applies only to a panel that
// does not implement this method at all — this one does.
- (NSString *)panelModuleName
{
	return PluginW2NS(_data.pszModuleName);
}

- (NSUInteger)panelUMask
{
	return _data.uMask;
}

// DWS_ICONTAB + hIconTab (DockingManager.cpp:568-576). The reference builds an
// image list out of the icon and destroys the caller's HICON; AppKit draws the
// NSImage at nppDockTabIconSize (16pt) and reference-counts it, so there is
// nothing to destroy and the plugin keeps its own reference.
- (nullable NSImage *)panelIcon
{
	if ((_data.uMask & DWS_ICONTAB) != DWS_ICONTAB || _data.hIconTab == nullptr)
		return nil;
	return (__bridge NSImage *)_data.hIconTab;
}

- (NSString *)panelAddInfo
{
	return PluginW2NS(_data.pszAddInfo);
}

// The handle the four handle-taking docking messages name this panel by — the
// pointer the plugin itself passed as hClient, not the wrapper's object address
// (which is what NppDockedWidgetData.client holds, and which a plugin has no way
// to know). NppBigSwitch.cpp:3221-3238's findDockedWidgetByWnd compares exactly
// this value against lParam.
- (nullable void *)panelClientHandle
{
	return (__bridge void *)_clientView;
}

// GetWindowRect(data.hClient) (DockingManager.cpp:590-593) — the window the
// plugin made, wherever the plugin put it. A plugin that built its view but
// never showed it has no window to measure, so the view's own frame gives the
// size and the screen gives the position; a view with no frame at all gets the
// default.
//
// The reference consults rcFloat *before* it measures anything
// (DockingManager.cpp:587-592: "if floated rect not set … ::GetWindowRect"), so
// a plugin that filled the field the header marks internal gets its own rect
// here too, converted from the record's y-down {left,top,right,bottom} to the
// NSRect -defaultFloatRectForWidget: converts back.
- (NSRect)panelDefaultFloatRect
{
	const CGFloat w = kPluginPanelDefaultW;
	const CGFloat h = kPluginPanelDefaultH;
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;

	const NppDockRect &r = _data.rcFloat;
	if (r.left != 0 || r.top != 0 || r.right != 0 || r.bottom != 0)
		return NSMakeRect((CGFloat)r.left, primaryH - (CGFloat)r.bottom,
		                  (CGFloat)(r.right - r.left), (CGFloat)(r.bottom - r.top));

	if (_clientView.window != nil)
		return _clientView.window.frame;

	NSRect f = _clientView.frame;
	if (f.size.width < 1 || f.size.height < 1)
		f = NSMakeRect(0, 0, w, h);

	return NSMakeRect(vf.origin.x + (vf.size.width - f.size.width) / 2.0,
	                  vf.origin.y + (vf.size.height - f.size.height) / 2.0,
	                  f.size.width, f.size.height);
}

// ---- DMN_* — the reference's SendNotify(hWnd, …) (DockingManager.cpp:741-749)
// goes to the plugin's window. Here the plugin's window is _clientView, so the
// notification is delivered by messaging it when it answers the method, and by
// the DockingDlgInterface default when it does not — NppDockingManager's
// -sendNotify:code:container: already holds those defaults for a panel that
// answers nothing, which is why the fall-throughs below say what they do.

- (BOOL)panelShouldClose
{
	// DMN_CLOSE: the reference reads DWLP_MSGRESULT back, so a window proc that
	// does not handle WM_NOTIFY leaves it 0 and the close proceeds.
	if ([_clientView respondsToSelector:@selector(panelShouldClose)])
		return [(id)_clientView panelShouldClose];
	return YES;
}

- (void)panelDockedToContainer:(NSInteger)iCont
{
	if ([_clientView respondsToSelector:@selector(panelDockedToContainer:)])
		[(id)_clientView panelDockedToContainer:iCont];
}

- (void)panelFloatingInContainer:(NSInteger)iCont
{
	if ([_clientView respondsToSelector:@selector(panelFloatingInContainer:)])
		[(id)_clientView panelFloatingInContainer:iCont];
}

- (void)panelSwitchedIn
{
	if ([_clientView respondsToSelector:@selector(panelSwitchedIn)])
		[(id)_clientView panelSwitchedIn];
}

- (void)panelSwitchedOff
{
	if ([_clientView respondsToSelector:@selector(panelSwitchedOff)])
		[(id)_clientView panelSwitchedOff];
}

- (void)panelFloatDropped
{
	if ([_clientView respondsToSelector:@selector(panelFloatDropped)])
		[(id)_clientView panelFloatDropped];
}

@end

// ---------------------------------------------------------------------------
// NppDockingManager (PluginDockRegistration) — the seam's other half
// ---------------------------------------------------------------------------
// The registration call lives here rather than in NppDockingManager.mm so that
// everything which knows what a plugin's record looks like is in one file, and
// so that the manager's own file keeps the line numbers its comments cite.
@implementation NppDockingManager (PluginDockRegistration)

- (void)registerPluginDockedWidgetData:(const DockedWidgetData &)data
{
	// NppBigSwitch.cpp:3246-3247 — getIntegralDockingData(*pData, iCont,
	// isVisible) then createDockableDlg(*pData, iCont, isVisible).
	// -registerDockablePanel: is that pair (NppDockingManager.mm:319-346): it
	// reads the persisted <PluginDlg> row for (pszModuleName, dlgID), so a plugin
	// panel comes back in the container and with the visibility the user left it
	// in, and then it creates the widget — which adopts the plugin's view into the
	// container's client zone (NppDockingContainerView.mm:270-271), the
	// counterpart of DockingCont.cpp:136's SetParent, and sends the DMN_DOCK or
	// DMN_FLOAT notification (DockingManager.cpp:690-696) that this panel forwards
	// to the plugin's view.
	[self registerDockablePanel:
		[[NppPluginDockPanel alloc] initWithDockedWidgetData:data]];
}

@end
