// NppIncrementalSearchBar.mm — FindIncrementDlg port (FindReplaceDlg.cpp:
// 6571-6960, Phase 27). Line references in comments point at the Windows
// FindReplaceDlg.cpp original; layout numbers are the IDD_INCREMENT_FIND rc
// template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppIncrementalSearchBar.h"

#import "NppEditorView.h"
#import "NppViewManager.h"
#import "NppCommandDispatcher.h"

#include "Parameters.h"
#include "NppCommon.h"       // commafyInt, string2wstring/wstring2string
#include "NppFinder.h"       // processFindNext / nppProcessAll (shared engine)
#include "NppDarkMode.h"     // isEnabled — the band's palette (Phase 74)
#include "SciLexer.h"        // SCE_UNIVERSAL_FOUND_STYLE_INC

namespace {

// rc IDD_INCREMENT_FIND DIALOGEX 0, 0, 880, 20 — ×1.5 points.
constexpr CGFloat kDLU = 1.5;
constexpr CGFloat kBarH = 20 * kDLU;               // 30

// WM_CTLCOLOREDIT not-found colors: BCKGRD_COLOR RGB(255,102,102) +
// TXT_COLOR RGB(255,255,255) (NppConstants.h:33-34).
NSColor *NotFoundBackground(void)
{
	return [NSColor colorWithSRGBRed:255.0 / 255.0 green:102.0 / 255.0 blue:102.0 / 255.0 alpha:1.0];
}

NSString *StrFromW(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

std::wstring WFromNSString(NSString *s)
{
	return s ? string2wstring(std::string([s UTF8String])) : std::wstring();
}

} // namespace

// Flipped container — the rc template's top-down y coordinates map 1:1.
// (The bar view itself is flipped — see -isFlipped below.)

@interface NppIncrementalSearchBar () <NSTextFieldDelegate>
{
	NppViewManager *__unsafe_unretained _viewManager;   // owner: AppDelegate
	NppCommandDispatcher *__strong _dispatcher;         // IDM_SEARCH_MARKEDTOCLIP-style hops

	NSTextField *_lblFind;                              // IDC_INCFINDTEXT RTEXT "Find:" (38,6)
	NSTextField *_field;                                // IDC_INCFINDTEXT (85,4,175,12)
	NSButton *_btnPrev;                                 // IDC_INCFINDPREVOK "<" (263,3,16,14)
	NSButton *_btnNext;                                 // IDC_INCFINDNXTOK ">" (281,3,16,14)
	NSButton *_chkMatchCase;                            // IDC_INCFINDMATCHCASE (320,5)
	NSButton *_chkHighlight;                            // IDC_INCFINDHILITEALL (425,5)
	NSButton *_chkCount;                                // IDC_INCFINDCOUNT (525,6)
	NSTextField *_status;                               // IDC_INCFINDSTATUS (625,6,250,12)
	NSButton *_btnClose;                                // IDCANCEL "✕" (2,3,16,14)
	NSButton *_btnToggle;                               // IDC_GOUPDOWN_TOGGLE_BUTTON (22,3,16,14)

