// NppTabBarView.mm — see NppTabBarView.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppTabBarView.h"

#import "NppChromeAccessibility.h"

#include <algorithm>
#include <cmath>
#include <vector>

#include "NppAppDefaults.h"   // nppAppDefaults()._tabStatus (TAB_ flags)
#include "NppCommon.h"        // wstring2string
#include "Parameters.h"       // getIndividualTabColor + NppHlsColour (Phase 38 — live tab colors)
#include "NppDarkMode.h"      // isEnabled/getCtrlBackgroundColor/useTabTheme (Phase 55)
#import "NppDarkModeSupport.h" // nppDarkModeNSColor

NSNotificationName const NppDocTabModelDidChangeNotification = @"NppDocTabModelDidChange";
NSNotificationName const NppTabBarColoursDidChangeNotification = @"NppTabBarColoursDidChange";

// ---------------------------------------------------------------------------
// Tier-3 metrics + colours (measured from the Windows reference at 100% DPI;
// docs/PLATFORM_MAPPING.md "Tab bar metrics"). drawItem reads:
//  - TCM_SETPADDING scale(16) with both buttons (TabBar.cpp:440-454) — the
//    tab control adds it on both sides of (icon + label); the button pair
//    (11 + 8 + 11 = 30 px) lives inside the right padding, overflowing it
//    by ~2 px. AppKit has no tab control, so the same visual spacing is
//    composed explicitly: 8 left / 16 icon / 4 gap / label / 6 gap /
//    buttons / 8 right.
//  - icon fromBorder = (tabH - 16 + 1) / 2, text 1 space unit after the
//    icon, DT_SINGLELINE|DT_NOPREFIX vertically centred.
// ---------------------------------------------------------------------------
namespace tabmetric {
	constexpr CGFloat kBarHeight   = 24.0;   // single-row TabCtrl height @96dpi
	constexpr CGFloat kBarHeightLarge = 27.0; // TAB_REDUCE off: g_TabHeightLarge 25 + edge (measured)
	constexpr CGFloat kRowMarge    = 3.0;    // TabBar::reSizeTo:224 (rowCount-2)*3 in TCS_BUTTONS mode
	constexpr CGFloat kTopBar      = 4.0;    // TAB_DRAWTOPBAR bar (scale(4))
	constexpr CGFloat kIcon        = 16.0;   // g_TabIconSize
	// TabButtonZone::getButtonRectFrom:1999 — "inBetween" is scale(4) in the
	// dark theme and scale(8) in the light one.
	inline CGFloat btnGap() { return NppDarkMode::isEnabled() ? 4.0 : 8.0; }
	constexpr CGFloat kPadLeft     = 8.0;    // TCM_SETPADDING(16) halved (Tier-3)
	constexpr CGFloat kPadRight    = 8.0;
	constexpr CGFloat kIconTextGap = 4.0;    // "1 space distance" in drawItem
	constexpr CGFloat kTextBtnGap  = 6.0;    // text -> button zone breathing
	constexpr CGFloat kMinTabWidth = 40.0;   // shrink floor before scrolling
	constexpr CGFloat kArrowWidth  = 16.0;   // overflow arrow pair column

	// g_TabCloseBtnSize / g_TabPinBtnSize (11) vs the dark theme's
	// g_TabCloseBtnSize_DM / g_TabPinBtnSize_DM (16) — NppConstants.h:373-376,
	// read by TabBar.cpp:530/:581. The hit-test and layout maths follow it.
	inline CGFloat btnSize()
	{
		return NppDarkMode::isEnabled() ? 16.0 : 11.0;
	}

	// TabBar.cpp:1258 (WM_ERASEBKGND) — the dark theme fills the whole client
	// rect with getDlgBackgroundBrush(), the light one lets the control paint
	// COLOR_BTNFACE itself.
	inline NSColor *stripColor()
	{
		return NppDarkMode::isEnabled()
			? nppDarkModeNSColor(NppDarkMode::getDlgBackgroundColor())
			: [NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1];
	}
	// drawItem:1476 colorActiveBg.
	inline NSColor *activeBg()
	{
		return NppDarkMode::isEnabled()
			? nppDarkModeNSColor(NppDarkMode::getCtrlBackgroundColor())
			: [NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1]; // :46 COLOR_BTNFACE
	}
	// drawItem:1477 colorInactiveBgBase — the first FillRect over the whole tab.
	inline NSColor *inactiveBgBase()
	{
		return NppDarkMode::isEnabled()
			? nppDarkModeNSColor(NppDarkMode::getBackgroundColor())
			: [NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1];
	}
	// drawItem:1280 — the multi-line dark strip frames every tab with
	// getEdgeBrush() (:1627); the light one uses COLOR_BTNSHADOW for its own
	// pen work.
	inline NSColor *edgeColor()
	{
		return NppDarkMode::isEnabled()
			? nppDarkModeNSColor(NppDarkMode::getEdgeColor())
			: [NSColor colorWithSRGBRed:160/255.0 green:160/255.0 blue:160/255.0 alpha:1];
	}
	// The five theme-driven colours (TabBar.cpp:44-50 statics). Phase 38:
	// these are LIVE — drawTabbarColoursFromStylerArray (Notepad_plus.cpp:
	// 6705, boot + every WM_UPDATESCINTILLAS) and the Style Configurator's
	// colour picks feed them through +[NppTabBarView setColour:forIndex:].
	// The initializers below are the reference's static initializers, which
	// the stylers.xml values immediately overwrite (so "Active tab unfocused
	// indicator" is FFCAB0 at runtime, not the TabBar.cpp #FAD296 default).
	COLORREF g_activeText      = RGB(0,   0,   0);     // TabBar.cpp:44 COLOR_BTNTEXT
	COLORREF g_inactiveBg      = RGB(192, 192, 192);   // :47 _inactiveBgColour
	COLORREF g_inactiveText    = RGB(128, 128, 128);   // :49 grey
	COLORREF g_topBarFocused   = RGB(250, 170, 60);    // :45 #FAAA3C
	COLORREF g_topBarUnfocused = RGB(250, 210, 150);   // :46 #FAD296

	inline NSColor *fromColorRef(COLORREF c)
	{
		return [NSColor colorWithSRGBRed:GetRValue(c) / 255.0
		                           green:GetGValue(c) / 255.0
		                            blue:GetBValue(c) / 255.0
		                           alpha:1];
	}

	// drawItem:1483-1489 — "the user does not want the theme's tab colours in
	// dark mode" (useTabTheme() false) replaces the three styler values with
	// palette ones. useTabTheme() true keeps the stylers, which is why the
	// dark theme's stored darkTabUseTheme default is false (Parameters.h's
	// DarkMode::Defaults) and the light theme never enters the branch.
	inline NSColor *inactiveBg()
	{
		return (NppDarkMode::isEnabled() && !NppDarkMode::useTabTheme())
			? nppDarkModeNSColor(NppDarkMode::getBackgroundColor())
			: fromColorRef(g_inactiveBg);
	}
	inline NSColor *activeText()     // colorActiveText = COLOR_BTNTEXT
	{
		return (NppDarkMode::isEnabled() && !NppDarkMode::useTabTheme())
			? nppDarkModeNSColor(NppDarkMode::getTextColor())
			: fromColorRef(g_activeText);
	}
	inline NSColor *inactiveText()
	{
		return (NppDarkMode::isEnabled() && !NppDarkMode::useTabTheme())
			? nppDarkModeNSColor(NppDarkMode::getDarkerTextColor())
			: fromColorRef(g_inactiveText);
	}
	inline NSColor *topBarFocused()  { return fromColorRef(g_topBarFocused); }
	inline NSColor *topBarUnfocused(){ return fromColorRef(g_topBarUnfocused); }
	// Tier-3: the reference's overflow scroller is the msctls_updown32 class,
	// which the dark-mode engine themes through its subclass (TabBar.cpp:1445
	// subclassTabUpDownControl). The port draws its own arrows, so the ink
	// follows the palette's text colour in dark mode.
	inline NSColor *arrowColor()
	{
		return NppDarkMode::isEnabled()
			? nppDarkModeNSColor(NppDarkMode::getTextColor())
			: [NSColor colorWithSRGBRed:96/255.0  green:96/255.0  blue:96/255.0  alpha:1];
	}
}

