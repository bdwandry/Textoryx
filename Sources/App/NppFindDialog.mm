// NppFindDialog.mm — FindReplaceDlg.cpp UI port (Phase 25: the Find tab).
// Line references in comments point at the Windows FindReplaceDlg.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5 (the
// 8-pt MS Shell Dlg DLU→px factor).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppFindDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppEditorView.h"
#import "NppViewManager.h"
#import "NppSearchResultWindow.h"   // Phase 28 — the Finder panel
#import "NppCommandDispatcher.h"    // Phase 43 — the WM_FRSAVE_* host (macroHost)

#include <memory>

#include "Parameters.h"
#include "NppCommon.h"              // trim / pathRemoveFileSpec / stringReplace
#include "NppFindCommandIds.h"      // Phase 43 — the saved-command wire ids + FR_OP_* / IDF_* flags
#include <stdexcept>                // Phase 43 — std::runtime_error (execSavedCommand's guard)
#include "NppFileStatus.h"          // nppDoesDirectoryExist (setDirFromDoc, :2969)

namespace {

// rc template: DIALOGEX 0, 0, 411, 197 — client size in DLUs; ×1.5 points.
constexpr CGFloat kDLU = 1.5;
constexpr CGFloat kDlgW = 411 * kDLU;              // 616.5 ≈ 617
constexpr CGFloat kDlgH = 197 * kDLU;              // 295.5 ≈ 296
constexpr CGFloat kStatusBarH = 18;                // StatusBar::getHeight()
constexpr CGFloat kTabStripH = 24;                 // SysTabControl32 header row
constexpr CGFloat kLessModeH = 56 * kDLU + kStatusBarH;  // _lesssModeHeight + status (setMinHeightAndBordersMetrics :1477)

NSString *StrFromW(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

std::wstring WFromNSString(NSString *s)
{
	return s ? string2wstring(std::string([s UTF8String])) : std::wstring();
}

} // namespace

// A flipped container so the rc template's top-down y coordinates map 1:1.
@interface NppFlippedView : NSView
@end
@implementation NppFlippedView
- (BOOL)isFlipped { return YES; }
@end


@interface NppFindDialog () <NSComboBoxDelegate>
{
	NppViewManager *__unsafe_unretained _viewManager; // owner: AppDelegate (lives longer)
	__weak NSWindow *_parentWindow;

	NSWindow *_window;                                // StaticDialog _hSelf
	BOOL _created;

	// tab strip (TabBar.cpp insertAtEnd ×5, FindReplaceDlg.cpp:363-367)
	NSSegmentedControl *_tabStrip;

	// Find-tab controls (rc IDD_FIND_REPLACE_DLG, Find-tab visibility set
	// per enableReplaceFunc(false), FindReplaceDlg.cpp:4299+)
	NSTextField *_lblFindWhat;
	NSComboBox *_comboFind;
	NSButton *_chkHighlight;                          // IDC_HIGHLIGHT_MODE
	NSButton *_btnFindNext;                           // IDOK
	NSButton *_btnFindPrev;                           // IDC_FINDPREV
	NSButton *_btnFindNext2;                          // IDC_FINDNEXT
	NSButton *_chk2Buttons;                           // IDC_2_BUTTONS_MODE
	NSButton *_chkWholeWord;                          // IDWHOLEWORD
	NSButton *_chkMatchCase;                          // IDMATCHCASE
	NSButton *_chkWrap;                               // IDWRAP
	NSBox *_grpMode;                                  // IDC_MODE_STATIC
	NSButton *_radNormal;                             // IDNORMAL
	NSButton *_radExtended;                           // IDEXTENDED
	NSButton *_radRegex;                              // IDREGEXP
	NSButton *_chkDotNL;                              // IDREDOTMATCHNL
	NSButton *_btnClose;                              // IDCANCEL
	NSButton *_chkTransparent;                        // IDC_TRANSPARENT_CHECK
	NSBox *_grpTrans;                                 // IDC_TRANSPARENT_GRPBOX
	NSBox *_transCheckPatch;                          // the group-frame patch behind the checkbox
	NSButton *_radTransLoss;                          // IDC_TRANSPARENT_LOSSFOCUS_RADIO
	NSButton *_radTransAlways;                        // IDC_TRANSPARENT_ALWAYS_RADIO
	NSSlider *_sliderTrans;                           // IDC_PERCENTAGE_SLIDER
	NSButton *_btnResize;                             // IDD_RESIZE_TOGGLE_BUTTON
	NSTextField *_statusStrip;                        // the dialog's own StatusBar

	// Replace-tab controls (rc IDD_FIND_REPLACE_DLG; enableReplaceFunc(true)
	// visibility matrix, FindReplaceDlg.cpp:4299+, Phase 26)
	NSTextField *_lblReplaceWith;                     // ID_STATICTEXT_REPLACE (1,40,73,8)
	NSComboBox *_comboReplace;                        // IDREPLACEWITH (76,38,170,50)
	NSButton *_btnSwap;                               // IDD_FINDREPLACE_SWAP_BUTTON (250,27,24,17)
	NSButton *_btnReplace;                            // IDREPLACE (298,38,91,14)
	NSButton *_chkReplaceAndStop;                     // IDC_REPLACEANDSTOP (393,40,14,10)
	NSButton *_btnReplaceAll;                         // IDREPLACEALL (298,56,91,14)
	NSButton *_btnReplaceAllOpened;                   // IDC_REPLACE_OPENEDFILES (298,74,91,21)
	NSButton *_chkConfirmOpenDocs;                    // IDC_CONFIRMREPLACEOPENDOCS (393,79,14,10)
	NSBox *_grpInSelection;                           // IDC_REPLACEINSELECTION (182,50,180,23)
	NSButton *_chkInSelection;                        // IDC_IN_SELECTION_CHECK (190,58,90,10)

	// Find-tab right column (Phase 27) — IDCCOUNTALL (298,38,91,14). The
	// IDC_FINDALL_* pair joins with the Search Result panel (Phase 28).
	NSButton *_btnCount;                              // IDCCOUNTALL

	// Mark-tab controls (rc IDD_FIND_REPLACE_DLG; enableMarkFunc visibility
	// matrix, FindReplaceDlg.cpp:5653+, Phase 27)
	NSButton *_chkMarkLine;                           // IDC_MARKLINE_CHECK (12,54,140,10)
	NSButton *_chkPurge;                              // IDC_PURGE_CHECK (12,66,140,10)
	NSButton *_chkBackward;                           // IDC_BACKWARDDIRECTION (12,78,140,10)
	NSButton *_btnMarkAll;                            // IDCMARKALL (298,38,91,14)
	NSButton *_btnClearAll;                           // IDC_CLEAR_ALL (298,56,91,14)
	NSButton *_btnCopyMarked;                         // IDC_COPY_MARKED_TEXT (298,74,91,14)

	// Find-tab right column additions (Phase 28) — the IDC_FINDALL_* pair
	// (298,56/81,91,21, BS_MULTILINE, enableReplaceFunc :4326-4327).
	NSButton *_btnFindAllCurrent;                     // IDC_FINDALL_CURRENTFILE
	NSButton *_btnFindAllOpened;                      // IDC_FINDALL_OPENEDFILES

	// Find-in-Files tab controls (rc IDD_FIND_REPLACE_DLG, enableFindInFiles-
	// Controls(true, false) visibility matrix, FindReplaceDlg.cpp:4382+,
	// Phase 28). The Find what / Replace with / swap / Close / transparency
	// / resize controls are shared with the other tabs.
	NSTextField *_lblFilters;                         // IDD_FINDINFILES_FILTERS_STATIC (1,58,73,8)
	NSComboBox *_comboFilters;                        // IDD_FINDINFILES_FILTERS_COMBO (76,56,170,150)
	NSTextField *_lblFilterTip;                       // IDC_FIF_FILTER_TIP_STATIC "(?)" (252,58,10,8)
	NSTextField *_lblDir;                             // IDD_FINDINFILES_DIR_STATIC (7,76,41,8)
	NSComboBox *_comboDir;                            // IDD_FINDINFILES_DIR_COMBO (50,74,196,150)
	NSButton *_btnBrowse;                             // IDD_FINDINFILES_BROWSE_BUTTON "..." (250,73,16,14)
	NSButton *_btnDirFromDoc;                         // IDD_FINDINFILES_SETDIRFROMDOC_BUTTON "<<" (270,73,16,14)
	NSButton *_chkRecursive;                          // IDD_FINDINFILES_RECURSIVE_CHECK (300,90,94,10)
	NSButton *_chkHidden;                             // IDD_FINDINFILES_INHIDDENDIR_CHECK (300,102,94,10)
	NSButton *_btnFindAll;                            // IDD_FINDINFILES_FIND_BUTTON (298,20,91,14)
	NSButton *_btnReplaceInFiles;                     // IDD_FINDINFILES_REPLACEINFILES (298,38,91,14)
	// The Find-in-Projects tab's own controls (Phase 48) — the trio takes the
	// dir column's right-hand slot (300,78/90/102) and Replace in Projects
	// shares the right-hand button row with Replace in Files (both 298,38).
	NSButton *_chkProject1;                           // IDD_FINDINFILES_PROJECT1_CHECK (300,78,94,10)
	NSButton *_chkProject2;                           // IDD_FINDINFILES_PROJECT2_CHECK (300,90,94,10)
	NSButton *_chkProject3;                           // IDD_FINDINFILES_PROJECT3_CHECK (300,102,94,10)
	NSButton *_btnReplaceInProjects;                  // IDD_FINDINFILES_REPLACEINPROJECTS (298,38,91,14)

	// dialog state (FindReplaceDlg members)
	DIALOG_TYPE _currentStatus;                       // :4301 (set by enableReplaceFunc)
	// rc base rects of the two controls calcAndSetCtrlsPos (:5514) re-anchors
	// per tab (IDCANCEL + IDC_REPLACEINSELECTION) — captured at create, the
	// less-mode layout restores them (the reference's rc template positions).
	NSRect _rcCloseBase;
	NSRect _rcGrpInSelBase;
	// FindReplaceDlg.h:582 — SwapButtonStatus, default swap (the main click's
	// initial action; the popup menu items switch it, :2228-2262).
	enum SwapButtonStatus { swap, down, up } _swapButtonStatus;

	// engine state (FindReplaceDlg _options/_env — the reference keeps ONE
	// static options struct for every FindReplaceDlg instance
	// (FindReplaceDlg.h:284) and an _env pointer at it (:285, set by the
	// constructor :289); every engine call reads its options through _env, which
	// is &_options except while a recorded Find/Replace command is being
	// replayed (execSavedCommand swaps a temporary in, FindReplaceDlg.cpp:4653
	// and restores it at :4914-4915). The port has one dialog, so _options is
	// the same single struct; _env keeps the indirection the macro playback
	// needs.
	FindOption _options;
	FindOption *_env;                       // the reference's static _env
	std::unique_ptr<FindOption> _savedCommandEnv;   // the "new FindOption" of
	                                        // :4653 (RAII instead of new/delete)
	std::vector<std::wstring> _findWhatItems;         // combo list mirror (index 0 = top)
	std::vector<std::wstring> _replaceItems;          // IDREPLACEWITH list mirror
	std::vector<std::wstring> _filterItems;           // IDD_FINDINFILES_FILTERS_COMBO list mirror (Phase 28)
	std::vector<std::wstring> _dirItems;              // IDD_FINDINFILES_DIR_COMBO list mirror (Phase 28)

	// Phase 28 — the Finder panel (FindReplaceDlg::_pFinder) + the
	// _findAllResult stash (FindReplaceDlg.h:326, putFindResult). The
	// reference's _findAllResultStr wchar_t[] feeds the dock-tab addInfo; the
	// panel keeps the string and pushes it to the manager (setAddInfoHits:).
	NppSearchResultWindow *_finderPanel;
	int _findAllResult;

	// match highlighting (updateMatchHighlighting, :5106)
	NppEditorView *__weak _matchHighlightView;
	dispatch_block_t _highlightBlock;                 // IDT_FINDDLG_HIGHLIGHT_TIMER (250 ms)

	BOOL _transparencyActive;                         // SetLayeredWindowAttributes state
}

// MB_OKCANCEL modal (the seam-able half of regexBackwardMsgBox).
- (NSInteger)runRegexBackwardAlert;

// Phase 43 — the FindReplaceDlg.cpp:2012 recording gate (defined with the
// saveInMacro/execSavedCommand section at the end of the implementation).
- (BOOL)_isMacroRecording;

- (void)setStatusStripReason:(const std::wstring &)reason;

// Phase 28 — readwrite mirror of the public readonly property.
@property (nonatomic, strong, nullable) NppSearchResultWindow *finderPanel;
@end

// BS_MULTILINE push buttons (PUSHBUTTON ...,BS_MULTILINE in the rc: IDC_REPLACE_OPENEDFILES
// and the IDC_FINDALL_* pair) — the two-line host text inside the rc's 91x21
// box. Tier-2: the stock push-button cell lays out exactly one line (the title
// ellipsizes), so NppMultilineButtonCell keeps AppKit's bezel and draws the
// wrapped title itself. The button's frame stays the rc's.
@interface NppMultilineButtonCell : NSButtonCell
@end

@implementation NppMultilineButtonCell
// macOS 26's push-button cell lays its title out in a fixed one-line strip
// (titleRectForBounds: is not consulted by the new drawing path), so the
// two-line title is drawn here: the stock cell paints bezel + pressed state
// with an empty title, then the wrapped text goes on top centred — the
// reference's BS_MULTILINE look (Tier-2 owner-draw, like the tab bar).
- (void)drawInteriorWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
	NSAttributedString *styled = [[self attributedTitle] copy];
	if (!styled || [styled.string rangeOfString:@"\n"].location == NSNotFound)
	{
		[super drawInteriorWithFrame:cellFrame inView:controlView];
		return;
	}

	[self setAttributedTitle:[[NSAttributedString alloc] initWithString:@""]];
	[super drawInteriorWithFrame:cellFrame inView:controlView];
	[self setAttributedTitle:styled];

	const NSSize needed = [styled size];
	const NSRect textRect = NSMakeRect(cellFrame.origin.x + 3,
	                                   cellFrame.origin.y + (NSHeight(cellFrame) - needed.height) / 2.0,
	                                   NSWidth(cellFrame) - 6, ceil(needed.height));

	[NSGraphicsContext saveGraphicsState];
	if (![self isEnabled])
		CGContextSetAlpha([[NSGraphicsContext currentContext] CGContext], 0.35);   // the disabled look
	[styled drawInRect:textRect];
	[NSGraphicsContext restoreGraphicsState];
}
@end

// NSButton factory helper — see NppMultilineButtonCell.
static NSButton *NppMakeMultilineButton(NSRect frame, NSString *title, id target, SEL action)
{
	NSMutableParagraphStyle *para = [[NSMutableParagraphStyle alloc] init];
	[para setAlignment:NSTextAlignmentCenter];
	[para setLineBreakMode:NSLineBreakByWordWrapping];

	NSButtonCell *cell = [[NppMultilineButtonCell alloc] initTextCell:@""];
	[cell setBezelStyle:NSBezelStyleRounded];
	[cell setBordered:YES];
	[cell setWraps:YES];
	[cell setUsesSingleLineMode:NO];
	[cell setLineBreakMode:NSLineBreakByWordWrapping];
	[cell setAlignment:NSTextAlignmentCenter];

	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setCell:cell];
	[btn setAttributedTitle:[[NSAttributedString alloc] initWithString:title
	                                                        attributes:@{
		NSFontAttributeName: [NSFont systemFontOfSize:11],
		NSParagraphStyleAttributeName: para
	}]];
	[btn setTarget:target];
	[btn setAction:action];
	return btn;
}

// The Find dialog's own status strip, with the reference's "there is more to
// read here" glyph — Phase 74.
//
// FindReplaceDlg::StatusBarDrawItem (:5740-5798) draws the message, then, when
// _statusbarTooltipMsg is non-empty, draws IDI_GET_INFO_FROM_TOOLTIP
// (icons/moreOnTooltip.ico) immediately AFTER the text and hangs a tooltip rect on
// the glyph itself. The size is derived from the strip's own height, `s =
// (rect.bottom - rect.top) & 0x70` (:5768) — for the 18pt strip that StatusBar
// reports (and that kStatusBarH above pins) that is 16, so the glyph is 16x16 with
// an s/2 = 8pt gap after the text, vertically centred, and it is the only place the
// reason ("Can not find \"…\"") can be read. The port had the tooltip and no glyph:
// the message was drawn, and the reason it was drawn was reachable only if the user
// happened to hover the strip.
//
// The strip is one AppKit control where the reference has an owner-drawn status
// bar, so the tooltip's TARGET differs: the reference's tooltip rect is the glyph's
// square, the port's is the whole strip (AppKit attaches a toolTip to a view, not to
// a sub-rect). The placement, size and condition of the glyph itself are 1:1.
@interface NppFindStatusStripField : NSTextField
@property (nonatomic) BOOL showsTooltipGlyph;
@end

@implementation NppFindStatusStripField

- (void)setShowsTooltipGlyph:(BOOL)shows
{
	if (_showsTooltipGlyph != shows)
	{
		_showsTooltipGlyph = shows;
		[self setNeedsDisplay:YES];
	}
}

- (void)drawRect:(NSRect)dirtyRect
{
	[super drawRect:dirtyRect];
	if (!_showsTooltipGlyph || !self.stringValue.length)
		return;

	NSImage *glyph = [NSImage imageNamed:@"more-on-tooltip"];	// icons/moreOnTooltip.ico
	if (!glyph)
		return;

	// :5768 — the strip's height decides the glyph's size, and 0 means no glyph.
	const NSInteger s = static_cast<NSInteger>(NSHeight(self.bounds)) & 0x70;
	if (s <= 0)
		return;

	const CGFloat textW = [self.stringValue sizeWithAttributes:
	                           @{NSFontAttributeName: self.font ?: [NSFont systemFontOfSize:11]}].width;
	// :5778 — rect.left = rect.left + size.cx + s / 2, then centred on the pane.
	const NSRect drawing = [self.cell drawingRectForBounds:self.bounds];
	const NSPoint origin = NSMakePoint(NSMinX(drawing) + textW + s / 2.0,
	                                   (NSHeight(self.bounds) - s) / 2.0);
	[glyph drawInRect:NSMakeRect(origin.x, origin.y, s, s)
	       fromRect:NSZeroRect
	      operation:NSCompositingOperationSourceOver
	       fraction:1.0];
}

@end

@implementation NppFindDialog

- (instancetype)initWithViewManager:(NppViewManager *)viewManager
                       parentWindow:(NSWindow *)parentWindow
{
	self = [super init];
	if (self) {
		_viewManager = viewManager;
		_parentWindow = parentWindow;
		_currentStatus = FIND_DLG;                 // StaticDialog default
		_swapButtonStatus = swap;                  // FindReplaceDlg.h:582
		_env = &_options;                          // FindReplaceDlg.h:289 (ctor)
	}
	return self;
}

- (BOOL)isCreated { return _created; }

- (BOOL)isVisible { return _window != nil && [_window isVisible]; }

#pragma mark - control factories (rc template → AppKit, 11-pt small controls)

- (NSTextField *)labelAt:(NSRect)frame text:(NSString *)text align:(NSTextAlignment)align
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	[lbl setStringValue:text];
	[lbl setAlignment:align];
	[lbl setFont:[NSFont systemFontOfSize:11]];
	return lbl;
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


- (NSButton *)boxAt:(NSRect)frame action:(SEL)action
{
	NSButton *chk = [[NSButton alloc] initWithFrame:frame];
	[chk setButtonType:NSButtonTypeSwitch];
	[chk setTitle:@""];
	[chk setTarget:self];
	[chk setAction:action];
	return chk;
}

- (NSButton *)checkAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *chk = [self boxAt:frame action:action];
	[chk setTitle:title];
	[chk sizeToFit];
	NSRect f = [chk frame];
	f.origin = frame.origin;
	f.size.height = frame.size.height;
	[chk setFrame:f];
	return chk;
}

// NSButton radio buttons do not auto-group in code (cell grouping is by
// action-in-superview); the dialog normalizes each group in its action
// (searchModeChanged:/transparencyModeChanged:), so the group id is only
// documentation here.
- (NSButton *)radioAt:(NSRect)frame title:(NSString *)title action:(SEL)action group:(NSInteger)group
{
	(void)group;
	// Phase 79 — the type is set on a fresh button, never switched to from a check box.
	// Measured (radioprobe.m): a button created as NSButtonTypeSwitch and then told
	// setButtonType:NSButtonTypeRadio keeps the CHECK BOX accessibility role, so the
	// previous shape — which borrowed checkAt: — made VoiceOver announce this dialog's
	// three search-mode radio buttons as checkboxes, and offer a toggle where the
	// reference gives a selection. Drawing is unchanged: the button type ends up
	// NSButtonTypeRadio either way, and only the cell's role remembered the switch.
	NSButton *rad = [[NSButton alloc] initWithFrame:frame];
	[rad setButtonType:NSButtonTypeRadio];
	[rad setTitle:title];
	[rad setTarget:self];
	[rad setAction:action];
	[rad sizeToFit];
	NSRect f = [rad frame];
	f.origin = frame.origin;
	f.size.height = frame.size.height;
	[rad setFrame:f];
	return rad;
}

// ScintillaEditView seam of the active editor (the reference's *_ppEditView).
- (ScintillaEditView *)engine
{
	return [[_viewManager editView] nppEngine];
}

#pragma mark - create / doDialog

