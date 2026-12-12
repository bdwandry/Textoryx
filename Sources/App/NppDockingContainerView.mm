// NppDockingContainerView.mm — see NppDockingContainerView.h.
// DockingCont.cpp port map: doDialog :85, createDockedWidget :119,
// removeDockedWidget :148, findDockedWidget* :167-191, setActiveTb :193-205,
// getActiveTb/getDataOfActiveTb/getDataOfVisTb/isTbVis :207-261,
// runProcCaption :282-457 (mouse), drawCaptionItem :475-609, isInRect :611-630,
// runProcTab :636-958 (mouse), drawTabItem :976-1053, run_dlgProc :1059-1253,
// onSize :1255-1367, doClose :1369-1426, showDockedWidget :1428,
// hideDockedWidget :1440-1491, viewDockedWidget :1493-1540, searchPosInTab
// :1542-1559, selectTab :1561-1660, updateCaption :1662-1699, focusClient
// :1701-1722.
//
// Tier-4 adaptations (documented in PLATFORM_MAPPING.md):
//   * The IDC_BTN_CAPTION / IDC_TAB_CONT / IDC_CLIENT_TAB child windows
//     become owner-drawn regions of this single flipped view (identical rect
//     arithmetic; the gripper hit-tests the sub-rects);
//   * Floating containers use a BORDERLESS window plus the same custom
//     caption bar instead of the OS WS_CAPTION chrome — the Windows title
//     bar routes SC_MOVE into the DMM_MOVE gripper, and only our own caption
//     can do that on macOS (caption drag / double-click dock-all / close work
//     identically docked and floating);
//   * NppDarkMode branches (dark caption/tab brushes) landed in Phase 55 —
//     DockingCont.cpp:492-499, :1004-1008 and :1045 verbatim; the dark theme's
//     close button stays the same CloseUp/CloseDown bitmap (the reference has
//     no dark variant). The Win32 tab up-down scroller for many tabs stays a
//     documented gap (real panels carry a handful of tabs); the 1s
//     ToolTip/hover plumbing becomes AppKit view tooltips.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDockingContainerView.h"

#import "NppDockingManager.h"
#import "NppDarkModeSupport.h"     // nppDarkModeNSColor (Phase 55)
#include "NppAppDefaults.h"   // nppLocalizedStr ("close-panel-tip")
#include "NppDarkMode.h"          // isEnabled + the palette (Phase 55)
#include "NppCommon.h"        // wstring2string

namespace {
// DockingCont.h:42-50 metrics (un-scaled — DPI pass Phase 18).
constexpr CGFloat kCaptionH   = nppDockHighCaption;      // 18
constexpr CGFloat kCaptionGap = nppDockCaptionGap;       // 2
constexpr CGFloat kClosePos   = nppDockCloseBtnPosLeft;  // 3 (left/top equal)
constexpr CGFloat kCloseSize  = nppDockCloseBtnSize;     // 12
constexpr CGFloat kIconSize   = nppDockTabIconSize;      // 16
constexpr CGFloat kIconPad    = nppDockTabIconPadding;   // 3
// DockingCont.cpp:1266 — tabDpiDynamicalHeight = 16 + 3*2 + 2 = 24.
constexpr CGFloat kTabStripH  = nppDockTabIconSize + nppDockTabIconPadding * 2 + nppDockCaptionGap;
// DockingCont.cpp:1084-1087 — the three tab-control calls, verbatim:
//   tabDpiPadding = scale(16 + 3*2) = 22
//   TCM_SETMINTABWIDTH 0, 22          → the floor
//   TabCtrl_SetPadding  11, 0         → the padding
//   TabCtrl_SetItemSize 44, 22        → the CEILING (2 * 22) and the row height
// The padding is inert here: TCM_SETPADDING only affects a control with
// TCS_MULTILINE, and DockingGUIWidget.rc:31-32 gives this one
// TCS_BOTTOM|TCS_OWNERDRAWFIXED and nothing else. So the strip's tabs are
// text-width sized, clamped to [22, 44] — which is what keeps a narrow docked
// container's tab strip inside the container at all.
constexpr CGFloat kTabMinW    = kIconSize + kIconPad * 2;          // 22
[[maybe_unused]] constexpr CGFloat kTabPadding = kTabMinW / 2;     // 11 (inert)
constexpr CGFloat kTabMaxW    = 2 * kTabMinW;                      // 44
constexpr CGFloat kTabRowH    = kTabMinW;                          // 22
// DockingCont.cpp:1645 — the selected tab's fake "icon space" before text.
const NSString *kFakeIconSpaces = @"        ";   // 8 spaces
// DockingCont.cpp:570 — the dark caption's close button is not a bitmap, it is
// this glyph drawn in the GUI font.
const NSString *kDockCloseGlyph = @"✕";

inline NSString *DockW2NS(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

// Light-mode colours (drawCaptionItem / drawTabItem light branches).
inline NSColor *clrActiveCaption() { return [NSColor colorWithSRGBRed:0x00/255.0 green:0x00/255.0 blue:0x80/255.0 alpha:1]; } // COLOR_ACTIVECAPTION
inline NSColor *clrCaptionText()   { return NSColor.whiteColor; }                                                              // COLOR_CAPTIONTEXT
inline NSColor *clrBtnFace()       { return [NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1]; }     // COLOR_BTNFACE / _3DFACE
inline NSColor *clrBtnShadow()     { return [NSColor colorWithSRGBRed:0x80/255.0 green:0x80/255.0 blue:0x80/255.0 alpha:1]; } // COLOR_BTNSHADOW
inline NSColor *clrSelBar()        { return [NSColor colorWithSRGBRed:250/255.0 green:170/255.0 blue:60/255.0 alpha:1]; }     // RGB(250,170,60)

// drawCaptionItem:492-499 + drawTabItem:1004-1008 / :1045 (Phase 55) — the dark
// theme replaces the caption/tab brushes with the palette pair and the pen and
// text ink with getEdgePen()/getTextColor().
inline BOOL dockDark(void) { return NppDarkMode::isEnabled() ? YES : NO; }
inline NSColor *clrEdge(void)
{
	return dockDark() ? nppDarkModeNSColor(NppDarkMode::getEdgeColor()) : clrBtnShadow();
}
inline NSColor *clrCaptionFill(BOOL isActive)
{
	if (dockDark())
		return nppDarkModeNSColor(isActive ? NppDarkMode::getCtrlBackgroundColor()
		                                  : NppDarkMode::getBackgroundColor());
	return isActive ? clrActiveCaption() : clrBtnFace();
}
inline NSColor *clrCaptionInk(BOOL isActive)
{
	// :498 SetTextColor(getTextColor()) in dark mode; the light theme keeps
	// COLOR_CAPTIONTEXT when active and the default ink otherwise.
	return dockDark() ? nppDarkModeNSColor(NppDarkMode::getTextColor())
	                  : (isActive ? clrCaptionText() : NSColor.blackColor);
}

NSFont *dockGUIFont()
{
	static NSFont *font = nil;   // default GUI font / smcaption → system 11
	static dispatch_once_t once;
	dispatch_once(&once, ^{ font = [NSFont systemFontOfSize:11]; });
	return font;
}

// Screen (y-down) conversion of a view-space rect.
NppDockRect DockRectInScreenOfWindow(NSRect r, NSWindow *win)
{
	if (!win)
		return NppDockRect{ (long)lround(r.origin.x), (long)lround(r.origin.y),
		                    (long)lround(r.size.width), (long)lround(r.size.height) };
	const NSRect screen = [win convertRectToScreen:NSRectFromCGRect(r)];
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	return NppDockRect{ (long)lround(screen.origin.x),
	                    (long)lround(primaryH - (screen.origin.y + screen.size.height)),
	                    (long)lround(screen.size.width),
	                    (long)lround(screen.size.height) };
}

// updateCaption :1684 — "name - addInfo".
NSString *DockCaptionFor(NppDockWidget *w)
{
	NSString *caption = w.panel.panelName;
	if ((w->_data.uMask & DWS_ADDINFO) && !w->_data.addInfo.empty())
		caption = [caption stringByAppendingFormat:@" - %@", DockW2NS(w->_data.addInfo)];
	return caption;
}
} // namespace

// Borderless windows refuse key/main status by default; the floating panel
// must take focus exactly like the WS_CAPTION popup on Windows.
@interface NppDockFloatWindow : NSWindow
@end
@implementation NppDockFloatWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
@end

@implementation NppDockWidget
@end

@implementation NppDockingContainerView
{
	NSMutableArray<NppDockWidget *> *_widgets;   // _dwDataVect (all members)
	NSMutableArray<NppDockWidget *> *_tabItems;  // tab strip items (visible)
	NSInteger _curSel;                           // TCM_GETCURSEL
	NSInteger _prevItem;                         // DockingCont::_prevItem
	BOOL _isFloating;
	BOOL _isActive;
	BOOL _contVisible;
	NSWindow *_floatWindow;
	NSView *_clientHost;                         // IDC_CLIENT_TAB

	NSRect _tabStripRect;                        // IDC_TAB_CONT region
	BOOL _tabStripShown;                         // IsWindowVisible(_hContTab)

	// caption mouse state (runProcCaption)
	BOOL _isMouseDown;
	BOOL _isMouseClose;
	BOOL _isMouseOver;
	// tab mouse state (runProcTab)
	BOOL _beginDrag;
	BOOL _dragFromTab;
	// tooltip bookkeeping
	BOOL _captionTruncated;
	NSTrackingArea *_track;

	NSImage *_closeUp;
	NSImage *_closeDown;
}

- (instancetype)initWithFloating:(BOOL)floating
{
	self = [super initWithFrame:NSMakeRect(0, 0, 200, 200)];
	if (self)
	{
		_widgets = [NSMutableArray array];
		_tabItems = [NSMutableArray array];
		_curSel = -1;
		_prevItem = 0;
		_isFloating = floating;
		_clientHost = [NSView new];
		[self addSubview:_clientHost];
		// The docked caption close button (CloseUp.bmp/CloseDown.bmp →
		// tools/convert_dock_icons.py → Resources/docking).
		_closeUp = [NSImage imageNamed:@"dock-close-up"];
		_closeDown = [NSImage imageNamed:@"dock-close-down"];
	}
	return self;
}

- (BOOL)isFlipped { return YES; }   // Windows y-down rect arithmetic verbatim

- (BOOL)isFloating      { return _isFloating; }
- (NSWindow *)floatWindow { return _floatWindow; }
- (BOOL)contVisible     { return _contVisible; }

// ---------------------------------------------------------------------------
// doDialog (DockingCont.cpp:85) — create + show/hide. The first floating call
// hosts the view in its own borderless window (see the header note).
// ---------------------------------------------------------------------------
- (void)doDialog:(BOOL)willBeShown
{
	[self doDialog:willBeShown floating:_isFloating];
}

- (void)doDialog:(BOOL)willBeShown floating:(BOOL)isFloating
{
	if (_floatWindow == nil && isFloating)
	{
		_isFloating = YES;
		_floatWindow = [[NppDockFloatWindow alloc]
			initWithContentRect:NSMakeRect(100, 100, 300, 200)
			          styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskResizable)
			            backing:NSBackingStoreBuffered
			              defer:NO];
		_floatWindow.releasedWhenClosed = NO;
		_floatWindow.movableByWindowBackground = NO;
		_floatWindow.hasShadow = YES;               // WS_THICKFRAME popup shadow
		_floatWindow.delegate = (id<NSWindowDelegate>)self;
		[_floatWindow setContentView:self];
		[self onSize];
	}

