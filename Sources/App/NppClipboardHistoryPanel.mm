// NppClipboardHistoryPanel.mm — the Clipboard History panel (see the header for
// the Windows source map). Every method below carries the clipboardHistoryPanel
// line numbers it ports; the reference's quirks are kept verbatim, including
// the "getClipboadData" spelling, the byte-for-byte duplicate search, the
// rotate-then-delete-then-insert-at-0 order and the fact that the binary branch
// of getClipboadData is unreachable after Notepad++'s own Copy Binary Content
// (that command writes CF_TEXT + the length format only, never CF_UNICODETEXT,
// so the guard at :46 rejects it — the port reproduces that, see the Tier-2
// note on -getClipboadData).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppClipboardHistoryPanel.h"
#import "NppDarkModeSupport.h"   // nppPanelIcon (Phase 55)

#include <algorithm>
#include <cstring>
#include <string>
#include <vector>

#include "Scintilla.h"

#include "NppCommon.h"      // wstring2string, string2wstring
#include "NppDarkMode.h"    // isThemeDark + the palette pair (Phase 55)
#include "menuCmdID.h"      // IDM_EDIT_CLIPBOARDHISTORY_PANEL

#import "NppCommandDispatcher.h"   // NppBinaryLengthPasteboardType, -command:
#import "NppDockingManager.h"
#import "NppEditorView.h"
#import "NppViewManager.h"

// ---------------------------------------------------------------------------
// Metrics (Tier-3, measured from the Windows reference — see the Phase-49
// entry in docs/PLATFORM_MAPPING.md).
// ---------------------------------------------------------------------------

// The row pitch is 15px on Windows (the 8pt "MS Sans Serif" dialog font plus
// the list's ~2px slack); the port's established dialog-font mapping is the
// 11pt system font, which the Function List / Document List / Project Panel
// panels all pair with an 18pt row.
static const CGFloat kCbhRowHeight = 18;

// The label's left inset: the reference's row text starts ~5px inside the
// list's client edge (the cell margin + the label indent + the glyph's own
// side bearing, measured).
static const CGFloat kCbhCellInset = 5;

// LVS_EX_BORDERSELECT's rectangle: measured 2px horizontal / 1px vertical
// inset, drawn by Win32 DrawFocusRect with R2_NOTXORPEN, which over the
// selection fill reads as the fill's inverse.
static const CGFloat kCbhFocusInsetX = 2;
static const CGFloat kCbhFocusInsetY = 1;

// clipboardHistoryPanel.cpp:172 — `MAX_PATH - 3` is the list view's hard label
// limit (the ellipsis is accounted for by the -1 in the text branch).
static constexpr size_t kCbhMaxLen = 260 - 3;
static_assert(kCbhMaxLen == 257, "MAX_PATH - 3 (clipboardHistoryPanel.cpp:172)");

// clipboardHistoryPanel.cpp:319 — SetClipboardViewer joins the viewer chain and
// every change is delivered synchronously. macOS exposes no clipboard chain
// (NSPasteboard offers only changeCount), so the native equivalent is polling
// it; 0.5s is the interval the well-known macOS clipboard managers use. Tier-2
// delta: a burst of copies faster than the interval collapses to the last one,
// where Windows delivers each.
static const NSTimeInterval kCbhPollInterval = 0.5;

// CF_TEXT of the binary copy. The port's IDM_EDIT_COPY_BINARY/CUT_BINARY write
// the raw bytes under public.data + the byte count under
// NppBinaryLengthPasteboardType (NppCommandDispatcher.mm:2872-2897, whose local
// `rawData` constant is this same identifier).
static const NSPasteboardType kCbhRawDataType = @"public.data";

// clipboardHistoryPanel.cpp:185/:283 — `sizeof(wchar_t)` on Windows. The port's
// wchar_t is UTF-32, so the clipboard payload keeps the Windows byte layout and
// its 2-byte units are read as char16_t (see the header + NppCbhWFromUtf16).
static constexpr size_t kCbhUnitSize = 2;

// ---------------------------------------------------------------------------
// UTF-16 plumbing (Tier-2): the reference's std::wstring IS UTF-16, so its
// truncation math runs on UTF-16 code units. The port reads the same units and
// joins them here — the only step the reference does not need.
// ---------------------------------------------------------------------------

static bool NppCbhIsHighSurrogate(char16_t u)
{
	return u >= 0xD800 && u <= 0xDBFF;
}

static bool NppCbhIsLowSurrogate(char16_t u)
{
	return u >= 0xDC00 && u <= 0xDFFF;
}

// Joins `count` UTF-16 units into the port's (UTF-32) std::wstring.
static std::wstring NppCbhWFromUtf16(const char16_t *units, size_t count)
{
	std::wstring w;
	w.reserve(count);

	for (size_t i = 0; i < count; ++i)
	{
		if (NppCbhIsHighSurrogate(units[i]) && i + 1 < count && NppCbhIsLowSurrogate(units[i + 1]))
		{
			const uint32_t c = 0x10000u + ((uint32_t(units[i] - 0xD800) << 10) |
			                               uint32_t(units[i + 1] - 0xDC00));
			w.push_back(wchar_t(c));
			++i;
		}
		else
		{
			w.push_back(wchar_t(units[i]));
		}
	}
	return w;
}

