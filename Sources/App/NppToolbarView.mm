// NppToolbarView.mm — see NppToolbarView.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppToolbarView.h"

#import "NppChromeAccessibility.h"
#import "NppCommandDispatcher.h"
#import "NppMenuPopupController.h"

#include <cmath>
#include <cstdint>
#include <vector>

#include "NppAppDefaults.h"	// nppAppDefaults()._tbIconInfo (Phase 53)
#include "Parameters.h"		// nppAppDefaults() accessors (Phase 38)
#include "NppDarkMode.h"		// isEnabled/getAccentColor + the dark/light palette (Phase 55)
#import "NppDarkModeSupport.h"	// nppDarkModeNSColor() — palette COLORREF -> NSColor

NSNotificationName const NppToolbarHeightDidChangeNotification = @"NppToolbarHeightDidChange";

// ---------------------------------------------------------------------------
// Button model — the toolBarIcons[] table (Notepad_plus.cpp:110-184) 1:1.
// Per row the Windows table carries the cmd id, the eight icon resource ids
// (set 1/set 2 x normal/disabled x light/dark) and the legacy BMP id; here:
// the same cmd id sequence + the icon file stems of the three bundled sets
// (tools/convert_toolbar_icons.py) + the hasDisabledIcon flag (the
// IDI_*_DISABLE_ICON columns; rows without one render the normal icon
// dimmed, which is what the single-bitmap TB_STANDARD path does).
// ---------------------------------------------------------------------------
namespace
{

struct ToolbarButtonUnit
{
	NSInteger cmdID;          // 0 = separator (the {0, IDI_SEPARATOR_ICON, ...} rows)
	const char *stdName;      // icons/standard/toolbar/<name>.bmp  (TB_STANDARD)
	const char *icoName;      // icons/light/toolbar/*/<icoName>_off.ico (TB_SMALL/LARGE(+2))
	bool hasDisabledIcon;     // <icoName>_dis.ico exists
	bool dropdown;            // BTNS_DROPDOWN (ToolBar.cpp:301-306)
};

const ToolbarButtonUnit kToolbarUnits[] = {
	{ IDM_FILE_NEW,                    "newFile",       "new",           false, false },
	{ IDM_FILE_OPEN,                   "openFile",      "open",          false, false },
	{ IDM_FILE_SAVE,                   "saveFile",      "save",          true,  false },
	{ IDM_FILE_SAVEALL,                "saveAll",       "saveall",       true,  false },
	{ IDM_FILE_CLOSE,                  "closeFile",     "close",         false, false },
	{ IDM_FILE_CLOSEALL,               "closeAll",      "closeall",      false, false },
	{ IDM_FILE_PRINT,                  "print",         "print",         false, false },
	{ 0,                               nullptr,         nullptr,         false, false }, // separator

	{ IDM_EDIT_CUT,                    "cut",           "cut",           true,  false },
	{ IDM_EDIT_COPY,                   "copy",          "copy",          true,  false },
	{ IDM_EDIT_PASTE,                  "paste",         "paste",         true,  false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_EDIT_UNDO,                   "undo",          "undo",          true,  false },
	{ IDM_EDIT_REDO,                   "redo",          "redo",          true,  false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_SEARCH_FIND,                 "find",          "find",          false, false },
	{ IDM_SEARCH_REPLACE,              "findReplace",   "findrep",       false, false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_VIEW_ZOOMIN,                 "zoomIn",        "zoomIn",        false, false },
	{ IDM_VIEW_ZOOMOUT,                "zoomOut",       "zoomOut",       false, false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_VIEW_SYNSCROLLV,             "syncV",         "syncV",         true,  false },
	{ IDM_VIEW_SYNSCROLLH,             "syncH",         "syncH",         true,  false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_VIEW_WRAP,                   "wrap",          "wrap",          false, false },
	{ IDM_VIEW_ALL_CHARACTERS,         "allChars",      "allChars",      false, true  },
	{ IDM_VIEW_INDENT_GUIDE,           "indentGuide",   "indentGuide",   false, false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_LANG_USER_DLG,               "udl",           "udl",           false, false },
	{ IDM_VIEW_DOC_MAP,                "docMap",        "docMap",        false, false },
	{ IDM_VIEW_DOCLIST,                "docList",       "docList",       false, false },
	{ IDM_VIEW_FUNC_LIST,              "funcList",      "funcList",      false, false },
	{ IDM_VIEW_FILEBROWSER,            "fileBrowser",   "fileBrowser",   false, false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_VIEW_MONITORING,             "monitoring",    "monitoring",    true,  false },
	{ 0,                               nullptr,         nullptr,         false, false },

	{ IDM_MACRO_STARTRECORDINGMACRO,   "startRecord",   "startrecord",   true,  false },
	{ IDM_MACRO_STOPRECORDINGMACRO,    "stopRecord",    "stoprecord",    true,  false },
	{ IDM_MACRO_PLAYBACKRECORDEDMACRO, "playRecord",    "playrecord",    true,  false },
	{ IDM_MACRO_RUNMULTIMACRODLG,      "playRecord_m",  "playrecord_m",  true,  false },
	{ IDM_MACRO_SAVECURRENTMACRO,      "saveRecord",    "saverecord",    true,  false },
};
constexpr size_t kToolbarUnitsCount = sizeof(kToolbarUnits) / sizeof(kToolbarUnits[0]);

// Windows light-theme flat-toolbar metrics (Tier-3, see PLATFORM_MAPPING):
// COLOR_BTNFACE strip, themed BUTTON hot/pressed glyphs, etched separator.
namespace metric
{
	constexpr CGFloat kStripInset   = 2.0;   // toolbar x-origin inside the band
	constexpr CGFloat kCellPad      = 3.0;   // per side around the icon
	constexpr CGFloat kHotPad       = 2.0;   // themed hot rect padding
	constexpr CGFloat kHotRadius    = 3.0;
	constexpr CGFloat kSepWidth     = 8.0;
	constexpr CGFloat kSepInset     = 4.0;   // separator line top/bottom inset
	constexpr CGFloat kChevronWidth = 16.0;
	constexpr CGFloat kArrowZone    = 8.0;   // dropdown-arrow hit zone

