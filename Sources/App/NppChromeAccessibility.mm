// NppChromeAccessibility.mm — see NppChromeAccessibility.h for why this exists.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later.
#import "NppChromeAccessibility.h"

#import "NppMenuBarView.h"	// NppConsumeMenuMnemonics — the .rc caption rule

#import <objc/message.h>

@implementation NppChromeAXItem
{
	__weak id<NppChromeAXProvider> _provider;
	NSUInteger _index;
}

- (instancetype)initWithProvider:(id<NppChromeAXProvider>)provider index:(NSUInteger)index
{
	self = [super init];
	if (self)
	{
		_provider = provider;
		_index = index;
	}
	return self;
}

- (NSUInteger)chromeIndex { return _index; }

// The provider can be gone: the element outlives nothing, but an AX client may ask
// a question after the view closed. Answering "no such thing" is the only safe
// reply, and it is why every getter below re-asks rather than remembering.
- (id<NppChromeAXProvider>)provider { return _provider; }

- (BOOL)isAccessibilityElement { return YES; }

// AXEnabled. The method's name is the SDK's, not the obvious one: measured with
// enabledprobe.m, an NSAccessibilityElement whose -isEnabled returns YES still answers
// AXEnabled=false to an outside client, and overriding -accessibilityIsEnabled does
// nothing either, while overriding -isAccessibilityEnabled answers true. (The probe's
// E row is a real NSButton: AppKit vends true for it, which is why an ordinary control
// never shows this.) The provider already carries the per-item state — a menu bar item
// whose menu is not there, a status field that is showing nothing — and before this the
// port's whole drawn chrome answered "dimmed" to VoiceOver, which refuses to press a
// dimmed item. That is the kind of defect only an outside client can see: the dump's
// own [el isEnabled] said "enabled" the entire time.
- (BOOL)isAccessibilityEnabled
{
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p chromeAccessibleIsEnabledForItem:_index] : NO;
}

- (NSAccessibilityRole)accessibilityRole
{
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p chromeAccessibleRoleForItem:_index] : NSAccessibilityUnknownRole;
}

- (NSString *)accessibilityTitle
{
	// AXTitle, not AXDescription: measured against AppKit's own controls, that is
	// where a button's, a tab's and a menu item's name lives.
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p chromeAccessibleTitleForItem:_index] : nil;
}

- (NSString *)accessibilitySubrole
{
	id<NppChromeAXProvider> p = [self provider];
	if (![p respondsToSelector:@selector(chromeAccessibleSubroleForItem:)])
		return nil;
	return [p chromeAccessibleSubroleForItem:_index];
}

- (id)accessibilityValue
{
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p chromeAccessibleValueForItem:_index] : nil;
}

- (NSString *)accessibilityIdentifier
{
	id<NppChromeAXProvider> p = [self provider];
	if (![p respondsToSelector:@selector(chromeAccessibleIdentifierForItem:)])
		return nil;
	return [p chromeAccessibleIdentifierForItem:_index];
}

// The protocol types this property (and the container helper below) take are
// plain `NSString *`: NSAccessibilityRoleDescription is the *property's* name,
// not a typedef — using it as a type reads as if it were a role.
- (NSString *)accessibilityRoleDescription
{
	id<NppChromeAXProvider> p = [self provider];
	if ([p respondsToSelector:@selector(chromeAccessibleRoleDescriptionForItem:)])
	{
		NSString *d = [p chromeAccessibleRoleDescriptionForItem:_index];
		if (d.length)
			return d;
	}
	return [super accessibilityRoleDescription];
}

- (NSView *)accessibilityParentView
{
	id p = [self provider];
	return [p isKindOfClass:[NSView class]] ? (NSView *)p : nil;
}

- (id)accessibilityParent
{
	return [self accessibilityParentView];
}

- (NSRect)accessibilityFrameInParentSpace
{
	id<NppChromeAXProvider> p = [self provider];
	// Nothing else about geometry: AppKit derives the screen frame from this
	// parent-space rect, and does it correctly for a flipped parent (see the
	// measurements in the header). A hand-rolled flip here would be a second owner
	// of that fact, and the first thing it would get wrong is a window on a
	// secondary display — silently, because the size still looks right.
	return p ? [p chromeAccessibleFrameForItem:_index] : NSMakeRect(0, 0, 0, 0);
}

