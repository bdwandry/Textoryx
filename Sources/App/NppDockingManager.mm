// NppDockingManager.mm — see NppDockingManager.h.
// DockingManager.cpp port map: ctor :63-83 (_iContMap + 4 containers +
// 4 splitters), runProc :215-397 (DMM_* router), resize/reSizeTo :399-563
// (geometry in NppCore nppDockLayout), createDockableDlg :565-665,
// setActiveTab :715, showDockableDlg :726-750, SendNotify :741-750,
// set/getDockedContSize :752-770, toggleActiveWidget :772-828,
// toggleVisWidget :830-882, toggleActiveWidget/VisWidget(cont) :884-921,
// toggleWidget :923-943, doesContExist/getContainerIndex :945-966,
// findEmptyContainerIndex :968-1013.
// The Notepad_plus-side glue: getIntegralDockingData (Notepad_plus.cpp:6562)
// + the NPPM_DMM* handlers (NppBigSwitch.cpp:3221-3260) — the plugin-facing
// message surface is unhandled (docs/PLUGIN_API.md §7.8); the docking host
// itself is ported, only the plugin door to it is missing.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDockingManager.h"

#import "NppDockGripper.h"
#import "NppDockingSplitterView.h"
#include "NppAppDefaults.h"   // nppAppDefaults()._dockingData (min sizes)
#include "NppCommon.h"        // string2wstring

// NSString (UTF-8) → std::wstring, via the core's UTF-8 converter.
static std::wstring DockNS2W(NSString *s)
{
	return string2wstring(std::string(s ? [s UTF8String] : ""));
}

// DockingManager.h:29 — the logical→vector container map size.
static const NSInteger kContMapMax = 50;

// The manager's root view (DockingManager's _hSelf child window): flipped so
// the engine's y-down rects place 1:1, forwarding resizes to resize() like
// the WM_SIZE handler (:241-245).
@interface NppDockManagerRootView : NSView
@property (nonatomic, weak) NppDockingManager *manager;
@end

@implementation NppDockManagerRootView
- (BOOL)isFlipped { return YES; }
- (void)setFrameSize:(NSSize)newSize
{
	[super setFrameSize:newSize];
	[self.manager reSizeToWork];
}
@end

@implementation NppDockingManager
{
	NppDockManagerRootView *_view;
	NSView *_clientView;

	NSMutableArray<NppDockingContainerView *> *_containers;   // _vContainer
	NSMutableArray<NppDockingSplitterView *> *_splitters;     // _vSplitter

	NppDockRect _rcRegion[NppDockContMax];   // _dockData.rcRegion (sizes!)
	NppDockRect _rcWork;                     // _rcWork
	NppDockRect _rect;                       // _rect (last client rect)

	int _iContMap[kContMapMax];              // _iContMap
}

- (instancetype)initWithClientView:(NSView *)clientView
{
	self = [super init];
	if (self)
	{
		_clientView = clientView;
		_view = [[NppDockManagerRootView alloc] initWithFrame:NSMakeRect(0, 0, 800, 500)];
		_view.manager = self;
		[_view addSubview:clientView];

		_containers = [NSMutableArray array];
		_splitters = [NSMutableArray array];

		// DockingManager ctor (:63-83): identity map for the 4 base
		// containers + 4 docked containers + 4 splitters.
		for (NSInteger i = 0; i < kContMapMax; ++i)
			_iContMap[i] = -1;
		_iContMap[NppDockContLeft] = NppDockContLeft;
		_iContMap[NppDockContRight] = NppDockContRight;
		_iContMap[NppDockContTop] = NppDockContTop;
		_iContMap[NppDockContBottom] = NppDockContBottom;

		for (NSInteger i = 0; i < NppDockContMax; ++i)
		{
			NppDockingContainerView *cont =
				[[NppDockingContainerView alloc] initWithFloating:NO];
			cont.manager = self;
			// The reference creates the container window but keeps it hidden
			// until a panel docks (DockingCont::doDialog display(false)); an
			// empty base container must not draw its caption/close/tab chrome
			// over the work area.
			cont.hidden = YES;
			[_view addSubview:cont];
			[_containers addObject:cont];

			NppDockingSplitterView *sp = [[NppDockingSplitterView alloc]
				initWithHorizontal:(i == NppDockContTop || i == NppDockContBottom)];
			sp.containerIndex = i;
			sp.manager = self;
			sp.hidden = YES;
			[_view addSubview:sp];
			[_splitters addObject:sp];
		}

		// Notepad_plus::init :892-895 — preset the container sizes from the
		// persisted (factory: 200) DockingManagerData.
		const NppDockingManagerData &dd = nppAppDefaults()._dockingData;
		_rcRegion[NppDockContLeft].right = dd._leftWidth;
		_rcRegion[NppDockContRight].right = dd._rightWidth;
		_rcRegion[NppDockContTop].bottom = dd._topHeight;
		_rcRegion[NppDockContBottom].bottom = dd._bottomHeight;
		_rcWork = {};
		_rect = {};

		// focusWndProc port (DockingManager.cpp:36-60): the reference watches
		// WM_SETFOCUS/WM_KILLFOCUS through a CBT hook to keep every
		// container's caption active-state in sync. The native equivalents
		// are the key-window notifications (plus focusClient in the
		// container).
		[[NSNotificationCenter defaultCenter] addObserver:self
			selector:@selector(windowKeyStateChanged:)
			name:NSWindowDidBecomeKeyNotification object:nil];
		[[NSNotificationCenter defaultCenter] addObserver:self
			selector:@selector(windowKeyStateChanged:)
			name:NSWindowDidResignKeyNotification object:nil];

		// NPP_QA_PHASE84 (qa/phase84): report the caption/tab rects the port
		// paints, once the window has settled. See _qa84Act.
		if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE84"] != nil)
			[self _qa84Act];
	}
	return self;
}

