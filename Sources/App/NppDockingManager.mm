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
#include "Parameters.h"       // Phase 85 — NppParameters (the chapter's reader/writer, the keep-state flags)
#include "menuCmdID.h"        // Phase 85 — the IDM_ ids the boot replay runs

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

		// Phase 85 — the two ends of the DockingManager chapter. The exit half
		// is the reference's saveDockingParams + createXmlTreeFromGUIParams
		// (NppBigSwitch.cpp:3028); the boot half is Notepad_plus::init
		// :884-941, whose own moment is just after init returns and before the
		// message loop runs (Notepad_plus_Window.cpp:300-319), which is what a
		// main-queue hop from here is: the app delegate's own launch work, the
		// config load and the boot seams all finish before it.
		[[NSNotificationCenter defaultCenter] addObserver:self
			selector:@selector(nppDockSaveOnQuit:)
			name:NSApplicationWillTerminateNotification object:nil];
		dispatch_async(dispatch_get_main_queue(), ^{
			[self nppDockRestoreSavedPanels];
		});

		// NPP_QA_PHASE85 (qa/phase85): build or report the persisted layout.
		// Runs after the restore above, which was queued first.
		[self _qa85Act];

		// NPP_QA_PHASE84 (qa/phase84): report the caption/tab rects the port
		// paints, once the window has settled. See _qa84Act.
		if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE84"] != nil)
			[self _qa84Act];

		// NPP_QA_PHASE88 (qa/phase88): report the panel a *plugin* docked and
		// drive its float, re-dock and close. See _qa88Act.
		if (NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE88"] != nil)
			[self _qa88Act];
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
	                      : NppDockInternalFunctionStr;   // NppConstants.h:43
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
		// self-> is the warning's own advice: the block does retain self (the
		// manager outlives the QA step), and saying so is the point.
		for (NppDockingContainerView *k in self->_containers)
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
			for (NppDockingContainerView *c in self->_containers)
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

// ===========================================================================
// Phase 85 — the DockingManager chapter's two ends
// ===========================================================================
// config.xml's <GUIConfig name="DockingManager"> is written from the live
// layout when the program quits and read back into NppDockingManagerData when
// it starts. The data model, the reader and the writer are NppCore's
// (NppDocking.h + Parameters.cpp's feedDockingManager/writeDockingManagerConfig);
// what lives here is the part that needs the windows in front of it: measuring
// the live layout (Notepad_plus::saveDockingParams, Notepad_plus.cpp:1061-1165)
// and asking the application to open the panels the file names
// (Notepad_plus::init :884-941 + the Notepad_plus_Window.cpp:311-319 replay).

// NppDocking.h — GetSystemMetrics(SM_CXSCREEN/SM_CYSCREEN) (the reader's clamp
// window, Parameters.cpp:7365) and isWindowVisibleOnAnyMonitor
// (MISC/Common/Common.cpp:2274-2317). NSScreen answers both: the first screen
// is the primary monitor, its frame is the primary size, and a rect is visible
// when it lands on some screen's work area — visibleFrame, the counterpart of
// MONITORINFOEX::rcWork, which leaves the menu bar and the Dock out exactly as
// the Windows taskbar is left out.
bool nppPrimaryScreenSize(long &cx, long &cy)
{
	const NSScreen *primary = NSScreen.screens.firstObject;
	if (primary == nil)
		return false;
	cx = (long)lround(primary.frame.size.width);
	cy = (long)lround(primary.frame.size.height);
	return true;
}

// NSRect (y-up, from the primary screen's bottom) → the y-down absolute RECT
// this header and config.xml store. The anchor is the primary screen's top —
// the same one DockRectInScreenOfWindow (NppDockingContainerView.mm:112) and
// reSizeToWH: (NppDockingContainerView.mm:247) use, so a rect measured here is
// in the space the collector writes and the reader reads.
static NppDockRect NppDockScreenRectDown(NSRect r)
{
	const CGFloat primaryH = NSScreen.screens.firstObject.frame.size.height;
	return NppDockRect{ (long)lround(r.origin.x),
	                    (long)lround(primaryH - (r.origin.y + r.size.height)),
	                    (long)lround(r.origin.x + r.size.width),
	                    (long)lround(primaryH - r.origin.y) };
}

bool nppRectVisibleOnAnyScreen(const NppDockRect &rc)
{
	// IntersectRect() is the rule the reference leans on, and it is the reason
	// an off-screen rect is caught: an empty or inverted rect intersects
	// nothing. A chapter copied from a machine with a wider monitor, and a
	// chapter whose coordinates are plain wrong, both land here — and the
	// reader resets them to factory defaults instead of restoring a window no
	// pixel can reach.
	auto intersects = [](const NppDockRect &a, const NppDockRect &b) {
		return MAX(a.left, b.left) < MIN(a.right, b.right)
		    && MAX(a.top, b.top) < MIN(a.bottom, b.bottom);
	};

	if (NSScreen.screens.firstObject == nil)
		return false;

	// Step 1 (Common.cpp:2296-2310) — completely outside the virtual screen.
	NppDockRect virtualScreen = {};
	for (NSUInteger i = 0; i < NSScreen.screens.count; ++i)
	{
		const NppDockRect f = NppDockScreenRectDown(NSScreen.screens[i].frame);
		if (i == 0)
			virtualScreen = f;
		else
		{
			virtualScreen.left = MIN(virtualScreen.left, f.left);
			virtualScreen.top = MIN(virtualScreen.top, f.top);
			virtualScreen.right = MAX(virtualScreen.right, f.right);
			virtualScreen.bottom = MAX(virtualScreen.bottom, f.bottom);
		}
	}
	if (!intersects(rc, virtualScreen))
		return false;

	// Step 2 (:2312-2316) — inside the virtual screen but in the gap between
	// monitors: each present screen's work area is asked in turn.
	for (NSScreen *s in NSScreen.screens)
	{
		if (intersects(rc, NppDockScreenRectDown(s.visibleFrame)))
			return true;
	}
	return false;
}

// ---------------------------------------------------------------------------
// Notepad_plus::saveDockingParams (Notepad_plus.cpp:1061-1165)
// ---------------------------------------------------------------------------
// Collects the live layout into the struct the writer serializes. The order it
// produces is the reference's and it is not arbitrary: per container the
// visible tabs first (in tab order, which is what <ActiveTabs activeTab>
// indexes), then the hidden ones, then that container's float rect and active
// tab.
- (void)nppDockSaveParams
{
	NppDockingManagerData &dmd = nppAppDefaults()._dockingData;

	dmd._leftWidth = (int)[self getDockedContSize:NppDockContLeft];
	dmd._rightWidth = (int)[self getDockedContSize:NppDockContRight];
	dmd._topHeight = (int)[self getDockedContSize:NppDockContTop];
	dmd._bottomHeight = (int)[self getDockedContSize:NppDockContBottom];

	dmd._containerTabInfo.clear();

	std::vector<NppPluginDlgDockingInfo> vPluginDockInfo;
	std::vector<NppFloatingWindowInfo> vFloatingWindowInfo;

	NSArray<NppDockingContainerView *> *vCont = [self containerInfo];
	for (NSUInteger i = 0; i < vCont.count; ++i)
	{
		NppDockingContainerView *cont = vCont[i];

		// save at first the visible Tb's (:1083-1093)
		for (NppDockWidget *w in [cont dataOfVisibleTabs])
		{
			if (!w->_data.name.empty())
				vPluginDockInfo.emplace_back(w->_data.moduleName.c_str(), w->_data.dlgID,
				                             (int)i, w->_data.iPrevCont, true);
		}

		// save the hidden Tb's (:1095-1105)
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			if (!w->_data.name.empty() && ![cont isTabVisible:w])
				vPluginDockInfo.emplace_back(w->_data.moduleName.c_str(), w->_data.dlgID,
				                             (int)i, w->_data.iPrevCont, false);
		}

		// save the position, when container is a floated one (:1107-1114).
		// windowScreenRect is the SHRUNK form ({x, y, width, height} — what the
		// Gripper wants); Windows' getWindowRect is absolute and the chapter
		// stores the absolute form, so left/top are added back.
		if (i >= (NSUInteger)NppDockContMax)
		{
			const NppDockRect sz = [cont windowScreenRect];
			vFloatingWindowInfo.emplace_back((int)i, (int)sz.left, (int)sz.top,
			                                 (int)(sz.left + sz.right),
			                                 (int)(sz.top + sz.bottom));
		}

		// save the active tab (:1116-1118)
		dmd._containerTabInfo.emplace_back((int)i, (int)[cont activeTab]);
	}

	// add the missing information and store it (:1121-1164). A panel that was
	// open last session and is not open now has no live container to describe
	// it — closing a panel destroys its widget — so without this pass the
	// chapter would forget the panels the user closed, and reopening one would
	// put it back in its factory container instead of the one it came from. The
	// rows are carried forward, and so is the float rect they point at
	// (floatContArray keeps a vanished container's rect from being written once
	// per row that mentions it).
	std::vector<bool> floatContArray(kContMapMax, false);   // :1122-1123 (UCHAR[50])

	for (size_t i = 0, len4 = dmd._pluginDockInfo.size(); i < len4; ++i)
	{
		bool isStored = false;
		for (const NppPluginDlgDockingInfo &live : vPluginDockInfo)
		{
			if (dmd._pluginDockInfo[i] == live)
			{
				isStored = true;
				break;
			}
		}
		if (isStored)
			continue;

		int floatCont = -1;
		// "<= DOCKCONT_MAX" is the reference's own comparison (:1141/:1143), so
		// a docked row can name container 4 too; getFloatingRCFrom simply finds
		// nothing for a row that does not float. Kept verbatim — and it is the
		// guard that keeps the array write in range.
		if (dmd._pluginDockInfo[i]._currContainer <= NppDockContMax)
			floatCont = dmd._pluginDockInfo[i]._currContainer;
		else if (dmd._pluginDockInfo[i]._prevContainer <= NppDockContMax)
			floatCont = dmd._pluginDockInfo[i]._prevContainer;

		if (floatCont >= 0 && !floatContArray[(size_t)floatCont])
		{
			NppDockRect rc = {};
			if (dmd.getFloatingRCFrom(floatCont, rc))
				vFloatingWindowInfo.emplace_back(floatCont, (int)rc.left, (int)rc.top,
				                                 (int)rc.right, (int)rc.bottom);
			floatContArray[(size_t)floatCont] = true;
		}
		vPluginDockInfo.push_back(dmd._pluginDockInfo[i]);
	}

	dmd._pluginDockInfo = vPluginDockInfo;
	dmd._floatingWindowInfo = vFloatingWindowInfo;
}