	_contVisible = willBeShown;
	if (_isFloating)
	{
		if (willBeShown)
			[_floatWindow makeKeyAndOrderFront:nil];
		else
			[_floatWindow orderOut:nil];
	}
	else
	{
		[super setHidden:!willBeShown];
	}
}

// reSizeToWH (Window.h:50) — MoveWindow(left, top, right-left, bottom-top):
// the argument is a COORDINATE-FORM rect {left, top, right, bottom} in screen
// y-down space (the rcFloat form the reference's GetWindowRect produces).
- (void)reSizeToWH:(const NppDockRect &)rc
{
	if (!_isFloating || !_floatWindow)
		return;
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	const CGFloat w = (CGFloat)(rc.right - rc.left);
	const CGFloat h = (CGFloat)(rc.bottom - rc.top);
	// screen y-down top → NS y-up bottom
	const NSRect ns = NSMakeRect((CGFloat)rc.left, primaryH - (CGFloat)rc.bottom, w, h);
	[_floatWindow setFrame:ns display:YES];
	[self onSize];
}

// ---------------------------------------------------------------------------
// Widget registry (DockingCont.cpp:119-261)
// ---------------------------------------------------------------------------
- (NppDockWidget *)createDockedWidget:(NppDockWidget *)widget
{
	// restore the float rect when the float container is fresh (:129-133)
	if (_isFloating && _tabItems.count == 0)
		[self reSizeToWH:widget->_data.rcFloat];

	if (widget.contentView.superview != _clientHost)
		[_clientHost addSubview:widget.contentView];
	widget.contentView.hidden = YES;   // viewDockedWidget shows the selected one

	[self viewDockedWidget:widget];     // :139 — adds the tab + selects
	[_widgets addObject:widget];        // :142 — attach to list (after view!)
	return widget;
}

- (void)removeDockedWidget:(NppDockWidget *)widget
{
	// :148-165 — the loop re-checks the size every iteration.
	for (NSUInteger iTb = 0; iTb < _widgets.count; ++iTb)
	{
		if (_widgets[iTb] == widget)
		{
			[self removeTab:widget];   // hideDockedWidget(hideClient = FALSE)
			[_widgets removeObjectAtIndex:iTb];
			// The record goes and the tab goes; the CLIENT WINDOW is left alone,
			// because the reference's removeDockedWidget deletes only its own copy
			// of the record — the window was already re-parented into the target
			// container by that container's createDockedWidget
			// (DockingCont.cpp:136), and toggleVisWidget moves a widget by running
			// the target's add BEFORE this removal (:836-853). Un-parenting here
			// therefore pulled the view out of the container it had just arrived
			// in, which is what a float or a dock does to every panel: the moved
			// panel's pixels simply disappeared. Dropping the view is right only
			// while this container still holds it — the close, where the panel is
			// going away rather than moving.
			if (widget.contentView.superview == _clientHost)
				[widget.contentView removeFromSuperview];
			return;
		}
	}
}

- (NppDockWidget *)findDockedWidgetByPanel:(id<NppDockablePanel>)panel
{
	for (NppDockWidget *w in _widgets)
		if (w.panel == panel)
			return w;
	return nil;
}

- (NppDockWidget *)findDockedWidgetByName:(NSString *)name
{
	NppDockWidget *found = nil;   // the reference keeps the LAST match
	for (NppDockWidget *w in _widgets)
		if ([DockW2NS(w->_data.name) isEqualToString:name])
			found = w;
	return found;
}

- (BOOL)updateInfoForPanel:(id<NppDockablePanel>)panel
{
	for (NppDockWidget *w in _widgets)
	{
		if (w.panel == panel)
		{
			[self updateCaption];
			return YES;
		}
	}
	return NO;
}