	// FindIncrementDlg _matches + _findStatus (:6741-6790) — the ivar block
	// takes no initializer (ObjC++), init seeds it.
	std::vector<MatchPosition> _matches;
	FindStatus _findStatus;
}
@end

@implementation NppIncrementalSearchBar

- (instancetype)initWithViewManager:(NppViewManager *)viewManager
                         dispatcher:(NppCommandDispatcher *)dispatcher
{
	self = [super initWithFrame:NSMakeRect(0, 0, 1000, kBarH)];
	if (self) {
		_viewManager = viewManager;
		_dispatcher = dispatcher;
		_findStatus = FSFound;

		// The band's background: the reference paints the parent's dialog
		// background through (WM_ERASEBKGND → parent, :6820-6836); the
		// window background matches on macOS. Drawn (not a layer CGColor)
		// so the dynamic windowBackgroundColor re-resolves per appearance —
		// a layer backgroundColor resolved once at init would keep the
		// system-appearance color (the dark band in the first QA shots).
		// (wantsLayer NO — AppKit's drawRect: path.)

		// rc controls (IDD_INCREMENT_FIND, DLU ×1.5). Control heights use
		// the Cocoa minimums like the Find dialog's factories (the rc's 12-
		// point rows are the Windows metrics).
		_btnClose = [self buttonAt:NSMakeRect(2 * kDLU, 3 * kDLU, 16 * kDLU, 21)
		                     title:@"\u2715"
		                    action:@selector(closeClicked:)];
		[_btnClose setToolTip:@"Close (Esc)"];
		[self addSubview:_btnClose];

		// The top/bottom toggle — WM_INITDIALOG: the glyph points at where
		// the bar will move (at-top → "˅", at-bottom → "˄", :6669).
		const BOOL atTop = NppParameters::getInstance().getFindHistory()._incrementalSearchBarAtTop;
		_btnToggle = [self buttonAt:NSMakeRect(22 * kDLU, 3 * kDLU, 16 * kDLU, 21)
		                      title:(atTop ? @"\u02C5" : @"\u02C4")
		                     action:@selector(togglePositionClicked:)];
		[_btnToggle setToolTip:@"Move the search bar"];
		[self addSubview:_btnToggle];

		_lblFind = [[NSTextField alloc] initWithFrame:NSMakeRect(38 * kDLU, 6 * kDLU, 46 * kDLU, 14)];
		[_lblFind setBezeled:NO];
		[_lblFind setDrawsBackground:NO];
		[_lblFind setEditable:NO];
		[_lblFind setSelectable:NO];
		[_lblFind setStringValue:@"Find:"];
		[_lblFind setAlignment:NSTextAlignmentRight];
		[_lblFind setFont:[NSFont systemFontOfSize:11]];
		[self addSubview:_lblFind];

		_field = [[NSTextField alloc] initWithFrame:NSMakeRect(85 * kDLU, 4 * kDLU, 175 * kDLU, 21)];
		[_field setFont:[NSFont systemFontOfSize:11]];
		[_field setDelegate:self];
		// Enter/Shift+Enter/↑/↓ all route through control:textView:
		// doCommandBySelector: — no target/action on the field (the action
		// would fire alongside the delegate on commit and double-advance).
		[self addSubview:_field];

		_btnPrev = [self buttonAt:NSMakeRect(263 * kDLU, 3 * kDLU, 16 * kDLU, 21)
		                    title:@"<"
		                   action:@selector(findPrevClicked:)];
		[_btnPrev setToolTip:@"Previous (⇧Enter / ↑)"];
		[self addSubview:_btnPrev];

		_btnNext = [self buttonAt:NSMakeRect(281 * kDLU, 3 * kDLU, 16 * kDLU, 21)
		                     title:@">"
		                    action:@selector(findNextClicked:)];
		[_btnNext setToolTip:@"Next (Enter / ↓)"];
		[self addSubview:_btnNext];

		_chkMatchCase = [self checkAt:NSMakeRect(320 * kDLU, 5 * kDLU, 100 * kDLU, 16)
		                        title:@"Match case"
		                       action:@selector(matchCaseToggled:)];
		[self addSubview:_chkMatchCase];

		_chkHighlight = [self checkAt:NSMakeRect(425 * kDLU, 5 * kDLU, 100 * kDLU, 16)
		                        title:@"Highlight all"
		                       action:@selector(highlightAllToggled:)];
		[self addSubview:_chkHighlight];

		_chkCount = [self checkAt:NSMakeRect(525 * kDLU, 6 * kDLU, 100 * kDLU, 16)
		                    title:@"Count"
		                   action:@selector(countToggled:)];
		[self addSubview:_chkCount];

		_status = [[NSTextField alloc] initWithFrame:NSMakeRect(625 * kDLU, 6 * kDLU, 250 * kDLU, 14)];
		[_status setBezeled:NO];
		[_status setDrawsBackground:NO];
		[_status setEditable:NO];
		[_status setSelectable:NO];
		[_status setFont:[NSFont systemFontOfSize:11]];
		[_status setTextColor:[NSColor secondaryLabelColor]];
		[self addSubview:_status];

		// WM_INITDIALOG setChecked trio (:6665-6668) — the persisted options.
		const FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
		_chkMatchCase.state = findHistory._isIncrementalMatchCase     ? NSControlStateValueOn : NSControlStateValueOff;
		_chkHighlight.state = findHistory._isIncrementalHighlightAll  ? NSControlStateValueOn : NSControlStateValueOff;
		_chkCount.state     = findHistory._isIncrementalCount         ? NSControlStateValueOn : NSControlStateValueOff;

		[self setHidden:YES];   // the band starts hidden (RBBS_HIDDEN, :6940)
	}
	return self;
}

- (BOOL)isFlipped { return YES; }

- (BOOL)barVisible { return !self.isHidden; }

// The dialog-background fill (see the init comment — the reference's
// WM_ERASEBKGND paints the parent's background through the child). Drawn
// per-draw so the dynamic windowBackgroundColor re-resolves with the
// effective appearance (a layer CGColor resolved once at init would keep
// the system-appearance color).
//
// Phase 74, the light half: the reference does not use the parent's background
// here at all. FindReplaceDlg.cpp:6955 hands the band to ReBar::setGrayBackground
// (ToolBar.cpp:818-829), whose bitmap is icons/incrementalBg.bmp — 16x16 of exactly
// RGB(240,240,240). windowBackgroundColor is #ECECEC, four units darker, so the
// strip sat subtly off the reference's grey. In dark mode the band is not that
// bitmap any more: NppDarkMode.cpp:3713/3970 route REBARCLASSNAME through
// darkRebarNotifyCustomDraw, which paints the dark palette, so the dynamic
// windowBackgroundColor remains the right answer there.
- (void)drawRect:(NSRect)dirtyRect
{
	if (NppDarkMode::isEnabled())
		[NSColor.windowBackgroundColor set];
	else
		[[NSColor colorWithSRGBRed:240.0 / 255.0 green:240.0 / 255.0 blue:240.0 / 255.0
		                     alpha:1.0] set];
	NSRectFill(dirtyRect);
}

#pragma mark - control factories

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setTarget:self];
	[btn setAction:action];
	return btn;
}