- (void)dealloc
{
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)windowKeyStateChanged:(NSNotification *)note
{
	(void)note;
	[self refreshActiveStates];
}

- (void)refreshActiveStates
{
	NSWindow *mainWin = _view.window;
	for (NppDockingContainerView *c in _containers)
	{
		if (c.isFloating)
		{
			// Borderless float window + internal caption (Tier-4): the key
			// state drives the active look (the reference uses the native
			// WS_CAPTION title bar and hides the internal caption).
			[c setActive:c.window.isKeyWindow];
			continue;
		}
		// IsChild(container, GetFocus()) — focusWndProc :56; app deactivated
		// (WM_KILLFOCUS :45-50) → all inactive.
		[c setActive:(mainWin.isKeyWindow &&
		              [NppDockingContainerView view:c containsFirstResponderOfWindow:mainWin])];
	}
}

- (NSView *)view { return _view; }
- (NSView *)clientView { return _clientView; }

// ---------------------------------------------------------------------------
// resize / reSizeTo (:399-563) — geometry via the NppCore engine.
// ---------------------------------------------------------------------------
- (void)resize
{
	[self reSizeToWork];
}

- (void)reSizeToWork
{
	const NSRect b = _view.bounds;
	_rect = NppDockRect{ 0, 0, (long)lround(b.size.width), (long)lround(b.size.height) };

	bool visible[NppDockContMax];
	for (NSInteger i = 0; i < NppDockContMax; ++i)
		visible[i] = _containers[i].contVisible != NO;

	const NppDockLayoutResult r = nppDockLayout(_rect, visible, _rcRegion);

	// SetWindowPos of the containers + splitters (:519-559) — the engine
	// rects are {x, y, width, height} (the rcRegion size-form quirk kept).
	for (NSInteger i = 0; i < NppDockContMax; ++i)
	{
		const NppDockRect &c = r.container[i];
		_containers[i].frame = NSMakeRect(c.left, c.top, c.right, c.bottom);

		NppDockingSplitterView *sp = _splitters[i];
		sp.hidden = !r.splitterVisible[i];
		if (r.splitterVisible[i])
		{
			const NppDockRect &s = r.splitter[i];
			sp.frame = NSMakeRect(s.left, s.top, s.right, s.bottom);
		}
	}

	// (*_ppMainWindow)->reSizeTo(_rcWork) (:562)
	_clientView.frame = NSMakeRect(r.work.left, r.work.top, r.work.right, r.work.bottom);
	_rcWork = r.work;
}

// ---------------------------------------------------------------------------
// set/getDockedContSize (:752-770)
// ---------------------------------------------------------------------------
- (void)setDockedContSize:(NSInteger)iSize forContainer:(NSInteger)iCont
{
	if (iCont == NppDockContTop || iCont == NppDockContBottom)
		_rcRegion[iCont].bottom = iSize;
	else if (iCont == NppDockContLeft || iCont == NppDockContRight)
		_rcRegion[iCont].right = iSize;
	else
		return;
	[self resize];
}

- (NSInteger)getDockedContSize:(NSInteger)iCont
{
	if (iCont == NppDockContTop || iCont == NppDockContBottom)
		return _rcRegion[iCont].bottom;
	if (iCont == NppDockContLeft || iCont == NppDockContRight)
		return _rcRegion[iCont].right;
	return -1;
}

// ---------------------------------------------------------------------------
// DMM_MOVE_SPLITTER (runProc :292-368)
// ---------------------------------------------------------------------------
- (void)dmmMoveSplitter:(NSInteger)iCont offset:(NSInteger)offset
{
	if (iCont < 0 || iCont >= NppDockContMax)
		return;

	NppDockingManagerData &dd = nppAppDefaults()._dockingData;

	// refresh the minimum panel visibility from the live caption height
	// (:299-311 — DPI multi-monitor correction; fixed 18pt pre-Phase-18)
	const NppDockRect rcPanelCaption = [_containers[iCont] captionScreenRect];
	const long currentPanelHeight = rcPanelCaption.bottom;
	if (currentPanelHeight != dd._minDockedPanelVisibility)
	{
		dd._minDockedPanelVisibility = currentPanelHeight;
		dd._minFloatingPanelSize.bottom = currentPanelHeight;
		dd._minFloatingPanelSize.right = MAX(dd._minFloatingPanelSize.bottom * 6, 0);
	}

	const long minVis = dd._minDockedPanelVisibility;
	switch (iCont)
	{
		case NppDockContTop:
			_rcRegion[iCont].bottom -= offset;
			if (_rcRegion[iCont].bottom < minVis)
				_rcRegion[iCont].bottom = minVis;
			if ((_rcWork.bottom < -NppDockSplitterWidth) && (offset < 0))
				_rcRegion[iCont].bottom += offset;
			break;
		case NppDockContBottom:
			_rcRegion[iCont].bottom   += offset;
			if (_rcRegion[iCont].bottom < minVis)
				_rcRegion[iCont].bottom = minVis;
			if ((_rcWork.bottom < -NppDockSplitterWidth) && (offset > 0))
				_rcRegion[iCont].bottom -= offset;
			break;
		case NppDockContLeft:
			_rcRegion[iCont].right    -= offset;
			if (_rcRegion[iCont].right < minVis)
				_rcRegion[iCont].right = minVis;
			if ((_rcWork.right < NppDockSplitterWidth) && (offset < 0))
				_rcRegion[iCont].right += offset;
			break;
		case NppDockContRight:
			_rcRegion[iCont].right    += offset;
			if (_rcRegion[iCont].right < minVis)
				_rcRegion[iCont].right = minVis;
			if ((_rcWork.right < NppDockSplitterWidth) && (offset > 0))
				_rcRegion[iCont].right -= offset;
			break;
	}
	[self resize];
}

