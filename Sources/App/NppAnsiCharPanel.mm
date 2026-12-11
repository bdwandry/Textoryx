// NppAnsiCharPanel.mm — the ASCII Codes Insertion panel (see the header for the
// Windows source map). Every method below carries the ansiCharPanel.cpp /
// asciiListView.cpp line numbers it ports; the reference's quirks are kept
// verbatim, including the 256-row walk that never skips the C0 controls, the
// "row index is the byte, but only in column 2" double-click rule, the
// `char2insert < 128 ? 1 : strlen(...)` length pick, the 10-byte conversion
// buffers that cap what one insert can carry, the `swprintf` size mismatch
// between the two HTML-hexadecimal calls (bufSize 8 in one branch, bufSizeHex 9
// in the other — both happen to fit, so the difference is invisible), the empty
// HTML name for '~' (126) and the missing entries for 129/141/143/144/157, and
// the fact that the HTML columns are only filled for code page 0 and 1252.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppAnsiCharPanel.h"
#import "NppDarkModeSupport.h"   // nppPanelIcon (Phase 55)
#include "NppDarkMode.h"         // isThemeDark + the palette (Phase 55)

#include <cstring>
#include <string>
#include <vector>

#include "Scintilla.h"

#include "NppCommon.h"                  // wstring2string, string2wstring
#include "Parameters.h"                 // NppParameters
#include "WcharMbcsConvertor.h"         // the MultiByteToWideChar + WideCharToMultiByte pair
#include "menuCmdID.h"                  // IDM_EDIT_CHAR_PANEL

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppEditorView.h"
#import "NppViewManager.h"

// ---------------------------------------------------------------------------
// Metrics (Tier-3, measured from the Windows reference — see the Phase-50
// entry in docs/PLATFORM_MAPPING.md).
// ---------------------------------------------------------------------------

// The row pitch is 14px on Windows (the 8pt "MS Sans Serif" dialog font plus the
// list's own slack, measured at 100% scaling: the row grid is exactly 28 device
// px on a 2x display). The port's established dialog-font mapping is the 11pt
// system font, which every other plain report-mode list in the port pairs with
// an 18pt row (NppClipboardHistoryPanel.mm:35-39, NppDocListPanel.mm:28-34).
static const CGFloat kAcRowHeight = 18;

// The cell text's left inset: the reference's row text starts ~5px inside the
// cell edge (the cell margin + the label indent + the glyph's own side bearing,
// measured on the same surface as the Clipboard History panel's kCbhCellInset).
static const CGFloat kAcCellInset = 5;

// LVS_EX_BORDERSELECT's rectangle: 2px horizontal / 1px vertical inset, drawn by
// Win32 DrawFocusRect with R2_NOTXORPEN, which over the selection fill reads as
// the fill's inverse (the measurement the Clipboard History panel documents).
static const CGFloat kAcFocusInsetX = 2;
static const CGFloat kAcFocusInsetY = 1;

// ansiCharPanel.cpp:57-62 — the six getAttrNameStr defaults. The
// NativeLangSpeaker overrides join the localization phase (Phase 61); these are
// what an English install draws.
static NSString *const kAcTitleValue = @"Value";
static NSString *const kAcTitleHex = @"Hex";
static NSString *const kAcTitleChar = @"Character";
static NSString *const kAcTitleHtmlName = @"HTML Name";
static NSString *const kAcTitleHtmlNumber = @"HTML Decimal";
static NSString *const kAcTitleHtmlHexNumber = @"HTML Hexadecimal";

// ansiCharPanel.cpp:109/114 — `wchar_t buffer[10]` + `item.cchTextMax = 10`:
// ListView_GetItem hands back at most 9 characters of the cell.
static const NSUInteger kAcCellTextMax = 9;

// ---------------------------------------------------------------------------
// Colour helpers (the same decodes the Clipboard History panel uses).
// ---------------------------------------------------------------------------

// COLORREF (0x00BBGGRR, NppColors.h) -> NSColor — the same decode the Function
// List, Document List and Clipboard History panels use (NppDocListPanel.mm:73-80).
static NSColor *NppAcColorFrom(COLORREF c)
{
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1.0];
}