- (BOOL)isEnabled
{
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p chromeAccessibleIsEnabledForItem:_index] : NO;
}

- (BOOL)accessibilityPerformPress
{
	id<NppChromeAXProvider> p = [self provider];
	return p ? [p performChromeAccessiblePressForItem:_index] : NO;
}

// Opening a menu bar title is the same act whether it came from VO-SPACE (AXPress)
// or from VoiceOver's "show menu" (AXShowMenu), so both verbs forward to the
// provider's one open path. Which of the two is offered at all is decided by
// -respondsToSelector: below.
- (BOOL)accessibilityPerformShowMenu
{
	return [self accessibilityPerformPress];
}

// AppKit decides which AX actions to advertise by asking whether the element
// responds to the matching method. So the honest answer to that question is what
// keeps a status part from being offered a press: the affordance does not exist,
// and the element says so rather than advertising a verb that only beeps.
- (BOOL)respondsToSelector:(SEL)aSelector
{
	if (aSelector == @selector(accessibilityPerformPress)
	    || aSelector == @selector(accessibilityPerformShowMenu))
	{
		const SEL cap = (aSelector == @selector(accessibilityPerformPress))
		                ? @selector(chromeAccessibleSupportsPressForItem:)
		                : @selector(chromeAccessibleSupportsShowMenuForItem:);
		id<NppChromeAXProvider> p = [self provider];
		if (![p respondsToSelector:cap])
			return NO;   // unasked means no affordance, see the header
		// The capability takes an item index, which -respondsToSelector: cannot pass
		// as an object, so the message is sent directly.
		if (!((BOOL (*)(id, SEL, NSUInteger))objc_msgSend)(p, cap, _index))
			return NO;
	}
	return [super respondsToSelector:aSelector];
}

- (NSString *)description
{
	return [NSString stringWithFormat:@"<NppChromeAXItem %lu %@ '%@'>",
		(unsigned long)_index, [self accessibilityRole], [self accessibilityTitle] ?: @"-"];
}

@end


NSMutableArray<NppChromeAXItem *> *NppSyncChromeAXChildren(
	NSMutableArray<NppChromeAXItem *> *cache, id<NppChromeAXProvider> provider, NSUInteger count)
{
	// Grow by appending, shrink by dropping from the tail: an element that keeps its
	// index keeps its identity, so a screen reader holding "the third tab" is not
	// silently repointed at something else while it is being read.
	while (cache.count < count)
		[cache addObject:[[NppChromeAXItem alloc] initWithProvider:provider index:cache.count]];
	while (cache.count > count)
		[cache removeLastObject];
	return cache;
}


void NppMakeChromeAXContainer(NSView *view, NSAccessibilityRole role, NSString *desc)
{
	// YES, not NO. Measured (header, measurement 1): a container whose
	// accessibilityElement is NO is dropped from the tree and its items are
	// promoted to loose children of the window, so the role that tells a
	// screen-reader user "you are in the tab bar" is lost. With YES the container
	// is vended with its role and its items stay inside it.
	[view setAccessibilityElement:YES];
	[view setAccessibilityRole:role];
	if (desc.length)
		[view setAccessibilityRoleDescription:desc];
}


void NppIgnoreChromeAXView(NSView *view)
{
	[view setAccessibilityElement:NO];
	[view setAccessibilityRole:NSAccessibilityUnknownRole];
}


// ---------------------------------------------------------------------------
// The dialog key loop
// ---------------------------------------------------------------------------