// ---------------------------------------------------------------------------
// Panel registration — NPPM_DMMREGASDCKDLG (NppBigSwitch.cpp:3243).
// ---------------------------------------------------------------------------
- (void)registerDockablePanel:(id<NppDockablePanel>)panel
{
	NppDockWidget *w = [NppDockWidget new];
	w.panel = panel;
	w.contentView = [panel panelContentView];

	w->_data.client = (__bridge void *)panel;
	w->_data.name = DockNS2W(panel.panelName);
	w->_data.dlgID = [panel respondsToSelector:@selector(panelDlgID)]
	                 ? (int)[panel panelDlgID] : 0;
	w->_data.moduleName = [panel respondsToSelector:@selector(panelModuleName)]
	                      ? DockNS2W([panel panelModuleName])
	                      : std::wstring(L"notepad++");   // NPP_INTERNAL_FUNCTION_STR
	w->_data.uMask = [panel respondsToSelector:@selector(panelUMask)]
	                 ? (UINT)[panel panelUMask] : 0;
	w->_data.hasIconTab = (w->_data.uMask & DWS_ICONTAB) &&
		[panel respondsToSelector:@selector(panelIcon)] && [panel panelIcon] != nil;
	if ([panel respondsToSelector:@selector(panelAddInfo)] && [panel panelAddInfo])
		w->_data.addInfo = DockNS2W([panel panelAddInfo]);
	w->_data.rcFloat = {};
	w->_data.iPrevCont = 0;

	// getIntegralDockingData (Notepad_plus.cpp:6562) + createDockableDlg
	NSInteger iCont = -1;
	BOOL isVisible = NO;
	[self getIntegralDockingData:&w->_data container:&iCont isVisible:&isVisible];
	[self createDockableWidget:w container:iCont visible:isVisible != NO];
}

// Notepad_plus::getIntegralDockingData (:6562) — persisted state from the
// DockingManagerData (config.xml <GUIConfig docking>/<WidgetDlg>, Phase 21).
- (BOOL)getIntegralDockingData:(NppDockedWidgetData *)dockData
                      container:(NSInteger *)iCont
                      isVisible:(BOOL *)isVisible
{
	const NppDockingManagerData &dockingData = nppAppDefaults()._dockingData;

	for (size_t i = 0, len = dockingData._pluginDockInfo.size(); i < len; ++i)
	{
		const NppPluginDlgDockingInfo &pddi = dockingData._pluginDockInfo[i];

		if (pddi._name == dockData->moduleName && pddi._internalID == dockData->dlgID)
		{
			*iCont = pddi._currContainer;
			*isVisible = pddi._isVisible ? YES : NO;
			dockData->iPrevCont = pddi._prevContainer;

			if (dockData->iPrevCont != -1)
			{
				const NSInteger cont = (pddi._currContainer < NppDockContMax
				                        ? pddi._prevContainer : pddi._currContainer);
				NppDockRect rc = {};
				if (dockingData.getFloatingRCFrom((int)cont, rc))
					dockData->rcFloat = rc;
			}
			return YES;
		}
	}
	return NO;
}

// DockingManager::createDockableDlg (:565) — attach a widget record to a
// container index, allocating float containers as the persisted/default
// state requires, then DMN_DOCK/DMN_FLOAT.
- (void)createDockableWidget:(NppDockWidget *)widget container:(NSInteger)iCont
                     visible:(BOOL)isVisible
{
	const NppDockRect zero = {};

	if (memcmp(&widget->_data.rcFloat, &zero, sizeof(NppDockRect)) == 0)
	{
		// if floated rect not set — GetWindowRect(data.hClient) of the
		// freshly created panel window (:590-593)
		widget->_data.rcFloat = [self defaultFloatRectForWidget:widget];

		// test if dialog is first time created (:595-621)
		if (iCont == -1)
		{
			// IsWindowVisible(data.hClient) — panels are created hidden and
			// registration itself shows them (viewDockedWidget → doDialog),
			// exactly like the reference.
			isVisible = NO;

			if (widget->_data.uMask & DWS_DF_FLOATING)
			{
				NppDockingContainerView *pCont =
					[[NppDockingContainerView alloc] initWithFloating:YES];
				pCont.manager = self;
				[pCont doDialog:isVisible floating:YES];
				widget->_data.iPrevCont = (widget->_data.uMask & 0x30000000) >> 28;
				iCont = (NSInteger)_containers.count;
				[_containers addObject:pCont];
			}
			else
			{
				iCont = (widget->_data.uMask & 0x30000000) >> 28;
				widget->_data.iPrevCont = -1;
			}
		}
	}
	else if ((iCont >= NppDockContMax) || (widget->_data.iPrevCont >= NppDockContMax))
	{
		if (iCont >= NppDockContMax)
		{
			// safe guard (:627-630)
			if (iCont >= kContMapMax)
				return;

			if (_iContMap[iCont] == -1)
			{
				NppDockingContainerView *pCont =
					[[NppDockingContainerView alloc] initWithFloating:YES];
				pCont.manager = self;
				[pCont doDialog:isVisible floating:YES];
				_iContMap[iCont] = (int)_containers.count;
				[_containers addObject:pCont];
			}
			iCont = _iContMap[iCont];
		}
		else
		{
			// previous container is in floating state (:648-663)
			if (widget->_data.iPrevCont >= kContMapMax)
			{
				widget->_data.iPrevCont = -1;
			}
			else
			{
				if (_iContMap[widget->_data.iPrevCont] == -1)
				{
					NppDockingContainerView *pCont =
						[[NppDockingContainerView alloc] initWithFloating:YES];
					pCont.manager = self;
					[pCont doDialog:NO floating:YES];
					[pCont reSizeToWH:widget->_data.rcFloat];
					_iContMap[widget->_data.iPrevCont] = (int)_containers.count;
					[_containers addObject:pCont];
				}
				widget->_data.iPrevCont = _iContMap[widget->_data.iPrevCont];
			}
		}
	}

	// attach docked widget (:666-668)
	if ((NSUInteger)iCont < _containers.count)
		[_containers[(NSUInteger)iCont] createDockedWidget:widget];

	// notify client zone (:670-683)
	if (iCont < NppDockContMax)
	{
		[self sendNotify:widget code:DmnDock container:iCont];
	}
	else
	{
		[self sendNotify:widget code:DmnFloat container:iCont];
		// startup restore of a floating panel may skip the layout pass —
		// force one (the reference's forced WM_SIZE, :676-682)
		[_containers[(NSUInteger)iCont] onSize];
	}
}