// The inverse of a colour — Win32 DrawFocusRect paints with R2_NOTXORPEN, so a
// focus rectangle over the highlight fill reads as the fill's complement.
static NSColor *NppAcInverse(NSColor *c)
{
	NSColor *rgb = [c colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: c;
	return [NSColor colorWithSRGBRed:1.0 - rgb.redComponent
	                           green:1.0 - rgb.greenComponent
	                            blue:1.0 - rgb.blueComponent
	                           alpha:1.0];
}

// COLOR_HIGHLIGHT as the reference's list draws it (measured #4F94F3 on the
// Windows panel) and the grey LVS_SHOWSELALWAYS leaves behind while the list is
// not the focus control. AppKit's own highlight is a different blue, so the row
// view paints the fill itself (see NppAcRowView).
static const COLORREF kAcHighlight = 0x00F3944F;     // RGB(0x4F, 0x94, 0xF3)
static const COLORREF kAcSelInactive = 0x00D9D9D9;   // RGB(0xD9, 0xD9, 0xD9)

static NSColor *NppAcSelectionColor(BOOL emphasized)
{
	return NppAcColorFrom(emphasized ? kAcHighlight : kAcSelInactive);
}

// std::wstring -> NSString.
static NSString *NppAcStr(const std::wstring &w)
{
	const std::string u8 = wstring2string(w);
	return [NSString stringWithUTF8String:u8.c_str()] ?: @"";
}

// NSString -> std::wstring (the reference's LPWSTR cells are UTF-16).
static std::wstring NppAcW(NSString *s)
{
	return s ? string2wstring(s.UTF8String ?: "") : std::wstring();
}

// MultiByteToWideChar(codepage, 0, ascii, -1, w, n) followed by
// WideCharToMultiByte(CP_UTF8, 0, w, -1, out, sizeof(out), NULL, NULL) — the
// pair every reference path here runs (asciiListView.cpp:121,
// ansiCharPanel.cpp:197-198/208-209/226/235). Tier-2: the port does the two
// Windows calls in one WcharMbcsConvertor::encode pass (the same mapping the
// file-load path makes, NppCore/src/WcharMbcsConvertor.cpp:183-211). Code page 0
// is CP_ACP, whose port reading is UTF-8 — the Phase-19 adaptation
// (NppEditorView.mm:1897-1903, and NppClipboardHistoryPanel.mm:132-137 for the
// same reasoning). The result is copied into a `capacity`-byte buffer with the
// reference's truncation, NUL included.
static void NppAcConvert(const char *mbcs, int codepage, char *out, size_t capacity)
{
	out[0] = '\0';
	if (capacity == 0)
		return;

	int lenOut = 0;
	const char *utf8 = codepage == 0
		? mbcs
		: WcharMbcsConvertor::getInstance().encode(static_cast<unsigned int>(codepage),
		                                          SC_CP_UTF8, mbcs, -1, &lenOut);
	if (!utf8)
		return;

	const size_t n = strlen(utf8);
	const size_t copy = n < capacity - 1 ? n : capacity - 1;
	memcpy(out, utf8, copy);
	out[copy] = '\0';
}

// ---------------------------------------------------------------------------
// NppAcRowView — one row of the ASCII list (the reference's LVITEM line)
// ---------------------------------------------------------------------------
//
// Why the row view paints (the note at NppCbhRowView,
// NppClipboardHistoryPanel.mm:236-246, applies verbatim): a docked container
// does not composite the table's cell views at all, and a cell-based table fills
// over the row's own drawing. The reference's list view is one window that
// owner-draws its items anyway, so the row view is the faithful place for the
// fill, the six cell labels and the focus rectangle.
//
// The two classes refer to each other — the table hands rows to the row view,
// the row view reads the table's focus state — so both interfaces are declared
// before either is implemented.
@interface NppAcTableView : NSTableView
@property (nonatomic, weak) id acTarget;      // the panel (no retain cycle)
@property (nonatomic) BOOL acHasFocus;
@end

@interface NppAcRowView : NSTableRowView
// The list view, for LVS_SHOWSELALWAYS: the fill stays when the table loses the
// focus, the focus rectangle does not (DrawFocusRect belongs to the focused
// control only).
@property (nonatomic, weak) NppAcTableView *acTable;
@property (nonatomic, copy) NSArray<NSString *> *acTexts;    // the six LVITEM sub-items
@property (nonatomic, copy) NSArray<NSNumber *> *acWidths;   // the six column widths
@property (nonatomic, strong) NSColor *acTextColor;          // ListView_SetTextColor
@property (nonatomic, strong) NSFont *acFont;                // setFontForChild
@end

@implementation NppAcRowView

- (void)drawRect:(NSRect)dirtyRect
{
	[super drawRect:dirtyRect];   // nothing at highlight style None

	// LVS_EX_FULLROWSELECT: the whole row (all six columns) takes
	// COLOR_HIGHLIGHT, and the common control keeps painting the row grey while
	// the list is not the focus control (LVS_SHOWSELALWAYS).
	//
	// ListViewBase::listViewNotifyCustomDraw CDDS_ITEMPREPAINT
	// (ListView.cpp:95-155, Phase 55) — a DARK THEME (isThemeDark(), the
	// tree-view style resolved from the theme's Default Style, NOT
	// isEnabled()) replaces the system highlight with getCtrlBackgroundColor(),
	// and the CDIS_HOT state with getHotBackgroundColor(). The hot half has no
	// port counterpart: this list never ported hover tracking, which is why the
	// light theme's CDIS_HOT FrameRect is absent too (the same gap the
	// Clipboard History panel documents at NppCbhRowView).
	// The reference fills the sub-item rects (left-1/right-2) when the list has
	// a header (:130-147 — this list does, LVS_NOSORTHEADER only drops the sort
	// arrows); the insets exist because the common control paints the cell text
	// background itself, while this row view owns the whole row (Tier-3).
	const BOOL themeDark = NppDarkMode::isThemeDark() ? YES : NO;
	if (self.isSelected)
	{
		NSColor *fill = themeDark
			? NppAcColorFrom(NppDarkMode::getCtrlBackgroundColor())
			: NppAcSelectionColor(self.isEmphasized);
		[fill setFill];
		NSRectFill(self.bounds);
	}

	// The six cells — DrawText in each sub-item's rect: the kAcCellInset left
	// margin, vertically centred, clipped to the cell like the list view's own
	// column cut.
	if (self.acTexts.count == 0)
		return;

	NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
	ps.lineBreakMode = NSLineBreakByTruncatingTail;

	// COLOR_HIGHLIGHTTEXT over the highlight fill, the item's own
	// ListView_SetTextColor colour everywhere else (the reference's item draw
	// picks the pen by the draw state, not by a stored per-row colour).
	// ListView.cpp:111 — a dark theme answers lplvcd->clrText with
	// getTextColor() for the selected row.
	const BOOL useHighlightText = self.isSelected && self.isEmphasized;
	NSDictionary *attrs = @{
		NSFontAttributeName: self.acFont ?: [NSFont systemFontOfSize:11],
		NSForegroundColorAttributeName: (self.isSelected && themeDark)
			? NppAcColorFrom(NppDarkMode::getTextColor())
			: (useHighlightText
				? NSColor.whiteColor
				: (self.acTextColor ?: NSColor.textColor)),
		NSParagraphStyleAttributeName: ps,
	};

	const CGFloat textH = ceil([@"Ag" sizeWithAttributes:attrs].height);
	CGFloat x = self.bounds.origin.x;
	for (NSUInteger i = 0; i < self.acTexts.count; ++i)
	{
		const CGFloat w = i < self.acWidths.count ? self.acWidths[i].doubleValue : 0;
		const NSString *text = self.acTexts[i];
		if (text.length > 0 && w > 0)
		{
			const NSRect r = NSMakeRect(x + kAcCellInset,
			                            self.bounds.origin.y
			                            + (self.bounds.size.height - textH) / 2.0,
			                            w - kAcCellInset, textH);
			[text drawInRect:r withAttributes:attrs];
		}
		x += w;
	}

	// LVS_BORDERSELECT's rectangle belongs to the focused control only —
	// LVS_SHOWSELALWAYS keeps the fill, DrawFocusRect does not.
	if (self.acTable == nil || !self.isSelected || !self.acTable.acHasFocus)
		return;

	const NSRect r = NSMakeRect(self.bounds.origin.x + kAcFocusInsetX,
	                            self.bounds.origin.y + kAcFocusInsetY,
	                            self.bounds.size.width - 2 * kAcFocusInsetX,
	                            self.bounds.size.height - 2 * kAcFocusInsetY);
	// :149-152 — DrawFocusRect runs for the selected row in BOTH themes (the
	// common control's own inverse-video rectangle; the port approximates it with
	// a dashed frame in the selection colour's inverse).
	NSColor *focusColor = themeDark
		? NppAcInverse(NppAcColorFrom(NppDarkMode::getCtrlBackgroundColor()))
		: NppAcInverse(NppAcSelectionColor(self.isEmphasized));
	[focusColor setStroke];
	NSBezierPath *frame = [NSBezierPath bezierPathWithRect:r];
	frame.lineWidth = 1;
	const CGFloat dash[] = { 1.0, 1.0 };
	[frame setLineDash:dash count:2 phase:0];
	[frame stroke];
}

@end

// ---------------------------------------------------------------------------
// NppAcTableView — the IDC_LIST_ANSICHAR list view
// ---------------------------------------------------------------------------
//
// The two notifications the panel listens for are NM_DBLCLK (with its
// ListView_SubItemHitTest, so the COLUMN matters) and LVN_KEYDOWN VK_RETURN.
// (The interface is declared above NppAcRowView — see the note there.)

@implementation NppAcTableView

// NM_DBLCLK (ansiCharPanel.cpp:100-127) — the reference hit-tests the pointer
// (ListView_SubItemHitTest), not the selection, so the column of the double
// click decides between insertString and insertChar.
- (void)mouseDown:(NSEvent *)event
{
	if ([event clickCount] == 2)
	{
		const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
		const NSInteger row = [self rowAtPoint:p];
		const NSInteger column = [self columnAtPoint:p];
		if (row >= 0 && column >= 0 && [self.acTarget respondsToSelector:@selector(onDoubleClickRow:column:)])
		{
			[self.acTarget onDoubleClickRow:row column:column];
			[super mouseDown:event];
			return;
		}
	}
	[super mouseDown:event];
}

// LVN_KEYDOWN (ansiCharPanel.cpp:129-147) — only VK_RETURN is handled, and the
// reference's handler returns TRUE for it, so nothing else runs.
- (void)keyDown:(NSEvent *)event
{
	if (event.keyCode == 36 || event.keyCode == 76)   // Return + keypad Enter
	{
		if ([self.acTarget respondsToSelector:@selector(returnKeyPressed)])
		{
			[self.acTarget returnKeyPressed];
			return;
		}
	}
	[super keyDown:event];
}

// The focus pair — LVS_SHOWSELALWAYS keeps the selection fill, the focus
// rectangle follows the control (see NppAcRowView -drawRect:).
- (BOOL)becomeFirstResponder
{
	self.acHasFocus = YES;
	[self setNeedsDisplay:YES];
	return [super becomeFirstResponder];
}

- (BOOL)resignFirstResponder
{
	self.acHasFocus = NO;
	[self setNeedsDisplay:YES];
	return [super resignFirstResponder];
}

@end

// ---------------------------------------------------------------------------
// The panel
// ---------------------------------------------------------------------------
@interface NppAnsiCharPanel () <NSTableViewDataSource, NSTableViewDelegate>
{
	NSView *_content;
	NSScrollView *_scroll;
	NppAcTableView *_list;
}
@end

@implementation NppAnsiCharPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;              // DockingDlgInterface.h:117 (the class
		                             // default; the dispatcher creates the panel
		                             // lazily, which is the reference's null
		                             // _pAnsiCharPanel check)
		_codepage = -1;              // asciiListView.h:33
		_bgColor = 0x00FFFFFF;       // launchAnsiCharPanel :7746-7750
		_fgColor = 0x00000000;
	}
	return self;
}