// The CF_UNICODETEXT payload of a string: `(wcslen(lpwchar) + 1) *
// sizeof(wchar_t)` bytes (clipboardHistoryPanel.cpp:90-95) — UTF-16 in host
// order plus the terminating NUL. NSString already IS UTF-16, so the copy is
// the clipboard's own byte layout and the buffer's zeroed tail is the NUL.
static std::vector<unsigned char> NppCbhUtf16Payload(NSString *s)
{
	std::vector<unsigned char> out;
	if (s == nil)
		return out;

	const NSUInteger n = s.length;
	out.assign((n + 1) * kCbhUnitSize, 0);
	if (n > 0)
		[s getCharacters:reinterpret_cast<unichar *>(out.data()) range:NSMakeRange(0, n)];
	return out;
}

// wstring2string(str, codepage) (clipboardHistoryPanel.cpp:295). Tier-2: the
// reference's argument is SC_CP_UTF8 or 0 (CP_ACP); the port's document code
// page is always UTF-8 and so is the macOS system codepage (the Phase-19
// adaptation documented in NppEditorView.mm:1897-1903), so both branches
// encode UTF-8. The argument stays so the reference's branch structure is
// visible at the call site.
static std::string NppCbhWstring2Bytes(const std::wstring &w, int codepage)
{
	(void)codepage;
	return wstring2string(w);
}

// std::wstring -> NSString.
static NSString *NppCbhStr(const std::wstring &w)
{
	const std::string u8 = wstring2string(w);
	return [NSString stringWithUTF8String:u8.c_str()] ?: @"";
}

// COLORREF (0x00BBGGRR, NppColors.h) -> NSColor — the same decode the Function
// List and Document List panels use (NppDocListPanel.mm:73-80).
static NSColor *NppCbhColorFrom(COLORREF c)
{
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1.0];
}