- (void)setActiveTab:(NppDockWidget *)widget
{
	[self setActiveTabAtIndex:[self searchPosInTab:widget]];
}

- (void)setActiveTabAtIndex:(NSInteger)iItem
{
	if (iItem < (NSInteger)_tabItems.count)
		[self selectTab:iItem];
}

- (NSInteger)activeTab { return _curSel; }

- (NppDockWidget *)dataOfActiveTab
{
	if (_curSel == -1 || _curSel >= (NSInteger)_tabItems.count)
		return nil;
	return _tabItems[(NSUInteger)_curSel];
}

- (NSArray<NppDockWidget *> *)dataOfAllTabs     { return [_widgets copy]; }
- (NSArray<NppDockWidget *> *)dataOfVisibleTabs { return [_tabItems copy]; }

- (BOOL)isTabVisible:(NppDockWidget *)widget { return [_tabItems containsObject:widget]; }

// ---------------------------------------------------------------------------
// viewDockedWidget / hideDockedWidget / selectTab (DockingCont.cpp:1428-1660)
// ---------------------------------------------------------------------------
- (void)showDockedWidget:(NppDockWidget *)widget visible:(BOOL)state
{
	if (state)
		[self viewDockedWidget:widget];
	else
		[self hideDockedWidget:widget hideClient:YES];
}

- (void)viewDockedWidget:(NppDockWidget *)widget
{
	// hide the currently active dialog (:1499-1511)
	if (_tabItems.count > 0)
	{
		NppDockWidget *cur = [self dataOfActiveTab];
		if (!cur)
			return;
		cur.contentView.hidden = YES;
	}

	// create the tab if it does not exist yet (:1513-1529)
	const NSInteger iTabPos = [self searchPosInTab:widget];
	if (iTabPos == -1)
	{
		const NSUInteger iItemCnt = _tabItems.count;
		[_tabItems addObject:widget];
		[self selectTab:(NSInteger)iItemCnt];
	}
	else
		[self selectTab:iTabPos];

	// show the container + tell the manager to re-stack (:1531-1536)
	if (!_contVisible)
	{
		[self doDialog:YES];
		[_manager resize];
	}

	[self onSize];
}

- (NSInteger)hideDockedWidget:(NppDockWidget *)widget hideClient:(BOOL)hideClient
{
	const NSInteger iItem = [self searchPosInTab:widget];
	// hadFocus = IsChild(hClient, GetFocus()) (:1443)
	const BOOL hadFocus = [[self class] view:widget.contentView
	            containsFirstResponderOfWindow:[self window]];

	const NSUInteger idx = [_tabItems indexOfObject:widget];
	if (idx == NSNotFound)
	{
		[self onSize];
		return iItem;
	}
	[_tabItems removeObjectAtIndex:idx];

	if (_tabItems.count != 0)
	{
		NSInteger i = iItem;
		if (i == (NSInteger)_tabItems.count)
			--i;
		_prevItem = i;
		[self selectTab:i];
	}
	else
	{
		// hide the container + resize (:1467-1480)
		_curSel = -1;
		[self doDialog:NO];
		if (!_isFloating)
			[_manager resize];
		if (hadFocus)
			[[self window] makeFirstResponder:nil];
	}

	// keep sure that the client is hidden (:1482-1486)
	if (hideClient)
		widget.contentView.hidden = YES;

	[self onSize];
	return iItem;
}

- (NSInteger)removeTab:(NppDockWidget *)widget
{
	return [self hideDockedWidget:widget hideClient:NO];
}

- (NSInteger)searchPosInTab:(NppDockWidget *)widget
{
	const NSUInteger idx = [_tabItems indexOfObject:widget];
	return idx == NSNotFound ? -1 : (NSInteger)idx;
}

- (void)selectTab:(NSInteger)iTab
{
	if (iTab == -1 || iTab >= (NSInteger)_tabItems.count)
		return;

	// show the new active dialog + DMN_SWITCHIN (:1572-1589)
	NppDockWidget *widget = _tabItems[(NSUInteger)iTab];
	widget.contentView.hidden = NO;
	if ([[self window] isKeyWindow])
		[[self window] makeFirstResponder:widget.contentView];
	if ([widget.panel respondsToSelector:@selector(panelSwitchedIn)])
		[widget.panel panelSwitchedIn];

	if ((NSUInteger)iTab != _prevItem && _prevItem < _tabItems.count)
	{
		// hide the previous dialog + DMN_SWITCHOFF (:1591-1608)
		NppDockWidget *prev = _tabItems[_prevItem];
		prev.contentView.hidden = YES;
		if ([prev.panel respondsToSelector:@selector(panelSwitchedOff)])
			[prev.panel panelSwitchedOff];
	}

	_curSel = iTab;
	_prevItem = iTab;

	[self updateCaption];
	[self onSize];
}

// doClose (DockingCont.cpp:1369) — active tab first, optionally all.
- (void)doClose:(BOOL)closeAll
{
	NppDockWidget *cur = [self dataOfActiveTab];
	if (cur && [_manager dmmClose:self])
		[self hideDockedWidget:cur hideClient:YES];

	if (closeAll)
	{
		const NSInteger nbItem = (NSInteger)_tabItems.count;
		NSInteger iItemOff = 0;
		for (NSInteger iItem = 0; iItem < nbItem; ++iItem)
		{
			[self selectTab:iItemOff];
			NppDockWidget *w = (iItemOff < (NSInteger)_tabItems.count)
			                     ? _tabItems[(NSUInteger)iItemOff] : nil;
			if (!w)
				continue;
			if ([_manager dmmClose:self])
				[self hideDockedWidget:w hideClient:YES];
			else
				++iItemOff;   // vetoed panels stay, the loop moves on
		}
	}

	// hide the container when everything closed (:1418-1425)
	if (_tabItems.count == 0)
	{
		[self doDialog:NO];
		[_manager resize];
	}
}

// updateCaption (DockingCont.cpp:1662) — "name - addInfo".
- (BOOL)updateCaption
{
	if (_tabItems.count == 0)
		return NO;
	NppDockWidget *w = [self dataOfActiveTab];
	if (!w)
		return NO;

	// Keep the record's *name* in sync with the panel, which is what the
	// reference's record holds: DockingCont.cpp:1681 reads dwData->pszName and
	// only *derives* the "name - addInfo" caption from it, it never writes the
	// caption back into the record. Writing the caption there instead (an earlier
	// reading of "keep the record") made the record read as "Doc List - …" to the
	// two places that legitimately read pszName — findDockedWidgetByName (:178,
	// which is NPPM_DMMVIEWOTHERTAB's lookup) and the name check the <PluginDlg>
	// collector makes (NppDockingManager.mm:1246) — so a panel with DWS_ADDINFO
	// could not be raised by name and got the caption persisted as its name.
	w->_data.name = string2wstring(std::string([w.panel.panelName UTF8String]));
	[self setNeedsDisplay:YES];
	return YES;
}

// focusClient (DockingCont.cpp:1701) — focus the active panel unless the
// DM_NOFOCUSWHILECLICKINGCAPTION marker is set.
- (void)focusClient
{
	NppDockWidget *w = [self dataOfActiveTab];
	if (!w)
		return;
	if (!w->_data.addInfo.empty() && w->_data.addInfo == DM_NOFOCUSWHILECLICKINGCAPTION)
		return;
	NSWindow *win = [self window];
	if (win)
	{
		[win makeFirstResponder:w.contentView];
		// focusWndProc WM_SETFOCUS port (DockingManager.cpp:52-58): focus
		// changes re-evaluate every container's active (caption) state.
		[_manager refreshActiveStates];
	}
}