// ---------------------------------------------------------------------------
// Per-document tab colours (TabBar.cpp:1589/1608 + :1615-1619). Phase 38:
// these read the LIVE NppParameters tables — getIndividualTabColor
// (Parameters.cpp:9447) over the hues seeded by initTabCustomColors from the
// "Tab color N" styles. The earlier local HLS helper approximated the Win32
// shlwapi conversion (wrong scales) and is retired; Parameters.h ports
// ColorRGBToHLS/ColorHLSToRGB verbatim.
// ---------------------------------------------------------------------------
namespace {

// COLORREF (0x00BBGGRR) -> NSColor (sRGB, like every other chrome color in
// this file; the Win32 COLORREF is device sRGB).
NSColor *ColorRefToNs(COLORREF c)
{
	return [NSColor colorWithSRGBRed:GetRValue(c) / 255.0
	                           green:GetGValue(c) / 255.0
	                            blue:GetBValue(c) / 255.0
	                           alpha:1];
}

// NSColor -> COLORREF (sRGB-converted, rounded — the inverse for the colors
// the user picks in the Style Configurator).
COLORREF NsToColorRef(NSColor *color)
{
	NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	return RGB((unsigned char)std::lround([rgb redComponent] * 255.0),
	           (unsigned char)std::lround([rgb greenComponent] * 255.0),
	           (unsigned char)std::lround([rgb blueComponent] * 255.0));
}

// NppParameters::getIndividualTabColor(i, isDarkMode, saturated) — the
// saturated variant tunes the stored hue (L 140/S+30 light, L 146/S+100
// dark) inside the core. isDarkMode is the engine's runtime latch, exactly
// like the reference's call sites: TabBar.cpp:1354 hands drawItem()
// NppDarkMode::isEnabled(), and Notepad_plus.cpp:2939 + NppNotification.cpp
// :1172 pass the same call to the pair (Phase 55 replaced the config-field
// copy Phase 40 had to settle for).
NSColor *IndividualTabColor(int idx, BOOL saturated)
{
	const bool darkMode = NppDarkMode::isEnabled();
	return ColorRefToNs(NppParameters::getInstance().getIndividualTabColor(idx, darkMode, saturated != NO));
}

// drawItem hover lightening — TabBar.cpp:1617-1618 verbatim:
// HLSColour hls(brushColour); hls.toRGB4DarkModeWithTuning(15, 0).
NSColor *LightenColor(NSColor *color)
{
	NppHlsColour hls(NsToColorRef(color));
	return ColorRefToNs(hls.toRGB4DarkModeWithTuning(15, 0));
}

// ---------------------------------------------------------------------------
// Close/pin image-state tables (TabBarPlus::setCloseBtnImageList /
// setPinBtnImageList). The .rc icon assignments (Notepad_plus.rc:334-359)
// collapse the 5/7-entry lists to three art files per theme; nil = the
// empty.ico slots (draw nothing). Phase 55 added the dark half: the same
// five/seven-entry shapes over icons/dark/tabbar/* (:528-541 / :579-592),
// drawn at 16 pt instead of 11 (g_TabCloseBtnSize_DM / g_TabPinBtnSize_DM).
// The dark INACT entries reuse the normal art (rc:340 + :351), which the
// one-name-per-state mapping already models.
// ---------------------------------------------------------------------------
inline NSString *ArtName(NSString *light, NSString *dark)
{
	return NppDarkMode::isEnabled() ? dark : light;
}
// IDR_CLOSETAB / _INACT
inline NSString *kCloseNormal()   { return ArtName(@"tab-close", @"tab-close-dark"); }
// IDR_CLOSETAB_HOVERIN
inline NSString *kCloseHoverIn()  { return ArtName(@"tab-close-hoverin", @"tab-close-hoverin-dark"); }
// IDR_CLOSETAB_HOVERONTAB
inline NSString *kCloseHoverTab() { return ArtName(@"tab-close-hoverontab", @"tab-close-hoverontab-dark"); }
// IDR_CLOSETAB_PUSH
inline NSString *kClosePush()     { return ArtName(@"tab-close-push", @"tab-close-push-dark"); }
// IDR_PINTAB / _HOVERONTAB / _PINNEDHOVERIN
inline NSString *kPinUnpinned()   { return ArtName(@"tab-pin", @"tab-pin-dark"); }
// IDR_PINTAB_HOVERIN / _PINNED
inline NSString *kPinPinned()     { return ArtName(@"tab-pin-pinned", @"tab-pin-pinned-dark"); }

} // namespace

@interface NppTabBarView () <NppChromeAXProvider>
@end

@implementation NppTabBarView
{
	NppDocTabModel *_model;
	int _viewIndex;

	NSMutableArray<NppChromeAXItem *> *_axChildren;   // the vended tab elements

	std::vector<CGFloat> _widths;   // natural tab widths (icon + label + chrome)
	std::vector<CGFloat> _drawnW;   // drawn length along the strip's main axis
	CGFloat _scrollOffset;
	BOOL _shrunk;                   // tabs compressed to fit (ellipsis labels)

	// Phase 53 — the row/column model. Horizontal: one line = a row;
	// vertical: one line = a column. crossPos/crossSize are Win32-style
	// (from the strip's top/left edge); tabRectAtIndex flips them into the
	// unflipped bar coordinates (TabBar::reSizeTo:197-245 geometry).
	struct TbLine
	{
		std::vector<NSInteger> tabs;
		CGFloat crossPos;
		CGFloat crossSize;
	};
	std::vector<TbLine> _lines;

	// hover/drag state (TabBarPlus members 1:1)
	int _currentHoverTabItem;       // _currentHoverTabItem
	BOOL _isCloseHover;             // _isCloseHover
	BOOL _isPinHover;               // _isPinHover
	int _whichCloseClickDown;       // _whichCloseClickDown
	int _whichPinClickDown;         // _whichPinClickDown
	BOOL _mightBeDragging;          // _mightBeDragging
	int _dragCount;                 // WM_MOUSEMOVE drag threshold counter
	BOOL _isDragging;               // _isDragging
	int _nTabDragged;               // _nTabDragged
	int _previousTabSwapped;        // _previousTabSwapped (anti ping-pong)
	NSTrackingArea *_track;         // the WM_MOUSEMOVE/WM_MOUSELEAVE feed
}

- (instancetype)initWithModel:(NppDocTabModel *)model viewIndex:(int)viewIndex
{
	self = [super initWithFrame:NSMakeRect(0, 0, 480, tabmetric::kBarHeight)];
	if (self)
	{
		_model = model;
		_viewIndex = viewIndex;

		// ObjC ivars are zero-initialised at allocation; the Windows "no tab"
		// sentinels are -1, so those need an explicit value.
		_currentHoverTabItem = -1;
		_whichCloseClickDown = -1;
		_whichPinClickDown = -1;
		_nTabDragged = -1;

		// Phase 79 — an AXTabGroup whose children are the tabs, the shape Win32
		// builds for WC_TABCONTROL and a real NSTabView vends for itself.
		_axChildren = [NSMutableArray array];
		NppMakeChromeAXContainer(self, NSAccessibilityTabGroupRole, nil);

		// Windows tab control repaints synchronously inside every TCM_* call;
		// the model mutation hook (NppDocTabModelDidChangeNotification) is
		// the equivalent — reload whenever THIS model changed.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(_modelChanged:)
		                                           name:NppDocTabModelDidChangeNotification
		                                         object:nil];

		// triggerOwnerDrawTabbar (TabBar.cpp:483) — a theme colour changed.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(_coloursChanged:)
		                                           name:NppTabBarColoursDidChangeNotification
		                                         object:nil];

		[self updateTracking];
		[self rebuildWidths];

		// Phase 19 — files dropped on the strip open in this view (Windows:
		// WM_DROPFILES on the tab control → Notepad_plus::dropFiles).
		[self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
	}
	return self;
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)_modelChanged:(NSNotification *)note
{
	if (note.object && [note.object pointerValue] == _model)
		[self reloadFromModel];
}

- (void)_coloursChanged:(NSNotification *)note
{
	(void)note;
	[self setNeedsDisplay:YES];
}

+ (CGFloat)barHeight
{
	// The one-row strip cross size. The NPPM_INTERNAL_REDUCETABBAR handler
	// (NppBigSwitch.cpp:4299-4330) feeds TabCtrl_SetItemSize g_TabHeight
	// (22) when reduced and g_TabHeightLarge (25) otherwise; the port's
	// numbers add the 2 pt control edge, both verified against the running
	// reference (24 pt / 27 pt).
	return (nppAppDefaults()._tabStatus & TAB_REDUCE) ? tabmetric::kBarHeight
	                                                  : tabmetric::kBarHeightLarge;
}

// TabBar.cpp:461-485 TabBarPlus::setColour — verbatim switch, the DPI
// manager dropped (Tier-2) and triggerOwnerDrawTabbar replaced by the
// redraw notification.
+ (void)setColour:(COLORREF)colour forIndex:(NppTabColourIndex)index
{
	switch (index)
	{
		case NppTabColourActiveText:
			tabmetric::g_activeText = colour;
			break;
		case NppTabColourActiveFocusedTop:
			tabmetric::g_topBarFocused = colour;
			break;
		case NppTabColourActiveUnfocusedTop:
			tabmetric::g_topBarUnfocused = colour;
			break;
		case NppTabColourInactiveText:
			tabmetric::g_inactiveText = colour;
			break;
		case NppTabColourInactiveBg:
			tabmetric::g_inactiveBg = colour;
			break;
		default:
			return;
	}
	[NSNotificationCenter.defaultCenter postNotificationName:NppTabBarColoursDidChangeNotification
													  object:nil];
}

