// NppRunMacroDialog.mm — see NppRunMacroDialog.h.
// Layout numbers are IDD_RUN_MACRO_DLG's dialog units × 1.5 (RunMacroDlg.rc:22-40);
// the line references are RunMacroDlg.cpp/.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppRunMacroDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppCommandDispatcher.h"

#include <algorithm>	// std::max (RunMacroDlg.cpp:197)
#include <string>

#include "Parameters.h"	// NppParameters::getMacroList (initMacroList, :39-48)
#include "NppMacro.h"	// MacroStatus

namespace
{
	// IDD_RUN_MACRO_DLG DIALOGEX 0, 0, 168, 95 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 168 * kDLU;
	constexpr CGFloat kDlgH = 95 * kDLU;

	NSString *NSStringFromA(const std::string &s)
	{
		return [NSString stringWithUTF8String:s.c_str()];
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1 (the
// NppGoToLineDialog convention).
@interface NppRunMacroDialogFlippedView : NSView
@end
@implementation NppRunMacroDialogFlippedView
- (BOOL)isFlipped { return YES; }
@end

// ES_NUMBER + EM_LIMITTEXT 4 (rc:35 + :66): digits only, at most four of them.
// The reference's GetDlgItemInt simply reads whatever is there, so an empty
// field reads 0 — which is what the EN_KILLFOCUS handler turns into 1.
@interface NppRunMacroTimesFormatter : NSFormatter
@end
@implementation NppRunMacroTimesFormatter
- (NSString *)stringForObjectValue:(id)obj
{
	return [obj isKindOfClass:NSString.class] ? obj : @"";
}
- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string
      errorDescription:(out NSString **)error
{
	*obj = string;
	return YES;
}
- (BOOL)isPartialStringValid:(NSString *)partialString
           newEditingString:(NSString **)newString
           errorDescription:(NSString **)error
{
	if (partialString.length > 4)
		return NO;	// EM_LIMITTEXT 4
	for (NSUInteger i = 0; i < partialString.length; ++i)
		if (![[NSCharacterSet decimalDigitCharacterSet]
		       characterIsMember:[partialString characterAtIndex:i]])
			return NO;
	return YES;
}
@end

@implementation NppRunMacroDialog
{
	NSWindow *_window;

	NSPopUpButton *_macroCombo;
	NSButton *_runMultiRadio;
	NSButton *_runEofRadio;
	NSTextField *_timesField;
	NSTextField *_timesStatic;
	NSButton *_runBtn;
	NSButton *_cancelBtn;

	// _hParent (the header's readonly host property, its ivar) — set by
	// initWithHost: before the WM_INITDIALOG work asks it for
	// NPPM_GETCURRENTMACROSTATUS (RunMacroDlg.cpp:42).
	// RunMacroDlg.h:60-61 — the two members survive hide/show cycles (the
	// dialog object is created once by the dispatcher). Both start at the
	// reference's initializers (_times 1, _macroIndex 0); an Objective-C ivar
	// block takes no initializer, so init writes them.
	int _times;
	int _macroIndex;
}

- (instancetype)initWithHost:(NppCommandDispatcher *)host
{
	self = [super init];
	if (!self)
		return nil;
	_host = host;
	_times = 1;				// RunMacroDlg.h:60
	_macroIndex = 0;			// RunMacroDlg.h:61
	[self buildControls];
	// WM_INITDIALOG (:58-70).
	[self initMacroList];
	[self setTimesText:_times];
	[_runMultiRadio setState:NSControlStateValueOn];	// setChecked(IDC_M_RUN_MULTI)
	[_timesStatic setTextColor:[self enabledTimesColor]];
	[_window center];									// goToCenter (:67)
	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
}

// ---- build (RunMacroDlg.rc:22-40) -------------------------------------------

- (void)buildControls
{
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Run a Macro Multiple Times"];	// CAPTION (rc:25)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppRunMacroDialogFlippedView *content =
		[[NppRunMacroDialogFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// GROUPBOX "&Macro to run" ... BS_CENTER (rc:28) — the group box is drawn
	// first so the combo sits inside it.
	NSBox *group = [[NSBox alloc] initWithFrame:NSMakeRect(7 * kDLU, 3 * kDLU, 154 * kDLU, 30 * kDLU)];
	[group setTitle:@"Macro to run"];
	[group setTitlePosition:NSAtTop];
	// BS_CENTER centers the group caption (the reference's own style bit).
	[(NSCell *)[group titleCell] setAlignment:NSTextAlignmentCenter];
	[group setBoxType:NSBoxPrimary];
	[content addSubview:group];

	// COMBOBOX IDC_MACRO_COMBO, CBS_DROPDOWNLIST (rc:29).
	_macroCombo = [[NSPopUpButton alloc]
		initWithFrame:NSMakeRect(14 * kDLU, 13 * kDLU, 140 * kDLU, 22 * kDLU)
		    pullsDown:NO];
	[_macroCombo setTarget:self];
	[_macroCombo setAction:@selector(macroSelected:)];	// CBN_SELCHANGE (:169-177)
	[content addSubview:_macroCombo];

	// The two radio buttons (rc:31-33). AppKit groups NSButton radio types by
	// shared superview, which is the Win32 BS_AUTORADIOBUTTON + WS_GROUP run.
	_runMultiRadio = [self radioAt:NSMakeRect(18 * kDLU, 42 * kDLU, 47 * kDLU, 10 * kDLU)
	                         title:@"Run"];
	_runEofRadio = [self radioAt:NSMakeRect(18 * kDLU, 57 * kDLU, 140 * kDLU, 10 * kDLU)
	                       title:@"Run until the end of file"];
	[content addSubview:_runMultiRadio];
	[content addSubview:_runEofRadio];

	// EDITTEXT IDC_M_RUN_TIMES, ES_CENTER | ES_AUTOHSCROLL | ES_NUMBER (rc:35).
	_timesField = [[NSTextField alloc] initWithFrame:NSMakeRect(67 * kDLU, 40 * kDLU, 25 * kDLU, 14 * kDLU)];
	[_timesField setAlignment:NSTextAlignmentCenter];
	[_timesField setFormatter:[[NppRunMacroTimesFormatter alloc] init]];
	[_timesField setTarget:self];
	[_timesField setAction:@selector(timesLostFocus:)];	// EN_KILLFOCUS (:183-193)
	[_timesField setDelegate:(id<NSTextFieldDelegate>)self];
	[content addSubview:_timesField];

	// LTEXT "times" (rc:36) — recoloured, never disabled (see the header).
	_timesStatic = [self labelAt:NSMakeRect(97 * kDLU, 42 * kDLU, 65 * kDLU, 10 * kDLU)
	                       title:@"times"];
	[content addSubview:_timesStatic];

	// DEFPUSHBUTTON "&Run" / PUSHBUTTON "&Cancel" (rc:38-39).
	_runBtn = [self buttonAt:NSMakeRect(32 * kDLU, 75 * kDLU, 50 * kDLU, 14 * kDLU)
	                   title:@"Run"];
	[_runBtn setTarget:self];
	[_runBtn setAction:@selector(runClicked:)];
	[_runBtn setKeyEquivalent:@"\r"];
	_cancelBtn = [self buttonAt:NSMakeRect(86 * kDLU, 75 * kDLU, 50 * kDLU, 14 * kDLU)
	                 title:@"Cancel"];
	[_cancelBtn setTarget:self];
	[_cancelBtn setAction:@selector(cancelClicked:)];
	[_cancelBtn setKeyEquivalent:@"\033"];
	[content addSubview:_runBtn];
	[content addSubview:_cancelBtn];
}

// ---- initMacroList (RunMacroDlg.cpp:35-52) ----------------------------------

- (void)initMacroList
{
	NppParameters& nppParam = NppParameters::getInstance();
	const std::vector<MacroShortcut>& macroList = nppParam.getMacroList();

	[_macroCombo removeAllItems];

	// "Current recorded macro" is only offered while the recorder holds a
	// stopped chain (MacroStatus::RecordingStopped) — and getMacro2Exec below
	// subtracts 1 for exactly that row.
	if (static_cast<MacroStatus>([_host macroStatus]) == MacroStatus::RecordingStopped)
		[_macroCombo addItemWithTitle:@"Current recorded macro"];

	for (size_t i = 0, len = macroList.size(); i < len ; ++i)
		[_macroCombo addItemWithTitle:NSStringFromA(macroList[i].getName())];

	[_macroCombo selectItemAtIndex:0];
	_macroIndex = 0;
}

// ---- doDialog / display (RunMacroDlg.h:34-49) -------------------------------

- (void)doDialog
{
	// The else branch: "Shortcut might have been updated for current session /
	// So reload the macro list (issue #4526)".
	[self initMacroList];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
	[_window center];			// DM_REPOSITION (:47)
}

- (void)hideWindow
{
	[_window orderOut:nil];		// ShowWindow(SW_HIDE)
}

- (BOOL)isWindowVisible
{
	return [_window isVisible] && ![_window isMiniaturized];
}

// ---- seams ------------------------------------------------------------------

- (NSPopUpButton *)macroCombo { return _macroCombo; }
- (NSButton *)runMultiRadio { return _runMultiRadio; }
- (NSButton *)runEofRadio { return _runEofRadio; }
- (NSTextField *)timesField { return _timesField; }
- (NSTextField *)timesStatic { return _timesStatic; }
- (NSButton *)runButton { return _runBtn; }
- (NSButton *)cancelButton { return _cancelBtn; }
- (NSString *)windowTitle { return [_window title]; }

// isCheckedOrNot(IDC_M_RUN_MULTI) (RunMacroDlg.h:53).
- (BOOL)isMulti
{
	return [_runMultiRadio state] == NSControlStateValueOn ? YES : NO;
}

- (int)times
{
	return _times;
}

// getMacro2Exec (RunMacroDlg.cpp:218-222) — the selected row minus the "Current
// recorded macro" row when it is present; -1 means "the chain in the recorder".
- (int)macro2Exec
{
	const bool isCurMacroPresent =
		static_cast<MacroStatus>([_host macroStatus]) == MacroStatus::RecordingStopped;
	return isCurMacroPresent ? (_macroIndex - 1) : _macroIndex;
}

// ---- WM_COMMAND (RunMacroDlg.cpp:135-213) -----------------------------------

// IDC_M_RUN_MULTI / IDC_M_RUN_EOF (:139-155). The reference tests
// `wParam == IDC_M_RUN_MULTI` (the whole WPARAM, whose high word is the BN_CLICKED
// code 0) — same answer as LOWORD for a click, and Cocoa's sender identity makes
// the question unambiguous.
- (void)radioChanged:(id)sender
{
	const bool isRunMulti = (sender == _runMultiRadio);
	if (isRunMulti)
	{
		[_timesField setEnabled:YES];
		_times = [self readTimes];		// GetDlgItemInt (:146)
	}
	else
	{
		[_timesField setEnabled:NO];
	}
	// redrawDlgItem(IDC_TIMES_STATIC) — the colour swap that stands in for
	// EnableWindow on the label (:152 + the WM_CTLCOLORSTATIC branch :92-98).
	[_timesStatic setTextColor:isRunMulti ? [self enabledTimesColor] : [self disabledTimesColor]];
}

// EN_CHANGE (:195-199) — _times = max(field, 1), so an empty or zero field runs
// once without ever rewriting what the user sees.
- (void)timesChanged:(id)sender
{
	_times = std::max<int>([self readTimes], 1);
}

// EN_KILLFOCUS (:183-193) — a value below 1 is corrected in the field.
- (void)timesLostFocus:(id)sender
{
	const int times = [self readTimes];
	if (times < 1)
	{
		[self setTimesText:1];
		return;
	}
}

// CBN_SELCHANGE on IDC_MACRO_COMBO (:169-177).
- (void)macroSelected:(id)sender
{
	_macroIndex = static_cast<int>([_macroCombo indexOfSelectedItem]);
}

// IDOK (:161-167) — an empty list runs nothing.
- (void)runClicked:(id)sender
{
	if ([_macroCombo numberOfItems] > 0)
		[_host runMacroFromDialog];
}

// IDCANCEL (:157-159) — hide, keep the object (the next doDialog shows the same
// count and selection).
- (void)cancelClicked:(id)sender
{
	[self hideWindow];
}

// The close box is StaticDialog's WM_CLOSE → hide.
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];
	return NO;
}

// ControlTextColour of the enabled/disabled state (the reference's
// onCtlColorDlgStaticText, RunMacroDlg.cpp:96-97).
- (NSColor *)enabledTimesColor
{
	return [NSColor labelColor];
}

- (NSColor *)disabledTimesColor
{
	return [NSColor disabledControlTextColor];
}

// GetDlgItemInt(IDC_M_RUN_TIMES, NULL, FALSE) — a signed read of the digits,
// 0 when the field is empty.
- (int)readTimes
{
	return [[_timesField stringValue] intValue];
}

// SetDlgItemInt(IDC_M_RUN_TIMES, n, FALSE).
- (void)setTimesText:(int)value
{
	[_timesField setStringValue:[NSString stringWithFormat:@"%d", value]];
}

// ---- control factories (the NppGoToLineDialog idiom) ------------------------

- (NSButton *)radioAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *rad = [[NSButton alloc] initWithFrame:frame];
	[rad setButtonType:NSButtonTypeRadio];
	[rad setTitle:title];
	[rad setFont:[NSFont systemFontOfSize:11]];
	[rad setTarget:self];
	[rad setAction:action];
	return rad;
}

- (NSButton *)radioAt:(NSRect)frame title:(NSString *)title
{
	return [self radioAt:frame title:title action:@selector(radioChanged:)];
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setFont:[NSFont systemFontOfSize:11]];
	return btn;
}

- (NSTextField *)labelAt:(NSRect)frame title:(NSString *)title
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	[lbl setFont:[NSFont systemFontOfSize:11]];
	[lbl setStringValue:title];
	return lbl;
}

// NSTextFieldDelegate — the reference's EN_CHANGE handler (:195-199).
- (void)controlTextDidChange:(NSNotification *)notification
{
	[self timesChanged:nil];
}

@end
