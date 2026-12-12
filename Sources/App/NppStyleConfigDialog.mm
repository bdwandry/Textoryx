// NppStyleConfigDialog.mm — see NppStyleConfigDialog.h.
// Line references in comments point at the Windows WordStyleDlg.cpp/.rc
// originals; layout numbers are the rc template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppStyleConfigDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import "NppColourPicker.h"
#import "NppCommandDispatcher.h"
#import "NppEditorView.h"        // nppSharedSvp — the NppParameters::getSVP seam
#import "NppPreferenceDialog.h"  // Phase 51 — the "Go to settings" jump target
#import "NppTabBarView.h"        // +setColour:forIndex: (TabBarPlus::setColour)
#import "NppViewManager.h"

#include "NppCommon.h"        // string2wstring / wstring2string / nppPathFindFileName
#include "NppConstants.h"     // TABBAR_*/FINDDLG_* style names, fontSizeStrs
#include "NppDarkMode.h"      // Phase 55 — setThemeName/isEnabled (:412 + :587)
#include "Parameters.h"       // NppParameters (the styler + theme tables)

#include <algorithm>
#include <string>
#include <vector>

namespace
{
	// rc template: DIALOGEX 0, 0, 500, 246 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 500 * kDLU;   // 750
	constexpr CGFloat kDlgH = 246 * kDLU;   // 369

	// The 25×25 px ColourPicker swatches, placed by move2CtrlRight (:614-625)
	// 5 DLU right of their static, vertically centred on it.
	constexpr CGFloat kPickerSize = 25;
	constexpr CGFloat kPickerGap = 5 * kDLU;

	// WordStyleDlg.cpp:49-55 — enum ApplyChange (the apply() parameter).
	enum ApplyChange
	{
		kNoVisualChange   = 0x00,   // User ext. only
		kGeneralChange    = 0x01,   // Scintilla zones + the N++ GUI
		kThemeChange      = 0x02,   // the theme-driven components
		kColorChange4Menu = 0x04,   // the colour samples on the menu
	};

	// WordStyleDlg.cpp:57-58 — the C_FOREGROUND / C_BACKGROUND pair.
	constexpr bool kFgColour = false;
	constexpr bool kBgColour = true;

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

	NSString *NSStringFromA(const std::string &s)
	{
		return [NSString stringWithUTF8String:s.c_str()];
	}

	// WordStyleDlg.cpp:1246/1265 — HIBYTE(HIWORD(colour)) != 0xFF: does this
	// style own a usable colour in this slot? (Unset slots are 0xFFFFFFFF.)
	bool hasColourSlot(COLORREF c)
	{
		return HIBYTE(HIWORD(c)) != 0xFF;
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1
// (the NppFindDialog convention).
@interface NppStyleConfigFlippedView : NSView
@end
@implementation NppStyleConfigFlippedView
- (BOOL)isFlipped { return YES; }
@end

@implementation NppStyleConfigDialog
{
	NSWindow *_window;
	BOOL _created;

	// The rc template's controls (WordStyleDlg.rc IDD_STYLER_DLG).
	NSPopUpButton *_themeCombo;                 // IDC_SWITCH2THEME_COMBO
	NSPopUpButton *_langCombo;                  // IDC_LANGUAGES_COMBO
	NSTableView *_stylesList;                   // IDC_STYLES_LIST
	NSScrollView *_stylesScroll;                // its scrolling frame
	NSMutableArray<NSString *> *_styleItems;    // the LB_ADDSTRING feed
	NSTextField *_styleInfoStatic;              // IDC_STYLEDESCRIPTION_STATIC
	NSTextField *_defExtStatic;                 // IDC_DEF_EXT_STATIC
	NSTextField *_defExtEdit;                   // IDC_DEF_EXT_EDIT
	NSTextField *_plus2Static;                  // IDC_PLUSSYMBOL2_STATIC
	NSTextField *_userExtStatic;                // IDC_USER_EXT_STATIC
	NSTextField *_userExtEdit;                  // IDC_USER_EXT_EDIT
	NppColourPicker *_fgColour;                 // _pFgColour
	NppColourPicker *_bgColour;                 // _pBgColour
	NSTextField *_fgStatic;                     // _hFgColourStaticText
	NSTextField *_bgStatic;                     // _hBgColourStaticText
	NSTextField *_fontNameStatic;               // IDC_FONTNAME_STATIC
	NSTextField *_fontSizeStatic;               // IDC_FONTSIZE_STATIC
	NSPopUpButton *_fontNameCombo;              // IDC_FONT_COMBO
	NSPopUpButton *_fontSizeCombo;              // IDC_FONTSIZE_COMBO
	NSButton *_boldCheck;                       // IDC_BOLD_CHECK
	NSButton *_italicCheck;                     // IDC_ITALIC_CHECK
	NSButton *_underlineCheck;                  // IDC_UNDERLINE_CHECK
	NSTextField *_defKeywordsStatic;            // IDC_DEF_KEYWORDS_STATIC
	NSScrollView *_defKeywordsScroll;           // IDC_DEF_KEYWORDS_EDIT
	NSTextView *_defKeywordsView;
	NSTextField *_plusStatic;                   // IDC_PLUSSYMBOL_STATIC
	NSTextField *_userKeywordsStatic;           // IDC_USER_KEYWORDS_STATIC
	NSScrollView *_userKeywordsScroll;          // IDC_USER_KEYWORDS_EDIT
	NSTextView *_userKeywordsView;
	NSButton *_goToSettingsLink;                // IDC_GLOBAL_GOTOSETTINGS_LINK
	NSButton *_whatIsGlobalLink;                // IDC_GLOBAL_WHATISGLOBALOVERRIDE_LINK
	NSButton *_globalChecks[7];                 // the seven IDC_GLOBAL_*_CHECKs
	NSButton *_saveCloseButton;                 // IDC_SAVECLOSE_BUTTON
	NSButton *_cancelButton;                    // IDCANCEL

	// WordStyleDlg.h:60-77 — the dialog's private state, verbatim.
	NppLexerStylerArray _lsArray;
	NppStyleArray _globalStyles;
	std::wstring _themeName;

	NppLexerStylerArray _styles2restored;
	NppStyleArray _gstyles2restored;
	NppGlobalOverride _gOverride2restored;
	// ObjC ivars are zero-initialized at allocation, which is exactly the
	// reference's WordStyleDlg.h:70-79 default set (_currentThemeIndex is
	// re-seeded to -1 by initDialog, matching :93).
	bool _restoreInvalid;

	bool _isDirty;
	bool _isThemeDirty;
	bool _isShownGOCtrls;
	bool _isThemeChanged;

	int _currentLexerIndex;
	int _currentThemeIndex;

	// The Win32 CB_SETCURSEL/LB_SETCURSEL/WM_SETTEXT feeds are silent; the
	// Cocoa equivalents post action/selection notifications, so the
	// programmatic feeds run under this guard (the reference's _isDirty
	// save/restore dance, :1019-1036, covers the same hazard).
	BOOL _suppressNotifications;
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	_styleItems = [NSMutableArray array];
	_unsavedThemeWarningAnswerYes = YES;   // the MB_YESNO default
	return self;
}

// ---------------------------------------------------------------------------
// Lifetime — WordStyleDlg::doDialog (:1372-1387) + StaticDialog display
// ---------------------------------------------------------------------------

- (void)doDialog
{
	if (!_created)
	{
		[self buildControls];         // create(IDD_STYLER_DLG) :1356-1370
		[self initDialog];            // WM_INITDIALOG :77-170
		_created = YES;
		[self prepare2Cancel];        // :1379
	}

	if (![self isWindowVisible])      // :1381-1384 (freshly created = hidden)
		[self prepare2Cancel];

	[self display];                   // display() :1386
}

- (void)display
{
	// goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) (:167) + StaticDialog::display
	[self _centerInScreen];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
}

- (void)hideWindow
{
	[_window orderOut:nil];
}

- (BOOL)isWindowVisible
{
	return _window != nil && [_window isVisible];
}

- (void)_centerInScreen
{
	if (!_window)
		return;
	const NSRect screen = [NSScreen.mainScreen visibleFrame];
	const NSSize sz = [_window contentRectForFrameRect:_window.frame].size;
	const CGFloat x = NSMinX(screen) + (NSWidth(screen) - sz.width) / 2;
	const CGFloat y = NSMinY(screen) + (NSHeight(screen) - sz.height) / 2;
	[_window setFrameOrigin:NSMakePoint(x, y)];
}

// The close box is the dialog's Cancel (StaticDialog WM_CLOSE -> display(false)
// keeps the *unsaved* edits, and the reference's only route back through the
// restore path is the Cancel button; the port maps the close box onto IDCANCEL
// so a dismissed dialog never leaves the live tables dirty — see
// NppColumnEditorDialog's identical mapping).
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	[self cancelClicked:nil];
	return NO;
}

- (void)windowWillClose:(NSNotification *)notification
{
	(void)notification;
}

// ---------------------------------------------------------------------------
// Build — the rc template (IDD_STYLER_DLG, 500×246 DLU)
// ---------------------------------------------------------------------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:13) — titled, closable, not
	// resizable, no taskbar entry of its own (a modeless dialog).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Style Configurator"];       // CAPTION (rc:15)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppStyleConfigFlippedView *content =
		[[NppStyleConfigFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// RTEXT "Select theme:" + COMBO (rc:18-19).
	NSTextField *themeStatic = [self rightLabelAt:NSMakeRect(6 * kDLU, 8 * kDLU, 83 * kDLU, 12)
					    title:@"Select theme:"];
	_themeCombo = [self comboAt:NSMakeRect(95 * kDLU, 7 * kDLU, 104 * kDLU, 22)
			 action:@selector(themeComboChanged:)];

	// The left GROUPBOX (rc:21) — language + style list + the ext row.
	NSBox *leftGrp = [self groupBoxAt:NSMakeRect(7 * kDLU, 24 * kDLU, 166 * kDLU, 212 * kDLU)
				title:nil];
	NSTextField *langStatic = [self labelAt:NSMakeRect(20 * kDLU, 35 * kDLU, 137 * kDLU, 12)
				      title:@"Language:"
			   alignment:NSTextAlignmentLeft];
	_langCombo = [self comboAt:NSMakeRect(17 * kDLU, 46 * kDLU, 146 * kDLU, 22)
			action:@selector(langComboChanged:)];
	NSTextField *styleStatic = [self labelAt:NSMakeRect(20 * kDLU, 63 * kDLU, 137 * kDLU, 12)
				       title:@"Style:"
			    alignment:NSTextAlignmentLeft];

	// LISTBOX IDC_STYLES_LIST (rc:26) — LBS_NOINTEGRALHEIGHT | WS_VSCROLL |
	// WS_HSCROLL: a single-column plain table in a scrolling frame.
	_stylesList = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 146 * kDLU, 118 * kDLU)];
	[_stylesList setStyle:NSTableViewStylePlain];
	[_stylesList setHeaderView:nil];
	[_stylesList setAllowsColumnResizing:NO];
	[_stylesList setAllowsColumnSelection:NO];
	[_stylesList setAllowsMultipleSelection:NO];
	[_stylesList setRowSizeStyle:NSTableViewRowSizeStyleSmall];
	[_stylesList setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[_stylesList setDataSource:self];
	[_stylesList setDelegate:self];
	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"styleName"];
	[col setTitle:@""];
	[col setWidth:146 * kDLU];
	[_stylesList addTableColumn:col];