// StaticDialog::create + FindReplaceDlg::create (:341) — once per session.
- (void)create
{
	if (_created)
		return;

	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Find"];                       // CAPTION, switched per tab
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppFlippedView *content = [[NppFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// Tab strip — the reference's TabBar with the five insertAtEnd labels
	// (:355-367). All five are selectable (the reference disables none):
	// Find/Replace/Find in Files/Find in Projects/Mark switch for real
	// (Phases 26/27/28/48), and doDialog's switch (:5087-5091) has a branch for
	// each of them.
	_tabStrip = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kTabStripH)];
	[_tabStrip setSegmentCount:5];
	NSArray<NSString *> *tabs = @[ @"Find", @"Replace", @"Find in Files", @"Find in Projects", @"Mark" ];
	for (NSInteger i = 0; i < 5; ++i) {
		[_tabStrip setLabel:tabs[(NSUInteger)i] forSegment:(NSUInteger)i];
		[_tabStrip setWidth:0 forSegment:(NSUInteger)i];        // auto-size like tabs
		[_tabStrip setEnabled:YES forSegment:(NSUInteger)i];
	}
	[_tabStrip setSelectedSegment:FIND_DLG];
	[_tabStrip setTrackingMode:NSSegmentSwitchTrackingSelectOne];
	[_tabStrip setTarget:self];
	[_tabStrip setAction:@selector(tabChanged:)];
	[content addSubview:_tabStrip];

	// "Find what:" RTEXT (1,22,73,8)
	_lblFindWhat = [self labelAt:NSMakeRect(1 * kDLU, 22 * kDLU, 73 * kDLU, 12)
	                          text:@"Find what:" align:NSTextAlignmentRight];
	[content addSubview:_lblFindWhat];

	// IDFINDWHAT combo (76,20,170,150)
	_comboFind = [[NSComboBox alloc] initWithFrame:NSMakeRect(76 * kDLU, 20 * kDLU, 170 * kDLU, 22)];
	[_comboFind setEditable:YES];
	[_comboFind setCompletes:NO];
	[_comboFind setNumberOfVisibleItems:8];
	[_comboFind setDelegate:self];
	[content addSubview:_comboFind];

	// IDC_HIGHLIGHT_MODE (252,22,14,10) — the icon box; the reference
	// custom-draws the icon, the port uses a plain box with the host's
	// tooltip role (NM_CUSTOMDRAW icon → system checkbox, documented).
	_chkHighlight = [self boxAt:NSMakeRect(252 * kDLU, 23 * kDLU, 15, 15)
	                      action:@selector(highlightToggled:)];
	[_chkHighlight setToolTip:@"Highlight all matches in finding"];
	[content addSubview:_chkHighlight];

	// IDOK "Find Next" (298,20,91,14) — default button (Enter).
	_btnFindNext = [self buttonAt:NSMakeRect(298 * kDLU, 20 * kDLU, 91 * kDLU, 21)
	                        title:@"Find Next"
	                       action:@selector(findNextClicked:)];
	[_btnFindNext setKeyEquivalent:@"\r"];
	[content addSubview:_btnFindNext];

	// IDC_2_BUTTONS_MODE (393,22,14,10) — icon checkbox toggling the two-
	// button layout (enableReplaceFunc :4311-4313).
	_chk2Buttons = [self boxAt:NSMakeRect(393 * kDLU, 23 * kDLU, 15, 15)
	                   action:@selector(twoButtonsToggled:)];
	[_chk2Buttons setToolTip:@"Use 2 buttons mode"];
	[content addSubview:_chk2Buttons];

	// IDC_FINDPREV (298,20,17,14) + IDC_FINDNEXT (319,20,70,14) — the 2-
	// button pair (hidden until the mode is on; the host draws the arrows).
	_btnFindPrev = [self buttonAt:NSMakeRect(298 * kDLU, 20 * kDLU, 17 * kDLU + 4, 21)
	                        title:@"◀"
	                       action:@selector(findPrevClicked:)];
	[_btnFindPrev setHidden:YES];
	[content addSubview:_btnFindPrev];

	_btnFindNext2 = [self buttonAt:NSMakeRect(319 * kDLU, 20 * kDLU, 70 * kDLU, 21)
	                         title:@"Find Next"
	                        action:@selector(findNextClicked:)];
	[_btnFindNext2 setHidden:YES];
	[content addSubview:_btnFindNext2];

	// IDCCOUNTALL "Count" (298,38,91,14) — Phase 27. Shown on the Find tab
	// only (enableReplaceFunc hides it on Replace; enableMarkFunc on Mark);
	// NOT in the less-mode lists (the reference keeps Count visible).
	_btnCount = [self buttonAt:NSMakeRect(298 * kDLU, 38 * kDLU, 91 * kDLU, 21)
	                     title:@"Count"
	                    action:@selector(countClicked:)];
	[_btnCount setHidden:YES];
	[content addSubview:_btnCount];

	// IDC_FINDALL_CURRENTFILE (298,56,91,21, BS_MULTILINE) + IDC_FINDALL_
	// OPENEDFILES (298,81,91,21) — the Find tab's Search-Result pair
	// (enableReplaceFunc :4326-4327, Phase 28).
	_btnFindAllCurrent = NppMakeMultilineButton(NSMakeRect(298 * kDLU, 56 * kDLU, 91 * kDLU, 21 * kDLU),
	                                            @"Find All in Current\nDocument",
	                                            self, @selector(findAllInCurrentDocClicked:));
	[_btnFindAllCurrent setHidden:YES];
	[content addSubview:_btnFindAllCurrent];

	_btnFindAllOpened = NppMakeMultilineButton(NSMakeRect(298 * kDLU, 81 * kDLU, 91 * kDLU, 21 * kDLU),
	                                           @"Find All in All\nOpened Documents",
	                                           self, @selector(findAllInOpenedDocsClicked:));
	[_btnFindAllOpened setHidden:YES];
	[content addSubview:_btnFindAllOpened];

	// Left column (12,90/102/114,140,10) — Find tab shows whole-word/case/wrap
	// (Bookmark/Purge/Backward are the Mark tab's, Phase 27+).
	_chkWholeWord = [self checkAt:NSMakeRect(12 * kDLU, 90 * kDLU, 140 * kDLU, 16)
	                        title:@"Match whole word only"
	                       action:@selector(wholeWordToggled:)];
	[content addSubview:_chkWholeWord];

	_chkMatchCase = [self checkAt:NSMakeRect(12 * kDLU, 102 * kDLU, 140 * kDLU, 16)
	                        title:@"Match case"
	                       action:@selector(matchCaseToggled:)];
	[content addSubview:_chkMatchCase];

	_chkWrap = [self checkAt:NSMakeRect(12 * kDLU, 114 * kDLU, 140 * kDLU, 16)
	                   title:@"Wrap around"
	                  action:@selector(wrapToggled:)];
	[content addSubview:_chkWrap];

	// Search Mode group (6,131,200,48) + radios (12,143/155/167) + dotNL
	// (93,167). Tier-2 flattening: Win32 group boxes are bare frames with
	// sibling controls (higher z-order, never clipped); AppKit NSBox hosts
	// its contentView instead, so the box is decorative here and the
	// controls sit on the content view at the exact rc dialog coordinates.
	_grpMode = [[NSBox alloc] initWithFrame:NSMakeRect(6 * kDLU, 131 * kDLU, 200 * kDLU, 48 * kDLU)];
	[_grpMode setTitle:@"Search Mode"];
	[_grpMode setTitlePosition:NSAtTop];
	[content addSubview:_grpMode];

	_radNormal = [self radioAt:NSMakeRect(12 * kDLU, 143 * kDLU, 150 * kDLU, 16)
	                     title:@"Normal"
	                    action:@selector(searchModeChanged:) group:0];
	[content addSubview:_radNormal];

	_radExtended = [self radioAt:NSMakeRect(12 * kDLU, 155 * kDLU, 150 * kDLU, 16)
	                       title:@"Extended (\\n, \\r, \\t, \\0, \\x...)"
	                      action:@selector(searchModeChanged:) group:0];
	[content addSubview:_radExtended];

	_radRegex = [self radioAt:NSMakeRect(12 * kDLU, 167 * kDLU, 78 * kDLU, 16)
	                    title:@"Regular expression"
	                   action:@selector(searchModeChanged:) group:0];
	[content addSubview:_radRegex];

	// IDREDOTMATCHNL (93,167) — regex-only (enableFindDlgItem false unless
	// regex, :2802/2809); Phase 26 wires the engine, the gate is 1:1 now.
	_chkDotNL = [self checkAt:NSMakeRect(93 * kDLU, 167 * kDLU, 101 * kDLU, 16)
	                    title:@". matches newline"
	                   action:@selector(dotNLToggled:)];
	[_chkDotNL setEnabled:NO];
	[content addSubview:_chkDotNL];

	// IDCANCEL "Close" (298,106,91,14) — Escape key equivalent (the host's
	// IsDialogMessage IDCANCEL routing). The rc base rect is captured for
	// calcAndSetCtrlsPos (the per-tab re-anchor moves it, less mode restores).
	_btnClose = [self buttonAt:NSMakeRect(298 * kDLU, 106 * kDLU, 91 * kDLU, 21)
	                     title:@"Close"
	                    action:@selector(closeClicked:)];
	[_btnClose setKeyEquivalent:@"\u001b"];
	_rcCloseBase = [_btnClose frame];
	[content addSubview:_btnClose];

	// ---- Replace tab (Phase 26) — all hidden until enableReplaceFunc(true) ----

	// IDC_REPLACEINSELECTION group (182,50,180,23) — decorative sibling box
	// (the Tier-2 flattening of the Search Mode group applies here too). The
	// rc GROUPBOX carries no text (the label belongs to the checkbox inside),
	// so the box must not show AppKit's default "Title" string.
	_grpInSelection = [[NSBox alloc] initWithFrame:NSMakeRect(182 * kDLU, 50 * kDLU, 180 * kDLU, 23 * kDLU)];
	[_grpInSelection setTitle:@""];
	[_grpInSelection setTitlePosition:NSNoTitle];
	[_grpInSelection setHidden:YES];
	_rcGrpInSelBase = [_grpInSelection frame];
	[content addSubview:_grpInSelection];

	// IDC_IN_SELECTION_CHECK (190,58,90,10) — shown on both tabs (the
	// reference's enableReplaceFunc shows it with isLessModeOff only), but
	// only Replace All consumes it until Count/Find All land (27/28).
	_chkInSelection = [self checkAt:NSMakeRect(190 * kDLU, 58 * kDLU, 90 * kDLU, 16)
	                          title:@"In selection"
	                         action:@selector(inSelectionToggled:)];
	[_chkInSelection setEnabled:NO];
	[_chkInSelection setHidden:YES];
	[content addSubview:_chkInSelection];

	// ID_STATICTEXT_REPLACE RTEXT "Rep&lace with:" (1,40,73,8)
	_lblReplaceWith = [self labelAt:NSMakeRect(1 * kDLU, 40 * kDLU, 73 * kDLU, 12)
	                           text:@"Replace with:" align:NSTextAlignmentRight];
	[_lblReplaceWith setHidden:YES];
	[content addSubview:_lblReplaceWith];

	// IDREPLACEWITH combo (76,38,170,50)
	_comboReplace = [[NSComboBox alloc] initWithFrame:NSMakeRect(76 * kDLU, 38 * kDLU, 170 * kDLU, 22)];
	[_comboReplace setEditable:YES];
	[_comboReplace setCompletes:NO];
	[_comboReplace setNumberOfVisibleItems:8];
	[_comboReplace setDelegate:self];
	[_comboReplace setHidden:YES];
	[content addSubview:_comboReplace];

	// IDD_FINDREPLACE_SWAP_BUTTON (250,27,24,17) — the host's BS_SPLITBUTTON:
	// main click performs the current mode, the arrow opens the 3-mode popup
	// (:1832-1859). Tier-2: an NSButton with an attached menu — the main
	// click fires the current mode, the menu (indicator / right-click /
	// long-press) switches it, the same three actions as the host's
	// IDC_SWAP_FIND_REPLACE / IDC_COPY_FIND2REPLACE / IDC_COPY_REPLACE2FIND.
	_btnSwap = [self buttonAt:NSMakeRect(250 * kDLU, 27 * kDLU, 24 * kDLU, 17 * kDLU + 4)
	                    title:@"\u21C5"
	                   action:@selector(swapClicked:)];
	[_btnSwap setFont:[NSFont boldSystemFontOfSize:13]];   // _hLargerBolderFont
	NSMenu *swapMenu = [[NSMenu alloc] init];
	[swapMenu addItemWithTitle:@"\u21C5 Swap Find with Replace"
	                        action:@selector(swapMenuSwap:) keyEquivalent:@""];
	[swapMenu addItemWithTitle:@"\u2935 Copy from Find to Replace"
	                        action:@selector(swapMenuFindToReplace:) keyEquivalent:@""];
	[swapMenu addItemWithTitle:@"\u2934 Copy from Replace to Find"
	                        action:@selector(swapMenuReplaceToFind:) keyEquivalent:@""];
	for (NSMenuItem *it in swapMenu.itemArray) {
		[it setTarget:self];
	}
	[_btnSwap setMenu:swapMenu];
	[_btnSwap setHidden:YES];
	[content addSubview:_btnSwap];

	// IDREPLACE "Replace" (298,38,91,14)
	_btnReplace = [self buttonAt:NSMakeRect(298 * kDLU, 38 * kDLU, 91 * kDLU, 21)
	                       title:@"Replace"
	                      action:@selector(replaceClicked:)];
	[_btnReplace setHidden:YES];
	[content addSubview:_btnReplace];

	// IDC_REPLACEANDSTOP (393,40,14,10) — icon checkbox; the port uses a
	// plain box (the host's icon custom-draw, documented with the other two
	// icon boxes). Tooltip "replace-and-stop-tip" (:1743).
	_chkReplaceAndStop = [self boxAt:NSMakeRect(393 * kDLU, 40 * kDLU, 15, 15)
	                          action:@selector(replaceAndStopToggled:)];
	[_chkReplaceAndStop setToolTip:@"After replacing, don't move to the following occurrence"];
	[_chkReplaceAndStop setHidden:YES];
	[content addSubview:_chkReplaceAndStop];

	// IDREPLACEALL "Replace All" (298,56,91,14)
	_btnReplaceAll = [self buttonAt:NSMakeRect(298 * kDLU, 56 * kDLU, 91 * kDLU, 21)
	                         title:@"Replace All"
	                        action:@selector(replaceAllClicked:)];
	[_btnReplaceAll setHidden:YES];
	[content addSubview:_btnReplaceAll];

	// IDC_REPLACE_OPENEDFILES (298,74,91,21, BS_MULTILINE) — the two-line host
	// text (see NppMultilineButtonCell for the Tier-2 layout).
	_btnReplaceAllOpened = NppMakeMultilineButton(NSMakeRect(298 * kDLU, 74 * kDLU, 91 * kDLU, 21 * kDLU),
	                                              @"Replace All in All\nOpened Documents",
	                                              self, @selector(replaceAllInOpenedDocsClicked:));
	[_btnReplaceAllOpened setHidden:YES];
	[content addSubview:_btnReplaceAllOpened];

	// IDC_CONFIRMREPLACEOPENDOCS (393,79,14,10) — icon checkbox, tooltip
	// "confirm-replace-in-all-open-docs-tip" (:1740).
	_chkConfirmOpenDocs = [self boxAt:NSMakeRect(393 * kDLU, 79 * kDLU, 15, 15)
	                           action:@selector(confirmOpenDocsToggled:)];
	[_chkConfirmOpenDocs setToolTip:@"Confirm \"Replace All in All Opened Documents\" action"];
	[_chkConfirmOpenDocs setHidden:YES];
	[content addSubview:_chkConfirmOpenDocs];

	// ---- Mark tab (Phase 27) — all hidden until enableMarkFunc ----

	// IDC_MARKLINE_CHECK (12,54,140,10) — "Book&mark line" (the & is the
	// mnemonic, stripped by NppMenuMnemonics on the Windows side; the port
	// shows the plain label like the other checkboxes).
	_chkMarkLine = [self checkAt:NSMakeRect(12 * kDLU, 54 * kDLU, 140 * kDLU, 16)
	                       title:@"Bookmark line"
	                      action:@selector(markLineToggled:)];
	[_chkMarkLine setHidden:YES];
	[content addSubview:_chkMarkLine];

	// IDC_PURGE_CHECK (12,66,140,10) — "Purge for each search".
	_chkPurge = [self checkAt:NSMakeRect(12 * kDLU, 66 * kDLU, 140 * kDLU, 16)
	                    title:@"Purge for each search"
	                   action:@selector(purgeToggled:)];
	[_chkPurge setHidden:YES];
	[content addSubview:_chkPurge];

	// IDC_BACKWARDDIRECTION (12,78,140,10) — "Backward direction". Lives on
	// the Find/Replace/Mark tabs (enableFindInFilesControls(false,·) shows
	// it); the regex rule disables it (hideOrShowCtrl4reduceOrNormalMode
	// isBackwardAllowed :5474 + searchModeChanged:).
	_chkBackward = [self checkAt:NSMakeRect(12 * kDLU, 78 * kDLU, 140 * kDLU, 16)
	                       title:@"Backward direction"
	                      action:@selector(backwardToggled:)];
	[_chkBackward setHidden:YES];
	[content addSubview:_chkBackward];

	// IDCMARKALL "Mark All" (298,38,91,14) — default button on the Mark tab.
	_btnMarkAll = [self buttonAt:NSMakeRect(298 * kDLU, 38 * kDLU, 91 * kDLU, 21)
	                       title:@"Mark All"
	                      action:@selector(markAllClicked:)];
	[_btnMarkAll setHidden:YES];
	[content addSubview:_btnMarkAll];

	// IDC_CLEAR_ALL "Clear all marks" (298,56,91,14).
	_btnClearAll = [self buttonAt:NSMakeRect(298 * kDLU, 56 * kDLU, 91 * kDLU, 21)
	                       title:@"Clear all marks"
	                      action:@selector(clearAllMarksClicked:)];
	[_btnClearAll setHidden:YES];
	[content addSubview:_btnClearAll];

	// IDC_COPY_MARKED_TEXT "Copy Marked Text" (298,74,91,14) — single-line
	// in the rc (no BS_MULTILINE), hidden in less mode.
	_btnCopyMarked = [self buttonAt:NSMakeRect(298 * kDLU, 74 * kDLU, 91 * kDLU, 21)
	                         title:@"Copy Marked Text"
	                        action:@selector(copyMarkedTextClicked:)];
	[_btnCopyMarked setHidden:YES];
	[content addSubview:_btnCopyMarked];

	// ---- Find in Files tab (Phase 28) — all hidden until enableFindInFiles-
	// Func (enableFindInFilesControls(true, false) visibility matrix). The
	// Find what / Replace with (+ label + swap) / Close / transparency set is
	// shared with this tab (the Replace trio shows here too, :4427-4429).

	// IDD_FINDINFILES_FILTERS_STATIC RTEXT "Filter&s:" (1,58,73,8)
	_lblFilters = [self labelAt:NSMakeRect(1 * kDLU, 58 * kDLU, 73 * kDLU, 12)
	                       text:@"Filters:" align:NSTextAlignmentRight];
	[_lblFilters setHidden:YES];
	[content addSubview:_lblFilters];

	// IDD_FINDINFILES_FILTERS_COMBO (76,56,170,150)
	_comboFilters = [[NSComboBox alloc] initWithFrame:NSMakeRect(76 * kDLU, 56 * kDLU, 170 * kDLU, 22)];
	[_comboFilters setEditable:YES];
	[_comboFilters setCompletes:NO];
	[_comboFilters setNumberOfVisibleItems:8];
	[_comboFilters setDelegate:self];
	[_comboFilters setHidden:YES];
	[content addSubview:_comboFilters];

	// IDC_FIF_FILTER_TIP_STATIC "(?)" (252,58,10,8, SS_NOTIFY) — the filter
	// grammar tooltip (find-in-files-filter-tip, :1747; "&&" is the XML
	// escape, the host shows a single "&"). Tier-2: a plain label with the
	// link-ish tint + a static tooltip (the reference's SS_NOTIFY click-
	// bubble and the tooltip share the same text).
	_lblFilterTip = [self labelAt:NSMakeRect(252 * kDLU, 58 * kDLU, 12 * kDLU, 12)
	                         text:@"(?)" align:NSTextAlignmentLeft];
	[_lblFilterTip setTextColor:[NSColor linkColor]];
	[_lblFilterTip setToolTip:@"Find in cpp, cxx, h, hxx & hpp:\n"
	                           "*.cpp *.cxx *.h *.hxx *.hpp\n\n"
	                           "Find in all files except exe, obj & log:\n"
	                           "*.* !*.exe !*.obj !*.log\n\n"
	                           "Find in all files but exclude folders tests, bin & bin64:\n"
	                           "*.* !\\tests !\\bin*\n\n"
	                           "Find in all files but exclude all folders log or logs recursively:\n"
	                           "*.* !+\\log*"];
	[_lblFilterTip setHidden:YES];
	[content addSubview:_lblFilterTip];

	// IDD_FINDINFILES_DIR_STATIC RTEXT "Dir&ectory:" (7,76,41,8)
	_lblDir = [self labelAt:NSMakeRect(7 * kDLU, 76 * kDLU, 41 * kDLU, 12)
	                   text:@"Directory:" align:NSTextAlignmentRight];
	[_lblDir setHidden:YES];
	[content addSubview:_lblDir];

	// IDD_FINDINFILES_DIR_COMBO (50,74,196,150)
	_comboDir = [[NSComboBox alloc] initWithFrame:NSMakeRect(50 * kDLU, 74 * kDLU, 196 * kDLU, 22)];
	[_comboDir setEditable:YES];
	[_comboDir setCompletes:NO];
	[_comboDir setNumberOfVisibleItems:8];
	[_comboDir setDelegate:self];
	[_comboDir setHidden:YES];
	[content addSubview:_comboDir];

	// IDD_FINDINFILES_BROWSE_BUTTON "..." (250,73,16,14) — NSOpenPanel folder
	// chooser (folderBrowser → the Tier-3 native panel, see browseFolder-
	// Clicked:).
	_btnBrowse = [self buttonAt:NSMakeRect(250 * kDLU, 73 * kDLU, 16 * kDLU + 4, 21)
	                      title:@"..."
	                     action:@selector(browseFolderClicked:)];
	[_btnBrowse setHidden:YES];
	[content addSubview:_btnBrowse];

	// IDD_FINDINFILES_SETDIRFROMDOC_BUTTON "<<" (270,73,16,14) — tooltip
	// "find-in-files-dir-from-active-doc-tip" (:1750).
	_btnDirFromDoc = [self buttonAt:NSMakeRect(270 * kDLU, 73 * kDLU, 16 * kDLU + 4, 21)
	                         title:@"<<"
	                        action:@selector(dirFromDocClicked:)];
	[_btnDirFromDoc setToolTip:@"Fill directory field based on active document"];
	[_btnDirFromDoc setHidden:YES];
	[content addSubview:_btnDirFromDoc];

	// IDD_FINDINFILES_RECURSIVE_CHECK (300,90,94,10) + IDD_FINDINFILES_
	// INHIDDENDIR_CHECK (300,102,94,10).
	_chkRecursive = [self checkAt:NSMakeRect(300 * kDLU, 90 * kDLU, 94 * kDLU, 16)
	                        title:@"In all sub-folders"
	                       action:@selector(recursiveToggled:)];
	[_chkRecursive setHidden:YES];
	[content addSubview:_chkRecursive];

	_chkHidden = [self checkAt:NSMakeRect(300 * kDLU, 102 * kDLU, 94 * kDLU, 16)
	                     title:@"In hidden folders"
	                    action:@selector(hiddenToggled:)];
	[_chkHidden setHidden:YES];
	[content addSubview:_chkHidden];

	// The Find-in-Projects trio (Phase 48) — rc 46-48: "Project Panel 1/2/3"
	// (300,78/90/102,94,10), no accelerator in the compiled-in labels. They
	// take the slot the FiF tab's option checks do not use (the two share
	// y=90/102, but only one tab is ever visible).
	_chkProject1 = [self checkAt:NSMakeRect(300 * kDLU, 78 * kDLU, 94 * kDLU, 16)
	                       title:@"Project Panel 1"
	                      action:@selector(projectCheckToggled:)];
	[_chkProject1 setHidden:YES];
	[content addSubview:_chkProject1];

	_chkProject2 = [self checkAt:NSMakeRect(300 * kDLU, 90 * kDLU, 94 * kDLU, 16)
	                       title:@"Project Panel 2"
	                      action:@selector(projectCheckToggled:)];
	[_chkProject2 setHidden:YES];
	[content addSubview:_chkProject2];

	_chkProject3 = [self checkAt:NSMakeRect(300 * kDLU, 102 * kDLU, 94 * kDLU, 16)
	                       title:@"Project Panel 3"
	                      action:@selector(projectCheckToggled:)];
	[_chkProject3 setHidden:YES];
	[content addSubview:_chkProject3];

	// IDD_FINDINFILES_FIND_BUTTON "Find All" (298,20,91,14) — the tab's
	// default button (setDefaultButton, :5632).
	_btnFindAll = [self buttonAt:NSMakeRect(298 * kDLU, 20 * kDLU, 91 * kDLU, 21)
	                      title:@"Find All"
	                     action:@selector(findInFilesClicked:)];
	[_btnFindAll setHidden:YES];
	[content addSubview:_btnFindAll];

	// IDD_FINDINFILES_REPLACEINFILES "Replace in Files" (298,38,91,14).
	_btnReplaceInFiles = [self buttonAt:NSMakeRect(298 * kDLU, 38 * kDLU, 91 * kDLU, 21)
	                             title:@"Replace in Files"
	                            action:@selector(replaceInFilesClicked:)];
	[_btnReplaceInFiles setHidden:YES];
	[content addSubview:_btnReplaceInFiles];

	// IDD_FINDINFILES_REPLACEINPROJECTS "Replace in Projects" (298,38,91,14) —
	// the FIP tab's twin of Replace in Files (rc 84, the same rect: only one of
	// the two is ever shown, enableFindInFilesControls :4431-4432).
	_btnReplaceInProjects = [self buttonAt:NSMakeRect(298 * kDLU, 38 * kDLU, 91 * kDLU, 21)
	                               title:@"Replace in Projects"
	                              action:@selector(replaceInProjectsClicked:)];
	[_btnReplaceInProjects setHidden:YES];
	[content addSubview:_btnReplaceInProjects];

	// Transparency (284,131 checkbox + 288,131 group + radios + slider) —
	// Tier-2 NSWindow.alphaValue mapping (see header). rc z-order: the
	// checkbox precedes the (titleless) group box, so it draws on top of the
	// frame's top edge — the box goes in first here. The Win32 checkbox
	// erases its background (dialog brush), visibly breaking the group's
	// top border behind the label; AppKit checkboxes are transparent, so a
	// window-colored patch plays that role (Tier-2).
	_grpTrans = [[NSBox alloc] initWithFrame:NSMakeRect(288 * kDLU, 131 * kDLU, 101 * kDLU, 48 * kDLU)];
	[content addSubview:_grpTrans];

	_transCheckPatch = [[NSBox alloc] initWithFrame:NSMakeRect(284 * kDLU, 130 * kDLU, 60 * kDLU, 17)];
	[_transCheckPatch setBoxType:NSBoxCustom];
	[_transCheckPatch setBorderWidth:0];
	[_transCheckPatch setFillColor:NSColor.windowBackgroundColor];
	[content addSubview:_transCheckPatch];

	_chkTransparent = [self checkAt:NSMakeRect(284 * kDLU, 131 * kDLU, 80 * kDLU, 16)
	                          title:@"Transparency"
	                         action:@selector(transparencyToggled:)];
	[content addSubview:_chkTransparent];

	_radTransLoss = [self radioAt:NSMakeRect(298 * kDLU, 143 * kDLU, 85 * kDLU, 16)
	                        title:@"On losing focus"
	                       action:@selector(transparencyModeChanged:) group:1];
	[content addSubview:_radTransLoss];

	_radTransAlways = [self radioAt:NSMakeRect(298 * kDLU, 155 * kDLU, 85 * kDLU, 16)
	                          title:@"Always"
	                         action:@selector(transparencyModeChanged:) group:1];
	[content addSubview:_radTransAlways];

	// IDC_PERCENTAGE_SLIDER (295,166,85,10), TBM_SETRANGE(20,200) (:467)
	_sliderTrans = [[NSSlider alloc] initWithFrame:NSMakeRect(295 * kDLU, 164 * kDLU, 85 * kDLU, 18)];
	[_sliderTrans setMinValue:20];
	[_sliderTrans setMaxValue:200];
	[_sliderTrans setDoubleValue:150];
	[_sliderTrans setTarget:self];
	[_sliderTrans setAction:@selector(transparencySliderChanged:)];
	[content addSubview:_sliderTrans];

	// IDD_RESIZE_TOGGLE_BUTTON (393,168,16,14) — less-mode toggle "˄/˅".
	_btnResize = [self buttonAt:NSMakeRect(393 * kDLU, 168 * kDLU, 16 * kDLU, 21)
	                     title:@"\u02C4"
	                    action:@selector(resizeToggleClicked:)];
	[_btnResize setToolTip:@"Reduced mode"];
	[content addSubview:_btnResize];

	// The dialog's own status bar (StatusBar::init/display, :349-350) — a
	// bottom strip; find messages land here, never in the main window's bar.
	// The reference's owner-drawn status bar paints the "read the reason" glyph
	// beside the message (StatusBarDrawItem :5764-5790) — see the subclass above.
	_statusStrip = [[NppFindStatusStripField alloc] initWithFrame:NSMakeRect(0, kDlgH - kStatusBarH, kDlgW, kStatusBarH)];
	[_statusStrip setEditable:NO];
	[_statusStrip setBordered:YES];
	[_statusStrip setBezeled:YES];
	[_statusStrip setBezelStyle:NSTextFieldSquareBezel];
	[_statusStrip setDrawsBackground:YES];
	[_statusStrip setBackgroundColor:[NSColor windowBackgroundColor]];
	[_statusStrip setFont:[NSFont systemFontOfSize:11]];
	[_statusStrip setTextColor:[NSColor secondaryLabelColor]];
	[_statusStrip setFocusRingType:NSFocusRingTypeNone];
	[content addSubview:_statusStrip];

	// fillFindHistory (:405) — history lists + the persisted option state.
	[self fillFindHistory];

	_created = YES;
}

