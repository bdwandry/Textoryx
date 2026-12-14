// NppMenuBarView.mm — see NppMenuBarView.h.
//
// Light Windows menu bar (the factory scheme, measured from the reference):
// white strip, black labels with the rc mnemonic underlines, the active title
// in the blue system-highlight box (#4F94F3, white text), and the three
// right-aligned shortcuts the reference appends after "?" — "＋" (New),
// "▼" (open-documents drop list), "✕" (Close).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppMenuBarView.h"

#import "NppChromeAccessibility.h"
#import "NppMenuMnemonics.h"
#import "NppMenuPopupController.h"
#import "menuCmdID.h"

#import <vector>

// Windows menu bar geometry (96-dpi, measured from the live reference):
// the first title starts at the window's left edge, every title cell is
// the label plus 7px padding per side, cells contiguous (no gaps). The
// three right shortcuts are 23px-wide cells flush against the right edge.
static const CGFloat kLeftPad = 0.0;    // left edge inset of the first title
static const CGFloat kItemPad = 7.0;    // padding on each side of a label
static const CGFloat kGap = 0.0;        // gap between adjacent titles
static const CGFloat kShortW = 23.0;    // right-shortcut cell width (ref pitch 23)
static const CGFloat kShortMg = 0.0;    // right-shortcut block right margin

// The rc right shortcuts (Notepad_plus.rc, after the "&?" POPUP).
static NSString *const kShortGlyphs[3] = { @"＋", @"▼", @"✕" };

// Shortcut ids returned by _shortcutAtPoint (index into kShortGlyphs).
static const NSInteger kShortNew = 0, kShortDrop = 1, kShortClose = 2;

// Phase 79 — the key codes the bar answers, by number rather than by character:
// the arrow keys and Return have no character worth matching, and a character
// test would also fire on a composed ⌥-sequence typed into the editor.
enum {
	kKeyLeft = 123, kKeyRight = 124, kKeyDown = 125, kKeyUp = 126,
	kKeyReturn = 36, kKeyEnter = 76, kKeyEscape = 53, kKeyF2 = 120,
};

@interface NppMenuBarView () <NppChromeAXProvider>
@end

@implementation NppMenuBarView
{
	std::vector<NSRect> _titleRects;     // cached, in this (flipped) view space
	std::vector<NSRect> _shortcutRects;  // ＋ ▼ ✕, right-aligned
	NSUInteger _activeIndex;             // highlighted title (NSNotFound = none)
	NSInteger _activeShortcut;           // highlighted shortcut (NSNotFound = none)
	BOOL _popUpInProgress;               // guards the slide-along re-entrancy
	BOOL _rightShortcutsHidden;          // NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS

	// Phase 79 — keyboard focus, kept apart from _activeIndex on purpose: Windows
	// distinguishes "this title holds the keyboard" from "this title's menu is
	// open", and after a menu closes the bar keeps the keyboard on the same title
	// so the next press of Right opens the neighbour.
	NSInteger _focusIndex;                 // NSNotFound = the bar is not focused
	NSMutableArray<NSArray<NSNumber *> *> *_highlightedWhileOpen;
	NSResponder *_Nullable _previousFirstResponder;   // what Escape gives it back to
	id _Nullable _focusShortcutMonitor;    // the Ctrl+F2 local monitor, per window
	NSMutableArray<NppChromeAXItem *> *_axChildren;  // vended, never copied away

	// Phase 79 — the strings this bar has actually drawn, in item order. -drawRect:
	// appends as it draws and -drawnItemTitles hands them to qa/phase79's dump, which
	// puts them next to the titles the Accessibility API vends. The two come from
	// different code paths (drawing reads the rects and the glyph table as it paints;
	// the provider answers from the item index), so the comparison the harness makes
	// is between two independent answers and not the same line twice.
	NSMutableArray<NSString *> *_drawnItemTitles;
}

@synthesize titles = _titles;

+ (CGFloat)barHeight { return 18.0; }   // ref: 58..93 @2x = 18 pt