// ---------------------------------------------------------------------------
// Notepad_plus::init :884-941 — the boot applier
// ---------------------------------------------------------------------------
// The four sizes are not here: -initWithClientView: presets the container
// regions from _dockingData, which is the port's counterpart of :892-895 and
// has to run before the first layout. What is left is the panel replay and the
// active tabs.
- (void)nppDockRestoreSavedPanels
{
	const NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	NppDockingManagerData &dmd = nppAppDefaults()._dockingData;
	const bool noSession = nppAppDefaults()._isCmdlineNosessionActivated;

	// _internalFuncIDs (Notepad_plus.h:312) — collected here and replayed after
	// the whole list has been walked, as the reference collects them in init and
	// replays them in Notepad_plus_Window::Run (:311-319).
	std::vector<int> internalFuncIDs;

	for (const NppPluginDlgDockingInfo &pdi : dmd._pluginDockInfo)
	{
		const bool isInternalFunc = pdi._name == NppDockInternalFunctionStr;

		bool showPanel = true;
		if (noSession)
		{
			// -nosession: the panels are not part of the session, so each one
			// comes back only if the user asked for that panel to be kept
			// (Preferences ▸ Session — the multiInst chapter's eight flags).
			const int id = pdi._internalID;
			const bool showProjectPanel = isInternalFunc && nppGUI._projectPanelKeepState
				&& (id != IDM_EDIT_CLIPBOARDHISTORY_PANEL && id != IDM_VIEW_DOCLIST
					&& id != IDM_EDIT_CHAR_PANEL && id != IDM_VIEW_FILEBROWSER
					&& id != IDM_VIEW_DOC_MAP && id != IDM_VIEW_FUNC_LIST);

			const bool showInternalPanel = isInternalFunc
				&& ((id == IDM_EDIT_CLIPBOARDHISTORY_PANEL && nppGUI._clipboardHistoryPanelKeepState)
					|| (id == IDM_VIEW_DOCLIST && nppGUI._docListKeepState)
					|| (id == IDM_EDIT_CHAR_PANEL && nppGUI._charPanelKeepState)
					|| (id == IDM_VIEW_FILEBROWSER && nppGUI._fileBrowserKeepState)
					|| (showProjectPanel)
					|| (id == IDM_VIEW_DOC_MAP && nppGUI._docMapKeepState)
					|| (id == IDM_VIEW_FUNC_LIST && nppGUI._funcListKeepState));

			showPanel = ((!isInternalFunc && nppGUI._pluginPanelKeepState) || showInternalPanel);
		}

		if (!(pdi._isVisible && showPanel))
			continue;

		// Already open: a boot seam or another launch path put it there, and the
		// reference's replay runs before anything can. Re-running the command
		// would toggle it closed — -command: is a toggle, not a show. This guard
		// is port-side, not a reference branch.
		if ([self nppDockIsPanelOpen:pdi])
			continue;

		if (isInternalFunc)
			internalFuncIDs.push_back(pdi._internalID);
		else
			nppDockRunPanelCommand(pdi._name, pdi._internalID);   // runPluginCommand (:932)
	}

	for (int id : internalFuncIDs)
		nppDockRunPanelCommand(NppDockInternalFunctionStr, id);   // WM_COMMAND (:312-318)

	// setActiveTab (:936-940) — the reference's own index space: the writer
	// stores the container's index in the container vector, while setActiveTab
	// maps a LOGICAL container through _iContMap and bails at or above
	// CONT_MAP_MAX. The four base containers are their own map entries, so a
	// base container's tab comes back and a float container's never does. Kept
	// as it is — setActiveTabInContainer:item: is that function.
	for (const NppContainerTabInfo &cti : dmd._containerTabInfo)
		[self setActiveTabInContainer:cti._cont item:cti._activeTab];
}