// doDialog (:5074) — create on demand, show, focus the combo, restore the
// saved position (or center), re-apply less mode + transparency.
- (void)doDialog:(DIALOG_TYPE)whichType toShow:(BOOL)toShow
{
	[self create];

	// The doDialog switch (:5087-5091): Find/Replace route through
	// enableReplaceFunc(whichType == REPLACE_DLG), Mark through
	// enableMarkFunc (Phase 27), Find in Files through enableFindInFilesFunc
	// (Phase 28). The already-on-that-tab branch is the reference's
	// IDM_SEARCH_* re-click while the tab is up (:2314-2335:
	// moveForDpiChange + goToCenter) — the DPI half is Tier-3 1:1, the center
	// is real. Find in Projects keeps the current tab (its segment is
	// disabled until Phase 48). The caption follows the tab title
	// (:4334-4336, _tab.getCurrentTitle → SetWindowText).
	if (whichType == FIND_DLG || whichType == REPLACE_DLG) {
		if (_currentStatus == whichType && self.isVisible) {
			[_window center];                          // goToCenter (:2317)
		} else {
			[_tabStrip setSelectedSegment:whichType];
			[self enableReplaceFunc:(whichType == REPLACE_DLG)];   // :4299
		}
		[_window setTitle:[self titleForStatus:_currentStatus]];
	} else if (whichType == FINDINFILES_DLG) {
		// The NPPM_LAUNCHFINDINFILESDLG path (NppBigSwitch.cpp) runs
		// enableFindInFilesFunc unconditionally; the WM_COMMAND re-click
		// centering branch (:2321-2328) is the IDM_SEARCH_FINDINFILES
		// handler's, not the doDialog's.
		[_tabStrip setSelectedSegment:FINDINFILES_DLG];
		[self enableFindInFilesFunc];                  // :5621
		[_window setTitle:[self titleForStatus:_currentStatus]];
	} else if (whichType == FINDINPROJECTS_DLG) {
		// NPPM_INTERNAL_FINDINPROJECTS (NppBigSwitch.cpp:548-559, Phase 48) is
		// the only caller of this branch — the project panel's "Find in
		// Projects..." command. There is no IDM_SEARCH_* for the tab, so no
		// re-click centering branch exists either (:5089-5090).
		[_tabStrip setSelectedSegment:FINDINPROJECTS_DLG];
		[self enableFindInProjectsFunc];               // :5636
		[_window setTitle:[self titleForStatus:_currentStatus]];
	} else if (whichType == MARK_DLG) {
		if (_currentStatus == MARK_DLG && self.isVisible) {
			[_window center];                          // goToCenter (:2325)
		} else {
			[_tabStrip setSelectedSegment:MARK_DLG];
			[self enableMarkFunc];                     // :5653
		}
		[_window setTitle:[self titleForStatus:_currentStatus]];
	}

	NppGUI& nppGUI = NppParameters::getInstance().getNppGUI();

	// Position restore (:381-395): valid saved rect → place there (clamped to
	// a viewable screen, the reference's getViewablePositionRect); else center.
	if (nppGUI._findWindowPos.bottom - nppGUI._findWindowPos.top != 0) {
		NSScreen *mainScreen = NSScreen.screens.firstObject;
		const CGFloat primaryH = mainScreen ? mainScreen.frame.size.height : kDlgH;

		NSRect frame = NSMakeRect((CGFloat)nppGUI._findWindowPos.left,
		                          primaryH - (CGFloat)nppGUI._findWindowPos.bottom,
		                          (CGFloat)(nppGUI._findWindowPos.right - nppGUI._findWindowPos.left),
		                          [_window frame].size.height);
		// getViewablePositionRect (Tier-2): slide the frame onto the nearest
		// screen's visible area without resizing.
		NSScreen *screen = NSScreen.screens.firstObject;
		for (NSScreen *s in NSScreen.screens) {
			const NSPoint probe = NSMakePoint(frame.origin.x, primaryH - frame.origin.y - frame.size.height);
			if (NSPointInRect(probe, s.frame)) {
				screen = s;
				break;
			}
		}
		NSRect vis = screen ? screen.visibleFrame : NSMakeRect(0, 0, primaryH, primaryH);
		frame.origin.x = MIN(MAX(frame.origin.x, vis.origin.x), NSMaxX(vis) - frame.size.width);
		frame.origin.y = MIN(MAX(frame.origin.y, vis.origin.y), NSMaxY(vis) - frame.size.height);
		frame.size.width = (CGFloat)(nppGUI._findWindowPos.right - nppGUI._findWindowPos.left);
		[_window setFrameOrigin:frame.origin];
	} else {
		[_window center];                              // goToCenter (:394)
	}

	// Less mode re-apply (:397-403): the flag is stored as saved; the toggle
	// handler flips it, so flip the saved value first, then toggle.
	if (nppGUI._findWindowLessMode) {
		nppGUI._findWindowLessMode = false;            // "reverse ... inversed again" (:399-400)
		[self resizeToggleClicked:_btnResize];
	}

	[self applyTransparencyMode];                       // fillFindHistory tail (:470-493)

	if (toShow) {
		NppInstallDialogKeyLoop(_window);
		[_window makeKeyAndOrderFront:nil];
		NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
		[_window makeFirstResponder:_comboFind];       // ::SetFocus(IDFINDWHAT) (:5093)
	} else {
		[_window orderOut:nil];                        // displayEnhanced(false)
	}

	[self updateMatchHighlighting];                    // "shown, or another tab" (:5096)
}

- (void)dismiss
{
	// IDCANCEL branch (:2139-2145): calltip cancel + strip clear + hide.
	[self engine]->execute(SCI_CALLTIPCANCEL);
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];
	[self clearMatchHighlighting];
	[_window orderOut:nil];
	[[self _currentEditorView] grabFocus];
	[self capturePosition];
}

- (void)closeClicked:(id)sender { [self dismiss]; }

// StaticDialog::display(false) — the bare hide (see the header note: the
// post-hit auto-hide in the find flows). updateMatchHighlighting skips
// hidden dialogs, so no explicit clear — the reference keeps the indicator
// state too.
- (void)hideWindow
{
	[_window orderOut:nil];
	[self capturePosition];
}

- (void)tabChanged:(id)sender
{
	// TCN_SELCHANGE → doDialog(tab) (:1820-1830). All five tabs switch for real
	// (Phases 26/27/28/48); an out-of-range selection falls back to the current
	// tab.
	const NSInteger index = [_tabStrip selectedSegment];
	if (index == FIND_DLG || index == REPLACE_DLG) {
		[self enableReplaceFunc:(index == REPLACE_DLG)];
		[_window setTitle:[self titleForStatus:_currentStatus]];
		[self updateMatchHighlighting];                // doDialog tail (:5096)
	} else if (index == FINDINFILES_DLG) {
		[self enableFindInFilesFunc];                  // :5621
		[_window setTitle:[self titleForStatus:_currentStatus]];
		[self updateMatchHighlighting];                // doDialog tail (:5096)
	} else if (index == FINDINPROJECTS_DLG) {
		[self enableFindInProjectsFunc];               // :5636
		[_window setTitle:[self titleForStatus:_currentStatus]];
		[self updateMatchHighlighting];                // doDialog tail (:5096)
	} else if (index == MARK_DLG) {
		[self enableMarkFunc];                         // :5653
		[_window setTitle:[self titleForStatus:_currentStatus]];
		[self updateMatchHighlighting];                // doDialog tail (:5096)
	} else {
		[_tabStrip setSelectedSegment:_currentStatus];
	}
}

// _tab.getCurrentTitle → SetWindowText (:4334-4336) — the caption per tab.
- (NSString *)titleForStatus:(DIALOG_TYPE)status
{
	switch (status) {
		case FIND_DLG:        return @"Find";
		case REPLACE_DLG:     return @"Replace";
		case FINDINFILES_DLG: return @"Find in Files";
		case FINDINPROJECTS_DLG: return @"Find in Projects";
		case MARK_DLG:        return @"Mark";
	}
	return @"Find";
}

#pragma mark - enableReplaceFunc (:4299, both tabs) + enableMarkFunc (:5653)

- (DIALOG_TYPE)currentStatus { return _currentStatus; }

- (void)enableReplaceFunc:(bool)isEnable
{
	_currentStatus = isEnable ? REPLACE_DLG : FIND_DLG;    // :4301

	const bool isLessModeOff = !NppParameters::getInstance().getNppGUI()._findWindowLessMode;

	// Mark controls (enableMarkAllControls(false), :4370-4379) — the Mark
	// tab's set, hidden on Find/Replace regardless of less mode (isEnable &&
	// isLessModeOff = false; the Backward checkbox is NOT part of that set —
	// enableFindInFilesControls(false) :4387 keeps it on all three tabs).
	[_btnMarkAll setHidden:YES];
	[_chkMarkLine setHidden:YES];
	[_chkPurge setHidden:YES];
	[_btnClearAll setHidden:YES];
	[_chkBackward setHidden:!isLessModeOff];
	[_btnCopyMarked setHidden:YES];

	// Replace controls (:4307-4316) — enableReplaceFunc(true) is the Replace
	// tab; the in-selection group shows on BOTH tabs (isLessModeOff only).
	[_lblReplaceWith setHidden:!isEnable];
	[_btnReplace setHidden:!isEnable];
	[_chkReplaceAndStop setHidden:!(isEnable && isLessModeOff)];
	[_comboReplace setHidden:!isEnable];
	[_btnSwap setHidden:!isEnable];
	[_btnReplaceAll setHidden:!isEnable];
	[_btnReplaceAllOpened setHidden:!(isEnable && isLessModeOff)];
	[_chkConfirmOpenDocs setHidden:!(isEnable && isLessModeOff)];
	[_grpInSelection setHidden:!isLessModeOff];
	[_chkInSelection setHidden:!isLessModeOff];

	// Two-button find pair (:4317-4320).
	const bool is2ButtonMode = (_chk2Buttons.state == NSControlStateValueOn);
	[_chk2Buttons setHidden:NO];
	[_btnFindNext setHidden:is2ButtonMode];
	[_btnFindPrev setHidden:!is2ButtonMode];
	[_btnFindNext2 setHidden:!is2ButtonMode];

	// Highlight icon always lives on this dialog (:4322) + the row relayout.
	[_chkHighlight setHidden:NO];
	[self layoutFindWhatAndHighlight];

	// Find-tab-only buttons: Count (IDCCOUNTALL :4325, Phase 27) + the
	// Find-All-in-Current/Opened-Documents pair (:4326-4327, Phase 28 —
	// Find tab only, less-mode gated).
	[_btnCount setHidden:isEnable];
	[_btnFindAllCurrent setHidden:(isEnable || !isLessModeOff)];
	[_btnFindAllOpened setHidden:(isEnable || !isLessModeOff)];

	// Find in Files controls (enableFindInFilesControls(false, false),
	// :4425-4445 — the isEnable=false half: the whole FiF set hides, the
	// Find/Replace set above is its mirror image).
	[_lblFilters setHidden:YES];
	[_comboFilters setHidden:YES];
	[_lblFilterTip setHidden:YES];
	[_lblDir setHidden:YES];
	[_comboDir setHidden:YES];
	[_btnBrowse setHidden:YES];
	[_btnDirFromDoc setHidden:YES];
	[_chkRecursive setHidden:YES];
	[_chkHidden setHidden:YES];
	[_btnFindAll setHidden:YES];
	[_btnReplaceInFiles setHidden:YES];
	[_btnReplaceInProjects setHidden:YES];             // :4432 (isEnable=false)
	[_chkProject1 setHidden:YES];                      // :4441-4443
	[_chkProject2 setHidden:YES];
	[_chkProject3 setHidden:YES];

	// gotoCorrectTab + calcAndSetCtrlsPos + SetWindowText(tab title) +
	// setDefaultButton(IDOK) (:4329-4338) — the Cocoa equivalents are the
	// tab strip selection (already set by the caller), the per-tab control
	// re-anchor and the default-button key equivalent (Enter).
	[_window setTitle:[self titleForStatus:_currentStatus]];
	[self calcAndSetCtrlsPos];
	[_btnFindNext setKeyEquivalent:(isEnable ? @"" : @"\r")];
	[_btnMarkAll setKeyEquivalent:@""];
	[_btnFindAll setKeyEquivalent:@""];

	[self hideOrShowCtrl4reduceOrNormalMode];            // :4340
}

// enableMarkAllControls (:4370) — the Mark tab's visibility matrix; the
// same helper runs with false from enableReplaceFunc/enableFindInFiles-
// Controls (the reference gates the whole set on isEnable + less mode).
- (void)enableMarkAllControls:(bool)isEnable
{
	const bool isLessModeOff = !NppParameters::getInstance().getNppGUI()._findWindowLessMode;

	[_btnMarkAll setHidden:!isEnable];
	[_chkMarkLine setHidden:!(isEnable && isLessModeOff)];
	[_chkPurge setHidden:!(isEnable && isLessModeOff)];
	[_btnClearAll setHidden:!isEnable];
	[_chkInSelection setHidden:!(isEnable && isLessModeOff)];
	[_btnCopyMarked setHidden:!(isEnable && isLessModeOff)];
}

// enableMarkFunc (:5653) — the Mark tab. The reference runs
// enableFindInFilesControls(false, false) (the Find/Replace/Mark controls
// to their non-FiF state) + enableMarkAllControls(true), then hides the
// Replace and Find button columns explicitly; the net per-control matrix
// is reproduced here (the same flattening enableReplaceFunc applies).
- (void)enableMarkFunc
{
	const bool isLessModeOff = !NppParameters::getInstance().getNppGUI()._findWindowLessMode;

	// enableMarkAllControls(true) (:5656)
	[_btnMarkAll setHidden:NO];
	[_chkMarkLine setHidden:!isLessModeOff];
	[_chkPurge setHidden:!isLessModeOff];
	[_btnClearAll setHidden:NO];
	[_chkInSelection setHidden:!isLessModeOff];
	[_btnCopyMarked setHidden:!isLessModeOff];

	// Replace controls to hide (:5660-5667). The borderless In-selection
	// GROUPBOX is NOT in enableMarkFunc's hide list — enableFindInFiles-
	// Controls(false, ·) (:5655 → :4419, !isEnable) keeps it up next to the
	// checkbox enableMarkAllControls(true) just showed.
	[_lblReplaceWith setHidden:YES];
	[_btnReplace setHidden:YES];
	[_chkReplaceAndStop setHidden:YES];
	[_comboReplace setHidden:YES];
	[_btnSwap setHidden:YES];
	[_btnReplaceAll setHidden:YES];
	[_btnReplaceAllOpened setHidden:YES];
	[_chkConfirmOpenDocs setHidden:YES];
	[_grpInSelection setHidden:!isLessModeOff];

	// find controls to hide (:5670-5675) + the highlight icon (:5657) + the
	// Phase-28 additions (Find-All pair :4390-4391 via enableFindInFiles-
	// Controls(false, ·); the whole FiF set likewise).
	[_btnCount setHidden:YES];
	[_btnFindAllCurrent setHidden:YES];
	[_btnFindAllOpened setHidden:YES];
	[_btnFindNext setHidden:YES];
	[_chk2Buttons setHidden:YES];
	[_btnFindPrev setHidden:YES];
	[_btnFindNext2 setHidden:YES];
	[_chkHighlight setHidden:YES];
	[_lblFilters setHidden:YES];
	[_comboFilters setHidden:YES];
	[_lblFilterTip setHidden:YES];
	[_lblDir setHidden:YES];
	[_comboDir setHidden:YES];
	[_btnBrowse setHidden:YES];
	[_btnDirFromDoc setHidden:YES];
	[_chkRecursive setHidden:YES];
	[_chkHidden setHidden:YES];
	[_btnFindAll setHidden:YES];
	[_btnReplaceInFiles setHidden:YES];
	[_btnReplaceInProjects setHidden:YES];             // :4432 (isEnable=false)
	[_chkProject1 setHidden:YES];                      // :4441-4443
	[_chkProject2 setHidden:YES];
	[_chkProject3 setHidden:YES];

	// enableFindInFilesControls(false, ·) leftovers that stay shown (:4387,
	// isEnable=false): the backward checkbox (its own less-mode gate).
	[_chkBackward setHidden:!isLessModeOff];

	_currentStatus = MARK_DLG;                             // :5678
	[self layoutFindWhatAndHighlight];                     // :5679
	[_tabStrip setSelectedSegment:MARK_DLG];               // gotoCorrectTab
	[self calcAndSetCtrlsPos];                             // :5681
	[_window setTitle:[self titleForStatus:MARK_DLG]];     // :5683-5684

	// setDefaultButton(IDCMARKALL) (:5685) — Enter runs Mark All.
	[_btnFindNext setKeyEquivalent:@""];
	[_btnMarkAll setKeyEquivalent:@"\r"];
	[_btnFindAll setKeyEquivalent:@""];

	[self hideOrShowCtrl4reduceOrNormalMode];              // :5687
}

// calcAndSetCtrlsPos (:5514) — the per-tab re-anchor of the Close button and
// the In-selection group frame (normal mode; less mode restores the rc base
// rects). fromColBtn moves the less-mode toggle with the IDC_2_BUTTONS_MODE
// column (the reference's :5602-5617 tail). getMappedChildRect ≡ the Cocoa
// frames of the rc's IDOK/IDREPLACE/IDREPLACEALL anchors.
- (void)calcAndSetCtrlsPos
{
	[self calcAndSetCtrlsPosFromColBtn:NO];
}

- (void)calcAndSetCtrlsPosFromColBtn:(BOOL)fromColBtn
{
	const bool isNotLessMode = !NppParameters::getInstance().getNppGUI()._findWindowLessMode;

	const NSRect rcBtn1stPos = [_btnFindNext frame];   // IDOK
	const NSRect rcBtn2ndPos = [_btnReplace frame];    // IDREPLACE
	const NSRect rcBtn3rdPos = [_btnReplaceAll frame]; // IDREPLACEALL
	const CGFloat btnGap = rcBtn3rdPos.origin.y - NSMaxY(rcBtn2ndPos);   // 18 px

	if (isNotLessMode)
	{
		const CGFloat btnGapDbl = 2 * btnGap;
		const CGFloat btnGapOneHalf = 3 * btnGap / 2;

		CGFloat yFrame = -btnGapOneHalf;
		CGFloat hFrame = btnGapDbl;
		NSRect closeNewRc;

		switch (_currentStatus)
		{
			case FIND_DLG:
			{
				// IDC_FINDALL_CURRENTFILE (298,56,91,21) — the tall button
				// ends the group frame (the OpenedFiles sibling is its y
				// anchor for the Close row).
				closeNewRc = NSMakeRect(298 * kDLU, 81 * kDLU, 91 * kDLU, 21 * kDLU);
				const NSRect rcBtn3rdPosLarge = NSMakeRect(298 * kDLU, 56 * kDLU, 91 * kDLU, 21 * kDLU);
				yFrame += rcBtn2ndPos.origin.y;
				hFrame += (NSMaxY(rcBtn3rdPosLarge) - rcBtn2ndPos.origin.y);
				break;
			}

			case REPLACE_DLG:
			{
				closeNewRc = NSMakeRect(298 * kDLU, 74 * kDLU, 91 * kDLU, 21 * kDLU); // IDC_REPLACE_OPENEDFILES
				yFrame += rcBtn3rdPos.origin.y;
				hFrame += (NSHeight(rcBtn3rdPos));
				break;
			}

			case FINDINFILES_DLG:
			case FINDINPROJECTS_DLG:
			{
				// :5563-5567 — Close sits under the 2nd-column button
				// (IDREPLACE's row = Replace in Files' rect).
				closeNewRc = rcBtn2ndPos;
				break;
			}

			case MARK_DLG:
			{
				yFrame += rcBtn2ndPos.origin.y;
				hFrame += (rcBtn2ndPos.origin.y - rcBtn1stPos.origin.y);
				closeNewRc = [_btnCopyMarked frame];      // IDC_COPY_MARKED_TEXT
				break;
			}
		}

		// IDCANCEL under the last right-column button (:5582)
		[_btnClose setFrameOrigin:NSMakePoint(closeNewRc.origin.x,
		                                      NSMaxY(closeNewRc) + btnGap)];

		// The In-selection group frame (:5585-5591)
		if (_currentStatus == FIND_DLG || _currentStatus == REPLACE_DLG || _currentStatus == MARK_DLG)
		{
			const NSRect rcCheckBtn = [_chkInSelection frame];
			const CGFloat xFrame = rcCheckBtn.origin.x - btnGapOneHalf;
			const CGFloat wFrame = (NSMaxX(rcBtn2ndPos) - rcCheckBtn.origin.x) + btnGapDbl;
			[_grpInSelection setFrame:NSMakeRect(xFrame, yFrame, wFrame, hFrame)];
		}
	}
	else
	{
		// less mode — the rc template positions (the reference's untouched
		// IDCANCEL/IDC_REPLACEINSELECTION rects).
		[_btnClose setFrame:_rcCloseBase];
		[_grpInSelection setFrame:_rcGrpInSelBase];
	}

	// MARK_DLG button rows (:5594-5600) — normal: the IDREPLACE/IDREPLACEALL
	// rows; less: shifted one row up (the IDOK/IDREPLACE rows).
	if (_currentStatus == MARK_DLG)
	{
		const NSRect rcMark = isNotLessMode ? rcBtn2ndPos : rcBtn1stPos;
		const NSRect rcMarkClear = isNotLessMode ? rcBtn3rdPos : rcBtn2ndPos;
		[_btnMarkAll setFrameOrigin:NSMakePoint(rcMark.origin.x, rcMark.origin.y)];
		[_btnClearAll setFrameOrigin:NSMakePoint(rcMarkClear.origin.x, rcMarkClear.origin.y)];
	}

	// IDD_RESIZE_TOGGLE_BUTTON follows the IDC_2_BUTTONS_MODE column (:5602-
	// 5617) — y = slider.top + gap/2 normal, btn2nd.top + gap/2 less.
	if (fromColBtn)
	{
		const NSRect rc2ModeCheck = [_chk2Buttons frame];
		CGFloat yColBtn = btnGap / 2;
		yColBtn += isNotLessMode ? NSMinY(_sliderTrans.frame) : NSMinY(rcBtn2ndPos);
		[_btnResize setFrameOrigin:NSMakePoint(rc2ModeCheck.origin.x, yColBtn)];
	}
}

