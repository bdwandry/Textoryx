// NppDocListPanel.mm — see NppDocListPanel.h. Every routine carries its
// Windows anchor: VerticalFileSwitcher.cpp / VerticalFileSwitcherListView.cpp
// line numbers, plus the Notepad_plus.cpp / NppCommands.cpp /
// NppNotification.cpp call sites the panel serves.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDocListPanel.h"
#import "NppDarkModeSupport.h"   // nppPanelIcon (Phase 55)

#import <Cocoa/Cocoa.h>

#include <algorithm>
#include <string>
#include <vector>

#include "NppAppDefaults.h"       // nppAppDefaults()._tabStatus (the alt icon set)
#include "NppDarkMode.h"          // isThemeDark + the palette pair (Phase 55)
#include "NppCommon.h"            // string2wstring / wstring2string / nppPathFind*
#include "NppDocking.h"           // DWS_* flags
#include "NppDocTabModel.h"       // NppDocTabModel (the two views' membership)
#include "Parameters.h"           // NppParameters + NppGUI::_fileSwitcher*
#include "menuCmdID.h"            // IDM_VIEW_DOCLIST / IDM_DOCLIST_* / IDM_FILE_NEW

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppViewManager.h"

// VerticalFileSwitcherListView.cpp:72-74 — LVS_EX_FULLROWSELECT |
// LVS_EX_BORDERSELECT | LVS_EX_INFOTIP | LVS_EX_DOUBLEBUFFER over the 16pt tab
// image list (Notepad_plus.cpp:7635 _mainDocTab.getImgLst(tabIconSet)), i.e.
// 16pt rows plus the themed report-mode cell padding, measured off the Windows
// reference at 100% scaling. The group band is the LVGGR_HEADER rect of an
// empty-title LVGS_COLLAPSIBLE group (~20pt at 96dpi, uxtheme EVP_GROUPHEADER).
static const CGFloat kDlIconSize    = 16;
static const CGFloat kDlRowHeight   = 19;
static const CGFloat kDlGroupHeight = 20;
static const CGFloat kDlIconTextGap = 4;
static const CGFloat kDlCellInset   = 2;

// initList (:140/:144/:149) — the getAttrNameStr defaults. The
// NativeLangSpeaker overrides join the localization phase; these are what an
// English install draws, and the HDN_ENDTRACK width match compares against
// them verbatim (:454-457).
static NSString *const kDlNameTitle = @"Name";
static NSString *const kDlExtTitle  = @"Ext.";
static NSString *const kDlPathTitle = @"Path";

// VerticalFileSwitcher.h:124/129 — the group-band colour constants.
static const int kDlLuminanceIncrementBy = 333;   // 33.3 %
static const int kDlBlueDifference       = 12;

// VerticalFileSwitcher.cpp:42-48 — VFSLstMenuItemId.
enum NppDocListPopupItemId {
	kDlPopupColumnExtId = 1,
	kDlPopupColumnPathId,
	kDlPopupSeparatorPos,
	kDlPopupListGroupsId
};

// VerticalFileSwitcher.cpp:49 — the static _bgColor. The reference makes it a
// class static (a process has one Document List, so instance state answers the
// same); the port keeps that lifetime in a file static.
static COLORREF gDocListBgColor = 0xFFFFFF;

// NppDarkMode::isThemeDark() (NppDarkMode.cpp:4437-4440) — "the tree-view style
// is dark", i.e. the CURRENT EDITOR's default background is dark
// (calculateTreeViewStyle, :4344-4366). Phase 55: this is live, so the panel
// follows the theme rather than only the chrome.
static BOOL NppDlIsThemeDark(void)
{
	return NppDarkMode::isThemeDark() ? YES : NO;
}

static NSColor *NppDlColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h) — the same decode the Function List
	// panel uses (NppFunctionListPanel.mm:68).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1];
}

static NSString *NppDlStr(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str() ?: ""];
}

// shlwapi PathRemoveExtensionW on a copy — the reference's
// `wchar_t fn[MAX_PATH]; wcscpy_s(fn, PathFindFileName(...));
// PathRemoveExtension(fn);` pair (VerticalFileSwitcherListView.cpp:163-169).
static std::wstring NppDlBaseName(std::wstring name)
{
	const wchar_t *ext = nppPathFindExtension(name);
	if (ext != nullptr && *ext != L'\0')
		name.erase(static_cast<size_t>(ext - name.c_str()));
	return name;
}

// _wsplitpath_s(drive, dir) + wcscat_s(drive, dir) — the directory part of a
// full path, trailing separator included (:187-190). Tier-2: macOS paths carry
// no drive component, so the Windows "drive + dir" concatenation is exactly the
// POSIX directory here.
static std::wstring NppDlDirectoryPart(const std::wstring &fullPath)
{
	const size_t sep = fullPath.find_last_of(L'/');
	return sep == std::wstring::npos ? std::wstring() : fullPath.substr(0, sep + 1);
}

// ::ColorAdjustLuma(clr, n, TRUE) (VerticalFileSwitcher.h:139/143) — scale the
// HLS luminance by (1000 + n) / 1000 and clamp at 100, on the same HLS pair the
// individual-tab colours use (Parameters.h:512/534).
static COLORREF NppDlColorAdjustLuma(COLORREF clr, int n)
{
	if (n > 1000) n = 1000;
	else if (n < -1000) n = -1000;

	int h = 0, l = 0, s = 0;
	nppColorRGBToHLS(clr, &h, &l, &s);

	l = static_cast<int>(l * (1000.0 + n) / 1000.0);
	if (l > 100) l = 100;

	return nppColorHLSToRGB(h, l, s);
}

// NppTabBarView.mm:448-456 — the same tab image-list rule the tab bar applies:
// the list shares the tab bar's image list, so the alt set follows
// TAB_ALTICONS and the monitoring icon keeps its standard art.
// The panel wears the SAME image list as the doc tabs (Notepad_plus.cpp:7634
// `_mainDocTab.getImgLst(tabIconSet)`), so the DocTabView.cpp:40-42 rules apply
// here too: the dark list has no saved entry (IDI_SAVED_DM_ICON is empty.ico)
// and no alt variant, which is why getTabIconSet(true) answers 2.
static NSString *NppDlStatusImage(int status)
{
	const BOOL dark = NppDarkMode::isEnabled() ? YES : NO;
	const BOOL alt = !dark && (nppAppDefaults()._tabStatus & TAB_ALTICONS) != 0;
	switch (status)
	{
		case tb_monitored: return dark ? @"tab-status-monitoring-dark"
		                               : @"tab-status-monitoring";
		case tb_ro:        return dark ? @"tab-status-readonly-dark"
		                      : (alt ? @"tab-status-readonly-alt"
		                             : @"tab-status-readonly");
		case tb_unsaved:   return dark ? @"tab-status-unsaved-dark"
		                      : (alt ? @"tab-status-unsaved-alt"
		                             : @"tab-status-unsaved");
		default:           return dark ? nil
		                      : (alt ? @"tab-status-saved-alt"
		                             : @"tab-status-saved");
	}
}

// Notepad_plus.cpp:6034/6041 — the icon-index precedence.
static int NppDlStatusOf(Buffer *buf)
{
	return buf->isMonitoringOn() ? tb_monitored
	     : (buf->isReadOnly()    ? tb_ro
	     : (buf->isDirty()       ? tb_unsaved : tb_saved));
}

#pragma mark - Display list

@implementation NppDocListDisplayItem
@end

#pragma mark - Row views

// VerticalFileSwitcher.cpp:139-218 — the CDDS_ITEMPREPAINT custom draw.
// LVS_EX_BORDERSELECT means the selection never paints a band: the selected row
// gets DrawFocusRect (a dotted rectangle) and the hot row a 1px
// COLOR_WINDOWTEXT frame, both after the optional per-row colour fill.
@interface NppDocListRowView : NSTableRowView
{
@public
	COLORREF _rowColor;      // TaskLstFnStatus::_docColor, resolved
	BOOL _hasRowColor;
	BOOL _hot;
}
@end

@implementation NppDocListRowView