// GetWindowRect(data.hClient) for a fresh panel — the panel-provided default
// floating rect (400x300 centered-ish fallback, matching the Win32 dialog
// template default the DockingDlgInterface dialogs are created with).
- (NppDockRect)defaultFloatRectForWidget:(NppDockWidget *)widget
{
	if ([widget.panel respondsToSelector:@selector(panelDefaultFloatRect)])
	{
		const NSRect r = [widget.panel panelDefaultFloatRect];
		const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
		const long x = (long)lround(r.origin.x);
		const long y = (long)lround(primaryH - r.origin.y - r.size.height);   // top (y-down)
		return NppDockRect{ x, y, x + (long)lround(r.size.width),
		                    y + (long)lround(r.size.height) };
	}
	return NppDockRect{ 0, 0, 400, 300 };
}

// ---------------------------------------------------------------------------
// NPPM_DMMVIEWOTHERTAB / setActiveTab (DockingManager::setActiveTab :715)
// ---------------------------------------------------------------------------
- (void)setActiveTabInContainer:(NSInteger)iCont item:(NSInteger)iItem
{
	if (iCont == -1 || iCont >= kContMapMax || _iContMap[iCont] == -1 || iItem == -1)
		return;
	[_containers[(NSUInteger)_iContMap[iCont]] setActiveTabAtIndex:iItem];
}

// ---------------------------------------------------------------------------
// showDockableDlg (DockingManager.cpp:726-750)
// ---------------------------------------------------------------------------
- (void)showDockablePanel:(id<NppDockablePanel>)panel visible:(BOOL)visible
{
	for (NppDockingContainerView *cont in _containers)
	{
		NppDockWidget *w = [cont findDockedWidgetByPanel:panel];
		if (w)
		{
			[cont showDockedWidget:w visible:visible];
			return;
		}
	}
}

- (void)showDockablePanelNamed:(NSString *)name visible:(BOOL)visible
{
	for (NppDockingContainerView *cont in _containers)
	{
		NppDockWidget *w = [cont findDockedWidgetByName:name];
		if (w)
		{
			[cont showDockedWidget:w visible:visible];
			return;
		}
	}
}

// NPPM_DMMREMOVE (NppBigSwitch.cpp:3260) — drop the panel's tab, detach the
// content view and let the remaining panels reclaim the space (Phase 29).
- (void)removeDockablePanel:(id<NppDockablePanel>)panel
{
	for (NppDockingContainerView *cont in _containers)
	{
		NppDockWidget *w = [cont findDockedWidgetByPanel:panel];
		if (w)
		{
			[cont removeDockedWidget:w];
			[self resize];
			return;
		}
	}
}

// NPPM_DMMUPDATEDISPINFO (NppBigSwitch.cpp:3235 + DockingManager::
// updateContainerInfo :1015).
- (void)updateContainerInfo:(id<NppDockablePanel>)panel
{
	for (NppDockingContainerView *cont in _containers)
	{
		if ([cont updateInfoForPanel:panel])
			return;
	}
}

// Notepad_plus.cpp:1050-1063 equivalent — hide/show the float windows
// (main window minimize, modal preference loops).
- (void)showFloatingContainers:(BOOL)show
{
	for (NSInteger i = NppDockContMax; i < (NSInteger)_containers.count; ++i)
	{
		NppDockingContainerView *cont = _containers[(NSUInteger)i];
		if (!cont.contVisible)
			continue;
		if (show)
			[cont.floatWindow orderFront:nil];
		else
			[cont.floatWindow orderOut:nil];
	}
}

// ---------------------------------------------------------------------------
// Container inspection (DockingManager.h:60-77 + :945-1013)
// ---------------------------------------------------------------------------
- (NSArray<NppDockingContainerView *> *)containerInfo { return [_containers copy]; }

- (NppDockingContainerView *)containerAtIndex:(NSInteger)i
{
	if (i < 0 || i >= (NSInteger)_containers.count)
		return nil;
	return _containers[(NSUInteger)i];
}