// Is (module, id) docked somewhere already? The identity <PluginDlg> itself
// uses — NppPluginDlgDockingInfo::operator== compares exactly these two.
- (BOOL)nppDockIsPanelOpen:(const NppPluginDlgDockingInfo &)pdi
{
	for (NppDockingContainerView *cont in [self containerInfo])
	{
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			if (w->_data.moduleName == pdi._name && w->_data.dlgID == pdi._internalID)
				return YES;
		}
	}
	return NO;
}

// NSApplicationWillTerminateNotification — the port's counterpart of the
// reference's exit tail (NppBigSwitch.cpp:3028 → Notepad_plus::saveGUIParams →
// saveDockingParams + createXmlTreeFromGUIParams). The app delegate's own
// config.xml save runs in applicationShouldTerminate:, which AppKit runs before
// it posts this notification, so the chapter joins the tree the delegate just
// wrote and the file is written once more, complete.
- (void)nppDockSaveOnQuit:(NSNotification *)note
{
	(void)note;
	[self nppDockSaveParams];

	NppParameters &nppParam = NppParameters::getInstance();
	if (nppParam.writeDockingManagerConfig())
		nppParam.saveConfig_xml();
}

// ---------------------------------------------------------------------------
// QA seam (NPP_QA_PHASE85, qa/phase85)
// ---------------------------------------------------------------------------
// Docking persistence has nothing to see: the proof is a file on disk and the
// layout the next launch builds from it, so the seam reports the numbers the
// chapter is made of rather than pixels.
//
// NPP_QA_PHASE85=build   open three internal panels through their real
//                        commands, set the four sizes, float one, move two into
//                        one container and show its second tab, then report
// NPP_QA_PHASE85=report  report only — what the boot restore rebuilt
//
// The report runs the collector first, so its lines are the same values the
// writer puts in config.xml. That is what lets the harness compare launch 1's
// report, the file, and launch 2's report — three views of one layout.
- (void)_qa85Act
{
	NSString *mode = NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE85"];
	if (mode == nil)
		return;

	const BOOL build = [mode isEqualToString:@"build"];
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		if (build)
		{
			// The panels open through their commands — the route the boot
			// restore uses too, so the two launches are comparable and every
			// panel the seam places is one the restore can place as well.
			nppDockRunPanelCommand(NppDockInternalFunctionStr, IDM_VIEW_DOCLIST);
			nppDockRunPanelCommand(NppDockInternalFunctionStr, IDM_VIEW_FUNC_LIST);
			nppDockRunPanelCommand(NppDockInternalFunctionStr, IDM_VIEW_DOC_MAP);

			[self setDockedContSize:260 forContainer:NppDockContLeft];
			[self setDockedContSize:240 forContainer:NppDockContRight];
			[self setDockedContSize:160 forContainer:NppDockContTop];
			[self setDockedContSize:140 forContainer:NppDockContBottom];

			// Function List and Document Map → BOTTOM, Document List → floating.
			// Every arrangement the chapter has a place for: two panels sharing a
			// container with a non-zero active tab, and a floating one with a rect.
			// Each move goes through the two calls a user's drag goes through — make
			// the panel its container's active tab, then hand that container to the
			// toggle engine, which moves exactly its ACTIVE widget
			// (DockingManager.cpp:895-900) — never a private shortcut.
			NppDockingContainerView *bottom = [self containerAtIndex:NppDockContBottom];

			// The home is resolved again for every move, from the containers as they
			// are NOW: rearranging them invalidates any list of homes taken
			// beforehand, and iterating the live container list would act a second
			// time on a container this same loop had already moved (the first
			// version of this seam floated the Document List and then handed it
			// straight back to the LEFT container).
			void (^moveToBottom)(NSString *) = ^(NSString *nm) {
				NppDockingContainerView *h = nil;
				for (NppDockingContainerView *c in [self containerInfo])
					if ([c findDockedWidgetByName:nm] != nil)
						h = c;
				if (h == nil || h == bottom)
					return;
				[h setActiveTab:[h findDockedWidgetByName:nm]];
				[self toggleActiveWidget:h toContainer:bottom];
			};
			moveToBottom(@"Function List");
			moveToBottom(@"Document Map");

			NppDockingContainerView *docListHome = nil;
			for (NppDockingContainerView *c in [self containerInfo])
				if ([c findDockedWidgetByName:@"Document List"] != nil)
					docListHome = c;
			if (docListHome != nil)
			{
				[docListHome setActiveTab:[docListHome findDockedWidgetByName:@"Document List"]];
				[self dmmFloat:docListHome];   // DMM_FLOAT
			}

			// The second tab of the BOTTOM container is the one showing, so
			// <ActiveTabs cont="3" activeTab="1"> is a real index rather than a
			// zero that would pass for any restore.
			if ([[bottom dataOfAllTabs] count] > 1)
				[bottom setActiveTabAtIndex:1];
		}

		[self _qa85Report];
	});
}

