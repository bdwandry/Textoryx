// NppDocking.h — the data half of the Notepad++ docking framework: the
// Docking.h constants + DockedWidgetData / tDockMgr (Docking.h:25-79), the
// DMM_*/DMN_* message ids (dockingResource.h:37-58), the DockingManagerData
// persistence struct (Parameters.h:261-330) and the pure-geometry parts of
// DockingManager::reSizeTo (DockingManager.cpp:404-563) /
// Gripper::workHitTest (Gripper.cpp:833-906).
//
// The Windows classes are Win32-window based; the macOS port splits them the
// usual way: this header is the headless, unit-testable model (Tier-1 verbatim
// arithmetic), Sources/App/NppDockingManager.* + NppDockingContainerView.* +
// NppDockGripper.* are the AppKit chrome around it (Tier-4, see
// PLATFORM_MAPPING.md).
//
// Coordinate convention: everything here uses the WINDOWS convention (y down,
// RECT = {left, top, right, bottom}); the App views convert at the placement
// boundary. The rcRegion quirk is kept verbatim: DockingManager stores
// rcRegion[*].right/.bottom as WIDTH/HEIGHT, not coordinates
// (DockingManager.cpp:416-492 — the reason workHitTest adds left/top back).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "NppBaseTypes.h"

// ---------------------------------------------------------------------------
// Docking.h:25-29 — the four dock containers.
// ---------------------------------------------------------------------------
#define	NppDockContLeft		0
#define	NppDockContRight	1
#define	NppDockContTop		2
#define	NppDockContBottom	3
#define	NppDockContMax		4

// Docking.h:31-43 — mask params for dockable widgets (DWS_*). The plugin API
// keeps these exact values (NPPM config content, Phase 59+).
#define DWS_ICONTAB			0x00000001	// Icon for tabs are available
#define DWS_ICONBAR			0x00000002	// Icon for icon bar are available (currently not supported)
#define DWS_ADDINFO			0x00000004	// Additional information are in use
#define DWS_USEOWNDARKMODE	0x00000008	// Use plugin's own dark mode
#define DWS_PARAMSALL		(DWS_ICONTAB|DWS_ICONBAR|DWS_ADDINFO)

// Docking.h:38-43 — default docking values for the first call of a panel.
#define DWS_DF_CONT_LEFT	(NppDockContLeft	<< 28)	// default docking on left
#define DWS_DF_CONT_RIGHT	(NppDockContRight	<< 28)	// default docking on right
#define DWS_DF_CONT_TOP		(NppDockContTop		<< 28)	// default docking on top
#define DWS_DF_CONT_BOTTOM	(NppDockContBottom << 28)	// default docking on bottom
#define DWS_DF_FLOATING		0x80000000			// default state is floating

// Docking.h:78-79 — drag hit-test zone around an empty dock edge, and the
// width of the container/client splitters.
#define	NppDockHitTestThickness		20
#define NppDockSplitterWidth		4

// DockingCont.h:42-50 — caption/close-button/tab-icon metrics (Tier-3,
// PLATFORM_MAPPING.md; DPI scaling arrives with Phase 18).
inline constexpr int nppDockHighCaption       = 18;  // HIGH_CAPTION
inline constexpr int nppDockCaptionGap        = 2;   // CAPTION_GAP
inline constexpr int nppDockCloseBtnPosLeft   = 3;   // CLOSEBTN_POS_LEFT
inline constexpr int nppDockCloseBtnPosTop    = 3;   // CLOSEBTN_POS_TOP
inline constexpr int nppDockCloseBtnSize      = 12;  // g_dockingContCloseBtnSize
inline constexpr int nppDockTabIconSize       = 16;  // g_dockingContTabIconSize
inline constexpr int nppDockTabIconPadding    = 3;   // g_dockingContTabIconPadding

// DockingDlgInterface/DockingCont — the "no focus while clicking caption"
// marker stored in pszAddInfo (dockingResource.h:23).
#define DM_NOFOCUSWHILECLICKINGCAPTION L"NOFOCUSWHILECLICKINGCAPTION"

// dockingResource.h:37-50 — internal container → manager messages (the
// Win32 window-message ids become the NppDockingManager method set; the
// numbering is kept for the plugin-facing surface, Phase 59+).
enum NppDockMgrMsg {
	DmmMsg            = 0x5000,
	DmmClose          = DmmMsg + 1,
	DmmDock           = DmmMsg + 2,
	DmmFloat          = DmmMsg + 3,
	DmmDockAll        = DmmMsg + 4,
	DmmFloatAll       = DmmMsg + 5,
	DmmMove           = DmmMsg + 6,
	DmmUpdateDispInfo = DmmMsg + 7,
	DmmDropData       = DmmMsg + 10,
	DmmMoveSplitter   = DmmMsg + 11,
	DmmCancelMove     = DmmMsg + 12,
	DmmLButtonUp      = DmmMsg + 13,
};