- (NSInteger)containerIndex:(NppDockingContainerView *)cont
{
	return (NSInteger)[_containers indexOfObjectIdenticalTo:cont];
}

- (BOOL)doesContExist:(NSInteger)iCont
{
	return iCont >= 0 && (NSUInteger)iCont < _containers.count;
}

- (const NppDockRect *)dockRegions { return _rcRegion; }

- (void)getDockInfo:(NppDockRect *)outRegions
{
	for (NSInteger i = 0; i < NppDockContMax; ++i)
		outRegions[i] = _rcRegion[i];
}

- (NppDockRect)managerScreenRect
{
	NppDockRect r = {};
	NSWindow *win = _view.window;
	if (!win)
		return r;
	const NSRect scr = [win convertRectToScreen:_view.frame];
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	r.left = (long)lround(scr.origin.x);
	r.top = (long)lround(primaryH - (scr.origin.y + scr.size.height));
	r.right = (long)lround(scr.size.width);
	r.bottom = (long)lround(scr.size.height);
	return r;
}

- (std::vector<NppDockRect>)visibleContainerRects
{
	std::vector<NppDockRect> out;
	for (NppDockingContainerView *cont in _containers)
	{
		if (cont.contVisible)
			out.push_back([cont windowScreenRect]);
	}
	return out;
}

// findEmptyContainerIndex (:968) — a hidden float container unreferenced by
// any docked widget's iPrevCont.
- (NSInteger)findEmptyContainerIndex
{
	const NSInteger count = (NSInteger)_containers.count;
	std::vector<char> pPrevDockList((size_t)count + 2, 0);   // pArrayPos = +1
	char *pArrayPos = pPrevDockList.data() + 1;               // [-1] is valid

	for (NSInteger iCont = 0; iCont < NppDockContMax; ++iCont)
	{
		for (NppDockWidget *w in [_containers[(NSUInteger)iCont] dataOfAllTabs])
		{
			if (w->_data.iPrevCont < count && w->_data.iPrevCont >= -1)
				pArrayPos[w->_data.iPrevCont] = 1;
			else
				w->_data.iPrevCont = -1;   // invalid config data (local reset)
		}
	}

	for (NSInteger iCont = NppDockContMax; iCont < count; ++iCont)
	{
		if (pArrayPos[iCont] == 0 && !_containers[(NSUInteger)iCont].contVisible)
			return iCont;
	}
	return -1;
}

// ---------------------------------------------------------------------------
// DMM_* router (runProc :215-397)
// ---------------------------------------------------------------------------
- (void)dmmDock:(NppDockingContainerView *)src
{
	[self toggleActiveWidget:src message:DmmDock fresh:NO floatRect:NULL];
}

- (void)dmmFloat:(NppDockingContainerView *)src
{
	[self toggleActiveWidget:src message:DmmFloat fresh:NO floatRect:NULL];
}

// DockingCont::runProcTab WM_LBUTTONDBLCLK (:777-781) — DMM_DOCK while
// floating, DMM_FLOAT while docked.
- (void)dmmToggleFloatDock:(NppDockingContainerView *)src
{
	if ([src isFloating])
		[self dmmDock:src];
	else
		[self dmmFloat:src];
}

- (void)dmmDockAll:(NppDockingContainerView *)src
{
	[self toggleVisWidget:src message:DmmDock floatRect:NULL];
}

- (void)dmmFloatAll:(NppDockingContainerView *)src
{
	[self toggleVisWidget:src message:DmmFloat floatRect:NULL];
}

- (void)dmmMove:(NppDockingContainerView *)src
{
	[NppDockGripper startGripWithContainer:src manager:self];
}

// DMM_CLOSE (:369-374) — DMN_CLOSE to the active widget; YES = allowed.
- (BOOL)dmmClose:(NppDockingContainerView *)src
{
	NppDockWidget *act = [src dataOfActiveTab];
	if (!act)
		return YES;
	return [self sendNotify:act code:DmnClose container:0] != 0;
}

// ---------------------------------------------------------------------------
// SendNotify (DockingManager.cpp:741) — DMN_* to the panel; the return value
// is the DWLP_MSGRESULT equivalent (DMN_CLOSE veto).
// ---------------------------------------------------------------------------
- (NSInteger)sendNotify:(NppDockWidget *)widget code:(NppDockNotify)code container:(NSInteger)iCont
{
	id<NppDockablePanel> panel = widget.panel;
	switch (code)
	{
		case DmnClose:
			if ([panel respondsToSelector:@selector(panelShouldClose)])
				return [panel panelShouldClose] ? 1 : 0;
			return 1;   // DockingDlgInterface default: allow
		case DmnDock:
			if ([panel respondsToSelector:@selector(panelDockedToContainer:)])
				[panel panelDockedToContainer:iCont];
			return 1;
		case DmnFloat:
			if ([panel respondsToSelector:@selector(panelFloatingInContainer:)])
				[panel panelFloatingInContainer:iCont];
			return 1;
		case DmnSwitchIn:
			if ([panel respondsToSelector:@selector(panelSwitchedIn)])
				[panel panelSwitchedIn];
			return 1;
		case DmnSwitchOff:
			if ([panel respondsToSelector:@selector(panelSwitchedOff)])
				[panel panelSwitchedOff];
			return 1;
		case DmnFloatDropped:
			if ([panel respondsToSelector:@selector(panelFloatDropped)])
				[panel panelFloatDropped];
			return 1;
		default:
			return 1;
	}
}

