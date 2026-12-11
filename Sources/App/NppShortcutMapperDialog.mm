// NppShortcutMapperDialog.mm — see NppShortcutMapperDialog.h.
//
// The .rc geometry (IDD_SHORTCUTMAPPER_DLG, ShortcutMapper.rc:25-33) and the
// numbers resizeDialogElements derives from it (ShortcutMapper.cpp:546-643) drive
// the layout; the WM_COMMAND/WM_NOTIFY line references are ShortcutMapper.cpp:
// 645-1420.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppShortcutMapperDialog.h"
#import "NppChromeAccessibility.h"

#import "NppCommandDispatcher.h"	// the _hParent services + NppAcceleratorUpdate
#import "NppScintillaKeyDialog.h"	// the Scintilla tab's Modify popup
#import "NppShortcutDialog.h"	// the other four tabs' Modify popup
#import "NppPluginMessages.h"	// Phase 64 — NPPN_SHORTCUTREMAPPED
#import "NppDarkModeSupport.h"	// nppDarkModeNSColor (Phase 55)
#include "NppDarkMode.h"		// isEnabled + the palette (Phase 55)

#include <cmath>
#include <string>
#include <vector>

#include "NppCommon.h"		// string2wstring / wstring2string
#include "Parameters.h"		// the five model lists the tabs show

namespace
{
	// ---- the dialog's own units -------------------------------------------

	// .rc → points: the port's dialog convention (docs/PLATFORM_MAPPING.md).
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 450;			// IDD_SHORTCUTMAPPER_DLG 450×353
	constexpr CGFloat kDlgH = 353;

	// IDC_BABYGRID_TABBAR,5,6,384,12 (rc:30). resizeDialogElements never moves it,
	// so it keeps its .rc width at every window size. Its height is the port's small
	// segmented control (19 pt where the reference's SysTabControl32 header row is
	// 12 DLU = 18 px); the grid's top edge is the strip's bottom on both platforms
	// (ShortcutMapper::getClientRect :86).
	constexpr CGFloat kTabLeft = 5, kTabTop = 6, kTabWidth = 384, kTabHeight = 19;

	// The values resizeDialogElements reads off the .rc layout (:605-617) and the
	// constants it computes with: `padding = scale(6)`, the four buttons' width (47)
	// and mutual gap (174 - (120+47) = 7), the filter edit's gap to the button row
	// above it (333 - (316+12) = 5) and its height (12), the info box's height (29),
	// the "Filter:" label's size (25×8, its x is the padded client's left edge), the
	// filter edit's left edge (32) and the ✕ button's size (12×12).
	constexpr CGFloat kPad = 6;
	constexpr CGFloat kBtnW = 47, kBtnH = 14, kBtnGap = 7;
	constexpr CGFloat kFilterGap = 5, kFilterH = 12, kFilterLeft = 32;
	constexpr CGFloat kFilterLabelW = 25, kFilterLabelH = 8;
	constexpr CGFloat kClearW = 12, kClearH = 12;
	constexpr CGFloat kInfoH = 29;

	// The grid's own metrics (setFontColRowMetrics, :110-141): the dialog font +1
	// for the rows and +3 bold for the header, the row-number column's "3 digit
	// widths + 3", and BabyGrid's "+15" cell padding (its auto-width pass,
	// BabyGrid.cpp:1534). These are font metrics, so they are points in the port's
	// convention (the reference's 8 pt dialog font is the port's 11 pt).
	constexpr CGFloat kRowFontSize = 12, kHeaderFontSize = 14;
	constexpr CGFloat kRowNumberPad = 3, kColPad = 15;

	// BabyGrid's colours (initBabyGrid, :175-214) — the two branches verbatim.
	// The reference feeds them to the control once per WM_INITDIALOG (:647), so
	// the palette is resolved when the dialog is BUILT: a dark-mode flip while
	// the dialog is open does not re-colour the grid (its
	// NPPM_INTERNAL_REFRESHDARKMODE case at :693-697 only re-themes the child
	// controls, which AppKit does on its own). The port's copy follows the same
	// rule — one pass per dialog instance, from -initWithInitialState:.
	NSColor *NppGridColor(NSUInteger rgb)
	{
		return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xff) / 255.0
		                           green:((rgb >> 8) & 0xff) / 255.0
		                            blue:(rgb & 0xff) / 255.0
		                           alpha:1.0];
	}
	NSColor *kGridText = nil;			// RGB(0,0,0) / getDarkerTextColor
	NSColor *kGridHighlightText = nil;	// RGB(255,255,255) / getTextColor
	NSColor *kGridUnprotect = nil;		// RGB(255,255,255) / getBackgroundColor
	NSColor *kGridTitle = nil;			// COLOR_BTNFACE / getBackgroundColor —
	                                   // the gutter + gaps (titlecolor)
	NSColor *kGridBackground = nil;		// COLOR_BTNFACE / getDlgBackgroundColor —
	                                   // backgroundcolour, the control's own fill
	NSColor *kGridHighlight = nil;		// RGB(0,0,128) / getHotBackgroundColor
	NSColor *kGridHighlightNoFocus = nil;	// RGB(200,200,210) / getCtrlBackgroundColor
	NSColor *kGridProtect = nil;		// RGB(255,130,120) / getErrorBackgroundColor
	NSColor *kGridProtectSelected = nil;	// RGB(244,10,20) both themes
	NSColor *kGridProtectNoFocus = nil;	// RGB(230,194,190) / RGB(230,100,110)
	NSColor *kGridLine = nil;			// RGB(220,220,220) / getEdgeColor
	// titlegridlinescolor is RGB(120,120,120) in the light theme and
	// getHotEdgeColor() in the dark one (:193, :212). The port draws the gutter
	// without separators (NppShortcutGridRowView paints one grid colour), so the
	// pair is only kept for the record.

	void initGridColors()
	{
		const BOOL dark = NppDarkMode::isEnabled() ? YES : NO;

		kGridText             = dark ? nppDarkModeNSColor(NppDarkMode::getDarkerTextColor())
		                             : NppGridColor(0x000000);
		kGridHighlightText    = dark ? nppDarkModeNSColor(NppDarkMode::getTextColor())
		                             : NppGridColor(0xffffff);
		kGridUnprotect        = dark ? nppDarkModeNSColor(NppDarkMode::getBackgroundColor())
		                             : NppGridColor(0xffffff);
		kGridTitle            = dark ? nppDarkModeNSColor(NppDarkMode::getBackgroundColor())
		                             : NppGridColor(0xf0f0f0);	// COLOR_BTNFACE
		kGridBackground       = dark ? nppDarkModeNSColor(NppDarkMode::getDlgBackgroundColor())
		                             : NppGridColor(0xf0f0f0);	// COLOR_BTNFACE
		kGridHighlight        = dark ? nppDarkModeNSColor(NppDarkMode::getHotBackgroundColor())
		                             : NppGridColor(0x000080);
		kGridHighlightNoFocus = dark ? nppDarkModeNSColor(NppDarkMode::getCtrlBackgroundColor())
		                             : NppGridColor(0xc8c8d2);
		kGridProtect          = dark ? nppDarkModeNSColor(NppDarkMode::getErrorBackgroundColor())
		                             : NppGridColor(0xff8278);
		kGridProtectSelected  = NppGridColor(0xf40a14);	// RGB(244,10,20)
		kGridProtectNoFocus   = dark ? NppGridColor(0xe6646e) : NppGridColor(0xe6c2be);
		kGridLine             = dark ? nppDarkModeNSColor(NppDarkMode::getEdgeColor())
		                             : NppGridColor(0xdcdcdc);
	}

	NSString *NSStringFromW(const std::wstring &ws)
	{
		const std::string u8 = wstring2string(ws);
		return [NSString stringWithUTF8String:u8.c_str()] ?: @"";
	}

	std::wstring WStringFromNSString(NSString *s)
	{
		if (!s)
			return std::wstring();
		return string2wstring(std::string([s UTF8String] ?: ""));
	}

	// The reference's conflict text joins its lines with "\r\n" (findKeyConflicts,
	// ShortcutMapper.cpp:1465). The Win32 read-only edit control reads that as a
	// line break; AppKit's text system needs "\n" to show the same one.
	NSString *NSStringFromWLines(const std::wstring &ws)
	{
		return [NSStringFromW(ws) stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
	}
}