// Notepad_plus::launchAnsiCharPanel's init(hInst, getHSelf(), &_pEditView)
// (:7715) — the CreateDialogIndirect hop whose WM_INITDIALOG (:53-81) runs.
- (void)initPanel
{
	[self buildInterface];
}

// WM_INITDIALOG (ansiCharPanel.cpp:53-81) — the six addColumn calls, the list
// view itself, setFontForChild, setValues of the active encoding, display.
- (void)buildInterface
{
	// The IDD_ANSIASCII_PANEL client area (142x324 dialog units at 100%;
	// docked, the container owns the size — the .rc's BEGIN/END holds no
	// control at all, WM_SIZE moves the list over the whole client).
	_content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];

	_scroll = [[NSScrollView alloc] initWithFrame:_content.bounds];
	// A report-mode list view always carries both scroll bars (they hide
	// themselves when the 256 rows and the six columns fit) inside its
	// WS_BORDER edge (ListViewBase::init, ListView.cpp:41-50).
	_scroll.hasVerticalScroller = YES;
	_scroll.hasHorizontalScroller = YES;
	_scroll.borderType = NSLineBorder;
	_scroll.autohidesScrollers = YES;
	_scroll.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);

	_list = [[NppAcTableView alloc] initWithFrame:_scroll.bounds];
	_list.acTarget = self;
	_list.dataSource = self;
	_list.delegate = self;
	_list.usesAutomaticRowHeights = NO;
	_list.rowHeight = kAcRowHeight;
	_list.intercellSpacing = NSMakeSize(0, 0);
	_list.allowsMultipleSelection = NO;         // LVS_SINGLESEL (ListView.h:54)
	_list.allowsEmptySelection = YES;
	_list.allowsColumnReordering = NO;
	_list.allowsColumnResizing = YES;           // the report-mode header is resizable
	_list.gridStyleMask = NSTableViewGridNone;  // no LVS_EX_GRIDLINES anywhere
	_list.usesAlternatingRowBackgroundColors = NO;
	// LVS_NOSORTHEADER shows the header and only removes the sort arrows, so the
	// header view exists and no sortDescriptorPrototype is offered.
	_list.headerView = [[NSTableHeaderView alloc] init];
	// LVS_EX_FULLROWSELECT | LVS_EX_BORDERSELECT: the whole row takes the
	// highlight fill and the labels turn to COLOR_HIGHLIGHTTEXT. Both are the row
	// view's draw, not the native highlight (see NppAcRowView).
	_list.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
	_list.focusRingType = NSFocusRingTypeNone;
	// setFontForChild (:74) — the 8pt "MS Sans Serif" dialog font; the port's
	// fixed metric equivalent is the 11pt system font (Tier-2, the mapping the
	// other docked panels make).
	_list.font = [NSFont systemFontOfSize:11];
	_list.backgroundColor = NppAcColorFrom(_bgColor);

	// addColumn × 6 (:66-71) — width = avgWidth * kDefaultColBaseWidths[i],
	// BEFORE init() (ListView.h:61 "addColumn() should be called before init()").
	const CGFloat avgWidth = [NppAnsiCharPanel averageCharacterWidth];
	for (int i = 0; i < 6; ++i)
	{
		NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:[NSString stringWithFormat:@"ascii%d", i]];
		col.title = [self columnTitles][i];
		col.width = avgWidth * kDefaultColBaseWidths[i];
		col.minWidth = 8;
		col.resizingMask = NSTableColumnUserResizingMask;
		[_list addTableColumn:col];
	}

	_scroll.documentView = _list;
	[_content addSubview:_scroll];

	// WM_SIZE (:155-161) — MoveWindow(_listView, 0, 0, LOWORD(lParam),
	// HIWORD(lParam)): the list fills the client area.
	_scroll.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);

	// :76-78 — the active buffer's code page (`codepage == -1 ? 0 : codepage`),
	// then _listView.display().
	[self setValues:([self activeCodepage] == -1 ? 0 : [self activeCodepage])];

	[self refreshRowColours];
}