// ---------------------------------------------------------------------------
// onSize (DockingCont.cpp:1255) — the layout pass. Ported with the
// reference's coordinate-form RECT {left, top, right, bottom} (y-down, the
// flipped view makes NSView coords match) so every SetWindowPos maps to
// NSMakeRect(x, y, w, h) with the same MoveWindow(left, top, right, height)
// argument convention.
// ---------------------------------------------------------------------------
- (void)onSize
{
	const NSInteger nbTab = (NSInteger)_tabItems.count;
	if (nbTab == 0)
		return;

	// getClientRect → coordinate form {left, top, right, bottom}
	const NSRect b = self.bounds;
	const CGFloat L = 0, T = 0, R = NSWidth(b), B = NSHeight(b);

	NSRect rcClientPos;
	NSRect rcTabPos = NSZeroRect;

	if (!_isFloating)
	{
		// caption across the top (rc.top += caption; rc.bottom -= caption)
		CGFloat rcTop = T + kCaptionH;
		CGFloat rcBottom = B - kCaptionH;

		CGFloat iTabOff = 0;
		if (nbTab >= 2)
		{
			// tab strip: top = (rc.bottom + rc.top) - (tabH + gap), height = tabH
			const CGFloat tabTop = (rcBottom + rcTop) - (kTabStripH + kCaptionGap);
			rcTabPos = NSMakeRect(L, tabTop, R - L, kTabStripH);
			iTabOff = kTabStripH;
		}

		// client: rcTemp.top += gap; rcTemp.bottom -= (iTabOff + gap)
		const CGFloat cTop = rcTop + kCaptionGap;
		const CGFloat cHeight = (rcBottom - (iTabOff + kCaptionGap));
		rcClientPos = NSMakeRect(L, cTop, R - L, cHeight);
	}
	else
	{
		// floating: update rcFloat for every member (:1308-1312)
		for (NppDockWidget *w in _widgets)
			w->_data.rcFloat = [self windowFloatRect];

		if (nbTab >= 2)
		{
			const CGFloat tabTop = B - (kTabStripH + kCaptionGap);
			rcTabPos = NSMakeRect(L, tabTop, R - L, kTabStripH);
		}
		// client: rcTemp.bottom -= ((nbTab == 1) ? 0 : tabH). The reference
		// starts the client at rc.top because the floating window carries a
		// native WS_CAPTION and hides the internal caption (:98 SW_HIDE);
		// the borderless float window (Tier-4 adaptation) keeps the internal
		// caption visible, so the client is inset below it.
		const CGFloat cBottom = B - ((nbTab == 1) ? 0 : kTabStripH);
		rcClientPos = NSMakeRect(L, T + kCaptionH, R - L, cBottom - T - kCaptionH);
	}

	_clientHost.frame = rcClientPos;
	for (NppDockWidget *w in _tabItems)
	{
		// SetWindowPos(hClient, 0, 0, rcTemp.right, rcTemp.bottom) — client
		// fills the client host at origin 0,0.
		w.contentView.frame = NSMakeRect(0, 0, NSWidth(rcClientPos), NSHeight(rcClientPos));
		// DMN_FLOATDROPPED to every tab item on every layout pass (:1347-1365)
		if ([w.panel respondsToSelector:@selector(panelFloatDropped)])
			[w.panel panelFloatDropped];
	}

	_tabStripRect = rcTabPos;
	_tabStripShown = (nbTab >= 2);
	[self setNeedsDisplay:YES];
}

// getWindowRect → rcFloat form: COORDINATE form {left, top, right, bottom} in
// screen y-down space (matching the reference's GetWindowRect into rcFloat).
- (NppDockRect)windowFloatRect
{
	if (!_isFloating || !_floatWindow)
		return NppDockRect{ 0, 0, 0, 0 };
	const NSRect f = _floatWindow.frame;
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	const long x = (long)lround(f.origin.x);
	const long y = (long)lround(primaryH - f.origin.y - f.size.height);   // top
	return NppDockRect{ x, y, x + (long)lround(f.size.width),
	                    y + (long)lround(f.size.height) };
}

// ---------------------------------------------------------------------------
// Drawing — WM_ERASEBKGND (:1110) + the tab control's WM_PAINT (:655) +
// drawCaptionItem (:475) + drawTabItem (:976).
//
// The reference owns the caption and the tab strip as two owner-drawn child
// windows; the port draws both as regions of this one view (header note), so
// the children's paint order becomes this method's order: erase, caption, tabs.
// Every offset below is the reference's own integer. GDI computes all of these
// rects in whole pixels and its divisions floor, so the port floors too: a
// half-point here is a device pixel of softness on a Retina display, and the
// reference never produces one.
// ---------------------------------------------------------------------------
- (void)drawRect:(NSRect)dirtyRect
{
	const NSRect b = self.bounds;

	// WM_ERASEBKGND (:1110-1132): COLOR_3DFACE (dark: getDlgBackgroundBrush())
	// over the client rect, with the caption, tab-strip and client rects
	// excluded. All three are painted below, each from that same brush or its
	// own, so the exclusion is invisible — including the 2pt of strip above the
	// tab row, which is the tab control's own erase (:642-654) and is the same
	// dialog brush.
	NSColor *bg = dockDark() ? nppDarkModeNSColor(NppDarkMode::getDlgBackgroundColor())
	                       : clrBtnFace();
	[bg setFill];
	NSRectFill(b);

	[self drawCaptionInRect:self.captionRect];

	if (_tabStripShown)
		[self drawTabStripInRect:_tabStripRect];
}

// The tab control's own paint. Light mode: comctl32 draws the tab shapes and the
// subclass only owner-draws their contents, so what reaches the screen is the
// container's COLOR_BTNFACE behind each tab plus what drawTabItem adds. Dark
// mode: WM_PAINT (:655-756) takes the control over — fill the strip with the
// dialog brush, then for every tab draw the getEdgePen() separators and the item
// clipped to the item rect shrunk by one on the right and moved DOWN by
// scale(CAPTION_GAP * 2) (:714-715). The separators are drawn before that clip
// is set, so they keep the full height of the moved rect.
- (void)drawTabStripInRect:(NSRect)strip
{
	for (NSUInteger i = 0; i < _tabItems.count; ++i)
	{
		const BOOL selected = ((NSInteger)i == _curSel);
		NSRect rc = [self tabRectAtIndex:i];
		if (!dockDark())
		{
			[self drawTabItem:_tabItems[i] inRect:rc selected:selected];
			continue;
		}

		rc.size.width -= 1;					// :713 rcItem.right -= 1
		rc.origin.y += kCaptionGap * 2;		// :714 OffsetRect(0, scale(2 * gap))

		[clrEdge() setFill];				// :716-731 the two Polyline edges
		if (i == 0)
			NSRectFill(NSMakeRect(rc.origin.x - 1, rc.origin.y, 1, rc.size.height));
		NSRectFill(NSMakeRect(NSMaxX(rc), rc.origin.y, 1, rc.size.height));

		[NSGraphicsContext saveGraphicsState];
		[[NSBezierPath bezierPathWithRect:rc] addClip];	// :733-735
		[self drawTabItem:_tabItems[i] inRect:rc selected:selected];
		[NSGraphicsContext restoreGraphicsState];
	}
}