- (instancetype)initWithTitles:(NSArray<NSString *> *)titles
{
	self = [super initWithFrame:NSMakeRect(0, 0, 10, [NppMenuBarView barHeight])];
	if (self)
	{
		_titles = [titles copy];
		_highlightedWhileOpen = [NSMutableArray array];
		_activeIndex = NSNotFound;
		_activeShortcut = NSNotFound;
		_focusIndex = NSNotFound;
		_axChildren = [NSMutableArray array];
		self.wantsLayer = YES;
		// Phase 79: the strip is a menu bar to a screen reader, and it is the
		// items inside it that get read — the same shape Win32 builds for free.
		NppMakeChromeAXContainer(self, NSAccessibilityMenuBarRole, nil);
	}
	return self;
}

// The bar starts answering for itself as soon as it has a window and stops when it
// loses one. The Ctrl+F2 monitor is window-local on purpose: the key belongs to the
// window that owns this bar, and a global monitor would steal it from every other
// window the application has (a dialog would stop closing, the editor would stop
// typing).
- (void)viewDidMoveToWindow
{
	[super viewDidMoveToWindow];

	if (_focusShortcutMonitor)
	{
		[NSEvent removeMonitor:_focusShortcutMonitor];
		_focusShortcutMonitor = nil;
	}
	if (![self window])
		return;

	__weak NppMenuBarView *selfWeak = self;
	_focusShortcutMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
		handler:^NSEvent *(NSEvent *event) {
			// Ctrl+F2 is macOS's own "Move focus to the menu bar". This application
			// has no system menu bar (NSApp.mainMenu is never set — the bar lives in
			// the window), so the key is unclaimed and the intent is exactly ours.
			if (event.keyCode != kKeyF2
			    || (event.modifierFlags & (NSEventModifierFlagControl | NSEventModifierFlagShift
			                               | NSEventModifierFlagOption | NSEventModifierFlagCommand))
			       != NSEventModifierFlagControl)
				return event;
			NppMenuBarView *v = selfWeak;
			if (!v || v.window != NSApp.keyWindow)
				return event;
			(void)[v focusFromKeyboard];
			return nil;   // consumed: nothing below may see Ctrl+F2
		}];
}

- (BOOL)isFlipped { return YES; }   // top-left origin: matches a top bar + dropdown

- (void)layout
{
	[super layout];
	[self _computeTitleRects];
}

+ (NSFont *)barFont { return [NSFont systemFontOfSize:12]; }   // = the dropdown menuFont

- (void)_computeTitleRects
{
	_titleRects.clear();
	_shortcutRects.clear();
	const NSFont *font = [NppMenuBarView barFont];
	CGFloat x = kLeftPad;
	const CGFloat h = self.bounds.size.height;
	for (NSString *t in _titles)
	{
		const CGFloat w = ceil([t sizeWithAttributes:@{NSFontAttributeName: font}].width) + 2 * kItemPad;
		_titleRects.push_back(NSMakeRect(x, 0, w, h));
		x += w + kGap;
	}

	// Right shortcuts ＋ ▼ ✕, right to left from the strip's right edge
	// (reference: ~23px pitch, ✕ ~8px from the right border). NPPM_INTERNAL_
	// HIDEMENURIGHTSHORTCUTS drops the three menu items, so no rect is computed
	// for them at all: nothing to paint and nothing to hit.
	CGFloat sx = self.bounds.size.width - kShortMg;
	if (!_rightShortcutsHidden)
	{
		for (int i = 2; i >= 0; --i)
		{
			_shortcutRects.insert(_shortcutRects.begin(), NSMakeRect(sx - kShortW, 0, kShortW, h));
			sx -= kShortW;
		}
	}
}

- (BOOL)rightShortcutsHidden { return _rightShortcutsHidden; }

// Phase 79 — the strings -drawRect: painted, in item order (titles, then the drawn
// right shortcuts). qa/phase79's dump sets this beside the titles the Accessibility
// API vends: an empty or short list means the bar has not drawn since the last
// invalidate, which the harness treats as a failure rather than as agreement.
- (NSArray<NSString *> *)drawnItemTitles
{
	return [_drawnItemTitles copy] ?: @[];
}

