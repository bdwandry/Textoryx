// NppFindCharsInRangeDialog.mm — see NppFindCharsInRangeDialog.h.
// Line references in comments point at the Windows FindCharsInRange.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppFindCharsInRangeDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppEditorView.h"
#import "NppViewManager.h"

#include "NppFinder.h"	// nppFindCharInRange

namespace
{
	// rc template: DIALOGEX 0, 0, 267, 99 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 267 * kDLU;
	constexpr CGFloat kDlgH = 99 * kDLU;

	// ES_NUMBER digit test (the reference's edit control refuses the rest).
	inline BOOL IsDigitAt(NSString *s, NSUInteger i)
	{
		const unichar c = [s characterAtIndex:i];
		return c >= '0' && c <= '9';
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppFindDialog convention).
@interface NppCharRangeFlippedView : NSView
@end
@implementation NppCharRangeFlippedView
- (BOOL)isFlipped { return YES; }
@end

// ES_NUMBER + EM_LIMITTEXT 3 (rc:31/33 + FindCharsInRange.cpp:41-42) — the
// field refuses anything but up to three digits (the reference's edit
// control simply never accepts the character).
@interface NppCharRangeNumberFormatter : NSFormatter
@end
@implementation NppCharRangeNumberFormatter
- (NSString *)stringForObjectValue:(id)obj
{
	return [obj isKindOfClass:NSString.class] ? obj : @"";
}
- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string
      errorDescription:(out NSString **)error
{
	*obj = string;                       // the displayed text is the value
	return YES;
}
- (BOOL)isPartialStringValid:(NSString *)partialString
           newEditingString:(NSString **)newString
           errorDescription:(NSString **)error
{
	if (partialString.length > 3)
		return NO;
	for (NSUInteger i = 0; i < partialString.length; ++i)
		if (!IsDigitAt(partialString, i))
			return NO;
	return YES;
}
@end

@implementation NppFindCharsInRangeDialog
{
	NSWindow *_window;
	NSButton *_nonAscii;
	NSButton *_ascii;
	NSButton *_custom;
	NSTextField *_rangeStart;
	NSTextField *_rangeEnd;
	NSTextField *_dashLabel;
	NSButton *_dirUp;
	NSButton *_dirDown;
	NSButton *_wrap;
	NSButton *_findBtn;
	NSButton *_closeBtn;
	NSBox *_dirGroup;
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	[self buildControls];
	return self;
}

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:23) — titled, closable, not
	// resizable; the close box is IDCANCEL (:127).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Find Characters in Range..."];   // CAPTION (rc:25)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppCharRangeFlippedView *content =
		[[NppCharRangeFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// The three range radios (rc:28-30). WM_INITDIALOG checks Non-ASCII
	// (:43); the edits start disabled (:49-50).
	_nonAscii = [self radioAt:NSMakeRect(7 * kDLU, 6 * kDLU, 160 * kDLU, 14)
	                    title:@"Non-ASCII characters (128–255)"
	                   action:@selector(rangeRadioChanged:)];
	_ascii = [self radioAt:NSMakeRect(7 * kDLU, 21 * kDLU, 160 * kDLU, 14)
	                 title:@"ASCII characters (0–127)"
	                action:@selector(rangeRadioChanged:)];
	_custom = [self radioAt:NSMakeRect(7 * kDLU, 36 * kDLU, 110 * kDLU, 14)
	                  title:@"Custom range (0–255):"
	                 action:@selector(rangeRadioChanged:)];
	[_nonAscii setState:NSControlStateValueOn];

	// The two ES_NUMBER ES_CENTER edits (rc:31/33), disabled until the
	// Custom radio wins; EM_LIMITTEXT 3 (:41-42).
	_rangeStart = [self numberFieldAt:NSMakeRect(120 * kDLU, 35 * kDLU, 20 * kDLU, 16)];
	_rangeEnd = [self numberFieldAt:NSMakeRect(154 * kDLU, 35 * kDLU, 20 * kDLU, 16)];
	[_rangeStart setStringValue:@"0"];      // SetDlgItemInt 0 / 255 (:46-47)
	[_rangeEnd setStringValue:@"255"];
	[_rangeStart setEnabled:NO];
	[_rangeEnd setEnabled:NO];

	// The "–" static (rc:32). The reference tints it instead of disabling
	// (:70-78, blurry-text workaround) — the port swaps the text color.
	_dashLabel = [[NSTextField alloc]
		initWithFrame:NSMakeRect(140 * kDLU, 37 * kDLU, 12 * kDLU, 12)];
	[_dashLabel setBezeled:NO];
	[_dashLabel setDrawsBackground:NO];
	[_dashLabel setEditable:NO];
	[_dashLabel setSelectable:NO];
	[_dashLabel setAlignment:NSTextAlignmentCenter];
	[_dashLabel setStringValue:@"–"];

	// Direction group (rc:35-37): the reference's GROUPBOX is a decorative
	// sibling (Phase 25 Tier-2 flattening) — box first, radios on top.
	_dirGroup = [[NSBox alloc] initWithFrame:NSMakeRect(7 * kDLU, 56 * kDLU, 74 * kDLU, 36 * kDLU)];
	[self _dirBoxConfigure];

	_dirUp = [self radioAt:NSMakeRect(13 * kDLU, 68 * kDLU, 64 * kDLU, 14)
	                 title:@"Up"
	                action:@selector(directionRadioChanged:)];
	_dirDown = [self radioAt:NSMakeRect(13 * kDLU, 80 * kDLU, 63 * kDLU, 14)
	                 title:@"Down"
	                action:@selector(directionRadioChanged:)];
	[_dirDown setState:NSControlStateValueOn];   // BM_SETCHECK TRUE (:44)

	_wrap = [self checkAt:NSMakeRect(85 * kDLU, 80 * kDLU, 110 * kDLU, 16)
	                title:@"Wrap around"
	                action:nil];

	// DEFPUSHBUTTON "Find" / PUSHBUTTON "Close" (rc:41-42).
	_findBtn = [self buttonAt:NSMakeRect(190 * kDLU, 6 * kDLU, 70 * kDLU, 16)
	                    title:@"Find"
	                   action:@selector(findClicked:)];
	[_findBtn setKeyEquivalent:@"\r"];
	_closeBtn = [self buttonAt:NSMakeRect(190 * kDLU, 24 * kDLU, 70 * kDLU, 16)
	                     title:@"Close"
	                    action:@selector(closeClicked:)];

	for (NSView *v in @[ _dirGroup, _dashLabel, _nonAscii, _ascii, _custom,
	                     _rangeStart, _rangeEnd, _dirUp, _dirDown, _wrap,
	                     _findBtn, _closeBtn ])
		[content addSubview:v];

	[self updateRangeEnabledState];
}

- (void)_dirBoxConfigure
{
	[_dirGroup setTitle:@"Direction"];
	[_dirGroup setTitlePosition:NSAtTop];
	[_dirGroup setBoxType:NSBoxPrimary];
}

// ---- control factories (the NppFindDialog idiom) ---------------------------

- (NSButton *)radioAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *rad = [[NSButton alloc] initWithFrame:frame];
	[rad setButtonType:NSButtonTypeRadio];
	[rad setTitle:title];
	[rad setTarget:self];
	[rad setAction:action];
	return rad;
}