// drawCaptionItem (:475-609). The fill, the grid and the text rect all come out
// of the same block (:511-536), and its shape is what the port had wrong: the
// grid runs in the INACTIVE branch only — dark mode changes the pen and the
// brushes, not which branch is taken, so an active dark caption has no frame —
// and the fill is the whole rect when active but one point narrower and shorter
// when not, because the reference decrements rc.right/rc.bottom *after* FillRect
// in the active branch and *before* it in the inactive one.
- (void)drawCaptionInRect:(NSRect)rc
{
	NppDockWidget *w = [self dataOfActiveTab];
	NSString *caption = w ? DockCaptionFor(w) : @"";

	NSRect rcFill = rc;
	if (_isActive)
	{
		[clrCaptionFill(YES) setFill];
		NSRectFill(rcFill);					// :518 — FillRect on the whole rcItem
		rcFill.size.width -= 1;				// :519-520 — the shrink comes after
		rcFill.size.height -= 1;
	}
	else
	{
		rcFill.size.width -= 1;				// :525-526 — the shrink comes first
		rcFill.size.height -= 1;
		[clrCaptionFill(NO) setFill];
		NSRectFill(rcFill);
		// :531-535 — the grid: MoveToEx(left,top) then four LineTo's over the
		// SHRUNK rect, so the four one-point bands land on columns 0 and width-2
		// and rows 0 and height-2, and the caption's last column and last row keep
		// the container's own erase brush. Stroking a path inset by half a point
		// puts them a device pixel inside, and framing the full rect puts them one
		// outside; NSFrameRectWithWidth over the filled rect is the same four bands
		// GDI lays down.
		[clrEdge() setFill];
		NSFrameRectWithWidth(rcFill, 1);
	}

	// text: rc.left+2, rc.top+1, rc.right-16 (the close-button reserve) on the
	// shrunk rect — so the text zone is width-19 wide, not width-18 (:539-541).
	// DT_LEFT|DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS|DT_NOPREFIX.
	const NSRect rcText = self.captionTextRect;
	NSDictionary *attrs = @{ NSFontAttributeName : dockGUIFont(),
	                         NSForegroundColorAttributeName : clrCaptionInk(_isActive) };
	const NSSize need = [caption sizeWithAttributes:attrs];
	// :550-552 — _bCaptionTT, the truncation flag that arms the hover tooltip.
	_captionTruncated = (need.width > rcText.size.width);
	if (_captionTruncated)
	{
		NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
		ps.lineBreakMode = NSLineBreakByTruncatingTail;
		attrs = @{ NSFontAttributeName : dockGUIFont(),
		           NSForegroundColorAttributeName : clrCaptionInk(_isActive),
		           NSParagraphStyleAttributeName : ps };
	}
	[caption drawInRect:NSMakeRect(rcText.origin.x,
	                               rcText.origin.y + floor((rcText.size.height - need.height) / 2.0),
	                               rcText.size.width, rcText.size.height)
	         withAttributes:attrs];

	if (dockDark())
	{
		// :561-579 — dark mode draws no bitmap at all: the glyph "✕" in the
		// default GUI font, DT_CENTER|DT_VCENTER over the 15pt box at the right
		// of the caption, so the glyph is centred 7.5pt in from the right edge
		// rather than boxed in the bitmap's 12pt frame — and white while the
		// pointer holds it down. (_hFont and _hFontCaption are one face here: the
		// port's chrome font is the documented macOS-system-font mapping,
		// PLATFORM_MAPPING.md row 154.)
		const NSRect rcGlyph = self.captionCloseRect;
		NSDictionary *ga = @{ NSFontAttributeName : dockGUIFont(),
			NSForegroundColorAttributeName :
			    (_isMouseOver && _isMouseDown) ? NSColor.whiteColor
			                                   : clrCaptionInk(_isActive) };
		const NSSize gs = [kDockCloseGlyph sizeWithAttributes:ga];
		// DT_VCENTER|DT_CENTER (:575): the glyph is centred in the box on BOTH axes,
		// so it is drawn at the box's middle, not at its left edge — a 15pt box is
		// wider than the glyph, and left-aligned drawing moves the whole button.
		[kDockCloseGlyph drawInRect:NSMakeRect(rcGlyph.origin.x + floor((rcGlyph.size.width - gs.width) / 2.0),
			rcGlyph.origin.y + floor((rcGlyph.size.height - gs.height) / 2.0),
			rcGlyph.size.width, rcGlyph.size.height) withAttributes:ga];
	}
	else
	{
		// :575-604 — the light theme BitBlts CloseUp / CloseDown at
		// (right - bmpWidth - posLeft, posTop), 12x12, SRCCOPY.
		NSImage *img = ((_isMouseOver && _isMouseDown) ? _closeDown : _closeUp);
		if (img)
			[img drawInRect:self.captionCloseRect fromRect:NSZeroRect
			      operation:NSCompositingOperationCopy fraction:1.0];
	}
}

- (void)drawTabItem:(NppDockWidget *)widget inRect:(NSRect)rc selected:(BOOL)selected
{
	// :1004-1017 — dark mode fills EVERY tab with the palette pair and then moves
	// the rect the icon and text are drawn in UP by one point
	// (OffsetRect(&rc, 0, -onePadding)); the light theme paints nothing but the
	// selected tab's 4pt RGB(250,170,60) bar.
	if (dockDark())
	{
		NSColor *tabFill = nppDarkModeNSColor(selected ? NppDarkMode::getCtrlBackgroundColor()
		                                              : NppDarkMode::getBackgroundColor());
		[tabFill setFill];
		NSRectFill(rc);
		rc.origin.y -= 1;					// :1010 — the icon and text follow
	}
	else if (selected)
	{
		[clrSelBar() setFill];
		NSRectFill(NSMakeRect(rc.origin.x, NSMaxY(rc) - 4, rc.size.width, 4));
	}

	// icon (:1020-1032): selected → left + padding; unselected → centred in the
	// tab. Both offsets are integer divisions in the reference — (w - 16 + 1) / 2
	// and (h - 16 - 1) / 2 — and they floor, which is half a point higher than
	// the true quotient and is where the icon lands in the reference's pixels.
	if (widget->_data.hasIconTab &&
	    [widget.panel respondsToSelector:@selector(panelIcon)])
	{
		NSImage *img = [widget.panel panelIcon];
		if (img)
		{
			const CGFloat ix = rc.origin.x + (selected ? kIconPad
			                            : floor((rc.size.width - kIconSize + 1) / 2.0));
			const CGFloat iy = rc.origin.y + floor((rc.size.height - kIconSize - 1) / 2.0);
			[img drawInRect:NSMakeRect(ix, iy, kIconSize, kIconSize)
			       fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1.0];
		}
	}

	// text — only the selected tab draws it (:1032-1050). The icon's space is
	// reserved by moving rc.left, so the text starts one padding after it.
	if (selected)
	{
		NSRect rcText = rc;
		if (widget->_data.hasIconTab)
			rcText.origin.x += kIconSize + kIconPad * 2;	// :1032
		rcText.size.width = NSMaxX(rc) - rcText.origin.x;
		// :1036-1042 — dark mode lifts the text a further
		// 3 * onePadding / 2 - 1 = 0 points at the port's fixed 100% scale, so
		// the expression is written out rather than silently dropped.
		if (dockDark())
			rcText.origin.y -= (3 * 1 / 2 - 1);
		// :1045 — getTextColor() in dark mode, RGB(0,0,0) otherwise (the local is
		// named _unselectedColor; it is the colour of the SELECTED tab's text).
		NSDictionary *attrs = @{ NSFontAttributeName : dockGUIFont(),
		                         NSForegroundColorAttributeName :
		                             dockDark() ? nppDarkModeNSColor(NppDarkMode::getTextColor())
		                                        : NSColor.blackColor };
		const NSSize sz = [widget.panel.panelName sizeWithAttributes:attrs];
		[widget.panel.panelName drawInRect:NSMakeRect(rcText.origin.x,
			rcText.origin.y + floor((rcText.size.height - sz.height) / 2.0),
			rcText.size.width, rcText.size.height)
			withAttributes:attrs];
	}
}