// layoutFindWhatAndHighlight (:4344) — the highlight icon docks right of the
// Find combo on the Find tab, and right-ends the Replace-combo column on the
// Replace tab (the Find combo shrinks to leave a gap before it).
- (void)layoutFindWhatAndHighlight
{
	const CGFloat gap = 8;                             // _dpiManager.scale(8), Tier-3 1:1
	const NSRect rcFind = [_comboFind frame];
	const NSRect rcReplace = [_comboReplace frame];
	const NSRect rcChk = [_chkHighlight frame];

	const bool isReplace = (_currentStatus == REPLACE_DLG);
	const CGFloat chkLeft = isReplace ? (NSMaxX(rcReplace) - rcChk.size.width)
	                                  : (NSMaxX(rcReplace) + gap);
	const CGFloat findRight = isReplace ? (chkLeft - gap) : NSMaxX(rcReplace);

	NSRect f = rcFind;
	f.size.width = findRight - f.origin.x;
	[_comboFind setFrame:f];                           // SWP_NOMOVE | SWP_NOZORDER

	f = rcChk;
	f.origin.x = chkLeft;                              // y keeps rcCheckbox.top
	[_chkHighlight setFrame:f];
}

// hideOrShowCtrl4reduceOrNormalMode (:4432) — the less-mode hide lists
// (_reduce2hide_match/_mode/_transparency + the per-tab _reduce2hide_find /
// _reduce2hide_findReplace/_reduce2hide_mark, FindReplaceDlg.h:517-530). The
// Backward-direction checkbox joins the lists with the Mark tab (Phase 27,
// isBackwardAllowed :5474); the Find-All buttons join with Phase 28.
- (void)hideOrShowCtrl4reduceOrNormalMode
{
	const bool hide = NppParameters::getInstance().getNppGUI()._findWindowLessMode;
	const BOOL hidden = hide ? YES : NO;

	// showEnableCtrls(_reduce2hide_match/_mode/_transparency) — hide +
	// enable/disable together (the disabled state matters when the controls
	// are hidden, the reference's EnableWindow runs too).
	for (NSControl *c in @[ _chkWholeWord, _chkMatchCase, _grpMode, _radNormal, _radExtended,
	                        _radRegex, _chkDotNL, _chkTransparent, _grpTrans, _transCheckPatch,
	                        _radTransLoss, _radTransAlways, (NSControl *)_sliderTrans ])
		[c setHidden:hidden];
	[_chkWholeWord setEnabled:!hide];
	[_chkMatchCase setEnabled:!hide];
	[_chkDotNL setEnabled:!hide];
	[_radNormal setEnabled:!hide];
	[_radExtended setEnabled:!hide];
	[_radRegex setEnabled:!hide];
	[_chkTransparent setEnabled:!hide];
	[_radTransLoss setEnabled:!hide];
	[_radTransAlways setEnabled:!hide];
	[_sliderTrans setEnabled:!hide];

	const bool isRegex = (_radRegex.state == NSControlStateValueOn);
	// enableFindDlgItem(IDREDOTMATCHNL, isRegex && !hide) /
	// enableFindDlgItem(IDWHOLEWORD, !isRegex && !hide) (:4459-4461) — the
	// regex rule re-applies after the enable-all above.
	[_chkDotNL setEnabled:(isRegex && !hide)];
	[_chkWholeWord setEnabled:(!isRegex && !hide)];

	// isBackwardAllowed (:5474) — regex backward needs the power-user flag;
	// the less mode also disables (the checkbox is in every tab's list).
	const bool isBackwardAllowed = (!isRegex || NppParameters::getInstance().regexBackward4PowerUser()) && !hide;

	// _reduce2hide_find / _reduce2hide_findReplace / _reduce2hide_mark
	// (hiding IDCANCEL is the reference's; the Escape/⌘W routing keeps
	// working through the window mask — the close box lives in the title
	// bar here). Backward/Wrap/In-selection(+group) are members of the
	// Find/Replace/Mark lists ONLY: the FiF list (_reduce2hide_fif, :526-527)
	// holds the field column + the two option checks, so those four stay
	// hidden on the FiF tab exactly as enableFindInFilesControls(true, ·)
	// left them (:4386-4415) — the reference's showCtrls touches the current
	// tab's list only.
	[_btnClose setHidden:hidden];
	if (_currentStatus == FIND_DLG || _currentStatus == REPLACE_DLG || _currentStatus == MARK_DLG)
	{
		[_chkBackward setHidden:hidden];
		[_chkWrap setHidden:hidden];
		[_chkInSelection setHidden:hidden];
		[_grpInSelection setHidden:hidden];
	}
	if (_currentStatus == REPLACE_DLG) {
		[_chkReplaceAndStop setHidden:hidden];
		[_btnReplaceAll setHidden:hidden];
		[_btnReplaceAllOpened setHidden:hidden];
		[_chkConfirmOpenDocs setHidden:hidden];
	} else if (_currentStatus == FIND_DLG) {
		// _reduce2hide_find (:523) — Backward/Wrap/In-selection(+group)/the
		// Find-All pair/IDCANCEL. The Mark trio is NOT in this
		// list — enableMarkAllControls(false) keeps it hidden on Find.
		[_btnFindAllCurrent setHidden:hidden];         // :523 (Phase 28)
		[_btnFindAllOpened setHidden:hidden];
		[_chkBackward setEnabled:isBackwardAllowed];   // :5484
		[_btnFindPrev setEnabled:isBackwardAllowed];
	} else if (_currentStatus == FINDINFILES_DLG) {
		// _reduce2hide_fif (:526-527) — the whole FiF field column + the two
		// option checkboxes + IDCANCEL (already hidden above). showCtrls,
		// not showEnableCtrls: enablement is untouched.
		[_lblFilters setHidden:hidden];
		[_comboFilters setHidden:hidden];
		[_lblFilterTip setHidden:hidden];
		[_lblDir setHidden:hidden];
		[_comboDir setHidden:hidden];
		[_btnBrowse setHidden:hidden];
		[_btnDirFromDoc setHidden:hidden];
		[_chkRecursive setHidden:hidden];
		[_chkHidden setHidden:hidden];
	} else if (_currentStatus == FINDINPROJECTS_DLG) {
		// _reduce2hide_fip (FindReplaceDlg.h:528-529) — the Filters pair + the
		// project trio + IDCANCEL (already hidden above). showCtrls, not
		// showEnableCtrls: enablement is untouched (the panel-check rule owns
		// that).
		[_lblFilters setHidden:hidden];
		[_comboFilters setHidden:hidden];
		[_lblFilterTip setHidden:hidden];
		[_chkProject1 setHidden:hidden];
		[_chkProject2 setHidden:hidden];
		[_chkProject3 setHidden:hidden];
	} else if (_currentStatus == MARK_DLG) {
		// _reduce2hide_mark (:5507-5511) — the Mark tab's own set (Count and
		// the Find-All pair are already hidden by enableMarkFunc).
		[_chkMarkLine setHidden:hidden];
		[_chkPurge setHidden:hidden];
		[_btnCopyMarked setHidden:hidden];
		[_chkBackward setEnabled:isBackwardAllowed];   // :5510
		[_btnFindPrev setEnabled:isBackwardAllowed];
	}
}

#pragma mark - fillFindHistory (:405)

- (void)fillFindHistory
{
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	const NppGUI& nppGUI = NppParameters::getInstance().getNppGUI();   // :438

	// fillComboHistory(IDFINDWHAT, _findHistoryFinds) (:410) — the loaded
	// history seeds the list; the returned text is what the field shows.
	const std::wstring shown = nppFillComboHistory(_findWhatItems, findHistory._findHistoryFinds);
	[self reloadComboItems];
	[_comboFind setStringValue:StrFromW(shown)];

	// fillComboHistory(IDREPLACEWITH, _findHistoryReplaces) (:412) — Phase 26.
	const std::wstring shownReplace = nppFillComboHistory(_replaceItems, findHistory._findHistoryReplaces);
	[self reloadReplaceItems];
	[_comboReplace setStringValue:StrFromW(shownReplace)];

	// fillComboHistory(IDD_FINDINFILES_FILTERS_COMBO, _findHistoryFilters) +
	// fillComboHistory(IDD_FINDINFILES_DIR_COMBO, _findHistoryPaths) (:411-
	// 412, Phase 28).
	const std::wstring shownFilters = nppFillComboHistory(_filterItems, findHistory._findHistoryFilters);
	[self reloadFilterItems];
	[_comboFilters setStringValue:StrFromW(shownFilters)];

	const std::wstring shownDir = nppFillComboHistory(_dirItems, findHistory._findHistoryPaths);
	[self reloadDirItems];
	[_comboDir setStringValue:StrFromW(shownDir)];

	// BM_SETCHECK block (:415-442) — the Find-tab subset + the Mark tab's
	// Bookmark-line/Purge/Backward checkboxes (:418/:432-433, Phase 27).
	_chkWrap.state        = findHistory._isWrap ? NSControlStateValueOn : NSControlStateValueOff;
	_chkWholeWord.state   = findHistory._isMatchWord ? NSControlStateValueOn : NSControlStateValueOff;
	_chkMatchCase.state   = findHistory._isMatchCase ? NSControlStateValueOn : NSControlStateValueOff;
	_chkBackward.state    = !findHistory._isDirectionDown ? NSControlStateValueOn : NSControlStateValueOff;
	_chkMarkLine.state    = findHistory._isBookmarkLine ? NSControlStateValueOn : NSControlStateValueOff;
	_chkPurge.state       = findHistory._isPurge ? NSControlStateValueOn : NSControlStateValueOff;
	_radNormal.state      = (findHistory._searchMode == FindHistory::normal) ? NSControlStateValueOn : NSControlStateValueOff;
	_radExtended.state    = (findHistory._searchMode == FindHistory::extended) ? NSControlStateValueOn : NSControlStateValueOff;
	_radRegex.state       = (findHistory._searchMode == FindHistory::regExpr) ? NSControlStateValueOn : NSControlStateValueOff;
	_chkDotNL.state       = findHistory._dotMatchesNewline ? NSControlStateValueOn : NSControlStateValueOff;
	_chk2Buttons.state    = findHistory._isSearch2ButtonsMode ? NSControlStateValueOn : NSControlStateValueOff;
	_chkHighlight.state   = findHistory._findDlgHighlightMatches ? NSControlStateValueOn : NSControlStateValueOff;
	// FiF option checkboxes (:420-421, Phase 28).
	_chkHidden.state      = findHistory._isFifInHiddenFolder ? NSControlStateValueOn : NSControlStateValueOff;
	_chkRecursive.state   = findHistory._isFifRecursive ? NSControlStateValueOn : NSControlStateValueOff;
	// The Find-in-Projects trio (:423-425, Phase 48). enableProjectCheckmarks
	// (the WM_ACTIVATE hop) then disables/unchecks the panels that are not open.
	_chkProject1.state    = findHistory._isFifProjectPanel_1 ? NSControlStateValueOn : NSControlStateValueOff;
	_chkProject2.state    = findHistory._isFifProjectPanel_2 ? NSControlStateValueOn : NSControlStateValueOff;
	_chkProject3.state    = findHistory._isFifProjectPanel_3 ? NSControlStateValueOn : NSControlStateValueOff;

	// NppGUI-backed Replace-tab checkboxes (:439-440, Phase 26).
	_chkConfirmOpenDocs.state = nppGUI._confirmReplaceInAllOpenDocs ? NSControlStateValueOn : NSControlStateValueOff;
	_chkReplaceAndStop.state  = nppGUI._replaceStopsWithoutFindingNext ? NSControlStateValueOn : NSControlStateValueOff;

	// regex history mode: whole-word unchecked+disabled, backward unchecked+
	// disabled, Find Prev gated (:444-456 — Phase 27 adds the Backward-
	// direction checkbox itself).
	if (findHistory._searchMode == FindHistory::regExpr) {
		_chkWholeWord.state = NSControlStateValueOff;
		[_chkWholeWord setEnabled:NO];
		_chkBackward.state = NSControlStateValueOff;
		[_chkBackward setEnabled:NppParameters::getInstance().regexBackward4PowerUser()];
		[_btnFindPrev setEnabled:NppParameters::getInstance().regexBackward4PowerUser()];
		[_chkDotNL setEnabled:YES];
	}

	// Transparency restore (:459-493): isTransparentAvailable() is always
	// true on macOS (Tier-2 alphaValue).
	[_sliderTrans setDoubleValue:findHistory._transparency];
	if (findHistory._transparencyMode == FindHistory::none) {
		[_radTransLoss setEnabled:NO];
		[_radTransAlways setEnabled:NO];
		[_sliderTrans setEnabled:NO];
	} else {
		_chkTransparent.state = NSControlStateValueOn;
		if (findHistory._transparencyMode == FindHistory::onLosingFocus) {
			_radTransLoss.state = NSControlStateValueOn;
		} else {
			_radTransAlways.state = NSControlStateValueOn;
			_transparencyActive = YES;                 // setTransparent(_hSelf, percent) (:489)
		}
	}

	// Seed _options from the restored controls (initOptionsFromDlg, :5047).
	[self initOptionsFromDlg];
}

- (void)reloadComboItems
{
	[_comboFind removeAllItems];
	for (const std::wstring &item : _findWhatItems)
		[_comboFind addItemWithObjectValue:StrFromW(item)];
}

// Phase 26 — the IDREPLACEWITH sibling of reloadComboItems.
- (void)reloadReplaceItems
{
	[_comboReplace removeAllItems];
	for (const std::wstring &item : _replaceItems)
		[_comboReplace addItemWithObjectValue:StrFromW(item)];
}

// Phase 28 — the FiF combos' siblings.
- (void)reloadFilterItems
{
	[_comboFilters removeAllItems];
	for (const std::wstring &item : _filterItems)
		[_comboFilters addItemWithObjectValue:StrFromW(item)];
}

- (void)reloadDirItems
{
	[_comboDir removeAllItems];
	for (const std::wstring &item : _dirItems)
		[_comboDir addItemWithObjectValue:StrFromW(item)];
}

// initOptionsFromDlg (:5047) — Find-tab subset.
- (void)initOptionsFromDlg
{
	_options._isWholeWord = (_chkWholeWord.state == NSControlStateValueOn);
	_options._isMatchCase = (_chkMatchCase.state == NSControlStateValueOn);
	_options._searchType = (_radRegex.state == NSControlStateValueOn) ? FindRegex
	                   : (_radExtended.state == NSControlStateValueOn) ? FindExtended : FindNormal;
	_options._isWrapAround = (_chkWrap.state == NSControlStateValueOn);
	// Phase 26 — the In-selection checkbox (its enabled/checked state is the
	// activation logic's, updateInSelectionOnActivate; the reference seeds
	// _options._isInSelection there too, :1923 — initOptionsFromDlg reads the
	// box as-is).
	_options._isInSelection = (_chkInSelection.state == NSControlStateValueOn);
	_options._dotMatchesNewline = (_chkDotNL.state == NSControlStateValueOn);
	// Mark-tab options (:5056-5057/:5059) — the checkboxes exist on every
	// tab (hidden on Find/Replace, where they read unchecked exactly like
	// the reference's IsDlgButtonChecked on a hidden control).
	_options._doPurge = (_chkPurge.state == NSControlStateValueOn);
	_options._doMarkLine = (_chkMarkLine.state == NSControlStateValueOn);
	// _whichDirection from the Backward-direction checkbox (:5059) — the
	// unchecked default (DIR_DOWN) matches the reference's hidden-control
	// read on the Find/Replace tabs.
	_options._whichDirection = (_chkBackward.state == NSControlStateValueOn) ? DIR_UP : DIR_DOWN;
	// FiF options (:5061-5062, Phase 28) — the hidden-control read on the
	// other tabs matches the persisted defaults (recursive on, hidden off).
	_options._isRecursive = (_chkRecursive.state == NSControlStateValueOn);
	_options._isInHiddenDir = (_chkHidden.state == NSControlStateValueOn);
	// The project-panel trio (:5063-5065, Phase 48) — same rule: off the FIP
	// tab the boxes are hidden but still carry the persisted (and
	// enableProjectCheckmarks-cleared) state.
	_options._isProjectPanel_1 = (_chkProject1.state == NSControlStateValueOn);
	_options._isProjectPanel_2 = (_chkProject2.state == NSControlStateValueOn);
	_options._isProjectPanel_3 = (_chkProject3.state == NSControlStateValueOn);
}

#pragma mark - options accessors

// FindReplaceDlg.h:344 — `const FindOption& getCurrentOptions() const { return
// *_env; }` (and the getDir2Search/getFilters/getDirectory getters next to it
// all read _env too): the engine-facing options, i.e. the dialog's struct
// except while a saved Find/Replace command is being replayed.
- (const FindOption *)getCurrentOptions { return _env; }

// The port seam of the same indirection (Phase 43 suite).
- (FindOption *)macroEnv { return _env; }

- (const std::wstring &)getText2search { return _options._str2Search; }

#pragma mark - setSearchText (FindReplaceDlg.cpp:5851/5877)

- (void)setSearchText:(const wchar_t *)txt2find
{
	[_comboFind setStringValue:StrFromW(txt2find ? txt2find : L"")];
}

- (std::wstring)setSearchTextWithSettings
{
	const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
	if (!nppGui._fillFindFieldWithSelected)
		return std::wstring();

	NppEditorView *ev = [_viewManager editView];
	NSInteger selStrCharNum = 0;
	NSString *selStr = [ev getSelectedTextToNSString:(BOOL)nppGui._fillFindFieldSelectCaret
	                                   selCharNumber:&selStrCharNum];
	std::wstring selW = WFromNSString(selStr);

	if (!selW.empty() && selStrCharNum <= nppGui._fillFindWhatThreshold) {
		[self setSearchText:selW.c_str()];
		[self updateMatchHighlighting];
		return selW;
	}
	return std::wstring();
}

#pragma mark - Find Next / Previous (button handlers, :2159-2226)

- (void)findNextClicked:(id)sender { [self doFindNextFrom:sender]; }
- (void)findPrevClicked:(id)sender { [self doFindNextFrom:sender]; }

// The IDC_FINDNEXT / IDC_FINDPREV / IDOK branches unified (:2159-2226): the
// dedicated prev/next buttons set the direction outright; IDOK (Enter)
// reverts the direction while Shift is held (GetKeyState(VK_SHIFT) & SHIFTED,
// :2185-2191).
- (void)doFindNextFrom:(id)sender
{
	// setStatusbarMessage(wstring(), FSNoMessage) (:2163)
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];

	// _options._str2Search = getTextFromCombo + updateCombo (:2165-2167)
	const std::wstring findText = WFromNSString([_comboFind stringValue]);
	_options._str2Search = findText;
	nppUpdateComboHistory(_findWhatItems, findText);
	[self reloadComboItems];

	bool direction_bak = _options._whichDirection;

	if (sender == _btnFindPrev)
		_options._whichDirection = DIR_UP;
	else
		_options._whichDirection = DIR_DOWN;

	// IDOK + Shift pressed → revert (:2182-2192; the 2-button "Find Next" is
	// IDC_FINDNEXT — no shift semantics there).
	if (sender == _btnFindNext && (NSApp.currentEvent.modifierFlags & NSEventModifierFlagShift))
		_options._whichDirection = !_options._whichDirection;

	if ((_options._whichDirection == DIR_UP) && (_options._searchType == FindRegex)
	    && !NppParameters::getInstance().regexBackward4PowerUser())
	{
		// regexBackwardMsgBox (:2194-2201) — Phase 26: the regex engine is
		// live, so the notice is shown (OK opens/focuses the Find dialog).
		[self regexBackwardMsgBox];
	}
	else
	{
		// :2202-2203 — the recorded step (the literal IDOK for all three entry
		// points: IDC_FINDPREV/IDC_FINDNEXT/IDOK share the case, and the verb
		// stored is IDOK).
		if ([self _isMacroRecording])
			[self saveInMacro:IDOK cmdType:FR_OP_FIND];

		FindStatus findStatus = FSFound;
		[self processFindNext:_options._str2Search.c_str() options:&_options
		               status:&findStatus findNextType:FINDNEXTTYPE_FINDNEXT];

		// wrap notifications to the strip (:2208-2219)
		if (findStatus == FSEndReached)
			[self setStatusbarMessage:FIND_STATUS_END_REACHED_TEXT status:FSEndReached];
		else if (findStatus == FSTopReached)
			[self setStatusbarMessage:FIND_STATUS_TOP_REACHED_TEXT status:FSTopReached];
	}

	// restore the shift-overwritten direction (:2223)
	_options._whichDirection = direction_bak;
}

#pragma mark - processFindNext (engine + dialog side effects, :3028)

- (BOOL)processFindNext:(const wchar_t *)txt2find
                options:(const FindOption *)pOptions
                 status:(FindStatus *)oFindStatus
           findNextType:(FindNextType)findNextType
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return false;

	const bool found = ::processFindNext(engine, txt2find, pOptions, oFindStatus, findNextType);

	if (!found && pOptions->_searchType == FindRegex && !nppGetBoostRegexErrMsg().empty())
	{
		// posFind == FIND_INVALID_REGULAR_EXPRESSION (:3201-3205) — the Boost
		// engine recorded a compile error (g_exceptionMessage non-empty only
		// for the failed search that just ran). The reference calls
		// setStatusbarMessageWithRegExprErr here; the tooltip (the regex error)
		// is what makes processReplace's _statusbarTooltipMsg guard keep this
		// message instead of the "not found" one.
		[self setStatusbarMessageWithRegExprErr:engine];
	}
	else if (!found && oFindStatus && *oFindStatus == FSNotFound
	    && pOptions->_incrementalType == NotIncremental)
	{
		// The reference composes this inside processFindNext (:3177-3197):
		// message + pebkac reason (from the dialog's own options, the
		// isTheMostLaxMode check) + beep/flash + focus.
		const std::wstring msg = nppBuildNotFoundMessage(txt2find, pOptions);
		const std::wstring reason = nppBuildNotFoundReason(_options);
		[self setStatusbarMessage:msg status:FSNotFound];
		[self setStatusStripReason:reason];

		if (!self.isVisible)
			[[self _currentEditorView] grabFocus];     // the dialog's hidden branch (:3189)
		else
			[_window makeFirstResponder:_comboFind];   // SetFocus(IDFINDWHAT) (:3193)
	}
	else if (found)
	{
		// setStatusbarMessage(L"", FSNoMessage) on success (:3208)
		[self setStatusbarMessage:std::wstring() status:FSNoMessage];

		// The other half of the engine's SCI_STOPRECORD (:3215 — the positioning
		// of the found match must not be recorded): the reference resumes the
		// recording, but only when Notepad_plus is really recording a macro
		// (:3221-3224). NPPM_GETCURRENTMACROSTATUS is the dialog's isMacroRecording
		// query, and the statement sits after the strip clear, exactly where the
		// reference has it (nothing touches the view between the two).
		if ([_macroHost isMacroRecording])
			engine->execute(SCI_STARTRECORD);
	}

	return found;
}