// (*_ppEditView)->getCurrentBuffer()->getEncoding() (:45/:76/:191/:220).
- (int)activeCodepage
{
	NppEditorView *ev = [self.viewManager editView];
	Buffer *buf = ev ? [ev getCurrentBuffer] : nullptr;
	return buf ? buf->getEncoding() : -1;
}

// DPIManagerV2::getFontAvgAlphaWidth(_hSelf) (:64) — the average advance of the
// 52 letters in the dialog font. Tier-3: measured from the panel's own font
// (the 11pt system font, the port's dialog-font mapping), which is what keeps
// the six columns in the reference's 6:6:10:13:14:17 ratio at the port's size.
+ (CGFloat)averageCharacterWidth
{
	static const char *alpha = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
	NSDictionary<NSAttributedStringKey, id> *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:11] };
	const NSSize size = [[NSString stringWithUTF8String:alpha] sizeWithAttributes:attrs];
	const CGFloat avg = size.width / 52.0;
	// getFontAvgWidth rounds the total to whole pixels before dividing
	// (DpiManagerV2.cpp:296-304); the port keeps the fraction, which is what the
	// reference's own per-monitor-DPI scaling produces at non-100% settings.
	return avg > 1.0 ? avg : 6.0;
}

#pragma mark - The model (asciiListView.cpp)

- (void)setValues:(int)codepage
{
	_codepage = codepage;

	for (int i = 0; i < kAsciiRowCount; ++i)
	{
		// :522-531 — the eight-byte buffers and the two formats. "%d" and
		// "%02X" over a byte value never come close to the limit.
		wchar_t dec[8];
		wchar_t hex[8];
		swprintf(dec, 8, L"%d", i);
		swprintf(hex, 8, L"%02X", i);
		const std::wstring s = NppAcW([self getAscii:static_cast<unsigned char>(i)]);

		std::wstring htmlName;
		std::wstring htmlNumber;
		std::wstring htmlHexNumber;

		if (codepage == 0 || codepage == 1252)
		{
			if ((i >= 32 && i <= 126 && i != 45) || (i >= 160 && i <= 255))
			{
				wchar_t n[8];
				wchar_t x[8];
				swprintf(n, 8, L"&#%d;", i);
				// :538 — the reference passes bufSize (8) here where the else
				// branch below passes bufSizeHex (9). "&#xff;" is 7 characters,
				// so both limits are enough; the mismatch is kept as written.
				swprintf(x, 8, L"&#x%x;", i);
				htmlNumber = n;
				htmlHexNumber = x;
			}
			else
			{
				const int n = [[self class] getHtmlNumber:static_cast<unsigned char>(i)];
				if (n > -1)
				{
					wchar_t dec8[8];
					wchar_t hex9[9];
					swprintf(dec8, 8, L"&#%d;", n);
					swprintf(hex9, 9, L"&#x%x;", n);
					htmlNumber = dec8;
					htmlHexNumber = hex9;
				}
				// :550-551 — swprintf(..., L"") clears both.
			}
			htmlName = NppAcW([[self class] getHtmlName:static_cast<unsigned char>(i)]);
		}

		std::vector<std::wstring> row;
		row.push_back(dec);
		row.push_back(hex);
		row.push_back(s);
		row.push_back(htmlName);
		row.push_back(htmlNumber);
		row.push_back(htmlHexNumber);
		_rows.push_back(row);
	}

	[_list reloadData];
}