	// COLOR_BTNFACE (rebar band) / EP_BUTTON_HOT / EP_BUTTON_PRESSED /
	// etched separator / menu text, Windows light theme. The dark column is the
	// reference's dark toolbar custom-draw (NppDarkMode.cpp:3219-3276), which
	// the TBSTYLE_CUSTOMERASE flag it adds at creation (ToolBar.cpp:463-466)
	// switches on: CDDS_PREPAINT fills the band with getDlgBackgroundBrush();
	// CDDS_ITEMPREPAINT hands the item lines to getEdgePen()/getEdgeBrush()
	// (hpenLines/hbrLines — the separator), clrText to getTextColor(), and
	// paints CDIS_HOT with getHotBackgroundBrush() + getHotEdgePen() and
	// CDIS_CHECKED with getCtrlBackgroundBrush() + getEdgePen(). Disabled text
	// follows the palette's disabled tone, the same entry every other disabled
	// label in the port answers.
	inline NSColor *DarkOr(COLORREF dark, NSColor *light)
	{
		return NppDarkMode::isEnabled() ? nppDarkModeNSColor(dark) : light;
	}
	inline NSColor *stripColor()    { return DarkOr(NppDarkMode::getDlgBackgroundColor(), [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1]); }   // ref: toolbar band reads #FFFFFF
	inline NSColor *hotFill()       { return DarkOr(NppDarkMode::getHotBackgroundColor(), [NSColor colorWithSRGBRed:230/255.0 green:230/255.0 blue:230/255.0 alpha:1]); }
	inline NSColor *hotBorder()     { return DarkOr(NppDarkMode::getHotEdgeColor(), [NSColor colorWithSRGBRed:194/255.0 green:194/255.0 blue:194/255.0 alpha:1]); }
	inline NSColor *pressedFill()   { return DarkOr(NppDarkMode::getCtrlBackgroundColor(), [NSColor colorWithSRGBRed:217/255.0 green:217/255.0 blue:217/255.0 alpha:1]); }
	inline NSColor *pressedBorder() { return DarkOr(NppDarkMode::getEdgeColor(), [NSColor colorWithSRGBRed:166/255.0 green:166/255.0 blue:166/255.0 alpha:1]); }
	inline NSColor *sepColor()      { return DarkOr(NppDarkMode::getEdgeColor(), [NSColor colorWithSRGBRed:196/255.0 green:196/255.0 blue:196/255.0 alpha:1]); }
	inline NSColor *textColor()     { return DarkOr(NppDarkMode::getTextColor(), [NSColor colorWithSRGBRed:31/255.0  green:31/255.0  blue:31/255.0  alpha:1]); }
	inline NSColor *disabledText()  { return DarkOr(NppDarkMode::getDisabledTextColor(), [NSColor colorWithSRGBRed:160/255.0 green:160/255.0 blue:160/255.0 alpha:1]); }
}

// toolBarStatusType -> icon pixel size (ToolBar.cpp:267: TB_LARGE/LARGE2 32,
// everything else 16; DPIManagerV2::scale(1) on macOS, Phase 18).
NSInteger tbIconPx(NppToolbarStatusType s)
{
	return (s == NppTB_LARGE || s == NppTB_LARGE2) ? 32 : 16;
}

// Image resource prefix per set (convert_toolbar_icons.py naming).
NSString *tbPrefix(NppToolbarStatusType s)
{
	switch (s)
	{
		case NppTB_STANDARD: return @"std-";
		case NppTB_SMALL2:
		case NppTB_LARGE2:   return @"fil-";
		default:             return @"reg-";
	}
}

// The theme's own art for one toolbar glyph — Phase 74.
//
// The reference does not recolour one bitmap per appearance, it LOADS a different
// one: ToolBar::reset (ToolBar.cpp:502-528) answers NppDarkMode::isEnabled() with
// setDefaultImageListDM()/setDisableImageListDM(), and Notepad_plus.rc:177-229 wires
// those IDI_*_DM/IDI_*_DM2 ids to icons/dark/toolbar/{regular,filled}/*.ico while
// :75-127 wires the light ones to icons/light/toolbar/*. The two sets are different
// art, not one art with a tint: measured across all 47 regular icons, 0 of 47 match,
// and the brand colours alone differ — dark is #4CC2FF + #DEDEDE, light is #0078D4 +
// #212121 (icons/dark/toolbar/regular/copy_off.ico vs its light twin).
//
// Until now the port carried only the light set (convert_toolbar_icons.py:33 even
// says the dark set "lands with the dark-mode phase (55)" — it did not), so a dark
// toolbar drew #212121 glyphs on a #2D2D2D band: the reference's own art, in the
// wrong appearance. The dark files are Resources/toolbar/<prefix><name>-dark.png,
// extracted by tools/extract_icons.py and gated by its --verify pass.
//
// The Fluent colourisation still runs on top of whatever this resolves, exactly as
// the reference tints whichever list it built: IconList::addIcon applies
// changeFluentIconColor to the NORMAL lists only (ImageListSet.cpp:93-96, and
// ToolBarIcons::init passes isToolbarNormal=true for DEFAULT but not DISABLE,
// ImageListSet.cpp:353-359), and changeFluentIconColor's cOld is the CURRENT
// theme's secondary colour (ImageListSet.cpp:229-231) — which is why the dark art
// and the dark cOld pair up correctly here without any change to tbFluentMapping.
static NSImage *tbThemeImage(NSString *name)
{
	if (NppDarkMode::isEnabled())
	{
		if (NSImage *dark = [NSImage imageNamed:[name stringByAppendingString:@"-dark"]])
			return dark;
		// No dark twin for this glyph: the reference has no such case (every _DM id
		// in the .rc resolves), so falling back to the shared art is a safety net,
		// not a path the port's own assets are expected to take.
	}
	return [NSImage imageNamed:name];
}

// IconList::addIcon's last resort (ImageListSet.cpp:79-89): a glyph that will not
// load is replaced by IDI_ICONABSENT rather than left blank, so a missing asset is
// visible. The port's assets are all in the bundle, which is exactly why this
// matters — without it a wrong name renders as an empty button and looks like a
// draw bug rather than an asset bug.
static NSImage *tbAbsentImage()
{
	static NSImage *absent = nil;
	if (!absent)
		absent = [NSImage imageNamed:@"icon-absent"];	// icons/iconAbsent.ico, 13px
	return absent;
}

// ---------------------------------------------------------------------------
// Fluent colourisation (Phase 53) — ImageListSet.cpp:227-317 (the live
// _tbIconInfo -> {cOld, cNew} mapping) + :119-207 (the per-pixel pass over
// every pixel with a non-zero alpha byte) + IconList::addIcon:94-96 (only
// the NORMAL icon lists run it — the disabled lists and the TB_STANDARD
// bitmap path, ToolBar.cpp:502-540 TB_SETBITMAPSIZE + TBADDBITMAP, never
// do). NppDarkMode.cpp:711-729 calculatePerceivedLightness + :423-442
// adjustClrLightness + :460/:731-739 (cAccentLight — the accent the
// cNew == 0 sentinel resolves to through getAccentColor()).
// Tier-3: DwmGetColorizationColor -> NSColor.controlAccentColor. Phase 55
// wired the theme switch: cMain/cSecondary take the g_cDefaultMainDark/
// g_cDefaultSecondaryDark pair when NppDarkMode::isEnabled() (NppConstants.h:
// 320-323) and the accent sentinel resolves through getAccentColor(), which
// answers cAccentDark or cAccentLight from the same flag.
// ---------------------------------------------------------------------------

// ImageListSet.cpp:171/:185 -- the cNew == 0 sentinel resolves through
// NppDarkMode::getAccentColor(), i.e. the theme's OWN accent colour: the
// reference derives cAccentDark/cAccentLight from the Windows colorization
// colour with adjustClrLightness (NppDarkMode.cpp:423-462) and the port feeds
// that derivation from NSColor.controlAccentColor through
// nppDarkModeFeedSystemState() -> NppDarkMode::setAccentColorSource(). Phase 55
// replaced this file's light-theme-only copy of the HLS maths (Tier-3,
// docs/PLATFORM_MAPPING.md).
COLORREF tbAccentColour(void)
{
	return NppDarkMode::getAccentColor();
}


// ImageListSet.cpp:227-317 — the mapping pair the icon loader feeds
// changeFluentIconColor. changeEverything (ImageListSet.cpp:138, the mono
// mode) is the cOld == 0 case; cNew == 0 is the accent sentinel (:171-173).
struct TbFluentMapping
{
	bool change = false;
	bool everything = false;
	COLORREF oldClr = 0;
	COLORREF newClr = 0;	// 0 = accent sentinel
};

TbFluentMapping tbFluentMapping(void)
{
	const TbIconInfo &tb = nppAppDefaults()._tbIconInfo;

	// ImageListSet.cpp:229-230 — the palette pair follows the theme (Phase 55:
	// the dark theme's g_cDefaultMainDark/g_cDefaultSecondaryDark).
	const bool useDark = NppDarkMode::isEnabled();
	const COLORREF cMain = useDark ? g_cDefaultMainDark : g_cDefaultMainLight;
	const COLORREF cSecondary = useDark ? g_cDefaultSecondaryDark
	                                    : g_cDefaultSecondaryLight;

	TbFluentMapping m;
	m.everything = tb._tbUseMono;
	m.oldClr = tb._tbUseMono ? 0 : cSecondary;

	switch (tb._tbColor)
	{
		case FluentColor::accent:
			m.change = true;					// cNew = 0 accent sentinel
			break;
		case FluentColor::red:
			m.change = true; m.newClr = RGB(0xE8, 0x11, 0x23); break;
		case FluentColor::green:
			m.change = true; m.newClr = RGB(0x00, 0x8B, 0x00); break;
		case FluentColor::blue:
			m.change = true; m.newClr = RGB(0x00, 0x78, 0xD4); break;
		case FluentColor::purple:
			m.change = true; m.newClr = RGB(0xB1, 0x46, 0xC2); break;
		case FluentColor::cyan:
			m.change = true; m.newClr = RGB(0x00, 0xB7, 0xC3); break;
		case FluentColor::olive:
			m.change = true; m.newClr = RGB(0x49, 0x82, 0x05); break;
		case FluentColor::yellow:
			m.change = true; m.newClr = RGB(0xFF, 0xB9, 0x00); break;
		case FluentColor::custom:
			if (tb._tbCustomColor != 0)
			{
				m.change = true;
				m.newClr = tb._tbCustomColor;
				break;
			}
			[[fallthrough]];
		case FluentColor::defaultColor:
			if (tb._tbUseMono)
			{
				m.change = true;
				m.newClr = cMain;
				break;
			}
			[[fallthrough]];
		default:
			break;	// the reference's `default: return false` (:312-313)
	}
	return m;
}

// ImageListSet.cpp:149-197 — paint every non-transparent pixel when
// changeEverything, else the pixels whose three channels all sit within
// tolerance 3 (the default argument, ImageListSet.h:55) of cOld. Returns a
// new NSImage carrying the source's pixel representations at the source's
// point size; src is untouched.
NSImage *tbColourisedCopy(NSImage *src, const TbFluentMapping &m)
{
	CGImageRef cg = [src CGImageForProposedRect:NULL context:NULL hints:NULL];
	if (!cg)
		return src;

	const size_t w = CGImageGetWidth(cg);
	const size_t h = CGImageGetHeight(cg);
	const size_t bpr = w * 4;

	CFMutableDataRef px = CFDataCreateMutable(NULL, (CFIndex)(bpr * h));
	CFDataSetLength(px, (CFIndex)(bpr * h));
	uint8_t *raw = (uint8_t *)CFDataGetMutableBytePtr(px);

	CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
	const CGBitmapInfo bmpInfo = static_cast<CGBitmapInfo>(kCGImageAlphaPremultipliedLast)
	                           | kCGBitmapByteOrder32Big;
	CGContextRef ctx = CGBitmapContextCreate(raw, w, h, 8, bpr, cs, bmpInfo);
	if (!ctx)
	{
		CGColorSpaceRelease(cs);
		CFRelease(px);
		return src;
	}
	CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
	CGContextRelease(ctx);

	const COLORREF finalClr = m.newClr == 0 ? tbAccentColour() : m.newClr;
	const int nR = GetRValue(finalClr);
	const int nG = GetGValue(finalClr);
	const int nB = GetBValue(finalClr);
	const int oR = GetRValue(m.oldClr);
	const int oG = GetGValue(m.oldClr);
	const int oB = GetBValue(m.oldClr);

	for (size_t i = 0; i < bpr * h; i += 4)
	{
		if (raw[i + 3] == 0)	// ":151 — Modify non-transparent pixels"
			continue;

		bool hit = m.everything;
		if (!hit)
		{
			hit = std::abs(static_cast<int>(raw[i]) - oR) <= 3
			 && std::abs(static_cast<int>(raw[i + 1]) - oG) <= 3
			 && std::abs(static_cast<int>(raw[i + 2]) - oB) <= 3;
		}
		if (hit)
		{
			raw[i] = static_cast<uint8_t>(nR);
			raw[i + 1] = static_cast<uint8_t>(nG);
			raw[i + 2] = static_cast<uint8_t>(nB);
		}
	}

	CGDataProviderRef dp = CGDataProviderCreateWithCFData(px);
	CGImageRef out = CGImageCreate(w, h, 8, 32, bpr, cs, bmpInfo, dp,
		NULL, false, kCGRenderingIntentDefault);
	CGDataProviderRelease(dp);
	CGColorSpaceRelease(cs);
	CFRelease(px);

	if (!out)
		return src;
	NSImage *img = [[NSImage alloc] initWithCGImage:out size:src.size];
	CGImageRelease(out);
	return img;
}

}	// namespace