// The inverse of a colour — Win32 DrawFocusRect paints with R2_NOTXORPEN, so a
// focus rectangle over the highlight fill reads as the fill's complement (the
// reference's #4F94F3 selection shows a ~#B06C0C dotted frame).
static NSColor *NppCbhInverse(NSColor *c)
{
	NSColor *rgb = [c colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: c;
	return [NSColor colorWithSRGBRed:1.0 - rgb.redComponent
	                           green:1.0 - rgb.greenComponent
	                            blue:1.0 - rgb.blueComponent
	                           alpha:1.0];
}

// COLOR_HIGHLIGHT as the reference's list draws it — measured #4F94F3 on the
// Windows panel — and the grey LVS_SHOWSELALWAYS leaves behind while the list is
// not the focus control. macOS' own highlight is a different blue (#2A63D9), so
// the row view paints the fill itself (see NppCbhRowView): the Windows colour
// is the pixel-parity requirement, the native draw is not.
static const COLORREF kCbhHighlight = 0x00F3944F;     // RGB(0x4F, 0x94, 0xF3)
static const COLORREF kCbhSelInactive = 0x00D9D9D9;   // RGB(0xD9, 0xD9, 0xD9)

static NSColor *NppCbhSelectionColor(BOOL emphasized)
{
	return NppCbhColorFrom(emphasized ? kCbhHighlight : kCbhSelInactive);
}

// ---------------------------------------------------------------------------
// CBHListView (clipboardHistoryPanel.h:41-53, .cpp:104-136) — the list view.
// Its own behaviour is the one-column layout (init :104-127, reSizeToWH
// :129-136); the two Cocoa additions are the NM_DBLCLK hop and the focus-rect
// redraw the common control gets for free.
// ---------------------------------------------------------------------------
@class NppClipboardHistoryPanel;

@interface NppCbhTableView : NSTableView
@property (nonatomic, weak) id cbhTarget;    // the panel (no retain cycle)
@property (nonatomic) BOOL cbhHasFocus;
@end

@implementation NppCbhTableView

// WM_SETFOCUS/WM_KILLFOCUS of the list — the focus rectangle belongs to the
// focused control only (LVS_SHOWSELALWAYS keeps the selection when it is not).
- (BOOL)becomeFirstResponder
{
	const BOOL ok = [super becomeFirstResponder];
	if (ok)
	{
		_cbhHasFocus = YES;
		[self setNeedsDisplay:YES];
		[(NppClipboardHistoryPanel *)self.cbhTarget refreshRowColours];
	}
	return ok;
}

- (BOOL)resignFirstResponder
{
	const BOOL ok = [super resignFirstResponder];
	_cbhHasFocus = NO;
	[self setNeedsDisplay:YES];
	[(NppClipboardHistoryPanel *)self.cbhTarget refreshRowColours];
	return ok;
}

// NM_DBLCLK (clipboardHistoryPanel.cpp:370-374) — the second click of a
// double-click, after the first one moved the selection to the item.
- (void)mouseDown:(NSEvent *)event
{
	[super mouseDown:event];

	if (event.clickCount == 2 && self.clickedRow >= 0)
		[(NppClipboardHistoryPanel *)self.cbhTarget onDoubleClick];
}

@end

// ---------------------------------------------------------------------------
// The row view — ONE ROW OF THE LIST, drawn the way the common control draws an
// item: the COLOR_HIGHLIGHT fill (LVS_EX_FULLROWSELECT), the label in the item's
// rect, and LVS_EX_BORDERSELECT's dotted rectangle over it. Tier-3: the label is
// painted here rather than by an NSTableCellView because a docked container does
// not composite the table's cell views at all — measured on this very panel: the
// row views and the container's own caption draw, every cell-view label vanished
// (the same surface as the container caption gap Phase 48 documents). The
// reference's list view is one window that owner-draws its items anyway, so the
// row view is the faithful place for it, and it is what the Document List panel
// already does for its group bands.
// ---------------------------------------------------------------------------
@interface NppCbhRowView : NSTableRowView
@property (nonatomic, weak) NppCbhTableView *cbhTable;
@property (nonatomic, copy) NSString *cbhText;    // LVITEM.pszText
@property (nonatomic, strong) NSColor *cbhTextColor;   // SetTextColor / HIGHLIGHTTEXT
@property (nonatomic, strong) NSFont *cbhFont;         // setFontForChild
@end

@implementation NppCbhRowView

- (void)drawRect:(NSRect)dirtyRect
{
	[super drawRect:dirtyRect];   // nothing at highlight style None

	// LVS_EX_FULLROWSELECT: the whole row takes COLOR_HIGHLIGHT, and the common
	// control keeps painting the row grey while the list is not the focus
	// control (LVS_SHOWSELALWAYS) — isEmphasized is the platform's own answer
	// for "the list is the focus control of the key window".
	// ListView.cpp:107-112 (Phase 55) — a dark theme replaces the system
	// highlight with getCtrlBackgroundColor() for the selected row. The
	// reference's second case (CDIS_HOT -> getHotBackgroundColor()) has no port
	// counterpart: this panel never ported hover tracking (the light theme's
	// CDIS_HOT frame is absent for the same reason).
	const BOOL themeDark = NppDarkMode::isThemeDark() ? YES : NO;
	if (self.isSelected)
	{
		NSColor *fill = themeDark
			? NppCbhColorFrom(NppDarkMode::getCtrlBackgroundColor())
			: NppCbhSelectionColor(self.isEmphasized);
		[fill setFill];
		NSRectFill(self.bounds);
	}

	// The label — DrawText in the item's rect: the kCbhCellInset left margin,
	// vertically centred, clipped to the row like the list view's own tail cut.
	if (self.cbhText.length > 0)
	{
		NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
		ps.lineBreakMode = NSLineBreakByTruncatingTail;

		// COLOR_HIGHLIGHTTEXT over the highlight fill, the item's own
		// ListView_SetTextColor colour everywhere else (the reference's item
		// draw picks the pen by the draw state, not by a stored per-row colour).
		// :111 — a dark theme answers lplvcd->clrText with getTextColor().
		const BOOL useHighlightText = self.isSelected && self.isEmphasized;

		NSDictionary *attrs = @{
			NSFontAttributeName: self.cbhFont ?: [NSFont systemFontOfSize:11],
			NSForegroundColorAttributeName: (self.isSelected && themeDark)
				? NppCbhColorFrom(NppDarkMode::getTextColor())
				: (useHighlightText
					? NSColor.whiteColor
					: (self.cbhTextColor ?: NSColor.textColor)),
			NSParagraphStyleAttributeName: ps,
		};

		const CGFloat textH = ceil([@"Ag" sizeWithAttributes:attrs].height);
		const NSRect r = NSMakeRect(self.bounds.origin.x + kCbhCellInset,
		                            self.bounds.origin.y
		                            + (self.bounds.size.height - textH) / 2.0,
		                            self.bounds.size.width - kCbhCellInset, textH);
		[self.cbhText drawInRect:r withAttributes:attrs];
	}

	// LVS_BORDERSELECT's rectangle belongs to the focused control only —
	// LVS_SHOWSELALWAYS keeps the fill, DrawFocusRect does not.
	if (self.cbhTable == nil || !self.isSelected || !self.cbhTable.cbhHasFocus)
		return;

	// DrawFocusRect over COLOR_HIGHLIGHT: a 1px dotted frame in the inverse of
	// the fill, inset 2/1px (measured from the reference).
	const NSRect r = NSMakeRect(self.bounds.origin.x + kCbhFocusInsetX,
	                            self.bounds.origin.y + kCbhFocusInsetY,
	                            self.bounds.size.width - 2 * kCbhFocusInsetX,
	                            self.bounds.size.height - 2 * kCbhFocusInsetY);

	[NppCbhInverse(NppCbhSelectionColor(self.isEmphasized)) setStroke];

	NSBezierPath *frame = [NSBezierPath bezierPathWithRect:r];
	frame.lineWidth = 1;
	const CGFloat dash[] = { 1.0, 1.0 };
	[frame setLineDash:dash count:2 phase:0];
	[frame stroke];
}

@end

// ---------------------------------------------------------------------------
// The panel
// ---------------------------------------------------------------------------
@interface NppClipboardHistoryPanel () <NSTableViewDataSource, NSTableViewDelegate>
{
	NppCbhTableView *_list;         // CBHListView _listView
	NSScrollView *_scroll;          // its scroll bars (WS_VSCROLL, ListViewBase.cpp:45)
	NSView *_content;               // IDD_CLIPBOARDHISTORY_PANEL's client area
	NSTimer *_pollTimer;            // the clipboard viewer chain
}
@end

@implementation NppClipboardHistoryPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;               // DockingDlgInterface.h:117 (the class
		                              // default; the dispatcher creates the
		                              // panel lazily, which is the reference's
		                              // null _pClipboardHistoryPanel check)
		_isTrackingClipboardOps = YES;      // clipboardHistoryPanel.h:100
		_lastChangeCount = 0;
		_bgColor = 0x00FFFFFF;        // launchClipboardHistoryPanel :7610-7612
		_fgColor = 0x00000000;        // feeds the editor's default colours
	}
	return self;
}