// Tab widths (selectTab :1612-1650 + the TCM sizing at :1084-1087): unselected tabs
// carry an empty label, the selected one "        " + the WIDEST tab name (the fake
// icon space), and TCS_OWNERDRAWFIXED makes that one width apply to every tab.
- (CGFloat)tabWidthAtIndex:(NSUInteger)i
{
	(void)i;
	// TCS_OWNERDRAWFIXED (DockingGUIWidget.rc:31-32): the tab control draws
	// every tab at the same width — the widest item's.
	NSString *maxTxt = @"";
	for (NppDockWidget *w in _tabItems)
	{
		const NSSize sz = [w.panel.panelName sizeWithAttributes:@{ NSFontAttributeName : dockGUIFont() }];
		const NSSize mx = [maxTxt sizeWithAttributes:@{ NSFontAttributeName : dockGUIFont() }];
		if (sz.width > mx.width)
			maxTxt = w.panel.panelName;
	}
	const NSString *label = [kFakeIconSpaces stringByAppendingString:maxTxt];
	const NSSize sz = [label sizeWithAttributes:@{ NSFontAttributeName : dockGUIFont() }];
	// GetTextExtentPoint32 answers in whole pixels, and every consumer of the
	// width here — the tab rects, the separators, the hit test — is integral in
	// the reference. A fractional width would put a different tab edge on a
	// different device pixel for every tab, which is not a state the reference
	// can be in.
	//
	// Then the clamp the reference itself installs: TabCtrl_SetItemSize(44, 22)
	// caps the item width and TCM_SETMINTABWIDTH(22) floors it. Without the cap a
	// docked container narrower than the widest panel name runs its tabs off the
	// container's right edge — the reference cannot, because 44pt of tab in a
	// 200pt strip is four tabs before it needs its scroll arrows.
	return MIN(kTabMaxW, MAX(kTabMinW, round(sz.width)));
}

- (NSRect)tabRectAtIndex:(NSUInteger)i
{
	CGFloat x = _tabStripRect.origin.x;
	for (NSUInteger k = 0; k < i && k < _tabItems.count; ++k)
		x += [self tabWidthAtIndex:k];
	const CGFloat w = [self tabWidthAtIndex:i];
	// TCS_BOTTOM: the tab row sits at the bottom of the strip control
	return NSMakeRect(x, NSMaxY(_tabStripRect) - kTabRowH, w, kTabRowH);
}

// ---------------------------------------------------------------------------
// Mouse — runProcCaption (:282) + runProcTab (:636) + isInRect (:611).
// ---------------------------------------------------------------------------
typedef NS_ENUM(NSInteger, DockMousePos) { DockPosOutside, DockPosCaption, DockPosClose };

// isInRect (:611-630) — caption zone vs close-button zone. The reference
// measures against the _hCaption BUTTON window's rect (MapWindowPoints of the
// screen rect into itself), i.e. the caption strip only — height
// _captionHeightDynamic, not the whole container.
- (DockMousePos)isInRectAtX:(CGFloat)x y:(CGFloat)y
{
	const CGFloat w = self.bounds.size.width;
	const CGFloat h = kCaptionH;
	if (x > 0 && x < w - kCaptionH && y > 0 && y < h)
		return DockPosCaption;
	if (x > w - (kCloseSize + kClosePos) && x < w - kClosePos &&
	    y > kClosePos && y < h - kClosePos)
		return DockPosClose;
	return DockPosOutside;
}

// The reference re-queries GetCursorPos → caption coordinates (:359-360).
- (DockMousePos)captionPosAtCurrentMouse
{
	const NSPoint p = [self convertPoint:NSApp.currentEvent.locationInWindow fromView:nil];
	return [self isInRectAtX:p.x y:p.y];
}

- (void)mouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];

	// WM_LBUTTONDBLCLK (:346-352 caption / :777-781 tab) — AppKit folds the
	// double click into the second mouseDown.
	if (event.clickCount >= 2)
	{
		_isMouseDown = NO;
		_beginDrag = NO;
		if (_tabStripShown && NSPointInRect(p, _tabStripRect))
			[_manager dmmToggleFloatDock:self];   // runProcTab :779
		else if ([self isInRectAtX:p.x y:p.y] == DockPosCaption)
		{
			// WM_LBUTTONDBLCLK on the caption floats all; WM_NCLBUTTONDBLCLK
			// on the floating title bar docks all (:1159-1178). With the
			// custom caption both paths live here.
			if (_isFloating)
				[_manager dmmDockAll:self];
			else
				[_manager dmmFloatAll:self];
		}
		[self focusClient];
		return;
	}

	// tab strip first (the tab control is a sibling window on top)
	if (_tabStripShown && NSPointInRect(p, _tabStripRect))
	{
		_beginDrag = YES;   // runProcTab WM_LBUTTONDOWN
		return;
	}

	// caption
	_isMouseDown = YES;
	if ([self isInRectAtX:p.x y:p.y] == DockPosClose)
	{
		_isMouseClose = YES;
		_isMouseOver = YES;
		[self setNeedsDisplay:YES];
	}
	[self focusClient];
}

- (void)mouseUp:(NSEvent *)event
{
	if (_beginDrag)
	{
		// runProcTab WM_LBUTTONUP → selectTab(TCM_HITTEST) (:763-776)
		const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
		[self selectTab:[self tabIndexAtPoint:p]];
		_beginDrag = NO;
		return;
	}

	_isMouseDown = NO;
	if (_isMouseClose)
	{
		if (_isMouseOver)
			[self doClose:(event.modifierFlags & NSEventModifierFlagShift) != 0];   // :337
		_isMouseClose = NO;
		_isMouseOver = NO;
		[self setNeedsDisplay:YES];
	}
	[self focusClient];
}

- (void)mouseDragged:(NSEvent *)event
{
	if (_beginDrag)
	{
		// runProcTab WM_MOUSEMOVE with button (:821-829): select the hovered
		// tab, then hand over to the gripper with dragFromTab.
		const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
		const NSInteger iItem = [self tabIndexAtPoint:p];
		if (iItem >= 0)
			[self selectTab:iItem];
		_dragFromTab = YES;
		_beginDrag = NO;
		[_manager dmmMove:self];
		return;
	}

	if (_isMouseDown && !_isMouseClose)
	{
		// runProcCaption WM_MOUSEMOVE (:362-372): dragging while still on the
		// caption starts the container move.
		if ([self captionPosAtCurrentMouse] == DockPosCaption)
		{
			_dragFromTab = NO;
			_isMouseDown = NO;
			[_manager dmmMove:self];
		}
		else
		{
			_isMouseDown = NO;
		}
	}
	else if (_isMouseClose)
	{
		// close-button hover tracking (:378-389)
		const BOOL old = _isMouseOver;
		_isMouseOver = ([self captionPosAtCurrentMouse] == DockPosClose);
		if (_isMouseOver != old)
			[self setNeedsDisplay:YES];
	}
}

- (void)otherMouseDown:(NSEvent *)event
{
	// WM_MBUTTONUP port (runProcTab :782-809) — middle button closes the tab
	// under the cursor (three-button mice; documented for trackpads).
	if (event.buttonNumber != 2 || !_tabStripShown)
		return;
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const NSInteger iItem = [self tabIndexAtPoint:p];
	if (iItem < 0)
		return;
	[self selectTab:iItem];
	NppDockWidget *w = _tabItems[(NSUInteger)iItem];
	if (!w)
		return;
	if ([_manager dmmClose:self])
		[self hideDockedWidget:w hideClient:YES];
}

// 1s hover tooltips (WM_MOUSEHOVER :413-434 / :882-906) become AppKit view
// tooltips refreshed on mouseMoved.
- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	if (_track)
		[self removeTrackingArea:_track];
	_track = [[NSTrackingArea alloc] initWithRect:self.bounds
			options:(NSTrackingActiveInKeyWindow | NSTrackingMouseMoved | NSTrackingInVisibleRect)
			  owner:self userInfo:nil];
	[self addTrackingArea:_track];
}