// ---------------------------------------------------------------------------
// toggleActiveWidget (DockingManager.cpp:772) — move the ACTIVE tab to a
// float container (new or reused via iPrevCont).
// ---------------------------------------------------------------------------
- (NppDockingContainerView *)toggleActiveWidget:(NppDockingContainerView *)src
                                        message:(NppDockMgrMsg)message
                                          fresh:(BOOL)bNew
                                      floatRect:(const NppDockRect *)prcFloat
{
	NppDockWidget *widget = [src dataOfActiveTab];
	if (!widget)
		return nil;

	const NSInteger iContSrc = [self containerIndex:src];
	const NSInteger iContPrev = widget->_data.iPrevCont;
	BOOL isCont = [self doesContExist:iContPrev];
	NppDockingContainerView *pContTgt = nil;

	if (prcFloat != NULL)
		widget->_data.rcFloat = *prcFloat;

	if (!isCont || bNew)
	{
		const NSInteger iContNew = [self findEmptyContainerIndex];
		if (iContNew == -1)
		{
			pContTgt = [[NppDockingContainerView alloc] initWithFloating:YES];
			pContTgt.manager = self;
			[pContTgt doDialog:YES floating:YES];

			// change only on toggling (:797-800)
			if (!bNew || ![src isFloating])
				widget->_data.iPrevCont = (int)iContSrc;

			[pContTgt createDockedWidget:widget];
			[_containers addObject:pContTgt];
		}
		else
		{
			pContTgt = _containers[(NSUInteger)iContNew];

			if ([src isFloating] != [pContTgt isFloating])
				widget->_data.iPrevCont = (int)iContSrc;

			[pContTgt createDockedWidget:widget];
		}
	}
	else
	{
		pContTgt = _containers[(NSUInteger)iContPrev];
		widget->_data.iPrevCont = (int)iContSrc;
		[pContTgt createDockedWidget:widget];
	}

	[self sendNotify:widget code:(message == DmmDock ? DmnDock : DmnFloat)
	           container:[self containerIndex:pContTgt]];

	[src removeDockedWidget:widget];
	return pContTgt;
}

// toggleVisWidget (DockingManager.cpp:830) — move ALL visible tabs.
- (NppDockingContainerView *)toggleVisWidget:(NppDockingContainerView *)src
                                     message:(NppDockMgrMsg)message
                                   floatRect:(const NppDockRect *)prcFloat
{
	NSArray<NppDockWidget *> *vTbData = [src dataOfVisibleTabs];   // snapshot
	NppDockWidget *pTbData = [src dataOfActiveTab];

	const NSInteger iContSrc = [self containerIndex:src];
	NSInteger iContPrev = pTbData ? pTbData->_data.iPrevCont : -1;
	BOOL isCont = [self doesContExist:iContPrev];
	NppDockingContainerView *pContTgt = nil;

	// at first hide the container and resize (:845-847)
	[src doDialog:NO];
	[self resize];

	for (NppDockWidget *widget in vTbData)
	{
		if (prcFloat != NULL)
			widget->_data.rcFloat = *prcFloat;

		if (!isCont)
		{
			pContTgt = [[NppDockingContainerView alloc] initWithFloating:YES];
			pContTgt.manager = self;
			[pContTgt doDialog:YES floating:YES];

			widget->_data.iPrevCont = (int)iContSrc;
			[pContTgt createDockedWidget:widget];
			[_containers addObject:pContTgt];

			isCont = YES;
			iContPrev = [self containerIndex:pContTgt];
		}
		else
		{
			pContTgt = _containers[(NSUInteger)iContPrev];
			widget->_data.iPrevCont = (int)iContSrc;
			[pContTgt createDockedWidget:widget];
		}

		[self sendNotify:widget code:(message == DmmDock ? DmnDock : DmnFloat)
		           container:[self containerIndex:pContTgt]];

		[src removeDockedWidget:widget];
	}

	if (iContPrev >= 0 && (NSUInteger)iContPrev < _containers.count)
		[_containers[(NSUInteger)iContPrev] setActiveTab:pTbData];
	return pContTgt;
}

// toggleActiveWidget(src, tgt) → toggleWidget (:884-943).
- (void)toggleActiveWidget:(NppDockingContainerView *)src toContainer:(NppDockingContainerView *)tgt
{
	NppDockWidget *widget = [src dataOfActiveTab];
	if (!widget)
		return;
	[self toggleWidget:src target:tgt widget:widget];
}

// toggleVisWidget(src, tgt) (:892-907).
- (void)toggleVisWidget:(NppDockingContainerView *)src toContainer:(NppDockingContainerView *)tgt
{
	NSArray<NppDockWidget *> *dwDataVect = [src dataOfVisibleTabs];   // snapshot
	NppDockWidget *dwData = [src dataOfActiveTab];

	[src doDialog:NO];
	[self resize];

	for (NppDockWidget *widget in dwDataVect)
		[self toggleWidget:src target:tgt widget:widget];

	[tgt setActiveTab:dwData];
}

// toggleWidget (:923-943).
- (void)toggleWidget:(NppDockingContainerView *)src target:(NppDockingContainerView *)tgt
              widget:(NppDockWidget *)widget
{
	const NSInteger iContSrc = [self containerIndex:src];
	const NSInteger iContTgt = [self containerIndex:tgt];

	// dock↔float transition records the previous container (:927-932)
	if ((iContSrc < NppDockContMax && iContTgt >= NppDockContMax) ||
	    (iContSrc >= NppDockContMax && iContTgt < NppDockContMax))
		widget->_data.iPrevCont = (int)iContSrc;

	[self sendNotify:widget code:(iContTgt < NppDockContMax ? DmnDock : DmnFloat)
	           container:iContTgt];

	[tgt createDockedWidget:widget];
	[src removeDockedWidget:widget];
}