- (void)resetValues:(int)codepage
{
	if (codepage == -1)
		codepage = 0;

	if (_codepage == codepage)
		return;

	_rows.clear();               // ListView_DeleteAllItems (:39)
	[self setValues:codepage];
}

- (NSString *)getAscii:(unsigned char)value
{
	// :45-125 — the C0 mnemonics, "Space" and "DEL" are literal; every other
	// byte is decoded through the code page the rows were built for.
	switch (value)
	{
		case 0:  return @"NULL";
		case 1:  return @"SOH";
		case 2:  return @"STX";
		case 3:  return @"ETX";
		case 4:  return @"EOT";
		case 5:  return @"ENQ";
		case 6:  return @"ACK";
		case 7:  return @"BEL";
		case 8:  return @"BS";
		case 9:  return @"TAB";
		case 10: return @"LF";
		case 11: return @"VT";
		case 12: return @"FF";
		case 13: return @"CR";
		case 14: return @"SO";
		case 15: return @"SI";
		case 16: return @"DLE";
		case 17: return @"DC1";
		case 18: return @"DC2";
		case 19: return @"DC3";
		case 20: return @"DC4";
		case 21: return @"NAK";
		case 22: return @"SYN";
		case 23: return @"ETB";
		case 24: return @"CAN";
		case 25: return @"EM";
		case 26: return @"SUB";
		case 27: return @"ESC";
		case 28: return @"FS";
		case 29: return @"GS";
		case 30: return @"RS";
		case 31: return @"US";
		case 32: return @"Space";
		case 127: return @"DEL";
		default:
		{
			// :117-122 — MultiByteToWideChar(_codepage, 0, ascii, -1, charStr, 10).
			char ascii[2] = { static_cast<char>(value), '\0' };
			char converted[10] = {};
			NppAcConvert(ascii, _codepage, converted, sizeof(converted));
			return [NSString stringWithUTF8String:converted] ?: @"";
		}
	}
}

+ (NSString *)getHtmlName:(unsigned char)value
{
	// :128-447 — the entity-name table, verbatim, including the gaps (no 32, no
	// 45, no 129/141/143/144/157) and 126's explicit empty string.
	switch (value)
	{
		case 33: return @"&excl;";
		case 34: return @"&quot;";
		case 35: return @"&num;";
		case 36: return @"&dollar;";
		case 37: return @"&percnt;";
		case 38: return @"&amp;";
		case 39: return @"&apos;";
		case 40: return @"&lpar;";
		case 41: return @"&rpar;";
		case 42: return @"&ast;";
		case 43: return @"&plus;";
		case 44: return @"&comma;";
		case 45: return @"&minus;";
		case 46: return @"&period;";
		case 47: return @"&sol;";
		case 58: return @"&colon;";
		case 59: return @"&semi;";
		case 60: return @"&lt;";
		case 61: return @"&equals;";
		case 62: return @"&gt;";
		case 63: return @"&quest;";
		case 64: return @"&commat;";
		case 91: return @"&lbrack;";
		case 92: return @"&bsol;";
		case 93: return @"&rbrack;";
		case 94: return @"&Hat;";
		case 95: return @"&lowbar;";
		case 96: return @"&grave;";
		case 123: return @"&lbrace;";
		case 124: return @"&vert;";
		case 125: return @"&rbrace;";
		case 126: return @"";   // ascii tilde
		case 128: return @"&euro;";
		case 130: return @"&sbquo;";
		case 131: return @"&fnof;";
		case 132: return @"&bdquo;";
		case 133: return @"&hellip;";
		case 134: return @"&dagger;";
		case 135: return @"&Dagger;";
		case 136: return @"&circ;";
		case 137: return @"&permil;";
		case 138: return @"&Scaron;";
		case 139: return @"&lsaquo;";
		case 140: return @"&OElig;";
		case 142: return @"&Zcaron;";
		case 145: return @"&lsquo;";
		case 146: return @"&rsquo;";
		case 147: return @"&ldquo;";
		case 148: return @"&rdquo;";
		case 149: return @"&bull;";
		case 150: return @"&ndash;";
		case 151: return @"&mdash;";
		case 152: return @"&tilde;";
		case 153: return @"&trade;";
		case 154: return @"&scaron;";
		case 155: return @"&rsaquo;";
		case 156: return @"&oelig;";
		case 158: return @"&zcaron;";
		case 159: return @"&Yuml;";
		case 160: return @"&nbsp;";
		case 161: return @"&iexcl;";
		case 162: return @"&cent;";
		case 163: return @"&pound;";
		case 164: return @"&curren;";
		case 165: return @"&yen;";
		case 166: return @"&brvbar;";
		case 167: return @"&sect;";
		case 168: return @"&uml;";
		case 169: return @"&copy;";
		case 170: return @"&ordf;";
		case 171: return @"&laquo;";
		case 172: return @"&not;";
		case 173: return @"&shy;";
		case 174: return @"&reg;";
		case 175: return @"&macr;";
		case 176: return @"&deg;";
		case 177: return @"&plusmn;";
		case 178: return @"&sup2;";
		case 179: return @"&sup3;";
		case 180: return @"&acute;";
		case 181: return @"&micro;";
		case 182: return @"&para;";
		case 183: return @"&middot;";
		case 184: return @"&cedil;";
		case 185: return @"&sup1;";
		case 186: return @"&ordm;";
		case 187: return @"&raquo;";
		case 188: return @"&frac14;";
		case 189: return @"&frac12;";
		case 190: return @"&frac34;";
		case 191: return @"&iquest;";
		case 192: return @"&Agrave;";
		case 193: return @"&Aacute;";
		case 194: return @"&Acirc;";
		case 195: return @"&Atilde;";
		case 196: return @"&Auml;";
		case 197: return @"&Aring;";
		case 198: return @"&AElig;";
		case 199: return @"&Ccedil;";
		case 200: return @"&Egrave;";
		case 201: return @"&Eacute;";
		case 202: return @"&Ecirc;";
		case 203: return @"&Euml;";
		case 204: return @"&Igrave;";
		case 205: return @"&Iacute;";
		case 206: return @"&Icirc;";
		case 207: return @"&Iuml;";
		case 208: return @"&ETH;";
		case 209: return @"&Ntilde;";
		case 210: return @"&Ograve;";
		case 211: return @"&Oacute;";
		case 212: return @"&Ocirc;";
		case 213: return @"&Otilde;";
		case 214: return @"&Ouml;";
		case 215: return @"&times;";
		case 216: return @"&Oslash;";
		case 217: return @"&Ugrave;";
		case 218: return @"&Uacute;";
		case 219: return @"&Ucirc;";
		case 220: return @"&Uuml;";
		case 221: return @"&Yacute;";
		case 222: return @"&THORN;";
		case 223: return @"&szlig;";
		case 224: return @"&agrave;";
		case 225: return @"&aacute;";
		case 226: return @"&acirc;";
		case 227: return @"&atilde;";
		case 228: return @"&auml;";
		case 229: return @"&aring;";
		case 230: return @"&aelig;";
		case 231: return @"&ccedil;";
		case 232: return @"&egrave;";
		case 233: return @"&eacute;";
		case 234: return @"&ecirc;";
		case 235: return @"&euml;";
		case 236: return @"&igrave;";
		case 237: return @"&iacute;";
		case 238: return @"&icirc;";
		case 239: return @"&iuml;";
		case 240: return @"&eth;";
		case 241: return @"&ntilde;";
		case 242: return @"&ograve;";
		case 243: return @"&oacute;";
		case 244: return @"&ocirc;";
		case 245: return @"&otilde;";
		case 246: return @"&ouml;";
		case 247: return @"&divide;";
		case 248: return @"&oslash;";
		case 249: return @"&ugrave;";
		case 250: return @"&uacute;";
		case 251: return @"&ucirc;";
		case 252: return @"&uuml;";
		case 253: return @"&yacute;";
		case 254: return @"&thorn;";
		case 255: return @"&yuml;";
		default: return @"";
	}
}