// LVS_EX_BORDERSELECT (:72) means AppKit's own selection fill must stay off —
// the table runs with selectionHighlightStyle None, so super draws nothing and
// the focus rectangle / hot frame + per-row colour below are the whole answer.
- (void)drawRect:(NSRect)dirtyRect
{
	[super drawRect:dirtyRect];

	// CDDS_ITEMPREPAINT: applyColor is true when the document has an individual
	// tab colour, or (dark theme only) when the row is selected or hot (:150).
	const BOOL applyColor = _hasRowColor || (NppDlIsThemeDark() && (self.isSelected || _hot));
	if (applyColor)
	{
		COLORREF bgColor = _rowColor;
		if (!_hasRowColor)
		{
			// NppDarkMode::getCtrlBackgroundColor() / getHotBackgroundColor()
			// (:158-161).
			bgColor = self.isSelected ? NppDarkMode::getCtrlBackgroundColor()
			                          : NppDarkMode::getHotBackgroundColor();
		}
		[NppDlColorFrom(bgColor) setFill];
		NSRectFill(self.bounds);

		// lplvcd->clrText = NppDarkMode::getTextColor() (:166-169) — the same
		// custom-draw pass picks the row's text ink, so the port's cells (which
		// AppKit draws after the row view) are re-inked here. The reference
		// leaves clrText alone (0xFFFFFFFF, i.e. the light default) when the
		// theme is not dark.
		if (NppDlIsThemeDark())
		{
			for (NSView *v in self.subviews)
			{
				if ([v isKindOfClass:[NSTableCellView class]])
					((NSTableCellView *)v).textField.textColor =
						NppDlColorFrom(NppDarkMode::getTextColor());
			}
		}
	}

	if (self.isSelected)
	{
		// ::DrawFocusRect(hdc, &rcRow) (:209-212).
		[[NSColor controlTextColor] setStroke];
		NSBezierPath *r = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 0.5, 0.5)];
		r.lineWidth = 1;
		const CGFloat pattern[] = { 1, 1 };
		[r setLineDash:pattern count:2 phase:0];
		[r stroke];
	}
	else if (_hot)
	{
		// ::FrameRect(..., isThemeDark ? getHotEdgeBrush()
		//                 : GetSysColorBrush(COLOR_WINDOWTEXT)) (:213-216).
		NSColor *ink = NppDlIsThemeDark()
			? NppDlColorFrom(NppDarkMode::getHotEdgeColor())
			: [NSColor controlTextColor];
		[ink setStroke];
		NSBezierPath *r = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 0.5, 0.5)];
		r.lineWidth = 1;
		[r stroke];
	}
}

// The hot state is the CDIS_HOT item state — the row under the cursor.
- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	for (NSTrackingArea *a in self.trackingAreas.copy)
		if (a.userInfo != nil)
			[self removeTrackingArea:a];

	[self addTrackingArea:[[NSTrackingArea alloc]
		initWithRect:self.bounds
			 options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveInActiveApp | NSTrackingInVisibleRect)
			   owner:self
			userInfo:@{@"dl": @1}]];
}

- (void)mouseEntered:(NSEvent *)event { _hot = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event  { _hot = NO;  [self setNeedsDisplay:YES]; }

@end

// LVGS_COLLAPSIBLE's toggle — the band row view reports its click to the panel
// (the reference's group header hit test is handled by the control itself).
@protocol NppDocListBandOwner <NSObject>
- (void)groupBandClicked:(NSInteger)iView;
@end

// VerticalFileSwitcherListView.cpp:76-89 — the two empty-title collapsible
// groups. Tier-3: the uxtheme EVP_GROUPHEADER part becomes the native band
// below (empty title, bottom separator, the LVGS_COLLAPSIBLE chevron at the
// right edge), and clicking anywhere on the band toggles it.
@interface NppDocListGroupRowView : NSTableRowView
{
@public
	NSInteger _iView;
	BOOL _collapsed;
	BOOL _hot;
__weak id<NppDocListBandOwner> _owner;
}
@end

@implementation NppDocListGroupRowView

- (BOOL)isGroupRow { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	[super drawRect:dirtyRect];

	const NSRect b = self.bounds;

	if (NppDlIsThemeDark())
	{
		// listViewNotifyCustomDraw CDDS_PREPAINT (:125-136) — the band fills
		// with the static _bgColor.
		[NppDlColorFrom(gDocListBgColor) setFill];
		NSRectFill(b);
	}

	// The themed group header's separator under the (empty) title.
	[[NSColor separatorColor] setStroke];
	NSBezierPath *line = [NSBezierPath bezierPath];
	[line moveToPoint:NSMakePoint(b.origin.x, NSMaxY(b) - 0.5)];
	[line lineToPoint:NSMakePoint(NSMaxX(b), NSMaxY(b) - 0.5)];
	line.lineWidth = 1;
	[line stroke];

	// LVGS_COLLAPSIBLE's toggle (:84) — the chevron at the band's right edge.
	const CGFloat size = 7;
	const CGFloat x = NSMaxX(b) - 12;
	const CGFloat y = b.origin.y + (b.size.height - size) / 2.0;
	NSBezierPath *chevron = [NSBezierPath bezierPath];
	if (_collapsed)
	{
		[chevron moveToPoint:NSMakePoint(x - size / 2.0, y)];
		[chevron lineToPoint:NSMakePoint(x, y + size / 2.0)];
		[chevron lineToPoint:NSMakePoint(x + size / 2.0, y)];
	}
	else
	{
		[chevron moveToPoint:NSMakePoint(x - size / 2.0, y + size / 2.0)];
		[chevron lineToPoint:NSMakePoint(x, y)];
		[chevron lineToPoint:NSMakePoint(x + size / 2.0, y + size / 2.0)];
	}
	[[NSColor secondaryLabelColor] setStroke];
	chevron.lineWidth = 1.25;
	[chevron stroke];
}

- (void)mouseDown:(NSEvent *)event
{
	// The reference toggles the group through the control's own header hit
	// test; the panel is told through the owner pointer set in rowViewForRow:.
	[_owner groupBandClicked:_iView];
}

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	for (NSTrackingArea *a in self.trackingAreas.copy)
		if (a.userInfo != nil)
			[self removeTrackingArea:a];

	[self addTrackingArea:[[NSTrackingArea alloc]
		initWithRect:self.bounds
			 options:(NSTrackingMouseEnteredAndExited | NSTrackingActiveInActiveApp | NSTrackingInVisibleRect)
			   owner:self
			userInfo:@{@"dl": @1}]];
}