	_stylesScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(17 * kDLU, 74 * kDLU, 146 * kDLU, 118 * kDLU)];
	[_stylesScroll setDocumentView:_stylesList];
	[_stylesScroll setHasVerticalScroller:YES];
	[_stylesScroll setHasHorizontalScroller:YES];
	[_stylesScroll setBorderType:NSBezelBorder];
	[_stylesScroll setAutohidesScrollers:YES];

	_defExtStatic = [self labelAt:NSMakeRect(20 * kDLU, 203 * kDLU, 61 * kDLU, 12)
			    title:@"Default ext.:"
		     alignment:NSTextAlignmentLeft];
	_defExtEdit = [self readOnlyFieldAt:NSMakeRect(17 * kDLU, 214 * kDLU, 59 * kDLU, 16)];
	_plus2Static = [self labelAt:NSMakeRect(82 * kDLU, 216 * kDLU, 8 * kDLU, 12)
			   title:@"+"
		    alignment:NSTextAlignmentCenter];
	_userExtStatic = [self labelAt:NSMakeRect(96 * kDLU, 203 * kDLU, 71 * kDLU, 12)
			     title:@"User ext.:"
		      alignment:NSTextAlignmentLeft];
	_userExtEdit = [self editableFieldAt:NSMakeRect(93 * kDLU, 214 * kDLU, 70 * kDLU, 16)];

	// The right GROUPBOX (rc:33) + the style-info line (rc:34, the 22 DLU
	// tall LTEXT that carries "Language: Style").
	NSBox *rightGrp = [self groupBoxAt:NSMakeRect(181 * kDLU, 24 * kDLU, 312 * kDLU, 184 * kDLU)
				 title:nil];
	_styleInfoStatic = [self labelAt:NSMakeRect(190 * kDLU, 30 * kDLU, 295 * kDLU, 22 * kDLU)
			       title:@""
		    alignment:NSTextAlignmentLeft];

	// GROUPBOX "Colour Style" (rc:36) + the two colour statics. The swatches
	// themselves are the ColourPicker children, positioned by move2CtrlRight.
	NSBox *colourGrp = [self groupBoxAt:NSMakeRect(191 * kDLU, 52 * kDLU, 111 * kDLU, 77 * kDLU)
				 title:@"Colour Style"];
	NSTextField *fgStatic = [self rightLabelAt:NSMakeRect(203 * kDLU, 72 * kDLU, 59 * kDLU, 12)
					 title:@"Foreground colour"];
	NSTextField *bgStatic = [self rightLabelAt:NSMakeRect(203 * kDLU, 99 * kDLU, 59 * kDLU, 12)
					 title:@"Background colour"];
	_fgStatic = fgStatic;
	_bgStatic = bgStatic;

	_fgColour = [[NppColourPicker alloc]
		initWithFrame:[self pickerFrameForStatic:fgStatic]];
	_bgColour = [[NppColourPicker alloc]
		initWithFrame:[self pickerFrameForStatic:bgStatic]];
	__weak NppStyleConfigDialog *me = self;
	__weak NppColourPicker *weakFg = _fgColour;
	__weak NppColourPicker *weakBg = _bgColour;
	_fgColour.onColourChanged = ^(COLORREF colour) { [me colourPicked:weakFg colour:colour]; };
	_bgColour.onColourChanged = ^(COLORREF colour) { [me colourPicked:weakBg colour:colour]; };

	// GROUPBOX "Font Style" (rc:40) + the font row + the three checks.
	NSBox *fontGrp = [self groupBoxAt:NSMakeRect(312 * kDLU, 52 * kDLU, 171 * kDLU, 77 * kDLU)
			       title:@"Font Style"];
	_fontNameStatic = [self rightLabelAt:NSMakeRect(315 * kDLU, 69 * kDLU, 52 * kDLU, 12)
				  title:@"Font name:"];
	// CBS_SORT: the feed is the already-sorted CoreText family list
	// (prepareFontsFamilies), so no second sort here.
	_fontNameCombo = [self comboAt:NSMakeRect(371 * kDLU, 68 * kDLU, 104 * kDLU, 22)
			    action:@selector(fontNameChanged:)];
	_fontSizeStatic = [self rightLabelAt:NSMakeRect(388 * kDLU, 96 * kDLU, 51 * kDLU, 12)
				  title:@"Font size:"];
	_fontSizeCombo = [self comboAt:NSMakeRect(442 * kDLU, 95 * kDLU, 33 * kDLU, 22)
			    action:@selector(fontSizeChanged:)];
	_boldCheck = [self checkAt:NSMakeRect(327 * kDLU, 88 * kDLU, 63 * kDLU, 14)
			 title:@"Bold"
		      action:@selector(boldClicked:)];
	_italicCheck = [self checkAt:NSMakeRect(327 * kDLU, 101 * kDLU, 62 * kDLU, 14)
			  title:@"Italic"
		   action:@selector(italicClicked:)];
	_underlineCheck = [self checkAt:NSMakeRect(327 * kDLU, 114 * kDLU, 80 * kDLU, 14)
			       title:@"Underline"
			action:@selector(underlineClicked:)];

	// The keywords block (rc:48-52) — shown only for styles with a
	// keywordClass; it shares the y band with the Global-override checks
	// exactly like the rc template does.
	_defKeywordsStatic = [self labelAt:NSMakeRect(194 * kDLU, 135 * kDLU, 122 * kDLU, 12)
			       title:@"Default keywords"
			alignment:NSTextAlignmentLeft];
	_defKeywordsScroll = [self keywordsScrollAt:NSMakeRect(191 * kDLU, 146 * kDLU, 136 * kDLU, 52 * kDLU)
				 readOnly:YES
				       view:&_defKeywordsView];
	_plusStatic = [self labelAt:NSMakeRect(334 * kDLU, 168 * kDLU, 8 * kDLU, 12)
			title:@"+"
		 alignment:NSTextAlignmentCenter];
	_userKeywordsStatic = [self labelAt:NSMakeRect(350 * kDLU, 135 * kDLU, 126 * kDLU, 12)
			    title:@"User-defined keywords"
		     alignment:NSTextAlignmentLeft];
	_userKeywordsScroll = [self keywordsScrollAt:NSMakeRect(347 * kDLU, 146 * kDLU, 136 * kDLU, 52 * kDLU)
				  readOnly:NO
					view:&_userKeywordsView];

	// The seven "Force ... for all styles" checks (rc:54-60). Tags index the
	// NppGlobalOverride field each one drives (globalCheckClicked:).
	_globalChecks[0] = [self checkAt:NSMakeRect(191 * kDLU, 134 * kDLU, 153 * kDLU, 14)
			     title:@"Force foreground color for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[1] = [self checkAt:NSMakeRect(191 * kDLU, 149 * kDLU, 153 * kDLU, 14)
			     title:@"Force background color for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[2] = [self checkAt:NSMakeRect(327 * kDLU, 134 * kDLU, 153 * kDLU, 14)
			     title:@"Force font choice for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[3] = [self checkAt:NSMakeRect(327 * kDLU, 149 * kDLU, 153 * kDLU, 14)
			     title:@"Force font size choice for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[4] = [self checkAt:NSMakeRect(327 * kDLU, 164 * kDLU, 153 * kDLU, 14)
			     title:@"Force bold choice for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[5] = [self checkAt:NSMakeRect(327 * kDLU, 179 * kDLU, 153 * kDLU, 14)
			     title:@"Force italic choice for all styles"
			  action:@selector(globalCheckClicked:)];
	_globalChecks[6] = [self checkAt:NSMakeRect(327 * kDLU, 194 * kDLU, 153 * kDLU, 14)
			     title:@"Force underline choice for all styles"
			  action:@selector(globalCheckClicked:)];
	for (int i = 0; i < 7; ++i)
		_globalChecks[i].tag = i;

	// The two link texts (rc:62-63). "Go to settings" jumps into the
	// Preferences dialog (Phase 43 — the jump is a documented no-op), "What
	// is Global override?" carries the tooltip (createToolTip :162).
	_goToSettingsLink = [self linkAt:NSMakeRect(210 * kDLU, 153 * kDLU, 131 * kDLU, 12)
			       title:@"Go to settings"
			    action:@selector(goToSettingsClicked:)];
	_whatIsGlobalLink = [self linkAt:NSMakeRect(191 * kDLU, 173 * kDLU, 132 * kDLU, 12)
			     title:@"What is Global override?"
			  action:@selector(whatIsGlobalOverrideClicked:)];
	[_whatIsGlobalLink setToolTip:@"Enabling \"Global override\" here will override that parameter in all language styles. What you probably really want is to use the \"Default Style\" settings instead"];

	// PUSHBUTTON "Save && Close" / "Cancel" (rc:65-66).
	_saveCloseButton = [self buttonAt:NSMakeRect(264 * kDLU, 222 * kDLU, 69 * kDLU, 16)
			      title:@"Save && Close"
			    action:@selector(saveCloseClicked:)];
	// Cocoa draws "&&" as a single "&" only for mnemonics it strips itself;
	// the reference's rc escapes it for Win32, whose button shows "Save & Close".
	[_saveCloseButton setTitle:@"Save & Close"];
	_cancelButton = [self buttonAt:NSMakeRect(337 * kDLU, 222 * kDLU, 50 * kDLU, 16)
			 title:@"Cancel"
		      action:@selector(cancelClicked:)];

	// IDC_SC_TRANSPARENT_CHECK + IDC_SC_PERCENTAGE_SLIDER (rc:68-69) are
	// created visible only when isTransparentAvailable() (create()
	// :1360-1369 — the SetLayeredWindowAttributes path). Tier-3 drop: macOS
	// has no per-dialog transparency (docs/PLATFORM_MAPPING.md).

	for (NSView *v in @[ leftGrp, rightGrp, colourGrp, fontGrp,
			     themeStatic, _themeCombo, langStatic, _langCombo,
			     styleStatic, _stylesScroll, _defExtStatic, _defExtEdit,
			     _plus2Static, _userExtStatic, _userExtEdit,
			     _styleInfoStatic, fgStatic, bgStatic, _fgColour, _bgColour,
			     _fontNameStatic, _fontNameCombo, _fontSizeStatic, _fontSizeCombo,
			     _boldCheck, _italicCheck, _underlineCheck,
			     _defKeywordsStatic, _defKeywordsScroll, _plusStatic,
			     _userKeywordsStatic, _userKeywordsScroll,
			     _globalChecks[0], _globalChecks[1], _globalChecks[2],
			     _globalChecks[3], _globalChecks[4], _globalChecks[5],
			     _globalChecks[6], _goToSettingsLink, _whatIsGlobalLink,
			     _saveCloseButton, _cancelButton ])
		[content addSubview:v];
}