- (NSButton *)checkAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *chk = [[NSButton alloc] initWithFrame:frame];
	[chk setButtonType:NSButtonTypeSwitch];
	[chk setTitle:title];
	[chk setFont:[NSFont systemFontOfSize:11]];
	[chk sizeToFit];
	NSRect f = [chk frame];
	f.origin = frame.origin;
	f.size.height = frame.size.height;
	[chk setFrame:f];
	[chk setTarget:self];
	[chk setAction:action];
	return chk;
}

- (ScintillaEditView *)engine
{
	return [[_viewManager editView] nppEngine];
}

#pragma mark - display / close (FindIncrementDlg::display :6591, IDCANCEL :6687)

- (void)display:(BOOL)toShow
{
	// The rebar setIDVisible equivalent: the shell band hides/shows.
	[self setHidden:!toShow];
	[self.superview setNeedsLayout:YES];

	if (toShow) {
		// SetFocus(IDC_INCFINDTEXT) + EM_SETSEL(0,-1) — select-all the field
		// so typing replaces the previous term (:6600-6602).
		[self.window makeFirstResponder:_field];
		[_field selectText:nil];
	}
}

- (void)showOrFocus
{
	// Two reference paths converge here (the port has one accelerator table —
	// the shell view's pre-pass — while Win32 has the main window's table plus
	// the bar dialog's own):
	//   * NppCommands.cpp:1589-1604 (main window active): seed the field from
	//     a non-empty selection, then display() — show + focus + select-all
	//     (the isSelectAll parameter's role — the port is always UTF-8).
	//   * FindReplaceDlg.cpp:6700-6710 (bar dialog active): focus elsewhere
	//     inside the bar -> back to the field; the field focused -> repeat
	//     the search forwards.
	if (self.barVisible)
	{
		NSResponder *fr = self.window.firstResponder;
		const BOOL fieldFocused = (fr == (id)_field) || (fr == (id)_field.currentEditor);
		if (fieldFocused)
		{
			[self doSearchAdvance:YES forward:YES updateCase:NO];
			return;
		}
		if ([fr isKindOfClass:[NSView class]] && [(NSView *)fr isDescendantOf:self])
		{
			[self.window makeFirstResponder:_field];
			return;
		}
	}

	NppEditorView *ev = [_viewManager editView];
	NSString *sel = [ev getSelectedTextToNSString:NO selCharNumber:NULL];
	if (sel.length > 0)
		[_field setStringValue:sel];   // setSearchText (WM_SETTEXT — no EN_CHANGE)
	[self display:YES];
}