// Everything the reference asks its parent window for, plus the two strings and
// the confirm box it asks NativeLangSpeaker for: ShortcutMapper::init's `_hSelf`
// parent is this dialog's job to answer (see the header's mapping notes).
@interface NppShortcutMapperDialog () <NSTableViewDataSource, NSTableViewDelegate,
                                       NSMenuDelegate, NSWindowDelegate, NSTextFieldDelegate>
- (BOOL)confirmDelete;
- (void)deleteKeyPressed;
- (void)refreshCellTextColors;
- (NSRect)gridGutterRect;
- (NSArray<NSNumber *> *)gridColumnSeparatorXs;
- (BOOL)probeConflictForCombo:(KeyCombo *)combo;
- (void)recordPluginShortcutModified:(NSInteger)cmdID isAlt:(BOOL)isAlt isCtrl:(BOOL)isCtrl
                               isShift:(BOOL)isShift key:(char)key;
@end

// The reference's `ShortcutMapper::init(hInst, _hSelf, st)` parent window.
namespace
{
	class MapperHost : public NppShortcutMapperHost
	{
	public:
		explicit MapperHost(NppShortcutMapperDialog *dlg) : _dlg(dlg) {}

		// Accelerator::updateShortcuts — the app's one accelerator table. The menu
		// text Accelerator::updateFullMenu rewrites is the port's own menu build
		// (Tier-2), so rebuilding the table is the whole update.
		void updateShortcuts() override { NppAcceleratorUpdate(); }

		// ScintillaAccelerator::updateKeys — the two live editor views, behind the
		// dispatcher (the reference sends them to its two Scintilla HWNDs).
		void updateScintillaKeys() override
		{
			NppCommandDispatcher *d = [_dlg dispatcher];
			[d updateScintillaKeys];
		}

		// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED → NPPN_SHORTCUTREMAPPED
		// (NppBigSwitch.cpp:1047-1055). The reference's payload is unusual and is
		// kept exactly: hwndFrom is the ShortcutKey pointer its sender had on the
		// stack (ShortcutMapper.cpp:926/1063 — the CLEAR path passes an all-false
		// key, the re-map path the new combo), idFrom is the command id. So the
		// port rebuilds that struct here and hands its address over; a plugin may
		// only read it during the call, which is the reference's rule too.
		// The dialog record stays: it is the seam the Phase-45 suite reads.
		void pluginShortcutModified(unsigned long cmdID, bool isAlt, bool isCtrl,
		                            bool isShift, char key) override
		{
			ShortcutKey shortcut;
			shortcut._isAlt = isAlt;
			shortcut._isCtrl = isCtrl;
			shortcut._isShift = isShift;
			shortcut._key = static_cast<UCHAR>(key);
			NppPluginsNotifyFrom(NPPN_SHORTCUTREMAPPED, &shortcut,
			                     static_cast<uintptr_t>(cmdID));

			[_dlg recordPluginShortcutModified:static_cast<NSInteger>(cmdID)
			                             isAlt:isAlt ? YES : NO
			                            isCtrl:isCtrl ? YES : NO
			                           isShift:isShift ? YES : NO
			                               key:key];
		}

		// NativeLangSpeaker::getShortcutMapperLangStr — no language file is loaded on
		// the port until Phase 61, which is exactly the state in which the reference
		// answers with its English defaults.
		std::wstring localize(const wchar_t* /*key*/, const wchar_t* defaultValue) override
		{
			return std::wstring(defaultValue);
		}

		// NativeLangSpeaker::messageBox("SCMapperDoDeleteOrNot", …, MB_OKCANCEL)
		// (ShortcutMapper.cpp:1109-1115) — IDOK is true.
		bool confirmDelete() override { return [_dlg confirmDelete] == YES; }

	private:
		NppShortcutMapperDialog *_dlg;
	};
}

// The BabyGrid colours, drawn by the row (the control paints every cell's
// background rectangle itself, BabyGrid.cpp:504-549).
@interface NppShortcutGridRowView : NSTableRowView
@property (nonatomic, assign) BOOL marked;
@property (nonatomic, assign) NSInteger appRow;	// the row it is drawing (AppKit's 0-based)
@property (nonatomic, weak) NppShortcutMapperDialog *owner;	// the cursor row + GRIDHASFOCUS
@end

@implementation NppShortcutGridRowView
// The row's background, which is the whole of what BabyGrid paints per row
// (BabyGrid.cpp:504-549). NSTableRowView's drawBackgroundInClipRect: hook is not
// called here — its own drawRect: is — so the fill goes in drawRect: and super's
// drawing is left out: that drawing is the default white row plus the blue
// selection bar this replaces. The cell views are subviews and draw themselves, the
// gutter among them with its own titlecolour background.
- (void)drawRect:(NSRect)dirtyRect
{
	// The cursor row's cell is highlightcolor (highlightcolorProtect when marked),
	// or the no-focus variant while the control is not focused; every other row is
	// protectcolor when marked, unprotectcolor otherwise (:504-549). The gutter
	// column is painted over this by its own cell in every state (:491-503).
	// NSTableRowView exposes no row index and AppKit keeps its isSelected for its
	// own highlight drawing (which this class replaces), so the dialog hands the
	// row number down and the cursor test reads the table's selection back.
	NSColor *bg;
	if ([_owner isCursorRow:_appRow])
	{
		const BOOL focused = [_owner gridHasFocus] ? YES : NO;		// GRIDHASFOCUS
		if (_marked)
			bg = focused ? kGridProtectSelected : kGridProtectNoFocus;
		else
			bg = focused ? kGridHighlight : kGridHighlightNoFocus;
	}
	else
		bg = _marked ? kGridProtect : kGridUnprotect;

	[bg setFill];
	NSRectFill(dirtyRect);

	// Column 0 goes back over it in titlecolour, in every state — that is the
	// reference's own paint order (the c == 0 branch at :491-503 runs after the
	// cursor-row brush was picked, and always fills with titlecolor). The rect is
	// the laid-out one, so a column the reference has not measured yet cannot leave
	// a strip of the row colour inside the gutter.
	const NSRect gutter = [_owner gridGutterRect];
	if (gutter.size.width > 0)
	{
		[kGridTitle setFill];
		NSRectFill(NSMakeRect(gutter.origin.x, dirtyRect.origin.y,
		                      gutter.size.width, dirtyRect.size.height));
	}

	// BabyGrid strokes every cell rectangle (:504-549), so the grid lines belong to
	// the rows: the table's own grid mask is off and a row draws its bottom line and
	// its column separators here. That is also what keeps the grid out of the empty
	// area below the last row — the reference's row loop stops at BGHS.rows
	// (CalcVisibleCellBoundaries, :262-286) and the rest of the control is plain
	// backgroundcolour, while AppKit's grid fills the whole clip.
	[kGridLine setFill];
	const NSRect b = [self bounds];
	NSRectFill(NSMakeRect(b.origin.x, NSMaxY(b) - 1.0, b.size.width, 1.0));
	for (NSNumber *x in [_owner gridColumnSeparatorXs])
	{
		const CGFloat px = floor(x.doubleValue);
		if (px > b.origin.x && px < NSMaxX(b))
			NSRectFill(NSMakeRect(px, b.origin.y, 1.0, b.size.height));
	}
}
@end

// The grid control. The right button moves the cursor to the clicked cell before
// the menu opens (BabyGrid.cpp:2117-2140 runs the same cursor move for
// WM_LBUTTONDOWN, WM_LBUTTONDBLCLK *and* WM_RBUTTONUP), which AppKit does not do on
// its own, and VK_DELETE is a key the control handles itself (BabyGrid.cpp:2222).
@interface NppShortcutGridView : NSTableView
@property (nonatomic, weak) NppShortcutMapperDialog *owner;
@end