// Notepad_plus.cpp:6705-6724 drawTabbarColoursFromStylerArray — verbatim
// (getStyleFromName = the global styles' findByName; the != -1 test is the
// "style has a colour for this slot" gate).
+ (void)drawTabbarColoursFromStylerArray
{
	NppStyleArray & globalStyles = NppParameters::getInstance().getGlobalStylers();

	NppStyle *stActText = globalStyles.findByName(wstring2string(TABBAR_ACTIVETEXT));
	if (stActText && static_cast<long>(stActText->_fgColor) != -1)
		[self setColour:stActText->_fgColor forIndex:NppTabColourActiveText];

	NppStyle *stActfocusTop = globalStyles.findByName(wstring2string(TABBAR_ACTIVEFOCUSEDINDCATOR));
	if (stActfocusTop && static_cast<long>(stActfocusTop->_fgColor) != -1)
		[self setColour:stActfocusTop->_fgColor forIndex:NppTabColourActiveFocusedTop];

	NppStyle *stActunfocusTop = globalStyles.findByName(wstring2string(TABBAR_ACTIVEUNFOCUSEDINDCATOR));
	if (stActunfocusTop && static_cast<long>(stActunfocusTop->_fgColor) != -1)
		[self setColour:stActunfocusTop->_fgColor forIndex:NppTabColourActiveUnfocusedTop];

	NppStyle *stInact = globalStyles.findByName(wstring2string(TABBAR_INACTIVETEXT));
	if (stInact && static_cast<long>(stInact->_fgColor) != -1)
		[self setColour:stInact->_fgColor forIndex:NppTabColourInactiveText];
	if (stInact && static_cast<long>(stInact->_bgColor) != -1)
		[self setColour:stInact->_bgColor forIndex:NppTabColourInactiveBg];
}

+ (NSColor *)individualTabColorForIndex:(NSInteger)idx saturated:(BOOL)saturated
{
	return IndividualTabColor((int)idx, saturated);
}

- (NppDocTabModel *)model { return _model; }
- (int)viewIndex { return _viewIndex; }

// ---------------------------------------------------------------------------
// Layout — tab widths (the Win32 tab control sizes each tab from its text +
// TCM_SETPADDING; the buttons live inside the tab rect's right end).
// ---------------------------------------------------------------------------

- (NSFont *)tabFont { return [NSFont systemFontOfSize:11]; } // Segoe UI 9 ≈ system 11 (Tier-3)

- (BOOL)drawsCloseButton { return (nppAppDefaults()._tabStatus & TAB_CLOSEBUTTON) != 0; }
- (BOOL)drawsPinButton   { return (nppAppDefaults()._tabStatus & TAB_PINBUTTON) != 0; }

- (CGFloat)naturalWidthForLabel:(NSString *)label
{
	const CGFloat textW = ceil([label sizeWithAttributes:@{ NSFontAttributeName : [self tabFont] }].width);
	CGFloat w = tabmetric::kPadLeft + tabmetric::kIcon + tabmetric::kIconTextGap + textW
	          + tabmetric::kTextBtnGap;
	if ([self drawsPinButton])
		w += tabmetric::btnSize() + ([self drawsCloseButton] ? tabmetric::btnGap() : 0);
	if ([self drawsCloseButton])
		w += tabmetric::btnSize();
	return w + tabmetric::kPadRight;
}

- (NSString *)labelAtIndex:(NSInteger)i
{
	const Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)i));
	if (!buf)
		return @"";
	// DocTabView::bufferUpdated doubles '&' for the Win32 tab control and
	// drawItem decodes it again before DrawText (TabBar.cpp:1792-1800) — the
	// rendered text is the raw compact file name.
	const std::wstring &name = buf->getCompactFileName();
	return [NSString stringWithUTF8String:wstring2string(name).c_str()];
}

- (void)rebuildWidths
{
	const size_t n = _model->nbItem();
	_widths.clear();
	_drawnW.clear();
	for (size_t i = 0; i < n; ++i)
		_widths.push_back([self naturalWidthForLabel:[self labelAtIndex:(NSInteger)i]]);
	[self relayout];
}

- (CGFloat)totalNaturalWidth
{
	CGFloat t = 0;
	for (const CGFloat w : _widths)
		t += w;
	return t;
}

- (CGFloat)availableWidth { return self.bounds.size.width; }

- (CGFloat)minTotalWidth { return (CGFloat)_widths.size() * tabmetric::kMinTabWidth; }

// Phase 53 — the Look && feel geometry flags. TabBar::init:55-58 creates the
// native control with TCS_VERTICAL / TCS_MULTILINE and the Preferences
// checkboxes toggle them live through NPPM_INTERNAL_VERTICALTABBAR /
// NPPM_INTERNAL_MULTILINETABBAR (NppBigSwitch.cpp:4286-4298 →
// TabBarPlus::doVertical/doMultiLine, TabBar.cpp:620-638).
- (BOOL)isVerticalMode  { return (nppAppDefaults()._tabStatus & TAB_VERTICAL) != 0; }
- (BOOL)isMultiLineMode { return (nppAppDefaults()._tabStatus & TAB_MULTILINE) != 0; }

// The one-row/-column cross size — +[NppTabBarView barHeight] for this bar's
// live TAB_REDUCE state.
- (CGFloat)rowThickness { return [NppTabBarView barHeight]; }

// The strip's usable length along the main axis (X horizontal, Y vertical;
// the arrow pair — the msctls_updown32 — takes its end when shown).
- (CGFloat)availableMain
{
	return ([self isVerticalMode] ? self.bounds.size.height : self.bounds.size.width)
	       - ([self showsScrollArrows] ? tabmetric::kArrowWidth : 0);
}

// The bar's total cross size: the rows' heights (horizontal) or the columns'
// widths (vertical) — what NppViewManager deducts from the editor pane
// (TabBar::reSizeTo:229-245 tabsHight).
- (CGFloat)totalCrossSize
{
	CGFloat t = 0;
	for (const TbLine &ln : _lines)
		t = std::max<CGFloat>(t, ln.crossPos + ln.crossSize);
	return t > 0 ? t : [self rowThickness];
}

- (BOOL)showsScrollArrows
{
	// Multi-line never scrolls — TabBar::reSizeTo grows the bar across the
	// rows instead (rowCount * rowThickness + marge). Single line: the
	// Windows control shrinks tabs to their minimum, then shows the
	// msctls_updown32 pair (Tier-3: min width reached and still overflowing).
	if ([self isMultiLineMode])
		return NO;
	return [self minTotalWidth] > ([self isVerticalMode] ? self.bounds.size.height
	                                                     : self.bounds.size.width);
}

- (void)relayout
{
	const BOOL multiline = [self isMultiLineMode];
	const CGFloat thickness = [self rowThickness];
	const CGFloat avail = [self availableMain];

	_lines.clear();
	_drawnW = _widths;
	_shrunk = NO;

	if (!multiline)
	{
		// Single line (the pre-Phase-53 behaviour): one line, shrink to fit,
		// scroll behind the arrows when the floor is reached.
		TbLine line;
		for (size_t i = 0; i < _widths.size(); ++i)
			line.tabs.push_back(static_cast<NSInteger>(i));
		line.crossPos = 0;
		line.crossSize = thickness;
		_lines.push_back(std::move(line));

		const CGFloat total = [self totalNaturalWidth];
		if (total > avail && !_widths.empty())
		{
			const CGFloat per = avail / (CGFloat)_widths.size();
			if (per >= tabmetric::kMinTabWidth)
			{
				for (CGFloat &w : _drawnW)
					w = per;
				_shrunk = YES;
			}
		}
		[self clampScroll];
		return;
	}

	// Multi-line: greedy wrap at the natural lengths, then every line's tabs
	// are spread evenly across the full main-axis length — the running
	// reference fills each row exactly (measured: two rows of stretched
	// tabs). TabBar::reSizeTo:219-233: rows from the third on sit 3 px
	// taller (TCS_BUTTONS marge), the bar grows, nothing scrolls.
	TbLine line;
	CGFloat lineLen = 0;
	for (size_t i = 0; i < _widths.size(); ++i)
	{
		if (!line.tabs.empty() && lineLen + _widths[i] > avail)
		{
			_lines.push_back(std::move(line));
			line = TbLine();
			lineLen = 0;
		}
		line.tabs.push_back(static_cast<NSInteger>(i));
		lineLen += _widths[i];
	}
	if (!line.tabs.empty())
		_lines.push_back(std::move(line));

	CGFloat crossPos = 0;
	for (size_t r = 0; r < _lines.size(); ++r)
	{
		TbLine &ln = _lines[r];
		ln.crossPos = crossPos;
		ln.crossSize = thickness + (r >= 2 ? tabmetric::kRowMarge : 0);
		crossPos += ln.crossSize;
		if (!ln.tabs.empty())
		{
			const CGFloat per = avail / (CGFloat)ln.tabs.size();
			for (NSInteger idx : ln.tabs)
				_drawnW[(size_t)idx] = per;
		}
	}
	_scrollOffset = 0;
}

- (void)clampScroll
{
	const CGFloat maxScroll = std::max<CGFloat>(0, [self totalDrawnWidth] - [self availableMain]);
	_scrollOffset = std::min<CGFloat>(std::max<CGFloat>(0, _scrollOffset), maxScroll);
}