// move2CtrlRight (:614-625): the swatch sits 5 DLU right of the static's
// right edge, vertically centred on it (the statics are 8 DLU = 12 pt tall).
- (NSRect)pickerFrameForStatic:(NSTextField *)staticText
{
	const NSRect st = staticText.frame;
	return NSMakeRect(NSMaxX(st) + kPickerGap,
			  st.origin.y + (st.size.height - kPickerSize) / 2,
			  kPickerSize, kPickerSize);
}

// ---- control builders ------------------------------------------------------

- (NSBox *)groupBoxAt:(NSRect)frame title:(nullable NSString *)title
{
	NSBox *box = [[NSBox alloc] initWithFrame:frame];
	[box setBoxType:NSBoxPrimary];
	if (title)
	{
		[box setTitle:title];
		[box setTitlePosition:NSAtTop];
	}
	else
		[box setTitlePosition:NSNoTitle];
	return box;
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

- (NSButton *)checkAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *chk = [[NSButton alloc] initWithFrame:frame];
	[chk setButtonType:NSButtonTypeSwitch];
	[chk setTitle:title];
	[chk setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[chk setTarget:self];
	[chk setAction:action];
	return chk;
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[btn setTarget:self];
	[btn setAction:action];
	return btn;
}

// URLCtrl stand-in (the rc's LTEXT links: hand cursor + underline + the blue
// link colour, NppDarkMode::onCtlColorDlgLinkText).
- (NSButton *)linkAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *link = [[NSButton alloc] initWithFrame:frame];
	[link setButtonType:NSButtonTypeMomentaryChange];
	[link setBordered:NO];
	[link setTitle:title];
	[link setAttributedTitle:[[NSAttributedString alloc]
		initWithString:title
			  attributes:@{ NSForegroundColorAttributeName: [NSColor linkColor],
				    NSFontAttributeName: [NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
				    NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle),
				    NSUnderlineColorAttributeName: [NSColor linkColor] }]];
	[link setTarget:self];
	[link setAction:action];
	return link;
}

- (NSTextField *)readOnlyFieldAt:(NSRect)frame
{
	NSTextField *tf = [[NSTextField alloc] initWithFrame:frame];
	[tf setEditable:NO];
	[tf setSelectable:YES];
	[tf setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	return tf;
}

- (NSTextField *)editableFieldAt:(NSRect)frame
{
	NSTextField *tf = [[NSTextField alloc] initWithFrame:frame];
	[tf setEditable:YES];
	[tf setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[tf setTarget:self];
	[tf setDelegate:self];
	return tf;
}

// EDITTEXT ... ES_MULTILINE | WS_VSCROLL — a text view in a scrolling frame.
- (NSScrollView *)keywordsScrollAt:(NSRect)frame readOnly:(BOOL)readOnly
			   view:(NSTextView * __strong *)outView
{
	NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
	NSTextView *tv = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)];
	[tv setMinSize:NSMakeSize(0, frame.size.height)];
	[tv setMaxSize:NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX)];
	[tv setVerticallyResizable:YES];
	[tv setHorizontallyResizable:NO];
	[tv setAutoresizingMask:NSViewNotSizable];
	[tv setTextContainerInset:NSMakeSize(2, 2)];
	[[tv textContainer] setWidthTracksTextView:YES];
	[[tv textContainer] setContainerSize:NSMakeSize(frame.size.width, CGFLOAT_MAX)];
	[tv setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[tv setEditable:!readOnly];
	[tv setSelectable:YES];
	[tv setRichText:NO];
	[scroll setDocumentView:tv];
	[scroll setHasVerticalScroller:YES];
	[scroll setBorderType:NSBezelBorder];
	if (readOnly)
		[scroll setBackgroundColor:[NSColor windowBackgroundColor]];
	if (!readOnly)
		[[NSNotificationCenter defaultCenter] addObserver:self
						       selector:@selector(userKeywordsChanged:)
						       name:NSTextDidChangeNotification
						       object:tv];
	*outView = tv;
	return scroll;
}

// LTEXT / RTEXT — non-editable labels (the reference's statics).
- (NSTextField *)labelAt:(NSRect)frame
		   title:(NSString *)title
	      alignment:(NSTextAlignment)alignment
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	[lbl setAlignment:alignment];
	[lbl setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[lbl setStringValue:title];
	return lbl;
}

- (NSTextField *)rightLabelAt:(NSRect)frame title:(NSString *)title
{
	return [self labelAt:frame title:title alignment:NSTextAlignmentRight];
}

// ---------------------------------------------------------------------------
// WM_INITDIALOG (:77-170) — the combo feeds + the first style feed
// ---------------------------------------------------------------------------

- (void)initDialog
{
	NppParameters& nppParamInst = NppParameters::getInstance();

	// The theme combo (_hSwitch2ThemeCombo, :93-114): every ThemeSwitcher
	// entry, the current one selected (the active theme file path matched
	// against the entry's path), "Default" as the fallback selection.
	_currentThemeIndex = -1;
	int defaultThemeIndex = 0;
	ThemeSwitcher& themeSwitcher = nppParamInst.getThemeSwitcher();
	for (size_t i = 0; i < themeSwitcher.size(); ++i)
	{
		std::pair<std::wstring, std::wstring>& themeInfo = themeSwitcher.getElementFromIndex(i);
		[_themeCombo addItemWithTitle:NSStringFromW(themeInfo.first)];
		const int j = (int)_themeCombo.numberOfItems - 1;
		if (themeInfo.second == nppParamInst.getNppGUI()._themeName)   // lstrcmp == 0
		{
			_currentThemeIndex = j;
			_themeName = themeInfo.second;
		}
		if (themeInfo.first == L"Default")
			defaultThemeIndex = j;
	}
	if (_currentThemeIndex == -1)
		_currentThemeIndex = defaultThemeIndex;
	[self selectThemeRow:_currentThemeIndex];

	// The font-size combo (:116-117) and the font-family combo (:119-124 —
	// CB_SETITEMDATA is the same string as the title in the port).
	for (size_t i = 0; i < sizeof(fontSizeStrs) / (3 * sizeof(wchar_t)); ++i)
		[_fontSizeCombo addItemWithTitle:NSStringFromW(fontSizeStrs[i])];

	const std::vector<std::wstring>& fontlist = nppParamInst.getFontList();
	for (size_t i = 0, len = fontlist.size(); i < len; ++i)
		[_fontNameCombo addItemWithTitle:NSStringFromW(fontlist[i])];

	// EnableWindow(IDOK, _isDirty) (:140) — IDD_STYLER_DLG has no OK button,
	// so the reference's call is a no-op on Windows too; Save && Close starts
	// disabled (:141).
	[_saveCloseButton setEnabled:NO];

	[self loadLangListFromNppParam];      // :143
	[self updateGlobalOverrideCtrls];     // :144
	[self setVisualFromStyleList];        // :145

	// _goToSettings.display(...) (:147-158) — the link is shown for the
	// styles that have a Preferences page; the jump itself is Phase 43.
	const std::pair<intptr_t, intptr_t> pageAndCtrlID = [self goToPreferencesSettings];
	[_goToSettingsLink setHidden:(pageAndCtrlID.first == -1)];
	[_whatIsGlobalLink setHidden:!([self getCurrentStylerRef]._styleDesc == "Global override")];

	// NppDarkMode::autoSubclassAndThemeChildControls (:164-165) -> the system
	// appearance (inherent). goToCenter (:167) runs in -display.
}

