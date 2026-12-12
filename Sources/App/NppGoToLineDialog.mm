// NppGoToLineDialog.mm — see NppGoToLineDialog.h.
// Line references in comments point at the Windows GoToLineDlg.cpp/.h +
// Notepad_plus.rc (IDD_GOLINE) originals; layout numbers are the rc
// template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppGoToLineDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppEditorView.h"
#import "NppViewManager.h"

#include "NppCommon.h"		// string2wstring / wstring2string
#include "NppConstants.h"	// MODEVENTMASK_OFF
#include "NppAppDefaults.h"	// nppScintillaModEventMask
#import "NppPluginMessages.h"	// Phase 64 — the dialog's synthetic SCN_PAINTED

#include <cwchar>	// std::wcstoll (GoToLineDlg.h:87)
#include <string>

namespace
{
	// rc template: DIALOGEX 0, 0, 258, 75 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 258 * kDLU;
	constexpr CGFloat kDlgH = 75 * kDLU;
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppFindDialog convention).
@interface NppGoToLineFlippedView : NSView
@end
@implementation NppGoToLineFlippedView
- (BOOL)isFlipped { return YES; }
@end

// ID_GOLINE_EDIT ES_NUMBER (rc:1483): digits only, no length cap (the
// template carries no EM_LIMITTEXT — the reference simply refuses the
// non-digit character).
@interface NppGoToLineNumberFormatter : NSFormatter
@end
@implementation NppGoToLineNumberFormatter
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
	for (NSUInteger i = 0; i < partialString.length; ++i)
		if (![[NSCharacterSet decimalDigitCharacterSet]
		       characterIsMember:[partialString characterAtIndex:i]])
			return NO;
	return YES;
}
@end

@implementation NppGoToLineDialog
{
	NSWindow *_window;
	BOOL _created;

	NSButton *_lineRadio;
	NSButton *_offsetRadio;
	NSTextField *_currentField;
	NSTextField *_goField;
	NSTextField *_lastLineStatic;
	NSButton *_goBtn;
	NSButton *_cancelBtn;

	// enum mode {go2line, go2offsset} (GoToLineDlg.h:71) — NO == go2line.
	BOOL _mode;
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	[self buildControls];
	// WM_INITDIALOG (:34-41): setChecked(IDC_RADIO_GOTOLINE) + goToCenter —
	// the centering itself happens on every display (doDialog below), like
	// the reference's DM_REPOSITION pair.
	_mode = NO;
	[_lineRadio setState:NSControlStateValueOn];
	[_window center];
	_created = YES;
	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
}