- (void)mouseEntered:(NSEvent *)event { _hot = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event  { _hot = NO;  [self setNeedsDisplay:YES]; }

@end

#pragma mark - The list view

// VerticalFileSwitcherListView::init (:40-91) — the report-mode ListView. The
// notifications the reference handles in run_dlgProc's WM_NOTIFY become the
// overrides below: NM_CLICK, NM_DBLCLK, NM_RCLICK, the
// WM_PARENTNOTIFY(WM_MBUTTONUP) subclass redirect and LVN_KEYDOWN(VK_RETURN).
@protocol NppDocListTableActions <NSObject>
- (void)listClickedRow:(NSInteger)row controlOrShift:(BOOL)held;
- (void)listDoubleClickedRow:(NSInteger)row;
- (void)listMiddleClickedRow:(NSInteger)row;
- (void)listRightClickedRow:(NSInteger)row fromHeader:(BOOL)fromHeader
             atScreenPoint:(NSPoint)screenPoint;
- (void)listActivatedSelectedRow;
@end

@interface NppDocListTableView : NSTableView
@property (nonatomic, weak) id<NppDocListTableActions> listActions;
@end

@implementation NppDocListTableView

- (BOOL)acceptsFirstResponder { return YES; }

// NM_DBLCLK (:339-348) — a double click on the empty area means "New". Windows
// fires NM_CLICK for the first release of the pair too, which -mouseUp: below
// already reproduces (that release still carries clickCount 1).
- (void)mouseDown:(NSEvent *)event
{
	if (event.clickCount == 2)
		[_listActions listDoubleClickedRow:[self rowForEvent:event]];
	[super mouseDown:event];
}

// NM_CLICK (:350-369) — Ctrl/Shift clicks keep the native multi-selection and
// do nothing else; a plain click switches to the document; the empty area
// (iItem == -1) is ignored, as on Windows.
- (void)mouseUp:(NSEvent *)event
{
	const NSInteger row = [self rowForEvent:event];
	const BOOL held = (event.modifierFlags & (NSEventModifierFlagControl |
	                                          NSEventModifierFlagShift)) != 0;
	const BOOL single = (event.clickCount == 1);
	[super mouseUp:event];

	if (single)
		[_listActions listClickedRow:row controlOrShift:held];
}

// WM_MBUTTONUP through ListViewParentNotifyProc (:69-98) into the
// WM_PARENTNOTIFY handler (:290-326) — the same hit test, then close.
- (void)otherMouseDown:(NSEvent *)event
{
	if (event.buttonNumber != 2)
	{
		[super otherMouseDown:event];
		return;
	}

	const NSInteger row = [self rowForEvent:event];
	if (row != -1)
		[_listActions listMiddleClickedRow:row];
}

// NM_RCLICK (:371-409) + WM_CONTEXTMENU (:499-509). AppKit asks the view for
// its menu on the right release, the same message window Windows runs both
// handlers in; the panel tracks the popup itself (TrackPopupMenu), so nil.
- (NSMenu *)menuForEvent:(NSEvent *)event
{
	BOOL fromHeader = NO;
	if (self.headerView != nil)
	{
		const NSPoint p = [self.headerView convertPoint:event.locationInWindow fromView:nil];
		fromHeader = NSPointInRect(p, self.headerView.bounds);
	}

	[_listActions listRightClickedRow:[self rowForEvent:event]
	                       fromHeader:fromHeader
                      atScreenPoint:NSEvent.mouseLocation];
	return nil;
}

// LVN_KEYDOWN (:461-483) — VK_RETURN switches to the selection-mark row.
- (void)keyDown:(NSEvent *)event
{
	if (event.keyCode == 36 || event.keyCode == 76)   // Return / Enter
	{
		[_listActions listActivatedSelectedRow];
		return;
	}
	[super keyDown:event];
}

// ListView_HitTest on the event point (the reference's hitInfo.pt walk through
// ClientToScreen/ScreenToClient, :300-306, is the same answer in one step).
- (NSInteger)rowForEvent:(NSEvent *)event
{
	return [self rowAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
}

@end

#pragma mark - The panel

@interface NppDocListPanel () <NSTableViewDataSource, NSTableViewDelegate,
                               NppDocListTableActions, NppDocListBandOwner>
{
	NppDocListTableView *_list;
	NSScrollView *_scroll;
	NSView *_content;
	NSMutableArray<NppDocListDisplayItem *> *_displayList;

	// _hGlobalMenu (VerticalFileSwitcher.h:151) — the columns popup, built by
	// initPopupMenus and re-checked on every popup.
	NSArray<NSString *> *_globalMenuTitles;
}
- (void)buildInterface;                     // WM_INITDIALOG (:271-284)
- (void)initPopupMenus;                     // :273 -> :530-552
- (void)rebuildColumns;                     // initList's column half
- (void)rebuildDisplayList;                 // the group interleaving
- (void)resizeColumns:(CGFloat)totalWidth;  // resizeColumns (:467-498)
- (void)refreshList;                        // redrawItems (:216-220)
- (void)groupBandClicked:(NSInteger)iView;  // LVGS_COLLAPSIBLE's toggle
- (void)applyTextColors;                    // ListView_SetTextColor
- (void)selectCurrentItem;                  // .h:104-106
- (void)ensureVisibleCurrentItem;           // .h:70-72
- (void)getTaskListInfo:(NppTaskListInfo *)tli;   // Notepad_plus.cpp:6020-6044
- (NSInteger)displayRowOfRow:(NSInteger)rowIndex;
- (NSInteger)rowOfDisplayRow:(NSInteger)displayRow;
- (BOOL)isRowSelected:(NSInteger)displayRow;
- (const NppTaskLstFnStatus *)tlfsAtDisplayRow:(NSInteger)displayRow;
- (COLORREF)rowColorAtIndex:(NSInteger)rowIndex;
- (void)fillRowCells:(NppDocListRow &)row;  // :163-191
- (NSInteger)addRow:(BufferID)bufferID view:(int)iView;   // add (:360-401)
- (void)activateDoc:(const NppTaskLstFnStatus &)tlfs;     // :590-607
- (void)closeDoc:(const NppTaskLstFnStatus &)tlfs;        // :608-619
- (void)trackColumnsPopupAtScreen:(NSPoint)screenPoint;
- (void)trackMultiFilePopupAtScreen:(NSPoint)screenPoint;
- (void)popupMenuCmd:(NSInteger)cmdID;                   // :553-583
- (void)updateRowColors;                    // setItemColor's redraw
@end

@implementation NppDocListPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;               // DockingDlgInterface.h:117 (the class
		                              // default; the dispatcher creates the
		                              // panel lazily, which is the reference's
		                              // null _pDocumentListPanel check)
		// VerticalFileSwitcher.h:157-161 — the panel's own initial state.
		_lastSortingColumn = 0;
		_lastSortingDirection = NppSortDirection::NONE;
		_colHeaderRClick = NO;
		_currentIndex = 0;
		_bgColor = 0x00FFFFFF;        // launchDocumentListPanel :7668-7670 feeds
		_fgColor = 0x00000000;        // the editor's default colours on first show
		_displayList = [NSMutableArray array];
		_groupCollapsed[MAIN_VIEW] = NO;
		_groupCollapsed[SUB_VIEW] = NO;
		// The reference's `new VerticalFileSwitcher` (NppCommands.cpp:1137 /
		// Notepad_plus.cpp:7626) is constructor-only — the dialog (and with it
		// the first initList) is created one step later by
		// _pDocumentListPanel->init(...) (:7637), after the caller has wired
		// everything the list build reads. The port splits the same way: the
		// UI + first initList live in -initPanel, which the dispatcher calls
		// once viewManager/docking/dispatcher are set.
	}
	return self;
}

// VerticalFileSwitcher::init(hInst, hParent, hImgLst) (Notepad_plus.cpp:7637)
// — the CreateDialogIndirect hop whose WM_INITDIALOG (:271-284) runs
// initPopupMenus + initList. The image-list argument is the shared tab-bar
// set the port loads through imageNamed: (Tier-4), so the method takes none.
- (void)initPanel
{
	[self buildInterface];            // WM_INITDIALOG (:271-284)
	[self initPopupMenus];            // :273
	[self initList];                  // :278 — the first row build
}

// WM_INITDIALOG (:271-284) — VerticalFileSwitcherListView::init,
// setFontForChild, initList and display. The two subclassed procedures
// (FileSwitcherNotifySubclass + ListViewParentNotifyProc) become the table's
// action protocol, and the LVS_EX_INFOTIP tooltip becomes the native
// NSTableView toolTip hook.
- (void)buildInterface
{
	// The IDD_DOCLIST dialog's client area (142x324 dialog units at 100%).
	_content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];

	_scroll = [[NSScrollView alloc] initWithFrame:_content.bounds];
	_scroll.hasVerticalScroller = YES;
	_scroll.hasHorizontalScroller = NO;
	_scroll.borderType = NSBezelBorder;      // WS_BORDER (:51)
	_scroll.autohidesScrollers = YES;
	_scroll.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);

	_list = [[NppDocListTableView alloc] initWithFrame:_scroll.bounds];
	_list.listActions = self;
	_list.dataSource = self;
	_list.delegate = self;
	_list.allowsMultipleSelection = YES;     // the multi-file popup needs it
	_list.allowsEmptySelection = YES;        // nbSelectedFiles() == 0 is a state
	_list.usesAlternatingRowBackgroundColors = NO;
	_list.gridStyleMask = NSTableViewGridNone;   // no LVS_EX_GRIDLINES (:72)
	_list.rowHeight = kDlRowHeight;
	_list.intercellSpacing = NSMakeSize(0, 0);
	_list.floatsGroupRows = NO;              // the bands scroll with the rows
	_list.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
	_list.focusRingType = NSFocusRingTypeNone;
	_list.allowsColumnReordering = NO;
	_list.allowsColumnResizing = YES;        // HDN_ENDTRACK below
	_list.headerView = [[NSTableHeaderView alloc] init];
	_list.backgroundColor = [NSColor whiteColor];
	// setFontForChild (:277) — the 9-pt dialog font; the port's fixed metric
	// equivalent is the 11pt system font (Tier-2, the same mapping the Function
	// List panel makes for its tree).
	_list.font = [NSFont systemFontOfSize:11];
	[self rebuildColumns];

	_scroll.documentView = _list;
	[_content addSubview:_scroll];

	// HDN_ENDTRACK / HDN_DIVIDERDBLCLICK (:438-460) — the width a dragged
	// column ends at is stored unscaled in the NppGUI.
	[NSNotificationCenter.defaultCenter addObserver:self
		selector:@selector(_columnDidResize:)
		name:NSTableViewColumnDidResizeNotification object:_list];

	// WM_SIZE (:491-497) — reSizeToWH(width, height) -> resizeColumns(width).
	[_scroll setPostsFrameChangedNotifications:YES];
	[NSNotificationCenter.defaultCenter addObserver:self
		selector:@selector(_scrollFrameChanged:)
		name:NSViewFrameDidChangeNotification object:_scroll];
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// initPopupMenus (:530-552) — the Ext./Path + separator + Group by View items.
// The check marks are re-read on every popup, as the reference re-runs
// CheckMenuItem there (:545-550, :561/:569/:577).
- (void)initPopupMenus
{
	_globalMenuTitles = @[ kDlExtTitle, kDlPathTitle, @"", @"Group by View" ];
}

- (NSString *)panelName { return DL_PANELTITLE; }

#pragma mark - The columns and the group bands

- (BOOL)extColumnVisible
{
	return !NppParameters::getInstance().getNppGUI()._fileSwitcherWithoutExtColumn;
}

- (BOOL)pathColumnVisible
{
	return !NppParameters::getInstance().getNppGUI()._fileSwitcherWithoutPathColumn;
}

- (BOOL)groupsEnabled
{
	return !NppParameters::getInstance().getNppGUI()._fileSwitcherDisableListViewGroups;
}