// CB_SETCURSEL without firing the action.
- (void)selectThemeRow:(int)index
{
	_suppressNotifications = YES;
	if (index >= 0 && index < (int)_themeCombo.numberOfItems)
		[_themeCombo selectItemAtIndex:index];
	_suppressNotifications = NO;
}

// ---------------------------------------------------------------------------
// loadLangListFromNppParam (:627-648) — the language combo feed
// ---------------------------------------------------------------------------

- (void)loadLangListFromNppParam
{
	NppParameters& nppParamInst = NppParameters::getInstance();
	_lsArray = nppParamInst.getLStylerArray();
	_globalStyles = nppParamInst.getGlobalStylers();

	_suppressNotifications = YES;
	[_langCombo removeAllItems];
	[_langCombo addItemWithTitle:@"Global Styles"];
	for (size_t i = 0, nb = _lsArray.getNbLexer(); i < nb; ++i)
		[_langCombo addItemWithTitle:NSStringFromW(_lsArray.getLexerDescFromIndex(i))];

	const int index2Begin = 0;
	[_langCombo selectItemAtIndex:index2Begin];
	_suppressNotifications = NO;

	[self setStyleListFromLexer:index2Begin];   // :647
}

// ---------------------------------------------------------------------------
// setStyleListFromLexer (:1002-1053) — the styles listbox feed
// ---------------------------------------------------------------------------

- (void)setStyleListFromLexer:(int)index
{
	_currentLexerIndex = index;

	_suppressNotifications = YES;
	[_styleItems removeAllObjects];

	if (index)
	{
		const wchar_t* langName = _lsArray.getLexerNameFromIndex(static_cast<size_t>(index) - 1);
		const wchar_t* ext = NppParameters::getInstance().getLangExtFromName(langName);
		const wchar_t* userExt = (_lsArray.getLexerStylerByName(langName))->getLexerUserExt();

		if (ext)
			[_defExtEdit setStringValue:NSStringFromW(ext)];

		// WM_SETTEXT fires EN_CHANGE on Windows, which would mark the dialog
		// dirty; the reference saves/restores the flags around it
		// (:1019-1036). Cocoa stays silent under _suppressNotifications, but
		// the save/restore is kept verbatim so the Save && Close enable
		// matrix (:1036) is identical.
		const bool isDirty = _isDirty;
		const bool isThemeDirty = _isThemeDirty;

		if (WFromNSString([_userExtEdit stringValue]) != userExt)
			[_userExtEdit setStringValue:NSStringFromW(userExt)];

		_isDirty = isDirty;
		_isThemeDirty = isThemeDirty;
		[_saveCloseButton setEnabled:(isDirty || isThemeDirty)];
	}

	// The ext row belongs to a language only (:1038-1042).
	const BOOL hide = (index == 0);
	[_defExtStatic setHidden:hide];
	[_defExtEdit setHidden:hide];
	[_userExtStatic setHidden:hide];
	[_userExtEdit setHidden:hide];
	[_plus2Static setHidden:hide];

	const NppStyleArray& lexerStyler = index
		? static_cast<const NppStyleArray &>(_lsArray.getLexerFromIndex(static_cast<size_t>(index) - 1))
		: static_cast<const NppStyleArray &>(_globalStyles);

	for (const auto& style : lexerStyler)
		[_styleItems addObject:NSStringFromA(style._styleDesc)];
	[_stylesList reloadData];
	if (_styleItems.count > 0)
		[_stylesList selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
	_suppressNotifications = NO;

	[self setVisualFromStyleList];    // :1052
}

// ---------------------------------------------------------------------------
// setVisualFromStyleList (:1198-1353) — every control follows the selection
// ---------------------------------------------------------------------------

- (void)setVisualFromStyleList
{
	[self showGlobalOverrideCtrls:NO];

	NppStyle& style = [self getCurrentStyler];

	// Global override style (:1205-1208)
	if (style._styleDesc == "Global override")
		[self showGlobalOverrideCtrls:YES];

	const std::pair<intptr_t, intptr_t> pageAndCtrlID = [self goToPreferencesSettings];
	[_goToSettingsLink setHidden:(pageAndCtrlID.first == -1)];

	// The "Language: Style" info line (:1216-1242).
	NSString *lang = [_langCombo titleOfSelectedItem];
	if (!lang)
		return;

	std::wstring styleName;
	static constexpr size_t styleNameLen = 64;
	if (![self getStyleName:styleName limit:styleNameLen])
		return;
	[_styleInfoStatic setStringValue:[NSString stringWithFormat:@"%@: %@", lang, NSStringFromW(styleName)]];

	// The two colours (:1244-1272). The reference sets the swatch colour,
	// then the EnableWindow gate — same order here (a disabled ColourPicker
	// paints the dialog background, ColourPicker.cpp:194-202).
	bool isEnable = false;
	if (hasColourSlot(style._fgColor))
	{
		[_fgColour setColour:style._fgColor];
		[_fgColour setIsEnabled:(style._colorStyle & COLORSTYLE_FOREGROUND) != 0];
		isEnable = true;
	}

	// "Selected text colour" is disabled unless enableSelectFgColor.xml
	// unlocked the single foreground (:1253-1260).
	if (style._styleDesc == "Selected text colour")
	{
		isEnable = false;
		if (nppSharedSvp()._selectedTextForegroundSingleColor)
			isEnable = true;
	}
	[_fgColour setWindowEnabled:isEnable ? YES : NO];
	[self tintStatic:_fgStatic enabled:isEnable];

	isEnable = false;
	if (hasColourSlot(style._bgColor))
	{
		[_bgColour setColour:style._bgColor];
		[_bgColour setIsEnabled:(style._colorStyle & COLORSTYLE_BACKGROUND) != 0];
		isEnable = true;
	}
	[_bgColour setWindowEnabled:isEnable ? YES : NO];
	[self tintStatic:_bgStatic enabled:isEnable];

	// Font name (:1274-1286) — CB_FINDSTRING is a prefix search from index 1;
	// the port matches the exact family (the feed is the family list itself).
	int iFontName = 0;
	if (!style._fontName.empty())
	{
		NSString *fn = NSStringFromA(style._fontName);
		const NSInteger found = [_fontNameCombo indexOfItemWithTitle:fn];
		iFontName = (found == -1) ? 0 : (int)found;
	}
	_suppressNotifications = YES;
	[_fontNameCombo selectItemAtIndex:iFontName];
	_suppressNotifications = NO;
	[_fontNameCombo setEnabled:style._isFontEnabled];
	[self tintStatic:_fontNameStatic enabled:!style._fontName.empty()];

	// Font size (:1288-1300) — only 2-digit sizes are listed.
	int iFontSize = 0;
	if (style._fontSize != STYLE_NOT_USED && style._fontSize < 100)
	{
		NSString *fs = [NSString stringWithFormat:@"%d", style._fontSize];
		const NSInteger found = [_fontSizeCombo indexOfItemWithTitle:fs];
		iFontSize = (found == -1) ? 0 : (int)found;
	}
	_suppressNotifications = YES;
	[_fontSizeCombo selectItemAtIndex:iFontSize];
	_suppressNotifications = NO;
	[_fontSizeCombo setEnabled:style._isFontEnabled];
	[self tintStatic:_fontSizeStatic enabled:(style._fontSize != STYLE_NOT_USED && style._fontSize < 100)];

	// Bold / italic / underline (:1302-1319).
	if (style._fontStyle != STYLE_NOT_USED)
	{
		[_boldCheck setState:(style._fontStyle & FONTSTYLE_BOLD) ? NSControlStateValueOn : NSControlStateValueOff];
		[_italicCheck setState:(style._fontStyle & FONTSTYLE_ITALIC) ? NSControlStateValueOn : NSControlStateValueOff];
		[_underlineCheck setState:(style._fontStyle & FONTSTYLE_UNDERLINE) ? NSControlStateValueOn : NSControlStateValueOff];
	}
	else    // STYLE_NOT_USED : reset them all
	{
		[_boldCheck setState:NSControlStateValueOff];
		[_italicCheck setState:NSControlStateValueOff];
		[_underlineCheck setState:NSControlStateValueOff];
	}
	[self enableFontStyle:style._isFontEnabled];

	// The keywords block (:1322-1350) — shown for styles with a keyword class.
	bool shouldBeDisplayed = style._keywordClass != STYLE_NOT_USED;
	if (shouldBeDisplayed)
	{
		NppLexerStyler& lexerStyler = _lsArray.getLexerFromIndex(static_cast<size_t>(_currentLexerIndex) - 1);

		NppParameters& nppParams = NppParameters::getInstance();
		LangType lType = nppParams.getLangIDFromStr(lexerStyler.getLexerName());
		const char* kws = nppParams.getWordList(lType, style._keywordClass);
		if (!kws)
			kws = "";

		_suppressNotifications = YES;
		[_defKeywordsView setString:[NSString stringWithUTF8String:kws]];
		[_userKeywordsView setString:[NSString stringWithUTF8String:style._keywords.c_str()]];
		_suppressNotifications = NO;
	}

	const BOOL hidden = shouldBeDisplayed ? NO : YES;
	[_defKeywordsScroll setHidden:hidden];
	[_userKeywordsScroll setHidden:hidden];
	[_defKeywordsStatic setHidden:hidden];
	[_userKeywordsStatic setHidden:hidden];
	[_plusStatic setHidden:hidden];

	[self redraw];
}

// redraw (:1411-1417) — the swatches + the info line.
- (void)redraw
{
	[_fgColour setNeedsDisplay:YES];
	[_bgColour setNeedsDisplay:YES];
	[_styleInfoStatic setNeedsDisplay:YES];
}

// WM_CTLCOLORSTATIC (:201-232) — the reference tints the four labels instead
// of disabling them (the blurry-text workaround), so the enable state shows
// through the text colour.
- (void)tintStatic:(NSTextField *)staticText enabled:(BOOL)enabled
{
	[staticText setTextColor:enabled ? [NSColor labelColor] : [NSColor disabledControlTextColor]];
}

// ---------------------------------------------------------------------------
// The Global-override block (:61-71, :1490-1505)
// ---------------------------------------------------------------------------

- (void)updateGlobalOverrideCtrls
{
	const NppGlobalOverride& gOverride = NppParameters::getInstance().getGlobalOverrideStyle();
	_globalChecks[0].state = gOverride.enableFg ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[1].state = gOverride.enableBg ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[2].state = gOverride.enableFont ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[3].state = gOverride.enableFontSize ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[4].state = gOverride.enableBold ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[5].state = gOverride.enableItalic ? NSControlStateValueOn : NSControlStateValueOff;
	_globalChecks[6].state = gOverride.enableUnderLine ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)showGlobalOverrideCtrls:(BOOL)show
{
	if (show)
		[self updateGlobalOverrideCtrls];
	for (int i = 0; i < 7; ++i)
		[_globalChecks[i] setHidden:!show];
	// IDC_GLOBAL_WHATISGLOBALOVERRIDE_LINK (:1503)
	[_whatIsGlobalLink setHidden:!show];
	_isShownGOCtrls = show ? true : false;
}

- (void)enableFontStyle:(BOOL)isEnable
{
	[_boldCheck setEnabled:isEnable];
	[_italicCheck setEnabled:isEnable];
	[_underlineCheck setEnabled:isEnable];
}

// ---------------------------------------------------------------------------
// getCurrentStyler / getStyleName (:1452-1473, :657-672)
// ---------------------------------------------------------------------------

- (NppStyle &)getCurrentStyler
{
	int styleIndex = (int)[_stylesList selectedRow];
	if (styleIndex == -1)         // LB_ERR
		styleIndex = 0;

	try {
		if (_currentLexerIndex == 0)
			return _globalStyles.getStyler((size_t)styleIndex);
		NppLexerStyler& lexerStyler = _lsArray.getLexerFromIndex(static_cast<size_t>(_currentLexerIndex) - 1);
		return lexerStyler.getStyler((size_t)styleIndex);
	}
	catch (...) {
		return _globalStyles.getStyler(0);
	}
}

// The same accessor for the read-only call sites (setVisualFromStyleList's
// "Go to settings" probe and goToPreferencesSettings).
- (NppStyle &)getCurrentStylerConst
{
	return [self getCurrentStyler];
}

- (NppStyle &)getCurrentStylerRef
{
	return [self getCurrentStyler];
}

- (BOOL)getStyleName:(std::wstring &)styleName
	       limit:(size_t)styleNameLenLimit
{
	const NSInteger i = [_stylesList selectedRow];
	if (i < 0 || (size_t)i >= _styleItems.count)
		return false;

	const std::wstring text = WFromNSString(_styleItems[(size_t)i]);
	if (text.length() > styleNameLenLimit)
		return false;

	styleName = text;
	return true;
}

- (BOOL)getStyleName:(std::wstring &)styleName
{
	return [self getStyleName:styleName limit:128];
}

// ---------------------------------------------------------------------------
// The style-name classifiers (:674-804)
// ---------------------------------------------------------------------------

- (int)applicationInfo
{
	std::wstring styleName;
	if (![self getStyleName:styleName])
		return kNoVisualChange;

	if (styleName == L"Default Style")
		return (kGeneralChange | kThemeChange);

	if ((styleName == L"Mark Style 1")
		|| (styleName == L"Mark Style 2")
		|| (styleName == L"Mark Style 3")
		|| (styleName == L"Mark Style 4")
		|| (styleName == L"Mark Style 5")
		|| (styleName == TABBAR_INDIVIDUALCOLOR_1)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_2)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_3)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_4)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_5)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_DM_1)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_DM_2)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_DM_3)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_DM_4)
		|| (styleName == TABBAR_INDIVIDUALCOLOR_DM_5))
	{
		return (kGeneralChange | kColorChange4Menu);
	}
	return kGeneralChange;
}

