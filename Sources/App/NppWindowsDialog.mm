// NppWindowsDialog.mm — see NppWindowsDialog.h.
// Line references in comments point at the Windows WinControls/WindowsDlg/
// WindowsDlg.cpp + WindowsDlg.rc originals; layout numbers are the rc
// template's dialog units × 1.5.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppWindowsDialog.h"
#import "NppChromeAccessibility.h"

#import "NppCommandDispatcher.h"
#import "NppEditorView.h"			// nppStr2Clipboard
#import "NppViewManager.h"
#import "NppWindowsSorters.h"

#include <algorithm>
#include <cwchar>
#include <ctime>
#include <string>
#include <vector>

#include "NppAppDefaults.h"		// nppAppDefaults()._muteSounds (type-ahead beep)
#include "NppCommon.h"			// string2wstring / wstring2string

namespace
{
	// rc template: DIALOGEX 0, 0, 450, 300 (WindowsDlg.rc).
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 450 * kDLU;
	constexpr CGFloat kDlgH = 300 * kDLU;

	// readonlyString (WindowsDlg.cpp:62).
	const wchar_t *readonlyString = L" [Read Only]";

	// _lastKnownLocation (WindowsDlg.cpp:275) — static, remembered across
	// dialog instances.
	NSRect _lastKnownLocation = NSZeroRect;

	NSString *W(const std::wstring &w)
	{
		return [NSString stringWithUTF8String:wstring2string(w).c_str()];
	}

	NSString *W(const wchar_t *w)
	{
		return w ? W(std::wstring(w)) : @"";
	}

	// WM_INITDIALOG column headers (WindowsDlg.cpp:787-811) — the "⇵ "
	// inactive glyph; updateColumnNames swaps in "▽ " (ascending) / "△ "
	// (descending) on the active sort column (:829-925).
	NSString *HeaderGlyph(NSInteger column, NSInteger current, BOOL reverse)
	{
		if (column != current)
			return @"\u21F5 ";			// ⇵
		return reverse ? @"\u25B3 " : @"\u25BD ";	// △ / ▽
	}
}

// The list view (SysListView32 LVS_REPORT|LVS_OWNERDATA) -> view-based
// NSTableView. The WM_CHAR message hook (WindowsDlg.cpp:296-314 — every
// WM_CHAR is diverted to the dialog's WM_CHAR_REPLACEMENT type-ahead) and
// the LVN_KEYDOWN Ctrl+A/Ctrl+C pair (run_dlgProc:553-572) map to the
// keyDown/performKeyEquivalent overrides below (Ctrl→⌘, the port's
// convention).
@interface NppWindowsTableView : NSTableView
@property (nonatomic, weak) NppWindowsDialog *dialogOwner;
@end

@implementation NppWindowsTableView

// LVN_KEYDOWN (WindowsDlg.cpp:553-572): Ctrl+A selects every row; Ctrl+C
// copies the selected pathnames when the selection is non-empty. The
// reference keeps the message flow going afterwards (the hook still turns
// the keystroke into a WM_CHAR of the control code \x01/\x03 — the
// type-ahead finds no name starting with it and lands in its restore +
// gated-beep branch :647-668; reproduced verbatim).
- (void)keyDown:(NSEvent *)event
{
	NppWindowsDialog *owner = self.dialogOwner;
	if (owner && (event.modifierFlags & NSEventModifierFlagCommand) &&
		!(event.modifierFlags & NSEventModifierFlagControl))
	{
		NSString *key = [[event charactersIgnoringModifiers] lowercaseString];
		if ([key isEqualToString:@"a"])
		{
			[owner selectAllRows];
			[owner typeAheadCharacter:0x01];
			return;
		}
		if ([key isEqualToString:@"c"])
		{
			if ([[owner selectedRows] count] != 0)
				[owner copySelectedPaths];
			[owner typeAheadCharacter:0x03];
			return;
		}
	}

	// Plain character -> WM_CHAR_REPLACEMENT type-ahead.
	if (!(event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl)))
	{
		NSString *chars = [event characters];
		if (chars.length > 0)
		{
			unichar ch = [chars characterAtIndex:0];
			if (ch >= 0x20 && ch != 0x7F)	// printable only (WM_CHAR of a
											// bare key is never a control)
			{
				[owner typeAheadCharacter:ch];
				return;
			}
		}
	}
	[super keyDown:event];
}

@end

// Flipped content view: the rc template's top-down coordinates map 1:1 and
// the WinMgr layout (WindowsDlgMap:252-273 — list fills, bottom button row)
// is recomputed on every size change.
@interface NppWindowsFlippedView : NSView
@end
@implementation NppWindowsFlippedView
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
@end

@interface NppWindowsDialog () <NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate>
@end