// Is this view one of the dialog's tab stops?
//
// The rule is AppKit's own `acceptsFirstResponder`, measured (tabprobe.m) against the
// control set a Notepad++ dialog is built from and agreeing with Win32's WS_TABSTOP on
// every one of them: editable text field, check box, radio button and push button YES;
// static label and group box NO. Two adjustments, both measured rather than assumed
// (chromeviewprobe.m):
//
//   * The chrome AROUND a control is not a stop. An NSScrollView whose document is an
//     NSTextView, and its clip view, both answer acceptsFirstResponder YES, so taking
//     them as stops too would put the same EDITTEXT in the order twice where Win32's
//     template has one control. The document view, which the recursion below reaches,
//     IS the control. Scrollers are the same chrome.
//   * A list or a tree IS a stop, even though AppKit answers NO for it: measured,
//     NSTableView and NSOutlineView answer acceptsFirstResponder NO, while the
//     reference's LISTBOX and tree controls carry WS_TABSTOP. Leaving them out of the
//     chain would make them unreachable even with Keyboard Navigation on, which is
//     worse than one extra link: -nextValidKeyView still decides whether Tab stops
//     there, so with Full Keyboard Access off a walk passes through a list exactly as
//     it passes through a button, and with it on the reference's order is complete.
//     Their roles are measured on the views themselves (AXTable, AXOutline) — unlike a
//     button's, which is why NppTabStopKind asks cells instead.
static BOOL isTabStop(NSView *v)
{
	if ([v isKindOfClass:[NSScrollView class]] || [v isKindOfClass:[NSClipView class]]
	    || [v isKindOfClass:[NSScroller class]])
		return NO;
	if ([v acceptsFirstResponder])
		return YES;
	NSString *role = [v accessibilityRole];
	return [role isEqualToString:NSAccessibilityTableRole]
	    || [role isEqualToString:NSAccessibilityOutlineRole];
}

BOOL NppViewIsOnScreen(NSView *view)
{
	// Two tests, both measured (tabpage.mm), and neither one a guess about a class.
	for (NSView *c = view; c; c = [c superview])
	{
		if ([c isHidden] || [c alphaValue] < 0.01)
			return NO;
	}
	// A view AppKit has not attached to a window is on no screen. That is how a control
	// on a tab page the user has not selected is answered: an NSTabView keeps only the
	// selected page in its hierarchy, and selectTabViewItemAtIndex: detaches the page it
	// replaces — measured on a scratch tab view, where the other page's control reported
	// isHidden=NO and window=nil both before the window was ever shown and after the
	// page had been shown once and replaced (tabpage.mm). The user-defined-language
	// dialog's three keyword edit boxes and their Styler buttons are that case.
	//
	// An earlier version of this rule asked each ancestor whether it stood under the
	// tab view's -selectedTabViewItem instead. It never declined an off-page control: the
	// walk up from a detached page stops at the page, which has no superview at all, so
	// the tab view was never reached. What it did decline was the tab view's own strip,
	// which is a different rule's job — see NppViewIsAppKitOwnView.
	//
	// Win32's dialog manager gives the same answer for the reference's property pages: a
	// control on a page that is not displayed is not in the tab order.
	return [view window] != nil;
}

BOOL NppViewIsFieldEditor(NSView *view)
{
	// NSTextView.h:429 — the public flag. AppKit installs one editor per window and
	// reuses it for every field, so it is a subview of whichever control is being
	// edited for as long as one is.
	return [view isKindOfClass:[NSTextView class]] && [(NSTextView *)view isFieldEditor];
}

BOOL NppViewIsAppKitOwnView(NSView *view)
{
	// The two answers, both documented in the header: AppKit's shared editor, and the
	// strip and page holder an NSTabView keeps inside itself. See NppViewIsFieldEditor
	// and NppViewIsAppKitOwnView in NppChromeAccessibility.h for what each is and why a
	// walk that did not decline them reports a control the reference has no line for.
	return NppViewIsFieldEditor(view) || [[view superview] isKindOfClass:[NSTabView class]];
}

// Depth-first, in subview order: the order the builder added the controls, which is
// the order the .rc template declares them. A box's children are visited where the
// box appears, as they do in the template.
static void collectStops(NSView *v, NSMutableArray<NSView *> *out)
{
	for (NSView *kid in v.subviews)
	{
		// Three questions, and a fourth that is not a question about this view: AppKit's
		// own machinery (its editor, a tab view's strip and page holder) is not a control
		// of the dialog, and a view that is not on the screen the window shows is not a
		// stop — Win32's dialog manager leaves a hidden control out of the tab order, and
		// a control on another tab page is the same case. But the walk goes through both
		// of them rather than stopping at them: a tab view's page holder holds the page's
		// controls, and a control can hold controls (a box, a scroll view), whether or not
		// the view itself is a stop.
		if (!NppViewIsAppKitOwnView(kid) && NppViewIsOnScreen(kid) && isTabStop(kid))
			[out addObject:kid];
		collectStops(kid, out);
	}
}