- (void)dealloc
{
	// WM_DESTROY (:359-364) — ChangeClipboardChain(_hSelf, _hwndNextCbViewer) +
	// _listView.destroy(). The reference's only delete is Notepad_plus.cpp:249,
	// i.e. the panel lives for the whole session, so the chain leaves with it:
	// the poll timer IS the chain.
	[_pollTimer invalidate];
	_pollTimer = nil;
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// Notepad_plus::launchClipboardHistoryPanel's init(hInst, getHSelf(),
// &_pEditView) (:7579) — the CreateDialogIndirect hop whose WM_INITDIALOG
// (:317-326) runs.
- (void)initPanel
{
	[self buildInterface];
}

// WM_INITDIALOG (:317-326) — SetClipboardViewer + _listView.init +
// setFontForChild + _listView.display.
- (void)buildInterface
{
	// The IDD_CLIPBOARDHISTORY_PANEL client area (142x324 dialog units at
	// 100%; docked, the container owns the size).
	_content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];

	_scroll = [[NSScrollView alloc] initWithFrame:_content.bounds];
	_scroll.hasVerticalScroller = YES;        // WS_VSCROLL (ListViewBase.cpp:45)
	_scroll.hasHorizontalScroller = NO;
	_scroll.borderType = NSLineBorder;        // WS_BORDER (ListViewBase.cpp:45) —
	                                          // the flat 1px #9E9E9E edge the
	                                          // reference measures, not a bezel
	_scroll.autohidesScrollers = YES;
	_scroll.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);

	_list = [[NppCbhTableView alloc] initWithFrame:_scroll.bounds];
	_list.cbhTarget = self;
	_list.dataSource = self;
	_list.delegate = self;
	_list.usesAutomaticRowHeights = NO;
	_list.rowHeight = kCbhRowHeight;
	_list.intercellSpacing = NSMakeSize(0, 0);
	_list.allowsMultipleSelection = NO;       // LVS_SINGLESEL (:112)
	_list.allowsEmptySelection = YES;
	_list.allowsColumnReordering = NO;
	_list.allowsColumnResizing = NO;
	_list.headerView = nil;                   // LVS_NOCOLUMNHEADER (:112)
	_list.gridStyleMask = NSTableViewGridNone;   // no LVS_EX_GRIDLINES anywhere
	_list.usesAlternatingRowBackgroundColors = NO;
	// LVS_EX_FULLROWSELECT | LVS_EX_BORDERSELECT: the whole row takes the
	// highlight fill and the label turns to COLOR_HIGHLIGHTTEXT. Both are the
	// row view's and the panel's own draw (NppCbhRowView + refreshRowColours),
	// not the native highlight: AppKit's regular style paints its own blue and
	// layer-backs the cell views, and a layer-backed cell view inside the docked
	// container does not composite at all (measured — the rows drew, every
	// label vanished). The none style leaves the row's own drawing alone.
	_list.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
	_list.focusRingType = NSFocusRingTypeNone;
	// setFontForChild (:322) — the 8pt "MS Sans Serif" dialog font; the port's
	// fixed metric equivalent is the 11pt system font (Tier-2, the mapping the
	// other docked panels make).
	_list.font = [NSFont systemFontOfSize:11];
	_list.backgroundColor = NppCbhColorFrom(_bgColor);

	// CBHListView::init (:120-126) — ONE column, width = the list's client
	// width, no header text: the column exists only to carry the label.
	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"clipboard"];
	col.resizingMask = 0;
	col.width = _scroll.contentSize.width;
	[_list addTableColumn:col];

	_scroll.documentView = _list;
	[_content addSubview:_scroll];

	// WM_SIZE (:384-390) — reSizeToWH(LOWORD(lParam), HIWORD(lParam)): the list
	// fills the client and the column follows the client width (:131-135).
	[_scroll.contentView setPostsFrameChangedNotifications:YES];
	[NSNotificationCenter.defaultCenter addObserver:self
		selector:@selector(clientAreaChanged:)
		name:NSViewFrameDidChangeNotification object:_scroll.contentView];

	// _listView.display() (:323) — the list is visible; the dialog itself is
	// shown by the caller's display() (:7615).

	[self startClipboardViewer];              // SetClipboardViewer (:319)
}

// WM_SIZE — reSizeToWH (:129-136): SetWindowPos(0, 0, w, h) then
// ListView_SetColumnWidth(0, clientWidth).
- (void)clientAreaChanged:(NSNotification *)note
{
	[[self tableColumn] setWidth:_scroll.contentView.bounds.size.width];
}

- (NSTableColumn *)tableColumn
{
	return [_list tableColumnWithIdentifier:@"clipboard"];
}

// "WM_DRAWCLIPBOARD can happen before WM_INITDIALOG / so include init here to
// have current buffer shown in listview" (:230-232). The port's poll starts
// inside buildInterface, so the list always exists by then; the reference's
// defensive (and idempotent — CBHListView::init returns once _hSelf is set)
// call is kept as the same guard.
- (void)ensureListBuilt
{
	if (_list == nil)
		[self buildInterface];
}

#pragma mark - The clipboard viewer (WM_DRAWCLIPBOARD)

