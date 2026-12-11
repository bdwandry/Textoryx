// NppStatusBarView.mm — see NppStatusBarView.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppStatusBarView.h"

#include <vector>

#include "NppCommon.h"   // string2wstring / wstring2string
#import "NppChromeAccessibility.h"
#import "NppDarkModeSupport.h" // nppDarkModeNSColor (Phase 55)
#include "NppDarkMode.h"       // isEnabled + the palette (Phase 55)

namespace {
// StatusBar.cpp:40 — default part width (the stretch slack of part 0).
constexpr CGFloat kDefaultPartWidth = 5.0;

// StatusBar.cpp:307 — the size-grip reservation (clientWidth - 20).
constexpr CGFloat kSizeGripZone = 20.0;

// Text left inset inside a part: the themed status bar insets the DrawText
// rect by the horizontal border + between border (SB_GETFIELDS borders).
constexpr CGFloat kTextInset = 4.0;

// Tier-3 metrics (PLATFORM_MAPPING.md): themed Win32 status bar height with
// the default GUI font; the Segoe UI 9pt reference maps to system 11pt.
constexpr CGFloat kBarHeight = 22.0;
constexpr CGFloat kFontSize  = 11.0;

// StatusBarSubclass:61-166 (Phase 55). The dark theme owns the whole strip:
// WM_ERASEBKGND fills getBackgroundBrush() (:63-70), each part divider takes the
// getEdgePen() Polyline (right-2, top+1)→(right-2, bottom-3) (:98, :113-119)
// plus a getCtrlBackgroundBrush() strip of borders.vertical at the part's right
// edge (:123, :157-161) and the text ink is getTextColor() (:125). The light
// theme lets the control paint itself (:64-67, :77-80); the port models that
// with the classic etched look — the same 1px line on a COLOR_BTNFACE strip.
inline BOOL barDark() { return NppDarkMode::isEnabled() ? YES : NO; }
inline NSColor *stripColor()
{
	return barDark() ? nppDarkModeNSColor(NppDarkMode::getBackgroundColor())
	                 : [NSColor colorWithSRGBRed:240/255.0 green:240/255.0 blue:240/255.0 alpha:1]; // COLOR_BTNFACE
}
inline NSColor *textColor()
{
	return barDark() ? nppDarkModeNSColor(NppDarkMode::getTextColor()) : NSColor.blackColor;
}
inline NSColor *dividerColor()
{
	return barDark() ? nppDarkModeNSColor(NppDarkMode::getEdgeColor())
	                 : [NSColor colorWithSRGBRed:0xBF/255.0 green:0xBF/255.0 blue:0xBF/255.0 alpha:1];
}
// :123 + :157-161 — the rcDivider fill. borders.vertical (SB_GETBORDERS) is the
// themed status bar's 1px border.
constexpr CGFloat kBorderVertical = 1.0;
inline NSColor *dividerFillColor()
{
	return nppDarkModeNSColor(NppDarkMode::getCtrlBackgroundColor());
}
} // namespace

@interface NppStatusBarView () <NppChromeAXProvider>
@end

@implementation NppStatusBarView
{
	std::vector<CGFloat> _partWidths;   // StatusBar::_partWidthArray
	std::vector<CGFloat> _parts;        // StatusBar::_parts (right edges)
	std::vector<std::wstring> _partTexts; // SB_SETTEXT per part
	NSMutableArray<NppChromeAXItem *> *_axChildren;   // the vended part elements
}

+ (CGFloat)barHeight      { return kBarHeight; }
+ (CGFloat)sizeGripZone   { return kSizeGripZone; }

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		_partWidths.assign(NppStatusPartCount, kDefaultPartWidth);
		_parts.assign(NppStatusPartCount, 0);
		_partTexts.assign(NppStatusPartCount, std::wstring());
		_axChildren = [NSMutableArray array];
		// Phase 79 — the reference's bar is STATUSCLASSNAME (StatusBar.cpp:231), so
		// Win32 vends ROLE_SYSTEM_STATUSBAR with one ROLE_SYSTEM_STATICTEXT per part,
		// named by the part's own text. macOS has no AXStatusBar role, so this is a
		// group that says "status bar" in its role description: the closest honest
		// equivalent, and the reason NppChromeAXItem can override the description.
		NppMakeChromeAXContainer(self, NSAccessibilityGroupRole, @"status bar");
		[self adjustPartsWithWidth:frameRect.size.width];
	}
	return self;
}

// Notepad_plus::init sets the non-default widths (Notepad_plus.cpp:509-513).
- (BOOL)setPartWidth:(CGFloat)width forPart:(NSInteger)part
{
	if (part < 0 || static_cast<size_t>(part) >= _partWidths.size())
		return NO;
	_partWidths[static_cast<size_t>(part)] = width;
	[self adjustPartsWithWidth:self.bounds.size.width];
	[self setNeedsDisplay:YES];
	return YES;
}

