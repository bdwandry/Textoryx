// NppDockGripper.mm — see NppDockGripper.h.
// Gripper.cpp port map: startGrip :90, create :216 (offset + tab info +
// capture), runProc :151 (move/up/cancel routing), onMove :270, onButtonUp
// :284-394, doTabReordering :396-497, getMovingRect :731-778, contHitTest
// :780-831, workHitTest :833-906 (the pure part lives in NppCore
// nppDockWorkHitTest), initTabInformation :908-930, drawRectangle :602-712
// (overlay), getMousePoints :714, Gripper.h:88-103 (CalcRectToScreen /
// ShrinkRcToSize / DoCalcGripperRect inline helpers).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDockGripper.h"

#import "NppDockingContainerView.h"
#import "NppDockingManager.h"

namespace {
// The single live session (Gripper.cpp hWndServer global).
NppDockGripper *gGripServer = nil;

// Gripper.h:31 DotPattern — the 8x8 1-bit dither XORed into the frame bands
// (PATINVERT). Drawn as alternating white/black dots on the gray band.
// Screen (y-down) mouse point — GetCursorPos equivalent (the virtual-screen
// top is the union of the screens' maxY — the SM_CYVIRTUALSCREEN anchor).
NppDockPoint GripMousePoint(void)
{
	const NSPoint md = NSEvent.mouseLocation;
	CGFloat top = 0;
	for (NSScreen *s in NSScreen.screens)
		top = MAX(top, NSMaxY(s.frame));
	return NppDockPoint{ (long)lround(md.x), (long)lround(top - md.y) };
}

// Gripper.h:92 ShrinkRcToSize (non-RTL branch — the port has no RTL layout).
void GripShrinkToSize(NppDockRect *rc)
{
	rc->right  -= rc->left;
	rc->bottom -= rc->top;
}

// Gripper.h:88 CalcRectToScreen — client → screen then shrink to size form.
// The manager view's window origin is the _dockData.hWnd client origin.
void GripCalcRectToScreen(const NppDockRect &mgrOrigin, NppDockRect *rc)
{
	rc->left   += mgrOrigin.left;
	rc->top    += mgrOrigin.top;
	rc->right  += mgrOrigin.left;
	rc->bottom += mgrOrigin.top;
	GripShrinkToSize(rc);
}

// The container's client rect {0, 0, w, h} (Window::getClientRect).
NppDockRect GripClientRect(NppDockingContainerView *cont)
{
	const NSRect b = [cont bounds];
	return NppDockRect{ 0, 0, (long)lround(b.size.width), (long)lround(b.size.height) };
}

// Gripper.h:98 DoCalcGripperRect — verbatim (rc/rcCorr are {x,y,w,h} form).
void GripDoCalcRect(NppDockRect *rc, const NppDockRect &rcCorr, NppDockPoint pt)
{
	if ((rc->left + rc->right) < pt.x)
		rc->left = pt.x - 20;
	if ((rc->top + rc->bottom) < pt.y)
		rc->top += rcCorr.bottom - rc->bottom;
}
} // namespace

// The overlay content view: draws the 3px gray frame + dot dither of
// drawRectangle (:640-686) inside the virtual-screen overlay.
@interface NppDockGripperOverlayView : NSView
@property (nonatomic) NppDockRect rc;      // screen y-down {x,y,w,h}
@property (nonatomic) NSSize overlaySize;  // virtual screen size
@end