NSUInteger NppInstallDialogKeyLoop(NSWindow *window)
{
	NSView *root = [window contentView];
	if (!root)
		return 0;

	NSMutableArray<NSView *> *stops = [NSMutableArray array];
	collectStops(root, stops);

	const NSUInteger n = stops.count;
	if (n == 0)
		return 0;
	// One control is not a loop: Tab would land on the same control forever. Win32
	// behaves the same way — a one-stop dialog has nowhere to go.
	for (NSUInteger i = 0; i < n; ++i)
		[stops[i] setNextKeyView:stops[(i + 1) % n]];

	// Some views answer a nextKeyView of their own and ignore -setNextKeyView:. Measured
	// with tabloop.m: an NSTabView answers one of the two NSViews it keeps inside itself,
	// and which one it answers — and where that one points — is AppKit's choice, re-made
	// whenever the selected page changes (tabloop2.m: switching pages turned a working
	// four-stop chain into a chain of one). The link above is therefore not enough for a
	// tab view: Tab reaches the strip, steps into the relay, and from there goes wherever
	// AppKit last pointed it. In the user-defined-language dialog that is how three
	// controls on the visible page ended up with no link pointing at them at all.
	//
	// So follow the answer and point the relay at the stop the strip was meant to hand
	// over to. It is a view inside the control's own hierarchy, which is what makes it
	// fair to set: the alternative is to leave the chain to AppKit's guess.
	//
	// It is not a one-time fix — AppKit re-points the relay when the page changes — so a
	// dialog with a tab view installs the loop again on selection, which it has to do
	// anyway because the set of stops on screen changed with the page.
	for (NSUInteger i = 0; i < n; ++i)
	{
		NSView *from = stops[i];
		NSView *want = stops[(i + 1) % n];
		if ([from nextKeyView] == want)
			continue;
		// Down through whatever it answers, until a view is found that will take the
		// link. Three hops is generous: the tab view's own hierarchy is two deep, and a
		// view that answers its own next key view is the only reason to go deeper.
		NSView *relay = [from nextKeyView];
		for (NSUInteger hop = 0; relay && relay != from && relay != want && hop < 3; ++hop)
		{
			if ([stops containsObject:relay] || ![relay isDescendantOf:from])
				break;	// a real stop, or not this control's business: leave it alone
			[relay setNextKeyView:want];
			NSView *answered = [relay nextKeyView];
			if (answered == want)
				break;	// the relay took the link: the chain is whole again
			relay = answered;
		}
	}
	// The reference gives the dialog's first WS_TABSTOP control the focus when the
	// dialog opens. Two measured qualifications: a caller that has already chosen one
	// (Go To Line and the two name-entry panels select their edit) keeps that choice,
	// because this only fills in a nil; and a list or tree, which the chain carries for
	// Keyboard Navigation, is skipped as the INITIAL focus — measured, it refuses first
	// responder without that setting, and a window whose initialFirstResponder refuses
	// becomes key with nothing focused, which is worse than the reference's choice.
	if ([window initialFirstResponder] == nil)
	{
		for (NSView *v in stops)
		{
			if ([v acceptsFirstResponder])
			{
				[window setInitialFirstResponder:v];
				break;
			}
		}
	}
	return n;
}

// Follow the chain from `from` to `to`, passing through whatever AppKit puts between the
// stops. A second stop before `to` means the chain is in the wrong order, and a nil link
// or a walk that never arrives means it is open; both are NO.
static BOOL chainConnects(NSView *from, NSView *to, NSArray<NSView *> *stops)
{
	NSView *v = [from nextKeyView];
	for (NSUInteger i = 0; i < stops.count * 8 + 8; ++i)
	{
		if (!v)
			return NO;
		if (v == to)
			return YES;
		if ([stops containsObject:v])
			return NO;
		v = [v nextKeyView];
	}
	return NO;
}

// The stops the walk below is walking between — the same collectStops() the loop was
// installed from, so a caller never has to recompute the rule.
static NSArray<NSView *> *dialogStops(NSWindow *window)
{
	NSMutableArray<NSView *> *stops = [NSMutableArray array];
	if ([window contentView])
		collectStops([window contentView], stops);
	return stops;
}