// initList's column half (:120-151) — insertColumn(Name, remainder, 1),
// (Ext., 50, 2), (Path, 50, 3) with the two widths DPI-scaled. Tier-2:
// nppdpi::scale is identity at the port's fixed 96 DPI, so the stored widths
// are already the drawn widths.
- (void)rebuildColumns
{
	for (NSTableColumn *existing in _list.tableColumns.copy)
		[_list removeTableColumn:existing];

	NppParameters &nppParams = NppParameters::getInstance();

	NSTableColumn *name = [[NSTableColumn alloc] initWithIdentifier:@"docListName"];
	name.title = kDlNameTitle;
	name.resizingMask = NSTableColumnUserResizingMask;
	name.minWidth = 40;
	[_list addTableColumn:name];

	if ([self extColumnVisible])
	{
		NSTableColumn *ext = [[NSTableColumn alloc] initWithIdentifier:@"docListExt"];
		ext.title = kDlExtTitle;
		ext.resizingMask = NSTableColumnUserResizingMask;
		ext.minWidth = 20;
		ext.width = nppParams.getNppGUI()._fileSwitcherExtWidth;
		[_list addTableColumn:ext];
	}
	if ([self pathColumnVisible])
	{
		NSTableColumn *path = [[NSTableColumn alloc] initWithIdentifier:@"docListPath"];
		path.title = kDlPathTitle;
		path.resizingMask = NSTableColumnUserResizingMask;
		path.minWidth = 20;
		path.width = nppParams.getNppGUI()._fileSwitcherPathWidth;
		[_list addTableColumn:path];
	}

	[self resizeColumns:NSWidth(_scroll.contentView.bounds)];
}

// resizeColumns (:467-498) — the fixed columns keep their widths, the Name
// column absorbs the rest. The SM_CXVSCROLL term (:491-495) is inert here:
// AppKit overlays the scroller instead of taking it from the row width
// (Tier-3).
- (void)resizeColumns:(CGFloat)totalWidth
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const bool isExtColumn = !nppGUI._fileSwitcherWithoutExtColumn;
	const bool isPathColumn = !nppGUI._fileSwitcherWithoutPathColumn;
	const CGFloat extWidthDyn = nppGUI._fileSwitcherExtWidth;
	const CGFloat pathWidthDyn = nppGUI._fileSwitcherPathWidth;

	NSArray<NSTableColumn *> *cols = _list.tableColumns;
	NSInteger fixed = 0;
	NSInteger colIndex = 0;

	if (isExtColumn && colIndex + 1 < (NSInteger)cols.count)
	{
		cols[(NSUInteger)++colIndex].width = extWidthDyn;
		fixed += (NSInteger)extWidthDyn;
	}
	if (isPathColumn && colIndex + 1 < (NSInteger)cols.count)
	{
		cols[(NSUInteger)++colIndex].width = pathWidthDyn;
		fixed += (NSInteger)pathWidthDyn;
	}

	if (cols.count > 0)
		cols[0].width = MAX(40.0, totalWidth - fixed);
}

// HDN_ENDTRACK (:438-460) — the width is matched against the column TITLE,
// verbatim, so a dragged Name column stores nothing.
- (void)column:(NSString *)title didEndResizeTo:(NSInteger)width
{
	NppParameters &nppParams = NppParameters::getInstance();

	if ([title isEqualToString:kDlExtTitle])
		nppParams.getNppGUI()._fileSwitcherExtWidth = (int)width;
	else if ([title isEqualToString:kDlPathTitle])
		nppParams.getNppGUI()._fileSwitcherPathWidth = (int)width;
}

- (void)_columnDidResize:(NSNotification *)note
{
	// NSTableViewColumnDidResizeNotification's userInfo key (NSTableView.h:729).
	NSTableColumn *col = note.userInfo[@"NSTableColumn"];
	if (col != nil)
		[self column:col.title didEndResizeTo:(NSInteger)col.width];
}

- (void)_scrollFrameChanged:(NSNotification *)note
{
	[self resizeColumns:NSWidth(_scroll.contentView.bounds)];
}

// popupMenuCmd's toggles (:557-581) — flip the NppGUI field, then reload().
- (void)setExtColumn:(BOOL)isOn
{
	NppParameters::getInstance().getNppGUI()._fileSwitcherWithoutExtColumn = !isOn;
	[self panelReload];
}

- (void)setPathColumn:(BOOL)isOn
{
	NppParameters::getInstance().getNppGUI()._fileSwitcherWithoutPathColumn = !isOn;
	[self panelReload];
}

- (void)setGroupsEnabled:(BOOL)isOn
{
	NppParameters::getInstance().getNppGUI()._fileSwitcherDisableListViewGroups = !isOn;
	[self panelReload];
}

#pragma mark - The item list

// Notepad_plus::getTaskListInfo (Notepad_plus.cpp:6020-6044) — the current
// view's rows first, in tab order, then the other view's rows only while that
// view is visible. _currentIndex is the reference's hardcoded 0 (not the active
// tab's index), kept verbatim.
- (void)getTaskListInfo:(NppTaskListInfo *)tli
{
	int currentNbDoc = static_cast<int>(_viewManager.docTab->nbItem());
	int nonCurrentNbDoc = static_cast<int>(_viewManager.nonDocTab->nbItem());

	tli->_currentIndex = 0;

	if (![_viewManager viewVisible:[_viewManager otherView]])
		nonCurrentNbDoc = 0;

	for (int i = 0; i < currentNbDoc; ++i)
	{
		BufferID bufID = _viewManager.docTab->getBufferByIndex(static_cast<size_t>(i));
		Buffer *b = MainFileManager.getBufferByID(bufID);
		const int status = NppDlStatusOf(b);
		tli->_tlfsLst.push_back(NppTaskLstFnStatus([_viewManager currentView], i,
		                                          b->getFullPathName(), status,
		                                          (void *)bufID, b->getDocColorId()));
	}
	for (int i = 0; i < nonCurrentNbDoc; ++i)
	{
		BufferID bufID = _viewManager.nonDocTab->getBufferByIndex(static_cast<size_t>(i));
		Buffer *b = MainFileManager.getBufferByID(bufID);
		const int status = NppDlStatusOf(b);
		tli->_tlfsLst.push_back(NppTaskLstFnStatus([_viewManager otherView], i,
		                                          b->getFullPathName(), status,
		                                          (void *)bufID, b->getDocColorId()));
	}
}

// initList (:115-196) — the group view, the columns, the rows, then the
// current-item select/scroll pair.
- (void)initList
{
	// ListView_EnableGroupView (:121) is the _displayList interleaving below.
	[self rebuildColumns];

	NppTaskListInfo taskListInfo;
	[self getTaskListInfo:&taskListInfo];

	_rows.clear();
	for (size_t i = 0; i < taskListInfo._tlfsLst.size(); ++i)
	{
		NppDocListRow row;
		row._tlfs = taskListInfo._tlfsLst[i];   // the heap record's content
		row._iImage = taskListInfo._tlfsLst[i]._status;
		[self fillRowCells:row];
		_rows.push_back(row);
	}

	_currentIndex = taskListInfo._currentIndex;
	[self rebuildDisplayList];
	[self selectCurrentItem];
	[self ensureVisibleCurrentItem];
}

// The three cell texts, built exactly where the reference builds them
// (:163-191): the Name column is PathFindFileName(_fn) minus the extension when
// the Ext. column is on, Ext. is PathFindExtension(_fn) (the dot included) and
// Path is the drive+directory part.
- (void)fillRowCells:(NppDocListRow &)row
{
	const bool isExtColumn = [self extColumnVisible];
	const bool isPathColumn = [self pathColumnVisible];

	std::wstring fn = nppPathFindFileName(row._tlfs._fn);
	if (isExtColumn)
		fn = NppDlBaseName(fn);
	row._nameText = fn;

	row._extText = isExtColumn ? std::wstring(nppPathFindExtension(row._tlfs._fn))
	                           : std::wstring();
	row._pathText = isPathColumn ? NppDlDirectoryPart(row._tlfs._fn)
	                             : std::wstring();
}

// redrawItems (:216-220) — ListView_RedrawItems(0, nbItem - 1). The cell text
// colour is a per-view property on macOS, so the redraw re-applies it.
- (void)refreshList
{
	[self applyTextColors];
	[_list setNeedsDisplay:YES];
}

// VerticalFileSwitcherListView.h:80-83 — ListView_SetTextColor reaches the
// already-built cells through their text fields.
- (void)applyTextColors
{
	for (NSInteger displayRow = 0; displayRow < _list.numberOfRows; ++displayRow)
	{
		NSTableRowView *rowView = [_list rowViewAtRow:displayRow makeIfNecessary:NO];
		for (NSView *v in rowView.subviews)
		{
			if (![v isKindOfClass:[NSTableCellView class]])
				continue;
			((NSTableCellView *)v).textField.textColor = NppDlColorFrom(_fgColor);
		}
	}
}