// ---------------------------------------------------------------------------
// NppToolbarButtonCell — one command button (Windows: one TBBUTTON inside
// the flat toolbar window). Flipped; draws hot/pressed/checked/disabled;
// tracks the press like the Win32 capture model; owns its tooltip (Windows
// TTN_GETDISPINFO -> getNameStrFromCmd, i.e. the menu label).
// ---------------------------------------------------------------------------
@interface NppToolbarButtonCell : NSView
- (instancetype)initWithUnit:(const ToolbarButtonUnit &)unit NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic) NSInteger cmdID;
@property (nonatomic) BOOL hasDisabledIcon;
@property (nonatomic) BOOL enabled;
@property (nonatomic) BOOL checked;
@property (nonatomic) BOOL hot;
@property (nonatomic) BOOL pressed;
@property (nonatomic) NSInteger iconPx;
@property (nonatomic, weak) NSView *owner;               // the NppToolbarView
@property (nonatomic, strong, nullable) NSImage *normalImage;
@property (nonatomic, strong, nullable) NSImage *disabledImage;
@end

@interface NppToolbarChevronCell : NSView
@property (nonatomic) BOOL hot;
@property (nonatomic, weak) NSView *owner;
@end

// NppToolbarSeparatorCell — BTNS_SEP (etched 1px line).
@interface NppToolbarSeparatorCell : NSView
@end