- (NSButton *)checkAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *chk = [[NSButton alloc] initWithFrame:frame];
	[chk setButtonType:NSButtonTypeSwitch];
	[chk setTitle:title];
	[chk setTarget:self];
	[chk setAction:action];
	return chk;
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setTarget:self];
	[btn setAction:action];
	return btn;
}

// ES_NUMBER + ES_CENTER + EM_LIMITTEXT 3 (rc:31/33 + :41-42): digits only,
// three characters max, centered.
- (NSTextField *)numberFieldAt:(NSRect)frame
{
	NSTextField *tf = [[NSTextField alloc] initWithFrame:frame];
	[tf setAlignment:NSTextAlignmentCenter];
	[tf setFormatter:[[NppCharRangeNumberFormatter alloc] init]];
	[tf setDelegate:self];
	return tf;
}

// NSTextFieldDelegate — Escape == IDCANCEL (:127). The digit filter lives
// in the formatter (NppCharRangeNumberFormatter).

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView
                doCommandBySelector:(SEL)commandSelector
{
	if (commandSelector == @selector(cancelOperation:))
	{	// Escape == IDCANCEL (:127)
		[self hideWindow];
		return YES;
	}
	return NO;
}

// ---- enable matrix (WM_COMMAND :108-125) -----------------------------------

- (void)rangeRadioChanged:(NSButton *)sender
{
	// The three radios are one logical group (BS_AUTORADIOBUTTON in the rc);
	// AppKit does not auto-group — normalize.
	[_nonAscii setState:sender == _nonAscii ? NSControlStateValueOn : NSControlStateValueOff];
	[_ascii setState:sender == _ascii ? NSControlStateValueOn : NSControlStateValueOff];
	[_custom setState:sender == _custom ? NSControlStateValueOn : NSControlStateValueOff];
	[self updateRangeEnabledState];
}

- (void)directionRadioChanged:(NSButton *)sender
{
	[_dirUp setState:sender == _dirUp ? NSControlStateValueOn : NSControlStateValueOff];
	[_dirDown setState:sender == _dirDown ? NSControlStateValueOn : NSControlStateValueOff];
}

- (void)updateRangeEnabledState
{
	const BOOL custom = _custom.state == NSControlStateValueOn;
	[_rangeStart setEnabled:custom];
	[_rangeEnd setEnabled:custom];
	// The reference re-tints the static (WM_CTLCOLORSTATIC :73-77) instead
	// of disabling it — the port swaps the color to the disabled variant.
	[_dashLabel setTextColor:custom ? NSColor.labelColor : NSColor.disabledControlTextColor];
}