// ---- build (Notepad_plus.rc IDD_GOLINE 1472-1488) ----------------------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:1473) — titled, closable, not
	// resizable; the close box hides the window (StaticDialog WM_CLOSE).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Go To..."];						// CAPTION (rc:1475)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppGoToLineFlippedView *content =
		[[NppGoToLineFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// "&Line" / "&Offset" (rc:1478-1479).
	_lineRadio = [self radioAt:NSMakeRect(8 * kDLU, 5 * kDLU, 80 * kDLU, 12 * kDLU)
	                     title:@"Line"
	                    action:@selector(radioChanged:)];
	_offsetRadio = [self radioAt:NSMakeRect(98 * kDLU, 5 * kDLU, 80 * kDLU, 12 * kDLU)
	                       title:@"Offset"
	                      action:@selector(radioChanged:)];

	// "You are here:" + the ES_NUMBER | ES_READONLY field (rc:1480-1482).
	NSTextField *urHere = [self labelAt:NSMakeRect(8 * kDLU, 25 * kDLU, 95 * kDLU, 12)
	                              title:@"You are here:"];
	_currentField = [[NSTextField alloc] initWithFrame:NSMakeRect(104 * kDLU, 24 * kDLU, 71 * kDLU, 16)];
	[_currentField setEditable:NO];
	[_currentField setSelectable:NO];
	[_currentField setBezeled:YES];
	[_currentField setDrawsBackground:YES];
	[_currentField setStringValue:@"0"];

	// "You want to &go to:" + the ES_NUMBER field (rc:1484-1485).
	NSTextField *ugo = [self labelAt:NSMakeRect(8 * kDLU, 40 * kDLU, 95 * kDLU, 12)
	                           title:@"You want to go to:"];
	_goField = [[NSTextField alloc] initWithFrame:NSMakeRect(104 * kDLU, 38 * kDLU, 71 * kDLU, 16)];
	[_goField setFormatter:[[NppGoToLineNumberFormatter alloc] init]];

	// "You can't go further than:" + ID_LASTLINE (rc:1486-1487; the template
	// text "0123456789" is a placeholder — updateLinesNumbers overwrites it).
	// The label runs 95 → 98 DLU wide to reach the ID_LASTLINE x (106): the
	// 11pt system font needs the 3 DLU the 8pt Tahoma left unused.
	NSTextField *nomore = [self labelAt:NSMakeRect(8 * kDLU, 55 * kDLU, 98 * kDLU, 12)
	                              title:@"You can't go further than:"];
	_lastLineStatic = [self labelAt:NSMakeRect(106 * kDLU, 55 * kDLU, 45 * kDLU, 12)
	                          title:@"0123456789"];

	// DEFPUSHBUTTON "Go" / PUSHBUTTON "I'm going nowhere" (rc:1488-1489) —
	// the dialog's FONT 8 spans the buttons too (11pt); both widen 70 → 78
	// DLU left-ward (right edge and the 7 DLU margin kept) so the reference's
	// long Cancel caption stays readable — the 11pt SF needs the 8 DLU the
	// 8pt Tahoma left unused.
	_goBtn = [self buttonAt:NSMakeRect(173 * kDLU, 37 * kDLU, 78 * kDLU, 14 * kDLU)
	                  title:@"Go"
	                 action:@selector(goClicked:)];
	[_goBtn setFont:[NSFont systemFontOfSize:11]];
	[_goBtn setKeyEquivalent:@"\r"];
	_cancelBtn = [self buttonAt:NSMakeRect(173 * kDLU, 55 * kDLU, 78 * kDLU, 14 * kDLU)
	                     title:@"I'm going nowhere"
	                    action:@selector(cancelClicked:)];
	[_cancelBtn setFont:[NSFont systemFontOfSize:11]];
	[_cancelBtn setKeyEquivalent:@"\033"];	// Esc -> IDCANCEL

	for (NSView *v in @[ _lineRadio, _offsetRadio, urHere, _currentField, ugo,
	                     _goField, nomore, _lastLineStatic, _goBtn, _cancelBtn ])
		[content addSubview:v];
}

// ---- control factories (the NppColumnEditorDialog idiom) ---------------------

- (NSButton *)radioAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *rad = [[NSButton alloc] initWithFrame:frame];
	[rad setButtonType:NSButtonTypeRadio];
	[rad setTitle:title];
	[rad setTarget:self];
	[rad setAction:action];
	return rad;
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

- (NSTextField *)labelAt:(NSRect)frame title:(NSString *)title
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	// rc FONT 8 "MS Shell Dlg" → the NppFindDialog label convention — the
	// 13pt default would truncate "You can't go further than:" (rc:1476).
	[lbl setFont:[NSFont systemFontOfSize:11]];
	[lbl setStringValue:title];
	return lbl;
}

// ---- doDialog / display (GoToLineDlg.h:41-66) --------------------------------

- (void)doDialog
{
	// display(true) (:50-57): updateLinesNumbers, SetFocus(ID_GOLINE_EDIT),
	// DM_REPOSITION — the port re-centers on every show, like the reference.
	[self updateLinesNumbers];
	[_window center];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
	[_window makeFirstResponder:_goField];
}

- (void)hideWindow
{
	[_window orderOut:nil];
	// display(false)'s "clean Line Edit" (GoToLineDlg.h:61-65) — the go
	// field is emptied on every hide, Go and Cancel alike.
	[_goField setStringValue:@""];
}

- (BOOL)isWindowVisible { return [_window isVisible]; }

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];	// WS_SYSMENU close box == StaticDialog WM_CLOSE
	return NO;
}

// ---- updateLinesNumbers (GoToLineDlg.cpp:163-183) -----------------------------