// ---------------------------------------------------------------------------
// Active gripper session (DMM_MOVE :346-351)
// ---------------------------------------------------------------------------
- (NppDockGripper *)activeGripper { return [NppDockGripper activeGripper]; }

// ---------------------------------------------------------------------------
// Screenshot QA seam (NPP_QA_PHASE84, qa/phase84)
// ---------------------------------------------------------------------------
// A caption that does not draw is invisible to every behavioural check in this
// tree — none of the suite's 3,556-odd assertions looks at pixels — so the only
// instrument that can settle "is the caption on screen" is a screenshot. The one
// thing a harness cannot infer from the outside is WHERE the port believes it
// drew: measuring a caption the harness guessed the position of proves nothing
// about the port. So the port reports the rects it painted, in the coordinate
// space the capture is in (window points, top-left origin, the whole window
// including the title bar — which is exactly what `screencapture -l<id>` writes),
// and the harness reads the colour that landed there.
//
// NPP_QA_PHASE84=1          report once, from a settled main queue
// NPP_QA_PHASE84=focus      focus the first docked panel first, so its caption is
//                           the ACTIVE one, then report
// NPP_QA_PHASE84=interact   then drive the caption and tab strip with synthetic
//                           mouse events and report what each click did
- (void)_qa84Report
{
	NSWindow *win = _view.window;
	const CGFloat contentH = win.contentView.frame.size.height;
	// `screencapture -l<id>` writes the whole window, title bar included, so the
	// harness needs y measured from the window's top edge, not the content view's.
	const CGFloat titleBar = win ? win.frame.size.height - contentH : 0;

	// view rect -> window points, y down from the top of the whole window
	NSString *(^winRect)(NSView *, NSRect) = ^NSString *(NSView *v, NSRect r) {
		if (!v.window)
			return @"none";
		const NSRect w = [v convertRect:r toView:nil];   // window coords, y up
		return [NSString stringWithFormat:@"%.0f,%.0f,%.0f,%.0f", w.origin.x,
		        titleBar + (contentH - (w.origin.y + w.size.height)),
		        w.size.width, w.size.height];
	};

	NSLog(@"p84: window %.0f titlebar %.0f content %@", win.frame.size.height,
	      titleBar, NSStringFromRect(win.contentView.bounds));

	NSInteger i = -1;
	for (NppDockingContainerView *c in _containers)
	{
		++i;
		if (c.tabItemCount == 0)
			continue;   // an empty base container draws nothing to measure
		NSLog(@"p84: cont[%ld] float=%d hidden=%d tabs=%ld strip=%d win=%@",
		      (long)i, (int)c.isFloating, (int)c.isHidden, (long)c.tabItemCount,
		      (int)c.tabStripShown, winRect(c, c.bounds));
		// The caption is 18pt across the top of a docked container and the whole
		// window of a floating one (getCaptionWnd) — the two rects the reference
		// owner-draws, and the two the harness reads pixels out of.
		NSLog(@"p84:   caption %@ active=%d", winRect(c, c.captionRect),
		      (int)[c isActiveCaption]);
		if (c.tabStripShown)
			NSLog(@"p84:   strip %@", winRect(c, [c tabStripRect]));
		for (NSUInteger t = 0; t < (NSUInteger)c.tabItemCount; ++t)
			NSLog(@"p84:   tab[%lu] %@ selected=%d", (unsigned long)t,
			      winRect(c, [c tabRectAtIndex:t]),
			      (int)(c.activeTab == (NSInteger)t));
		// And the arithmetic the drawing depends on, asserted against the
		// reference's constants rather than against this build's own.
		[c qa84LogChecks];
	}
}

// ---------------------------------------------------------------------------
// The interaction half (NPP_QA_PHASE84=interact)
// ---------------------------------------------------------------------------
// The caption and the tab strip exist to be clicked, and no screenshot can show
// that a click does anything. Both are plain AppKit mouse handlers on the
// container here — the same three methods the reference's three window procs
// dispatch — so they can be driven with synthetic events carrying the same
// locationInWindow and clickCount the WindowServer would deliver. Every check
// below therefore runs the real chain: point → isInRect zone → action, with
// nothing substituted for the handler.
- (NSEvent *)_qa84EventAt:(NSPoint)winPoint type:(NSEventType)type clicks:(NSInteger)clicks
{
	return [NSEvent mouseEventWithType:type location:winPoint modifierFlags:0
	                           timestamp:0 windowNumber:0 context:nil
	                         eventNumber:0 clickCount:clicks
	                            pressure:(type == NSEventTypeLeftMouseUp ? 0 : 1)];
}

// One click of `clicks` at a point given in the container's own coordinates —
// the same coordinate space the caption/tab rects above are reported in.
- (void)_qa84Click:(NppDockingContainerView *)c at:(NSPoint)p clicks:(NSInteger)clicks
{
	const NSPoint win = [c convertPoint:p toView:nil];
	[c mouseDown:[self _qa84EventAt:win type:NSEventTypeLeftMouseDown clicks:clicks]];
	[c mouseUp:[self _qa84EventAt:win type:NSEventTypeLeftMouseUp clicks:clicks]];
}