- (void)_qa85Report
{
	// Two views of the same layout, printed in this order:
	//   loaded    what config.xml left in NppDockingManagerData — the reader's
	//             output, clamps and off-screen resets included, before anything
	//             live has touched it
	//   collected what the windows on screen now are — the values the exit
	//             collector writes into the file
	// Only the second is what the file will say, and only the first says what
	// the file said, so a harness that wants to hold either rule needs both.
	// (The collector overwrites the struct, so "loaded" has to be printed first.)
	// The live containers, before anything is collected: the chapter's rows say
	// what the FILE claims is open, and these say what actually is — the two
	// disagree exactly when a restore did not happen (under -nosession, where the
	// *_KeepState flags decide) or happened into the wrong container.
	NSInteger i = -1;
	for (NppDockingContainerView *c in [self containerInfo])
	{
		++i;
		NSLog(@"p85: live cont %ld float %d tabs %lu active %ld", (long)i,
		      (int)[c isFloating], (unsigned long)[[c dataOfAllTabs] count],
		      (long)[c activeTab]);
	}

	[self _qa85Log:@"loaded "];
	[self nppDockSaveParams];
	[self _qa85Log:@"collected "];
}

// The chapter's numbers, as they stand in the struct. `tag` prefixes every line
// ("loaded " for the reader's output, "" for the collected one).
- (void)_qa85Log:(NSString *)tag
{
	const NppDockingManagerData &dmd = nppAppDefaults()._dockingData;
	NSMutableString *head = [NSMutableString stringWithString:@"p85: "];
	if (tag != nil)
		[head appendString:tag];

	// The reader clamps every saved size against the PRIMARY WIDTH — the two
	// heights included, which is the reference's own quirk (Parameters.cpp:
	// 7412-7427 hands one axis to all four calls), not this port's. Harnesses
	// check a hand-written out-of-range chapter against this number.
	long cx = 0, cy = 0;
	nppPrimaryScreenSize(cx, cy);
	NSLog(@"p85: screen %ld %ld", cx, cy);

	NSLog(@"%@sizes left %d right %d top %d bottom %d", head,
	      dmd._leftWidth, dmd._rightWidth, dmd._topHeight, dmd._bottomHeight);

	for (const NppFloatingWindowInfo &fwi : dmd._floatingWindowInfo)
		NSLog(@"%@float cont %d x %d y %d width %d height %d", head, fwi._cont,
		      (int)fwi._pos.left, (int)fwi._pos.top, (int)fwi._pos.right, (int)fwi._pos.bottom);

	for (const NppPluginDlgDockingInfo &pdi : dmd._pluginDockInfo)
		NSLog(@"%@panel %@ id %d curr %d prev %d visible %d", head,
		      [[NSString alloc] initWithUTF8String:wstring2string(pdi._name).c_str()],
		      pdi._internalID, pdi._currContainer, pdi._prevContainer, (int)pdi._isVisible);

	for (const NppContainerTabInfo &cti : dmd._containerTabInfo)
		NSLog(@"%@activetabs cont %d activeTab %d", head, cti._cont, cti._activeTab);

	NSLog(@"%@reported %lu panels %lu floats %lu tabs", head,
	      (unsigned long)dmd._pluginDockInfo.size(), (unsigned long)dmd._floatingWindowInfo.size(),
	      (unsigned long)dmd._containerTabInfo.size());
}