// TabBar.h:138 tabColourIndex values (NppTabColourIndex), returned as ints so
// the -1 "not a tab colour style" sentinel reads like the reference.
- (int)whichTabColourIndex
{
	std::wstring styleName;
	if (![self getStyleName:styleName])
		return -1;

	if (styleName == TABBAR_ACTIVEFOCUSEDINDCATOR)
		return NppTabColourActiveFocusedTop;
	if (styleName == TABBAR_ACTIVEUNFOCUSEDINDCATOR)
		return NppTabColourActiveUnfocusedTop;
	if (styleName == TABBAR_ACTIVETEXT)
		return NppTabColourActiveText;
	if (styleName == TABBAR_INACTIVETEXT)
		return NppTabColourInactiveText;
	return -1;
}

// TabBar.h:142 individualTabColourId (id0..id9) — the ten "Tab color N"
// (light) + "Tab color dark mode N" styles.
- (int)whichIndividualTabColourId
{
	std::wstring styleName;
	if (![self getStyleName:styleName])
		return -1;

	if (styleName == TABBAR_INDIVIDUALCOLOR_1)
		return 0;
	if (styleName == TABBAR_INDIVIDUALCOLOR_2)
		return 1;
	if (styleName == TABBAR_INDIVIDUALCOLOR_3)
		return 2;
	if (styleName == TABBAR_INDIVIDUALCOLOR_4)
		return 3;
	if (styleName == TABBAR_INDIVIDUALCOLOR_5)
		return 4;

	if (styleName == TABBAR_INDIVIDUALCOLOR_DM_1)
		return 5;
	if (styleName == TABBAR_INDIVIDUALCOLOR_DM_2)
		return 6;
	if (styleName == TABBAR_INDIVIDUALCOLOR_DM_3)
		return 7;
	if (styleName == TABBAR_INDIVIDUALCOLOR_DM_4)
		return 8;
	if (styleName == TABBAR_INDIVIDUALCOLOR_DM_5)
		return 9;

	return -1;
}

- (int)whichFindDlgStatusMsgColourIndex
{
	std::wstring styleName;
	if (![self getStyleName:styleName])
		return -1;

	if (styleName == FINDDLG_STAUSNOTFOUND_COLOR)
		return 0;     // id0
	if (styleName == FINDDLG_STAUSMESSAGE_COLOR)
		return 1;     // id1
	if (styleName == FINDDLG_STAUSREACHED_COLOR)
		return 2;     // id2
	return -1;
}

- (BOOL)isDocumentMapStyle
{
	std::wstring styleName;
	return [self getStyleName:styleName] && (styleName == VIEWZONE_DOCUMENTMAP);
}

// ---------------------------------------------------------------------------
// The field writers (:806-912)
// ---------------------------------------------------------------------------

- (void)updateColour:(BOOL)which
{
	NppStyle& style = [self getCurrentStyler];
	if (which == kFgColour)
	{
		style._fgColor = [_fgColour colour];
		if ([_fgColour isEnabled])
			style._colorStyle |= COLORSTYLE_FOREGROUND;
		else
			style._colorStyle &= ~COLORSTYLE_FOREGROUND;
	}
	else    // kBgColour
	{
		style._bgColor = [_bgColour colour];
		if ([_bgColour isEnabled])
			style._colorStyle |= COLORSTYLE_BACKGROUND;
		else
			style._colorStyle &= ~COLORSTYLE_BACKGROUND;
	}
}