NSArray<NSView *> *NppDialogKeyLoop(NSWindow *window)
{
	NSArray<NSView *> *stops = dialogStops(window);
	NSMutableArray<NSView *> *out = [NSMutableArray array];
	if (stops.count == 0)
		return out;

	// Walk the chain rather than the tree: this is the order Tab takes.
	//
	// A view that is not a stop is passed through rather than treated as an error, and
	// that is the whole point of this function. Measured with tabloop.m: an NSTabView
	// does not honour -setNextKeyView: at all — it answers one of its own internal views
	// — and the loop still closes through it (tab view → its internal NSView → the page's
	// field → the list → Close → the tab view). A walk that stopped at the first view it
	// did not recognise reported that working loop as broken and every other control in
	// the window as unreachable. Counting links instead of walking them, which is what
	// this function did first, made the opposite mistake and called a leaking chain
	// healthy. Both are a check measuring the wrong thing; what a caller wants is the
	// stops in the order Tab meets them, which is what this returns.
	NSView *v = [window initialFirstResponder];
	if (![stops containsObject:v])
		v = stops[0];
	for (NSUInteger i = 0; i < stops.count * 8 + 8; ++i)
	{
		if (!v)
			break;
		if ([stops containsObject:v])
		{
			if ([out containsObject:v])
				break;		// back where the walk started: the loop is closed
			[out addObject:v];
		}
		v = [v nextKeyView];
	}
	return out;
}

BOOL NppDialogKeyLoopIsClosed(NSWindow *window)
{
	NSArray<NSView *> *stops = dialogStops(window);
	// Nothing to close: no stops at all, or one stop with nowhere to go. Win32's dialog
	// manager behaves the same way — a one-control dialog has no next stop.
	if (stops.count < 2)
		return YES;
	NSArray<NSView *> *chain = NppDialogKeyLoop(window);
	return chain.count == stops.count
	       && chainConnects(chain.lastObject, chain.firstObject, stops);
}


// The drawn text of a control's title.
//
// The port's control titles hold no access keys — mnemonics are not ported (documented
// since Phase 72), because AppKit has no equivalent and the bar draws its own underline —
// so a "&" in a port title is the character the user sees, as in the Style Configurator's
// "Save & Close". NppConsumeMenuMnemonics() is for a MENU title, where every single "&" is
// an access key by definition; applying it here turned "Save & Close" into "Save  Close"
// and made the harness report a control the port does have as one the template never
// named. This is the .rc rule instead, and it is the rule qa/phase79's rcstops.py applies
// to the reference's side: "&&" is a literal "&", and a "&" before an alphanumeric is an
// access key that is not drawn.
static NSString *controlTitleText(NSString *raw)
{
	NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
	for (NSUInteger i = 0; i < raw.length; ++i)
	{
		const unichar ch = [raw characterAtIndex:i];
		if (ch != '&')
		{
			[out appendFormat:@"%C", ch];
			continue;
		}
		if (i + 1 < raw.length && [raw characterAtIndex:i + 1] == '&')
		{
			[out appendString:@"&"];
			++i;
			continue;
		}
		if (i + 1 < raw.length && [[NSCharacterSet alphanumericCharacterSet]
		                           characterIsMember:[raw characterAtIndex:i + 1]])
			continue;		// the access key: drawn underlined, not as an "&"
		[out appendString:@"&"];
	}
	return out;
}