- (CGFloat)totalDrawnWidth
{
	CGFloat t = 0;
	for (const CGFloat w : _drawnW)
		t += w;
	return t;
}

// TCM_GETITEMRECT — the tab rect in bar coordinates (scrolled). Phase 53:
// the main axis is X horizontal / Y vertical (the bar view is unflipped, so
// the Win32 top/left edge of the strip is the high-y / low-x end), and the
// cross axis stacks rows downwards / columns rightwards.
- (NSRect)tabRectAtIndex:(NSInteger)index
{
	if (index < 0 || index >= (NSInteger)_drawnW.size())
		return NSZeroRect;

	const BOOL vertical = [self isVerticalMode];
	// The main axis runs from the control's top/left edge: horizontal rows
	// start at x=0 and their Y is the CROSS size (bar height) measured down
	// from the top; vertical columns start at the bar's TOP (Cocoa y =
	// bounds height, the view is unflipped) and their X is the live cross
	// position (ln.crossPos) — not the bar width (a single column IS the
	// whole strip, but the tabs run down its LENGTH).
	const CGFloat crossTotal = vertical ? self.bounds.size.width : self.bounds.size.height;
	const CGFloat mainTotal = self.bounds.size.height;

	for (const TbLine &ln : _lines)
	{
		CGFloat main = -_scrollOffset;
		for (NSInteger idx : ln.tabs)
		{
			const CGFloat len = _drawnW[(size_t)idx];
			if (idx == index)
			{
				if (vertical)
					return NSMakeRect(ln.crossPos, mainTotal - main - len,
					                  ln.crossSize, len);
				return NSMakeRect(main, crossTotal - ln.crossPos - ln.crossSize,
				                  len, ln.crossSize);
			}
			main += len;
		}
	}
	return NSZeroRect;
}

// TabButtonZone::getButtonRectFrom (TabBar.cpp:1995-2027) — horizontal:
// order 0 (close) hugs the tab's right edge (fromBorder = (h - btn + 1) / 2),
// order 1 (pin) sits one button + the 8 pt gap further left, vertically
// centred. Vertical (:2002-2013): the same fromBorder centres across the
// strip's thickness, close hugs the tab's TOP (the bar's high-y edge) and
// pin follows one button + gap down the tab.
- (NSRect)buttonRectInTab:(NSInteger)index close:(BOOL)close
{
	const NSRect tr = [self tabRectAtIndex:index];
	if ([self isVerticalMode])
	{
		const CGFloat fromBorder = (tr.size.width - tabmetric::btnSize() + 1) / 2;
		const CGFloat y = close
			? NSMaxY(tr) - fromBorder - tabmetric::btnSize()
			: NSMaxY(tr) - fromBorder - tabmetric::btnSize() * 2 - tabmetric::btnGap();
		return NSMakeRect(tr.origin.x + fromBorder, y, tabmetric::btnSize(), tabmetric::btnSize());
	}
	const CGFloat fromBorder = (tr.size.height - tabmetric::btnSize() + 1) / 2;
	CGFloat x;
	if (close)
		x = NSMaxX(tr) - fromBorder - tabmetric::btnSize();
	else
		x = NSMaxX(tr) - fromBorder - tabmetric::btnSize() * 2 - tabmetric::btnGap();
	return NSMakeRect(x, tr.origin.y + fromBorder, tabmetric::btnSize(), tabmetric::btnSize());
}

// TCM_HITTEST equivalent.
- (NSInteger)tabIndexAtPoint:(NSPoint)p
{
	for (NSInteger i = 0; i < (NSInteger)_drawnW.size(); ++i)
	{
		const NSRect r = [self tabRectAtIndex:i];
		if (p.x >= r.origin.x && p.x < NSMaxX(r) && p.y >= r.origin.y && p.y < NSMaxY(r))
			return i;
	}
	return -1;
}

- (BOOL)closeButtonHitForTab:(NSInteger)index
{
	return [self drawsCloseButton] ? YES : NO;
}

- (BOOL)pinButtonHitForTab:(NSInteger)index
{
	if (![self drawsPinButton] || index < 0 || index >= (NSInteger)_drawnW.size())
		return NO;
	// TAB_SHOWONLYPINNEDBUTTON: the pin zone is empty (unpinnedEmptyIdx) for
	// unpinned tabs — no hit (drawItem's isPinSimplest branch).
	if ((nppAppDefaults()._tabStatus & TAB_SHOWONLYPINNEDBUTTON) != 0)
	{
		const Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)index));
		return buf && buf->isPinned() ? YES : NO;
	}
	return YES;
}

- (CGFloat)scrollOffset { return _scrollOffset; }

// ---------------------------------------------------------------------------
// Status icon (DocTabView::bufferUpdated icon-index rules, :190-206 —
// monitoring > file R/O > user R/O > dirty > saved). The list the tab control
// is wearing comes from DocTabView.cpp:40-42: docTabIconIDs (light),
// docTabIconIDs_alt (TAB_ALTICONS, which keeps the standard monitoring icon)
// and docTabIconIDs_darkMode. Phase 55 adds the third: the dark list has NO
// saved entry (IDI_SAVED_DM_ICON is empty.ico, Notepad_plus.rc:279) and there
// is no dark alt list, which is why getTabIconSet(true) answers 2 (a clean
// dark tab draws no icon at all).
// ---------------------------------------------------------------------------
- (NSString *)statusIconForBuffer:(const Buffer *)buf
{
	const BOOL dark = NppDarkMode::isEnabled() ? YES : NO;
	// getTabIconSet(isDark) — 1 = the alt list, only ever stored for light.
	const BOOL alt = !dark && (nppAppDefaults()._tabStatus & TAB_ALTICONS) != 0;

	if (buf->isMonitoringOn())   return dark ? @"tab-status-monitoring-dark"
	                                         : @"tab-status-monitoring";
	if (buf->getFileReadOnly())  return dark ? @"tab-status-readonly-sys-dark"
	                                : (alt ? @"tab-status-readonly-sys-alt"
	                                       : @"tab-status-readonly-sys");
	if (buf->getUserReadOnly())  return dark ? @"tab-status-readonly-dark"
	                                : (alt ? @"tab-status-readonly-alt"
	                                       : @"tab-status-readonly");
	if (buf->isDirty())          return dark ? @"tab-status-unsaved-dark"
	                                : (alt ? @"tab-status-unsaved-alt"
	                                       : @"tab-status-unsaved");
	return dark ? nil : (alt ? @"tab-status-saved-alt" : @"tab-status-saved");
}