- (void)closeClicked:(id)sender
{
	// IDCANCEL (:6687-6692): clear the highlight indicator, hand focus back,
	// hide, forget the count list.
	ScintillaEditView *engine = [self engine];
	if (engine)
	{
		engine->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE_INC);
		engine->execute(SCI_INDICATORCLEARRANGE, 0, engine->getCurrentDocLen());
	}
	[[_viewManager editView] grabFocus];
	[self display:NO];
	_matches.clear();
}

// The field's key routing: Return = next, Shift+Return/↑/↓ = prev/next
// (the reference's accel table maps VK_RETURN/VK_UP/VK_DOWN on the edit
// control; Shift+Return is checked via GetKeyState(VK_SHIFT) & SHIFTED,
// :6716-6719).
- (void)controlTextDidBeginEditing:(NSNotification *)notification
{
	// The field editor paints over the cell's background once focused —
	// re-apply the current status colors (WM_CTLCOLOREDIT is re-queried on
	// every Windows repaint, so the red never "lifts" while editing).
	[self applyFieldStatusColors];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView
                doCommandBySelector:(SEL)commandSelector
{
	if (commandSelector == @selector(insertNewline:)) {
		// Shift+Return = backwards (the NSEvent the field editor is
		// processing carries the modifier).
		const BOOL shift = (NSApp.currentEvent.modifierFlags & NSEventModifierFlagShift) != 0;
		[self doSearchAdvance:YES forward:!shift updateCase:NO];
		return YES;
	}
	if (commandSelector == @selector(moveDown:)) {
		[self doSearchAdvance:YES forward:YES updateCase:NO];
		return YES;
	}
	if (commandSelector == @selector(moveUp:)) {
		[self doSearchAdvance:YES forward:NO updateCase:NO];
		return YES;
	}
	if (commandSelector == @selector(cancelOperation:)) {
		[self closeClicked:nil];
		return YES;
	}
	return NO;
}

- (void)fieldEnterPressed:(id)sender
{
	[self doSearchAdvance:YES forward:YES updateCase:NO];
}

#pragma mark - WM_COMMAND handlers (:6689-6753)

- (void)findNextClicked:(id)sender
{
	[self doSearchAdvance:YES forward:YES updateCase:NO];
}

- (void)findPrevClicked:(id)sender
{
	[self doSearchAdvance:YES forward:NO updateCase:NO];
}

- (void)matchCaseToggled:(id)sender
{
	// IDC_INCFINDMATCHCASE (:6722-6728): persist, re-search (advance = no,
	// case = yes), re-highlight, drop the count list.
	NppParameters::getInstance().getFindHistory()._isIncrementalMatchCase =
		(_chkMatchCase.state == NSControlStateValueOn);
	_matches.clear();
	[self doSearchAdvance:NO forward:YES updateCase:YES];
	[self updateHighlighting];
}

- (void)highlightAllToggled:(id)sender
{
	// IDC_INCFINDHILITEALL (:6730-6733): persist + re-highlight only.
	NppParameters::getInstance().getFindHistory()._isIncrementalHighlightAll =
		(_chkHighlight.state == NSControlStateValueOn);
	[self updateHighlighting];
}

- (void)countToggled:(id)sender
{
	// IDC_INCFINDCOUNT (:6735-6739): persist + drop the count list (the next
	// search rebuilds it).
	NppParameters::getInstance().getFindHistory()._isIncrementalCount =
		(_chkCount.state == NSControlStateValueOn);
	_matches.clear();
}

- (void)togglePositionClicked:(id)sender
{
	// IDC_GOUPDOWN_TOGGLE_BUTTON (:6676-6685) + NPPM_INTERNAL_INCSEARCHBAR-
	// POSITION (NppBigSwitch.cpp:2771): flip the flag, re-parent the band
	// (the shell relayout), keep the visibility, swap the glyph.
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	findHistory._incrementalSearchBarAtTop = !findHistory._incrementalSearchBarAtTop;
	[_btnToggle setTitle:(findHistory._incrementalSearchBarAtTop ? @"\u02C5" : @"\u02C4")];
	[self.superview setNeedsLayout:YES];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
	// IDC_INCFINDTEXT EN_CHANGE (:6740-6750): re-search from the caret
	// (FirstIncremental), rebuild the highlight, drop the count list.
	_matches.clear();
	[self doSearchAdvance:NO forward:YES updateCase:NO];
	[self updateHighlighting];
}

#pragma mark - the search (WM_COMMAND body :6755-6810)

- (void)doSearchAdvance:(BOOL)advance forward:(BOOL)forward updateCase:(BOOL)updateCase
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	// FindOption fo (:6755-6759) — a fresh option per search: normal mode,
	// no whole-word, wrap around on (the struct default), incremental type
	// by whether the text changed, direction by the action.
	FindOption fo;
	fo._isWholeWord = false;
	fo._incrementalType = advance ? NextIncremental : FirstIncremental;
	fo._whichDirection = forward ? DIR_DOWN : DIR_UP;
	fo._isMatchCase = (_chkMatchCase.state == NSControlStateValueOn);

	const std::wstring str2Search = WFromNSString([_field stringValue]);

	// updateSearch (:6761-6799)
	FindStatus findStatus = FSFound;
	MatchPosition match;

	const bool isFound = processFindNext(engine, str2Search.c_str(), &fo, &findStatus,
	                                     FINDNEXTTYPE_FINDNEXT, &match);

	fo._str2Search = str2Search;
	intptr_t nth = 0;

	if (_chkCount.state == NSControlStateValueOn)
	{
		if (_matches.empty())
			nppProcessAll(engine, ProcessCountAll, &fo, false, &_matches);

		if (!_matches.empty() && (match.start > -1) && (match.end > -1))
		{
			const size_t totalMatches = _matches.size();
			for (size_t i = 0; i < totalMatches; ++i)
			{
				if ((match.start == _matches[i].start) && (match.end == _matches[i].end))
				{
					nth = static_cast<intptr_t>(i + 1);
					break;
				}
			}
		}
	}

	[self setFindStatus:findStatus nbCounted:_matches.size() nth:static_cast<int>(nth)];

	// If case-sensitivity changed (to Match=yes), a previously matched
	// selection may no longer match; on not-found clear the selection and
	// put the caret at its beginning (:6789-6795).
	if (updateCase && !isFound)
	{
		const Sci_CharacterRangeFull range = engine->getSelection();
		engine->execute(SCI_SETSEL, static_cast<uptr_t>(-1), static_cast<sptr_t>(range.cpMin));
	}
}