@implementation NppDockGripperOverlayView
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirtyRect
{
	const NppDockRect r = self.rc;
	if (r.right <= 0 || r.bottom <= 0)
		return;
	// screen → overlay-local (the SM_XVIRTUALSCREEN subtraction of :630)
	const CGFloat x = (CGFloat)r.left;
	const CGFloat y = (CGFloat)r.top;
	const CGFloat w = (CGFloat)r.right;
	const CGFloat h = (CGFloat)r.bottom;

	// FillRect(RGB(128,128,128)) frame bands (:657-666)
	[[NSColor colorWithSRGBRed:128/255.0 green:128/255.0 blue:128/255.0 alpha:1] setFill];
	NSRectFill(NSMakeRect(x, y, w, 3));
	NSRectFill(NSMakeRect(x, y + h - 3, w, 3));
	NSRectFill(NSMakeRect(x, y, 3, h));
	NSRectFill(NSMakeRect(x + w - 3, y, 3, h));

	// PatBlt(PATINVERT) with the 8x8 DotPattern (:668-675) — on the gray
	// bands this produces a white/black dot dither; draw it directly.
	const int iw = (int)w;
	const int ih = (int)h;
	for (int by = 0; by < ih; ++by)
	{
		const BOOL inBandY = (by < 3) || (by >= ih - 3);
		for (int bx = 0; bx < iw; ++bx)
		{
			if (!inBandY && bx >= 3 && bx < iw - 3)
				continue;
			const BOOL white = (((bx + 2 * by) % 4) < 2);
			[white ? NSColor.whiteColor : NSColor.blackColor setFill];
			NSRectFill(NSMakeRect(x + bx, y + by, 1, 1));
		}
	}
}
@end

@implementation NppDockGripper
{
	__weak NppDockingContainerView *_pCont;
	__weak NppDockingManager *_pDockMgr;

	// tDockMgr snapshot (getDockInfo, startGrip :95)
	NppDockRect _rcRegion[NppDockContMax];
	NppDockRect _mgrScreen;          // _dockData.hWnd client origin (screen)

	NppDockPoint _ptOffset;          // mouse offset in the moving rectangle
	NppDockPoint _ptOld;
	BOOL _bPtOldValid;
	NppDockRect _rcPrev;             // last drawn rect

	// tab reordering state (initTabInformation :908)
	BOOL _startMovingFromTab;
	__weak NppDockingContainerView *_hTab;         // hovered tab strip
	__weak NppDockingContainerView *_hTabSource;   // source tab strip
	NSInteger _iItem;
	NppDockRect _rcItem;             // source item rect (width = guard)
	NppDockWidget *_dragWidget;

	// hook monitors (hookProcMouse / hookProcKeyboard)
	id _localMon;
	id _globalMon;

	NppDockGripperOverlayView *_overlayView;       // createOverlayWindow
	NSPanel *_overlayWnd;
	BOOL _dragging;
}

+ (void)startGripWithContainer:(NppDockingContainerView *)cont
                       manager:(NppDockingManager *)mgr
{
	if (gGripServer)          // one session at a time (single hWndServer)
		return;
	gGripServer = [[NppDockGripper alloc] initWithContainer:cont manager:mgr];
	[gGripServer create];
}

+ (NppDockGripper *)activeGripper { return gGripServer; }

- (instancetype)initWithContainer:(NppDockingContainerView *)cont
                          manager:(NppDockingManager *)mgr
{
	self = [super init];
	if (self)
	{
		_pCont = cont;
		_pDockMgr = mgr;
		_dragging = YES;
		_bPtOldValid = NO;
		_startMovingFromTab = NO;
		_iItem = -1;
		_mgrScreen = NppDockRect{ 0, 0, 0, 0 };
		_ptOffset = NppDockPoint{ 0, 0 };
		_ptOld = NppDockPoint{ 0, 0 };
		_rcPrev = NppDockRect{ 0, 0, 0, 0 };
		_rcItem = NppDockRect{ 0, 0, 0, 0 };
	}
	return self;
}

- (BOOL)dragging { return _dragging; }
- (BOOL)startMovingFromTab { return _startMovingFromTab; }
- (NppDockRect)previewRect { return _rcPrev; }