+ (int)getHtmlNumber:(unsigned char)value
{
	// :449-514 — the entity-number table. 45 is the one ASCII byte in it (the
	// minus sign U+2212, which is why the name branch above skips 45).
	switch (value)
	{
		case 45: return 8722;
		case 128: return 8364;
		case 130: return 8218;
		case 131: return 402;
		case 132: return 8222;
		case 133: return 8230;
		case 134: return 8224;
		case 135: return 8225;
		case 136: return 710;
		case 137: return 8240;
		case 138: return 352;
		case 139: return 8249;
		case 140: return 338;
		case 142: return 381;
		case 145: return 8216;
		case 146: return 8217;
		case 147: return 8220;
		case 148: return 8221;
		case 149: return 8226;
		case 150: return 8211;
		case 151: return 8212;
		case 152: return 732;
		case 153: return 8482;
		case 154: return 353;
		case 155: return 8250;
		case 156: return 339;
		case 158: return 382;
		case 159: return 376;
		default: return -1;
	}
}

#pragma mark - The inserts (ansiCharPanel.cpp:184-242)

// insertChar (:184-215) — the byte, through the buffer's code page.
- (void)insertChar:(unsigned char)char2insert
{
	NppEditorView *ev = [self.viewManager editView];
	if (!ev)
		return;
	Buffer *buf = [ev getCurrentBuffer];
	if (!buf)
		return;

	char charStr[2] = { static_cast<char>(char2insert), '\0' };
	char multiByteStr[10] = {};
	const int codepage = buf->getEncoding();

	if (codepage == -1)
	{
		const BOOL isUnicode = ([ev execute:SCI_GETCODEPAGE] == SC_CP_UTF8);
		if (isUnicode)
		{
			// :197-198 — MultiByteToWideChar(CP_ACP, …) then
		// WideCharToMultiByte(CP_UTF8, …). The port's CP_ACP reading is UTF-8
		// (see NppAcConvert), so the byte passes through the same way the
		// reference's ASCII byte does.
			NppAcConvert(charStr, 0, multiByteStr, sizeof(multiByteStr));
		}
		else
		{
			// :200-204 — the ANSI branch: the byte goes in raw. Tier-4 in the
			// port: its documents are always SC_CP_UTF8 (NppFinder.h:277), so
			// this branch is as unreachable here as it is on a Unicode Windows.
			multiByteStr[0] = charStr[0];
			multiByteStr[1] = charStr[1];
		}
	}
	else
	{
		NppAcConvert(charStr, codepage, multiByteStr, sizeof(multiByteStr));
	}

	[ev execute:SCI_REPLACESEL withW:0 withL:(sptr_t)(const void *)""];
	// :212 — the length pick: below 128 exactly one byte is added, whatever the
	// conversion produced.
	const size_t len = (char2insert < 128) ? 1 : strlen(multiByteStr);
	[ev execute:SCI_ADDTEXT withW:(uptr_t)len withL:(sptr_t)(const void *)multiByteStr];
	[ev grabFocus];
}