// The interleaved content: one band per group in insertion order
// (ListView_InsertGroup MAIN_VIEW, then SUB_VIEW, :83-88), each followed by its
// rows unless the band is collapsed; with the group view off (:121) the rows
// form one flat list.
- (void)rebuildDisplayList
{
	// Remember the selection across the rebuild (the display indices move).
	NSMutableArray<NSNumber *> *kept = [NSMutableArray array];
	[_list.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger displayRow, BOOL *stop) {
		const NSInteger rowIndex = [self rowOfDisplayRow:(NSInteger)displayRow];
		if (rowIndex != -1)
			[kept addObject:@(rowIndex)];
	}];

	[_displayList removeAllObjects];

	const bool groupsOn = [self groupsEnabled];
	for (int iView = 0; iView < 2; ++iView)
	{
		NSMutableArray<NppDocListDisplayItem *> *items = [NSMutableArray array];
		for (size_t i = 0; i < _rows.size(); ++i)
		{
			if (_rows[i]._tlfs._iView != iView)
				continue;
			NppDocListDisplayItem *it = [NppDocListDisplayItem new];
			it.isGroupItem = NO;
			it.rowIndex = (NSInteger)i;
			[items addObject:it];
		}

		if (!groupsOn)
		{
			[_displayList addObjectsFromArray:items];
			continue;
		}

		// A group with no items draws no header band — the control has no
		// items to hang the header on.
		if (items.count == 0)
			continue;

		NppDocListDisplayItem *band = [NppDocListDisplayItem new];
		band.isGroupItem = YES;
		band.iView = iView;
		[_displayList addObject:band];
		if (!_groupCollapsed[iView])
			[_displayList addObjectsFromArray:items];
	}

	[_list reloadData];

	// Re-apply the selection at the new display indices.
	NSMutableIndexSet *sel = [NSMutableIndexSet indexSet];
	for (NSNumber *rowIndex in kept)
	{
		const NSInteger displayRow = [self displayRowOfRow:rowIndex.integerValue];
		if (displayRow != -1)
			[sel addIndex:(NSUInteger)displayRow];
	}
	if (sel.count > 0)
		[_list selectRowIndexes:sel byExtendingSelection:NO];
}

- (NSInteger)displayRowOfRow:(NSInteger)rowIndex
{
	for (NSInteger i = 0; i < (NSInteger)_displayList.count; ++i)
	{
		NppDocListDisplayItem *it = _displayList[(NSUInteger)i];
		if (!it.isGroupItem && it.rowIndex == rowIndex)
			return i;
	}
	return -1;
}

- (NSInteger)rowOfDisplayRow:(NSInteger)displayRow
{
	if (displayRow < 0 || displayRow >= (NSInteger)_displayList.count)
		return -1;
	const NppDocListDisplayItem *it = _displayList[(NSUInteger)displayRow];
	return it.isGroupItem ? -1 : it.rowIndex;
}

// find (:436-455) — the first row of (buffer, view).
- (NSInteger)find:(BufferID)bufferID view:(int)iView
{
	for (size_t i = 0; i < _rows.size(); ++i)
	{
		const NppTaskLstFnStatus &tlfs = _rows[i]._tlfs;
		if (tlfs._bufID == static_cast<void *>(bufferID) && tlfs._iView == iView)
			return (NSInteger)i;
	}
	return -1;
}

// add (:360-401) — append at the end, _currentIndex = the new index, the
// payload's status/docColor stay 0/-1 while the icon shows the buffer's real
// status (the reference's TaskLstFnStatus(iView, 0, path, 0, bufID, -1) against
// item.iImage = the real status, kept verbatim), then selectCurrentItem.
- (NSInteger)addRow:(BufferID)bufferID view:(int)iView
{
	Buffer *buf = MainFileManager.getBufferByID(bufferID);

	_currentIndex = (NSInteger)_rows.size();

	NppDocListRow row;
	row._tlfs = NppTaskLstFnStatus(iView, 0, buf->getFullPathName(), 0, bufferID, -1);
	row._iImage = NppDlStatusOf(buf);
	[self fillRowCells:row];
	_rows.push_back(row);

	[self rebuildDisplayList];
	[self selectCurrentItem];
	return _currentIndex;
}

// newItem (:238-246).
- (NSInteger)newItem:(BufferID)bufferID view:(int)iView
{
	const NSInteger i = [self find:bufferID view:iView];
	return i == -1 ? [self addRow:bufferID view:iView] : i;
}

// remove (:404-415) + closeItem (:333-339).
- (NSInteger)closeItem:(BufferID)bufferID view:(int)iView
{
	const NSInteger i = [self find:bufferID view:iView];
	if (i != -1)
	{
		_rows.erase(_rows.begin() + i);
		[self rebuildDisplayList];
	}
	return i;
}

// activateItem (:341-358) — clear every selection (the redraw-suppressed state
// reset), then newItem + selectCurrentItem + ensureVisibleCurrentItem.
- (void)activateItem:(BufferID)bufferID view:(int)iView
{
	[_list selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];

	_currentIndex = [self newItem:bufferID view:iView];
	[self selectCurrentItem];
	[self ensureVisibleCurrentItem];
}

// setItemIconStatus (:248-292) — every row of the buffer gets the name text
// from Buffer::getFileName(), the fresh status icon and the Ext./Path cells, and
// the payload's _fn follows getFullPathName().
- (void)setItemIconStatus:(BufferID)bufferID
{
	Buffer *buf = MainFileManager.getBufferByID(bufferID);
	if (buf == nullptr)
		return;

	const bool isExtColumn = [self extColumnVisible];
	const bool isPathColumn = [self pathColumnVisible];

	std::wstring fn = nppPathFindFileName(buf->getFileName());
	if (isExtColumn)
		fn = NppDlBaseName(fn);

	const int iImage = NppDlStatusOf(buf);

	for (NppDocListRow &row : _rows)
	{
		if (row._tlfs._bufID != static_cast<void *>(bufferID))
			continue;

		row._tlfs._fn = buf->getFullPathName();
		row._nameText = fn;
		row._iImage = iImage;
		if (isExtColumn)
			row._extText = std::wstring(nppPathFindExtension(buf->getFileName()));
		if (isPathColumn)
			row._pathText = NppDlDirectoryPart(buf->getFullPathName());
	}

	[self refreshList];
}

// setItemColor (:294-316) — the payload's _docColor, then redraw().
- (void)setItemColor:(BufferID)bufferID
{
	Buffer *buf = MainFileManager.getBufferByID(bufferID);
	if (buf == nullptr)
		return;

	for (NppDocListRow &row : _rows)
	{
		if (row._tlfs._bufID == static_cast<void *>(bufferID))
			row._tlfs._docColor = buf->getDocColorId();
	}

	[self updateRowColors];
}

- (void)updateRowColors
{
	for (NSInteger displayRow = 0; displayRow < _list.numberOfRows; ++displayRow)
	{
		NSTableRowView *rowView = [_list rowViewAtRow:displayRow makeIfNecessary:NO];
		if (![rowView isKindOfClass:[NppDocListRowView class]])
			continue;

		const NSInteger rowIndex = [self rowOfDisplayRow:(NSInteger)displayRow];
		if (rowIndex == -1)
			continue;

		NppDocListRowView *rv = (NppDocListRowView *)rowView;
		rv->_hasRowColor = _rows[(size_t)rowIndex]._tlfs._docColor != -1;
		rv->_rowColor = [self rowColorAtIndex:rowIndex];
	}
	[_list setNeedsDisplay:YES];
}

// listViewNotifyCustomDraw :148-157 — the row's background is the document's
// individual tab colour (unsaturated), 0xFFFFFF when it has none.
- (COLORREF)rowColorAtIndex:(NSInteger)rowIndex
{
	const int colorID = _rows[(size_t)rowIndex]._tlfs._docColor;
	if (colorID == -1)
		return 0xFFFFFF;
	return NppParameters::getInstance().getIndividualTabColor(colorID,
	                                                          NppDlIsThemeDark() == YES,
	                                                          false);
}

// getFullFilePath (:318-331) — the LVN_GETINFOTIP text. The reference's
// `i > nbItem` bound (not >=) is kept verbatim: i == nbItem passes the guard
// and reads the item past the end, which the port answers as the empty path
// (the documented Tier-2 reading of the Windows out-of-range LVITEM read).
- (NSString *)getFullFilePath:(NSUInteger)i
{
	if (i > _rows.size())
		return @"";
	if (i >= _rows.size())
		return @"";
	return NppDlStr(_rows[i]._tlfs._fn);
}

- (BufferID)getBufferInfoFromIndex:(NSInteger)index view:(int *)iView
{
	if (index < 0 || index >= (NSInteger)_rows.size())
		return BUFFER_INVALID;
	if (iView != nullptr)
		*iView = _rows[(size_t)index]._tlfs._iView;
	return static_cast<BufferID>(_rows[(size_t)index]._tlfs._bufID);
}