@implementation NppWindowsDialog
{
	NppViewManager *_viewManager;
	NppCommandDispatcher *_dispatcher;
	NppDocTabModel *_pTab;			// init() snapshot (WindowsDlg.cpp:287)

	NSWindow *_window;
	NSScrollView *_listScroll;
	NppWindowsTableView *_list;
	NSTableColumn *_columns[5];
	NSButton *_activateButton;		// IDOK "&Activate" (DEFPUSHBUTTON)
	NSButton *_saveButton;			// IDC_WINDOWS_SAVE "&Save"
	NSButton *_closeButton;			// IDC_WINDOWS_CLOSE "&Close window(s)"
	NSButton *_sortButton;			// IDC_WINDOWS_SORT "Sort &tabs"
	NSButton *_okButton;			// IDCANCEL "&OK"

	// WindowsDlg.cpp:757-759 state.
	NSInteger _currentColumn;
	NSInteger _lastSort;
	BOOL _reverseSort;

	std::vector<int> _idxMap;		// WindowsDlg.h _idxMap
	BOOL _modalActive;
	BOOL _closed;
	NSMenu *_listMenu;				// WM_CONTEXTMENU _listMenu
}

- (NSWindow *)window
{
	return _window;
}

- (instancetype)initWithViewManager:(NppViewManager *)viewManager
						 dispatcher:(NppCommandDispatcher *)dispatcher
{
	self = [super init];
	if (!self)
		return nil;
	_currentColumn = -1;
	_lastSort = -1;
	_reverseSort = NO;
	_modalActive = NO;
	_closed = NO;
	_viewManager = viewManager;
	_dispatcher = dispatcher;
	_pTab = [viewManager docTabForView:MAIN_VIEW];	// _pDocTab (the dialog
													// binds the main view's
													// tab at init)
	[self buildControls];
	return self;
}