- (void)updateFontSize
{
	NppStyle& style = [self getCurrentStyler];
	const NSInteger iFontSizeSel = [_fontSizeCombo indexOfSelectedItem];

	if (iFontSizeSel != 0)
	{
		const std::wstring intStr = WFromNSString([_fontSizeCombo titleOfSelectedItem]);
		if (intStr.length() >= 3)
			return;

		if (intStr.empty())
			style._fontSize = STYLE_NOT_USED;
		else
		{
			wchar_t *finStr = nullptr;
			style._fontSize = (int)std::wcstol(intStr.c_str(), &finStr, 10);
			if (*finStr != '\0')
				style._fontSize = STYLE_NOT_USED;
		}
	}
	else
		style._fontSize = 0;
}

- (void)updateExtension
{
	// NB_MAX 256 (=:859-861) — the Cocoa field is unbounded, the styler keeps
	// the whole string like the reference's buffer-limited read.
	_lsArray.getLexerFromIndex(static_cast<size_t>(_currentLexerIndex) - 1)
		.setLexerUserExt(WFromNSString([_userExtEdit stringValue]).c_str());
}

- (void)updateUserKeywords
{
	NppStyle& style = [self getCurrentStyler];
	style._keywords = wstring2string(WFromNSString([_userKeywordsView string]));
}

- (void)updateFontName
{
	NppStyle& style = [self getCurrentStyler];
	NSString *fn = [_fontNameCombo titleOfSelectedItem];
	if (fn)
		style._fontName = wstring2string(WFromNSString(fn));
}

- (void)updateFontStyleStatus:(NppFontStyleType)whichStyle
{
	NppStyle& style = [self getCurrentStyler];
	if (style._fontStyle == STYLE_NOT_USED)
		style._fontStyle = FONTSTYLE_NONE;

	int fontStyle = FONTSTYLE_UNDERLINE;
	NSButton *hCheck = _underlineCheck;

	if (whichStyle == NppBoldStatus)
	{
		fontStyle = FONTSTYLE_BOLD;
		hCheck = _boldCheck;
	}
	if (whichStyle == NppItalicStatus)
	{
		fontStyle = FONTSTYLE_ITALIC;
		hCheck = _italicCheck;
	}

	if (hCheck.state != NSControlStateValueMixed)    // BST_INDETERMINATE
	{
		if (hCheck.state == NSControlStateValueOn)
			style._fontStyle |= fontStyle;
		else
			style._fontStyle &= ~fontStyle;
	}
}

// ---------------------------------------------------------------------------
// CPN_COLOURPICKED (:531-596) — the swatch callbacks
// ---------------------------------------------------------------------------

- (void)colourPicked:(NppColourPicker *)picker colour:(COLORREF)colour
{
	(void)colour;   // the pickers hold the picked colour; updateColour reads it

	const int applicationInfo = [self applicationInfo];
	const int tabColourIndex = [self whichTabColourIndex];

	if (picker == _fgColour)
	{
		[self updateColour:kFgColour];
		[self notifyDataModified];

		if (tabColourIndex != -1)
		{
			[NppTabBarView setColour:[_fgColour colour]
				forIndex:(NppTabColourIndex)tabColourIndex];
		}
		else
		{
			const int findDlgStatusMsgIndex = [self whichFindDlgStatusMsgColourIndex];
			if (findDlgStatusMsgIndex != -1)
			{
				NppParameters& nppParamInst = NppParameters::getInstance();
				nppParamInst.setFindDlgStatusMsgIndexColor([_fgColour colour], findDlgStatusMsgIndex);
			}
			else if ([self isDocumentMapStyle])
			{
				// ViewZoneDlg::setColour(focus) — the Document map panel is
				// not ported yet (Phase 60s); Tier-3 documented drop.
			}
		}
		[self apply:applicationInfo];
		return;
	}

	if (picker == _bgColour)
	{
		[self updateColour:kBgColour];
		[self notifyDataModified];

		if (tabColourIndex != -1)
		{
			int idx = tabColourIndex == NppTabColourInactiveText ? NppTabColourInactiveBg : tabColourIndex;
			[NppTabBarView setColour:[_bgColour colour] forIndex:(NppTabColourIndex)idx];
		}
		else if ([self isDocumentMapStyle])
		{
			// ViewZoneDlg::setColour(frost) — see above.
		}
		else
		{
			int colourIndex = [self whichIndividualTabColourId];
			if (colourIndex != -1)
			{
				if (colourIndex >= 5)     // individualTabColourId::id5
					colourIndex -= 5;

				NppParameters& nppParamInst = NppParameters::getInstance();
				nppParamInst.setIndividualTabColor([_bgColour colour], colourIndex,
					NppDarkMode::isEnabled());
			}
		}
		[self apply:applicationInfo];
	}
}

// ---------------------------------------------------------------------------
// Control notifications (WM_COMMAND CBN_/LBN_/EN_ + BN_)
// ---------------------------------------------------------------------------

- (void)themeComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	if (_suppressNotifications)
		return;
	[self applyCurrentSelectedThemeAndUpdateUI];    // :524-526
}

- (void)langComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	if (_suppressNotifications)
		return;
	const int i = (int)[sender indexOfSelectedItem];
	if (i != -1)    // LB_ERR
	{
		const bool prevThemeState = _isThemeDirty;
		[self setStyleListFromLexer:i];
		_isThemeDirty = prevThemeState;   // :514/516 — a language switch is not a theme edit
	}
}