- (void)updateLinesNumbers
{
	NppEditorView *ev = _viewManager.editView;

	size_t current = 0;
	size_t limit = 0;

	if (!_mode)	// go2line
	{
		current = (size_t)[ev getCurrentLineNumber] + 1;
		limit = (size_t)[ev execute:SCI_GETLINECOUNT];
	}
	else		// go2offsset
	{
		current = (size_t)[ev execute:SCI_GETCURRENTPOS];
		const size_t currentDocLength = [ev getCurrentDocLen];
		limit = (currentDocLength > 0 ? currentDocLength - 1 : 0);
	}

	[_currentField setStringValue:[NSString stringWithFormat:@"%zu", current]];
	[_lastLineStatic setStringValue:[NSString stringWithFormat:@"%zu", limit]];
}

// ---- WM_COMMAND (GoToLineDlg.cpp:78-149) --------------------------------------

- (void)radioChanged:(NSButton *)sender
{
	// IDC_RADIO_GOTOLINE / IDC_RADIO_GOTOOFFSET (:131-145) — NSButton
	// radio-group exclusivity handles the unchecking.
	_mode = (sender == _offsetRadio);
	[self updateLinesNumbers];
}

- (long long)getLine
{
	// GoToLineDlg.h:80-89 — GetDlgItemTextW, count == 0 -> -1, else
	// std::wcstoll base 10 (digits only anyway behind the ES_NUMBER filter).
	const NSString *s = [_goField stringValue];
	if (s.length == 0)
		return -1;
	const std::wstring w = string2wstring(std::string([s UTF8String]));
	wchar_t *p_end = nullptr;
	return std::wcstoll(w.c_str(), &p_end, 10);
}

- (void)goClicked:(nullable id)sender
{
	NppEditorView *ev = _viewManager.editView;

	// :93 — the jump itself must not fire modification notifications.
	[ev execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_OFF];

	const long long line = [self getLine];
	if (line != -1)
	{
		[self hideWindow];
		if (!_mode)	// go2line
		{
			[ev execute:SCI_ENSUREVISIBLE withW:(uptr_t)(line - 1)];
			[ev execute:SCI_GOTOLINE withW:(uptr_t)(line - 1)];
		}
		else		// go2offsset
		{
			size_t posToGoto = 0;
			if (line > 0)
			{
				// "make sure not jumping into the middle of the multibyte
				// character or into the middle of a CR/LF pair" (:103-108)
				const intptr_t before = [ev execute:SCI_POSITIONBEFORE
				                             withW:(uptr_t)line];
				posToGoto = (size_t)[ev execute:SCI_POSITIONAFTER
				                       withW:(uptr_t)before];
			}
			const intptr_t sci_line =
				[ev execute:SCI_LINEFROMPOSITION withW:(sptr_t)posToGoto];
			[ev execute:SCI_ENSUREVISIBLE withW:(uptr_t)sci_line];
			[ev execute:SCI_GOTOPOS withW:(uptr_t)posToGoto];
		}
	}

	// :119-120 — the mask is restored even for the empty-field no-op.
	const unsigned long MODEVENTMASK_ON = nppScintillaModEventMask();
	[ev execute:SCI_SETMODEVENTMASK withW:MODEVENTMASK_ON];

	// GoToLineDlg.cpp:122-126 — the dialog's own synthetic SCN_PAINTED: a
	// WM_NOTIFY to the parent with wParam LINKTRIGGERED, which the main window
	// stamps into the struct (NppBigSwitch.cpp:2476-2477) and relays to the
	// plugins (:2479). hwndFrom is the dialog itself (_hSelf), so a plugin sees
	// which window asked for the repaint; the reference's GetDlgCtrlID() idFrom
	// has no port equivalent and stays 0.
	NppPluginsNotifyLinkTriggered((__bridge void *)_window);

	[ev grabFocus];	// :127
}

- (void)cancelClicked:(nullable id)sender
{
	[self hideWindow];	// IDCANCEL (:84-87)
}

// ---- seams --------------------------------------------------------------------

- (NSButton *)lineRadio { return _lineRadio; }
- (NSButton *)offsetRadio { return _offsetRadio; }
- (NSTextField *)currentField { return _currentField; }
- (NSTextField *)goField { return _goField; }
- (NSTextField *)lastLineStatic { return _lastLineStatic; }
- (NSButton *)goButton { return _goBtn; }
- (NSButton *)cancelButton { return _cancelBtn; }
- (NSString *)windowTitle { return [_window title]; }
- (BOOL)isOffsetMode { return _mode ? YES : NO; }

@end