// SetClipboardViewer (:319) + the WM_CHANGECBCHAIN (:334-341) bookkeeping.
// Tier-2: macOS exposes no clipboard viewer chain; NSPasteboard's changeCount
// is the only public signal, so the panel polls it. The baseline is taken at
// join time, exactly like a fresh chain member that never sees the changes that
// happened before it joined.
- (void)startClipboardViewer
{
	_lastChangeCount = NSPasteboard.generalPasteboard.changeCount;

	__weak NppClipboardHistoryPanel *weakSelf = self;
	_pollTimer = [NSTimer timerWithTimeInterval:kCbhPollInterval repeats:YES
	                                      block:^(NSTimer *timer) {
		[weakSelf pollChangeCount];
	}];
	[NSRunLoop.currentRunLoop addTimer:_pollTimer forMode:NSRunLoopCommonModes];
}

// The poll tick. WM_DRAWCLIPBOARD is delivered per change, so the edge is
// detected here and -pollClipboard below is the message handler itself.
- (void)pollChangeCount
{
	const NSInteger count = NSPasteboard.generalPasteboard.changeCount;
	if (count == _lastChangeCount)
		return;

	_lastChangeCount = count;
	[self pollClipboard];
}

// WM_DRAWCLIPBOARD (:343-357) — the tracking guard, then record what is on the
// clipboard. (The reference's tail forwards the message to the next viewer; a
// poll has no chain to forward to.)
- (void)pollClipboard
{
	if (_isTrackingClipboardOps)
	{
		NppClipboardDataInfo clipboardData = [self getClipboadData];
		if (!clipboardData._data.empty())
		{
			[self addToClipboadHistory:clipboardData];
		}
	}
}

// clipboardHistoryPanel.h:86-90 — trackClipboardOps, verbatim: it answers with
// the state it replaces.
- (BOOL)trackClipboardOps:(BOOL)bTrack
{
	const BOOL bPreviousState = _isTrackingClipboardOps;
	_isTrackingClipboardOps = bTrack;
	return bPreviousState;
}

- (BOOL)isTrackingClipboardOps
{
	return _isTrackingClipboardOps;
}

#pragma mark - getClipboadData (clipboardHistoryPanel.cpp:43-102)

// IsClipboardFormatAvailable(CF_UNICODETEXT) (:46) -> the pasteboard offering a
// string type. Tier-2 note, verified against the Windows behaviour: the binary
// branch below is UNREACHABLE after Notepad++'s own Copy/Cut Binary Content,
// because those commands write CF_TEXT + the length format only
// (NppCommands.cpp:570-630 never touch CF_UNICODETEXT), so the guard at :46 has
// already returned. The port matches: a public.data-only pasteboard offers no
// string type either (AppKit offers no read conversion for it), so the same
// copies land the same way — nowhere. The branch stays for a clipboard that
// does carry both formats.
- (NppClipboardDataInfo)getClipboadData
{
	NppClipboardDataInfo clipboardData;

	NSPasteboard *pb = NSPasteboard.generalPasteboard;
	if ([pb availableTypeFromArray:@[NSPasteboardTypeString]] == nil)
		return clipboardData;

	// IsClipboardFormatAvailable(cf_nppTextLen) (:58-59) — Notepad++'s own
	// "Notepad++ Binary Length" format (clipboardFormats.h:23).
	if ([pb availableTypeFromArray:@[NppBinaryLengthPasteboardType]] != nil)
	{
		const NSData *hglbLen = [pb dataForType:NppBinaryLengthPasteboardType];
		const NSData *hglbBin = [pb dataForType:kCbhRawDataType];   // CF_TEXT (:64)

		if (hglbLen != nil && hglbLen.length >= sizeof(unsigned long) && hglbBin != nil)
		{
			unsigned long declared = 0;
			std::memcpy(&declared, hglbLen.bytes, sizeof(declared));

			const size_t availableBytes = hglbBin.length;              // GlobalSize (:73)
			const size_t nbBytes = (declared <= availableBytes)
			                     ? size_t(declared) : availableBytes;  // (:74)
			const unsigned char *pData = (const unsigned char *)hglbBin.bytes;
			for (size_t i = 0; i < nbBytes; ++i)
				clipboardData._data.push_back(pData[i]);
			clipboardData._isBinaryContained = true;                   // (:79)
		}
	}
	else // Not internal binary clipboard data (:88-96)
	{
		NSString *s = [pb stringForType:NSPasteboardTypeString];
		if (s != nil)
			clipboardData._data = NppCbhUtf16Payload(s);
	}
	return clipboardData;
}

#pragma mark - getClipboardDataIndex (clipboardHistoryPanel.cpp:140-167)

// The byte-for-byte search, verbatim — including the reference's `found` flag,
// which keeps whatever the previous candidate left behind when both payloads
// are empty (a state the caller's `_data.size()` guard makes unreachable).
- (NSInteger)getClipboardDataIndex:(const NppClipboardDataInfo &)cbd
{
	int iFound = -1;
	bool found = false;

	for (size_t i = 0, len = _clipboardDataInfos.size(); i < len; ++i)
	{
		if (cbd._data.size() == _clipboardDataInfos[i]._data.size())
		{
			for (size_t j = 0, len2 = cbd._data.size(); j < len2; ++j)
			{
				if (cbd._data[j] == _clipboardDataInfos[i]._data[j])
					found = true;
				else
				{
					found = false;
					break;
				}
			}

			if (found)
			{
				iFound = static_cast<int>(i);
				break;
			}
		}
	}
	return iFound;
}