- (void)_qa84Interact
{
	__block NSInteger total = 0, bad = 0;
	void (^check)(NSString *, NSInteger, NSInteger) = ^(NSString *n, NSInteger got, NSInteger want) {
		++total;
		if (got != want)
			++bad;
		NSLog(@"p84: act %-22@ got %ld want %ld %@", n, (long)got, (long)want,
		      got == want ? @"ok" : @"FAIL");
	};

	// The container a widget lives in RIGHT NOW. Float and dock are not a flag on
	// the container you clicked: toggleVisWidget (:836-893) builds a target
	// container, moves the widgets into it and empties the source, so the object
	// to assert on after a step is whichever container holds the panel now.
	NppDockingContainerView *(^ownerOf)(NppDockWidget *) = ^NppDockingContainerView *(NppDockWidget *w) {
		for (NppDockingContainerView *k in _containers)
			if ([[k dataOfAllTabs] containsObject:w])
				return k;
		return nil;
	};

	NppDockingContainerView *c = nil;
	for (NppDockingContainerView *k in _containers)
	{
		if (k.tabItemCount >= 2 && !k.isFloating && !k.isHidden)
		{
			c = k;
			break;
		}
	}
	if (!c)
	{
		NSLog(@"p84: act no 2-tab docked container to drive (need NPP_QA_DOCK=tabs)");
		return;
	}
	NppDockWidget *other = [c dataOfAllTabs][1];

	// 1. a tab click selects that tab (runProcTab WM_LBUTTONDOWN/UP → selectTab),
	//    and the selected panel's view is the one on screen.
	NSRect r = [c tabRectAtIndex:0];
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:1];
	check(@"tabClickSelects", c.activeTab, 0);
	NppDockWidget *w = [c dataOfActiveTab];
	check(@"tabClickShowsPanel", (w.contentView && !w.contentView.hidden) ? 1 : 0, 1);

	// 2. a caption double-click floats everything the container holds (:349
	//    DMM_FLOATALL) into one new float, and the same click on the float docks
	//    it all back (:1174 DMM_DOCKALL).
	r = c.captionRect;
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	NppDockingContainerView *f = ownerOf(w);
	check(@"captionDblFloats", f.isFloating, 1);
	check(@"floatAllTabs", f.tabItemCount, 2);
	r = f.captionRect;
	[self _qa84Click:f at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	NppDockingContainerView *d = ownerOf(w);
	check(@"captionDblDocks", d.isFloating, 0);
	check(@"dockAllTabs", d.tabItemCount, 2);

	// 3. a tab-strip double-click moves only the ACTIVE panel (:779 DMM_FLOAT /
	//    DMM_DOCK), so its sibling stays docked and the strip goes away on both
	//    sides — one panel each.
	r = d.tabStripRect;
	[self _qa84Click:d at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	NppDockingContainerView *f2 = ownerOf(w);
	check(@"stripDblFloatsOne", f2.isFloating, 1);
	check(@"stripDblFloatSingleton", f2.tabItemCount, 1);
	check(@"stripDblSiblingStays", ownerOf(other).isFloating, 0);
	// The float now holds one panel and has no strip left, so it comes back by its
	// caption double-click (DMM_DOCKALL), which restores the 2-tab docked container.
	r = f2.captionRect;
	[self _qa84Click:f2 at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	check(@"floatDblDocksBack", d.tabItemCount, 2);

	// 4. a drag off a tab hands the move to the gripper with the from-tab flag set
	//    (runProcTab WM_MOUSEMOVE :821-829 → startGrip → initTabInformation). The
	//    session is hook-driven, so it is cancelled again right here.
	r = [d tabRectAtIndex:1];
	const NSPoint win = [d convertPoint:NSMakePoint(NSMidX(r), NSMidY(r)) toView:nil];
	[d mouseDown:[self _qa84EventAt:win type:NSEventTypeLeftMouseDown clicks:1]];
	[d mouseDragged:[self _qa84EventAt:win type:NSEventTypeLeftMouseDragged clicks:1]];
	NppDockGripper *g = NppDockGripper.activeGripper;
	check(@"dragStartsGrip", g.dragging, 1);
	check(@"gripFromTab", g.startMovingFromTab, 1);
	[g cancel];
	check(@"gripEnds", NppDockGripper.activeGripper == nil, 1);

	// 5. the close button closes the panel under it (WM_LBUTTONUP :337 → doClose →
	//    DMM_CLOSE → DMN_CLOSE), which leaves one tab in the container.
	r = d.captionCloseRect;
	[self _qa84Click:d at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:1];
	check(@"closeDropsOneTab", d.tabItemCount, 1);
	check(@"closeKeepsContainer", d.tabItemCount > 0, 1);

	NSLog(@"p84: interaction checks %ld/%ld %@", (long)(total - bad), (long)total,
	      bad == 0 ? @"ok" : @"FAILED");
}

- (void)_qa84Act
{
	// "focus" reports the ACTIVE caption; "interact" drives the mouse handlers;
	// anything else reports the state as launched.
	NSString *mode = NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE84"];
	const BOOL focus = [mode isEqualToString:@"focus"];
	const BOOL interact = [mode isEqualToString:@"interact"];
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		if (focus)
		{
			// The caption draws active only when the container holds the key
			// window's first responder (refreshActiveStates, the IsChild test).
			for (NppDockingContainerView *c in _containers)
			{
				if (c.tabItemCount == 0 || c.isFloating)
					continue;
				[c focusClient];
				break;
			}
		}
		[self _qa84Report];
		if (interact)
			[self _qa84Interact];
	});
}

@end