// onInitDialog (WindowsDlg.cpp:750-827).
- (void)buildControls
{
	// WS_POPUP|WS_CAPTION|WS_SYSMENU|WS_THICKFRAME|DS_MODALFRAME (rc:19).
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
				             NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Windows"];	// CAPTION (rc:21), doCount rewrites it
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];
	[_window setMinSize:NSMakeSize(300, 160)];

	NppWindowsFlippedView *content =
		[[NppWindowsFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// IDC_WINDOWS_LIST (rc:23) — the list fills everything but the bottom
	// button row (WindowsDlgMap:252-273).
	_listScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(8, 8, kDlgW - 16, kDlgH - 16 - 14 * kDLU - 12)];
	[_listScroll setBorderType:NSBezelBorder];	// WS_BORDER
	[_listScroll setHasVerticalScroller:YES];
	[_listScroll setHasHorizontalScroller:YES];
	[_listScroll setAutohidesScrollers:YES];

	_list = [[NppWindowsTableView alloc] initWithFrame:[_listScroll frame]];
	[_list setStyle:NSTableViewStylePlain];
	[_list setAllowsMultipleSelection:YES];
	[_list setAllowsEmptySelection:YES];
	[_list setAllowsColumnReordering:YES];	// LVS_EX_HEADERDRAGDROP
	[_list setAllowsColumnResizing:YES];
	[_list setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleRegular];
										// LVS_EX_FULLROWSELECT (the whole
										// row highlights)
	[_list setUsesAlternatingRowBackgroundColors:NO];
	[_list setRowSizeStyle:NSTableViewRowSizeStyleSmall];
	[_list setDataSource:self];
	[_list setDelegate:self];
	_list.dialogOwner = self;
	[_list setTarget:self];
	[_list setDoubleAction:@selector(activateCurrent)];	// NM_DBLCLK -> IDOK

	// The five columns (onInitDialog:780-811): Name width/4, Path 300,
	// Type 100 CENTER, Size 100 CENTER, Modified time 120 (inserted CENTER
	// — the reference only resets the fmt to LEFT in updateColumnNames,
	// kept verbatim). The LVCOLUMN cx values are pixels, not dialog units.
	const struct { NSString *title; CGFloat width; BOOL center; } defs[5] = {
		{ @"Name",          0,   NO },
		{ @"Path",          300, NO },
		{ @"Type",          100, YES },
		{ @"Size",          100, YES },
		{ @"Modified time", 120, YES },	// see the note above
	};
	for (NSInteger i = 0; i < 5; ++i)
	{
		NSTableColumn *col = [[NSTableColumn alloc]
			initWithIdentifier:[NSString stringWithFormat:@"col%ld", (long)i]];
		col.width = i == 0 ? (kDlgW - 16) / 4 : defs[i].width;
		col.resizingMask = i == 1 ? NSTableColumnAutoresizingMask : NSTableColumnUserResizingMask;
		NSTableHeaderCell *header = [[NSTableHeaderCell alloc] init];
		[header setAlignment:defs[i].center ? NSTextAlignmentCenter : NSTextAlignmentLeft];
		col.headerCell = header;
		col.title = [HeaderGlyph(i, _currentColumn, _reverseSort) stringByAppendingString:defs[i].title];
		[_list addTableColumn:col];
		_columns[i] = col;
	}

	[_listScroll setDocumentView:_list];
	[content addSubview:_listScroll];
	[self buildListMenu];

	// The bottom button row (WindowsDlgMap:259-270): Activate, Save, Close
	// window(s), Sort tabs, [spacer], OK.
	const CGFloat bw = 60 * kDLU, bh = 14 * kDLU, by = kDlgH - 8 - bh;
	_activateButton = [self buttonAt:NSMakeRect(8, by, bw, bh)
							   title:@"Activate"
							  action:@selector(activateCurrent)
						defaultCell:YES];			// DEFPUSHBUTTON (rc:24)
	_saveButton = [self buttonAt:NSMakeRect(8 + (bw + 6), by, bw, bh)
						   title:@"Save"
						  action:@selector(doSave)
					defaultCell:NO];
	_closeButton = [self buttonAt:NSMakeRect(8 + 2 * (bw + 6), by, bw, bh)
							title:@"Close window(s)"
						   action:@selector(doClose)
					 defaultCell:NO];
	_sortButton = [self buttonAt:NSMakeRect(8 + 3 * (bw + 6), by, bw, bh)
						   title:@"Sort tabs"
						  action:@selector(sortTabsClicked)
					defaultCell:NO];
	_okButton = [self buttonAt:NSMakeRect(kDlgW - 8 - bw, by, bw, bh)
						 title:@"OK"
						action:@selector(cancelClicked)
				  defaultCell:NO];
	_okButton.keyEquivalent = @"\033";	// Esc = IDCANCEL

	// LVSICF + first layout; onInitDialog ends with doRefresh (:825).
	[self fitColumnsToSize];

	// _lastKnownLocation restore (:815-823), else goToCenter.
	if (_lastKnownLocation.size.width > 0 && _lastKnownLocation.size.height > 0)
		[_window setFrame:_lastKnownLocation display:NO];
	else
		[_window center];
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title action:(SEL)action defaultCell:(BOOL)isDef
{
	NSButton *b = [[NSButton alloc] initWithFrame:frame];
	[b setTitle:title];
	[b setBezelStyle:NSBezelStyleRounded];
	[b setTarget:self];
	[b setAction:action];
	if (isDef)
		[b setKeyEquivalent:@"\r"];
	[[_window contentView] addSubview:b];
	return b;
}

- (void)layoutButtonsAndList
{
	// WinMgr CalcLayout on resize (WindowsDlg.cpp:927-931): the list keeps
	// the whole area above the button row.
	NSSize sz = [[_window contentView] bounds].size;
	_listScroll.frame = NSMakeRect(8, 8, sz.width - 16, sz.height - 16 - 14 * kDLU - 12);
	const CGFloat bw = 60 * kDLU, bh = 14 * kDLU, by = sz.height - 8 - bh;
	_activateButton.frame = NSMakeRect(8, by, bw, bh);
	_saveButton.frame = NSMakeRect(8 + (bw + 6), by, bw, bh);
	_closeButton.frame = NSMakeRect(8 + 2 * (bw + 6), by, bw, bh);
	_sortButton.frame = NSMakeRect(8 + 3 * (bw + 6), by, bw, bh);
	_okButton.frame = NSMakeRect(sz.width - 8 - bw, by, bw, bh);
	[self fitColumnsToSize];
}

// fitColumnsToSize (WindowsDlg.cpp:986-1001) — Path absorbs the remaining
// width (minus the vertical scroller and 1px).
- (void)fitColumnsToSize
{
	CGFloat len = _listScroll.contentSize.width;	// GetClientRect(_hList)
	len -= _columns[0].width;
	len -= _columns[2].width;
	len -= _columns[3].width;
	len -= _columns[4].width;
	len -= [NSScroller scrollerWidthForControlSize:NSControlSizeRegular
									 scrollerStyle:NSScrollerStyleLegacy];
	len -= 1;
	if (len > 40)
		_columns[1].width = len;
}

// ---------------------------------------------------------------------------
// doDialog / showWindow
// ---------------------------------------------------------------------------

// doDialog (WindowsDlg.cpp:741-748) — myCreateDialogBoxIndirectParam: the
// modal loop runs until EndDialog (Activate / OK / close box / the
// doClose-empty branch).
- (void)doDialog
{
	[self showWindow];
	_modalActive = YES;
	[NSApp runModalForWindow:_window];
	_modalActive = NO;
}

// The non-pumping entry (suite + QA). The reference's dialog is built fresh
// per invocation (NppCommands.cpp:4126-4129 stack object), so the state is
// always fresh here too.
- (void)showWindow
{
	_closed = NO;
	[self layoutButtonsAndList];
	[self updateButtonState];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	[self doRefresh];
}

- (BOOL)isWindowVisible
{
	return [_window isVisible];
}

- (void)closeWindow
{
	// destroy() / EndDialog — remember the position (WindowsDlg.cpp:1049,
	// :1067, :367).
	_lastKnownLocation = [_window frame];
	if (_modalActive)
		[NSApp stopModalWithCode:_closed ? 0 : 1];
	_closed = YES;
	[_window orderOut:nil];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	[self closeWindow];		// WM_CLOSE -> EndDialog (IDCANCEL semantics)
	return NO;
}

- (void)windowDidResize:(NSNotification *)notification
{
	(void)notification;
	[self layoutButtonsAndList];
}

// ---------------------------------------------------------------------------
// NSTableView data source / delegate — the LVN_GETDISPINFO pull model
// ---------------------------------------------------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	(void)tableView;
	return (NSInteger)_idxMap.size();
}