#pragma mark - getDisplayStr (clipboardHistoryPanel.cpp:169-222)

- (NSString *)getDisplayStr:(const NppClipboardDataInfo &)cbd
{
	const auto &data = cbd._data;
	const size_t nBytes = data.size();
	std::wstring displayStr;
	bool truncated = false;

	if (cbd._isBinaryContained)
	{
		const auto len = std::min<size_t>(nBytes, kCbhMaxLen);
		truncated = nBytes > len;

		const auto raw = std::string(data.begin(), data.begin() + len);
		// string2wstring (:183) converts with CP_ACP on Windows; the port's
		// conversion is UTF-8, which is also the macOS system codepage (the
		// Phase-19 adaptation). Tier-2: bytes that are not valid UTF-8 do not
		// survive it, where CP_ACP mapped every byte 1:1.
		displayStr = string2wstring(raw);
	}
	else if (nBytes % kCbhUnitSize == 0)   // nBytes % sizeof(wchar_t) (:185)
	{
		size_t wLen = nBytes / kCbhUnitSize;
		const char16_t *wStr = reinterpret_cast<const char16_t *>(data.data());

		// Remove extra null terminator (:190-194)
		if (wLen > 0 && wStr[wLen - 1] == 0)
		{
			--wLen;
		}

		auto len = std::min<size_t>(wLen, kCbhMaxLen - 1);
		truncated = wLen > len;

		// "truncation happen on UTF 16 surrogate pairs" (:199-205) — the read of
		// wStr[len] is in bounds because truncated implies len < wLen.
		if (truncated && len > 0
		    && NppCbhIsHighSurrogate(wStr[len - 1])
		    && NppCbhIsLowSurrogate(wStr[len]))
		{
			--len;
		}

		displayStr = NppCbhWFromUtf16(wStr, len);
	}
	else
	{
		// "Cannot display this clipboard data." (:209-213)
		displayStr = L"";
	}

	if (truncated)
	{
		// "this will be over maxLen, but it is already accounted" (:215-219)
		displayStr += L"...";
	}

	return NppCbhStr(displayStr);
}

#pragma mark - addToClipboadHistory (clipboardHistoryPanel.cpp:224-252)

- (void)addToClipboadHistory:(const NppClipboardDataInfo &)cbd
{
	const NSInteger idx = [self getClipboardDataIndex:cbd];
	if (idx == 0)
		return;

	// WM_DRAWCLIPBOARD can happen before WM_INITDIALOG (:230-232)
	[self ensureListBuilt];

	auto it = _clipboardDataInfos.begin();
	if (idx != -1)
	{
		std::rotate(it, it + idx, it + idx + 1);
		[self removeRowAtIndex:idx];             // ListView_DeleteItem (:238)
	}
	else
	{
		_clipboardDataInfos.insert(it, cbd);     // (:242)
	}

	NSString *displayStr = [self getDisplayStr:cbd];   // :245

	[self insertRowAtIndex:0 text:displayStr];   // ListView_InsertItem, iItem = 0
}

// The two lines addToClipboadHistory runs for a brand-new record. The suite
// drives it for the payloads a clipboard cannot produce.
- (NSInteger)injectClipboardData:(const NppClipboardDataInfo &)cbd
{
	[self ensureListBuilt];
	_clipboardDataInfos.insert(_clipboardDataInfos.begin(), cbd);
	[self insertRowAtIndex:0 text:[self getDisplayStr:cbd]];
	return 0;
}

// ListView_InsertItem (:247-251) / ListView_DeleteItem (:238). Row i is model i
// for the whole life of the panel, exactly like the reference's list indices —
// so the label the caller passes (the reference's LVITEM.pszText) is the string
// viewForTableColumn: will read back out of the model; it goes straight onto the
// row's tooltip, which is where a list-view label is also readable in full
// (LVS_EX_LABELTIP).
- (void)insertRowAtIndex:(NSInteger)index text:(NSString *)text
{
	[_list beginUpdates];
	[_list insertRowsAtIndexes:[NSIndexSet indexSetWithIndex:index]
	                 withAnimation:NSTableViewAnimationEffectNone];
	[_list endUpdates];

	NSTableRowView *rowView = [_list rowViewAtRow:index makeIfNecessary:YES];
	rowView.toolTip = text;
}

- (void)removeRowAtIndex:(NSInteger)index
{
	// The model was already rotated, so the rows still number exactly the model:
	// the row at idx is the record's old position, as in ListView_DeleteItem.
	if (index < 0 || size_t(index) >= _clipboardDataInfos.size())
		return;

	[_list beginUpdates];
	[_list removeRowsAtIndexes:[NSIndexSet indexSetWithIndex:index]
	                 withAnimation:NSTableViewAnimationEffectNone];
	[_list endUpdates];
}

#pragma mark - The list view content (the ListView's item array)

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return (NSInteger)_clipboardDataInfos.size();
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	static NSString * const kRowId = @"cbhRow";
	NppCbhRowView *rowView = [tableView makeViewWithIdentifier:kRowId owner:self];
	if (rowView == nil)
	{
		rowView = [[NppCbhRowView alloc] initWithFrame:NSMakeRect(0, 0, 200, kCbhRowHeight)];
		rowView.identifier = kRowId;
	}
	rowView.cbhTable = _list;
	rowView.cbhFont = _list.font;
	if (size_t(row) < _clipboardDataInfos.size())
	{
		rowView.cbhText = [self displayStrAtIndex:row];   // LVITEM.pszText
		rowView.toolTip = rowView.cbhText;                // LVS_EX_LABELTIP (:113)
	}
	else
	{
		rowView.cbhText = @"";
	}
	rowView.cbhTextColor = NppCbhColorFrom(_fgColor);
	return rowView;
}

