// NppFindInFinderDialog.mm — see NppFindInFinderDialog.h.
// Line references in comments point at the Windows FindReplaceDlg.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppFindInFinderDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppSearchResultWindow.h"

#include "NppCommon.h"	// string2wstring / wstring2string

namespace
{
	// rc template: DIALOGEX 0, 0, 365, 124 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 365 * kDLU;
	constexpr CGFloat kDlgH = 124 * kDLU;

	NSString *FiFStr(const std::wstring &w)
	{
		return [NSString stringWithUTF8String:wstring2string(w).c_str()];
	}
	std::wstring FiFW(NSString *s)
	{
		return string2wstring(std::string([s UTF8String] ?: ""));
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppFindDialog convention).
@interface NppFindInFinderFlippedView : NSView
@end
@implementation NppFindInFinderFlippedView
- (BOOL)isFlipped { return YES; }
@end

@implementation NppFindInFinderDialog
{
	NSWindow *_window;
	NSComboBox *_combo;
	NSButton *_matchLineNum;
	NSButton *_wholeWord;
	NSButton *_matchCase;
	NSButton *_normal;
	NSButton *_extended;
	NSButton *_regex;
	NSButton *_dotNL;
	NSButton *_findAllBtn;
	NSButton *_closeBtn;
	NSBox *_modeGroup;
	__weak NppSearchResultWindow *_sourcePanel;
	// FindInFinderDlg ctor (FindReplaceDlg.h:265-268): line filter ON, the
	// rest the FindOption defaults.
	FindOption _options;
}

- (NSWindow *)window
{
	return _window;
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	_options._isMatchCase = false;
	_options._isWholeWord = false;
	_options._isMatchLineNumber = true;
	[self buildControls];
	return self;
}

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU + DS_MODALFRAME (rc:132) — titled,
	// closable, not resizable; the close box is IDCANCEL (:1188-1192).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Find in search results"];   // CAPTION (rc:135)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppFindInFinderFlippedView *content =
		[[NppFindInFinderFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// RTEXT "&Find what:" (6,11,75,8) + CBS_DROPDOWN combo (83,9,178,150).
	NSTextField *lbl = [[NSTextField alloc]
		initWithFrame:NSMakeRect(6 * kDLU, 11 * kDLU, 75 * kDLU, 8 * kDLU)];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	[lbl setAlignment:NSTextAlignmentRight];
	[lbl setStringValue:@"Find what:"];           // mnemonic stripped

	_combo = [[NSComboBox alloc] initWithFrame:NSMakeRect(83 * kDLU, 9 * kDLU, 178 * kDLU, 22)];
	[_combo setEditable:YES];
	[_combo setCompletes:NO];
	[_combo setNumberOfVisibleItems:8];
	[_combo setDelegate:self];

	// The three checkboxes (rc:139-141).
	_matchLineNum = [self checkAt:NSMakeRect(12 * kDLU, 31 * kDLU, 250 * kDLU, 12)
		                    title:@"Search only in found lines"
		                   action:nil];
	_wholeWord = [self checkAt:NSMakeRect(12 * kDLU, 43 * kDLU, 140 * kDLU, 12)
		                 title:@"Match whole word only"
		                action:nil];
	_matchCase = [self checkAt:NSMakeRect(12 * kDLU, 55 * kDLU, 140 * kDLU, 12)
		                 title:@"Match case"
		                action:nil];

	// Search Mode group (6,70,200,48) + radios (12,82/94/106) + dotNL
	// (93,106) — box first, siblings on top (Phase 25 Tier-2 flattening).
	_modeGroup = [[NSBox alloc] initWithFrame:NSMakeRect(6 * kDLU, 70 * kDLU, 200 * kDLU, 48 * kDLU)];
	[_modeGroup setTitle:@"Search Mode"];
	[_modeGroup setTitlePosition:NSAtTop];
	[_modeGroup setBoxType:NSBoxPrimary];

	_normal = [self radioAt:NSMakeRect(12 * kDLU, 82 * kDLU, 150 * kDLU, 14)
	                  title:@"Normal"
	                 action:@selector(modeRadioChanged:)];
	_extended = [self radioAt:NSMakeRect(12 * kDLU, 94 * kDLU, 150 * kDLU, 14)
	                    title:@"Extended (\\n, \\r, \\t, \\0, \\x...)"
	                   action:@selector(modeRadioChanged:)];
	_regex = [self radioAt:NSMakeRect(12 * kDLU, 106 * kDLU, 78 * kDLU, 14)
	                 title:@"Regular expression"
	                action:@selector(modeRadioChanged:)];
	_dotNL = [self checkAt:NSMakeRect(93 * kDLU, 106 * kDLU, 101 * kDLU, 14)
	                 title:@". matches newline"
	                action:nil];

	// PUSHBUTTON "Find All" IDOK (268,9,90,14) / "Close" IDCANCEL (268,27).
	_findAllBtn = [self buttonAt:NSMakeRect(268 * kDLU, 9 * kDLU, 90 * kDLU, 20)
	                       title:@"Find All"
	                      action:@selector(findAllClicked:)];
	[_findAllBtn setKeyEquivalent:@"\r"];
	_closeBtn = [self buttonAt:NSMakeRect(268 * kDLU, 27 * kDLU, 90 * kDLU, 20)
	                     title:@"Close"
	                    action:@selector(closeClicked:)];

	for (NSView *v in @[ _modeGroup, lbl, _combo, _matchLineNum, _wholeWord,
	                     _matchCase, _normal, _extended, _regex, _dotNL,
	                     _findAllBtn, _closeBtn ])
		[content addSubview:v];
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

// ---- display (doDialog :5068-5073 + WM_INITDIALOG :1128-1143) ---------------

- (void)showDialogForSourcePanel:(NppSearchResultWindow *)panel
{
	_sourcePanel = panel;
	[self initFromOptions];
	if (![_window isVisible])
	{
		[_window center];                    // goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE)
		NppInstallDialogKeyLoop(_window);
		[_window makeKeyAndOrderFront:nil];
		NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
	}
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isVisible { return [_window isVisible]; }

- (void)windowWillClose:(NSNotification *)notification
{
	[self hideWindow];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];
	return NO;
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView
                doCommandBySelector:(SEL)commandSelector
{
	if (commandSelector == @selector(cancelOperation:))
	{	// Escape == IDCANCEL (run_dlgProc :1188-1192)
		[self hideWindow];
		return YES;
	}
	return NO;
}

// ---- data flow (initFromOptions :1097-1115 / writeOptions :1117-1126) -------

- (void)initFromOptions
{
	// addText2Combo (:1099-1100): the rebuilt dialog carries the previous
	// search text only.
	[_combo removeAllItems];
	if (!_options._str2Search.empty())
		[_combo addItemWithObjectValue:FiFStr(_options._str2Search)];
	[_combo setStringValue:FiFStr(_options._str2Search)];

	[_matchLineNum setState:_options._isMatchLineNumber ? NSControlStateValueOn : NSControlStateValueOff];

	// the whole-word check follows the mode (:1104-1105)
	[_wholeWord setState:_options._searchType != FindRegex && _options._isWholeWord
	                          ? NSControlStateValueOn : NSControlStateValueOff];
	[_wholeWord setEnabled:_options._searchType != FindRegex];

	[_matchCase setState:_options._isMatchCase ? NSControlStateValueOn : NSControlStateValueOff];

	[_normal setState:_options._searchType == FindNormal ? NSControlStateValueOn : NSControlStateValueOff];
	[_extended setState:_options._searchType == FindExtended ? NSControlStateValueOn : NSControlStateValueOff];
	[_regex setState:_options._searchType == FindRegex ? NSControlStateValueOn : NSControlStateValueOff];

	[_dotNL setState:_options._dotMatchesNewline ? NSControlStateValueOn : NSControlStateValueOff];
	[_dotNL setEnabled:_options._searchType == FindRegex];
}

- (void)writeOptions
{
	_options._str2Search = FiFW([_combo stringValue]);
	_options._isMatchLineNumber = _matchLineNum.state == NSControlStateValueOn;
	_options._isWholeWord = _wholeWord.state == NSControlStateValueOn;
	_options._isMatchCase = _matchCase.state == NSControlStateValueOn;
	_options._searchType = _regex.state == NSControlStateValueOn
	                     ? FindRegex
	                     : _extended.state == NSControlStateValueOn ? FindExtended : FindNormal;
	_options._dotMatchesNewline = _dotNL.state == NSControlStateValueOn;
}

// ---- Search Mode enable matrix (run_dlgProc :1210-1235) ---------------------

- (void)modeRadioChanged:(NSButton *)sender
{
	[_normal setState:sender == _normal ? NSControlStateValueOn : NSControlStateValueOff];
	[_extended setState:sender == _extended ? NSControlStateValueOn : NSControlStateValueOff];
	[_regex setState:sender == _regex ? NSControlStateValueOn : NSControlStateValueOff];

	if (_regex.state == NSControlStateValueOn)
	{
		[_wholeWord setEnabled:NO];
		[_wholeWord setState:NSControlStateValueOff];
		[_dotNL setEnabled:YES];
	}
	else
	{
		// extended / normal: whole word back on, the dotNL check keeps its
		// value but goes inert (the reference only disables it)
		[_wholeWord setEnabled:YES];
		[_dotNL setEnabled:NO];
	}
}

// ---- IDOK / IDCANCEL (run_dlgProc :1188-1208) --------------------------------

- (void)findAllClicked:(id)sender
{
	(void)sender;
	[self performFindAll];
}

- (void)performFindAll
{
	[self writeOptions];
	[self hideWindow];
	if (_findAllHandler)
		_findAllHandler(_sourcePanel, &_options);
}

- (void)closeClicked:(id)sender
{
	(void)sender;
	[self hideWindow];
}

// ---- suite accessors ----------------------------------------------------------

- (NppSearchResultWindow *)sourcePanel { return _sourcePanel; }
- (FindOption *)options { return &_options; }
- (NSComboBox *)findCombo { return _combo; }
- (NSButton *)matchLineNumCheck { return _matchLineNum; }
- (NSButton *)wholeWordCheck { return _wholeWord; }
- (NSButton *)matchCaseCheck { return _matchCase; }
- (NSButton *)normalRadio { return _normal; }
- (NSButton *)extendedRadio { return _extended; }
- (NSButton *)regexRadio { return _regex; }
- (NSButton *)dotNLCheck { return _dotNL; }

@end