// ---------------------------------------------------------------------------
// create (Gripper.cpp:216) — SetWindowPos TOPMOST + SetCapture + hook install
// + mouse offset + tab information.
// ---------------------------------------------------------------------------
- (void)create
{
	// getDockInfo(&_dockData) — snapshot the region table + manager origin
	[_pDockMgr getDockInfo:_rcRegion];
	_mgrScreen = [_pDockMgr managerScreenRect];

	// ::SetWindowPos(_pCont->getHSelf(), HWND_TOPMOST, ...) (:219)
	if ([_pCont isFloating] && [_pCont floatWindow])
		[[_pCont floatWindow] orderFront:nil];

	const NppDockPoint pt = GripMousePoint();

	// get tab information — initTabInformation (:247)
	[self initTabInformation];

	// _ptOffset = pt - client origin (:249-260): floating → window rect,
	// docked → ScreenToClient then the client rect left/top (0-based).
	NppDockRect rc = [_pCont windowScreenRect];
	NppDockPoint ptLocal = pt;
	if (![_pCont isFloating])
	{
		ptLocal.x = pt.x - rc.left;
		ptLocal.y = pt.y - rc.top;
		rc.left = 0;
		rc.top = 0;
	}
	_ptOffset.x = ptLocal.x - rc.left;
	_ptOffset.y = ptLocal.y - rc.top;
	_ptOld = pt;
	_bPtOldValid = NO;

	// hook install (local + global monitors, :231-245)
	const NSEventMask mask = NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp |
	                         NSEventMaskMouseMoved | NSEventMaskKeyDown;
	__weak NppDockGripper *ws = self;
	_localMon = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *ev) {
		[ws handleHookEvent:ev];
		return nil;   // swallow (the hook consumes the forwarded messages)
	}];
	_globalMon = [NSEvent addGlobalMonitorForEventsMatchingMask:mask handler:^(NSEvent *ev) {
		[ws handleHookEvent:ev];
	}];
}

// hookProcMouse (:52) + hookProcKeyboard (:74).
- (void)handleHookEvent:(NSEvent *)ev
{
	switch (ev.type)
	{
		case NSEventTypeLeftMouseDragged:
		case NSEventTypeMouseMoved:
			[self onMoveAtScreenPoint:GripMousePoint()];
			break;
		case NSEventTypeLeftMouseUp:
			[self onButtonUpAtScreenPoint:GripMousePoint()];
			break;
		case NSEventTypeKeyDown:
			if (ev.keyCode == 53)   // VK_ESCAPE (:79)
				[self cancel];
			break;
		default:
			break;
	}
}

// ---------------------------------------------------------------------------
// onMove (:270)
// ---------------------------------------------------------------------------
- (void)onMoveAtScreenPoint:(NppDockPoint)pt
{
	[self getMousePoints:pt];
	if (_startMovingFromTab)
		[self doTabReordering:pt];
	[self drawRectangle:&pt];
}

- (void)getMousePoints:(NppDockPoint)pt
{
	_ptOld = pt;   // ptPrev is unused by the port (:714)
}

// ---------------------------------------------------------------------------
// onButtonUp (:284)
// ---------------------------------------------------------------------------
- (void)onButtonUpAtScreenPoint:(NppDockPoint)pt
{
	[self getMousePoints:pt];

	// do nothing, when old point is not valid (:294) — the WM_LBUTTONUP
	// handler still tears the session down afterwards (endSession).
	if (!_bPtOldValid)
	{
		[self endSession];
		return;
	}

	[self drawRectangle:NULL];   // erase last drawn rectangle (:300)

	NppDockingContainerView *pDockCont = [self contHitTest:pt];
	if (!pDockCont)
		pDockCont = [self workHitTest:pt regionRect:NULL];

	if (!pDockCont)
	{
		// free drop — calculate the new position (:307-345). rc is ALWAYS the
		// active widget's rcFloat (verbatim), rcCorr the client rect.
		NppDockWidget *act = [_pCont dataOfActiveTab];
		NppDockRect rc = act ? act->_data.rcFloat : NppDockRect{ 0, 0, 0, 0 };
		GripCalcRectToScreen(_mgrScreen, &rc);

		NppDockRect rcCorr = GripClientRect(_pCont);
		GripCalcRectToScreen(_mgrScreen, &rcCorr);

		rc.left = pt.x - _ptOffset.x;
		rc.top  = pt.y - _ptOffset.y;
		GripDoCalcRect(&rc, rcCorr, pt);

		NppDockingContainerView *pContMove = nil;
		if (_startMovingFromTab)
		{
			// when tab is moved (:324-331)
			if (![_pCont isFloating] || ([_pCont isFloating] && [_hTabSource tabItemCount] > 1))
				pContMove = [_pDockMgr toggleActiveWidget:_pCont message:DmmFloat fresh:YES
				                              floatRect:&rc];
		}
		else if (![_pCont isFloating])
		{
			// when all windows are moved (:332-336)
			pContMove = [_pDockMgr toggleVisWidget:_pCont message:DmmFloat floatRect:&rc];
		}
		if (!pContMove)
			pContMove = _pCont;

		// MoveWindow + WM_SIZE (:343-344)
		[pContMove reSizeToWH:rc];
	}
	else if (_pCont != pDockCont)
	{
		// change location of toolbars (:348-362)
		if (_startMovingFromTab && [_hTabSource tabItemCount] != 1)
			[_pDockMgr toggleActiveWidget:_pCont toContainer:pDockCont];
		else
			[_pDockMgr toggleVisWidget:_pCont toContainer:pDockCont];
	}

	[self endSession];
}