@end

// ---------------------------------------------------------------------------
// Phase 88 — the plugin-facing handle surface
// ---------------------------------------------------------------------------
@implementation NppDockingManager (PluginHandles)

// The Docking.h records hold std::wstring; the reference compares them with
// _wcsicmp, so they convert to NSString at this seam and compare there. (The
// container view file has the same one-liner for its own drawing code.)
static NSString *PluginHandleW2NS(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

// The handle one widget answers to. A plugin panel's is the NSView* it handed
// over (the wrapper's -panelClientHandle); an internal panel's is the panel
// object the record names, which is what the reference's hClient holds for the
// panels Notepad++ itself docks.
static void *NppWidgetClientHandle(NppDockWidget *w)
{
	if ([w.panel respondsToSelector:@selector(panelClientHandle)])
		return [w.panel panelClientHandle];
	return w->_data.client;
}

- (NppDockWidget *)dockWidgetForClientHandle:(void *)handle
{
	if (handle == nullptr)
		return nil;   // DockingManager.cpp:719 — a NULL hDlg matches no record

	for (NppDockingContainerView *cont in _containers)
	{
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			if (NppWidgetClientHandle(w) == handle)
				return w;
		}
	}
	return nil;
}

- (BOOL)showDockableWidgetForHandle:(void *)handle visible:(BOOL)visible
{
	// showDockableDlg (:715-726) walks the containers and stops at the first one
	// holding the widget — the same widget cannot be in two containers, so the
	// stop is not a choice, it is the loop's shape.
	for (NppDockingContainerView *cont in _containers)
	{
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			if (NppWidgetClientHandle(w) != handle || handle == nullptr)
				continue;
			[cont showDockedWidget:w visible:visible];
			return YES;
		}
	}
	return NO;
}