// markSelectedTextInc (:6838) — "Highlight all": the selection's own text
// (not the field) highlighted with SCE_UNIVERSAL_FOUND_STYLE_INC through
// the ProcessMarkAll_IncSearch loop.
- (void)updateHighlighting
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	engine->execute(SCI_SETINDICATORCURRENT, SCE_UNIVERSAL_FOUND_STYLE_INC);
	engine->execute(SCI_INDICATORCLEARRANGE, 0, engine->getCurrentDocLen());

	const bool highlight = ![_field.stringValue isEqualToString:@""] &&
	                       (_chkHighlight.state == NSControlStateValueOn);
	if (!highlight)
		return;

	// Get selection — nothing selected, nothing marked (:6844-6850).
	const Sci_CharacterRangeFull range = engine->getSelection();
	if (range.cpMin == range.cpMax)
		return;

	NppEditorView *ev = [_viewManager editView];
	NSString *sel = [ev getSelectedTextToNSString:NO selCharNumber:NULL];   // no caret expand
	const std::wstring text2Find = WFromNSString(sel);
	if (text2Find.empty())
		return;

	FindOption opt;
	opt._isMatchCase = (_chkMatchCase.state == NSControlStateValueOn);
	opt._str2Search = text2Find;
	nppProcessAll(engine, ProcessMarkAll_IncSearch, &opt, false);
}