@implementation NppShortcutGridView
- (void)selectRowIndexes:(NSIndexSet *)indexes byExtendingSelection:(BOOL)extend
{
	[super selectRowIndexes:indexes byExtendingSelection:extend];

	// BabyGrid repaints the rows the cursor moved between in the same pass that
	// moves it; AppKit's row views only refresh what it compares itself, so the
	// cursor row's two colours are re-resolved here (the same refresh the
	// key-window notifications ask for, after the selection is fully applied).
	NppShortcutMapperDialog *owner = _owner;
	dispatch_async(dispatch_get_main_queue(), ^{
		[owner refreshCellTextColors];
	});
}

// WM_SETFOCUS / WM_KILLFOCUS (BabyGrid.cpp:2714-2745) set GRIDHASFOCUS and repaint
// the control; the repaint is the same one the cursor move and the key-window
// change ask for.
- (BOOL)becomeFirstResponder
{
	const BOOL ok = [super becomeFirstResponder];
	if (ok)
	{
		NppShortcutMapperDialog *owner = _owner;
		dispatch_async(dispatch_get_main_queue(), ^{
			[owner refreshCellTextColors];
		});
	}
	return ok;
}

- (BOOL)resignFirstResponder
{
	const BOOL ok = [super resignFirstResponder];
	if (ok)
	{
		NppShortcutMapperDialog *owner = _owner;
		dispatch_async(dispatch_get_main_queue(), ^{
			[owner refreshCellTextColors];
		});
	}
	return ok;
}
- (void)rightMouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	const NSInteger row = [self rowAtPoint:p];
	if (row >= 0 && ![self.selectedRowIndexes containsIndex:(NSUInteger)row])
		[self selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]
		      byExtendingSelection:NO];		// → BGN_ROWCHANGED
	if ([self menu])
		[NSMenu popUpContextMenu:[self menu] withEvent:event forView:self];
}

- (void)keyDown:(NSEvent *)event
{
	// VK_DELETE (0x2E) is the forward-delete key; on a Mac keyboard that is fn+⌫
	// (key code 117). ⌫ itself is VK_BACK, which the reference's grid does nothing
	// with (Tier-1 keyboard mapping, docs/PLATFORM_MAPPING.md).
	if (event.keyCode == 117)
	{
		[[self owner] deleteKeyPressed];
		return;
	}
	[super keyDown:event];
}
@end

// The container view: the Win32 dialog manager turns Esc into IDCANCEL; AppKit's
// slot for that is cancelOperation: (rc:25-33 spells no Cancel button of its own).
@interface NppShortcutMapperFlippedView : NSView
@property (nonatomic, weak) NppShortcutMapperDialog *owner;
@end

@implementation NppShortcutMapperFlippedView
- (BOOL)isFlipped { return YES; }
- (void)cancelOperation:(id)sender { [[self owner] cancelClicked:sender]; }
@end

@implementation NppShortcutMapperDialog
{
	NppShortcutMapper _mapper;
	MapperHost *_host;

	NSWindow *_window;
	NppShortcutMapperFlippedView *_content;
	NSSegmentedControl *_tabStrip;
	NSScrollView *_gridScroll;
	NppShortcutGridView *_grid;
	NSTableColumn *_numberColumn;
	NSScrollView *_infoScroll;
	NSTextView *_infoField;
	NSTextField *_filterLabel;
	NSTextField *_filterField;
	NSButton *_filterClearButton;
	NSButton *_modifyButton;
	NSButton *_clearButton;
	NSButton *_deleteButton;
	NSButton *_closeButton;
	NSMenu *_rightClickMenu;

	NSMutableArray<NSArray<NSString *> *> *_rows;	// the grid's content (the widget text)
	NSMutableArray<NSNumber *> *_marks;		// setMarker(true) per row
	NSMutableArray<NSString *> *_headers;	// the title row
	NSMutableArray<NSNumber *> *_colWidths;	// BabyGrid's monotonic column widths
	NSInteger _columnCount;
	NSInteger _lastPluginShortcutModifiedCmd;	// the NPPN_SHORTCUTREMAPPED seam's record
	KeyCombo _lastPluginShortcutModifiedCombo;
	BOOL _restoringSelection;			// the echo of a setLastView is not a row change
	NSInteger _result;				// EndDialog's code: 0 = OK, -1 = Cancel
}

- (NSWindow *)window
{
	return _window;
}

// ---- ShortcutMapper::init + doDialog ----------------------------------------

- (instancetype)initWithInitialState:(GridState)initialState
{
	self = [super init];
	if (!self)
		return nil;

	initGridColors();
	_host = new MapperHost(self);
	_mapper.init(_host, initialState);

	_rows = [NSMutableArray array];
	_marks = [NSMutableArray array];
	_headers = [NSMutableArray array];
	_colWidths = [NSMutableArray array];
	_columnCount = 2;
	_result = -1;
	_lastPluginShortcutModifiedCmd = -1;

	[self buildControls];

	// WM_INITDIALOG (:647-668): initBabyGrid (buildControls) + initTabs +
	// fillOutBabyGrid + display + goToCenter + resizeDialogElements.
	[self buildTabs];

	// The dialog manager gives the initial focus to the first WS_TABSTOP control in
	// the z-order, and the .rc puts the tab bar first (rc:30); the grid is a child
	// window built during WM_INITDIALOG, so it is last and opens without
	// GRIDHASFOCUS — the cursor row is the no-focus grey. AppKit would hand the
	// focus to the first key view (the grid) instead, so the port pins it to the
	// content view: nothing visibly holds it, like the tab's invisible focus.
	[_window setInitialFirstResponder:_content];

	_mapper.fillOutGrid();
	[self reloadGrid];
	[_window center];
	[self layoutElements];
	[self showInfoText];

	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
	delete _host;
	_host = nullptr;
}

- (NSInteger)runModal
{
	// StaticDialog::myCreateDialogBoxIndirectParam — a modal dialog box. Its two
	// EndDialog codes are IDOK 0 (:812-815) and IDCANCEL -1 (:816-821), and
	// NppCommands.cpp:3502-3512 ignores both.
	_result = -1;
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	const NSInteger code = [NSApp runModalForWindow:_window];
	[_window orderOut:nil];
	return code;
}