- (NSInteger)nbItem
{
	return (NSInteger)_rows.size();
}

- (const NppDocListRow *)rowAtIndex:(NSInteger)index
{
	if (index < 0 || index >= (NSInteger)_rows.size())
		return nullptr;
	return &_rows[(size_t)index];
}

- (NSInteger)currentIndex
{
	return _currentIndex;
}

- (BOOL)isGroupCollapsed:(NSInteger)iView
{
	return (iView >= 0 && iView < 2) ? _groupCollapsed[iView] : NO;
}

- (NSInteger)nbDisplayRows
{
	return (NSInteger)_displayList.count;
}

- (NSInteger)nbColumns
{
	return (NSInteger)_list.tableColumns.count;
}

- (void)selectDisplayRows:(NSIndexSet *)displayRows
{
	[_list selectRowIndexes:displayRows byExtendingSelection:NO];
}

- (void)columnClicked:(NSInteger)columnIndex
{
	_lastSortingDirection = [self setHeaderOrder:(int)columnIndex];
	_lastSortingColumn = (int)columnIndex;

	if (_lastSortingDirection != NppSortDirection::NONE)
		[self startColumnSort];
	else
	{
		[self reload];
		[self updateHeaderArrow];
	}
}

#pragma mark - Sorting

// setHeaderOrder (:620-657) — NONE -> UP -> DOWN -> NONE, and a click on a
// different column clears the previous column's arrow + direction first.
- (NppSortDirection)setHeaderOrder:(int)columnIndex
{
	if (_lastSortingColumn != columnIndex && _lastSortingDirection != NppSortDirection::NONE)
	{
		if (_lastSortingColumn < (int)_list.tableColumns.count && _lastSortingColumn >= 0)
			_list.tableColumns[(NSUInteger)_lastSortingColumn].sortDescriptorPrototype = nil;
		_lastSortingDirection = NppSortDirection::NONE;
	}

	if (_lastSortingDirection == NppSortDirection::NONE)
		return NppSortDirection::UP;
	if (_lastSortingDirection == NppSortDirection::UP)
		return NppSortDirection::DOWN;
	return NppSortDirection::NONE;
}

// updateHeaderArrow (:658-680) — HDF_SORTUP / HDF_SORTDOWN become the native
// header indicator (Tier-3).
- (void)updateHeaderArrow
{
	if (_lastSortingColumn < 0 || _lastSortingColumn >= (NSInteger)_list.tableColumns.count)
		return;

	NSTableColumn *col = _list.tableColumns[(NSUInteger)_lastSortingColumn];
	switch (_lastSortingDirection)
	{
		case NppSortDirection::UP:
			col.sortDescriptorPrototype = [NSSortDescriptor sortDescriptorWithKey:col.title
			                                                            ascending:YES];
			break;
		case NppSortDirection::DOWN:
			col.sortDescriptorPrototype = [NSSortDescriptor sortDescriptorWithKey:col.title
			                                                            ascending:NO];
			break;
		case NppSortDirection::NONE:
			col.sortDescriptorPrototype = nil;
			break;
	}
}

// ListViewCompareProc (:52-68) — the clicked column's cell text through lstrcmp
// (a plain code-unit compare, so case-sensitive), negated when sorting DOWN.
- (NSComparisonResult)compareRow:(NSInteger)lhs withRow:(NSInteger)rhs column:(int)columnIndex
{
	const NppDocListRow &a = _rows[(size_t)lhs];
	const NppDocListRow &b = _rows[(size_t)rhs];

	std::wstring textA, textB;
	switch (columnIndex)
	{
		case 1:  textA = a._extText;  textB = b._extText;  break;
		case 2:  textA = a._pathText; textB = b._pathText; break;
		default: textA = a._nameText; textB = b._nameText; break;
	}

	const int result = (textA < textB) ? -1 : (textB < textA ? 1 : 0);
	const int ordered = (_lastSortingDirection == NppSortDirection::UP) ? result : (0 - result);

	return ordered < 0 ? NSOrderedAscending : (ordered > 0 ? NSOrderedDescending : NSOrderedSame);
}

// startColumnSort (:99-118) — reset the sort when its column disappeared with
// a just-disabled column, then sort the item array and update the arrow.
- (void)startColumnSort
{
	const int columnCount = (int)_list.tableColumns.count;
	if (_lastSortingColumn >= columnCount)
	{
		_lastSortingColumn = 0;
		_lastSortingDirection = NppSortDirection::NONE;
	}

	if (_lastSortingDirection != NppSortDirection::NONE)
	{
		// ListView_SortItemsEx reorders the item array in place; the group
		// membership travels with each item (it is part of the payload), and
		// the sort is stable, as ListView_SortItemsEx is.
		std::vector<int> order(_rows.size());
		for (size_t i = 0; i < order.size(); ++i)
			order[(size_t)i] = (int)i;

		std::stable_sort(order.begin(), order.end(), [self](int lhs, int rhs) {
			return [self compareRow:lhs withRow:rhs column:_lastSortingColumn] == NSOrderedAscending;
		});

		std::vector<NppDocListRow> sorted;
		sorted.reserve(order.size());
		for (int i : order)
			sorted.push_back(_rows[(size_t)i]);
		_rows.swap(sorted);
	}

	[self updateHeaderArrow];
	[self rebuildDisplayList];
}

// LVN_COLUMNCLICK (:422-437) — setHeaderOrder runs BEFORE _lastSortingColumn
// is assigned (so it still sees the previous column, verbatim), and the NONE
// case reloads instead of sorting.
- (void)tableView:(NSTableView *)tableView didClickTableColumn:(NSTableColumn *)tableColumn
{
	[self columnClicked:(NSInteger)[tableView.tableColumns indexOfObject:tableColumn]];
}

// VerticalFileSwitcher::reload (:106-109) — the list reload, then the sort
// replay (a sort survives the rebuild only because startColumnSort re-sorts).
- (void)panelReload
{
	[self reload];
	[self startColumnSort];
}

// VerticalFileSwitcherListView::reload (:198-214) — removeAll + initList +
// resizeColumns + ensureVisibleCurrentItem. The WM_SETREDRAW pair is a Win32
// repaint detail (Tier-4: AppKit coalesces the rebuild into one display pass).
- (void)reload
{
	_rows.clear();
	[_displayList removeAllObjects];
	[self initList];

	[self resizeColumns:NSWidth(_scroll.contentView.bounds)];
	[self ensureVisibleCurrentItem];
}

// updateTabOrder (:111-115) — a tab-order change refreshes the list only while
// no column sort is active.
- (void)updateTabOrder
{
	if (_lastSortingDirection == NppSortDirection::NONE)
		[self reload];
}

- (int)lastSortingColumn
{
	return _lastSortingColumn;
}

- (NppSortDirection)lastSortingDirection
{
	return _lastSortingDirection;
}

#pragma mark - Selection

// nbSelectedFiles (.h:63-65) — LVM_GETSELECTEDCOUNT counts items, and the group
// bands are not items.
- (NSInteger)nbSelectedFiles
{
	__block NSInteger n = 0;
	[_list.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger displayRow, BOOL *stop) {
		if ([self rowOfDisplayRow:(NSInteger)displayRow] != -1)
			++n;
	}];
	return n;
}

- (BOOL)isRowSelected:(NSInteger)displayRow
{
	return [_list.selectedRowIndexes containsIndex:(NSUInteger)displayRow];
}

// getSelectedFiles (:500-522) — the selected rows in item order, or, with
// reverse, every row that is NOT selected (the "Close Other files" set).
- (std::vector<BufferViewInfo>)getSelectedFiles:(BOOL)reverse
{
	std::vector<BufferViewInfo> files;

	for (NSInteger displayRow = 0; displayRow < (NSInteger)_displayList.count; ++displayRow)
	{
		const NSInteger rowIndex = [self rowOfDisplayRow:(NSInteger)displayRow];
		if (rowIndex == -1)
			continue;

		const bool isChosen = reverse ? ![self isRowSelected:displayRow]
		                              : [self isRowSelected:displayRow];
		if (isChosen)
		{
			const NppTaskLstFnStatus &tlfs = _rows[(size_t)rowIndex]._tlfs;
			files.emplace_back(static_cast<BufferID>(tlfs._bufID), tlfs._iView);
		}
	}

	return files;
}

- (void)selectCurrentItem
{
	const NSInteger displayRow = [self displayRowOfRow:_currentIndex];
	if (displayRow != -1)
	{
		[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)displayRow]
		     byExtendingSelection:NO];
	}
}

- (void)ensureVisibleCurrentItem
{
	const NSInteger displayRow = [self displayRowOfRow:_currentIndex];
	if (displayRow != -1)
		[_list scrollRowToVisible:displayRow];
}

#pragma mark - The list's mouse / keyboard actions