- (BOOL)updateContainerInfoForHandle:(void *)handle
{
	for (NppDockingContainerView *cont in _containers)
	{
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			if (NppWidgetClientHandle(w) != handle || handle == nullptr)
				continue;

			// The caller's IsWindowVisible(hDlg) gate (NppBigSwitch.cpp:3235):
			// a hidden panel is not repainted. A widget's client view is shown
			// only while its tab is the container's selected one
			// (NppDockingContainerView.mm:463), so "on screen and not hidden" is
			// the AppKit reading of a visible client window.
			const NSView *client = w.contentView;
			if (client == nil || client.window == nil || client.hidden)
				return NO;

			// The reference's updateCaption reads dwData->pszName and
			// pszAddInfo out of the record (DockingCont.cpp:1682-1690), and for a
			// plugin that record holds the plugin's own pointers, so an edit the
			// plugin made since it registered is already visible there. This
			// port's record holds std::wstring copies
			// (NppDockedWidgetData, NppDocking.h:125-141), so the live strings
			// have to be re-read from the panel — which for a plugin panel
			// follows those same pointers again (NppPluginDockPanel.mm) — before
			// the caption is drawn. Without this a plugin that renames its panel
			// and sends the message would repaint with the old text here but not
			// on Windows.
			if ([w.panel respondsToSelector:@selector(panelAddInfo)])
				w->_data.addInfo = DockNS2W([w.panel panelAddInfo]);
			return [cont updateInfoForPanel:w.panel];
		}
	}
	return NO;
}

- (void *)clientHandleForPanelName:(NSString *)name moduleName:(NSString *)moduleName
{
	if (moduleName == nil)
		return nullptr;   // :3259-3260 — no module name, the reference's NULL

	for (NppDockingContainerView *cont in _containers)
	{
		for (NppDockWidget *w in [cont dataOfAllTabs])
		{
			NSString *mod = PluginHandleW2NS(w->_data.moduleName);
			if ([mod caseInsensitiveCompare:moduleName] != NSOrderedSame)
				continue;   // :3272 _wcsicmp on pszModuleName

			// :3274-3278 — a NULL windowName asks for the module's first row.
			if (name == nil)
				return NppWidgetClientHandle(w);
			if ([PluginHandleW2NS(w->_data.name) caseInsensitiveCompare:name] == NSOrderedSame)
				return NppWidgetClientHandle(w);
		}
	}
	return nullptr;   // :3282 — no row matched, the reference's NULL
}

@end

// ---------------------------------------------------------------------------
// QA seam (NPP_QA_PHASE88, qa/phase88) — the panel a *plugin* docked
// ---------------------------------------------------------------------------
// Phase 88's claim is that a plugin's own NSView lives inside this framework's
// chrome: the container draws its caption and tab strip over a view the host
// never created and cannot see inside. Nothing in the suite can assert that from
// the host's side alone, and the plugin's side of it is qa/phase88/probe's own
// report. What only the host can say is here: which container the panel landed
// in, what the caption the container composes says (which is how the harness sees
// a plugin's live pszAddInfo, because the record is re-read, not cached), whether
// the tab strip carries the panel, whether the plugin's view followed the
// container into a float window and back, and whether a DMN_CLOSE the plugin
// vetoed actually kept the panel open.
//
// NPP_QA_PHASE88=drive    report the panels, float the container by its caption
//                         double-click, report, dock it back, report, then press
//                         the close button twice — once on the panel that allows
//                         the close, once on the one that vetoes DMN_CLOSE
// NPP_QA_PHASE88=<other>  report only: what the persisted <PluginDlg> chapter put
//                         where, which is the second half of the round trip
//
// Rows go to $NPP_QA_PHASE88_REPORT, the file the plugin creates and appends its
// own rows to. Both writers append one row at a time, so the file reads as the
// drive's timeline: the plugin's DMN_* rows land between the host's before-and-
// after measurements, which is the point of asking the plugin to receive them.
@implementation NppDockingManager (PluginPanelQA)