- (void)fontNameChanged:(NSPopUpButton *)sender
{
	(void)sender;
	if (_suppressNotifications)
		return;
	[self updateFontName];          // :499-503
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

- (void)fontSizeChanged:(NSPopUpButton *)sender
{
	(void)sender;
	if (_suppressNotifications)
		return;
	[self updateFontSize];          // :504-508
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

- (void)boldClicked:(NSButton *)sender
{
	(void)sender;
	[self updateFontStyleStatus:NppBoldStatus];     // :311-315
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

- (void)italicClicked:(NSButton *)sender
{
	(void)sender;
	[self updateFontStyleStatus:NppItalicStatus];   // :317-321
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

- (void)underlineClicked:(NSButton *)sender
{
	(void)sender;
	[self updateFontStyleStatus:NppUnderlineStatus];    // :323-327
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

// The seven IDC_GLOBAL_*_CHECK handlers (:432-490) — one per field.
- (void)globalCheckClicked:(NSButton *)sender
{
	NppGlobalOverride& gOverride = NppParameters::getInstance().getGlobalOverrideStyle();
	const BOOL on = (sender.state == NSControlStateValueOn);

	switch (sender.tag)
	{
		case 0: gOverride.enableFg = on; break;
		case 1: gOverride.enableBg = on; break;
		case 2: gOverride.enableFont = on; break;
		case 3: gOverride.enableFontSize = on; break;
		case 4: gOverride.enableBold = on; break;
		case 5: gOverride.enableItalic = on; break;
		case 6: gOverride.enableUnderLine = on; break;
		default: return;
	}
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

// EN_CHANGE on IDC_USER_EXT_EDIT (:298-304).
- (void)controlTextDidChange:(NSNotification *)notification
{
	if (_suppressNotifications)
		return;
	if (notification.object != _userExtEdit)
		return;
	[self updateExtension];
	[self notifyDataModified];
	[self apply:kNoVisualChange];
}

// EN_CHANGE on IDC_USER_KEYWORDS_EDIT (:291-297).
- (void)userKeywordsChanged:(NSNotification *)notification
{
	(void)notification;
	if (_suppressNotifications)
		return;
	[self updateUserKeywords];
	[self notifyDataModified];
	[self apply:kGeneralChange];
}

// IDC_GLOBAL_GOTOSETTINGS_LINK (:329-336) — NPPM_INTERNAL_LAUNCHPREFERENCES.
// The reference only sends when the current style has a page (first != -1), and
// the handler (NppBigSwitch.cpp:3711-3719) is command(IDM_SETTING_PREFERENCE)
// followed by _preference.goToSection(wParam, lParam). Phase 51: the link is
// shown/hidden by goToPreferencesSettings exactly like _goToSettings.display, and
// the jump is live. The control id is the reference's (preference_rc.h), so a
// page that has no control yet — the phases 52-54 bodies — resolves to nothing,
// which is the reference's SetFocus(NULL) + failed-tip path.
- (void)goToSettingsClicked:(NSButton *)sender
{
	(void)sender;
	const std::pair<intptr_t, intptr_t> pageAndCtrlID = [self goToPreferencesSettings];
	if (pageAndCtrlID.first == -1 || !_dispatcher)
		return;

	[_dispatcher command:IDM_SETTING_PREFERENCE];
	[[_dispatcher preferenceDialog] goToSection:pageAndCtrlID.first
	                                   ctrlID:pageAndCtrlID.second];
}

// The "What is Global override?" link is a tooltip-only URLCtrl (:152-162);
// the tooltip is attached to the control in buildControls.
- (void)whatIsGlobalOverrideClicked:(NSButton *)sender
{
	(void)sender;
}

// ---------------------------------------------------------------------------
// The Styles listbox (data source + LBN_SELCHANGE)
// ---------------------------------------------------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	(void)tableView;
	return (NSInteger)_styleItems.count;
}

- (NSView *)tableView:(NSTableView *)tableView
   viewForTableColumn:(NSTableColumn *)tableColumn
		   row:(NSInteger)row
{
	(void)tableColumn;
	NSTextField *cell = [tableView makeViewWithIdentifier:@"NppStyleCell" owner:self];
	if (!cell)
	{
		cell = [[NSTextField alloc] initWithFrame:NSZeroRect];
		[cell setIdentifier:@"NppStyleCell"];
		[cell setBordered:NO];
		[cell setDrawsBackground:NO];
		[cell setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	}
	[cell setStringValue:_styleItems[(size_t)row]];
	return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	if (_suppressNotifications)
		return;
	if (notification.object != _stylesList)
		return;
	[self setVisualFromStyleList];      // LBN_SELCHANGE (:520-522)
}

// ---------------------------------------------------------------------------
// goToPreferencesSettings (:1056-1182) — the "Go to settings" link target
// ---------------------------------------------------------------------------

// The page ids are the reference's preferencesSectionPage enum and the
// control ids its preference_rc.h #defines (verbatim numbers, so the Phase-43
// Preferences dialog can share them and the jump needs no translation).
- (std::pair<intptr_t, intptr_t>)goToPreferencesSettings
{
	enum preferencesSectionPage {
		general = 0,
		toolbar,
		tabbar,
		edit1,
		edit2,
		darkMode,
		margins,
		newDocument,
		defaultDirectory,
		recentFileHistory,
		fileAssociation,
		language,
		indentation,
		highlighting,
		print,
		searching,
		backup,
		autoCompletion,
		multiInstance,
		delimiter,
		performance,
		cloudAndLink,
		searchEngine,
		misc
	};

	std::pair<intptr_t, intptr_t> result;
	result.first = -1;      // Page
	result.second = -1;     // Control

	const std::string &desc = [self getCurrentStylerConst]._styleDesc;
	const std::wstring styleDesc = string2wstring(desc);

	if (styleDesc == L"Current line background colour")
	{
		result.first = edit1;
		result.second = 6653;       // IDC_RADIO_CLM_HILITE (preference_rc.h:379)
	}
	else if (styleDesc == L"Multi-edit carets color" || styleDesc == L"Multi-selected text color")
	{
		result.first = edit2;
		result.second = 6522;       // IDC_CHECK_MULTISELECTION (preference_rc.h:354)
	}
	else if (styleDesc == L"Caret colour")
	{
		result.first = edit1;
		result.second = 6216;       // IDC_CARETSETTING_STATIC (preference_rc.h:141)
	}
	else if (styleDesc == L"Edge colour")
	{
		result.first = margins;
		result.second = 6238;       // IDC_COLUMNPOS_EDIT (preference_rc.h:167)
	}
	else if (styleDesc == L"Line number margin")
	{
		result.first = margins;
		result.second = 6206;       // IDC_CHECK_LINENUMBERMARGE (preference_rc.h:128)
	}
	else if (styleDesc == L"Bookmark margin")
	{
		result.first = margins;
		result.second = 6207;       // IDC_CHECK_BOOKMARKMARGE (preference_rc.h:129)
	}
	else if (styleDesc == L"Change History margin" || styleDesc == L"Change History modified"
		|| styleDesc == L"Change History revert modified" || styleDesc == L"Change History revert origin"
		|| styleDesc == L"Change History saved")
	{
		result.first = margins;
		result.second = 6295;       // IDC_GB_CHANGHISTORY (preference_rc.h:234)
	}
	else if (styleDesc == L"Fold" || styleDesc == L"Fold active" || styleDesc == L"Fold margin")
	{
		result.first = margins;
		result.second = 6201;       // IDC_FMS_GB_STATIC (preference_rc.h:122)
	}
	else if (styleDesc == L"Smart Highlighting")
	{
		result.first = highlighting;
		result.second = 6326;       // IDC_CHECK_ENABLSMARTHILITE (preference_rc.h:262)
	}
	else if (styleDesc == L"Tags match highlighting")
	{
		result.first = highlighting;
		result.second = 6327;       // IDC_CHECK_ENABLTAGSMATCHHILITE (:263)
	}
	else if (styleDesc == L"Tags attribute")
	{
		result.first = highlighting;
		result.second = 6328;       // IDC_CHECK_ENABLTAGATTRHILITE (:264)
	}
	else if (styleDesc == L"Mark Style 1" || styleDesc == L"Mark Style 2" || styleDesc == L"Mark Style 3"
		|| styleDesc == L"Mark Style 4" || styleDesc == L"Mark Style 5")
	{
		result.first = highlighting;
		result.second = 6351;       // IDC_MARKALL_STATIC (preference_rc.h:284)
	}
	else if (styleDesc == L"URL hovered")
	{
		result.first = cloudAndLink;
		result.second = 6319;       // IDC_CHECK_CLICKABLELINK_ENABLE (preference_rc.h:255)
	}
	else if (styleDesc == L"EOL custom color")
	{
		result.first = edit2;
		result.second = 6250;       // IDC_CHECK_WITHCUSTOMCOLOR_CRLF (preference_rc.h:182)
	}
	else if (styleDesc == L"Active tab focused indicator" || styleDesc == L"Active tab unfocused indicator")
	{
		result.first = tabbar;
		result.second = 6110;       // IDC_CHECK_ORANGE (preference_rc.h:55)
	}
	else if (styleDesc == L"Inactive tabs")
	{
		result.first = tabbar;
		result.second = 6109;       // IDC_CHECK_DRAWINACTIVE (preference_rc.h:54)
	}
	else if (styleDesc == g_npcStyleName)
	{
		result.first = edit2;
		result.second = 6256;       // IDC_CHECK_NPC_COLOR (preference_rc.h:189)
	}

	return result;
}

// ---------------------------------------------------------------------------
// Theme switching (:914-970) — the ThemeSwitcher chapter's core
// ---------------------------------------------------------------------------

- (void)switchToTheme
{
	const NSInteger iSel = [_themeCombo indexOfSelectedItem];

	std::wstring prevThemeName(_themeName);
	_themeName.clear();

	NppParameters& nppParamInst = NppParameters::getInstance();
	ThemeSwitcher& themeSwitcher = nppParamInst.getThemeSwitcher();
	std::pair<std::wstring, std::wstring>& themeInfo =
		themeSwitcher.getElementFromIndex((size_t)(iSel < 0 ? 0 : iSel));
	_themeName = themeInfo.second;

	// The unsaved-theme warning (:926-942) — "Unsaved changes are about to be
	// discarded!…", $STR_REPLACE$ = the previous theme's file name.
	if (_isThemeDirty)
	{
		std::wstring themeFileName(prevThemeName);
		const size_t slash = themeFileName.find_last_of(L"\\/");
		if (slash != std::wstring::npos)
			themeFileName = themeFileName.substr(slash + 1);   // PathStripPath
		const size_t dot = themeFileName.find_last_of(L'.');
		if (dot != std::wstring::npos)
			themeFileName = themeFileName.substr(0, dot);      // PathRemoveExtension

		const NSAlert *alert = [self _unsavedThemeAlertForFile:themeFileName];
		const NSModalResponse answer = [alert runModal];
		if (answer == NSAlertFirstButtonReturn)    // IDYES
			nppParamInst.writeStyles(_lsArray, _globalStyles);
	}

	// The live swap (:943-946): reload the styler document, then re-feed both
	// lists from the new theme. _restoreInvalid tells Cancel that the live
	// tables (not the dialog's copies) are the ones to roll back.
	nppParamInst.reloadStylers(_themeName.c_str());

	[self loadLangListFromNppParam];
	_restoreInvalid = true;
}

// NativeLangSpeaker::messageBox("SwitchUnsavedThemeWarning", …, MB_ICONWARNING
// | MB_YESNO) (:933-939) — the same text, the same $STR_REPLACE$ substitution.
- (NSAlert *)_unsavedThemeAlertForFile:(const std::wstring &)themeFileName
{
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setAlertStyle:NSAlertStyleWarning];
	[alert setMessageText:[NSString stringWithFormat:@"Unsaved changes are about to be discarded!\nSave your changes before switching themes in '%s.xml'?",
		wstring2string(themeFileName).c_str()]];
	[alert setInformativeText:@""];
	[alert addButtonWithTitle:@"Yes"];
	[alert addButtonWithTitle:@"No"];
	return alert;
}

- (void)applyCurrentSelectedThemeAndUpdateUI
{
	[self switchToTheme];           // :950-957
	[self setVisualFromStyleList];
	[self notifyDataModified];
	_isThemeDirty = false;
	[self apply:(kGeneralChange | kThemeChange)];
}

- (BOOL)selectThemeByName:(const wchar_t *)themeName
{
	// CB_FINDSTRING from index 1 (:961) — a case-insensitive prefix search on
	// Windows; the port matches the exact theme label.
	const NSInteger iTheme = [_themeCombo indexOfItemWithTitle:NSStringFromW(themeName)];
	if (iTheme == -1)               // CB_ERR
		return false;

	[self selectThemeRow:(int)iTheme];
	[self applyCurrentSelectedThemeAndUpdateUI];
	return true;
}

// goToSection (:972-1000) — "Language:Style" (NPPM_INTERNAL_CRLFLAUNCHSTYLECONF
// and friends use it; the port's callers come with the Preferences chapter).
- (BOOL)goToSection:(const wchar_t *)sectionNames
{
	if (!sectionNames || !sectionNames[0])
		return false;

	const std::vector<std::wstring> sections = nppTokenizeString(std::wstring(sectionNames), ':');
	if (sections.size() == 0 || sections.size() >= 3)
		return false;

	const NSInteger lang = [_langCombo indexOfItemWithTitle:NSStringFromW(sections[0])];
	if (lang == -1)                 // LB_ERR
		return false;
	_suppressNotifications = YES;
	[_langCombo selectItemAtIndex:lang];
	_suppressNotifications = NO;
	[self setStyleListFromLexer:(int)lang];

	if (sections.size() == 1)
		return true;

	// The style row: CB_FINDSTRING-style search over the list items.
	NSString *want = NSStringFromW(sections[1]);
	const NSUInteger styleIdx = [_styleItems indexOfObject:want];
	if (styleIdx == NSNotFound)
		return false;
	_suppressNotifications = YES;
	[_stylesList selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSInteger)styleIdx] byExtendingSelection:NO];
	_suppressNotifications = NO;
	[self setVisualFromStyleList];

	// grabFocus() (:997) — the dialog keeps the key window; focus the list.
	[_window makeFirstResponder:_stylesList];
	return true;
}

// ---------------------------------------------------------------------------
// apply / notifyDataModified / the cancel-and-restore pair
// ---------------------------------------------------------------------------

// :1425-1442 — push the dialog's copies into the live tables, then tell the
// world (WM_UPDATESCINTILLAS / WM_UPDATEMAINMENUBITMAPS).
- (void)apply:(int)applicationInfo
{
	NppParameters& nppParam = NppParameters::getInstance();

	NppLexerStylerArray& lsa = nppParam.getLStylerArray();
	lsa = _lsArray;

	NppStyleArray& globalStyles = nppParam.getGlobalStylers();
	globalStyles = _globalStyles;

	if ((applicationInfo & kThemeChange) != 0)
		_isThemeChanged = true;

	if (applicationInfo & kGeneralChange || applicationInfo & kThemeChange)
		[_dispatcher updateScintillasThemeChange:((applicationInfo & kThemeChange) != 0)];
	if (applicationInfo & kColorChange4Menu)
		[_dispatcher setupColorSampleBitmapsOnMainMenuItems];

	// ::EnableWindow(GetDlgItem(IDOK), FALSE) (:1441) — no IDOK in the rc.
}

- (void)notifyDataModified
{
	_isDirty = true;                // :1482-1488
	_isThemeDirty = true;
	[_saveCloseButton setEnabled:YES];
}

// prepare2Cancel (:1404-1409) — snapshot what Cancel restores to.
- (void)prepare2Cancel
{
	_styles2restored = NppParameters::getInstance().getLStylerArray();
	_gstyles2restored = NppParameters::getInstance().getGlobalStylers();
	_gOverride2restored = NppParameters::getInstance().getGlobalOverrideStyle();
}

- (void)restoreGlobalOverrideValues
{
	NppParameters::getInstance().getGlobalOverrideStyle() = _gOverride2restored;   // :1419-1423
}

// IDCANCEL (:338-380) — roll the live tables back, refresh everything, hide.
- (void)cancelClicked:(id)sender
{
	(void)sender;

	if (_isDirty)
	{
		NppParameters& nppParamInst = NppParameters::getInstance();
		if (_restoreInvalid)
		{
			// A theme was loaded mid-session: re-read the file the live
			// tables came from, then take the copies from it.
			const std::wstring str(nppParamInst.getNppGUI()._themeName);
			nppParamInst.reloadStylers(str.c_str());
			[self loadLangListFromNppParam];
		}

		NppLexerStylerArray& lsArray = nppParamInst.getLStylerArray();
		NppStyleArray& globalStyles = nppParamInst.getGlobalStylers();

		if (_restoreInvalid)
		{
			_lsArray = _styles2restored = lsArray;
			_globalStyles = _gstyles2restored = globalStyles;
		}
		else
		{
			globalStyles = _globalStyles = _gstyles2restored;
			lsArray = _lsArray = _styles2restored;
		}

		[self restoreGlobalOverrideValues];
		nppParamInst.initTabCustomColors();
		nppParamInst.initFindDlgStatusMsgCustomColors();

		_restoreInvalid = false;
		_isDirty = false;
		_isThemeDirty = false;
		[self setVisualFromStyleList];

		[self selectThemeRow:_currentThemeIndex];
		[_dispatcher updateScintillasThemeChange:(_isThemeChanged ? YES : NO)];
		[_dispatcher setupColorSampleBitmapsOnMainMenuItems];

		_isThemeChanged = false;
	}
	[_saveCloseButton setEnabled:NO];
	[self hideWindow];
}

// IDC_SAVECLOSE_BUTTON (:382-415) — persist, rebind the theme, hide.
- (void)saveCloseClicked:(id)sender
{
	(void)sender;

	NppParameters& nppParamInst = NppParameters::getInstance();

	if (_isDirty)
	{
		const NppLexerStylerArray& lsa = nppParamInst.getLStylerArray();
		const NppStyleArray& globalStyles = nppParamInst.getGlobalStylers();

		_lsArray = lsa;
		_globalStyles = globalStyles;
		[self updateThemeName:_themeName];
		_restoreInvalid = false;

		_currentThemeIndex = (int)[_themeCombo indexOfSelectedItem];
		_isDirty = false;
		_isThemeChanged = false;
	}
	_isThemeDirty = false;

	// writeStyles (:400-402): a bundled theme redirects into the user themes
	// dir, and the returned path rebinds the active theme to the copy.
	const std::wstring newSavedFilePath = nppParamInst.writeStyles(_lsArray, _globalStyles);
	if (!newSavedFilePath.empty())
		[self updateThemeName:newSavedFilePath];

	[_saveCloseButton setEnabled:NO];
	[self hideWindow];

	// NppDarkMode::setThemeName (:411-412) — the file NAME, and "" while the
	// default stylers.xml is the active file in light mode. Both the gate and
	// the store are the engine's own runtime AdvancedOptions copy (Phase 55),
	// which the writer's setAdvancedOptions() flush hands to the NppGUI.
	const std::wstring fn(nppPathFindFileName(_themeName));
	NppDarkMode::setThemeName((!NppDarkMode::isEnabled() && fn == L"stylers.xml")
		? std::wstring() : fn);

	// Tier-2: Windows persists config.xml at exit; the port writes the
	// DarkMode entry now (writeDarkModeConfig + saveConfig_xml) so a crash
	// cannot lose the choice — the same net state on the next launch.
	static_cast<void>(nppParamInst.writeDarkModeConfig());
	nppParamInst.saveConfig_xml();
}

// updateThemeName (:650-655) — the active styler document's identity.
- (void)updateThemeName:(const std::wstring &)themeName
{
	NppParameters& nppParam = NppParameters::getInstance();
	NppGUI& nppGUI = nppParam.getNppGUI();
	nppGUI._themeName = themeName;
}

// addLastThemeEntry (:1444-1450) — the importer appends to ThemeSwitcher and
// tells the open dialog to show the new entry (NppCommands.cpp:3472-3475).
- (void)addLastThemeEntry
{
	NppParameters& nppParamInst = NppParameters::getInstance();
	ThemeSwitcher& themeSwitcher = nppParamInst.getThemeSwitcher();
	if (themeSwitcher.size() == 0)
		return;
	std::pair<std::wstring, std::wstring>& themeInfo = themeSwitcher.getElementFromIndex(themeSwitcher.size() - 1);
	[_themeCombo addItemWithTitle:NSStringFromW(themeInfo.first)];
}

// syncWithSelFgSingleColorCtrl (:1184-1196) — the enableSelectFgColor.xml
// toggle re-runs the "Selected text colour" fg gate (NppBigSwitch.cpp:2082).
- (void)syncWithSelFgSingleColorCtrl
{
	std::wstring styleName;
	if (![self getStyleName:styleName] || styleName != L"Selected text colour")
		return;
	[self setVisualFromStyleList];
}

// ---------------------------------------------------------------------------
// Accessors
// ---------------------------------------------------------------------------

- (NSWindow *)window { return _window; }
- (NSPopUpButton *)themeCombo { return _themeCombo; }
- (NSPopUpButton *)langCombo { return _langCombo; }
- (NSTableView *)stylesList { return _stylesList; }
- (NSTextField *)styleInfoStatic { return _styleInfoStatic; }
- (NSTextField *)defExtEdit { return _defExtEdit; }
- (NSTextField *)userExtEdit { return _userExtEdit; }
- (NppColourPicker *)fgColour { return _fgColour; }
- (NppColourPicker *)bgColour { return _bgColour; }
- (NSPopUpButton *)fontNameCombo { return _fontNameCombo; }
- (NSPopUpButton *)fontSizeCombo { return _fontSizeCombo; }
- (NSButton *)boldCheck { return _boldCheck; }
- (NSButton *)italicCheck { return _italicCheck; }
- (NSButton *)underlineCheck { return _underlineCheck; }
- (NSScrollView *)defKeywordsScroll { return _defKeywordsScroll; }
- (NSScrollView *)userKeywordsScroll { return _userKeywordsScroll; }
- (NSButton *)saveCloseButton { return _saveCloseButton; }
- (NSButton *)cancelButton { return _cancelButton; }

- (BOOL)isDirty { return _isDirty ? YES : NO; }
- (BOOL)isThemeDirty { return _isThemeDirty ? YES : NO; }
- (BOOL)isThemeChanged { return _isThemeChanged ? YES : NO; }
- (BOOL)restoreInvalid { return _restoreInvalid ? YES : NO; }
- (int)currentLexerIndex { return _currentLexerIndex; }
- (int)currentThemeIndex { return _currentThemeIndex; }
- (NSString *)themeName { return NSStringFromW(_themeName); }

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

@end