// insertString (:217-242) — the cell's text at the selection.
- (void)insertString:(NSString *)string2insert
{
	NppEditorView *ev = [self.viewManager editView];
	if (!ev)
		return;
	Buffer *buf = [ev getCurrentBuffer];
	if (!buf)
		return;

	char multiByteStr[10] = {};
	const int codepage = buf->getEncoding();

	if (codepage == -1 && [ev execute:SCI_GETCODEPAGE] != SC_CP_UTF8)
	{
		// :230 — wcstombs(multiByteStr, string2insert, 10): the locale codec.
		// Tier-2/Tier-4: unreachable in the port (the document code page is
		// always SC_CP_UTF8), and the port's locale codec is UTF-8, which is
		// what the branch below does.
		const char *utf8 = string2insert.UTF8String ?: "";
		const size_t n = strlen(utf8);
		const size_t copy = n < 9 ? n : 9;
		memcpy(multiByteStr, utf8, copy);
		multiByteStr[copy] = '\0';
	}
	else
	{
		// :226/:235 — WideCharToMultiByte(CP_UTF8, 0, s, -1, out, 10, NULL,
		// NULL): ten bytes of room, NUL included.
		const char *utf8 = string2insert.UTF8String ?: "";
		const size_t n = strlen(utf8);
		const size_t copy = n < 9 ? n : 9;
		memcpy(multiByteStr, utf8, copy);
		multiByteStr[copy] = '\0';
	}

	[ev execute:SCI_REPLACESEL withW:0 withL:(sptr_t)(const void *)""];
	const size_t len = strlen(multiByteStr);
	[ev execute:SCI_ADDTEXT withW:(uptr_t)len withL:(sptr_t)(const void *)multiByteStr];
	[ev grabFocus];
}

// NM_DBLCLK (:100-127) — the hit-tested cell's text, read with the reference's
// 10-character buffer, then the column-2 rule.
- (void)onDoubleClickRow:(NSInteger)row column:(NSInteger)column
{
	if (row < 0 || column < 0 || static_cast<size_t>(row) >= _rows.size())
		return;   // :118-119 — `if (i == -1) return TRUE;`

	const std::vector<std::wstring> &items = _rows[static_cast<size_t>(row)];
	if (static_cast<size_t>(column) >= items.size())
		return;

	// ListView_GetItem with cchTextMax = 10 (:110-116).
	NSString *text = NppAcStr(items[static_cast<size_t>(column)]);
	if (text.length > kAcCellTextMax)
		text = [text substringToIndex:kAcCellTextMax];

	if (column != 2)
		[self insertString:text];
	else
		[self insertChar:static_cast<unsigned char>(row)];
}

// LVN_KEYDOWN / VK_RETURN (:129-146) — the selected row's byte. Note that the
// reference does NOT use the selected sub-item here: Return always inserts the
// byte.
- (void)returnKeyPressed
{
	const NSInteger i = [self getSelectedIndex];
	if (i == -1)
		return;
	[self insertChar:static_cast<unsigned char>(i)];
}

// Notepad_plus::doTabChanged :2808-2809.
- (void)switchEncoding
{
	[self resetValues:[self activeCodepage]];
}

#pragma mark - NSTableViewDataSource / NSTableViewDelegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return static_cast<NSInteger>(_rows.size());
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
	return nil;   // the row view paints every cell (see NppAcRowView)
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
	// One empty cell per row: the row view draws the labels, and a docked
	// container does not composite cell views anyway.
	NSTableCellView *cell = [tableView makeViewWithIdentifier:tableColumn.identifier owner:self];
	if (!cell)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, tableColumn.width, tableView.rowHeight)];
		cell.identifier = tableColumn.identifier;
	}
	cell.textField.stringValue = @"";
	return cell;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	NppAcRowView *rowView = [[NppAcRowView alloc] init];
	rowView.acTable = _list;
	rowView.acFont = _list.font ?: [NSFont systemFontOfSize:11];
	rowView.acTextColor = NppAcColorFrom(_fgColor);

	NSMutableArray<NSString *> *texts = [NSMutableArray array];
	NSMutableArray<NSNumber *> *widths = [NSMutableArray array];
	if (row >= 0 && static_cast<size_t>(row) < _rows.size())
	{
		const std::vector<std::wstring> &items = _rows[static_cast<size_t>(row)];
		for (NSUInteger i = 0; i < 6; ++i)
		{
			[texts addObject:i < items.size() ? NppAcStr(items[i]) : @""];
			[widths addObject:i < tableView.tableColumns.count
				? @(tableView.tableColumns[i].width) : @0];
		}
	}
	rowView.acTexts = texts;
	rowView.acWidths = widths;
	return rowView;
}

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
	return YES;
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
	return kAcRowHeight;
}

// The header's width follows the user's drag (HDN_ENDTRACK-equivalent): the row
// view caches the widths at draw time, so a resize just repaints.
- (void)columnDidResize:(NSNotification *)note
{
	[_list setNeedsDisplay:YES];
}

- (void)refreshRowColours
{
	for (NSInteger row = 0; row < [_list numberOfRows]; ++row)
	{
		NSTableRowView *rv = [_list rowViewAtRow:row makeIfNecessary:NO];
		if ([rv isKindOfClass:[NppAcRowView class]])
		{
			((NppAcRowView *)rv).acTextColor = NppAcColorFrom(_fgColor);
			[rv setNeedsDisplay:YES];
		}
	}
	[_list setNeedsDisplay:YES];
}

#pragma mark - NppDockablePanel (launchAnsiCharPanel, Notepad_plus.cpp:7710-7754)

- (NSView *)panelContentView { return _content; }

- (NSInteger)panelDlgID { return IDM_EDIT_CHAR_PANEL; }   // data.dlgID (:7735)

- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSString *)panelName { return AI_PROJECTPANELTITLE; }  // :7738-7745

- (NSUInteger)panelUMask
{
	// data.uMask (:7724) — the RIGHT container, a tab icon and the panel's own
	// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag, which
	// the port resolves with the appearance switch (Phase 55): the palette
	// drives the dock caption and the panel chrome globally, so the flag needs
	// no per-panel state).
	return DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"ansichar-panel"); }   // :7722 + loadPanelIcon

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window — here the
	// IDD_ANSIASCII_PANEL dialog's 142x324 dialog units, the same modest default
	// the other panels use (DockingManager.cpp:590-593).
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 200, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:93-98) — SendMessage(_hParent, WM_COMMAND, IDM_EDIT_CHAR_PANEL).
// The reference answers TRUE unconditionally: the posted toggle is what hides
// it, since the panel is open when the caption's close button is clicked.
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_EDIT_CHAR_PANEL];
	return YES;
}