// The probe's bundle name — what its DockedWidgetData.pszModuleName carries and
// therefore what the widget record holds. The seam picks the probe's panels out
// of the containers with nothing else about the probe, so the host keeps no
// knowledge of a QA plugin anywhere but here.
static NSString *const kNppQa88Module = @"NppDockProbePlugin.bundle";

// The probe registers exactly two panels; the row keys name them the way the
// harness's expected table does.
static const int kNppQa88DlgB = 48002;

- (void)_qa88Row:(NSString *)key value:(NSString *)value
{
	// NSFileHandle rather than stdio: the file has two writers in one process and
	// this keeps the seam free of a handle to close.
	const char *path = getenv("NPP_QA_PHASE88_REPORT");
	if (path != NULL && path[0] != '\0')
	{
		NSString *file = [NSString stringWithUTF8String:path];
		NSData *line = [[NSString stringWithFormat:@"%@ %@\n", key, value]
			dataUsingEncoding:NSUTF8StringEncoding];
		NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:file];
		if (h != nil)
		{
			[h seekToEndOfFile];
			[h writeData:line];
			[h closeFile];
		}
	}
	NSLog(@"p88: %@ %@", key, value);
}

// The container a widget lives in RIGHT NOW. Float and dock move widgets between
// container objects (toggleVisWidget empties the source), so every step below
// re-asks instead of holding on to the container it clicked.
- (NppDockingContainerView *)_qa88OwnerOf:(NppDockWidget *)w
{
	for (NppDockingContainerView *c in _containers)
		if ([[c dataOfAllTabs] containsObject:w])
			return c;
	return nil;
}

- (NSArray<NppDockWidget *> *)_qa88ProbePanels
{
	NSMutableArray<NppDockWidget *> *out = [NSMutableArray array];
	for (NppDockingContainerView *c in _containers)
	{
		for (NppDockWidget *w in [c dataOfAllTabs])
		{
			if ([PluginHandleW2NS(w->_data.moduleName) isEqualToString:kNppQa88Module])
				[out addObject:w];
		}
	}
	return out;
}

// One measurement row: the caption the container composes, the container index,
// whether the plugin's view is on screen and in which window. The caption is
// rebuilt from the widget record with DockingCont.cpp:1682-1690's rule, which is
// what -updateCaption does for the drawing; asking the panel instead of the
// record would hide the one thing the harness is checking — that the record was
// refreshed from the plugin's live pszAddInfo.
- (void)_qa88Report:(NSString *)tag
{
	NSString *(^tok)(NSString *) = ^NSString *(NSString *s) {
		return [[s ?: @"" copy] stringByReplacingOccurrencesOfString:@" " withString:@"_"];
	};

	for (NppDockWidget *w in [self _qa88ProbePanels])
	{
		NppDockingContainerView *c = [self _qa88OwnerOf:w];
		NSString *k = w->_data.dlgID == kNppQa88DlgB ? @"b" : @"a";

		NSString *caption = w.panel.panelName;
		if ((w->_data.uMask & DWS_ADDINFO) != 0 && !w->_data.addInfo.empty())
			caption = [caption stringByAppendingFormat:@" - %@",
			           PluginHandleW2NS(w->_data.addInfo)];

		NSWindow *vw = w.contentView.window;
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-container", tag, k]
		         value:[NSString stringWithFormat:@"%ld",
		                 c != nil ? (long)[self containerIndex:c] : -1L]];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-tabs", tag, k]
		         value:[NSString stringWithFormat:@"%ld", c != nil ? (long)c.tabItemCount : 0L]];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-tab-visible", tag, k]
		         value:[NSString stringWithFormat:@"%d", c != nil && [c isTabVisible:w]]];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-caption", tag, k]
		         value:tok(caption)];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-icon", tag, k]
		         value:[NSString stringWithFormat:@"%d", w->_data.hasIconTab]];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-view-window", tag, k]
		         value:vw == nil ? @"none" : (vw == c.floatWindow ? @"float" : @"main")];
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-view-hidden", tag, k]
		         value:[NSString stringWithFormat:@"%d", w.contentView.hidden]];
		// The size the container's layout pass gave the plugin's own view. A
		// plugin never sizes itself here — onSize positions the client zone and
		// the client window inside it (DockingCont.cpp:1345-1357) — so this is the
		// host's promise that the panel was laid out, at every step of the drive.
		[self _qa88Row:[NSString stringWithFormat:@"%@-%@-view-sized", tag, k]
		         value:[NSString stringWithFormat:@"%d",
		                w.contentView.frame.size.width > 1 && w.contentView.frame.size.height > 1]];
	}
}