// ---------------------------------------------------------------------------
// Drawing — TabBarPlus::drawItem (TabBar.cpp:1459-1860). Phase 55 wired the
// dark branch: the palette-driven background/text pair (:1476-1489), the
// getEdgeBrush() frame on multi-line strips (:1627) and the 16 pt close/pin
// image lists (:528-592).
// ---------------------------------------------------------------------------
- (void)drawRect:(NSRect)dirty
{
	const NSRect b = self.bounds;
	[tabmetric::stripColor() setFill];
	NSRectFill(b);

	const bool drawTopBar      = (nppAppDefaults()._tabStatus & TAB_DRAWTOPBAR) != 0;
	const bool drawInactiveTab = (nppAppDefaults()._tabStatus & TAB_DRAWINACTIVETAB) != 0;
	const bool showInactButtons = (nppAppDefaults()._tabStatus & TAB_INACTIVETABSHOWBUTTON) != 0;
	const BOOL vertical = [self isVerticalMode];
	const BOOL isDarkMultiLine = NppDarkMode::isEnabled() && [self isMultiLineMode];
	const int sel = _model->getCurrentTabIndex();

	for (NSInteger i = 0; i < (NSInteger)_drawnW.size(); ++i)
	{
		const NSRect tr = [self tabRectAtIndex:i];
		if (NSIntersectionRect(tr, b).size.width <= 0 || NSIntersectionRect(tr, b).size.height <= 0)
			continue; // scrolled out of view
		const BOOL isSelected = i == sel;
		Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)i));
		const int colourId = buf ? buf->getDocColorId() : -1;

		// ---- tab background (drawItem isSelected / inactive branches) ----
		NSColor *bg = nil;
		NSColor *const activeBg = tabmetric::activeBg();
		if (isSelected)
		{
			bg = activeBg;
		}
		else
		{
			if (colourId != -1)
				bg = IndividualTabColor(colourId, NO);
			else if (drawInactiveTab)
				bg = tabmetric::inactiveBg();
			else
				bg = activeBg;
			// hover on a "darker" inactive tab -> slightly lighter
			// (hls.toRGB4DarkModeWithTuning(15, 0), :1617-1621). The reference
			// compares COLORREFs; NSColor objects need an isEqual: compare.
			if (_currentHoverTabItem == i && ![bg isEqual:activeBg] && !_isDragging)
				bg = LightenColor(bg);
		}
		[bg setFill];
		NSRectFill(tr);

		// ---- the dark multi-line strip frames every tab (drawItem:1625-1628
		// "if (isDarkMode && hasMultipleLines) FrameRect(rcItem,
		// getEdgeBrush())") — the light multi-line strip draws no frame. ----
		if (isDarkMultiLine)
		{
			[tabmetric::edgeColor() setStroke];
			NSFrameRect(NSInsetRect(tr, 0.5, 0.5));
		}

		// ---- active top bar (4pt): individual colour when set, else the
		// focused/unfocused orange pair (NPPM_INTERNAL_ISFOCUSEDTAB,
		// NppBigSwitch.cpp:3561 — saturated = isFocused). Vertical: the same
		// 4 pt bar runs down the strip's LEFT edge (drawItem:1573-1580 —
		// barRect.left = rect.left, width scale(4); measured against the
		// running reference). ----
		if (isSelected && drawTopBar)
		{
			NSColor *bar = self.focusedBar ? tabmetric::topBarFocused()
			                               : tabmetric::topBarUnfocused();
			if (colourId != -1)
				bar = IndividualTabColor(colourId, self.focusedBar);
			[bar setFill];
			if (vertical)
				NSRectFill(NSMakeRect(tr.origin.x, tr.origin.y, tabmetric::kTopBar,
				                      tr.size.height));
			else
				NSRectFill(NSMakeRect(tr.origin.x, NSMaxY(tr) - tabmetric::kTopBar,
				                      tr.size.width, tabmetric::kTopBar));
		}

		// ---- status icon + label (drawItem "draw image"/"draw text") ----
		NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
		ps.lineBreakMode = NSLineBreakByTruncatingTail;
		const CGFloat textH = 14;
		NSDictionary *textAttrs =
			@{ NSFontAttributeName : [self tabFont],
			   NSForegroundColorAttributeName :
			       isSelected ? tabmetric::activeText() : tabmetric::inactiveText(),
			   NSParagraphStyleAttributeName : ps };

		if (vertical)
		{
			// Vertical content (drawItem's isVertical branches): the button
			// pair hugs the tab's TOP, the status icon sits bottom-centre
			// (:1750-1770 fromBorder = (w - icon + 1) / 2 from the bottom)
			// and the rotated label reads bottom-to-top between them
			// (_hVerticalFont lfEscapement 900, TabBar.cpp:409-410; DT_LEFT
			// | DT_BOTTOM one space unit past the icon, :1813-1834).
			CGFloat textLow = tr.origin.y + tabmetric::kPadLeft;
			if (buf)
			{
				NSImage *icon = [NSImage imageNamed:[self statusIconForBuffer:buf]];
				if (icon)
				{
					const CGFloat fromBorder = (tr.size.width - tabmetric::kIcon + 1) / 2;
					[icon drawInRect:NSMakeRect(tr.origin.x + fromBorder,
					                            tr.origin.y + fromBorder,
					                            tabmetric::kIcon, tabmetric::kIcon)
					          fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
					         fraction:1.0];
					textLow += tabmetric::kIcon + tabmetric::kIconTextGap;
				}
			}

			CGFloat textHigh = NSMaxY(tr) - tabmetric::kPadLeft;
			if ([self drawsCloseButton])
				textHigh = NSMinY([self buttonRectInTab:i close:YES]) - tabmetric::kTextBtnGap;
			else if ([self pinButtonHitForTab:i])
				textHigh = NSMinY([self buttonRectInTab:i close:NO]) - tabmetric::kTextBtnGap;

			// The rotated DrawText: +90° makes the text run up the strip with
			// the glyph tops facing left — the escapement-900 orientation.
			NSGraphicsContext *gc = NSGraphicsContext.currentContext;
			[gc saveGraphicsState];
			NSAffineTransform *rot = [NSAffineTransform transform];
			[rot translateXBy:NSMidX(tr) yBy:textLow];
			[rot rotateByDegrees:90];
			[rot concat];
			[[self labelAtIndex:i] drawInRect:NSMakeRect(0, -textH / 2,
			                             std::max<CGFloat>(0, textHigh - textLow), textH)
			                     withAttributes:textAttrs];
			[gc restoreGraphicsState];
		}
		else
		{
			// ---- button zone right edge (text must not run under it) ----
			CGFloat textRight = NSMaxX(tr) - tabmetric::kPadRight;
			if ([self drawsCloseButton])
				textRight = NSMinX([self buttonRectInTab:i close:YES]) - tabmetric::kTextBtnGap;
			else if ([self pinButtonHitForTab:i])
				textRight = NSMinX([self buttonRectInTab:i close:NO]) - tabmetric::kTextBtnGap;

			// ---- status icon (drawItem "draw image": fromBorder centring) ----
			CGFloat textLeft = tr.origin.x + tabmetric::kPadLeft;
			if (buf)
			{
				NSImage *icon = [NSImage imageNamed:[self statusIconForBuffer:buf]];
				if (icon)
				{
					const CGFloat fromBorder = (tr.size.height - tabmetric::kIcon + 1) / 2;
					[icon drawInRect:NSMakeRect(tr.origin.x + tabmetric::kPadLeft,
					                            tr.origin.y + fromBorder,
					                            tabmetric::kIcon, tabmetric::kIcon)
					          fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
					         fraction:1.0];
					textLeft += tabmetric::kIcon + tabmetric::kIconTextGap;
				}
			}

			// ---- text (DT_SINGLELINE|DT_LEFT|DT_NOPREFIX, vertically centred;
			// ellipsis once the tabs were shrunk to fit) ----
			[[self labelAtIndex:i] drawInRect:NSMakeRect(textLeft,
			                             tr.origin.y + (tr.size.height - textH) / 2,
			                             std::max<CGFloat>(0, textRight - textLeft), textH)
			                     withAttributes:textAttrs];
		}

		if (!buf)
			continue;

		// ---- close button image state (drawItem idxCloseImg, :1635-1655) ----
		if ([self drawsCloseButton])
		{
			const BOOL hoverThis = _isCloseHover && _currentHoverTabItem == i;
			NSString *img = kCloseNormal();               // selected: IDR_CLOSETAB
			if (hoverThis)
			{
				if (_whichCloseClickDown == -1)
					img = kCloseHoverIn();                 // hover in
				else if (_whichCloseClickDown == _currentHoverTabItem)
					img = kClosePush();                    // pushed
			}
			else if (!isSelected)
			{
				img = (_currentHoverTabItem == i) ? kCloseHoverTab()
				    : (showInactButtons ? kCloseNormal() : nil); // INACT / INACT_EMPTY
			}
			if (img)
			{
				[[NSImage imageNamed:img] drawInRect:[self buttonRectInTab:i close:YES]
				                            fromRect:NSZeroRect
				                           operation:NSCompositingOperationSourceOver fraction:1.0];
			}
		}

		// ---- pin button image state (drawItem idxPinImg, :1660-1739; the
		// light .rc art collapses to {unpinned, pinned, empty}, the hover
		// states swap the art: hover-in previews the OTHER state) ----
		if ([self pinButtonHitForTab:i])
		{
			const bool isPinned = buf->isPinned();
			const bool hoverThis = _isPinHover && _currentHoverTabItem == i;
			const bool hoverOnTab = _currentHoverTabItem == i;
			NSString *img = kPinUnpinned();                // unpinned as default
			if (isPinned)
			{
				img = hoverThis ? kPinUnpinned()           // PINNEDHOVERIN = unpinned art
				                : kPinPinned();            // PINNED
			}
			else if (isSelected)
			{
				img = hoverThis ? kPinPinned()             // HOVERIN = pinned art
				                : kPinUnpinned();          // PINTAB
			}
			else // inactive
			{
				if (hoverThis)
					img = kPinPinned();                    // hover previews pinning
				else
					img = hoverOnTab ? kPinUnpinned()      // HOVERONTAB
					                 : (showInactButtons ? kPinUnpinned() : nil); // INACT / INACT_EMPTY
			}
			if (img)
			{
				[[NSImage imageNamed:img] drawInRect:[self buttonRectInTab:i close:NO]
				                            fromRect:NSZeroRect
				                           operation:NSCompositingOperationSourceOver fraction:1.0];
			}
		}
	}

	// overflow arrow pair (msctls_updown32 analogue) — at the right end of a
	// horizontal strip, at the bottom end of a vertical column (the native
	// vertical control parks its updown there).
	if ([self showsScrollArrows])
	{
		[tabmetric::arrowColor() setFill];
		if (vertical)
		{
			const CGFloat w = NSWidth(b);
			const CGFloat ah = tabmetric::kArrowWidth;
			[tabmetric::stripColor() setFill];
			NSRectFill(NSMakeRect(0, 0, w, ah));
			[tabmetric::arrowColor() setFill];
			const CGFloat cy = ah / 2;
			// left glyph: to the first tabs (up the column); right glyph: to the
			// last tabs (down the column).
			const CGFloat cxUp = NSMidX(b) - 8;
			const CGFloat cxDown = NSMidX(b) + 8;
			NSBezierPath *up = [NSBezierPath bezierPath];
			[up moveToPoint:NSMakePoint(cxUp - 3, cy - 3)];
			[up lineToPoint:NSMakePoint(cxUp + 3, cy - 3)];
			[up lineToPoint:NSMakePoint(cxUp, cy + 3)];
			[up closePath];
			[up fill];
			NSBezierPath *down = [NSBezierPath bezierPath];
			[down moveToPoint:NSMakePoint(cxDown - 3, cy + 3)];
			[down lineToPoint:NSMakePoint(cxDown + 3, cy + 3)];
			[down lineToPoint:NSMakePoint(cxDown, cy - 3)];
			[down closePath];
			[down fill];
		}
		else
		{
			const CGFloat x = NSMaxX(b) - tabmetric::kArrowWidth;
			const CGFloat bh = [self totalCrossSize];
			[tabmetric::stripColor() setFill];
			NSRectFill(NSMakeRect(x, 0, tabmetric::kArrowWidth, bh));
			[tabmetric::arrowColor() setFill];
			for (int up = 0; up < 2; ++up)
			{
				const CGFloat cy = up ? bh * 3 / 4 : bh / 4;
				NSBezierPath *p = [NSBezierPath bezierPath];
				if (up) // upper half: scroll to the first tabs
				{
					[p moveToPoint:NSMakePoint(x + 10, cy - 3)];
					[p lineToPoint:NSMakePoint(x + 5, cy)];
					[p lineToPoint:NSMakePoint(x + 10, cy + 3)];
				}
				else // lower half: scroll to the last tabs
				{
					[p moveToPoint:NSMakePoint(x + 6, cy - 3)];
					[p lineToPoint:NSMakePoint(x + 11, cy)];
					[p lineToPoint:NSMakePoint(x + 6, cy + 3)];
				}
				[p closePath];
				[p fill];
			}
		}
	}
}