// Container services the cells need (declared before the cell
// implementations; bodies live in the main @implementation below).
@interface NppToolbarView (NppToolbarCells)
- (NppCommandDispatcher *)toolbarDispatcher;
- (void)showSymbolMenuPopupFromCell:(NppToolbarButtonCell *)cell;
- (void)chevronPopupFromCell:(NppToolbarChevronCell *)cell;
@end

@implementation NppToolbarButtonCell
{
	BOOL _dropdown;
	NSTrackingArea *_track;
}

- (instancetype)initWithUnit:(const ToolbarButtonUnit &)unit
{
	self = [super initWithFrame:NSZeroRect];
	if (self)
	{
		_cmdID = unit.cmdID;
		_dropdown = unit.dropdown;
		_enabled = YES;
		_hasDisabledIcon = unit.hasDisabledIcon;
	}
	return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setHot:(BOOL)hot      { if (_hot == hot) return;      _hot = hot;      [self setNeedsDisplay:YES]; }
- (void)setPressed:(BOOL)pr   { if (_pressed == pr) return;   _pressed = pr;   [self setNeedsDisplay:YES]; }
- (void)setEnabled:(BOOL)en   { if (_enabled == en) return;   _enabled = en;   [self setNeedsDisplay:YES]; }
- (void)setChecked:(BOOL)ck   { if (_checked == ck) return;   _checked = ck;   [self setNeedsDisplay:YES]; }
- (void)setIconPx:(NSInteger)px { if (_iconPx == px) return;  _iconPx = px;    [self setNeedsDisplay:YES]; }

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	if (_track)
		[self removeTrackingArea:_track];
	_track = [[NSTrackingArea alloc] initWithRect:self.bounds
			options:(NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingActiveInActiveApp)
			owner:self userInfo:nil];
	[self addTrackingArea:_track];
}

- (void)mouseEntered:(NSEvent *)event { self.hot = YES; }
- (void)mouseExited:(NSEvent *)event  { self.hot = NO; self.pressed = NO; }

- (NSRect)hotRect
{
	const CGFloat w = self.bounds.size.width;
	const CGFloat h = self.bounds.size.height;
	const CGFloat s = self.iconPx + 2 * metric::kHotPad;
	return NSMakeRect((w - s) / 2, (h - s) / 2, s, s);
}

// TBN_DROPDOWN hit zone: the right edge of the hot rect (Windows
// TB_GETITEMDROPDOWNRECT, NppBigSwitch.cpp:2340).
- (NSRect)arrowRect
{
	const NSRect r = [self hotRect];
	return NSMakeRect(NSMaxX(r) - metric::kArrowZone, r.origin.y, metric::kArrowZone, r.size.height);
}