#pragma mark - Replace tab (Phase 26 — :2378/:2594/:2569/:3241)

- (void)setReplaceText:(const wchar_t *)txt2replace
{
	[_comboReplace setStringValue:StrFromW(txt2replace ? txt2replace : L"")];
}

- (std::wstring)findFieldText
{
	return WFromNSString([_comboFind stringValue]);
}

- (std::wstring)replaceFieldText
{
	return WFromNSString([_comboReplace stringValue]);
}

- (BOOL)inSelectionChecked { return _chkInSelection.state == NSControlStateValueOn; }
- (BOOL)inSelectionEnabled { return [_chkInSelection isEnabled]; }

// PORT SEAM (Phase-27 suite) — the Mark tab's checkboxes + the Backward
// enablement (see the header).
- (BOOL)markLineChecked { return _chkMarkLine.state == NSControlStateValueOn; }
- (BOOL)purgeChecked { return _chkPurge.state == NSControlStateValueOn; }
- (BOOL)backwardChecked { return _chkBackward.state == NSControlStateValueOn; }
- (BOOL)backwardEnabled { return [_chkBackward isEnabled]; }

// PORT SEAM (Phase-27 suite) — the Mark-tab set + the In-selection group box.
- (BOOL)markSetVisible
{
	return ![_chkMarkLine isHidden] && ![_chkPurge isHidden] && ![_btnCopyMarked isHidden];
}
- (BOOL)inSelectionGroupVisible { return ![_grpInSelection isHidden]; }

// PORT SEAM (Phase-27 suite) — the status strip's text + tooltip.
- (std::wstring)statusStripText { return WFromNSString([_statusStrip stringValue]); }
- (BOOL)statusStripShowsGlyph
{
	return [(NppFindStatusStripField *)_statusStrip showsTooltipGlyph];
}

- (std::wstring)statusStripToolTip
{
	return _statusStrip.toolTip ? WFromNSString(_statusStrip.toolTip) : std::wstring();
}

// PORT SEAM (Phase-27 suite) — programmatic Mark-tab checkbox clicks (the
// user's IDC_MARKLINE_CHECK / IDC_PURGE_CHECK / IDC_BACKWARDDIRECTION path:
// set the box, run the handler).
- (void)setMarkLineChecked:(BOOL)on
{
	_chkMarkLine.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self markLineToggled:nil];
}

- (void)setPurgeChecked:(BOOL)on
{
	_chkPurge.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self purgeToggled:nil];
}

- (void)setBackwardChecked:(BOOL)on
{
	_chkBackward.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self backwardToggled:nil];
}

// updateCombos (:561) — push both fields' current text into their lists.
- (void)updateCombos
{
	nppUpdateComboHistory(_findWhatItems, WFromNSString([_comboFind stringValue]));
	nppUpdateComboHistory(_replaceItems, WFromNSString([_comboReplace stringValue]));
	[self reloadComboItems];
	[self reloadReplaceItems];
}

// IDREPLACE (:2378) — the Replace button.
- (void)replaceClicked:(id)sender
{
	if (_currentStatus != REPLACE_DLG)
		return;

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];
	_options._str2Search = WFromNSString([_comboFind stringValue]);
	_options._str4Replace = WFromNSString([_comboReplace stringValue]);
	[self updateCombos];

	// :2391-2393 — the recorded step (the reference brackets it inside
	// _isFindReplacing, a flag with no ported consumer — see execSavedCommand).
	if ([self _isMacroRecording])
		[self saveInMacro:IDREPLACE cmdType:FR_OP_REPLACE];

	[self processReplace:_options._str2Search.c_str() replace:_options._str4Replace.c_str()];
}

// processReplace (:3241) — the single-step replace. Verbatim flow: the
// read-only guard, find-next-for-replace, the replace only when the next
// find lands exactly on the previous selection, then the follow-up find
// (unless replace-and-stop) with its wrap / found / no-more messages.
- (BOOL)processReplace:(const wchar_t *)txt2find replace:(const wchar_t *)txt2replace
{
	// The reference's default argument (FindReplaceDlg.h:308) — the options fall
	// back to _env, which is the dialog's own struct outside macro playback.
	return [self processReplace:txt2find replace:txt2replace options:NULL];
}

- (BOOL)processReplace:(const wchar_t *)txt2find replace:(const wchar_t *)txt2replace
               options:(const FindOption *)options
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return false;

	bool moreMatches;
	if (!txt2find || !txt2find[0] || !txt2replace)
		return false;

	if (engine->getCurrentBuffer() && engine->getCurrentBuffer()->isReadOnly()) {
		[self setStatusbarMessage:L"Replace: Cannot replace text. The current document is read only."
		                   status:FSNotFound];
		return false;
	}

	// FindReplaceDlg.cpp:3257 — `FindOption replaceOptions = options ? *options
	// : *_env;` (the recorded step's options during playback).
	FindOption replaceOptions = options ? *options : *_env;
	replaceOptions._incrementalType = FirstIncremental;   // no not-found strip (:3258)

	// (the isSearchUnicodeCharOnAnsi guards, :3263-3280 — Tier-4, the port's
	// documents are always UTF-8.)

	const Sci_CharacterRangeFull currentSelection = engine->getSelection();
	FindStatus status;
	moreMatches = [self processFindNext:txt2find options:&replaceOptions
	                           status:&status findNextType:FINDNEXTTYPE_FINDNEXTFORREPLACE];

	if (moreMatches) {
		const Sci_CharacterRangeFull nextFind = engine->getSelection();

		// Replace only when the next find is the same as the last selection.
		if (nextFind.cpMin == currentSelection.cpMin && nextFind.cpMax == currentSelection.cpMax) {
			const bool isRegExp = replaceOptions._searchType == FindRegex;
			const intptr_t start = currentSelection.cpMin;
			intptr_t replacedLen = 0;

			if (isRegExp) {
				replacedLen = engine->replaceTargetRegExMode(txt2replace);
			} else if (replaceOptions._searchType == FindExtended) {
				// convertExtendedToString on the replace text (:3301-3308)
				int stringSizeReplace = static_cast<int>(std::wcslen(txt2replace));
				std::unique_ptr<wchar_t[]> pText2ReplaceExtended = std::make_unique<wchar_t[]>(stringSizeReplace + 1);
				Searching::convertExtendedToString(txt2replace, pText2ReplaceExtended.get(), stringSizeReplace);
				replacedLen = engine->replaceTarget(pText2ReplaceExtended.get());
			} else {
				replacedLen = engine->replaceTarget(txt2replace);
			}
			engine->execute(SCI_SETSEL, start + replacedLen, start + replacedLen);

			const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
			if (nppGui._replaceStopsWithoutFindingNext) {
				// "Replace: 1 occurrence was replaced." (:3316)
				[self setStatusbarMessage:L"Replace: 1 occurrence was replaced." status:FSMessage];
			} else {
				// the follow-up find (:3322-3350)
				moreMatches = [self processFindNext:txt2find options:&replaceOptions
				                           status:&status findNextType:FINDNEXTTYPE_REPLACENEXT];
				if (status == FSEndReached)
					[self setStatusbarMessage:FIND_STATUS_REPLACE_END_REACHED_TEXT status:FSEndReached];
				else if (status == FSTopReached)
					[self setStatusbarMessage:FIND_STATUS_REPLACE_TOP_REACHED_TEXT status:FSTopReached];
				else if (moreMatches)
					[self setStatusbarMessage:L"Replace: 1 occurrence was replaced. The next occurrence found."
					                   status:FSMessage];
				else
					[self setStatusbarMessage:L"Replace: 1 occurrence was replaced. No more occurrences were found."
					                   status:FSMessage];
			}
		}
	} else {
		// not found (:3355-3368) — "Replace: no occurrence was found" + scope
		// + the pebkac reason tooltip. The reference's guard is
		// `_statusbarTooltipMsg.empty()` (a non-empty tooltip = a find problem
		// already on the strip → keep it). Here: an invalid regex already put
		// the Boost error on the strip via processFindNext (its tooltip is the
		// regex error), so skip the not-found message in that case.
		const bool regexErrorShown = replaceOptions._searchType == FindRegex
		                             && !nppGetBoostRegexErrMsg().empty();
		if (!regexErrorShown) {
			std::wstring msg = L"Replace: no occurrence was found";
			msg += L" ";
			msg += nppGetScopeInfoForStatusBar(&_options);

			[self setStatusbarMessage:msg status:FSNotFound];
			const std::wstring reason = nppBuildNotFoundReason(_options);
			[self setStatusStripReason:reason];
		}
	}

	return moreMatches;
}

// IDREPLACEALL (:2594) — Replace All (the undo-grouped nppProcessAll).
- (void)replaceAllClicked:(id)sender
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	if (_currentStatus != REPLACE_DLG)
		return;

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];

	if (engine->getCurrentBuffer() && engine->getCurrentBuffer()->isReadOnly()) {
		// "Replace: Cannot replace text. The current document is read only."
		// (:2601 — the reference reuses the read-only string here.)
		[self setStatusbarMessage:L"Replace: Cannot replace text. The current document is read only."
		                   status:FSNotFound];
		return;
	}

	_options._str2Search = WFromNSString([_comboFind stringValue]);
	_options._str4Replace = WFromNSString([_comboReplace stringValue]);
	[self updateCombos];

	// :2616 — the recorded step.
	if ([self _isMacroRecording])
		[self saveInMacro:IDREPLACEALL cmdType:FR_OP_REPLACE];

	engine->execute(SCI_BEGINUNDOACTION);
	const int nbReplaced = nppProcessAll(engine, ProcessReplaceAll, &_options, false);
	engine->execute(SCI_ENDUNDOACTION);

	if (nbReplaced == FIND_INVALID_REGULAR_EXPRESSION) {
		[self setStatusbarMessageWithRegExprErr:engine];
		return;
	}

	std::wstring result;
	if (nbReplaced == 1) {
		result = L"Replace All: 1 occurrence was replaced";
	} else {
		result = stringReplace(L"Replace All: $INT_REPLACE$ occurrences were replaced",
		                       L"$INT_REPLACE$", std::to_wstring(nbReplaced));
	}
	result += L" ";
	result += nppGetScopeInfoForStatusBar(&_options);

	// the pebkac reason when nothing matched in a stricter-than-lax mode (:2644)
	const bool isTheMostLaxMode = _options._isWrapAround && !_options._isMatchCase && !_options._isWholeWord;
	const std::wstring reason = (nbReplaced == 0 && !isTheMostLaxMode) ? nppBuildNotFoundReason(_options)
	                                                                   : std::wstring();
	[self setStatusbarMessage:result status:FSMessage];
	[self setStatusStripReason:reason];

	// NPPM_INTERNAL_DOCMODIFIEDBYREPLACEALL (:3494) → the tab dirty dot +
	// toolbar; the save-point notification the replacement drives through the
	// main view already runs the port's setDirty path (AppDelegate
	// editorScintillaNotification), so nothing extra to post here.

	// The processAll tail the dialog owns (:3501-3517): when the re-selected
	// in-selection zone came out empty (everything replaced away), the
	// In-selection box is unchecked (threshold mode) and disabled. The engine
	// already did the SETSELECTION/SCROLLRANGE re-selection.
	if (nbReplaced > 0 && _options._isInSelection) {
		const Sci_CharacterRangeFull cr = engine->getSelection();
		if (cr.cpMin == cr.cpMax) {
			if (NppParameters::getInstance().getNppGUI()._inSelectionAutocheckThreshold != 0)
				_chkInSelection.state = NSControlStateValueOff;
			[_chkInSelection setEnabled:NO];
		}
	}

	[_window makeFirstResponder:_comboFind];           // grabFocus (:2652)
}

// IDC_REPLACE_OPENEDFILES (:2569) — the confirm gate, then the parent hop
// (WM_REPLACEALL_INOPENEDDOC → Notepad_plus::replaceInOpenedFiles).
- (void)replaceAllInOpenedDocsClicked:(id)sender
{
	if (_currentStatus != REPLACE_DLG)
		return;

	if (NppParameters::getInstance().getNppGUI()._confirmReplaceInAllOpenDocs) {
		if (![self replaceInOpenDocsConfirmCheck])
			return;
	}

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];
	_options._str2Search = WFromNSString([_comboFind stringValue]);
	_options._str4Replace = WFromNSString([_comboReplace stringValue]);
	[self updateCombos];

	// :2585-2587 — the recorded step.
	if ([self _isMacroRecording])
		[self saveInMacro:IDC_REPLACE_OPENEDFILES cmdType:FR_OP_REPLACE + FR_OP_GLOBAL];

	if (_openedDocsReplaceRunner)
		_openedDocsReplaceRunner();
}

// replaceInOpenDocsConfirmCheck (:2470) — "Are you sure?" OK/Cancel (the
// default button is Cancel, MB_DEFBUTTON2).
- (BOOL)replaceInOpenDocsConfirmCheck
{
	if (_openDocsConfirmHandler)
		return _openDocsConfirmHandler() ? YES : NO;

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Are you sure?";
	[alert setInformativeText:@"Are you sure you want to replace all occurrences in all open documents?"];
	[alert addButtonWithTitle:@"OK"];
	[alert addButtonWithTitle:@"Cancel"];
	// MB_DEFBUTTON2 — the reference's default is Cancel; NSAlert defaults to
	// the first button, so make Cancel the key-equivalent default.
	if (alert.buttons.count > 1)
		[alert.buttons[1] setKeyEquivalent:@"\r"];
	return [alert runModal] == NSAlertFirstButtonReturn;
}

// IDC_REPLACEANDSTOP (:2399) — persist the replace-and-stop flag.
- (void)replaceAndStopToggled:(id)sender
{
	NppParameters::getInstance().getNppGUI()._replaceStopsWithoutFindingNext =
		(_chkReplaceAndStop.state == NSControlStateValueOn);
}

// IDC_CONFIRMREPLACEOPENDOCS (:2562) — persist the confirm flag.
- (void)confirmOpenDocsToggled:(id)sender
{
	NppParameters::getInstance().getNppGUI()._confirmReplaceInAllOpenDocs =
		(_chkConfirmOpenDocs.state == NSControlStateValueOn);
}

#pragma mark - Count + Mark tab (Phase 27 — :2656/:2711/:2765/:2775)

// IDCCOUNTALL (:2656) — Count (the ProcessCountAll loop; the scope ladder —
// direction → CountAll-in-selection → wrap/entire — lives in the engine).
- (void)countClicked:(id)sender
{
	if (_currentStatus != FIND_DLG)
		return;

	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];   // :2660
	_options._str2Search = WFromNSString([_comboFind stringValue]); // :2662-2663
	nppUpdateComboHistory(_findWhatItems, _options._str2Search);    // updateCombo
	[self reloadComboItems];

	const int nbCounted = nppProcessAll(engine, ProcessCountAll, &_options, false);

	if (nbCounted == FIND_INVALID_REGULAR_EXPRESSION) {             // :2669
		[self setStatusbarMessageWithRegExprErr:engine];
		[_window makeFirstResponder:_comboFind];                    // grabFocus
		return;
	}

	std::wstring result;                                            // :2675-2686
	if (nbCounted == 1)
		result = L"Count: 1 match";
	else
		result = stringReplace(L"Count: $INT_REPLACE$ matches",
		                       L"$INT_REPLACE$", commafyInt(static_cast<size_t>(nbCounted)));
	result += L" ";
	result += nppGetScopeInfoForStatusBar(&_options);

	// the pebkac reason when nothing matched in a stricter-than-lax mode, or
	// the regex-empty-match reason (:2688-2698).
	std::wstring reason;
	const bool isTheMostLaxMode = _options._isWrapAround && !_options._isMatchCase && !_options._isWholeWord;
	if (nbCounted == 0 && !isTheMostLaxMode)
		reason = nppBuildNotFoundReason(_options);
	else if (_options._regexEmptyStringFound)
		reason = L"The given regular expression matches empty strings.";

	[self setStatusbarMessage:result status:FSMessage];
	[self setStatusStripReason:reason];

	// :2703-2705 — the recorded step comes last here (after the Count and its
	// strip message, before grabFocus).
	if ([self _isMacroRecording])
		[self saveInMacro:IDCCOUNTALL cmdType:FR_OP_FIND];

	[_window makeFirstResponder:_comboFind];                        // grabFocus (:2707)
}

// IDCMARKALL (:2711) — Mark All: the ProcessMarkAll loop (indicator +
// optional MARK_BOOKMARK lines, purge first when "Purge for each search").
- (void)markAllClicked:(id)sender
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	if (_currentStatus != MARK_DLG)
		return;

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];   // :2715
	_options._str2Search = WFromNSString([_comboFind stringValue]); // :2717-2718
	nppUpdateComboHistory(_findWhatItems, _options._str2Search);    // updateCombo
	[self reloadComboItems];

	// :2732 — the recorded step (before the search, unlike Count).
	if ([self _isMacroRecording])
		[self saveInMacro:IDCMARKALL cmdType:FR_OP_FIND];

	const int nbMarked = nppProcessAll(engine, ProcessMarkAll, &_options, false);

	if (nbMarked == FIND_INVALID_REGULAR_EXPRESSION) {              // :2726
		[self setStatusbarMessageWithRegExprErr:engine];
		[_window makeFirstResponder:_comboFind];                    // grabFocus
		return;
	}

	std::wstring result;                                            // :2732-2743
	if (nbMarked == 1)
		result = L"Mark: 1 match";
	else
		result = stringReplace(L"Mark: $INT_REPLACE$ matches",
		                       L"$INT_REPLACE$", std::to_wstring(nbMarked));
	result += L" ";
	result += nppGetScopeInfoForStatusBar(&_options);

	std::wstring reason;                                            // :2746-2756
	const bool isTheMostLaxMode = _options._isWrapAround && !_options._isMatchCase && !_options._isWholeWord;
	if (nbMarked == 0 && !isTheMostLaxMode)
		reason = nppBuildNotFoundReason(_options);
	else if (_options._regexEmptyStringFound)
		reason = L"The given regular expression matches empty strings.";

	[self setStatusbarMessage:result status:FSMessage];
	[self setStatusStripReason:reason];

	[_window makeFirstResponder:_comboFind];                        // grabFocus (:2759)
}

// IDC_CLEAR_ALL (:2765) — clearMarks (the in-selection scope + the bookmark
// line delete follow the checkboxes) + the strip clear (the engine helper's
// documented remainder).
- (void)clearAllMarksClicked:(id)sender
{
	if (_currentStatus != MARK_DLG)
		return;

	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	// the checkbox options first (initOptionsFromDlg's Mark trio)
	_options._doMarkLine = (_chkMarkLine.state == NSControlStateValueOn);
	_options._isInSelection = (_chkInSelection.isEnabled && _chkInSelection.state == NSControlStateValueOn);

	// :2769 — the recorded step (Clear All stores only the Mark-line +
	// In-selection flags, see saveInMacro's IDC_CLEAR_ALL special case).
	if ([self _isMacroRecording])
		[self saveInMacro:IDC_CLEAR_ALL cmdType:FR_OP_FIND];

	nppClearMarks(engine, _options);
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];   // :4962
}

// IDC_COPY_MARKED_TEXT (:2775) — SendMessage(_hParent, IDM_SEARCH_MARKED-
// TOCLIP) → the dispatcher's markedTextToClipboard(SCE_UNIVERSAL_FOUND_STYLE).
- (void)copyMarkedTextClicked:(id)sender
{
	if (_markedToClipRunner)
		_markedToClipRunner();
}

// IDC_MARKLINE_CHECK (:2866) — persist + option, Mark tab only.
- (void)markLineToggled:(id)sender
{
	if (_currentStatus == MARK_DLG)
		NppParameters::getInstance().getFindHistory()._isBookmarkLine =
			_options._doMarkLine = (_chkMarkLine.state == NSControlStateValueOn);
}

// IDC_PURGE_CHECK (:2859) — persist + option, Mark tab only.
- (void)purgeToggled:(id)sender
{
	if (_currentStatus == MARK_DLG)
		NppParameters::getInstance().getFindHistory()._isPurge =
			_options._doPurge = (_chkPurge.state == NSControlStateValueOn);
}

// IDC_BACKWARDDIRECTION (:2854) — the direction option + persisted flag
// (the reference's handler is not tab-gated).
- (void)backwardToggled:(id)sender
{
	_options._whichDirection = (_chkBackward.state == NSControlStateValueOn) ? DIR_UP : DIR_DOWN;
	NppParameters::getInstance().getFindHistory()._isDirectionDown =
		_options._whichDirection == DIR_DOWN;
}

// IDC_IN_SELECTION_CHECK (:2873) — the option follows the box only while it
// is enabled (the reference's IsWindowEnabled guard), on Find/Replace/Mark.
- (void)inSelectionToggled:(id)sender
{
	if (_currentStatus == FIND_DLG || _currentStatus == REPLACE_DLG || _currentStatus == MARK_DLG) {
		_options._isInSelection = [_chkInSelection isEnabled] &&
		                          (_chkInSelection.state == NSControlStateValueOn);
	}
}

// WM_ACTIVATE WA_ACTIVE (:1869-1923) — enable the In-selection box per the
// selection (non-empty, single, non-rectangle) and auto-check it per the
// threshold. The PeekMessage queue-steal (:1909-1918) is a Win32 artifact
// (see the header).
- (void)updateInSelectionOnActivate
{
	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	const Sci_CharacterRangeFull cr = engine->getSelection();
	const intptr_t nbSelected = engine->execute(SCI_COUNTCHARACTERS, cr.cpMin, cr.cpMax);

	bool inSelEnabled = nbSelected != 0;
	// multi-selection or column (rectangle) selection disallow in-selection
	if (engine->execute(SCI_GETSELECTIONMODE) == SC_SEL_RECTANGLE ||
	    engine->execute(SCI_GETSELECTIONS) > 1)
		inSelEnabled = false;

	[_chkInSelection setEnabled:inSelEnabled];

	bool inSelChecked = (_chkInSelection.state == NSControlStateValueOn);
	const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
	if (nppGui._inSelectionAutocheckThreshold != 0) {
		inSelChecked = inSelEnabled && (nbSelected >= nppGui._inSelectionAutocheckThreshold);
		_chkInSelection.state = inSelChecked ? NSControlStateValueOn : NSControlStateValueOff;
	}
	_options._isInSelection = inSelEnabled && inSelChecked;
}

#pragma mark - swap button (IDD_FINDREPLACE_SWAP_BUTTON, :2228-2294)

- (void)swapClicked:(id)sender
{
	// the main click performs the current mode (:2264).
	[self doSwapOrCopy];
}

- (void)swapMenuSwap:(id)sender           { [self applySwapModeAtIndex:0]; }
- (void)swapMenuFindToReplace:(id)sender  { [self applySwapModeAtIndex:1]; }
- (void)swapMenuReplaceToFind:(id)sender  { [self applySwapModeAtIndex:2]; }

// IDC_SWAP_FIND_REPLACE / IDC_COPY_FIND2REPLACE / IDC_COPY_REPLACE2FIND
// (:2228-2262) — set the mode (and the button glyph) then run the action.
- (void)applySwapModeAtIndex:(NSInteger)mode
{
	switch (mode) {
		case 0: _swapButtonStatus = swap; [_btnSwap setTitle:@"\u21C5"]; break;  // ⇅
		case 1: _swapButtonStatus = down; [_btnSwap setTitle:@"\u2935"]; break;  // ⤵
		case 2: _swapButtonStatus = up;   [_btnSwap setTitle:@"\u2934"]; break;  // ⤴
	}
	[self doSwapOrCopy];
}