// The Win32 control kind an AppKit view stands for — the PLATFORM_MAPPING Tier-2
// table, as one function rather than a table that could disagree with itself.
//
// It is decided from the control's accessibility role, which is what a screen reader
// gets, so the kind a harness compares and the role VoiceOver speaks cannot drift
// apart. The role must be asked of the CELL: measured with kindprobe3, an NSButton's
// view answers AXUnknown in-process for every kind, while its cell answers AXButton,
// AXCheckBox, AXRadioButton, AXPopUpButton, AXComboBox, AXTextField, AXStaticText and
// AXSlider for the controls a Notepad++ dialog is built from.
//
// The two routes that look obvious and are not, recorded so nobody tries them again:
// NSButtonCell does not respond to -buttonType at all on this SDK (-respondsToSelector:
// NO, and the SDK header declares only -setButtonType:), and -valueForKey:
// @"buttonType" answers the right NSButtonType for a button but RAISES for every other
// cell class — and it reaches an ivar, which is not something to build on.
NSString *NppTabStopKind(NSView *view)
{
	// The container-backed controls first: they have no cell that answers the
	// question, and an NSOutlineView is an NSTableView, so it is tested first.
	if ([view isKindOfClass:[NSOutlineView class]])
		return @"tree";			// SysTreeView32 (the project and function lists)
	if ([view isKindOfClass:[NSTableView class]])
		return @"list";			// LISTBOX (its SCROLLBARs are the table's own scrollers)
	if ([view isKindOfClass:[NSTextView class]])
		return @"text";			// EDITTEXT with ES_MULTILINE

	NSString *role = nil;
	if ([view isKindOfClass:[NSControl class]])
	{
		id cell = [(NSControl *)view cell];
		if ([cell respondsToSelector:@selector(accessibilityRole)])
			role = [cell accessibilityRole];
	}
	if (role.length == 0)
		role = [view accessibilityRole];

	if ([role isEqualToString:NSAccessibilityRadioButtonRole])
		return @"radio";		// RADIOBUTTON / CONTROL "Button" BS_AUTORADIOBUTTON
	if ([role isEqualToString:NSAccessibilityCheckBoxRole])
		return @"check";		// CHECKBOX / CONTROL "Button" BS_AUTOCHECKBOX
	if ([role isEqualToString:NSAccessibilityPopUpButtonRole])
		return @"combo";		// COMBOBOX with CBS_DROPDOWNLIST
	if ([role isEqualToString:NSAccessibilityComboBoxRole])
		return @"comboedit";	// COMBOBOX with CBS_DROPDOWN | CBS_AUTOHSCROLL
	if ([role isEqualToString:NSAccessibilityMenuButtonRole])
		return @"popup";		// a pull-down button: a menu, not a list of values
	if ([role isEqualToString:NSAccessibilityButtonRole])
	{
		NSButton *b = [view isKindOfClass:[NSButton class]] ? (NSButton *)view : nil;
		if (b.title.length == 0 && b.image != nil)
			return @"pushicon";	// a PUSHBUTTON the reference draws from a bitmap
		return @"push";			// PUSHBUTTON / DEFPUSHBUTTON
	}
	if ([role isEqualToString:NSAccessibilityTextFieldRole])
		return @"edit";			// EDITTEXT
	if ([role isEqualToString:NSAccessibilityTextAreaRole])
		return @"text";			// EDITTEXT with ES_MULTILINE
	if ([role isEqualToString:NSAccessibilitySliderRole])
		return @"slider";		// CONTROL "msctls_trackbar32"
	// Anything else is reported as what it is rather than forced into the table: a
	// kind the harness has never seen is a question it can ask, a wrong guess is not.
	return NSStringFromClass([view class]);
}

// The stop views themselves, in the order collectStops() finds them — the same walk
// NppInstallDialogKeyLoop() links. A caller that wants to know whether the chain covers
// the stops needs the views: NppDialogTabStops() answers "what does Tab say", and two
// controls with the same kind and caption are then indistinguishable.
NSArray<NSView *> *NppDialogStopViews(NSWindow *window)
{
	NSMutableArray<NSView *> *stops = [NSMutableArray array];
	if ([window contentView])
		collectStops([window contentView], stops);
	return stops;
}

// The (kind, caption) pair for one control, in the shape the reference's dialog template
// lines can be compared against: PUSHBUTTON, DEFPUSHBUTTON, CHECKBOX, RADIOBUTTON and
// CONTROL "Button" carry a string in the .rc, while EDITTEXT, COMBOBOX, LISTBOX and the
// multi-line EDITTEXT carry none — their contents are runtime data. So a row's name is
// comparable to the .rc line it came from, and an empty name is a fact rather than a
// missing one. The port's placeholder strings are deliberately not used: they are a
// macOS affordance the reference does not have, so they would look like captions that
// are not in the template.
NSArray<NSString *> *NppTabStopKindAndTitle(NSView *v)
{
	NSString * const kind = NppTabStopKind(v);
	NSString *name = @"";
	if (([kind isEqualToString:@"push"] || [kind isEqualToString:@"radio"]
	     || [kind isEqualToString:@"check"] || [kind isEqualToString:@"popup"])
	    && [v isKindOfClass:[NSButton class]])
		name = controlTitleText(((NSButton *)v).title) ?: @"";
	return @[ kind, name ];
}

NSArray<NSArray<NSString *> *> *NppDialogTabStops(NSWindow *window)
{
	NSMutableArray<NSArray<NSString *> *> *out = [NSMutableArray array];
	for (NSView *v in NppDialogStopViews(window))
		[out addObject:NppTabStopKindAndTitle(v)];
	return out;
}