// getBuffer (WindowsDlg.cpp:1320-1331).
- (Buffer *)getBuffer:(NSInteger)index
{
	if (index < 0 || index >= (NSInteger)_idxMap.size())
		return nullptr;
	index = _idxMap[(size_t)index];
	if (index < 0 || !_pTab || index >= (NSInteger)_pTab->nbItem())
		return nullptr;
	return MainFileManager.getBufferByID(_pTab->getBufferByIndex((size_t)index));
}

// WM_NOTIFY LVN_GETDISPINFO (WindowsDlg.cpp:434-518) — the five cell
// texts, verbatim.
- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column
{
	Buffer *buf = [self getBuffer:row];
	if (!buf)
		return @"";
	std::wstring text;
	if (column == 0)	// file name
	{
		text = buf->getFileName();
		if (buf->isDirty())
			text += L'*';
		else if (buf->isReadOnly())
			text += readonlyString;
	}
	else if (column == 1)	// directory
	{
		const wchar_t *fullName = buf->getFullPathName();
		const wchar_t *fileName = buf->getFileName();
		intptr_t len = (intptr_t)(::wcslen(fullName) - ::wcslen(fileName));
		if (len <= 0)
		{
			len = 1;
			fullName = L"";		// the reference reads the NUL — empty cell
		}
		text.assign(fullName, (size_t)len);
	}
	else if (column == 2)	// Type
	{
		Lang *lang = nppGetLangFromID(buf->getLangType());
		if (lang)
			text = lang->getLangName();
	}
	else if (column == 3)	// size
	{
		text = std::to_wstring(buf->docLength());
	}
	else if (column == 4)	// Modified time
	{
		NppFileTime ft = buf->getLastModifiedTimestamp();
		if (ft._100nsSince1601 != 0)
		{
			// FileTimeToLocalFileTime + FileTimeToSystemTime +
			// "%04u-%02u-%02u %02u:%02u:%02u" — 100-ns ticks since 1601 ->
			// Unix epoch seconds -> localtime (Tier-2 equivalent).
			time_t t = (time_t)(ft._100nsSince1601 / 10000000ULL) - 11644473600LL;
			struct tm tmv{};
			::localtime_r(&t, &tmv);
			wchar_t bufW[20];
			::swprintf(bufW, 20, L"%04d-%02d-%02d %02d:%02d:%02d",
			           tmv.tm_year + 1900, tmv.tm_mon + 1, tmv.tm_mday,
			           tmv.tm_hour, tmv.tm_min, tmv.tm_sec);
			text = bufW;
		}
	}
	return W(text);
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
	NSInteger column = [tableView columnWithIdentifier:tableColumn.identifier];
	NSString *text = [self textAtRow:row column:column];
	NSTextField *cell = [tableView makeViewWithIdentifier:@"NppWindowsCell" owner:self];
	if (!cell)
	{
		cell = [[NSTextField alloc] initWithFrame:NSZeroRect];
		cell.identifier = @"NppWindowsCell";
		cell.editable = NO;
		cell.bordered = NO;
		cell.drawsBackground = NO;
		cell.font = [NSFont systemFontOfSize:11];
		cell.lineBreakMode = NSLineBreakByTruncatingMiddle;
	}
	cell.stringValue = text;
	cell.alignment = (column == 2 || column == 3) ? NSTextAlignmentCenter : NSTextAlignmentLeft;
	return cell;
}

// LVN_ITEMCHANGED / LVN_ODSTATECHANGED -> updateButtonState (:543-547).
- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	(void)notification;
	[self updateButtonState];
}

// ---------------------------------------------------------------------------
// updateButtonState (WindowsDlg.cpp:720-739)
// ---------------------------------------------------------------------------

- (void)updateButtonState
{
	NSUInteger nSelection = [[_list selectedRowIndexes] count];
	if (nSelection == 0)
	{
		[_activateButton setEnabled:NO];
		[_saveButton setEnabled:NO];
		[_closeButton setEnabled:NO];
	}
	else
	{
		[_saveButton setEnabled:YES];
		[_closeButton setEnabled:YES];
		[_activateButton setEnabled:nSelection == 1];
	}
	[_sortButton setEnabled:YES];
}

// ---------------------------------------------------------------------------
// doCount (WindowsDlg.cpp:1142-1152) — "Windows - Total documents:  N"
// ---------------------------------------------------------------------------