// endSession — WM_DESTROY (:195): unhook, destroy overlay, focus the client.
- (void)endSession
{
	[self teardownOverlay];
	if (_localMon)
	{
		[NSEvent removeMonitor:_localMon];
		_localMon = nil;
	}
	if (_globalMon)
	{
		[NSEvent removeMonitor:_globalMon];
		_globalMon = nil;
	}
	_dragging = NO;
	[_pCont focusClient];
	if (gGripServer == self)
		gGripServer = nil;
}

// DMM_CANCEL_MOVE (:176) — ESC during the drag.
- (void)cancel
{
	[self drawRectangle:NULL];
	[self endSession];
}

// ---------------------------------------------------------------------------
// initTabInformation (:908)
// ---------------------------------------------------------------------------
- (void)initTabInformation
{
	_hTabSource = _pCont;
	_startMovingFromTab = [_pCont takeDragFromTab];
	if (!_startMovingFromTab && [_hTabSource tabItemCount] == 1)
	{
		_startMovingFromTab = YES;
		_iItem = 0;
	}
	else
		_iItem = [_hTabSource activeTab];

	_hTab = _hTabSource;
	_rcItem = [_hTabSource tabItemScreenRectAtIndex:_iItem];

	// store item data (TCM_GETITEM) — the widget behind the tab
	NSArray<NppDockWidget *> *tabs = [_hTabSource dataOfVisibleTabs];
	_dragWidget = (_iItem >= 0 && (NSUInteger)_iItem < tabs.count) ? tabs[(NSUInteger)_iItem] : nil;
}

// ---------------------------------------------------------------------------
// doTabReordering (:396) — live tab preview movement between tab strips.
// ---------------------------------------------------------------------------
- (void)doTabReordering:(NppDockPoint)pt
{
	const NSArray<NppDockingContainerView *> *vCont = [_pDockMgr containerInfo];
	BOOL inTab = NO;
	NppDockingContainerView *hTab = nil;
	NppDockingContainerView *hTabOld = _hTab;
	NSInteger iItemOld = _iItem;

	for (NppDockingContainerView *cont in vCont)
	{
		hTab = cont;   // getTabWnd() — visibility checked below

		// search only if the tab window is visible (:410)
		if (![cont tabStripShown])
			continue;

		const NppDockRect rcTab = [cont tabStripScreenRect];
		if (!(rcTab.left <= pt.x && pt.x <= rcTab.left + rcTab.right &&
		      rcTab.top <= pt.y && pt.y <= rcTab.top + rcTab.bottom))
			continue;

		if (_hTab == nil)
		{
			[self initTabInformation];
			hTabOld = _hTab;
			// iItemOld re-read after the re-init (reference :421-422)
		}

		// TCM_HITTEST (:427-429)
		const NSInteger iItem = [cont tabIndexAtScreenPoint:pt];
		if (iItem != -1)
		{
			// prevent flickering of tabs with different sizes (:432-438)
			const NppDockRect rcItem = [cont tabItemScreenRectAtIndex:iItem];
			if ((rcItem.left + _rcItem.right) < pt.x)
				return;
			_iItem = iItem;
		}
		else if (_hTab && ((hTab != _hTab) || (_iItem == -1)))
		{
			// test if cursor points after the last tab (:441-449) — the
			// reference compares the tab-strip CLIENT-coord item rect against
			// the SCREEN pt ((rc.left + rc.right) < pt.x), a quirk kept
			// verbatim (it effectively always fires; the strip origin is x=0
			// in both docked and floating layout, so the container-view
			// coords are the client coords).
			const NSInteger iLastItem = [cont tabItemCount] - 1;
			const NSRect rcLast = [cont tabRectAtIndex:(NSUInteger)iLastItem];
			const long clientLeft = (long)lround(rcLast.origin.x);
			const long clientRight = clientLeft + (long)lround(rcLast.size.width);
			if ((clientLeft + clientRight) < pt.x)
				_iItem = iLastItem + 1;
		}

		_hTab = cont;
		inTab = YES;
		break;
	}

	// set and remove tabs correctly (:462-478)
	if (inTab && iItemOld != _iItem)
	{
		if (_hTab == _hTabSource)
		{
			// delete item when switching back to the source tab
			const NSInteger iSel = [_hTab activeTab];
			[_hTab removeTabItemAtIndex:iSel];
		}
		else if (_hTab && _hTab == hTabOld)
		{
			// delete item on switch between tabs
			[_hTab removeTabItemAtIndex:iItemOld];
		}
	}
	else if (!inTab)
	{
		if (hTabOld != _hTabSource)
			[hTabOld removeTabItemAtIndex:iItemOld];
		_iItem = -1;
	}

	// insert the new entry when the mouse doesn't point to the current
	// hovered tab (:481-485)
	if (_hTab && ((_hTab != hTabOld) || (_iItem != iItemOld)))
		[_hTab insertTabItem:_dragWidget atIndex:_iItem];

	// select the tab only in the source tab window (:488-491)
	if (_hTab && _hTab == _hTabSource && _iItem != -1)
		[_hTab selectTabVisual:_iItem];
}