// IDD_FINDREPLACE_SWAP_BUTTON body (:2264-2294) — swap / copy find→replace /
// copy replace→find between the two fields (no-op when equal or source empty).
- (void)doSwapOrCopy
{
	std::wstring findWhatText = WFromNSString([_comboFind stringValue]);
	std::wstring replaceWithText = WFromNSString([_comboReplace stringValue]);

	if (_swapButtonStatus == swap) {
		if ((!findWhatText.empty() || !replaceWithText.empty()) && findWhatText != replaceWithText) {
			[self setSearchText:replaceWithText.c_str()];
			[self setReplaceText:findWhatText.c_str()];
		}
	} else if (_swapButtonStatus == down) {
		if (!findWhatText.empty() && findWhatText != replaceWithText)
			[self setReplaceText:findWhatText.c_str()];
	} else {  // up
		if (!replaceWithText.empty() && findWhatText != replaceWithText)
			[self setSearchText:replaceWithText.c_str()];
	}
}

#pragma mark - setStatusbarMessage (:4518)

// setStatusbarMessage's companion (Phase 74): the reference keeps the reason for a
// failed find in a tooltip AND paints the glyph that advertises it
// (_statusbarTooltipMsg + _statusbarTooltipIcon, FindReplaceDlg.cpp:4526 and
// :5764-5790). Setting the two together here is what keeps the glyph honest: it
// appears exactly when a reason exists and disappears when the strip is cleared.
- (void)setStatusStripReason:(const std::wstring &)reason
{
	[_statusStrip setToolTip:reason.empty() ? nil : StrFromW(reason)];
	[(NppFindStatusStripField *)_statusStrip setShowsTooltipGlyph:!reason.empty()];
}

- (void)setStatusbarMessage:(const std::wstring &)msg status:(FindStatus)status
{
	if (status == FSNotFound)
	{
		// MessageBeep + FlashWindowEx (:4528-4539) → NSBeep +
		// requestUserAttention (Tier-2: the flash is a no-op while active,
		// exactly when the host's flash is invisible too).
		NSBeep();
		[NSApp requestUserAttention:NSCriticalRequest];
	}
	else if (status == FSTopReached || status == FSEndReached)
	{
		if (!self.isVisible)                           // (:4543-4552)
			[NSApp requestUserAttention:NSCriticalRequest];
	}

	if (self.isVisible)
	{
		// The reference's leading-space glitch fix (:4558-4560) is an
		// owner-draw artifact; the Cocoa field needs no indent.
		[_statusStrip setStringValue:StrFromW(msg)];
		// Phase 38 — drawStatusBarItem (:5689-5715): the message colour comes
		// from the theme's "Find status: …" styles (black by default, index 0
		// Not found / 1 Message / 2 end-or-top reached / 3 warning). The
		// NppDarkMode::isEnabled() branch (:5716-5735) is the Tier-3 dark-mode
		// chapter.
		[_statusStrip setTextColor:[self statusMessageColorForStatus:status]];
	}
}

// The fgColor selection of drawStatusBarItem (FindReplaceDlg.cpp:5692-5715),
// COLORREF -> NSColor.
- (NSColor *)statusMessageColorForStatus:(FindStatus)status
{
	COLORREF fgColor = black;
	if (status == FSNotFound)
		fgColor = NppParameters::getInstance().getFindDlgStatusMsgColor(0);
	else if (status == FSMessage)
		fgColor = NppParameters::getInstance().getFindDlgStatusMsgColor(1);
	else if (status == FSTopReached || status == FSEndReached)
		fgColor = NppParameters::getInstance().getFindDlgStatusMsgColor(2);
	else if (status == FSWarning)
		fgColor = NppParameters::getInstance().getFindDlgStatusMsgColor(3);

	return [NSColor colorWithSRGBRed:(GetRValue(fgColor) / 255.0)
			       green:(GetGValue(fgColor) / 255.0)
				blue:(GetBValue(fgColor) / 255.0)
			       alpha:1.0];
}

// setStatusbarMessageWithRegExprErr (:4570) — "Find: Invalid Regular
// Expression" (FSNotFound) + the Boost error text as the strip tooltip (the
// SCI_GETBOOSTREGEXERRMSG payload, read via nppGetBoostRegexErrMsg).
- (void)setStatusbarMessageWithRegExprErr:(ScintillaEditView *)pEditView
{
	if (!pEditView)
		return;

	const std::string s = nppGetBoostRegexErrMsg();
	[self setStatusbarMessage:L"Find: Invalid Regular Expression" status:FSNotFound];
	[_statusStrip setToolTip:s.empty() ? nil
	                         : [NSString stringWithUTF8String:s.c_str()]];
}

// regexBackwardMsgBox (:4198) — the disabled backward-regex notice. OK opens
// the Find dialog centered with the regex radio focused (:4212-4220 — the
// host selects IDREGEXP via SetFocus, the field already holds the text).
- (NSInteger)regexBackwardMsgBox
{
	// The seam stands in for the modal only — the IDOK tail below is the
	// reference's own behaviour (:4212-4220), so it runs for a canned answer
	// too (that is what the suite observes).
	const NSInteger response = _regexBackwardAlertHandler ? _regexBackwardAlertHandler()
	                                                      : [self runRegexBackwardAlert];

	if (response == NSAlertFirstButtonReturn) {
		// doDialog(FIND_DLG) + goToCenter + SetFocus(IDREGEXP)
		[self doDialog:FIND_DLG toShow:YES];
		[_window center];
		[_window makeFirstResponder:_radRegex];
	}
	return response;
}

- (NSInteger)runRegexBackwardAlert
{
	NSAlert *alert = [[NSAlert alloc] init];
	alert.alertStyle = NSAlertStyleInformational;      // MB_ICONINFORMATION
	alert.messageText = @"Regex backward search disabled";
	[alert setInformativeText:
		@"By default, backward regex searching is disabled due to potentially unexpected results. "
		"To perform a backward search, open the Find dialog and select either normal or extended "
		@"search mode instead of regular expression.\n"
		@"Press the OK button to open the Find dialog or set focus on it.\n\n"
		@"If you require the backward regex searching feature, consult the user manual for "
		@"instructions on enabling it."];
	[alert addButtonWithTitle:@"OK"];                  // IDOK
	[alert addButtonWithTitle:@"Cancel"];              // IDCANCEL
	return [alert runModal];
}

#pragma mark - option persistence (the findHistory.* assignments at the
//            WM_COMMAND handlers, :2121-2146/:2836-2881)

- (void)wholeWordToggled:(id)sender
{
	NppParameters::getInstance().getFindHistory()._isMatchWord =
		(_chkWholeWord.state == NSControlStateValueOn);
	[self updateMatchHighlighting];
}

- (void)matchCaseToggled:(id)sender
{
	NppParameters::getInstance().getFindHistory()._isMatchCase =
		(_chkMatchCase.state == NSControlStateValueOn);
	[self updateMatchHighlighting];
}

- (void)wrapToggled:(id)sender
{
	NppParameters::getInstance().getFindHistory()._isWrap =
		(_chkWrap.state == NSControlStateValueOn);
}

- (void)dotNLToggled:(id)sender
{
	NppParameters::getInstance().getFindHistory()._dotMatchesNewline =
		(_chkDotNL.state == NSControlStateValueOn);
}

- (void)twoButtonsToggled:(id)sender
{
	// :2121-2130 — persist + swap the button pair.
	const bool is2ButtonsMode = (_chk2Buttons.state == NSControlStateValueOn);
	NppParameters::getInstance().getFindHistory()._isSearch2ButtonsMode = is2ButtonsMode;
	[self enableReplaceFunc:false];
}

- (void)highlightToggled:(id)sender
{
	// IDC_HIGHLIGHT_MODE (:2132-2137) — persist + NPPM_INTERNAL_FINDDLGHIGHLIGHT.
	NppParameters::getInstance().getFindHistory()._findDlgHighlightMatches =
		(_chkHighlight.state == NSControlStateValueOn);
	[self updateMatchHighlighting];
}

// PORT SEAM (Phase 25 QA hook) — see the header note.
- (void)setHighlightMatchesChecked:(BOOL)on
{
	_chkHighlight.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self highlightToggled:nil];
}

// PORT SEAM (Phase-26 suite): programmatic radio selection (see the header).
- (void)setSearchMode:(SearchType)mode
{
	_radNormal.state = (mode == FindNormal)   ? NSControlStateValueOn : NSControlStateValueOff;
	_radExtended.state = (mode == FindExtended) ? NSControlStateValueOn : NSControlStateValueOff;
	_radRegex.state = (mode == FindRegex)     ? NSControlStateValueOn : NSControlStateValueOff;
	[self searchModeChanged:nil];
}

// IDNORMAL/IDEXTENDED/IDREGEXP (:2797-2848).
- (void)searchModeChanged:(id)sender
{
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();

	if (_radRegex.state == NSControlStateValueOn) {
		_options._searchType = FindRegex;
		findHistory._searchMode = FindHistory::regExpr;
		[_chkDotNL setEnabled:YES];
	} else if (_radExtended.state == NSControlStateValueOn) {
		_options._searchType = FindExtended;
		findHistory._searchMode = FindHistory::extended;
		[_chkDotNL setEnabled:NO];
	} else {
		_options._searchType = FindNormal;
		findHistory._searchMode = FindHistory::normal;
		[_chkDotNL setEnabled:NO];
	}

	const bool isRegex = (_options._searchType == FindRegex);
	if (isRegex) {
		// regex doesn't allow whole word (:2822-2826)
		_options._isWholeWord = false;
		_chkWholeWord.state = NSControlStateValueOff;

		// regex upward search is disabled (:2827-2833) — the Backward-
		// direction checkbox unchecks (unless the power-user flag keeps the
		// feature on) and the option follows.
		if (!NppParameters::getInstance().regexBackward4PowerUser()) {
			_chkBackward.state = NSControlStateValueOff;
			_options._whichDirection = DIR_DOWN;
		}
	}

	// enableFindDlgItem(IDWHOLEWORD, !isRegex) + the backward/Find-Prev pair
	// on the same doEnable (:2836-2844).
	const bool doEnable = !(isRegex && !NppParameters::getInstance().regexBackward4PowerUser());
	[_chkWholeWord setEnabled:!isRegex];
	[_chkBackward setEnabled:doEnable];
	[_btnFindPrev setEnabled:doEnable];

	[self updateMatchHighlighting];                    // :2847
}

#pragma mark - transparency (:2883-2925 + fillFindHistory)

- (void)transparencyToggled:(id)sender
{
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	const bool isChecked = (_chkTransparent.state == NSControlStateValueOn);

	[_radTransLoss setEnabled:isChecked];
	[_radTransAlways setEnabled:isChecked];
	[_sliderTrans setEnabled:isChecked];

	if (isChecked) {
		// :2892-2895 — the losing-focus radio is pre-selected on enable.
		_radTransLoss.state = NSControlStateValueOn;
		_radTransAlways.state = NSControlStateValueOff;
		findHistory._transparencyMode = FindHistory::onLosingFocus;
	} else {
		_radTransLoss.state = NSControlStateValueOff;
		_radTransAlways.state = NSControlStateValueOff;
		findHistory._transparencyMode = FindHistory::none;
	}
	[self applyTransparencyMode];
}

- (void)transparencyModeChanged:(id)sender
{
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	if (_radTransAlways.state == NSControlStateValueOn) {
		findHistory._transparencyMode = FindHistory::persistent;
		findHistory._transparency = (int)_sliderTrans.doubleValue;
	} else {
		findHistory._transparencyMode = FindHistory::onLosingFocus;
	}
	[self applyTransparencyMode];
}

- (void)transparencySliderChanged:(id)sender
{
	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	findHistory._transparency = (int)_sliderTrans.doubleValue;
	if (findHistory._transparencyMode == FindHistory::persistent)
		[self applyTransparencyMode];
}

// setTransparent/removeTransparent (NppParameters.cpp:4035-4046) →
// NSWindow.alphaValue. The slider value is the 0-255 alpha (the reference
// passes it straight to SetLayeredWindowAttributes), Tier-2 /255.
- (void)applyTransparencyMode
{
	if (!_window)
		return;

	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	const bool persistent = (findHistory._transparencyMode == FindHistory::persistent);
	const CGFloat alpha = (CGFloat)std::min(255, std::max(0, findHistory._transparency)) / 255.0;

	_transparencyActive = persistent;
	[_window setAlphaValue:(persistent ? alpha : 1.0)];
}

- (void)windowDidResignKey:(NSNotification *)notification
{
	// WM_ACTIVATE deactivate (the reference applies the layered alpha on
	// losing focus for the onLosingFocus mode).
	if (NppParameters::getInstance().getFindHistory()._transparencyMode == FindHistory::onLosingFocus) {
		const int percent = NppParameters::getInstance().getFindHistory()._transparency;
		[_window setAlphaValue:(CGFloat)percent / 255.0];
		_transparencyActive = YES;
	}
}

- (void)windowDidBecomeKey:(NSNotification *)notification
{
	// removeTransparent on activation.
	if (_transparencyActive &&
	    NppParameters::getInstance().getFindHistory()._transparencyMode != FindHistory::persistent) {
		[_window setAlphaValue:1.0];
		_transparencyActive = NO;
	}

	// WM_ACTIVATE WA_ACTIVE (:1869) — the In-selection enable + threshold
	// auto-check run on every activation of the dialog.
	[self updateInSelectionOnActivate];

	// :1950 — the same activation hop re-reads the View menu's three project
	// checks (a panel opened or closed since the last activation moves the
	// boxes and the two right-column buttons).
	[self enableProjectCheckmarks];
}

#pragma mark - less mode (IDD_RESIZE_TOGGLE_BUTTON, :2993-3011)

- (void)resizeToggleClicked:(id)sender
{
	NppGUI& nppGUI = NppParameters::getInstance().getNppGUI();
	const bool isLessModeOn = !nppGUI._findWindowLessMode;
	nppGUI._findWindowLessMode = isLessModeOn;

	// hideOrShowCtrl4reduceOrNormalMode (:3004 → :4432) — the full per-tab
	// lists (match/mode/transparency + find/findReplace/mark tab sets).
	[self hideOrShowCtrl4reduceOrNormalMode];

	// IDD_RESIZE_TOGGLE_BUTTON text (:3005) + calcAndSetCtrlsPos(fromColBtn=
	// true) (:5514+5602-5617): the per-tab anchors (less mode restores the rc
	// base rects) + the toggle button following the IDC_2_BUTTONS_MODE column.
	[_btnResize setTitle:(isLessModeOn ? @"\u02C5" : @"\u02C4")];
	[self calcAndSetCtrlsPosFromColBtn:YES];

	// window height (:3008): dlgH = height + border; the Cocoa content height
	// is the client area (less: 56 DLU + status strip).
	NSRect frame = [_window frame];
	const CGFloat newContentH = isLessModeOn ? kLessModeH : kDlgH;
	const CGFloat titleH = frame.size.height - [_window contentRectForFrameRect:frame].size.height;
	frame.origin.y -= (newContentH - (frame.size.height - titleH));
	frame.size.height = newContentH + titleH;
	[_window setFrame:frame display:YES animate:NO];

	[self capturePosition];
}

- (void)windowDidMove:(NSNotification *)notification { [self capturePosition]; }
- (void)windowDidResize:(NSNotification *)notification { [self capturePosition]; }

// NppGUI._findWindowPos — Win32 RECT (top-left origin, y-down) from the
// Cocoa frame (Tier-2 conversion, see header).
- (void)capturePosition
{
	if (!_window)
		return;

	NSScreen *mainScreen = NSScreen.screens.firstObject;
	const CGFloat primaryH = mainScreen ? mainScreen.frame.size.height : 0;
	const NSRect f = [_window frame];
	const NSRect content = [_window contentRectForFrameRect:f];

	NppDockRect& pos = NppParameters::getInstance().getNppGUI()._findWindowPos;
	pos.left   = (long)content.origin.x;
	pos.top    = (long)(primaryH - (content.origin.y + content.size.height));
	pos.right  = (long)(content.origin.x + content.size.width);
	pos.bottom = (long)(primaryH - content.origin.y);
}

- (NppDockRect)win32PositionRect
{
	[self capturePosition];
	return NppParameters::getInstance().getNppGUI()._findWindowPos;
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self dismiss];
	return NO;                                   // dismiss already ordered out
}

#pragma mark - combo text editing (:2017-2040 + updateCombo)

- (void)controlTextDidChange:(NSNotification *)notification
{
	// CBN_EDITUPDATE (:2020) — debounced highlight refresh (250 ms,
	// updateMatchHighlightingLater :5151).
	[self updateMatchHighlightingLater];
}

- (void)comboBoxSelectionDidChange:(NSNotification *)notification
{
	// CBN_SELCHANGE (:2020) — same debounce path.
	[self updateMatchHighlightingLater];
}

#pragma mark - match highlighting (:5106-5170)

- (void)updateMatchHighlightingLater
{
	if (_highlightBlock)
		dispatch_block_cancel(_highlightBlock);

	__weak NppFindDialog *weakSelf = self;
	_highlightBlock = dispatch_block_create((dispatch_block_flags_t)0, ^{
		dispatch_async(dispatch_get_main_queue(), ^{
			[weakSelf updateMatchHighlighting];
		});
	});
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(250 * NSEC_PER_MSEC)),
	               dispatch_get_main_queue(), _highlightBlock);
}

- (void)updateMatchHighlighting
{
	[self clearMatchHighlighting];

	const FindHistory& findHistory = NppParameters::getInstance().getFindHistory();
	if (!findHistory._findDlgHighlightMatches || !self.isVisible)
		return;

	NppEditorView *ev = [self _currentEditorView];
	Buffer *buf = [ev getCurrentBuffer];
	if (!buf || !buf->allowSmartHilite())              // large-file restriction (:5121)
		return;

	const std::wstring str2Search = WFromNSString([_comboFind stringValue]);
	if (str2Search.empty())
		return;

	ScintillaEditView *engine = [self engine];
	if (!engine)
		return;

	FindOption options = _options;
	options._str2Search = str2Search;
	options._isInSelection = false;
	options._incrementalType = NotIncremental;

	// Visible-lines window (the reference searches the visible lines + one
	// screen below, :5132-5138 — the highlight follows scrolling).
	const intptr_t firstVisibleLine = engine->execute(SCI_GETFIRSTVISIBLELINE);
	const intptr_t nbLinesOnScreen = engine->execute(SCI_LINESONSCREEN);
	const intptr_t firstLine = engine->execute(SCI_DOCLINEFROMVISIBLE, firstVisibleLine);
	const intptr_t lastLine = engine->execute(SCI_DOCLINEFROMVISIBLE, firstVisibleLine + 2 * nbLinesOnScreen + 1);
	intptr_t endPos = engine->execute(SCI_POSITIONFROMLINE, lastLine + 1);
	const intptr_t startPos = engine->execute(SCI_POSITIONFROMLINE, firstLine);
	if (endPos < 0)
		endPos = (intptr_t)engine->getCurrentDocLen();

	// keep the target of the other search functions (:5147-5148 + :5154)
	const auto originalStartPos = engine->execute(SCI_GETTARGETSTART);
	const auto originalEndPos = engine->execute(SCI_GETTARGETEND);

	const int flags = Searching::buildSearchFlags(&options);
	engine->execute(SCI_SETSEARCHFLAGS, flags);
	engine->execute(SCI_SETINDICATORCURRENT, FINDDLG_HIGHLIGHT_INDIC);

	const std::string text = wstring2string(str2Search);
	intptr_t pos = startPos;
	int guard = 0;
	while (pos >= startPos && pos <= endPos && ++guard < 100000) {
		const intptr_t found = engine->searchInTarget(str2Search.c_str(), str2Search.size(), pos, endPos);
		if (found < 0)
			break;
		const intptr_t foundEnd = engine->execute(SCI_GETTARGETEND);
		// zero-length matches would spin — advance by one byte (the
		// reference's ProcessMarkAllExt collects ranges instead).
		engine->execute(SCI_INDICATORFILLRANGE, (uptr_t)found, (sptr_t)std::max<intptr_t>(1, foundEnd - found));
		if (foundEnd <= pos)
			pos = found + 1;
		else
			pos = foundEnd;
	}

	engine->execute(SCI_SETTARGETRANGE, originalStartPos, originalEndPos);
	_matchHighlightView = ev;                          // _pMatchHighlightView (:5156)
}

- (void)clearMatchHighlighting
{
	if (_highlightBlock) {
		dispatch_block_cancel(_highlightBlock);
		_highlightBlock = nil;
	}

	// The current view + the view highlighted last time (:5161-5166).
	NppEditorView *views[] = { [self _currentEditorView], _matchHighlightView };
	for (NppEditorView *v : views) {
		ScintillaEditView *e = v ? [v nppEngine] : nullptr;
		if (!e)
			continue;
		e->execute(SCI_SETINDICATORCURRENT, FINDDLG_HIGHLIGHT_INDIC);
		e->execute(SCI_INDICATORCLEARRANGE, 0, e->getCurrentDocLen());
	}
	_matchHighlightView = nil;
}

- (NppEditorView *)_currentEditorView
{
	return [_viewManager editView];
}

#pragma mark - Phase 28: Find in Files tab + the Search Result panel

// enableFindInFilesControls (:4382) — the shared Find-in-Files / Find-in-
// Projects visibility matrix, both parameters verbatim: isEnable is the "a
// files/projects tab is up" state, projectPanels swaps the Directory column for
// the Project Panel trio and Replace in Files for Replace in Projects. The two
// callers are enableFindInFilesFunc (:5621, true/false) and
// enableFindInProjectsFunc (:5636, true/true); enableReplaceFunc and
// enableMarkFunc keep their own flattened isEnable=false halves.
- (void)enableFindInFilesControls:(BOOL)isEnable projectPanels:(BOOL)projectPanels
{
	const bool isLessModeOff = !NppParameters::getInstance().getNppGUI()._findWindowLessMode;
	const bool show = isEnable ? false : isLessModeOff;   // !isEnable && isLessModeOff

	// Hide items (:4386-4391).
	[_chkBackward setHidden:!show];
	[_chkWrap setHidden:!show];
	[_chkHighlight setHidden:isEnable];
	[_btnCount setHidden:isEnable];
	[_btnFindAllOpened setHidden:!show];
	[_btnFindAllCurrent setHidden:!show];

	// The two-button find pair (:4393-4404) — the single Find Next button is
	// IDOK, the pair is IDC_FINDPREV + IDC_FINDNEXT.
	if (isEnable)
	{
		[_chk2Buttons setHidden:YES];
		[_btnFindNext setHidden:YES];
		[_btnFindPrev setHidden:YES];
		[_btnFindNext2 setHidden:YES];
	}
	else
	{
		const bool is2ButtonMode = (_chk2Buttons.state == NSControlStateValueOn);
		[_chk2Buttons setHidden:NO];
		[_btnFindNext setHidden:is2ButtonMode];
		[_btnFindPrev setHidden:!is2ButtonMode];
		[_btnFindNext2 setHidden:!is2ButtonMode];
	}

	// The Mark set + the in-selection checkbox (:4413-4417) and the Replace
	// column (:4419-4424) — all "!isEnable", the less-mode ones gated.
	[_chkMarkLine setHidden:!show];
	[_chkPurge setHidden:!show];
	[_chkInSelection setHidden:!show];
	[_btnClearAll setHidden:isEnable];
	[_btnMarkAll setHidden:isEnable];
	[_btnCopyMarked setHidden:!show];

	[_btnReplace setHidden:isEnable];
	[_chkReplaceAndStop setHidden:!show];
	[_grpInSelection setHidden:!show];            // IDC_REPLACEINSELECTION group
	[_btnReplaceAll setHidden:!show];
	[_btnReplaceAllOpened setHidden:!show];
	[_chkConfirmOpenDocs setHidden:!show];

	// Show Items (:4427-4430) — the Replace-with trio comes up with a files
	// tab; the isEnable=false half leaves it alone (its own tab functions own
	// that decision, exactly like the reference's bare if block).
	if (isEnable)
	{
		[_lblReplaceWith setHidden:NO];
		[_comboReplace setHidden:NO];
		[_btnSwap setHidden:NO];
	}

	// The files/projects column (:4431-4445) — the two Replace buttons share
	// the rect, the two option-check pairs share theirs, and Filters/Filters
	// tip/Find All are on both tabs.
	[_btnReplaceInFiles setHidden:!(isEnable && !projectPanels)];
	[_btnReplaceInProjects setHidden:!(isEnable && projectPanels)];
	[_lblFilters setHidden:!(isEnable && isLessModeOff)];
	[_comboFilters setHidden:!(isEnable && isLessModeOff)];
	[_lblFilterTip setHidden:!(isEnable && isLessModeOff)];
	[_lblDir setHidden:!(isEnable && !projectPanels && isLessModeOff)];
	[_comboDir setHidden:!(isEnable && !projectPanels && isLessModeOff)];
	[_btnBrowse setHidden:!(isEnable && !projectPanels && isLessModeOff)];
	[_btnFindAll setHidden:!isEnable];
	[_chkRecursive setHidden:!(isEnable && !projectPanels && isLessModeOff)];
	[_chkHidden setHidden:!(isEnable && !projectPanels && isLessModeOff)];
	[_chkProject1 setHidden:!(isEnable && projectPanels && isLessModeOff)];
	[_chkProject2 setHidden:!(isEnable && projectPanels && isLessModeOff)];
	[_chkProject3 setHidden:!(isEnable && projectPanels && isLessModeOff)];
	[_btnDirFromDoc setHidden:!(isEnable && !projectPanels && isLessModeOff)];
}