// StatusBar::adjustParts (StatusBar.cpp:303-317) — verbatim right-edge maths.
- (void)adjustPartsWithWidth:(CGFloat)clientWidth
{
	CGFloat nWidth = MAX(clientWidth - kSizeGripZone, 0);
	for (NSInteger i = static_cast<NSInteger>(_partWidths.size()) - 1; i >= 0; --i)
	{
		_parts[static_cast<size_t>(i)] = nWidth;
		nWidth -= _partWidths[static_cast<size_t>(i)];
	}
	[self setNeedsDisplay:YES];
}

- (void)setFrameSize:(NSSize)newSize
{
	[super setFrameSize:newSize];
	// Windows: WM_SIZE → _statusBar.adjustParts(rc.right) (NppBigSwitch.cpp:822).
	[self adjustPartsWithWidth:newSize.width];
}

// StatusBar::setText (StatusBar.cpp:320-333) — SB_SETTEXT per part.
- (BOOL)setPartText:(nullable NSString *)text forPart:(NSInteger)part
{
	if (part < 0 || static_cast<size_t>(part) >= _partTexts.size())
		return NO;
	_partTexts[static_cast<size_t>(part)] =
		text ? string2wstring(std::string([text UTF8String])) : std::wstring();

	[self setNeedsDisplay:YES];
	return YES;
}

- (NSString *)partTextForPart:(NSInteger)part
{
	if (part < 0 || static_cast<size_t>(part) >= _partTexts.size())
		return nil;
	const std::wstring &w = _partTexts[static_cast<size_t>(part)];
	if (w.empty())
		return @"";
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

- (CGFloat)partRightEdgeForPart:(NSInteger)part
{
	if (part < 0 || static_cast<size_t>(part) >= _parts.size())
		return 0;
	return _parts[static_cast<size_t>(part)];
}

// SB_GETRECT (StatusBar.cpp:107) — the part rect spans the previous part's
// right edge up to this part's right edge (part 0 starts at x = 0).
- (NSRect)partRectForPart:(NSInteger)part
{
	if (part < 0 || static_cast<size_t>(part) >= _parts.size())
		return NSZeroRect;
	const CGFloat right = _parts[static_cast<size_t>(part)];
	const CGFloat left = (part == 0) ? 0 : _parts[static_cast<size_t>(part) - 1];
	return NSMakeRect(left, 0, right - left, self.bounds.size.height);
}

// The NM_* dwItemSpec hit test. Beyond the last part's right edge is the
// size-grip zone (no dwItemSpec) → -1.
- (NSInteger)partAtPoint:(NSPoint)point
{
	const CGFloat h = self.bounds.size.height;
	if (point.y < 0 || point.y > h)
		return -1;
	for (NSInteger i = 0; i < static_cast<NSInteger>(_parts.size()); ++i)
	{
		if (point.x < _parts[static_cast<size_t>(i)])
			return i;
	}
	return -1;
}

- (BOOL)isFlipped { return NO; }

- (void)drawRect:(NSRect)dirtyRect
{
	const CGFloat h = self.bounds.size.height;

	// Flat COLOR_BTNFACE strip (Win32 status bar background).
	[stripColor() setFill];
	NSRectFill(self.bounds);

	static NSFont *font = [NSFont systemFontOfSize:kFontSize];
	NSDictionary *attrs = @{ NSFontAttributeName : font, NSForegroundColorAttributeName : textColor() };

	for (NSInteger i = 0; i < static_cast<NSInteger>(_parts.size()); ++i)
	{
		const NSRect r = [self partRectForPart:i];
		if (r.size.width <= 0)
			continue;

		// SB_GETTEXT + DrawText(DT_SINGLELINE | DT_VCENTER | DT_LEFT).
		const std::wstring &w = _partTexts[static_cast<size_t>(i)];
		if (!w.empty())
		{
			NSString *s = [NSString stringWithUTF8String:wstring2string(w).c_str()];
			const NSSize sz = [s sizeWithAttributes:attrs];
			const NSPoint p = NSMakePoint(r.origin.x + kTextInset, (h - sz.height) / 2.0);

			// DrawText clips to the rect it is handed, and the reference hands it
			// the part rect with borders.between added to the left and
			// borders.vertical taken off the right (StatusBar.cpp:125-128, :156) —
			// so a part whose text is longer than its field is cut at the field's
			// right edge and never paints over the next part's text. The usual way
			// to see this is a plugin writing a long string to
			// STATUSBAR_DOC_TYPE (docs/PLUGIN_MIGRATION.md §11): the reference
			// truncates it, so the port clips it the same way. A part too narrow
			// to hold any text draws none, but its divider still draws.
			const CGFloat clipWidth = r.size.width - kTextInset - kBorderVertical;
			if (clipWidth > 0)
			{
				[NSGraphicsContext saveGraphicsState];
				NSRectClip(NSMakeRect(r.origin.x + kTextInset, 0, clipWidth, h));
				[s drawAtPoint:p withAttributes:attrs];
				[NSGraphicsContext restoreGraphicsState];
			}
		}

		// Part divider — the StatusBarSubclass Polyline at right - 2 spanning
		// the vertical borders (StatusBar.cpp:115-119). The last part's right
		// edge meets the size-grip zone, so it is not drawn. The reference's own
		// guard is the _partWidthArray test (:112, "to not apply on status bar in
		// find dialog"): only the main window's bar sets non-default widths, and
		// this view IS that bar.
		if (i < static_cast<NSInteger>(_parts.size()) - 1)
		{
			const CGFloat dx = NSMaxX(r) - 2.0;
			[dividerColor() setStroke];
			NSBezierPath *line = [NSBezierPath bezierPath];
			[line moveToPoint:NSMakePoint(dx, 1)];
			[line lineToPoint:NSMakePoint(dx, h - 3)];
			[line setLineWidth:1.0];
			[line stroke];

			// rcDivider — the last borders.vertical pixels of the part, filled
			// with getCtrlBackgroundBrush(). Dark mode only, and the reference
			// skips it for the last part of a SBARS_SIZEGRIP bar (:157); the
			// condition above already excludes the last part. The themed
			// SP_GRIPPER DrawThemeBackground (:164-173) is Tier-1 dropped — macOS
			// windows resize from any edge and the port only reserves
			// kSizeGripZone for the reference's part arithmetic.
			if (barDark())
			{
				[dividerFillColor() setFill];
				NSRectFill(NSMakeRect(NSMaxX(r) - kBorderVertical, r.origin.y,
				                      kBorderVertical, r.size.height));
			}
		}
	}
}

// ---- Mouse (NM_DBLCLK / NM_RCLICK) -----------------------------------------
- (void)mouseUp:(NSEvent *)event
{
	if ([event clickCount] < 2)
		return;
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const NSInteger part = [self partAtPoint:p];
	if (part != -1)
		[_delegate statusBarView:self doubleClickedPart:part];
}

- (void)rightMouseUp:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const NSInteger part = [self partAtPoint:p];
	if (part != -1)
		[_delegate statusBarView:self rightClickedPart:part];
}