// ---------------------------------------------------------------------------
// getMovingRect (:731)
// ---------------------------------------------------------------------------
- (NppDockRect)movingRectAtScreenPoint:(NppDockPoint)pt
{
	NppDockRect rc = {};

	NppDockingContainerView *pContHit = [self contHitTest:pt];
	if (pContHit)
	{
		rc = [pContHit windowScreenRect];   // GetWindowRect (coordinate form)
		GripShrinkToSize(&rc);

		// rcCorr: floating → the active widget's rcFloat (the shrink makes it
		// {x, y, w-x, h-y} — verbatim quirk), docked → the client rect.
		NppDockRect rcCorr;
		if ([_pCont isFloating])
		{
			NppDockWidget *w = [_pCont dataOfActiveTab];
			rcCorr = w ? w->_data.rcFloat : NppDockRect{ 0, 0, 0, 0 };
		}
		else
			rcCorr = GripClientRect(_pCont);
		GripShrinkToSize(&rcCorr);

		GripDoCalcRect(&rc, rcCorr, pt);
	}
	else
	{
		pContHit = [self workHitTest:pt regionRect:&rc];
		if (!pContHit)
		{
			// free move — the reference uses rcFloat for the DOCKED source
			// and the window rect for the FLOATING one (:760-764, verbatim)
			if (!_pCont.isFloating)
			{
				NppDockWidget *w = [_pCont dataOfActiveTab];
				rc = w ? w->_data.rcFloat : NppDockRect{ 0, 0, 0, 0 };
			}
			else
				rc = [_pCont windowScreenRect];

			NppDockRect rcCorr = GripClientRect(_pCont);

			GripCalcRectToScreen(_mgrScreen, &rc);
			GripCalcRectToScreen(_mgrScreen, &rcCorr);

			rc.left = pt.x - _ptOffset.x;
			rc.top  = pt.y - _ptOffset.y;
			GripDoCalcRect(&rc, rcCorr, pt);
		}
	}
	return rc;
}

