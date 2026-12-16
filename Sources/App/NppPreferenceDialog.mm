// NppPreferenceDialog.mm — see NppPreferenceDialog.h for the source map.
//
// Layout: every frame is the preference.rc template's dialog units at the
// port's fixed 1.5 pt/DLU mapping, in flipped (top-left origin) views, so the
// numbers below read exactly like the .rc.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppPreferenceDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#include <string>
#include <vector>

#include "NppAppDefaults.h"   // nppAppDefaults()._statusBarShow
#include "NppFileStatus.h"    // nppDoesDirectoryExist (Cloud page, Phase 58)
#include "NppTextUnicode.h"   // string2wstring / wstring2string
#include "NppCommon.h"        // str2numberVector (IDC_COLUMNPOS_EDIT, Phase 52)
#include "EncodingMapper.h"   // EncodingMapper (the other-codepage combo, Phase 52)
#include "menuCmdID.h"        // IDM_FORMAT_ENCODE (same)
#include "Parameters.h"       // NppParameters (the NppGUI fields the pages edit)
#import "NppCommandDispatcher.h"  // the pages' ::SendMessage(::GetParent(_hParent), …)
#import "NppColourPicker.h"   // the Toolbar page's icon-colour swatch (Phase 53)
#import "NppToolbarView.h"    // NppToolbarStatusType (the Toolbar page's radios)
#import "NppDarkModeSupport.h" // nppDarkModeNSColor + the refresh fan-out (Phase 55)
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>  // UTType (File Association, Phase 56)
#include "NppDarkMode.h"       // the dark-mode engine (Phase 55)

namespace {

// The port's dialog-unit mapping (the convention since Phase 22).
constexpr CGFloat kDLU = 1.5;

// IDD_PREFERENCE_BOX 0, 0, 580, 235 (preference.rc:26).
constexpr CGFloat kDlgW = 580;
constexpr CGFloat kDlgH = 235;
// LISTBOX IDC_LIST_DLGTITLE 10,10,100,215 (rc:32).
constexpr CGFloat kListX = 10, kListY = 10, kListW = 100, kListH = 215;
// Every page template: 115,10,460,205 (rc:37, :58, :88, ...).
constexpr CGFloat kPageX = 115, kPageY = 10, kPageW = 460, kPageH = 205;
// PUSHBUTTON "Close" 320,215,50,14 (rc:33).
constexpr CGFloat kCloseX = 320, kCloseY = 215, kCloseW = 50, kCloseH = 14;

// FONT 8, "MS Shell Dlg" (rc:31) at the port's scale — the same dialog font
// every earlier port dialog uses.
NSFont *DialogFont(void)
{
	return [NSFont systemFontOfSize:11];
}

// The two surfaces the reference renders (measured on its capture: the shell's
// client is #FFFFFF, the DS_CONTROL pages are #F5F5F5 — COLOR_BTNFACE).
//
// Phase 55 — the dark pair is the reference's WM_CTLCOLORDLG answer verbatim
// (preferenceDlg.cpp:369-378 and DarkModeSubDlg's own :2505-2509): in dark mode
// BOTH surfaces come back from NppDarkMode::onCtlColorDlg(), i.e. they are both
// getDlgBackgroundColor(), so the shell/page distinction the light theme draws
// (COLOR_WINDOW vs COLOR_BTNFACE) collapses into the palette's one dialog
// colour. The light branch returns FALSE, which leaves Windows' own brushes —
// the measured #FFFFFF / #F5F5F5 the port hard-codes.
NSColor *ShellBackground(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getDlgBackgroundColor());
	return [NSColor colorWithSRGBRed:1.0 green:1.0 blue:1.0 alpha:1.0];
}

NSColor *PageBackground(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getDlgBackgroundColor());
	return [NSColor colorWithSRGBRed:245.0 / 255.0 green:245.0 / 255.0
	                           blue:245.0 / 255.0 alpha:1.0];
}

// The text colour every static, radio and checkbox label carries. Light: the
// reference's COLOR_WINDOWTEXT (black, the WM_CTLCOLORSTATIC FALSE branch);
// dark: onCtlColorDlg's SetTextColor(getTextColor()) — and the disabled
// variants read getDisabledTextColor() (paintGroupbox's title,
// NppDarkMode.cpp:1480, and onCtlColorDlgStaticText).
NSColor *DialogTextColor(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getTextColor());
	return [NSColor textColor];
}

NSColor *DialogDisabledTextColor(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getDisabledTextColor());
	return [NSColor disabledControlTextColor];
}

// SetDlgItemTextW / GetDlgItemTextW (the reference's wchar_t buffers) — the
// Tier-3 bridge every Phase-56 page needs, since the state they edit is
// std::wstring (NppGUI::_defaultDir) or wchar_t text (the language names in
// LangMenuItem::_langName, the defExtArray literals).
NSString *NppNSStringFromW(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str()];
}

std::wstring NppWStringFromNSString(NSString *s)
{
	return string2wstring(std::string([s UTF8String] ?: ""));
}

// The 1-px frame the reference's controls are drawn with — the listbox's border
// and every GROUPBOX line. Measured #AEAEAE on p51-general.png (the listbox's
// border at x 30 px and the Localization box's lines at y 108 px). Dark:
// paintGroupbox draws its frame with NppDarkMode::getEdgePen()
// (NppDarkMode.cpp:1473), i.e. the palette's edge colour.
NSColor *ControlFrame(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getEdgeColor());
	return [NSColor colorWithSRGBRed:174.0 / 255.0 green:174.0 / 255.0
	                           blue:174.0 / 255.0 alpha:1.0];
}

// IDC_LIST_DLGTITLE's own colours. Light: the Win32 listbox defaults the
// reference shows (COLOR_WINDOW fill, COLOR_WINDOWTEXT ink — white with black
// text, measured on the reference's capture). Dark: WM_CTLCOLORLISTBOX
// (preferenceDlg.cpp:369-372) answers NppDarkMode::onCtlColorListbox
// (NppDarkMode.cpp:4562-4575), which for an ENABLED listbox is onCtlColorCtrl
// — SetTextColor(getTextColor()) over getCtrlBackgroundColor(). The reference's
// dark capture says #383838 with #E0E0E0 text, which is exactly that pair
// (getCtrlBackgroundColor() is the palette's softerBackground field).
NSColor *ListBackground(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getCtrlBackgroundColor());
	return [NSColor whiteColor];
}

NSColor *ListText(void)
{
	if (NppDarkMode::isEnabled())
		return nppDarkModeNSColor(NppDarkMode::getTextColor());
	return [NSColor blackColor];
}

// The selected list row: the reference's listbox highlight (#4F94F3 measured on
// its capture) with white text.
NSColor *ListSelectionFill(void)
{
	return [NSColor colorWithSRGBRed:0x4F / 255.0 green:0x94 / 255.0
	                           blue:0xF3 / 255.0 alpha:1.0];
}

// The focus rectangle over that highlight — #C26F29, measured on the same capture
// (see NppPreferenceListRowView's drawSelectionInRect:).
NSColor *ListSelectionFocus(void)
{
	return [NSColor colorWithSRGBRed:0xC2 / 255.0 green:0x6F / 255.0
	                           blue:0x29 / 255.0 alpha:1.0];
}

// IDC_COMBO_DIALOG_FONT_SIZE's items (preferenceDlg.cpp:799), in order.
const char *const kDialogFontSizes[] = { "8", "9", "10", "11", "12", "14", "16",
	                                     "18", "20", "22", "24" };

// The _wVector entries (preferenceDlg.cpp:313-336) in list order: the page id,
// the display title (DlgInfo::_name) and the localization key (_internalName).
struct PageEntry {
	NppPreferencePageId page;
	const char *name;
	const char *internalName;
};

const PageEntry kPageEntries[] = {
	{ NppPrefPageGeneral,           "General",               "Global"             },
	{ NppPrefPageToolbar,           "Toolbar",               "Toolbar"            },
	{ NppPrefPageTabbar,            "Tab Bar",               "Tabbar"             },
	{ NppPrefPageEdit1,             "Editing 1",             "Scintillas"         },
	{ NppPrefPageEdit2,             "Editing 2",             "Scintillas2"        },
	{ NppPrefPageDarkMode,          "Dark Mode",             "DarkMode"           },
	{ NppPrefPageMargins,           "Margins/Border/Edge",   "MarginsBorderEdge"  },
	{ NppPrefPageNewDocument,       "New Document",          "NewDoc"             },
	{ NppPrefPageDefaultDirectory,  "Default Directory",     "DefaultDir"         },
	{ NppPrefPageRecentFileHistory, "Recent Files History",  "RecentFilesHistory" },
	{ NppPrefPageFileAssociation,   "File Association",      "FileAssoc"          },
	{ NppPrefPageLanguage,          "Language",              "Language"           },
	{ NppPrefPageIndentation,       "Indentation",           "Indentation"        },
	{ NppPrefPageHighlighting,      "Highlighting",          "Highlighting"       },
	{ NppPrefPagePrint,             "Print",                 "Print"              },
	{ NppPrefPageSearching,         "Searching",             "Searching"          },
	{ NppPrefPageBackup,            "Backup",                "Backup"             },
	{ NppPrefPageAutoCompletion,    "Auto-Completion",       "AutoCompletion"     },
	{ NppPrefPageMultiInstance,     "Multi-Instance & Date", "MultiInstance"      },
	{ NppPrefPageDelimiter,         "Delimiter",             "Delimiter"          },
	{ NppPrefPagePerformance,       "Performance",           "Performance"        },
	{ NppPrefPageCloudAndLink,      "Cloud & Link",          "Cloud"              },
	{ NppPrefPageSearchEngine,      "Search Engine",         "SearchEngine"       },
	{ NppPrefPageMisc,              "MISC.",                 "MISC"               },
};

// The order the child dialogs are created in (preferenceDlg.cpp:240-312):
// General first (the only one displayed there, :242), then Toolbar, Tabbar,
// Editing, Editing2, DarkMode, Margins, *Misc*, NewDocument, DefaultDirectory,
// RecentFilesHistory, FileAssoc, *Print*, *Searching*, Language, Indentation,
// Highlighting, Backup, AutoCompletion, MultiInstance, Delimiter, Performance,
// CloudAndLink, SearchEngine. The list's own order (kPageEntries) differs and
// the reference keeps both, so the port walks this table to build the pages and
// then indexes them by page id.
const NppPreferencePageId kCreationOrder[] = {
	NppPrefPageGeneral, NppPrefPageToolbar, NppPrefPageTabbar, NppPrefPageEdit1,
	NppPrefPageEdit2, NppPrefPageDarkMode, NppPrefPageMargins, NppPrefPageMisc,
	NppPrefPageNewDocument, NppPrefPageDefaultDirectory, NppPrefPageRecentFileHistory,
	NppPrefPageFileAssociation, NppPrefPagePrint, NppPrefPageSearching,
	NppPrefPageLanguage, NppPrefPageIndentation, NppPrefPageHighlighting,
	NppPrefPageBackup, NppPrefPageAutoCompletion, NppPrefPageMultiInstance,
	NppPrefPageDelimiter, NppPrefPagePerformance, NppPrefPageCloudAndLink,
	NppPrefPageSearchEngine,
};

// WM_INITDIALOG's "goto-setting-tip" (preferenceDlg.cpp:221) — the port has no
// NativeLangSpeaker until Phase 61, so this is the English default.
NSString *const kGotoSettingTip = @"Find your setting here";

// goToSection (cpp:206-232) and renameDialogTitle (cpp:589-620) read the list
// text through fixed 255/256-character buffers — the same limits.
constexpr NSUInteger kSelStrLenMax = 255;
constexpr NSUInteger kNameLenMax = 256;

// One row of the LBS_NOINTEGRALHEIGHT listbox: its 215 DLU divided by the 24
// categories.
CGFloat ListRowHeight(void)
{
	return (kListH * kDLU) / (CGFloat)NppPrefPageCount;
}

// A row of the pages' list boxes (the Language, Indentation and File
// Association lists). A Win32 LISTBOX sizes its rows to the dialog font's cell,
// which is the same cell the shell's category list divides its 215 DLU into, so
// the two share one number — one row height for every list in the dialog.
CGFloat PageListRowHeight(void)
{
	return ListRowHeight();
}

}   // namespace

// ---------------------------------------------------------------------------
// The shell's views
// ---------------------------------------------------------------------------

// The shell's client area: the white dialog surface (WM_CTLCOLORDLG ->
// NppDarkMode::onCtlColorDlg, preferenceDlg.cpp:374-378) in flipped coordinates,
// so the rc frames are the frames here.
@interface NppPreferenceContentView : NSView
@property (nonatomic, weak) NppPreferenceDialog *owner;
@end

@implementation NppPreferenceContentView

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	[ShellBackground() setFill];
	NSRectFill(self.bounds);
}

// IDCANCEL on Esc — the dialog manager's own close path (cpp:536-539).
- (void)cancelOperation:(id)sender
{
	[self.owner display:NO];
}

@end

// The category list. VK_RETURN closes the dialog: IDC_LIST_DLGTITLE is the
// listbox's own tab stop (rc:32 WS_TABSTOP) and the dialog's default button is
// its single push button, so Enter runs IDCANCEL while the list has the caret.
@interface NppPreferenceListView : NSTableView
@property (nonatomic, weak) NppPreferenceDialog *owner;
@end

@implementation NppPreferenceListView

// The focus rectangle tracks the listbox's caret, so the rows repaint when it
// arrives and when it leaves — the window's first-responder change is the moment
// that happens, and overriding becomeFirstResponder: here would fight NSView's own
// declaration of it.
// The focus rectangle tracks the listbox's caret, so the rows repaint when it
// arrives and when it leaves. The window's delegate is told at both moments
// (-windowDidChangeFirstResponder: below); AppKit posts no notification for it.
- (void)repaintFocusRects
{
	for (NSInteger row = 0; row < self.numberOfRows; ++row)
	{
		NSView *rowView = [self viewAtColumn:0 row:row makeIfNecessary:NO];
		[rowView setNeedsDisplay:YES];
	}
}

- (void)keyDown:(NSEvent *)event
{
	if (event.keyCode == 36 || event.keyCode == 76)   // VK_RETURN (main + keypad)
	{
		[self.owner display:NO];
		return;
	}
	[super keyDown:event];
}

@end

// The list's row: the reference's listbox paints the whole selected row in the
// highlight colour and its text in the matching text colour, in an active and an
// inactive window alike (the listbox is owner-coloured through NppDarkMode's
// onCtlColorListbox, preferenceDlg.cpp:369-372, which ignores the focus state).
// AppKit's own selection is therefore replaced, not recoloured.
@interface NppPreferenceListRowView : NSTableRowView
@end

@implementation NppPreferenceListRowView

// The listbox's own keyboard focus, which is what the focus rectangle tracks.
// The .rc gives the list the first tab stop (rc:32 WS_TABSTOP) and
// PreferenceDialog::doDialog activates it (cpp:497-503), so this is true in the
// dialog's normal state and false the moment the caret moves to a page control.
- (BOOL)listHasFocus
{
	NSView *table = self.enclosingScrollView.documentView;
	return table && self.window && [self.window.firstResponder isEqual:table];
}

// NSTableRowView's documented override point. The table keeps its selection
// highlight style at Regular so this runs, and the row is the only thing that
// decides what the selection looks like.
- (void)drawSelectionInRect:(NSRect)dirtyRect
{
	(void)dirtyRect;
	[ListSelectionFill() setFill];
	NSRectFill(self.bounds);
	if (!self.isSelected || ![self listHasFocus])
		return;

	// The focus rectangle: Windows' DrawFocusRect over the item rect, i.e. the
	// dotted outline the listbox draws around the current item while it has the
	// caret. Measured on the reference's row 0 (p51-general.png): the dotted rect
	// is the row's own rect (x 34..325 px, y 92..117 px — the same box as the
	// highlight), the pattern is 2 image px on and 2 off (= 2 device px, the
	// capture being 2x), one device pixel thick, and its pixels read #C26F29 over
	// the highlight — the hatch brush Wine composes from the frame colour and the
	// selection colour.
	//
	// The hatch is painted as one-device-pixel fills rather than a stroked
	// NSBezierPath: AppKit overrides the *stroke* colour inside
	// drawSelectionInRect:, so a dotted path is drawn in the selection colour
	// itself and vanishes into the fill. Fills are honoured, which is why this is
	// a run of dots rather than a dashed line.
	const CGFloat scale = self.window ? self.window.backingScaleFactor : 1.0;
	const CGFloat hair = 1.0 / scale;
	auto snap = [scale](CGFloat v) { return round(v * scale) / scale; };
	// Inset by one device pixel: the port's highlight fills the whole row, so the
	// row's own outermost pixel is where the list's 1-px frame is painted, and the
	// hatch would be drawn over by it. The reference's selection is already inset
	// from its frame by a couple of pixels, so this lands the dots in the same
	// visual place.
	const CGFloat left = snap(NSMinX(self.bounds)) + hair;
	const CGFloat top = snap(NSMinY(self.bounds)) + hair;
	const CGFloat right = snap(NSMaxX(self.bounds)) - hair;
	const CGFloat bottom = snap(NSMaxY(self.bounds)) - hair;
	const CGFloat run = 2.0 * hair;
	const CGFloat step = 4.0 * hair;   // 2 device px on, 2 off

	[ListSelectionFocus() setFill];
	for (CGFloat x = left; x + run <= right; x += step)
	{
		NSRectFill(NSMakeRect(x, top, run, hair));
		NSRectFill(NSMakeRect(x, bottom - hair, run, hair));
	}
	for (CGFloat y = top; y + run <= bottom; y += step)
	{
		NSRectFill(NSMakeRect(left, y, hair, run));
		NSRectFill(NSMakeRect(right - hair, y, hair, run));
	}
}

// The cell's text colour follows the highlight. Setting it here, instead of
// leaning on the row's interiorBackgroundStyle (deprecated in macOS 11), makes a
// programmatic selection (LB_SETCURSEL / LB_SELECTSTRING) look the same as a
// click.
- (void)applyTextColor
{
	NSColor *color = self.isSelected ? [NSColor whiteColor] : [NSColor textColor];
	for (NSView *v in self.subviews)
	{
		if ([v isKindOfClass:[NSTableCellView class]])
			((NSTableCellView *)v).textField.textColor = color;
	}
}

- (void)setSelected:(BOOL)selected
{
	[super setSelected:selected];
	[self applyTextColor];
	[self setNeedsDisplay:YES];
}

- (void)didAddSubview:(NSView *)subview
{
	[super didAddSubview:subview];
	[self applyTextColor];
}

@end

// ---------------------------------------------------------------------------
// The pages' LISTBOX controls (LBS_NOINTEGRALHEIGHT | WS_VSCROLL)
// ---------------------------------------------------------------------------
//
// IDD_PREFERENCE_SUB_LANGUAGE's two lists, IDD_PREFERENCE_SUB_INDENTATION's one
// and IDD_REGEXT_BOX's three are Win32 list boxes, which the shell's category
// list already taught the port to draw (the same white/palette fill, the same
// owner-coloured selection, the same focus rectangle). This is the reusable,
// data-backed form of that control the pages drive with LB_ADDSTRING /
// LB_DELETESTRING / LB_GETCURSEL / LB_SETITEMDATA / LB_FINDSTRINGEXACT.
//
// Tier-2 mapping (docs/PLATFORM_MAPPING.md): the Win32 list box -> an
// NSScrollView wrapping a headerless single-column NSTableView, the scroll view
// being the thing the rc rect describes (so GetDlgItem's rect and the
// EnableWindow gate both have one home). LBN_SELCHANGE ->
// tableViewSelectionDidChange: and LBN_DBLCLK -> doubleAction:, both suppressed
// while the page is reloading or setting the current item, exactly like
// LB_SETCURSEL and LB_RESETCONTENT sending no notification.

// NppPageListBox and its delegate protocol are declared in NppPreferenceDialog.h.

@implementation NppPageListBox {
	NSMutableArray<NSString *> *_items;
	NSMutableArray<id> *_itemData;
	NSTableView *_table;
	BOOL _suppressNotification;
}

- (instancetype)initWithFrameDLU:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
{
	self = [super initWithFrame:NSMakeRect(x * kDLU, y * kDLU, w * kDLU, h * kDLU)];
	if (self)
	{
		_items = [NSMutableArray array];
		_itemData = [NSMutableArray array];
		_listBoxEnabled = YES;

		// The same 1-px dialog frame the shell's listbox gets (rc WS_EX_CLIENTAREA
		// on a LISTBOX), drawn by NppFrameOverlayView over the borderless scroll
		// view's edge — the shell's createDialog does exactly this pair.
		[self setHasVerticalScroller:YES];
		[self setHasHorizontalScroller:NO];
		[self setBorderType:NSNoBorder];
		[self setAutohidesScrollers:YES];

		_table = [[NppPreferenceListView alloc] initWithFrame:self.bounds];
		[_table setStyle:NSTableViewStylePlain];
		[_table setHeaderView:nil];
		[_table setAllowsMultipleSelection:NO];
		[_table setAllowsEmptySelection:YES];   // LB_SETCURSEL(-1) is legal
		[_table setAllowsColumnReordering:NO];
		[_table setAllowsColumnResizing:NO];
		[_table setColumnAutoresizingStyle:NSTableViewNoColumnAutoresizing];
		[_table setGridStyleMask:NSTableViewGridNone];
		[_table setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleRegular];
		[_table setRowSizeStyle:NSTableViewRowSizeStyleCustom];
		[_table setRowHeight:PageListRowHeight()];
		[_table setIntercellSpacing:NSMakeSize(0, 0)];
		[_table setFont:DialogFont()];
		[_table setDataSource:self];
		[_table setDelegate:self];
		[_table setTarget:self];
		[_table setDoubleAction:@selector(listDoubleClicked:)];

		NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"page-list"];
		column.width = w * kDLU;
		column.resizingMask = NSTableColumnNoResizing;
		[_table addTableColumn:column];

		[self setDocumentView:_table];
		[self setListBoxEnabled:YES];
	}
	return self;
}

- (NSTableView *)table { return _table; }

// The list's own palette (onCtlColorListbox → onCtlColorCtrl for an enabled
// list, NppDarkMode.cpp:4562) and the disabled pair for the gate the File
// Association page raises. A disabled Win32 list box keeps its white/ctrl-
// background fill; only the ink dims.
- (void)setListBoxEnabled:(BOOL)listBoxEnabled
{
	_listBoxEnabled = listBoxEnabled;
	NSColor *fill = listBoxEnabled ? ListBackground()
	                               : (NppDarkMode::isEnabled()
		                              ? nppDarkModeNSColor(NppDarkMode::getCtrlBackgroundColor())
		                              : [NSColor colorWithSRGBRed:0xF0 / 255.0 green:0xF0 / 255.0
		                                                     blue:0xF0 / 255.0 alpha:1.0]);
	[_table setBackgroundColor:fill];
	[self setBackgroundColor:fill];
	[_table setNeedsDisplay:YES];
}

// ---- the LB_* surface -----------------------------------------------------

- (NSInteger)itemCount { return (NSInteger)_items.count; }

// LB_ADDSTRING — the notification-free append. reloadData is what posts
// NSTableViewSelectionDidChangeNotification, so the whole pass is latched and
// the current row is restored (the listbox keeps its selection across an add).
- (NSInteger)addString:(NSString *)s
{
	const NSInteger cur = [self curSel];
	[_items addObject:(s ?: @"")];
	[_itemData addObject:[NSNull null]];
	[self reloadKeepingSelection:cur];
	return (NSInteger)_items.count - 1;
}

- (void)deleteStringAtIndex:(NSInteger)i
{
	if (i < 0 || (NSUInteger)i >= _items.count)
		return;
	const NSInteger cur = [self curSel];
	[_items removeObjectAtIndex:(NSUInteger)i];
	[_itemData removeObjectAtIndex:(NSUInteger)i];
	// LB_DELETESTRING moves the caret to the next item; the port's simplest
	// faithful form is to drop it, which is what the reference's own callers
	// immediately follow up with an explicit LB_SETCURSEL with.
	[self reloadKeepingSelection:(cur == i ? -1 : (cur > i ? cur - 1 : cur))];
}

- (void)resetContent
{
	[_items removeAllObjects];
	[_itemData removeAllObjects];
	[self reloadKeepingSelection:-1];
}

- (NSString *)stringAtIndex:(NSInteger)i
{
	if (i < 0 || (NSUInteger)i >= _items.count)
		return nil;
	return _items[(NSUInteger)i];
}

- (void)setItemData:(id)data atIndex:(NSInteger)i
{
	if (i < 0 || (NSUInteger)i >= _itemData.count)
		return;
	_itemData[(NSUInteger)i] = data ?: [NSNull null];
}

- (id)itemDataAtIndex:(NSInteger)i
{
	if (i < 0 || (NSUInteger)i >= _itemData.count)
		return nil;
	id d = _itemData[(NSUInteger)i];
	return [d isKindOfClass:[NSNull class]] ? nil : d;
}

- (NSInteger)findStringExact:(NSString *)s fromIndex:(NSInteger)startIndex
{
	const NSInteger n = (NSInteger)_items.count;
	if (n == 0 || s.length == 0)
		return -1;   // LB_ERR
	for (NSInteger k = 0; k < n; ++k)
	{
		const NSInteger i = ((startIndex < 0 ? 0 : startIndex) + k) % n;
		if ([_items[(NSUInteger)i] isEqualToString:s])
			return i;
	}
	return -1;
}

- (NSInteger)curSel { return [_table selectedRow]; }

- (void)setCurSel:(NSInteger)i
{
	_suppressNotification = YES;
	if (i < 0 || (NSUInteger)i >= _items.count)
		[_table deselectAll:nil];
	else
		[_table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
	_suppressNotification = NO;
}

- (void)setCurSelVisible:(NSInteger)i
{
	[self setCurSel:i];
	if (i >= 0)
		[_table scrollRowToVisible:i];
}

- (void)reloadKeepingSelection:(NSInteger)row
{
	_suppressNotification = YES;
	[_table reloadData];
	[self setCurSel:row];
	_suppressNotification = NO;
}

// ---- the notifications ----------------------------------------------------

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	if (_suppressNotification || !_listBoxEnabled)
		return;   // LB_SETCURSEL / LB_RESETCONTENT send nothing
	if ([self.listDelegate respondsToSelector:@selector(pageListBox:selectionChanged:)])
		[self.listDelegate pageListBox:self selectionChanged:[_table selectedRow]];
}

- (void)listDoubleClicked:(id)sender
{
	(void)sender;
	if (!_listBoxEnabled)
		return;
	// clickedRow is -1 for a double click in the empty area below the items,
	// which is the LB_GETCURSEL == -1 case the reference guards (regExtDlg.cpp:
	// 148-156) and the Language page's unconditional move is not reached for.
	const NSInteger row = [_table clickedRow];
	if (row < 0)
		return;
	if ([self.listDelegate respondsToSelector:@selector(pageListBox:doubleClickedRow:)])
		[self.listDelegate pageListBox:self doubleClickedRow:row];
}

// ---- the table's data source / delegate ----------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	(void)tableView;
	return (NSInteger)_items.count;
}

- (NSView *)tableView:(NSTableView *)tableView
   viewForTableColumn:(NSTableColumn *)tableColumn
                  row:(NSInteger)row
{
	(void)tableView;
	if (row < 0 || (NSUInteger)row >= _items.count)
		return nil;

	NSTableCellView *cell = [tableView makeViewWithIdentifier:tableColumn.identifier owner:self];
	if (!cell)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0,
		                                                         tableColumn.width,
		                                                         PageListRowHeight())];
		cell.identifier = tableColumn.identifier;
		NSTextField *textField = [[NSTextField alloc] initWithFrame:NSMakeRect(2, 0,
		                                  tableColumn.width - 4, PageListRowHeight())];
		[textField setBezeled:NO];
		[textField setDrawsBackground:NO];
		[textField setEditable:NO];
		[textField setSelectable:NO];
		[textField setFont:DialogFont()];
		[textField setLineBreakMode:NSLineBreakByClipping];
		cell.textField = textField;
		[cell addSubview:textField];
	}
	// The same attributed-string ink the shell's list uses: NSTableCellView
	// re-colours its textField from backgroundStyle, which would ignore the
	// palette, and attributed values are left alone.
	NSColor *ink = _listBoxEnabled ? ListText() : DialogDisabledTextColor();
	NSDictionary *attrs = @{ NSFontAttributeName: DialogFont(),
	                         NSForegroundColorAttributeName: ink };
	[cell.textField setAttributedStringValue:
		[[NSAttributedString alloc] initWithString:_items[(NSUInteger)row]
		                                attributes:attrs]];
	return cell;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	(void)tableView;
	(void)row;
	return [[NppPreferenceListRowView alloc] initWithFrame:NSZeroRect];
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
	(void)tableView;
	(void)row;
	return PageListRowHeight();
}

// A disabled list box takes no selection (EnableWindow(FALSE) on a Win32 list
// box stops the mouse dead).
- (BOOL)tableView:(NSTableView *)tableView
    shouldSelectRow:(NSInteger)row
{
	(void)tableView;
	(void)row;
	return _listBoxEnabled;
}

@end

// EM_SETLIMITTEXT (the Win32 edit's hard character cap). AppKit has no
// equivalent message, so the cap is an NSFormatter that refuses the change and
// keeps the first n characters — the same visible result: the caret stops at
// the limit and a longer paste is truncated.
@interface NppEditLengthFormatter : NSFormatter
@property (nonatomic) NSInteger maxLength;
@end

@implementation NppEditLengthFormatter

- (NSString *)stringForObjectValue:(id)anObject
{
	return [anObject isKindOfClass:[NSString class]] ? anObject : nil;
}

- (BOOL)getObjectValue:(out id *)obj forString:(NSString *)string
        errorDescription:(out NSString **)error
{
	if (string.length > _maxLength)
		string = [string substringToIndex:(NSUInteger)_maxLength];
	if (obj)
		*obj = string;
	return YES;
}

- (BOOL)validatePartialString:(NSString **)newPartialString
       proposedSelectedRange:(NSRange *)proposedSelRange
                    originalObjectValue:(id)oldObjValue
{
	(void)proposedSelRange;
	(void)oldObjValue;
	if ((NSInteger)(*newPartialString).length > _maxLength)
	{
		*newPartialString = [*newPartialString substringToIndex:(NSUInteger)_maxLength];
		return NO;   // accepted, but changed — AppKit installs the trimmed string
	}
	return YES;
}

@end

// ---------------------------------------------------------------------------
// ControlInfoTip (Common.h:281-311, Common.cpp:2380-2450)
// ---------------------------------------------------------------------------

// The reference's balloon is a TTS_BALLOON tooltip control it *tracks*:
// TTF_TRACK + TTM_TRACKPOSITION/TTM_TRACKACTIVATE pops it where the code asks
// instead of where the mouse is, and the 2000 ms goToSection passes makes
// init() SetTimer(IDT_HIDE_TOOLTIP) (preferenceDlg.cpp:355-367 kills it).
// AppKit has no public "pop this control's tooltip now" call — showHelp: is
// NSApplication's Help-Book entry and NSView has none — so the Tier-2 native
// equivalent is a borderless tip window in the system's tip palette, placed at
// the same offset and closed on the same 2000 ms. One instance, like the single
// PreferenceDlg::_gotoTip member: showing a new tip hides the old one.
@interface NppControlInfoTip : NSWindow
- (void)showTip:(NSString *)tip overControl:(NSView *)control
       inWindow:(NSWindow *)parentWindow;
// The lifetime the balloon is given: goToSection passes 2000 ms
// (IDT_HIDE_TOOLTIP), the "(?)" help statics pass the TTM_SETDELAYTIME
// TTDT_AUTOPOP value createToolTip sets (preferenceDlg.cpp:1276, INT16_MAX - 1
// ms ≈ 32 s), which a hover tip needs because it is dismissed by the mouse
// leaving the control instead.
- (void)showTip:(NSString *)tip overControl:(NSView *)control
       inWindow:(NSWindow *)parentWindow lifeSeconds:(NSTimeInterval)life;
- (void)hideTip;
@end

@implementation NppControlInfoTip {
	NSTextField *_label;
	NSView *_body;
	NSUInteger _generation;
}

+ (instancetype)sharedTip
{
	static NppControlInfoTip *tip = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		tip = [[NppControlInfoTip alloc] init];
	});
	return tip;
}

- (instancetype)init
{
	// WS_POPUP (Common.cpp:2382-2385) — no title bar, no shadow-driven
	// activation, and it never takes the caret away from the dialog.
	self = [super initWithContentRect:NSMakeRect(0, 0, 10, 10)
	                          styleMask:NSWindowStyleMaskBorderless
	                            backing:NSBackingStoreBuffered
	                              defer:NO];
	if (self)
	{
		[self setReleasedWhenClosed:NO];
		[self setOpaque:NO];
		[self setBackgroundColor:[NSColor clearColor]];
		[self setHasShadow:YES];
		[self setExcludedFromWindowsMenu:YES];
		[self setIgnoresMouseEvents:YES];   // a tooltip never eats the click

		// The Win32 tooltip's own palette: TTS_BALLOON with no TTM_SETTIPBKCOLOR
		// (Common.cpp:2380-2408 sets none), so the control paints COLOR_INFOBK
		// (#FFFFE1) with COLOR_INFOTEXT text and COLOR_WINDOWFRAME border, and the
		// port's dark-mode phase (55) is what would ever recolour it. Square
		// corners: the tooltip is a plain rect on Windows, and the layer's default
		// corner radius would give the macOS HUD look.
		_body = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
		_body.wantsLayer = YES;
		_body.layer.cornerRadius = 0.0;
		_body.layer.backgroundColor =
			[NSColor colorWithSRGBRed:0xFF / 255.0 green:0xFF / 255.0
			                     blue:0xE1 / 255.0 alpha:1.0].CGColor;
		_body.layer.borderWidth = 1.0;
		_body.layer.borderColor = [NSColor blackColor].CGColor;

		_label = [[NSTextField alloc] initWithFrame:NSZeroRect];
		_label.bezeled = NO;
		_label.drawsBackground = NO;
		_label.editable = NO;
		_label.selectable = NO;
		_label.font = DialogFont();
		_label.textColor = [NSColor blackColor];
		_label.maximumNumberOfLines = 0;
		_label.lineBreakMode = NSLineBreakByWordWrapping;
		[_body addSubview:_label];
		[self setContentView:_body];
	}
	return self;
}

// TTM_SETMAXTIPWIDTH, 200: the reference's balloon is 200 *device* pixels wide
// at its 150 % capture, i.e. 133 pt at the port's scale (the same 1/kDLU the
// rc's dialog units are divided by to reach points).
static const CGFloat kTipMaxWidth = 200.0 / 1.5;

- (void)showTip:(NSString *)tip overControl:(NSView *)control
       inWindow:(NSWindow *)parentWindow
{
	// goToSection's IDT_HIDE_TOOLTIP = 2000 ms (preferenceDlg.cpp:221).
	[self showTip:tip overControl:control inWindow:parentWindow lifeSeconds:2.0];
}

- (void)showTip:(NSString *)tip overControl:(NSView *)control
       inWindow:(NSWindow *)parentWindow lifeSeconds:(NSTimeInterval)life
{
	if (!control || !parentWindow)
		return;
	[self hideTip];

	// The reference hands the string to the tool (TTM_ADDTOOL's
	// _toolInfo.lpszText = tipStr, Common.cpp:2395), which is the only thing that
	// makes the balloon say anything.
	_label.stringValue = tip;

	// The wrapped text box, measured inside the 200/1.5 pt cap. The label's own
	// fitting size is what the cell draws into, so it is what the window is sized
	// from: NSString sizeWithAttributes: came back ~4 pt narrow for this string and
	// clipped the last word against the window's edge, and the reference's tooltip
	// sizes its window from the control's own text metrics too.
	const CGFloat innerMaxW = kTipMaxWidth - 12.0;
	NSTextFieldCell *tipCell = (NSTextFieldCell *)_label.cell;
	[tipCell setWraps:YES];
	[tipCell setScrollable:NO];
	_label.maximumNumberOfLines = 0;
	_label.preferredMaxLayoutWidth = innerMaxW;
	const NSSize fit = _label.fittingSize;
	const CGFloat innerW = MIN(ceil(fit.width), innerMaxW);
	const CGFloat innerH = ceil(fit.height);
	const CGFloat w = innerW + 12.0;
	const CGFloat h = innerH + 8.0;
	_label.frame = NSMakeRect(6.0, (h - innerH) / 2.0, innerW, innerH);
	_body.frame = NSMakeRect(0, 0, w, h);
	[self setContentSize:NSMakeSize(w, h)];

	// ControlInfoTip::show(middle) (Common.cpp:2414-2434): xPos is the control's
	// centre-x and yPos its top + 25, and TTM_TRACKPOSITION puts the balloon's
	// *top-left corner* there — so the balloon hangs to the right of the control's
	// centre rather than being centred on it. The 25 is a device offset, hence
	// 25/kDLU points here. The window origin is the bottom-left in Cocoa, hence
	// the height subtraction. The tooltip control is owned by the dialog
	// (CreateWindowEx's hWndParent is _hParent), so the tip rides with it.
	const NSRect inWindow = [control convertRect:control.bounds toView:nil];
	const NSRect onScreen = [parentWindow convertRectToScreen:inWindow];
	const CGFloat x = NSMidX(onScreen);
	const CGFloat y = NSMaxY(onScreen) - 25.0 / kDLU - h;
	[self setFrameOrigin:NSMakePoint(x, y)];
	[parentWindow addChildWindow:self ordered:NSWindowAbove];
	[self orderFront:nil];

	// IDT_HIDE_TOOLTIP after remainTimeMillisecond = 2000 (preferenceDlg.cpp
	// :221, :355-367). The generation guard is what KillTimer gives the
	// reference when a second goToSection replaces the tip.
	const NSUInteger generation = ++_generation;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(life * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		if (generation == self->_generation)
			[self hideTip];
	});
}

- (void)hideTip
{
	++_generation;
	[self orderOut:nil];
	[self.parentWindow removeChildWindow:self];
}

@end

// ---------------------------------------------------------------------------
// The "(?)" help static (preference.rc's SS_NOTIFY LTEXTs + createToolTip,
// Common.cpp:1230-1292)
// ---------------------------------------------------------------------------

// The reference's help static is a plain LTEXT whose text colour comes from
// WM_CTLCOLORSTATIC -> NppDarkMode::onCtlColorDlgLinkText (NppDarkMode.cpp:
// 4549-4560): COLOR_HOTLIGHT while the control is enabled, COLOR_GRAYTEXT when
// it is not. COLOR_HOTLIGHT's Windows default is #0066CC.
//
// createToolTip turns it into a tooltip: TTS_BALLOON, TTM_SETMAXTIPWIDTH 200,
// TTM_SETDELAYTIME TTDT_INITIAL 200 ms (isHelpTipStaticTextCtrl, so it pops
// "almost immediately") and TTDT_AUTOPOP INT16_MAX - 1 ms, and the subclass it
// installs makes a *click* show the tip too. The port's Tier-2 equivalent is
// the same balloon window, popped by a tracking area after 200 ms and by
// -mouseDown:, and dismissed when the pointer leaves — the behaviour a Windows
// hover tooltip has.
@interface NppHelpTipStatic : NSTextField
@property (nonatomic, copy) NSString *tipText;
@end

@implementation NppHelpTipStatic {
	NSTrackingArea *_tracking;
}

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		self.bezeled = NO;
		self.drawsBackground = NO;
		self.editable = NO;
		self.selectable = NO;
		self.font = DialogFont();
		self.stringValue = @"(?)";
		// onCtlColorDlgLinkText(hdc, true) — the enabled branch, which every
		// page's tip is unless the reference disables its control.
		self.textColor = [NSColor colorWithSRGBRed:0x00 / 255.0 green:0x66 / 255.0
		                                      blue:0xCC / 255.0 alpha:1.0];
	}
	return self;
}

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	if (_tracking)
		[self removeTrackingArea:_tracking];
	_tracking = [[NSTrackingArea alloc] initWithRect:self.bounds
	                                        options:(NSTrackingMouseEnteredAndExited |
	                                                 NSTrackingActiveInActiveApp)
	                                          owner:self userInfo:nil];
	[self addTrackingArea:_tracking];
}

- (void)mouseEntered:(NSEvent *)event
{
	// TTDT_INITIAL 200 ms (Common.cpp:1281).
	[self performSelector:@selector(showTipNow) withObject:nil afterDelay:0.2];
}

- (void)mouseExited:(NSEvent *)event
{
	[NSObject cancelPreviousPerformRequestsWithTarget:self
	                                         selector:@selector(showTipNow)
                                           object:nil];
	[[NppControlInfoTip sharedTip] hideTip];
}

- (void)mouseDown:(NSEvent *)event
{
	// helpTipStaticTextCtrlParentClickProc — clicking the static shows the tip.
	[NSObject cancelPreviousPerformRequestsWithTarget:self
	                                         selector:@selector(showTipNow)
                                           object:nil];
	[self showTipNow];
}

- (void)showTipNow
{
	if (self.tipText.length == 0)
		return;
	[[NppControlInfoTip sharedTip] showTip:self.tipText
	                           overControl:self
	                              inWindow:self.window
	                           lifeSeconds:(INT16_MAX - 1) / 1000.0];
}

@end

// ---------------------------------------------------------------------------
// NppGroupBoxView — GROUPBOX
// ---------------------------------------------------------------------------

// GROUPBOX as the themed Win32 renderer draws it, which is what the reference
// shows: a 1-px #AEAEAE rectangle whose interior is *not* filled (the page's own
// COLOR_BTNFACE shows through) and whose top edge is broken by the title.
// Measured on the reference's General page (p51-general.png, 2 px per point, the
// Localization box at 134,3,186,36 = rc:40):
//   - the title's ink starts 1 pt below the control rect's top and its advance
//     rect is centred on the box ("Localization" ink 968..1075 px, box centre
//     1027 px, gap 968..1083 px);
//   - the frame's top line runs 4 pt below the rect's top, i.e. *through* the
//     title, and the bottom line sits 1.4 pt above the rect's bottom;
//   - the left and right lines are flush with the rect.
// Those are the reference's own pixels at its 1.621 pt/DLU vertical scale, so the
// port takes the same fractions of a DLU at its 1.5 pt/DLU.
@interface NppGroupBoxView : NSView
@property (nonatomic, copy) NSString *boxTitle;
// BS_CENTER, per box: every GROUPBOX in the two pages this phase ports has it.
@property (nonatomic) BOOL centered;
// WS_DISABLED on the GROUPBOX, which is how the reference paints a group-box
// title with getDisabledTextColor() (paintGroupbox, NppDarkMode.cpp:1480). The
// Highlighting page's "Matching" box is the one box that gets it — and only in
// dark mode (preferenceDlg.cpp:5080-5082 / :5140-5144 guard the EnableWindow
// with NppDarkMode::isEnabled()), so the setter is a no-op while the palette is
// light. That is why the property is written through -setEnabledTitle: below.
@property (nonatomic) BOOL titleDisabled;
// The gate the reference puts around that EnableWindow (see the property).
- (void)setEnabledTitle:(BOOL)enabled;
@end

@implementation NppGroupBoxView

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return NO; }

// The Highlighting page's gate, verbatim in its oddity: the reference wraps the
// EnableWindow on IDC_SMARTHILITEMATCHING_STATIC in `if (NppDarkMode::
// isEnabled())` twice (preferenceDlg.cpp:5080-5082 and :5140-5144), so in light
// mode the box's title never greys no matter what the Smart-Highlighting switch
// says. The gate lives here so both call sites keep it.
- (void)setEnabledTitle:(BOOL)enabled
{
	self.titleDisabled = (enabled || !NppDarkMode::isEnabled()) ? NO : YES;
	[self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect
{
	// The title, when the rc gives the box one. A caption-less GROUPBOX still
	// draws its frame: the Backup page's IDC_BACKUPDIR_USERCUSTOMDIR_GRPSTATIC
	// (preference.rc:475, `GROUPBOX "",…,89,156,269,37`) is the dialog's only
	// one, and the reference draws its rectangle anyway — its two side lines
	// are there in its own capture of that page.
	NSSize ts = NSMakeSize(0.0, 0.0);
	CGFloat tx = 0.0;
	if (_boxTitle.length != 0)
	{
		// paintGroupbox (NppDarkMode.cpp:1480) paints the title with
		// getTextColor(), or getDisabledTextColor() for a WS_DISABLED box — the
		// Highlighting page's "Matching" box is the one that takes that branch
		// (see setEnabledTitle: above).
		NSDictionary *attrs = @{ NSFontAttributeName: DialogFont(),
		                         NSForegroundColorAttributeName: _titleDisabled
		                           ? DialogDisabledTextColor() : DialogTextColor() };
		ts = [_boxTitle sizeWithAttributes:attrs];
		const CGFloat w = self.bounds.size.width;
		tx = _centered ? trunc((w - ts.width) / 2.0) : 4.0;

		// The reference's title ink begins 1 pt under the rect's top;
		// drawAtPoint: places the *line* box, whose top sits above the ink by
		// the font's internal leading (ascender - capHeight for these glyphs).
		const CGFloat inkTopGap =
			MAX(0.0, DialogFont().ascender - DialogFont().capHeight);
		[_boxTitle drawAtPoint:NSMakePoint(tx, 1.0 - inkTopGap) withAttributes:attrs];
	}

	// One device pixel, as the reference's frame is (1 image px at 2x) — and on
	// the pixel grid, so the line is one full-strength row rather than two
	// antialiased half-strength ones.
	const CGFloat scale = self.window ? self.window.backingScaleFactor : 1.0;
	const CGFloat hair = 1.0 / scale;
	auto snap = [scale](CGFloat v) { return round(v * scale) / scale; };

	// The reference's two group-box renderers put the top line 1 pt apart: light
	// gets uxtheme's DrawThemeBackground(BP_GROUPBOX), dark gets
	// NppDarkMode::paintGroupbox (NppDarkMode.cpp:1473-1502), which insets
	// rcBackground by textSize.cy / 2 before paintRoundFrameRect draws it.
	// Measured on the reference's own two captures of this page: the Tones box's
	// top line is at image row 250 px in the light one and 252 px in the dark
	// one, while its bottom line is at 668 px in both — so only the top moved.
	// 1 pt at the reference's 1.621 pt/DLU is 0.617 DLU = 0.93 pt here.
	const CGFloat topInset = (2.5 + (NppDarkMode::isEnabled() ? 1.0 / 1.621 : 0.0)) * kDLU;
	const CGFloat top = snap(self.bounds.origin.y + topInset);
	const CGFloat bottom = snap(NSMaxY(self.bounds) - 0.9 * kDLU);
	const CGFloat left = snap(self.bounds.origin.x);
	const CGFloat right = snap(NSMaxX(self.bounds));

	[ControlFrame() setFill];
	// The two sides and the bottom, then the top edge in the two runs the label
	// leaves standing.
	NSRectFill(NSMakeRect(left, top, hair, bottom - top));
	NSRectFill(NSMakeRect(right - hair, top, hair, bottom - top));
	NSRectFill(NSMakeRect(left, bottom - hair, right - left, hair));
	if (tx > left)
		NSRectFill(NSMakeRect(left, top, tx - left, hair));
	if (tx + ts.width < right)
		NSRectFill(NSMakeRect(tx + ts.width, top, right - (tx + ts.width), hair));
}

@end

// ---------------------------------------------------------------------------
// NppFrameOverlayView — a plain control frame
// ---------------------------------------------------------------------------

// The reference's LISTBOX has the dialog's plain 1-px #AEAEAE frame, no bevel.
// NSScrollView's own border is either the light NSLineBorder or the 3D
// NSBezelBorder, and its colour is not settable in this SDK, so the scroll view
// is left borderless and this decoration sits on top of its edge. It answers nil
// to hitTest:, so it is pixels only.
@interface NppFrameOverlayView : NSView
@end

@implementation NppFrameOverlayView

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return NO; }
- (NSView *)hitTest:(NSPoint)point { return nil; }

- (void)drawRect:(NSRect)dirtyRect
{
	const CGFloat scale = self.window ? self.window.backingScaleFactor : 1.0;
	const CGFloat hair = 1.0 / scale;
	auto snap = [scale](CGFloat v) { return round(v * scale) / scale; };
	const CGFloat x = snap(self.bounds.origin.x);
	const CGFloat y = snap(self.bounds.origin.y);
	const CGFloat right = snap(NSMaxX(self.bounds));
	const CGFloat bottom = snap(NSMaxY(self.bounds));

	[ControlFrame() setFill];
	NSRectFill(NSMakeRect(x, y, right - x, hair));
	NSRectFill(NSMakeRect(x, bottom - hair, right - x, hair));
	NSRectFill(NSMakeRect(x, y, hair, bottom - y));
	NSRectFill(NSMakeRect(right - hair, y, hair, bottom - y));
}

@end

// ---------------------------------------------------------------------------
// NppPreferencePage — the DlgInfo record and its child window
// ---------------------------------------------------------------------------

@interface NppPreferencePage () <NSTextFieldDelegate>
// The shell, for the pages' ::SendMessage(::GetParent(_hParent), …) seam.
@property (nonatomic, weak) NppPreferenceDialog *owner;
- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName;
// The control-id map GetDlgItem(page, ctrlID) reads (the deep-link target).
- (void)registerControl:(NSView *)view forId:(NSInteger)ctrlID;
// WM_COMMAND's LOWORD(wParam) for an action sender — GetDlgItem's inverse.
- (NSInteger)controlIdForView:(NSView *)view;
// The rc builders, all taking dialog units.
- (NppGroupBoxView *)groupBoxAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                           title:(NSString *)title centered:(BOOL)centered;
- (NSTextField *)labelAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                    title:(NSString *)title rightAligned:(BOOL)rightAligned;
- (NSButton *)checkAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                 title:(NSString *)title action:(SEL)action;
- (NSButton *)radioAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                 title:(NSString *)title action:(SEL)action;
- (NSPopUpButton *)dropDownAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w action:(SEL)action;
- (NSTextField *)editAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h;
// msctls_trackbar32 (TBS_AUTOTICKS | TBS_BOTH | TBS_NOTICKS — the range is set
// in code and no tick marks are drawn, so the port's slider hides its ticks).
- (NSSlider *)sliderAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                    min:(NSInteger)minVal max:(NSInteger)maxVal
                 interval:(NSInteger)interval action:(SEL)action;
// PUSHBUTTON — the small "..." / "?" launchers (16x14 DLU, Phase 54), built
// like the shell's Close button.
- (NSButton *)pushAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                title:(NSString *)title action:(SEL)action;
// The "(?)" SS_NOTIFY help static + its createToolTip balloon.
- (NppHelpTipStatic *)helpTipAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                        tipText:(NSString *)tipText;
// EDITTEXT ES_MULTILINE (the vertical-edge column list): a wrapping, editable
// field. Its input filter is the EditNumSpaceProc port in
// textView:shouldChangeTextInRange:replacementString:.
- (NSTextField *)multiLineEditAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h;
// LISTBOX LBS_NOINTEGRALHEIGHT | WS_VSCROLL | WS_TABSTOP — the pages' five
// lists (Language x2, Indentation x1, File Association x3). See NppPageListBox
// above for the LB_* surface and the Tier-2 mapping.
- (NppPageListBox *)listAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h;
// EN_CHANGE (the pages' WM_COMMAND branch that tests HIWORD(wParam) == EN_CHANGE).
- (void)textChanged:(NSTextField *)field;
@end

@implementation NppPreferencePage {
	NSMutableDictionary<NSNumber *, NSView *> *_controlsById;
	// Phase 55 — every text-bearing control the builders created (the set the
	// reference's autoThemeChildControls walks).
	NSMutableArray<NSView *> *_textControls;
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithFrame:NSMakeRect(kPageX * kDLU, kPageY * kDLU,
	                                       kPageW * kDLU, kPageH * kDLU)];
	if (self)
	{
		_displayName = [displayName copy];
		_internalName = [internalName copy];
		_controlsById = [NSMutableDictionary dictionary];
		_textControls = [NSMutableArray array];
		self.hidden = YES;   // the child templates carry no WS_VISIBLE
	}
	return self;
}

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	// DS_CONTROL child dialog: COLOR_BTNFACE (measured #F5F5F5).
	[PageBackground() setFill];
	NSRectFill(self.bounds);
}

- (void)loadSettings { /* the pages without controls have no WM_INITDIALOG body */ }

- (NSView *)controlForId:(NSInteger)ctrlID
{
	return _controlsById[@(ctrlID)];
}

- (void)registerControl:(NSView *)view forId:(NSInteger)ctrlID
{
	if (!view)
		return;
	_controlsById[@(ctrlID)] = view;
}

// WM_COMMAND's LOWORD(wParam) — the id the sender was registered under, i.e.
// GetDlgItem's inverse. The map holds at most a handful of controls per page, so
// the reverse scan is the cheapest faithful form of it.
- (NSInteger)controlIdForView:(NSView *)view
{
	for (NSNumber *key in _controlsById)
	{
		if (_controlsById[key] == view)
			return key.integerValue;
	}
	return -1;
}

// ---- Phase 55: the palette-driven label ink -------------------------------
//
// The reference's dark renderer paints every label itself: paintButton uses
// getTextColor() and getDisabledTextColor() for a WS_DISABLED control
// (NppDarkMode.cpp:1175-1181), paintGroupbox the same pair for the box title
// (:1480), and onCtlColorDlgStaticText the same pair for the statics
// (:4536-4547). AppKit picks its own ink for a control, so the port pins the
// same two colours through the attributed title. The list is every
// text-bearing control the builders below created — the same set the reference
// walks with autoThemeChildControls — and NppPreferenceDialog's
// NPPM_INTERNAL_REFRESHDARKMODE equivalent re-runs the pass over it.
- (void)noteTextControl:(NSView *)view
{
	if (view)
		[_textControls addObject:view];
}

- (void)applyPaletteTextColour:(NSView *)view
{
	const BOOL enabled = [view isKindOfClass:[NSControl class]]
		? [(NSControl *)view isEnabled] : YES;
	NSColor *ink = enabled ? DialogTextColor() : DialogDisabledTextColor();

	if ([view isKindOfClass:[NSButton class]])
	{
		NSButton *b = (NSButton *)view;
		b.attributedTitle = [[NSAttributedString alloc] initWithString:b.title
			attributes:@{ NSFontAttributeName: DialogFont(),
			              NSForegroundColorAttributeName: ink }];
	}
	else if ([view isKindOfClass:[NSTextField class]])
	{
		NSTextField *f = (NSTextField *)view;
		((NSTextFieldCell *)f.cell).textColor = ink;
		((NSTextFieldCell *)f.cell).font = DialogFont();
	}
}

// The page's NPPM_INTERNAL_REFRESHDARKMODE (the reference's
// autoThemeChildControls + the repaint the ::SendMessage fan-out ends with).
- (void)refreshDarkMode
{
	for (NSView *view in _textControls)
		[self applyPaletteTextColour:view];
	[self setNeedsDisplay:YES];
}

// ---- the rc builders ------------------------------------------------------

// GROUPBOX with BS_CENTER (both ported pages use it on every group box). The rc
// frame's first DLU row is the title strip, so the box body starts one DLU
// below the frame's top; the title is the rc's text with its '&' mnemonic
// markers dropped (the port's menu-label precedent).
- (NppGroupBoxView *)groupBoxAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                           title:(NSString *)title centered:(BOOL)centered
{
	// The view covers the whole rc rect, including the title strip: the frame is
	// inset inside it, exactly as the reference's group box draws its line below
	// the label instead of having the caller reserve the strip.
	NppGroupBoxView *box = [[NppGroupBoxView alloc]
		initWithFrame:NSMakeRect(x * kDLU, y * kDLU, w * kDLU, h * kDLU)];
	[box setBoxTitle:title];
	[box setCentered:centered];
	[self addSubview:box];
	return box;
}

- (NSTextField *)labelAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                    title:(NSString *)title rightAligned:(BOOL)rightAligned
{
	NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                                   w * kDLU, h * kDLU)];
	[field setBezeled:NO];
	[field setDrawsBackground:NO];
	[field setEditable:NO];
	[field setSelectable:NO];
	[field setFont:DialogFont()];
	[field setAlignment:rightAligned ? NSTextAlignmentRight : NSTextAlignmentLeft];
	[field setStringValue:title];
	[field setTextColor:DialogTextColor()];
	[self addSubview:field];
	[self noteTextControl:field];
	return field;
}

- (NSButton *)checkAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                 title:(NSString *)title action:(SEL)action
{
	// BS_AUTOCHECKBOX 174x10 — the box plus its label; the row gets the 2 DLU of
	// leading the reference's checkbox font adds.
	NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                         w * kDLU, (h + 2) * kDLU)];
	[b setButtonType:NSButtonTypeSwitch];
	[b setTitle:title];
	[b setFont:DialogFont()];
	[b setTarget:self];
	[b setAction:action];
	[self addSubview:b];
	[self noteTextControl:b];
	return b;
}

- (NSButton *)radioAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                 title:(NSString *)title action:(SEL)action
{
	NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                         w * kDLU, (h + 2) * kDLU)];
	[b setButtonType:NSButtonTypeRadio];
	[b setTitle:title];
	[b setFont:DialogFont()];
	[b setTarget:self];
	[b setAction:action];
	[self addSubview:b];
	[self noteTextControl:b];
	return b;
}

// COMBOBOX CBS_DROPDOWNLIST — a pop-up button. The rc's height is the dropped
// list's height, not the control's, so the control takes its own height.
- (NSPopUpButton *)dropDownAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w action:(SEL)action
{
	NSPopUpButton *c = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                                   w * kDLU, 22)
	                                             pullsDown:NO];
	[c setFont:DialogFont()];
	[c setTarget:self];
	[c setAction:action];
	[self addSubview:c];
	return c;
}

- (NSTextField *)editAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
{
	NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                                   w * kDLU, (h + 4) * kDLU)];
	[field setFont:DialogFont()];
	[field setBezeled:YES];
	[field setEditable:YES];
	[field setSelectable:YES];
	[field setDelegate:self];
	[self addSubview:field];
	return field;
}

// EN_CHANGE (the pages' WM_COMMAND branch that tests HIWORD(wParam) == EN_CHANGE).
- (void)controlTextDidChange:(NSNotification *)notification
{
	[self textChanged:notification.object];
}

- (void)textChanged:(NSTextField *)field { }

// msctls_trackbar32 — the three constants the pages pass are the reference's
// TBM_SETRANGEMIN/MAX (preferenceDlg.cpp:3083-3105). TBS_NOTICKS draws no tick
// marks, which is the only visual difference from AppKit's default slider.
- (NSSlider *)sliderAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                    min:(NSInteger)minVal max:(NSInteger)maxVal
                 interval:(NSInteger)interval action:(SEL)action
{
	NSSlider *slider = [[NSSlider alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                              w * kDLU, h * kDLU)];
	[slider setMinValue:minVal];
	[slider setMaxValue:maxVal];
	[slider setIntegerValue:minVal];
	// TBS_NOTICKS draws no tick marks, and this SDK has no way to hide the marks
	// an NSSlider snaps to — so the slider stays tickless and the reference's
	// TBM_SETPAGESIZE interval is imposed on the *value* instead
	// (altIncrementValue: the knob, the arrow keys and every drag land on the
	// same steps the trackbar reports).
	[slider setNumberOfTickMarks:0];
	[slider setAltIncrementValue:interval];
	[slider setControlSize:NSControlSizeMini];
	[slider setTarget:self];
	[slider setAction:action];
	[self addSubview:slider];
	return slider;
}

- (NSButton *)pushAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                title:(NSString *)title action:(SEL)action
{
	NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x * kDLU, y * kDLU,
	                                                         w * kDLU, h * kDLU)];
	[b setTitle:title];
	[b setBezelStyle:NSBezelStyleRounded];
	[b setFont:DialogFont()];
	[b setTarget:self];
	[b setAction:action];
	[self addSubview:b];
	[self noteTextControl:b];
	return b;
}

- (NppHelpTipStatic *)helpTipAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                        tipText:(NSString *)tipText
{
	NppHelpTipStatic *tip = [[NppHelpTipStatic alloc]
		initWithFrame:NSMakeRect(x * kDLU, y * kDLU, w * kDLU, h * kDLU)];
	[tip setTipText:tipText];
	[self addSubview:tip];
	return tip;
}

- (NSTextField *)multiLineEditAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
{
	NSTextField *field = [self editAtX:x y:y w:w h:h];
	// ES_MULTILINE: the cell wraps instead of scrolling, and the text starts at
	// the top-left like the Windows edit.
	NSTextFieldCell *cell = (NSTextFieldCell *)field.cell;
	[cell setWraps:YES];
	[cell setScrollable:NO];
	field.maximumNumberOfLines = 0;
	[cell setAlignment:NSTextAlignmentLeft];
	return field;
}

// The pages' LISTBOX. The rc's WS_EX_CLIENTEDGE is not on these five (they are
// plain LISTBOXes, so the reference draws the flat 1-px dialog frame), which is
// what NppFrameOverlayView paints over the borderless scroll view — the same
// pair the shell's IDC_LIST_DLGTITLE gets in -createDialog.
- (NppPageListBox *)listAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
{
	NppPageListBox *box = [[NppPageListBox alloc] initWithFrameDLU:x y:y w:w h:h];
	NppFrameOverlayView *frame = [[NppFrameOverlayView alloc]
		initWithFrame:NSMakeRect(x * kDLU, y * kDLU, w * kDLU, h * kDLU)];
	[self addSubview:box];
	[self addSubview:frame];
	return box;
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_GENERAL (preference.rc:37-56, GeneralSubDlg cpp:766-987)
// ---------------------------------------------------------------------------

@interface NppGeneralPreferencePage : NppPreferencePage
@end

@implementation NppGeneralPreferencePage {
	NSButton *_hideMenuBarCheck;         // IDC_CHECK_HIDEMENUBAR (6122)
	NSButton *_hideRightShortcutsCheck;  // IDC_CHECK_HIDERIGHTSHORTCUTSOFMENUBAR (6132)
	NSButton *_hideStatusBarCheck;       // IDC_CHECK_HIDESTATUSBAR (6134)
	NSPopUpButton *_localizationCombo;   // IDC_COMBO_LOCALIZATION (6124)
	NSPopUpButton *_dialogFontSizeCombo; // IDC_COMBO_DIALOG_FONT_SIZE (7167)
	NSPopUpButton *_dialogFontNameCombo; // IDC_COMBO_DIALOG_FONT_NAME (7169)
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "&Localization" 134,3,186,36 BS_CENTER + COMBOBOX
		// IDC_COMBO_LOCALIZATION 167,17,125,80 CBS_DROPDOWNLIST.
		[self groupBoxAtX:134 y:3 w:186 h:36 title:@"Localization" centered:YES];
		_localizationCombo = [self dropDownAtX:167 y:17 w:125 action:@selector(comboChanged:)];
		[self registerControl:_localizationCombo forId:NppPrefCtrlComboLocalization];

		// GROUPBOX "Menu" 134,45,186,43 + the two checks at 140,57 and 140,72
		// (174x10). The second rc title keeps the full-width glyphs the menu-bar
		// right shortcuts use: "Hide &right shortcuts ＋ ▼ ✕".
		[self groupBoxAtX:134 y:45 w:186 h:43 title:@"Menu" centered:YES];
		_hideMenuBarCheck = [self checkAtX:140 y:57 w:174 h:10
		                             title:@"Hide (use Alt or F10 key to toggle)"
		                            action:@selector(checkChanged:)];
		[self registerControl:_hideMenuBarCheck forId:NppPrefCtrlCheckHideMenuBar];
		_hideRightShortcutsCheck = [self checkAtX:140 y:72 w:174 h:10
		                                    title:@"Hide right shortcuts ＋ ▼ ✕"
		                                   action:@selector(checkChanged:)];
		[self registerControl:_hideRightShortcutsCheck forId:NppPrefCtrlCheckHideMenuRight];

		// GROUPBOX "Status Bar" 134,94,186,28 + CHECKBOX "Hi&de" 140,106,174,10.
		[self groupBoxAtX:134 y:94 w:186 h:28 title:@"Status Bar" centered:YES];
		_hideStatusBarCheck = [self checkAtX:140 y:106 w:174 h:10
		                              title:@"Hide" action:@selector(checkChanged:)];
		[self registerControl:_hideStatusBarCheck forId:NppPrefCtrlCheckHideStatusBar];

		// GROUPBOX "Dialog Font (Need to restart Notepad++)" 134,128,186,50 +
		// the two RTEXT labels (45x8, right-aligned) and the two combos.
		[self groupBoxAtX:134 y:128 w:186 h:50
		            title:@"Dialog Font (Need to restart Textoryx)" centered:YES];
		[self labelAtX:140 y:143 w:45 h:8 title:@"Size:" rightAligned:YES];
		_dialogFontSizeCombo = [self dropDownAtX:191 y:142 w:30 action:@selector(comboChanged:)];
		[self registerControl:_dialogFontSizeCombo forId:NppPrefCtrlComboDialogFontSize];
		[self labelAtX:140 y:160 w:45 h:8 title:@"Name:" rightAligned:YES];
		_dialogFontNameCombo = [self dropDownAtX:191 y:159 w:111 action:@selector(comboChanged:)];
		[self registerControl:_dialogFontNameCombo forId:NppPrefCtrlComboDialogFontName];
	}
	return self;
}

// WM_INITDIALOG (cpp:773-839).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	// BM_SETCHECK !showStatus / !showMenu / _hideMenuRightShortcuts (:775-781).
	_hideStatusBarCheck.state = nppAppDefaults()._statusBarShow ? NSControlStateValueOff
	                                                            : NSControlStateValueOn;
	_hideMenuBarCheck.state = nppGUI._menuBarShow ? NSControlStateValueOff
	                                              : NSControlStateValueOn;
	_hideRightShortcutsCheck.state = nppGUI._hideMenuRightShortcuts ? NSControlStateValueOn
	                                                                : NSControlStateValueOff;

	// The localization combo (:783-799): the LocalizationSwitcher's installed
	// entries (CB_ADDSTRING per element), then the default selection — "English"
	// unless a language pack is loaded (getNativeLang() != nullptr means the
	// default English is NOT in use), in which case CB_FINDSTRINGEXACT resolves
	// the switcher's file name back to its display name. With the shipped
	// english.xml alone the list holds the single "English" entry — the very list
	// the reference shows.
	{
		LocalizationSwitcher& localizationSwitcher = nppParam.getLocalizationSwitcher();
		NSMutableArray<NSString *> *langTitles = [NSMutableArray array];
		for (size_t i = 0, len = localizationSwitcher.size(); i < len; ++i)
		{
			const std::pair<std::wstring, std::wstring> localizationInfo =
				localizationSwitcher.getElementFromIndex(i);
			[langTitles addObject:NppNSStringFromW(localizationInfo.first)];
		}
		[_localizationCombo removeAllItems];
		[_localizationCombo addItemsWithTitles:langTitles];

		NSString *lang = @"English";   // Set default language as English
		if (nppParam.getNativeLang())  // a pack is loaded -> English is not the default
		{
			const std::string fn = localizationSwitcher.getFileName();
			const std::wstring fnW = string2wstring(fn);   // the CP_UTF8 hop
			lang = NppNSStringFromW(localizationSwitcher.getLangFromXmlFileName(fnW.c_str()));
		}
		const NSInteger langIndex = [_localizationCombo indexOfItemWithTitle:lang];
		if (langIndex != NSNotFound)   // index != CB_ERR
			[_localizationCombo selectItemAtIndex:langIndex];
	}

	// The size list (:799-806), then CB_FINDSTRINGEXACT for
	// std::to_wstring(getDlgFontSize()) (:808-814). A stored size that is not one
	// of the eleven leaves nothing selected, exactly like CB_ERR.
	[_dialogFontSizeCombo removeAllItems];
	NSMutableArray<NSString *> *sizes = [NSMutableArray array];
	for (const char *size : kDialogFontSizes)
		[sizes addObject:[NSString stringWithUTF8String:size]];
	[_dialogFontSizeCombo addItemsWithTitles:sizes];
	const std::wstring currentSize = std::to_wstring(nppParam.getDlgFontSize());
	NSString *currentTitle = [NSString stringWithUTF8String:
	                          wstring2string(currentSize).c_str()];
	const NSInteger sizeIndex = [_dialogFontSizeCombo indexOfItemWithTitle:currentTitle];
	if (sizeIndex != NSNotFound)
		[_dialogFontSizeCombo selectItemAtIndex:sizeIndex];

	// The font families (:816-821): getFontList() into a CBS_SORT combo.
	// NppFontFamilies.mm hands back an already sorted list, so the order this
	// control shows is the order the reference's control sorts to.
	[_dialogFontNameCombo removeAllItems];
	NSMutableArray<NSString *> *names = [NSMutableArray array];
	for (const std::wstring &family : nppParam.getFontList())
		[names addObject:[NSString stringWithUTF8String:wstring2string(family).c_str()]];
	[_dialogFontNameCombo addItemsWithTitles:names];

	// CB_FINDSTRING for _fontDlgName, and on CB_ERR the DEFAULT_DLG_FONT fallback,
	// re-searched (:828-836). Then CB_SETCURSEL runs *unconditionally*, so a failed
	// search selects nothing — CB_SETCURSEL with CB_ERR (-1) clears the list, and
	// here the list was just emptied, which is the same state. On macOS the default
	// family "MS Shell Dlg" is a Windows logical font no family list contains, so
	// the combo is left unselected: the reference's own CB_ERR outcome on a machine
	// without that family.
	NSString *fontName = [NSString stringWithUTF8String:wstring2string(nppGUI._fontDlgName).c_str()];
	NSInteger fontIndex = [self prefixIndexOfFontNamed:fontName];
	if (fontIndex == NSNotFound)
	{
		nppGUI._fontDlgName = DEFAULT_DLG_FONT;
		fontIndex = [self prefixIndexOfFontNamed:
		             [NSString stringWithUTF8String:wstring2string(nppGUI._fontDlgName).c_str()]];
	}
	if (fontIndex != NSNotFound)
		[_dialogFontNameCombo selectItemAtIndex:fontIndex];
	else
		[_dialogFontNameCombo selectItem:nil];   // CB_SETCURSEL, CB_ERR: no selection
}

// CB_FINDSTRING over the CBS_SORT font list: "the item that begins with the
// given string", case-insensitively (Windows searches a CBS_SORT list without
// regard to case), and — the reference's own quirk — starting *after item 1*,
// because both calls pass wParam 1 instead of -1 (:829, :834). The scan therefore
// runs 2, 3, … , n-1, 0, 1, so a stored family that has a longer sibling in the
// list ("Arial" next to "Arial Narrow") lands on the sibling. The port walks the
// same order.
- (NSInteger)prefixIndexOfFontNamed:(NSString *)name
{
	NSMenu *menu = [_dialogFontNameCombo menu];
	const NSInteger n = menu.numberOfItems;
	if (n == 0 || name.length == 0)
		return NSNotFound;

	for (NSInteger step = 0; step < n; ++step)
	{
		const NSInteger i = (step + 2) % n;   // wParam 1: begin after item 1
		NSString *title = [menu itemAtIndex:i].title;
		if (title.length >= name.length &&
		    [[title substringToIndex:name.length] caseInsensitiveCompare:name] == NSOrderedSame)
			return i;
	}
	return NSNotFound;
}

// WM_COMMAND of the three checks (cpp:871-909).
- (void)checkChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch (cid)
	{
		case NppPrefCtrlCheckHideStatusBar:
			// NPPM_HIDESTATUSBAR with the hide flag as lParam (:878) — the
			// handler inverts it (show = lParam != TRUE).
			if (self.owner.statusBarHideHandler)
				self.owner.statusBarHideHandler(isChecked ? YES : NO);
			break;

		case NppPrefCtrlCheckHideMenuBar:
			// NPPM_HIDEMENU (cpp:885).
			if (self.owner.menuBarHideHandler)
				self.owner.menuBarHideHandler(isChecked ? YES : NO);
			break;

		case NppPrefCtrlCheckHideMenuRight:
		{
			// cpp:890-908 verbatim: the field is written first, the message only
			// runs when hiding, and the function-static isFirstShow flips only in
			// the unchecked branch — so the box is seen the first time the user
			// clears the check, once per process.
			nppGUI._hideMenuRightShortcuts = isChecked;
			static BOOL isFirstShow = YES;
			if (isChecked)
			{
				if (self.owner.menuRightShortcutsHideHandler)
					self.owner.menuRightShortcutsHideHandler(YES);
			}
			else if (isFirstShow)
			{
				// NativeLangSpeaker::messageBox("Need2Restart2ShowMenuShortcuts",
				// …, MB_OK | MB_APPLMODAL) — Tier-2: an app-modal NSAlert.
				NSAlert *alert = [[NSAlert alloc] init];
				[alert setMessageText:@"Textoryx need to be restarted"];
				[alert setInformativeText:@"Textoryx needs to be restarted to show "
				                         "right menu shortcuts."];
				[alert addButtonWithTitle:@"OK"];   // MB_OK
				[alert runModal];
				isFirstShow = NO;
			}
			break;
		}

		default:
			break;
	}
}

// CBN_SELCHANGE of the two dialog-font combos and of the localization combo
// (cpp:915-981).
- (void)comboChanged:(NSPopUpButton *)sender
{
	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();
	const NSInteger cid = [self controlIdForView:sender];

	switch (cid)
	{
		case NppPrefCtrlComboDialogFontSize:
		{
			// cpp:947-970 — CB_GETCURSEL, CB_GETLBTEXT, wcstol, and only a
			// positive result reaches _fontDlgSize.
			if (sender.indexOfSelectedItem < 0)
				return;
			const int fontSize = (int)[[sender titleOfSelectedItem] intValue];
			if (fontSize > 0)
				nppGUI._fontDlgSize = static_cast<WORD>(fontSize);
			break;
		}

		case NppPrefCtrlComboDialogFontName:
		{
			// cpp:972-980 — CB_GETCURSEL + the CB_GETITEMDATA string.
			if (sender.indexOfSelectedItem < 0)
				return;
			nppGUI._fontDlgName = string2wstring(std::string([[sender titleOfSelectedItem] UTF8String]));
			break;
		}

		case NppPrefCtrlComboLocalization:
		{
			// cpp:919-945 — CB_GETCURSEL + the MAX_PATH text-length gate, then
			// switchToLang("English") + NPPM_INTERNAL_RELOADNATIVELANG(FALSE), then
			// the picked language + NPPM_INTERNAL_RELOADNATIVELANG(TRUE) +
			// InvalidateRect. With English alone in the list the selection can never
			// change, so this stays the reference's no-op state — but the mechanism
			// is live for installed packs. The InvalidateRect repaint hint is
			// AppKit-inherent: the menu bar re-measures (setTitleAtIndex) and the
			// dropdowns rebuild on the next open.
			const NSInteger index = sender.indexOfSelectedItem;   // CB_GETCURSEL
			if (index < 0)
				break;   // CB_ERR — nothing selected
			NSString *langName = [sender titleOfSelectedItem];    // CB_GETLBTEXT
			if (langName.length == 0)
				break;   // langName[0] == 0
			if (langName.length > 260 - 1)   // cbTextLen > MAX_PATH - 1 → return TRUE
				break;
			LocalizationSwitcher& localizationSwitcher = nppParam.getLocalizationSwitcher();
			// Make English as basic language
			if (localizationSwitcher.switchToLang(L"English"))
				[self.owner.dispatcher reloadNativeLang];   // NPPM_INTERNAL_RELOADNATIVELANG, FALSE
			// Change the language
			const std::wstring langW = NppWStringFromNSString(langName);
			if (localizationSwitcher.switchToLang(langW.c_str()))
				[self.owner.dispatcher reloadNativeLangNotifyingPlugins:YES];   // NPPM_INTERNAL_RELOADNATIVELANG, TRUE
			break;
		}

		default:
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_SEARCHENGINE (rc:599-611, SearchEngineSubDlg cpp:7131-7236)
// ---------------------------------------------------------------------------

@interface NppSearchEnginePreferencePage : NppPreferencePage
@end

@implementation NppSearchEnginePreferencePage {
	NSButton *_duckDuckGoRadio;      // IDC_SEARCHENGINE_DUCKDUCKGO_RADIO (6272)
	NSButton *_googleRadio;          // IDC_SEARCHENGINE_GOOGLE_RADIO (6273)
	NSButton *_yahooRadio;           // IDC_SEARCHENGINE_YAHOO_RADIO (6275)
	NSButton *_stackOverflowRadio;   // IDC_SEARCHENGINE_STACKOVERFLOW_RADIO (6279)
	NSButton *_customRadio;          // IDC_SEARCHENGINE_CUSTOM_RADIO (6276)
	NSTextField *_customEdit;        // IDC_SEARCHENGINE_EDIT (6277)
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX 74,24,297,145. The rc doubles the quotes, which is its escape
		// for one: the title is Search Engine (for command "Search on Internet").
		[self groupBoxAtX:74 y:24 w:297 h:145
		            title:@"Search Engine (for command \"Search on Internet\")"
		         centered:YES];

		// The five BS_AUTORADIOBUTTONs at 105, y = 43/58/73/88/103, 180x10, in the
		// rc's order. There is no Bing radio: se_bing is normalized away in
		// WM_INITDIALOG (:7150-7151) and routed to the DuckDuckGo URL
		// (NppCommands.cpp:866-868, the quirk the port kept in Phase 31).
		_duckDuckGoRadio = [self radioAtX:105 y:43 w:180 h:10
		                           title:@"DuckDuckGo" action:@selector(radioChanged:)];
		[self registerControl:_duckDuckGoRadio forId:NppPrefCtrlEngineDuckDuckGo];
		_googleRadio = [self radioAtX:105 y:58 w:180 h:10
		                       title:@"Google" action:@selector(radioChanged:)];
		[self registerControl:_googleRadio forId:NppPrefCtrlEngineGoogle];
		_yahooRadio = [self radioAtX:105 y:73 w:180 h:10
		                       title:@"Yahoo!" action:@selector(radioChanged:)];
		[self registerControl:_yahooRadio forId:NppPrefCtrlEngineYahoo];
		_stackOverflowRadio = [self radioAtX:105 y:88 w:180 h:10
		                               title:@"Stack Overflow" action:@selector(radioChanged:)];
		[self registerControl:_stackOverflowRadio forId:NppPrefCtrlEngineStackOverflow];
		_customRadio = [self radioAtX:105 y:103 w:180 h:10
		                          title:@"Set your search engine here:"
		                         action:@selector(radioChanged:)];
		[self registerControl:_customRadio forId:NppPrefCtrlEngineCustom];

		// EDITTEXT IDC_SEARCHENGINE_EDIT 114,119,179,12 ES_AUTOHSCROLL, then the
		// LTEXT note the reference gives 245x20 (a two-line box for one line).
		_customEdit = [self editAtX:114 y:119 w:179 h:12];
		[self registerControl:_customEdit forId:NppPrefCtrlEngineEdit];
		[self labelAtX:114 y:134 w:245 h:20
		         title:@"Example: https://www.google.com/search?q=$(CURRENT_WORD)"
		     rightAligned:NO];
	}
	return self;
}

// WM_INITDIALOG (cpp:7140-7163).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	// The two normalizations, verbatim: a custom choice with no URL becomes
	// Google, and the obsolete Bing choice becomes DuckDuckGo.
	if (nppGUI._searchEngineChoice == nppGUI.se_custom && nppGUI._searchEngineCustom.empty())
		nppGUI._searchEngineChoice = nppGUI.se_google;
	if (nppGUI._searchEngineChoice == nppGUI.se_bing)
		nppGUI._searchEngineChoice = nppGUI.se_duckDuckGo;

	_duckDuckGoRadio.state = nppGUI._searchEngineChoice == nppGUI.se_duckDuckGo
	                             ? NSControlStateValueOn : NSControlStateValueOff;
	_googleRadio.state = nppGUI._searchEngineChoice == nppGUI.se_google
	                         ? NSControlStateValueOn : NSControlStateValueOff;
	_yahooRadio.state = nppGUI._searchEngineChoice == nppGUI.se_yahoo
	                        ? NSControlStateValueOn : NSControlStateValueOff;
	_stackOverflowRadio.state = nppGUI._searchEngineChoice == nppGUI.se_stackoverflow
	                                ? NSControlStateValueOn : NSControlStateValueOff;
	_customRadio.state = nppGUI._searchEngineChoice == nppGUI.se_custom
	                         ? NSControlStateValueOn : NSControlStateValueOff;

	// WM_SETTEXT + EnableWindow(edit, choice == se_custom) (:7161-7162).
	_customEdit.stringValue = [NSString stringWithUTF8String:
	                           wstring2string(nppGUI._searchEngineCustom).c_str()];
	_customEdit.enabled = nppGUI._searchEngineChoice == nppGUI.se_custom;
}

// WM_COMMAND of the five radios (cpp:7194-7231).
- (void)radioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const NSInteger cid = [self controlIdForView:sender];

	// One BS_AUTORADIOBUTTON group: AppKit's own group behaviour does the
	// unchecking, and the explicit pass keeps it right even if the group is ever
	// split across containers.
	for (NSButton *radio in @[ _duckDuckGoRadio, _googleRadio, _yahooRadio,
	                           _stackOverflowRadio, _customRadio ])
		radio.state = radio == sender ? NSControlStateValueOn : NSControlStateValueOff;

	switch (cid)
	{
		case NppPrefCtrlEngineDuckDuckGo:
			nppGUI._searchEngineChoice = nppGUI.se_duckDuckGo;
			_customEdit.enabled = NO;
			break;
		case NppPrefCtrlEngineGoogle:
			nppGUI._searchEngineChoice = nppGUI.se_google;
			_customEdit.enabled = NO;
			break;
		case NppPrefCtrlEngineYahoo:
			nppGUI._searchEngineChoice = nppGUI.se_yahoo;
			_customEdit.enabled = NO;
			break;
		case NppPrefCtrlEngineStackOverflow:
			nppGUI._searchEngineChoice = nppGUI.se_stackoverflow;
			_customEdit.enabled = NO;
			break;
		case NppPrefCtrlEngineCustom:
			nppGUI._searchEngineChoice = nppGUI.se_custom;
			_customEdit.enabled = YES;
			break;
		default:
			return;   // cpp:7229 — the page's default case returns FALSE
	}
}

// EN_CHANGE of IDC_SEARCHENGINE_EDIT (cpp:7184-7190): WM_GETTEXT with MAX_PATH,
// so at most the first 259 characters reach _searchEngineCustom.
- (void)textChanged:(NSTextField *)field
{
	if (field != _customEdit)
		return;
	NSString *text = field.stringValue;
	if (text.length > 259)
		text = [text substringToIndex:259];
	NppParameters::getInstance().getNppGUI()._searchEngineCustom =
		string2wstring(std::string([text UTF8String]));
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_MARGING_BORDER_EDGE (rc:211-253,
// MarginsBorderEdgeSubDlg cpp:3008-3339) — Phase 52
// ---------------------------------------------------------------------------

// The three trackbars' ranges (preferenceDlg.cpp:68-78, verbatim). The interval
// is the trackbar's page size: the arrow-key step, which the port reproduces by
// letting the slider snap to one tick per unit.
static constexpr NSInteger kBorderWidthSmallest = 0;
static constexpr NSInteger kBorderWidthLargest = 30;
static constexpr NSInteger kBorderWidthInterval = 1;
static constexpr NSInteger kPaddingSmallest = 0;
static constexpr NSInteger kPaddingLargest = 30;
static constexpr NSInteger kPaddingInterval = 1;
static constexpr NSInteger kDistractionFreeSmallest = 3;
static constexpr NSInteger kDistractionFreeLargest = 9;
static constexpr NSInteger kDistractionFreeInterval = 1;

// "verticalEdge-tip" (localization.cpp id, english.xml:1927) — the reference's
// own English fallback, identical.
static NSString *const kVerticalEdgeTip =
	@"Add your column marker by indicating its position with a decimal number. "
	@"You can define several column markers by using white space to separate the "
	@"different numbers.";

@interface NppMarginsPreferencePage : NppPreferencePage
@end

@implementation NppMarginsPreferencePage {
	NSButton *_foldSimpleRadio;      // IDC_RADIO_SIMPLE
	NSButton *_foldArrowRadio;       // IDC_RADIO_ARROW
	NSButton *_foldCircleRadio;      // IDC_RADIO_CIRCLE
	NSButton *_foldBoxRadio;         // IDC_RADIO_BOX
	NSButton *_foldNoneRadio;        // IDC_RADIO_FOLDMARGENONE

	NSSlider *_borderWidthSlider;    // IDC_BORDERWIDTH_SLIDER
	NSTextField *_borderWidthValue;  // IDC_BORDERWIDTHVAL_STATIC
	NSButton *_noEdgeCheck;          // IDC_CHECK_NOEDGE

	NppHelpTipStatic *_verticalEdgeTip;  // IDC_BUTTON_VES_TIP
	NSTextField *_edgeColumnsEdit;       // IDC_COLUMNPOS_EDIT
	NSButton *_edgeBgModeCheck;          // IDC_CHECK_EDGEBGMODE

	NSButton *_chMarginCheck;        // IDC_CHECK_CHANGHISTORYMARGIN
	NSButton *_chIndicatorCheck;     // IDC_CHECK_CHANGHISTORYINDICATOR

	NSButton *_lineNumberCheck;      // IDC_CHECK_LINENUMBERMARGE
	NSButton *_lineNumberDynamicRadio;   // IDC_RADIO_DYNAMIC
	NSButton *_lineNumberConstantRadio;  // IDC_RADIO_CONSTANT

	NSSlider *_paddingLeftSlider;    // IDC_PADDINGLEFT_SLIDER
	NSTextField *_paddingLeftValue;  // IDC_PADDINGLEFTVAL_STATIC
	NSSlider *_paddingRightSlider;   // IDC_PADDINGRIGHT_SLIDER
	NSTextField *_paddingRightValue; // IDC_PADDINGRIGHTVAL_STATIC
	NSSlider *_distractionSlider;    // IDC_DISTRACTIONFREE_SLIDER
	NSTextField *_distractionValue;  // IDC_DISTRACTIONFREEVAL_STATIC

	NSButton *_bookmarkCheck;        // IDC_CHECK_BOOKMARKMARGE
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Fold Margin Style" 22,21,83,89 + the 5 radios at 28,34/49/
		// 64/79/94 (62x10).
		[self groupBoxAtX:22 y:21 w:83 h:89 title:@"Fold Margin Style" centered:YES];
		_foldSimpleRadio = [self radioAtX:28 y:34 w:62 h:10 title:@"Simple"
		                           action:@selector(radioChanged:)];
		[self registerControl:_foldSimpleRadio forId:NppPrefCtrlRadioFoldSimple];
		_foldArrowRadio = [self radioAtX:28 y:49 w:62 h:10 title:@"Arrow"
		                          action:@selector(radioChanged:)];
		[self registerControl:_foldArrowRadio forId:NppPrefCtrlRadioFoldArrow];
		_foldCircleRadio = [self radioAtX:28 y:64 w:62 h:10 title:@"Circle tree"
		                           action:@selector(radioChanged:)];
		[self registerControl:_foldCircleRadio forId:NppPrefCtrlRadioFoldCircle];
		_foldBoxRadio = [self radioAtX:28 y:79 w:62 h:10 title:@"Box tree"
		                         action:@selector(radioChanged:)];
		[self registerControl:_foldBoxRadio forId:NppPrefCtrlRadioFoldBox];
		_foldNoneRadio = [self radioAtX:28 y:94 w:62 h:10 title:@"None"
		                         action:@selector(radioChanged:)];
		[self registerControl:_foldNoneRadio forId:NppPrefCtrlRadioFoldNone];

		// GROUPBOX "Border Width" 22,116,83,45 + the trackbar 24,129,67,13, the
		// "0" value static 92,130,12,8 and CHECKBOX "No edge" 28,146,60,10.
		[self groupBoxAtX:22 y:116 w:83 h:45 title:@"Border Width" centered:YES];
		_borderWidthSlider = [self sliderAtX:24 y:129 w:67 h:13
		                                 min:kBorderWidthSmallest max:kBorderWidthLargest
		                            interval:kBorderWidthInterval
		                              action:@selector(sliderChanged:)];
		[self registerControl:_borderWidthSlider forId:NppPrefCtrlSliderBorderWidth];
		_borderWidthValue = [self labelAtX:92 y:130 w:12 h:8 title:@"0" rightAligned:NO];
		[self registerControl:_borderWidthValue forId:NppPrefCtrlBorderWidthValue];
		_noEdgeCheck = [self checkAtX:28 y:146 w:60 h:10 title:@"No edge"
		                       action:@selector(checkChanged:)];
		[self registerControl:_noEdgeCheck forId:NppPrefCtrlCheckNoEdge];

		// GROUPBOX "Vertical Edge Settings" 116,21,148,89 + the "(?)" static
		// 184,33,10,8 (SS_NOTIFY), the ES_MULTILINE edit 126,51,128,36 and
		// CHECKBOX "Background mode" 127,94,122,10.
		[self groupBoxAtX:116 y:21 w:148 h:89 title:@"Vertical Edge Settings" centered:YES];
		_verticalEdgeTip = [self helpTipAtX:184 y:33 w:10 h:8 tipText:kVerticalEdgeTip];
		[self registerControl:_verticalEdgeTip forId:NppPrefCtrlVerticalEdgeTip];
		_edgeColumnsEdit = [self multiLineEditAtX:126 y:51 w:128 h:36];
		[self registerControl:_edgeColumnsEdit forId:NppPrefCtrlEdgeColumnsEdit];
		_edgeBgModeCheck = [self checkAtX:127 y:94 w:122 h:10 title:@"Background mode"
		                           action:@selector(checkChanged:)];
		[self registerControl:_edgeBgModeCheck forId:NppPrefCtrlCheckEdgeBgMode];

		// GROUPBOX "Change History" 116,116,148,45 + the two checks at
		// 122,129 and 122,144 (140x10).
		[self groupBoxAtX:116 y:116 w:148 h:45 title:@"Change History" centered:YES];
		_chMarginCheck = [self checkAtX:122 y:129 w:140 h:10 title:@"Show in the margin"
		                        action:@selector(checkChanged:)];
		[self registerControl:_chMarginCheck forId:NppPrefCtrlCheckChangeHistory];
		_chIndicatorCheck = [self checkAtX:122 y:144 w:140 h:10 title:@"Show in the text"
		                            action:@selector(checkChanged:)];
		[self registerControl:_chIndicatorCheck forId:NppPrefCtrlCheckChangeHistoryIndicator];

		// GROUPBOX "Line Number" 274,21,135,59 + CHECKBOX "Display" 280,34,85,10
		// and the two radios at 292,49 and 292,64 (110x10).
		[self groupBoxAtX:274 y:21 w:135 h:59 title:@"Line Number" centered:YES];
		_lineNumberCheck = [self checkAtX:280 y:34 w:85 h:10 title:@"Display"
		                           action:@selector(checkChanged:)];
		[self registerControl:_lineNumberCheck forId:NppPrefCtrlCheckLineNumber];
		// AppKit groups radios by superview + action; the rc separates the fold
		// group from the Line Number group with WS_GROUP, so the two groups get
		// two actions here (the forwarding keeps one handler body).
		_lineNumberDynamicRadio = [self radioAtX:292 y:49 w:110 h:10 title:@"Dynamic width"
		                                 action:@selector(lineNumberRadioChanged:)];
		[self registerControl:_lineNumberDynamicRadio forId:NppPrefCtrlRadioLineNumberDynamic];
		_lineNumberConstantRadio = [self radioAtX:292 y:64 w:110 h:10 title:@"Constant width"
		                                 action:@selector(lineNumberRadioChanged:)];
		[self registerControl:_lineNumberConstantRadio forId:NppPrefCtrlRadioLineNumberConstant];

		// GROUPBOX "Padding" 274,86,135,63 + the three RTEXT/slider/value rows
		// (Left 280,100 + 328,99,67 + 396,100; Right 282,116 + 328,115 + 396,116;
		// Distraction Free 275,132 + 348,131,47 + 396,132).
		[self groupBoxAtX:274 y:86 w:135 h:63 title:@"Padding" centered:YES];
		[self labelAtX:280 y:100 w:45 h:8 title:@"Left" rightAligned:YES];
		_paddingLeftSlider = [self sliderAtX:328 y:99 w:67 h:13
		                                 min:kPaddingSmallest max:kPaddingLargest
		                            interval:kPaddingInterval
		                              action:@selector(sliderChanged:)];
		[self registerControl:_paddingLeftSlider forId:NppPrefCtrlSliderPaddingLeft];
		_paddingLeftValue = [self labelAtX:396 y:100 w:12 h:8 title:@"0" rightAligned:NO];
		[self registerControl:_paddingLeftValue forId:NppPrefCtrlPaddingLeftValue];
		[self labelAtX:282 y:116 w:43 h:8 title:@"Right" rightAligned:YES];
		_paddingRightSlider = [self sliderAtX:328 y:115 w:67 h:13
		                                  min:kPaddingSmallest max:kPaddingLargest
		                             interval:kPaddingInterval
		                               action:@selector(sliderChanged:)];
		[self registerControl:_paddingRightSlider forId:NppPrefCtrlSliderPaddingRight];
		_paddingRightValue = [self labelAtX:396 y:116 w:12 h:8 title:@"0" rightAligned:NO];
		[self registerControl:_paddingRightValue forId:NppPrefCtrlPaddingRightValue];
		[self labelAtX:275 y:132 w:72 h:8 title:@"Distraction Free" rightAligned:YES];
		_distractionSlider = [self sliderAtX:348 y:131 w:47 h:13
		                                 min:kDistractionFreeSmallest max:kDistractionFreeLargest
		                            interval:kDistractionFreeInterval
		                              action:@selector(sliderChanged:)];
		[self registerControl:_distractionSlider forId:NppPrefCtrlSliderDistraction];
		_distractionValue = [self labelAtX:396 y:132 w:12 h:8 title:@"0" rightAligned:NO];
		[self registerControl:_distractionValue forId:NppPrefCtrlDistractionValue];

		// CHECKBOX "Display bookmark" 280,155,150,10 — outside any group box.
		_bookmarkCheck = [self checkAtX:280 y:155 w:150 h:10 title:@"Display bookmark"
		                        action:@selector(checkChanged:)];
		[self registerControl:_bookmarkCheck forId:NppPrefCtrlCheckBookmark];
	}
	return self;
}

// WM_INITDIALOG (cpp:3080-3117): the four trackbars, then initScintParam
// (cpp:3008-3072). The "(?)" balloon (cpp:3107-3110) is attached to the static
// itself, in the builder above.
- (void)loadSettings
{
	const ScintillaViewParams &svp = NppParameters::getInstance().getSVP();

	// TBM_SETPOS + SetDlgItemInt for each of the four sliders (:3083-3105). The
	// ranges (TBM_SETRANGEMIN/MAX) are already on the controls — the reference
	// sets them in the same WM_INITDIALOG, the port at build time. The
	// distraction-free slider's range starts at 3, not 0.
	_borderWidthSlider.integerValue = svp._borderWidth;
	_borderWidthValue.stringValue = [NSString stringWithFormat:@"%d", svp._borderWidth];

	_paddingLeftSlider.integerValue = svp._paddingLeft;
	_paddingLeftValue.stringValue = [NSString stringWithFormat:@"%d", svp._paddingLeft];

	_paddingRightSlider.integerValue = svp._paddingRight;
	_paddingRightValue.stringValue = [NSString stringWithFormat:@"%d", svp._paddingRight];

	_distractionSlider.integerValue = svp._distractionFreeDivPart;
	_distractionValue.stringValue =
		[NSString stringWithFormat:@"%d", svp._distractionFreeDivPart];

	// initScintParam (:3013-3017): uncheck all five fold radios first, then
	// check the one _folderStyle maps to (:3019-3037, the default branch being
	// FOLDER_STYLE_SIMPLE).
	for (NSButton *radio in @[ _foldSimpleRadio, _foldArrowRadio, _foldCircleRadio,
	                           _foldBoxRadio, _foldNoneRadio ])
		radio.state = NSControlStateValueOff;

	NSButton *foldRadio = _foldSimpleRadio;
	switch (svp._folderStyle)
	{
		case FOLDER_STYLE_NONE:   foldRadio = _foldNoneRadio; break;
		case FOLDER_STYLE_BOX:    foldRadio = _foldBoxRadio; break;
		case FOLDER_STYLE_CIRCLE: foldRadio = _foldCircleRadio; break;
		case FOLDER_STYLE_ARROW:  foldRadio = _foldArrowRadio; break;
		default:                  foldRadio = _foldSimpleRadio; break;   // SIMPLE
	}
	foldRadio.state = NSControlStateValueOn;

	// Line number + bookmark + change history + "No edge" (:3039-3048). "No
	// edge" is the inverted one: BM_SETCHECK !_showBorderEdge.
	_lineNumberCheck.state = svp._lineNumberMarginShow ? NSControlStateValueOn
	                                                   : NSControlStateValueOff;
	_lineNumberDynamicRadio.state = svp._lineNumberMarginDynamicWidth
	                                    ? NSControlStateValueOn : NSControlStateValueOff;
	_lineNumberConstantRadio.state = svp._lineNumberMarginDynamicWidth
	                                     ? NSControlStateValueOff : NSControlStateValueOn;
	_lineNumberDynamicRadio.enabled = svp._lineNumberMarginShow ? YES : NO;
	_lineNumberConstantRadio.enabled = svp._lineNumberMarginShow ? YES : NO;

	_bookmarkCheck.state = svp._bookMarkMarginShow ? NSControlStateValueOn
	                                               : NSControlStateValueOff;
	_chMarginCheck.state = svp._isChangeHistoryMarginEnabled ? NSControlStateValueOn
	                                                         : NSControlStateValueOff;
	_chIndicatorCheck.state = svp._isChangeHistoryIndicatorEnabled
	                              ? NSControlStateValueOn : NSControlStateValueOff;
	_noEdgeCheck.state = svp._showBorderEdge ? NSControlStateValueOff
	                                         : NSControlStateValueOn;

	// Background mode is only usable with exactly one edge column; otherwise the
	// reference *clears the flag* and greys the box out (:3050-3060).
	ScintillaViewParams &mutableSvp = NppParameters::getInstance().svp();
	const BOOL canBeBg = mutableSvp._edgeMultiColumnPos.size() == 1;
	if (!canBeBg)
	{
		mutableSvp._isEdgeBgMode = false;
		_edgeBgModeCheck.state = NSControlStateValueOff;
		_edgeBgModeCheck.enabled = NO;
	}
	else
	{
		_edgeBgModeCheck.state = mutableSvp._isEdgeBgMode ? NSControlStateValueOn
		                                                  : NSControlStateValueOff;
		_edgeBgModeCheck.enabled = YES;
	}

	// The column list, space separated with a trailing space (:3062-3069).
	NSMutableString *edgeColumnPosStr = [NSMutableString string];
	for (auto i : mutableSvp._edgeMultiColumnPos)
		[edgeColumnPosStr appendFormat:@"%zu ", i];
	_edgeColumnsEdit.stringValue = edgeColumnPosStr;
}

// WM_COMMAND's control cases (cpp:3186-3307). Every branch writes _svp, then
// posts the main-window message the reference posts — the port's dispatcher
// seam for it.
- (void)checkChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch (cid)
	{
		case NppPrefCtrlCheckLineNumber:
			// cpp:3193-3198 — the field, the two radios' sensitivity, then the
			// message. NPPM_INTERNAL_LINENUMBER *toggles* the margin
			// (NppBigSwitch.cpp:4183-4192), which is why the field has to be
			// written first: the toggle reads the margin's current width.
			svp._lineNumberMarginShow = isChecked;
			_lineNumberDynamicRadio.enabled = isChecked ? YES : NO;
			_lineNumberConstantRadio.enabled = isChecked ? YES : NO;
			[disp toggleMarginShown:NppMarginLineNumber];
			break;

		case NppPrefCtrlCheckBookmark:
			// cpp:3208-3211 — same toggle idiom for the symbol margin.
			svp._bookMarkMarginShow = isChecked;
			[disp toggleMarginShown:NppMarginSymbol];
			break;

		case NppPrefCtrlCheckChangeHistory:
		{
			// cpp:3213-3243 verbatim, including the function-static that makes
			// the restart box appear once per process and the fact that the
			// "just enabled while the other one is off" branch sends *no*
			// message (the flag only takes effect next session).
			const BOOL isMarginJustEnabled = isChecked;
			const BOOL isIndicatorAlreadyEnabled =
				_chIndicatorCheck.state == NSControlStateValueOn;

			if (isMarginJustEnabled && !isIndicatorAlreadyEnabled)
			{
				// static bool changeHistoryWarningHasBeenGiven (cpp:3189) —
				// process lifetime, never reset.
				static BOOL changeHistoryWarningHasBeenGiven = NO;
				if (!changeHistoryWarningHasBeenGiven)
				{
					// NativeLangSpeaker::messageBox("ChangeHistoryEnabledWarning",
					// …, MB_OK | MB_APPLMODAL) (cpp:3223-3227) — Tier-2: the
					// same text as an app-modal NSAlert.
					NSAlert *alert = [[NSAlert alloc] init];
					[alert setMessageText:@"Textoryx needs to be relaunched"];
					[alert setInformativeText:@"You have to restart Textoryx to "
					                          "enable Change History."];
					[alert addButtonWithTitle:@"OK"];   // MB_OK
					[alert runModal];
					changeHistoryWarningHasBeenGiven = YES;
				}
				svp._isChangeHistoryMarginEnabled = true;
				svp._isChangeHistoryEnabled4NextSession = changeHistoryState::margin;
			}
			else
			{
				svp._isChangeHistoryMarginEnabled = isMarginJustEnabled;
				svp._isChangeHistoryEnabled4NextSession =
					(!isMarginJustEnabled && !isIndicatorAlreadyEnabled)
						? changeHistoryState::disable
						: (isMarginJustEnabled && isIndicatorAlreadyEnabled)
							? changeHistoryState::marginIndicator
							: changeHistoryState::indicator;

				[disp applyChangeHistoryEnabled];
			}
			break;
		}

		case NppPrefCtrlCheckChangeHistoryIndicator:
		{
			// cpp:3245-3275 — the mirror of the branch above.
			const BOOL isIndicatorJustEnabled = isChecked;
			const BOOL isMarginAlreadyEnabled =
				_chMarginCheck.state == NSControlStateValueOn;

			if (isIndicatorJustEnabled && !isMarginAlreadyEnabled)
			{
				static BOOL changeHistoryWarningHasBeenGiven = NO;
				if (!changeHistoryWarningHasBeenGiven)
				{
					NSAlert *alert = [[NSAlert alloc] init];
					[alert setMessageText:@"Textoryx needs to be relaunched"];
					[alert setInformativeText:@"You have to restart Textoryx to "
					                          "enable Change History."];
					[alert addButtonWithTitle:@"OK"];
					[alert runModal];
					changeHistoryWarningHasBeenGiven = YES;
				}
				svp._isChangeHistoryIndicatorEnabled = true;
				svp._isChangeHistoryEnabled4NextSession = changeHistoryState::indicator;
			}
			else
			{
				svp._isChangeHistoryIndicatorEnabled = isIndicatorJustEnabled;
				svp._isChangeHistoryEnabled4NextSession =
					(!isIndicatorJustEnabled && !isMarginAlreadyEnabled)
						? changeHistoryState::disable
						: (isIndicatorJustEnabled && isMarginAlreadyEnabled)
							? changeHistoryState::marginIndicator
							: changeHistoryState::margin;

				[disp applyChangeHistoryEnabled];
			}
			break;
		}

		case NppPrefCtrlCheckNoEdge:
			// cpp:3277-3280 — the inverted check, then NPPM_SETEDITORBORDEREDGE
			// with the *result* as lParam.
			svp._showBorderEdge = !isChecked;
			[disp setEditorBorderEdge:svp._showBorderEdge ? YES : NO];
			break;

		case NppPrefCtrlCheckEdgeBgMode:
			// cpp:3304-3307.
			svp._isEdgeBgMode = isChecked;
			[disp applyEdgeMultiSetSize];
			break;

		default:
			break;
	}
}

// The Line Number width pair is a separate Win32 radio group (the rc's
// WS_GROUP before IDC_RADIO_DYNAMIC) — its own action keeps AppKit's
// superview+action grouping from merging it into the fold-style group.
- (void)lineNumberRadioChanged:(NSButton *)sender
{
	[self radioChanged:sender];
}

- (void)radioChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch (cid)
	{
		case NppPrefCtrlRadioLineNumberDynamic:
			// cpp:3199-3202 — the field follows the radio, then the same
			// toggling NPPM_INTERNAL_LINENUMBER.
			svp._lineNumberMarginDynamicWidth = isChecked;
			[disp toggleMarginShown:NppMarginLineNumber];
			break;

		case NppPrefCtrlRadioLineNumberConstant:
			// cpp:3203-3206 — the inverse reading, verbatim.
			svp._lineNumberMarginDynamicWidth = !isChecked;
			[disp toggleMarginShown:NppMarginLineNumber];
			break;

		// The five fold-style radios (cpp:3282-3302): the field, then the
		// matching NPPM_INTERNAL_FOLDSYMBOL* message.
		case NppPrefCtrlRadioFoldSimple:
			svp._folderStyle = FOLDER_STYLE_SIMPLE;
			[disp setFoldSymbolStyle:FOLDER_STYLE_SIMPLE];
			break;
		case NppPrefCtrlRadioFoldArrow:
			svp._folderStyle = FOLDER_STYLE_ARROW;
			[disp setFoldSymbolStyle:FOLDER_STYLE_ARROW];
			break;
		case NppPrefCtrlRadioFoldCircle:
			svp._folderStyle = FOLDER_STYLE_CIRCLE;
			[disp setFoldSymbolStyle:FOLDER_STYLE_CIRCLE];
			break;
		case NppPrefCtrlRadioFoldBox:
			svp._folderStyle = FOLDER_STYLE_BOX;
			[disp setFoldSymbolStyle:FOLDER_STYLE_BOX];
			break;
		case NppPrefCtrlRadioFoldNone:
			svp._folderStyle = FOLDER_STYLE_NONE;
			[disp setFoldSymbolStyle:FOLDER_STYLE_NONE];
			break;

		default:
			(void)isChecked;
			break;
	}
}

// WM_HSCROLL (cpp:3150-3184). The reference returns 0 ("handled") for every
// slider; each branch writes the field, refreshes its value static and posts.
- (void)sliderChanged:(NSSlider *)slider
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;
	const NSInteger cid = [self controlIdForView:slider];

	switch (cid)
	{
		case NppPrefCtrlSliderBorderWidth:
			// cpp:3157-3163 — the border width needs no Scintilla message: the
			// value is read live by DocTabView::reSizeTo during the next layout,
			// which is what the WM_SIZE the reference posts is for.
			svp._borderWidth = (int)slider.integerValue;
			_borderWidthValue.stringValue = [NSString stringWithFormat:@"%ld",
			                                 (long)slider.integerValue];
			[disp relayoutDocumentArea];
			break;

		case NppPrefCtrlSliderPaddingLeft:
			// cpp:3164-3170 — the unsigned char cast included.
			svp._paddingLeft = (unsigned char)slider.integerValue;
			_paddingLeftValue.stringValue = [NSString stringWithFormat:@"%d",
			                                 svp._paddingLeft];
			[disp updateTextZonePadding];
			break;

		case NppPrefCtrlSliderPaddingRight:
			// cpp:3171-3176.
			svp._paddingRight = (unsigned char)slider.integerValue;
			_paddingRightValue.stringValue = [NSString stringWithFormat:@"%d",
			                                  svp._paddingRight];
			[disp updateTextZonePadding];
			break;

		case NppPrefCtrlSliderDistraction:
			// cpp:3177-3182 — the same padding message: the distraction-free
			// branch of NPPM_INTERNAL_UPDATETEXTZONEPADDING reads
			// getDistractionFreePadding() instead (NppBigSwitch.cpp:4079-4083).
			svp._distractionFreeDivPart = (unsigned char)slider.integerValue;
			_distractionValue.stringValue = [NSString stringWithFormat:@"%d",
			                                 svp._distractionFreeDivPart];
			[disp updateTextZonePadding];
			break;

		default:
			break;
	}
}

// EN_CHANGE of IDC_COLUMNPOS_EDIT (cpp:3309-3334). WM_GETTEXT passes MAX_PATH,
// so the reference reads at most 259 characters of the edit.
- (void)textChanged:(NSTextField *)field
{
	if (field != _edgeColumnsEdit)
		return;

	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;

	NSString *text = field.stringValue;
	if (text.length > 259)
		text = [text substringToIndex:259];

	std::vector<size_t> edgeColumns;
	if (!str2numberVector(string2wstring(std::string([text UTF8String])), edgeColumns))
		return;   // cpp:3319 — a failed parse leaves the old edges in place
	svp._edgeMultiColumnPos = edgeColumns;

	const BOOL canBeBg = svp._edgeMultiColumnPos.size() == 1;
	if (!canBeBg)
	{
		svp._isEdgeBgMode = false;
		_edgeBgModeCheck.state = NSControlStateValueOff;
	}
	_edgeBgModeCheck.enabled = canBeBg ? YES : NO;
	[disp applyEdgeMultiSetSize];
}

// EditNumSpaceProc (cpp:1865-1943), the subclass the reference puts on
// IDC_COLUMNPOS_EDIT (:3071): WM_CHAR lets only digits, white space and
// backspace through, and Ctrl-V is pre-cleared in WM_KEYDOWN by
// hasOnlyNumSpaceInClipboard (cpp:1827-1862) so a bad clipboard pastes nothing.
// Ctrl-X/C/Z/A are let through untouched.
//
// The port's hook is the field editor's delegate: -textView:shouldChangeText-
// InRange:replacementString: sees both typed and pasted text (a deletion arrives
// as the empty string, the VK_BACK case), so the same accept set decides it. The
// clipboard is what the paste inserts, so testing the insertion is the same test
// as testing the clipboard. This page has exactly one editable control, so the
// field editor this delegate sees is always that one's.
- (BOOL)textView:(NSTextView *)textView
    shouldChangeTextInRange:(NSRange)range
    replacementString:(NSString *)string
{
	(void)range;
	if ((id)textView.delegate != (id)self)
		return YES;

	for (NSUInteger i = 0; i < string.length; ++i)
	{
		unichar c = [string characterAtIndex:i];
		if (c != L' ' && (c < L'0' || c > L'9'))
			return NO;
	}
	return YES;
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_TOOLBAR (rc:58-86, ToolbarSubDlg cpp:991-1384) — Phase 53
// ---------------------------------------------------------------------------

// The "toolbar-accent-tip" balloon text (NativeLangSpeaker default,
// preferenceDlg.cpp:1066-1070), verbatim. The port's accent is macOS's own
// (NSColor.controlAccentColor — Tier-3, see the colourisation helpers in
// NppToolbarView.mm); the wording is the shipped English string.
static NSString *const kToolbarAccentTip =
	@"This option makes your toolbar icons follow Windows system accent color. "
	@"Accent color is the highlight color used in buttons, borders, and Start "
	@"menu tiles in Windows. To change it, go to Settings > Personalization > "
	@"Colors, then select your preferred accent color.";

@interface NppToolbarPreferencePage : NppPreferencePage
// The shell's NPPM_INTERNAL_SETTOOLICONSSET target (preferenceDlg.cpp:449-487):
// re-check the seventeen radios from a TbIconInfo, and take the OTHER theme's
// stored defaults as the live _tbIconInfo before doing it.
- (void)syncRadiosWithIconInfo:(const TbIconInfo &)tb;
- (void)reloadIconInfoForDarkMode:(BOOL)useDark;
@end

@implementation NppToolbarPreferencePage {
	NSButton *_hideCheck;              // IDC_CHECK_HIDE
	NSButton *_smallIconRadio;         // IDC_RADIO_SMALLICON
	NSButton *_bigIconRadio;           // IDC_RADIO_BIGICON
	NSButton *_smallIcon2Radio;        // IDC_RADIO_SMALLICON2
	NSButton *_bigIcon2Radio;          // IDC_RADIO_BIGICON2
	NSButton *_standardRadio;          // IDC_RADIO_STANDARD

	NSButton *_completeRadio;          // IDC_RADIO_COMPLETE
	NSButton *_partialRadio;           // IDC_RADIO_PARTIAL

	NSButton *_redRadio;               // IDC_RADIO_RED
	NSButton *_greenRadio;             // IDC_RADIO_GREEN
	NSButton *_blueRadio;              // IDC_RADIO_BLUE
	NSButton *_purpleRadio;            // IDC_RADIO_PURPLE
	NSButton *_cyanRadio;              // IDC_RADIO_CYAN
	NSButton *_oliveRadio;             // IDC_RADIO_OLIVE
	NSButton *_yellowRadio;            // IDC_RADIO_YELLOW
	NSButton *_defaultColorRadio;      // IDC_RADIO_DEFAULTCOLOR
	NSButton *_accentColorRadio;       // IDC_RADIO_ACCENTCOLOR
	NSButton *_customColorRadio;       // IDC_RADIO_CUSTOMCOLOR

	NppHelpTipStatic *_accentTip;      // IDD_ACCENT_TIP_STATIC "(?)"
	NppColourPicker *_colorPicker;     // ToolbarSubDlg::_pIconColorPicker
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// CHECKBOX "Hide" 28,25,100,10 — the only control outside the
		// Colorization group.
		_hideCheck = [self checkAtX:28 y:25 w:100 h:10 title:@"Hide"
		                     action:@selector(checkChanged:)];
		[self registerControl:_hideCheck forId:NppPrefCtrlCheckToolbarHide];

		// The five icon-set radios at 28,67/80/93/106/119 (135x10) — no group
		// box in the template. One action keeps them one AppKit group.
		_smallIconRadio = [self radioAtX:28 y:67 w:135 h:10 title:@"Fluent UI: small"
		                          action:@selector(iconSetRadioChanged:)];
		[self registerControl:_smallIconRadio forId:NppPrefCtrlRadioToolbarSmallIcon];
		_bigIconRadio = [self radioAtX:28 y:80 w:135 h:10 title:@"Fluent UI: large"
		                         action:@selector(iconSetRadioChanged:)];
		[self registerControl:_bigIconRadio forId:NppPrefCtrlRadioToolbarBigIcon];
		_smallIcon2Radio = [self radioAtX:28 y:93 w:135 h:10 title:@"Filled Fluent UI: small"
		                           action:@selector(iconSetRadioChanged:)];
		[self registerControl:_smallIcon2Radio forId:NppPrefCtrlRadioToolbarSmallIcon2];
		_bigIcon2Radio = [self radioAtX:28 y:106 w:135 h:10 title:@"Filled Fluent UI: large"
		                           action:@selector(iconSetRadioChanged:)];
		[self registerControl:_bigIcon2Radio forId:NppPrefCtrlRadioToolbarBigIcon2];
		_standardRadio = [self radioAtX:28 y:119 w:135 h:10 title:@"Standard icons: small"
		                         action:@selector(iconSetRadioChanged:)];
		[self registerControl:_standardRadio forId:NppPrefCtrlRadioToolbarStandard];

		// GROUPBOX "Colorization" 171,19,250,173 + the Complete/Partial pair
		// at 197,32/45 (:1063 — _tbUseMono picks Complete).
		[self groupBoxAtX:171 y:19 w:250 h:173 title:@"Colorization" centered:YES];
		_completeRadio = [self radioAtX:197 y:32 w:93 h:10 title:@"Complete"
		                         action:@selector(monoRadioChanged:)];
		[self registerControl:_completeRadio forId:NppPrefCtrlRadioMonoComplete];
		_partialRadio = [self radioAtX:197 y:45 w:79 h:10 title:@"Partial"
		                         action:@selector(monoRadioChanged:)];
		[self registerControl:_partialRadio forId:NppPrefCtrlRadioMonoPartial];

		// GROUPBOX "Color choice" 184,67,224,115 + the seven colour radios at
		// 195,80..164 (77x10, 14 pt pitch) and the three at 278,80/94/108
		// (112x10). The "(?)" static 393,94,10,8 (SS_NOTIFY) carries the
		// accent-tip balloon.
		[self groupBoxAtX:184 y:67 w:224 h:115 title:@"Color choice" centered:YES];
		_redRadio = [self radioAtX:195 y:80 w:77 h:10 title:@"Red"
		                   action:@selector(colorRadioChanged:)];
		[self registerControl:_redRadio forId:NppPrefCtrlRadioColorRed];
		_greenRadio = [self radioAtX:195 y:94 w:77 h:10 title:@"Green"
		                     action:@selector(colorRadioChanged:)];
		[self registerControl:_greenRadio forId:NppPrefCtrlRadioColorGreen];
		_blueRadio = [self radioAtX:195 y:108 w:77 h:10 title:@"Blue"
		                     action:@selector(colorRadioChanged:)];
		[self registerControl:_blueRadio forId:NppPrefCtrlRadioColorBlue];
		_purpleRadio = [self radioAtX:195 y:122 w:77 h:10 title:@"Purple"
		                       action:@selector(colorRadioChanged:)];
		[self registerControl:_purpleRadio forId:NppPrefCtrlRadioColorPurple];
		_cyanRadio = [self radioAtX:195 y:136 w:77 h:10 title:@"Cyan"
		                     action:@selector(colorRadioChanged:)];
		[self registerControl:_cyanRadio forId:NppPrefCtrlRadioColorCyan];
		_oliveRadio = [self radioAtX:195 y:150 w:77 h:10 title:@"Olive"
		                      action:@selector(colorRadioChanged:)];
		[self registerControl:_oliveRadio forId:NppPrefCtrlRadioColorOlive];
		_yellowRadio = [self radioAtX:195 y:164 w:77 h:10 title:@"Yellow"
		                       action:@selector(colorRadioChanged:)];
		[self registerControl:_yellowRadio forId:NppPrefCtrlRadioColorYellow];
		_defaultColorRadio = [self radioAtX:278 y:80 w:112 h:10 title:@"Default"
		                            action:@selector(colorRadioChanged:)];
		[self registerControl:_defaultColorRadio forId:NppPrefCtrlRadioColorDefault];
		_accentColorRadio = [self radioAtX:278 y:94 w:112 h:10 title:@"System Accent"
		                            action:@selector(colorRadioChanged:)];
		[self registerControl:_accentColorRadio forId:NppPrefCtrlRadioColorAccent];
		_customColorRadio = [self radioAtX:278 y:108 w:112 h:10 title:@"Custom"
		                           action:@selector(colorRadioChanged:)];
		[self registerControl:_customColorRadio forId:NppPrefCtrlRadioColorCustom];
		_accentTip = [self helpTipAtX:393 y:94 w:10 h:8 tipText:kToolbarAccentTip];
		[self registerControl:_accentTip forId:NppPrefCtrlAccentTip];

		// The 25x25 ColourPicker, placed by move2CtrlLeft (cpp:730-746) off
		// the invisible 1x8 anchor IDC_STATIC at 310,127: x = 310*1.5 - 5 - 25
		// = 435 pt, y = (127 + 4)*1.625 - 12.5 read at the port's uniform
		// 1.5 pt/DLU = 185 pt (the reference's 1.625 pt vertical factor).
		// disableRightClick (cpp:1072) keeps the reference's gray-hatch toggle
		// inert here.
		_colorPicker = [[NppColourPicker alloc]
			initWithFrame:NSMakeRect(435.0, 185.0, 25.0, 25.0)];
		_colorPicker.disableRightClick = YES;
		__weak NppToolbarPreferencePage *wself = self;
		_colorPicker.onColourChanged = ^(COLORREF colour) {
			// WM_COMMAND/CPN_COLOURPICKED (cpp:1358-1371): store the custom
			// colour, then re-apply the CURRENT icon set forced (the picker
			// is only live with Custom selected, so no enable pass here).
			nppAppDefaults()._tbIconInfo._tbCustomColor = colour;
			// NppDarkMode::setToolbarFluentCustomColor (cpp:1367) — the
			// CURRENT theme's dark/lightToolbarFluentCustomColor slot.
			NppDarkMode::setToolbarFluentCustomColor(colour, NppDarkMode::isEnabled());
			NppToolbarPreferencePage *s = wself;
			if (s.owner.toolbarIconSetHandler)
				s.owner.toolbarIconSetHandler([s currentIconSet], YES);
		};
		[self addSubview:_colorPicker];
		[self registerControl:_colorPicker forId:NppPrefCtrlToolbarIconColorPicker];
	}
	return self;
}

// WM_INITDIALOG (cpp:1000-1086).
- (void)loadSettings
{
	const TbIconInfo &tb = nppAppDefaults()._tbIconInfo;

	// "Hide" = !_toolbarShow (cpp:1003).
	_hideCheck.state = nppAppDefaults()._toolbarShow ? NSControlStateValueOff
	                                                : NSControlStateValueOn;

	[self syncRadiosWithIconInfo:tb];

	// The picker shows _tbCustomColor (cpp:1075).
	_colorPicker.colour = tb._tbCustomColor;
	_colorPicker.windowEnabled = YES;

	// cpp:1077-1086: Standard runs the whole colorable-state pass; anything
	// else only disables the picker when Custom is not the checked colour.
	if (tb._tbIconSet == TB_STANDARD)
		[self changeColorableState];
	else if (_customColorRadio.state != NSControlStateValueOn)
		[self enableIconColorPicker:NO];
}

// The checkOrUncheckBtn block of NPPM_INTERNAL_SETTOOLICONSSET
// (preferenceDlg.cpp:453-485) — the seventeen radios re-checked from a
// TbIconInfo. WM_INITDIALOG runs the same pass (cpp:1005-1063) from the live
// _tbIconInfo, which is why the two share one body.
- (void)syncRadiosWithIconInfo:(const TbIconInfo &)tb
{
	// The icon-set radio (cpp:1005-1022, the default branch being STANDARD).
	for (NSButton *radio in @[ _smallIconRadio, _bigIconRadio, _smallIcon2Radio,
	                           _bigIcon2Radio, _standardRadio ])
		radio.state = NSControlStateValueOff;
	NSButton *setRadio = _standardRadio;
	switch (tb._tbIconSet)
	{
		case TB_SMALL:  setRadio = _smallIconRadio;  break;
		case TB_LARGE:  setRadio = _bigIconRadio;    break;
		case TB_SMALL2: setRadio = _smallIcon2Radio; break;
		case TB_LARGE2: setRadio = _bigIcon2Radio;   break;
		default: break;
	}
	setRadio.state = NSControlStateValueOn;

	// The colour radio (cpp:1024-1055, the default branch being Default).
	for (NSButton *radio in @[ _redRadio, _greenRadio, _blueRadio, _purpleRadio,
	                           _cyanRadio, _oliveRadio, _yellowRadio,
	                           _defaultColorRadio, _accentColorRadio,
	                           _customColorRadio ])
		radio.state = NSControlStateValueOff;
	NSButton *colourRadio = _defaultColorRadio;
	switch (tb._tbColor)
	{
		case FluentColor::custom: colourRadio = _customColorRadio;   break;
		case FluentColor::accent: colourRadio = _accentColorRadio;   break;
		case FluentColor::red:    colourRadio = _redRadio;           break;
		case FluentColor::green:  colourRadio = _greenRadio;         break;
		case FluentColor::blue:   colourRadio = _blueRadio;          break;
		case FluentColor::purple: colourRadio = _purpleRadio;        break;
		case FluentColor::cyan:   colourRadio = _cyanRadio;          break;
		case FluentColor::olive:  colourRadio = _oliveRadio;         break;
		case FluentColor::yellow: colourRadio = _yellowRadio;        break;
		default: break;
	}
	colourRadio.state = NSControlStateValueOn;

	// Complete/Partial = _tbUseMono (cpp:1063).
	(tb._tbUseMono ? _completeRadio : _partialRadio).state = NSControlStateValueOn;
}

// NPPM_INTERNAL_SETTOOLICONSSET (preferenceDlg.cpp:449-487), sent by the Dark
// Mode page's three top radios with the NEW enable flag: the other theme's
// stored defaults become the live _tbIconInfo (NppDarkMode::getToolbarIconInfo
// resolves the custom-colour sentinel and the theme's own accent), the seventeen
// radios are re-checked from it and NPPM_INTERNAL_CHANGETOOLBARCOLORABLESTATE
// re-runs. The comment in the reference is worth keeping: "Set icons set only
// option (checkbox) on general sub-dialog, the remaining real operations will be
// done in NppDarkMode::refreshDarkMode".
- (void)reloadIconInfoForDarkMode:(BOOL)useDark
{
	nppAppDefaults()._tbIconInfo = NppDarkMode::getToolbarIconInfo(useDark ? true : false);
	[self syncRadiosWithIconInfo:nppAppDefaults()._tbIconInfo];
	[self changeColorableState];
}

// ToolbarSubDlg::getToolbarIconSetMsg (cpp:683-720) — the dialog's CURRENT
// icon-set radio, as the NppToolbarStatusType the owner seam expects.
- (NSInteger)currentIconSet
{
	if (_standardRadio.state == NSControlStateValueOn)   return NppTB_STANDARD;
	if (_smallIconRadio.state == NSControlStateValueOn)  return NppTB_SMALL;
	if (_bigIconRadio.state == NSControlStateValueOn)    return NppTB_LARGE;
	if (_smallIcon2Radio.state == NSControlStateValueOn) return NppTB_SMALL2;
	return NppTB_LARGE2;
}

// ToolbarSubDlg::enableIconColorPicker (cpp:748-764) — enabling re-reads the
// CURRENT theme's _tbCustomColor through NppDarkMode::getToolbarIconInfo(useDark)
// (Phase 55: the dark and light themes keep their own custom colour, and the
// accessor resolves the 0 sentinel to the theme's accent) and disabling paints
// the swatch with the theme's own disabled colour — getDlgBackgroundColor() in
// the dark theme, COLOR_3DFACE in the light one.
- (void)enableIconColorPicker:(BOOL)enable
{
	const bool useDark = NppDarkMode::isEnabled();
	if (enable)
	{
		_colorPicker.colour = NppDarkMode::getToolbarIconInfo(useDark)._tbCustomColor;
		_colorPicker.windowEnabled = YES;
	}
	else
	{
		_colorPicker.colour = [NppColourPicker disabledColourForDarkMode:useDark];
		_colorPicker.windowEnabled = NO;
	}
	[_colorPicker setNeedsDisplay:YES];	// _pIconColorPicker->redraw()
}

// NPPM_INTERNAL_CHANGETOOLBARCOLORABLESTATE (cpp:1090-1130): everything
// colour-related is gated by "Standard icons" not being checked; the picker
// additionally needs Custom checked; the "(?)" static's SS_NOTIFY flips
// with enableColor (its clickability here).
- (void)changeColorableState
{
	const BOOL enableColor = _standardRadio.state != NSControlStateValueOn;
	for (NSButton *radio in @[ _completeRadio, _partialRadio, _redRadio,
	                           _greenRadio, _blueRadio, _purpleRadio,
	                           _cyanRadio, _oliveRadio, _yellowRadio,
	                           _defaultColorRadio, _accentColorRadio,
	                           _customColorRadio ])
		radio.enabled = enableColor ? YES : NO;
	_accentTip.enabled = enableColor ? YES : NO;
	[self enableIconColorPicker:enableColor && _customColorRadio.state == NSControlStateValueOn];
}

// IDC_CHECK_HIDE (cpp:1176-1183) — NPPM_HIDETOOLBAR, hide flag as lParam.
- (void)checkChanged:(NSButton *)sender
{
	(void)sender;
	if (self.owner.toolbarHideHandler)
		self.owner.toolbarHideHandler(_hideCheck.state == NSControlStateValueOn ? YES : NO);
}

// The five icon-set radios (cpp:1170-1216): the set message (wParam 0), the
// NppDarkMode::setToolbarIconSet mirror (Phase 55 — the CURRENT theme's slot in
// the DarkMode chapter) and the colorable-state refresh.
- (void)iconSetRadioChanged:(NSButton *)sender
{
	(void)sender;
	if (self.owner.toolbarIconSetHandler)
		self.owner.toolbarIconSetHandler([self currentIconSet], NO);
	NppDarkMode::setToolbarIconSet((int)[self currentIconSet], NppDarkMode::isEnabled());
	[self changeColorableState];
}

// The ten colour radios (cpp:1220-1330) — identical bodies: store the
// FluentColor, re-send the CURRENT set's message with wParam=TRUE (the
// forced image-list rebuild that recolours the band), and gate the picker
// (open only for Custom). NppDarkMode::setToolbarFluentColor is the
// Phase-55 seam.
- (void)colorRadioChanged:(NSButton *)sender
{
	FluentColor c = FluentColor::defaultColor;
	if (sender == _redRadio)            c = FluentColor::red;
	else if (sender == _greenRadio)     c = FluentColor::green;
	else if (sender == _blueRadio)      c = FluentColor::blue;
	else if (sender == _purpleRadio)    c = FluentColor::purple;
	else if (sender == _cyanRadio)      c = FluentColor::cyan;
	else if (sender == _oliveRadio)     c = FluentColor::olive;
	else if (sender == _yellowRadio)    c = FluentColor::yellow;
	else if (sender == _accentColorRadio) c = FluentColor::accent;
	else if (sender == _customColorRadio) c = FluentColor::custom;

	nppAppDefaults()._tbIconInfo._tbColor = c;
	// NppDarkMode::setToolbarFluentColor (cpp:1226-1325) — the CURRENT theme's
	// slot in the DarkMode chapter.
	NppDarkMode::setToolbarFluentColor(c, NppDarkMode::isEnabled());
	if (self.owner.toolbarIconSetHandler)
		self.owner.toolbarIconSetHandler([self currentIconSet], YES);
	[self enableIconColorPicker:sender == _customColorRadio ? YES : NO];
}

// IDC_RADIO_COMPLETE / IDC_RADIO_PARTIAL (cpp:1332-1352): _tbUseMono,
// NppDarkMode::setToolbarFluentMonochrome, then the forced re-apply of the
// current set.
- (void)monoRadioChanged:(NSButton *)sender
{
	nppAppDefaults()._tbIconInfo._tbUseMono = (sender == _completeRadio);
	NppDarkMode::setToolbarFluentMonochrome(sender == _completeRadio ? YES : NO,
	                                        NppDarkMode::isEnabled());
	if (self.owner.toolbarIconSetHandler)
		self.owner.toolbarIconSetHandler([self currentIconSet], YES);
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_TABBAR (rc:88-113, TabbarSubDlg cpp:1385-1773) — Phase 53
// ---------------------------------------------------------------------------

// The "tabbar-tabcompactlabellen-tip" balloon text (cpp:1644-1646), verbatim.
static NSString *const kCompactLabelLenTip =
	@"Limits the visible length of long tab names. Enter to apply the given "
	@"value. Value range: 1-257 characters (0 disables the truncation).";

@interface NppTabbarPreferencePage : NppPreferencePage
@end

@implementation NppTabbarPreferencePage {
	NSButton *_hideCheck;              // IDC_CHECK_TAB_HIDE
	NSButton *_verticalCheck;          // IDC_CHECK_TAB_VERTICAL
	NSButton *_multiLineCheck;         // IDC_CHECK_TAB_MULTILINE
	NSButton *_lockCheck;              // IDC_CHECK_LOCK
	NSButton *_dblClickCheck;          // IDC_CHECK_DBCLICK2CLOSE
	NSButton *_lastExitCheck;          // IDC_CHECK_TAB_LAST_EXIT
	NSTextField *_compactLenEdit;      // IDC_EDIT_TABCOMPACTLABELLEN
	NppHelpTipStatic *_compactLenTip;  // IDC_TABCOMPACTLABELLEN_TIP_STATIC
	NSButton *_reduceCheck;            // IDC_CHECK_REDUCE
	NSButton *_altIconsCheck;          // IDC_CHECK_TAB_ALTICONS
	NSButton *_drawInactiveCheck;      // IDC_CHECK_DRAWINACTIVE
	NSButton *_orangeCheck;            // IDC_CHECK_ORANGE
	NSButton *_closeCheck;             // IDC_CHECK_ENABLETABCLOSE
	NSButton *_pinCheck;               // IDC_CHECK_ENABLETABPIN
	NSButton *_onlyPinnedCheck;        // IDC_CHECK_SHOWONLYPINNEDBUTTON
	NSButton *_inactButtonsCheck;      // IDC_CHECK_INACTTABDRAWBUTTON
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// CHECKBOX "Hide" 62,21,100,10.
		_hideCheck = [self checkAtX:62 y:21 w:100 h:10 title:@"Hide"
		                     action:@selector(checkChanged:)];
		[self registerControl:_hideCheck forId:NppPrefCtrlCheckTabHide];

		// GROUPBOX "Behavior" 50,38,181,130 + the five checks (:1688 gates
		// them all off with "Hide").
		[self groupBoxAtX:50 y:38 w:181 h:130 title:@"Behavior" centered:YES];
		_verticalCheck = [self checkAtX:62 y:49 w:164 h:10 title:@"Vertical"
		                        action:@selector(checkChanged:)];
		[self registerControl:_verticalCheck forId:NppPrefCtrlCheckTabVertical];
		_multiLineCheck = [self checkAtX:62 y:62 w:164 h:10 title:@"Multi-line"
		                         action:@selector(checkChanged:)];
		[self registerControl:_multiLineCheck forId:NppPrefCtrlCheckTabMultiLine];
		_lockCheck = [self checkAtX:62 y:91 w:164 h:10 title:@"Lock (no drag and drop)"
		                     action:@selector(checkChanged:)];
		[self registerControl:_lockCheck forId:NppPrefCtrlCheckTabLock];
		_dblClickCheck = [self checkAtX:62 y:104 w:164 h:10 title:@"Double click to close document"
		                         action:@selector(checkChanged:)];
		[self registerControl:_dblClickCheck forId:NppPrefCtrlCheckTabDblClickClose];
		_lastExitCheck = [self checkAtX:62 y:117 w:164 h:10 title:@"Exit on close the last tab"
		                         action:@selector(checkChanged:)];
		[self registerControl:_lastExitCheck forId:NppPrefCtrlCheckTabLastExit];

		// RTEXT "Max. tab label length:" 52,147,132,10 + the ES_CENTER|
		// ES_NUMBER edit 187,146,20,12 + the "(?)" tip 213,147,11,10.
		[self labelAtX:52 y:147 w:132 h:10 title:@"Max. tab label length:"
		          rightAligned:YES];
		_compactLenEdit = [self editAtX:187 y:146 w:20 h:12];
		_compactLenEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_compactLenEdit forId:NppPrefCtrlEditCompactLabelLen];
		_compactLenTip = [self helpTipAtX:213 y:147 w:11 h:10 tipText:kCompactLabelLenTip];
		[self registerControl:_compactLenTip forId:NppPrefCtrlCompactLabelLenTip];

		// GROUPBOX "Look & feel" 239,38,181,130 (the rc's "Look && feel") +
		// the eight checks at 251,49..152.
		[self groupBoxAtX:239 y:38 w:181 h:130 title:@"Look & feel" centered:YES];
		_reduceCheck = [self checkAtX:251 y:49 w:164 h:10 title:@"Reduce"
		                      action:@selector(checkChanged:)];
		[self registerControl:_reduceCheck forId:NppPrefCtrlCheckTabReduce];
		_altIconsCheck = [self checkAtX:251 y:62 w:164 h:10 title:@"Alternate icons"
		                         action:@selector(checkChanged:)];
		[self registerControl:_altIconsCheck forId:NppPrefCtrlCheckTabAltIcons];
		_drawInactiveCheck = [self checkAtX:251 y:76 w:164 h:10 title:@"Change inactive tab color"
		                           action:@selector(checkChanged:)];
		[self registerControl:_drawInactiveCheck forId:NppPrefCtrlCheckTabDrawInactive];
		_orangeCheck = [self checkAtX:251 y:89 w:164 h:10 title:@"Draw a coloured bar on active tab"
		                       action:@selector(checkChanged:)];
		[self registerControl:_orangeCheck forId:NppPrefCtrlCheckTabOrange];
		_closeCheck = [self checkAtX:251 y:113 w:164 h:10 title:@"Show close button"
		                      action:@selector(checkChanged:)];
		[self registerControl:_closeCheck forId:NppPrefCtrlCheckTabCloseButton];
		_pinCheck = [self checkAtX:251 y:126 w:164 h:10 title:@"Enable pin tab feature"
		                     action:@selector(checkChanged:)];
		[self registerControl:_pinCheck forId:NppPrefCtrlCheckTabPinButton];
		_onlyPinnedCheck = [self checkAtX:251 y:139 w:164 h:10 title:@"Show only pinned button"
		                         action:@selector(checkChanged:)];
		[self registerControl:_onlyPinnedCheck forId:NppPrefCtrlCheckTabOnlyPinned];
		_inactButtonsCheck = [self checkAtX:251 y:152 w:164 h:10 title:@"Show buttons on inactive tabs"
		                           action:@selector(checkChanged:)];
		[self registerControl:_inactButtonsCheck forId:NppPrefCtrlCheckTabInactButtons];
	}
	return self;
}

// WM_INITDIALOG (cpp:1394-1446).
- (void)loadSettings
{
	const int tabBarStatus = nppAppDefaults()._tabStatus;

	// The four simple ones first (:1397-1400) — the Lock box is INVERTED:
	// checked means "no drag and drop" (!TAB_DRAGNDROP).
	_reduceCheck.state = (tabBarStatus & TAB_REDUCE) ? NSControlStateValueOn : NSControlStateValueOff;
	_lockCheck.state = (tabBarStatus & TAB_DRAGNDROP) ? NSControlStateValueOff : NSControlStateValueOn;
	_orangeCheck.state = (tabBarStatus & TAB_DRAWTOPBAR) ? NSControlStateValueOn : NSControlStateValueOff;
	_drawInactiveCheck.state = (tabBarStatus & TAB_DRAWINACTIVETAB) ? NSControlStateValueOn : NSControlStateValueOff;

	const BOOL showCloseButton = (tabBarStatus & TAB_CLOSEBUTTON) != 0;
	const BOOL enablePinButton = (tabBarStatus & TAB_PINBUTTON) != 0;
	const BOOL hideTabbar = (tabBarStatus & TAB_HIDE) != 0;

	_closeCheck.state = showCloseButton ? NSControlStateValueOn : NSControlStateValueOff;
	_pinCheck.state = enablePinButton ? NSControlStateValueOn : NSControlStateValueOff;
	_onlyPinnedCheck.state = (tabBarStatus & TAB_SHOWONLYPINNEDBUTTON) ? NSControlStateValueOn : NSControlStateValueOff;
	_inactButtonsCheck.state = (tabBarStatus & TAB_INACTIVETABSHOWBUTTON) ? NSControlStateValueOn : NSControlStateValueOff;

	// :1410-1419 — without either button there are no buttons on inactive
	// tabs (the flag is CLEARED here, not just the box), and without the pin
	// feature there is no "show only pinned" choice.
	if (!showCloseButton && !enablePinButton)
	{
		nppAppDefaults()._tabStatus &= ~TAB_INACTIVETABSHOWBUTTON;
		_inactButtonsCheck.state = NSControlStateValueOff;
		_inactButtonsCheck.enabled = NO;
	}
	if (!enablePinButton)
		_onlyPinnedCheck.enabled = NO;

	_dblClickCheck.state = (tabBarStatus & TAB_DBCLK2CLOSE) ? NSControlStateValueOn : NSControlStateValueOff;
	_verticalCheck.state = (tabBarStatus & TAB_VERTICAL) ? NSControlStateValueOn : NSControlStateValueOff;
	_multiLineCheck.state = (tabBarStatus & TAB_MULTILINE) ? NSControlStateValueOn : NSControlStateValueOff;
	_lastExitCheck.state = (tabBarStatus & TAB_QUITONEMPTY) ? NSControlStateValueOn : NSControlStateValueOff;
	_altIconsCheck.state = (tabBarStatus & TAB_ALTICONS) ? NSControlStateValueOn : NSControlStateValueOff;

	// :1431-1433 — with the bar hidden the page runs its own Hide handler.
	_hideCheck.state = hideTabbar ? NSControlStateValueOn : NSControlStateValueOff;
	if (hideTabbar)
		[self hideChanged];

	// SetDlgItemInt(getNbTabCompactLabelLen()) (:1435).
	_compactLenEdit.integerValue = (NSInteger)nppAppDefaults()._tabCompactLabelLen;
}

// WM_COMMAND dispatch (cpp:1519-1770). The page writes _tabStatus itself,
// exactly like the reference page does; the owner blocks are the messages
// that ride with the writes.
- (void)checkChanged:(NSButton *)sender
{
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;
	int status = nppAppDefaults()._tabStatus;

	switch (cid)
	{
		case NppPrefCtrlCheckTabHide:
			[self hideChanged];
			break;

		case NppPrefCtrlCheckTabVertical:
			// cpp:1600-1608 — NPPM_INTERNAL_VERTICALTABBAR.
			status = isChecked ? (status | TAB_VERTICAL) : (status & ~TAB_VERTICAL);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarGeometryHandler)
				self.owner.tabBarGeometryHandler();
			break;

		case NppPrefCtrlCheckTabMultiLine:
			// cpp:1611-1621 — NPPM_INTERNAL_MULTILINETABBAR.
			status = isChecked ? (status | TAB_MULTILINE) : (status & ~TAB_MULTILINE);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarGeometryHandler)
				self.owner.tabBarGeometryHandler();
			break;

		case NppPrefCtrlCheckTabLastExit:
			// cpp:1624-1631 — the flag alone (the quit behaviour reads it at
			// exit; the port's quit seam joins with Phase 58's MISC page).
			status = isChecked ? (status | TAB_QUITONEMPTY) : (status & ~TAB_QUITONEMPTY);
			nppAppDefaults()._tabStatus = status;
			break;

		case NppPrefCtrlCheckTabAltIcons:
		{
			// cpp:1633-1644 — NPPM_INTERNAL_CHANGETABBARICONSET with
			// wParam=TRUE (the button-command flavour: the Document List panel
			// is rebuilt rather than re-imaged) and the index
			// checked ? 1 : (isEnabled ? 2 : 0), then
			// NppDarkMode::setTabIconSet(). The icon set is DarkMode-chapter
			// state (darkTabIconSet/lightTabIconSet — TAB_ALTICONS itself is
			// only ever derived from it at boot, Notepad_plus.cpp:307-320), so
			// both halves land here now.
			status = isChecked ? (status | TAB_ALTICONS) : (status & ~TAB_ALTICONS);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarRedrawHandler)
				self.owner.tabBarRedrawHandler();
			NppDarkMode::setTabIconSet(isChecked ? YES : NO, NppDarkMode::isEnabled());
			break;
		}

		case NppPrefCtrlCheckTabReduce:
			// cpp:1646-1655 — NPPM_INTERNAL_REDUCETABBAR (item size + font +
			// WM_SIZE + refresh): the port's bar re-reads TAB_REDUCE.
			status = isChecked ? (status | TAB_REDUCE) : (status & ~TAB_REDUCE);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarButtonsHandler)
				self.owner.tabBarButtonsHandler();
			break;

		case NppPrefCtrlCheckTabLock:
			// cpp:1657-1665 — INVERTED: checked = no drag and drop.
			status = isChecked ? (status & ~TAB_DRAGNDROP) : (status | TAB_DRAGNDROP);
			nppAppDefaults()._tabStatus = status;
			break;

		case NppPrefCtrlCheckTabOrange:
			// cpp:1667-1675 — NPPM_INTERNAL_DRAWTABTOPBAR (owner-draw).
			status = isChecked ? (status | TAB_DRAWTOPBAR) : (status & ~TAB_DRAWTOPBAR);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarRedrawHandler)
				self.owner.tabBarRedrawHandler();
			break;

		case NppPrefCtrlCheckTabDrawInactive:
			// cpp:1677-1685 — NPPM_INTERNAL_DRAWINACTIVETAB (owner-draw).
			status = isChecked ? (status | TAB_DRAWINACTIVETAB) : (status & ~TAB_DRAWINACTIVETAB);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarRedrawHandler)
				self.owner.tabBarRedrawHandler();
			break;

		case NppPrefCtrlCheckTabCloseButton:
		case NppPrefCtrlCheckTabPinButton:
		{
			// cpp:1687-1725 — the flag, the close/pin message, and the two
			// gating rules.
			status = isChecked
				? (status | (cid == NppPrefCtrlCheckTabCloseButton ? TAB_CLOSEBUTTON : TAB_PINBUTTON))
				: (status & ~(cid == NppPrefCtrlCheckTabCloseButton ? TAB_CLOSEBUTTON : TAB_PINBUTTON));
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarButtonsHandler)
				self.owner.tabBarButtonsHandler();
			if (cid == NppPrefCtrlCheckTabPinButton && !isChecked
			    && self.owner.tabBarPinOffHandler)
				self.owner.tabBarPinOffHandler();	// unPinnedForAllBuffers

			const BOOL showClose = _closeCheck.state == NSControlStateValueOn;
			const BOOL enablePin = _pinCheck.state == NSControlStateValueOn;
			if (!showClose && !enablePin)
			{
				nppAppDefaults()._tabStatus &= ~TAB_INACTIVETABSHOWBUTTON;
				_inactButtonsCheck.state = NSControlStateValueOff;
				if (self.owner.tabBarButtonsHandler)
					self.owner.tabBarButtonsHandler();	// NPPM_INTERNAL_REFRESHTABBAR
			}
			_inactButtonsCheck.enabled = (showClose || enablePin) ? YES : NO;
			if (cid == NppPrefCtrlCheckTabPinButton)
				_onlyPinnedCheck.enabled = enablePin ? YES : NO;
			break;
		}

		case NppPrefCtrlCheckTabInactButtons:
			// cpp:1727-1736 — NPPM_INTERNAL_REFRESHTABBAR.
			status = isChecked ? (status | TAB_INACTIVETABSHOWBUTTON) : (status & ~TAB_INACTIVETABSHOWBUTTON);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarButtonsHandler)
				self.owner.tabBarButtonsHandler();
			break;

		case NppPrefCtrlCheckTabOnlyPinned:
			// cpp:1738-1747 — NPPM_INTERNAL_REFRESHTABBAR.
			status = isChecked ? (status | TAB_SHOWONLYPINNEDBUTTON) : (status & ~TAB_SHOWONLYPINNEDBUTTON);
			nppAppDefaults()._tabStatus = status;
			if (self.owner.tabBarButtonsHandler)
				self.owner.tabBarButtonsHandler();
			break;

		case NppPrefCtrlCheckTabDblClickClose:
			// cpp:1749-1756 — the flag alone (the bar reads it live).
			status = isChecked ? (status | TAB_DBCLK2CLOSE) : (status & ~TAB_DBCLK2CLOSE);
			nppAppDefaults()._tabStatus = status;
			break;

		default:
			break;
	}
}

// IDC_CHECK_TAB_HIDE (cpp:1561-1598): the flag, the 13 sibling boxes gated,
// WM_SIZE, and _forceTabbarVisible cleared (the user chose; the --noTab
// force no longer applies).
- (void)hideChanged
{
	const BOOL toBeHidden = _hideCheck.state == NSControlStateValueOn;
	int status = nppAppDefaults()._tabStatus;
	status = toBeHidden ? (status | TAB_HIDE) : (status & ~TAB_HIDE);
	nppAppDefaults()._tabStatus = status;

	const BOOL enable = toBeHidden ? NO : YES;
	for (NSButton *box in @[ _multiLineCheck, _verticalCheck, _reduceCheck,
	                         _lockCheck, _orangeCheck, _drawInactiveCheck,
	                         _closeCheck, _pinCheck, _onlyPinnedCheck,
	                         _inactButtonsCheck, _dblClickCheck,
	                         _lastExitCheck, _altIconsCheck ])
		box.enabled = enable;

	if (self.owner.tabBarGeometryHandler)
		self.owner.tabBarGeometryHandler();
	nppAppDefaults()._forceTabbarVisible = false;
}

// IDC_EDIT_TABCOMPACTLABELLEN EN_KILLFOCUS (cpp:1523-1590) — Enter and focus
// loss both end editing (subclassEditToAcceptEnterKey's port). The 4-wchar
// GetDlgItemTextW buffer caps the value at 3 characters; empty means 0; the
// stoi (not GetDlgItemInt, per the reference comment) catches negatives and
// junk; > NB_MAX_TAB_COMPACT_LABEL_LEN (257) clamps; then
// NPPM_INTERNAL_SETTING_TABCOMPACTLABELLEN.
- (void)controlTextDidEndEditing:(NSNotification *)notification
{
	(void)notification;
	NSString *text = _compactLenEdit.stringValue;
	if (text.length > 3)
		text = [text substringToIndex:3];	// the 4-wchar buffer's truncation

	const int current = (int)nppAppDefaults()._tabCompactLabelLen;

	if ([text isEqualToString:@""])
	{
		// "user removed the value completely" (:1533-1540).
		nppAppDefaults()._tabCompactLabelLen = 0;
		_compactLenEdit.integerValue = 0;
		if (self.owner.tabBarCompactLabelHandler)
			self.owner.tabBarCompactLabelHandler();
		return;
	}

	int iSize = 0;
	try
	{
		iSize = std::stoi(std::string([text UTF8String]));
	}
	catch (const std::exception &)
	{
		iSize = -1;
	}

	if (iSize >= 0 && iSize == current)
		return;	// "nothing changed" (:1557-1558)

	bool change = false;
	if (iSize < 0)
	{
		iSize = 0;
		change = true;
	}
	else if (iSize > NB_MAX_TAB_COMPACT_LABEL_LEN)
	{
		iSize = NB_MAX_TAB_COMPACT_LABEL_LEN;
		change = true;
	}
	if (change)
		_compactLenEdit.integerValue = iSize;

	nppAppDefaults()._tabCompactLabelLen = (UINT)iSize;
	if (self.owner.tabBarCompactLabelHandler)
		self.owner.tabBarCompactLabelHandler();
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_EDITING (preference.rc:116-150,
// EditingSubDlg cpp:1774-2145) — Phase 54.
//
// The page writes _svp / nppGUI._caretWidth / _caretBlinkRate /
// _enableFoldCmdToggable itself and posts the reference's NPPM_* messages —
// the dispatcher seams declared in NppCommandDispatcher.h. Two flags are
// live-reads on Windows and therefore need no message at all:
// _rightClickKeepsSelection (WM_RBUTTONDOWN subclass — the port pushes it to
// the views, see applyRightClickKeepsSelection) and _disableAdvancedScrolling
// (the Synaptics "SynTrackCursorWindowClass" wheel hack,
// ScintillaEditView.cpp:570-577 — a Windows touchpad-driver workaround with
// no macOS counterpart, Tier-4 no-op: the flag persists for the config
// round trip only, docs/PLATFORM_MAPPING.md).
// ---------------------------------------------------------------------------

// The slider constants (preferenceDlg.cpp:60-66).
static constexpr NSInteger BLINKRATE_FASTEST = 50;
static constexpr NSInteger BLINKRATE_SLOWEST = 2500;
static constexpr NSInteger BLINKRATE_INTERVAL = 50;
static constexpr NSInteger CARETLINEFRAME_SMALLEST = 1;
static constexpr NSInteger CARETLINEFRAME_LARGEST = 6;
static constexpr NSInteger CARETLINEFRAME_INTERVAL = 1;

@interface NppEditingPreferencePage : NppPreferencePage
@end

@implementation NppEditingPreferencePage {
	NSButton *_clmNoneRadio;           // IDC_RADIO_CLM_NONE
	NSButton *_clmHiliteRadio;         // IDC_RADIO_CLM_HILITE
	NSButton *_clmFrameRadio;          // IDC_RADIO_CLM_FRAME
	NSTextField *_clFrameWidthLabel;   // RTEXT "Width:" (redrawDlgItem)
	NSSlider *_clFrameWidthSlider;     // IDC_CARETLINEFRAME_WIDTH_SLIDER
	NSTextField *_clFrameWidthDisplay; // IDC_CARETLINEFRAME_WIDTH_DISPLAY
	NSPopUpButton *_caretWidthCombo;   // IDC_WIDTH_COMBO
	NSSlider *_blinkRateSlider;        // IDC_CARETBLINKRATE_SLIDER
	NSButton *_smoothFontCheck;        // IDC_CHECK_SMOOTHFONT
	NSButton *_virtualSpaceCheck;      // IDC_CHECK_VIRTUALSPACE
	NSButton *_foldingToggleCheck;     // IDC_CHECK_FOLDINGTOGGLE
	NSButton *_rightClickCheck;        // IDC_CHECK_RIGHTCLICKKEEPSSELECTION
	NSButton *_lineCutCopyCheck;       // IDC_CHECK_LINECUTCOPYWITHOUTSELECTION
	NSButton *_selectedTextCheck;      // IDC_CHECK_SELECTEDTEXTSINGLECOLOR
	NSButton *_scrollBeyondCheck;      // IDC_CHECK_SCROLLBEYONDLASTLINE
	NSButton *_disableAdvScrollCheck;  // IDC_CHECK_DISABLEADVANCEDSCROLL
	NSButton *_dragDropCheck;          // IDC_CHECK_DISABLESELECTEDTEXTDRAGDROP
	NSButton *_lwDefRadio;             // IDC_RADIO_LWDEF
	NSButton *_lwAlignRadio;           // IDC_RADIO_LWALIGN
	NSButton *_lwIndentRadio;          // IDC_RADIO_LWINDENT
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Current Line Indicator" 11,3,150,74 + the three radios at
		// 17,16/31/46 (100x10, the first opens the radio group).
		[self groupBoxAtX:11 y:3 w:150 h:74 title:@"Current Line Indicator" centered:YES];
		_clmNoneRadio = [self radioAtX:17 y:16 w:100 h:10 title:@"None"
		                        action:@selector(clmRadioChanged:)];
		[self registerControl:_clmNoneRadio forId:NppPrefCtrlRadioClmNone];
		_clmHiliteRadio = [self radioAtX:17 y:31 w:100 h:10 title:@"Highlight Background"
		                         action:@selector(clmRadioChanged:)];
		[self registerControl:_clmHiliteRadio forId:NppPrefCtrlRadioClmHilite];
		_clmFrameRadio = [self radioAtX:17 y:46 w:100 h:10 title:@"Frame"
		                         action:@selector(clmRadioChanged:)];
		[self registerControl:_clmFrameRadio forId:NppPrefCtrlRadioClmFrame];

		// RTEXT "Width:" 30,60,37,8 + slider 68,59,57,13 + LTEXT "1" 127,60,12,8.
		// The three are the changeLineHiliteMode enable/redraw trio.
		_clFrameWidthLabel = [self labelAtX:30 y:60 w:37 h:8 title:@"Width:" rightAligned:YES];
		[self registerControl:_clFrameWidthLabel forId:NppPrefCtrlClFrameWidthStatic];
		_clFrameWidthSlider = [self sliderAtX:68 y:59 w:57 h:13
		                                  min:CARETLINEFRAME_SMALLEST max:CARETLINEFRAME_LARGEST
		                             interval:CARETLINEFRAME_INTERVAL
		                               action:@selector(sliderChanged:)];
		[self registerControl:_clFrameWidthSlider forId:NppPrefCtrlClFrameWidthSlider];
		_clFrameWidthDisplay = [self labelAtX:127 y:60 w:12 h:8 title:@"1" rightAligned:NO];
		[self registerControl:_clFrameWidthDisplay forId:NppPrefCtrlClFrameWidthDisplay];

		// GROUPBOX "Caret Settings" 11,83,150,47: RTEXT "Width:" 30,98,37,8 +
		// COMBOBOX 73,97,40,30 + RTEXT "Blink rate:" 14,114,53,8 + slider
		// 81,113,57,13 + LTEXT "S" 140,114,12,8 + RTEXT "F" 68,114,12,8. The
		// trackbar's fastest stop is at the left, so "F" sits left, "S" right.
		[self groupBoxAtX:11 y:83 w:150 h:47 title:@"Caret Settings" centered:YES];
		[self labelAtX:30 y:98 w:37 h:8 title:@"Width:" rightAligned:YES];
		_caretWidthCombo = [self dropDownAtX:73 y:97 w:40 action:@selector(caretWidthChanged:)];
		[self registerControl:_caretWidthCombo forId:NppPrefCtrlWidthCombo];
		[self labelAtX:14 y:114 w:53 h:8 title:@"Blink rate:" rightAligned:YES];
		_blinkRateSlider = [self sliderAtX:81 y:113 w:57 h:13
		                               min:BLINKRATE_FASTEST max:BLINKRATE_SLOWEST
		                          interval:BLINKRATE_INTERVAL
		                            action:@selector(sliderChanged:)];
		[self registerControl:_blinkRateSlider forId:NppPrefCtrlCaretBlinkRateSlider];
		[self labelAtX:140 y:114 w:12 h:8 title:@"S" rightAligned:NO];
		[self labelAtX:68 y:114 w:12 h:8 title:@"F" rightAligned:YES];

		// GROUPBOX "Line Wrap" 11,136,150,59 + the three radios at
		// 17,149/164/179 (68x10, the first opens the second radio group — a
		// distinct action, the AppKit grouping rule the margins page uses).
		[self groupBoxAtX:11 y:136 w:150 h:59 title:@"Line Wrap" centered:YES];
		_lwDefRadio = [self radioAtX:17 y:149 w:68 h:10 title:@"Default"
		                     action:@selector(lwRadioChanged:)];
		[self registerControl:_lwDefRadio forId:NppPrefCtrlRadioLwDef];
		_lwAlignRadio = [self radioAtX:17 y:164 w:68 h:10 title:@"Aligned"
		                      action:@selector(lwRadioChanged:)];
		[self registerControl:_lwAlignRadio forId:NppPrefCtrlRadioLwAlign];
		_lwIndentRadio = [self radioAtX:17 y:179 w:68 h:10 title:@"Indent"
		                       action:@selector(lwRadioChanged:)];
		[self registerControl:_lwIndentRadio forId:NppPrefCtrlRadioLwIndent];

		// The nine checks of the right column, 173,13..133 (270x10), in rc order.
		_smoothFontCheck = [self checkAtX:173 y:13 w:270 h:10 title:@"Enable smooth font"
		                          action:@selector(checkChanged:)];
		[self registerControl:_smoothFontCheck forId:NppPrefCtrlCheckSmoothFont];
		_virtualSpaceCheck = [self checkAtX:173 y:28 w:270 h:10 title:@"Enable virtual space"
		                             action:@selector(checkChanged:)];
		[self registerControl:_virtualSpaceCheck forId:NppPrefCtrlCheckVirtualSpace];
		_foldingToggleCheck = [self checkAtX:173 y:43 w:270 h:10
		                              title:@"Make current level folding/unfolding commands toggleable"
		                             action:@selector(checkChanged:)];
		[self registerControl:_foldingToggleCheck forId:NppPrefCtrlCheckFoldingToggle];
		_rightClickCheck = [self checkAtX:173 y:58 w:270 h:10
		                           title:@"Keep selection when right-click outside of selection"
		                          action:@selector(checkChanged:)];
		[self registerControl:_rightClickCheck forId:NppPrefCtrlCheckRightClickKeepsSel];
		_lineCutCopyCheck = [self checkAtX:173 y:73 w:270 h:10 title:@"Enable Copy/Cut Line without selection"
		                            action:@selector(checkChanged:)];
		[self registerControl:_lineCutCopyCheck forId:NppPrefCtrlCheckLineCutCopy];
		_selectedTextCheck = [self checkAtX:173 y:88 w:270 h:10 title:@"Apply custom color to selected text foreground"
		                             action:@selector(checkChanged:)];
		[self registerControl:_selectedTextCheck forId:NppPrefCtrlCheckSelectedTextSingle];
		_scrollBeyondCheck = [self checkAtX:173 y:103 w:270 h:10 title:@"Enable scrolling beyond last line"
		                             action:@selector(checkChanged:)];
		[self registerControl:_scrollBeyondCheck forId:NppPrefCtrlCheckScrollBeyondLast];
		_disableAdvScrollCheck = [self checkAtX:173 y:118 w:270 h:10
		                                 title:@"Disable advanced scrolling feature due to touchpad issue"
		                                action:@selector(checkChanged:)];
		[self registerControl:_disableAdvScrollCheck forId:NppPrefCtrlCheckDisableAdvScroll];
		_dragDropCheck = [self checkAtX:173 y:133 w:270 h:10 title:@"Disable selected text drag-and-drop"
		                         action:@selector(checkChanged:)];
		[self registerControl:_dragDropCheck forId:NppPrefCtrlCheckDragDropDisable];
	}
	return self;
}

// WM_INITDIALOG (cpp:1952-1990).
- (void)loadSettings
{
	// The six combo items + CB_SETCURSEL _caretWidth (:1953-1961). A width
	// beyond the list is the reference's failed CB_SETCURSEL — no selection.
	[_caretWidthCombo addItemsWithTitles:@[@"0", @"1", @"2", @"3", @"Block", @"Block After"]];
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const NSInteger caretWidth = nppGUI._caretWidth;
	if (caretWidth >= 0 && caretWidth < 6)
		[_caretWidthCombo selectItemAtIndex:caretWidth];

	// CHECK _enableFoldCmdToggable + the blink slider (:1962-1969). The
	// stored 0 shows at the SLOWEST stop.
	_foldingToggleCheck.state = nppGUI._enableFoldCmdToggable
	                          ? NSControlStateValueOn : NSControlStateValueOff;
	const NSInteger blinkRate = nppGUI._caretBlinkRate == 0
	                          ? BLINKRATE_SLOWEST : nppGUI._caretBlinkRate;
	_blinkRateSlider.integerValue = blinkRate;

	// The frame-width slider + its display (:1971-1974, SetDlgItemInt).
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	_clFrameWidthSlider.integerValue = svp._currentLineFrameWidth;
	_clFrameWidthDisplay.stringValue = [NSString stringWithFormat:@"%d", svp._currentLineFrameWidth];

	// initScintParam() (cpp:1774-1818).
	switch (svp._lineWrapMethod)
	{
		case LINEWRAP_ALIGNED: _lwAlignRadio.state = NSControlStateValueOn; break;
		case LINEWRAP_INDENT:  _lwIndentRadio.state = NSControlStateValueOn; break;
		default:               _lwDefRadio.state = NSControlStateValueOn;    break; // LINEWRAP_DEFAULT
	}
	_smoothFontCheck.state = svp._doSmoothFont ? NSControlStateValueOn : NSControlStateValueOff;
	switch (svp._currentLineHiliteMode)
	{
		case LINEHILITE_NONE:  _clmNoneRadio.state = NSControlStateValueOn;   break;
		case LINEHILITE_FRAME: _clmFrameRadio.state = NSControlStateValueOn;  break;
		default:               _clmHiliteRadio.state = NSControlStateValueOn; break; // LINEHILITE_HILITE
	}
	// EnableWindow(slider, mode == FRAME) (:1807).
	_clFrameWidthSlider.enabled = svp._currentLineHiliteMode == LINEHILITE_FRAME ? YES : NO;
	_virtualSpaceCheck.state = svp._virtualSpace ? NSControlStateValueOn : NSControlStateValueOff;
	_scrollBeyondCheck.state = svp._scrollBeyondLastLine ? NSControlStateValueOn : NSControlStateValueOff;
	_rightClickCheck.state = svp._rightClickKeepsSelection ? NSControlStateValueOn : NSControlStateValueOff;
	_selectedTextCheck.state = svp._selectedTextForegroundSingleColor ? NSControlStateValueOn : NSControlStateValueOff;
	_disableAdvScrollCheck.state = svp._disableAdvancedScrolling ? NSControlStateValueOn : NSControlStateValueOff;
	_lineCutCopyCheck.state = svp._lineCopyCutWithoutSelection ? NSControlStateValueOn : NSControlStateValueOff;
	_dragDropCheck.state = svp._disableSelectedTextDragDrop ? NSControlStateValueOn : NSControlStateValueOff;

	// NppDarkMode::autoSubclassAndThemeWindowNotify (:1988) is Tier-1: it makes
	// the theme change reach the page's un-subclassed common controls, which
	// AppKit's appearance switch does for every NSControl (Phase 55).
}

// EditingSubDlg::changeLineHiliteMode (cpp:1820-1826) — the enable, the two
// redraws and NPPM_INTERNAL_HILITECURRENTLINE.
- (void)changeLineHiliteMode:(BOOL)enableSlider
{
	_clFrameWidthSlider.enabled = enableSlider ? YES : NO;
	_clFrameWidthLabel.needsDisplay = YES;
	_clFrameWidthDisplay.needsDisplay = YES;
	[self.owner.dispatcher applyHiliteCurrentLine];
}

// WM_COMMAND's checkbox cases (cpp:2059-2121).
- (void)checkChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch (cid)
	{
		case NppPrefCtrlCheckSmoothFont:
			// cpp:2060-2063 — NPPM_SETSMOOTHFONT carries the flag as lParam.
			svp._doSmoothFont = isChecked;
			[disp applySmoothFont];
			break;

		case NppPrefCtrlCheckVirtualSpace:
			// cpp:2080-2083 — NPPM_INTERNAL_VIRTUALSPACE.
			svp._virtualSpace = isChecked;
			[disp applyVirtualSpace];
			break;

		case NppPrefCtrlCheckScrollBeyondLast:
			// cpp:2085-2088 — NPPM_INTERNAL_SCROLLBEYONDLASTLINE.
			svp._scrollBeyondLastLine = isChecked;
			[disp applyScrollBeyondLastLine];
			break;

		case NppPrefCtrlCheckLineCutCopy:
			// cpp:2090-2096 — NPPM_INTERNAL_LINECUTCOPYWITHOUTSELECTION.
			svp._lineCopyCutWithoutSelection = isChecked;
			[disp applyLineCopyCutWithoutSelection];
			break;

		case NppPrefCtrlCheckDragDropDisable:
			// cpp:2098-2104 — NPPM_INTERNAL_DISABLESELECTEDTEXTDRAGDROP.
			svp._disableSelectedTextDragDrop = isChecked;
			[disp applyDisableSelectedTextDragDrop];
			break;

		case NppPrefCtrlCheckRightClickKeepsSel:
			// cpp:2106-2108 — the field alone (the WM_RBUTTONDOWN subclass
			// reads it live); the port pushes it to the two views.
			svp._rightClickKeepsSelection = isChecked;
			[disp applyRightClickKeepsSelection];
			break;

		case NppPrefCtrlCheckSelectedTextSingle:
			// cpp:2109-2112 — NPPM_INTERNAL_CHANGESELECTTEXTFORGROUND.
			svp._selectedTextForegroundSingleColor = isChecked;
			[disp applySelectedTextForeground];
			break;

		case NppPrefCtrlCheckDisableAdvScroll:
			// cpp:2114-2116 — the field alone: the Windows consumer is the
			// Synaptics wheel subclass (Tier-4 no-op on macOS).
			svp._disableAdvancedScrolling = isChecked;
			break;

		case NppPrefCtrlCheckFoldingToggle:
			// cpp:2118-2120 — _enableFoldCmdToggable, field alone (the View
			// menu's fold/unfold current level reads it live).
			NppParameters::getInstance().getNppGUI()._enableFoldCmdToggable = isChecked;
			break;
	}
}

// The three Current Line Indicator radios (cpp:2065-2078).
- (void)clmRadioChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioClmNone:
			svp._currentLineHiliteMode = LINEHILITE_NONE;
			[self changeLineHiliteMode:false];
			break;
		case NppPrefCtrlRadioClmHilite:
			svp._currentLineHiliteMode = LINEHILITE_HILITE;
			[self changeLineHiliteMode:false];
			break;
		case NppPrefCtrlRadioClmFrame:
			svp._currentLineHiliteMode = LINEHILITE_FRAME;
			[self changeLineHiliteMode:true];
			break;
	}
}

// The three Line Wrap radios (cpp:2122-2135) — the field, then the matching
// NPPM_INTERNAL_LW* message (one port seam, applyLineWrapMethod).
- (void)lwRadioChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioLwDef:    svp._lineWrapMethod = LINEWRAP_DEFAULT; break;
		case NppPrefCtrlRadioLwAlign:  svp._lineWrapMethod = LINEWRAP_ALIGNED; break;
		case NppPrefCtrlRadioLwIndent: svp._lineWrapMethod = LINEWRAP_INDENT;  break;
	}
	[self.owner.dispatcher applyLineWrapMethod];
}

// CBN_SELCHANGE of the caret-width combo (cpp:2138-2147) — the field is the
// combo index (0-3 widths, 4 Block, 5 Block After), then
// NPPM_INTERNAL_SETCARETWIDTH.
- (void)caretWidthChanged:(NSPopUpButton *)sender
{
	(void)sender;
	NppParameters::getInstance().getNppGUI()._caretWidth = (int)[_caretWidthCombo indexOfSelectedItem];
	[self.owner.dispatcher applyCaretWidth];
}

// WM_HSCROLL (cpp:2020-2046) — the two sliders, distinguished by sender.
- (void)sliderChanged:(NSSlider *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;

	if (sender == _blinkRateSlider)
	{
		// The slowest stop stores 0 ("never blink"), verbatim (:2029-2033).
		NSInteger blinkRate = sender.integerValue;
		if (blinkRate == BLINKRATE_SLOWEST)
			blinkRate = 0;
		NppParameters::getInstance().getNppGUI()._caretBlinkRate = (int)blinkRate;
		[disp applyCaretBlinkRate];
	}
	else if (sender == _clFrameWidthSlider)
	{
		// :2035-2041 — the field, the display, NPPM_INTERNAL_CARETLINEFRAME
		// with the width as lParam.
		svp._currentLineFrameWidth = (unsigned char)sender.integerValue;
		_clFrameWidthDisplay.stringValue = [NSString stringWithFormat:@"%d", svp._currentLineFrameWidth];
		[disp applyCaretLineFrameWidth:sender.integerValue];
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_EDITING2 (preference.rc:152-177,
// Editing2SubDlg cpp:2147-2447) — Phase 54.
//
// The EOL group's quirk is kept verbatim: the two radios and the Custom Color
// checkbox jointly derive the four _eolMode enum values (Default + color =
// roundedRectangleTextCustomColor, which the "Default" radio still shows
// checked for), and Multi-Editing off both clears AND disables the column-
// selection box. The six createToolTip balloons (cpp:2201-2249,
// TTM_SETMAXTIPWIDTH 260) become the controls' NSView tooltips — the port's
// standing Tier-2 mapping (AppKit sizes the balloon to the text; the fixed
// 260 px cap has no settable counterpart).
// ---------------------------------------------------------------------------

static NSString *const kEolCustomColorTip =
	@"Go to Style Configurator to change the default EOL custom color (\"EOL custom color\").";
static NSString *const kNpcNoteTip =
	@"Representation of selected \"non-ASCII\" whitespace and non-printing (control) characters.\n\n"
	"NOTE:\n"
	"Using representation will disable character effects on text.\n\n"
	"For the full list of selected whitespace and non-printing characters check User Manual.\n\n"
	"Click on this button to open website with User Manual.";
static NSString *const kNpcAbbreviationTip =
	@"Abbreviation : name\n"
	"NBSP : no-break space\n"
	"ZWSP : zero-width space\n"
	"ZWNBSP : zero-width no-break space\n\n"
	"For the full list check User Manual.\n"
	"Click on \"?\" button on right to open website with User Manual.";
static NSString *const kNpcCodepointTip =
	@"Codepoint : name\n"
	"U+00A0 : no-break space\n"
	"U+200B : zero-width space\n"
	"U+FEFF : zero-width no-break space\n\n"
	"For the full list check User Manual.\n"
	"Click on \"?\" button on right to open website with User Manual.";
static NSString *const kNpcCustomColorTip =
	@"Go to Style Configurator to change the default custom color for selected whitespace and non-printing characters (\"Non-printing characters custom color\").";
static NSString *const kNpcIncludeCcUniEolTip =
	@"Apply non-printing characters appearance settings to C0, C1 control and Unicode EOL (next line, line separator and paragraph separator) characters.";

@interface NppEditing2PreferencePage : NppPreferencePage
@end

@implementation NppEditing2PreferencePage {
	NSButton *_multiSelCheck;        // IDC_CHECK_MULTISELECTION
	NSButton *_column2MultiCheck;    // IDC_CHECK_COLUMN2MULTIEDITING
	NSButton *_eolDefaultRadio;      // IDC_RADIO_ROUNDCORNER_CRLF
	NSButton *_eolPlainTextRadio;    // IDC_RADIO_PLAINTEXT_CRLF
	NSButton *_eolCustomColorCheck;  // IDC_CHECK_WITHCUSTOMCOLOR_CRLF
	NSButton *_eolStyleConfButton;   // IDC_BUTTON_LAUNCHSTYLECONF_CRLF
	NSButton *_npcAbbrRadio;         // IDC_RADIO_NPC_ABBREVIATION
	NSButton *_npcCodepointRadio;    // IDC_RADIO_NPC_CODEPOINT
	NSButton *_npcColorCheck;        // IDC_CHECK_NPC_COLOR
	NSButton *_npcStyleConfButton;   // IDC_BUTTON_NPC_LAUNCHSTYLECONF
	NSButton *_npcIncludeCheck;      // IDC_CHECK_NPC_INCLUDECCUNIEOL
	NSButton *_npcNoInputCheck;      // IDC_CHECK_NPC_NOINPUTC0
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Multi-Editing" 11,3,290,59 + the checks at 17,16 and the
		// indented 29,31 (both 270x10).
		[self groupBoxAtX:11 y:3 w:290 h:59 title:@"Multi-Editing" centered:YES];
		_multiSelCheck = [self checkAtX:17 y:16 w:270 h:10
		                         title:@"Enable Multi-Editing (Ctrl+Mouse click/selection)"
		                       action:@selector(checkChanged:)];
		[self registerControl:_multiSelCheck forId:NppPrefCtrlCheckMultiSelection];
		_column2MultiCheck = [self checkAtX:29 y:31 w:270 h:10
		                             title:@"Enable Column Selection to Multi-Editing"
		                            action:@selector(checkChanged:)];
		[self registerControl:_column2MultiCheck forId:NppPrefCtrlCheckColumn2MultiEdit];

		// GROUPBOX "EOL (CRLF)" 311,3,138,59: the radios at 317,16/31
		// (100x10), CHECK "Custom Color" 317,47,100,10 and PUSHBUTTON
		// "..." 429,44,16,14.
		[self groupBoxAtX:311 y:3 w:138 h:59 title:@"EOL (CRLF)" centered:YES];
		_eolDefaultRadio = [self radioAtX:317 y:16 w:100 h:10 title:@"Default"
		                          action:@selector(eolRadioChanged:)];
		[self registerControl:_eolDefaultRadio forId:NppPrefCtrlRadioEolDefault];
		_eolPlainTextRadio = [self radioAtX:317 y:31 w:100 h:10 title:@"Plain Text"
		                             action:@selector(eolRadioChanged:)];
		[self registerControl:_eolPlainTextRadio forId:NppPrefCtrlRadioEolPlainText];
		_eolCustomColorCheck = [self checkAtX:317 y:47 w:100 h:10 title:@"Custom Color"
		                               action:@selector(checkChanged:)];
		[self registerControl:_eolCustomColorCheck forId:NppPrefCtrlCheckEolCustomColor];
		_eolStyleConfButton = [self pushAtX:429 y:44 w:16 h:14 title:@"..."
		                             action:@selector(eolStyleConfClicked:)];
		[self registerControl:_eolStyleConfButton forId:NppPrefCtrlButtonEolStyleConf];
		_eolStyleConfButton.toolTip = kEolCustomColorTip;

		// GROUPBOX "Non-Printing Characters" 11,68,310,121 — the title is in the
		// resource (rc:166) and this box drew none until qa/phase82/labels.py looked.
		[self groupBoxAtX:11 y:68 w:310 h:121 title:@"Non-Printing Characters" centered:YES];
		[self groupBoxAtX:21 y:78 w:290 h:89 title:@"" centered:YES];
		[self groupBoxAtX:31 y:88 w:150 h:59 title:@"Appearance" centered:YES];

		// The Appearance contents: radio 37,101 + PUSH "?" 161,98 (NOT
		// WS_TABSTOP, opens the User Manual) + radio 37,116 + CHECK 37,132 +
		// PUSH "..." 161,129.
		_npcAbbrRadio = [self radioAtX:37 y:101 w:110 h:10 title:@"Abbreviation"
		                       action:@selector(npcRadioChanged:)];
		[self registerControl:_npcAbbrRadio forId:NppPrefCtrlRadioNpcAbbreviation];
		[self pushAtX:161 y:98 w:16 h:14 title:@"?"
		               action:@selector(npcNoteClicked:)].toolTip = kNpcNoteTip;
		_npcCodepointRadio = [self radioAtX:37 y:116 w:110 h:10 title:@"Codepoint"
		                             action:@selector(npcRadioChanged:)];
		[self registerControl:_npcCodepointRadio forId:NppPrefCtrlRadioNpcCodepoint];
		_npcColorCheck = [self checkAtX:37 y:132 w:110 h:10 title:@"Custom Color"
		                         action:@selector(checkChanged:)];
		[self registerControl:_npcColorCheck forId:NppPrefCtrlCheckNpcColor];
		_npcStyleConfButton = [self pushAtX:161 y:129 w:16 h:14 title:@"..."
		                             action:@selector(npcStyleConfClicked:)];
		[self registerControl:_npcStyleConfButton forId:NppPrefCtrlButtonNpcStyleConf];

		// The two wide checks at 27,153 and 17,173 (281x10). The rc's "&&"
		// is the dialog-manager escape for a literal "&", so the reference
		// shows a single ampersand — the port writes what Windows renders.
		_npcIncludeCheck = [self checkAtX:27 y:153 w:281 h:10
		                          title:@"Apply Appearance settings to C0, C1 & Unicode EOL"
		                         action:@selector(checkChanged:)];
		[self registerControl:_npcIncludeCheck forId:NppPrefCtrlCheckNpcIncludeCcUniEol];
		_npcNoInputCheck = [self checkAtX:17 y:173 w:281 h:10
		                           title:@"Prevent control character (C0 code) typing into document"
		                          action:@selector(checkChanged:)];
		[self registerControl:_npcNoInputCheck forId:NppPrefCtrlCheckNpcNoInputC0];

		// The remaining tooltips (cpp:2201-2249) — the abbreviation/
		// codepoint tips ride on their radios.
		_npcAbbrRadio.toolTip = kNpcAbbreviationTip;
		_npcCodepointRadio.toolTip = kNpcCodepointTip;
		_npcColorCheck.toolTip = kNpcCustomColorTip;
		_npcStyleConfButton.toolTip = kNpcCustomColorTip;
		_npcIncludeCheck.toolTip = kNpcIncludeCcUniEolTip;
	}
	return self;
}

// WM_INITDIALOG (cpp:2151-2253).
- (void)loadSettings
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();

	// The _eolMode → (Default radio, Plain Text radio, Custom Color check)
	// derivation, verbatim (:2156-2180).
	bool checkDefaultCRLF = true;
	bool checkPlainTextCRLF = false;
	bool checkWithColorCRLF = false;
	if (svp._eolMode == ScintillaViewParams::crlfMode::plainText)
	{
		checkDefaultCRLF = false;
		checkPlainTextCRLF = true;
	}
	else if (svp._eolMode == ScintillaViewParams::crlfMode::plainTextCustomColor)
	{
		checkDefaultCRLF = false;
		checkPlainTextCRLF = true;
		checkWithColorCRLF = true;
	}
	else if (svp._eolMode == ScintillaViewParams::crlfMode::roundedRectangleTextCustomColor)
	{
		checkWithColorCRLF = true; // the Default radio stays checked
	}
	_eolDefaultRadio.state = checkDefaultCRLF ? NSControlStateValueOn : NSControlStateValueOff;
	_eolPlainTextRadio.state = checkPlainTextCRLF ? NSControlStateValueOn : NSControlStateValueOff;
	_eolCustomColorCheck.state = checkWithColorCRLF ? NSControlStateValueOn : NSControlStateValueOff;

	// Multi-Editing (:2186-2188) — the column box follows the multi flag.
	_multiSelCheck.state = svp._multiSelection ? NSControlStateValueOn : NSControlStateValueOff;
	_column2MultiCheck.state = svp._columnSel2MultiEdit ? NSControlStateValueOn : NSControlStateValueOff;
	_column2MultiCheck.enabled = svp._multiSelection ? YES : NO;

	// The NPC block (:2200-2205). The codepoint radio shows checked for
	// every non-abbreviation mode, identity included (:2200's
	// !isNpcModeAbbrv) — kept verbatim.
	const bool isNpcModeAbbrv = svp._npcMode == ScintillaViewParams::npcMode::abbreviation;
	_npcAbbrRadio.state = isNpcModeAbbrv ? NSControlStateValueOn : NSControlStateValueOff;
	_npcCodepointRadio.state = !isNpcModeAbbrv ? NSControlStateValueOn : NSControlStateValueOff;
	_npcColorCheck.state = svp._npcCustomColor ? NSControlStateValueOn : NSControlStateValueOff;
	_npcIncludeCheck.state = svp._npcIncludeCcUniEol ? NSControlStateValueOn : NSControlStateValueOff;
	_npcNoInputCheck.state = svp._npcNoInputC0 ? NSControlStateValueOn : NSControlStateValueOff;
}

// WM_COMMAND's checkbox cases (cpp:2276-2437).
- (void)checkChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	NppCommandDispatcher *disp = self.owner.dispatcher;
	const NSInteger cid = [self controlIdForView:sender];
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch (cid)
	{
		case NppPrefCtrlCheckMultiSelection:
		{
			// cpp:2276-2291 — off clears AND disables the column box, then
			// NPPM_INTERNAL_SETMULTISELECTION.
			svp._multiSelection = isChecked;
			if (!svp._multiSelection)
			{
				_column2MultiCheck.state = NSControlStateValueOff;
				svp._columnSel2MultiEdit = false;
			}
			_column2MultiCheck.enabled = svp._multiSelection ? YES : NO;
			[disp applyMultiSelection];
			break;
		}

		case NppPrefCtrlCheckColumn2MultiEdit:
			// cpp:2293-2297 — the field alone.
			svp._columnSel2MultiEdit = isChecked;
			break;

		case NppPrefCtrlCheckEolCustomColor:
		{
			// cpp:2306-2334 — the checkbox re-derives the mode from the
			// CURRENT radio, then NPPM_INTERNAL_CRLFFORMCHANGED.
			const bool doCustomColor = isChecked;
			if (_eolDefaultRadio.state == NSControlStateValueOn)
			{
				svp._eolMode = doCustomColor
				             ? ScintillaViewParams::crlfMode::roundedRectangleTextCustomColor
				             : ScintillaViewParams::crlfMode::roundedRectangleText;
			}
			else // IDC_RADIO_PLAINTEXT_CRLF
			{
				svp._eolMode = doCustomColor
				             ? ScintillaViewParams::crlfMode::plainTextCustomColor
				             : ScintillaViewParams::crlfMode::plainText;
			}
			[disp applyCrlfFormChanged];
			break;
		}

		case NppPrefCtrlCheckNpcColor:
			// cpp:2387-2392 — the field, then NPPM_INTERNAL_NPCFORMCHANGED.
			svp._npcCustomColor = isChecked;
			[disp applyNpcFormChanged];
			break;

		case NppPrefCtrlCheckNpcIncludeCcUniEol:
			// cpp:2401-2408 — the field, then NPPM_INTERNAL_SETNPC with
			// wParam = the control id (the handler's "from this control"
			// branch: CcUniEol only, no npc re-show).
			svp._npcIncludeCcUniEol = isChecked;
			[disp applySetNpcFromIncludeCcCtrl:YES];
			break;

		case NppPrefCtrlCheckNpcNoInputC0:
			// cpp:2410-2415 — the field alone (the WM_CHAR filter reads it
			// live); the port pushes it to the two views.
			svp._npcNoInputC0 = isChecked;
			[disp applyNpcNoInputC0];
			break;
	}
}

// The EOL radios (cpp:2306-2334's radio half) — the mode derives from the
// radio plus the CURRENT Custom Color check.
- (void)eolRadioChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	const bool doCustomColor = _eolCustomColorCheck.state == NSControlStateValueOn;

	if ([self controlIdForView:sender] == NppPrefCtrlRadioEolDefault)
	{
		svp._eolMode = doCustomColor
		             ? ScintillaViewParams::crlfMode::roundedRectangleTextCustomColor
		             : ScintillaViewParams::crlfMode::roundedRectangleText;
	}
	else // IDC_RADIO_PLAINTEXT_CRLF
	{
		svp._eolMode = doCustomColor
		             ? ScintillaViewParams::crlfMode::plainTextCustomColor
		             : ScintillaViewParams::crlfMode::plainText;
	}
	[self.owner.dispatcher applyCrlfFormChanged];
}

// The Appearance radios (cpp:2336-2352) — the mode, then
// NPPM_INTERNAL_SETNPC (the plain wParam-0 form).
- (void)npcRadioChanged:(NSButton *)sender
{
	ScintillaViewParams &svp = NppParameters::getInstance().svp();
	svp._npcMode = [self controlIdForView:sender] == NppPrefCtrlRadioNpcCodepoint
	             ? ScintillaViewParams::npcMode::codepoint
	             : ScintillaViewParams::npcMode::abbreviation;
	[self.owner.dispatcher applySetNpcFromIncludeCcCtrl:NO];
}

// IDC_BUTTON_LAUNCHSTYLECONF_CRLF (cpp:2354-2359) —
// NPPM_INTERNAL_CRLFLAUNCHSTYLECONF.
- (void)eolStyleConfClicked:(NSButton *)sender
{
	(void)sender;
	[self.owner.dispatcher openStyleConfigSection:L"Global Styles:EOL custom color"];
}

// IDC_BUTTON_NPC_LAUNCHSTYLECONF (cpp:2394-2399) —
// NPPM_INTERNAL_NPCLAUNCHSTYLECONF (g_npcStyleName, NppConstants.h:405).
- (void)npcStyleConfClicked:(NSButton *)sender
{
	(void)sender;
	[self.owner.dispatcher openStyleConfigSection:L"Global Styles:Non-printing characters custom color"];
}

// IDC_BUTTON_NPC_NOTE (cpp:2378-2382) — ShellExecute "open" of the User
// Manual "Show symbol" page. Tier-2: NSWorkspace.
- (void)npcNoteClicked:(NSButton *)sender
{
	(void)sender;
	[NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
		@"https://npp-user-manual.org/docs/views/#show-symbol"]];
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_DARKMODE (preference.rc:179-207, DarkModeSubDlg
// cpp:2396-3005) — Phase 55.
//
// The page is the engine's front end: the three-way Light/Dark/Follow switch
// writes NppGUI._darkmode._isEnabled plus the runtime "follow the OS" flag, the
// eight tone radios write _colorTone, the twelve ColourPickers write the
// Customized palette, and every one of those paths ends in the engine refresh,
// so a change is live the moment it is made (this dialog has no OK button — the
// pages are immediate-apply).
//
// Quirks kept verbatim:
//   * "Follow Windows" is only enabled when the OS has a dark mode at all
//     (isWindows10(); macOS always answers YES) and its WM_COMMAND case FALLS
//     THROUGH into the Light/Dark case, so clicking any of the three re-derives
//     enable = Dark-checked || (Follow-checked && the OS's own dark flag).
//   * Each tone radio returns TRUE *before* doing anything when its tone is
//     already the chosen one, so re-clicking it never refreshes anything.
//   * Choosing a tone or picking a colour forces _isEnabled = true — clicking
//     "Red" while the page reads "Light mode" turns dark mode on.
//   * The twelve custom-colour labels are never EnableWindow()ed ("causes blurry
//     text" in the reference's own comment): WM_CTLCOLORSTATIC answers them with
//     getTextColor() or getDisabledTextColor() from _isEnabled && the tone being
//     Customized, and the port re-inks the NSTextFields the same way.
//   * A disabled picker paints the surface it sits on (WM_ENABLE(FALSE) picks
//     getDlgBackgroundColor() in dark mode, COLOR_3DFACE in light) and the
//     !doEnableCustomizedColorCtrls epilogue sets all twelve to that again.
//   * "Reset" is a BS_SPLITBUTTON: the main click resets the Customized palette
//     to Black, its dropdown offers the seven tone palettes (Black first).
//   * The pickers are 25x25 (scale(25)) placed by move2CtrlLeft (cpp:2430-2447),
//     5 units LEFT of their label and vertically centred on it.
// ---------------------------------------------------------------------------

// The twelve slots: the label's control id and rc position, the engine's
// getter/setter pair and the Customized-palette field CPN_COLOURPICKED writes.
// The order is the reference's ColourPicker member order — the order of the
// enableCustomizedColorCtrls and CPN_COLOURPICKED chains
// (preferenceDlg.cpp:2396-2428 / :2887-2965) — which is NOT the label-id order:
// softerBackground is label 3 "Control background", pureBackground is label 4
// "Dialog background", and "Link" is label 10 while "Edge" is label 9.
struct NppDarkModeColourSlot {
	NSInteger labelId;
	CGFloat labelX, labelY, labelW;
	const char *title;
	COLORREF (*get)();
	void (*set)(COLORREF);
	COLORREF NppDarkMode::Colors::*field;
};

static const NppDarkModeColourSlot kDarkModeSlots[12] = {
	{ NppPrefCtrlCustomizedColor1Static,   112,  80, 95, "Content background",
	  &NppDarkMode::getBackgroundColor,     &NppDarkMode::setBackgroundColor,
	  &NppDarkMode::Colors::background },
	{ NppPrefCtrlCustomizedColor3Static,   112, 120, 95, "Control background",
	  &NppDarkMode::getCtrlBackgroundColor, &NppDarkMode::setCtrlBackgroundColor,
	  &NppDarkMode::Colors::softerBackground },
	{ NppPrefCtrlCustomizedColor2Static,   112, 100, 95, "Hot track item",
	  &NppDarkMode::getHotBackgroundColor,  &NppDarkMode::setHotBackgroundColor,
	  &NppDarkMode::Colors::hotBackground },
	{ NppPrefCtrlCustomizedColor4Static,   112, 140, 95, "Dialog background",
	  &NppDarkMode::getDlgBackgroundColor,  &NppDarkMode::setDlgBackgroundColor,
	  &NppDarkMode::Colors::pureBackground },
	{ NppPrefCtrlCustomizedColor5Static,   112, 160, 95, "Error",
	  &NppDarkMode::getErrorBackgroundColor, &NppDarkMode::setErrorBackgroundColor,
	  &NppDarkMode::Colors::errorBackground },
	{ NppPrefCtrlCustomizedColor6Static,   227,  80, 95, "Text",
	  &NppDarkMode::getTextColor,           &NppDarkMode::setTextColor,
	  &NppDarkMode::Colors::text },
	{ NppPrefCtrlCustomizedColor7Static,   227, 100, 95, "Darker text",
	  &NppDarkMode::getDarkerTextColor,     &NppDarkMode::setDarkerTextColor,
	  &NppDarkMode::Colors::darkerText },
	{ NppPrefCtrlCustomizedColor8Static,   227, 120, 95, "Disabled text",
	  &NppDarkMode::getDisabledTextColor,   &NppDarkMode::setDisabledTextColor,
	  &NppDarkMode::Colors::disabledText },
	{ NppPrefCtrlCustomizedColor9Static,   342,  80, 94, "Edge",
	  &NppDarkMode::getEdgeColor,           &NppDarkMode::setEdgeColor,
	  &NppDarkMode::Colors::edge },
	{ NppPrefCtrlCustomizedColor10Static,  227, 140, 95, "Link",
	  &NppDarkMode::getLinkTextColor,       &NppDarkMode::setLinkTextColor,
	  &NppDarkMode::Colors::linkText },
	{ NppPrefCtrlCustomizedColor11Static,  342, 100, 94, "Edge highlight",
	  &NppDarkMode::getHotEdgeColor,        &NppDarkMode::setHotEdgeColor,
	  &NppDarkMode::Colors::hotEdge },
	{ NppPrefCtrlCustomizedColor12Static,  342, 120, 94, "Edge disabled",
	  &NppDarkMode::getDisabledEdgeColor,   &NppDarkMode::setDisabledEdgeColor,
	  &NppDarkMode::Colors::disabledEdge },
};

// The seven fixed tones: rc y at 11,60..150 (80x10) and the control ids.
static const CGFloat kDarkModeToneY[7] = { 60, 75, 90, 105, 120, 135, 150 };
static const char *const kDarkModeToneTitles[7] = {
	"Black", "Red", "Green", "Blue", "Purple", "Cyan", "Olive" };
static const NSInteger kDarkModeToneIds[7] = {
	NppPrefCtrlRadioDarkModeBlack,  NppPrefCtrlRadioDarkModeRed,
	NppPrefCtrlRadioDarkModeGreen,  NppPrefCtrlRadioDarkModeBlue,
	NppPrefCtrlRadioDarkModePurple, NppPrefCtrlRadioDarkModeCyan,
	NppPrefCtrlRadioDarkModeOlive };
// The Reset dropdown's seven items (preferenceDlg.cpp:2672-2680): the first
// carries the button's OWN id (IDD_CUSTOMIZED_RESET_BUTTON), the rest the
// IDD_DROPDOWN_RESET_* ids.
static const NSInteger kDarkModeResetIds[7] = {
	NppPrefCtrlCustomizedResetButton, NppPrefCtrlResetDropdownRed,
	NppPrefCtrlResetDropdownGreen,    NppPrefCtrlResetDropdownBlue,
	NppPrefCtrlResetDropdownPurple,   NppPrefCtrlResetDropdownCyan,
	NppPrefCtrlResetDropdownOlive };

@interface NppDarkModePreferencePage : NppPreferencePage
// The three top radios' shared case body (preferenceDlg.cpp:2695-2734 — the
// FOLLOWWINDOWS case falls through into the other two). See
// -[NppPreferenceDialog darkModePageReapplyTopRadio].
- (void)applyTopRadioState;

// The self-test reads the twelve custom-colour pickers (slot order = the
// reference's IDC_DARKMODE_CUSTOMIZED_COLORn, i.e. the palette order) and their
// label ink through -[NppPreferenceDialog darkModePickerColourAtIndex:] et al.
- (COLORREF)pickerColourAtIndex:(NSInteger)index;
- (BOOL)pickerIsEnabledAtIndex:(NSInteger)index;
- (NSColor *)labelInkAtIndex:(NSInteger)index;

// The self-test's picker pick: the swatch takes the colour and the page runs
// its CPN_COLOURPICKED body, exactly what -onColourChanged drives.
- (void)pickColour:(COLORREF)colour atSlot:(NSInteger)index;
@end

@implementation NppDarkModePreferencePage {
	NSButton *_lightRadio;          // IDC_RADIO_DARKMODE_LIGHTMODE
	NSButton *_darkRadio;           // IDC_RADIO_DARKMODE_DARKMODE
	NSButton *_followRadio;         // IDC_RADIO_DARKMODE_FOLLOWWINDOWS
	NSButton *_toneRadios[8];       // Black..Olive, then Customized
	NSTextField *_colorLabels[12];  // the kDarkModeSlots order
	NppColourPicker *_pickers[12];  // ditto
	NSButton *_resetButton;         // IDD_CUSTOMIZED_RESET_BUTTON
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// The three-way switch at 11,3 / 11,18 / 11,33 (150 / 131 / 172 x 10).
		_lightRadio = [self radioAtX:11 y:3 w:150 h:10 title:@"Light mode"
		                     action:@selector(topRadioChanged:)];
		[self registerControl:_lightRadio forId:NppPrefCtrlRadioDarkModeLight];
		_darkRadio = [self radioAtX:11 y:18 w:131 h:10 title:@"Dark mode"
		                      action:@selector(topRadioChanged:)];
		[self registerControl:_darkRadio forId:NppPrefCtrlRadioDarkModeDark];
		_followRadio = [self radioAtX:11 y:33 w:172 h:10 title:@"Follow Windows"
		                       action:@selector(topRadioChanged:)];
		[self registerControl:_followRadio forId:NppPrefCtrlRadioDarkModeFollow];

		// GROUPBOX "Tones" 3,47,435,132 (BS_CENTER).
		[self groupBoxAtX:3 y:47 w:435 h:132 title:@"Tones" centered:YES];

		// The seven tone radios + Customized at 96,60,120,10. One action keeps
		// them one AppKit group, like the reference's BS_AUTORADIOBUTTON run.
		for (NSUInteger i = 0; i < 7; ++i)
		{
			_toneRadios[i] = [self radioAtX:11 y:kDarkModeToneY[i] w:80 h:10
			                          title:[NSString stringWithUTF8String:kDarkModeToneTitles[i]]
			                         action:@selector(toneRadioChanged:)];
			[self registerControl:_toneRadios[i] forId:kDarkModeToneIds[i]];
		}
		_toneRadios[7] = [self radioAtX:96 y:60 w:120 h:10 title:@"Customized"
		                         action:@selector(toneRadioChanged:)];
		[self registerControl:_toneRadios[7] forId:NppPrefCtrlRadioDarkModeCustomized];

		// The twelve labels and the 25x25 pickers left of them (move2CtrlLeft:
		// x = label.left - scale(5) - 25, y centred on the 8-DLU-tall label).
		// disableRightClick on all twelve (cpp:2504-2515) keeps the reference's
		// gray-hatch toggle inert here.
		for (NSUInteger i = 0; i < 12; ++i)
		{
			const NppDarkModeColourSlot &slot = kDarkModeSlots[i];
			_colorLabels[i] = [self labelAtX:slot.labelX y:slot.labelY
			                                w:slot.labelW h:8
			                           title:[NSString stringWithUTF8String:slot.title]
			                      rightAligned:NO];
			[self registerControl:_colorLabels[i] forId:slot.labelId];

			_pickers[i] = [[NppColourPicker alloc] initWithFrame:
				NSMakeRect(slot.labelX * kDLU - 5.0 - 25.0,
				           slot.labelY * kDLU + (8.0 * kDLU) / 2.0 - 12.5,
				           25.0, 25.0)];
			_pickers[i].disableRightClick = YES;
			const NSUInteger slotIndex = i;
			__weak NppDarkModePreferencePage *wself = self;
			_pickers[i].onColourChanged = ^(COLORREF colour) {
				// WM_COMMAND/CPN_COLOURPICKED finds the picker by handle.
				(void)colour;
				[wself colourPickedAtSlot:slotIndex];
			};
			[self addSubview:_pickers[i]];
		}

		// The BS_SPLITBUTTON "Reset" 330,158,65,14 — Tier-2, the same mapping
		// the Find dialog's swap button uses: the main click fires the button's
		// own command, the attached menu is the BCN_DROPDOWN list.
		_resetButton = [self pushAtX:330 y:158 w:65 h:14 title:@"Reset"
		                      action:@selector(resetClicked:)];
		[self registerControl:_resetButton forId:NppPrefCtrlCustomizedResetButton];
		NSMenu *resetMenu = [[NSMenu alloc] init];
		for (NSUInteger i = 0; i < 7; ++i)
		{
			NSMenuItem *item = [resetMenu addItemWithTitle:
				[NSString stringWithUTF8String:kDarkModeToneTitles[i]]
			                                    action:@selector(resetDropdownClicked:)
			                             keyEquivalent:@""];
			item.target = self;
			item.tag = kDarkModeResetIds[i];
		}
		_resetButton.menu = resetMenu;
	}
	return self;
}

// WM_INITDIALOG (cpp:2455-2570).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	// :2457 — the "does this OS have a dark mode at all" gate.
	_followRadio.enabled = NppDarkMode::isWindows10() ? YES : NO;

	// :2458-2459 — Follow wins when it is the stored mode AND the OS supports
	// it; otherwise the enable flag picks Dark or Light.
	const NSInteger topId = (NppDarkMode::isWindowsModeEnabled() && NppDarkMode::isWindows10())
		? NppPrefCtrlRadioDarkModeFollow
		: (nppGUI._darkmode._isEnabled ? NppPrefCtrlRadioDarkModeDark
		                               : NppPrefCtrlRadioDarkModeLight);
	((NSButton *)[self controlForId:topId]).state = NSControlStateValueOn;

	// :2461-2483 — the tone radio (blackTone and the default share the first).
	NSInteger toneId = NppPrefCtrlRadioDarkModeBlack;
	switch (nppGUI._darkmode._colorTone)
	{
		case NppDarkMode::redTone:        toneId = NppPrefCtrlRadioDarkModeRed;        break;
		case NppDarkMode::greenTone:      toneId = NppPrefCtrlRadioDarkModeGreen;      break;
		case NppDarkMode::blueTone:       toneId = NppPrefCtrlRadioDarkModeBlue;       break;
		case NppDarkMode::purpleTone:     toneId = NppPrefCtrlRadioDarkModePurple;     break;
		case NppDarkMode::cyanTone:       toneId = NppPrefCtrlRadioDarkModeCyan;       break;
		case NppDarkMode::oliveTone:      toneId = NppPrefCtrlRadioDarkModeOlive;      break;
		case NppDarkMode::customizedTone: toneId = NppPrefCtrlRadioDarkModeCustomized; break;
		case NppDarkMode::blackTone:
		default: break;
	}
	((NSButton *)[self controlForId:toneId]).state = NSControlStateValueOn;

	// :2558-2565 — the eight tone radios follow the enable flag; the twelve
	// pickers only light up when dark mode is on AND Customized is the tone.
	for (NSUInteger i = 0; i < 8; ++i)
		_toneRadios[i].enabled = nppGUI._darkmode._isEnabled ? YES : NO;
	[self enableCustomizedColorCtrls:(nppGUI._darkmode._isEnabled
	                                   && toneId == NppPrefCtrlRadioDarkModeCustomized)];
	[self refreshCustomizedLabelColours];
}

// DarkModeSubDlg::enableCustomizedColorCtrls (cpp:2396-2428) — EnableWindow on
// all twelve pickers plus the Reset button, and, when enabling, seed every
// swatch with its engine colour.
- (void)enableCustomizedColorCtrls:(BOOL)doEnable
{
	for (NSUInteger i = 0; i < 12; ++i)
	{
		// WM_ENABLE(FALSE) grays the swatch itself (NppColourPicker.mm);
		// WM_ENABLE(TRUE) is the reference's no-op and setColour follows here.
		_pickers[i].windowEnabled = doEnable ? YES : NO;
		if (doEnable)
			_pickers[i].colour = kDarkModeSlots[i].get();
		[_pickers[i] setNeedsDisplay:YES];
	}
	_resetButton.enabled = doEnable ? YES : NO;
}

// WM_CTLCOLORSTATIC's isStaticText branch (cpp:2583-2606) — the twelve labels
// take getTextColor() or getDisabledTextColor() from "_isEnabled && the tone is
// Customized" instead of being disabled.
- (void)refreshCustomizedLabelColours
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const bool isTextEnabled = nppGUI._darkmode._isEnabled
		&& nppGUI._darkmode._colorTone == NppDarkMode::customizedTone;

	const NppDarkMode::CtlColor ctl = NppDarkMode::onCtlColorDlgStaticText(isTextEnabled);
	for (NSUInteger i = 0; i < 12; ++i)
	{
		((NSTextFieldCell *)_colorLabels[i].cell).textColor = nppDarkModeNSColor(ctl.text);
		[_colorLabels[i] setNeedsDisplay:YES];
	}
}

// The page's NPPM_INTERNAL_REFRESHDARKMODE: the base pass re-inks the ordinary
// labels, then the twelve Customized ones get their own rule.
- (void)refreshDarkMode
{
	[super refreshDarkMode];
	[self refreshCustomizedLabelColours];
}

// IDC_RADIO_DARKMODE_FOLLOWWINDOWS / _DARKMODE / _LIGHTMODE (cpp:2695-2734).
// The Follow case falls through into the other two and AppKit routes all three
// here, so one body covers all three.
- (void)topRadioChanged:(NSButton *)sender
{
	// :2708 — Follow re-reads the OS flag before the page computes
	// (handleSettingChange(nullptr, 0, true)). The main window's
	// WM_SETTINGCHANGE handler sends the DARKMODE command instead of the
	// FOLLOWWINDOWS one precisely to skip this call ("don't use
	// IDC_RADIO_DARKMODE_FOLLOWWINDOWS, it is only for button, it calls
	// NppDarkMode::handleSettingChange, which is not needed here",
	// NppBigSwitch.cpp:379-381) — that path enters -applyTopRadioState direct.
	if (sender == _followRadio)
		nppDarkModeHandleSettingChange(YES);

	[self applyTopRadioState];
}

// The shared body of the three top-radio cases (the FOLLOWWINDOWS case's
// fall-through makes all three one code path in the reference).
- (void)applyTopRadioState
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	const BOOL isFollowWindows = (_followRadio.state == NSControlStateValueOn);
	NppDarkMode::setWindowsMode(isFollowWindows ? YES : NO);

	const BOOL enableDarkMode = (_darkRadio.state == NSControlStateValueOn)
		|| (isFollowWindows && NppDarkMode::isExperimentalActive());
	nppGUI._darkmode._isEnabled = enableDarkMode ? YES : NO;

	for (NSUInteger i = 0; i < 8; ++i)
		_toneRadios[i].enabled = enableDarkMode ? YES : NO;

	const BOOL doEnable = enableDarkMode
		&& nppGUI._darkmode._colorTone == NppDarkMode::customizedTone;
	[self enableCustomizedColorCtrls:doEnable];
	[self refreshCustomizedLabelColours];

	// :2727 — NPPM_INTERNAL_SETTOOLICONSSET: only the Toolbar page's icon-set
	// and colour radios are re-synced here, the real image-list work happens in
	// the refresh below.
	[self.owner setToolbarIconSetForDarkMode:enableDarkMode];

	[self applyChangedWithForceRefresh:NO enableCustomizedColorCtrls:doEnable];
}

// The eight tone radios (cpp:2736-2877).
- (void)toneRadioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	NppDarkMode::ColorTone tone = NppDarkMode::customizedTone;
	if (sender == _toneRadios[0])      tone = NppDarkMode::blackTone;
	else if (sender == _toneRadios[1]) tone = NppDarkMode::redTone;
	else if (sender == _toneRadios[2]) tone = NppDarkMode::greenTone;
	else if (sender == _toneRadios[3]) tone = NppDarkMode::blueTone;
	else if (sender == _toneRadios[4]) tone = NppDarkMode::purpleTone;
	else if (sender == _toneRadios[5]) tone = NppDarkMode::cyanTone;
	else if (sender == _toneRadios[6]) tone = NppDarkMode::oliveTone;

	// The per-case "already the chosen tone" return (cpp:2746-2805) — clicking
	// the tone that is already set does nothing at all, not even a refresh.
	if (nppGUI._darkmode._colorTone == tone)
		return;
	nppGUI._darkmode._colorTone = tone;

	// Only Customized opens the pickers here (:2793-2800); the seven fixed tones
	// leave them on the disabled surface colour (the epilogue below).
	const BOOL doEnable = (sender == _toneRadios[7]) ? YES : NO;

	// :2869-2872 — switching tone also switches dark mode ON.
	nppGUI._darkmode._isEnabled = YES;
	NppDarkMode::setDarkTone(nppGUI._darkmode._colorTone);

	[self enableCustomizedColorCtrls:doEnable];
	[self refreshCustomizedLabelColours];
	[self applyChangedWithForceRefresh:YES enableCustomizedColorCtrls:doEnable];
}

// IDD_CUSTOMIZED_RESET_BUTTON (cpp:2810-2815) — the palette goes back to the
// Black tone's colours (getDarkModeDefaultColors()'s default argument) and the
// Customized theme takes them.
// The self-test seams (see the interface).
- (COLORREF)pickerColourAtIndex:(NSInteger)index
{
	if (index < 0 || index >= 12)
		return 0;
	return _pickers[(NSUInteger)index].colour;
}

- (BOOL)pickerIsEnabledAtIndex:(NSInteger)index
{
	if (index < 0 || index >= 12)
		return NO;
	// WM_ENABLE lives in the picker's own flag (NppColourPicker.windowEnabled,
	// ColourPicker.cpp:196-199) — these swatches are custom-drawn views whose
	// NSControl enabled state nothing ever touches.
	return _pickers[(NSUInteger)index].windowEnabled;
}

- (NSColor *)labelInkAtIndex:(NSInteger)index
{
	if (index < 0 || index >= 12)
		return nil;
	return ((NSTextFieldCell *)_colorLabels[(NSUInteger)index].cell).textColor;
}

- (void)pickColour:(COLORREF)colour atSlot:(NSInteger)index
{
	if (index < 0 || index >= 12)
		return;
	_pickers[(NSUInteger)index].colour = colour;
	[self colourPickedAtSlot:(NSUInteger)index];
}

- (void)resetClicked:(NSButton *)sender
{
	(void)sender;
	[self resetCustomizedPaletteTo:NppDarkMode::getDarkModeDefaultColors()];
}

// The BCN_DROPDOWN list's items (cpp:2798-2862). The first item carries the
// button's own id, i.e. the same Black reset the main click does.
- (void)resetDropdownClicked:(NSMenuItem *)item
{
	NppDarkMode::ColorTone tone = NppDarkMode::blackTone;
	switch (item.tag)
	{
		case NppPrefCtrlResetDropdownRed:    tone = NppDarkMode::redTone;    break;
		case NppPrefCtrlResetDropdownGreen:  tone = NppDarkMode::greenTone;  break;
		case NppPrefCtrlResetDropdownBlue:   tone = NppDarkMode::blueTone;   break;
		case NppPrefCtrlResetDropdownPurple: tone = NppDarkMode::purpleTone; break;
		case NppPrefCtrlResetDropdownCyan:   tone = NppDarkMode::cyanTone;   break;
		case NppPrefCtrlResetDropdownOlive:  tone = NppDarkMode::oliveTone;  break;
		default: break;
	}
	[self resetCustomizedPaletteTo:NppDarkMode::getDarkModeDefaultColors(tone)];
}

- (void)resetCustomizedPaletteTo:(const NppDarkMode::Colors &)colors
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	nppGUI._darkmode._customColors = colors;
	NppDarkMode::changeCustomTheme(nppGUI._darkmode._customColors);

	// :2869-2872 — like the tone radios, a reset forces dark mode on.
	nppGUI._darkmode._isEnabled = YES;
	NppDarkMode::setDarkTone(nppGUI._darkmode._colorTone);

	[self enableCustomizedColorCtrls:YES];
	[self refreshCustomizedLabelColours];
	[self applyChangedWithForceRefresh:YES enableCustomizedColorCtrls:YES];
}

// WM_COMMAND/CPN_COLOURPICKED (cpp:2887-2965) — the picker's engine setter, the
// same value into the Customized palette's field, then the tone radios'
// epilogue (enable forced on, force refresh, pickers stay enabled).
- (void)colourPickedAtSlot:(NSUInteger)slotIndex
{
	if (slotIndex >= 12)
		return;

	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const COLORREF c = _pickers[slotIndex].colour;
	kDarkModeSlots[slotIndex].set(c);
	nppGUI._darkmode._customColors.*(kDarkModeSlots[slotIndex].field) = c;

	nppGUI._darkmode._isEnabled = YES;
	NppDarkMode::setDarkTone(nppGUI._darkmode._colorTone);
	[self refreshCustomizedLabelColours];
	[self applyChangedWithForceRefresh:YES enableCustomizedColorCtrls:YES];
}

// The WM_COMMAND epilogue (cpp:2967-2989) — when the pickers stayed disabled,
// every swatch is painted with the surface colour it sits on; then the engine
// refresh. The reference's grabFocus() "to make black mode title bar appear" is
// Tier-1 dropped: AppKit redraws the window frame when the appearance changes.
- (void)applyChangedWithForceRefresh:(BOOL)forceRefresh
         enableCustomizedColorCtrls:(BOOL)doEnable
{
	if (!doEnable)
	{
		// The reference reads the _darkmode._isEnabled FIELD here (cpp:2979), not
		// the engine latch: this runs before the refresh, so the two can disagree
		// and the field is the one that answers.
		const bool isEnabled = NppParameters::getInstance().getNppGUI()._darkmode._isEnabled;
		const COLORREF disabledColor = [NppColourPicker disabledColourForDarkMode:isEnabled];
		for (NSUInteger i = 0; i < 12; ++i)
		{
			_pickers[i].colour = disabledColor;
			[_pickers[i] setNeedsDisplay:YES];
		}
	}

	nppDarkModeRefresh(forceRefresh ? YES : NO);
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_NEWDOCUMENT (rc:257-281, NewDocumentSubDlg cpp:3664-3953)
// — Phase 52
// ---------------------------------------------------------------------------

// The other-codepage combo's list (preferenceDlg.cpp:86-132, verbatim — the
// 46 code pages in the reference's order, which the CBS_SORT combo re-sorts by
// title on every add).
static constexpr int nppNewDocEncodings[] {
	1250, 1251, 1252, 1253, 1254, 1255, 1256, 1257, 1258,
	28591, 28592, 28593, 28594, 28595, 28596, 28597, 28598, 28599,
	28603, 28604, 28605,
	437, 720, 737, 775, 850, 852, 855, 857, 858, 860, 861, 862, 863,
	865, 866, 869, 950, 936, 932, 949, 51949,
	874, 10007, 21866, 20866
};

@interface NppNewDocumentPreferencePage : NppPreferencePage
@end

@implementation NppNewDocumentPreferencePage {
	NSButton *_eolWindowsRadio;      // IDC_RADIO_F_WIN
	NSButton *_eolUnixRadio;         // IDC_RADIO_F_UNIX
	NSButton *_eolMacRadio;          // IDC_RADIO_F_MAC

	NSButton *_ansiRadio;            // IDC_RADIO_ANSI
	NSButton *_utf8NoBomRadio;       // IDC_RADIO_UTF8_NO_BOM
	NSButton *_utf8BomRadio;         // IDC_RADIO_UTF8
	NSButton *_utf16BigRadio;        // IDC_RADIO_UTF16BIG
	NSButton *_utf16LittleRadio;     // IDC_RADIO_UTF16SMALL
	NSButton *_otherCpRadio;         // IDC_RADIO_OTHERCP
	NSPopUpButton *_otherCpCombo;    // IDC_COMBO_OTHERCP
	NSButton *_openAnsiAsUtf8Check;  // IDC_CHECK_OPENANSIASUTF8

	NSPopUpButton *_defaultLangCombo;    // IDC_COMBO_DEFAULTLANG
	NSButton *_addNewDocCheck;           // IDC_CHECK_ADDNEWDOCONSTARTUP
	NSButton *_contentAsTabNameCheck;    // IDC_CHECK_USECONTENTASTABNAME
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// The page's own GROUPBOX "New Document" 15,8,424,174, then the two
		// nested ones.
		[self groupBoxAtX:15 y:8 w:424 h:174 title:@"New Document" centered:YES];

		// GROUPBOX "Format (Line ending)" 58,29,129,79 + the three radios at
		// 65,48/64/80. The rc's 70x10 width fits Windows' 8-pt dialog font; the
		// port's font needs 100 DLU for "Windows (CR LF)" — the documented font
		// metric deviation (the radios stay inside the group box).
		[self groupBoxAtX:58 y:29 w:129 h:79 title:@"Format (Line ending)" centered:YES];
		_eolWindowsRadio = [self radioAtX:65 y:48 w:100 h:10 title:@"Windows (CR LF)"
		                          action:@selector(eolRadioChanged:)];
		[self registerControl:_eolWindowsRadio forId:NppPrefCtrlRadioEolWindows];
		_eolUnixRadio = [self radioAtX:65 y:64 w:100 h:10 title:@"Unix (LF)"
		                    action:@selector(eolRadioChanged:)];
		[self registerControl:_eolUnixRadio forId:NppPrefCtrlRadioEolUnix];
		_eolMacRadio = [self radioAtX:65 y:80 w:100 h:10 title:@"Macintosh (CR)"
		                     action:@selector(eolRadioChanged:)];
		[self registerControl:_eolMacRadio forId:NppPrefCtrlRadioEolMac];

		// GROUPBOX "Encoding" 232,28,175,122. The rc's vertical order is the
		// one the page keeps: ANSI, UTF-8, [Apply to opened ANSI files],
		// UTF-8 with BOM, UTF-16 BE, UTF-16 LE, then the bare 10x10 radio with
		// the code-page combo next to it.
		[self groupBoxAtX:232 y:28 w:175 h:122 title:@"Encoding" centered:YES];
		_ansiRadio = [self radioAtX:242 y:39 w:150 h:10 title:@"ANSI"
		                   action:@selector(radioChanged:)];
		[self registerControl:_ansiRadio forId:NppPrefCtrlRadioAnsi];
		_utf8NoBomRadio = [self radioAtX:242 y:53 w:150 h:10 title:@"UTF-8"
		                        action:@selector(radioChanged:)];
		[self registerControl:_utf8NoBomRadio forId:NppPrefCtrlRadioUtf8NoBom];
		_openAnsiAsUtf8Check = [self checkAtX:252 y:65 w:150 h:10
		                                title:@"Apply to opened ANSI files"
		                               action:@selector(checkChanged:)];
		[self registerControl:_openAnsiAsUtf8Check forId:NppPrefCtrlCheckOpenAnsiAsUtf8];
		_utf8BomRadio = [self radioAtX:242 y:79 w:150 h:10 title:@"UTF-8 with BOM"
		                       action:@selector(radioChanged:)];
		[self registerControl:_utf8BomRadio forId:NppPrefCtrlRadioUtf8Bom];
		_utf16BigRadio = [self radioAtX:242 y:95 w:150 h:10 title:@"UTF-16 Big Endian with BOM"
		                         action:@selector(radioChanged:)];
		[self registerControl:_utf16BigRadio forId:NppPrefCtrlRadioUtf16Big];
		_utf16LittleRadio = [self radioAtX:242 y:111 w:150 h:10
		                           title:@"UTF-16 Little Endian with BOM"
		                         action:@selector(radioChanged:)];
		[self registerControl:_utf16LittleRadio forId:NppPrefCtrlRadioUtf16Little];
		_otherCpRadio = [self radioAtX:242 y:126 w:10 h:10 title:@""
		                    action:@selector(radioChanged:)];
		[self registerControl:_otherCpRadio forId:NppPrefCtrlRadioOtherCodepage];
		_otherCpCombo = [self dropDownAtX:257 y:125 w:100 action:@selector(comboChanged:)];
		[self registerControl:_otherCpCombo forId:NppPrefCtrlComboOtherCodepage];

		// RTEXT "Default language:" 16,124,77,8 + CBS_DROPDOWNLIST | CBS_SORT
		// combo 98,123,100,140.
		[self labelAtX:16 y:124 w:77 h:8 title:@"Default language:" rightAligned:YES];
		_defaultLangCombo = [self dropDownAtX:98 y:123 w:100 action:@selector(comboChanged:)];
		[self registerControl:_defaultLangCombo forId:NppPrefCtrlComboDefaultLang];

		// The two bottom checks: 23,152 and 23,165 (270x10).
		_addNewDocCheck = [self checkAtX:23 y:152 w:270 h:10
		                          title:@"Always open a new document in addition at startup"
		                         action:@selector(checkChanged:)];
		[self registerControl:_addNewDocCheck forId:NppPrefCtrlCheckAddNewDocStartup];
		_contentAsTabNameCheck = [self checkAtX:23 y:165 w:270 h:10
		                                 title:@"Use the first line of document as untitled tab name"
		                                action:@selector(checkChanged:)];
		[self registerControl:_contentAsTabNameCheck forId:NppPrefCtrlCheckContentAsTabName];
	}
	return self;
}

// makeOpenAnsiAsUtf8 (cpp:3664-3670) — the box is cleared when !doIt and its
// sensitivity is doIt && !isCurrentSystemCodepageUTF8(). On macOS that second
// term is always false (NppAppDefaults.h:250), so the box is permanently
// disabled here: the reference's own behaviour on a UTF-8 system code page.
- (void)makeOpenAnsiAsUtf8:(BOOL)doIt
{
	if (!doIt)
		_openAnsiAsUtf8Check.state = NSControlStateValueOff;
	_openAnsiAsUtf8Check.enabled = (doIt && !nppIsCurrentSystemCodepageUTF8()) ? YES : NO;
}

// WM_INITDIALOG (cpp:3680-3819).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	NewDocDefaultSettings &ndds = nppAppDefaults()._newDoc;

	// The format radio (:3682-3697). EolType::unknown is the reference's
	// assert(false) branch: ID2Check keeps its IDC_RADIO_F_WIN initialiser.
	NSButton *formatRadio = _eolWindowsRadio;
	switch (ndds._format)
	{
		case EolType::windows: formatRadio = _eolWindowsRadio; break;
		case EolType::macos:   formatRadio = _eolMacRadio; break;
		case EolType::unix:    formatRadio = _eolUnixRadio; break;
		default:               formatRadio = _eolWindowsRadio; break;
	}
	formatRadio.state = NSControlStateValueOn;

	// The encoding radio (:3699-3716). uni8Bit is the default branch, and the
	// reader's UTF-8-system rewrite makes it unreachable on macOS — the config
	// cannot say ANSI, so the radio stays unchecked here and disabled below.
	NSButton *encodingRadio = _ansiRadio;
	switch (ndds._unicodeMode)
	{
		case uni16BE:       encodingRadio = _utf16BigRadio; break;
		case uni16LE:       encodingRadio = _utf16LittleRadio; break;
		case uniUTF8:       encodingRadio = _utf8BomRadio; break;
		case uniUTF8_NoBOM: encodingRadio = _utf8NoBomRadio; break;
		default:            encodingRadio = _ansiRadio; break;
	}

	// The other-codepage combo (:3718-3743): CB_ADDSTRING of each encoding's
	// Encoding-menu title, CB_SETITEMDATA the code page, and the current
	// code page remembered. A code page outside the list (or -1) leaves the
	// combo disabled and the encoding radio as the switch chose it.
	[_otherCpCombo removeAllItems];
	EncodingMapper &em = EncodingMapper::getInstance();
	NSInteger selIndex = -1;
	for (size_t i = 0, encodingArraySize = sizeof(nppNewDocEncodings) / sizeof(int);
	     i < encodingArraySize; ++i)
	{
		const int encoding = nppNewDocEncodings[i];
		int cmdID = em.getIndexFromEncoding(encoding);
		if (cmdID == -1)
			continue;
		cmdID += IDM_FORMAT_ENCODE;
		NSString *title = [self.owner.dispatcher nameStrForCommand:cmdID];
		if (title.length == 0)
			continue;
		[_otherCpCombo addItemWithTitle:title];
		const NSInteger index = (NSInteger)_otherCpCombo.numberOfItems - 1;
		if (ndds._codepage == encoding)
			selIndex = index;
		[_otherCpCombo itemAtIndex:index].tag = encoding;
	}

	if (ndds._codepage == -1 || selIndex == -1)
	{
		_otherCpCombo.enabled = NO;
		// The reference never calls CB_SETCURSEL in this branch, so the disabled
		// CBS_DROPDOWNLIST shows blank and CB_GETCURSEL stays -1 — which is what
		// the other-codepage radio's CB_GETITEMDATA(-1) = CB_ERR then writes
		// back (:3889-3890). An NSPopUpButton selects item 0 on its own, so the
		// port has to deselect explicitly (selectItemAtIndex:-1).
		[_otherCpCombo selectItemAtIndex:-1];
	}
	else
	{
		encodingRadio = _otherCpRadio;
		[_otherCpCombo selectItemAtIndex:selIndex];
	}
	encodingRadio.state = NSControlStateValueOn;

	// "Apply to opened ANSI files" (:3746) — checked only for the UTF-8-no-BOM
	// choice that also carries the flag, then :3748-3754's sensitivity, whose
	// isCurrentSystemCodepageUTF8() branch also greys the ANSI radio out.
	_openAnsiAsUtf8Check.state = (encodingRadio == _utf8NoBomRadio && ndds._openAnsiAsUtf8)
	                                 ? NSControlStateValueOn : NSControlStateValueOff;
	const BOOL isEnableAnsiAsUTF = nppIsCurrentSystemCodepageUTF8()
	                                   ? NO
	                                   : (encodingRadio == _utf8NoBomRadio ? YES : NO);
	if (nppIsCurrentSystemCodepageUTF8())
		_ansiRadio.enabled = NO;
	_openAnsiAsUtf8Check.enabled = isEnableAnsiAsUTF;

	// The default-language combo (:3756-3817). CBS_SORT, so what the reference
	// *shows* is every entry sorted; the port adds them in the same order and
	// sorts the same way (a case-insensitive compare, the listbox rule).
	// CB_ADDSTRING's title, its CB_SETITEMDATA language, and — for the UDL rows
	// only — the same title again: the reference reads the UDL name back with
	// CB_GETLBTEXT (cpp:3800-3805, :3925-3929), so the row's own text is the
	// value that has to survive.
	NSMutableArray<NSString *> *titles = [NSMutableArray array];
	NSMutableArray<NSNumber *> *langs = [NSMutableArray array];

	for (int i = L_TEXT + 1; i < L_EXTERNAL; ++i)   // Skip L_TEXT (L_END == L_EXTERNAL)
	{
		const LangType lt = static_cast<LangType>(i);
		if (lt == L_USER || lt == L_JS_EMBEDDED)
			continue;
		const NSInteger cmdID = [self.owner.dispatcher commandIdForLangType:lt];
		if (cmdID == -1)
			continue;
		NSString *title = [self.owner.dispatcher nameStrForCommand:cmdID];
		if (title.length == 0)
			continue;
		[titles addObject:title];
		[langs addObject:@(lt)];
	}

	// The UDL entries (:3773-3783) — every one carries LangType L_USER.
	for (int u = 0; u < nppParam.getNbUserLang(); ++u)
	{
		const UserLangContainer *ulc = nppParam.getULCFromIndex(u);
		[titles addObject:[NSString stringWithUTF8String:wstring2string(ulc->getName()).c_str()]];
		[langs addObject:@(L_USER)];
	}

	// The sort CB_SORT applies to the whole list as it is built.
	NSMutableArray<NSNumber *> *order = [NSMutableArray array];
	for (NSUInteger i = 0; i < titles.count; ++i)
		[order addObject:@(i)];
	[order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
		const NSComparisonResult cmp = [titles[a.unsignedIntegerValue]
			compare:titles[b.unsignedIntegerValue] options:NSCaseInsensitiveSearch];
		return cmp != NSOrderedSame ? cmp
		                            : ([a compare:b] == NSOrderedAscending
		                               ? NSOrderedAscending : NSOrderedDescending);
	}];

	[_defaultLangCombo removeAllItems];
	NSMutableArray<NSString *> *sortedTitles = [NSMutableArray array];
	for (NSNumber *o in order)
		[sortedTitles addObject:titles[o.unsignedIntegerValue]];
	[_defaultLangCombo addItemsWithTitles:sortedTitles];
	for (NSInteger row = 0; row < (NSInteger)order.count; ++row)
		[_defaultLangCombo itemAtIndex:row].tag = langs[order[(NSUInteger)row].unsignedIntegerValue].intValue;

	// "Insert L_TEXT to the 1st position" (:3785-3788). CB_INSERTSTRING on a
	// CBS_SORT combo is positional — the item stays at 0.
	const NSInteger normalTextCmdID = [self.owner.dispatcher commandIdForLangType:L_TEXT];
	NSString *normalTextTitle = [self.owner.dispatcher nameStrForCommand:normalTextCmdID];
	[_defaultLangCombo insertItemWithTitle:(normalTextTitle ?: @"") atIndex:0];
	[_defaultLangCombo itemAtIndex:0].tag = L_TEXT;

	// Set chosen language (:3790-3810): the first row whose item data is the
	// stored language, and for L_USER the UDL name has to match too. j running
	// off the end is the reference's CB_SETCURSEL with an out-of-range index:
	// nothing is selected.
	NSString *storedUdl = [NSString stringWithUTF8String:wstring2string(ndds._udl).c_str()];
	NSInteger chosenRow = -1;
	for (NSInteger j = 0; j < (NSInteger)_defaultLangCombo.numberOfItems; ++j)
	{
		NSMenuItem *item = [_defaultLangCombo itemAtIndex:j];
		const LangType l = static_cast<LangType>(item.tag);
		if (ndds._lang != l)
			continue;
		if (l == L_USER && ![item.title isEqualToString:storedUdl])
			continue;
		chosenRow = j;
		break;
	}
	[_defaultLangCombo selectItemAtIndex:chosenRow];   // -1 selects nothing

	_addNewDocCheck.state = ndds._addNewDocumentOnStartup ? NSControlStateValueOn
	                                                      : NSControlStateValueOff;
	_contentAsTabNameCheck.state = ndds._useContentAsTabName ? NSControlStateValueOn
	                                                         : NSControlStateValueOff;
}

// WM_COMMAND (cpp:3841-3917). None of these posts a main-window message: the
// settings are read when the next document is created. The EOL trio and the
// encoding sextet are the rc's two WS_GROUPs — two actions keep AppKit's
// superview+action radio grouping from merging them into one group.
- (void)eolRadioChanged:(NSButton *)sender
{
	[self radioChanged:sender];
}

- (void)radioChanged:(NSButton *)sender
{
	NewDocDefaultSettings &ndds = nppAppDefaults()._newDoc;
	const NSInteger cid = [self controlIdForView:sender];

	switch (cid)
	{
		// The four "not UTF-8-no-BOM" encodings (:3843-3877) all clear the
		// openAnsiAsUtf8 flag through makeOpenAnsiAsUtf8(false) and reset the
		// code page, which also disables the combo.
		case NppPrefCtrlRadioUtf16Big:
			ndds._unicodeMode = uni16BE;
			ndds._openAnsiAsUtf8 = false;
			[self makeOpenAnsiAsUtf8:NO];
			ndds._codepage = -1;
			_otherCpCombo.enabled = NO;
			break;
		case NppPrefCtrlRadioUtf16Little:
			ndds._unicodeMode = uni16LE;
			ndds._openAnsiAsUtf8 = false;
			[self makeOpenAnsiAsUtf8:NO];
			ndds._codepage = -1;
			_otherCpCombo.enabled = NO;
			break;
		case NppPrefCtrlRadioUtf8Bom:
			ndds._unicodeMode = uniUTF8;
			ndds._openAnsiAsUtf8 = false;
			[self makeOpenAnsiAsUtf8:NO];
			ndds._codepage = -1;
			_otherCpCombo.enabled = NO;
			break;
		case NppPrefCtrlRadioUtf8NoBom:
			// :3866-3870 — the only branch that *enables* the flag (and on
			// macOS makeOpenAnsiAsUtf8(true) still leaves the box disabled).
			ndds._unicodeMode = uniUTF8_NoBOM;
			[self makeOpenAnsiAsUtf8:YES];
			ndds._codepage = -1;
			_otherCpCombo.enabled = NO;
			break;
		case NppPrefCtrlRadioAnsi:
			// :3871-3876 — the radio the UTF-8 system greys out.
			ndds._unicodeMode = uni8Bit;
			ndds._openAnsiAsUtf8 = false;
			[self makeOpenAnsiAsUtf8:NO];
			ndds._codepage = -1;
			_otherCpCombo.enabled = NO;
			break;

		case NppPrefCtrlRadioOtherCodepage:
		{
			// :3885-3894 — enable the combo and take its current selection as
			// the code page.
			ndds._openAnsiAsUtf8 = false;
			[self makeOpenAnsiAsUtf8:NO];
			_otherCpCombo.enabled = YES;
			const NSInteger index = _otherCpCombo.indexOfSelectedItem;
			ndds._codepage = index >= 0 ? (int)[_otherCpCombo itemAtIndex:index].tag : -1;
			break;
		}

		case NppPrefCtrlRadioEolMac:    ndds._format = EolType::macos; break;
		case NppPrefCtrlRadioEolUnix:   ndds._format = EolType::unix; break;
		case NppPrefCtrlRadioEolWindows: ndds._format = EolType::windows; break;

		default:
			break;
	}
}

- (void)checkChanged:(NSButton *)sender
{
	NewDocDefaultSettings &ndds = nppAppDefaults()._newDoc;
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckOpenAnsiAsUtf8:
			ndds._openAnsiAsUtf8 = isChecked;   // cpp:3879-3882
			break;
		case NppPrefCtrlCheckAddNewDocStartup:
			ndds._addNewDocumentOnStartup = isChecked;   // cpp:3901-3905
			break;
		case NppPrefCtrlCheckContentAsTabName:
			ndds._useContentAsTabName = isChecked;       // cpp:3907-3911
			break;
		default:
			break;
	}
}

// CBN_SELCHANGE (cpp:3914-3947).
- (void)comboChanged:(NSPopUpButton *)sender
{
	NewDocDefaultSettings &ndds = nppAppDefaults()._newDoc;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlComboDefaultLang:
		{
			const NSInteger index = sender.indexOfSelectedItem;
			if (index < 0)
				return;
			NSMenuItem *item = [sender itemAtIndex:index];
			ndds._lang = static_cast<LangType>(item.tag);
			if (ndds._lang == L_USER)
				ndds._udl = string2wstring(std::string([item.title UTF8String]));
			else
				ndds._udl = L"";
			break;
		}

		case NppPrefCtrlComboOtherCodepage:
		{
			const NSInteger index = sender.indexOfSelectedItem;
			if (index < 0)
				return;
			ndds._codepage = (int)[sender itemAtIndex:index].tag;
			break;
		}

		default:
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_DEFAULTDIRECTORY (preference.rc:282-295,
// DefaultDirectorySubDlg cpp:3955-4070) — Phase 56.
//
// The page owns NppGUI::_openSaveDir, _defaultDir (+ its environment-expanded
// twin) and the folder-dropped-opens-files flag, and it is the only page that
// reaches the *working directory*: both the "Follow current document" and the
// "Always on" radios send NPPM_INTERNAL_REFRESHWORKDIR, whose handler
// (NppBigSwitch.cpp:4094-4101) re-derives NppParameters::_currentDirectory from
// the active document through Notepad_plus::setWorkingDir's policy.
// ---------------------------------------------------------------------------

@interface NppDefaultDirectoryPreferencePage : NppPreferencePage
@end

@implementation NppDefaultDirectoryPreferencePage {
	NSButton *_followCurrentRadio;   // IDC_OPENSAVEDIR_FOLLOWCURRENT_RADIO
	NSButton *_rememberLastRadio;    // IDC_OPENSAVEDIR_REMEMBERLAST_RADIO
	NSButton *_alwaysOnRadio;        // IDC_OPENSAVEDIR_ALWAYSON_RADIO
	NSTextField *_alwaysOnEdit;      // IDC_OPENSAVEDIR_ALWAYSON_EDIT
	NSButton *_browseButton;         // IDD_OPENSAVEDIR_ALWAYSON_BROWSE_BUTTON
	NSButton *_dropFolderCheck;      // IDC_OPENSAVEDIR_CHECK_DROPFOLDEROPENFILES
	// The WM_INITDIALOG WM_SETTEXT guard: the reference enables the edit before
	// it fills it (:3986 "has to precede the next WM_SETTEXT call (for fixing
	// the consequent EN_CHANGE notification)") so the initial text never reads
	// as a user edit. AppKit's setStringValue: sends no notification either,
	// but the gate is kept because the reference's EN_CHANGE branch tests
	// IsWindowEnabled (cpp:4013) — the same condition, from the other side.
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Default Open/Save file Directory" 110,29,232,101 (BS_CENTER).
		[self groupBoxAtX:110 y:29 w:232 h:101 title:@"Default Open/Save file Directory"
		         centered:YES];

		// The three radios. The third is the rc's bare 11x10 one — the label is
		// the edit beside it, exactly like the New Document page's "other code
		// page" radio.
		_followCurrentRadio = [self radioAtX:118 y:60 w:200 h:10 title:@"Follow current document"
		                             action:@selector(radioChanged:)];
		[self registerControl:_followCurrentRadio forId:NppPrefCtrlOpenSaveDirFollowCurrent];
		_rememberLastRadio = [self radioAtX:118 y:75 w:217 h:10 title:@"Remember last used directory"
		                            action:@selector(radioChanged:)];
		[self registerControl:_rememberLastRadio forId:NppPrefCtrlOpenSaveDirRememberLast];
		_alwaysOnRadio = [self radioAtX:118 y:90 w:11 h:10 title:@""
		                         action:@selector(radioChanged:)];
		[self registerControl:_alwaysOnRadio forId:NppPrefCtrlOpenSaveDirAlwaysOn];

		// EDITTEXT 134,89,179,12 + the "..." PUSHBUTTON 320,88,16,14.
		_alwaysOnEdit = [self editAtX:134 y:89 w:179 h:12];
		[self registerControl:_alwaysOnEdit forId:NppPrefCtrlOpenSaveDirAlwaysOnEdit];
		_browseButton = [self pushAtX:320 y:88 w:16 h:14 title:@"..."
		                       action:@selector(browseClicked:)];
		[self registerControl:_browseButton forId:NppPrefCtrlOpenSaveDirBrowseButton];

		// The bottom checkbox 110,145,342,10 — the one control outside the box.
		_dropFolderCheck = [self checkAtX:110 y:145 w:342 h:10
		                            title:@"Open all files of folder instead of launching Folder as Workspace on folder dropping"
		                           action:@selector(checkChanged:)];
		[self registerControl:_dropFolderCheck forId:NppPrefCtrlCheckDropFolderOpenFiles];
	}
	return self;
}

// WM_INITDIALOG (cpp:3961-3992).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	NSButton *radio = _followCurrentRadio;
	BOOL shouldActivate = NO;
	switch (nppGUI._openSaveDir)
	{
		case dir_last:
			radio = _rememberLastRadio;
			shouldActivate = NO;
			break;
		case dir_userDef:
			radio = _alwaysOnRadio;
			shouldActivate = YES;
			break;
		default:
			radio = _followCurrentRadio;
			shouldActivate = NO;
			break;
	}
	radio.state = NSControlStateValueOn;
	_alwaysOnEdit.enabled = shouldActivate ? YES : NO;
	_browseButton.enabled = shouldActivate ? YES : NO;
	_alwaysOnEdit.stringValue = NppNSStringFromW(nppGUI._defaultDir);

	// The flag lives in NppAppDefaults here, not NppGUI (see the field note in
	// Parameters.cpp's MISC reader).
	_dropFolderCheck.state = nppAppDefaults()._isFolderDroppedOpenFiles
		? NSControlStateValueOn : NSControlStateValueOff;
}

// EN_CHANGE on the edit (cpp:4011-4027). The reference's IsWindowEnabled guard
// is the "changed by user (and not by the WM_INITDIALOG WM_SETTEXT)" test.
- (void)textChanged:(NSTextField *)field
{
	if (field != _alwaysOnEdit || !_alwaysOnEdit.enabled)
		return;

	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const std::wstring inputDir = NppWStringFromNSString(_alwaysOnEdit.stringValue);
	const size_t n = inputDir.size() < 260 ? inputDir.size() : 259;
	std::wcsncpy(nppGUI._defaultDir, inputDir.c_str(), n);
	nppGUI._defaultDir[n] = L'\0';
	// wcscpy_s + ExpandEnvironmentStrings (cpp:4021-4023). The 260-char ceiling
	// and the truncation are the reference's; ~ / $NAME is the port's Tier-3
	// expansion form (NppCommon.h).
	const std::wstring expanded = nppExpandEnvironmentStringsW(nppGUI._defaultDir);
	const size_t ne = expanded.size() < 260 ? expanded.size() : 259;
	std::wcsncpy(nppGUI._defaultDirExp, expanded.c_str(), ne);
	nppGUI._defaultDirExp[ne] = L'\0';

	// setWorkingDir(_defaultDirExp) — the reference's NppParameters::setWorking-
	// Dir, which the port has verbatim; the open/save dialogs read the result.
	NppParameters::getInstance().setWorkingDir(nppGUI._defaultDirExp);
}

// WM_COMMAND on the three radios (cpp:4031-4050).
- (void)radioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const NSInteger cid = [self controlIdForView:sender];

	switch (cid)
	{
		case NppPrefCtrlOpenSaveDirFollowCurrent:
			nppGUI._openSaveDir = dir_followCurrent;
			// NPPM_INTERNAL_REFRESHWORKDIR (NppBigSwitch.cpp:4094).
			if (self.owner.workingDirRefreshHandler)
				self.owner.workingDirRefreshHandler();
			_alwaysOnEdit.enabled = NO;
			_browseButton.enabled = NO;
			break;

		case NppPrefCtrlOpenSaveDirRememberLast:
			// No refresh: dir_last makes the working directory irrelevant
			// (CustomFileDialog.cpp:988 uses _lastUsedDir instead).
			nppGUI._openSaveDir = dir_last;
			_alwaysOnEdit.enabled = NO;
			_browseButton.enabled = NO;
			break;

		case NppPrefCtrlOpenSaveDirAlwaysOn:
			nppGUI._openSaveDir = dir_userDef;
			if (self.owner.workingDirRefreshHandler)
				self.owner.workingDirRefreshHandler();
			_alwaysOnEdit.enabled = YES;
			_browseButton.enabled = YES;
			break;

		default:
			break;
	}
}

// folderBrowser(_hSelf, title, IDC_OPENSAVEDIR_ALWAYSON_EDIT) (cpp:4056-4060).
// Tier-3: the Win32 folder browser becomes the dispatcher's NSOpenPanel
// directory chooser, and the chosen path goes through the same EN_CHANGE body
// the typed path does — which is why the reference's WM_SETTEXT would have
// fired it too, except that it is a direct control write; the port calls the
// shared write helper so the two paths stay identical.
- (void)browseClicked:(NSButton *)sender
{
	(void)sender;
	NppCommandDispatcher *disp = self.owner.dispatcher;
	if (!disp)
		return;

	const std::wstring chosen = [disp folderBrowserWithTitle:
		@"Select a folder as default directory"];   // "default-open-save-select-folder"
	if (chosen.empty())
		return;

	_alwaysOnEdit.stringValue = NppNSStringFromW(chosen);
	[self textChanged:_alwaysOnEdit];
}

- (void)checkChanged:(NSButton *)sender
{
	if ([self controlIdForView:sender] == NppPrefCtrlCheckDropFolderOpenFiles)
	{
		// cpp:4066-4069 — the flag only, no message.
		nppAppDefaults()._isFolderDroppedOpenFiles = sender.state == NSControlStateValueOn;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_RECENTFILESHISTORY (preference.rc:296-315,
// RecentFilesHistorySubDlg cpp:4072-4321) — Phase 56.
//
// The page owns the History chapter's four settings: NppParameters::_nbMax-
// RecentFile, _putRecentFileInSubMenu and _recentFileCustomLength, plus the
// inverted NppGUI::_checkHistoryFiles flag. All four write straight into
// NppParameters (the reference has no Apply button) and the two that the File
// menu renders send their NPPM_INTERNAL_* message so the live menu follows.
// ---------------------------------------------------------------------------

@interface NppRecentFilesHistoryPreferencePage : NppPreferencePage
@end

@implementation NppRecentFilesHistoryPreferencePage {
	NSButton *_dontCheckCheck;        // IDC_CHECK_DONTCHECKHISTORY
	NSTextField *_maxNbFileEdit;      // IDC_EDIT_MAXNBFILEVAL
	NSButton *_inSubmenuCheck;        // IDC_CHECK_INSUBMENU
	NSButton *_onlyFileNameRadio;     // IDC_RADIO_ONLYFILENAME
	NSButton *_fullPathRadio;         // IDC_RADIO_FULLFILENAMEPATH
	NSButton *_customizeRadio;        // IDC_RADIO_CUSTOMIZELENTH
	NSTextField *_customizeLenEdit;   // IDC_EDIT_CUSTOMIZELENGTHVAL
	NSTextField *_customizeLenRange;  // IDC_CUSTOMIZELENGTH_RANGE_STATIC
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Recent Files History" 94,25,270,125.
		[self groupBoxAtX:94 y:25 w:270 h:125 title:@"Recent Files History" centered:YES];

		_dontCheckCheck = [self checkAtX:100 y:38 w:140 h:10 title:@"Don't check at launch time"
		                          action:@selector(checkChanged:)];
		[self registerControl:_dontCheckCheck forId:NppPrefCtrlCheckDontCheckHistory];

		// RTEXT 98,52,112,8 + the ES_CENTER|ES_NUMBER edit 214,51,14,12 + the
		// "(0 – 30)" note 234,52,90,8. The en dash is the rc's own character.
		[self labelAtX:98 y:52 w:112 h:8 title:@"Max. number of entries:" rightAligned:YES];
		_maxNbFileEdit = [self editAtX:214 y:51 w:14 h:12];
		_maxNbFileEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_maxNbFileEdit forId:NppPrefCtrlEditMaxNbFileVal];
		[self labelAtX:234 y:52 w:90 h:8 title:@"(0 – 30)" rightAligned:NO];

		// GROUPBOX "Display" 100,70,258,74 + its four controls.
		[self groupBoxAtX:100 y:70 w:258 h:74 title:@"Display" centered:YES];
		_inSubmenuCheck = [self checkAtX:106 y:83 w:79 h:10 title:@"In Submenu"
		                          action:@selector(checkChanged:)];
		[self registerControl:_inSubmenuCheck forId:NppPrefCtrlCheckInSubmenu];
		_onlyFileNameRadio = [self radioAtX:106 y:98 w:170 h:10 title:@"Only File Name"
		                             action:@selector(displayRadioChanged:)];
		[self registerControl:_onlyFileNameRadio forId:NppPrefCtrlRadioOnlyFileName];
		_fullPathRadio = [self radioAtX:106 y:113 w:170 h:10 title:@"Full File Name Path"
		                          action:@selector(displayRadioChanged:)];
		[self registerControl:_fullPathRadio forId:NppPrefCtrlRadioFullFileNamePath];
		_customizeRadio = [self radioAtX:106 y:128 w:120 h:10 title:@"Customize Maximum Length:"
		                           action:@selector(displayRadioChanged:)];
		[self registerControl:_customizeRadio forId:NppPrefCtrlRadioCustomizeLength];
		_customizeLenEdit = [self editAtX:230 y:127 w:20 h:12];
		_customizeLenEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_customizeLenEdit forId:NppPrefCtrlEditCustomizeLengthVal];
		// The "(1 – 259)" note is the one static on this page whose ink follows
		// the Customize radio (WM_CTLCOLORSTATIC, cpp:4131-4137) — the reference
		// recolours it instead of greying the control, so it needs a handle.
		_customizeLenRange = [self labelAtX:256 y:129 w:95 h:8 title:@"(1 – 259)"
		                       rightAligned:NO];
		[self registerControl:_customizeLenRange forId:NppPrefCtrlCustomizeLengthRangeLabel];
	}
	return self;
}

// setCustomLen (cpp:4072-4076) — the value plus the EnableWindow(val > 0) gate.
- (void)setCustomLen:(NSInteger)val
{
	_customizeLenEdit.integerValue = val;
	_customizeLenEdit.enabled = (val > 0) ? YES : NO;
	// redrawDlgItem(IDC_CUSTOMIZELENGTH_RANGE_STATIC) at the three call sites
	// re-runs WM_CTLCOLORSTATIC, i.e. re-derives the ink from the radio.
	[self refreshCustomizeLenRangeInk];
}

// onCtlColorDlgStaticText(hdc, isCheckedOrNot(IDC_RADIO_CUSTOMIZELENTH)) —
// enabled ink vs the palette's disabled ink.
- (void)refreshCustomizeLenRangeInk
{
	const BOOL on = _customizeRadio.state == NSControlStateValueOn;
	((NSTextFieldCell *)_customizeLenRange.cell).textColor =
		on ? DialogTextColor() : DialogDisabledTextColor();
	[_customizeLenRange setNeedsDisplay:YES];
}

// WM_INITDIALOG (cpp:4082-4109).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	_maxNbFileEdit.integerValue = (NSInteger)nppParam.getNbMaxRecentFile();
	// The inverted flag.
	_dontCheckCheck.state = nppGUI._checkHistoryFiles
		? NSControlStateValueOff : NSControlStateValueOn;
	_inSubmenuCheck.state = nppParam.putRecentFileInSubMenu()
		? NSControlStateValueOn : NSControlStateValueOff;

	const int customLength = nppParam.getRecentFileCustomLength();
	NSButton *radio = _customizeRadio;
	int length = customLength;
	if (customLength == RECENTFILES_SHOWONLYFILENAME)
	{
		radio = _onlyFileNameRadio;
		length = 0;
	}
	else if (customLength == RECENTFILES_SHOWFULLPATH || customLength < 0)
	{
		radio = _fullPathRadio;
		length = 0;
	}
	radio.state = NSControlStateValueOn;
	[self setCustomLen:length];
}

// IDC_EDIT_MAXNBFILEVAL EN_KILLFOCUS (cpp:4160-4195).
- (void)maxNbFileEditEnded
{
	NppParameters &nppParam = NppParameters::getInstance();

	// GetDlgItemText with a 3-wchar buffer: at most 2 characters survive.
	NSString *text = _maxNbFileEdit.stringValue;
	if (text.length > 2)
		text = [text substringToIndex:2];

	if (text.length == 0)
	{
		_maxNbFileEdit.integerValue = (NSInteger)nppParam.getNbMaxRecentFile();
		return;
	}

	const NSUInteger nbMaxFile = (NSUInteger)_maxNbFileEdit.integerValue;
	if (nbMaxFile == nppParam.getNbMaxRecentFile())
		return;

	NSUInteger clamped = nbMaxFile;
	if (clamped > (NSUInteger)NB_MAX_LRF_FILE)
	{
		_maxNbFileEdit.integerValue = NB_MAX_LRF_FILE;
		clamped = NB_MAX_LRF_FILE;
	}

	nppParam.setNbMaxRecentFile((UINT)clamped);
	// NPPM_INTERNAL_SETTING_HISTORY_SIZE (:3885) — the list's own capacity.
	if (self.owner.historySizeHandler)
		self.owner.historySizeHandler();
}

// IDC_EDIT_CUSTOMIZELENGTHVAL EN_KILLFOCUS (cpp:4211-4256), gated on the
// Customize radio the way the reference gates the whole case.
- (void)customizeLenEditEnded
{
	if (_customizeRadio.state != NSControlStateValueOn)
		return;

	NppParameters &nppParam = NppParameters::getInstance();

	// The 4-wchar buffer: at most 3 characters.
	NSString *text = _customizeLenEdit.stringValue;
	if (text.length > 3)
		text = [text substringToIndex:3];

	if (text.length == 0)
	{
		_customizeLenEdit.integerValue = (NSInteger)nppParam.getRecentFileCustomLength();
		return;
	}

	const NSUInteger size = (NSUInteger)_customizeLenEdit.integerValue;
	if (size == (NSUInteger)nppParam.getRecentFileCustomLength())
		return;

	bool change = false;
	NSUInteger newSize = size;
	if (newSize == 0)
	{
		newSize = NB_DEFAULT_LRF_CUSTOMLENGTH;
		change = true;
	}
	else if (newSize > (NSUInteger)NB_MAX_LRF_CUSTOMLENGTH)
	{
		newSize = NB_MAX_LRF_CUSTOMLENGTH;
		change = true;
	}
	if (change)
		_customizeLenEdit.integerValue = (NSInteger)newSize;

	nppParam.setRecentFileCustomLength((int)newSize);
	if (self.owner.recentFileListUpdateHandler)
		self.owner.recentFileListUpdateHandler();
}

// The two edits' EN_KILLFOCUS dispatch.
- (void)controlTextDidEndEditing:(NSNotification *)notification
{
	const NSInteger cid = [self controlIdForView:notification.object];
	if (cid == NppPrefCtrlEditMaxNbFileVal)
		[self maxNbFileEditEnded];
	else if (cid == NppPrefCtrlEditCustomizeLengthVal)
		[self customizeLenEditEnded];
}

// IDC_CHECK_DONTCHECKHISTORY / IDC_CHECK_INSUBMENU (cpp:4262-4271).
- (void)checkChanged:(NSButton *)sender
{
	NppParameters &nppParam = NppParameters::getInstance();
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckDontCheckHistory:
			// The inversion, verbatim.
			nppParam.getNppGUI()._checkHistoryFiles =
				(sender.state != NSControlStateValueOn);
			break;

		case NppPrefCtrlCheckInSubmenu:
			nppParam.setPutRecentFileInSubMenu(sender.state == NSControlStateValueOn);
			// NPPM_INTERNAL_RECENTFILELIST_SWITCH (:3963) — switchMode + update-
			// Menu. The port's switchMode flips the model flag and the File
			// menu rebuilds its MRU region on the next open.
			if (self.owner.recentFileListSwitchHandler)
				self.owner.recentFileListSwitchHandler();
			break;

		default:
			break;
	}
}

// The three display radios (cpp:4274-4312).
- (void)displayRadioChanged:(NSButton *)sender
{
	NppParameters &nppParam = NppParameters::getInstance();

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioOnlyFileName:
			[self setCustomLen:0];
			nppParam.setRecentFileCustomLength(0);
			if (self.owner.recentFileListUpdateHandler)
				self.owner.recentFileListUpdateHandler();
			break;

		case NppPrefCtrlRadioFullFileNamePath:
			[self setCustomLen:0];
			nppParam.setRecentFileCustomLength(-1);
			if (self.owner.recentFileListUpdateHandler)
				self.owner.recentFileListUpdateHandler();
			break;

		case NppPrefCtrlRadioCustomizeLength:
			// The reference reads the *stored* length, so arriving here from
			// "Full File Name Path" (-1) or "Only File Name" (0) promotes the
			// default; switching between two customize values leaves it alone.
			if (nppParam.getRecentFileCustomLength() <= 0)
			{
				[self setCustomLen:NB_DEFAULT_LRF_CUSTOMLENGTH];
				nppParam.setRecentFileCustomLength(NB_DEFAULT_LRF_CUSTOMLENGTH);
				if (self.owner.recentFileListUpdateHandler)
					self.owner.recentFileListUpdateHandler();
			}
			// redrawDlgItem(IDC_CUSTOMIZELENGTH_RANGE_STATIC) happens even when
			// the value did not change — setCustomLen: above only runs in the
			// promote branch, so the ink refresh is its own call here.
			[self refreshCustomizeLenRangeInk];
			break;

		default:
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_LANGUAGE (preference.rc:316-330, LanguageSubDlg
// cpp:4702-5047) — Phase 56.
//
// The two lists move languages between "available" (the page's own _langList)
// and "disabled" (NppGUI::_excludedLangList, the config.xml langsExcluded
// chapter's live form). The reference reaches into the real menu with
// DeleteMenu/InsertMenu; the port's Language menu is built on demand from the
// model, so the page writes _excludedLangList and drops the cached menu — the
// next build filters the excluded types out (Tier-2, docs/PLATFORM_MAPPING.md).
//
// The "Make language menu compact" checkbox keeps the reference's next-launch
// semantics: the menu layout is decided once, at boot, from the launch
// snapshot in NppCommandDispatcher (see _langMenuCompactAtLaunch), which is why
// the page answers with the "This option will be changed on the next launch."
// message box.
// ---------------------------------------------------------------------------

@interface NppLanguagePreferencePage : NppPreferencePage <NppPageListBoxDelegate>
@end

@implementation NppLanguagePreferencePage {
	NppPageListBox *_enabledList;    // IDC_LIST_ENABLEDLANG
	NppPageListBox *_disabledList;   // IDC_LIST_DISABLEDLANG
	NSButton *_removeButton;         // IDC_BUTTON_REMOVE
	NSButton *_restoreButton;        // IDC_BUTTON_RESTORE
	NSButton *_compactCheck;         // IDC_CHECK_LANGMENUCOMPACT
	NSButton *_backslashCheck;       // IDC_CHECK_BACKSLASHISESCAPECHARACTERFORSQL
	// LanguageSubDlg::_langList (h:207) — the page's own copy of the enabled
	// items, sorted once at WM_INITDIALOG and edited by the two buttons.
	std::vector<LangMenuItem> _langList;
	// The reload latch: the LB_* helpers below mutate the NSTableView, and
	// AppKit's reloadData posts a selection notification on its own.
	BOOL _moving;
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Language Menu" 120,0,220,181.
		[self groupBoxAtX:120 y:0 w:220 h:181 title:@"Language Menu" centered:YES];

		_compactCheck = [self checkAtX:134 y:14 w:174 h:10 title:@"Make language menu compact"
		                        action:@selector(checkChanged:)];
		[self registerControl:_compactCheck forId:NppPrefCtrlCheckLangMenuCompact];

		// CTEXT "Available items" 138,31,72,8 + LISTBOX 133,44,78,120.
		[self labelAtX:138 y:31 w:72 h:8 title:@"Available items" rightAligned:NO];
		_enabledList = [self listAtX:133 y:44 w:78 h:120];
		[self registerControl:_enabledList forId:NppPrefCtrlListEnabledLang];

		// The two 25x14 movers between the lists, at 218,76 and 218,107.
		_removeButton = [self pushAtX:218 y:76 w:25 h:14 title:@"->"
		                       action:@selector(moveButtonClicked:)];
		[self registerControl:_removeButton forId:NppPrefCtrlButtonRemove];
		_restoreButton = [self pushAtX:218 y:107 w:25 h:14 title:@"<-"
		                        action:@selector(moveButtonClicked:)];
		[self registerControl:_restoreButton forId:NppPrefCtrlButtonRestore];

		// CTEXT "Disabled items" 253,31,72,8 + LISTBOX 250,44,78,120.
		[self labelAtX:253 y:31 w:72 h:8 title:@"Disabled items" rightAligned:NO];
		_disabledList = [self listAtX:250 y:44 w:78 h:120];
		[self registerControl:_disabledList forId:NppPrefCtrlListDisabledLang];

		// The checkbox below the box, at 123,184,217,10.
		_backslashCheck = [self checkAtX:123 y:184 w:217 h:10
		                          title:@"Treat backslash as escape character for SQL"
		                         action:@selector(checkChanged:)];
		[self registerControl:_backslashCheck forId:NppPrefCtrlCheckBackslashIsEscape];

		_enabledList.listDelegate = self;
		_disabledList.listDelegate = self;
	}
	return self;
}

// WM_INITDIALOG (cpp:4712-4749).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();
	NppCommandDispatcher *disp = self.owner.dispatcher;

	// LB_RESETCONTENT (implicit in the reference's fresh dialog, explicit here
	// because the port builds its pages once): both lists are refilled from
	// scratch on every WM_INITDIALOG.
	[_enabledList resetContent];
	[_disabledList resetContent];

	// The page's _langList: every language id from L_TEXT to L_END (the port's
	// L_END is L_EXTERNAL — no external lexers), skipping L_USER and the
	// L_JS_EMBEDDED internal id, keeping only the ones with a command id and a
	// non-empty menu string (getNameStrFromCmd).
	_langList.clear();
	for (int i = L_TEXT; i < L_EXTERNAL; ++i)
	{
		const LangType lt = static_cast<LangType>(i);
		if (lt != L_USER && lt != L_JS_EMBEDDED)
		{
			const NSInteger cmdID = [disp commandIdForLangType:lt];
			if (cmdID != -1)
			{
				NSString *str = [disp nameStrForCommand:cmdID];
				if (str.length > 0)
					_langList.emplace_back(lt, (int)cmdID, NppWStringFromNSString(str));
			}
		}
	}

	std::sort(_langList.begin(), _langList.end());
	for (const LangMenuItem &lmi : _langList)
		[_enabledList addString:NppNSStringFromW(lmi._langName)];

	std::sort(nppGUI._excludedLangList.begin(), nppGUI._excludedLangList.end());
	for (const LangMenuItem &lmi : nppGUI._excludedLangList)
		[_disabledList addString:NppNSStringFromW(lmi._langName)];

	_compactCheck.state = nppGUI._isLangMenuCompact
		? NSControlStateValueOn : NSControlStateValueOff;
	_removeButton.enabled = NO;
	_restoreButton.enabled = NO;
	_backslashCheck.state = nppGUI._backSlashIsEscapeCharacterForSql
		? NSControlStateValueOn : NSControlStateValueOff;
}

// LBN_SELCHANGE (cpp:4784-4812) — enable the mover for the list that gained a
// selection, clear the other list's current item and disable its mover.
- (void)pageListBox:(NppPageListBox *)box selectionChanged:(NSInteger)i
{
	if (_moving)
		return;
	if (i < 0)
		return;

	if (box == _enabledList)
	{
		_removeButton.enabled = YES;
		[_disabledList setCurSel:-1];
		_restoreButton.enabled = NO;
	}
	else
	{
		_restoreButton.enabled = YES;
		[_enabledList setCurSel:-1];
		_removeButton.enabled = NO;
	}
}

// LBN_DBLCLK (cpp:4816-4829) — a double click moves the item, by re-sending the
// matching button's WM_COMMAND.
- (void)pageListBox:(NppPageListBox *)box doubleClickedRow:(NSInteger)i
{
	(void)i;
	[self moveFrom:(box == _enabledList) ? _removeButton : _restoreButton];
}

// IDC_BUTTON_REMOVE / IDC_BUTTON_RESTORE (cpp:4862-5038).
- (void)moveButtonClicked:(NSButton *)sender
{
	[self moveFrom:sender];
}

- (void)moveFrom:(NSButton *)sender
{
	const BOOL removing = ([self controlIdForView:sender] == NppPrefCtrlButtonRemove);
	NppPageListBox *list2Remove = removing ? _enabledList : _disabledList;
	NppPageListBox *list2Add = removing ? _disabledList : _enabledList;
	NSButton *button2Enable = removing ? _restoreButton : _removeButton;
	NSButton *button2Disable = removing ? _removeButton : _restoreButton;
	std::vector<LangMenuItem> *pSrcLst = removing ? &_langList
	                                      : &NppParameters::getInstance().getNppGUI()._excludedLangList;
	std::vector<LangMenuItem> *pDestLst = removing ? &NppParameters::getInstance().getNppGUI()._excludedLangList
	                                      : &_langList;

	const size_t iRemove = (size_t)[list2Remove curSel];
	if ((NSInteger)iRemove == -1)
		return;

	// LB_GETTEXTLEN's 31-character cap (cpp:4885-4890) — a longer row is left
	// where it is. The port's list strings come from the menu, so none is.
	NSString *s = [list2Remove stringAtIndex:(NSInteger)iRemove];
	if (s.length > 31)
		return;

	// The reference's order: read the item, erase it from the model vector, add
	// the string to the other list, delete it from this one, push to the
	// destination vector.
	if (iRemove >= pSrcLst->size())
		return;
	LangMenuItem lmi = pSrcLst->at(iRemove);
	pSrcLst->erase(pSrcLst->begin() + (NSInteger)iRemove);

	_moving = YES;
	const NSInteger iAdd = [list2Add addString:s];
	[list2Remove deleteStringAtIndex:(NSInteger)iRemove];
	_moving = NO;
	pDestLst->push_back(lmi);

	_moving = YES;
	[list2Add setCurSelVisible:iAdd];
	[list2Remove setCurSel:-1];
	_moving = NO;
	button2Enable.enabled = YES;
	button2Disable.enabled = NO;

	// The external-lexer "excluded" attribute write (cpp:5003-5028) is Tier-4:
	// the port's external-lexer loader yields no entries, so lmi._langType is
	// never in [L_EXTERNAL, L_END) and the loop is unreachable here too.

	// The menu surgery (cpp:5030-5036): NPPM_INTERNAL_GETMENU + DeleteMenu /
	// InsertMenu + DrawMenuBar. The port's menu is model-driven, so dropping the
	// cached menu is the whole of it — the rebuild re-reads _excludedLangList.
	if (self.owner.languageMenuHandler)
		self.owner.languageMenuHandler();
}

// The two checkboxes (cpp:4838-4859).
- (void)checkChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckLangMenuCompact:
		{
			nppGUI._isLangMenuCompact = isChecked;
			// NativeLangSpeaker::messageBox("LanguageMenuCompactWarning", _hSelf,
			// L"This option will be changed on the next launch.",
			// L"Compact Language Menu", MB_OK) (cpp:4849-4853) — Tier-2: the
			// dispatcher's MB_OK equivalent, which the self-test suite records
			// instead of running (messageBoxOkNoticeHandler).
			[self.owner.dispatcher messageBoxOk:@"This option will be changed on the next launch."
			                            title:@"Compact Language Menu"];
			break;
		}

		case NppPrefCtrlCheckBackslashIsEscape:
		{
			nppGUI._backSlashIsEscapeCharacterForSql = isChecked;
			// NPPM_INTERNAL_SQLBACKSLASHESCAPE (NppBigSwitch.cpp:4472) — re-apply
			// the sql.backslash.escapes lexer property to every open SQL buffer.
			if (self.owner.sqlBackslashEscapeHandler)
				self.owner.sqlBackslashEscapeHandler();
			break;
		}

		default:
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_INDENTATION (preference.rc:331-351, IndentationSubDlg
// cpp:4323-4699) — Phase 56.
//
// The page has two halves. "Auto-indent" is the single NppGUI::_maintainIndent
// enum. "Indent Settings" edits the *default* tab settings (the config.xml
// TabSetting chapter) when the list's row 0 ("[Default]") is selected, and one
// language's own override (the user langs.xml <Language tabSettings="…"
// backspaceUnindent="…"/> attributes, written live through insertTabInfo) for
// every other row.
// ---------------------------------------------------------------------------

@interface NppIndentationPreferencePage : NppPreferencePage <NppPageListBoxDelegate>
@end

@implementation NppIndentationPreferencePage {
	NppPageListBox *_tabList;              // IDC_LIST_TABSETTNG
	NppGroupBoxView *_tabValueBox;         // IDC_GR_TABVALUE_STATIC
	NSButton *_useDefaultCheck;            // IDC_CHECK_DEFAULTTABVALUE
	NSTextField *_indentSizeLabel;         // IDC_TABSIZE_STATIC
	NSTextField *_tabSizeEdit;             // IDC_EDIT_TABSIZEVAL
	NSTextField *_indentUsingLabel;        // IDC_INDENTUSING_STATIC
	NSButton *_usingTabRadio;              // IDC_RADIO_USINGTAB
	NSButton *_replaceBySpaceRadio;        // IDC_RADIO_REPLACEBYSPACE
	NSButton *_backspaceUnindentCheck;     // IDC_CHECK_BACKSPACEUNINDENT
	NSButton *_autoIndentNoneRadio;        // IDC_RADIO_AUTOINDENT_NONE
	NSButton *_autoIndentBasicRadio;       // IDC_RADIO_AUTOINDENT_BASIC
	NSButton *_autoIndentAdvancedRadio;    // IDC_RADIO_AUTOINDENT_ADVANCED
	BOOL _settingControls;                 // the programmatic-write latch
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Indent Settings" 62,0,212,194 + LISTBOX 127,15,84,70.
		[self groupBoxAtX:62 y:0 w:212 h:194 title:@"Indent Settings" centered:YES];
		_tabList = [self listAtX:127 y:15 w:84 h:70];
		[self registerControl:_tabList forId:NppPrefCtrlListTabSetting];

		// The nested GROUPBOX "" 72,92,192,92 and the "Use default value"
		// checkbox at 68,91 — the checkbox sits on the box's top border, which
		// is why the reference starts the box one row below its own y.
		_tabValueBox = [self groupBoxAtX:72 y:92 w:192 h:92 title:@"" centered:YES];
		_useDefaultCheck = [self checkAtX:68 y:91 w:122 h:10 title:@"Use default value"
		                           action:@selector(useDefaultChanged:)];
		[self registerControl:_useDefaultCheck forId:NppPrefCtrlCheckDefaultTabValue];

		// RTEXT "Indent size:" 82,105,98,8 + the ES_CENTER|ES_NUMBER edit
		// 182,103,14,12.
		_indentSizeLabel = [self labelAtX:82 y:105 w:98 h:8 title:@"Indent size:"
		                     rightAligned:YES];
		[self registerControl:_indentSizeLabel forId:NppPrefCtrlTabSizeLabel];
		_tabSizeEdit = [self editAtX:182 y:103 w:14 h:12];
		_tabSizeEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_tabSizeEdit forId:NppPrefCtrlEditTabSizeVal];

		// LTEXT "Indent using:" 78,118,135,8 + the two radios at 84,131/144.
		_indentUsingLabel = [self labelAtX:78 y:118 w:135 h:8 title:@"Indent using:"
		                      rightAligned:NO];
		[self registerControl:_indentUsingLabel forId:NppPrefCtrlIndentUsingLabel];
		_usingTabRadio = [self radioAtX:84 y:131 w:165 h:10 title:@"Tab character"
		                        action:@selector(indentUsingChanged:)];
		[self registerControl:_usingTabRadio forId:NppPrefCtrlRadioUsingTab];
		_replaceBySpaceRadio = [self radioAtX:84 y:144 w:165 h:10 title:@"Space character(s)"
		                             action:@selector(indentUsingChanged:)];
		[self registerControl:_replaceBySpaceRadio forId:NppPrefCtrlRadioReplaceBySpace];

		// The BS_MULTILINE|BS_TOP checkbox 78,159,180,20 — two lines tall.
		_backspaceUnindentCheck = [self checkAtX:78 y:159 w:180 h:20
		                                    title:@"Backspace key unindents instead of removing single space"
		                                   action:@selector(backspaceUnindentChanged:)];
		[self registerControl:_backspaceUnindentCheck forId:NppPrefCtrlCheckBackspaceUnindent];

		// GROUPBOX "Auto-indent" 284,0,112,59 + its three radios.
		[self groupBoxAtX:284 y:0 w:112 h:59 title:@"Auto-indent" centered:YES];
		_autoIndentNoneRadio = [self radioAtX:290 y:13 w:100 h:10 title:@"None"
		                               action:@selector(autoIndentChanged:)];
		[self registerControl:_autoIndentNoneRadio forId:NppPrefCtrlRadioAutoIndentNone];
		_autoIndentBasicRadio = [self radioAtX:290 y:28 w:100 h:10 title:@"Basic"
		                                action:@selector(autoIndentChanged:)];
		[self registerControl:_autoIndentBasicRadio forId:NppPrefCtrlRadioAutoIndentBasic];
		_autoIndentAdvancedRadio = [self radioAtX:290 y:43 w:100 h:10 title:@"Advanced"
		                                   action:@selector(autoIndentChanged:)];
		[self registerControl:_autoIndentAdvancedRadio forId:NppPrefCtrlRadioAutoIndentAdvanced];

		// The two createToolTip balloons on the Basic/Advanced radios
		// (cpp:4377-4390) — the English defaults, the localization key noted.
		_autoIndentBasicRadio.toolTip =
			@"Ensure that the indentation of the current line (i.e. the new line created by pressing the ENTER key) matches the indentation of the previous line.";
		_autoIndentAdvancedRadio.toolTip =
			@"Enable smart indentation for \"C-like\" languages and Python. The \"C-like\" languages include:\n"
			@"C, C++, Java, C#, Objective-C, PHP, JavaScript, JSP, CSS, Perl, Rust, PowerShell, TypeScript, Go, Swift and JSON.\n"
			@"\n"
			@"If you select advanced mode but do not edit files in the aforementioned languages, the indentation will remain in basic mode.";

		_tabList.listDelegate = self;
	}
	return self;
}

// WM_INITDIALOG (cpp:4333-4391).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	_tabSizeEdit.integerValue = nppGUI._tabSize;
	_replaceBySpaceRadio.state = nppGUI._tabReplacedBySpace
		? NSControlStateValueOn : NSControlStateValueOff;
	_usingTabRadio.state = nppGUI._tabReplacedBySpace
		? NSControlStateValueOff : NSControlStateValueOn;
	_backspaceUnindentCheck.state = nppGUI._backspaceUnindent
		? NSControlStateValueOn : NSControlStateValueOff;

	// Row 0 is the literal "[Default]"; the rest are the languages whose
	// langs.xml name resolves to a name-table row that is not L_JS_EMBEDDED
	// (cpp:4341-4354). The row's item data is the Lang* itself.
	[_tabList resetContent];
	[_tabList addString:@"[Default]"];
	const int nbLang = nppParam.getNbLang();
	for (int i = 0; i < nbLang; ++i)
	{
		Lang *lang = nppParam.getLangFromIndex((size_t)i);
		if (!lang)
			continue;

		const LanguageNameInfo lni =
			NppParameters::getLangNameInfoFromNameID(lang->_langName);
		if (!lni._shortName || lni._langID == L_JS_EMBEDDED)
			continue;

		const NSInteger j = [_tabList addString:NppNSStringFromW(lni._shortName)];
		[_tabList setItemData:[NSValue valueWithPointer:lang] atIndex:j];
	}
	[_tabList setCurSel:0];

	// The two controls row 0 hides (cpp:4357-4358).
	_tabValueBox.hidden = YES;
	_useDefaultCheck.hidden = YES;

	// The auto-indent radio (cpp:4363-4370).
	NSButton *autoRadio = _autoIndentAdvancedRadio;
	if (nppGUI._maintainIndent == autoIndent_none)
		autoRadio = _autoIndentNoneRadio;
	else if (nppGUI._maintainIndent == autoIndent_basic)
		autoRadio = _autoIndentBasicRadio;
	autoRadio.state = NSControlStateValueOn;
}

// The two statics whose ink follows the "Use default value" box
// (WM_CTLCOLORSTATIC, cpp:4404-4417). Windows' disabled-state trick: the labels
// are never disabled, only painted with the disabled ink.
- (void)refreshTabStaticInk
{
	const NSInteger index = [_tabList curSel];
	const BOOL useDefault = _useDefaultCheck.state == NSControlStateValueOn;
	NSColor *ink = (index > 0 && useDefault) ? DialogDisabledTextColor() : DialogTextColor();
	((NSTextFieldCell *)_indentSizeLabel.cell).textColor = ink;
	((NSTextFieldCell *)_indentUsingLabel.cell).textColor = ink;
	[_indentSizeLabel setNeedsDisplay:YES];
	[_indentUsingLabel setNeedsDisplay:YES];
}

// LBN_SELCHANGE (cpp:4446-4486).
- (void)pageListBox:(NppPageListBox *)box selectionChanged:(NSInteger)index
{
	(void)box;
	if (_settingControls)
		return;
	if (index < 0)
		return;

	_tabValueBox.hidden = (index > 0) ? NO : YES;
	_useDefaultCheck.hidden = (index > 0) ? NO : YES;

	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	if (index > 0)
	{
		Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
		if (!lang)
			return;

		const BOOL useDefaultTab = (lang->_tabSize == -1 || lang->_tabSize == 0);
		[self applyRowStateUseDefault:useDefaultTab
		                      tabSize:useDefaultTab ? nppGUI._tabSize : lang->_tabSize
		                 replacedBySpace:useDefaultTab ? nppGUI._tabReplacedBySpace
		                                              : lang->_isTabReplacedBySpace
		              backspaceUnindent:useDefaultTab ? nppGUI._backspaceUnindent
		                                              : lang->_isBackspaceUnindent];
		_useDefaultCheck.state = useDefaultTab ? NSControlStateValueOn : NSControlStateValueOff;
	}
	else
	{
		[self applyRowStateUseDefault:NO
		                      tabSize:nppGUI._tabSize
		                 replacedBySpace:nppGUI._tabReplacedBySpace
		              backspaceUnindent:nppGUI._backspaceUnindent];
	}
	[self refreshTabStaticInk];
}

// The four-value write the three paths share, with the !useDefaultTab enable
// gate. Latched so the AppKit writes never look like user input.
- (void)applyRowStateUseDefault:(BOOL)useDefaultTab
                        tabSize:(NSInteger)tabSize
               replacedBySpace:(BOOL)replacedBySpace
             backspaceUnindent:(BOOL)backspaceUnindent
{
	_settingControls = YES;
	_tabSizeEdit.integerValue = tabSize;
	_replaceBySpaceRadio.state = replacedBySpace ? NSControlStateValueOn : NSControlStateValueOff;
	_usingTabRadio.state = replacedBySpace ? NSControlStateValueOff : NSControlStateValueOn;
	_backspaceUnindentCheck.state = backspaceUnindent ? NSControlStateValueOn : NSControlStateValueOff;
	_tabSizeEdit.enabled = useDefaultTab ? NO : YES;
	_replaceBySpaceRadio.enabled = useDefaultTab ? NO : YES;
	_usingTabRadio.enabled = useDefaultTab ? NO : YES;
	_backspaceUnindentCheck.enabled = useDefaultTab ? NO : YES;
	_settingControls = NO;
}

// EN_CHANGE on the tab-size edit (cpp:4490-4524).
- (void)textChanged:(NSTextField *)field
{
	if (field != _tabSizeEdit || _settingControls)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	const NSInteger tabSize = _tabSizeEdit.integerValue;
	if (tabSize < 1)
		return;

	const NSInteger index = [_tabList curSel];
	const BOOL useDefaultTab = _useDefaultCheck.state == NSControlStateValueOn;

	if (!useDefaultTab && index > 0)
	{
		Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
		if (!lang)
			return;

		lang->_tabSize = (int)tabSize;
		// "write in langs.xml" — the live per-language persistence.
		nppParam.insertTabInfo(lang->getLangName(), lang->getTabInfo(),
		                       lang->_isBackspaceUnindent);
	}
	else
	{
		nppGUI._tabSize = (int)tabSize;
	}

	// NPPM_INTERNAL_SET_TAB_SETTINGS (:3951).
	if (self.owner.tabSettingsHandler)
		self.owner.tabSettingsHandler();
}

// EN_KILLFOCUS on the tab-size edit (cpp:4531-4556) — a value below 1 (empty
// included, which GetDlgItemInt reads as 0) is rewritten with the previous one.
- (void)controlTextDidEndEditing:(NSNotification *)notification
{
	(void)notification;
	if ([self controlIdForView:notification.object] != NppPrefCtrlEditTabSizeVal)
		return;

	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	if (_tabSizeEdit.integerValue >= 1)
		return;

	const BOOL useDefaultTab = _useDefaultCheck.state == NSControlStateValueOn;
	const NSInteger index = [_tabList curSel];
	NSInteger prevSize = nppGUI._tabSize;
	if (!useDefaultTab && index > 0)
	{
		Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
		if (lang && lang->_tabSize > 0)
			prevSize = lang->_tabSize;
	}

	_settingControls = YES;
	_tabSizeEdit.integerValue = prevSize;
	_settingControls = NO;
}

// IDC_RADIO_REPLACEBYSPACE / IDC_RADIO_USINGTAB (cpp:4566-4596).
- (void)indentUsingChanged:(NSButton *)sender
{
	(void)sender;
	if (_settingControls)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	const BOOL isTabReplacedBySpace =
		_replaceBySpaceRadio.state == NSControlStateValueOn;
	const NSInteger index = [_tabList curSel];
	if (index < 0)
		return;

	if (index != 0)
	{
		Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
		if (!lang)
			return;
		if (!lang->_tabSize || lang->_tabSize == -1)
			lang->_tabSize = nppGUI._tabSize;

		lang->_isTabReplacedBySpace = isTabReplacedBySpace;
		nppParam.insertTabInfo(lang->getLangName(), lang->getTabInfo(),
		                       lang->_isBackspaceUnindent);
	}
	else
	{
		nppGUI._tabReplacedBySpace = isTabReplacedBySpace;
	}

	if (self.owner.tabSettingsHandler)
		self.owner.tabSettingsHandler();
}

// IDC_CHECK_BACKSPACEUNINDENT (cpp:4598-4628) — the same shape as the pair
// above, including the "make the language have a real size first" step.
- (void)backspaceUnindentChanged:(NSButton *)sender
{
	(void)sender;
	if (_settingControls)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	const BOOL isBackspaceUnindent =
		_backspaceUnindentCheck.state == NSControlStateValueOn;
	const NSInteger index = [_tabList curSel];
	if (index < 0)
		return;

	if (index != 0)
	{
		Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
		if (!lang)
			return;
		if (!lang->_tabSize || lang->_tabSize == -1)
			lang->_tabSize = nppGUI._tabSize;

		lang->_isBackspaceUnindent = isBackspaceUnindent;
		nppParam.insertTabInfo(lang->getLangName(), lang->getTabInfo(),
		                       lang->_isBackspaceUnindent);
	}
	else
	{
		nppGUI._backspaceUnindent = isBackspaceUnindent;
	}

	if (self.owner.tabSettingsHandler)
		self.owner.tabSettingsHandler();
}

// IDC_CHECK_DEFAULTTABVALUE (cpp:4630-4669). The language's own three values
// become the defaults' mirror images, and going back to "default" is the one
// case that writes tabSettings="-1" back to langs.xml.
- (void)useDefaultChanged:(NSButton *)sender
{
	(void)sender;
	if (_settingControls)
		return;

	NppParameters &nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	const BOOL useDefaultTab = _useDefaultCheck.state == NSControlStateValueOn;
	const NSInteger index = [_tabList curSel];
	if (index == -1 || index == 0)   // index == 0 shouldn't happen
		return;

	Lang *lang = (Lang *)[(NSValue *)[_tabList itemDataAtIndex:index] pointerValue];
	if (!lang)
		return;

	//- Set tab setting in chosen language
	lang->_tabSize = useDefaultTab ? 0 : nppGUI._tabSize;
	lang->_isTabReplacedBySpace = useDefaultTab ? false : nppGUI._tabReplacedBySpace;
	lang->_isBackspaceUnindent = useDefaultTab ? false : nppGUI._backspaceUnindent;

	//- set visual effect
	[self applyRowStateUseDefault:useDefaultTab
	                      tabSize:useDefaultTab ? nppGUI._tabSize : lang->_tabSize
                 replacedBySpace:useDefaultTab ? nppGUI._tabReplacedBySpace
                                              : lang->_isTabReplacedBySpace
               backspaceUnindent:useDefaultTab ? nppGUI._backspaceUnindent
                                              : lang->_isBackspaceUnindent];

	// write in langs.xml — only the "go back to the default" direction writes,
	// and it writes the sentinel.
	if (useDefaultTab)
		nppParam.insertTabInfo(lang->getLangName(), -1, false);

	[self refreshTabStaticInk];
}

// The three auto-indent radios (cpp:4671-4685).
- (void)autoIndentChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioAutoIndentNone:     nppGUI._maintainIndent = autoIndent_none; break;
		case NppPrefCtrlRadioAutoIndentBasic:    nppGUI._maintainIndent = autoIndent_basic; break;
		case NppPrefCtrlRadioAutoIndentAdvanced: nppGUI._maintainIndent = autoIndent_advanced; break;
		default: break;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_HIGHLIGHTING (preference.rc:352-375, HighlightingSubDlg
// cpp:5049-5229) — Phase 56.
//
// Nine checkboxes over three NppGUI flag groups: the MarkAll pair (Phase 29's
// chapter), the Tags Match trio and the Smart Highlighting five. Every one of
// them clears an indicator when it changes, because the highlighters run on the
// caret notification and would otherwise leave stale marks on screen.
// ---------------------------------------------------------------------------

@interface NppHighlightingPreferencePage : NppPreferencePage
@end

@implementation NppHighlightingPreferencePage {
	NSButton *_markAllCaseCheck;        // IDC_CHECK_MARKALLCASESENSITIVE
	NSButton *_markAllWordCheck;        // IDC_CHECK_MARKALLWHOLEWORDONLY
	NSButton *_tagsMatchCheck;          // IDC_CHECK_ENABLTAGSMATCHHILITE
	NSButton *_tagAttrsCheck;           // IDC_CHECK_ENABLTAGATTRHILITE
	NSButton *_nonHtmlZoneCheck;        // IDC_CHECK_HIGHLITENONEHTMLZONE
	NSButton *_smartEnableCheck;        // IDC_CHECK_ENABLSMARTHILITE
	NSButton *_smartAnotherViewCheck;   // IDC_CHECK_SMARTHILITEANOTHERRVIEW
	NSButton *_smartCaseCheck;          // IDC_CHECK_SMARTHILITECASESENSITIVE
	NSButton *_smartWordCheck;          // IDC_CHECK_SMARTHILITEWHOLEWORDONLY
	NSButton *_smartFindSettingsCheck;  // IDC_CHECK_SMARTHILITEUSEFINDSETTINGS
	NppGroupBoxView *_matchingBox;      // IDC_SMARTHILITEMATCHING_STATIC
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Style All Occurrences of Token" 61,29,155,45.
		[self groupBoxAtX:61 y:29 w:155 h:45 title:@"Style All Occurrences of Token"
		         centered:YES];
		_markAllCaseCheck = [self checkAtX:67 y:42 w:142 h:10 title:@"Match case"
		                           action:@selector(checkChanged:)];
		[self registerControl:_markAllCaseCheck forId:NppPrefCtrlMarkAllCaseSensitive];
		_markAllWordCheck = [self checkAtX:67 y:57 w:142 h:10 title:@"Match whole word only"
		                            action:@selector(checkChanged:)];
		[self registerControl:_markAllWordCheck forId:NppPrefCtrlMarkAllWholeWordOnly];

		// GROUPBOX "Highlight Matching Tags" 61,80,155,59.
		[self groupBoxAtX:61 y:80 w:155 h:59 title:@"Highlight Matching Tags" centered:YES];
		_tagsMatchCheck = [self checkAtX:67 y:93 w:140 h:10 title:@"Enable"
		                          action:@selector(checkChanged:)];
		[self registerControl:_tagsMatchCheck forId:NppPrefCtrlTagsMatchHiliteEnable];
		_tagAttrsCheck = [self checkAtX:67 y:108 w:140 h:10 title:@"Highlight tag attributes"
		                         action:@selector(checkChanged:)];
		[self registerControl:_tagAttrsCheck forId:NppPrefCtrlTagAttrHiliteEnable];
		_nonHtmlZoneCheck = [self checkAtX:67 y:123 w:140 h:10
		                            title:@"Highlight comment/php/asp zone"
		                           action:@selector(checkChanged:)];
		[self registerControl:_nonHtmlZoneCheck forId:NppPrefCtrlHighlightNonHtmlZone];

		// GROUPBOX "Smart Highlighting" 226,29,172,110 + its two checks.
		[self groupBoxAtX:226 y:29 w:172 h:110 title:@"Smart Highlighting" centered:YES];
		_smartEnableCheck = [self checkAtX:232 y:42 w:142 h:10 title:@"Enable"
		                           action:@selector(checkChanged:)];
		[self registerControl:_smartEnableCheck forId:NppPrefCtrlSmartHiliteEnable];
		_smartAnotherViewCheck = [self checkAtX:232 y:57 w:142 h:10
		                                 title:@"Highlight another view"
		                                action:@selector(checkChanged:)];
		[self registerControl:_smartAnotherViewCheck forId:NppPrefCtrlSmartHiliteAnotherView];

		// The nested GROUPBOX "Matching" 233,72,157,59 + its three checks.
		_matchingBox = [self groupBoxAtX:233 y:72 w:157 h:59 title:@"Matching" centered:YES];
		_smartCaseCheck = [self checkAtX:239 y:85 w:142 h:10 title:@"Match case"
		                        action:@selector(checkChanged:)];
		[self registerControl:_smartCaseCheck forId:NppPrefCtrlSmartHiliteCaseSensitive];
		_smartWordCheck = [self checkAtX:239 y:100 w:142 h:10 title:@"Match whole word only"
		                        action:@selector(checkChanged:)];
		[self registerControl:_smartWordCheck forId:NppPrefCtrlSmartHiliteWholeWordOnly];
		_smartFindSettingsCheck = [self checkAtX:239 y:115 w:142 h:10
		                                  title:@"Use Find dialog settings"
		                                 action:@selector(checkChanged:)];
		[self registerControl:_smartFindSettingsCheck forId:NppPrefCtrlSmartHiliteUseFindSettings];
	}
	return self;
}

// WM_INITDIALOG (cpp:5054-5084).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	_markAllCaseCheck.state = nppGUI._markAllCaseSensitive
		? NSControlStateValueOn : NSControlStateValueOff;
	_markAllWordCheck.state = nppGUI._markAllWordOnly
		? NSControlStateValueOn : NSControlStateValueOff;

	_smartEnableCheck.state = nppGUI._enableSmartHilite
		? NSControlStateValueOn : NSControlStateValueOff;
	_smartCaseCheck.state = nppGUI._smartHiliteCaseSensitive
		? NSControlStateValueOn : NSControlStateValueOff;
	_smartWordCheck.state = nppGUI._smartHiliteWordOnly
		? NSControlStateValueOn : NSControlStateValueOff;
	_smartFindSettingsCheck.state = nppGUI._smartHiliteUseFindSettings
		? NSControlStateValueOn : NSControlStateValueOff;
	_smartAnotherViewCheck.state = nppGUI._smartHiliteOnAnotherView
		? NSControlStateValueOn : NSControlStateValueOff;

	_tagsMatchCheck.state = nppGUI._enableTagsMatchHilite
		? NSControlStateValueOn : NSControlStateValueOff;
	_tagAttrsCheck.state = nppGUI._enableTagAttrsHilite
		? NSControlStateValueOn : NSControlStateValueOff;
	_nonHtmlZoneCheck.state = nppGUI._enableHiliteNonHTMLZone
		? NSControlStateValueOn : NSControlStateValueOff;

	_tagAttrsCheck.enabled = nppGUI._enableTagsMatchHilite ? YES : NO;
	_nonHtmlZoneCheck.enabled = nppGUI._enableTagsMatchHilite ? YES : NO;
	[self setSmartMatchingEnabled:nppGUI._enableSmartHilite];
}

// The four Smart-Highlighting children, plus the "Matching" group box's title
// ink: the reference enables the *static* only when dark mode is on
// (cpp:5080-5083 / :5140-5144), because in light mode a group box's title is
// drawn by the theme and its disabled state would not show anyway. The port
// owns the title, so the same gate is applied to the box's ink.
- (void)setSmartMatchingEnabled:(BOOL)enabled
{
	_smartCaseCheck.enabled = enabled ? YES : NO;
	_smartWordCheck.enabled = enabled ? YES : NO;
	_smartFindSettingsCheck.enabled = enabled ? YES : NO;
	_smartAnotherViewCheck.enabled = YES;   // never gated (cpp:5131-5134)
	[_matchingBox setEnabledTitle:enabled];
}

// The WM_COMMAND bodies (cpp:5106-5222). Every branch ends in an indicator
// clear; the three "exclusive" pairs are the reference's own cross-clears.
- (void)checkChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlMarkAllCaseSensitive:
			nppGUI._markAllCaseSensitive = isChecked;
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlMarkAllWholeWordOnly:
			nppGUI._markAllWordOnly = isChecked;
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlSmartHiliteEnable:
			// The reference *toggles* rather than reads (:5124). The checkbox
			// has already flipped, so toggling the flag lands on the same value
			// the control shows — kept verbatim.
			nppGUI._enableSmartHilite = !nppGUI._enableSmartHilite;
			[self setSmartMatchingEnabled:nppGUI._enableSmartHilite];
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlSmartHiliteCaseSensitive:
			nppGUI._smartHiliteCaseSensitive = isChecked;
			if (nppGUI._smartHiliteCaseSensitive)
			{
				_smartFindSettingsCheck.state = NSControlStateValueOff;
				nppGUI._smartHiliteUseFindSettings = false;
			}
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlSmartHiliteWholeWordOnly:
			nppGUI._smartHiliteWordOnly = isChecked;
			if (nppGUI._smartHiliteWordOnly)
			{
				_smartFindSettingsCheck.state = NSControlStateValueOff;
				nppGUI._smartHiliteUseFindSettings = false;
			}
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlSmartHiliteUseFindSettings:
			nppGUI._smartHiliteUseFindSettings = isChecked;
			if (nppGUI._smartHiliteUseFindSettings)
			{
				_smartCaseCheck.state = NSControlStateValueOff;
				_smartWordCheck.state = NSControlStateValueOff;
				nppGUI._smartHiliteCaseSensitive = false;
				nppGUI._smartHiliteWordOnly = false;
			}
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlSmartHiliteAnotherView:
			nppGUI._smartHiliteOnAnotherView = isChecked;
			[self clearSmartIndicator];
			break;

		case NppPrefCtrlTagsMatchHiliteEnable:
			// Also a toggle in the reference (:5193).
			nppGUI._enableTagsMatchHilite = !nppGUI._enableTagsMatchHilite;
			if (!nppGUI._enableTagsMatchHilite)
			{
				// NPPM_INTERNAL_CLEARINDICATORTAGMATCH clears both tag styles.
				if (self.owner.clearIndicatorTagMatchHandler)
					self.owner.clearIndicatorTagMatchHandler();
			}
			_tagAttrsCheck.enabled = nppGUI._enableTagsMatchHilite ? YES : NO;
			_nonHtmlZoneCheck.enabled = nppGUI._enableTagsMatchHilite ? YES : NO;
			break;

		case NppPrefCtrlTagAttrHiliteEnable:
			nppGUI._enableTagAttrsHilite = !nppGUI._enableTagAttrsHilite;
			if (!nppGUI._enableTagAttrsHilite)
			{
				if (self.owner.clearIndicatorTagAttrHandler)
					self.owner.clearIndicatorTagAttrHandler();
			}
			break;

		case NppPrefCtrlHighlightNonHtmlZone:
			nppGUI._enableHiliteNonHTMLZone = !nppGUI._enableHiliteNonHTMLZone;
			break;

		default:
			break;
	}
}

// NPPM_INTERNAL_CLEARINDICATOR (NppBigSwitch.cpp:3572) — the smart-highlight
// style on the active view.
- (void)clearSmartIndicator
{
	if (self.owner.clearIndicatorHandler)
		self.owner.clearIndicatorHandler();
}

@end

// ---------------------------------------------------------------------------
// IDD_REGEXT_BOX (regExtDlg.rc:22-35, RegExtDlg regExtDlg.cpp:72-306) —
// Phase 56, the File Association page.
//
// The reference hosts this as a StaticDialog it docks into the page slot; the
// port makes it page 10 of the shell (the list already shows it there), which
// is the Tier-2 mapping the port's ControlsTab convention makes for every other
// page. The three list boxes are gated on isAdmin(), and the registry writes
// become the Launch Services store below.
// ---------------------------------------------------------------------------

// The defExtArray (regExtDlg.cpp:32-69) — the ten groups, first entry the
// group's own label, the rest the extensions it offers. Verbatim: 76 extensions,
// 2 + 2 + 15 + 5 + 27 + 11 + 5 + 7 + 2 + 0, in the reference's order, and the
// columns are nbExtMax (28), not extNameMax (18) — see the header for what that
// confusion cost. The customize group is the free-text edit and has none.
const wchar_t *const kRegExtGroups[kRegExtGroupCount][kRegExtMax] = {
	{ L"Notepad", L".txt", L".log" },
	{ L"ms ini/inf", L".ini", L".inf" },
	{ L"c, c++, objc", L".h", L".hh", L".hpp", L".hxx", L".c", L".cpp", L".cxx",
	  L".cc", L".m", L".mm", L".vcxproj", L".vcproj", L".props", L".vsprops",
	  L".manifest" },
	{ L"java, c#, pascal", L".java", L".cs", L".pas", L".pp", L".inc" },
	{ L"web script", L".html", L".htm", L".shtml", L".shtm", L".hta", L".asp",
	  L".aspx", L".css", L".js", L".json", L".mjs", L".jsm", L".jsp", L".php",
	  L".php3", L".php4", L".php5", L".phps", L".phpt", L".phtml", L".xml",
	  L".xhtml", L".xht", L".xul", L".kml", L".xaml", L".xsml" },
	{ L"public script", L".sh", L".bsh", L".bash", L".bat", L".cmd", L".nsi",
	  L".nsh", L".lua", L".pl", L".pm", L".py" },
	{ L"property script", L".rc", L".as", L".mx", L".vb", L".vbs" },
	{ L"fortran, TeX, SQL", L".f", L".for", L".f90", L".f95", L".f2k", L".tex",
	  L".sql" },
	{ L"misc", L".nfo", L".mak" },
	{ L"customize" },
};

// The dimensions are the header's enum (kRegExtGroupCount / kRegExtMax /
// kRegExtNameMax). extNameMax is the edit's EM_SETLIMITTEXT and the LB_GETTEXTLEN
// cap on both mover paths; nbExtMax is the column bound of every walk below.

@interface NppFileAssociationStore ()
// The two shapes of the same write. The completion form is the one a UI caller must
// use: NSWorkspace.h:140 says that for a type needing consent "the system will ask the
// user asynchronously BEFORE invoking the completion handler", so the handler can sit
// behind a person reading a system prompt — and a caller that waits for it on the main
// thread stops the run loop that has to draw and answer that prompt. Measured on
// 2026-12-15: a real takeover of `.mak` produced the system's own
// "Do you want all documents with the extensions .make and .mak to open with …"
// dialog, which is exactly the wait the semaphore used to impose.
- (void)setDefaultHandlerForExtension:(NSString *)extension
                             bundleId:(NSString *)bundleId
                    completionHandler:(void (^)(BOOL accepted))completion;
- (void)rememberPreviousHandlerForExtension:(NSString *)extension;
@end

// defExtArray's extension names carry the leading dot ('.txt'); UTType's
// filename-extension initializer wants it without one, and the lookup is
// case-insensitive either way (the reference stores the dots in HKCR, Launch
// Services never does).
static UTType *NppUTTypeForExtension(NSString *extension)
{
	if (extension.length == 0)
		return nil;
	NSString *bare = [extension hasPrefix:@"."]
		? [extension substringFromIndex:1] : extension;
	if (bare.length == 0)
		return nil;
	return [UTType typeWithFilenameExtension:bare];
}

@implementation NppFileAssociationStore

+ (instancetype)sharedStore
{
	static NppFileAssociationStore *shared = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		shared = [[NppFileAssociationStore alloc] init];
	});
	return shared;
}

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_previousHandlers = [NSMutableDictionary dictionary];
	}
	return self;
}

// The Launch Services read (see the class note in the header): the extension's
// UTType's default role handler, as the bundle identifier Notepad++'s own is
// compared against. -[NSWorkspace URLForApplicationToOpenContentType:] is the
// current form of the read LSCopyDefaultRoleHandlerForContentType used to do.
- (nullable NSURL *)handlerURLForExtension:(NSString *)extension
{
	UTType *type = NppUTTypeForExtension(extension);
	if (!type)
		return nil;
	return [[NSWorkspace sharedWorkspace] URLForApplicationToOpenContentType:type];
}

- (nullable NSString *)handlerBundleIdForExtension:(NSString *)extension
{
	NSURL *appUrl = [self handlerURLForExtension:extension];
	if (!appUrl)
		return nil;
	return [[NSBundle bundleWithURL:appUrl] bundleIdentifier];
}

- (BOOL)isExtension:(NSString *)extension handledByThisApplication:(NSString *)bundleId
{
	if (extension.length == 0 || bundleId.length == 0)
		return NO;
	NSString *handler = [self handlerBundleIdForExtension:extension];
	return handler.length && [handler isEqualToString:bundleId];
}

- (NSArray<NSString *> *)registeredExtensionsIn:(NSArray<NSString *> *)candidates
{
	NSMutableArray<NSString *> *out = [NSMutableArray array];
	for (NSString *ext in candidates)
	{
		if ([self isExtension:ext handledByThisApplication:_applicationBundleId])
			[out addObject:ext];
	}
	return out;
}

// addExt (regExtDlg.cpp:339-379) — record the current handler, then point the
// extension at this application.
//
// The synchronous shape is kept for the off-main callers (the suite, which runs with
// writes disabled and so never reaches the wait). On the main thread it refuses: see
// the interface note above.
- (BOOL)registerExtension:(NSString *)extension
{
	if (_writesDisabled || extension.length == 0)
		return NO;

	if ([NSThread isMainThread])
	{
		NSLog(@"NppFileAssociation: the synchronous write is not available on the main "
		      @"thread - use -registerExtension:completion: (the system may ask the user "
		      @"before it answers, and waiting for it here would stop that prompt)");
		return NO;
	}

	[self rememberPreviousHandlerForExtension:extension];
	return [self setDefaultHandlerForExtension:extension bundleId:_applicationBundleId];
}

- (void)registerExtension:(NSString *)extension completion:(void (^)(BOOL))completion
{
	if (_writesDisabled || extension.length == 0)
	{
		if (completion != nil)
			dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
		return;
	}

	[self rememberPreviousHandlerForExtension:extension];

	__weak NppFileAssociationStore *weakSelf = self;
	[self setDefaultHandlerForExtension:extension bundleId:_applicationBundleId
	                completionHandler:^(BOOL accepted) {
		NppFileAssociationStore *aself = weakSelf;
		// A nil error means the request was accepted, not that the choice landed; the
		// read-back is the answer that can be shown to a person.
		const BOOL applied = accepted &&
		    [aself isExtension:extension handledByThisApplication:aself.applicationBundleId];
		if (completion != nil)
			dispatch_async(dispatch_get_main_queue(), ^{ completion(applied); });
	}];
}

- (BOOL)unregisterExtension:(NSString *)extension
{
	if (_writesDisabled || extension.length == 0)
		return NO;

	if ([NSThread isMainThread])
	{
		NSLog(@"NppFileAssociation: the synchronous write is not available on the main "
		      @"thread - use -unregisterExtension:completion:");
		return NO;
	}
	// deleteExts (regExtDlg.cpp:381-408): hand the extension back to whatever
	// Notepad++ recorded before taking it, and when nothing was recorded the
	// reference deletes its own key outright \u2014 the macOS counterpart of that is
	// to leave the current handler alone, because the system always has one and
	// there is no "no handler" state to return to (documented Tier-2 delta).
	NSString *previous = [_previousHandlers objectForKey:extension];
	if (previous.length == 0)
		return YES;

	if (![self setDefaultHandlerForExtension:extension bundleId:previous])
		return NO;
	[_previousHandlers removeObjectForKey:extension];
	return YES;
}

- (void)unregisterExtension:(NSString *)extension completion:(void (^)(BOOL))completion
{
	NSString *previous = [_previousHandlers objectForKey:extension];
	if (_writesDisabled || extension.length == 0)
	{
		if (completion != nil)
			dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
		return;
	}

	// Nothing recorded means nothing to give back - the reference's no-key case, which
	// the synchronous form above answers YES for, for the same reason.
	if (previous.length == 0)
	{
		if (completion != nil)
			dispatch_async(dispatch_get_main_queue(), ^{ completion(YES); });
		return;
	}

	__weak NppFileAssociationStore *weakSelf = self;
	[self setDefaultHandlerForExtension:extension bundleId:previous completionHandler:^(BOOL accepted) {
		if (accepted)
			[weakSelf.previousHandlers removeObjectForKey:extension];
		if (completion != nil)
			dispatch_async(dispatch_get_main_queue(), ^{ completion(accepted); });
	}];
}

// addExt's REG_OPENED_EXISTING_KEY half (regExtDlg.cpp:356-362): remember who handled
// it before taking it over, so remove can give it back. Recorded once - the first
// takeover of a session owns the memory, however many times the page moves the same
// extension between its two lists.
- (void)rememberPreviousHandlerForExtension:(NSString *)extension
{
	NSString *previous = [self handlerBundleIdForExtension:extension];
	if (previous.length && ![_previousHandlers objectForKey:extension])
		_previousHandlers[extension] = previous;
}

// The synchronous wrapper over the one write, for off-main callers only.
- (BOOL)setDefaultHandlerForExtension:(NSString *)extension bundleId:(NSString *)bundleId
{
	__block BOOL ok = NO;
	dispatch_semaphore_t gate = dispatch_semaphore_create(0);
	[self setDefaultHandlerForExtension:extension bundleId:bundleId completionHandler:^(BOOL accepted) {
		ok = accepted;
		dispatch_semaphore_signal(gate);
	}];
	if (dispatch_semaphore_wait(gate, DISPATCH_TIME_FOREVER) != 0)
		return NO;
	return ok;
}

// The one write, and the one place the API appears. setDefaultApplicationAtURL:
// toOpenContentType:completionHandler: is the replacement for the deprecated
// LSSetDefaultRoleHandlerForContentType, which this port refuses on purpose: it is
// marked API_TO_BE_DEPRECATED and would break the zero-warning build (see
// NppPreferenceDialog.h).
//
// Phase 101 - the completion is no longer collected behind a semaphore here. For a type
// that needs the person's consent, and taking a type away from the app that owns it is
// one, the handler runs only after the system's own dialog is answered (NSWorkspace.h:
// 140 - "the system will ask the user asynchronously before invoking the completion
// handler"). The wait was written when the only caller was a suite that disables
// writes; the moment a real click reached it, the page's Add button would have frozen
// the app with that dialog on screen and no run loop left to answer it.
- (void)setDefaultHandlerForExtension:(NSString *)extension
                             bundleId:(NSString *)bundleId
                    completionHandler:(void (^)(BOOL accepted))completion
{
	void (^done)(BOOL) = completion ?: ^(BOOL accepted){ (void)accepted; };

	if (bundleId.length == 0)
	{
		done(NO);
		return;
	}

	UTType *type = NppUTTypeForExtension(extension);
	if (!type)
	{
		done(NO);
		return;
	}

	NSWorkspace *ws = [NSWorkspace sharedWorkspace];
	NSURL *appUrl = [ws URLForApplicationWithBundleIdentifier:bundleId];
	if (!appUrl)
	{
		// Launch Services does not know this bundle identifier - which is what happens
		// to a build tree that was never registered, and the reason a harness that
		// wants the truth about a takeover has to ask a registered copy.
		NSLog(@"NppFileAssociation: no application found for bundle id '%@', so the "
		      @"write cannot be made", bundleId);
		done(NO);
		return;
	}

	[ws setDefaultApplicationAtURL:appUrl toOpenContentType:type completionHandler:^(NSError *error) {
		if (error != nil)
			NSLog(@"NppFileAssociation: the system refused the takeover of '%@' (%s)",
			      extension, error.localizedDescription.UTF8String);
		done(error == nil);
	}];
}

@end


// The one line that says what a takeover attempt really did, for both the File
// Association page and the first-run offer (NppDefaultEditorOffer.mm).
//
// It exists because "the button was clicked" is not "the file type moved". The system
// can still say no: the person can answer its own dialog with "Keep", and a copy Launch
// Services has never registered cannot take anything over (measured 2026-12-15:
// URLForApplicationWithBundleIdentifier: answers nil for an unregistered bundle, and the
// write then fails with "The file couldn't be opened"). The page's row goes in either
// way — regExtDlg.cpp:190 appends after the write unconditionally, and this port keeps
// that optimism — so without this line nothing in the run would say which of the two
// happened.
static void NppLogFileAssociationWrite(NSString *extension, BOOL applied, BOOL registering)
{
	NSLog(@"NppFileAssociation: %@ %@ — %@", extension,
	      registering ? @"register" : @"unregister",
	      applied ? @"Launch Services now sends this type to Textoryx"
	              : @"the handler is unchanged");
}


// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_PRINT (preference.rc:376-430, PrintSubDlg cpp:5231-5597)
// — Phase 57.
//
// The page owns NppGUI::_printSettings: the two print checkboxes, the four
// colour-mode radios, the four margin edits (mm) and the header/footer block —
// six pattern edits, two font-name combos (getFontList()), two font-size combos
// (6…14), four style checkboxes, plus the variable picker that splices a $(…)
// macro into whichever pattern edit holds the caret. The centred static at
// 158,152 and the read-only edit below it are the reference's live preview of
// the focused edit: its title names the focused part, its text mirrors it.
//
// Every WM_COMMAND body here is a pure NppParameters write — the printing
// engine that consumes these settings (Printer.cpp, IDM_FILE_PRINT) is a later
// phase, so the page applies nothing to a live object, exactly like the
// reference's PrintSubDlg.
// ---------------------------------------------------------------------------

// The ten ids of one Header/Footer block, so the rc's two identical blocks
// (Header rc:360-370, Footer rc:372-382 — same widths, the y row and the
// "Left part" caption's x 166 vs 168 are the only differences) share a builder.
struct NppPrintHFRowIds {
	NSInteger leftLabel;
	NSInteger middleLabel;
	NSInteger rightLabel;
	NSInteger leftEdit;
	NSInteger middleEdit;
	NSInteger rightEdit;
	NSInteger nameCombo;
	NSInteger sizeCombo;
	NSInteger boldCheck;
	NSInteger italicCheck;
};

// The seven controls of one Header/Footer block. The page's EN_CHANGE,
// EN_SETFOCUS and CBN_SELCHANGE bodies walk them as a set, which is why they
// travel together.
@interface NppPrintHFRow : NSObject
@property (nonatomic, strong) NSTextField *leftLabel;      // the rc's CTEXT
@property (nonatomic, strong) NSTextField *middleLabel;
@property (nonatomic, strong) NSTextField *rightLabel;
@property (nonatomic, strong) NSTextField *leftEdit;       // ES_AUTOHSCROLL
@property (nonatomic, strong) NSTextField *middleEdit;     // + ES_CENTER
@property (nonatomic, strong) NSTextField *rightEdit;      // + ES_RIGHT
@property (nonatomic, strong) NSPopUpButton *fontNameCombo;   // CBS_DROPDOWNLIST
@property (nonatomic, strong) NSPopUpButton *fontSizeCombo;
@property (nonatomic, strong) NSButton *boldCheck;
@property (nonatomic, strong) NSButton *italicCheck;
@property (nonatomic, copy) NSString *groupTitle;          // "Header" / "Footer"
@end

@implementation NppPrintHFRow
@end

@interface NppPrintPreferencePage : NppPreferencePage
@end

@implementation NppPrintPreferencePage {
	NSButton *_lineNumberCheck;          // IDC_CHECK_PRINTLINENUM
	NSButton *_formFeedCheck;            // IDC_CHECK_PRINTFORMFEED
	NSButton *_wysiwygRadio;             // IDC_RADIO_WYSIWYG
	NSButton *_invertRadio;              // IDC_RADIO_INVERT
	NSButton *_bwRadio;                  // IDC_RADIO_BW
	NSButton *_noBgRadio;                // IDC_RADIO_NOBG
	NSTextField *_marginTopEdit;         // IDC_EDIT_MT
	NSTextField *_marginLeftEdit;        // IDC_EDIT_ML
	NSTextField *_marginRightEdit;       // IDC_EDIT_MR
	NSTextField *_marginBottomEdit;      // IDC_EDIT_MB
	NppPrintHFRow *_headerRow;           // IDC_HGB_STATIC's seven controls
	NppPrintHFRow *_footerRow;           // IDC_FGB_STATIC's seven controls
	NSPopUpButton *_variableCombo;       // IDC_COMBO_VARLIST
	NSTextField *_whichPartLabel;        // IDC_WHICHPART_STATIC
	NSTextField *_viewPanel;             // IDC_EDIT_VIEWPANEL (ES_READONLY)
	NSArray<NSString *> *_varList;       // PrintSubDlg::varList (cpp:5319-5325)
	NSTextField *_focusedEditCtrl;       // PrintSubDlg::_focusedEditCtrl
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// The two standalone checks, 11,170 and 11,185.
		_lineNumberCheck = [self checkAtX:11 y:170 w:133 h:10
		                            title:@"Print line number"
		                          action:@selector(printCheckChanged:)];
		[self registerControl:_lineNumberCheck forId:NppPrefCtrlPrintLineNumber];
		_formFeedCheck = [self checkAtX:11 y:185 w:433 h:10
		                          title:@"Print formfeed as page break"
		                        action:@selector(printCheckChanged:)];
		[self registerControl:_formFeedCheck forId:NppPrefCtrlPrintFormFeedPageBreak];

		// GROUPBOX "Color Options" 6,3,133,74 + the four radios at 12,16..61.
		[self groupBoxAtX:6 y:3 w:133 h:74 title:@"Color Options" centered:YES];
		_wysiwygRadio = [self radioAtX:12 y:16 w:121 h:10 title:@"WYSIWYG"
		                        action:@selector(colourRadioChanged:)];
		[self registerControl:_wysiwygRadio forId:NppPrefCtrlPrintRadioWYSIWYG];
		_invertRadio = [self radioAtX:12 y:31 w:121 h:10 title:@"Invert"
		                       action:@selector(colourRadioChanged:)];
		[self registerControl:_invertRadio forId:NppPrefCtrlPrintRadioInvert];
		_bwRadio = [self radioAtX:12 y:46 w:121 h:10 title:@"Black on white"
		                  action:@selector(colourRadioChanged:)];
		[self registerControl:_bwRadio forId:NppPrefCtrlPrintRadioBW];
		_noBgRadio = [self radioAtX:12 y:61 w:121 h:10 title:@"No background color"
		                   action:@selector(colourRadioChanged:)];
		[self registerControl:_noBgRadio forId:NppPrefCtrlPrintRadioNoBg];

		// GROUPBOX "Margin Setting (Unit:mm)" 6,83,133,83. The captions are the
		// rc's CTEXT / RTEXT / LTEXT trio, so each keeps its own alignment; the
		// four edits are ES_CENTER | ES_NUMBER.
		[self groupBoxAtX:6 y:83 w:133 h:83 title:@"Margin Setting (Unit:mm)"
		         centered:YES];
		[self labelAtX:43 y:95 w:54 h:8 title:@"Top" rightAligned:NO].alignment =
			NSTextAlignmentCenter;
		_marginTopEdit = [self editAtX:61 y:105 w:17 h:12];
		_marginTopEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_marginTopEdit forId:NppPrefCtrlPrintEditMarginTop];
		[self labelAtX:9 y:124 w:30 h:8 title:@"Left" rightAligned:YES];
		_marginLeftEdit = [self editAtX:43 y:121 w:17 h:12];
		_marginLeftEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_marginLeftEdit forId:NppPrefCtrlPrintEditMarginLeft];
		[self labelAtX:101 y:124 w:30 h:8 title:@"Right" rightAligned:NO];
		_marginRightEdit = [self editAtX:79 y:121 w:17 h:12];
		_marginRightEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_marginRightEdit forId:NppPrefCtrlPrintEditMarginRight];
		[self labelAtX:43 y:152 w:54 h:8 title:@"Bottom" rightAligned:NO].alignment =
			NSTextAlignmentCenter;
		_marginBottomEdit = [self editAtX:61 y:137 w:17 h:12];
		_marginBottomEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_marginBottomEdit
		              forId:NppPrefCtrlPrintEditMarginBottom];

		// GROUPBOX "Header and Footer" 148,3,300,178 + the variable picker row
		// (RTEXT 181,15 + combo 244,14 + "&Add" 369,14,50,13).
		[self groupBoxAtX:148 y:3 w:300 h:178 title:@"Header and Footer" centered:YES];
		[self labelAtX:181 y:15 w:60 h:8 title:@"Variable:" rightAligned:YES];
		_variableCombo = [self dropDownAtX:244 y:14 w:122
		                           action:@selector(variableComboChanged:)];
		// The rc's combo has no CBS_SORT, and an NSPopUpButton never sorts its
		// menu on its own (sortsItems is NSComboBox's), so the seven entries
		// keep the order WM_INITDIALOG adds them in.
		[self registerControl:_variableCombo forId:NppPrefCtrlPrintComboVariableList];
		[self registerControl:[self pushAtX:369 y:14 w:50 h:13 title:@"Add"
		                             action:@selector(addVariableClicked:)]
		              forId:NppPrefCtrlPrintAddVariableButton];

		_headerRow = [self buildHeaderFooterRowAtCaptionY:40 editY:49 comboY:67
		                                          checkY:69 leftCaptionX:166
		                                      groupTitle:@"Header"
		                                             ids:{
			NppPrefCtrlPrintHeaderLeftLabel, NppPrefCtrlPrintHeaderMiddleLabel,
			NppPrefCtrlPrintHeaderRightLabel, NppPrefCtrlPrintEditHeaderLeft,
			NppPrefCtrlPrintEditHeaderMiddle, NppPrefCtrlPrintEditHeaderRight,
			NppPrefCtrlPrintComboHeaderFontName, NppPrefCtrlPrintComboHeaderFontSize,
			NppPrefCtrlPrintCheckHeaderBold, NppPrefCtrlPrintCheckHeaderItalic }];
		_footerRow = [self buildHeaderFooterRowAtCaptionY:100 editY:109 comboY:127
		                                          checkY:129 leftCaptionX:168
		                                      groupTitle:@"Footer"
		                                             ids:{
			NppPrefCtrlPrintFooterLeftLabel, NppPrefCtrlPrintFooterMiddleLabel,
			NppPrefCtrlPrintFooterRightLabel, NppPrefCtrlPrintEditFooterLeft,
			NppPrefCtrlPrintEditFooterMiddle, NppPrefCtrlPrintEditFooterRight,
			NppPrefCtrlPrintComboFooterFontName, NppPrefCtrlPrintComboFooterFontSize,
			NppPrefCtrlPrintCheckFooterBold, NppPrefCtrlPrintCheckFooterItalic }];

		// The preview pair: CTEXT 158,152,280,8 (NOT WS_TABSTOP) + the
		// ES_READONLY edit 158,161,280,12.
		_whichPartLabel = [self labelAtX:158 y:152 w:280 h:8
		                           title:@"Here display your variable settings"
		                    rightAligned:NO];
		_whichPartLabel.alignment = NSTextAlignmentCenter;
		[self registerControl:_whichPartLabel forId:NppPrefCtrlPrintWhichPartLabel];
		_viewPanel = [self editAtX:158 y:161 w:280 h:12];
		_viewPanel.editable = NO;
		[self registerControl:_viewPanel forId:NppPrefCtrlPrintViewPanel];

		// PrintSubDlg::varList — the seven entries' payload, the pair of the
		// combo's CB_GETITEMDATA.
		_varList = @[ @"$(FULL_CURRENT_PATH)", @"$(FILE_NAME)",
		              @"$(CURRENT_DIRECTORY)", @"$(CURRENT_PRINTING_PAGE)",
		              @"$(SHORT_DATE)", @"$(LONG_DATE)", @"$(TIME)" ];
	}
	return self;
}

// One Header/Footer block: the three centred captions (166/168, 257, 349 — all
// 81/82/81 wide), the three pattern edits (164/255/347, 85/86/85 wide), the
// font-name combo (164,134) + font-size combo (302,31) and the two style checks
// (338 / 388). Every id in `ids` is registered so the page reads the controls
// back through the GetDlgItem surface, like the reference's handler does.
- (NppPrintHFRow *)buildHeaderFooterRowAtCaptionY:(CGFloat)captionY
                                            editY:(CGFloat)editY
                                          comboY:(CGFloat)comboY
                                          checkY:(CGFloat)checkY
                                    leftCaptionX:(CGFloat)leftCaptionX
                                      groupTitle:(NSString *)groupTitle
                                             ids:(const NppPrintHFRowIds &)ids
{
	NppPrintHFRow *row = [[NppPrintHFRow alloc] init];
	row.groupTitle = groupTitle;

	[self groupBoxAtX:156 y:(captionY - 10) w:284 h:57 title:groupTitle centered:YES];

	row.leftLabel = [self labelAtX:leftCaptionX y:captionY w:81 h:8
	                         title:@"Left part" rightAligned:NO];
	row.leftLabel.alignment = NSTextAlignmentCenter;
	[self registerControl:row.leftLabel forId:ids.leftLabel];
	row.middleLabel = [self labelAtX:257 y:captionY w:82 h:8 title:@"Middle part"
	                     rightAligned:NO];
	row.middleLabel.alignment = NSTextAlignmentCenter;
	[self registerControl:row.middleLabel forId:ids.middleLabel];
	row.rightLabel = [self labelAtX:349 y:captionY w:81 h:8 title:@"Right part"
	                   rightAligned:NO];
	row.rightLabel.alignment = NSTextAlignmentCenter;
	[self registerControl:row.rightLabel forId:ids.rightLabel];

	row.leftEdit = [self editAtX:164 y:editY w:85 h:12];
	[self registerControl:row.leftEdit forId:ids.leftEdit];
	row.middleEdit = [self editAtX:255 y:editY w:86 h:12];
	row.middleEdit.alignment = NSTextAlignmentCenter;   // ES_CENTER
	[self registerControl:row.middleEdit forId:ids.middleEdit];
	row.rightEdit = [self editAtX:347 y:editY w:85 h:12];
	row.rightEdit.alignment = NSTextAlignmentRight;     // ES_RIGHT
	[self registerControl:row.rightEdit forId:ids.rightEdit];

	row.fontNameCombo = [self dropDownAtX:164 y:comboY w:134
	                              action:@selector(fontComboChanged:)];
	[self registerControl:row.fontNameCombo forId:ids.nameCombo];
	row.fontSizeCombo = [self dropDownAtX:302 y:comboY w:31
	                                action:@selector(fontComboChanged:)];
	[self registerControl:row.fontSizeCombo forId:ids.sizeCombo];

	row.boldCheck = [self checkAtX:338 y:checkY w:47 h:10 title:@"Bold"
	                       action:@selector(fontStyleCheckChanged:)];
	[self registerControl:row.boldCheck forId:ids.boldCheck];
	row.italicCheck = [self checkAtX:388 y:checkY w:50 h:10 title:@"Italic"
	                        action:@selector(fontStyleCheckChanged:)];
	[self registerControl:row.italicCheck forId:ids.italicCheck];

	return row;
}

// WM_INITDIALOG (cpp:5238-5329).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();
	PrintSettings &prSet = nppParam.getNppGUI()._printSettings;

	_lineNumberCheck.state = prSet._printLineNumber
		? NSControlStateValueOn : NSControlStateValueOff;
	_formFeedCheck.state = prSet._printFormFeedPageBreak
		? NSControlStateValueOn : NSControlStateValueOff;

	// The _printOption → radio switch (cpp:5246-5262). Its `int ID2Check = 0`
	// default means "no radio checked": SC_PRINT_COLOURONWHITEDEFAULTBG is out
	// of the reader's range, so it can only come from a hand-edited config.
	// AppKit's radio group needs the explicit clear the reference's
	// BM_SETCHECK-on-one-control does not.
	_wysiwygRadio.state = NSControlStateValueOff;
	_invertRadio.state = NSControlStateValueOff;
	_bwRadio.state = NSControlStateValueOff;
	_noBgRadio.state = NSControlStateValueOff;
	NSButton *optionRadio = nil;
	switch (prSet._printOption)
	{
		case SC_PRINT_NORMAL:       optionRadio = _wysiwygRadio; break;
		case SC_PRINT_INVERTLIGHT:  optionRadio = _invertRadio;  break;
		case SC_PRINT_BLACKONWHITE: optionRadio = _bwRadio;      break;
		case SC_PRINT_COLOURONWHITE: optionRadio = _noBgRadio;   break;
		default: break;
	}
	if (optionRadio)
		optionRadio.state = NSControlStateValueOn;

	// SetDlgItemInt x4 (cpp:5264-5267) + the six pattern edits (:5268-5273).
	_marginTopEdit.integerValue = (NSInteger)prSet._marge.top;
	_marginLeftEdit.integerValue = (NSInteger)prSet._marge.left;
	_marginRightEdit.integerValue = (NSInteger)prSet._marge.right;
	_marginBottomEdit.integerValue = (NSInteger)prSet._marge.bottom;

	_headerRow.leftEdit.stringValue = NppNSStringFromW(prSet._headerLeft);
	_headerRow.middleEdit.stringValue = NppNSStringFromW(prSet._headerMiddle);
	_headerRow.rightEdit.stringValue = NppNSStringFromW(prSet._headerRight);
	_footerRow.leftEdit.stringValue = NppNSStringFromW(prSet._footerLeft);
	_footerRow.middleEdit.stringValue = NppNSStringFromW(prSet._footerMiddle);
	_footerRow.rightEdit.stringValue = NppNSStringFromW(prSet._footerRight);

	// The two font-size combos get "6" … "14" (cpp:5275-5281), the two
	// font-name combos the whole font list (:5282-5290).
	for (NppPrintHFRow *row in @[ _headerRow, _footerRow ])
	{
		// The reference fills these in WM_INITDIALOG, which a sub-dialog gets
		// once; the port's readValues runs on every page switch, so each combo
		// starts empty here (the same reason the MISC page's three combos do).
		[row.fontSizeCombo removeAllItems];
		NSMutableArray<NSString *> *sizes = [NSMutableArray array];
		for (int i = 6; i < 15; ++i)
			[sizes addObject:[NSString stringWithFormat:@"%d", i]];
		[row.fontSizeCombo addItemsWithTitles:sizes];

		[row.fontNameCombo removeAllItems];
		NSMutableArray<NSString *> *names = [NSMutableArray array];
		for (const std::wstring &family : nppParam.getFontList())
			[names addObject:NppNSStringFromW(family)];
		[row.fontNameCombo addItemsWithTitles:names];
	}

	// CB_FINDSTRINGEXACT on the font name, CB_ERR falling back to index 0
	// (cpp:5292-5299), then CB_SETCURSEL.
	const NSInteger headerFont =
		[_headerRow.fontNameCombo indexOfItemWithTitle:
			NppNSStringFromW(prSet._headerFontName)];
	[_headerRow.fontNameCombo
		selectItemAtIndex:(headerFont != NSNotFound ? headerFont : 0)];
	const NSInteger footerFont =
		[_footerRow.fontNameCombo indexOfItemWithTitle:
			NppNSStringFromW(prSet._footerFontName)];
	[_footerRow.fontNameCombo
		selectItemAtIndex:(footerFont != NSNotFound ? footerFont : 0)];

	// CB_SELECTSTRING of "%d" of the size (cpp:5301-5304). A size outside
	// 6…14 — the factory 0 included — matches nothing, and CB_SELECTSTRING
	// leaves the box with no selection rather than wrapping to the first item.
	NSString *headerSize =
		[NSString stringWithFormat:@"%d", prSet._headerFontSize];
	if ([_headerRow.fontSizeCombo indexOfItemWithTitle:headerSize] != NSNotFound)
		[_headerRow.fontSizeCombo selectItemWithTitle:headerSize];
	else
		[_headerRow.fontSizeCombo selectItemAtIndex:-1];
	NSString *footerSize =
		[NSString stringWithFormat:@"%d", prSet._footerFontSize];
	if ([_footerRow.fontSizeCombo indexOfItemWithTitle:footerSize] != NSNotFound)
		[_footerRow.fontSizeCombo selectItemWithTitle:footerSize];
	else
		[_footerRow.fontSizeCombo selectItemAtIndex:-1];

	// The four style checks read the FONTSTYLE_* bits (cpp:5306-5309).
	_headerRow.boldCheck.state = (prSet._headerFontStyle & FONTSTYLE_BOLD)
		? NSControlStateValueOn : NSControlStateValueOff;
	_headerRow.italicCheck.state = (prSet._headerFontStyle & FONTSTYLE_ITALIC)
		? NSControlStateValueOn : NSControlStateValueOff;
	_footerRow.boldCheck.state = (prSet._footerFontStyle & FONTSTYLE_BOLD)
		? NSControlStateValueOn : NSControlStateValueOff;
	_footerRow.italicCheck.state = (prSet._footerFontStyle & FONTSTYLE_ITALIC)
		? NSControlStateValueOn : NSControlStateValueOff;

	// The variable list (cpp:5311-5327) + CB_SETCURSEL 0.
	[_variableCombo removeAllItems];
	[_variableCombo addItemsWithTitles:@[ @"Full file name path", @"File name",
		@"File directory", @"Page", @"Short date format", @"Long date format",
		@"Time" ]];
	[_variableCombo selectItemAtIndex:0];
}

// EN_CHANGE (cpp:5369-5432). The four margin edits read the control as an
// integer (GetDlgItemInt, and the port's integerValue is that parse — an
// unparseable field reads 0, exactly like the reference's ES_NUMBER edit
// refusing the keystroke in the first place). The default branch is the
// reference's: it remembers the focused edit, mirrors its text into the preview
// panel and stores the trimmed pattern for the six header/footer edits only.
- (void)textChanged:(NSTextField *)field
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	PrintSettings &prSet = nppGUI._printSettings;

	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlPrintEditMarginLeft:
			prSet._marge.left = (long)field.integerValue;
			return;
		case NppPrefCtrlPrintEditMarginRight:
			prSet._marge.right = (long)field.integerValue;
			return;
		case NppPrefCtrlPrintEditMarginTop:
			prSet._marge.top = (long)field.integerValue;
			return;
		case NppPrefCtrlPrintEditMarginBottom:
			prSet._marge.bottom = (long)field.integerValue;
			return;
		default:
			break;
	}

	_focusedEditCtrl = field;                       // cpp:5393
	_viewPanel.stringValue = field.stringValue;     // :5395 WM_SETTEXT

	const NSInteger cid = [self controlIdForView:field];
	std::wstring text = NppWStringFromNSString(field.stringValue);
	switch (cid)
	{
		case NppPrefCtrlPrintEditHeaderLeft:
			prSet._headerLeft = text;
			trim(prSet._headerLeft);
			return;
		case NppPrefCtrlPrintEditHeaderMiddle:
			prSet._headerMiddle = text;
			trim(prSet._headerMiddle);
			return;
		case NppPrefCtrlPrintEditHeaderRight:
			prSet._headerRight = text;
			trim(prSet._headerRight);
			return;
		case NppPrefCtrlPrintEditFooterLeft:
			prSet._footerLeft = text;
			trim(prSet._footerLeft);
			return;
		case NppPrefCtrlPrintEditFooterMiddle:
			prSet._footerMiddle = text;
			trim(prSet._footerMiddle);
			return;
		case NppPrefCtrlPrintEditFooterRight:
			prSet._footerRight = text;
			trim(prSet._footerRight);
			return;
		default:
			return;   // cpp:5429 — return FALSE
	}
}

// EN_SETFOCUS (cpp:5434-5462) — controlTextDidBeginEditing:. The focused-edit
// record is written *before* the mapping switch, so a margin edit lands there
// too (the reference's cpp:5438 does the same, which is why the Add button can
// splice a macro into a margin field). The preview pair only follows the six
// pattern edits: the title is the group box's text, a space, the caption's text,
// with the '&' mnemonic markers removed — purgeMenuItemString's job on Windows,
// and the port's titles never carried them.
- (void)controlTextDidBeginEditing:(NSNotification *)notification
{
	NSTextField *field = notification.object;
	if (![field isKindOfClass:[NSTextField class]])
		return;

	_focusedEditCtrl = field;

	NppPrintHFRow *row = nil;
	NSTextField *caption = nil;
	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlPrintEditHeaderLeft:
			row = _headerRow; caption = row.leftLabel; break;
		case NppPrefCtrlPrintEditHeaderMiddle:
			row = _headerRow; caption = row.middleLabel; break;
		case NppPrefCtrlPrintEditHeaderRight:
			row = _headerRow; caption = row.rightLabel; break;
		case NppPrefCtrlPrintEditFooterLeft:
			row = _footerRow; caption = row.leftLabel; break;
		case NppPrefCtrlPrintEditFooterMiddle:
			row = _footerRow; caption = row.middleLabel; break;
		case NppPrefCtrlPrintEditFooterRight:
			row = _footerRow; caption = row.rightLabel; break;
		default:
			return;
	}

	_viewPanel.stringValue = field.stringValue;
	_whichPartLabel.stringValue =
		[NSString stringWithFormat:@"%@ %@", row.groupTitle, caption.stringValue];
}

// IDC_CHECK_PRINTLINENUM / IDC_CHECK_PRINTFORMFEED (cpp:5519-5525).
- (void)printCheckChanged:(NSButton *)sender
{
	PrintSettings &prSet = NppParameters::getInstance().getNppGUI()._printSettings;
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	if ([self controlIdForView:sender] == NppPrefCtrlPrintLineNumber)
		prSet._printLineNumber = isChecked;
	else
		prSet._printFormFeedPageBreak = isChecked;
}

// The four colour radios (cpp:5527-5541).
- (void)colourRadioChanged:(NSButton *)sender
{
	PrintSettings &prSet = NppParameters::getInstance().getNppGUI()._printSettings;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlPrintRadioWYSIWYG: prSet._printOption = SC_PRINT_NORMAL; break;
		case NppPrefCtrlPrintRadioInvert:
			prSet._printOption = SC_PRINT_INVERTLIGHT; break;
		case NppPrefCtrlPrintRadioBW:
			prSet._printOption = SC_PRINT_BLACKONWHITE; break;
		case NppPrefCtrlPrintRadioNoBg:
			prSet._printOption = SC_PRINT_COLOURONWHITE; break;
		default: break;
	}
}

// IDC_CHECK_HBOLD / HITALIC / FBOLD / FITALIC (cpp:5542-5556) — each one
// *toggles* the bit (::^=) instead of reading the control, verbatim.
- (void)fontStyleCheckChanged:(NSButton *)sender
{
	PrintSettings &prSet = NppParameters::getInstance().getNppGUI()._printSettings;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlPrintCheckHeaderBold:
			prSet._headerFontStyle ^= FONTSTYLE_BOLD; break;
		case NppPrefCtrlPrintCheckHeaderItalic:
			prSet._headerFontStyle ^= FONTSTYLE_ITALIC; break;
		case NppPrefCtrlPrintCheckFooterBold:
			prSet._footerFontStyle ^= FONTSTYLE_BOLD; break;
		case NppPrefCtrlPrintCheckFooterItalic:
			prSet._footerFontStyle ^= FONTSTYLE_ITALIC; break;
		default: break;
	}
}

// CBN_SELCHANGE on the four combos (cpp:5464-5501). The name combos store the
// selected item's data (the font family); the size combos parse the item's text
// and refuse anything 3 characters or longer — the list is 6…14, so that guard
// only ever rejects a value the list could not hold.
- (void)fontComboChanged:(NSPopUpButton *)sender
{
	PrintSettings &prSet = NppParameters::getInstance().getNppGUI()._printSettings;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlPrintComboHeaderFontName:
			prSet._headerFontName = NppWStringFromNSString(sender.titleOfSelectedItem);
			break;
		case NppPrefCtrlPrintComboFooterFontName:
			prSet._footerFontName = NppWStringFromNSString(sender.titleOfSelectedItem);
			break;

		case NppPrefCtrlPrintComboHeaderFontSize:
		case NppPrefCtrlPrintComboFooterFontSize:
		{
			NSString *title = sender.titleOfSelectedItem ?: @"";
			if (title.length >= 3)
				return;
			const int size = (int)[title intValue];   // "" -> 0, else wcstol
			if ([self controlIdForView:sender] == NppPrefCtrlPrintComboHeaderFontSize)
				prSet._headerFontSize = size;
			else
				prSet._footerFontSize = size;
			break;
		}

		case NppPrefCtrlPrintComboVariableList:
			// case IDC_COMBO_VARLIST: break (cpp:5503-5506) — the selection is
			// only read by the Add button.
		default:
			break;
	}
}

// IDC_COMBO_VARLIST's CBN_SELCHANGE is a no-op, so the combo needs its own
// action target (the base builder wires one) — the body is the reference's
// empty case.
- (void)variableComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
}

// IDC_BUTTON_ADDVAR (cpp:5558-5591) — splice the selected macro over the
// focused edit's selection. With no focused edit there is nothing to do, and a
// selection past the end of the text collapses to the end (cpp:5579-5580).
// The write goes through the page's shared EN_CHANGE helper afterwards, the
// port's standing rule for a programmatic control write (see the Default
// Directory page's browseClicked: for the same decision).
- (void)addVariableClicked:(NSButton *)sender
{
	(void)sender;
	if (!_focusedEditCtrl)
		return;

	const NSInteger selIndex = [_variableCombo indexOfSelectedItem];
	if (selIndex < 0 || (NSUInteger)selIndex >= _varList.count)
		return;
	NSString *varStr = _varList[(NSUInteger)selIndex];

	NSString *str = _focusedEditCtrl.stringValue;
	NSUInteger strLen = str.length;

	// EM_GETSEL. A momentary push button does not take the first responder, so
	// the field editor is still the window's during the click and its selection
	// is the edit's caret; with no text view focused the selection is (0,0),
	// which is what EM_GETSEL reports for a never-focused edit too.
	NSResponder *resp = [self.window firstResponder];
	NSText *editor = [resp isKindOfClass:[NSText class]] ? (NSText *)resp : nil;
	NSRange sel = NSMakeRange(0, 0);
	if ([editor respondsToSelector:@selector(selectedRange)])
		sel = [editor selectedRange];
	if (sel.location == NSNotFound || sel.location > strLen ||
	    (sel.location + sel.length) > strLen)
		sel = NSMakeRange(strLen, 0);

	NSString *str2Set = [str stringByReplacingCharactersInRange:sel
	                                                withString:varStr];
	_focusedEditCtrl.stringValue = str2Set;
	[self textChanged:_focusedEditCtrl];
}

@end


// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_BACKUP (preference.rc:455-480, BackupSubDlg
// cpp:5600-5861) — Phase 57.
//
// The page owns the session-snapshot half of the model (NppAppDefaults'
// _rememberLastSession / _isSnapshotMode / _snapshotBackupTiming /
// _keepSessionAbsentFileEntries, the port's NppGUI stand-in) and the
// backup-on-save half (_backup / _useDir / _backupDir). Both halves are read
// live by their consumers — the snapshot timer, the session load/save and
// fileSave's backup-before-save step — so the only message the page sends is
// NPPM_INTERNAL_ENABLESNAPSHOT, exactly like the reference's BackupSubDlg.
//
// The two "statics follow a checkbox" cases are the reference's own trick
// (WM_CTLCOLORSTATIC + onCtlColorDlgStaticText instead of EnableWindow, which
// would draw blurry text): the three snapshot captions follow the snapshot
// checkbox, and "Directory:" follows the None radio *and* the custom-dir
// checkbox. The port paints the same two states through the label's ink.
// ---------------------------------------------------------------------------

@interface NppBackupPreferencePage : NppPreferencePage
@end

@implementation NppBackupPreferencePage {
	NSButton *_rememberSessionCheck;     // IDC_CHECK_REMEMBERSESSION
	NSButton *_snapshotCheck;            // IDC_BACKUPDIR_RESTORESESSION_CHECK
	NSTextField *_snapshotEveryLabel;    // IDD_BACKUPDIR_RESTORESESSION_STATIC1
	NSTextField *_snapshotTimingEdit;    // IDC_BACKUPDIR_RESTORESESSION_EDIT
	NSTextField *_snapshotSecondsLabel;  // IDD_BACKUPDIR_RESTORESESSION_STATIC2
	NSTextField *_backupPathLabel;       // IDD_BACKUPDIR_RESTORESESSION_PATHLABEL_STATIC
	NSTextField *_backupPathEdit;        // IDD_BACKUPDIR_RESTORESESSION_PATH_EDIT
	NSButton *_keepAbsentCheck;          // IDC_CHECK_KEEPABSENTFILESINSESSION
	NSButton *_backupNoneRadio;          // IDC_RADIO_BKNONE
	NSButton *_backupSimpleRadio;        // IDC_RADIO_BKSIMPLE
	NSButton *_backupVerboseRadio;       // IDC_RADIO_BKVERBOSE
	NppGroupBoxView *_customDirBox;      // IDC_BACKUPDIR_USERCUSTOMDIR_GRPSTATIC
	NSButton *_customDirCheck;           // IDC_BACKUPDIR_CHECK
	NSTextField *_customDirLabel;        // IDD_BACKUPDIR_STATIC
	NSTextField *_backupDirEdit;         // IDC_BACKUPDIR_EDIT
	NSButton *_browseButton;             // IDD_BACKUPDIR_BROWSE_BUTTON
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Session snapshot and periodic backup" 79,1,289,98.
		[self groupBoxAtX:79 y:1 w:289 h:98
		            title:@"Session snapshot and periodic backup" centered:YES];
		_rememberSessionCheck = [self checkAtX:85 y:14 w:270 h:10
		                                 title:@"Remember current session for next launch"
		                               action:@selector(rememberSessionCheckChanged:)];
		[self registerControl:_rememberSessionCheck forId:NppPrefCtrlCheckRememberSession];
		_snapshotCheck = [self checkAtX:85 y:29 w:270 h:10
		                          title:@"Enable session snapshot and periodic backup"
		                        action:@selector(snapshotCheckChanged:)];
		[self registerControl:_snapshotCheck forId:NppPrefCtrlCheckSnapshot];

		// The timing row: RTEXT 82,46,190,8 + ES_CENTER|ES_NUMBER edit 276,44,
		// 21,12 + LTEXT "seconds" 302,46,66,8.
		_snapshotEveryLabel = [self labelAtX:82 y:46 w:190 h:8
		                               title:@"Trigger backup on modification in every"
		                        rightAligned:YES];
		[self registerControl:_snapshotEveryLabel forId:NppPrefCtrlSnapshotEveryLabel];
		_snapshotTimingEdit = [self editAtX:276 y:44 w:21 h:12];
		_snapshotTimingEdit.alignment = NSTextAlignmentCenter;
		[self registerControl:_snapshotTimingEdit forId:NppPrefCtrlEditSnapshotTiming];
		_snapshotSecondsLabel = [self labelAtX:302 y:46 w:66 h:8 title:@"seconds"
		                          rightAligned:NO];
		[self registerControl:_snapshotSecondsLabel forId:NppPrefCtrlSnapshotSecondsLabel];

		// The read-only backup path row: RTEXT 85,64,61,8 + ES_READONLY edit
		// 153,62,208,12.
		_backupPathLabel = [self labelAtX:85 y:64 w:61 h:8 title:@"Backup path:"
		                     rightAligned:YES];
		[self registerControl:_backupPathLabel forId:NppPrefCtrlBackupPathLabel];
		_backupPathEdit = [self editAtX:153 y:62 w:208 h:12];
		_backupPathEdit.editable = NO;
		[self registerControl:_backupPathEdit forId:NppPrefCtrlStaticBackupPath];

		_keepAbsentCheck = [self checkAtX:85 y:83 w:270 h:10
		                            title:@"Remember inaccessible files from past session"
		                          action:@selector(keepAbsentCheckChanged:)];
		[self registerControl:_keepAbsentCheck forId:NppPrefCtrlCheckKeepAbsentFiles];

		// GROUPBOX "Backup on save" 79,102,289,101 + the three radios.
		[self groupBoxAtX:79 y:102 w:289 h:101 title:@"Backup on save" centered:YES];
		_backupNoneRadio = [self radioAtX:85 y:115 w:87 h:10 title:@"None"
		                          action:@selector(backupRadioChanged:)];
		[self registerControl:_backupNoneRadio forId:NppPrefCtrlRadioBackupNone];
		_backupSimpleRadio = [self radioAtX:85 y:128 w:111 h:10 title:@"Simple backup"
		                           action:@selector(backupRadioChanged:)];
		[self registerControl:_backupSimpleRadio forId:NppPrefCtrlRadioBackupSimple];
		_backupVerboseRadio = [self radioAtX:85 y:141 w:111 h:10 title:@"Verbose backup"
		                            action:@selector(backupRadioChanged:)];
		[self registerControl:_backupVerboseRadio forId:NppPrefCtrlRadioBackupVerbose];

		// The untitled GROUPBOX 89,156,269,37 the rc draws *behind* the custom-
		// dir checkbox at 85,156 — the box's top edge runs through the checkbox
		// row, which is how the reference looks.
		_customDirBox = [self groupBoxAtX:89 y:156 w:269 h:37 title:@"" centered:YES];
		_customDirCheck = [self checkAtX:85 y:156 w:200 h:10
		                           title:@"Custom Backup Directory"
		                         action:@selector(customDirCheckChanged:)];
		[self registerControl:_customDirCheck forId:NppPrefCtrlCheckBackupDir];
		_customDirLabel = [self labelAtX:95 y:173 w:40 h:8 title:@"Directory:"
		                   rightAligned:YES];
		[self registerControl:_customDirLabel forId:NppPrefCtrlBackupDirLabel];
		_backupDirEdit = [self editAtX:141 y:171 w:185 h:12];
		[self registerControl:_backupDirEdit forId:NppPrefCtrlEditBackupDir];
		_browseButton = [self pushAtX:333 y:170 w:16 h:14 title:@"..."
		                      action:@selector(browseBackupDirClicked:)];
		[self registerControl:_browseButton forId:NppPrefCtrlBackupDirBrowseButton];
	}
	return self;
}

// WM_INITDIALOG (cpp:5606-5642).
- (void)loadSettings
{
	NppAppDefaults &gui = nppAppDefaults();

	_rememberSessionCheck.state = gui._rememberLastSession
		? NSControlStateValueOn : NSControlStateValueOff;
	// isSnapshotMode() is the conjunction (snapshot && remember && no -nosession),
	// so the box reports what the feature really does, not the raw flag.
	_snapshotCheck.state = (gui._rememberLastSession && gui.isSnapshotMode())
		? NSControlStateValueOn : NSControlStateValueOff;
	_snapshotTimingEdit.integerValue = (NSInteger)(gui._snapshotBackupTiming / 1000);

	// The reference shows getUserPath() + "\backup\"; the port's config dir is
	// POSIX, and Buffer.cpp:1606-1608 builds the same directory the same way.
	std::wstring backupFilePath = nppAppDefaults()._userPath;
	pathAppend(backupFilePath, L"backup");
	backupFilePath += L"/";
	_backupPathEdit.stringValue = NppNSStringFromW(backupFilePath);

	_keepAbsentCheck.state = gui._keepSessionAbsentFileEntries
		? NSControlStateValueOn : NSControlStateValueOff;

	// The _backup → radio switch (cpp:5618-5632), bak_none the default case.
	_backupNoneRadio.state = NSControlStateValueOff;
	_backupSimpleRadio.state = NSControlStateValueOff;
	_backupVerboseRadio.state = NSControlStateValueOff;
	NSButton *backupRadio = _backupNoneRadio;
	switch (gui._backup)
	{
		case bak_simple:  backupRadio = _backupSimpleRadio;  break;
		case bak_verbose: backupRadio = _backupVerboseRadio; break;
		default: break;
	}
	backupRadio.state = NSControlStateValueOn;

	_customDirCheck.state = gui._useDir ? NSControlStateValueOn : NSControlStateValueOff;
	_backupDirEdit.stringValue = NppNSStringFromW(gui._backupDir);

	[self updateBackupSessionGUI];
	[self updateBackupOnSaveGUI];
}

// updateBackupSessionGUI (cpp:5825-5836) — the two EnableWindow gates plus the
// three captions' ink. The snapshot checkbox itself is gated on "remember", the
// timing edit and the path edit on the snapshot checkbox.
- (void)updateBackupSessionGUI
{
	const BOOL rememberSession = _rememberSessionCheck.state == NSControlStateValueOn;
	const BOOL isSnapshot = _snapshotCheck.state == NSControlStateValueOn;

	_snapshotCheck.enabled = rememberSession ? YES : NO;
	_snapshotTimingEdit.enabled = isSnapshot ? YES : NO;
	_backupPathEdit.enabled = isSnapshot ? YES : NO;

	// redrawDlgItem x3 — in the port the three captions' ink is the redraw.
	NSColor *ink = isSnapshot ? DialogTextColor() : DialogDisabledTextColor();
	for (NSTextField *label in @[ _snapshotEveryLabel, _snapshotSecondsLabel,
	                              _backupPathLabel ])
	{
		((NSTextFieldCell *)label.cell).textColor = ink;
		[label setNeedsDisplay:YES];
	}
}

// updateBackupOnSaveGUI (cpp:5838-5861) — None disables the custom-dir
// checkbox; the checkbox gates the directory edit and the "..." button. The
// dark-mode-only EnableWindow of the untitled group box is the port's
// group-title ink gate, applied unconditionally for the same reason the
// Highlighting page's "Matching" box is (see setSmartMatchingEnabled:).
- (void)updateBackupOnSaveGUI
{
	const BOOL noBackup = _backupNoneRadio.state == NSControlStateValueOn;
	const BOOL isCustomDir = _customDirCheck.state == NSControlStateValueOn;

	_customDirCheck.enabled = noBackup ? NO : YES;
	_backupDirEdit.enabled = (!noBackup && isCustomDir) ? YES : NO;
	_browseButton.enabled = (!noBackup && isCustomDir) ? YES : NO;
	[_customDirBox setEnabledTitle:(!noBackup ? YES : NO)];

	// IDD_BACKUPDIR_STATIC's ink: !noBackup && the custom-dir checkbox
	// (WM_CTLCOLORSTATIC, cpp:5670-5674).
	((NSTextFieldCell *)_customDirLabel.cell).textColor =
		(!noBackup && isCustomDir) ? DialogTextColor() : DialogDisabledTextColor();
	[_customDirLabel setNeedsDisplay:YES];
}

// IDC_CHECK_REMEMBERSESSION (cpp:5749-5759). Turning "remember" off *also* runs
// the snapshot checkbox's handler (the reference's own ::SendMessage
// self-send), which is how _isSnapshotMode lands on false too.
- (void)rememberSessionCheckChanged:(NSButton *)sender
{
	nppAppDefaults()._rememberLastSession = sender.state == NSControlStateValueOn;
	if (!nppAppDefaults()._rememberLastSession)
	{
		_snapshotCheck.state = NSControlStateValueOff;
		[self snapshotCheckChanged:_snapshotCheck];
	}
	[self updateBackupSessionGUI];
}

// IDC_CHECK_KEEPABSENTFILESINSESSION (cpp:5761-5765).
- (void)keepAbsentCheckChanged:(NSButton *)sender
{
	nppAppDefaults()._keepSessionAbsentFileEntries =
		sender.state == NSControlStateValueOn;
}

// IDC_BACKUPDIR_RESTORESESSION_CHECK (cpp:5767-5778) — the flag, the gates, and
// NPPM_INTERNAL_ENABLESNAPSHOT when it lands on.
- (void)snapshotCheckChanged:(NSButton *)sender
{
	nppAppDefaults()._isSnapshotMode = sender.state == NSControlStateValueOn;
	[self updateBackupSessionGUI];

	if (nppAppDefaults()._isSnapshotMode && self.owner.snapshotBackupHandler)
		self.owner.snapshotBackupHandler();
}

// The three Backup-on-save radios (cpp:5780-5799).
- (void)backupRadioChanged:(NSButton *)sender
{
	NppAppDefaults &gui = nppAppDefaults();

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioBackupSimple:
			for (NSButton *r in @[ _backupNoneRadio, _backupSimpleRadio,
			                       _backupVerboseRadio ])
				r.state = r == sender ? NSControlStateValueOn : NSControlStateValueOff;
			gui._backup = bak_simple;
			break;
		case NppPrefCtrlRadioBackupVerbose:
			for (NSButton *r in @[ _backupNoneRadio, _backupSimpleRadio,
			                       _backupVerboseRadio ])
				r.state = r == sender ? NSControlStateValueOn : NSControlStateValueOff;
			gui._backup = bak_verbose;
			break;
		case NppPrefCtrlRadioBackupNone:
			for (NSButton *r in @[ _backupNoneRadio, _backupSimpleRadio,
			                       _backupVerboseRadio ])
				r.state = r == sender ? NSControlStateValueOn : NSControlStateValueOff;
			gui._backup = bak_none;
			break;
		default:
			return;
	}
	[self updateBackupOnSaveGUI];
}

// IDC_BACKUPDIR_CHECK (cpp:5801-5806) — a toggle of the flag, not a read of the
// control (the reference's own `!nppGUI._useDir`).
- (void)customDirCheckChanged:(NSButton *)sender
{
	(void)sender;
	nppAppDefaults()._useDir = !nppAppDefaults()._useDir;
	[self updateBackupOnSaveGUI];
}

// IDD_BACKUPDIR_BROWSE_BUTTON (cpp:5807-5813) — folderBrowser(_hSelf, title,
// IDC_BACKUPDIR_EDIT). Tier-3: the dispatcher's NSOpenPanel chooser; the chosen
// path goes through the same EN_CHANGE body a typed path does.
- (void)browseBackupDirClicked:(NSButton *)sender
{
	(void)sender;
	NppCommandDispatcher *disp = self.owner.dispatcher;
	if (!disp)
		return;

	const std::wstring chosen = [disp folderBrowserWithTitle:
		@"Select a folder as backup directory"];   // "backup-select-folder"
	if (chosen.empty())
		return;

	_backupDirEdit.stringValue = NppNSStringFromW(chosen);
	[self textChanged:_backupDirEdit];
}

// EN_CHANGE (cpp:5694-5725) + EN_KILLFOCUS (cpp:5727-5744).
- (void)textChanged:(NSTextField *)field
{
	if (field == _backupDirEdit)
	{
		// cpp:5698-5703 — WM_GETTEXT passes MAX_PATH, so at most the first 259
		// characters reach _backupDir.
		NSString *text = field.stringValue;
		if (text.length > 259)
			text = [text substringToIndex:259];
		nppAppDefaults()._backupDir = NppWStringFromNSString(text);
		return;
	}

	if (field != _snapshotTimingEdit)
		return;

	NSString *text = field.stringValue;
	if (text.length == 0)
		return;   // cpp:5714-5715 — an empty field changes nothing

	size_t timing = (size_t)field.integerValue * 1000;
	if (timing == 0)
	{
		// cpp:5718-5722 — "0" becomes 1000 ms *and* the field shows 1 again.
		timing = 1000;
		nppAppDefaults()._snapshotBackupTiming = timing;
		_snapshotTimingEdit.integerValue = 1;
		return;
	}
	nppAppDefaults()._snapshotBackupTiming = timing;
}

// EN_KILLFOCUS (cpp:5727-5744) — an empty field is rewritten with the stored
// timing (in seconds).
- (void)controlTextDidEndEditing:(NSNotification *)notification
{
	if (notification.object != _snapshotTimingEdit)
		return;
	if (_snapshotTimingEdit.stringValue.length != 0)
		return;
	_snapshotTimingEdit.integerValue =
		(NSInteger)(nppAppDefaults()._snapshotBackupTiming / 1000);
}

@end


// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_AUTOCOMPLETION (preference.rc:482-523,
// AutoCompletionSubDlg cpp:5864-6229) — Phase 57.
//
// The page owns the auto-completion flags (_autocStatus / _autocFromLen /
// _autocIgnoreNumbers / _autocInsertSelectedUse* / _autocBrief / _funcParams)
// and the auto-insert MatchedPairConf. Both are read live — the engine re-reads
// NppGUI on every character (NppAutoCompletion.cpp:1168-1196) and
// insertMatchedChars takes the conf as an argument — so the page sends no
// messages at all, exactly like the reference's AutoCompletionSubDlg.
//
// Two things make this page more than a bag of checkboxes: the enable checkbox
// owns a nine-control gate whose five captions follow it through their ink
// (WM_CTLCOLORSTATIC, cpp:5994-6012), and the five Auto-Insert checkboxes
// rewrite their own titles — " (" while off, " (  )" while on — so the closed
// pair appears only when the feature is on.
// ---------------------------------------------------------------------------

@interface NppAutoCompletionPreferencePage : NppPreferencePage
@end

@implementation NppAutoCompletionPreferencePage {
	NSButton *_enableCheck;              // IDD_AUTOC_ENABLECHECK
	NSButton *_funcRadio;                // IDD_AUTOC_FUNCRADIO
	NSButton *_wordRadio;                // IDD_AUTOC_WORDRADIO
	NSButton *_bothRadio;                // IDD_AUTOC_BOTHRADIO
	NSButton *_briefCheck;               // IDD_AUTOC_BRIEF_CHECK
	NSButton *_funcParamsCheck;          // IDD_FUNC_CHECK
	NSTextField *_fromLabel;             // IDD_AUTOC_STATIC_FROM
	NSTextField *_fromLenLabel;          // IDD_AUTOC_STATIC_N
	NSTextField *_charLabel;             // IDD_AUTOC_STATIC_CHAR
	NSSlider *_fromLenSlider;            // IDC_AUTOC_CHAR_SLIDER
	NSTextField *_sliderMinLabel;        // IDD_AUTOC_SLIDER_MIN_STATIC
	NSTextField *_sliderMaxLabel;        // IDD_AUTOC_SLIDER_MAX_STATIC
	NppGroupBoxView *_insertKeyBox;      // IDD_AUTOC_USEKEY_GRP_STATIC
	NSButton *_useTabCheck;              // IDD_AUTOC_USETAB
	NSButton *_useEnterCheck;            // IDD_AUTOC_USEENTER
	NSButton *_ignoreNumbersCheck;       // IDD_AUTOC_IGNORENUMBERS
	NSButton *_parenthesesCheck;         // IDD_AUTOCPARENTHESES_CHECK
	NSButton *_bracketsCheck;            // IDD_AUTOCBRACKET_CHECK
	NSButton *_curlyBracketsCheck;       // IDD_AUTOCCURLYBRACKET_CHECK
	NSButton *_doubleQuotesCheck;        // IDD_AUTOC_DOUBLEQUOTESCHECK
	NSButton *_quotesCheck;              // IDD_AUTOC_QUOTESCHECK
	NSButton *_tagCheck;                 // IDD_AUTOCTAG_CHECK
	NSTextField *_pairOpenEdits[3];      // IDC_MACHEDPAIROPEN_EDIT1..3
	NSTextField *_pairCloseEdits[3];     // IDC_MACHEDPAIRCLOSE_EDIT1..3
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Auto-Completion" 81,3,289,105 + the enable check and the
		// three completion radios.
		[self groupBoxAtX:81 y:3 w:289 h:105 title:@"Auto-Completion" centered:YES];
		_enableCheck = [self checkAtX:87 y:16 w:160 h:10
		                         title:@"Enable auto-completion on each input"
		                       action:@selector(enableCheckChanged:)];
		[self registerControl:_enableCheck forId:NppPrefCtrlCheckAutocEnable];
		_funcRadio = [self radioAtX:99 y:31 w:145 h:10 title:@"Function completion"
		                     action:@selector(completionRadioChanged:)];
		[self registerControl:_funcRadio forId:NppPrefCtrlRadioAutocFunc];
		_wordRadio = [self radioAtX:99 y:46 w:145 h:10 title:@"Word completion"
		                   action:@selector(completionRadioChanged:)];
		[self registerControl:_wordRadio forId:NppPrefCtrlRadioAutocWord];
		_bothRadio = [self radioAtX:99 y:61 w:145 h:10
		                      title:@"Function and word completion"
		                    action:@selector(completionRadioChanged:)];
		[self registerControl:_bothRadio forId:NppPrefCtrlRadioAutocBoth];
		_briefCheck = [self checkAtX:87 y:76 w:160 h:10
		                       title:@"Make auto-completion list brief"
		                     action:@selector(briefCheckChanged:)];
		[self registerControl:_briefCheck forId:NppPrefCtrlCheckAutocBrief];
		_funcParamsCheck = [self checkAtX:87 y:93 w:160 h:10
		                           title:@"Function parameters hint on input"
		                         action:@selector(funcParamsCheckChanged:)];
		[self registerControl:_funcParamsCheck forId:NppPrefCtrlCheckFuncParams];

		// The "From N th character" row (243/294/308 at y 16) + the trackbar
		// 281,29,66,13 with its two end labels at 271,30 and 349,30. The slider
		// is the reference's 1..9 range with a page size of 1 (cpp:5875-5878).
		_fromLabel = [self labelAtX:243 y:16 w:47 h:8 title:@"From" rightAligned:YES];
		[self registerControl:_fromLabel forId:NppPrefCtrlAutocFromLabel];
		_fromLenLabel = [self labelAtX:294 y:16 w:8 h:8 title:@"1" rightAligned:NO];
		_fromLenLabel.alignment = NSTextAlignmentCenter;
		[self registerControl:_fromLenLabel forId:NppPrefCtrlAutocFromLenLabel];
		_charLabel = [self labelAtX:308 y:16 w:57 h:8 title:@"th character"
		              rightAligned:NO];
		[self registerControl:_charLabel forId:NppPrefCtrlAutocCharLabel];
		_fromLenSlider = [self sliderAtX:281 y:29 w:66 h:13 min:1 max:9 interval:1
		                          action:@selector(fromLenSliderChanged:)];
		[self registerControl:_fromLenSlider forId:NppPrefCtrlSliderAutocFromLen];
		_sliderMinLabel = [self labelAtX:271 y:30 w:8 h:8 title:@"1" rightAligned:YES];
		[self registerControl:_sliderMinLabel forId:NppPrefCtrlAutocSliderMinLabel];
		_sliderMaxLabel = [self labelAtX:349 y:30 w:8 h:8 title:@"9" rightAligned:NO];
		[self registerControl:_sliderMaxLabel forId:NppPrefCtrlAutocSliderMaxLabel];

		// GROUPBOX "Insert Selection" 266,44,96,43 + TAB/ENTER, and "Ignore
		// numbers" just below it at 266,93 (outside the box, as the rc draws it).
		_insertKeyBox = [self groupBoxAtX:266 y:44 w:96 h:43 title:@"Insert Selection"
		                         centered:YES];
		_useTabCheck = [self checkAtX:272 y:57 w:75 h:10 title:@"TAB"
		                      action:@selector(insertKeyCheckChanged:)];
		[self registerControl:_useTabCheck forId:NppPrefCtrlCheckAutocUseTab];
		_useEnterCheck = [self checkAtX:272 y:72 w:75 h:10 title:@"ENTER"
		                       action:@selector(insertKeyCheckChanged:)];
		[self registerControl:_useEnterCheck forId:NppPrefCtrlCheckAutocUseEnter];
		_ignoreNumbersCheck = [self checkAtX:266 y:93 w:96 h:10 title:@"Ignore numbers"
		                            action:@selector(ignoreNumbersCheckChanged:)];
		[self registerControl:_ignoreNumbersCheck forId:NppPrefCtrlCheckAutocIgnoreNumbers];

		// GROUPBOX "Auto-Insert" 81,114,289,83 + the six pair checks. The rc's
		// own titles are the *unmatched* forms (" (", " [", " {", " "", " '");
		// WM_INITDIALOG appends the closing half of a checked pair.
		[self groupBoxAtX:81 y:114 w:289 h:83 title:@"Auto-Insert" centered:YES];
		_parenthesesCheck = [self checkAtX:98 y:140 w:24 h:10 title:@" ("
		                           action:@selector(autoInsertCheckChanged:)];
		[self registerControl:_parenthesesCheck forId:NppPrefCtrlCheckAutoInsertParen];
		_bracketsCheck = [self checkAtX:98 y:160 w:24 h:10 title:@" ["
		                        action:@selector(autoInsertCheckChanged:)];
		[self registerControl:_bracketsCheck forId:NppPrefCtrlCheckAutoInsertBracket];
		_curlyBracketsCheck = [self checkAtX:98 y:180 w:24 h:10 title:@" {"
		                            action:@selector(autoInsertCheckChanged:)];
		[self registerControl:_curlyBracketsCheck forId:NppPrefCtrlCheckAutoInsertCurly];
		_doubleQuotesCheck = [self checkAtX:142 y:140 w:24 h:10 title:@" \""
		                           action:@selector(autoInsertCheckChanged:)];
		[self registerControl:_doubleQuotesCheck forId:NppPrefCtrlCheckAutoInsertDQuote];
		_quotesCheck = [self checkAtX:142 y:160 w:24 h:10 title:@" '"
		                       action:@selector(autoInsertCheckChanged:)];
		[self registerControl:_quotesCheck forId:NppPrefCtrlCheckAutoInsertQuote];
		_tagCheck = [self checkAtX:142 y:180 w:96 h:10 title:@" html/xml close tag"
		                     action:@selector(tagCheckChanged:)];
		[self registerControl:_tagCheck forId:NppPrefCtrlCheckAutoInsertTag];

		// The three user-defined pairs: the Open/Close captions at 302/340,126,
		// the three "Matched pair N:" captions at 238,140/160/180 and the six
		// ES_CENTER edits (312 / 340 wide 14).
		[self labelAtX:302 y:126 w:25 h:8 title:@"Open" rightAligned:YES];
		[self labelAtX:340 y:126 w:25 h:8 title:@"Close" rightAligned:NO];
		static const CGFloat kPairRows[3] = { 140, 160, 180 };
		static const NSInteger kPairLabels[3] = { NppPrefCtrlMatchedPair1Label,
			NppPrefCtrlMatchedPair2Label, NppPrefCtrlMatchedPair3Label };
		static const NSInteger kPairOpenIds[3] = { NppPrefCtrlMatchedPairOpenEdit1,
			NppPrefCtrlMatchedPairOpenEdit2, NppPrefCtrlMatchedPairOpenEdit3 };
		static const NSInteger kPairCloseIds[3] = { NppPrefCtrlMatchedPairCloseEdit1,
			NppPrefCtrlMatchedPairCloseEdit2, NppPrefCtrlMatchedPairCloseEdit3 };
		for (NSInteger i = 0; i < 3; ++i)
		{
			[self labelAtX:238 y:kPairRows[i] w:70 h:8
			      title:[NSString stringWithFormat:@"Matched pair %ld:", (long)i + 1]
			       rightAligned:YES];
			(void)kPairLabels[i];   // the captions are look-only, not handlers

			// EM_LIMITTEXT 1 (cpp:5943-5948) — one character per field.
			_pairOpenEdits[i] = [self editAtX:312 y:kPairRows[i] - 2 w:14 h:12];
			_pairOpenEdits[i].alignment = NSTextAlignmentCenter;
			NppEditLengthFormatter *openCap = [[NppEditLengthFormatter alloc] init];
			openCap.maxLength = 1;
			[_pairOpenEdits[i] setFormatter:openCap];
			[self registerControl:_pairOpenEdits[i] forId:kPairOpenIds[i]];

			_pairCloseEdits[i] = [self editAtX:340 y:kPairRows[i] - 2 w:14 h:12];
			_pairCloseEdits[i].alignment = NSTextAlignmentCenter;
			NppEditLengthFormatter *closeCap = [[NppEditLengthFormatter alloc] init];
			closeCap.maxLength = 1;
			[_pairCloseEdits[i] setFormatter:closeCap];
			[self registerControl:_pairCloseEdits[i] forId:kPairCloseIds[i]];
		}
	}
	return self;
}

// WM_INITDIALOG (cpp:5870-5981).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	_fromLenLabel.stringValue = [NSString stringWithFormat:@"%u", nppGUI._autocFromLen];
	_fromLenSlider.integerValue = (NSInteger)nppGUI._autocFromLen;

	const BOOL isEnableAutoC = (nppGUI._autocStatus != NppGUI::autoc_none);
	_enableCheck.state = isEnableAutoC ? NSControlStateValueOn : NSControlStateValueOff;

	// The _autocStatus → radio switch (cpp:5884-5892). Its initial value is
	// BOTHRADIO, so autoc_none still lands on the third radio — the gate below
	// is what makes that unreachable to the user.
	_funcRadio.state = NSControlStateValueOff;
	_wordRadio.state = NSControlStateValueOff;
	_bothRadio.state = NSControlStateValueOff;
	NSButton *statusRadio = _bothRadio;
	if (nppGUI._autocStatus == NppGUI::autoc_func)
		statusRadio = _funcRadio;
	else if (nppGUI._autocStatus == NppGUI::autoc_word)
		statusRadio = _wordRadio;
	else if (nppGUI._autocStatus == NppGUI::autoc_both)
		statusRadio = _bothRadio;
	statusRadio.state = NSControlStateValueOn;

	// "Ignore numbers" is only written for the two word-including statuses
	// (cpp:5894-5895); a func-only or disabled page leaves the box as created.
	if (nppGUI._autocStatus == NppGUI::autoc_word ||
	    nppGUI._autocStatus == NppGUI::autoc_both)
	{
		_ignoreNumbersCheck.state = nppGUI._autocIgnoreNumbers
			? NSControlStateValueOn : NSControlStateValueOff;
	}

	_useEnterCheck.state = nppGUI._autocInsertSelectedUseENTER
		? NSControlStateValueOn : NSControlStateValueOff;
	_useTabCheck.state = nppGUI._autocInsertSelectedUseTAB
		? NSControlStateValueOn : NSControlStateValueOff;

	// The eight-control gate (cpp:5901-5916). The reference only ever disables
	// here — WM_INITDIALOG runs once on a freshly created dialog, where
	// everything else is enabled by default — so the port's one-way write is
	// the same state; the enable branch lives in enableCheckChanged:.
	if (!isEnableAutoC)
		[self setAutoCompletionControlsEnabled:NO];

	_briefCheck.state = nppGUI._autocBrief ? NSControlStateValueOn : NSControlStateValueOff;
	_funcParamsCheck.state = nppGUI._funcParams
		? NSControlStateValueOn : NSControlStateValueOff;

	// The six Auto-Insert checks, each with the " (  )" title a checked pair
	// gets (cpp:5921-5941).
	MatchedPairConf &conf = nppGUI._matchedPairConf;
	_parenthesesCheck.state = conf._doParentheses ? NSControlStateValueOn : NSControlStateValueOff;
	if (conf._doParentheses)
		_parenthesesCheck.title = @" (  )";
	_bracketsCheck.state = conf._doBrackets ? NSControlStateValueOn : NSControlStateValueOff;
	if (conf._doBrackets)
		_bracketsCheck.title = @" [  ]";
	_curlyBracketsCheck.state = conf._doCurlyBrackets ? NSControlStateValueOn : NSControlStateValueOff;
	if (conf._doCurlyBrackets)
		_curlyBracketsCheck.title = @" {  }";
	_quotesCheck.state = conf._doQuotes ? NSControlStateValueOn : NSControlStateValueOff;
	if (conf._doQuotes)
		_quotesCheck.title = @" '  '";
	_doubleQuotesCheck.state = conf._doDoubleQuotes ? NSControlStateValueOn : NSControlStateValueOff;
	if (conf._doDoubleQuotes)
		_doubleQuotesCheck.title = @" \"  \"";
	_tagCheck.state = conf._doHtmlXmlTag ? NSControlStateValueOn : NSControlStateValueOff;

	// The three user-defined pairs, at most three of them (cpp:5950-5977). The
	// edits already hold "" from the rc, so a missing pair needs no clear.
	const size_t nbAll = conf._matchedPairs.size();
	const size_t nbMatchedPair = nbAll > 3 ? 3 : nbAll;
	for (size_t i = 0; i < nbMatchedPair; ++i)
	{
		NSString *const openChar =
			[NSString stringWithFormat:@"%C", (unichar)(unsigned char)conf._matchedPairs[i].first];
		NSString *const closeChar =
			[NSString stringWithFormat:@"%C", (unichar)(unsigned char)conf._matchedPairs[i].second];
		_pairOpenEdits[i].stringValue = openChar;
		_pairCloseEdits[i].stringValue = closeChar;
	}
}

// The enable checkbox's control set (cpp:5903-5915 / :6099-6107) — the eight
// controls plus the "Insert Selection" box's title ink (the reference's
// EnableWindow(IDC_AUTOC_USEKEY_GRP_STATIC), which only shows in dark mode
// there, is the port's always-visible title gate). The five captions are the
// WM_CTLCOLORSTATIC pair (cpp:5999-6009).
- (void)setAutoCompletionControlsEnabled:(BOOL)enabled
{
	_funcRadio.enabled = enabled ? YES : NO;
	_wordRadio.enabled = enabled ? YES : NO;
	_bothRadio.enabled = enabled ? YES : NO;
	_briefCheck.enabled = enabled ? YES : NO;
	_useEnterCheck.enabled = enabled ? YES : NO;
	_useTabCheck.enabled = enabled ? YES : NO;
	_ignoreNumbersCheck.enabled = enabled ? YES : NO;
	_fromLenSlider.enabled = enabled ? YES : NO;
	[_insertKeyBox setEnabledTitle:enabled];

	NSColor *ink = enabled ? DialogTextColor() : DialogDisabledTextColor();
	for (NSTextField *label in @[ _fromLabel, _fromLenLabel, _charLabel,
	                              _sliderMinLabel, _sliderMaxLabel ])
	{
		((NSTextFieldCell *)label.cell).textColor = ink;
		[label setNeedsDisplay:YES];
	}
}

// WM_HSCROLL on the trackbar (cpp:6023-6033) — the model value and the number
// between "From" and "th character".
- (void)fromLenSliderChanged:(NSSlider *)sender
{
	NppParameters::getInstance().getNppGUI()._autocFromLen =
		(UINT)sender.integerValue;
	_fromLenLabel.stringValue = [NSString stringWithFormat:@"%ld", (long)sender.integerValue];
}

// IDD_AUTOC_ENABLECHECK (cpp:6075-6122). Enabling picks "both" and clears the
// ignore-numbers flag; disabling clears the three radios *and* the brief flag.
- (void)enableCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL isEnableAutoC = sender.state == NSControlStateValueOn;

	if (isEnableAutoC)
	{
		_bothRadio.state = NSControlStateValueOn;
		_funcRadio.state = NSControlStateValueOff;
		_wordRadio.state = NSControlStateValueOff;
		nppGUI._autocStatus = NppGUI::autoc_both;

		_ignoreNumbersCheck.state = NSControlStateValueOff;
		nppGUI._autocIgnoreNumbers = false;
	}
	else
	{
		_funcRadio.state = NSControlStateValueOff;
		_wordRadio.state = NSControlStateValueOff;
		_bothRadio.state = NSControlStateValueOff;
		_briefCheck.state = NSControlStateValueOff;
		nppGUI._autocBrief = false;
		nppGUI._autocStatus = NppGUI::autoc_none;

		_ignoreNumbersCheck.state = NSControlStateValueOff;
		nppGUI._autocIgnoreNumbers = false;
	}

	[self setAutoCompletionControlsEnabled:isEnableAutoC];
}

// The three completion radios (cpp:6124-6148). "Function completion" also
// takes the two word-only options away.
- (void)completionRadioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	for (NSButton *radio in @[ _funcRadio, _wordRadio, _bothRadio ])
		radio.state = radio == sender ? NSControlStateValueOn : NSControlStateValueOff;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlRadioAutocFunc:
			nppGUI._autocStatus = NppGUI::autoc_func;
			_ignoreNumbersCheck.state = NSControlStateValueOff;
			_ignoreNumbersCheck.enabled = NO;
			nppGUI._autocIgnoreNumbers = false;
			_briefCheck.state = NSControlStateValueOff;
			nppGUI._autocBrief = false;
			break;
		case NppPrefCtrlRadioAutocWord:
			nppGUI._autocStatus = NppGUI::autoc_word;
			_ignoreNumbersCheck.enabled = YES;
			break;
		case NppPrefCtrlRadioAutocBoth:
			nppGUI._autocStatus = NppGUI::autoc_both;
			_ignoreNumbersCheck.enabled = YES;
			break;
		default:
			return;
	}
}

// IDD_AUTOC_USETAB / IDD_AUTOC_USEENTER (cpp:6150-6160).
- (void)insertKeyCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL isChecked = sender.state == NSControlStateValueOn;

	if ([self controlIdForView:sender] == NppPrefCtrlCheckAutocUseEnter)
		nppGUI._autocInsertSelectedUseENTER = isChecked;
	else
		nppGUI._autocInsertSelectedUseTAB = isChecked;
}

// IDD_AUTOC_IGNORENUMBERS (cpp:6162-6166).
- (void)ignoreNumbersCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._autocIgnoreNumbers =
		sender.state == NSControlStateValueOn;
}

// IDD_AUTOC_BRIEF_CHECK (cpp:6168-6172).
- (void)briefCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._autocBrief =
		sender.state == NSControlStateValueOn;
}

// IDD_FUNC_CHECK (cpp:6174-6178).
- (void)funcParamsCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._funcParams =
		sender.state == NSControlStateValueOn;
}

// The five pair checks (cpp:6180-6215) — the flag plus the title swap.
- (void)autoInsertCheckChanged:(NSButton *)sender
{
	MatchedPairConf &conf = NppParameters::getInstance().getNppGUI()._matchedPairConf;
	const BOOL isChecked = sender.state == NSControlStateValueOn;
	const wchar_t *label = L"";

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckAutoInsertParen:
			conf._doParentheses = isChecked;
			label = isChecked ? L" (  )" : L" (";
			break;
		case NppPrefCtrlCheckAutoInsertBracket:
			conf._doBrackets = isChecked;
			label = isChecked ? L" [  ]" : L" [";
			break;
		case NppPrefCtrlCheckAutoInsertCurly:
			conf._doCurlyBrackets = isChecked;
			label = isChecked ? L" {  }" : L" {";
			break;
		case NppPrefCtrlCheckAutoInsertDQuote:
			conf._doDoubleQuotes = isChecked;
			label = isChecked ? L" \"  \"" : L" \"";
			break;
		case NppPrefCtrlCheckAutoInsertQuote:
		default:
			conf._doQuotes = isChecked;
			label = isChecked ? L" '  '" : L" '";
			break;
	}
	sender.title = NppNSStringFromW(label);
}

// IDD_AUTOCTAG_CHECK (cpp:6217-6221).
- (void)tagCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._matchedPairConf._doHtmlXmlTag =
		sender.state == NSControlStateValueOn;
}

// EN_CHANGE on the six user-defined-pair edits (cpp:6037-6070) — the whole list
// is rebuilt from the three rows, and a row only counts when *both* halves are a
// non-empty ASCII character.
- (void)textChanged:(NSTextField *)field
{
	(void)field;
	MatchedPairConf &conf = NppParameters::getInstance().getNppGUI()._matchedPairConf;

	conf._matchedPairs.clear();
	for (NSInteger i = 0; i < 3; ++i)
	{
		NSString *opener = _pairOpenEdits[i].stringValue;
		NSString *closer = _pairCloseEdits[i].stringValue;
		if (opener.length == 0 || closer.length == 0)
			continue;
		const unichar openChar = [opener characterAtIndex:0];
		const unichar closeChar = [closer characterAtIndex:0];
		if (openChar >= 0x80 || closeChar >= 0x80)
			continue;
		conf._matchedPairs.emplace_back((char)openChar, (char)closeChar);
	}
}

@end


// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_DELIMITER (preference.rc:557-577, DelimiterSubDlg
// cpp:6386-6712) — Phase 57.
//
// Two features share the page. The word-character list owns _isWordCharDefault
// and _customWordChars and pushes them to the views through
// NPPM_INTERNAL_SETWORDCHARS; the warning static below the edit is
// detectSpace/getWarningText's space-and-TAB count of the custom list. The
// delimiter-selection trio (_leftmostDelimiter / _rightmostDelimiter /
// _delimiterSelectionOnEntireDocument) is the Ctrl + double click settings; the
// click itself is NppEditorView's SCN_DOUBLECLICK handler.
//
// The page's one unusual layout piece is the pair of "bla bla" captions: the rc
// ships two of them (one single-line, one double-line) at different places, and
// setCtrlsPos shows one and moves the Close edit + caption next to whichever is
// visible. Both are the reference's own literal text — the English resource
// never replaces it — and both are drawn on a strip 30 units darker than the
// page (WM_CTLCOLORSTATIC, cpp:6604-6613).
// ---------------------------------------------------------------------------

@interface NppDelimiterPreferencePage : NppPreferencePage
@end

@implementation NppDelimiterPreferencePage {
	NSButton *_wordCharDefaultRadio;     // IDC_RADIO_WORDCHAR_DEFAULT
	NSButton *_wordCharCustomRadio;      // IDC_RADIO_WORDCHAR_CUSTOM
	NSTextField *_wordCharCustomEdit;    // IDC_WORDCHAR_CUSTOM_EDIT
	NSTextField *_wordCharWarningLabel;  // IDD_STATIC_WORDCHAR_WARNING
	NSTextField *_openDelimiterLabel;    // IDD_STATIC_OPENDELIMITER
	NSTextField *_openDelimiterEdit;     // IDC_EDIT_OPENDELIMITER
	NSTextField *_blablaLabel;           // IDD_STATIC_BLABLA
	NSTextField *_blabla2ndLabel;        // IDD_STATIC_BLABLA2NDLINE
	NSTextField *_closeDelimiterEdit;    // IDC_EDIT_CLOSEDELIMITER
	NSTextField *_closeDelimiterLabel;   // IDD_STATIC_CLOSEDELIMITER
	NSButton *_severalLinesCheck;        // IDD_SEVERALLINEMODEON_CHECK
	CGFloat _gapEditHor;                 // DelimiterSubDlg::_gapEditHor
	CGFloat _gapEditVer;                 // _gapEditVer
	CGFloat _gapText;                    // _gapText
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Word character list" 89,2,268,93. The custom radio is the
		// rc's BS_MULTILINE pair of lines, the second one in parentheses.
		[self groupBoxAtX:89 y:2 w:268 h:93 title:@"Word character list" centered:YES];
		_wordCharDefaultRadio = [self radioAtX:100 y:18 w:250 h:10
		                               title:@"Use default Word character list as it is"
		                             action:@selector(wordCharRadioChanged:)];
		[self registerControl:_wordCharDefaultRadio forId:NppPrefCtrlRadioWordCharDefault];
		_wordCharCustomRadio = [self radioAtX:100 y:32 w:250 h:20
		                               title:@"Add your character as part of word\n"
		                                     @"(don't choose it unless you know what you're doing)"
		                             action:@selector(wordCharRadioChanged:)];
		// BS_MULTILINE | BS_TOP: the two lines stack from the row's top.
		_wordCharCustomRadio.cell.wraps = YES;
		_wordCharCustomRadio.cell.lineBreakMode = NSLineBreakByWordWrapping;
		_wordCharCustomRadio.alignment = NSTextAlignmentLeft;
		[self registerControl:_wordCharCustomRadio forId:NppPrefCtrlRadioWordCharCustom];

		_wordCharCustomEdit = [self editAtX:111 y:54 w:180 h:12];
		[self registerControl:_wordCharCustomEdit forId:NppPrefCtrlEditWordCharCustom];
		[self helpTipAtX:303 y:55 w:10 h:8 tipText:
			@"This allows you to include additional character into current word "
			@"characters while double clicking for selection or searching with "
			@"\"Match whole word only\" option checked."];   // "word-chars-list-tip"
		_wordCharWarningLabel = [self labelAtX:111 y:70 w:210 h:8 title:@""
		                         rightAligned:NO];
		[self registerControl:_wordCharWarningLabel forId:NppPrefCtrlWordCharWarningLabel];

		// GROUPBOX "Delimiter selection settings (Ctrl + Mouse double click)"
		// 89,113,268,70.
		[self groupBoxAtX:89 y:113 w:268 h:70
		            title:@"Delimiter selection settings (Ctrl + Mouse double click)"
		         centered:YES];
		_openDelimiterLabel = [self labelAtX:117 y:128 w:34 h:8 title:@"Open"
		                       rightAligned:YES];
		_openDelimiterEdit = [self editAtX:156 y:126 w:14 h:12];
		_openDelimiterEdit.alignment = NSTextAlignmentRight;   // ES_RIGHT
		[self registerControl:_openDelimiterEdit forId:NppPrefCtrlEditDelimiterOpen];
		_closeDelimiterEdit = [self editAtX:237 y:126 w:14 h:12];
		[self registerControl:_closeDelimiterEdit forId:NppPrefCtrlEditDelimiterClose];
		_closeDelimiterLabel = [self labelAtX:252 y:128 w:47 h:8 title:@"Close"
		                        rightAligned:NO];

		// The two "bla bla" captions, the rc's literal strings, on the darker
		// strip WM_CTLCOLORSTATIC gives them.
		_blablaLabel = [self blablaLabelAtX:172 y:128 w:56 h:8
		                              title:@"bla bla bla bla bla bla"];
		[self registerControl:_blablaLabel forId:NppPrefCtrlDelimiterBlablaLabel];
		_blabla2ndLabel = [self blablaLabelAtX:132 y:148 w:126 h:8
		                                 title:@"bla bla bla bla bla bla bla bla bla "
		                                       @"bla bla bla"];
		[self registerControl:_blabla2ndLabel forId:NppPrefCtrlDelimiterBlabla2ndLabel];

		_severalLinesCheck = [self checkAtX:118 y:166 w:160 h:10
		                             title:@"Allow on several lines"
		                           action:@selector(severalLinesCheckChanged:)];
		[self registerControl:_severalLinesCheck forId:NppPrefCtrlCheckDelimiterMultiLine];
	}
	return self;
}

// The two captions' shared look: SetTextColor(RGB(0,0,0)) +
// SetBkColor(ctrlBg - 30) in light mode (cpp:6604-6613); dark mode takes the
// onCtlColor branch instead, i.e. the plain dialog text on the page colour.
- (NSTextField *)blablaLabelAtX:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h
                          title:(NSString *)title
{
	NSTextField *label = [self labelAtX:x y:y w:w h:h title:title rightAligned:NO];
	if (NppDarkMode::isEnabled())
	{
		label.drawsBackground = NO;
	}
	else
	{
		NSColor *bg = PageBackground();
		label.drawsBackground = YES;
		label.backgroundColor = [NSColor colorWithSRGBRed:
			MAX(bg.redComponent - 30.0 / 255.0, 0.0)
			green:MAX(bg.greenComponent - 30.0 / 255.0, 0.0)
			blue:MAX(bg.blueComponent - 30.0 / 255.0, 0.0)
			alpha:1.0];
		label.textColor = [NSColor blackColor];
	}
	return label;
}

// calcCtrlsPos (cpp:6499-6514) — the three gaps between the visible caption and
// the Close edit/caption, measured off the page's own frames. The reference
// measures in pixels and adds the dialog's 1-px SM_CXEDGE/SM_CYEDGE; the port's
// points are the same 1:1 at the reference's own 96 dpi base.
- (void)calcCtrlsPos
{
	const NSRect blabla = _blablaLabel.frame;
	const NSRect openEdit = _openDelimiterEdit.frame;
	const NSRect openLabel = _openDelimiterLabel.frame;

	const CGFloat kEdge = 1.0;
	_gapEditHor = (blabla.origin.x - NSMaxX(openEdit)) - kEdge;
	_gapEditVer = (blabla.origin.y - openEdit.origin.y) + kEdge;
	_gapText = blabla.origin.x - NSMaxX(openLabel);
}

// setCtrlsPos (cpp:6516-6527) — one caption visible at a time, the Close pair
// parked next to it. SWP_NOSIZE: only the origins move.
- (void)setCtrlsPos:(BOOL)isMultiline
{
	_blabla2ndLabel.hidden = isMultiline ? NO : YES;

	const NSRect rcToUse = (isMultiline ? _blabla2ndLabel : _blablaLabel).frame;
	[_closeDelimiterEdit setFrameOrigin:NSMakePoint(NSMaxX(rcToUse) + _gapEditHor,
	                                                rcToUse.origin.y - _gapEditVer)];
	[_closeDelimiterLabel setFrameOrigin:NSMakePoint(NSMaxX(rcToUse) + _gapText,
	                                                 rcToUse.origin.y)];
}

// WM_INITDIALOG (cpp:6534-571).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	// The two delimiter characters (EM_LIMITTEXT 1 + WM_SETTEXT, cpp:5547-5550).
	_openDelimiterEdit.stringValue =
		[NSString stringWithFormat:@"%C", (unichar)(unsigned char)nppGUI._leftmostDelimiter];
	_closeDelimiterEdit.stringValue =
		[NSString stringWithFormat:@"%C", (unichar)(unsigned char)nppGUI._rightmostDelimiter];
	_severalLinesCheck.state = nppGUI._delimiterSelectionOnEntireDocument
		? NSControlStateValueOn : NSControlStateValueOff;

	[self calcCtrlsPos];
	[self setCtrlsPos:nppGUI._delimiterSelectionOnEntireDocument];

	// The word-character list (cpp:5660-5665). SetDlgItemTextA — the list is an
	// 8-bit string in the model, so the same conversion goes both ways.
	_wordCharCustomEdit.stringValue =
		[NSString stringWithUTF8String:nppGUI._customWordChars.c_str()];
	_wordCharDefaultRadio.state = nppGUI._isWordCharDefault
		? NSControlStateValueOn : NSControlStateValueOff;
	_wordCharCustomRadio.state = nppGUI._isWordCharDefault
		? NSControlStateValueOff : NSControlStateValueOn;
	_wordCharCustomEdit.enabled = nppGUI._isWordCharDefault ? NO : YES;

	[self setWarningIfNeed];
}

// setWarningIfNeed (cpp:6485-6497) — only the custom list can warn, and the
// message is detectSpace's space/TAB count of it.
- (void)setWarningIfNeed
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	NSString *msg = @"";
	if (!nppGUI._isWordCharDefault)
	{
		NSUInteger nbSp = 0;
		NSUInteger nbTab = 0;
		for (char c : nppGUI._customWordChars)
		{
			if (c == ' ')
				++nbSp;
			else if (c == '\t')
				++nbTab;
		}
		msg = [self warningTextWithSpaces:nbSp tabs:nbTab];
	}
	_wordCharWarningLabel.stringValue = msg;
}

// getWarningText (cpp:6399-6483). The four resource pieces the reference
// concatenates are the English resource's own values (nativeLang
// english.xml:1765-1768) — "Be aware: ", "$INT_REPLACE$ space(s)",
// "$INT_REPLACE$ TAB(s)" and "  in your character list." (two spaces). The port
// has no NativeLangSpeaker yet (Phase 61), so those literals stand in for
// getLocalizedStrFromID, which resolves to the same strings in an English
// reference. The "&&" of the C++ source is the resource's single '&'.
- (NSString *)warningTextWithSpaces:(NSUInteger)nbSp tabs:(NSUInteger)nbTab
{
	if (nbSp == 0 && nbTab == 0)
		return @"";

	NSString *begin = @"Be aware: ";
	NSString *end = @"  in your character list.";
	NSString *spaces = [NSString stringWithFormat:@"%lu space(s)", (unsigned long)nbSp];
	NSString *tabs = [NSString stringWithFormat:@"%lu TAB(s)", (unsigned long)nbTab];

	if (nbSp != 0 && nbTab != 0)
		return [NSString stringWithFormat:@"%@%@ and %@%@", begin, spaces, tabs, end];
	if (nbSp != 0)
		return [NSString stringWithFormat:@"%@%@%@", begin, spaces, end];
	return [NSString stringWithFormat:@"%@%@%@", begin, tabs, end];
}

// EN_CHANGE (cpp:6636-6667). The two delimiter edits store the first character
// of the field; the word-char edit stores the whole list, refreshes the warning
// and sends NPPM_INTERNAL_SETWORDCHARS.
- (void)textChanged:(NSTextField *)field
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlEditDelimiterOpen:
		{
			NSString *text = field.stringValue;
			nppGUI._leftmostDelimiter = text.length
				? (char)[text characterAtIndex:0] : (char)0;
			return;
		}
		case NppPrefCtrlEditDelimiterClose:
		{
			NSString *text = field.stringValue;
			nppGUI._rightmostDelimiter = text.length
				? (char)[text characterAtIndex:0] : (char)0;
			return;
		}
		case NppPrefCtrlEditWordCharCustom:
		{
			nppGUI._customWordChars = [field.stringValue UTF8String] ?: "";
			[self setWarningIfNeed];
			if (self.owner.wordCharsHandler)
				self.owner.wordCharsHandler();
			return;
		}
		default:
			return;   // cpp:6665-6666 — return FALSE
	}
}

// IDD_SEVERALLINEMODEON_CHECK (cpp:6673-6681) — the flag, then the layout.
- (void)severalLinesCheckChanged:(NSButton *)sender
{
	const BOOL isChecked = sender.state == NSControlStateValueOn;
	NppParameters::getInstance().getNppGUI()._delimiterSelectionOnEntireDocument =
		isChecked;
	[self setCtrlsPos:isChecked];
}

// IDC_RADIO_WORDCHAR_DEFAULT / IDC_RADIO_WORDCHAR_CUSTOM (cpp:6683-6701). Both
// push the list to the two views; the default branch also *clears* the warning,
// the custom one recomputes it.
- (void)wordCharRadioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL useDefault =
		[self controlIdForView:sender] == NppPrefCtrlRadioWordCharDefault;

	for (NSButton *radio in @[ _wordCharDefaultRadio, _wordCharCustomRadio ])
		radio.state = radio == sender ? NSControlStateValueOn : NSControlStateValueOff;

	nppGUI._isWordCharDefault = useDefault;
	if (self.owner.wordCharsHandler)
		self.owner.wordCharsHandler();
	_wordCharCustomEdit.enabled = useDefault ? NO : YES;

	if (useDefault)
		_wordCharWarningLabel.stringValue = @"";
	else
		[self setWarningIfNeed];
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_SEARCHING (preference.rc:432-456,
// SearchingSubDlg preferenceDlg.cpp:7238-7450) — Phase 58.
//
// The "When Find Dialog is Invoked" page. The two threshold edits are the
// ES_CENTER | ES_NUMBER pair; their EN_CHANGE bodies keep the reference's
// GetDlgItemText truncation (5/6-character buffers) and the clamp ladder
// verbatim, including the re-entrant SetDlgItemInt pass the second keystroke
// guard (newValue == model -> return) exists for. The two extra checkboxes
// bind to the FinderConfig chapter's fields (Phase 28), not new model state.
// ---------------------------------------------------------------------------

@interface NppSearchingPreferencePage : NppPreferencePage
@end

@implementation NppSearchingPreferencePage {
	NSTextField *_inSelThreshLabel;        // IDC_INSELECTION_THRESHOLD_STATIC
	NSTextField *_inSelThreshEdit;         // IDC_INSELECTION_THRESHOLD_EDIT
	NppHelpTipStatic *_inSelThreshTip;     // IDC_INSELECTION_THRESH_QUESTION_BUTTON
	NSButton *_fillDirCheck;               // IDC_CHECK_FILL_DIR_FIELD_FROM_ACTIVE_DOC
	NSButton *_fillFindWhatCheck;          // IDC_CHECK_FILL_FIND_FIELD_WITH_SELECTED
	NppHelpTipStatic *_fillFindWhatTip;    // IDC_FILLFINDWHAT_THRESH_QUESTION_BUTTON
	NSTextField *_fillFindWhatEdit;        // IDC_FILLFINDWHAT_THRESHOLD_EDIT
	NSTextField *_fillFindWhatLabel;       // IDC_FILLFINDWHAT_THRESHOLD_STATIC
	NSButton *_selectCaretCheck;           // IDC_CHECK_FILL_FIND_FIELD_SELECT_CARET
	NSButton *_monospacedCheck;            // IDC_CHECK_MONOSPACEDFONT_FINDDLG
	NSButton *_alwaysVisibleCheck;         // IDC_CHECK_FINDDLG_ALWAYS_VISIBLE
	NSButton *_oncePerLineCheck;           // IDC_CHECK_SHOWONCEPERFOUNDLINE
	NSButton *_fifIgnoreOpenedCheck;       // IDC_CHECK_FIF_IGNOREOPENEDFILES
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "When Find Dialog is Invoked" 31,4,330,94 BS_CENTER.
		[self groupBoxAtX:31 y:4 w:330 h:94
		            title:@"When Find Dialog is Invoked" centered:YES];

		// RTEXT 37,16,210,8 + EDITTEXT 250,15,27,12 (ES_CENTER|ES_NUMBER) +
		// the "(?)" 283,16,10,8.
		_inSelThreshLabel = [self labelAtX:37 y:16 w:210 h:8
		                             title:@"Minimum Size for Auto-Checking \"In selection\":"
		                      rightAligned:YES];
		[self registerControl:_inSelThreshLabel forId:NppPrefCtrlInSelThreshLabel];
		_inSelThreshEdit = [self editAtX:250 y:15 w:27 h:12];
		_inSelThreshEdit.alignment = NSTextAlignmentCenter;   // ES_CENTER
		[self registerControl:_inSelThreshEdit forId:NppPrefCtrlInSelThreshEdit];
		// "searchingInSelThresh-tip" with $INT_REPLACE$ = 1024 (the reference's
		// stringReplace of FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT).
		_inSelThreshTip = [self helpTipAtX:283 y:16 w:10 h:8 tipText:
			[NSString stringWithFormat:
				@"Minimum number of selected characters in edit zone to automatically "
				@"check the \"In selection\" checkbox when the Find dialog is activated. "
				@"The maximum value is %d. Set the value to 0 to disable auto-checking.",
				FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT]];
		[self registerControl:_inSelThreshTip forId:NppPrefCtrlInSelThreshTip];

		[self registerControl:
			[self checkAtX:37 y:39 w:311 h:8
			         title:@"Fill Find in Files Directory Field Based On Active Document"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckFillDirFieldActive];
		_fillDirCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckFillDirFieldActive];

		// The "Fill Find Field with Selected Text" trio (52,69 / 64,68 / 92,69)
		// + the indented caret check (52,84) — all gated on the main check.
		[self registerControl:
			[self checkAtX:37 y:55 w:300 h:10
			         title:@"Fill Find Field with Selected Text"
			       action:@selector(fillFindWhatCheckChanged:)]
		          forId:NppPrefCtrlCheckFillFindWithSel];
		_fillFindWhatCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckFillFindWithSel];
		// "searchingFillFindWhat-tip" with $INT_REPLACE$ = FINDREPLACE_MAXLENGTH - 1.
		_fillFindWhatTip = [self helpTipAtX:52 y:69 w:10 h:8 tipText:
			[NSString stringWithFormat:
				@"Maximum number of selected characters in edit zone to fill "
				@"automatically the \"Find what\" field when the Ctrl-F is triggered. "
				@"The maximum value is %d, which is the maximum size of \"Find what\" "
				@"field, limited by the system.", FINDREPLACE_MAXLENGTH - 1]];
		[self registerControl:_fillFindWhatTip forId:NppPrefCtrlFillFindWhatTip];
		_fillFindWhatEdit = [self editAtX:64 y:68 w:27 h:12];
		_fillFindWhatEdit.alignment = NSTextAlignmentCenter;   // ES_CENTER
		[self registerControl:_fillFindWhatEdit forId:NppPrefCtrlFillFindWhatEdit];
		_fillFindWhatLabel = [self labelAtX:92 y:69 w:260 h:8
		                              title:@": Max Characters to Auto-Fill Find Field from Selection"
		                       rightAligned:NO];
		[self registerControl:_fillFindWhatLabel forId:NppPrefCtrlFillFindWhatLabel];
		[self registerControl:
			[self checkAtX:52 y:84 w:275 h:10
			         title:@"Select Word Under Caret when Nothing Selected"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckFillFindSelectCaret];
		_selectCaretCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckFillFindSelectCaret];

		[self registerControl:
			[self checkAtX:37 y:121 w:350 h:10
			         title:@"Use Monospaced font in Find dialog (Need to restart Textoryx)"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckMonospacedFontFind];
		_monospacedCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckMonospacedFontFind];
		[self registerControl:
			[self checkAtX:37 y:136 w:350 h:10
			         title:@"Find dialog remains open after search that outputs to results window"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckFindDlgAlwaysVis];
		_alwaysVisibleCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckFindDlgAlwaysVis];
		[self registerControl:
			[self checkAtX:37 y:151 w:350 h:10
			         title:@"Search Result window: show only one entry per found line if possible"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckShowOncePerFound];
		_oncePerLineCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckShowOncePerFound];
		// The rc's label carries the non-breaking hyphen (U+2011) of "on-disk".
		[self registerControl:
			[self checkAtX:37 y:166 w:350 h:10
			         title:@"Find in Files: Prefer on\u2011disk file content over open buffers"
			       action:@selector(checkChanged:)]
		          forId:NppPrefCtrlCheckFifIgnoreOpened];
		_fifIgnoreOpenedCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckFifIgnoreOpened];
	}
	return self;
}

// WM_INITDIALOG (cpp:7244-7283).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	_fillFindWhatCheck.state = nppGUI._fillFindFieldWithSelected
		? NSControlStateValueOn : NSControlStateValueOff;
	_selectCaretCheck.state = nppGUI._fillFindFieldSelectCaret
		? NSControlStateValueOn : NSControlStateValueOff;
	_monospacedCheck.state = nppGUI._monospacedFontFindDlg
		? NSControlStateValueOn : NSControlStateValueOff;
	_alwaysVisibleCheck.state = nppGUI._findDlgAlwaysVisible
		? NSControlStateValueOn : NSControlStateValueOff;
	_fillFindWhatEdit.integerValue = nppGUI._fillFindWhatThreshold;

	[self setFillFindWhatEnabled:nppGUI._fillFindFieldWithSelected];

	_oncePerLineCheck.state = nppGUI._finderShowOnlyOneEntryPerFoundLine
		? NSControlStateValueOn : NSControlStateValueOff;
	_fifIgnoreOpenedCheck.state = nppGUI._fif_ignoreunsavedChangesInOpenedFiles
		? NSControlStateValueOn : NSControlStateValueOff;
	_inSelThreshEdit.integerValue = nppGUI._inSelectionAutocheckThreshold;
	_fillDirCheck.state = nppGUI._fillDirFieldFromActiveDoc
		? NSControlStateValueOn : NSControlStateValueOff;
}

// The four EnableWindow hops of cpp:7251-7254/7398-7401. The "(?)" static
// takes the onCtlColorDlgLinkText disabled branch (COLOR_GRAYTEXT,
// cpp:7312-7316) — the port's ink swap, like the History page's ink helper.
- (void)setFillFindWhatEnabled:(BOOL)on
{
	_fillFindWhatTip.enabled = on ? YES : NO;
	_fillFindWhatTip.textColor = on
		? [NSColor colorWithSRGBRed:0x00 / 255.0 green:0x66 / 255.0
		                       blue:0xCC / 255.0 alpha:1.0]           // COLOR_HOTLIGHT
		: [NSColor colorWithSRGBRed:0x80 / 255.0 green:0x80 / 255.0
		                       blue:0x80 / 255.0 alpha:1.0];          // COLOR_GRAYTEXT
	_fillFindWhatEdit.enabled = on ? YES : NO;
	((NSTextFieldCell *)_fillFindWhatLabel.cell).textColor =
		on ? DialogTextColor() : DialogDisabledTextColor();
	[_fillFindWhatLabel setNeedsDisplay:YES];
	_selectCaretCheck.enabled = on ? YES : NO;
}

// GetDlgItemText(_hSelf, id, str, stringSize) — at most stringSize-1
// characters reach the buffer (the reference's 5- and 6-character reads).
- (NSString *)cappedText:(NSTextField *)field size:(NSInteger)stringSize
{
	NSString *text = field.stringValue;
	if ((NSInteger)text.length <= stringSize - 1)
		return text;
	return [text substringToIndex:(NSUInteger)(stringSize - 1)];
}

// EN_CHANGE (cpp:7325-7391). Both edits keep the reference's ladder: the
// truncated read, the empty -> default rewrite, the same-value early return,
// then the clamps (the rewrite re-enters this body, exactly like the
// reference's SetDlgItemInt firing EN_CHANGE again).
- (void)textChanged:(NSTextField *)field
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();

	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlInSelThreshEdit:   // stringSize 5
		{
			if ([self cappedText:field size:5].length == 0)
			{
				_inSelThreshEdit.integerValue = FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT;
				return;
			}
			NSUInteger newValue = (NSUInteger)[field integerValue];
			if (newValue == (NSUInteger)nppGUI._inSelectionAutocheckThreshold)
				return;
			if (newValue > (NSUInteger)FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT)
			{
				_inSelThreshEdit.integerValue = FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT;
				newValue = FINDREPLACE_INSELECTION_THRESHOLD_DEFAULT;
			}
			nppGUI._inSelectionAutocheckThreshold = (int)newValue;
			return;
		}
		case NppPrefCtrlFillFindWhatEdit:   // stringSize 6
		{
			if ([self cappedText:field size:6].length == 0)
			{
				_fillFindWhatEdit.integerValue = FILL_FINDWHAT_THRESHOLD_DEFAULT;
				return;
			}
			NSUInteger newValue = (NSUInteger)[field integerValue];
			if (newValue == (NSUInteger)nppGUI._fillFindWhatThreshold)
				return;
			if (newValue >= (NSUInteger)FINDREPLACE_MAXLENGTH)
			{
				newValue = FINDREPLACE_MAXLENGTH - 1;
				_fillFindWhatEdit.integerValue = (int)newValue;
			}
			if (newValue == 0)
			{
				newValue = 1;
				_fillFindWhatEdit.integerValue = (int)newValue;
			}
			nppGUI._fillFindWhatThreshold = (int)newValue;
			return;
		}
		default:
			return;   // cpp:7448 — return FALSE
	}
}

// The five plain checkboxes (cpp:7417-7443).
- (void)checkChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL on = sender.state == NSControlStateValueOn;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckMonospacedFontFind:
			nppGUI._monospacedFontFindDlg = on;   // cpp:7417-7420
			return;
		case NppPrefCtrlCheckFindDlgAlwaysVis:
			nppGUI._findDlgAlwaysVisible = on;    // cpp:7422-7425
			return;
		case NppPrefCtrlCheckShowOncePerFound:
			nppGUI._finderShowOnlyOneEntryPerFoundLine = on;   // cpp:7427-7430
			return;
		case NppPrefCtrlCheckFifIgnoreOpened:
			nppGUI._fif_ignoreunsavedChangesInOpenedFiles = on; // cpp:7432-7435
			return;
		case NppPrefCtrlCheckFillFindSelectCaret:
			nppGUI._fillFindFieldSelectCaret = on;  // cpp:7437-7440
			return;
		case NppPrefCtrlCheckFillDirFieldActive:
			nppGUI._fillDirFieldFromActiveDoc = on; // cpp:7442-7445
			return;
		default:
			return;
	}
}

// IDC_CHECK_FILL_FIND_FIELD_WITH_SELECTED (cpp:7396-7415) — the flag, the
// four-control gate, and the caret check's *unchecked* fall-through (the
// reference clears both the control and the model when the main check goes
// off).
- (void)fillFindWhatCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	nppGUI._fillFindFieldWithSelected = sender.state == NSControlStateValueOn;
	[self setFillFindWhatEnabled:nppGUI._fillFindFieldWithSelected];
	if (!nppGUI._fillFindFieldWithSelected)
	{
		_selectCaretCheck.state = NSControlStateValueOff;
		nppGUI._fillFindFieldSelectCaret = false;
	}
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_MULTIINSTANCE (preference.rc:525-556,
// MultiInstanceSubDlg preferenceDlg.cpp:6232-6384) — Phase 58.
//
// The three instance-mode radios, the eight "Remember panel state" checks and
// the "Customize insert Date Time" group. The format edit's preview runs the
// ported getDateTimeStrFrom over the reference's Back-to-the-Future stamp
// (preferenceDlg.h:327 _BTTF_time), so the sample under the edit is what the
// inserted text will produce. _multiInstSetting round-trips config.xml; the
// per-instance switch itself is the Windows process model (Tier-4,
// docs/PLATFORM_MAPPING.md).
// ---------------------------------------------------------------------------

@interface NppMultiInstancePreferencePage : NppPreferencePage
@end

@implementation NppMultiInstancePreferencePage {
	NSButton *_sessionInInstRadio;       // IDC_SESSIONININST_RADIO
	NSButton *_multiInstRadio;           // IDC_MULTIINST_RADIO
	NSButton *_monoInstRadio;            // IDC_MONOINST_RADIO
	NSButton *_reverseOrderCheck;        // IDD_DATETIMEFORMAT_REVERSEORDER_CHECK
	NSTextField *_formatEdit;            // IDC_DATETIMEFORMAT_EDIT
	NSTextField *_formatResult;          // IDD_DATETIMEFORMAT_RESULT_STATIC
	NSButton *_keepChecks[8];            // the eight IDC_CHECK_* keep-state rows
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Multi-instance settings *" 11,3,268,71 BS_CENTER + the
		// three radios (the third one BS_MULTILINE | BS_TOP).
		[self groupBoxAtX:11 y:3 w:268 h:71 title:@"Multi-instance settings *"
		         centered:YES];
		_monoInstRadio = [self radioAtX:17 y:16 w:256 h:10
		                          title:@"Default (mono-instance)"
		                        action:@selector(multiInstRadioChanged:)];
		[self registerControl:_monoInstRadio forId:NppPrefCtrlRadioMonoInst];
		_multiInstRadio = [self radioAtX:17 y:31 w:256 h:10
		                           title:@"Always in multi-instance mode"
		                         action:@selector(multiInstRadioChanged:)];
		[self registerControl:_multiInstRadio forId:NppPrefCtrlRadioMultiInst];
		_sessionInInstRadio = [self radioAtX:17 y:46 w:256 h:20
		                              title:@"Open session in a new instance (and save session automatically on exit)"
		                            action:@selector(multiInstRadioChanged:)];
		_sessionInInstRadio.cell.wraps = YES;
		_sessionInInstRadio.cell.lineBreakMode = NSLineBreakByWordWrapping;
		_sessionInInstRadio.alignment = NSTextAlignmentLeft;   // BS_TOP
		[self registerControl:_sessionInInstRadio forId:NppPrefCtrlRadioSessionInInst];

		// GROUPBOX "Customize insert Date Time" 11,80,268,98 BS_CENTER.
		[self groupBoxAtX:11 y:80 w:268 h:98
		            title:@"Customize insert Date Time" centered:YES];
		// The rc's "&&" is the resource's literal '&'.
		[self registerControl:
			[self checkAtX:17 y:93 w:256 h:20
			         title:@"Reverse default date time order (short & long formats)"
			       action:@selector(reverseOrderCheckChanged:)]
		          forId:NppPrefCtrlCheckDateTimeReverse];
		_reverseOrderCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckDateTimeReverse];

		// The two IDC_STATIC sample columns (RTEXT 36,118,77,25 +
		// LTEXT 136,118,94,25) — the factory-format defaults and their BTTF
		// previews, the rc's literal three-liners.
		NSTextField *samples = [self labelAtX:36 y:118 w:77 h:25
		                                title:@"yyyy-MM-dd HH:mm:ss\n"
		                                      @"H:m d/M/yyyy\n"
		                                      @"MMM d, yyyy  tt h:m"
		                         rightAligned:YES];
		samples.cell.wraps = YES;
		samples.cell.lineBreakMode = NSLineBreakByWordWrapping;
		samples.maximumNumberOfLines = 0;
		NSTextField *previews = [self labelAtX:136 y:118 w:94 h:25
		                                 title:@"1985-10-26 16:24:42\n"
		                                       @"16:24 26/10/1985\n"
		                                       @"Oct 26, 1985  PM 4:24"
		                          rightAligned:NO];
		previews.cell.wraps = YES;
		previews.cell.lineBreakMode = NSLineBreakByWordWrapping;
		previews.maximumNumberOfLines = 0;

		[self labelAtX:14 y:148 w:77 h:8 title:@"Custom format:" rightAligned:YES];
		_formatEdit = [self editAtX:92 y:146 w:175 h:12];
		[self registerControl:_formatEdit forId:NppPrefCtrlDateTimeFormatEdit];
		_formatResult = [self labelAtX:94 y:163 w:180 h:8 title:@"" rightAligned:NO];
		[self registerControl:_formatResult forId:NppPrefCtrlDateTimeFormatResult];

		// GROUPBOX "Panel State and [-nosession] *" 288,3,160,175 BS_CENTER +
		// the description + the eight keep checks (294, 55+15n, 134, 10).
		[self groupBoxAtX:288 y:3 w:160 h:175
		            title:@"Panel State and [-nosession] *" centered:YES];
		NSTextField *panelDesc = [self labelAtX:294 y:14 w:150 h:40
		                                  title:@"Remember panel state (panel is open) in other instances "
		                                        @"(multi-instance mode) or when using command line "
		                                        @"parameter [-nosession]"
		                           rightAligned:NO];
		panelDesc.cell.wraps = YES;
		panelDesc.maximumNumberOfLines = 0;
		[self registerControl:panelDesc forId:NppPrefCtrlPanelStateDescLabel];

		struct { NSInteger id; NSString *title; } keepRows[] = {
			{ NppPrefCtrlCheckKeepClipboardHist, @"Clipboard History" },
			{ NppPrefCtrlCheckKeepDocList, @"Document List" },
			{ NppPrefCtrlCheckKeepCharPanel, @"Character Panel" },
			{ NppPrefCtrlCheckKeepFileBrowser, @"Folder as Workspace" },
			{ NppPrefCtrlCheckKeepProjectPanel, @"Project Panels" },
			{ NppPrefCtrlCheckKeepDocMap, @"Document Map" },
			{ NppPrefCtrlCheckKeepFuncList, @"Function List" },
			{ NppPrefCtrlCheckKeepPluginPanel, @"Plugin Panels" },
		};
		for (NSInteger i = 0; i < 8; ++i)
		{
			_keepChecks[i] = [self checkAtX:294 y:55 + 15 * i w:134 h:10
			                          title:keepRows[i].title
			                        action:@selector(keepCheckChanged:)];
			[self registerControl:_keepChecks[i] forId:keepRows[i].id];
		}

		// IDD_STATIC_RESTARTNOTE 15,187,239,20.
		[self registerControl:
			[self labelAtX:15 y:187 w:239 h:20
			            title:@"* The modification of this setting needs to restart Textoryx"
			       rightAligned:NO]
		          forId:NppPrefCtrlMultiInstRestartNote];
	}
	return self;
}

// preferenceDlg.h:327 — const SYSTEMTIME _BTTF_time = {1985, 10, 6, 26,
// 16, 24, 42, 0}: 1985-10-26 16:24:42, the format preview's fixed stamp.
static NSDate *NppBttfDate(void)
{
	NSDateComponents *c = [[NSDateComponents alloc] init];
	c.year = 1985; c.month = 10; c.day = 26;
	c.hour = 16; c.minute = 24; c.second = 42;
	return [NSCalendar.currentCalendar dateFromComponents:c];
}

// WM_INITDIALOG (cpp:6238-6270).
- (void)loadSettings
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	NppAppDefaults &defaults = nppAppDefaults();

	// The eight keep-state checks, in the reference's order.
	bool keepStates[8] = { nppGUI._clipboardHistoryPanelKeepState,
		                   nppGUI._docListKeepState,
		                   nppGUI._charPanelKeepState,
		                   nppGUI._fileBrowserKeepState,
		                   nppGUI._projectPanelKeepState,
		                   nppGUI._docMapKeepState,
		                   nppGUI._funcListKeepState,
		                   nppGUI._pluginPanelKeepState };
	for (NSInteger i = 0; i < 8; ++i)
		_keepChecks[i].state = keepStates[i]
			? NSControlStateValueOn : NSControlStateValueOff;

	const MultiInstSetting setting = nppGUI._multiInstSetting;
	_sessionInInstRadio.state = setting == multiInstOnSession
		? NSControlStateValueOn : NSControlStateValueOff;
	_multiInstRadio.state = setting == multiInst
		? NSControlStateValueOn : NSControlStateValueOff;
	_monoInstRadio.state = setting == monoInst
		? NSControlStateValueOn : NSControlStateValueOff;

	_reverseOrderCheck.state = defaults._dateTimeReverseDefaultOrder
		? NSControlStateValueOn : NSControlStateValueOff;

	_formatEdit.stringValue = NppNSStringFromW(defaults._dateTimeFormat);
	_formatResult.stringValue = NppNSStringFromW(
		NppGetDateTimeStrFrom(defaults._dateTimeFormat, NppBttfDate()));
}

// EN_CHANGE + IDC_DATETIMEFORMAT_EDIT (cpp:6290-6300) — the 256-character
// read, the model store, the BTTF-stamped preview rewrite.
- (void)textChanged:(NSTextField *)field
{
	if ([self controlIdForView:field] != NppPrefCtrlDateTimeFormatEdit)
		return;
	NSString *text = field.stringValue;
	if (text.length > 255)
		text = [text substringToIndex:255];   // GetDlgItemText(input, 256)
	NppAppDefaults &defaults = nppAppDefaults();
	defaults._dateTimeFormat = NppWStringFromNSString(text);
	_formatResult.stringValue = NppNSStringFromW(
		NppGetDateTimeStrFrom(defaults._dateTimeFormat, NppBttfDate()));
}

// IDC_CHECK_* (cpp:6327-6372) — the flag only, per the reference's eight
// identical branches.
- (void)keepCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const bool on = sender.state == NSControlStateValueOn;

	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckKeepClipboardHist:
			nppGUI._clipboardHistoryPanelKeepState = on; break;
		case NppPrefCtrlCheckKeepDocList:
			nppGUI._docListKeepState = on; break;
		case NppPrefCtrlCheckKeepCharPanel:
			nppGUI._charPanelKeepState = on; break;
		case NppPrefCtrlCheckKeepFileBrowser:
			nppGUI._fileBrowserKeepState = on; break;
		case NppPrefCtrlCheckKeepProjectPanel:
			nppGUI._projectPanelKeepState = on; break;
		case NppPrefCtrlCheckKeepDocMap:
			nppGUI._docMapKeepState = on; break;
		case NppPrefCtrlCheckKeepFuncList:
			nppGUI._funcListKeepState = on; break;
		case NppPrefCtrlCheckKeepPluginPanel:
			nppGUI._pluginPanelKeepState = on; break;
		default:
			return;
	}
}

// IDD_DATETIMEFORMAT_REVERSEORDER_CHECK (cpp:6321-6325).
- (void)reverseOrderCheckChanged:(NSButton *)sender
{
	nppAppDefaults()._dateTimeReverseDefaultOrder =
		sender.state == NSControlStateValueOn;
}

// The three radios (cpp:6305-6319) — the dialog manager's autoradio exclusion
// plus the setting store.
- (void)multiInstRadioChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	for (NSButton *radio in @[ _sessionInInstRadio, _multiInstRadio, _monoInstRadio ])
		radio.state = radio == sender ? NSControlStateValueOn : NSControlStateValueOff;

	if (sender == _sessionInInstRadio)
		nppGUI._multiInstSetting = multiInstOnSession;
	else if (sender == _multiInstRadio)
		nppGUI._multiInstSetting = multiInst;
	else
		nppGUI._multiInstSetting = monoInst;
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_CLOUD_LINK (preference.rc:579-611,
// CloudAndLinkSubDlg preferenceDlg.cpp:6713-6922) — Phase 58.
//
// The cloud-settings location and the clickable-link group. The cloud choice
// file (<settings>/cloud/choice) and the five-document first-run copy ride
// the Phase-58 NppParameters cloud API; the settings-folder relocation
// itself happens at the next launch (the reference's restart note). The
// link group drives the addHotSpot engine through the
// NPPM_INTERNAL_UPDATECLICKABLELINKS seam.
// ---------------------------------------------------------------------------

@interface NppCloudAndLinkPreferencePage : NppPreferencePage
@end

@implementation NppCloudAndLinkPreferencePage {
	NSTextField *_cloudWarning;          // IDC_SETTINGSONCLOUD_WARNING_STATIC
	NSButton *_noCloudRadio;             // IDC_NOCLOUD_RADIO
	NSButton *_withCloudRadio;           // IDC_WITHCLOUD_RADIO
	NSTextField *_cloudPathEdit;         // IDC_CLOUDPATH_EDIT
	NSButton *_browseButton;             // IDD_CLOUDPATH_BROWSE_BUTTON
	NppGroupBoxView *_linkGroup;         // IDC_CLICKABLELINK_STATIC
	NSButton *_linkEnableCheck;          // IDC_CHECK_CLICKABLELINK_ENABLE
	NSButton *_noUnderlineCheck;         // IDC_CHECK_CLICKABLELINK_NOUNDERLINE
	NSButton *_fullBoxCheck;             // IDC_CHECK_CLICKABLELINK_FULLBOXMODE
	NSTextField *_uriSchemesLabel;       // IDC_URISCHEMES_STATIC
	NSTextField *_uriSchemesEdit;        // IDC_URISCHEMES_EDIT
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Settings on cloud" 89,2,268,88 BS_CENTER.
		[self groupBoxAtX:89 y:2 w:268 h:88 title:@"Settings on cloud" centered:YES];
		_noCloudRadio = [self radioAtX:125 y:13 w:180 h:10
		                         title:@"No Cloud"
		                       action:@selector(noCloudRadioChanged:)];
		[self registerControl:_noCloudRadio forId:NppPrefCtrlRadioNoCloud];
		_withCloudRadio = [self radioAtX:125 y:28 w:180 h:10
		                           title:@"Set your cloud location path here:"
		                         action:@selector(withCloudRadioChanged:)];
		[self registerControl:_withCloudRadio forId:NppPrefCtrlRadioWithCloud];
		_cloudPathEdit = [self editAtX:134 y:44 w:179 h:12];
		[self registerControl:_cloudPathEdit forId:NppPrefCtrlCloudPathEdit];
		_browseButton = [self pushAtX:320 y:43 w:16 h:14 title:@"..."
		                       action:@selector(browseClicked:)];
		[self registerControl:_browseButton forId:NppPrefCtrlCloudBrowseButton];
		// The warning line (the rc reserves 220x16 for it).
		_cloudWarning = [self labelAtX:131 y:67 w:220 h:16 title:@"" rightAligned:NO];
		_cloudWarning.cell.wraps = YES;
		_cloudWarning.maximumNumberOfLines = 0;
		[self registerControl:_cloudWarning forId:NppPrefCtrlCloudWarningLabel];

		// GROUPBOX "Clickable Link Settings" 89,95,268,90 BS_CENTER.
		_linkGroup = [self groupBoxAtX:89 y:95 w:268 h:90
		                         title:@"Clickable Link Settings" centered:YES];
		[self registerControl:_linkGroup forId:NppPrefCtrlClickableLinkGroup];
		[self registerControl:
			[self checkAtX:123 y:108 w:83 h:10 title:@"Enable"
			       action:@selector(linkEnableCheckChanged:)]
		          forId:NppPrefCtrlCheckLinkEnable];
		_linkEnableCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckLinkEnable];
		[self registerControl:
			[self checkAtX:209 y:108 w:140 h:10 title:@"No underline"
			       action:@selector(linkStyleCheckChanged:)]
		          forId:NppPrefCtrlCheckLinkNoUnderline];
		_noUnderlineCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckLinkNoUnderline];
		[self registerControl:
			[self checkAtX:209 y:122 w:140 h:10 title:@"Enable fullbox mode"
			       action:@selector(linkStyleCheckChanged:)]
		          forId:NppPrefCtrlCheckLinkFullBox];
		_fullBoxCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckLinkFullBox];

		// "URI customized schemes:" 107,137 + the ES_MULTILINE edit 106,148,
		// 238,30 (its 2048-char EM_SETLIMITTEXT is imposed on the read).
		_uriSchemesLabel = [self labelAtX:107 y:137 w:120 h:8
		                            title:@"URI customized schemes:" rightAligned:NO];
		[self registerControl:_uriSchemesLabel forId:NppPrefCtrlUriSchemesLabel];
		_uriSchemesEdit = [self multiLineEditAtX:106 y:148 w:238 h:30];
		[self registerControl:_uriSchemesEdit forId:NppPrefCtrlUriSchemesEdit];
	}
	return self;
}

// WM_INITDIALOG (cpp:6721-6750).
- (void)loadSettings
{
	NppParameters& nppParams = NppParameters::getInstance();
	NppGUI &nppGUI = nppParams.getNppGUI();

	std::wstring errMsg;
	const bool withCloud = nppGUI._cloudPath != L"";
	if (withCloud && !nppDoesDirectoryExist(nppGUI._cloudPath.c_str()))
		errMsg = L"Invalid path";
	_cloudWarning.stringValue = NppNSStringFromW(errMsg);

	_noCloudRadio.state = !withCloud ? NSControlStateValueOn : NSControlStateValueOff;
	_withCloudRadio.state = withCloud ? NSControlStateValueOn : NSControlStateValueOff;
	_cloudPathEdit.stringValue = NppNSStringFromW(nppGUI._cloudPath);
	_cloudPathEdit.enabled = withCloud ? YES : NO;
	_browseButton.enabled = withCloud ? YES : NO;

	const BOOL linkEnable = nppGUI._styleURL != urlDisable;
	const BOOL dontUnderline = nppGUI._styleURL == urlNoUnderLineFg
		|| nppGUI._styleURL == urlNoUnderLineBg;
	const BOOL roundBoxMode = nppGUI._styleURL == urlNoUnderLineBg
		|| nppGUI._styleURL == urlUnderLineBg;
	_uriSchemesEdit.stringValue = NppNSStringFromW(nppGUI._uriSchemes);

	_linkEnableCheck.state = linkEnable ? NSControlStateValueOn : NSControlStateValueOff;
	_noUnderlineCheck.state = dontUnderline ? NSControlStateValueOn : NSControlStateValueOff;
	_fullBoxCheck.state = roundBoxMode ? NSControlStateValueOn : NSControlStateValueOff;
	[self setLinkDependentsEnabled:linkEnable];
}

// The three EnableWindow hops + the URI-schemes caption's ink (the
// WM_CTLCOLORSTATIC branch cpp:6766-6776 paints the enabled/disabled colour
// instead of disabling the static — the port's caption-ink convention).
- (void)setLinkDependentsEnabled:(BOOL)on
{
	_noUnderlineCheck.enabled = on ? YES : NO;
	_fullBoxCheck.enabled = on ? YES : NO;
	_uriSchemesEdit.enabled = on ? YES : NO;
	((NSTextFieldCell *)_uriSchemesLabel.cell).textColor =
		on ? DialogTextColor() : DialogDisabledTextColor();
	[_uriSchemesLabel setNeedsDisplay:YES];
}

// EN_CHANGE (cpp:6787-6824). The cloud path keeps its MAX_PATH read and the
// existence gate; the uri-schemes edit keeps the 2048-character read and the
// UPDATECLICKABLELINKS 0 re-scan.
//
// Tier-2: ::ExpandEnvironmentStrings has no macOS counterpart (%VAR% names
// do not exist in POSIX paths), so the typed path is used as-is — the port's
// documented stand-in for the expansion hop (docs/PLATFORM_MAPPING.md).
- (void)textChanged:(NSTextField *)field
{
	NppParameters& nppParams = NppParameters::getInstance();
	NppGUI &nppGUI = nppParams.getNppGUI();

	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlCloudPathEdit:
		{
			NSString *text = field.stringValue;
			if (text.length > 259)
				text = [text substringToIndex:259];   // WM_GETTEXT MAX_PATH
			const std::wstring inputDirExpanded = NppWStringFromNSString(text);
			if (nppDoesDirectoryExist(inputDirExpanded.c_str()))
			{
				nppGUI._cloudPath = inputDirExpanded;
				nppParams.setCloudChoice(inputDirExpanded.c_str());

				std::wstring warningMsg;
				if (nppParams.isCloudPathChanged())
					warningMsg = L"Please restart Textoryx to take effect.";
				_cloudWarning.stringValue = NppNSStringFromW(warningMsg);
			}
			else if (_withCloudRadio.state == NSControlStateValueOn)
			{
				_cloudWarning.stringValue = @"Invalid path.";
				nppParams.removeCloudChoice();
			}
			return;
		}
		case NppPrefCtrlUriSchemesEdit:
		{
			NSString *text = field.stringValue;
			if (text.length > 2047)
				text = [text substringToIndex:2047];   // uriSchemesMaxLength read
			nppGUI._uriSchemes = NppWStringFromNSString(text);
			[self.owner.dispatcher updateClickableLinks:0];
			return;
		}
		default:
			return;
	}
}

// IDC_NOCLOUD_RADIO (cpp:6831-6848) — clear the path, drop the choice file,
// the restart note when the choice actually changed, then park the edit.
- (void)noCloudRadioChanged:(NSButton *)sender
{
	NppParameters& nppParams = NppParameters::getInstance();
	NppGUI &nppGUI = nppParams.getNppGUI();

	_noCloudRadio.state = NSControlStateValueOn;
	_withCloudRadio.state = NSControlStateValueOff;

	nppGUI._cloudPath = L"";
	nppParams.removeCloudChoice();

	std::wstring warningMsg;
	if (nppParams.isCloudPathChanged())
		warningMsg = L"Please restart Textoryx to take effect.";
	_cloudWarning.stringValue = NppNSStringFromW(warningMsg);

	_cloudPathEdit.stringValue = @"";
	_cloudPathEdit.enabled = NO;
	_browseButton.enabled = NO;
}

// IDC_WITHCLOUD_RADIO (cpp:6850-6858) — the page starts with the "Invalid
// path." warning shown (the typed path must pass the existence gate before
// the choice is stored) and enables the path pair.
- (void)withCloudRadioChanged:(NSButton *)sender
{
	_noCloudRadio.state = NSControlStateValueOff;
	_withCloudRadio.state = NSControlStateValueOn;

	_cloudWarning.stringValue = @"Invalid path.";
	_cloudPathEdit.enabled = YES;
	_browseButton.enabled = YES;
}

// IDD_CLOUDPATH_BROWSE_BUTTON (cpp:6860-6864) — folderBrowser with the
// "cloud-select-folder" message; the chosen folder goes through the same
// EN_CHANGE body a typed path does.
- (void)browseClicked:(NSButton *)sender
{
	(void)sender;
	NppCommandDispatcher *disp = self.owner.dispatcher;
	if (!disp)
		return;

	const std::wstring chosen = [disp folderBrowserWithTitle:
		@"Select a folder from/to where Textoryx reads/writes its settings"];
	if (chosen.empty())
		return;

	_cloudPathEdit.stringValue = NppNSStringFromW(chosen);
	[self textChanged:_cloudPathEdit];
}

// IDC_CHECK_CLICKABLELINK_ENABLE (cpp:6866-6882) — unchecked clears both
// style checks, the dependents follow the flag, the group redraws (the
// dark-mode repaint), the mode flips between urlDisable and the default
// underlined one, and the editor scans are cleared (1) or re-run (0).
- (void)linkEnableCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const BOOL isChecked = sender.state == NSControlStateValueOn;
	if (!isChecked)
	{
		_noUnderlineCheck.state = NSControlStateValueOff;
		_fullBoxCheck.state = NSControlStateValueOff;
	}
	[self setLinkDependentsEnabled:isChecked];
	[_linkGroup setNeedsDisplay:YES];   // redrawDlgItem(IDC_CLICKABLELINK_STATIC)

	nppGUI._styleURL = isChecked ? urlUnderLineFg : urlDisable;
	[self.owner.dispatcher updateClickableLinks:isChecked ? 0 : 1];
}

// The two style checks (cpp:6884-6896) — the 2x2 formula over the four
// urlMode values, then the re-scan.
- (void)linkStyleCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const bool isNoUnderline = _noUnderlineCheck.state == NSControlStateValueOn;
	const bool isRoundBoxMode = _fullBoxCheck.state == NSControlStateValueOn;
	if (isRoundBoxMode)
		nppGUI._styleURL = isNoUnderline ? urlNoUnderLineBg : urlUnderLineBg;
	else
		nppGUI._styleURL = isNoUnderline ? urlNoUnderLineFg : urlUnderLineFg;
	[self.owner.dispatcher updateClickableLinks:0];
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_PERFORMANCE (preference.rc:613-630,
// PerformanceSubDlg preferenceDlg.cpp:6924-7129) — Phase 58.
//
// The Large File Restriction page. The gate disables the size edit and the
// five feature checks; the enable toggle and the two "not allowed anymore"
// branches post the CLEAN{BRACEMATCH,SMARTHILITING} / UPDATECLICKABLELINKS
// messages. The 2047 MB cap is the reference's INT32_MAX arithmetic.
// ---------------------------------------------------------------------------

@interface NppPerformancePreferencePage : NppPreferencePage
@end

@implementation NppPerformancePreferencePage {
	NSTextField *_filesizeLabel;         // IDC_STATIC_PERFORMANCE_FILESIZE
	NSTextField *_filesizeEdit;          // IDC_EDIT_PERFORMANCE_FILESIZE
	NSTextField *_mbLabel;               // IDC_STATIC_PERFORMANCE_MB
	NSButton *_enableCheck;              // IDC_CHECK_PERFORMANCE_ENABLE
	NSButton *_braceMatchCheck;          // IDC_CHECK_PERFORMANCE_ALLOWBRACEMATCH
	NSButton *_autoCompletionCheck;      // IDC_CHECK_PERFORMANCE_ALLOWAUTOCOMPLETION
	NSButton *_smartHiliteCheck;         // IDC_CHECK_PERFORMANCE_ALLOWSMARTHILITE
	NSButton *_wordWrapCheck;            // IDC_CHECK_PERFORMANCE_DEACTIVATEWORDWRAP
	NSButton *_clickableLinkCheck;       // IDC_CHECK_PERFORMANCE_ALLOWCLICKABLELINK
	NSButton *_suppress2GBCheck;         // IDC_CHECK_PERFORMANCE_SUPPRESS2GBWARNING
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "Large File Restriction" 73,7,301,189 BS_CENTER + the (?)
		// tip 217,23,10,8 ("largeFileRestriction-tip", the rc's long text).
		[self groupBoxAtX:73 y:7 w:301 h:189 title:@"Large File Restriction"
		         centered:YES];
		[self registerControl:
			[self helpTipAtX:217 y:23 w:10 h:8 tipText:
				@"Some features may slow performance in large files. These features "
				@"can be auto-disabled on opening a large file. You can customize "
				@"them here.\n\nNOTE:\n1. Modifying options here requires re-open "
				@"currently opened large files to get proper behavior.\n\n2. If "
				@"\"Deactivate Word Wrap globally\" is checked and you open a large "
				@"file, \"Word Wrap\" will be disabled for all files. You can "
				@"re-enable it via menu \"View->Word Wrap\""]
		          forId:NppPrefCtrlPerfTip];

		[self registerControl:
			[self checkAtX:79 y:41 w:290 h:10
			         title:@"Enable Large File Restriction (no syntax highlighting)"
			       action:@selector(enableCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfEnable];
		_enableCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfEnable];

		// RTEXT 75,59,125,8 + EDITTEXT 201,57,24,12 (ES_RIGHT|ES_NUMBER) +
		// LTEXT "MB   (1 - 2046)" 228,59,90,8.
		_filesizeLabel = [self labelAtX:75 y:59 w:125 h:8
		                          title:@"Define Large File Size:" rightAligned:YES];
		[self registerControl:_filesizeLabel forId:NppPrefCtrlPerfFilesizeLabel];
		_filesizeEdit = [self editAtX:201 y:57 w:24 h:12];
		_filesizeEdit.alignment = NSTextAlignmentRight;   // ES_RIGHT
		[self registerControl:_filesizeEdit forId:NppPrefCtrlPerfFilesizeEdit];
		_mbLabel = [self labelAtX:228 y:59 w:90 h:8 title:@"MB   (1 - 2046)"
		                 rightAligned:NO];
		[self registerControl:_mbLabel forId:NppPrefCtrlPerfMbLabel];

		// The five gated checks (127, 80+15n) — the rc's own order.
		[self registerControl:
			[self checkAtX:127 y:80 w:200 h:10
			         title:@"Deactivate Word Wrap globally" action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfWordWrap];
		_wordWrapCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfWordWrap];
		[self registerControl:
			[self checkAtX:127 y:95 w:200 h:10 title:@"Allow Auto-Completion"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfAutoCompletion];
		_autoCompletionCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfAutoCompletion];
		[self registerControl:
			[self checkAtX:127 y:110 w:200 h:10 title:@"Allow Smart Highlighting"
			       action:@selector(smartHiliteCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfSmartHilite];
		_smartHiliteCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfSmartHilite];
		[self registerControl:
			[self checkAtX:127 y:125 w:200 h:10 title:@"Allow Brace Match"
			       action:@selector(braceMatchCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfBraceMatch];
		_braceMatchCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfBraceMatch];
		[self registerControl:
			[self checkAtX:127 y:140 w:200 h:10 title:@"Allow URL Clickable Link"
			       action:@selector(clickableLinkCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfClickableLink];
		_clickableLinkCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfClickableLink];

		// The 2GB warning check 79,178 — shown on the 64-bit build (the
		// reference's archType() != IMAGE_FILE_MACHINE_I386; the port is
		// arm64-only, so the SW_SHOW branch is the only one).
		[self registerControl:
			[self checkAtX:79 y:178 w:280 h:10
			         title:@"Suppress warning when opening \u22652GB files"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckPerfSuppress2GB];
		_suppress2GBCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckPerfSuppress2GB];
	}
	return self;
}

// WM_INITDIALOG (cpp:6930-6960).
- (void)loadSettings
{
	LargeFileRestriction &lfr = nppAppDefaults()._largeFileRestriction;

	_filesizeEdit.integerValue = (NSInteger)(lfr._largeFileSizeDefInByte / 1024 / 1024);
	_enableCheck.state = lfr._isEnabled ? NSControlStateValueOn : NSControlStateValueOff;
	_braceMatchCheck.state = lfr._allowBraceMatch ? NSControlStateValueOn : NSControlStateValueOff;
	_autoCompletionCheck.state = lfr._allowAutoCompletion ? NSControlStateValueOn : NSControlStateValueOff;
	_smartHiliteCheck.state = lfr._allowSmartHilite ? NSControlStateValueOn : NSControlStateValueOff;
	_clickableLinkCheck.state = lfr._allowClickableLink ? NSControlStateValueOn : NSControlStateValueOff;
	_wordWrapCheck.state = lfr._deactivateWordWrap ? NSControlStateValueOn : NSControlStateValueOff;
	_suppress2GBCheck.state = lfr._suppress2GBWarning ? NSControlStateValueOn : NSControlStateValueOff;

	[self setGateEnabled:lfr._isEnabled];
}

// The six-control gate + the two labels' caption ink (the reference's
// WM_CTLCOLORSTATIC branch cpp:6979-6985, re-run by the redrawDlgItem hops).
- (void)setGateEnabled:(BOOL)on
{
	_filesizeEdit.enabled = on ? YES : NO;
	_braceMatchCheck.enabled = on ? YES : NO;
	_autoCompletionCheck.enabled = on ? YES : NO;
	_smartHiliteCheck.enabled = on ? YES : NO;
	_clickableLinkCheck.enabled = on ? YES : NO;
	_wordWrapCheck.enabled = on ? YES : NO;
	NSColor *ink = on ? DialogTextColor() : DialogDisabledTextColor();
	((NSTextFieldCell *)_filesizeLabel.cell).textColor = ink;
	[_filesizeLabel setNeedsDisplay:YES];
	((NSTextFieldCell *)_mbLabel.cell).textColor = ink;
	[_mbLabel setNeedsDisplay:YES];
}

// EN_CHANGE (cpp:7008-7030) — the 16-character read, the empty ignore, the
// (INT32_MAX - 1 MB) / 1 MB cap and the byte store.
- (void)textChanged:(NSTextField *)field
{
	if ([self controlIdForView:field] != NppPrefCtrlPerfFilesizeEdit)
		return;
	NSString *text = field.stringValue;
	if (text.length > 15)
		text = [text substringToIndex:15];   // GetDlgItemText(str, 16)
	if (text.length == 0)
		return;

	static constexpr int64_t fileLenInMBMax = (INT32_MAX - 1024 * 1024) / 1024 / 1024;
	int64_t fileLenInMB = (int64_t)[field integerValue];
	if (fileLenInMB > fileLenInMBMax)
	{
		fileLenInMB = fileLenInMBMax;
		_filesizeEdit.integerValue = (NSInteger)fileLenInMB;
	}
	nppAppDefaults()._largeFileRestriction._largeFileSizeDefInByte =
		fileLenInMB * 1024 * 1024;
}

// EN_KILLFOCUS (cpp:7032-7057) — empty or 0 parks the field on the styling
// default (200 MB / 1 MB = 200).
- (void)controlTextDidEndEditing:(NSNotification *)notification
{
	NSTextField *field = notification.object;
	if ([self controlIdForView:field] != NppPrefCtrlPerfFilesizeEdit)
		return;
	NSString *text = field.stringValue;
	if (text.length > 15)
		text = [text substringToIndex:15];
	if (text.length == 0)
	{
		_filesizeEdit.integerValue = NPP_STYLING_FILESIZE_LIMIT_DEFAULT / 1024 / 1024;
		return;
	}
	if ((int64_t)[field integerValue] == 0)
		_filesizeEdit.integerValue = NPP_STYLING_FILESIZE_LIMIT_DEFAULT / 1024 / 1024;
}

// IDC_CHECK_PERFORMANCE_ENABLE (cpp:7063-7086) — the flag, the gate, the two
// label redraws, and the enable/disable message split.
- (void)enableCheckChanged:(NSButton *)sender
{
	const BOOL on = sender.state == NSControlStateValueOn;
	nppAppDefaults()._largeFileRestriction._isEnabled = on;
	[self setGateEnabled:on];
	if (on)
	{
		[self.owner.dispatcher cleanSmartHiliting];
		[self.owner.dispatcher cleanBraceMatch];
	}
	else
	{
		[self.owner.dispatcher updateClickableLinks:0];
	}
}

// The two checks with no message (word wrap, auto-completion, 2GB suppress).
- (void)plainCheckChanged:(NSButton *)sender
{
	LargeFileRestriction &lfr = nppAppDefaults()._largeFileRestriction;
	const bool on = sender.state == NSControlStateValueOn;
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckPerfWordWrap:
			lfr._deactivateWordWrap = on; break;   // cpp:7114-7118
		case NppPrefCtrlCheckPerfAutoCompletion:
			lfr._allowAutoCompletion = on; break;  // cpp:7096-7100
		case NppPrefCtrlCheckPerfSuppress2GB:
			lfr._suppress2GBWarning = on; break;   // cpp:7120-7124
		default:
			return;
	}
}

// IDC_CHECK_PERFORMANCE_ALLOWBRACEMATCH (cpp:7088-7094) — off clears the
// guide + bad-lighting on both views.
- (void)braceMatchCheckChanged:(NSButton *)sender
{
	const bool isAllowed = sender.state == NSControlStateValueOn;
	nppAppDefaults()._largeFileRestriction._allowBraceMatch = isAllowed;
	if (!isAllowed)
		[self.owner.dispatcher cleanBraceMatch];
}

// IDC_CHECK_PERFORMANCE_ALLOWSMARTHILITE (cpp:7102-7108) — off clears the
// smart-hilite indicator on both views.
- (void)smartHiliteCheckChanged:(NSButton *)sender
{
	const bool isAllowed = sender.state == NSControlStateValueOn;
	nppAppDefaults()._largeFileRestriction._allowSmartHilite = isAllowed;
	if (!isAllowed)
		[self.owner.dispatcher cleanSmartHiliting];
}

// IDC_CHECK_PERFORMANCE_ALLOWCLICKABLELINK (cpp:7110-7116) — the flag, then
// the re-scan (the buffer-level gate reads the flag live).
- (void)clickableLinkCheckChanged:(NSButton *)sender
{
	const bool isAllowed = sender.state == NSControlStateValueOn;
	nppAppDefaults()._largeFileRestriction._allowClickableLink = isAllowed;
	[self.owner.dispatcher updateClickableLinks:0];
}

@end

// ---------------------------------------------------------------------------
// IDD_PREFERENCE_SUB_MISC (preference.rc:632-672,
// MiscSubDlg preferenceDlg.cpp:3344-3661) — Phase 58.
//
// The MISC page: File Status Auto-Detection, the Document Switcher and
// Peeker groups, the three mode combos, the auto-updater row (hidden here —
// no Windows updater on macOS, Tier-4), the five bottom checks and the two
// extension edits.
// ---------------------------------------------------------------------------

@interface NppMiscPreferencePage : NppPreferencePage
@end

@implementation NppMiscPreferencePage {
	NSPopUpButton *_fileUpdateCombo;     // IDC_COMBO_FILEUPDATECHOICE
	NSButton *_updateSilentlyCheck;      // IDC_CHECK_UPDATESILENTLY
	NSButton *_updateGotoEofCheck;       // IDC_CHECK_UPDATEGOTOEOF
	NSButton *_docSwitcherCheck;         // IDC_CHECK_ENABLEDOCSWITCHER
	NSButton *_styleMruCheck;            // IDC_CHECK_STYLEMRU
	NSButton *_docPeekTabCheck;          // IDC_CHECK_ENABLEDOCPEEKER
	NSButton *_docPeekMapCheck;          // IDC_CHECK_ENABLEDOCPEEKONMAP
	NSPopUpButton *_systrayCombo;        // IDC_COMBO_SYSTRAY_ACTION_CHOICE
	NSPopUpButton *_scTechCombo;         // IDC_COMBO_SC_TECHNOLOGY_CHOICE
	NSTextField *_autoUpdateLabel;       // IDC_AUTOUPDATE_STATIC
	NSPopUpButton *_autoUpdateCombo;     // IDC_COMBO_AUTOUPDATE
	NSButton *_muteSoundsCheck;          // IDC_CHECK_MUTE_SOUNDS
	NSButton *_detectEncodingCheck;      // IDC_CHECK_DETECTENCODING
	NSButton *_shortTitleCheck;          // IDC_CHECK_SHORTTITLE
	NSButton *_saveAllConfirmCheck;      // IDC_CHECK_SAVEALLCONFIRM
	NSButton *_symlinkCheck;             // IDC_CHECK_ALOOWSIMLINKFAW
	NSTextField *_sessionExtEdit;        // IDC_EDIT_SESSIONFILEEXT
	NSTextField *_workspaceExtEdit;      // IDC_EDIT_WORKSPACEFILEEXT
	NSTextField *_sessionExtLabel;       // IDC_SESSIONFILEEXT_STATIC
	NSTextField *_workspaceExtLabel;     // IDC_WORKSPACEFILEEXT_STATIC
}

// The fileUpdateChoiceEnable{,4All}/fileUpdateChoiceDisable constants
// (preferenceDlg.cpp:3341-3343, file-local on the reference too).
static const NSInteger fileUpdateChoiceEnable = 0;
static const NSInteger fileUpdateChoiceEnable4All = 1;
static const NSInteger fileUpdateChoiceDisable = 2;

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// GROUPBOX "File Status Auto-Detection" 36,4,155,60 + combo 44,16,140
		// + the two checks 44,32 / 44,44.
		[self groupBoxAtX:36 y:4 w:155 h:60 title:@"File Status Auto-Detection"
		         centered:YES];
		_fileUpdateCombo = [self dropDownAtX:44 y:16 w:140
		                              action:@selector(fileUpdateComboChanged:)];
		[self registerControl:_fileUpdateCombo forId:NppPrefCtrlComboFileUpdateChoice];
		[self registerControl:
			[self checkAtX:44 y:32 w:140 h:10 title:@"Update silently"
			       action:@selector(fileUpdateCheckChanged:)]
		          forId:NppPrefCtrlCheckUpdateSilently];
		_updateSilentlyCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckUpdateSilently];
		[self registerControl:
			[self checkAtX:44 y:44 w:140 h:10 title:@"Scroll to the last line after update"
			       action:@selector(fileUpdateCheckChanged:)]
		          forId:NppPrefCtrlCheckUpdateGotoEof];
		_updateGotoEofCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckUpdateGotoEof];

		// GROUPBOX "Document Switcher (Ctrl+TAB)" 261,4,155,39 + the two
		// checks 269,15 / 269,28.
		[self groupBoxAtX:261 y:4 w:155 h:39 title:@"Document Switcher (Ctrl+TAB)"
		         centered:YES];
		[self registerControl:
			[self checkAtX:269 y:15 w:140 h:10 title:@"Enable"
			       action:@selector(docSwitcherCheckChanged:)]
		          forId:NppPrefCtrlCheckEnableDocSwitcher];
		_docSwitcherCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckEnableDocSwitcher];
		[self registerControl:
			[self checkAtX:269 y:28 w:140 h:10 title:@"Enable MRU behaviour"
			       action:@selector(styleMruCheckChanged:)]
		          forId:NppPrefCtrlCheckStyleMRU];
		_styleMruCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckStyleMRU];

		// GROUPBOX "Document Peeker" 261,47,155,39 + the two checks 269,58 /
		// 269,71.
		[self groupBoxAtX:261 y:47 w:155 h:39 title:@"Document Peeker" centered:YES];
		[self registerControl:
			[self checkAtX:269 y:58 w:140 h:10 title:@"Peek on tab"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckDocPeekTab];
		_docPeekTabCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckDocPeekTab];
		[self registerControl:
			[self checkAtX:269 y:71 w:140 h:10 title:@"Peek on document map"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckDocPeekMap];
		_docPeekMapCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckDocPeekMap];

		// The three combo rows: systray 37,74 + "system tray" 157,75; SC-tech
		// 37,92 + "rendering mode" 157,93; auto-updater "Auto-updater:"
		// 15,111 + combo 104,110.
		_systrayCombo = [self dropDownAtX:37 y:74 w:115
		                           action:@selector(systrayComboChanged:)];
		[self registerControl:_systrayCombo forId:NppPrefCtrlComboSystrayAction];
		[self labelAtX:157 y:75 w:88 h:8 title:@"system tray" rightAligned:NO];
		_scTechCombo = [self dropDownAtX:37 y:92 w:115
		                          action:@selector(scTechComboChanged:)];
		[self registerControl:_scTechCombo forId:NppPrefCtrlComboScTechnology];
		[self labelAtX:157 y:93 w:88 h:8 title:@"rendering mode" rightAligned:NO];
		// The combo's createToolTip (preferenceDlg.cpp:3410-3414,
		// "scintillaRenderingTechnology-tip").
		_scTechCombo.toolTip =
			@"May improve rendering of special characters or resolve some graphics "
			@"issues, restart Textoryx to apply the changes.";
		_autoUpdateLabel = [self labelAtX:15 y:111 w:84 h:10 title:@"Auto-updater:"
		                     rightAligned:YES];
		[self registerControl:_autoUpdateLabel forId:NppPrefCtrlAutoUpdateLabel];
		_autoUpdateCombo = [self dropDownAtX:104 y:110 w:130
		                              action:@selector(autoUpdateComboChanged:)];
		[self registerControl:_autoUpdateCombo forId:NppPrefCtrlComboAutoUpdate];

		// The five bottom checks (37, 130+15n).
		[self registerControl:
			[self checkAtX:37 y:130 w:210 h:10 title:@"Mute all sounds"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckMuteSounds];
		_muteSoundsCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckMuteSounds];
		[self registerControl:
			[self checkAtX:37 y:145 w:230 h:10 title:@"Autodetect character encoding"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckDetectEncoding];
		_detectEncodingCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckDetectEncoding];
		[self registerControl:
			[self checkAtX:37 y:160 w:230 h:10 title:@"Show only filename in title bar"
			       action:@selector(shortTitleCheckChanged:)]
		          forId:NppPrefCtrlCheckShortTitle];
		_shortTitleCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckShortTitle];
		[self registerControl:
			[self checkAtX:37 y:175 w:230 h:10 title:@"Enable Save All confirm dialog"
			       action:@selector(plainCheckChanged:)]
		          forId:NppPrefCtrlCheckSaveAllConfirm];
		_saveAllConfirmCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckSaveAllConfirm];
		[self registerControl:
			[self checkAtX:37 y:190 w:330 h:10
			         title:@"Allow loading symlinks in Folder as Workspace panel"
			       action:@selector(symlinkCheckChanged:)]
		          forId:NppPrefCtrlCheckSymlinkFaw];
		_symlinkCheck = (NSButton *)[self controlForId:NppPrefCtrlCheckSymlinkFaw];

		// The two extension rows: RTEXT 270,123/143 + EDITTEXT 380,123/140.
		_sessionExtLabel = [self labelAtX:270 y:126 w:108 h:8
		                            title:@"Session file ext.:" rightAligned:YES];
		[self registerControl:_sessionExtLabel forId:NppPrefCtrlSessionExtLabel];
		_sessionExtEdit = [self editAtX:380 y:123 w:34 h:12];
		[self registerControl:_sessionExtEdit forId:NppPrefCtrlEditSessionExt];
		_workspaceExtLabel = [self labelAtX:270 y:143 w:108 h:8
		                             title:@"Workspace file ext.:" rightAligned:YES];
		[self registerControl:_workspaceExtLabel forId:NppPrefCtrlWorkspaceExtLabel];
		_workspaceExtEdit = [self editAtX:380 y:140 w:34 h:12];
		[self registerControl:_workspaceExtEdit forId:NppPrefCtrlEditWorkspaceExt];
	}
	return self;
}

// WM_INITDIALOG (cpp:3350-3451).
- (void)loadSettings
{
	NppParameters& nppParam = NppParameters::getInstance();
	NppGUI &nppGUI = nppParam.getNppGUI();

	[_fileUpdateCombo addItemsWithTitles:@[ @"Enable for current file(s)",
		@"Enable for all opened files", @"Disable" ]];

	NSUInteger selIndex;
	if (nppAppDefaults()._fileAutoDetection & cdEnabled4AllFiles)
		selIndex = fileUpdateChoiceEnable4All;
	else if (nppAppDefaults()._fileAutoDetection & cdEnabled4CurrentFile)
		selIndex = fileUpdateChoiceEnable;
	else
	{
		_updateSilentlyCheck.enabled = NO;
		_updateGotoEofCheck.enabled = NO;
		selIndex = fileUpdateChoiceDisable;
	}
	[_fileUpdateCombo selectItemAtIndex:(NSInteger)selIndex];

	_updateSilentlyCheck.state = (nppAppDefaults()._fileAutoDetection & cdAutoUpdate)
		? NSControlStateValueOn : NSControlStateValueOff;
	_updateGotoEofCheck.state = (nppAppDefaults()._fileAutoDetection & cdGo2end)
		? NSControlStateValueOn : NSControlStateValueOff;

	[_systrayCombo addItemsWithTitles:@[ @"No action on", @"Minimize to",
		@"Close to", @"Minimize / Close to" ]];
	if (nppGUI._isMinimizedToTray < 0 || nppGUI._isMinimizedToTray > sta_minimize_close)
		nppGUI._isMinimizedToTray = sta_none;
	[_systrayCombo selectItemAtIndex:nppGUI._isMinimizedToTray];

	[_scTechCombo addItemsWithTitles:@[ @"GDI (most compatible)",
		@"DirectWrite (default)", @"DirectWrite (retain frames)",
		@"DirectWrite (draw to GDI DC)", @"DirectWrite (DirectX 11)" ]];
	if (nppGUI._writeTechnologyEngine < 0
	    || nppGUI._writeTechnologyEngine > directWriteTechnologyUnavailable)
		nppGUI._writeTechnologyEngine = directWriteTechnology;
	if (nppGUI._writeTechnologyEngine != directWriteTechnologyUnavailable)
	{
		[_scTechCombo selectItemAtIndex:static_cast<NSInteger>(nppGUI._writeTechnologyEngine)];
	}
	else
	{
		// Tier-4: macOS has no DirectWrite; the reference only lands on 5
		// when the DirectWrite factory cannot be created, and the page then
		// parks the combo on "DirectWrite (default)" and disables it.
		[_scTechCombo selectItemAtIndex:static_cast<NSInteger>(defaultTechnology)];
		_scTechCombo.enabled = NO;
	}

	[_autoUpdateCombo addItemsWithTitles:@[ @"Disable",
		@"Enable on Textoryx startup", @"Enable on Textoryx exit" ]];
	if (nppGUI._autoUpdateOpt._doAutoUpdate < NppGUI::autoupdate_disabled
	    || nppGUI._autoUpdateOpt._doAutoUpdate > NppGUI::autoupdate_on_exit)
		nppGUI._autoUpdateOpt._doAutoUpdate = NppGUI::autoupdate_on_startup;
	[_autoUpdateCombo selectItemAtIndex:
		static_cast<NSInteger>(nppGUI._autoUpdateOpt._doAutoUpdate)];
	// The updater row rides the GUP.exe check (Tier-4 — no Windows updater
	// on macOS, so _doesExistUpdater stays false and the row hides).
	const BOOL updaterVisible = nppGUI._doesExistUpdater
		&& !nppParam.isNppAutoUpdateDisabled() ? YES : NO;
	_autoUpdateLabel.hidden = !updaterVisible;
	_autoUpdateCombo.hidden = !updaterVisible;

	_detectEncodingCheck.state = nppAppDefaults()._detectEncoding
		? NSControlStateValueOn : NSControlStateValueOff;
	_saveAllConfirmCheck.state = nppAppDefaults()._saveAllConfirm
		? NSControlStateValueOn : NSControlStateValueOff;
	_symlinkCheck.state = nppGUI._isFawSymlinkAllowed
		? NSControlStateValueOn : NSControlStateValueOff;

	_docPeekTabCheck.state = nppGUI._isDocPeekOnTab
		? NSControlStateValueOn : NSControlStateValueOff;
	_docPeekMapCheck.state = nppGUI._isDocPeekOnMap
		? NSControlStateValueOn : NSControlStateValueOff;
	_muteSoundsCheck.state = nppGUI._muteSounds
		? NSControlStateValueOn : NSControlStateValueOff;

	_sessionExtEdit.stringValue = NppNSStringFromW(nppAppDefaults()._definedSessionExt);
	_workspaceExtEdit.stringValue = NppNSStringFromW(nppGUI._definedWorkspaceExt);

	_docSwitcherCheck.state = nppGUI._doTaskList
		? NSControlStateValueOn : NSControlStateValueOff;
	_styleMruCheck.state = nppGUI._styleMRU
		? NSControlStateValueOn : NSControlStateValueOff;
	_styleMruCheck.enabled = nppGUI._doTaskList ? YES : NO;
	_shortTitleCheck.state = nppGUI._shortTitlebar
		? NSControlStateValueOn : NSControlStateValueOff;
}

// EN_CHANGE (cpp:3471-3491) — the two extension edits, MAX_PATH reads. The
// port's model split (sessionExt landed in NppAppDefaults with the Phase-24
// session chapter, workspaceExt in NppGUI with the Project Panel's) is the
// same one the Parameters.cpp reader/writer pair uses.
- (void)textChanged:(NSTextField *)field
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	switch ([self controlIdForView:field])
	{
		case NppPrefCtrlEditSessionExt:
		{
			NSString *text = field.stringValue;
			if (text.length > 259)
				text = [text substringToIndex:259];
			nppAppDefaults()._definedSessionExt = NppWStringFromNSString(text);
			return;
		}
		case NppPrefCtrlEditWorkspaceExt:
		{
			NSString *text = field.stringValue;
			if (text.length > 259)
				text = [text substringToIndex:259];
			nppGUI._definedWorkspaceExt = NppWStringFromNSString(text);
			return;
		}
		default:
			return;
	}
}

// The cd-bit recomputation both the checkbox branch and the combo's enable
// branches run (cpp:3497-3515 / 3601-3622).
- (void)applyFileAutoDetection
{
	const bool isSilent = _updateSilentlyCheck.state == NSControlStateValueOn;
	const bool isGo2End = _updateGotoEofCheck.state == NSControlStateValueOn;
	const NSInteger index = [_fileUpdateCombo indexOfSelectedItem];

	int cd = cdDisabled;
	if (index == fileUpdateChoiceEnable || index == fileUpdateChoiceEnable4All)
	{
		if (index == fileUpdateChoiceEnable4All)
			cd |= cdEnabled4AllFiles;
		else
			cd |= cdEnabled4CurrentFile;
		if (isSilent)
			cd |= cdAutoUpdate;
		if (isGo2End)
			cd |= cdGo2end;
	}
	nppAppDefaults()._fileAutoDetection = cd;
}

// IDC_CHECK_UPDATESILENTLY / IDC_CHECK_UPDATEGOTOEOF (cpp:3495-3519).
- (void)fileUpdateCheckChanged:(NSButton *)sender
{
	(void)sender;
	[self applyFileAutoDetection];
}

// IDC_COMBO_FILEUPDATECHOICE (cpp:3595-3631) — the enable branches recompute
// the bits and re-arm the two checks; Disable parks on cdDisabled and
// greys them out.
- (void)fileUpdateComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	const NSInteger index = [_fileUpdateCombo indexOfSelectedItem];
	if (index == fileUpdateChoiceEnable || index == fileUpdateChoiceEnable4All)
	{
		[self applyFileAutoDetection];
		_updateSilentlyCheck.enabled = YES;
		_updateGotoEofCheck.enabled = YES;
	}
	else if (index == fileUpdateChoiceDisable)
	{
		_updateSilentlyCheck.enabled = NO;
		_updateGotoEofCheck.enabled = NO;
		nppAppDefaults()._fileAutoDetection = cdDisabled;
	}
}

// IDC_COMBO_SYSTRAY_ACTION_CHOICE (cpp:3633-3638) / IDC_COMBO_SC_TECHNOLOGY_
// CHOICE (cpp:3640-3645) / IDC_COMBO_AUTOUPDATE (cpp:3647-3652) — the three
// "store the selected index" branches.
- (void)systrayComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	NppParameters::getInstance().getNppGUI()._isMinimizedToTray =
		(int)[_systrayCombo indexOfSelectedItem];
}

- (void)scTechComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	NppParameters::getInstance().getNppGUI()._writeTechnologyEngine =
		static_cast<writeTechnologyEngine>([_scTechCombo indexOfSelectedItem]);
}

- (void)autoUpdateComboChanged:(NSPopUpButton *)sender
{
	(void)sender;
	NppParameters::getInstance().getNppGUI()._autoUpdateOpt._doAutoUpdate =
		static_cast<NppGUI::AutoUpdateMode>([_autoUpdateCombo indexOfSelectedItem]);
}

// The five plain checks (cpp:3537-3583).
- (void)plainCheckChanged:(NSButton *)sender
{
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	const bool on = sender.state == NSControlStateValueOn;
	switch ([self controlIdForView:sender])
	{
		case NppPrefCtrlCheckDetectEncoding:
			nppAppDefaults()._detectEncoding = on; break;   // cpp:3521-3524
		case NppPrefCtrlCheckDocPeekTab:
			nppGUI._isDocPeekOnTab = on; break;
		case NppPrefCtrlCheckDocPeekMap:
			nppGUI._isDocPeekOnMap = on; break;
		case NppPrefCtrlCheckMuteSounds:
			nppGUI._muteSounds = on; break;
		case NppPrefCtrlCheckSaveAllConfirm:
			nppAppDefaults()._saveAllConfirm = on; break;   // cpp:3576-3579
		default:
			return;
	}
}

// IDC_CHECK_ENABLEDOCSWITCHER (cpp:3526-3540) — the flag *toggles*, and off
// clears + disables the MRU check.
- (void)docSwitcherCheckChanged:(NSButton *)sender
{
	(void)sender;
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	nppGUI._doTaskList = !nppGUI._doTaskList;
	if (nppGUI._doTaskList)
	{
		_styleMruCheck.enabled = YES;
	}
	else
	{
		nppGUI._styleMRU = false;
		_styleMruCheck.state = NSControlStateValueOff;
		_styleMruCheck.enabled = NO;
	}
}

// IDC_CHECK_STYLEMRU (cpp:3542-3546).
- (void)styleMruCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._styleMRU =
		sender.state == NSControlStateValueOn;
}

// IDC_CHECK_SHORTTITLE (cpp:3548-3553) — the flag, then
// NPPM_INTERNAL_UPDATETITLEBAR (the shell re-runs setTitle()).
- (void)shortTitleCheckChanged:(NSButton *)sender
{
	NppParameters::getInstance().getNppGUI()._shortTitlebar =
		sender.state == NSControlStateValueOn;
	if (self.owner.titleBarUpdateHandler)
		self.owner.titleBarUpdateHandler();
}

// IDC_CHECK_ALOOWSIMLINKFAW (cpp:3585-3600) — the flag plus the once-per-
// process warning box (the reference's function-local static).
- (void)symlinkCheckChanged:(NSButton *)sender
{
	static bool isFirstTime = true;
	NppGUI &nppGUI = NppParameters::getInstance().getNppGUI();
	nppGUI._isFawSymlinkAllowed = sender.state == NSControlStateValueOn;
	if (nppGUI._isFawSymlinkAllowed && isFirstTime)
	{
		[self.owner.dispatcher messageBoxOk:
			@"Enabling symlink loading in Folder as Workspace may cause Textoryx "
			@"to enter an infinite loop and freeze.\rThis can happen when directory "
			@"symlinks resolve to parent folders or form circular references.\r"
			@"Proceed only if you understand the risks."
			title:@"Warning: Symlink Loading May Cause Freeze"];
		isFirstTime = false;
	}
}

@end

@interface NppFileAssociationPreferencePage : NppPreferencePage <NppPageListBoxDelegate>
@end

@implementation NppFileAssociationPreferencePage {
	NSTextField *_adminMsgLabel;         // IDC_ADMINMUSTBEONMSG_STATIC
	NSTextField *_supportedLabel;        // IDC_SUPPORTEDEXTS_STATIC
	NSTextField *_registeredLabel;       // IDC_REGISTEREDEXTS_STATIC
	NppPageListBox *_langList;           // IDC_REGEXT_LANG_LIST
	NppPageListBox *_langExtList;        // IDC_REGEXT_LANGEXT_LIST
	NppPageListBox *_registeredList;     // IDC_REGEXT_REGISTEREDEXTS_LIST
	NSTextField *_customEdit;            // IDC_CUSTOMEXT_EDIT
	NSButton *_addButton;                // IDC_ADDFROMLANGEXT_BUTTON
	NSButton *_removeButton;             // IDC_REMOVEEXT_BUTTON
	BOOL _isCustomize;                   // RegExtDlg::_isCustomize
}

- (instancetype)initWithDisplayName:(NSString *)displayName
                       internalName:(NSString *)internalName
{
	self = [super initWithDisplayName:displayName internalName:internalName];
	if (self)
	{
		// LTEXT 20,0,300,16 — the two-line Administrator notice, the page's
		// first control and the one the non-elevated run leaves visible.
		_adminMsgLabel = [self labelAtX:20 y:0 w:300 h:16
		                          title:@"Please exit Textoryx and relaunch Textoryx in Administrator mode to use this feature."
		                   rightAligned:NO];
		[self registerControl:_adminMsgLabel forId:NppPrefCtrlRegExtAdminMsgLabel];

		// LTEXT "Supported extensions:" 70,18,80,8 + the two lists at 70,30 and
		// 175,30.
		_supportedLabel = [self labelAtX:70 y:18 w:80 h:8 title:@"Supported extensions:"
		                     rightAligned:NO];
		[self registerControl:_supportedLabel forId:NppPrefCtrlRegExtSupportedLabel];
		_langList = [self listAtX:70 y:30 w:100 h:125];
		[self registerControl:_langList forId:NppPrefCtrlRegExtLangList];
		_langExtList = [self listAtX:175 y:30 w:80 h:125];
		[self registerControl:_langExtList forId:NppPrefCtrlRegExtLangExtList];

		// EDITTEXT 175,86,80,12 — the rc's NOT WS_VISIBLE one, shown in place of
		// the second list when the "customize" group is picked.
		_customEdit = [self editAtX:175 y:86 w:80 h:12];
		_customEdit.hidden = YES;
		[self registerControl:_customEdit forId:NppPrefCtrlRegExtCustomEdit];

		// The two movers at 265,76 and 265,96.
		_addButton = [self pushAtX:265 y:76 w:25 h:14 title:@"->"
		                   action:@selector(addButtonClicked:)];
		[self registerControl:_addButton forId:NppPrefCtrlRegExtAddButton];
		_removeButton = [self pushAtX:265 y:96 w:25 h:14 title:@"<-"
		                      action:@selector(removeButtonClicked:)];
		[self registerControl:_removeButton forId:NppPrefCtrlRegExtRemoveButton];

		// LTEXT "Registered extensions:" 300,18,80,8 + the list at 300,30.
		_registeredLabel = [self labelAtX:300 y:18 w:80 h:8 title:@"Registered extensions:"
		                      rightAligned:NO];
		[self registerControl:_registeredLabel forId:NppPrefCtrlRegExtRegisteredLabel];
		_registeredList = [self listAtX:300 y:30 w:80 h:125];
		[self registerControl:_registeredList forId:NppPrefCtrlRegExtRegisteredExtList];

		_langList.listDelegate = self;
		_langExtList.listDelegate = self;
		_registeredList.listDelegate = self;
	}
	return self;
}

// WM_INITDIALOG (regExtDlg.cpp:77-99).
- (void)loadSettings
{
	NppParameters &nppParam = NppParameters::getInstance();

	// getRegisteredExts — the HKCR walk becomes the store's probe over the
	// extensions this page could ever register (see the class note).
	NppFileAssociationStore *store = [NppFileAssociationStore sharedStore];
	store.applicationBundleId = [[NSBundle mainBundle] bundleIdentifier];
	[_registeredList resetContent];
	for (NSString *ext in [store registeredExtensionsIn:[self allKnownExtensions]])
		[_registeredList addString:ext];

	// getDefSupportedExts — the ten group labels.
	[_langList resetContent];
	for (NSInteger i = 0; i < 10; ++i)
		[_langList addString:NppNSStringFromW(kRegExtGroups[i][0])];

	_addButton.enabled = NO;
	_removeButton.enabled = NO;

	const BOOL isAdmin = nppParam.isAdmin();
	// EnableWindow(FALSE) x3 in the non-admin branch, the three boxes' created
	// state in the other (regExtDlg.cpp:89-97). Written as one two-way set: the
	// reference's dialog is created fresh so its admin branch only has to hide
	// the notice, and the port's page is built once, so re-running WM_INITDIALOG
	// has to land in the same place from either side.
	_adminMsgLabel.hidden = isAdmin ? YES : NO;
	_langList.listBoxEnabled = isAdmin ? YES : NO;
	_langExtList.listBoxEnabled = isAdmin ? YES : NO;
	_registeredList.listBoxEnabled = isAdmin ? YES : NO;
	if (isAdmin)
	{
		// EM_SETLIMITTEXT extNameMax - 1 — the 17-character cap on the custom
		// extension edit.
		NppEditLengthFormatter *cap = [[NppEditLengthFormatter alloc] init];
		cap.maxLength = kRegExtNameMax - 1;
		[_customEdit setFormatter:cap];
	}

	// The two labels follow the gate through their ink, not EnableWindow
	// (WM_CTLCOLORSTATIC, regExtDlg.cpp:118-126).
	[self refreshGateLabels];
}

// The union of every group's extensions — the probe set the store walks. The
// reference enumerates HKCR instead; the port's probe is bounded by what the
// page can offer, which is the same set the UI can show (documented Tier-2).
- (NSArray<NSString *> *)allKnownExtensions
{
	NSMutableArray<NSString *> *out = [NSMutableArray array];
	for (NSInteger i = 0; i < 10; ++i)
	{
		for (NSInteger j = 1; j < kRegExtMax && kRegExtGroups[i][j]; ++j)
		{
			NSString *ext = NppNSStringFromW(kRegExtGroups[i][j]);
			if (![out containsObject:ext])
				[out addObject:ext];
		}
	}
	return out;
}

// onCtlColorDlgStaticText(hdc, isAdmin()) for the two group labels.
- (void)refreshGateLabels
{
	const BOOL admin = NppParameters::getInstance().isAdmin();
	NSColor *ink = admin ? DialogTextColor() : DialogDisabledTextColor();
	((NSTextFieldCell *)_supportedLabel.cell).textColor = ink;
	((NSTextFieldCell *)_registeredLabel.cell).textColor = ink;
	[_supportedLabel setNeedsDisplay:YES];
	[_registeredLabel setNeedsDisplay:YES];
}

// LBN_SELCHANGE (regExtDlg.cpp:246-296).
- (void)pageListBox:(NppPageListBox *)box selectionChanged:(NSInteger)i
{
	if (i < 0)
		return;

	if (box == _langList)
	{
		NSString *itemName = [_langList stringAtIndex:i];

		// The "customize" group swaps the second list for the edit
		// (regExtDlg.cpp:259-271).
		if ([itemName caseInsensitiveCompare:NppNSStringFromW(kRegExtGroups[9][0])] == NSOrderedSame)
		{
			_langExtList.hidden = YES;
			_customEdit.hidden = NO;
			_isCustomize = YES;
		}
		else
		{
			if (_isCustomize)
			{
				_langExtList.hidden = NO;
				_customEdit.hidden = YES;
				_isCustomize = NO;
			}
			[_langExtList resetContent];
			// The group's own extensions, minus the ones already registered
			// (LB_FINDSTRINGEXACT over the registered list).
			const NSInteger group = i;
			for (NSInteger j = 1; j < kRegExtMax && kRegExtGroups[group][j]; ++j)
			{
				NSString *ext = NppNSStringFromW(kRegExtGroups[group][j]);
				if ([_registeredList findStringExact:ext fromIndex:0] == -1)
					[_langExtList addString:ext];
			}
		}
		_addButton.enabled = NO;
	}
	else if (box == _langExtList)
	{
		_addButton.enabled = YES;
	}
	else if (box == _registeredList)
	{
		_removeButton.enabled = YES;
	}
}

// LBN_DBLCLK on the two mover lists (regExtDlg.cpp:143-159) — the double click
// simulates the matching button, but only when a row is under the caret.
- (void)pageListBox:(NppPageListBox *)box doubleClickedRow:(NSInteger)i
{
	(void)i;
	if (box == _langExtList)
		[self addButtonClicked:nil];
	else if (box == _registeredList)
		[self removeButtonClicked:nil];
}

// IDC_ADDFROMLANGEXT_BUTTON (regExtDlg.cpp:165-193).
- (void)addButtonClicked:(NSButton *)sender
{
	(void)sender;
	NppFileAssociationStore *store = [NppFileAssociationStore sharedStore];
	store.applicationBundleId = [[NSBundle mainBundle] bundleIdentifier];

	NSString *ext2Add = @"";
	if (!_isCustomize)
	{
		const NSInteger index2Add = [_langExtList curSel];
		if (index2Add < 0)
			return;
		NSString *text = [_langExtList stringAtIndex:index2Add];
		if (text.length > kRegExtNameMax - 1)
			return;
		ext2Add = text;
		[store registerExtension:ext2Add completion:^(BOOL applied) {
			NppLogFileAssociationWrite(ext2Add, applied, YES);
		}];
		[_langExtList deleteStringAtIndex:index2Add];
	}
	else
	{
		ext2Add = _customEdit.stringValue;
		if (ext2Add.length > kRegExtNameMax - 1)
			return;
		if ([_registeredList findStringExact:ext2Add fromIndex:0] != -1)
			return;   // already registered — the reference's LB_FINDSTRINGEXACT guard
		[store registerExtension:ext2Add completion:^(BOOL applied) {
			NppLogFileAssociationWrite(ext2Add, applied, YES);
		}];
		_customEdit.stringValue = @"";
	}

	// The reference appends the string unconditionally after the write
	// (regExtDlg.cpp:190) — the optimistic update, kept.
	[_registeredList addString:ext2Add];
	_addButton.enabled = NO;
}

// IDC_REMOVEEXT_BUTTON (regExtDlg.cpp:195-220).
- (void)removeButtonClicked:(NSButton *)sender
{
	(void)sender;
	NppFileAssociationStore *store = [NppFileAssociationStore sharedStore];
	store.applicationBundleId = [[NSBundle mainBundle] bundleIdentifier];

	const NSInteger index2Sup = [_registeredList curSel];
	if (index2Sup < 0)
		return;
	NSString *ext2Sup = [_registeredList stringAtIndex:index2Sup];
	if (ext2Sup.length > kRegExtNameMax - 1)
		return;

	// Unlike Add, this row does move only when the write lands — the reference's
	// `if (ERROR_SUCCESS == …)` already says so (regExtDlg.cpp:200-218), and here the
	// answer can sit behind the system's own dialog, so the two lists wait for it
	// instead of showing a handover that has not been agreed to yet.
	const NSInteger langIndex = [_langList curSel];
	_removeButton.enabled = NO;

	__weak NppFileAssociationPreferencePage *wself = self;
	[store unregisterExtension:ext2Sup completion:^(BOOL applied) {
		NppLogFileAssociationWrite(ext2Sup, applied, NO);
		NppFileAssociationPreferencePage *aself = wself;
		if (!aself || !applied)
			return;

		[aself->_registeredList deleteStringAtIndex:index2Sup];

		// A removed extension that belongs to the selected group goes back into the
		// supported list (regExtDlg.cpp:205-217).
		if (langIndex != -1)
		{
			for (NSInteger i = 1; i < kRegExtMax && kRegExtGroups[langIndex][i]; ++i)
			{
				if ([ext2Sup caseInsensitiveCompare:NppNSStringFromW(kRegExtGroups[langIndex][i])] == NSOrderedSame)
				{
					[aself->_langExtList addString:ext2Sup];
					return;
				}
			}
		}
	}];
}

// EN_CHANGE on the custom-extension edit (regExtDlg.cpp:228-242) — the "."
// preprending filter: a single character that is not a '.' becomes ".x" with the
// caret after it, and the add button needs at least two characters.
- (void)textChanged:(NSTextField *)field
{
	if (field != _customEdit)
		return;

	NSString *text = _customEdit.stringValue;
	if (text.length == 1 && ![text hasPrefix:@"."])
	{
		_customEdit.stringValue = [@"." stringByAppendingString:text];
		// EM_SETSEL 2, 2 — the caret after the one character it just typed.
		[_customEdit selectText:self];
		text = _customEdit.stringValue;
	}
	_addButton.enabled = (text.length > 1) ? YES : NO;
}

@end

// ---------------------------------------------------------------------------
// NppPreferenceDialog — IDD_PREFERENCE_BOX
// ---------------------------------------------------------------------------

@interface NppPreferenceDialog () <NSTableViewDataSource, NSTableViewDelegate>
- (void)registerControl:(NSView *)view forId:(NSInteger)ctrlID;
@end

@implementation NppPreferenceDialog {
	NSWindow *_window;
	NppPreferenceContentView *_content;
	NSScrollView *_listScroll;
	NppPreferenceListView *_list;
	NSButton *_closeButton;
	NSMutableArray<NppPreferencePage *> *_pages;                // _wVector
	NSMutableDictionary<NSNumber *, NSView *> *_shellControls;  // the shell's GetDlgItem
	NSMutableDictionary<NSNumber *, NSString *> *_listTitles;   // renamed rows
	BOOL _settingSelection;                                     // LB_SETCURSEL/LB_SELECTSTRING
}

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_pages = [NSMutableArray array];
		_shellControls = [NSMutableDictionary dictionary];
		_listTitles = [NSMutableDictionary dictionary];
	}
	return self;
}

- (BOOL)isCreated { return _window != nil; }

- (BOOL)isWindowVisible { return _window != nil && [_window isVisible]; }

- (NSArray<NppPreferencePage *> *)pages { return [_pages copy]; }

- (NSWindow *)window { return _window; }

// ---- doDialog / display (preferenceDlg.h:396-405, Window.h:39-41) ---------

- (void)doDialog
{
	if (![self isCreated])
	{
		// create(IDD_PREFERENCE_BOX, isRTL) + goToCenter(SWP_SHOWWINDOW |
		// SWP_NOSIZE). The PER_MONITOR_AWARE_V2 dance around them is Tier-2 (see
		// the header). The centre runs once, so a dialog the user moved comes
		// back where they left it.
		[self createDialog];
		[_window center];
	}
	[self display:YES];
}

- (void)display:(BOOL)shouldDisplay
{
	if (![self isCreated])
		return;

	if (shouldDisplay)
	{
		NppInstallDialogKeyLoop(_window);
		[_window makeKeyAndOrderFront:nil];
		NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
		// The dialog manager hands the caret to the first tab stop, which is the
		// category list (rc:32 WS_TABSTOP — the other one is the Close button).
		[_window makeFirstResponder:_list];
	}
	else
		[_window orderOut:nil];
}

- (void)destroy
{
	// cpp:642-666 — 22 of the 24 pages are torn down; _cloudAndLinkSubDlg and
	// _searchEngineSubDlg are not (the reference's omission, and the function has
	// no caller there either). The port's page objects live in _pages, which is
	// the reference's member storage: "destroyed" here means detached from the
	// window, which is what DestroyWindow did to the child dialogs while the
	// PreferenceDlg members stayed alive.
	if (![self isCreated])
		return;

	for (NppPreferencePage *page in _pages)
	{
		if ([page.internalName isEqualToString:@"Cloud"] ||
		    [page.internalName isEqualToString:@"SearchEngine"])
			continue;
		[page removeFromSuperview];
	}
	[_window close];
	_window = nil;
	_pages = [NSMutableArray array];
	_list = nil;
	_listScroll = nil;
	_content = nil;
	_closeButton = nil;
}

// ---- the build (WM_INITDIALOG, cpp:238-344) -------------------------------

- (void)createDialog
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:27) — titled and closable, with no
	// resize frame and no zoom box.
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW * kDLU, kDlgH * kDLU)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Preferences"];   // CAPTION (rc:28)
	[_window setReleasedWhenClosed:NO];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];
	[_window setDelegate:self];

	_content = [[NppPreferenceContentView alloc]
		initWithFrame:NSMakeRect(0, 0, kDlgW * kDLU, kDlgH * kDLU)];
	[_content setOwner:self];
	[_window setContentView:_content];

	// LISTBOX IDC_LIST_DLGTITLE 10,10,100,215 with LBS_NOINTEGRALHEIGHT and
	// WS_VSCROLL | WS_HSCROLL (rc:32). All 24 rows fit, which is why the
	// reference shows no scrollbar either.
	_listScroll = [[NSScrollView alloc]
		initWithFrame:NSMakeRect(kListX * kDLU, kListY * kDLU, kListW * kDLU, kListH * kDLU)];
	[_listScroll setHasVerticalScroller:YES];
	[_listScroll setHasHorizontalScroller:YES];
	// The reference's LISTBOX has the dialog's plain 1-px #AEAEAE frame with no
	// bevel (measured on p51-general.png at x 30 px), and NSScrollView's border
	// colour is not settable here — so the scroll view is borderless and
	// NppFrameOverlayView draws that frame on its edge.
	[_listScroll setBorderType:NSNoBorder];
	[_listScroll setAutohidesScrollers:YES];

	_list = [[NppPreferenceListView alloc] initWithFrame:_listScroll.bounds];
	[_list setOwner:self];
	[_list setStyle:NSTableViewStylePlain];
	[_list setHeaderView:nil];
	[_list setAllowsMultipleSelection:NO];
	[_list setAllowsEmptySelection:NO];   // a listbox always has a current row
	[_list setAllowsColumnReordering:NO];
	[_list setAllowsColumnResizing:NO];
	[_list setColumnAutoresizingStyle:NSTableViewNoColumnAutoresizing];
	[_list setGridStyleMask:NSTableViewGridNone];
	// The row view paints the selection itself (the reference's listbox colour),
	// so the style stays Regular — the one that calls drawSelectionInRect:.
	[_list setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleRegular];
	[_list setRowSizeStyle:NSTableViewRowSizeStyleCustom];
	[_list setRowHeight:ListRowHeight()];
	[_list setIntercellSpacing:NSMakeSize(0, 0)];
	[_list setBackgroundColor:ListBackground()];
	[_listScroll setBackgroundColor:ListBackground()];
	[_list setFont:DialogFont()];
	[_list setDataSource:self];
	[_list setDelegate:self];

	NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"category"];
	column.width = kListW * kDLU;
	column.resizingMask = NSTableColumnNoResizing;
	[_list addTableColumn:column];

	[_listScroll setDocumentView:_list];
	[_content addSubview:_listScroll];

	// The listbox's 1-px frame, painted over the borderless scroll view's edge.
	[_content addSubview:[[NppFrameOverlayView alloc] initWithFrame:_listScroll.frame]];

	// PUSHBUTTON "Close" 320,215,50,14 (rc:33) — WM_COMMAND/IDC_BUTTON_CLOSE ->
	// display(false) (cpp:536-539).
	_closeButton = [[NSButton alloc] initWithFrame:NSMakeRect(kCloseX * kDLU, kCloseY * kDLU,
	                                                          kCloseW * kDLU, kCloseH * kDLU)];
	[_closeButton setTitle:@"Close"];
	[_closeButton setBezelStyle:NSBezelStyleRounded];
	[_closeButton setFont:DialogFont()];
	[_closeButton setTarget:self];
	[_closeButton setAction:@selector(closeButtonClicked:)];
	[_content addSubview:_closeButton];
	[self registerControl:_closeButton forId:NppPrefCtrlClose];

	// The 24 child dialogs, built in the reference's creation order and indexed by
	// page id; only General is displayed at creation (cpp:242).
	NSMutableDictionary<NSNumber *, NppPreferencePage *> *byId = [NSMutableDictionary dictionary];
	for (NppPreferencePageId pageId : kCreationOrder)
		byId[@(pageId)] = [self createPageForId:pageId];
	for (NSUInteger i = 0; i < (NSUInteger)NppPrefPageCount; ++i)
		[_pages addObject:byId[@(i)]];

	// makeCategoryList() (cpp:551-558) — LB_RESETCONTENT + the LB_ADDSTRINGs from
	// DlgInfo::_name, so a rebuilt list shows the default titles again and any
	// renameDialogTitle is lost (the reference's quirk), then setListSelection(0).
	// General is already the displayed page (cpp:242).
	[_listTitles removeAllObjects];
	[_list reloadData];
	[self setListSelection:0];
	[self showDialogByIndex:NppPrefPageGeneral];
}

- (NppPreferencePage *)createPageForId:(NppPreferencePageId)pageId
{
	const PageEntry *entry = &kPageEntries[static_cast<NSUInteger>(pageId)];
	NSString *name = [NSString stringWithUTF8String:entry->name];
	NSString *internal = [NSString stringWithUTF8String:entry->internalName];

	NppPreferencePage *page;
	if (pageId == NppPrefPageGeneral)
		page = [[NppGeneralPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageToolbar)
		page = [[NppToolbarPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageTabbar)
		page = [[NppTabbarPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageEdit1)
		page = [[NppEditingPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageEdit2)
		page = [[NppEditing2PreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageDarkMode)
		page = [[NppDarkModePreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageSearchEngine)
		page = [[NppSearchEnginePreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageMargins)
		page = [[NppMarginsPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageNewDocument)
		page = [[NppNewDocumentPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageDefaultDirectory)
		page = [[NppDefaultDirectoryPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageRecentFileHistory)
		page = [[NppRecentFilesHistoryPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageFileAssociation)
		page = [[NppFileAssociationPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageLanguage)
		page = [[NppLanguagePreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageIndentation)
		page = [[NppIndentationPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageHighlighting)
		page = [[NppHighlightingPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPagePrint)
		page = [[NppPrintPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageBackup)
		page = [[NppBackupPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageAutoCompletion)
		page = [[NppAutoCompletionPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageDelimiter)
		page = [[NppDelimiterPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageSearching)
		page = [[NppSearchingPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageMultiInstance)
		page = [[NppMultiInstancePreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageCloudAndLink)
		page = [[NppCloudAndLinkPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPagePerformance)
		page = [[NppPerformancePreferencePage alloc] initWithDisplayName:name internalName:internal];
	else if (pageId == NppPrefPageMisc)
		page = [[NppMiscPreferencePage alloc] initWithDisplayName:name internalName:internal];
	else
	{
		// The pages whose bodies land in later phases: the child window exists
		// and is selectable, and its content is the plain DS_CONTROL surface.
		page = [[NppPreferencePage alloc] initWithDisplayName:name internalName:internal];
	}

	page.owner = self;
	// The page's WM_INITDIALOG (StaticDialog::dlgProc:551) — once, here.
	[page loadSettings];
	[_content addSubview:page];
	return page;
}

- (void)registerControl:(NSView *)view forId:(NSInteger)ctrlID
{
	if (!view)
		return;
	_shellControls[@(ctrlID)] = view;
}

// NPPM_INTERNAL_SETTOOLICONSSET (preferenceDlg.cpp:449-487) — the Dark Mode
// page's three top radios send this to the shell with the NEW enable flag, and
// the shell drives the Toolbar page. The page lookup is the reference's
// `_toolbarSubDlg` member access; the port finds it by page id.
- (void)setToolbarIconSetForDarkMode:(BOOL)useDark
{
	[(NppToolbarPreferencePage *)_pages[(NSUInteger)NppPrefPageToolbar]
		reloadIconInfoForDarkMode:useDark];
}

// NPPM_INTERNAL_REFRESHDARKMODE (preferenceDlg.cpp:389-447) — autoThemeChild-
// Controls over the shell and every page, plus the tooltip theming (Tier-1:
// AppKit owns the tooltip appearance, so the setDarkTooltips calls have no
// counterpart). The pages' re-ink is the port's half of the same message.
- (void)refreshDarkMode
{
	[_content setNeedsDisplay:YES];
	// WM_CTLCOLORLISTBOX's answer changes with the palette, so the list's fill
	// and ink are re-read and the rows handed out again (see ListBackground /
	// ListText). The reference's repaint leaves the listbox's current selection
	// alone, but -[NSTableView reloadData] resets it and posts
	// NSTableViewSelectionDidChangeNotification from inside itself — which the
	// LBN_SELCHANGE handler below would read as the user clicking row 0. So the
	// reload and the restore both run under _settingSelection, the flag that
	// stands for the "LB_SETCURSEL/LB_SELECTSTRING send nothing" rule.
	[_list setBackgroundColor:ListBackground()];
	[_listScroll setBackgroundColor:ListBackground()];
	const NSInteger currentSel = [_list selectedRow];
	_settingSelection = YES;
	[_list reloadData];
	if (currentSel >= 0)
	{
		[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)currentSel]
		     byExtendingSelection:NO];
	}
	_settingSelection = NO;
	[_list setNeedsDisplay:YES];
	for (NppPreferencePage *page in _pages)
		[page refreshDarkMode];
}

// NppBigSwitch.cpp:379-383 — see the header. `::SendMessage(hSubDlg, WM_COMMAND,
// IDC_RADIO_DARKMODE_DARKMODE, 0)` on _preference._darkModeSubDlg; the port
// finds the page by id like setToolbarIconSetForDarkMode: finds the Toolbar one.
- (void)darkModePageReapplyTopRadio
{
	[(NppDarkModePreferencePage *)_pages[(NSUInteger)NppPrefPageDarkMode]
		applyTopRadioState];
}

// Phase 55 self-test seams — the Dark Mode page's twelve custom-colour pickers
// and their label ink (slot order = IDC_DARKMODE_CUSTOMIZED_COLORn).
- (COLORREF)darkModePickerColourAtIndex:(NSInteger)index
{
	return [(NppDarkModePreferencePage *)_pages[(NSUInteger)NppPrefPageDarkMode]
		pickerColourAtIndex:index];
}

- (BOOL)darkModePickerIsEnabledAtIndex:(NSInteger)index
{
	return [(NppDarkModePreferencePage *)_pages[(NSUInteger)NppPrefPageDarkMode]
		pickerIsEnabledAtIndex:index];
}

- (nullable NSColor *)darkModeLabelInkAtIndex:(NSInteger)index
{
	return [(NppDarkModePreferencePage *)_pages[(NSUInteger)NppPrefPageDarkMode]
		labelInkAtIndex:index];
}

- (void)darkModePickColour:(COLORREF)colour atSlot:(NSInteger)slotIndex
{
	[(NppDarkModePreferencePage *)_pages[(NSUInteger)NppPrefPageDarkMode]
		pickColour:colour atSlot:slotIndex];
}

- (void)closeButtonClicked:(id)sender
{
	[self display:NO];
}

// The close box is WM_SYSCOMMAND/SC_CLOSE, which the dialog manager hands the
// dialog as WM_COMMAND/IDCANCEL (cpp:536-539), so the window hides instead of
// being destroyed — the next Settings ▸ Preferences finds the same window again,
// where the user left it (verified against the reference).
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self display:NO];
	return NO;
}

// The listbox's focus rectangle follows the caret, so every caret move in the
// dialog repaints the list: WM_KILLFOCUS on the listbox takes the dotted
// rectangle away, WM_SETFOCUS puts it back.
- (void)windowDidChangeFirstResponder:(NSNotification *)notification
{
	(void)notification;
	[_list repaintFocusRects];
}

// ---- the page machinery ---------------------------------------------------

- (NSInteger)getListSelectedIndex
{
	// LB_GETCURSEL (preferenceDlg.h:409-411); LB_ERR is -1 and so is AppKit's
	// "nothing selected".
	return [_list selectedRow];
}

- (BOOL)setListSelection:(NSUInteger)currentSel
{
	// cpp:574-587 — LB_GETTEXTLEN, the >255-character bail, then LB_SELECTSTRING
	// of the row's own text. LB_SELECTSTRING sends no LBN_SELCHANGE, so the page
	// does not switch here; the callers that want it call showDialogByIndex.
	if (currentSel >= _pages.count)
		return false;

	if ([self titleForRow:(NSInteger)currentSel].length > kSelStrLenMax)
		return false;

	[self selectListRowWithoutNotification:(NSInteger)currentSel];
	return true;
}

- (NSInteger)getIndexFromName:(NSString *)name
{
	// cpp:560-572 — a linear scan over the *internal* names.
	if (!name)
		return -1;
	for (NSUInteger i = 0; i < _pages.count; ++i)
	{
		if ([_pages[i].internalName isEqualToString:name])
			return (NSInteger)i;
	}
	return -1;
}

- (void)showDialogByName:(NSString *)name
{
	// cpp:622-630.
	const NSInteger i = [self getIndexFromName:name];
	if (i >= 0)
	{
		[self showDialogByIndex:(NSUInteger)i];
		[self setListSelection:(NSUInteger)i];
	}
}

- (void)showDialogByIndex:(NSUInteger)index
{
	// cpp:632-640 — display(false) on every page, display(true) on one.
	if (index >= _pages.count)
		return;
	for (NSUInteger i = 0; i < _pages.count; ++i)
		_pages[i].hidden = (i != index);
}

- (BOOL)renameDialogTitle:(NSString *)internalName newName:(NSString *)newName
{
	// cpp:589-620 — find the entry by internal name, read the list text through
	// the 256-character limit, treat an identical name as a success without
	// touching anything, then LB_DELETESTRING + LB_INSERTSTRING. DlgInfo::_name
	// itself is left alone, so a rebuilt list would show the old title again —
	// the reference's quirk, kept by storing the rename in the list.
	NSUInteger i = 0;
	bool foundIt = false;
	for (; i < _pages.count; ++i)
	{
		if ([_pages[i].internalName isEqualToString:internalName])
		{
			foundIt = true;
			break;
		}
	}
	if (!foundIt)
		return false;

	NSString *oldName = [self titleForRow:(NSInteger)i];
	if (oldName.length >= kNameLenMax)
		return false;
	if ([newName isEqualToString:oldName])
		return true;

	_listTitles[@(i)] = newName;
	// LB_DELETESTRING + LB_INSERTSTRING replaces the one item in the listbox's own
	// string table. Here the data source owns the strings (titleForRow: reads
	// _listTitles), so the identical visible change is a reload of that row — a
	// real remove+insert would leave the table's row count out of step with the
	// data source, which still reports the same 24 categories.
	[_list reloadDataForRowIndexes:[NSIndexSet indexSetWithIndex:i]
	                 columnIndexes:[NSIndexSet indexSetWithIndex:0]];
	return true;
}

- (BOOL)goToSection:(NSInteger)iPage ctrlID:(NSInteger)ctrlID
{
	// cpp:206-232. The reference indexes _wVector unchecked; a page index the port
	// does not have returns false instead of walking off the vector.
	if (iPage < 0 || (NSUInteger)iPage >= _pages.count)
		return false;

	// LB_SETCURSEL — no notification — then the explicit page switch.
	[self selectListRowWithoutNotification:iPage];
	[self showDialogByIndex:(NSUInteger)iPage];

	// grabFocus() (Window.h:97-99) — SetFocus on the dialog window itself.
	[_window makeFirstResponder:nil];

	if (ctrlID != -1)
	{
		NSView *ctl = [_pages[(NSUInteger)iPage] controlForId:ctrlID];
		if (!ctl)
		{
			// SetFocus(NULL) does nothing and ControlInfoTip::init on a NULL
			// window fails, so goToSection returns false (cpp:222-224).
			return false;
		}

		[_window makeFirstResponder:ctl];

		// The single _gotoTip member: goToSection hides the previous balloon
		// before init'ing the next (cpp:217-220), which is what showTip: does.
		// The tip is the localized "goto-setting-tip", English default here
		// (NativeLangSpeaker is Phase 61). NppDarkMode::setDarkTooltips (:225)
		// is Tier-1: NSToolTip windows follow NSApp.appearance on their own.
		[[NppControlInfoTip sharedTip] showTip:kGotoSettingTip overControl:ctl
		                              inWindow:_window];
	}
	return true;
}

- (NSView *)controlForPage:(NSInteger)pageIndex controlId:(NSInteger)ctrlID
{
	if (pageIndex < 0 || (NSUInteger)pageIndex >= _pages.count)
		return _shellControls[@(ctrlID)];
	return [_pages[(NSUInteger)pageIndex] controlForId:ctrlID];
}

// ---- the list -------------------------------------------------------------

// LB_SETCURSEL / LB_SELECTSTRING: the row is selected, no LBN_SELCHANGE.
- (void)selectListRowWithoutNotification:(NSInteger)row
{
	_settingSelection = YES;
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[_list scrollRowToVisible:row];
	_settingSelection = NO;
}

// LB_GETTEXT — the list's own string for the row, which is what renameDialogTitle
// replaces (LB_DELETESTRING + LB_INSERTSTRING) while DlgInfo::_name stays put.
- (NSString *)listTitleAtIndex:(NSInteger)row
{
	if (row < 0 || (NSUInteger)row >= _pages.count)
		return nil;
	return [self titleForRow:row];
}

// LBN_SELCHANGE — the row the user picked. No _settingSelection guard: the
// notification runs and tableViewSelectionDidChange: swaps the page by itself,
// which is exactly the reference's WM_COMMAND branch (cpp:523-527).
- (void)selectListRowFromClick:(NSInteger)row
{
	if (row < 0 || (NSUInteger)row >= _pages.count)
		return;
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[_list scrollRowToVisible:row];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return (NSInteger)_pages.count;
}

- (NSView *)tableView:(NSTableView *)tableView
   viewForTableColumn:(NSTableColumn *)tableColumn
                  row:(NSInteger)row
{
	if (row < 0 || (NSUInteger)row >= _pages.count)
		return nil;

	NSTableCellView *cell = [tableView makeViewWithIdentifier:tableColumn.identifier owner:self];
	if (!cell)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, kListW * kDLU,
		                                                         ListRowHeight())];
		cell.identifier = tableColumn.identifier;
		NSTextField *textField = [[NSTextField alloc] initWithFrame:NSMakeRect(2, 0,
		                                  kListW * kDLU - 4, ListRowHeight())];
		[textField setBezeled:NO];
		[textField setDrawsBackground:NO];
		[textField setEditable:NO];
		[textField setSelectable:NO];
		[textField setFont:DialogFont()];
		[textField setLineBreakMode:NSLineBreakByClipping];
		cell.textField = textField;
		[cell addSubview:textField];
	}
	// onCtlColorListbox's SetTextColor (preferenceDlg.cpp:369-372 →
	// NppDarkMode.cpp:4562) — the list ink is the palette's text colour in dark
	// mode, COLOR_WINDOWTEXT (black) in light. It goes in as an attributed
	// string: NSTableCellView re-colours its textField from backgroundStyle
	// (black on a light row, white on a dark one), which would ignore the
	// palette, and attributed values are left alone. Set on every pass, since a
	// reused cell would keep the previous mode's colour.
	NSDictionary *ink = @{ NSFontAttributeName: DialogFont(),
	                       NSForegroundColorAttributeName: ListText() };
	[cell.textField setAttributedStringValue:
		[[NSAttributedString alloc] initWithString:[self titleForRow:row]
		                                attributes:ink]];
	return cell;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row
{
	return [[NppPreferenceListRowView alloc] initWithFrame:NSZeroRect];
}

- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row
{
	return ListRowHeight();
}

// LBN_SELCHANGE (which the reference compares against CBN_SELCHANGE, cpp:523 —
// the same value 1) -> showDialogByIndex.
- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	if (_settingSelection)
		return;   // LB_SETCURSEL and LB_SELECTSTRING send nothing

	const NSInteger row = [_list selectedRow];
	if (row != -1)
		[self showDialogByIndex:(NSUInteger)row];
}

// The renamed rows (renameDialogTitle): LB_DELETESTRING + LB_INSERTSTRING
// replaces the listbox item while DlgInfo::_name stays where it was.
- (NSString *)titleForRow:(NSInteger)row
{
	NSString *renamed = _listTitles[@(row)];
	return renamed ? renamed : _pages[(NSUInteger)row].displayName;
}

@end