- (void)doCount
{
	NSString *msg = [NSString stringWithFormat:@"Windows - Total documents:  %zu", _idxMap.size()];
	[_window setTitle:msg];
}

- (NSString *)windowTitle
{
	return [_window title];
}

// ---------------------------------------------------------------------------
// doRefresh (WindowsDlg.cpp:958-984) + refreshMap + resetSelection
// ---------------------------------------------------------------------------

- (void)doRefresh
{
	if (_window && [_window isVisible] && _list)
	{
		size_t count = (_pTab != nullptr) ? _pTab->nbItem() : 0;
		size_t oldSize = _idxMap.size();
		if (count == oldSize)
			return;

		size_t lo = 0;
		_idxMap.resize(count);
		if (oldSize < count)
			lo = oldSize;
		for (size_t i = lo; i < count; ++i)
			_idxMap[i] = (int)i;

		[_list reloadData];		// LVM_SETITEMCOUNT + InvalidateRect
		[self resetSelection];
		[self updateButtonState];
		[self doCount];
	}
}

// refreshMap (WindowsDlg.cpp:1253-1267) — the map half of doRefresh, no
// table/label refresh.
- (void)refreshMap
{
	size_t count = (_pTab != nullptr) ? _pTab->nbItem() : 0;
	size_t oldSize = _idxMap.size();
	if (count == oldSize)
		return;

	size_t lo = 0;
	_idxMap.resize(count);
	if (oldSize < count)
		lo = oldSize;
	for (size_t i = lo; i < count; ++i)
		_idxMap[i] = (int)i;
}

// resetSelection (WindowsDlg.cpp:1003-1022) — select the row mapped to the
// current tab, deselect the rest.
- (void)resetSelection
{
	if (!_pTab)
		return;

	auto curSel = _pTab->getCurrentTabIndex();
	NSMutableIndexSet *sel = [NSMutableIndexSet indexSet];
	int pos = 0;
	for (std::vector<int>::iterator itr = _idxMap.begin(), end = _idxMap.end(); itr != end; ++itr, ++pos)
	{
		if ((size_t)*itr == curSel)
			[sel addIndex:pos];
	}
	[_list selectRowIndexes:sel byExtendingSelection:NO];
	if (sel.count > 0)
		[_list scrollRowToVisible:(NSInteger)[sel firstIndex]];
	[self updateButtonState];
}

- (NSInteger)currentTabRow
{
	if (!_pTab)
		return -1;
	auto curSel = _pTab->getCurrentTabIndex();
	for (size_t pos = 0; pos < _idxMap.size(); ++pos)
		if ((size_t)_idxMap[pos] == curSel)
			return (NSInteger)pos;
	return -1;
}

// ---------------------------------------------------------------------------
// doColumnSort (WindowsDlg.cpp:699-717) + updateColumnNames (:829-925)
// ---------------------------------------------------------------------------

- (void)doColumnSort
{
	if (_currentColumn == -1)
		return;

	// sortMap[_idxMap[i]] = row i's selection state — the selection follows
	// the buffer through the resort.
	std::vector<bool> selByBuffer(_idxMap.size(), false);
	NSIndexSet *oldSel = [_list selectedRowIndexes];
	for (size_t i = 0; i < _idxMap.size(); ++i)
		if ([oldSel containsIndex:(NSUInteger)i])
			selByBuffer[(size_t)_idxMap[i]] = true;

	std::stable_sort(_idxMap.begin(), _idxMap.end(),
	                 NppBufferEquivalent(_pTab, (int)_currentColumn, _reverseSort));

	NSMutableIndexSet *newSel = [NSMutableIndexSet indexSet];
	for (size_t i = 0; i < _idxMap.size(); ++i)
		if (selByBuffer[(size_t)_idxMap[i]])
			[newSel addIndex:i];
	[_list selectRowIndexes:newSel byExtendingSelection:NO];

	[_list reloadData];		// InvalidateRect + redraw
	[self updateButtonState];
}

// LVN_COLUMNCLICK (WindowsDlg.cpp:520-542). The header click lands through
// the delegate below; the suite seam calls headerClicked: with @(column).
- (void)tableView:(NSTableView *)tableView mouseDownInHeaderOfTableColumn:(NSTableColumn *)tableColumn
{
	[self headerClicked:@([tableView columnWithIdentifier:tableColumn.identifier])];
}

- (void)headerClicked:(id)sender
{
	NSInteger column = [sender integerValue];

	_currentColumn = column;
	if (_lastSort == _currentColumn)
	{
		_reverseSort = YES;
		_lastSort = -1;
	}
	else
	{
		_reverseSort = NO;
		_lastSort = _currentColumn;
	}

	[self updateColumnNames];
	[self doColumnSort];
}