// enableFindInFilesFunc (:5621) — the FiF tab: the matrix above with
// projectPanels = false, then the tab bookkeeping (:5623-5633).
- (void)enableFindInFilesFunc
{
	[self enableFindInFilesControls:YES projectPanels:NO];

	_currentStatus = FINDINFILES_DLG;                            // :5623
	[self layoutFindWhatAndHighlight];                           // :5624
	[_tabStrip setSelectedSegment:FINDINFILES_DLG];              // gotoCorrectTab :5625
	[self calcAndSetCtrlsPos];                                   // :5626
	[_window setTitle:[self titleForStatus:FINDINFILES_DLG]];    // :5627-5629

	// setDefaultButton(IDD_FINDINFILES_FIND_BUTTON) (:5630) — Enter runs
	// Find All on this tab — + enableFindDlgItem(FIND_BUTTON, true) (:5631).
	[_btnFindNext setKeyEquivalent:@""];
	[_btnMarkAll setKeyEquivalent:@""];
	[_btnFindAll setKeyEquivalent:@"\r"];
	[_btnFindAll setEnabled:YES];

	[self hideOrShowCtrl4reduceOrNormalMode];                    // :5633
}

// enableFindInProjectsFunc (:5636) — the Find-in-Projects tab (Phase 48). The
// same matrix with projectPanels = true; the difference is the tail — both
// right-column buttons follow "at least one Project Panel is checked"
// (:5647-5649) instead of Find All being forced on.
- (void)enableFindInProjectsFunc
{
	[self enableFindInFilesControls:YES projectPanels:YES];

	_currentStatus = FINDINPROJECTS_DLG;                          // :5639
	[self layoutFindWhatAndHighlight];                            // :5640
	[_tabStrip setSelectedSegment:FINDINPROJECTS_DLG];            // gotoCorrectTab :5641
	[self calcAndSetCtrlsPos];                                    // :5642
	[_window setTitle:[self titleForStatus:FINDINPROJECTS_DLG]];  // :5643-5645

	// setDefaultButton(IDD_FINDINFILES_FIND_BUTTON) (:5646) + the two enable
	// calls (:5647-5649).
	const bool enable = _options._isProjectPanel_1 || _options._isProjectPanel_2 ||
	                    _options._isProjectPanel_3;
	[_btnFindNext setKeyEquivalent:@""];
	[_btnMarkAll setKeyEquivalent:@""];
	[_btnFindAll setKeyEquivalent:@"\r"];
	[_btnFindAll setEnabled:enable ? YES : NO];
	[_btnReplaceInProjects setEnabled:enable ? YES : NO];

	[self hideOrShowCtrl4reduceOrNormalMode];                     // :5650
}

// enableProjectCheckmarks (:4981) — the dialog reads the View menu's three
// IDM_VIEW_PROJECT_PANEL_N checks: a panel that is not open cannot be searched,
// so its box is unchecked, cleared in both option sets and disabled; the
// enabled ones then decide the two right-column buttons (:5013-5014). PORT
// SEAM: projectPanelCheckedHandler answers GetMenuState(hMenu, id, MF_BYCOMMAND)
// from the dispatcher's checkMenuItem/_toolBar.setCheck store; nil = every
// panel reads "not checked", like a menu without the items (the reference's
// hMenu == NULL path leaves the boxes alone, so nil skips the loop entirely).
- (void)enableProjectCheckmarks
{
	if (self.projectPanelCheckedHandler == nil)
		return;                       // hMenu == NULL (:4986's gate)

	FindHistory &findHistory = NppParameters::getInstance().getFindHistory();

	const NSInteger cmds[3] = { IDM_VIEW_PROJECT_PANEL_1, IDM_VIEW_PROJECT_PANEL_2,
	                            IDM_VIEW_PROJECT_PANEL_3 };
	NSButton *boxes[3] = { _chkProject1, _chkProject2, _chkProject3 };
	bool *opt[3] = { &_options._isProjectPanel_1, &_options._isProjectPanel_2,
	                 &_options._isProjectPanel_3 };
	bool *hst[3] = { &findHistory._isFifProjectPanel_1, &findHistory._isFifProjectPanel_2,
	                 &findHistory._isFifProjectPanel_3 };

	bool enable = false;
	for (int i = 0; i < 3; i++)
	{
		// GetMenuState(hMenu, id, MF_BYCOMMAND) != (UINT)-1 — the port's View
		// menu always carries the three items, so the state is always readable.
		if (self.projectPanelCheckedHandler(cmds[i]))
		{
			[boxes[i] setEnabled:YES];
			if (boxes[i].state == NSControlStateValueOn)
				enable = true;
		}
		else
		{
			*opt[i] = false;
			*hst[i] = false;
			boxes[i].state = NSControlStateValueOff;
			[boxes[i] setEnabled:NO];
		}
	}

	// :5013-5014 — Find All stays enabled off the FIP tab (its own tab function
	// re-enables it there).
	[_btnFindAll setEnabled:(enable || _currentStatus != FINDINPROJECTS_DLG) ? YES : NO];
	[_btnReplaceInProjects setEnabled:enable ? YES : NO];
}

// setProjectCheckmarks (:5018) — the NPPM_INTERNAL_FINDINPROJECTS hop: the
// bitmask (bit N = Project Panel N + 1) drives both option sets, the boxes and
// — on the FIP tab only — the two right-column buttons (:5041-5045).
- (void)setProjectCheckmarks:(nullable FindHistory *)fh mask:(NSInteger)msk
{
	FindHistory *target = fh != nil ? fh : &NppParameters::getInstance().getFindHistory();

	_options._isProjectPanel_1 = (msk & 1) != 0;
	_options._isProjectPanel_2 = (msk & 2) != 0;
	_options._isProjectPanel_3 = (msk & 4) != 0;

	target->_isFifProjectPanel_1 = _options._isProjectPanel_1;
	target->_isFifProjectPanel_2 = _options._isProjectPanel_2;
	target->_isFifProjectPanel_3 = _options._isProjectPanel_3;

	_chkProject1.state = _options._isProjectPanel_1 ? NSControlStateValueOn : NSControlStateValueOff;
	_chkProject2.state = _options._isProjectPanel_2 ? NSControlStateValueOn : NSControlStateValueOff;
	_chkProject3.state = _options._isProjectPanel_3 ? NSControlStateValueOn : NSControlStateValueOff;

	if (_currentStatus == FINDINPROJECTS_DLG)
	{
		[_btnFindAll setEnabled:(msk != 0) ? YES : NO];
		[_btnReplaceInProjects setEnabled:(msk != 0) ? YES : NO];
	}
}

// ---------------------------------------------------------------------------
// The dispatcher-facing wrappers (FindReplaceDlg.h:326-368)
// ---------------------------------------------------------------------------

- (void)putFindResult:(int)result { _findAllResult = result; }   // :326

- (std::wstring)dir2Search { return _options._directory; }      // :329
- (std::wstring)filters { return _options._filters; }           // :344
- (BOOL)isRecursive { return _options._isRecursive; }           // :345
- (BOOL)isInHiddenDir { return _options._isInHiddenDir; }       // :346
// The project-panel trio (:347-349, Phase 48) — the _env read, so a recorded
// Find/Replace step's panel selection is what createFilelistForProjects sees.
- (BOOL)isProjectPanel_1 { return _env->_isProjectPanel_1; }    // :347
- (BOOL)isProjectPanel_2 { return _env->_isProjectPanel_2; }    // :348
- (BOOL)isProjectPanel_3 { return _env->_isProjectPanel_3; }    // :349

// getPatterns (:4448) — cutString over the filter field.
- (void)getPatterns:(std::vector<std::wstring> &)patternVect
{
	cutString(_options._filters.c_str(), patternVect);
}

// getAndValidatePatterns (:4454) — empty field → "*.*" (written back into
// the field), all-exclusion list → prepend "*.*".
- (void)getAndValidatePatterns:(std::vector<std::wstring> &)patternVect
{
	[self getPatterns:patternVect];
	if (patternVect.size() == 0)
	{
		[self setFindInFilesDirFilter:NULL filters:L"*.*"];
		[self getPatterns:patternVect];
	}
	else if (allPatternsAreExclusion(patternVect))
	{
		patternVect.insert(patternVect.begin(), L"*.*");
	}
}

// setFindInFilesDirFilter (:4966) — NULL parameters keep their field.
- (void)setFindInFilesDirFilter:(const wchar_t *)dir filters:(const wchar_t *)filters
{
	if (dir)
	{
		_options._directory = dir;
		[_comboDir setStringValue:StrFromW(_options._directory)];
	}
	if (filters)
	{
		_options._filters = filters;
		[_comboFilters setStringValue:StrFromW(_options._filters)];
	}
}

// beginNewFilesSearch (FindReplaceDlg.h:362) — the panel's buffer swap +
// the "Search \"...\"" header (the panel folds the reference's two calls).
// The walker flows run it before the first hit; no panel (no search has run
// through findAllIn) = no-op — the reference's flows always follow one.
- (void)beginNewFilesSearch
{
	if (_finderPanel)
		[_finderPanel beginNewFilesSearchWithSearchName:_options._str2Search.c_str()];
}

// finishFilesSearch (FindReplaceDlg.h:367).
- (void)finishFilesSearch:(int)count countSearched:(int)searchedCount
 searchedEntireNotSelection:(bool)searchedEntireNotSelection
{
	if (_finderPanel)
	{
		[_finderPanel finishFilesSearch:count
		                  countSearched:searchedCount
		     searchedEntireNotSelection:searchedEntireNotSelection
		                    findOptions:&_options];
	}
}

// focusOnFinder (FindReplaceDlg.h:371).
- (void)focusOnFinder
{
	if (_finderPanel)
		[_finderPanel focusOn];
}

// gotoNextFoundResult (:322) — F4; the reference's _pFinder guard.
- (void)gotoNextFoundResult:(int)direction
{
	if (_finderPanel)
		[_finderPanel gotoNextFoundResult:direction];
}

// Finder::createFinder (FindReplaceDlg.cpp:4065-4160, Phase 29) — the
// volatile "Search results" panel for the Find-in-Finder flow. The
// reference's panel view configuration is the findAllIn :3976-4001 block
// the shared NppSearchResultWindow already runs; the wrap inheritance
// (:4125-4128) comes free (the panel ctor reads the same FinderConfig).
- (NppSearchResultWindow *)createVolatileFinder
{
	NppSearchResultWindow *panel = nil;
	if (_volatileFinderCreator)
		panel = _volatileFinderCreator();
	else if (_finderCreator)
	{
		panel = _finderCreator();   // standalone host
		panel.canBeVolatiled = YES;
	}
	if (panel)
	{
		// createFinder's tail (:4159-4160): pFinder->display() +
		// pFinder->_scintView.grabFocus() — the volatile tab shows up the
		// moment WM_FINDALL_INCURRENTFINDER creates it.
		[panel showPanel];
		[panel focusOn];
	}
	return panel;
}

// FindReplaceDlg::updateFinderScintillaForNpc (FindReplaceDlg.h:412-424) —
// verbatim, including that the volatile finders ignore onlyColor.
- (void)updateFinderScintillaForNpc:(BOOL)onlyColor
{
	// the _pFinder && _pFinder->isCreated() guard: the port's panel object
	// is only handed out once created, so non-nil is the reference's true.
	if (!_finderPanel)
		return;

	[_finderPanel setFinderStyleForNpc:onlyColor];

	// the !_findersOfFinder.empty() loop, verbatim: setFinderStyleForNpc()
	// with the default onlyColor = false.
	NSArray<NppSearchResultWindow *> *finders =
		_volatileFindersProvider ? _volatileFindersProvider() : nil;
	if (finders.count > 0)
	{
		for (NppSearchResultWindow *finder in finders)
			[finder setFinderStyleForNpc:NO];
	}
}

// FindReplaceDlg::findAllIn (:3909) — lazy Finder creation, purge, the
// @MarkingsStruct install, the WM_FIND* hop, the hits/focus result half.
// Tier notes: the NPPM_MODELESSDIALOG-remove (:3929) and the WM_SIZE/RTL
// block (:4024-4031) have no Cocoa counterpart (the docking manager owns
// the panel's geometry; text direction follows the app-wide setting).
- (void)findAllIn:(InWhat)op
{
	BOOL justCreated = NO;
	if (!_finderPanel)
	{
		if (!_finderCreator)
			return;                       // no docking host (window-less host)
		_finderPanel = _finderCreator();
		if (!_finderPanel)
			return;
		justCreated = YES;
	}

	if (_finderPanel.purgeBeforeEverySearch)
		[_finderPanel removeAll];

	if (justCreated)
	{
		// Send the address of _markingsStruct to the lexer (:4013-4016).
		[_finderPanel installMarkingsProperty];

		// Enable "Search Results Window" + Next/Previous under the Search
		// menu (:4018-4021) — the port's menu items are always enabled; the
		// dispatcher handlers guard on the panel (documented).
	}

	BOOL ok = NO;
	if (_findAllInRunner)
		ok = _findAllInRunner(op, op == CURR_DOC_SELECTION ? YES : NO) ? YES : NO;

	if (ok)
	{
		// data.pszAddInfo = _findAllResultStr (:3936) — the dock-tab caption
		// "(N hits)" + the focus branch (:4044-4056).
		[_finderPanel setAddInfoHits:_findAllResult];

		if (_findAllResult)
		{
			[self focusOnFinder];
		}
		else
		{
			// Show finder + keep the focus on the dialog (no hits) — the
			// reference's _pFinder->display() + grabFocus().
			[_finderPanel showPanel];
			[_window makeFirstResponder:_comboFind];
		}
	}
	else // error - search folder doesn't exist (:4061) — refocus the field
		[_window makeFirstResponder:_comboDir];
}

// ---------------------------------------------------------------------------
// FiF button handlers (WM_COMMAND)
// ---------------------------------------------------------------------------

// IDC_FINDALL_OPENEDFILES (:2401).
- (void)findAllInOpenedDocsClicked:(id)sender
{
	if (_currentStatus != FIND_DLG)
		return;

	[self setStatusbarMessage:std::wstring() status:FSNoMessage];
	_options._str2Search = WFromNSString([_comboFind stringValue]);   // getTextFromCombo
	nppUpdateComboHistory(_findWhatItems, _options._str2Search);      // updateCombo
	[self reloadComboItems];

	// :2417-2418 — the recorded step.
	if ([self _isMacroRecording])
		[self saveInMacro:IDC_FINDALL_OPENEDFILES cmdType:FR_OP_FIND + FR_OP_GLOBAL];

	[self findAllIn:ALL_OPEN_DOCS];
}

// IDC_FINDALL_CURRENTFILE (:2418) — the In-selection checkbox narrows the
// scope (CURR_DOC_SELECTION).
- (void)findAllInCurrentDocClicked:(id)sender
{
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];
	_options._str2Search = WFromNSString([_comboFind stringValue]);
	nppUpdateComboHistory(_findWhatItems, _options._str2Search);
	[self reloadComboItems];

	// :2432-2433 — the recorded step (the verb carries the In-selection decision
	// only as the flag; playback re-reads it from the recorded options).
	if ([self _isMacroRecording])
		[self saveInMacro:IDC_FINDALL_CURRENTFILE cmdType:FR_OP_FIND + FR_OP_GLOBAL];

	[self findAllIn:_options._isInSelection ? CURR_DOC_SELECTION : CURRENT_DOC];
}

// IDD_FINDINFILES_FIND_BUTTON (:2441).
- (void)findInFilesClicked:(id)sender
{
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];

	const std::wstring filters = WFromNSString([_comboFilters stringValue]);
	nppUpdateComboHistory(_filterItems, filters);                     // addText2Combo
	[self reloadFilterItems];
	_options._filters = filters;

	_options._str2Search = WFromNSString([_comboFind stringValue]);
	nppUpdateComboHistory(_findWhatItems, _options._str2Search);
	[self reloadComboItems];

	if (_currentStatus == FINDINFILES_DLG)
	{
		_options._directory = WFromNSString([_comboDir stringValue]);
		trim(_options._directory);
		if (!_options._directory.empty())
		{
			nppUpdateComboHistory(_dirItems, _options._directory);
			[self reloadDirItems];
			// :2461-2464 — the trailing separator; Tier-3: '/' is the POSIX
			// counterpart of the reference's '\\' (the walker's contract,
			// NppFinder.h:323).
			if (_options._directory.back() != L'/')
				_options._directory += L'/';

			// :2466-2467 — the recorded step (the verb is the clicked
			// IDD_FINDINFILES_FIND_BUTTON, the FIF flag says which part of the
			// dialog state the step carries).
			if ([self _isMacroRecording])
				[self saveInMacro:IDD_FINDINFILES_FIND_BUTTON cmdType:FR_OP_FIND + FR_OP_FIF];

			[self findAllIn:FILES_IN_DIR];
		}
		else
		{
			// move input focus to "Directory:" edit control (:2472)
			[_window makeFirstResponder:_comboDir];
		}
	}
	else if (_currentStatus == FINDINPROJECTS_DLG)
	{
		// :2475-2483 — the FIP tab's Find All. The button is disabled when no
		// panel is checked (enableFindInProjectsFunc :5648), so the guard is
		// the reference's own belt; the recorded verb is the synthetic
		// IDD_FINDINFILES_FINDINPROJECTS id, not the button's.
		if (_options._isProjectPanel_1 || _options._isProjectPanel_2 || _options._isProjectPanel_3)
		{
			if ([self _isMacroRecording])
				[self saveInMacro:IDD_FINDINFILES_FINDINPROJECTS cmdType:FR_OP_FIND + FR_OP_FIP];

			[self findAllIn:FILES_IN_PROJECTS];
		}
	}
}

// IDD_FINDINFILES_REPLACEINPROJECTS (:2535) — the FIP tab's Replace. No
// directory is involved (the panel's own file list is the scope), so the step
// is filters → the "Are you sure?" gate → the two combos → WM_REPLACEINPROJECTS.
- (void)replaceInProjectsClicked:(id)sender
{
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];

	const std::wstring filters = WFromNSString([_comboFilters stringValue]);
	nppUpdateComboHistory(_filterItems, filters);                     // addText2Combo
	[self reloadFilterItems];
	_options._filters = filters;

	if ([self replaceInProjectsConfirmCheck])
	{
		_options._str2Search = WFromNSString([_comboFind stringValue]);
		_options._str4Replace = WFromNSString([_comboReplace stringValue]);
		nppUpdateComboHistory(_findWhatItems, _options._str2Search);
		nppUpdateComboHistory(_replaceItems, _options._str4Replace);
		[self reloadComboItems];
		[self reloadReplaceItems];

		// :2553-2555 — the recorded step (WM_REPLACEINPROJECTS is the runner).
		if ([self _isMacroRecording])
			[self saveInMacro:IDD_FINDINFILES_REPLACEINPROJECTS cmdType:FR_OP_REPLACE + FR_OP_FIP];

		if (_replaceInProjectsRunner)
			_replaceInProjectsRunner();              // WM_REPLACEINPROJECTS
	}
}

// PORT SEAM (Phase 48 suite): the trio's accessors (index 0..2 = the rc's
// IDD_FINDINFILES_PROJECT1..3_CHECK order).
- (nullable NSButton *)projectCheckAt:(NSInteger)index
{
	switch (index)
	{
		case 0:  return _chkProject1;
		case 1:  return _chkProject2;
		case 2:  return _chkProject3;
		default: return nil;
	}
}

- (BOOL)findAllEnabled { return _btnFindAll.isEnabled ? YES : NO; }
- (BOOL)replaceInProjectsEnabled { return _btnReplaceInProjects.isEnabled ? YES : NO; }

// IDD_FINDINFILES_PROJECT1/2/3_CHECK (:2940-2962) — the box the user clicked
// is stored in both option sets (the FIP tab only), then both right-column
// buttons follow "at least one panel is checked".
- (void)projectCheckToggled:(id)sender
{
	if (_currentStatus != FINDINPROJECTS_DLG)
		return;

	FindHistory &findHistory = NppParameters::getInstance().getFindHistory();
	if (sender == _chkProject1)
		findHistory._isFifProjectPanel_1 = _options._isProjectPanel_1 =
			(_chkProject1.state == NSControlStateValueOn);
	else if (sender == _chkProject2)
		findHistory._isFifProjectPanel_2 = _options._isProjectPanel_2 =
			(_chkProject2.state == NSControlStateValueOn);
	else if (sender == _chkProject3)
		findHistory._isFifProjectPanel_3 = _options._isProjectPanel_3 =
			(_chkProject3.state == NSControlStateValueOn);

	const bool enable = _options._isProjectPanel_1 || _options._isProjectPanel_2 ||
	                    _options._isProjectPanel_3;
	[_btnFindAll setEnabled:enable ? YES : NO];
	[_btnReplaceInProjects setEnabled:enable ? YES : NO];
}

// IDD_FINDINFILES_REPLACEINFILES (:2487).
- (void)replaceInFilesClicked:(id)sender
{
	[self setStatusbarMessage:std::wstring() status:FSNoMessage];

	const std::wstring filters = WFromNSString([_comboFilters stringValue]);
	nppUpdateComboHistory(_filterItems, filters);
	[self reloadFilterItems];
	_options._filters = filters;

	_options._directory = WFromNSString([_comboDir stringValue]);
	trim(_options._directory);
	if (!_options._directory.empty())
	{
		if ([self replaceInFilesConfirmCheck])
		{
			nppUpdateComboHistory(_dirItems, _options._directory);
			[self reloadDirItems];
			if (_options._directory.back() != L'/')    // Tier-3, see above
				_options._directory += L'/';

			_options._str2Search = WFromNSString([_comboFind stringValue]);
			_options._str4Replace = WFromNSString([_comboReplace stringValue]);
			nppUpdateComboHistory(_findWhatItems, _options._str2Search);
			[self reloadComboItems];
			nppUpdateComboHistory(_replaceItems, _options._str4Replace);
			[self reloadReplaceItems];

			// :2521-2523 — the recorded step (WM_REPLACEINFILES is the runner).
			if ([self _isMacroRecording])
				[self saveInMacro:IDD_FINDINFILES_REPLACEINFILES cmdType:FR_OP_REPLACE + FR_OP_FIF];

			if (_replaceInFilesRunner)
				_replaceInFilesRunner();               // WM_REPLACEINFILES
		}
	}
	else
	{
		[_window makeFirstResponder:_comboDir];        // :2529
	}
}