- (void)setRightShortcutsHidden:(BOOL)hidden
{
	if (_rightShortcutsHidden == hidden)
		return;
	_rightShortcutsHidden = hidden;
	_activeShortcut = NSNotFound;
	[self _computeTitleRects];
	[self setNeedsDisplay:YES];
}

- (NSUInteger)_indexAtPoint:(NSPoint)p
{
	for (size_t i = 0; i < _titleRects.size(); ++i)
	{
		if (NSMouseInRect(p, _titleRects[i], NO))
			return i;
	}
	// Also treat the empty strip between the last title and the right
	// shortcuts as belonging to the last title so the bar feels like one
	// continuous control (Windows behaviour). The shortcuts win their own
	// rects (checked before this by the mouse handler).
	if (!_titleRects.empty() && p.y >= 0 && p.y <= self.bounds.size.height &&
	    !_shortcutRects.empty() && p.x < _shortcutRects.front().origin.x)
		return _titleRects.size() - 1;
	return NSNotFound;
}

- (NSInteger)_shortcutAtPoint:(NSPoint)p
{
	for (size_t i = 0; i < _shortcutRects.size(); ++i)
		if (NSMouseInRect(p, _shortcutRects[i], NO))
			return (NSInteger)i;
	return NSNotFound;
}

// Is the keyboard focus on right-shortcut `which`? The focus index counts the
// titles first, so a shortcut's item number is titles.count + which.
- (BOOL)_focusIndexForShortcut:(NSInteger)which
{
	return _focusIndex != NSNotFound &&
	       _focusIndex == (NSInteger)_titles.count + which;
}

// ---------------------------------------------------------------------------
// Drawing — the Windows menu bar look, on the shared light-menu palette so
// the strip and the owner-drawn dropdowns (NppMenuPopupController) match.
// ---------------------------------------------------------------------------
- (void)drawRect:(NSRect)dirtyRect
{
	[[NppMenuPopupController colorBackground] setFill];
	NSRectFill(self.bounds);

	NSFont *font = [NppMenuPopupController menuFont];
	const NSArray<NSNumber *> *mn = nppMenuBarMnemonicIndices();

	// Phase 79 — record what is painted, in item order, for the dump described at the
	// ivar. Started here because a partial draw (an expose of one title) must not be
	// mistaken for the whole bar: the harness treats a short list as "not drawn".
	_drawnItemTitles = [NSMutableArray array];

	// Phase 90 — the set of banded titles is decided once, by
	// -highlightedTitleIndexes below, and the loop only asks it. One rule with two
	// callers means the picture and the answer a harness reads cannot drift apart.
	NSArray<NSNumber *> *bandSet = [self highlightedTitleIndexes];

	for (size_t i = 0; i < _titles.count; ++i)
	{
		const NSRect r = _titleRects[i];
		// Phase 79: the keyboard-focused title is drawn exactly like the
		// mouse-active one — Windows draws its keyboard-active menu-bar item with
		// the same system-highlight box, so the two states must not look different.
		const BOOL banded = [bandSet containsObject:@(i)];
		if (banded)
		{
			// Windows system-highlight box behind the active title
			// (full bar height, blue, white label).
			[[NppMenuPopupController colorTitleBox] setFill];
			NSRectFill(r);
		}

		const NSAttributedString *s = [NppMenuPopupController
			mnemonicString:_titles[i]
			index:(i < mn.count ? (NSInteger)mn[i].integerValue : -1)
			font:font
			color:banded ? [NppMenuPopupController colorTitleBoxText]
			             : [NppMenuPopupController colorText]];
		const NSSize sz = [s size];
		[s drawAtPoint:NSMakePoint(NSMidX(r) - sz.width / 2.0, NSMidY(r) - sz.height / 2.0)];
		[_drawnItemTitles addObject:(s.string ?: @"")];
	}

	// Right shortcuts ＋ ▼ ✕ (reference draws them as plain menu-bar items).
	for (size_t i = 0; i < _shortcutRects.size(); ++i)
	{
		const NSRect r = _shortcutRects[i];
		const BOOL active = (NSInteger)i == _activeShortcut;
		const BOOL focused = !active && [self _focusIndexForShortcut:(NSInteger)i];
		if (active || focused)
		{
			[[NppMenuPopupController colorTitleBox] setFill];
			NSRectFill(r);
		}
		const NSAttributedString *s = [NppMenuPopupController
			mnemonicString:kShortGlyphs[i]
			index:-1
			font:font
			color:(active || focused) ? [NppMenuPopupController colorTitleBoxText]
			                          : [NppMenuPopupController colorText]];
		const NSSize sz = [s size];
		[s drawAtPoint:NSMakePoint(NSMidX(r) - sz.width / 2.0, NSMidY(r) - sz.height / 2.0)];
		[_drawnItemTitles addObject:(s.string ?: @"")];
	}
	// No bottom border: the reference strip meets the toolbar band directly
	// (white on #F5F5F5, no line).
}

