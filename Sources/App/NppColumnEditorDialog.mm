// NppColumnEditorDialog.mm — see NppColumnEditorDialog.h.
// Line references in comments point at the Windows columnEditor.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppColumnEditorDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppEditorView.h"
#import "NppViewManager.h"

#include "NppCommon.h"	// string2wstring / wstring2string

#include <algorithm>	// std::sort (SortInPositionOrder/SortInSelectOrder)
#include <memory>	// std::unique_ptr line buffers (:237/:349)
#include <string>
#include <vector>

namespace
{
	// rc template: DIALOGEX 0, 0, 220, 214 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 220 * kDLU;
	constexpr CGFloat kDlgH = 214 * kDLU;

	std::wstring WFromNSString(NSString *s)
	{
		if (!s)
			return std::wstring();
		const char *u8 = [s UTF8String];
		return u8 ? string2wstring(u8) : std::wstring();
	}

	NSString *NSStringFromW(const std::wstring &w)
	{
		return [NSString stringWithUTF8String:wstring2string(w).c_str()];
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppFindDialog convention).
@interface NppColumnEditorFlippedView : NSView
@end
@implementation NppColumnEditorFlippedView
- (BOOL)isFlipped { return YES; }
@end

// The EM_SHOWBALLOONTIP stand-in (see the header's mapping notes): a small
// borderless bubble anchored under the offending field, titled
// "Invalid Numeric Entry" (ebt.pszTitle, :796), auto-closed by the
// IDC_COL_BALLONTIP_TIMER 3500 ms lifetime (:577-582).
@interface NppColumnEditorBalloon : NSPanel
@end
@implementation NppColumnEditorBalloon
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@implementation NppColumnEditorDialog
{
	NSWindow *_window;
	BOOL _created;

	NSButton *_textRadio;
	NSButton *_numRadio;
	NSTextField *_textEdit;
	NSButton *_decRadio;
	NSButton *_hexRadio;
	NSButton *_octRadio;
	NSButton *_binRadio;
	NSPopUpButton *_hexCaseCombo;
	NSTextField *_initialField;
	NSTextField *_increaseField;
	NSTextField *_repeatField;
	NSPopUpButton *_leadingCombo;
	NSButton *_okBtn;
	NSButton *_cancelBtn;

	// The four RTEXT labels the reference tints instead of disabling
	// (WM_CTLCOLORSTATIC :112-125 — the blurry-text workaround).
	std::vector<NSTextField *> _numStatics;

	NppColumnEditorBalloon *_balloon;		// _hCurrentBalloonTip
	NSTextField *_balloonTipLabel;
	NSTimer *_flashTimer;			// IDT_COL_FLASH_TIMER (250 ms)
	NSTimer *_balloonTimer;			// IDC_COL_BALLONTIP_TIMER (3500 ms)
	NSTextField *_flashedField;		// whichFlashRed
	NSUInteger _validationErrorCount;
	NSString *_lastValidationErrorText;
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	[self buildControls];
	[self initDialogState];		// WM_INITDIALOG (:61-113) — runs once
	_created = YES;
	return self;
}

// ---- build (columnEditor.rc IDD_COLUMNEDIT) ---------------------------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:23) — titled, closable, not
	// resizable; the close box hides the window (StaticDialog WM_CLOSE).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Column / Multi-Selection Editor"];	// CAPTION (rc:25)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppColumnEditorFlippedView *content =
		[[NppColumnEditorFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// "&Text to Insert" + group box + edit (rc:28-31).
	_textRadio = [self radioAt:NSMakeRect(13 * kDLU, 6 * kDLU, 124 * kDLU, 12)
	                 title:@"Text to Insert"
	                action:@selector(mainRadioChanged:)];
	NSBox *textGrp = [[NSBox alloc] initWithFrame:NSMakeRect(8 * kDLU, 14 * kDLU, 124 * kDLU, 46 * kDLU)];
	[textGrp setBoxType:NSBoxPrimary];
	[textGrp setTitlePosition:NSNoTitle];
	_textEdit = [[NSTextField alloc] initWithFrame:NSMakeRect(20 * kDLU, 32 * kDLU, 97 * kDLU, 16)];
	[_textEdit setTarget:self];
	[_textEdit setAction:nil];
	[_textEdit setDelegate:self];

	// DEFPUSHBUTTON "OK" / PUSHBUTTON "Cancel" (rc:44-45).
	_okBtn = [self buttonAt:NSMakeRect(142 * kDLU, 18 * kDLU, 70 * kDLU, 16)
	                  title:@"OK"
	                 action:@selector(okClicked:)];
	[_okBtn setKeyEquivalent:@"\r"];
	_cancelBtn = [self buttonAt:NSMakeRect(142 * kDLU, 36 * kDLU, 70 * kDLU, 16)
	                     title:@"Cancel"
	                    action:@selector(cancelClicked:)];

	// "&Number to Insert" + the big group box (rc:29/:38).
	_numRadio = [self radioAt:NSMakeRect(13 * kDLU, 68 * kDLU, 204 * kDLU, 12)
	                title:@"Number to Insert"
	               action:@selector(mainRadioChanged:)];
	NSBox *numGrp = [[NSBox alloc] initWithFrame:NSMakeRect(8 * kDLU, 77 * kDLU, 204 * kDLU, 130 * kDLU)];
	[numGrp setBoxType:NSBoxPrimary];
	[numGrp setTitlePosition:NSNoTitle];

	// GROUPBOX "Format" (rc:32) + the four base radios + the Hex-Case
	// dropdown (rc:33-37).
	NSBox *formatGrp = [[NSBox alloc] initWithFrame:NSMakeRect(16 * kDLU, 86 * kDLU, 188 * kDLU, 44 * kDLU)];
	[formatGrp setTitle:@"Format"];
	[formatGrp setTitlePosition:NSAtTop];
	[formatGrp setBoxType:NSBoxPrimary];

	_decRadio = [self radioAt:NSMakeRect(27 * kDLU, 99 * kDLU, 50 * kDLU, 12)
	                title:@"Dec"
	               action:@selector(formatRadioChanged:)];
	_hexRadio = [self radioAt:NSMakeRect(110 * kDLU, 99 * kDLU, 50 * kDLU, 12)
	                title:@"Hex"
	               action:@selector(formatRadioChanged:)];
	_octRadio = [self radioAt:NSMakeRect(27 * kDLU, 114 * kDLU, 50 * kDLU, 12)
	                title:@"Oct"
	               action:@selector(formatRadioChanged:)];
	_binRadio = [self radioAt:NSMakeRect(110 * kDLU, 114 * kDLU, 50 * kDLU, 12)
	                title:@"Bin"
	               action:@selector(formatRadioChanged:)];
	_hexCaseCombo = [self comboAt:NSMakeRect(150 * kDLU, 96 * kDLU, 44 * kDLU, 22)
	                       action:@selector(hexCaseChanged:)];
	[_hexCaseCombo addItemsWithTitles:@[ @"a-f", @"A-F" ]];	// :107-108

	// The four RTEXT labels + three edits + the Leading combo (rc:39-43).
	_initialField = [self plainFieldAt:NSMakeRect(90 * kDLU, 138 * kDLU, 38 * kDLU, 16)];
	_increaseField = [self plainFieldAt:NSMakeRect(90 * kDLU, 155 * kDLU, 38 * kDLU, 16)];
	_repeatField = [self plainFieldAt:NSMakeRect(90 * kDLU, 172 * kDLU, 38 * kDLU, 16)];
	_leadingCombo = [self comboAt:NSMakeRect(90 * kDLU, 188 * kDLU, 100 * kDLU, 22)
	                       action:@selector(leadingChanged:)];
	[_leadingCombo addItemsWithTitles:@[ @"None", @"Zeros", @"Spaces" ]];	// :80-82

	NSTextField *initStatic = [self labelAt:NSMakeRect(10 * kDLU, 140 * kDLU, 76 * kDLU, 12)
	                                  title:@"Initial number:"];
	NSTextField *incrStatic = [self labelAt:NSMakeRect(10 * kDLU, 157 * kDLU, 75 * kDLU, 12)
	                                  title:@"Increase by:"];
	NSTextField *repeatStatic = [self labelAt:NSMakeRect(10 * kDLU, 174 * kDLU, 75 * kDLU, 12)
	                                    title:@"Repeat:"];
	NSTextField *leadingStatic = [self labelAt:NSMakeRect(10 * kDLU, 190 * kDLU, 75 * kDLU, 12)
	                                     title:@"Leading:"];
	_numStatics = { initStatic, incrStatic, repeatStatic, leadingStatic };

	for (NSView *v in @[ textGrp, numGrp, formatGrp,
	                     _textRadio, _numRadio, _textEdit, _decRadio, _hexRadio,
	                     _octRadio, _binRadio, _hexCaseCombo, initStatic,
	                     _initialField, incrStatic, _increaseField, repeatStatic,
	                     _repeatField, leadingStatic, _leadingCombo,
	                     _okBtn, _cancelBtn ])
		[content addSubview:v];
}

// ---- WM_INITDIALOG (:61-113) -------------------------------------------------

- (void)initDialogState
{
	ColumnEditorParam colEditParam = NppParameters::getInstance().getColumnEditParam();

	[_textEdit setStringValue:NSStringFromW(colEditParam._insertedTextContent)];

	[self setNumericFields:colEditParam];

	NSInteger curSel = 0;
	switch (colEditParam._leadingChoice)
	{
		using enum ColumnEditorParam::leadingChoice;
		case noneLeading: { curSel = 0; break; }
		case zeroLeading: { curSel = 1; break; }
		case spaceLeading: { curSel = 2; break; }
		default : { curSel = 0; break; }
	}
	[_leadingCombo selectItemAtIndex:curSel];

	NSButton *format = _decRadio;
	using enum NumBase;
	if ((colEditParam._formatChoice == BASE_16) || (colEditParam._formatChoice == BASE_16_UPPERCASE))	// either BASE_16 or BASE_16_UC
		format = _hexRadio;
	else if (colEditParam._formatChoice == BASE_08)
		format = _octRadio;
	else if (colEditParam._formatChoice == BASE_02)
		format = _binRadio;
	[format setState:NSControlStateValueOn];

	// populate the Hex-Case dropdown and activate correct case (:107-110)
	[_hexCaseCombo selectItemAtIndex:colEditParam._formatChoice == BASE_16_UPPERCASE ? 1 : 0];

	[self switchTo:colEditParam._mainChoice];

	[_window center];	// goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) (:112)
}

// ---- doDialog / display (columnEditor.h:40-45, .cpp:48-55) ------------------

- (void)doDialog
{
	// The reference creates the dialog on first IDM_EDIT_COLUMNMODE
	// (NppCommands.cpp:1941-1942); the port builds it in init.
	// const bool isTextMode = isCheckedOrNot(IDC_COL_TEXT_RADIO);
	const BOOL isTextMode = [self isCheckedOrNot:_textRadio];

	if (![_window isVisible])
	{
		// display(true): the reference's SetFocus(ID_GOLINE_EDIT) targets a
		// control this dialog's template does not contain (GetDlgItem ->
		// NULL), and DM_REPOSITION centers — the port centers; the focus
		// then lands on the field below, as the reference's next line does.
		[_window center];
		NppInstallDialogKeyLoop(_window);
		[_window makeKeyAndOrderFront:nil];
		NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
	}
	[_window makeFirstResponder:isTextMode ? _textEdit : _initialField];
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isWindowVisible { return [_window isVisible]; }

- (void)hideBalloon
{
	if (_balloon)
	{
		[_balloon orderOut:nil];
		[_balloonTimer invalidate];
		_balloonTimer = nil;
	}
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];	// close box == IDCANCEL with no balloon (StaticDialog)
	return NO;
}

// ---- control factories (the NppFindCharsInRangeDialog idiom) ----------------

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

- (NSPopUpButton *)comboAt:(NSRect)frame action:(SEL)action
{
	NSPopUpButton *cb = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
	[cb setControlSize:NSControlSizeSmall];
	[cb setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[cb setTarget:self];
	[cb setAction:action];
	return cb;
}

- (NSTextField *)plainFieldAt:(NSRect)frame
{
	NSTextField *tf = [[NSTextField alloc] initWithFrame:frame];
	[tf setTarget:self];
	[tf setDelegate:self];
	return tf;
}

// RTEXT — right-aligned, non-editable label.
- (NSTextField *)labelAt:(NSRect)frame title:(NSString *)title
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	[lbl setAlignment:NSTextAlignmentRight];
	[lbl setStringValue:title];
	return lbl;
}

- (BOOL)isCheckedOrNot:(NSButton *)button
{
	return button.state == NSControlStateValueOn;
}

// ---- WM_COMMAND radio/combo handlers (:290-317, :536-556) --------------------

- (void)mainRadioChanged:(NSButton *)sender
{
	// The pair is one BS_AUTORADIOBUTTON group — AppKit needs manual
	// normalization (the NppFindCharsInRangeDialog convention).
	[_textRadio setState:sender == _textRadio ? NSControlStateValueOn : NSControlStateValueOff];
	[_numRadio setState:sender == _numRadio ? NSControlStateValueOn : NSControlStateValueOff];

	ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();
	colEditParam._mainChoice = (sender == _textRadio) ? activeText : activeNumeric;
	[self switchTo:colEditParam._mainChoice];
}

- (void)formatRadioChanged:(NSButton *)sender
{
	[_decRadio setState:sender == _decRadio ? NSControlStateValueOn : NSControlStateValueOff];
	[_hexRadio setState:sender == _hexRadio ? NSControlStateValueOn : NSControlStateValueOff];
	[_octRadio setState:sender == _octRadio ? NSControlStateValueOn : NSControlStateValueOff];
	[_binRadio setState:sender == _binRadio ? NSControlStateValueOn : NSControlStateValueOff];

	ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();
	using enum NumBase;
	colEditParam._formatChoice = BASE_10; // dec
	if (sender == _hexRadio)
		colEditParam._formatChoice = [self getHexCase];	// will pick appropriate UC or LC version of hex
	else if (sender == _octRadio)
		colEditParam._formatChoice = BASE_08;
	else if (sender == _binRadio)
		colEditParam._formatChoice = BASE_02;

	[self setNumericFields:colEditParam];	// reformat the field text to be based on the new radix
	// enable combobox only if hex is chosen (:314)
	[_hexCaseCombo setEnabled:sender == _hexRadio];
}

- (void)hexCaseChanged:(NSPopUpButton *)sender
{
	using enum NumBase;
	ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();
	if (colEditParam._formatChoice == BASE_16 || colEditParam._formatChoice == BASE_16_UPPERCASE)
		colEditParam._formatChoice = [self getHexCase];

	[self setNumericFields:colEditParam];	// want the GUI fields to update case when combobox changes
}

- (void)leadingChanged:(NSPopUpButton *)sender
{
	ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();
	colEditParam._leadingChoice = [self getLeading];
}

// EN_CHANGE (:446-531) — the three numeric fields + the text edit persist
// live into ColumnEditorParam; an invalid edit reverts from the param and
// flashes + balloons.
- (void)controlTextDidChange:(NSNotification *)notification
{
	NSTextField *field = notification.object;
	ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();

	if (field == _textEdit)
	{
		const std::wstring content = WFromNSString([field stringValue]);
		colEditParam._insertedTextContent = content;
		[_okBtn setEnabled:!content.empty()];	// EnableWindow(IDOK, str[0])
		return;
	}

	int whichField = 0;	// 1 initial, 2 increase, 3 repeat
	if (field == _initialField) whichField = 1;
	else if (field == _increaseField) whichField = 2;
	else if (field == _repeatField) whichField = 3;
	else return;

	const std::wstring str = WFromNSString([field stringValue]);

	if (str.empty())
	{
		if (whichField == 1) colEditParam._initialNum = -1;
		else if (whichField == 2) colEditParam._increaseNum = -1;
		else colEditParam._repeatNum = -1;
		return;
	}

	int num = [self getNumericFieldValueFromText:colEditParam._formatChoice text:str];
	if (num == -1)
	{
		num = whichField == 1 ? colEditParam._initialNum
		    : whichField == 2 ? colEditParam._increaseNum : colEditParam._repeatNum;
		[self setNumericFields:colEditParam];	// reformat the strings to eliminate error
		[self sendValidationErrorMessage:field formatChoice:colEditParam._formatChoice text:str];
	}

	if (whichField == 1) colEditParam._initialNum = num;
	else if (whichField == 2) colEditParam._increaseNum = num;
	else colEditParam._repeatNum = num;
}

// Escape (IDCANCEL, :184-197): a visible balloon tip is hidden first; only
// then the dialog.
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView
                doCommandBySelector:(SEL)commandSelector
{
	if (commandSelector == @selector(cancelOperation:))
	{
		if (_balloon && [_balloon isVisible])
			[self hideBalloon];
		else
			[self hideWindow];
		return YES;
	}
	return NO;
}

// ---- switchTo (:589-628) -----------------------------------------------------

- (void)switchTo:(BOOL)toText
{
	[_textEdit setEnabled:toText];
	[_textRadio setState:toText ? NSControlStateValueOn : NSControlStateValueOff];

	[_numRadio setState:toText ? NSControlStateValueOff : NSControlStateValueOn];
	[_initialField setEnabled:!toText];
	[_increaseField setEnabled:!toText];
	[_repeatField setEnabled:!toText];
	[_decRadio setEnabled:!toText];
	[_hexRadio setEnabled:!toText];
	[_octRadio setEnabled:!toText];
	[_binRadio setEnabled:!toText];
	[_leadingCombo setEnabled:!toText];
	[_okBtn setEnabled:!toText || !NppParameters::getInstance().getColumnEditParam()._insertedTextContent.empty()];

	[_hexCaseCombo setEnabled:(!toText && [self isCheckedOrNot:_hexRadio])];

	// ::SetFocus(toText?hText:hNum) (:613)
	[_window makeFirstResponder:toText ? _textEdit : _initialField];

	// The four statics: the reference redraws them with the enabled tint
	// (WM_CTLCOLORSTATIC isTextEnabled = isCheckedOrNot(IDC_COL_NUM_RADIO)).
	for (NSTextField *lbl : _numStatics)
		[lbl setTextColor:!toText ? NSColor.labelColor : NSColor.disabledControlTextColor];
}

// ---- the reference's protected accessors -------------------------------------

- (NumBase)getFormat
{
	using enum NumBase;
	NumBase f = BASE_10; // Dec by default
	if ([self isCheckedOrNot:_hexRadio])
		f = [self getHexCase];	// will give BASE_16 or BASE_16_UC, depending on case selector
	else if ([self isCheckedOrNot:_octRadio])
		f = BASE_08;
	else if ([self isCheckedOrNot:_binRadio])
		f = BASE_02;
	return f;
}

- (NumBase)getHexCase
{
	using enum NumBase;
	const NSInteger curSel = [_hexCaseCombo indexOfSelectedItem];
	return (curSel == 1) ? BASE_16_UPPERCASE : BASE_16;
}

- (ColumnEditorParam::leadingChoice)getLeading
{
	using enum ColumnEditorParam::leadingChoice;
	ColumnEditorParam::leadingChoice leading = noneLeading;
	const NSInteger curSel = [_leadingCombo indexOfSelectedItem];
	switch (curSel)
	{
		case 0:
		default:
			leading = noneLeading;
			break;
		case 1:
			leading = zeroLeading;
			break;
		case 2:
			leading = spaceLeading;
			break;
	}
	return leading;
}

- (void)setNumericFields:(const ColumnEditorParam &)colEditParam
{
	using enum NumBase;
	if (colEditParam._formatChoice == BASE_10)
	{
		// SetDlgItemInt(..., FALSE) — unsigned decimal (:683-695).
		[_initialField setStringValue:colEditParam._initialNum != -1
			? [NSString stringWithFormat:@"%u", static_cast<unsigned int>(colEditParam._initialNum)] : @""];
		[_increaseField setStringValue:colEditParam._increaseNum != -1
			? [NSString stringWithFormat:@"%u", static_cast<unsigned int>(colEditParam._increaseNum)] : @""];
		[_repeatField setStringValue:colEditParam._repeatNum != -1
			? [NSString stringWithFormat:@"%u", static_cast<unsigned int>(colEditParam._repeatNum)] : @""];
	}
	else
	{
		size_t base = 10;
		switch (colEditParam._formatChoice)
		{
			case BASE_16:		// hex
			case BASE_16_UPPERCASE:	// or hex w/ uppercase A-F
				base = 16;
				break;
			case BASE_08:		// oct
				base = 8;
				break;
			case BASE_02:		// bin
				base = 2;
				break;
			default:
				base = 10;
				break;
		}
		const bool useUpper = (colEditParam._formatChoice == BASE_16_UPPERCASE);

		static constexpr int stringSize = 1024;
		wchar_t str[stringSize]{};

		// The reference formats each field with its own digit width and the
		// current leading choice (variedFormatNumber2String, :711-737).
		if (colEditParam._initialNum != -1)
		{
			nppVariedFormatNumber2String<wchar_t>(str, stringSize, colEditParam._initialNum, base, useUpper,
				nppGetNbDigits(colEditParam._initialNum, base), [self getLeading]);
			[_initialField setStringValue:NSStringFromW(str)];
		}
		else
			[_initialField setStringValue:@""];

		if (colEditParam._increaseNum != -1)
		{
			nppVariedFormatNumber2String<wchar_t>(str, stringSize, colEditParam._increaseNum, base, useUpper,
				nppGetNbDigits(colEditParam._increaseNum, base), [self getLeading]);
			[_increaseField setStringValue:NSStringFromW(str)];
		}
		else
			[_increaseField setStringValue:@""];

		if (colEditParam._repeatNum != -1)
		{
			nppVariedFormatNumber2String<wchar_t>(str, stringSize, colEditParam._repeatNum, base, useUpper,
				nppGetNbDigits(colEditParam._repeatNum, base), [self getLeading]);
			[_repeatField setStringValue:NSStringFromW(str)];
		}
		else
			[_repeatField setStringValue:@""];
	}
}

// Convert the string to an integer, depending on base (:748-790).
- (int)getNumericFieldValueFromText:(NumBase)formatChoice text:(const std::wstring &)str
{
	if (str.empty())
		return 0;

	int base = 0;

	switch (formatChoice)
	{
		using enum NumBase;
		case BASE_16:
		case BASE_16_UPPERCASE:
			base = 16;
			break;
		case BASE_08:
			base = 8;
			break;
		case BASE_02:
			base = 2;
			break;
		default:
			base = 10;
			break;
	}

	size_t end = 0;
	// convert string in base to int value; on error, return -1
	try {
		const int num = std::stoi(str, &end, base);
		if (end != str.length())
			return -1;
		return num;
	}
	catch (std::invalid_argument const&)
	{
		return -1;
	}
	catch (std::out_of_range const&)
	{
		return -1;
	}
}

// ---- sendValidationErrorMessage (:791-847) -----------------------------------
// EM_SHOWBALLOONTIP + the 250 ms red flash (IDT_COL_FLASH_TIMER) + the 3500 ms
// tip lifetime (IDC_COL_BALLONTIP_TIMER) -> bubble panel + field background
// flash with the identical lifetimes (see the header's mapping notes).

- (void)sendValidationErrorMessage:(NSTextField *)whichField
                          formatChoice:(NumBase)formatChoice
                                text:(const std::wstring &)str
{
	const wchar_t* wcRadixNote = nullptr;
	switch (formatChoice)
	{
		using enum NumBase;
		case BASE_16:
		case BASE_16_UPPERCASE:
			wcRadixNote = L"Hex numbers use 0-9, A-F!";
			break;
		case BASE_08:
			wcRadixNote = L"Oct numbers only use 0-7!";
			break;
		case BASE_02:
			wcRadixNote = L"Bin numbers only use 0-1!";
			break;
		default:
			wcRadixNote = L"Decimal numbers only use 0-9!";
			break;
	}

	std::wstring msg;
	if (!str.empty())
	{
		msg = L"Entered string \"" + str + L"\":\n";
		msg += wcRadixNote;
	}

	++_validationErrorCount;
	_lastValidationErrorText = NSStringFromW(msg);

	// The red flash (WM_CTLCOLOREDIT hRedBrush + the 250 ms timer that ends
	// it, :115-121 + :560-572).
	[_flashTimer invalidate];
	if (_flashedField && _flashedField != whichField)
		[self restoreFlashedField];
	_flashedField = whichField;
	[whichField setDrawsBackground:YES];
	[whichField setBackgroundColor:NSColor.redColor];
	_flashTimer = [NSTimer scheduledTimerWithTimeInterval:0.25
	                                             target:self
                                           selector:@selector(flashEnded)
                                           userInfo:nil
                                            repeats:NO];

	// The balloon tip panel, anchored under the field's bottom edge.
	[self hideBalloon];
	if (!_balloon)
	{
		_balloon = [[NppColumnEditorBalloon alloc]
			initWithContentRect:NSMakeRect(0, 0, 260, 56)
			styleMask:NSWindowStyleMaskBorderless
			backing:NSBackingStoreBuffered
			  defer:NO];
		[_balloon setReleasedWhenClosed:NO];
		[_balloon setFloatingPanel:YES];
		[_balloon setHidesOnDeactivate:YES];

		NSTextField *tipLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(8, 6, 244, 44)];
		[tipLabel setBezeled:NO];
		[tipLabel setDrawsBackground:NO];
		[tipLabel setEditable:NO];
		[tipLabel setSelectable:NO];
		[[tipLabel cell] setWraps:YES];
		[[tipLabel cell] setLineBreakMode:NSLineBreakByWordWrapping];
		[[_balloon contentView] addSubview:tipLabel];
		_balloonTipLabel = tipLabel;
	}
	[_balloonTipLabel setStringValue:
		[NSString stringWithFormat:@"Invalid Numeric Entry\n%@", _lastValidationErrorText ?: @""]];

	NSRect fieldInWindow = [whichField convertRect:whichField.bounds toView:nil];
	NSPoint screenOrigin = [_window convertPointToScreen:NSMakePoint(NSMinX(fieldInWindow), NSMinY(fieldInWindow) - 60)];
	[_balloon setFrameOrigin:screenOrigin];
	[_balloon orderFront:nil];
	_balloonTimer = [NSTimer scheduledTimerWithTimeInterval:3.5
		                                             target:self
                                           selector:@selector(balloonEnded)
                                           userInfo:nil
                                            repeats:NO];
}

- (void)restoreFlashedField
{
	if (_flashedField)
	{
		[_flashedField setDrawsBackground:NO];
		[_flashedField setBackgroundColor:NSColor.textBackgroundColor];
		_flashedField = nil;
	}
}

// IDT_COL_FLASH_TIMER: "keep the ID for the one whose flash is ending...
// must be 0 before the redraw, otherwise it will maintain color" (:564-571).
- (void)flashEnded
{
	[self restoreFlashedField];
}

// IDC_COL_BALLONTIP_TIMER — EM_HIDEBALLOONTIP (:574-582).
- (void)balloonEnded
{
	[self hideBalloon];
}

// ---- IDOK (:190-417) ----------------------------------------------------------

- (void)okClicked:(nullable id)sender
{
	NppEditorView *ev = _viewManager.editView;
	if (!ev)
		return;
	ScintillaEditView *engine = [ev nppEngine];

	[ev beginUndoAction];	// SCI_BEGINUNDOACTION (:192)

	const bool isTextMode = [self isCheckedOrNot:_textRadio];

	if (isTextMode)
	{
		// WM_GETTEXT (stringSize 1024 — the field has no length limit in
		// AppKit, the rc's ES_AUTOHSCROLL field realistically never hits it).
		const std::string str = wstring2string(WFromNSString([_textEdit stringValue]));

		[self hideWindow];

		if ([ev execute:SCI_SELECTIONISRECTANGLE] || [ev execute:SCI_GETSELECTIONS] > 1)
		{
			NppColumnModeInfos colInfos = [ev getColumnModeSelectInfo];
			std::sort(colInfos.begin(), colInfos.end(), NppSortInPositionOrder());
			[ev columnReplace:colInfos text:str.c_str()];
			std::sort(colInfos.begin(), colInfos.end(), NppSortInSelectOrder());
			[ev setMultiSelections:colInfos];
		}
		else
		{
			const intptr_t cursorPos = [ev execute:SCI_GETCURRENTPOS];
			const intptr_t cursorCol = [ev execute:SCI_GETCOLUMN withW:(uptr_t)cursorPos];
			const intptr_t cursorLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)cursorPos];
			const intptr_t endPos = [ev execute:SCI_GETLENGTH];
			const intptr_t endLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];