- (void)drawRect:(NSRect)dirtyRect
{
	// Flat toolbar: the strip colour shows through (TBSTYLE_TRANSPARENT).
	if (self.hot || self.pressed || self.checked)
	{
		const NSRect hr = [self hotRect];
		const BOOL down = self.pressed || self.checked;
		[(down ? metric::pressedFill() : metric::hotFill()) setFill];
		[[NSBezierPath bezierPathWithRoundedRect:hr xRadius:metric::kHotRadius yRadius:metric::kHotRadius] fill];
		[(down ? metric::pressedBorder() : metric::hotBorder()) setStroke];
		NSBezierPath *bp = [NSBezierPath bezierPathWithRoundedRect:hr xRadius:metric::kHotRadius yRadius:metric::kHotRadius];
		bp.lineWidth = 1.0;
		[bp stroke];
	}

	NSImage *img = (!self.enabled && self.disabledImage) ? self.disabledImage : self.normalImage;
	if (img)
	{
		const CGFloat s = (CGFloat)self.iconPx;
		NSPoint org = NSMakePoint((self.bounds.size.width - s) / 2,
		                          (self.bounds.size.height - s) / 2);
		// Windows pressed buttons draw the bitmap 1px right/down.
		if (self.pressed)
		{
			org.x += 1;
			org.y += 1;
		}
		[img drawInRect:NSMakeRect(org.x, org.y, s, s)
		       fromRect:NSZeroRect
		      operation:NSCompositingOperationSourceOver
		       fraction:(!self.enabled && !self.disabledImage) ? 0.40 : 1.0];
		// TB_STANDARD disabled look: the single bitmap rendered dimmed
		// (themed disabled draw approximation, fraction 0.40 above).
	}

	if (_dropdown)
	{
		// NppBigSwitch.cpp:2346 — "⏷" in the arrow zone with the text colour.
		NSDictionary *attrs = @{ NSFontAttributeName : [NSFont systemFontOfSize:9],
		                               NSForegroundColorAttributeName :
		                               self.enabled ? metric::textColor() : metric::disabledText() };
		const NSSize sz = [@"⏷" sizeWithAttributes:attrs];
		const NSRect ar = [self arrowRect];
		[@"⏷" drawAtPoint:NSMakePoint(NSMinX(ar) + (ar.size.width - sz.width) / 2,
		                              NSMaxY(ar) - sz.height - 1)
		         withAttributes:attrs];
	}
}

- (void)mouseDown:(NSEvent *)event
{
	if (!self.enabled)
		return;	// disabled flat button: no-op (TBSTATE_ENABLED check)

	NppToolbarView *tb = (NppToolbarView *)self.owner;
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	if (_dropdown && NSPointInRect(p, [self arrowRect]))
	{
		// TBN_DROPDOWN (NppBigSwitch.cpp:2359): the arrow half opens the menu.
		[tb showSymbolMenuPopupFromCell:self];
		return;
	}

	// Win32 capture model: pressed while held, fires on release inside.
	self.pressed = YES;
	NSEvent *e;
	BOOL fire = NO;
	while ((e = [NSApp nextEventMatchingMask:(NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged)
		                                 untilDate:[NSDate distantFuture]
		                                   inMode:NSEventTrackingRunLoopMode
		                                  dequeue:YES]))
	{
		const NSPoint q = [self convertPoint:e.locationInWindow fromView:nil];
		if (e.type == NSEventTypeLeftMouseUp)
		{
			fire = NSPointInRect(q, self.bounds);
			break;
		}
		self.hot = NSPointInRect(q, self.bounds);	// capture-rect hot tracking
	}
	self.pressed = NO;

	if (fire)
		[[tb toolbarDispatcher] command:self.cmdID];
}

- (void)rightMouseDown:(NSEvent *)event
{
	// NM_RCLICK (NppBigSwitch.cpp:2375): only the dropdown button reacts.
	if (_dropdown && self.enabled)
		[(NppToolbarView *)self.owner showSymbolMenuPopupFromCell:self];
}

// ---------------------------------------------------------------------------
// Phase 79 — accessibility
// ---------------------------------------------------------------------------
// The reference's toolbar is TOOLBARCLASSNAME (ToolBar.cpp:468-470), and Win32 vends
// one ROLE_SYSTEM_PUSHBUTTON per TBBUTTON whose Name is the button's tooltip text —
// which the reference fills from getNameStrFromCmd (shortcut.cpp:455), the command's
// own menu label with the "\t accelerator" tail removed. The port's cell already
// carries that exact string: `toolTip` is set from `[dispatcher commandTooltip:]`
// (the port's getNameStrFromCmd), so the accessible name and the drawn tooltip are
// one fact with one owner, and neither can drift from the other.
//
// The role is AXButton and the name is vended as AXTitle, because that is what a
// real NSButton does (measured with tools/nppax: t=Save, description empty).

- (BOOL)isAccessibilityElement { return YES; }

- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }

- (NSString *)accessibilityTitle { return self.toolTip; }

- (BOOL)isEnabled { return self.enabled; }

// AXEnabled for an outside client, which is a different question from -isEnabled:
// measured with enabledprobe.m (row D), a custom NSView that overrides only -isEnabled
// does not answer the attribute at all, and one that also overrides
// -isAccessibilityEnabled answers true. The greyed button the reference draws for a
// command without TBSTATE_ENABLED is a real disabled control, so the state is vended
// rather than assumed.
- (BOOL)isAccessibilityEnabled { return self.enabled; }

// The same thing a click inside the button does — the `fire` branch of mouseDown,
// without the pointer. A disabled button answers NO, so VoiceOver reports it as
// unpressable rather than silently doing nothing, which is what the reference's
// greyed TBSTATE_ENABLED-less button does to a mouse.
- (BOOL)accessibilityPerformPress
{
	if (!self.enabled)
		return NO;
	NppToolbarView *tb = (NppToolbarView *)self.owner;
	[[tb toolbarDispatcher] command:self.cmdID];
	return YES;
}

// The command id, so a harness can tie the element to a command instead of to a
// label a localization pack may rename.
- (NSString *)accessibilityIdentifier
{
	return [NSString stringWithFormat:@"toolbar:%ld", (long)self.cmdID];
}

@end