- (void)setFrameSize:(NSSize)newSize
{
	[super setFrameSize:newSize];
	[self relayout];
	[self setNeedsDisplay:YES];
}

// ---------------------------------------------------------------------------
// Reload / buffer updates
// ---------------------------------------------------------------------------
- (void)reloadFromModel
{
	[self rebuildWidths];
	if (_currentHoverTabItem >= (NSInteger)_drawnW.size())
		_currentHoverTabItem = -1;
	[self setNeedsDisplay:YES];
}

// DocTabView::bufferUpdated (:180) — TCM_SETITEM image on Dirty/Readonly,
// text on Filename; the owner-drawn bar repaints from live buffer state, so
// Dirty/Readonly is a plain redraw and Filename also re-measures the tab.
- (void)bufferUpdated:(const Buffer *)buffer mask:(int)mask
{
	if (!buffer || _model->getIndexByBuffer(buffer->getID()) == -1)
		return;
	if (mask & BufferChangeFilename)
		[self rebuildWidths];
	if (mask & (BufferChangeDirty | BufferChangeReadonly))
		[self setNeedsDisplay:YES];
}

- (void)setFocusedBar:(BOOL)focusedBar
{
	if (_focusedBar != focusedBar)
	{
		_focusedBar = focusedBar;
		[self setNeedsDisplay:YES]; // top bar colour (NPPM_INTERNAL_ISFOCUSEDTAB)
	}
}

// ---------------------------------------------------------------------------
// Hover tracking (WM_MOUSEMOVE hover zones + TTN_GETDISPINFO tooltip)
// ---------------------------------------------------------------------------
- (void)updateTracking
{
	if (_track)
		[self removeTrackingArea:_track];
	// NSTrackingInVisibleRect keeps the area in sync with resizes/scrolling.
	_track = [[NSTrackingArea alloc] initWithRect:self.bounds
	                                      options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited
	                                             | NSTrackingActiveInActiveApp | NSTrackingInVisibleRect)
	                                        owner:self userInfo:nil];
	[self addTrackingArea:_track];
}

- (void)mouseEntered:(NSEvent *)event { [self mouseMoved:event]; }

- (void)mouseExited:(NSEvent *)event
{
	// WM_MOUSELEAVE (TabBar.cpp:756-768)
	_currentHoverTabItem = -1;
	_whichCloseClickDown = -1;
	_whichPinClickDown = -1;
	_isCloseHover = NO;
	_isPinHover = NO;
	self.toolTip = nil;
	if ([self.delegate respondsToSelector:@selector(tabBarDidLeaveTabs:)])
		[self.delegate tabBarDidLeaveTabs:self];
	[self setNeedsDisplay:YES];
}

- (void)mouseMoved:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int iTabNow = (int)[self tabIndexAtPoint:p];

	if (iTabNow != _currentHoverTabItem)
	{
		if (iTabNow == -1 && _currentHoverTabItem != -1)
		{
			// left the tab zone (still inside the strip) — TCN_MOUSELEAVING
			_currentHoverTabItem = -1;
			self.toolTip = nil;
			if ([self.delegate respondsToSelector:@selector(tabBarDidLeaveTabs:)])
				[self.delegate tabBarDidLeaveTabs:self];
		}
		else if (iTabNow != -1)
		{
			_currentHoverTabItem = iTabNow;
			// tooltip (DocTabView TTN_GETDISPINFO, NppNotification.cpp:1263):
			// full path; untitled documents append the tab-created time line.
			const Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)iTabNow));
			if (buf)
			{
				std::wstring tip = buf->getFullPathName();
				if (buf->isUntitled())
				{
					const std::wstring created = buf->tabCreatedTimeString();
					if (!created.empty())
						tip += L"\r" + created;
				}
				self.toolTip = [NSString stringWithUTF8String:wstring2string(tip).c_str()];
			}
			// TCN_MOUSEHOVERING / TCN_MOUSEHOVERSWITCHING — the two
			// document-peek preferences (docPeekOnTab / docPeekOnMap): the
			// popup on the hovered tab and/or the hovered buffer in the
			// Document Map (Phase 50, NppCommandDispatcher -docMapPeekTab:).
			if ([self.delegate respondsToSelector:@selector(tabBar:didHoverTab:)])
				[self.delegate tabBar:self didHoverTab:iTabNow];
		}
		[self setNeedsDisplay:YES];
	}

	if (_currentHoverTabItem != -1)
	{
		const BOOL closeNow = [self drawsCloseButton]
			&& NSPointInRect(p, [self buttonRectInTab:_currentHoverTabItem close:YES]);
		const BOOL pinNow = [self pinButtonHitForTab:_currentHoverTabItem]
			&& NSPointInRect(p, [self buttonRectInTab:_currentHoverTabItem close:NO]);
		if (closeNow != _isCloseHover || pinNow != _isPinHover)
		{
			_isCloseHover = closeNow;
			_isPinHover = pinNow;
			[self setNeedsDisplay:YES];
		}
	}
	else if (_isCloseHover || _isPinHover)
	{
		_isCloseHover = NO;
		_isPinHover = NO;
		[self setNeedsDisplay:YES];
	}
}

// ---------------------------------------------------------------------------
// Selection helper — TabBarPlus::setActiveTab (:1885-1897): TCM_SETCURSEL +
// TCN_SELCHANGE (Windows fires TCN_SELCHANGE on every setActiveTab call;
// the runProc click path only calls it when the index actually changed).
// ---------------------------------------------------------------------------
- (void)selectTab:(NSInteger)tabIndex notify:(BOOL)notify
{
	if (tabIndex < 0 || tabIndex >= (NSInteger)_drawnW.size())
		return;
	const BOOL changed = _model->getCurrentTabIndex() != (int)tabIndex;
	if (changed)
		_model->setCurrentTabIndex((int)tabIndex);
	if (notify && [self.delegate respondsToSelector:@selector(tabBar:clickedTab:selectionChanged:)])
		[self.delegate tabBar:self clickedTab:(int)tabIndex selectionChanged:changed];
}

// ---------------------------------------------------------------------------
// Mouse — TabBarPlus::runProc (TabBar.cpp:686) message-by-message
// ---------------------------------------------------------------------------
- (void)mouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int nTab = (int)[self tabIndexAtPoint:p];

	// close-button zone (WM_LBUTTONDOWN _closeButtonZone.isHit — the tab is
	// NOT selected)
	if (nTab != -1 && [self drawsCloseButton]
	    && NSPointInRect(p, [self buttonRectInTab:nTab close:YES]))
	{
		_whichCloseClickDown = nTab;
		[self setNeedsDisplay:YES];
		return;
	}
	// pin-button zone (_pinButtonZone.isHit)
	if (nTab != -1 && [self pinButtonHitForTab:nTab]
	    && NSPointInRect(p, [self buttonRectInTab:nTab close:NO]))
	{
		_whichPinClickDown = nTab;
		[self setNeedsDisplay:YES];
		return;
	}

	// WM_LBUTTONDBLCLK: tab close only with TAB_DBCLK2CLOSE; the empty strip
	// creates a new document (TabBar.cpp:1246-1259).
	if (event.clickCount == 2)
	{
		if (nTab != -1)
		{
			if ((nppAppDefaults()._tabStatus & TAB_DBCLK2CLOSE) != 0
			    && [self.delegate respondsToSelector:@selector(tabBar:didCloseTab:)])
				[self.delegate tabBar:self didCloseTab:nTab];
			return;
		}
		if ([self.delegate respondsToSelector:@selector(tabBarDidRequestNewDocument:)])
			[self.delegate tabBarDidRequestNewDocument:self];
		return;
	}

	if (nTab == -1)
	{
		// WM_LBUTTONDOWN on the empty strip selects no tab, but the
		// WM_LBUTTONUP NM_CLICK still makes this bar's view the active one
		// (NppNotification.cpp:966) — index -1 = the strip click.
		if ([self.delegate respondsToSelector:@selector(tabBar:clickedTab:selectionChanged:)])
			[self.delegate tabBar:self clickedTab:-1 selectionChanged:NO];
		return;
	}

	[self selectTab:nTab notify:YES];

	// drag tracking (WM_LBUTTONDOWN tail — TAB_DRAGNDROP)
	_mightBeDragging = ((nppAppDefaults()._tabStatus & TAB_DRAGNDROP) != 0) ? YES : NO;
	_dragCount = 0;
}