- (void)updateColumnNames
{
	static const wchar_t *titles[5] = { L"Name", L"Path", L"Type", L"Size", L"Modified time" };
	for (NSInteger i = 0; i < 5; ++i)
	{
		// updateColumnNames:787-925 — the ⇵/▽/△ swap on the active column;
		// the Modified-time column also flips back to LEFT alignment here
		// (it was inserted CENTER, the reference's own inconsistency).
		_columns[i].title = [HeaderGlyph(i, _currentColumn, _reverseSort)
			stringByAppendingString:W(titles[i])];
		[_columns[i].headerCell setAlignment:(i == 2 || i == 3) ? NSTextAlignmentCenter : NSTextAlignmentLeft];
	}
}

- (NSString *)headerTitleAtColumn:(NSInteger)column
{
	if (column < 0 || column > 4)
		return @"";
	return _columns[column].title;
}

// ---------------------------------------------------------------------------
// IDOK — activateCurrent (WindowsDlg.cpp:1056-1070) — WDT_ACTIVATE
// ---------------------------------------------------------------------------

- (void)activateCurrent
{
	if ([[_list selectedRowIndexes] count] == 1)
	{
		NSInteger row = (NSInteger)[[_list selectedRowIndexes] firstIndex];
		int curSel = _idxMap[(size_t)row];

		// WDN_NOTIFY WDT_ACTIVATE (NppBigSwitch.cpp:4517-4522) —
		// activateDoc(curSel), processed = TRUE.
		[_viewManager activateDoc:(size_t)curSel];

		[self closeWindow];		// EndDialog(IDOK) — position remembered
	}
}

// ---------------------------------------------------------------------------
// IDC_WINDOWS_SAVE — doSave (WindowsDlg.cpp:1024-1045) — WDT_SAVE
// ---------------------------------------------------------------------------

- (void)doSave
{
	// ListView_GetNextItem walk — ascending selected rows.
	NSIndexSet *rows = [_list selectedRowIndexes];
	std::vector<UINT> items;
	for (NSUInteger i = [rows firstIndex]; i != NSNotFound; i = [rows indexGreaterThanIndex:i])
		if (i < _idxMap.size())
			items.push_back((UINT)_idxMap[i]);

	// WDN_NOTIFY WDT_SAVE (NppBigSwitch.cpp:4524-4534) — fileSave per
	// selected tab index, processed = TRUE (no map bookkeeping).
	for (UINT item : items)
		[_dispatcher fileSave:_pTab->getBufferByIndex(item)];

	[_list reloadData];		// InvalidateRect + RedrawItems — the '*' drops
	[self updateButtonState];
}

// ---------------------------------------------------------------------------
// IDC_WINDOWS_CLOSE — doClose (WindowsDlg.cpp:1072-1138) — WDT_CLOSE
// ---------------------------------------------------------------------------

- (void)doClose
{
	NSUInteger first = [[_list selectedRowIndexes] firstIndex];
	if (first == NSNotFound)	// GetNextItem == -1
		return;
	NSInteger index = (NSInteger)first;

	NSUInteger n = [[_list selectedRowIndexes] count];
	std::vector<UINT> items(n);
	std::vector<int> key(n, 0x7fffffff);

	NSIndexSet *rows = [_list selectedRowIndexes];
	NSUInteger j = 0;
	for (NSUInteger i = [rows firstIndex]; i != NSNotFound && j < n; i = [rows indexGreaterThanIndex:i], ++j)
	{
		[_list deselectRow:(NSInteger)i];	// deselect
		items[j] = (UINT)_idxMap[i];
		key[j] = (int)i;
	}

	// WDN_NOTIFY WDT_CLOSE (NppBigSwitch.cpp:4536-4558) — fileClose per
	// item; closed items are marked 0xFFFFFFFF and the remaining indices
	// above the closed tab shift down (the tab list collapsed).
	int curView = [_viewManager currentView];
	for (size_t i = 0; i < items.size(); ++i)
	{
		bool closed = [_dispatcher fileClose:_pTab->getBufferByIndex(items[i])
		                             curView:curView] ? true : false;
		UINT pos = items[i];
		if (closed)
		{
			items[i] = 0xFFFFFFFF;
			for (size_t k = i + 1; k < items.size(); ++k)
				if (items[k] > pos)
					items[k]--;
		}
	}

	// processed is always TRUE here (the reference sets it unconditionally).
	for (size_t k = 0; k < items.size(); ++k)
	{
		if (items[k] == 0xFFFFFFFFu)
		{
			// Trying to retain sort order (WindowsDlg.cpp:1100-1112).
			int oldVal = _idxMap[(size_t)key[k]];
			_idxMap[(size_t)key[k]] = -1;
			for (auto itr = _idxMap.begin(), end = _idxMap.end(); itr != end; ++itr)
				if (*itr > oldVal)
					--(*itr);
		}
	}
	_idxMap.erase(std::remove_if(_idxMap.begin(), _idxMap.end(), [](int x) { return x == -1; }),
	              _idxMap.end());

	if (_idxMap.size() < 1)
	{
		// WM_CLOSE (:1117) — the dialog ends with the last document.
		[self closeWindow];
	}
	else if (_pTab->nbItem() != _idxMap.size())
	{
		[self doRefresh];
		[_window makeFirstResponder:_closeButton];
	}
	else
	{
		// select first previously selected item (or last one if only the
		// last one was removed) — :1124-1135.
		if (index == (NSInteger)_idxMap.size())
			index -= 1;

		[_list reloadData];
		if (index >= 0)
		{
			[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)index]
			 byExtendingSelection:NO];
		}
		[_window makeFirstResponder:_closeButton];
	}
	[self doCount];
}