// The titles carrying a system-highlight box right now: the active (mouse) title
// or the focused (keyboard) one. Phase 79 decided the two are drawn identically —
// Windows draws its keyboard-active menu-bar item with the same system-highlight
// box — and Phase 90 is the lesson that follows from that: let one title be active
// while a different one is focused and the bar paints two boxes, one of them on a
// menu the user never touched. So the pair is resolved here, at the one place both
// are read, and -drawRect: asks this instead of re-deriving it.
//
// Titles only; the right shortcuts ＋ ▼ ✕ keep their own two states, drawn the
// same way from _activeShortcut and -_focusIndexForShortcut:.
- (NSArray<NSNumber *> *)highlightedTitleIndexes
{
	NSMutableArray<NSNumber *> *out = [NSMutableArray array];
	for (NSUInteger i = 0; i < _titles.count; ++i)
		if (i == _activeIndex || (NSInteger)i == _focusIndex)
			[out addObject:@(i)];
	return out;
}

- (NSArray<NSArray<NSNumber *> *> *)highlightedTitleIndexesWhileOpen
{
	return [_highlightedWhileOpen copy] ?: @[];
}

// ---------------------------------------------------------------------------
// Tracking
// ---------------------------------------------------------------------------
- (void)mouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const NSInteger sc = [self _shortcutAtPoint:p];
	if (sc != NSNotFound)
	{
		[self _invokeShortcut:sc];
		return;
	}
	const NSUInteger idx = [self _indexAtPoint:p];
	if (idx != NSNotFound)
		[self _trackFromIndex:idx];
}

- (void)openMenuAtIndex:(NSUInteger)index
{
	if (index < _titles.count)
		[self _trackFromIndex:index];
}

// Phase 95 — where a title actually is, in screen coordinates, for the harness that
// has to put a REAL pointer on it. The bar owns these rects: -_computeTitleRects
// builds them, -drawRect: paints them and -_indexAtPoint: hit-tests them, so a
// harness that measured its own idea of where "Language" sits would be clicking a
// picture of the bar rather than the bar. An index past the end answers NSZeroRect
// rather than reading past the vector.
- (NSRect)titleScreenRectAtIndex:(NSUInteger)index
{
	if (index >= _titleRects.size())
		return NSZeroRect;
	NSRect r = _titleRects[index];
	r = [self convertRect:r toView:nil];
	return self.window ? [self.window convertRectToScreen:r] : r;
}

// Win32 mnemonic consumption for a menu title: "&&" is a literal '&', a single
// '&' marks the access key and is dropped from the drawn text (the reference's
// ModifyMenu stores the raw name and the system draws the underline; the bar
// draws the underline from the generated index table instead, so only the '&'
// characters themselves are consumed here). Shared with the dispatcher (header).
NSString *NppConsumeMenuMnemonics(NSString *raw)
{
	NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
	for (NSUInteger i = 0; i < raw.length; ++i)
	{
		const unichar ch = [raw characterAtIndex:i];
		if (ch == '&')
		{
			if (i + 1 < raw.length && [raw characterAtIndex:i + 1] == '&')
			{
				[out appendString:@"&"];
				++i;
			}
			// a single '&' is the access-key marker: dropped
		}
		else
		{
			[out appendFormat:@"%C", ch];
		}
	}
	return out;
}