// ---- build (ShortcutMapper.rc:25-33 + initBabyGrid + initTabs) --------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU | WS_MAXIMIZEBOX | WS_THICKFRAME (rc:26-27)
	// — resizable and zoomable, WM_SIZE re-running resizeDialogElements and
	// WM_GETMINMAXINFO (:712-721) pinning the initial client size as the minimum.
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW * kDLU, kDlgH * kDLU)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
				             | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Shortcut mapper"];		// CAPTION (rc:28)
	[_window setReleasedWhenClosed:NO];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];
	[_window setContentMinSize:NSMakeSize(kDlgW * kDLU, kDlgH * kDLU)];
	[_window setDelegate:self];

	_content = [[NppShortcutMapperFlippedView alloc]
		initWithFrame:NSMakeRect(0, 0, kDlgW * kDLU, kDlgH * kDLU)];
	[_content setOwner:self];
	[_window setContentView:_content];

	// The tab strip (SysTabControl32 — a strip with no pages, the port's own
	// precedent for that is NppFindDialog's). Created here, filled by buildTabs.
	_tabStrip = [[NSSegmentedControl alloc]
		initWithFrame:NSMakeRect(kTabLeft * kDLU, kTabTop * kDLU, kTabWidth * kDLU, kTabHeight)];
	[_tabStrip setControlSize:NSControlSizeSmall];
	[_tabStrip setTrackingMode:NSSegmentSwitchTrackingSelectOne];
	[_tabStrip setTarget:self];
	[_tabStrip setAction:@selector(selectTab:)];	// TCN_SELCHANGE (:712-764)

	// The BabyGrid control (initBabyGrid, :151-214) — a view-based table in a scroll
	// view. ROWSNUMBERED is the control's default and ShortcutMapper never turns it
	// off, so the leading column is the row number; setColsNumbered(false) (:166)
	// only turns off the *column* numbers, which is why no column of numbers appears
	// in the title row either.
	_gridScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
	[_gridScroll setHasVerticalScroller:YES];
	[_gridScroll setHasHorizontalScroller:YES];	// the grid scrolls both ways (:167-170)
	[_gridScroll setBorderType:NSBezelBorder];
	[_gridScroll setAutohidesScrollers:YES];

	_grid = [[NppShortcutGridView alloc] initWithFrame:NSZeroRect];
	[_grid setOwner:self];
	[_grid setStyle:NSTableViewStylePlain];
	[_grid setAllowsMultipleSelection:NO];
	[_grid setAllowsEmptySelection:NO];		// BabyGrid always has a cursor row
	[_grid setAllowsColumnReordering:NO];
	[_grid setAllowsColumnResizing:YES];	// BabyGrid's column sizing (WM_RBUTTONUP)
	[_grid setColumnAutoresizingStyle:NSTableViewNoColumnAutoresizing];
	// The grid lines are drawn by the rows, the way BabyGrid strokes each cell
	// rectangle (:504-549) — see NppShortcutGridRowView's drawRect:.
	[_grid setGridStyleMask:NSTableViewGridNone];
	[_grid setGridColor:kGridLine];
	// The reference paints the selection itself (navy, white text), so the AppKit
	// highlight is off and NppShortcutGridRowView draws the BabyGrid colours.
	[_grid setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleNone];
	[_grid setRowSizeStyle:NSTableViewRowSizeStyleCustom];
	[_grid setBackgroundColor:kGridBackground];	// setBackgroundColor(COLOR_BTNFACE)
	[_grid setDataSource:self];
	[_grid setDelegate:self];
	[_grid setTarget:self];
	[_grid setDoubleAction:@selector(gridDoubleClick:)];	// BGN_CELLDBCLICKED (:1250-1254)

	[_gridScroll setDocumentView:_grid];

	// EDITTEXT IDC_BABYGRID_INFO ES_MULTILINE | ES_READONLY | WS_VSCROLL (rc:31)
	_infoScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
	[_infoScroll setHasVerticalScroller:YES];		// WS_VSCROLL
	[_infoScroll setHasHorizontalScroller:NO];
	[_infoScroll setBorderType:NSBezelBorder];
	[_infoScroll setAutohidesScrollers:YES];
	_infoField = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 100, kInfoH * kDLU)];
	[_infoField setEditable:NO];				// ES_READONLY
	[_infoField setSelectable:YES];
	[_infoField setRichText:NO];
	[_infoField setFont:[NSFont systemFontOfSize:11]];	// the dialog font
	[_infoField setVerticallyResizable:YES];
	[_infoField setHorizontallyResizable:NO];
	[[_infoField textContainer] setContainerSize:NSMakeSize(0, FLT_MAX)];
	[[_infoField textContainer] setWidthTracksTextView:YES];
	[_infoField setTextContainerInset:NSMakeSize(2, 1)];
	[_infoScroll setDocumentView:_infoField];

	// RTEXT "Filter:" (rc:32)
	_filterLabel = [self labelAt:NSMakeRect(0, 0, kFilterLabelW * kDLU, kFilterLabelH * kDLU)
			   title:@"Filter:" aligned:NSTextAlignmentRight];

	// EDITTEXT IDC_BABYGRID_FILTER (rc:33) — EN_CHANGE → fillOutBabyGrid (:1391-1398)
	_filterField = [[NSTextField alloc] initWithFrame:NSZeroRect];
	[_filterField setFont:[NSFont systemFontOfSize:11]];
	[_filterField setBezeled:YES];
	[_filterField setEditable:YES];
	[_filterField setSelectable:YES];
	[_filterField setDelegate:self];

	// PUSHBUTTON "✕" (rc:34) — SetWindowText("") + SetFocus (:1399-1404)
	_filterClearButton = [self buttonAt:NSMakeRect(0, 0, kClearW * kDLU, kClearH * kDLU)
				  title:@"✕"];
	[_filterClearButton setBezelStyle:NSBezelStyleShadowlessSquare];
	[_filterClearButton setTarget:self];
	[_filterClearButton setAction:@selector(filterClearClicked:)];

	// The four command buttons (rc:35-38). Close is the DEFPUSHBUTTON → Enter.
	_modifyButton = [self buttonAt:NSZeroRect title:@"Modify"];
	[_modifyButton setTarget:self];
	[_modifyButton setAction:@selector(modifyClicked:)];
	_clearButton = [self buttonAt:NSZeroRect title:@"Clear"];
	[_clearButton setTarget:self];
	[_clearButton setAction:@selector(clearClicked:)];
	_deleteButton = [self buttonAt:NSZeroRect title:@"Delete"];
	[_deleteButton setTarget:self];
	[_deleteButton setAction:@selector(deleteClicked:)];
	_closeButton = [self buttonAt:NSZeroRect title:@"Close"];
	[_closeButton setTarget:self];
	[_closeButton setAction:@selector(closeClicked:)];
	[_closeButton setKeyEquivalent:@"\r"];

	for (NSView *v in @[ _tabStrip, _gridScroll, _infoScroll, _filterLabel, _filterField,
	                     _filterClearButton, _modifyButton, _clearButton, _deleteButton,
	                     _closeButton ])
		[_content addSubview:v];

	// The grid's context menu: built once (the reference builds _rightClickMenu
	// lazily on the first right click, :1259-1273) and re-enabled on every open
	// (:1275-1307).
	_rightClickMenu = [[NSMenu alloc] initWithTitle:@""];
	[_rightClickMenu setAutoenablesItems:NO];
	[_rightClickMenu setDelegate:self];
	[_rightClickMenu addItemWithTitle:@"Modify" action:@selector(modifyClicked:) keyEquivalent:@""];
	[_rightClickMenu addItemWithTitle:@"Delete" action:@selector(deleteClicked:) keyEquivalent:@""];
	[_rightClickMenu addItemWithTitle:@"Clear" action:@selector(clearClicked:) keyEquivalent:@""];
	for (NSMenuItem *item in [_rightClickMenu itemArray])
		[item setTarget:self];
	[_grid setMenu:_rightClickMenu];
}

// initTabs (:39-57) — the five labels, then TabCtrl_SetCurSel(_currentState).
- (void)buildTabs
{
	[_tabStrip setSegmentCount:(NSInteger)NppShortcutMapper::nbTab];
	for (size_t i = 0; i < NppShortcutMapper::nbTab; ++i)
	{
		[_tabStrip setLabel:NSStringFromW(_mapper.tabName(i)) forSegment:i];
		[_tabStrip setWidth:0 forSegment:i];	// auto-size, like a tab's own width
		[_tabStrip setEnabled:YES forSegment:i];
	}
	[_tabStrip setSelectedSegment:(NSInteger)_mapper.currentState()];
}

// ---- resizeDialogElements (ShortcutMapper.cpp:546-643) ----------------------

- (void)windowDidResize:(NSNotification *)notification
{
	[self layoutElements];				// WM_SIZE (:703-707)
}