- (void)_qa88Drive
{
	NSArray<NppDockWidget *> *ws = [self _qa88ProbePanels];
	if (ws.count < 2)
	{
		[self _qa88Row:@"drive-panels"
		         value:[NSString stringWithFormat:@"%lu", (unsigned long)ws.count]];
		return;
	}
	NppDockWidget *a = ws[0];
	NppDockWidget *b = ws[1];

	[self _qa88Report:@"at"];

	// 1. the caption's double-click floats everything the container holds
	// (DockingCont.cpp:349 DMM_FLOATALL). The plugin's view goes with it: the
	// container owns the chrome and the client zone, so the plugin's own view
	// moves into the float window without the plugin being asked to do anything,
	// which is what the reference's SetParent'd child window does too.
	NppDockingContainerView *c = [self _qa88OwnerOf:a];
	NSRect r = c.captionRect;
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	[self _qa88Report:@"float"];

	// 2. the same click on the float docks it all back (:1174 DMM_DOCKALL), and
	// the panel comes home to a docked container with its tab still there.
	c = [self _qa88OwnerOf:a];
	r = c.captionRect;
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:2];
	[self _qa88Report:@"redock"];

	// 3. DMN_CLOSE, the branch that allows it. The close button closes the ACTIVE
	// widget (:337 doClose → DockingManager::dmmClose → SendNotify), so the seam
	// selects A first rather than assuming which tab the float left current.
	//
	// What "closed" means here is the reference's, and it is not removal:
	// DockingCont::doClose (:1369-1390) sends DMM_CLOSE — which the manager's
	// wndProc answers by SendNotify(DMN_CLOSE) at the active tab's client
	// (DockingManager.cpp:375-380) — and when that answers 0 it calls
	// hideDockedWidget: the tab goes, the widget's record stays in the container's
	// list. That is why the record count below does not fall: nothing in the
	// container ever destroys the client window, because the plugin owns it, and
	// destroying it is the plugin's own teardown. So the rows are the tab strip and
	// the view's visibility, which is what the container actually changed.
	c = [self _qa88OwnerOf:a];
	[c setActiveTab:a];
	r = c.captionCloseRect;
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:1];
	[self _qa88Row:@"close-records"
	         value:[NSString stringWithFormat:@"%lu", (unsigned long)[self _qa88ProbePanels].count]];
	[self _qa88Row:@"close-tabs"
	         value:[NSString stringWithFormat:@"%ld", (long)[self _qa88OwnerOf:b].tabItemCount]];
	[self _qa88Row:@"close-a-hidden"
	         value:[NSString stringWithFormat:@"%d", a.contentView.hidden]];
	[self _qa88Row:@"close-a-intab"
	         value:[NSString stringWithFormat:@"%d", [[self _qa88OwnerOf:a] isTabVisible:a]]];
	[self _qa88Row:@"close-b-kept"
	         value:[NSString stringWithFormat:@"%d", [[self _qa88OwnerOf:b] isTabVisible:b]]];

	// 4. DMN_CLOSE, the branch that vetoes it. B's view returns NO — the reference's
	// non-zero DWLP_MSGRESULT — and doClose's `if (NotifyParent(DMM_CLOSE) == 0)`
	// does not run, so the tab is still in the strip and B is still the panel on
	// screen.
	c = [self _qa88OwnerOf:b];
	[c setActiveTab:b];
	r = c.captionCloseRect;
	[self _qa84Click:c at:NSMakePoint(NSMidX(r), NSMidY(r)) clicks:1];
	[self _qa88Row:@"veto-records"
	         value:[NSString stringWithFormat:@"%lu", (unsigned long)[self _qa88ProbePanels].count]];
	[self _qa88Row:@"veto-tabs"
	         value:[NSString stringWithFormat:@"%ld", (long)[self _qa88OwnerOf:b].tabItemCount]];
	[self _qa88Row:@"veto-b-intab"
	         value:[NSString stringWithFormat:@"%d", [[self _qa88OwnerOf:b] isTabVisible:b]]];
	[self _qa88Row:@"veto-b-visible"
	         value:[NSString stringWithFormat:@"%d", !b.contentView.hidden]];
}

- (void)_qa88Act
{
	const BOOL drive = [NSProcessInfo.processInfo.environment[@"NPP_QA_PHASE88"]
	                    isEqualToString:@"drive"];
	// The same settled-queue delay the Phase-84 seam uses: the plugin registers at
	// NPPN_READY, which the boot fires before the queue settles, so the panels are
	// here by the time this runs — and the report file exists, because the plugin
	// creates it before it registers anything.
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		if (drive)
			[self _qa88Drive];
		else
			[self _qa88Report:@"at"];
	});
}

@end