- (void)setTitleAtIndex:(NSUInteger)index title:(NSString *)rawTitle
{
	if (index >= _titles.count || rawTitle == nil)
		return;   // ModifyMenu on a missing position fails silently

	// titles is a copy property (immutable array): rebuild it with the one
	// slot replaced, then re-measure the strip (widths depend on the text).
	NSMutableArray<NSString *> *next = [_titles mutableCopy];
	next[index] = NppConsumeMenuMnemonics(rawTitle);
	_titles = [next copy];
	[self _computeTitleRects];
	[self setNeedsDisplay:YES];
}

// "＋" -> IDM_FILE_NEW, "✕" -> IDM_FILE_CLOSE (the rc wires them straight to
// those commands), "▼" -> TrackPopupMenu of the open-documents drop list
// anchored at the item's bottom-left.
- (void)_invokeShortcut:(NSInteger)which
{
	if (which == kShortDrop)
	{
		NSMenu *menu = [_delegate respondsToSelector:@selector(dropListMenuForMenuBarView:)]
		               ? [_delegate dropListMenuForMenuBarView:self] : nil;
		if (!menu || menu.numberOfItems == 0)
			return;

		_activeShortcut = kShortDrop;
		[self setNeedsDisplay:YES];
		[[self window] display];

		const NSRect r = _shortcutRects[(size_t)kShortDrop];
		const NSPoint scr = [[self window] convertPointToScreen:
			[self convertPoint:NSMakePoint(r.origin.x, NSMaxY(r)) toView:nil]];
		[NppMenuPopupController trackMenu:menu atScreenTop:scr
		                     parentWindow:[self window]
		                menuBarTitleRects:nil
		                 activeTitleIndex:NSNotFound slideToTitle:NULL];

		_activeShortcut = NSNotFound;
		[self setNeedsDisplay:YES];
		return;
	}

	if (which == kShortNew || which == kShortClose)
	{
		if ([_delegate respondsToSelector:@selector(menuBarView:didInvokeCommand:)])
		{
			[_delegate menuBarView:self
			      didInvokeCommand:(which == kShortNew ? (NSInteger)IDM_FILE_NEW
			                                           : (NSInteger)IDM_FILE_CLOSE)];
		}
	}
}

// The slide-along loop: open the Windows-style dropdown for `startIndex`
// through the NppMenuPopupController (owner-drawn — user decision 2026-11-20),
// and reopen at the neighbour title when the pointer (or Left/Right) slides
// there (Windows menu-bar behaviour). Exits on a normal dismiss.
- (void)_trackFromIndex:(NSUInteger)startIndex
{
	if (_popUpInProgress)
		return;
	_popUpInProgress = YES;
	[_highlightedWhileOpen removeAllObjects];   // Phase 90: this session only

	NSUInteger idx = startIndex;
	while (idx != NSNotFound && idx < _titles.count)
	{
		_activeIndex = idx;
		[self setNeedsDisplay:YES];
		[[self window] display];
		// Phase 90 — the record described at the header. The bar is layer-backed,
		// so whether -drawRect: has run by now is not something to rely on; this
		// reads the same rule the painter reads, at the moment the painter has
		// been told to apply it.
		[_highlightedWhileOpen addObject:[self highlightedTitleIndexes]];

		NSMenu *menu = [_delegate menuBarView:self menuForIndex:idx];
		if (!menu || menu.numberOfItems == 0)
		{
			// Empty menu (a later phase builds it): Windows still shows the
			// pressed title, but with no items there is nothing to track.
			break;
		}

		// Anchor: the dropdown's top-left sits at the title's bottom-left —
		// Windows flushes the popup against the menu-bar bottom edge.
		const NSRect r = _titleRects[idx];
		const NSPoint scr = [[self window] convertPointToScreen:
			[self convertPoint:NSMakePoint(r.origin.x, NSMaxY(r)) toView:nil]];

		NSMutableArray<NSValue *> *rects = [NSMutableArray array];
		for (size_t i = 0; i < _titleRects.size(); ++i)
			[rects addObject:[NSValue valueWithRect:[[self window] convertRectToScreen:
				[self convertRect:_titleRects[i] toView:nil]]]];

		NSInteger slide = NSNotFound;
		const NppMenuPopupResult res = [NppMenuPopupController trackMenu:menu
		                                                     atScreenTop:scr
		                                                    parentWindow:[self window]
		                                               menuBarTitleRects:rects
		                                                activeTitleIndex:(NSInteger)idx
		                                                     slideToTitle:&slide];
		if (res == NppMenuPopupSlide && slide >= 0 && slide < (NSInteger)_titles.count
		    && slide != (NSInteger)idx)
		{
			idx = (NSUInteger)slide;
			continue;
		}
		break;
	}

	_activeIndex = NSNotFound;
	[self setNeedsDisplay:YES];
	_popUpInProgress = NO;
}