- (void)mouseMoved:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	if (_tabStripShown && NSPointInRect(p, _tabStripRect))
	{
		const NSInteger iItem = [self tabIndexAtPoint:p];
		if (iItem >= 0 && iItem != _curSel && iItem < (NSInteger)_tabItems.count)
			[self setToolTip:_tabItems[(NSUInteger)iItem].panel.panelName];
		else
			[self setToolTip:nil];
		return;
	}
	if ([self isInRectAtX:p.x y:p.y] == DockPosClose)
		[self setToolTip:DockW2NS(nppLocalizedStr(L"close-panel-tip", L"Close"))];
	else if (_captionTruncated)
		[self setToolTip:[self dataOfActiveTab].panel.panelName];
	else
		[self setToolTip:nil];
}

// ---------------------------------------------------------------------------
// Gripper surface (DockingCont.h:58-118)
// ---------------------------------------------------------------------------
- (BOOL)takeDragFromTab
{
	const BOOL v = _dragFromTab;
	_dragFromTab = NO;
	return v;
}

- (CGFloat)captionHeight { return kCaptionH; }

- (NSRect)captionRect
{
	// The strip this view paints and lays out the client below: HIGH_CAPTION at
	// the top, docked or floating alike. The reference hides its caption when
	// floating (DockingCont.cpp:98) because the float window carries a native
	// WS_CAPTION; the port's borderless float window keeps the internal strip
	// (onSize's documented adaptation), so the painted strip is the same rect
	// either way here. The GRIPPER's hit region is a different thing — see
	// captionScreenRect, which follows getCaptionWnd and takes the whole window
	// of a float.
	return NSMakeRect(0, 0, self.bounds.size.width, kCaptionH);
}

// The caption's text zone: the shrunk rect (drawCaptionItem's rc is one point
// narrower and shorter than rcItem in both branches) inset 2 left and 1 top, and
// 16 off the right for the close button (:539-541). For a w-wide caption that is
// a rect of width w-19 — one point narrower than "width minus 18", which is what
// reading the three insets as offsets from the *unshrunk* rect gives you, and the
// difference is the last pixel of the ellipsis.
- (NSRect)captionTextRect
{
	const NSRect rc = self.captionRect;
	return NSMakeRect(NSMinX(rc) + 2, NSMinY(rc) + 1,
	                  NSWidth(rc) - 1 - 16 - 2, NSHeight(rc) - 1);
}

// The close button's box: the 12pt bitmap at (right - 12 - 3, top + 3) in the
// light theme (:597-600), and the 15pt box the dark theme centres its glyph in
// (:570-571, `rc.left = rc.right - _closeButtonWidth - _closeButtonPosLeftDynamic`
// with the original rcItem, so the box runs to the caption's right edge).
- (NSRect)captionCloseRect
{
	const NSRect rc = self.captionRect;
	return dockDark()
		? NSMakeRect(NSMaxX(rc) - kCloseSize - kClosePos, NSMinY(rc),
		             kCloseSize + kClosePos, NSHeight(rc))
		: NSMakeRect(NSMaxX(rc) - kCloseSize - kClosePos, NSMinY(rc) + kClosePos,
		             kCloseSize, kCloseSize);
}

- (NSRect)tabStripRect { return _tabStripRect; }

- (BOOL)isActiveCaption { return _isActive; }

// NPP_QA_PHASE84 (qa/phase84) — the caption and tab arithmetic, asserted against
// DockingCont's own constants and logged for the harness to read.
//
// The numbers below are restated from the reference (HIGH_CAPTION 18,
// CAPTION_GAP 2, CLOSEBTN_POS_LEFT/TOP 3, g_dockingContCloseBtnSize 12,
// g_dockingContTabIconSize 16, g_dockingContTabIconPadding 3 — DockingCont.h:43-51
// — and the strip height 16 + 3*2 + 2 = 24 and the tab floor 16 + 3*2 = 22 from
// DockingCont.cpp:1084-1087 and :1266) rather than read from the constants this
// file draws with. An assertion that quoted the formulas under test would move
// with them, and a check that cannot disagree with the code is not a check.
- (void)qa84LogChecks
{
	const CGFloat W = NSWidth(self.bounds);
	const CGFloat H = NSHeight(self.bounds);
	NSInteger bad = 0, total = 0;

#define P84EQ(name, want, got) do {												\
		const double g_ = (double)(got), w_ = (double)(want);					\
		const BOOL ok_ = fabs(g_ - w_) < 0.001;									\
		++total;																	\
		if (!ok_) ++bad;															\
		NSLog(@"p84: check %-16s got %g want %g %@", #name, g_, w_,				\
		      ok_ ? @"ok" : @"FAIL");											\
	} while (0)

	P84EQ(captionHeight, 18, NSHeight(self.captionRect));
	P84EQ(captionX, 0, NSMinX(self.captionRect));
	P84EQ(captionY, 0, NSMinY(self.captionRect));
	P84EQ(captionWidth, W, NSWidth(self.captionRect));
	// :539-541 — 2 in from the left, 1 from the top, 16 off the right of a rect
	// already one narrower: width - 19, and the last point of it is the ellipsis.
	P84EQ(textX, 2, NSMinX(self.captionTextRect));
	P84EQ(textY, 1, NSMinY(self.captionTextRect));
	P84EQ(textWidth, W - 19, NSWidth(self.captionTextRect));
	// :597-600 light / :570-571 dark — the box starts 15pt in from the right edge
	// either way; only its size differs (12x12 bitmap at y=3, 15x18 glyph box).
	P84EQ(closeX, W - 15, NSMinX(self.captionCloseRect));
	if (dockDark())
	{
		P84EQ(closeY, 0, NSMinY(self.captionCloseRect));
		P84EQ(closeWidth, 15, NSWidth(self.captionCloseRect));
		P84EQ(closeHeight, 18, NSHeight(self.captionCloseRect));
	}
	else
	{
		P84EQ(closeY, 3, NSMinY(self.captionCloseRect));
		P84EQ(closeWidth, 12, NSWidth(self.captionCloseRect));
		P84EQ(closeHeight, 12, NSHeight(self.captionCloseRect));
	}

	// isInRect (:611-630) — the caption zone stops 18pt from the right edge and
	// the close zone is the 12pt between x=W-15 and x=W-3, y=3..15. The column at
	// exactly W-18 belongs to neither, which is the reference's own quirk and is
	// why a click there must not close the panel.
	{
		const struct { const char *n; CGFloat x, y; NSInteger want; } zones[] = {
			{ "zoneLeftEdge",   0,     9,  DockPosOutside },
			{ "zoneCaption",    5,     9,  DockPosCaption },
			{ "zoneCaptionTop", 5,     1,  DockPosCaption },
			{ "zoneCaptionBot", 5,    17,  DockPosCaption },
			{ "zoneBelow",      5,    18,  DockPosOutside },
			{ "zoneYZero",      5,     0,  DockPosOutside },
			{ "zoneClose",      W - 9,  9, DockPosClose },
			{ "zoneNeither",    W - 18, 9, DockPosOutside },
			{ "zoneRightEdge",  W - 1,  9, DockPosOutside },
			{ "zoneCloseTop",   W - 9,  4, DockPosClose },
			{ "zoneCloseOut",   W - 9, 17, DockPosOutside },
		};
		for (const auto &z : zones)
		{
			const NSInteger got = [self isInRectAtX:z.x y:z.y];
			const BOOL ok = (got == z.want);
			++total;
			if (!ok) ++bad;
			NSLog(@"p84: check %-16s got %ld want %ld %@", z.n, (long)got,
			      (long)z.want, ok ? @"ok" : @"FAIL");
		}
	}

	// onSize (:1255-1367) — the client host starts below the caption plus the
	// 2pt gap, and loses the tab strip's 24pt as well once two panels share the
	// container. The strip sits at height-26, so the caption and the strip are
	// the container's first and last 18 and 24 points.
	const NSInteger nTabs = (NSInteger)_tabItems.count;
	P84EQ(stripHeight, 24, NSHeight(_tabStripRect));
	P84EQ(stripY, nTabs >= 2 ? H - 26 : 0, NSMinY(_tabStripRect));
	P84EQ(clientY, 20, NSMinY(_clientHost.frame));
	P84EQ(clientHeight, H - (nTabs >= 2 ? 44 : 20), NSHeight(_clientHost.frame));

	// TCS_OWNERDRAWFIXED: every tab the same width, integral (GDI answers in
	// whole pixels), at least the TCM_SETMINTABWIDTH floor, tiled from the strip's
	// left edge with no gap, and the row is the strip's bottom 22 points.
	if (nTabs >= 2)
	{
		const NSRect t0 = [self tabRectAtIndex:0];
		P84EQ(tabTiled, NSMinX(_tabStripRect), NSMinX(t0));
		P84EQ(tabRowHeight, 22, NSHeight(t0));
		P84EQ(tabRowBottom, NSMaxY(_tabStripRect), NSMaxY(t0));
		P84EQ(tabWidthIntegral, 0, fmod(NSWidth(t0), 1));
		P84EQ(tabMinWidth, 1, NSWidth(t0) >= 22 ? 1 : 0);
		// TabCtrl_SetItemSize(2 * tabDpiPadding, tabDpiPadding) is a CEILING: without
		// it a container narrower than the widest panel name runs its tabs past its own
		// right edge, which the reference's 44pt cap makes impossible.
		P84EQ(tabMaxWidth, 1, NSWidth(t0) <= 44 ? 1 : 0);
		for (NSInteger i = 1; i < nTabs; ++i)
		{
			const NSRect prev = [self tabRectAtIndex:(NSUInteger)(i - 1)];
			const NSRect cur = [self tabRectAtIndex:(NSUInteger)i];
			P84EQ(tabSameWidth, NSWidth(prev), NSWidth(cur));
			P84EQ(tabAdjacent, NSMaxX(prev), NSMinX(cur));
		}
	}