- (void)layoutElements
{
	// The reference does this arithmetic in client pixels; the port keeps the .rc
	// units and scales once. The integer halves are the reference's own (`center =
	// wClient / 2`, `gapBtnHalf = gapBtn / 2`).
	const NSRect bounds = [_content bounds];
	const CGFloat W = bounds.size.width / kDLU;
	const CGFloat H = bounds.size.height / kDLU;

	const CGFloat center = floor(W / 2);
	const CGFloat gapBtnHalf = floor(kBtnGap / 2);
	const CGFloat buttonsTop = H - (kBtnGap + kBtnH);	// InflateRect(-(gapBtn + hOkBtn))
	const CGFloat filterTop = buttonsTop - (kFilterGap + kFilterH);
	const CGFloat infoTop = filterTop - kFilterGap - kInfoH;

	[_modifyButton setFrame:NSMakeRect((center - gapBtnHalf - kBtnW * 2 - kBtnGap) * kDLU,
	                                   buttonsTop * kDLU, kBtnW * kDLU, kBtnH * kDLU)];
	[_clearButton setFrame:NSMakeRect((center - gapBtnHalf - kBtnW) * kDLU,
	                                  buttonsTop * kDLU, kBtnW * kDLU, kBtnH * kDLU)];
	[_deleteButton setFrame:NSMakeRect((center + gapBtnHalf) * kDLU,
	                                   buttonsTop * kDLU, kBtnW * kDLU, kBtnH * kDLU)];
	[_closeButton setFrame:NSMakeRect((center + gapBtnHalf + kBtnW + kBtnGap) * kDLU,
	                                  buttonsTop * kDLU, kBtnW * kDLU, kBtnH * kDLU)];

	[_filterLabel setFrame:NSMakeRect(kPad * kDLU, (filterTop + kFilterGap / 2) * kDLU,
	                                  kFilterLabelW * kDLU, kFilterLabelH * kDLU)];
	[_filterField setFrame:NSMakeRect(kFilterLeft * kDLU, filterTop * kDLU,
	                                  (W - kPad - kFilterLeft - kClearW) * kDLU, kFilterH * kDLU)];
	[_filterClearButton setFrame:NSMakeRect((W - kPad - kClearW + 2) * kDLU, filterTop * kDLU,
	                                        kClearW * kDLU, kClearH * kDLU)];
	[_infoScroll setFrame:NSMakeRect(kPad * kDLU, infoTop * kDLU,
	                                 (W - 2 * kPad) * kDLU, kInfoH * kDLU)];

	// getClientRect (:59-90) — top = the tab strip's bottom, bottom = the info box's
	// top minus the filter gap, inset by the padding on both sides.
	const CGFloat gridTop = kTabTop * kDLU + kTabHeight;
	const CGFloat gridBottom = (infoTop - kFilterGap) * kDLU;
	[_gridScroll setFrame:NSMakeRect(kPad * kDLU, gridTop, (W - 2 * kPad) * kDLU,
	                                 gridBottom - gridTop)];

	[self updateGridColumns];
}

// ---- the grid's content -----------------------------------------------------

- (void)reloadGrid
{
	// The row matrix fillOutGrid just rebuilt (:305-545) — BabyGrid's cells.
	[_rows removeAllObjects];
	for (const std::vector<std::wstring> &row : _mapper.rows())
	{
		NSMutableArray<NSString *> *cells = [NSMutableArray arrayWithCapacity:row.size()];
		for (const std::wstring &cell : row)
			[cells addObject:NSStringFromW(cell)];
		[_rows addObject:cells];
	}
	[_marks removeAllObjects];
	for (bool marked : _mapper.conflictRows())
		[_marks addObject:@(marked ? YES : NO)];
	[_headers removeAllObjects];
	for (const std::wstring &title : _mapper.header())
		[_headers addObject:NSStringFromW(title)];

	_columnCount = (NSInteger)_mapper.columnCount();
	[self buildColumns];
	[_grid reloadData];
	[self updateGridColumns];

	// The EnableWindow trio of the IDM_BABYGRID_* handlers (:499-503 and the per-tab
	// tails) — modifyEnabled/clearEnabled/deleteEnabled.
	[_modifyButton setEnabled:_mapper.modifyEnabled() ? YES : NO];
	[_clearButton setEnabled:_mapper.clearEnabled() ? YES : NO];
	[_deleteButton setEnabled:_mapper.deleteEnabled() ? YES : NO];

	// fillOutBabyGrid's tail (:539-544): with items to list, setLastView restores
	// the tab's saved view — and setLastView posts BGN_ROWCHANGED (BabyGrid.cpp:1324),
	// which is what writes the info line for the restored row. With none, the model
	// has already cleared it.
	if (_mapper.nbItems() > 0)
		[self restoreLastView];

	[self showInfoText];
}

// setLastView(homeRow, cursorRow) (BabyGrid.cpp:1312-1326) — both numbers have to
// be real rows, then the cursor row becomes the selection and BGN_ROWCHANGED runs
// for it.
- (void)restoreLastView
{
	const GridState state = _mapper.currentState();
	const NSInteger homeRow = (NSInteger)_mapper.lastHomeRow(state);
	const NSInteger cursorRow = (NSInteger)_mapper.lastCursorRow(state);
	const NSInteger rows = (NSInteger)_rows.count;
	if (homeRow < 1 || homeRow > rows || cursorRow < 1 || cursorRow > rows)
		return;

	_restoringSelection = YES;
	[_grid selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)(cursorRow - 1)]
	     byExtendingSelection:NO];
	[_grid scrollRowToVisible:cursorRow - 1];

	_restoringSelection = NO;

	_mapper.selectedRowChanged((int)cursorRow);
}

// makeColAutoWidth(true) + EXTENDLASTCOLUMN (:168, :499-503): the columns the
// dialog needs (3 for Main menu and Plugin commands, 2 for the rest) plus the
// row-number gutter.
- (void)buildColumns
{
	while ((NSInteger)_grid.tableColumns.count > _columnCount + 1)
		[_grid removeTableColumn:_grid.tableColumns.lastObject];

	if (!_numberColumn)
	{
		_numberColumn = [[NSTableColumn alloc] initWithIdentifier:@"rownumber"];
		[_numberColumn setTitle:@""];
		[_grid addTableColumn:_numberColumn];
	}
	while ((NSInteger)_grid.tableColumns.count < _columnCount + 1)
	{
		NSTableColumn *col = [[NSTableColumn alloc]
			initWithIdentifier:[NSString stringWithFormat:@"col%ld",
			                    (long)_grid.tableColumns.count]];
		[col setMinWidth:24];
		[_grid addTableColumn:col];
	}

	// The title row: ShortcutMapper writes cells (0,1)..(0,3) and never (0,0), so
	// the gutter's header is empty (:317-318).
	NSArray<NSTableColumn *> *cols = _grid.tableColumns;
	for (NSInteger c = 1; c <= _columnCount; ++c)
	{
		NSString *title = ((NSUInteger)c < _headers.count) ? _headers[(NSUInteger)c] : @"";
		[[cols[(NSUInteger)c] headerCell] setStringValue:title];
	}

	if (_colWidths.count != (NSUInteger)(_columnCount + 1))
	{
		_colWidths = [NSMutableArray array];
		for (NSInteger c = 0; c <= _columnCount; ++c)
			[_colWidths addObject:@(0)];
	}
}

// setFontColRowMetrics (:110-141) + BabyGrid's auto-width pass (BabyGrid.cpp:
// 1519-1578): the gutter is "3 digit widths + 3" in the header font, every other
// column is its longest cell + 15 and only ever grows, and EXTENDLASTCOLUMN then
// stretches the last column over what the control has left.
- (void)updateGridColumns
{
	if (!_grid.tableColumns.count)
		return;

	const NSFont *rowFont = [NSFont systemFontOfSize:kRowFontSize];
	const NSFont *headerFont = [NSFont boldSystemFontOfSize:kHeaderFontSize];
	// setHeaderHeight(height) + setRowHeight(height) — both the header font's height
	[_grid setRowHeight:ceil(headerFont.ascender - headerFont.descender + headerFont.leading)];

	NSArray<NSTableColumn *> *cols = _grid.tableColumns;

	const CGFloat digitWidth = [@"0" sizeWithAttributes:@{ NSFontAttributeName: headerFont }].width;
	const CGFloat numberWidth = ceil(digitWidth * 3 + kRowNumberPad);
	[_numberColumn setWidth:numberWidth];
	[_numberColumn setMinWidth:numberWidth];
	[_numberColumn setMaxWidth:numberWidth];

	for (NSInteger c = 1; c <= _columnCount; ++c)
	{
		CGFloat required = kColPad;
		if ((NSUInteger)c < _headers.count)
			required += [_headers[(NSUInteger)c] sizeWithAttributes:@{ NSFontAttributeName: headerFont }].width;
		for (NSArray<NSString *> *row in _rows)
		{
			if ((NSUInteger)c >= row.count)
				continue;
			const CGFloat w = [row[(NSUInteger)c] sizeWithAttributes:@{ NSFontAttributeName: rowFont }].width;
			if (w + kColPad > required)
				required = w + kColPad;
		}
		if (required > [_colWidths[(NSUInteger)c] doubleValue])
			_colWidths[(NSUInteger)c] = @(required);
		[cols[(NSUInteger)c] setWidth:ceil([_colWidths[(NSUInteger)c] doubleValue])];
	}

	// EXTENDLASTCOLUMN: the last column takes whatever the control has left.
	const CGFloat available = [_gridScroll contentSize].width;
	CGFloat used = [_numberColumn width];
	for (NSInteger c = 1; c < _columnCount; ++c)
		used += [cols[(NSUInteger)c] width];
	if (_columnCount >= 1 && available > used)
	{
		const CGFloat last = MAX(available - used, [_colWidths[(NSUInteger)_columnCount] doubleValue]);
		[cols[(NSUInteger)_columnCount] setWidth:ceil(last)];
	}
	[_grid tile];
}