// ---------------------------------------------------------------------------
// Phase 79 — keyboard focus (Windows: Alt/F10 put the keyboard on the menu bar;
// the port's route is macOS's own Ctrl+F2 "Move focus to the menu bar", see the
// header). Focus is drawn the same way Windows draws the active title — the
// system-highlight box — because that is what the reference draws when its menu
// bar holds the keyboard, and the box already exists for the mouse case.
// ---------------------------------------------------------------------------

- (BOOL)acceptsFirstResponder { return YES; }

// The bar is focusable by click too (Windows: clicking a title then pressing
// Escape leaves the keyboard on the bar, not in the document).
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (NSInteger)focusedItemIndex { return _focusIndex; }

- (BOOL)becomeFirstResponder
{
	if (_focusIndex == NSNotFound && !_titles.count)
		return NO;                       // nothing to focus on
	// Phase 90 — becoming the first responder is NOT the same event as "the
	// keyboard asked for the menu bar", and treating it as one was the stray File
	// box the user reported on 2026-12-13. AppKit hands first-responder status to
	// whatever view a click lands on, and this bar accepts it on purpose (Windows'
	// menu bar keeps the keyboard after a click, which is what -releaseFocus hands
	// back), so the statement that used to live here put the keyboard box on title
	// 0 — File — while the title actually clicked was drawn active next to it. Two
	// blue boxes, one of them on a menu nobody touched, and the stray one survived
	// the dropdown closing because nothing ever cleared it. The reference has ONE
	// menu-active item and it is the item the user is on, so becoming the
	// responder invents no box. The keyboard route does, and it is the one that
	// says so: -focusFromKeyboard (the port's Ctrl+F2 for the reference's Alt and
	// F10) and the arrow keys, which reach index 0 through -_clampedFocus.
	[self setNeedsDisplay:YES];
	return YES;
}

- (BOOL)resignFirstResponder
{
	_focusIndex = NSNotFound;
	[self setNeedsDisplay:YES];
	return YES;
}

- (BOOL)focusFromKeyboard
{
	NSWindow *w = [self window];
	if (!w || !_titles.count)
		return NO;

	// Remember who had the keyboard, so Escape can give it back (Windows: Esc
	// leaves the menu bar and the document is writable again). The window itself
	// is AppKit's placeholder responder, and `self` is what we become a moment
	// later, so neither is worth remembering — the previous real responder, if any,
	// is kept instead.
	const id next = w.firstResponder;
	if (next && next != w && next != self)
		_previousFirstResponder = next;

	if (![w makeFirstResponder:self])
		return NO;
	if (_focusIndex == NSNotFound)
		_focusIndex = 0;
	[self setNeedsDisplay:YES];
	return YES;
}

// Every item the bar has: the titles in draw order, then the drawn right
// shortcuts. Hidden shortcuts have no rect and therefore no item, which is the
// same fact the reference reports when NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS
// removes the three menu items: the menu bar has three items fewer.
- (NSInteger)_itemCount
{
	return (NSInteger)_titles.count + (NSInteger)_shortcutRects.size();
}