#undef P84EQ
	NSLog(@"p84: container checks %ld/%ld %@ (%ld tabs, %@, %@)",
	      (long)(total - bad), (long)total, bad == 0 ? @"ok" : @"FAILED", (long)nTabs,
	      dockDark() ? @"dark" : @"light", _isActive ? @"active" : @"inactive");
}

- (NppDockRect)captionScreenRect
{
	// getCaptionWnd: docked → the caption region; floating → the whole window
	// (the OS title bar was the caption on Windows; the gripper's float
	// branch restricts the hit to the top 24pt, verbatim).
	if (!_isFloating)
		return DockRectInScreenOfWindow(self.captionRect, self.window);
	return [self windowScreenRect];
}

- (NppDockRect)tabStripScreenRect
{
	return DockRectInScreenOfWindow(_tabStripRect, self.window);
}

- (NppDockRect)windowScreenRect
{
	if (_isFloating && _floatWindow)
	{
		const NSRect f = _floatWindow.frame;
		const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
		return NppDockRect{ (long)lround(f.origin.x),
		                    (long)lround(primaryH - f.origin.y - f.size.height),
		                    (long)lround(f.size.width),
		                    (long)lround(f.size.height) };
	}
	return DockRectInScreenOfWindow(self.bounds, self.window);
}

- (BOOL)tabStripShown { return _tabStripShown && _contVisible; }

- (NSInteger)tabIndexAtPoint:(NSPoint)p
{
	for (NSUInteger i = 0; i < _tabItems.count; ++i)
		if (NSPointInRect(p, [self tabRectAtIndex:i]))
			return (NSInteger)i;
	return -1;
}

- (NSInteger)tabIndexAtScreenPoint:(NppDockPoint)pt
{
	NSWindow *win = [self window];
	if (!win)
		return -1;
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	const NSRect scr = [win convertRectToScreen:self.bounds];
	const CGFloat scrTopDown = primaryH - (scr.origin.y + scr.size.height);
	return [self tabIndexAtPoint:NSMakePoint((CGFloat)pt.x - scr.origin.x,
	                                        (CGFloat)pt.y - scrTopDown)];
}

- (NSInteger)tabItemCount { return (NSInteger)_tabItems.count; }

- (void)insertTabItem:(NppDockWidget *)widget atIndex:(NSInteger)i
{
	i = MAX(0, MIN(i, (NSInteger)_tabItems.count));
	[_tabItems insertObject:widget atIndex:(NSUInteger)i];
	[self onSize];
}

- (void)removeTabItemAtIndex:(NSInteger)i
{
	if (i < 0 || i >= (NSInteger)_tabItems.count)
		return;
	[_tabItems removeObjectAtIndex:(NSUInteger)i];
	if (_curSel >= (NSInteger)_tabItems.count)
		_curSel = (NSInteger)_tabItems.count - 1;
	[self onSize];
}

- (void)selectTabVisual:(NSInteger)i
{
	if (i >= 0 && i < (NSInteger)_tabItems.count)
	{
		_curSel = i;
		_prevItem = i;
		[self setNeedsDisplay:YES];
	}
}

- (NppDockRect)tabItemScreenRectAtIndex:(NSInteger)i
{
	if (i < 0 || i >= (NSInteger)_tabItems.count)
		return NppDockRect{ 0, 0, 0, 0 };
	return DockRectInScreenOfWindow([self tabRectAtIndex:(NSUInteger)i], self.window);
}

// ---------------------------------------------------------------------------
// Active state + floating window plumbing
// ---------------------------------------------------------------------------
- (void)setActive:(BOOL)state
{
	if (_isActive == (state != NO))
		return;
	_isActive = (state != NO);
	[self updateCaption];
	[self setNeedsDisplay:YES];
}

// IsChild equivalent: does the window's first responder live inside `view`?
+ (BOOL)view:(NSView *)view containsFirstResponderOfWindow:(NSWindow *)win
{
	if (!win || !view)
		return NO;
	NSResponder *r = win.firstResponder;
	while (r)
	{
		if (r == view)
			return YES;
		if ([r isKindOfClass:NSView.class] && [(NSView *)r isDescendantOf:view])
			return YES;
		if (r == view.window.contentView)
			break;
		r = [r nextResponder];
	}
	return NO;
}

// NSWindowDelegate — the floating window's close (WS_SYSMENU) + move/resize.
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self doClose:(NSEvent.modifierFlags & NSEventModifierFlagShift) != 0];
	return NO;   // doDialog(NO) hides; the window is reused
}

- (void)windowDidMove:(NSNotification *)note
{
	for (NppDockWidget *w in _widgets)
		w->_data.rcFloat = [self windowFloatRect];
}

- (void)windowDidResize:(NSNotification *)note
{
	[self onSize];
}

// The reference hides the internal caption while floating (native
// WS_CAPTION shows activation), so the focus hook only tracks the four base
// containers. The borderless float window keeps the internal caption
// (Tier-4), so its key state drives the caption's active look.
- (void)windowDidBecomeKey:(NSNotification *)note
{
	[_manager refreshActiveStates];
}

- (void)windowDidResignKey:(NSNotification *)note
{
	[_manager refreshActiveStates];
}

- (void)setFrameSize:(NSSize)newSize
{
	[super setFrameSize:newSize];
	[self onSize];
}

@end