- (void)showInfoText
{
	[_infoField setString:NSStringFromWLines(_mapper.infoText())];
}

// IDC_BABYGRID_INFO's text, for the suite (`showInfoText` is the display side).
- (NSString *)infoText
{
	return NSStringFromW(_mapper.infoText());
}

- (void)setInfoText:(NSString *)text
{
	[_infoField setString:text ?: @""];
}

// ---- seams -----------------------------------------------------------------

- (NppShortcutMapper &)mapper { return _mapper; }
- (NSSegmentedControl *)tabStrip { return _tabStrip; }
- (NSTableView *)grid { return _grid; }
- (NSTextView *)infoField { return _infoField; }
- (NSTextField *)filterField { return _filterField; }
- (NSButton *)filterClearButton { return _filterClearButton; }
- (NSButton *)modifyButton { return _modifyButton; }
- (NSButton *)clearButton { return _clearButton; }
- (NSButton *)deleteButton { return _deleteButton; }
- (NSButton *)closeButton { return _closeButton; }
- (NSString *)windowTitle { return [_window title]; }
- (NSInteger)lastPluginShortcutModifiedCmd { return _lastPluginShortcutModifiedCmd; }
- (KeyCombo)lastPluginShortcutModifiedCombo { return _lastPluginShortcutModifiedCombo; }
- (NSInteger)lastDialogResult { return _result; }

- (void)recordPluginShortcutModified:(NSInteger)cmdID isAlt:(BOOL)isAlt isCtrl:(BOOL)isCtrl
                             isShift:(BOOL)isShift key:(char)key
{
	_lastPluginShortcutModifiedCmd = cmdID;
	_lastPluginShortcutModifiedCombo._isAlt = (isAlt != NO);
	_lastPluginShortcutModifiedCombo._isCtrl = (isCtrl != NO);
	_lastPluginShortcutModifiedCombo._isShift = (isShift != NO);
	_lastPluginShortcutModifiedCombo._key = (UCHAR)key;
}

- (BOOL)confirmDelete
{
	if (_confirmDeleteHandler)
		return _confirmDeleteHandler();

	// NativeLangSpeaker::messageBox("SCMapperDoDeleteOrNot", L"Are you sure you want
	// to delete this shortcut?", L"Are you sure?", MB_OKCANCEL) — ShortcutMapper.cpp:
	// 1109-1115. Windows stacks OK first; macOS puts the default button rightmost, so
	// OK is this alert's first button and its default.
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Are you sure?";
	[alert addButtonWithTitle:@"OK"];
	[alert addButtonWithTitle:@"Cancel"];
	[alert setInformativeText:@"Are you sure you want to delete this shortcut?"];
	return [alert runModal] == NSAlertFirstButtonReturn ? YES : NO;
}

- (NSInteger)gridRowCount { return (NSInteger)_rows.count; }

- (NSInteger)selectedGridRow
{
	// BabyGrid's getSelectedRow(): the 1-based cursor row, 0 for an empty grid.
	if (_rows.count == 0)
		return 0;
	const NSInteger row = [_grid selectedRow];
	return row < 0 ? 0 : row + 1;
}

- (void)selectGridRow:(NSInteger)row
{
	if (row < 1 || row > [self gridRowCount])
		return;
	[_grid selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)(row - 1)]
	     byExtendingSelection:NO];
}

- (NSString *)gridCellText:(NSInteger)row column:(NSInteger)column
{
	if (row < 1 || row > [self gridRowCount])
		return @"";
	// The reference's column numbers: 0 is the row-number gutter, 1..3 the data.
	if (column == 0)
		return [NSString stringWithFormat:@"%ld", (long)row];
	const NSArray<NSString *> *cells = _rows[(NSUInteger)(row - 1)];
	if (column < 1 || (NSUInteger)column >= cells.count)
		return @"";
	return cells[(NSUInteger)column];
}

- (NSString *)gridHeaderText:(NSInteger)column
{
	if (column < 0 || (NSUInteger)column >= _headers.count)
		return @"";
	return _headers[(NSUInteger)column];
}

- (BOOL)gridRowIsMarked:(NSInteger)row
{
	if (row < 1 || (NSUInteger)row > _marks.count)
		return NO;
	return [_marks[(NSUInteger)(row - 1)] boolValue] ? YES : NO;
}

// BabyGrid's getHomeRow() — the first visible row, 1-based.
- (NSInteger)gridHomeRow
{
	const NSRange visible = [_grid rowsInRect:[_grid visibleRect]];
	if (visible.length == 0)
		return 1;
	return (NSInteger)visible.location + 1;
}

// The reference reads the grid's view off the control at every command
// (`_babygrid.getHomeRow()` / `getSelectedRow()`); the model keeps two numbers the
// App pushes in before each one.
- (void)pushCurrentView
{
	_mapper.setCurrentView((size_t)[self gridHomeRow], (size_t)[self selectedGridRow]);
}

- (void)deleteKeyPressed
{
	// BGN_DELETECELL (ShortcutMapper.cpp:1311-1326) — the Delete command in the two
	// tabs that have something to delete; the other three hit the reference's
	// `default: break;` and do nothing.
	switch (_mapper.currentState())
	{
		case STATE_MACRO:
		case STATE_USER:
			[self deleteClicked:nil];
			break;
		default:
			break;
	}
}

// ---- WM_NOTIFY TCN_SELCHANGE (:712-764) ------------------------------------

- (void)selectTab:(id)sender
{
	[self selectTabAtIndex:(NSInteger)[_tabStrip selectedSegment]];
}

- (void)selectTabAtIndex:(NSInteger)state
{
	if (state < (NSInteger)STATE_MENU || state > (NSInteger)STATE_SCINTILLA)
	{
		[_tabStrip setSelectedSegment:(NSInteger)_mapper.currentState()];
		return;
	}
	[self pushCurrentView];
	_mapper.selectTab((GridState)state);
	[_tabStrip setSelectedSegment:(NSInteger)_mapper.currentState()];
	[self reloadGrid];
}

// ---- WM_COMMAND (:822-1245) ------------------------------------------------