- (void)mouseDragged:(NSEvent *)event
{
	// WM_MOUSEMOVE while _mightBeDragging: more than 2 moves starts the drag
	// (TabBar.cpp:944-960).
	if (_mightBeDragging && !_isDragging)
	{
		if (++_dragCount > 2)
		{
			const int tabSelected = _model->getCurrentTabIndex();
			if (tabSelected >= 0)
			{
				_nTabDragged = tabSelected;
				_previousTabSwapped = -1;
				_isDragging = YES;
			}
		}
	}
	if (!_isDragging)
		return;

	// exchangeItemData (TabBar.cpp:995-1040): live reorder under the cursor,
	// the _previousTabSwapped guard preventing the ping-pong swap-back.
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int nTab = (int)[self tabIndexAtPoint:p];
	if (nTab != -1 && nTab != _nTabDragged)
	{
		if (_previousTabSwapped == nTab)
			return;
		if (_model->exchangeTabItemData(_nTabDragged, nTab))
		{
			// NPPM_INTERNAL_DOCORDERCHANGED (TabBar.cpp:1938) — the reference
			// posts it inside exchangeTabItemData, before the setActiveTab
			// tail, so the Document List reorders first (Phase 46).
			if ([self.delegate respondsToSelector:@selector(tabBarDidReorderTabs:)])
				[self.delegate tabBarDidReorderTabs:self];
			// exchangeTabItemData's setToActive tail calls setActiveTab,
			// which always fires TCN_SELCHANGE (TabBar.cpp:1939) — the
			// document follows the drag live.
			_previousTabSwapped = _nTabDragged;
			_nTabDragged = nTab;
			if ([self.delegate respondsToSelector:@selector(tabBar:clickedTab:selectionChanged:)])
				[self.delegate tabBar:self clickedTab:nTab selectionChanged:YES];
		}
	}
	else if (nTab == -1 || nTab == _nTabDragged)
	{
		_previousTabSwapped = -1;
	}
}

- (void)mouseUp:(NSEvent *)event
{
	_mightBeDragging = NO;
	_dragCount = 0;

	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int currentTabOn = (int)[self tabIndexAtPoint:p];

	if (_isDragging)
	{
		// TCN_TABDROPPED (inside the strip — the live reorder already
		// happened) vs TCN_TABDROPPEDOUTSIDE (:779 — the Move/Clone popup,
		// the other-view move or the new-instance path).
		_isDragging = NO;
		if (currentTabOn == -1)
		{
			NSPoint screen = NSZeroPoint;
			if (self.window)
				screen = [self.window convertPointToScreen:event.locationInWindow];
			if ([self.delegate respondsToSelector:@selector(tabBar:didDropTab:atScreenPoint:controlHeld:)])
				[self.delegate tabBar:self didDropTab:_model->getCurrentTabIndex()
				      atScreenPoint:screen controlHeld:(event.modifierFlags & NSEventModifierFlagControl) != 0];
		}
		_nTabDragged = -1;
		_previousTabSwapped = -1;
		[self setNeedsDisplay:YES];
		return;
	}

	// WM_LBUTTONUP: close-button release inside the zone -> TCN_TABDELETE
	if ([self drawsCloseButton] && _whichCloseClickDown != -1
	    && _whichCloseClickDown == currentTabOn
	    && NSPointInRect(p, [self buttonRectInTab:currentTabOn close:YES]))
	{
		if ([self.delegate respondsToSelector:@selector(tabBar:didCloseTab:)])
			[self.delegate tabBar:self didCloseTab:currentTabOn];
	}
	_whichCloseClickDown = -1;

	// ... pin-button release -> TCN_TABPINNED
	if (_whichPinClickDown != -1 && [self pinButtonHitForTab:currentTabOn]
	    && _whichPinClickDown == currentTabOn
	    && NSPointInRect(p, [self buttonRectInTab:currentTabOn close:NO]))
	{
		if ([self.delegate respondsToSelector:@selector(tabBar:didTogglePinTab:)])
			[self.delegate tabBar:self didTogglePinTab:currentTabOn];
	}
	_whichPinClickDown = -1;

	[self setNeedsDisplay:YES];
}

// WM_MBUTTONUP — middle-click closes the tab under the cursor
// (TabBar.cpp:1200-1212 -> TCN_TABDELETE).
- (void)otherMouseDown:(NSEvent *)event
{
	if (event.buttonNumber != 2)
		return; // the right button is handled by rightMouseDown:
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int currentTabOn = (int)[self tabIndexAtPoint:p];
	if (currentTabOn != -1 && [self.delegate respondsToSelector:@selector(tabBar:didCloseTab:)])
		[self.delegate tabBar:self didCloseTab:currentTabOn];
}

// WM_RBUTTONDOWN (select, TabBar.cpp:1230-1240) + NM_RCLICK
// (NppNotification.cpp:1037 — the context menu at the cursor).
- (void)rightMouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const int nTab = (int)[self tabIndexAtPoint:p];
	if (nTab != -1)
		[self selectTab:nTab notify:YES];

	NSPoint screen = NSZeroPoint;
	if (self.window)
		screen = [self.window convertPointToScreen:event.locationInWindow];
	if ([self.delegate respondsToSelector:@selector(tabBar:wantContextMenuForTab:atScreenPoint:)])
		[self.delegate tabBar:self wantContextMenuForTab:nTab atScreenPoint:screen];
}

// ---------------------------------------------------------------------------
// Wheel — TabBarPlus::runProc WM_MOUSEWHEEL (TabBar.cpp:714-755): Ctrl =
// prev/next tab (wrapped), Shift = move the current tab (wrapped,
// TAB_DRAGNDROP), Ctrl+Shift = first/last, plain = scroll the strip.
// ---------------------------------------------------------------------------
- (void)scrollWheel:(NSEvent *)event
{
	if (_isDragging)
		return;

	const BOOL ctrl = (event.modifierFlags & NSEventModifierFlagControl) != 0;
	const BOOL shift = (event.modifierFlags & NSEventModifierFlagShift) != 0;
	// Windows: wheel away from the user is "forward" (delta > 0); the Cocoa
	// scroll-wheel delta has the opposite sign convention.
	const CGFloat delta = std::fabs(event.scrollingDeltaY) > std::fabs(event.scrollingDeltaX)
	                        ? event.scrollingDeltaY : event.scrollingDeltaX;
	const BOOL isForward = delta < 0;

	const int last = (int)_model->nbItem() - 1;
	if (ctrl && shift)
	{
		[self selectTab:isForward ? (NSInteger)last : 0 notify:YES];
		return;
	}
	if (shift && (nppAppDefaults()._tabStatus & TAB_DRAGNDROP) != 0)
	{
		[self wheelMoveCurrentTab:isForward];
		return;
	}
	if (ctrl)
	{
		[self wheelNextOrPrevTab:isForward];
		return;
	}

	// plain wheel: scroll the strip (single-line mode — Windows only scrolls
	// when tabs are hidden).
	if ([self totalDrawnWidth] <= [self availableWidth])
		return;
	[self wheelScrollBy:(isForward ? 24.0 : -24.0)];
}

- (void)wheelScrollBy:(CGFloat)dx
{
	[self clampScroll];
	const CGFloat avail = [self availableWidth] - ([self showsScrollArrows] ? tabmetric::kArrowWidth : 0);
	const CGFloat maxScroll = std::max<CGFloat>(0, [self totalDrawnWidth] - avail);
	const CGFloat next = std::min<CGFloat>(std::max<CGFloat>(0, _scrollOffset + dx), maxScroll);
	if (next != _scrollOffset)
	{
		_scrollOffset = next;
		// the Windows WM_HSCROLL path leaves the hover zones stale — clear
		_isCloseHover = NO;
		_isPinHover = NO;
		[self setNeedsDisplay:YES];
	}
}

- (void)wheelNextOrPrevTab:(BOOL)next
{
	const int last = (int)_model->nbItem() - 1;
	if (last < 0)
		return;
	int idx = _model->getCurrentTabIndex() + (next ? 1 : -1);
	if (idx < 0) idx = last;
	else if (idx > last) idx = 0;
	[self selectTab:idx notify:YES];
}