// activateDoc (:590-607) — NPPM_GETPOSFROMBUFFERID + NPPM_ACTIVATEDOC, i.e.
// switchEditViewTo(view) then activate that tab (NppBigSwitch.cpp:1519-1527);
// the pair the panel already holds is the answer, and "already current" is a
// no-op (the reference's first guard).
- (void)activateDoc:(const NppTaskLstFnStatus &)tlfs
{
	const int view = tlfs._iView;
	BufferID bufferID = static_cast<BufferID>(tlfs._bufID);

	if (bufferID == _viewManager.docTab->activeBuffer() && view == [_viewManager currentView])
		return;

	[_viewManager activateBuffer:bufferID whichOne:view];
}

// closeDoc (:608-619) — NPPM_INTERNAL_CLOSEDOC on the (view, index) pair: "Close
// a document without switching to it" (NppBigSwitch.cpp:1543-1551), which the
// view manager's doClose: answers for the same buffer.
- (void)closeDoc:(const NppTaskLstFnStatus &)tlfs
{
	[_viewManager doClose:static_cast<BufferID>(tlfs._bufID) whichOne:tlfs._iView];
}

- (const NppTaskLstFnStatus *)tlfsAtDisplayRow:(NSInteger)displayRow
{
	const NSInteger rowIndex = [self rowOfDisplayRow:(NSInteger)displayRow];
	if (rowIndex == -1)
		return nullptr;
	return &_rows[(size_t)rowIndex]._tlfs;
}

- (void)listClickedRow:(NSInteger)row controlOrShift:(BOOL)held
{
	// NM_CLICK (:352-359) — Ctrl/Shift keep the multi-selection, and a click
	// outside any item (iItem == -1) does nothing.
	if (held || row == -1)
		return;

	const NppTaskLstFnStatus *tlfs = [self tlfsAtDisplayRow:row];
	if (tlfs != nullptr)
		[self activateDoc:*tlfs];
}

- (void)listDoubleClickedRow:(NSInteger)row
{
	// NM_DBLCLK (:339-348) — the empty area double-clicked is "New".
	if (row == -1)
		[_dispatcher command:IDM_FILE_NEW];
}

- (void)listMiddleClickedRow:(NSInteger)row
{
	const NppTaskLstFnStatus *tlfs = [self tlfsAtDisplayRow:row];
	if (tlfs != nullptr)
		[self closeDoc:*tlfs];
}

- (void)listActivatedSelectedRow
{
	// LVN_KEYDOWN / VK_RETURN (:465-478) — ListView_GetSelectionMark is the
	// selection mark; -1 (no selection) does nothing.
	const NSInteger mark = _list.selectedRow;
	if (mark == -1)
		return;

	const NppTaskLstFnStatus *tlfs = [self tlfsAtDisplayRow:mark];
	if (tlfs != nullptr)
		[self activateDoc:*tlfs];
}

// NM_RCLICK (:371-409) then WM_CONTEXTMENU (:499-509).
- (void)listRightClickedRow:(NSInteger)row fromHeader:(BOOL)fromHeader
              atScreenPoint:(NSPoint)screenPoint
{
	// The header's right-click only sets colHeaderRClick (:376-380).
	if (fromHeader)
	{
		_colHeaderRClick = YES;
		[self trackColumnsPopupAtScreen:screenPoint];
		_colHeaderRClick = NO;
		return;
	}

	// A Win32 right-click moves the selection to the row under the cursor
	// before NM_RCLICK is sent.
	if (row != -1 && ![self isRowSelected:row])
		[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]
		     byExtendingSelection:NO];

	if ([self nbSelectedFiles] == 1)
	{
		const NppTaskLstFnStatus *tlfs = [self tlfsAtDisplayRow:row];
		if (tlfs != nullptr)
			[self activateDoc:*tlfs];
	}

	if ([self nbSelectedFiles] >= 1)
	{
		// The redirected NM_RCLICK (":404) — Notepad_plus shows the multi-file
		// popup only when MORE than one row is selected
		// (NppNotification.cpp:1081-1102).
		if ([self nbSelectedFiles] > 1)
			[self trackMultiFilePopupAtScreen:screenPoint];
		return;
	}

	// WM_CONTEXTMENU (:501-508) — nothing selected: the columns menu.
	[self trackColumnsPopupAtScreen:screenPoint];
}

// LVGS_COLLAPSIBLE's toggle (from the group row view).
- (void)groupBandClicked:(NSInteger)iView
{
	if (iView < 0 || iView > 1)
		return;
	_groupCollapsed[iView] = !_groupCollapsed[iView];
	[self rebuildDisplayList];
}

#pragma mark - The popup menus

// initPopupMenus + WM_CONTEXTMENU's TrackPopupMenu (:501-506) and
// WM_COMMAND -> popupMenuCmd (:511-515).
- (void)trackColumnsPopupAtScreen:(NSPoint)screenPoint
{
	const NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	NSMenu *menu = [[NSMenu alloc] initWithTitle:DL_PANELTITLE];

	NSMenuItem *ext = [menu addItemWithTitle:_globalMenuTitles[0]
	                                  action:@selector(_popupExt:)
	                           keyEquivalent:@""];
	ext.target = self;
	// The check marks are the NOT-without flags (:545-546).
	ext.state = nppGUI._fileSwitcherWithoutExtColumn ? NSControlStateValueOff
	                                                : NSControlStateValueOn;

	NSMenuItem *path = [menu addItemWithTitle:_globalMenuTitles[1]
	                                   action:@selector(_popupPath:)
	                            keyEquivalent:@""];
	path.target = self;
	path.state = nppGUI._fileSwitcherWithoutPathColumn ? NSControlStateValueOff
	                                                   : NSControlStateValueOn;

	[menu addItem:[NSMenuItem separatorItem]];

	NSMenuItem *groups = [menu addItemWithTitle:_globalMenuTitles[3]
	                                     action:@selector(_popupGroups:)
	                              keyEquivalent:@""];
	groups.target = self;
	groups.state = nppGUI._fileSwitcherDisableListViewGroups ? NSControlStateValueOff
	                                                         : NSControlStateValueOn;

	// TrackPopupMenu at the cursor (TPM_LEFTALIGN) — the native equivalent
	// pops up at the screen point.
	[menu popUpMenuPositioningItem:nil atLocation:screenPoint inView:nil];
}

- (void)_popupExt:(id)sender    { [self popupMenuCmd:kDlPopupColumnExtId]; }
- (void)_popupPath:(id)sender   { [self popupMenuCmd:kDlPopupColumnPathId]; }
- (void)_popupGroups:(id)sender { [self popupMenuCmd:kDlPopupListGroupsId]; }

// popupMenuCmd (:553-583) — flip the NppGUI field, re-check the item (the
// native menu is rebuilt on every popup), then reload().
- (void)popupMenuCmd:(NSInteger)cmdID
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	switch (cmdID)
	{
		case kDlPopupColumnExtId:
		{
			bool &isExtColumn = nppGUI._fileSwitcherWithoutExtColumn;
			isExtColumn = !isExtColumn;
			[self panelReload];
			break;
		}
		case kDlPopupColumnPathId:
		{
			bool &isPathColumn = nppGUI._fileSwitcherWithoutPathColumn;
			isPathColumn = !isPathColumn;
			[self panelReload];
			break;
		}
		case kDlPopupListGroupsId:
		{
			bool &isListViewGroups = nppGUI._fileSwitcherDisableListViewGroups;
			isListViewGroups = !isListViewGroups;
			[self panelReload];
			break;
		}
		default:
			break;
	}
}

// NppNotification.cpp:1083-1102 — the multi-file popup the redirected NM_RCLICK
// shows when more than one row is selected. The four items are the
// IDM_DOCLIST_* commands (NppCommands.cpp:360-390).
- (void)trackMultiFilePopupAtScreen:(NSPoint)screenPoint
{
	NSMenu *menu = [[NSMenu alloc] initWithTitle:DL_PANELTITLE];

	struct Item { NSInteger cmd; NSString *title; };
	const Item items[] = {
		{ IDM_DOCLIST_FILESCLOSE,       @"Close Selected files"  },
		{ IDM_DOCLIST_FILESCLOSEOTHERS, @"Close Other files"     },
		{ IDM_DOCLIST_COPYNAMES,        @"Copy Selected Names"   },
		{ IDM_DOCLIST_COPYPATHS,        @"Copy Selected Pathnames" },
	};

	for (const Item &it : items)
	{
		NSMenuItem *mi = [menu addItemWithTitle:it.title
		                                 action:@selector(_multiFileCommand:)
		                          keyEquivalent:@""];
		mi.target = self;
		mi.tag = it.cmd;
	}

	[menu popUpMenuPositioningItem:nil atLocation:screenPoint inView:nil];
}

- (void)_multiFileCommand:(NSMenuItem *)item
{
	[_dispatcher command:item.tag];
}