// setFindStatus (:6859) — "nth/total" + the wrap/not-found sentences, the
// red field on FSNotFound (WM_CTLCOLOREDIT :6615).
- (void)setFindStatus:(FindStatus)iStatus nbCounted:(size_t)nbCounted nth:(int)nth
{
	std::wstring statusStr2Display;

	if (nbCounted > 0)
		statusStr2Display = commafyInt(static_cast<size_t>(nth)) + L"/" + commafyInt(nbCounted);

	switch (iStatus)
	{
		case FSNotFound:
			statusStr2Display = L"Phrase not found";
			break;

		case FSTopReached:
		{
			const std::wstring topReached = L"Reached top of page, continued from bottom";
			if (nbCounted > 0)
				statusStr2Display += L" - " + topReached;
			else
				statusStr2Display = topReached;
			break;
		}

		case FSEndReached:
		{
			const std::wstring endReached = L"Reached end of page, continued from top";
			if (nbCounted > 0)
				statusStr2Display += L" - " + endReached;
			else
				statusStr2Display = endReached;
			break;
		}

		case FSFound:
			break;

		case FSResetCount:
			statusStr2Display = L"";
			break;

		default:
			return;   // FSMessage/FSNoMessage/FSWarning — out of range (:6902)
	}

	_findStatus = iStatus;

	// WM_CTLCOLOREDIT re-evaluation (:6629-6637 → the field's colors).
	[self applyFieldStatusColors];

	[_status setStringValue:StrFromW(statusStr2Display)];
}

// The edit colors, applied to the cell AND the live field editor: while the
// field is first responder the NSTextView editor paints its own background
// over the cell's (the Windows edit control answers WM_CTLCOLOREDIT in every
// state, so BCKGRD_COLOR/TXT_COLOR show behind the text always).
- (void)applyFieldStatusColors
{
	NSColor *bg = _findStatus == FSNotFound ? NotFoundBackground()
	                                        : NSColor.textBackgroundColor;
	NSColor *fg = _findStatus == FSNotFound ? NSColor.whiteColor
	                                        : NSColor.textColor;
	[_field setDrawsBackground:YES];
	[_field setBackgroundColor:bg];
	[_field setTextColor:fg];
	// The window's shared field editor is what paints behind the text while
	// the field is focused (it covers the cell). fieldEditor:forObject: is
	// the public accessor (create:YES returns the live editor, creating it
	// if needed) so the color applies whether or not an edit session has
	// begun — the macOS stand-in for the reference's WM_CTLCOLOREDIT
	// background brush.
	NSWindow *win = _field.window;
	NSTextView *editor = win ? (NSTextView *)[win fieldEditor:YES forObject:_field] : nil;
	if (editor)
	{
		[editor setDrawsBackground:YES];
		[editor setBackgroundColor:bg];
		[editor setTextColor:fg];
	}
	[_field setNeedsDisplay:YES];
}

- (NSString *)statusText
{
	return [_status stringValue];
}

#pragma mark - PORT SEAM (suite)

- (void)simulateTyping:(NSString *)text
{
	// EN_CHANGE with the new text already in the field (:6740-6750) — the
	// body runs directly (controlTextDidChange:'s notification parameter is
	// nonnull, the suite has no real notification).
	[_field setStringValue:text];
	_matches.clear();
	[self doSearchAdvance:NO forward:YES updateCase:NO];
	[self updateHighlighting];
}

// Programmatic checkbox clicks (the user's IDC_INCFINDMATCHCASE /
// IDC_INCFINDHILITEALL / IDC_INCFINDCOUNT path: set the box, run the
// handler — persistence included).
- (void)setMatchCaseChecked:(BOOL)on
{
	_chkMatchCase.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self matchCaseToggled:nil];
}

- (void)setHighlightAllChecked:(BOOL)on
{
	_chkHighlight.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self highlightAllToggled:nil];
}

- (void)setCountChecked:(BOOL)on
{
	_chkCount.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self countToggled:nil];
}

@end