// ---------------------------------------------------------------------------
// Phase 79 — accessibility (see NppChromeAccessibility.h)
// ---------------------------------------------------------------------------
// One AXStaticText per part, holding the part's own text. Measured against a real
// NSTextField label: the string lives in **AXValue** and AXTitle is empty, so that
// is how the parts vend it — a status part is information being read, not a control
// being named. The size-grip zone is not a part and is not reported, which is also
// what the reference does (StatusBar.cpp:307 reserves it outside _parts).

- (NSUInteger)chromeAccessibleItemCount
{
	return NppStatusPartCount;
}

- (NSAccessibilityRole)chromeAccessibleRoleForItem:(NSUInteger)item
{
	return NSAccessibilityStaticTextRole;
}

- (NSString *)chromeAccessibleTitleForItem:(NSUInteger)item
{
	return nil;   // the text is the value, the way a real label vends it
}

- (id)chromeAccessibleValueForItem:(NSUInteger)item
{
	return [self partTextForPart:(NSInteger)item];
}

- (NSRect)chromeAccessibleFrameForItem:(NSUInteger)item
{
	return [self partRectForPart:(NSInteger)item];
}

- (BOOL)chromeAccessibleIsEnabledForItem:(NSUInteger)item
{
	return YES;
}

// Nothing to press, and — because the bar answers neither capability question — the
// parts advertise no AX actions at all, which is exactly what a real NSTextField
// label does (measured: actions "-"). The reference agrees: its status-bar parts are
// ROLE_SYSTEM_STATICTEXT with no default action, and their mouse affordance is
// NM_DBLCLK (each part's own double-click handler), which is not what a screen
// reader's "press" means.
- (BOOL)performChromeAccessiblePressForItem:(NSUInteger)item
{
	return NO;
}

- (NSString *)chromeAccessibleIdentifierForItem:(NSUInteger)item
{
	return [NSString stringWithFormat:@"statusbar:%lu", (unsigned long)item];
}

// The same two answers, readable without an AX client.
- (NSUInteger)accessibleItemCount
{
	return [self chromeAccessibleItemCount];
}

- (NSString *)accessibleValueForItem:(NSUInteger)item
{
	id v = [self chromeAccessibleValueForItem:item];
	return [v isKindOfClass:[NSString class]] ? v : nil;
}

- (NSArray *)accessibilityChildren
{
	NppSyncChromeAXChildren(_axChildren, self, [self chromeAccessibleItemCount]);
	return _axChildren;
}

@end