// ---------------------------------------------------------------------------
// contHitTest (:780) — caption/tab-strip hover.
// ---------------------------------------------------------------------------
- (NppDockingContainerView *)contHitTest:(NppDockPoint)pt
{
	const NSArray<NppDockingContainerView *> *vCont = [_pDockMgr containerInfo];

	for (NppDockingContainerView *cont in vCont)
	{
		if (!cont.contVisible)
			continue;   // WindowFromPoint never matches hidden windows

		// test if within the caption (getCaptionWnd: docked = the caption
		// child, floating = the whole window → the title-bar band, :787-809)
		const NppDockRect rcCap = [cont captionScreenRect];
		if (rcCap.left <= pt.x && pt.x <= rcCap.left + rcCap.right &&
		    rcCap.top <= pt.y && pt.y <= rcCap.top + rcCap.bottom)
		{
			if ([cont isFloating])
			{
				const NppDockRect rc = [cont windowScreenRect];
				if (rc.top < pt.y && pt.y < rc.top + 24)
				{
					// same container → start moving immediately (:800-806)
					if (cont == _pCont)
						return nil;
					return cont;
				}
			}
			else
				return cont;
		}

		// test only tabs that are visible (:812-824)
		if ([cont tabStripShown])
		{
			const NppDockRect rcTab = [cont tabStripScreenRect];
			if (rcTab.left <= pt.x && pt.x <= rcTab.left + rcTab.right &&
			    rcTab.top <= pt.y && pt.y <= rcTab.top + rcTab.bottom)
				return cont;
		}
	}
	return nil;
}

// ---------------------------------------------------------------------------
// workHitTest (:833) — hidden-container edge zones (pure logic in NppCore).
// ---------------------------------------------------------------------------
- (NppDockingContainerView *)workHitTest:(NppDockPoint)pt regionRect:(NppDockRect *)rc
{
	bool visible[NppDockContMax];
	for (int i = 0; i < NppDockContMax; ++i)
		visible[i] = [[_pDockMgr containerAtIndex:i] contVisible] != NO;

	NppDockRect region = {};
	const int iWork = nppDockWorkHitTest(pt, _mgrScreen, _rcRegion, visible,
	                                     [_pDockMgr visibleContainerRects], &region);
	if (iWork == -1)
		return nil;
	if (rc != NULL)
		*rc = region;
	return [_pDockMgr containerAtIndex:iWork];
}

// ---------------------------------------------------------------------------
// drawRectangle (:602) — the dotted preview on the click-through overlay.
// ---------------------------------------------------------------------------
- (void)drawRectangle:(const NppDockPoint *)pPt
{
	NppDockRect rcOld = _rcPrev;
	NppDockRect rcNew = {};

	if (pPt != NULL)
	{
		rcNew = [self movingRectAtScreenPoint:*pPt];
		_rcPrev = rcNew;

		if (_bPtOldValid &&
		    rcOld.left == rcNew.left && rcOld.right == rcNew.right &&
		    rcOld.top == rcNew.top && rcOld.bottom == rcNew.bottom)
			return;
	}

	if (pPt == NULL)
	{
		// destroyOverlayWindow + _bPtOldValid = FALSE (:706-711)
		[self teardownOverlay];
		_bPtOldValid = NO;
		return;
	}

	[self ensureOverlayWindow];
	_overlayView.rc = rcNew;
	[_overlayView setNeedsDisplay:YES];
	_bPtOldValid = YES;
}

// createOverlayWindow (:514) — layered, topmost, click-through panel over the
// virtual screen.
- (void)ensureOverlayWindow
{
	if (_overlayWnd)
		return;

	NSRect virt = NSZeroRect;
	for (NSScreen *s in NSScreen.screens)
		virt = NSUnionRect(virt, s.frame);

	_overlayWnd = [[NSPanel alloc]
		initWithContentRect:virt
		          styleMask:NSWindowStyleMaskBorderless
		            backing:NSBackingStoreBuffered
		              defer:NO];
	_overlayWnd.releasedWhenClosed = NO;
	_overlayWnd.backgroundColor = NSColor.clearColor;
	_overlayWnd.opaque = NO;
	_overlayWnd.hasShadow = NO;
	_overlayWnd.ignoresMouseEvents = YES;             // WS_EX_TRANSPARENT
	_overlayWnd.level = NSScreenSaverWindowLevel;     // WS_EX_TOPMOST
	_overlayWnd.collectionBehavior =
		NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary;

	_overlayView = [[NppDockGripperOverlayView alloc] initWithFrame:
		NSMakeRect(0, 0, virt.size.width, virt.size.height)];
	_overlayView.overlaySize = virt.size;
	_overlayWnd.contentView = _overlayView;
	[_overlayWnd orderFront:nil];
}

- (void)teardownOverlay
{
	if (_overlayWnd)
	{
		[_overlayWnd orderOut:nil];
		_overlayWnd = nil;
		_overlayView = nil;
	}
}

@end