// ---------------------------------------------------------------------------
// IDC_WINDOWS_SORT — WM_COMMAND (:381-398) + doSortToTabs (:1269-1302)
// ---------------------------------------------------------------------------

- (void)sortTabsClicked
{
	// "they never set a column to sort by, so assume they wanted filename"
	if (_currentColumn == -1)
	{
		_currentColumn = 0;
		_reverseSort = NO;
		_lastSort = _currentColumn;

		[self updateColumnNames];
		[self doColumnSort];
	}

	[self doSortToTabs];

	// must re-sort because tab indexes changed
	[self doColumnSort];
}

- (void)doSortToTabs
{
	NSUInteger first = [[_list selectedRowIndexes] firstIndex];
	// GetNextItem == -1 -> curSel = 0 (WindowsDlg.cpp:1271-1274). The
	// reference fills nmdlg.curSel from it (:1275 + the loop), but the
	// WDT_SORT handler ignores that field (NppBigSwitch.cpp:4576 re-reads
	// getCurrentTabIndex) — kept for the record, unused here.
	NSInteger curSel = (first == NSNotFound) ? 0 : (NSInteger)first;
	(void)curSel;

	// WDT_SORT (NppBigSwitch.cpp:4560-4577): sanity nItems == nbItem,
	// collect, setBuffer(i, tempBufs[Items[i]]), activateBuffer of the
	// current tab's new occupant. VERBATIM: the handler never sets
	// nmdlg.processed, so the map is NOT rebuilt — the stale map is
	// re-sorted by the caller's trailing doColumnSort, which restores the
	// row->tab mapping (same comparator, same buffers, stable sort).
	UINT nItems = (UINT)[_list numberOfRows];
	if (nItems != (UINT)_pTab->nbItem())	// sanity check, if mismatch just abort
		return;

	std::vector<BufferID> tempBufs;
	for (UINT i = 0; i < nItems; ++i)
		tempBufs.push_back(_pTab->getBufferByIndex(i));
	for (UINT i = 0; i < nItems; ++i)
		_pTab->setBuffer(i, tempBufs[(size_t)_idxMap[i]]);
	[_viewManager activateBuffer:_pTab->getBufferByIndex((size_t)_pTab->getCurrentTabIndex())
	                    whichOne:[_viewManager currentView]];

	// NPPM_INTERNAL_DOCORDERCHANGED (NppBigSwitch.cpp:4577) — the Document List
	// and the NPPN_DOCORDERCHANGED notify both ride -docListUpdateTabOrder
	// (Phase 46 + 64).
	[_dispatcher docListUpdateTabOrder];

	// if (nmdlg.processed) — never true (see above): no clear/doRefresh.
}

// ---------------------------------------------------------------------------
// IDCANCEL "&OK" — WM_COMMAND (:365-369): remember position, EndDialog
// ---------------------------------------------------------------------------

- (void)cancelClicked
{
	[self closeWindow];
}

// ---------------------------------------------------------------------------
// WM_CONTEXTMENU (:673-694) + putItemsToClipboard (:1304-1318)
// ---------------------------------------------------------------------------

- (void)putItemsToClipboard:(BOOL)isFullPath
{
	std::vector<Buffer *> buffers;
	NSInteger i = -1;
	NSIndexSet *rows = [_list selectedRowIndexes];
	// The reference's do/while pushes getBuffer(-1) == nullptr after the
	// last row — buf2Clipboard skips nulls, kept.
	do
	{
		NSUInteger next = [rows indexGreaterThanOrEqualToIndex:(NSUInteger)(i + 1)];
		i = (next == NSNotFound) ? -1 : (NSInteger)next;
		buffers.push_back([self getBuffer:i]);
	} while (i >= 0);

	// buf2Clipboard (Common.cpp:1063-1082) — verbatim (the trailing "\r\n"
	// of the last entry included).
	const std::wstring crlf = L"\r\n";
	std::wstring selection;
	for (Buffer *buf : buffers)
	{
		if (buf)
		{
			const wchar_t *fileName = isFullPath ? buf->getFullPathName() : buf->getFileName();
			if (fileName)
				selection += fileName;
		}
		if (!selection.empty() && !(::wcslen(selection.c_str()) >= 2 &&
		    selection.compare(selection.size() - 2, 2, crlf) == 0))
			selection += crlf;
	}
	if (!selection.empty())
		nppStr2Clipboard(selection);
}

- (void)copySelectedPaths
{
	[self putItemsToClipboard:YES];	// Ctrl+C — putItemsToClipboard(true)
}