// One empty, transparent cell per row. The row view paints the whole item (see
// NppCbhRowView), but the table still has to stay VIEW-based: without this
// method AppKit switches to cell-based mode and wraps every row in an
// NSWrapperCellView that fills its own background over the row's drawing
// (measured — the highlight fill and the label both vanished behind it).
- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
	static NSString * const kCellId = @"cbhCell";

	NSTableCellView *cell = [tableView makeViewWithIdentifier:kCellId owner:self];
	if (cell == nil)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 200, kCbhRowHeight)];
		cell.identifier = kCellId;   // an NSTableCellView draws no background of its own
	}
	return cell;
}

// COLOR_HIGHLIGHTTEXT for the selected row, ListView_SetTextColor for the rest
// (clipboardHistoryPanel.h:81-84). The highlight text is only in effect while
// the fill is the highlight itself, so an unfocused list keeps its normal label
// on the grey band.

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
	return kCbhRowHeight;
}

// The selection changed: the label colour flips with it (COLOR_HIGHLIGHTTEXT)
// and the focus rectangle moves with the selection.
- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	[self refreshRowColours];
}

// ListView_SetTextColor (clipboardHistoryPanel.h:81-84) — the reference stores
// the colour on the control and re-draws the items; here the visible rows take
// it and repaint. The selected row's COLOR_HIGHLIGHTTEXT is not part of it: the
// item draw picks that one up from the draw state (see NppCbhRowView).
- (void)refreshRowColours
{
	for (NSInteger row = 0, n = [_list numberOfRows]; row < n; ++row)
	{
		NppCbhRowView *rowView = (NppCbhRowView *)[_list rowViewAtRow:row
		                                              makeIfNecessary:NO];
		if (rowView != nil)
			rowView.cbhTextColor = NppCbhColorFrom(_fgColor);
	}
	[_list setNeedsDisplay:YES];
}

#pragma mark - The double-click paste (clipboardHistoryPanel.cpp:254-311)

// NM_DBLCLK (:370-374) -> onDoubleClick (:254-311). The row comes from the
// selection, exactly like ListView_GetNextItem(hList, -1, LVNI_SELECTED).
- (void)onDoubleClick
{
	const NSInteger i = [self selectedRow];
	if (i < 0 || size_t(i) >= _clipboardDataInfos.size())
	{
		return;
	}

	NppEditorView *ev = _viewManager.editView;
	if (ev == nil)
		return;                       // Tier-2: the reference's *_ppEditView is
		                              // always the live view (clipboardHistoryPanel.h:96)
	Buffer *buf = [ev getCurrentBuffer];

	// :262-271 — a buffer with an explicit encoding converts as UTF-8, an
	// encoding-less one follows the view's code page (UTF-8 or CP_ACP).
	int codepage = buf != nullptr ? buf->getEncoding() : -1;
	if (codepage == -1)
	{
		const sptr_t cp = [ev execute:SCI_GETCODEPAGE];
		codepage = (cp == SC_CP_UTF8) ? SC_CP_UTF8 : 0;
	}
	else
	{
		codepage = SC_CP_UTF8;
	}

	const NppClipboardDataInfo &cbd = _clipboardDataInfos[size_t(i)];

	// The reference wraps the whole paste in try/catch and answers the failure
	// with the "Clipboard problem" box (:273-310).
	@try
	{
		if (cbd._isBinaryContained)
		{
			// :276-281 — the raw bytes go in verbatim.
			[ev replaceSelWith:@""];
			[ev addBytes:reinterpret_cast<const char *>(cbd._data.data())
			        length:cbd._data.size()];
			[ev grabFocus];
		}
		else if (cbd._data.size() % kCbhUnitSize == 0)
		{
			size_t wLen = cbd._data.size() / kCbhUnitSize;
			const char16_t *wStr = reinterpret_cast<const char16_t *>(cbd._data.data());

			if (wLen > 0 && wStr[wLen - 1] == 0)   // remove trailing null (:288-291)
			{
				--wLen;
			}

			if (wLen > 0)
			{
				const std::string strA = NppCbhWstring2Bytes(NppCbhWFromUtf16(wStr, wLen),
				                                             codepage);

				[ev replaceSelWith:@""];
				[ev addBytes:strA.c_str() length:strA.length()];
				[ev grabFocus];
			}
		}
		else
		{
			// :304 — throw std::runtime_error("Invalid clipboard data size"),
			// which the catch(...) below handles.
			[NSException raise:NSRangeException format:@"Invalid clipboard data size"];
		}
	}
	@catch (NSException *exception)
	{
		(void)exception;
		[self messageBox:@"Cannot process this clipboard data in the history:\n"
		                 "The data is too large to be treated."
		           title:@"Clipboard problem"
		           style:kClipboardAskOk];
	}
}

#pragma mark - The message box (clipboardHistoryPanel.cpp:309)