// replaceInFilesConfirmCheck (:5802) — the "Are you sure?" gate. The reference
// takes the two strings as parameters (both call sites pass the live options:
// `_options._directory, _options._filters` at :2510 and `_env->_directory,
// _env->_filters` from the macro playback at :4787) — reading _env covers both.
- (BOOL)replaceInFilesConfirmCheck
{
	if (_replaceInFilesConfirmHandler)
		return _replaceInFilesConfirmHandler(_env->_directory, _env->_filters) ? YES : NO;

	std::wstring msg = L"Are you sure you want to replace all occurrences in:";
	msg += L"\r\r";
	msg += _env->_directory;
	msg += L"\r\r";
	msg += L"For file type:";
	msg += L"\r\r";
	msg += _env->_filters.empty() ? L"*.*" : _env->_filters;   // fileTypes[0] ? … : L"*.*"

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Are you sure?";
	[alert setInformativeText:StrFromW(msg)];
	[alert addButtonWithTitle:@"OK"];
	[alert addButtonWithTitle:@"Cancel"];
	// MB_DEFBUTTON2 — Cancel is the default (see replaceInOpenDocsConfirmCheck).
	if (alert.buttons.count > 1)
		[alert.buttons[1] setKeyEquivalent:@"\r"];
	return [alert runModal] == NSAlertFirstButtonReturn;
}

// replaceInProjectsConfirmCheck (:5824) — the FIP tab's "Are you sure?" gate.
// No directory/file-type lines: the scope is the checked panels' documents.
// PORT SEAM (Phase 48 suite): replaceInProjectsConfirmHandler answers instead.
- (BOOL)replaceInProjectsConfirmCheck
{
	if (_replaceInProjectsConfirmHandler)
		return _replaceInProjectsConfirmHandler() ? YES : NO;

	const std::wstring msg =
		L"Do you want to replace all occurrences in all documents in the selected Project Panel(s)?";

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Are you sure?";
	[alert setInformativeText:StrFromW(msg)];
	[alert addButtonWithTitle:@"OK"];
	[alert addButtonWithTitle:@"Cancel"];
	// MB_OKCANCEL | MB_DEFBUTTON2 | MB_TASKMODAL — Cancel is the default.
	if (alert.buttons.count > 1)
		[alert.buttons[1] setKeyEquivalent:@"\r"];
	return [alert runModal] == NSAlertFirstButtonReturn;
}

// IDD_FINDINFILES_SETDIRFROMDOC_BUTTON (:2965) — "<<" fills the field from
// the active document's folder.
- (void)dirFromDocClicked:(id)sender
{
	std::wstring currPath;
	Buffer *buf = [self engine]->getCurrentBuffer();
	if (buf && !(buf->getStatus() & (DOC_UNNAMED | DOC_DELETED)))
	{
		currPath = buf->getFullPathName();
		pathRemoveFileSpec(currPath);
	}

	if (!currPath.empty() && nppDoesDirectoryExist(currPath.c_str()))
		[self setFindInFilesDirFilter:currPath.c_str() filters:NULL];
}

// IDD_FINDINFILES_BROWSE_BUTTON (:2982) — folderBrowser → NSOpenPanel
// (Tier-3: the native directory picker; "find-in-files-select-folder").
- (void)browseFolderClicked:(id)sender
{
	if (_currentStatus != FINDINFILES_DLG)
		return;

	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseDirectories:YES];
	[panel setCanChooseFiles:NO];
	[panel setAllowsMultipleSelection:NO];
	[panel setCanCreateDirectories:YES];
	[panel setMessage:@"Select a folder to search from"];

	// The reference seeds the browser from _options._directory.
	std::wstring seed = _options._directory;
	trim(seed);
	if (!seed.empty() && nppDoesDirectoryExist(seed.c_str()))
		[panel setDirectoryURL:[NSURL fileURLWithPath:StrFromW(seed)]];

	if ([panel runModal] == NSModalResponseOK && panel.URL.path.length > 0)
	{
		const std::wstring dir = WFromNSString(panel.URL.path);
		[self setFindInFilesDirFilter:dir.c_str() filters:NULL];
	}
}

// IDD_FINDINFILES_RECURSIVE_CHECK (:2925) / IDD_FINDINFILES_INHIDDENDIR_
// CHECK (:2933) — persist into the live FindHistory (the quit tail
// persists config.xml).
- (void)recursiveToggled:(id)sender
{
	if (_currentStatus == FINDINFILES_DLG)
	{
		FindHistory &findHistory = NppParameters::getInstance().getFindHistory();
		findHistory._isFifRecursive = _options._isRecursive = (_chkRecursive.state == NSControlStateValueOn);
	}
}

- (void)hiddenToggled:(id)sender
{
	if (_currentStatus == FINDINFILES_DLG)
	{
		FindHistory &findHistory = NppParameters::getInstance().getFindHistory();
		findHistory._isFifInHiddenFolder = _options._isInHiddenDir = (_chkHidden.state == NSControlStateValueOn);
	}
}

// ---------------------------------------------------------------------------
// PORT SEAM (Phase 28 suite) — field accessors + programmatic clicks
// ---------------------------------------------------------------------------

- (std::wstring)filtersFieldText { return WFromNSString([_comboFilters stringValue]); }
- (std::wstring)directoryFieldText { return WFromNSString([_comboDir stringValue]); }
- (BOOL)recursiveChecked { return _chkRecursive.state == NSControlStateValueOn; }
- (BOOL)hiddenChecked { return _chkHidden.state == NSControlStateValueOn; }

- (void)setRecursiveChecked:(BOOL)on
{
	_chkRecursive.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self recursiveToggled:nil];
}

- (void)setHiddenChecked:(BOOL)on
{
	_chkHidden.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self hiddenToggled:nil];
}

// PORT SEAM (Phase 28 suite) — see the header: the enablement stands in for
// the WM_ACTIVATE-derived state a hidden dialog never reaches.
- (void)setInSelectionCheckedForSuite:(BOOL)on
{
	[_chkInSelection setEnabled:on];
	_chkInSelection.state = on ? NSControlStateValueOn : NSControlStateValueOff;
	[self inSelectionToggled:nil];
}

// PORT SEAM (Phase 28 suite) — drop the panel reference (see the header).
- (void)resetFinderPanelForSuite
{
	_finderPanel = nil;
	_findAllResult = 0;
}

// PORT SEAM (Phase 28 suite) — the _findAllResult stash (see the header).
- (int)lastFindAllResult
{
	return _findAllResult;
}

// PORT SEAM (Phase 28 suite) — pin the shared options (see the header). No
// toggle handlers run: the FindHistory mirrors are the user's and stay
// untouched (the suite restores them).
- (void)pinDialogSearchOptions
{
	_chkMatchCase.state   = NSControlStateValueOff;
	_chkWholeWord.state   = NSControlStateValueOff;
	_chkWrap.state        = NSControlStateValueOn;
	_chkInSelection.state = NSControlStateValueOff;
	_chkDotNL.state       = NSControlStateValueOff;
	_radNormal.state      = NSControlStateValueOn;
	_radExtended.state    = NSControlStateValueOff;
	_radRegex.state       = NSControlStateValueOff;
	[self initOptionsFromDlg];
}

#pragma mark - saveFindHistory (:516)

// PORT SEAM (Phase 25 suite) — see the header note: re-runs fillFindHistory
// so the in-window combo/options match the (restored) live FindHistory.
- (void)reloadHistoryFromParameters
{
	if (_created)
		[self fillFindHistory];
}

- (void)saveFindHistory
{
	if (!_created)
		return;

	FindHistory& findHistory = NppParameters::getInstance().getFindHistory();

	// saveComboHistory order mirrors the reference (:521-524): the FiF pair
	// (Phase 28) first, then the Find/Replace pair. The Dir list drops empty
	// entries (saveEmpty = false), the Filters list keeps them (true — an
	// empty filter field is the real "*.*" fallback state).
	findHistory._findHistoryPaths = nppSaveComboHistory(_dirItems,
	                                                    findHistory._nbMaxFindHistoryPath,
	                                                    WFromNSString([_comboDir stringValue]),
	                                                    false);
	findHistory._findHistoryFilters = nppSaveComboHistory(_filterItems,
	                                                      findHistory._nbMaxFindHistoryFilter,
	                                                      WFromNSString([_comboFilters stringValue]),
	                                                      true);

	// saveComboHistory(IDFINDWHAT, _nbMaxFindHistoryFind, _findHistoryFinds,
	// false) (:522) + saveComboHistory(IDREPLACEWITH, _nbMaxFindHistoryReplace,
	// _findHistoryReplaces, true) (:523) — note the Replace list keeps empty
	// entries (saveEmpty = true): replacing with "" is a real deletion.
	findHistory._findHistoryFinds = nppSaveComboHistory(_findWhatItems,
	                                                    findHistory._nbMaxFindHistoryFind,
	                                                    WFromNSString([_comboFind stringValue]),
	                                                    false);
	findHistory._findHistoryReplaces = nppSaveComboHistory(_replaceItems,
	                                                       findHistory._nbMaxFindHistoryReplace,
	                                                       WFromNSString([_comboReplace stringValue]),
	                                                       true);
}

#pragma mark - the recorded Find/Replace step (Phase 43 — the macro chain)

// FindReplaceDlg.cpp:2012 — the gate the reference computes once per WM_COMMAND
// batch (every dialog command handler in that one switch shares it); the port's
// handlers are one message each, so the same query per handler is the same
// value. No host (a dialog built without the dispatcher, e.g. the suite's
// standalone fixtures) never records.
- (BOOL)_isMacroRecording
{
	return [_macroHost isMacroRecording] ? YES : NO;
}

// FindReplaceDlg::saveInMacro (:4467-4516) — verbatim. The dialog's state is
// streamed to Notepad_plus as the saved-command message sequence, which the
// macro chain stores as mtSavedSnR steps (NppBigSwitch.cpp:1668-1681) and
// execSavedCommand:below: reads back. The port's std::wstring is UTF-32 and its
// std::string UTF-8, so the dispatcher's WM_FRSAVE_STR hop performs the same
// UTF-8 conversion the reference's wstring2string(..., CP_UTF8) does.
- (void)saveInMacro:(NSInteger)cmd cmdType:(int)cmdType
{
	NppCommandDispatcher *host = _macroHost;
	if (!host)
		return;

	int booleans = 0;
	[host recordSavedSnRInt:IDC_FRCOMMAND_INIT value:0];
	[host recordSavedSnRStr:IDFINDWHAT
		value:(cmd == IDC_CLEAR_ALL ? std::wstring() : _options._str2Search)];
	booleans |= _options._isWholeWord ? IDF_WHOLEWORD : 0;
	booleans |= _options._isMatchCase ? IDF_MATCHCASE : 0;
	booleans |= _options._dotMatchesNewline ? IDF_REDOTMATCHNL : 0;

	// The search *mode* rides the IDNORMAL id whatever mode is on — the value
	// carries the SearchType (the quirk the playback's IDNORMAL case depends on).
	[host recordSavedSnRInt:IDNORMAL value:static_cast<NSInteger>(_options._searchType)];
	if (cmd == IDCMARKALL)
	{
		booleans |= _options._doPurge ? IDF_PURGE_CHECK : 0;
		booleans |= _options._doMarkLine ? IDF_MARKLINE_CHECK : 0;
	}
	if (cmdType & FR_OP_REPLACE)
		[host recordSavedSnRStr:IDREPLACEWITH value:_options._str4Replace];
	if (cmdType & FR_OP_FIF)
	{
		[host recordSavedSnRStr:IDD_FINDINFILES_DIR_COMBO value:_options._directory];
		[host recordSavedSnRStr:IDD_FINDINFILES_FILTERS_COMBO value:_options._filters];
		booleans |= _options._isRecursive ? IDF_FINDINFILES_RECURSIVE_CHECK : 0;
		booleans |= _options._isInHiddenDir ? IDF_FINDINFILES_INHIDDENDIR_CHECK : 0;
	}
	if (cmdType & FR_OP_FIP)
	{
		[host recordSavedSnRStr:IDD_FINDINFILES_FILTERS_COMBO value:_options._filters];
		booleans |= _options._isProjectPanel_1 ? IDF_FINDINFILES_PROJECT1_CHECK : 0;
		booleans |= _options._isProjectPanel_2 ? IDF_FINDINFILES_PROJECT2_CHECK : 0;
		booleans |= _options._isProjectPanel_3 ? IDF_FINDINFILES_PROJECT3_CHECK : 0;
	}
	else if (!(cmdType & FR_OP_GLOBAL))
	{
		booleans |= _options._isInSelection ? IDF_IN_SELECTION_CHECK : 0;
		booleans |= _options._isWrapAround ? IDF_WRAP : 0;
		booleans |= _options._whichDirection ? IDF_WHICH_DIRECTION : 0;
	}
	else if (cmdType == FR_OP_FIND + FR_OP_GLOBAL)
	{
		// find all in curr doc can be limited by selected text
		booleans |= _options._isInSelection ? IDF_IN_SELECTION_CHECK : 0;
	}
	if (cmd == IDC_CLEAR_ALL)
	{
		booleans = _options._doMarkLine ? IDF_MARKLINE_CHECK : 0;
		booleans |= _options._isInSelection ? IDF_IN_SELECTION_CHECK : 0;
	}
	[host recordSavedSnRInt:IDC_FRCOMMAND_BOOLEANS value:booleans];
	[host recordSavedSnRInt:IDC_FRCOMMAND_EXEC value:cmd];
}

// FindReplaceDlg::execSavedCommand (:4647-4926) — verbatim, called per step by
// NppMacroRecorder::macroPlayback (NppCommands.cpp:123).
//
// The reference's `_isFindReplacing` brackets are left out: the flag's only two
// consumers are NppNotification.cpp:459 (the SmartHighlighter chapter, not
// ported) and :608 (the _linkTriggered chapter, Tier-4), so the port has no
// observable state for it (docs/PLATFORM_MAPPING.md, Phase 43).
- (void)execSavedCommand:(int)cmd
				intValue:(NSUInteger)intValue
			 stringValue:(const std::wstring &)stringValue
{
	try {
		switch (cmd)
		{
			case IDC_FRCOMMAND_INIT:
				// _env = new FindOption; (:4653) — the accumulating step's own
				// options; RAII instead of the raw new, the restore is the
				// reference's at :4914-4915.
				_savedCommandEnv = std::make_unique<FindOption>();
				_env = _savedCommandEnv.get();
				break;
			case IDFINDWHAT:
				_env->_str2Search = stringValue;
				break;
			case IDC_FRCOMMAND_BOOLEANS:
				_env->_isWholeWord = ((intValue & IDF_WHOLEWORD) > 0);
				_env->_isMatchCase = ((intValue & IDF_MATCHCASE) > 0);
				_env->_isRecursive = ((intValue & IDF_FINDINFILES_RECURSIVE_CHECK) > 0);
				_env->_isInHiddenDir = ((intValue & IDF_FINDINFILES_INHIDDENDIR_CHECK) > 0);
				_env->_isProjectPanel_1 = ((intValue & IDF_FINDINFILES_PROJECT1_CHECK) > 0);
				_env->_isProjectPanel_2 = ((intValue & IDF_FINDINFILES_PROJECT2_CHECK) > 0);
				_env->_isProjectPanel_3 = ((intValue & IDF_FINDINFILES_PROJECT3_CHECK) > 0);
				_env->_doPurge = ((intValue & IDF_PURGE_CHECK) > 0);
				_env->_doMarkLine = ((intValue & IDF_MARKLINE_CHECK) > 0);
				_env->_isInSelection = ((intValue & IDF_IN_SELECTION_CHECK) > 0);
				_env->_isWrapAround = ((intValue & IDF_WRAP) > 0);
				_env->_whichDirection = ((intValue & IDF_WHICH_DIRECTION) > 0);
				_env->_dotMatchesNewline = ((intValue & IDF_REDOTMATCHNL) > 0);
				break;
			case IDNORMAL:
				_env->_searchType = static_cast<SearchType>(intValue);
				break;
			case IDREPLACEWITH:
				_env->_str4Replace = stringValue;
				break;
			case IDD_FINDINFILES_DIR_COMBO:
				_env->_directory = stringValue;
				break;
			case IDD_FINDINFILES_FILTERS_COMBO:
				_env->_filters = stringValue;
				break;
			case IDC_FRCOMMAND_EXEC:
			{
				switch (intValue)
				{
					case IDOK:
						if ((_env->_whichDirection == DIR_UP) && (_env->_searchType == FindRegex)
						    && !NppParameters::getInstance().regexBackward4PowerUser())
						{
							// regex upward search is disabled
							// this macro step could have been recorded in an earlier version before it was not allowed, or hand-edited
							// make this a no-action macro step

							[self regexBackwardMsgBox];
						}
						else
						{
							// The reference's processFindNext(txt) defaults its
							// options argument to nullptr, which inside the
							// engine means _env — and no FindStatus out, so the
							// wrap pair is not reported (only the engine's own
							// not-found message and the regex error are).
							[self processFindNext:_env->_str2Search.c_str() options:_env
							               status:NULL findNextType:FINDNEXTTYPE_FINDNEXT];
						}
						break;

					case IDC_FINDNEXT:
						// IDC_FINDNEXT will not be recorded into new macros recorded with 7.8.5 and later
						// stay playback compatible with 7.5.5 - 7.8.4 where IDC_FINDNEXT was allowed but unneeded/undocumented
						_env->_whichDirection = DIR_DOWN;
						[self processFindNext:_env->_str2Search.c_str() options:_env
						               status:NULL findNextType:FINDNEXTTYPE_FINDNEXT];
						break;

					case IDC_FINDPREV:
						// IDC_FINDPREV will not be recorded into new macros recorded with 7.8.5 and later
						// stay playback compatible with 7.5.5 - 7.8.4 where IDC_FINDPREV was allowed but unneeded/undocumented
						if (_env->_searchType == FindRegex && !NppParameters::getInstance().regexBackward4PowerUser())
						{
							// regex upward search is disabled — no-action step
							[self regexBackwardMsgBox];
						}
						else
						{
							_env->_whichDirection = DIR_UP;
							[self processFindNext:_env->_str2Search.c_str() options:_env
							               status:NULL findNextType:FINDNEXTTYPE_FINDNEXT];
						}
						break;

					case IDREPLACE:
						if ((_env->_whichDirection == DIR_UP) && (_env->_searchType == FindRegex
						    && !NppParameters::getInstance().regexBackward4PowerUser()))
						{
							// regex upward search is disabled — no-action step
							[self regexBackwardMsgBox];
						}
						else
						{
							[self processReplace:_env->_str2Search.c_str()
							            replace:_env->_str4Replace.c_str() options:_env];
						}
						break;
					case IDC_FINDALL_OPENEDFILES:
						[self findAllIn:ALL_OPEN_DOCS];
						break;
					case IDC_FINDALL_CURRENTFILE:
						[self findAllIn:_env->_isInSelection ? CURR_DOC_SELECTION : CURRENT_DOC];
						break;
					case IDC_REPLACE_OPENEDFILES:
					{
						const NppGUI& nppGui = NppParameters::getInstance().getNppGUI();
						if (!nppGui._confirmReplaceInAllOpenDocs || [self replaceInOpenDocsConfirmCheck])
						{
							if (_openedDocsReplaceRunner)
								_openedDocsReplaceRunner();   // WM_REPLACEALL_INOPENEDDOC
						}
						break;
					}
					case IDD_FINDINFILES_FIND_BUTTON:
						[self findAllIn:FILES_IN_DIR];
						break;
					case IDD_FINDINFILES_FINDINPROJECTS:
						// findAllIn(FILES_IN_PROJECTS) (:4779-4783) — the
						// recorded FIP find step replays through the same
						// WM_FINDINPROJECTS hop as the live button.
						[self findAllIn:FILES_IN_PROJECTS];
						break;

					case IDD_FINDINFILES_REPLACEINFILES:
					{
						if ([self replaceInFilesConfirmCheck])
						{
							if (_replaceInFilesRunner)
								_replaceInFilesRunner();      // WM_REPLACEINFILES
						}
						break;
					}

					case IDD_FINDINFILES_REPLACEINPROJECTS:
					{
						// replaceInProjectsConfirmCheck() + WM_REPLACEINPROJECTS
						// (:4796-4805) — the recorded FIP replace step replays
						// the same "Are you sure?" gate as the live button.
						if ([self replaceInProjectsConfirmCheck])
						{
							if (_replaceInProjectsRunner)
								_replaceInProjectsRunner();   // WM_REPLACEINPROJECTS
						}
						break;
					}

					case IDREPLACEALL:
					{
						ScintillaEditView *engine = [self engine];
						if (!engine)
							break;

						engine->execute(SCI_BEGINUNDOACTION);
						const int nbReplaced = nppProcessAll(engine, ProcessReplaceAll, _env, false);
						engine->execute(SCI_ENDUNDOACTION);

						if (nbReplaced == FIND_INVALID_REGULAR_EXPRESSION)
						{
							[self setStatusbarMessageWithRegExprErr:engine];
						}
						else
						{
							std::wstring result;
							if (nbReplaced == 1)
								result = L"Replace All: 1 occurrence was replaced";
							else //if (nbReplaced == 0 || nbReplaced > 1)
								result = stringReplace(L"Replace All: $INT_REPLACE$ occurrences were replaced",
								                       L"$INT_REPLACE$", std::to_wstring(nbReplaced));
							result += L" ";
							result += nppGetScopeInfoForStatusBar(_env);

							[self setStatusbarMessage:result status:FSMessage];
						}
						break;
					}

					case IDCCOUNTALL:
					{
						ScintillaEditView *engine = [self engine];
						if (!engine)
							break;

						const int nbCounted = nppProcessAll(engine, ProcessCountAll, _env, false);

						if (nbCounted == FIND_INVALID_REGULAR_EXPRESSION)
						{
							[self setStatusbarMessageWithRegExprErr:engine];
						}
						else
						{
							std::wstring result;
							if (nbCounted == 1)
								result = L"Count: 1 match";
							else
								result = stringReplace(L"Count: $INT_REPLACE$ matches",
								                       L"$INT_REPLACE$", std::to_wstring(nbCounted));
							result += L" ";
							result += nppGetScopeInfoForStatusBar(_env);

							[self setStatusbarMessage:result status:FSMessage];
						}
						break;
					}

					case IDCMARKALL:
					{
						ScintillaEditView *engine = [self engine];
						if (!engine)
							break;

						const int nbMarked = nppProcessAll(engine, ProcessMarkAll, _env, false);

						if (nbMarked == FIND_INVALID_REGULAR_EXPRESSION)
						{
							[self setStatusbarMessageWithRegExprErr:engine];
						}
						else
						{
							std::wstring result;
							if (nbMarked == 1)
								result = L"Mark: 1 match";
							else
								result = stringReplace(L"Mark: $INT_REPLACE$ matches",
								                       L"$INT_REPLACE$", std::to_wstring(nbMarked));
							result += L" ";
							result += nppGetScopeInfoForStatusBar(_env);

							[self setStatusbarMessage:result status:FSMessage];
						}
						break;
					}

					case IDC_CLEAR_ALL:
					{
						ScintillaEditView *engine = [self engine];
						if (!engine)
							break;

						nppClearMarks(engine, *_env);
						break;
					}

					default:
						throw std::runtime_error("Internal error: unknown saved command!");
				}

				_savedCommandEnv.reset();   // delete _env (:4914)
				_env = &_options;           // :4915
				break;
			}
			default:
				throw std::runtime_error("Internal error: unknown SnR command!");
		}
	}
	catch (const std::runtime_error& err)
	{
		// MessageBoxA(NULL, err.what(), "Play Macro Exception", MB_OK)
		// (:4922-4925) — the port's Tier-1 equivalent. Only a hand-written or
		// corrupted <Macro> step reaches it.
		NSAlert *alert = [[NSAlert alloc] init];
		alert.messageText = @"Play Macro Exception";
		NSString *what = [NSString stringWithUTF8String:err.what()];
		[alert setInformativeText:what ? what : @""];
		[alert addButtonWithTitle:@"OK"];
		[alert runModal];
	}
}

@end