// WM_CONTEXTMENU — the two-item list menu (WindowsDlg.cpp:673-694; the
// ContextMenu wrapper -> NSMenu attached to the list). enableItem matrix
// (enableMenu = selection non-empty) lands in menuNeedsUpdate:.
- (void)buildListMenu
{
	if (!_listMenu)
	{
		_listMenu = [[NSMenu alloc] initWithTitle:@"WindowsDlg"];
		[_listMenu addItemWithTitle:@"Copy Name(s)"
							 action:@selector(menuCopyName:)
					  keyEquivalent:@""];
		[_listMenu addItemWithTitle:@"Copy Pathname(s)"
							 action:@selector(menuCopyPath:)
					  keyEquivalent:@""];
		for (NSMenuItem *item in _listMenu.itemArray)
			item.target = self;
		_listMenu.delegate = self;
		_list.menu = _listMenu;
	}
}

// ContextMenu::enableItem matrix — evaluated when the menu pops up.
- (void)menuNeedsUpdate:(NSMenu *)menu
{
	(void)menu;
	const BOOL enableMenu = [[_list selectedRowIndexes] count] != 0;
	for (NSMenuItem *item in _listMenu.itemArray)
		[item setEnabled:enableMenu];
}

- (void)menuCopyName:(id)sender
{
	(void)sender;
	[self putItemsToClipboard:NO];
}

- (void)menuCopyPath:(id)sender
{
	(void)sender;
	[self putItemsToClipboard:YES];
}

// ---------------------------------------------------------------------------
// WM_CHAR_REPLACEMENT type-ahead (WindowsDlg.cpp:577-671) — verbatim:
// select the next first-character match after the selected ones, else the
// first match, else restore the state and beep (muteSounds-gated).
// ---------------------------------------------------------------------------

- (void)selectAllRows
{
	NSMutableIndexSet *all = [NSMutableIndexSet indexSet];
	[all addIndexesInRange:NSMakeRange(0, (NSUInteger)[_list numberOfRows])];
	[_list selectRowIndexes:all byExtendingSelection:NO];
}

- (void)typeAheadCharacter:(unichar)ch
{
	// The reference only guards on the list control existing — an empty
	// list falls through to the no-match branch (state restore + beep).
	NSInteger itemCount = (NSInteger)_idxMap.size();

	// backup current state
	std::vector<bool> stateMap((size_t)itemCount, false);
	NSIndexSet *oldSel = [_list selectedRowIndexes];
	for (NSInteger index = 0; index < itemCount; ++index)
		stateMap[(size_t)index] = [oldSel containsIndex:(NSUInteger)index];

	// temporarily clear existing selection
	[_list selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];

	unichar lowerCh = ::towlower(ch);
	NSInteger firstMatchFound = -1;
	NSInteger lastMatchSel = -1;
	NSInteger targetedIndex = -1;

	for (NSInteger index = 0; index < itemCount; ++index)
	{
		// ListView_GetItem — column 0 text; the '*'/" [Read Only]" suffix
		// never changes the first character.
		NSString *text = [self textAtRow:index column:0];
		if (text.length > 0)
		{
			if (::towlower([text characterAtIndex:0]) == lowerCh)
			{
				if (firstMatchFound == -1)
					firstMatchFound = index;
				if (stateMap[(size_t)index])	// currently selected — skip
				{
					lastMatchSel = index;
					continue;
				}
				if (lastMatchSel != -1)			// the next unselected match
				{
					targetedIndex = index;
					break;
				}
			}
		}
	}

	if (targetedIndex != -1)
	{
		[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)targetedIndex]
		 byExtendingSelection:NO];
		[_list scrollRowToVisible:targetedIndex];
	}
	else if (firstMatchFound != -1)
	{
		[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)firstMatchFound]
		 byExtendingSelection:NO];
		[_list scrollRowToVisible:firstMatchFound];
	}
	else
	{
		// restore previous state + beep (the reference's MessageBeep
		// honors _muteSounds — :664-667).
		NSMutableIndexSet *restore = [NSMutableIndexSet indexSet];
		for (NSInteger index = 0; index < itemCount; ++index)
			if (stateMap[(size_t)index])
				[restore addIndex:index];
		[_list selectRowIndexes:restore byExtendingSelection:NO];

		if (!nppAppDefaults()._muteSounds)
			NSBeep();
	}
	[self updateButtonState];
}

// ---------------------------------------------------------------------------
// Table seams (suite + QA)
// ---------------------------------------------------------------------------

- (NSInteger)rowCount
{
	return (NSInteger)_idxMap.size();
}

// textAtRow:column: (the LVN_GETDISPINFO seam) is implemented above — the
// same method serves the cell views, the type-ahead and the suite.

- (NSIndexSet *)selectedRows
{
	return [_list selectedRowIndexes];
}

- (void)selectRows:(NSIndexSet *)rows
{
	[_list selectRowIndexes:rows byExtendingSelection:NO];
	[self updateButtonState];
}

@end