- (void)wheelMoveCurrentTab:(BOOL)forward
{
	const int last = (int)_model->nbItem() - 1;
	const int oldIdx = _model->getCurrentTabIndex();
	if (oldIdx == -1)
		return;
	int newIdx = oldIdx + (forward ? 1 : -1);
	if (newIdx < 0) newIdx = last;
	else if (newIdx > last) newIdx = 0;
	if (oldIdx != newIdx && _model->exchangeTabItemData(oldIdx, newIdx))
	{
		// NPPM_INTERNAL_DOCORDERCHANGED (TabBar.cpp:1938) — inside the helper,
		// before the setActiveTab tail (Phase 46).
		if ([self.delegate respondsToSelector:@selector(tabBarDidReorderTabs:)])
			[self.delegate tabBarDidReorderTabs:self];
		// exchangeTabItemData's setToActive tail fires TCN_SELCHANGE
		// (TabBar.cpp:1939) — the moved document becomes active.
		if ([self.delegate respondsToSelector:@selector(tabBar:clickedTab:selectionChanged:)])
			[self.delegate tabBar:self clickedTab:newIdx selectionChanged:YES];
	}
}

- (void)wheelFirstOrLastTab:(BOOL)last
{
	[self selectTab:last ? (NSInteger)_model->nbItem() - 1 : 0 notify:YES];
}

// ---------------------------------------------------------------------------
// Test surface
// ---------------------------------------------------------------------------
- (NSInteger)tabCount { return (NSInteger)_model->nbItem(); }
- (NSInteger)selectedIndex { return _model->getCurrentTabIndex(); }

- (BOOL)performCloseClickForTab:(NSInteger)index
{
	if (index < 0 || index >= (NSInteger)_drawnW.size() || ![self drawsCloseButton])
		return NO;
	if ([self.delegate respondsToSelector:@selector(tabBar:didCloseTab:)])
	{
		[self.delegate tabBar:self didCloseTab:(int)index];
		return YES;
	}
	return NO;
}

- (BOOL)performPinClickForTab:(NSInteger)index
{
	if (![self pinButtonHitForTab:index])
		return NO;
	if ([self.delegate respondsToSelector:@selector(tabBar:didTogglePinTab:)])
	{
		[self.delegate tabBar:self didTogglePinTab:(int)index];
		return YES;
	}
	return NO;
}

- (BOOL)performSelectTab:(NSInteger)index
{
	if (index < 0 || index >= (NSInteger)_drawnW.size())
		return NO;
	[self selectTab:index notify:YES];
	return YES;
}

- (BOOL)dragTabFrom:(NSInteger)fromIndex toIndex:(NSInteger)toIndex
{
	if (!_model->exchangeTabItemData((int)fromIndex, (int)toIndex))
		return NO;
	// NPPM_INTERNAL_DOCORDERCHANGED (TabBar.cpp:1938), like the live paths
	// (Phase 46).
	if ([self.delegate respondsToSelector:@selector(tabBarDidReorderTabs:)])
		[self.delegate tabBarDidReorderTabs:self];
	// Same setActiveTab tail the live drag path notifies (TCN_SELCHANGE).
	if ([self.delegate respondsToSelector:@selector(tabBar:clickedTab:selectionChanged:)])
		[self.delegate tabBar:self clickedTab:(int)toIndex selectionChanged:YES];
	return YES;
}

- (NSString *)labelForTab:(NSInteger)index
{
	return [self labelAtIndex:index];
}

- (NSString *)statusIconNameForTab:(NSInteger)index
{
	const Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)index));
	return buf ? [self statusIconForBuffer:buf] : nil;
}

- (NSColor *)individualTabColorAtIndex:(NSInteger)index saturated:(BOOL)saturated
{
	Buffer *buf = MainFileManager.getBufferByID(_model->getBufferByIndex((size_t)index));
	if (!buf)
		return nil;
	const int colorId = buf->getDocColorId();
	if (colorId == -1)
		return nil;                 // TabBar.cpp:1421 — no color id: nothing painted
	return IndividualTabColor(colorId, saturated);
}

// ---- File drops (Phase 19) --------------------------------------------------
// Windows: WM_DROPFILES over the tab control — dropFiles resolves the point
// to this view (switchEditViewTo) and opens the files. The AppKit drag
// destination gives the same information directly (the drop is on THIS bar).
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender
{
	return [self _fileDropOperation:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender
{
	return [self _fileDropOperation:sender];
}

- (NSDragOperation)_fileDropOperation:(id<NSDraggingInfo>)sender
{
	return [[sender draggingPasteboard] canReadObjectForClasses:@[NSURL.class]
	                                                    options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }]
	           ? NSDragOperationCopy
	           : NSDragOperationNone;
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender
{
	(void)sender;
	return YES;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
	NSArray<NSURL *> *urls = [[sender draggingPasteboard]
		readObjectsForClasses:@[NSURL.class]
		                options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
	if ([urls count] == 0)
		return NO;
	if ([self.delegate respondsToSelector:@selector(tabBar:droppedURLs:)])
		[self.delegate tabBar:self droppedURLs:urls];
	return YES;
}

// ---------------------------------------------------------------------------
// Phase 79 — accessibility (see NppChromeAccessibility.h)
// ---------------------------------------------------------------------------
// The reference's tab bar is WC_TABCONTROL (TabBar.cpp:69-71, :313), so Win32 vends
// a ROLE_SYSTEM_PAGETABLIST with one ROLE_SYSTEM_PAGETAB per document, named by the
// tab's own label. The port's strip is owner-drawn, so it answers the same questions
// itself.
//
// The roles are the ones a real NSTabView vends — measured with tools/nppax against
// a live NSTabView: the container is AXTabGroup, each tab is AXRadioButton with
// subrole AXTabButton, the name is AXTitle and the value is 1 for the selected tab
// and 0 for the others. Matching that is the whole point: a screen reader that knows
// how to walk a tab strip walks this one the same way.
//
// The drawn close and pin buttons are deliberately NOT separate elements. They are
// part of the tab item in the reference too (TabBarPlus draws them inside the item,
// and MSAA has no object for them), and the commands they send are on the keyboard
// already (Ctrl+F4, Ctrl+Alt+P).

- (NSUInteger)chromeAccessibleItemCount
{
	return (NSUInteger)MAX(0, [self tabCount]);
}

- (NSAccessibilityRole)chromeAccessibleRoleForItem:(NSUInteger)item
{
	return NSAccessibilityRadioButtonRole;
}

- (NSString *)chromeAccessibleSubroleForItem:(NSUInteger)item
{
	return NSAccessibilityTabButtonSubrole;
}

- (NSString *)chromeAccessibleTitleForItem:(NSUInteger)item
{
	// labelAtIndex: is the string the strip draws (the buffer's compact file name,
	// DocTabView::drawItem), so the name and the pixels cannot disagree.
	return item < (NSUInteger)MAX(0, [self tabCount]) ? [self labelAtIndex:(NSInteger)item]
	                                                 : nil;
}

- (id)chromeAccessibleValueForItem:(NSUInteger)item
{
	// 1/0, the way a real tab vends selection (measured), rather than a boolean an
	// AX client would have to guess the meaning of.
	return item == (NSUInteger)MAX(0, [self selectedIndex]) ? @1 : @0;
}

- (NSRect)chromeAccessibleFrameForItem:(NSUInteger)item
{
	return item < (NSUInteger)MAX(0, [self tabCount])
	       ? [self tabRectAtIndex:(NSInteger)item] : NSMakeRect(0, 0, 0, 0);
}

- (BOOL)chromeAccessibleIsEnabledForItem:(NSUInteger)item
{
	return item < (NSUInteger)MAX(0, [self tabCount]);
}

- (BOOL)performChromeAccessiblePressForItem:(NSUInteger)item
{
	return item < (NSUInteger)MAX(0, [self tabCount])
	       && [self performSelectTab:(NSInteger)item];
}

- (NSString *)chromeAccessibleIdentifierForItem:(NSUInteger)item
{
	return [NSString stringWithFormat:@"tab:%ld:%lu", (long)_viewIndex, (unsigned long)item];
}

// A tab is pressed, not opened: a real NSTabView tab advertises AXPress and nothing
// else (measured), and the strip's context menu is the bar's own, reached by
// Control-click in the reference too.
- (BOOL)chromeAccessibleSupportsPressForItem:(NSUInteger)item
{
	return item < (NSUInteger)MAX(0, [self tabCount]);
}

- (BOOL)chromeAccessibleSupportsShowMenuForItem:(NSUInteger)item
{
	return NO;
}

// The same two questions, readable without an AX client, so the in-process suite and
// tools/nppax assert the same numbers from opposite sides of the API.
- (NSUInteger)accessibleItemCount
{
	return [self chromeAccessibleItemCount];
}

- (NSString *)accessibleTitleForItem:(NSUInteger)item
{
	return [self chromeAccessibleTitleForItem:item];
}

- (NSArray *)accessibilityChildren
{
	NppSyncChromeAXChildren(_axChildren, self, [self chromeAccessibleItemCount]);
	return _axChildren;
}

@end