// IDM_BABYGRID_MODIFY (:945-1101) — the row's own copy goes into the tab's popup,
// and only a popup that ended with OK *and* changed the copy reaches the model.
- (void)modifyClicked:(id)sender
{
	if ([self gridRowCount] < 1)
		return;

	const NSInteger row = [self selectedGridRow];
	if (row < 1)
		return;

	NppParameters& nppParam = NppParameters::getInstance();
	const size_t shortcutIndex = _mapper.shortcutIndex()[(size_t)row - 1];
	bool isModified = false;

	// The popup's conflict probe is NPPM_INTERNAL_FINDKEYCONFLICTS to this dialog
	// (:766-785): the combo the popup is about to accept, answered from the five
	// tables and shown in the info field. The IDOK/IDCANCEL cleanup message is the
	// reference's (0,0) form, which this handler answers with `break` — so no
	// cleanup block is installed, and the popup's session end does nothing here.
	__weak NppShortcutMapperDialog *weakSelf = self;
	BOOL (^probe)(KeyCombo *keyCombo) = ^BOOL(KeyCombo *keyCombo) {
		NppShortcutMapperDialog *s = weakSelf;
		return s ? [s probeConflictForCombo:keyCombo] : NO;
	};

	switch (_mapper.currentState())
	{
		case STATE_MENU:
		{
			std::vector<CommandShortcut> & shortcuts = nppParam.getUserShortcuts();
			CommandShortcut csc = shortcuts[shortcutIndex], prevcsc = shortcuts[shortcutIndex];
			Shortcut *pRow = &csc;	// the copy the popup edits (a block captures it)
			if ([self runPopupForRow:pRow popup:^{
				NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:pRow
				                                                                   conflictProbe:probe];
				return [dlg runModal];
			}] != -1 && prevcsc != csc)
			{
				[self pushCurrentView];
				isModified = _mapper.applyModifiedCommandShortcut(shortcutIndex, csc);
			}
		}
		break;

		case STATE_MACRO:
		{
			std::vector<MacroShortcut> & shortcuts = nppParam.getMacroList();
			MacroShortcut msc = shortcuts[shortcutIndex], prevmsc = shortcuts[shortcutIndex];
			Shortcut *pRow = &msc;
			if ([self runPopupForRow:pRow popup:^{
				NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:pRow
				                                                                   conflictProbe:probe];
				return [dlg runModal];
			}] != -1 && prevmsc != msc)
			{
				[self pushCurrentView];
				isModified = _mapper.applyModifiedMacroShortcut(shortcutIndex, msc);
			}
		}
		break;

		case STATE_USER:
		{
			std::vector<UserCommand> & shortcuts = nppParam.getUserCommandList();
			UserCommand ucmd = shortcuts[shortcutIndex];
			UserCommand prevucmd = ucmd;	// the reference's copy after init (:1020)
			Shortcut *pRow = &ucmd;
			if ([self runPopupForRow:pRow popup:^{
				NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:pRow
				                                                                   conflictProbe:probe];
				return [dlg runModal];
			}] != -1 && prevucmd != ucmd)
			{
				[self pushCurrentView];
				isModified = _mapper.applyModifiedUserCommand(shortcutIndex, ucmd);
			}
		}
		break;

		case STATE_PLUGIN:
		{
			std::vector<PluginCmdShortcut> & shortcuts = nppParam.getPluginCommandList();
			PluginCmdShortcut pcsc = shortcuts[shortcutIndex];
			PluginCmdShortcut prevpcsc = pcsc;	// the reference's copy after init (:1046)
			Shortcut *pRow = &pcsc;
			if ([self runPopupForRow:pRow popup:^{
				NppShortcutDialog *dlg = [[NppShortcutDialog alloc] initWithShortcut:pRow
				                                                                   conflictProbe:probe];
				return [dlg runModal];
			}] != -1 && prevpcsc != pcsc)
			{
				[self pushCurrentView];
				// applyModifiedPluginCmdShortcut also raises the host's
				// NPPM_INTERNAL_PLUGINSHORTCUTMODIFIED (:1056-1063).
				isModified = _mapper.applyModifiedPluginCmdShortcut(shortcutIndex, pcsc);
			}
		}
		break;

		case STATE_SCINTILLA:
		{
			std::vector<ScintillaKeyMap> & shortcuts = nppParam.getScintillaKeyList();
			ScintillaKeyMap skm = shortcuts[shortcutIndex], prevskm = shortcuts[shortcutIndex];
			ScintillaKeyMap *pRow = &skm;
			if ([self runPopupForRow:pRow popup:^{
				NppScintillaKeyDialog *dlg = [[NppScintillaKeyDialog alloc]
					initWithScintillaKeyMap:pRow conflictProbe:probe];
				return [dlg runModal];
			}] != -1 && prevskm != skm)
			{
				[self pushCurrentView];
				isModified = _mapper.applyModifiedScintillaKeyMap(shortcutIndex, skm);
			}
		}
		break;
	}

	if (isModified)
		[self reloadGrid];	// the model already re-ran fillOutGrid
	else
		[self rowChangedForSelectedRow];	// :1100 — BGN_ROWCHANGED again
}

// The popup's EndDialog code. With the suite seam installed the popup is never
// built — no window, no modal loop — and the seam edits the same `Shortcut` copy
// the Win32 popup edits through its `Shortcut*` argument.
- (NSInteger)runPopupForRow:(Shortcut *)row popup:(NSInteger (^)(void))makeAndRun
{
	if (_modifyPopupHandler)
		return _modifyPopupHandler((NSInteger)_mapper.currentState(), row);
	return makeAndRun();
}

// NPPM_INTERNAL_FINDKEYCONFLICTS (:766-785) — the live probe from a nested popup.
- (BOOL)probeConflictForCombo:(KeyCombo *)combo
{
	const bool isConflict = _mapper.findKeyConflictsForCombo(*combo, (int)[self selectedGridRow]);
	[self showInfoText];
	return isConflict ? YES : NO;
}

// IDM_BABYGRID_CLEAR (:822-943).
- (void)clearClicked:(id)sender
{
	if ([self gridRowCount] < 1)
		return;

	const NSInteger row = [self selectedGridRow];
	if (row < 1)
		return;

	[self pushCurrentView];
	// The model does the row's clear(), the modified-index bookkeeping, the refill,
	// updateShortcuts() and setShortcutDirty(); the Scintilla tab's `Do nothing`
	// branch answers false and re-posts BGN_ROWCHANGED, like :939-940.
	if (_mapper.clearSelectedRow((int)row))
		[self reloadGrid];
	else
		[self rowChangedForSelectedRow];
}

// IDM_BABYGRID_DELETE (:1103-1245) — the confirm box is the host's.
- (void)deleteClicked:(id)sender
{
	if ([self gridRowCount] < 1)
		return;

	const NSInteger row = [self selectedGridRow];
	if (row < 1)
		return;

	// The reference's `return FALSE` for the three tabs whose Delete is disabled
	// (:1119-1127) — nothing happens, and nothing is redrawn.
	switch (_mapper.currentState())
	{
		case STATE_MENU:
		case STATE_PLUGIN:
		case STATE_SCINTILLA:
			return;
		default:
			break;
	}

	[self pushCurrentView];
	_mapper.deleteSelectedRow((int)row);
	[self reloadGrid];
}

// IDOK / IDCANCEL (:812-821) — both end the modal dialog box: Close (the
// DEFPUSHBUTTON, Enter) with 0, the dialog manager's Esc with -1.
- (void)closeClicked:(id)sender
{
	_result = 0;
	[NSApp stopModalWithCode:0];
}

- (void)cancelClicked:(id)sender
{
	_result = -1;
	[NSApp stopModalWithCode:-1];
}

// The close box is the Cancel path: WS_SYSMENU's × is IDCANCEL on Windows.
- (BOOL)windowShouldClose:(id)sender
{
	[self cancelClicked:sender];
	return YES;
}

// IDC_BABYGRID_FILTER / EN_CHANGE (:1391-1398) — the whole list is rebuilt from
// the new words, conflict markers included.
- (void)controlTextDidChange:(NSNotification *)notification
{
	[self filterChanged:notification.object];
}

- (void)filterChanged:(id)sender
{
	_mapper.setFilterText(WStringFromNSString([_filterField stringValue]));
	_mapper.fillOutGrid();
	[self reloadGrid];
}

// IDC_BABYGRID_FILTER_CLEAR (:1399-1404) — SetWindowText("") + SetFocus. Clearing
// the field is what fires EN_CHANGE on Windows, so the refill rides that path.
- (void)filterClearClicked:(id)sender
{
	[_filterField setStringValue:@""];
	[self filterChanged:sender];
	[_window makeFirstResponder:_filterField];
}