			static constexpr int lineAllocatedLen = 1024;
			auto line = std::make_unique<char[]>(lineAllocatedLen);

			for (size_t i = cursorLine; i <= static_cast<size_t>(endLine); ++i)
			{
				const intptr_t lineBegin = [ev execute:SCI_POSITIONFROMLINE withW:i];
				const intptr_t lineEnd = [ev execute:SCI_GETLINEENDPOSITION withW:i];

				const intptr_t lineEndCol = [ev execute:SCI_GETCOLUMN withW:(uptr_t)lineEnd];
				const intptr_t lineLen = lineEnd - lineBegin + 1;

				if (lineLen > lineAllocatedLen)
					line.reset(new char[lineLen]);

				// getGenericText(char*, lineLen, lineBegin, lineEnd) — the
				// target-text read (the reference's getText + strncpy_s).
				[ev execute:SCI_SETTARGETRANGE withW:(uptr_t)lineBegin withL:lineEnd];
				[ev execute:SCI_GETTARGETTEXT withW:0 withL:(sptr_t)line.get()];
				std::string s2r(line.get());

				if (lineEndCol < cursorCol)
				{
					s2r.append(static_cast<size_t>(cursorCol - lineEndCol), ' ');
					s2r.append(str);
				}
				else
				{
					const intptr_t posAbs2Start = [ev execute:SCI_FINDCOLUMN withW:(uptr_t)i withL:cursorCol];
					intptr_t posRelative2Start = posAbs2Start - lineBegin;
					if (posRelative2Start > static_cast<long long>(s2r.length()))
						posRelative2Start = static_cast<intptr_t>(s2r.length());

					s2r.insert(static_cast<size_t>(posRelative2Start), str);
				}
				// replaceTarget(s2r, lineBegin, lineEnd) — the std::string
				// overload (raw byte REPLACETARGET, :2941-2949).
				[ev execute:SCI_SETTARGETRANGE withW:(uptr_t)lineBegin withL:lineEnd];
				[ev execute:SCI_REPLACETARGET withW:(uptr_t)-1 withL:(sptr_t)s2r.c_str()];
			}
		}
	}
	else
	{
		ColumnEditorParam& colEditParam = NppParameters::getInstance().getColumnEditParam();

		const int initialNumber = [self getNumericFieldValueFromText:colEditParam._formatChoice
		                                                        text:WFromNSString([_initialField stringValue])];
		if (initialNumber == -1)
		{
			[self sendValidationErrorMessage:_initialField formatChoice:colEditParam._formatChoice
			                            text:WFromNSString([_initialField stringValue])];
			[ev endUndoAction];
			return;
		}

		const int increaseNumber = [self getNumericFieldValueFromText:colEditParam._formatChoice
		                                                        text:WFromNSString([_increaseField stringValue])];
		if (increaseNumber == -1)
		{
			[self sendValidationErrorMessage:_increaseField formatChoice:colEditParam._formatChoice
			                            text:WFromNSString([_increaseField stringValue])];
			[ev endUndoAction];
			return;
		}

		int repeat = [self getNumericFieldValueFromText:colEditParam._formatChoice
		                                          text:WFromNSString([_repeatField stringValue])];
		if (repeat == -1)
		{
			[self sendValidationErrorMessage:_repeatField formatChoice:colEditParam._formatChoice
			                            text:WFromNSString([_repeatField stringValue])];
			[ev endUndoAction];
			return;
		}

		if (repeat == 0)
		{
			repeat = 1; // Without this we might get an infinite loop while calculating the set "numbers" below. (:304)
		}

		const NumBase format = [self getFormat];
		[self hideWindow];

		if ([ev execute:SCI_SELECTIONISRECTANGLE] || [ev execute:SCI_GETSELECTIONS] > 1)
		{
			NppColumnModeInfos colInfos = [ev getColumnModeSelectInfo];

			// If there is no column mode info available, no need to do
			// anything (:321 — the "select column properly" note).
			if (colInfos.size() > 0)
			{
				std::sort(colInfos.begin(), colInfos.end(), NppSortInPositionOrder());
				[ev columnReplace:colInfos initial:static_cast<size_t>(initialNumber)
				             incr:static_cast<size_t>(increaseNumber) repeat:static_cast<size_t>(repeat)
				             format:format lead:[self getLeading]];
				std::sort(colInfos.begin(), colInfos.end(), NppSortInSelectOrder());
				[ev setMultiSelections:colInfos];
			}
		}
		else
		{
			const intptr_t cursorPos = [ev execute:SCI_GETCURRENTPOS];
			const intptr_t cursorCol = [ev execute:SCI_GETCOLUMN withW:(uptr_t)cursorPos];
			const intptr_t cursorLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)cursorPos];
			const intptr_t endPos = [ev execute:SCI_GETLENGTH];
			const intptr_t endLine = [ev execute:SCI_LINEFROMPOSITION withW:(uptr_t)endPos];

			// Compute the numbers to be placed at each column. (:332-347)
			std::vector<size_t> numbers;

			size_t curNumber = initialNumber;
			const size_t kiMaxSize = 1 + static_cast<size_t>(endLine) - static_cast<size_t>(cursorLine);
			while (numbers.size() < kiMaxSize)
			{
				for (int i = 0; i < repeat; i++)
				{
					numbers.push_back(curNumber);

					if (numbers.size() >= kiMaxSize)
						break;
				}
				curNumber += increaseNumber;
			}

			static constexpr int lineAllocatedLen = 1024;
			auto line = std::make_unique<wchar_t[]>(lineAllocatedLen);

			size_t base = 10;
			bool useUppercase = false;
			using enum NumBase;
			if (format == BASE_16)
				base = 16;
			else if (format == BASE_08)
				base = 8;
			else if (format == BASE_02)
				base = 2;
			else if (format == BASE_16_UPPERCASE)
			{
				base = 16;
				useUppercase = true;
			}

			const size_t endNumber = *numbers.rbegin();
			const size_t nbEnd = nppGetNbDigits(endNumber, base);
			const size_t nbInit = nppGetNbDigits(static_cast<size_t>(initialNumber), base);
			const size_t nb = std::max<size_t>(nbInit, nbEnd);

			static constexpr int stringSize = 1024;
			wchar_t str[stringSize]{};

			for (size_t i = cursorLine; i <= static_cast<size_t>(endLine); ++i)
			{
				const intptr_t lineBegin = [ev execute:SCI_POSITIONFROMLINE withW:i];
				const intptr_t lineEnd = [ev execute:SCI_GETLINEENDPOSITION withW:i];

				const intptr_t lineEndCol = [ev execute:SCI_GETCOLUMN withW:(uptr_t)lineEnd];
				const intptr_t lineLen = lineEnd - lineBegin + 1;

				if (lineLen > lineAllocatedLen)
					line.reset(new wchar_t[lineLen]);

				engine->getGenericText(line.get(), static_cast<size_t>(lineLen),
				                       static_cast<size_t>(lineBegin), static_cast<size_t>(lineEnd),
				                       nullptr, nullptr);

				std::wstring s2r(line.get());

				//
				// Calcule wstring
				//
				nppVariedFormatNumber2String<wchar_t>(str, stringSize, numbers.at(i - cursorLine),
				                                      base, useUppercase, nb, [self getLeading]);

				if (lineEndCol < cursorCol)
				{
					s2r.append(static_cast<size_t>(cursorCol - lineEndCol), L' ');
					s2r.append(str);
				}
				else
				{
					const intptr_t posAbs2Start = [ev execute:SCI_FINDCOLUMN withW:(uptr_t)i withL:cursorCol];
					intptr_t posRelative2Start = posAbs2Start - lineBegin;
					if (posRelative2Start > static_cast<long long>(s2r.length()))
						posRelative2Start = static_cast<intptr_t>(s2r.length());

					// The reference inserts at the byte-derived offset even
					// though s2r is the wchar string (columnEditor.cpp:407)
					// — the same placement on ASCII lines, the identical
					// quirk on non-ASCII ones (1:1).
					s2r.insert(static_cast<size_t>(posRelative2Start), str);
				}

				engine->replaceTarget(s2r.c_str(), lineBegin, lineEnd);
			}
		}
	}

	[ev endUndoAction];
	[ev grabFocus];		// _pEditView->grabFocus() (:415)
}

- (void)cancelClicked:(nullable id)sender
{
	// IDCANCEL (:184-197): balloon first, dialog second.
	if (_balloon && [_balloon isVisible])
		[self hideBalloon];
	else
		[self hideWindow];
}

// ---- suite seams --------------------------------------------------------------

- (NSUInteger)validationErrorCount { return _validationErrorCount; }
- (nullable NSString *)lastValidationErrorText { return _lastValidationErrorText; }

- (NSButton *)textRadio { return _textRadio; }
- (NSButton *)numRadio { return _numRadio; }
- (NSTextField *)textEdit { return _textEdit; }
- (NSButton *)decRadio { return _decRadio; }
- (NSButton *)hexRadio { return _hexRadio; }
- (NSButton *)octRadio { return _octRadio; }
- (NSButton *)binRadio { return _binRadio; }
- (NSPopUpButton *)hexCaseCombo { return _hexCaseCombo; }
- (NSTextField *)initialField { return _initialField; }
- (NSTextField *)increaseField { return _increaseField; }
- (NSTextField *)repeatField { return _repeatField; }
- (NSPopUpButton *)leadingCombo { return _leadingCombo; }
- (NSButton *)okButton { return _okBtn; }

@end