#pragma mark - Display / focus (DockingDlgInterface)

- (void)display:(BOOL)willBeShown
{
	[_docking showDockablePanel:self visible:willBeShown];
}

- (void)display { [self display:YES]; }

- (BOOL)isVisible
{
	NSWindow *w = _content.window;
	return w != nil && [w isVisible] && ![_content isHiddenOrHasHiddenAncestor];
}

- (void)grabFocus
{
	// The reference's two inserts call grabFocus on the EDIT view, not on the
	// list (ansiCharPanel.cpp:214/241), so the panel itself never takes focus
	// back; this is DockingDlgInterface's own helper.
	[_content.window makeFirstResponder:_list];
}

#pragma mark - Colours (launchAnsiCharPanel :7746-7750)

// ansiCharPanel.h:49-53 — ListView_SetBkColor + SetTextBkColor + the redraw.
- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_list.backgroundColor = NppAcColorFrom(bgColour);
	[_list setNeedsDisplay:YES];
}

// ansiCharPanel.h:55-58 — ListView_SetTextColor + the redraw.
- (void)setForegroundColor:(COLORREF)fgColor
{
	_fgColor = fgColor;
	[self refreshRowColours];
}

// NPPM_INTERNAL_REFRESHDARKMODE (ansiCharPanel.cpp:83-87) — the whole handler
// is _listView.setDarkTheme() = setDarkListView + setDarkTooltips
// (ListView.h:49-52). Both are Tier-1 on this platform: the appearance switch
// re-themes the list surface and its tooltips, and the dark ROW colours are
// read live by the row view (ListView.cpp:100-155 -> NppAcRowView), so what is
// left to port is the redraw. The theme's own fg/bg pair arrives through
// -setBackgroundColor:/-setForegroundColor: (WM_UPDATESCINTILLAS).
- (void)refreshDarkMode
{
	[_list setNeedsDisplay:YES];
}

#pragma mark - Self-test seams

- (NSInteger)nbItem
{
	return static_cast<NSInteger>(_rows.size());
}

- (NSArray<NSString *> *)columnTitles
{
	return @[ kAcTitleValue, kAcTitleHex, kAcTitleChar,
	         kAcTitleHtmlName, kAcTitleHtmlNumber, kAcTitleHtmlHexNumber ];
}

- (NSArray<NSNumber *> *)columnWidths
{
	NSMutableArray<NSNumber *> *w = [NSMutableArray array];
	for (NSTableColumn *col in _list.tableColumns)
		[w addObject:@(col.width)];
	return w;
}

- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column
{
	if (row < 0 || static_cast<size_t>(row) >= _rows.size())
		return nil;
	const std::vector<std::wstring> &items = _rows[static_cast<size_t>(row)];
	if (column < 0 || static_cast<size_t>(column) >= items.size())
		return nil;
	return NppAcStr(items[static_cast<size_t>(column)]);
}

- (NSInteger)getSelectedIndex
{
	return [_list selectedRow];   // ListView_GetSelectionMark (ListView.h:81-83)
}

- (void)setSelection:(NSInteger)itemIndex
{
	if (itemIndex < 0)
	{
		[_list deselectAll:nil];
		return;
	}
	// ListView.h:85-89 — SetItemState(SELECTED|FOCUSED) + EnsureVisible +
	// SetSelectionMark.
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:itemIndex] byExtendingSelection:NO];
	[_list scrollRowToVisible:itemIndex];
}

- (void)initValuesForCodepage:(int)codepage
{
	// WM_INITDIALOG reaches setValues on an empty list only (:76-77), and the only
	// other way in is resetValues, which empties it first (asciiListView.cpp:39 —
	// ListView_DeleteAllItems). The seam is the same pair, so a code page pushed
	// twice replaces the rows instead of appending a second 256.
	_rows.clear();
	[self setValues:codepage];
}

- (NSColor *)listBackgroundColor
{
	return _list.backgroundColor;
}

// The owner-drawn row for the two seams below. NSTableView only builds row views
// for the rows its visible rect covers, so asking the table directly answers nil
// for a panel that is not on screen yet; the reference hands its WM_DRAWITEM
// handler every row through the owner-draw message, so the seam calls the
// delegate method that plays that part here.
- (NppAcRowView *)ownerDrawnRowViewForRow:(NSInteger)row
{
	if (row < 0 || static_cast<NSInteger>([_list numberOfRows]) <= row)
		return nil;
	NSView *v = [self tableView:_list rowViewForRow:row];
	return [v isKindOfClass:[NppAcRowView class]] ? (NppAcRowView *)v : nil;
}

- (NSString *)labelTextAtIndex:(NSInteger)row column:(NSInteger)column
{
	NppAcRowView *rv = [self ownerDrawnRowViewForRow:row];
	if (column < 0 || static_cast<NSUInteger>(column) >= rv.acTexts.count)
		return nil;
	return rv.acTexts[static_cast<NSUInteger>(column)];
}

- (NSColor *)labelTextColorAtIndex:(NSInteger)row column:(NSInteger)column
{
	NppAcRowView *rv = [self ownerDrawnRowViewForRow:row];
	if (!rv)
		return nil;
	// The selected, focused row paints white over the highlight; every other row
	// gets the control's ListView_SetTextColor colour (ansiCharPanel.cpp:19-24).
	if (rv.isSelected && rv.isEmphasized)
		return NSColor.whiteColor;
	return rv.acTextColor;
}

- (BOOL)isRowSelectedAtIndex:(NSInteger)row
{
	return [_list isRowSelected:row];
}

@end