- (NSInteger)_clampedFocus
{
	const NSInteger n = [self _itemCount];
	if (n <= 0)
		return NSNotFound;
	if (_focusIndex == NSNotFound || _focusIndex >= n)
		_focusIndex = 0;
	return _focusIndex;
}

// Windows' Left on the menu bar. Wraps at both ends (the reference wraps from
// "File" to the last item and back).
- (NSInteger)focusPreviousItem
{
	const NSInteger n = [self _itemCount];
	if (n <= 0)
		return NSNotFound;
	[self _clampedFocus];
	_focusIndex = (_focusIndex - 1 + n) % n;
	[self setNeedsDisplay:YES];
	return _focusIndex;
}

- (NSInteger)focusNextItem
{
	const NSInteger n = [self _itemCount];
	if (n <= 0)
		return NSNotFound;
	[self _clampedFocus];
	_focusIndex = (_focusIndex + 1) % n;
	[self setNeedsDisplay:YES];
	return _focusIndex;
}

// Down / Return on the focused item: the same thing a click on it does — a
// title opens its dropdown through the shared tracking loop, ＋ and ✕ send their
// command, ▼ opens the drop list. The tracking loop is modal, so this returns
// once the dropdown has closed; the focus stays on the item, as in Windows.
- (BOOL)openFocusedItem
{
	const NSInteger n = [self _itemCount];
	if (n <= 0)
		return NO;
	const NSInteger i = [self _clampedFocus];

	if (i < (NSInteger)_titles.count)
	{
		[self _trackFromIndex:(NSUInteger)i];
		return YES;
	}
	[self _invokeShortcut:i - (NSInteger)_titles.count];
	return YES;
}

- (void)releaseFocus
{
	_focusIndex = NSNotFound;
	[self setNeedsDisplay:YES];

	NSWindow *w = [self window];
	if (!w || w.firstResponder != self)
		return;

	// Escape's target: whoever had the keyboard before the bar. If that view is
	// gone (its window closed, the editor was swapped), fall back to the bar's own
	// next key view and then to the window, which is what clicking outside a
	// focused control does.
	id target = _previousFirstResponder;
	if (![target isKindOfClass:[NSView class]] || [(NSView *)target window] != w)
		target = [self nextKeyView];
	if (![target isKindOfClass:[NSView class]] || [(NSView *)target window] != w)
		target = nil;
	_previousFirstResponder = nil;
	[w makeFirstResponder:target];
}

- (void)keyDown:(NSEvent *)event
{
	// Only the bar's own keys are consumed while it holds the keyboard; anything
	// else goes to super, which beeps and lets the window try key equivalents —
	// so ⌘-shortcuts keep working with the bar focused, exactly as they do in
	// Windows when its menu bar is active.
	switch (event.keyCode)
	{
		case kKeyLeft:
			[self focusPreviousItem];
			return;
		case kKeyRight:
			[self focusNextItem];
			return;
		case kKeyDown:
		case kKeyReturn:
		case kKeyEnter:
			if ([self openFocusedItem])
				return;
			break;
		case kKeyEscape:
			[self releaseFocus];
			return;
		case kKeyUp:
			// Windows: Up from the menu bar with no dropdown open does nothing.
			// Consumed rather than passed on, so it does not also move the
			// editor's caret through the responder chain.
			return;
		default:
			break;
	}
	[super keyDown:event];
}

// ---------------------------------------------------------------------------
// Phase 79 — the accessibility surface (see NppChromeAccessibility.h)
// ---------------------------------------------------------------------------
// The reference's menu bar is ROLE_SYSTEM_MENUBAR with one ROLE_SYSTEM_MENUITEM
// per title, built by Win32 from the menu it was given. The port draws the bar,
// so it answers the questions itself; the answers are the drawn strings and the
// live rects, in the same order.

- (NSUInteger)chromeAccessibleItemCount
{
	return (NSUInteger)[self _itemCount];
}