// dockingResource.h:52-58 — manager → panel notifications (DMN_*). The panel
// protocol callbacks carry these codes 1:1.
enum NppDockNotify {
	DmnFirst     = 1050,
	DmnClose     = DmnFirst + 1,
	DmnDock      = DmnFirst + 2,
	DmnFloat     = DmnFirst + 3,
	DmnSwitchIn  = DmnFirst + 4,
	DmnSwitchOff = DmnFirst + 5,
	DmnFloatDropped = DmnFirst + 6,
};

// ---------------------------------------------------------------------------
// Rect/point PODs (Windows RECT/POINT semantics; y down).
// ---------------------------------------------------------------------------
struct NppDockRect
{
	long left = 0;
	long top = 0;
	long right = 0;
	long bottom = 0;
};

struct NppDockPoint
{
	long x = 0;
	long y = 0;
};

// ---------------------------------------------------------------------------
// Docking.h:46-69 — DockedWidgetData (old name tTbData). hClient becomes the
// panel object pointer (the macOS identity of a docked widget); the icon
// handle becomes a "has custom icon" flag + the panel-provided image lives
// App-side (NppDockablePanel -panelIcon).
// ---------------------------------------------------------------------------
struct NppDockedWidgetData
{
	void* client = nullptr;           // HWND hClient — the panel object
	std::wstring name;                // const wchar_t* pszName (tab/caption title)
	int dlgID = 0;                    // int dlgID — the IDM_ command that opens it

	UINT uMask = 0;                   // DWS_* mask
	bool hasIconTab = false;          // HICON hIconTab (image resolved App-side)
	std::wstring addInfo;             // const wchar_t* pszAddInfo (DWS_ADDINFO)

	NppDockRect rcFloat = {};         // floating position (rc.left/top = x/y,
	                                  // rc.right/bottom = width/height — verbatim)
	int iPrevCont = 0;                // previous container (float↔dock toggling)

	std::wstring moduleName;          // pszModuleName — "notepad++" for internal
	                                  // panels, the plugin DLL name otherwise
};

// ---------------------------------------------------------------------------
// Parameters.h:261-330 — the persisted docking-manager state
// (config.xml <GUIConfig docking> / <WidgetDlg> / <DockingTabs>, Phase 21).
// ---------------------------------------------------------------------------
inline constexpr int NppDockPanelWhDefault = 200;   // DMD_PANEL_WH_DEFAULT
inline constexpr int NppFwiPanelWhDefault  = 100;   // FWI_PANEL_WH_DEFAULT

// NppConstants.h:43 — the module name every built-in (non-plugin) dockable
// panel reports (Notepad_plus.cpp:7592, :7649, :7730, :7777, :7891, :7950,
// :7994, FindReplaceDlg.cpp:3942), and the marker Notepad_plus::init (:901)
// tests a persisted row's name against to decide whether the panel is opened
// by command id or by PluginsManager::runPluginCommand. Phase 85 gives the name
// a second job: it is written into config.xml's <PluginDlg pluginName=""> and
// is half of the panel's identity there, so the Windows program's chapter is
// only readable here when both spell it the same. The port's panels said
// "notepad++" until then (their own comments already named the constant).
//
// The Textoryx rebrand left this literal alone, and the reason is the sentence
// above rather than an oversight: it is a persisted key, not a name the user
// reads. It is compared on load (NppDockingManager.mm:1344) and it is what makes
// a <PluginDlg> chapter written by Windows Notepad++ resolve here. Renaming it
// would orphan every panel's saved size and position, and cost the
// interchange, for no visible gain — no surface of this port shows it. The rule
// and its exceptions: NppProductName.h.
inline constexpr wchar_t NppDockInternalFunctionStr[] = L"Notepad++::InternalFunction";

struct NppFloatingWindowInfo
{
	int _cont = 0;
	NppDockRect _pos = { 0, 0, NppFwiPanelWhDefault, NppFwiPanelWhDefault };

	NppFloatingWindowInfo(int cont, int x, int y, int w, int h) noexcept
		: _cont(cont), _pos{ x, y, w, h }
	{}
};

struct NppPluginDlgDockingInfo final
{
	std::wstring _name;
	int _internalID = -1;

	int _currContainer = -1;
	int _prevContainer = -1;
	bool _isVisible = false;

	NppPluginDlgDockingInfo(const wchar_t* pluginName, int id, int curr, int prev, bool isVis)
		: _name(pluginName), _internalID(id), _currContainer(curr), _prevContainer(prev), _isVisible(isVis)
	{}

	bool operator == (const NppPluginDlgDockingInfo& rhs) const
	{
		return _internalID == rhs._internalID && _name == rhs._name;
	}
};