// NppDarkMode::darkMessageBoxW(text, title, MB_OK | MB_APPLMODAL).
- (NSInteger)messageBox:(NSString *)text
                  title:(NSString *)title
                  style:(NppClipboardAskStyle)style
{
	if (self.askHandler != nil)
		return self.askHandler(text, title ?: @"", style);

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = title ?: @"";
	alert.informativeText = text;
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
	return 1;
}

#pragma mark - NppDockablePanel (launchClipboardHistoryPanel, Notepad_plus.cpp:7572-7617)

- (NSView *)panelContentView { return _content; }

- (NSInteger)panelDlgID { return IDM_EDIT_CLIPBOARDHISTORY_PANEL; }   // data.dlgID (:7597)

- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSString *)panelName { return CH_PROJECTPANELTITLE; }        // CH_PROJECTPANELTITLE (:7606)

- (NSUInteger)panelUMask
{
	// data.uMask (:7588) — the RIGHT container, a tab icon and the panel's own
	// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag, which
	// the port resolves with the appearance switch (Phase 55): the palette
	// drives the dock caption and the panel chrome globally, so the flag needs
	// no per-panel state).
	return DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"clipboard-panel"); }   // :7584

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window — here the
	// IDD_CLIPBOARDHISTORY_PANEL dialog's 142x324 dialog units, the same modest
	// default the other panels use (DockingManager.cpp:590-593).
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 200, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:376-380) — SendMessage(_hParent, WM_COMMAND,
// IDM_EDIT_CLIPBOARDHISTORY_PANEL). The reference answers TRUE unconditionally
// (unlike the Project Panel, this panel never vetoes its own close): the posted
// toggle is what hides it, since the panel is open when the caption's close
// button is clicked.
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_EDIT_CLIPBOARDHISTORY_PANEL];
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
	[_content.window makeFirstResponder:_list];
}

#pragma mark - Colours (launchClipboardHistoryPanel :7610-7612)

// clipboardHistoryPanel.h:76-80 — ListView_SetBkColor + SetTextBkColor + the
// redraw.
- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_list.backgroundColor = NppCbhColorFrom(bgColour);
	[_list setNeedsDisplay:YES];
}

// clipboardHistoryPanel.h:81-84 — ListView_SetTextColor + the redraw.
- (void)setForegroundColor:(COLORREF)fgColor
{
	_fgColor = fgColor;
	[self refreshRowColours];
}

// NPPM_INTERNAL_REFRESHDARKMODE (clipboardHistoryPanel.cpp:328-332) — the
// handler is _listView.setDarkTheme() = setDarkListView + setDarkTooltips
// (ListView.h:49-52), Tier-1 here: the appearance switch re-themes the list
// surface and its tooltips and NppCbhRowView reads the dark row colours live, so
// only the redraw is left. The theme's own fg/bg pair arrives through
// -setBackgroundColor:/-setForegroundColor: (WM_UPDATESCINTILLAS). The CDIS_HOT
// hover state stays unported with the light theme's frame (see NppCbhRowView).
- (void)refreshDarkMode
{
	[_list setNeedsDisplay:YES];
}

#pragma mark - Self-test seams

- (NSInteger)nbItem
{
	return (NSInteger)_clipboardDataInfos.size();
}

- (const NppClipboardDataInfo *)dataAtIndex:(NSInteger)index
{
	if (index < 0 || size_t(index) >= _clipboardDataInfos.size())
		return nullptr;
	return &_clipboardDataInfos[size_t(index)];
}

- (NSString *)displayStrAtIndex:(NSInteger)index
{
	if (index < 0 || size_t(index) >= _clipboardDataInfos.size())
		return @"";
	return [self getDisplayStr:_clipboardDataInfos[size_t(index)]];
}

// The row view's label + colour — the suite's read of the item draw: LVITEM's
// text reaching the row, and the ListView_SetTextColor value it is painted with.
- (NSString *)labelTextAtIndex:(NSInteger)index
{
	// makeIfNecessary: the suite drives the model synchronously, so the row
	// views of freshly inserted records may not have been brought into
	// existence by a display cycle yet.
	NppCbhRowView *rowView = (NppCbhRowView *)[_list rowViewAtRow:index
	                                             makeIfNecessary:YES];
	return rowView.cbhText ?: @"";
}

- (NSColor *)labelTextColorAtIndex:(NSInteger)index
{
	NppCbhRowView *rowView = (NppCbhRowView *)[_list rowViewAtRow:index
	                                             makeIfNecessary:YES];
	return rowView.cbhTextColor;
}

// The row's draw state (the LVIS_SELECTED bit the item draw tests).
- (BOOL)isRowSelectedAtIndex:(NSInteger)index
{
	NSTableRowView *rowView = [_list rowViewAtRow:index makeIfNecessary:YES];
	return rowView != nil && rowView.isSelected;
}

- (void)selectRow:(NSInteger)index
{
	if (index < 0)
	{
		[_list deselectAll:nil];
		return;
	}
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
}

- (NSInteger)selectedRow
{
	return [_list selectedRow];
}

// The suite's restore: the reference has no clear-all at all (its history is
// per-process — Notepad_plus.cpp:249 is the only teardown), so the port needs
// this one seam to leave the panel empty for the user.
- (void)removeAllClipboardData
{
	_clipboardDataInfos.clear();
	[_list reloadData];   // the data source now answers 0 rows
}

- (NSColor *)listBackgroundColor
{
	return _list.backgroundColor;
}

- (CGFloat)columnWidth
{
	return [self tableColumn].width;
}

@end