@implementation NppToolbarChevronCell
{
	NSTrackingArea *_track;
}
- (BOOL)isFlipped { return YES; }

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	if (_track)
		[self removeTrackingArea:_track];
	_track = [[NSTrackingArea alloc] initWithRect:self.bounds
			options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveInActiveApp)
			owner:self userInfo:nil];
	[self addTrackingArea:_track];
}

- (void)mouseEntered:(NSEvent *)event { _hot = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event  { _hot = NO;  [self setNeedsDisplay:YES]; }

- (void)drawRect:(NSRect)dirtyRect
{
	if (_hot)
	{
		const NSRect hr = NSMakeRect(1, (self.bounds.size.height - 18) / 2,
		                             self.bounds.size.width - 2, 18);
		[metric::hotFill() setFill];
		[[NSBezierPath bezierPathWithRoundedRect:hr xRadius:metric::kHotRadius yRadius:metric::kHotRadius] fill];
		[metric::hotBorder() setStroke];
		NSBezierPath *bp = [NSBezierPath bezierPathWithRoundedRect:hr xRadius:metric::kHotRadius yRadius:metric::kHotRadius];
		bp.lineWidth = 1.0;
		[bp stroke];
	}
	// Two stacked down-pointing chevrons (rebar chevron glyph).
	const CGFloat cx = self.bounds.size.width / 2;
	const CGFloat cy = self.bounds.size.height / 2;
	[metric::textColor() setFill];
	for (int i = 0; i < 2; ++i)
	{
		const CGFloat oy = cy - 5 + i * 6;
		NSBezierPath *p = [NSBezierPath bezierPath];
		[p moveToPoint:NSMakePoint(cx - 4, oy)];
		[p lineToPoint:NSMakePoint(cx + 4, oy)];
		[p lineToPoint:NSMakePoint(cx, oy + 4)];
		[p closePath];
		[p fill];
	}
}

- (void)mouseDown:(NSEvent *)event
{
	[(NppToolbarView *)self.owner chevronPopupFromCell:self];
}
@end

// ---------------------------------------------------------------------------
// NppToolbarView
// ---------------------------------------------------------------------------
@implementation NppToolbarView
{
	NppToolbarStatusType _iconSet;
	std::vector<NppToolbarButtonCell *> _cells;   // nullptr at separator positions
	std::vector<NSView *> _allCells;              // every entry incl. separators
	NppToolbarChevronCell *_chevron;
	size_t _firstHidden;                          // index of the first clipped entry
}

- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher
{
	self = [super initWithFrame:NSMakeRect(0, 0, 100,
	                                       [NppToolbarView barHeightForIconSet:NppTB_STANDARD])];
	if (self)
	{
		_dispatcher = dispatcher;
		_iconSet = NppTB_STANDARD;	// Parameters.h:720 light-mode factory default
		_firstHidden = kToolbarUnitsCount;

		for (size_t i = 0; i < kToolbarUnitsCount; ++i)
		{
			const ToolbarButtonUnit &u = kToolbarUnits[i];
			if (u.cmdID == 0)
			{
				// BTNS_SEP row: separator drawing cell, no button.
				_cells.push_back(nil);
				_allCells.push_back([[NppToolbarSeparatorCell alloc] initWithFrame:NSZeroRect]);
				[self addSubview:_allCells.back()];
				continue;
			}
			NppToolbarButtonCell *cell = [[NppToolbarButtonCell alloc] initWithUnit:u];
			cell.owner = self;
			cell.toolTip = [dispatcher commandTooltip:u.cmdID];
			_cells.push_back(cell);
			_allCells.push_back(cell);
			[self addSubview:cell];
		}

		_chevron = [[NppToolbarChevronCell alloc] initWithFrame:NSZeroRect];
		_chevron.owner = self;
		_chevron.hidden = YES;
		[self addSubview:_chevron];

		// Phase 79 — the band is an AXToolbar whose children are the buttons, which
		// is the shape Win32 builds for TOOLBARCLASSNAME (ROLE_SYSTEM_TOOLBAR over
		// ROLE_SYSTEM_PUSHBUTTON). The cells are real views, so AppKit nests them by
		// itself; the separators and the chevron stay ignored because neither draws a
		// name, and an element with no name is what makes a screen reader say
		// "button" and nothing else.
		NppMakeChromeAXContainer(self, NSAccessibilityToolbarRole, nil);

		[self applyIconSet:_iconSet];
		[self refreshState];
	}
	return self;
}

- (BOOL)isFlipped { return YES; }

+ (CGFloat)barHeightForIconSet:(NppToolbarStatusType)set
{
	// ToolBar::getHeight (ToolBar.cpp:392): button height + band padding.
	// 16px sets render on a 26pt strip, 32px sets on 42pt (Tier-3).
	return tbIconPx(set) == 32 ? 42.0 : 26.0;
}

- (NppToolbarStatusType)iconSet { return _iconSet; }

- (void)drawRect:(NSRect)dirtyRect
{
	[metric::stripColor() setFill];
	NSRectFill(self.bounds);
}

- (NSArray<NSNumber *> *)buttonCommandIDs
{
	NSMutableArray *a = [NSMutableArray arrayWithCapacity:kToolbarUnitsCount];
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
		[a addObject:@(kToolbarUnits[i].cmdID)];
	return a;
}

// ---------------------------------------------------------------------------
// Icons
// ---------------------------------------------------------------------------
- (NSImage *)imageForUnit:(const ToolbarButtonUnit &)u disabled:(BOOL)dis
{
	NSString *stem;
	if (_iconSet == NppTB_STANDARD)
		stem = [NSString stringWithUTF8String:u.stdName];	// std-<name> (no _dis variant)
	else
		stem = [NSString stringWithFormat:@"%s%@", u.icoName, dis ? @"_dis" : @"_off"];

	NSString *name = [tbPrefix(_iconSet) stringByAppendingString:stem];
	// TB_STANDARD has no dark set at all — Notepad_plus.rc:300-331 registers the 32
	// classic bitmaps once, with no _DM twin, because ToolBar.cpp:531-540 hands them
	// to TB_ADDBITMAP outside the image-list machinery that the DM lists replace.
	NSImage *img = _iconSet == NppTB_STANDARD ? [NSImage imageNamed:name]
	                                          : tbThemeImage(name);
	if (!img)
		return tbAbsentImage();
	if (tbIconPx(_iconSet) == 32 && img.size.width == 16)
	{
		// The ico bundles carry a real 32px representation (@2x); draw it at
		// 32pt 1:1 for the LARGE sets.
		img = [img copy];
		img.size = NSMakeSize(32, 32);
	}

	// IconList::addIcon:94-96 — the Fluent colourisation runs over the
	// NORMAL icon lists only; the disabled bitmaps keep their grayed art
	// and the TB_STANDARD path never builds one to tint (see the helpers
	// above). Phase 53.
	if (!dis && _iconSet != NppTB_STANDARD)
	{
		const TbFluentMapping m = tbFluentMapping();
		if (m.change)
			img = tbColourisedCopy(img, m);
	}
	return img;
}

- (void)applyIconSet:(NppToolbarStatusType)set
{
	_iconSet = set;
	const NSInteger px = tbIconPx(set);
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
	{
		NppToolbarButtonCell *cell = _cells[i];
		if (!cell)
			continue;
		const ToolbarButtonUnit &u = kToolbarUnits[i];
		cell.iconPx = px;
		cell.normalImage = [self imageForUnit:u disabled:NO];
		// The _dis bitmaps exist for the ico sets only; TB_STANDARD renders
		// the single bitmap dimmed (cell handles that when nil).
		cell.disabledImage = (set != NppTB_STANDARD && u.hasDisabledIcon)
			? [self imageForUnit:u disabled:YES] : nil;
	}
}

- (void)setIconSet:(NppToolbarStatusType)set
{
	if (_iconSet == set)
		return;
	// ToolBar::reduce/enlarge/reduceToSet2/enlargeToSet2/setToBmpIcons
	// (ToolBar.cpp:400-443): setState + reset + reband; the shell re-stacks
	// on the height notification (NppBigSwitch.cpp:821 MoveWindow equivalent).
	[self applyIconSet:set];
	NSRect f = self.frame;
	f.size.height = [NppToolbarView barHeightForIconSet:set];
	self.frame = f;
	[self setNeedsLayout:YES];
	[NSNotificationCenter.defaultCenter postNotificationName:NppToolbarHeightDidChangeNotification
	                                                  object:self];
}

// The forced re-apply of the five NPPM_INTERNAL_TOOLBAR* handlers
// (NppBigSwitch.cpp:4224-4266: `if (state != TB_xxx || wParam) reduce()`):
// with the set unchanged, ToolBar::reset() still rebuilds the image lists,
// which re-reads the live _tbIconInfo — the way a colourization or mono
// choice reaches the band while the icon set itself stays put. Phase 53.
- (void)rebuildIcons
{
	[self applyIconSet:_iconSet];
	[self setNeedsDisplay:YES];
}

// ---------------------------------------------------------------------------
// Layout — ToolBar::reset TB_AUTOSIZE + the ReBar chevron clipping
// (RBBS_USECHEVRON: buttons clipped by the band width collapse behind the
// chevron, ToolBar::doPopup lists them).
// ---------------------------------------------------------------------------
- (CGFloat)cellWidthForIndex:(size_t)i
{
	if (kToolbarUnits[i].cmdID == 0)
		return metric::kSepWidth;
	return (CGFloat)tbIconPx(_iconSet) + 2 * metric::kCellPad;
}

- (CGFloat)totalWidth
{
	CGFloat w = metric::kStripInset;
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
		w += [self cellWidthForIndex:i];
	return w + metric::kStripInset;
}

- (void)layout
{
	[super layout];
	const CGFloat h = self.bounds.size.height;
	const CGFloat avail = self.bounds.size.width;

	// Pass 1: does everything fit without the chevron?
	size_t firstHidden = kToolbarUnitsCount;
	CGFloat need = metric::kStripInset;
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
	{
		need += [self cellWidthForIndex:i];
		if (need + metric::kStripInset > avail)
		{
			firstHidden = i;
			break;
		}
	}

	// Pass 2: tail clipped -> chevron (RBBS_USECHEVRON); buttons fill up to
	// the reserved chevron slot.
	if (firstHidden < kToolbarUnitsCount)
	{
		CGFloat x = metric::kStripInset;
		firstHidden = kToolbarUnitsCount;
		for (size_t i = 0; i < kToolbarUnitsCount; ++i)
		{
			const CGFloat cw = [self cellWidthForIndex:i];
			if (x + cw + metric::kChevronWidth + metric::kStripInset > avail)
			{
				firstHidden = i;
				break;
			}
			x += cw;
		}
	}

	_firstHidden = firstHidden;
	CGFloat x = metric::kStripInset;
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
	{
		const BOOL visible = i < _firstHidden;
		_allCells[i].hidden = !visible;
		if (!visible)
			continue;
		const CGFloat cw = [self cellWidthForIndex:i];
		_allCells[i].frame = NSMakeRect(x, 0, cw, h);
		x += cw;
	}

	const BOOL chevron = _firstHidden < kToolbarUnitsCount;
	if (chevron)
		_chevron.frame = NSMakeRect(avail - metric::kChevronWidth - metric::kStripInset, 0,
		                            metric::kChevronWidth, h);
	_chevron.hidden = !chevron;
}

- (NSUInteger)visibleButtonCount
{
	NSUInteger n = 0;
	for (size_t i = 0; i < _firstHidden && i < kToolbarUnitsCount; ++i)
		if (kToolbarUnits[i].cmdID != 0)
			++n;
	return n;
}

- (BOOL)chevronVisible { return !_chevron.hidden; }

- (NSUInteger)hiddenEntryCount
{
	return _firstHidden < kToolbarUnitsCount ? kToolbarUnitsCount - _firstHidden : 0;
}

// ---------------------------------------------------------------------------
// Enablement / check — the TOOLBAR branch of enableCommand (checkDocState /
// checkClipboard / checkUndoState / checkMacroState / checkSyncState) +
// TB_CHECKBUTTON.
// ---------------------------------------------------------------------------
- (void)refreshState
{
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
	{
		NppToolbarButtonCell *cell = _cells[i];
		if (!cell)
			continue;
		BOOL en = YES, ck = NO;
		[_dispatcher commandState:kToolbarUnits[i].cmdID enabled:&en checked:&ck];
		cell.enabled = en;
		cell.checked = ck;
	}
}

- (NppToolbarButtonCell *)cellForCommand:(NSInteger)cmdID
{
	for (size_t i = 0; i < kToolbarUnitsCount; ++i)
		if (_cells[i] && kToolbarUnits[i].cmdID == cmdID)
			return _cells[i];
	return nil;
}

- (BOOL)isCommandEnabled:(NSInteger)cmdID { return [self cellForCommand:cmdID].enabled; }
- (BOOL)isCommandChecked:(NSInteger)cmdID { return [self cellForCommand:cmdID].checked; }

- (BOOL)performClickForCommand:(NSInteger)cmdID
{
	NppToolbarButtonCell *cell = [self cellForCommand:cmdID];
	if (!cell || !cell.enabled)
		return NO;
	[_dispatcher command:cmdID];
	return YES;
}

- (NSImage *)iconImageForCommand:(NSInteger)cmdID
{
	return [self cellForCommand:cmdID].normalImage;
}

- (NSString *)tooltipForCommand:(NSInteger)cmdID
{
	return [self cellForCommand:cmdID].toolTip;
}

// ---------------------------------------------------------------------------
// Container services for the cells (NppToolbarCells category)
// ---------------------------------------------------------------------------
- (NppCommandDispatcher *)toolbarDispatcher { return _dispatcher; }

// ---------------------------------------------------------------------------
// Menus (TBN_DROPDOWN / doPopup)
// ---------------------------------------------------------------------------
- (NSMenu *)showSymbolMenu
{
	// NppBigSwitch.cpp:2363 — { TAB_SPACE, EOL, NPC, NPC_CCUNIEOL, sep,
	// ALL_CHARACTERS }.
	const NSInteger ids[] = { IDM_VIEW_TAB_SPACE, IDM_VIEW_EOL, IDM_VIEW_NPC,
		                      IDM_VIEW_NPC_CCUNIEOL, 0, IDM_VIEW_ALL_CHARACTERS };
	NSMenu *m = [[NSMenu alloc] initWithTitle:@"Show Symbol"];
	for (NSInteger id : ids)
	{
		if (id == 0)
		{
			[m addItem:[NSMenuItem separatorItem]];
			continue;
		}
		NSMenuItem *it = [m addItemWithTitle:[_dispatcher commandTooltip:id]
		                              action:@selector(nppToolbarMenuInvoke:)
		                       keyEquivalent:@""];
		it.target = self;
		it.tag = id;
	}
	return m;
}

- (NSMenu *)hiddenButtonsMenu
{
	// ToolBar::doPopup (ToolBar.cpp:655) — every clipped entry: name via the
	// menu string (getNameStrFromCmd), disabled buttons greyed by
	// validateMenuItem:, separators kept.
	NSMenu *m = [[NSMenu alloc] initWithTitle:@"Hidden Toolbar Buttons"];
	for (size_t i = _firstHidden; i < kToolbarUnitsCount; ++i)
	{
		const ToolbarButtonUnit &u = kToolbarUnits[i];
		if (u.cmdID == 0)
		{
			[m addItem:[NSMenuItem separatorItem]];
			continue;
		}
		NSMenuItem *it = [m addItemWithTitle:[_dispatcher commandTooltip:u.cmdID]
		                              action:@selector(nppToolbarMenuInvoke:)
		                       keyEquivalent:@""];
		it.target = self;
		it.tag = u.cmdID;
	}
	return m;
}

// NSMenuValidation for both popups — the same dispatcher enablement the
// buttons carry (Windows: TrackPopupMenu over the menu built with the
// TB_ISBUTTONENABLED state + WM_INITMENU popup checks).
- (BOOL)validateMenuItem:(NSMenuItem *)item
{
	if (item.action != @selector(nppToolbarMenuInvoke:))
		return YES;
	BOOL en = YES, ck = NO;
	[_dispatcher commandState:item.tag enabled:&en checked:&ck];
	item.state = ck ? NSControlStateValueOn : NSControlStateValueOff;
	return en;
}

- (void)nppToolbarMenuInvoke:(NSMenuItem *)item
{
	[_dispatcher command:item.tag];
}

- (void)showSymbolMenuPopupFromCell:(NppToolbarButtonCell *)cell
{
	// doPopup's TrackPopupMenu at the button's bottom edge — Windows-style
	// owner-drawn dropdown (Phase 18).
	const NSPoint scr = [self _screenAnchorBelowView:cell];
	[NppMenuPopupController trackMenu:[self showSymbolMenu] atScreenTop:scr
	                       parentWindow:[self window] menuBarTitleRects:nil
	                    activeTitleIndex:NSNotFound slideToTitle:NULL];
}

- (void)chevronPopupFromCell:(NppToolbarChevronCell *)cell
{
	const NSPoint scr = [self _screenAnchorBelowView:cell];
	[NppMenuPopupController trackMenu:[self hiddenButtonsMenu] atScreenTop:scr
	                       parentWindow:[self window] menuBarTitleRects:nil
	                    activeTitleIndex:NSNotFound slideToTitle:NULL];
}

// Screen point at the view's bottom-left (the Windows popup anchor).
- (NSPoint)_screenAnchorBelowView:(NSView *)view
{
	const NSRect winR = [view convertRect:view.bounds toView:nil];
	return [[self window] convertPointToScreen:NSMakePoint(winR.origin.x, NSMaxY(winR))];
}

@end

// ---------------------------------------------------------------------------
// NppToolbarSeparatorCell — BTNS_SEP (etched 1px line), plain NSView twin.
// ---------------------------------------------------------------------------
@implementation NppToolbarSeparatorCell
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirtyRect
{
	const CGFloat h = self.bounds.size.height;
	const CGFloat x = round(self.bounds.size.width / 2);
	[metric::sepColor() setFill];
	NSRectFill(NSMakeRect(x, metric::kSepInset, 1, h - 2 * metric::kSepInset));
}
@end