- (NSAccessibilityRole)chromeAccessibleRoleForItem:(NSUInteger)item
{
	return NSAccessibilityMenuBarItemRole;
}

- (NSString *)chromeAccessibleTitleForItem:(NSUInteger)item
{
	if (item < _titles.count)
		return _titles[item];
	const NSInteger sc = (NSInteger)item - (NSInteger)_titles.count;
	if (sc >= 0 && sc < (NSInteger)_shortcutRects.size())
		return kShortGlyphs[sc];    // the reference's own item text (rc:1366-1371)
	return nil;
}

- (id)chromeAccessibleValueForItem:(NSUInteger)item
{
	// A menu bar item has no value on either platform. The focused flag is not a
	// value: it is AXFocused, which AppKit derives from first responder.
	return nil;
}

- (NSRect)chromeAccessibleFrameForItem:(NSUInteger)item
{
	if (item < _titles.count)
		return _titleRects[item];
	const NSInteger sc = (NSInteger)item - (NSInteger)_titles.count;
	return (sc >= 0 && sc < (NSInteger)_shortcutRects.size()) ? _shortcutRects[(size_t)sc]
	                                   : NSMakeRect(0, 0, 0, 0);
}

- (BOOL)chromeAccessibleIsEnabledForItem:(NSUInteger)item
{
	// Everything the bar draws is live on both platforms: the reference's three
	// right shortcuts are plain MENUITEMs with no GRAYED flag (rc:1366-1371), and
	// a title whose command happens to be disabled still opens its dropdown — the
	// items inside are the ones that grey out. So the item is enabled; whether
	// pressing it does anything is the command's own validation, which the
	// dropdown shows.
	return YES;
}

- (BOOL)performChromeAccessiblePressForItem:(NSUInteger)item
{
	if (item < _titles.count)
	{
		[self _trackFromIndex:item];
		return YES;
	}
	const NSInteger sc = (NSInteger)item - (NSInteger)_titles.count;
	if (sc < 0 || sc >= (NSInteger)_shortcutRects.size())
		return NO;
	[self _invokeShortcut:sc];
	return YES;
}

- (NSString *)chromeAccessibleIdentifierForItem:(NSUInteger)item
{
	return [NSString stringWithFormat:@"menubar:%lu", (unsigned long)item];
}

// Every item the bar draws reacts to a press, including the two command shortcuts:
// the reference's "＋"/"✕" are ordinary MENUITEMs and always send their command
// (whether the command does anything is its own validation, shown in the dropdown).
- (BOOL)chromeAccessibleSupportsPressForItem:(NSUInteger)item
{
	return YES;
}

// Only an item that *holds a menu* has a menu to show. In the reference's table the
// titles and "▼" are POPUPs while "＋" and "✕" are MENUITEMs (rc:1366-1371), so the
// two shortcuts are offered AXPress and nothing else — the same distinction a mouse
// already makes (clicking ✕ closes a document, it never opens a list).
- (BOOL)chromeAccessibleSupportsShowMenuForItem:(NSUInteger)item
{
	return item < _titles.count
	       || (NSInteger)item == (NSInteger)_titles.count + kShortDrop;
}

// The same six questions, readable without an AX client, so the in-process suite
// and tools/nppax assert the same numbers from opposite sides of the API.
- (NSUInteger)accessibleItemCount
{
	return [self chromeAccessibleItemCount];
}

- (NSString *)accessibleLabelForItem:(NSUInteger)item
{
	return [self chromeAccessibleTitleForItem:item];
}

- (NSArray *)accessibilityChildren
{
	// Vended live: the cache keeps its element identities across a rename, and a
	// screen reader that is mid-sentence keeps pointing at the same tab/title.
	NppSyncChromeAXChildren(_axChildren, self, [self chromeAccessibleItemCount]);
	return _axChildren;
}

- (void)dealloc
{
	// Defensive: a lingering monitor would keep the block (and its weak self)
	// registered with AppKit after the bar is gone.
	if (_focusShortcutMonitor)
		[NSEvent removeMonitor:_focusShortcutMonitor];
}

@end