// ---- the grid's notifications (IDD_BABYGRID_ID1, :1246-1387) ---------------

// BGN_CELLDBCLICKED (:1250-1254) — the reference re-posts IDM_BABYGRID_MODIFY.
- (void)gridDoubleClick:(id)sender
{
	[self modifyClicked:sender];
}

// BGN_ROWCHANGED (:1328-1387).
- (void)rowChangedForSelectedRow
{
	const NSInteger row = [self selectedGridRow];
	if (row < 1)
		return;				// `_babygrid.getNumberRows() < 1`
	_mapper.selectedRowChanged((int)row);
	[self showInfoText];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	if (_restoringSelection)
		return;			// setLastView's own notification is handled by restoreLastView
	[self rowChangedForSelectedRow];
}

// BGN_CELLRCLICKED (:1255-1308) — the menu the reference creates once and
// re-enables per tab at every open. menuNeedsUpdate: runs it for the real popup;
// the seam is here so the suite can read the same three states.
- (NSMenu *)gridContextMenu
{
	[self menuNeedsUpdate:_rightClickMenu];
	return _rightClickMenu;
}

// The reference builds the menu once and enables its three items per tab at every
// open (:1275-1307).
- (void)menuNeedsUpdate:(NSMenu *)menu
{
	const BOOL hasRows = ([self gridRowCount] >= 1) ? YES : NO;
	[[menu itemWithTitle:@"Modify"] setEnabled:hasRows ? YES : NO];
	[[menu itemWithTitle:@"Clear"] setEnabled:
		(hasRows && _mapper.currentState() != STATE_SCINTILLA) ? YES : NO];
	BOOL deleteOn = NO;
	switch (_mapper.currentState())
	{
		case STATE_MACRO:
		case STATE_USER:
			deleteOn = hasRows;
			break;
		default:
			deleteOn = NO;
			break;
	}
	[[menu itemWithTitle:@"Delete"] setEnabled:deleteOn ? YES : NO];
}

// ---- NSTableView data source + delegate ------------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return (NSInteger)_rows.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn
                   row:(NSInteger)row
{
	const BOOL isNumber = (tableColumn == _numberColumn);
	NSTextField *cell = [tableView makeViewWithIdentifier:[tableColumn identifier] owner:self];
	if (!cell)
	{
		cell = [[NSTextField alloc] initWithFrame:NSZeroRect];
		[cell setIdentifier:[tableColumn identifier]];
		[cell setBezeled:NO];
		[cell setEditable:NO];
		[cell setSelectable:NO];
		[cell setLineBreakMode:NSLineBreakByTruncatingTail];
		[cell setFont:[NSFont systemFontOfSize:kRowFontSize]];
	}

	if (isNumber)
	{
		// The gutter: the title colour behind black text, right-aligned, in the row
		// font (BabyGrid.cpp:479-503 + the NUMERIC draw at :583-586). The title
		// colour itself is painted by the row view over the row's own background, in
		// the same order as the reference's column-0 pass, so the cell only carries
		// the number.
		[cell setAlignment:NSTextAlignmentRight];
		[cell setDrawsBackground:NO];
		[cell setTextColor:kGridText];
		[cell setStringValue:[NSString stringWithFormat:@"%ld", (long)(row + 1)]];
		return cell;
	}

	NSString *text = @"";
	const NSInteger column = (NSInteger)[_grid.tableColumns indexOfObject:tableColumn];
	if (row >= 0 && (NSUInteger)row < _rows.count)
	{
		const NSArray<NSString *> *cells = _rows[(NSUInteger)row];
		if (column >= 1 && (NSUInteger)column < cells.count)
			text = cells[(NSUInteger)column];
	}
	[cell setAlignment:NSTextAlignmentLeft];
	[cell setDrawsBackground:NO];
	[cell setTextColor:[self textColorForGridRow:row]];
	[cell setStringValue:text];
	return cell;
}

// The two states BabyGrid paints the cursor row from (BGHS.cursorrow, BGHS.GRIDHASFOCUS):
// the cursor is the grid's own row, which the port keeps as the table's selection,
// and the focus is the grid control's, not the window's — the tab, the filter field
// or another control having it is the no-focus look.
- (BOOL)isCursorRow:(NSInteger)appRow
{
	const NSIndexSet *sel = [_grid selectedRowIndexes];
	return sel ? [sel containsIndex:(NSUInteger)appRow] : NO;
}

- (BOOL)gridHasFocus
{
	return (_window && [_window isKeyWindow]
	        && [_window firstResponder] == (id)_grid) ? YES : NO;
}

// The row-number column's laid-out rect — the row view paints that strip with the
// title colour over the row's own background (BabyGrid.cpp:491-503).
- (NSRect)gridGutterRect
{
	return _grid && _grid.numberOfColumns > 0 ? [_grid rectOfColumn:0] : NSZeroRect;
}

// The x of every column's right edge but the last — the separators a row strokes
// (the reference's cell rectangles, BabyGrid.cpp:504-549). The laid-out rects are
// used, not the columns' width properties, so a re-tiled grid cannot drift.
- (NSArray<NSNumber *> *)gridColumnSeparatorXs
{
	NSMutableArray<NSNumber *> *xs = [NSMutableArray array];
	const NSInteger n = _grid ? _grid.numberOfColumns : 0;
	for (NSInteger c = 0; c + 1 < n; ++c)
		[xs addObject:@(NSMaxX([_grid rectOfColumn:c]))];
	return xs;
}

// The cursor row's text is white while the control has focus and black while it
// does not; every other row is black (BabyGrid.cpp:455-468).
- (NSColor *)textColorForGridRow:(NSInteger)row
{
	if (![self isCursorRow:row])
		return kGridText;
	return [self gridHasFocus] ? kGridHighlightText : kGridText;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	NppShortcutGridRowView *rowView = [[NppShortcutGridRowView alloc] initWithFrame:NSZeroRect];
	[rowView setOwner:self];
	[rowView setAppRow:row];
	[rowView setMarked:([self gridRowIsMarked:row + 1]) ? YES : NO];
	return rowView;
}

- (void)windowDidBecomeKey:(NSNotification *)notification { [self refreshCellTextColors]; }
- (void)windowDidResignKey:(NSNotification *)notification { [self refreshCellTextColors]; }

// The focus-dependent colours of the cursor row (GRIDHASFOCUS). BabyGrid paints a
// row's background and its text in one pass (BabyGrid.cpp:440-470), so the two
// always agree; AppKit splits them — NppShortcutGridRowView draws live, a cell
// view keeps the text colour it was configured with — so both halves are
// refreshed here: the cells' colour is re-resolved and the row views are marked
// dirty for the background.
- (void)refreshCellTextColors
{
	const NSRange visible = [_grid rowsInRect:[_grid visibleRect]];
	for (NSTableColumn *col in _grid.tableColumns)
	{
		if (col == _numberColumn)
			continue;
		const NSInteger column = [_grid.tableColumns indexOfObject:col];
		for (NSInteger row = (NSInteger)visible.location; row < (NSInteger)NSMaxRange(visible); ++row)
		{
			NSTextField *cell = (NSTextField *)[_grid viewAtColumn:column row:row
			                            makeIfNecessary:NO];
			if (cell)
				[cell setTextColor:[self textColorForGridRow:row]];
		}
	}
	for (NSInteger row = (NSInteger)visible.location; row < (NSInteger)NSMaxRange(visible); ++row)
		[[_grid rowViewAtRow:row makeIfNecessary:NO] setNeedsDisplay:YES];
}

// ---- control factories (the port's dialog idiom) ---------------------------

- (NSTextField *)labelAt:(NSRect)frame title:(NSString *)title aligned:(NSTextAlignment)alignment
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	// rc FONT 8 "MS Shell Dlg" → the port's 11pt convention.
	[lbl setFont:[NSFont systemFontOfSize:11]];
	[lbl setAlignment:alignment];
	[lbl setStringValue:title];
	return lbl;
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setFont:[NSFont systemFontOfSize:11]];
	return btn;
}

@end