struct NppContainerTabInfo
{
	int _cont = 0;
	int _activeTab = 0;

	NppContainerTabInfo(int cont, int activeTab) : _cont(cont), _activeTab(activeTab) {}
};

// Parameters.h:302-330 — DockingManagerData (verbatim).
struct NppDockingManagerData final
{
	int _leftWidth = NppDockPanelWhDefault;
	int _rightWidth = NppDockPanelWhDefault;
	int _topHeight = NppDockPanelWhDefault;
	int _bottomHeight = NppDockPanelWhDefault;

	// will be updated at runtime (Notepad_plus::init & DockingManager::runProc DMM_MOVE_SPLITTER)
	long _minDockedPanelVisibility = nppDockHighCaption;
	NppDockRect _minFloatingPanelSize = { 0, 0, (nppDockHighCaption) * 6, nppDockHighCaption };

	std::vector<NppFloatingWindowInfo> _floatingWindowInfo;
	std::vector<NppPluginDlgDockingInfo> _pluginDockInfo;
	std::vector<NppContainerTabInfo> _containerTabInfo;

	bool getFloatingRCFrom(int floatCont, NppDockRect& rc) const
	{
		for (size_t i = 0, fwiLen = _floatingWindowInfo.size(); i < fwiLen; ++i)
		{
			if (_floatingWindowInfo[i]._cont == floatCont)
			{
				rc.left   = _floatingWindowInfo[i]._pos.left;
				rc.top	= _floatingWindowInfo[i]._pos.top;
				rc.right  = _floatingWindowInfo[i]._pos.right;
				rc.bottom = _floatingWindowInfo[i]._pos.bottom;
				return true;
			}
		}
		return false;
	}
};

// ---------------------------------------------------------------------------
// DockingManager::reSizeTo (DockingManager.cpp:404-563) — the dock layout
// engine, ported verbatim. In: client rect (the main client area minus
// menu/rebar/status — getMainClientRect), per-container visibility and the
// rcRegion table (in/out: the engine refreshes the region left/top, keeps the
// right/bottom size). Out: container + splitter placements (client coords,
// y down) and the work rect = the document area (*_ppMainWindow)->reSizeTo.
// rcBottom/rcRight are the corrected copies the reference SetWindowPos'es.
// ---------------------------------------------------------------------------
struct NppDockLayoutResult
{
	NppDockRect container[NppDockContMax] = {};   // corrected placement rects
	NppDockRect splitter[NppDockContMax] = {};    // 4px-wide strips
	bool splitterVisible[NppDockContMax] = {};
	NppDockRect work = {};                        // _rcWork → client view
};

NppDockLayoutResult nppDockLayout(const NppDockRect& rc, const bool containerVisible[NppDockContMax],
                                  NppDockRect rcRegion[NppDockContMax]);

// ---------------------------------------------------------------------------
// Gripper::workHitTest (Gripper.cpp:833-906) — "pointing at the edge of a
// hidden dock container". containerRects = the current screen rects of all
// containers (the reference queries the visible ones' window rects first:
// a hit inside any visible container means "no docking area"). outRegionRect
// receives the full region rect of the hit container (screen coords, the
// float-preview rect). Returns the CONT_* index or -1.
// ---------------------------------------------------------------------------
int nppDockWorkHitTest(const NppDockPoint& pt,
                       const NppDockRect& client,          // _dockData.hWnd client (screen)
                       const NppDockRect rcRegion[NppDockContMax],
                       const bool containerVisible[NppDockContMax],
                       const std::vector<NppDockRect>& visibleContainerRects,
                       NppDockRect* outRegionRect);

// ---------------------------------------------------------------------------
// The two window-server facts the DockingManager chapter reads (Phase 85).
// The reference asks Win32: GetSystemMetrics(SM_CXSCREEN/SM_CYSCREEN) at
// Parameters.cpp:7365, and EnumDisplayMonitors through
// isWindowVisibleOnAnyMonitor (Common.cpp:2274-2317), which first rejects a
// rect outside the virtual screen and then requires an intersection with some
// monitor's *work* area. The port asks NSScreen — `frame` for the virtual
// screen, `visibleFrame` for the work area (the menu bar and the Dock are
// excluded there exactly as the Windows taskbar is) — and answers in the y-down
// space this header and config.xml use, anchored on the primary screen's top:
// the same anchor DockRectInScreenOfWindow and reSizeToWH:
// (NppDockingContainerView.mm:112 and :247) use, so a rect measured here is in
// the space the collector writes. Implemented in
// Sources/App/NppDockingManager.mm, the docking code's window-server half; the
// headless model above stays free of AppKit.
// ---------------------------------------------------------------------------
bool nppPrimaryScreenSize(long& cx, long& cy);
bool nppRectVisibleOnAnyScreen(const NppDockRect& rc);