// ---- display (StaticDialog::display + goToCenter) ---------------------------

- (void)showDialog
{
	if (![_window isVisible])
	{
		[_window center];                              // goToCenter (:52)
		NppInstallDialogKeyLoop(_window);
		[_window makeKeyAndOrderFront:nil];
		NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
		// WM_INITDIALOG returns TRUE (:55) — Windows then focuses the first
		// control of the template, IDC_NONASCCI_RADIO. Without this AppKit's
		// auto initialFirstResponder lands on the Direction radios instead.
		[_window makeFirstResponder:_nonAscii];
	}
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isVisible { return [_window isVisible]; }

- (void)windowWillClose:(NSNotification *)notification
{
	// The close box is the WS_SYSMENU IDCANCEL (:127).
	[self hideWindow];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];
	return NO;
}

// ---- getRangeFromUI (:228-263) ----------------------------------------------

- (BOOL)rangeFromUI:(unsigned char *)startRange endRange:(unsigned char *)endRange
{
	if (_nonAscii.state == NSControlStateValueOn)
	{
		*startRange = 128;
		*endRange = 255;
		return YES;
	}
	if (_ascii.state == NSControlStateValueOn)
	{
		*startRange = 0;
		*endRange = 127;
		return YES;
	}
	if (_custom.state == NSControlStateValueOn)
	{
		// GetDlgItemInt with the success flags (:246-259): a non-numeric or
		// empty field fails; >255 fails; start > end fails.
		const NSString *s = [_rangeStart stringValue];
		const NSString *e = [_rangeEnd stringValue];
		if (s.length == 0 || e.length == 0)
			return NO;
		for (NSString *v in @[ s, e ])
			for (NSUInteger i = 0; i < v.length; ++i)
				if (!IsDigitAt(v, i))
					return NO;

		const int start = s.intValue;
		const int end = e.intValue;
		if (start > 255 || end > 255)
			return NO;
		if (start > end)
			return NO;
		*startRange = static_cast<unsigned char>(start);
		*endRange = static_cast<unsigned char>(end);
		return YES;
	}
	return NO;
}

// ---- ID_FINDCHAR_NEXT (:131-151) --------------------------------------------

- (void)findClicked:(id)sender
{
	(void)sender;
	[self findNow];
}

- (NSInteger)findNow
{
	NppEditorView *ev = [_viewManager editView];
	if (!ev)
		return -1;

	const intptr_t currentPos = (intptr_t)[ev execute:SCI_GETCURRENTPOS];

	unsigned char startRange = 0;
	unsigned char endRange = 255;
	if (![self rangeFromUI:&startRange endRange:&endRange])
	{
		// FindCharRangeValueError (:141-145) — the modal seam.
		if (_rangeErrorHandler)
			_rangeErrorHandler();
		else
		{
			NSAlert *alert = [[NSAlert alloc] init];
			[alert setMessageText:@"Range Value problem"];
			[alert setInformativeText:@"You should type between 0 and 255."];
			[alert addButtonWithTitle:@"OK"];
			[alert runModal];
		}
		return -1;
	}

	// getDirectionFromUI (:222-226): direction = ID_FINDCHAR_DIRUP checked
	// (true == dirUp); wrap = ID_FINDCHAR_WRAP checked.
	const bool directionUp = _dirUp.state == NSControlStateValueOn;
	const bool isWrap = _wrap.state == NSControlStateValueOn;

	// findCharInRange (:166-220) — the byte scan through the engine; the
	// reference reads the whole document into a char buffer, the port hands
	// the same bytes over from documentBytes.
	const NSData *doc = [ev documentBytes];
	const intptr_t found = nppFindCharInRange(
		static_cast<const char *>(doc.bytes), static_cast<size_t>(doc.length),
		currentPos, startRange, endRange, !directionUp, isWrap);

	if (found >= 0)
	{
		const intptr_t sciLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)found];
		[ev execute:SCI_ENSUREVISIBLE withW:(uptr_t)sciLine];
		[ev execute:SCI_GOTOPOS withW:(uptr_t)found];
		// SETSEL (:216): down → (found, found + 1); up → (found + 1, found)
		// (the byte selected backwards).
		[ev execute:SCI_SETSEL withW:(uptr_t)(directionUp ? found + 1 : found)
		                    withL:(directionUp ? found : found + 1)];
	}
	return found;
}

- (void)closeClicked:(id)sender
{
	(void)sender;
	[self hideWindow];
}

// ---- suite accessors ---------------------------------------------------------

- (NSButton *)nonAsciiRadio { return _nonAscii; }
- (NSButton *)asciiRadio { return _ascii; }
- (NSButton *)customRadio { return _custom; }
- (NSTextField *)rangeStartField { return _rangeStart; }
- (NSTextField *)rangeEndField { return _rangeEnd; }
- (NSButton *)dirUpRadio { return _dirUp; }
- (NSButton *)dirDownRadio { return _dirDown; }
- (NSButton *)wrapCheck { return _wrap; }

@end