#pragma mark - NppDockablePanel (launchDocumentListPanel, Notepad_plus.cpp:7619-7671)

- (NSView *)panelContentView { return _content; }

- (NSInteger)panelDlgID { return IDM_VIEW_DOCLIST; }     // data.dlgID (:7654)

- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSUInteger)panelUMask
{
	// data.uMask (:7645) — the LEFT container, a tab icon and the panel's own
	// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag, which
	// the port resolves with the appearance switch (Phase 55): the palette
	// drives the dock caption and the panel chrome globally, so the flag needs
	// no per-panel state).
	return DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"doclist-panel"); }   // :7647

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window — here the
	// IDD_DOCLIST dialog's 142x324 dialog units, the same modest default the
	// Function List panel uses (DockingManager.cpp:590-593).
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 200, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:333-337) — SendMessage(_hParent, WM_COMMAND, IDM_VIEW_DOCLIST).
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_VIEW_DOCLIST];
	return YES;
}

// VerticalFileSwitcher::display (:584-589) — DockingDlgInterface::display plus
// the ensureVisibleCurrentItem the panel's own override adds ("without this call
// the current item may stay above visible area after the program startup").
- (void)display:(BOOL)willBeShown
{
	[_docking showDockablePanel:self visible:willBeShown];
	[self ensureVisibleCurrentItem];
}

- (void)display { [self display:YES]; }

- (BOOL)isVisible
{
	NSWindow *w = _content.window;
	return w != nil && [w isVisible] && ![_content isHiddenOrHasHiddenAncestor];
}

- (void)grabFocus
{
	[_content.window makeFirstResponder:_list];
}

#pragma mark - Colours (launchDocumentListPanel :7668-7670)

// VerticalFileSwitcher.h:117-145 — the list's colours plus the static _bgColor
// the dark-mode group band fills itself with.
- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_list.backgroundColor = NppDlColorFrom(bgColour);   // ListView_SetBkColor

	const int r = (int)(bgColour & 0xFF);
	const int g = (int)((bgColour >> 8) & 0xFF);
	const int b = (int)((bgColour >> 16) & 0xFF);

	// "main color is blue / but difference must be high / can have similar blue
	// color as header" (:126-129).
	const int bAdjusted = std::max(0, b - kDlBlueDifference);
	if (bAdjusted > r && bAdjusted > g)
	{
		// NppDarkMode.cpp's calculatePerceivedLighness in the reference's
		// fixed-point form (:138) — RGB(grayscale, grayscale, grayscale).
		const int grayscale = (r * 218 + g * 732 + b * 74) >> 10;
		const COLORREF grey = (COLORREF)((grayscale << 16) | (grayscale << 8) | grayscale);
		gDocListBgColor = NppDlColorAdjustLuma(grey, kDlLuminanceIncrementBy);
	}
	else
	{
		gDocListBgColor = NppDlColorAdjustLuma(bgColour, kDlLuminanceIncrementBy);
	}

	[_list setNeedsDisplay:YES];
}

// VerticalFileSwitcher.h:147-149 -> VerticalFileSwitcherListView.h:80-83 —
// ListView_SetTextColor on the editor's default foreground.
- (void)setForegroundColor:(COLORREF)fgColor
{
	_fgColor = fgColor;
	[self refreshList];
}

// NPPM_INTERNAL_REFRESHDARKMODE (:232-236) — the Phase-55 seam.
- (void)refreshDarkMode
{
	[self updateRowColors];
}

#pragma mark - Table data source / delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return (NSInteger)_displayList.count;
}

- (BOOL)tableView:(NSTableView *)tableView isGroupTableRow:(NSInteger)row
{
	// The row-index guards below are the native-side contract for a data
	// source that reloads: AppKit re-consults these methods for rows its
	// cached count still believes in (selection restores, height passes).
	if (row < 0 || row >= (NSInteger)_displayList.count)
		return NO;
	return _displayList[(NSUInteger)row].isGroupItem;
}

// The bands are not items, so they never join the selection
// (LVM_GETSELECTEDCOUNT / getSelectedFiles only ever see documents).
- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
	if (row < 0 || row >= (NSInteger)_displayList.count)
		return NO;
	return !_displayList[(NSUInteger)row].isGroupItem;
}

- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)tableColumn
                                          row:(NSInteger)row
{
	return NO;   // the panel never edits an item's label
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
	if (row < 0 || row >= (NSInteger)_displayList.count)
		return kDlRowHeight;
	return _displayList[(NSUInteger)row].isGroupItem ? kDlGroupHeight : kDlRowHeight;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	// AppKit may ask for a row its cached count still believes in (a selection
	// change landing between reloadData passes); the reference's control just
	// never paints a missing item, the native table needs the explicit guard.
	if (row < 0 || row >= (NSInteger)_displayList.count)
		return [[NSTableRowView alloc] initWithFrame:NSZeroRect];

	const NppDocListDisplayItem *item = _displayList[(NSUInteger)row];

	if (item.isGroupItem)
	{
		NppDocListGroupRowView *rv = [[NppDocListGroupRowView alloc] initWithFrame:NSZeroRect];
		rv->_iView = item.iView;
		rv->_collapsed = _groupCollapsed[item.iView];
		rv->_owner = self;
		return rv;
	}

	NppDocListRowView *rv = [[NppDocListRowView alloc] initWithFrame:NSZeroRect];
	const NppTaskLstFnStatus &tlfs = _rows[(size_t)item.rowIndex]._tlfs;
	rv->_hasRowColor = tlfs._docColor != -1;
	rv->_rowColor = [self rowColorAtIndex:item.rowIndex];
	return rv;
}

- (nullable NSTableCellView *)tableView:(NSTableView *)tableView
                   viewForTableColumn:(nullable NSTableColumn *)tableColumn
                                  row:(NSInteger)row
{
	// Same stale-row guard as the row view factory above.
	if (row < 0 || row >= (NSInteger)_displayList.count)
		return nil;

	const NppDocListDisplayItem *item = _displayList[(NSUInteger)row];
	if (item.isGroupItem)
		return nil;   // the band row view draws the whole row

	const NppDocListRow &row2 = _rows[(size_t)item.rowIndex];
	const NSInteger columnIndex = [tableView.tableColumns indexOfObject:tableColumn];

	NSTableCellView *cell = [tableView makeViewWithIdentifier:@"dlCell" owner:self];
	if (cell == nil)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSZeroRect];
		cell.identifier = @"dlCell";

		NSTextField *field = [[NSTextField alloc] initWithFrame:NSZeroRect];
		field.drawsBackground = NO;
		field.bordered = NO;
		field.editable = NO;
		field.selectable = NO;
		field.lineBreakMode = NSLineBreakByClipping;
		field.font = tableView.font;
		cell.textField = field;
		[cell addSubview:field];

		NSImageView *iv = [[NSImageView alloc] initWithFrame:NSZeroRect];
		iv.imageScaling = NSImageScaleNone;
		cell.imageView = iv;
		[cell addSubview:iv];
	}

	// The three columns' texts (LVITEM pszText + the two SetItemText calls).
	cell.textField.stringValue = columnIndex == 0 ? NppDlStr(row2._nameText)
	                   : (columnIndex == 1 ? NppDlStr(row2._extText)
	                                       : NppDlStr(row2._pathText));
	cell.textField.textColor = NppDlColorFrom(_fgColor);
	cell.imageView.image = columnIndex == 0
		? [NSImage imageNamed:NppDlStatusImage(row2._iImage)]
		: nil;

	if (columnIndex == 0)
	{
		cell.imageView.frame = NSMakeRect(kDlCellInset, (kDlRowHeight - kDlIconSize) / 2.0,
		                                  kDlIconSize, kDlIconSize);
		cell.textField.frame = NSMakeRect(kDlCellInset + kDlIconSize + kDlIconTextGap, 0,
		                                  MAX(0.0, tableColumn.width - kDlIconSize -
		                                          kDlIconTextGap - 2 * kDlCellInset),
		                                  kDlRowHeight);
	}
	else
	{
		cell.imageView.frame = NSZeroRect;
		cell.textField.frame = NSMakeRect(kDlCellInset, 0,
		                                  MAX(0.0, tableColumn.width - kDlCellInset),
		                                  kDlRowHeight);
	}

	return cell;
}

// LVN_GETINFOTIP (:411-420) — LVS_EX_INFOTIP shows the row's full path; the
// reference's iItem == -1 early return is the -1 row check here.
- (NSString *)tableView:(NSTableView *)tableView
     toolTipForCell:(NSTableCellView *)cell
               rect:(NSRectPointer)rect
        tableColumn:(nullable NSTableColumn *)tableColumn
                row:(NSInteger)row
      mouseLocation:(NSPoint)mouseLocation
{
	if ([self rowOfDisplayRow:row] == -1)
		return @"";
	return [self getFullFilePath:(NSUInteger)[self rowOfDisplayRow:row]];
}

@end
