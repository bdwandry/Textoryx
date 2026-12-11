// NppFunctionListPanel.mm — see NppFunctionListPanel.h. Every routine carries
// its Windows anchor: functionListPanel.cpp line numbers, plus
// WinControls/TreeView/TreeView.cpp for the operations the reference delegates
// to the common control.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppFunctionListPanel.h"
#import "NppDarkModeSupport.h"   // nppTreeViewImage (Phase 55)

#import <Cocoa/Cocoa.h>

#include <algorithm>
#include <string>
#include <vector>

#include "NppAppDefaults.h"       // nppAppDefaults()._userPath / ._nppPath
#include "Buffer.h"               // Buffer / FileManager (NppCore)
#include "NppCommon.h"            // string2wstring / wstring2string / stringToUpper
#include "NppDocking.h"           // DWS_* flags
#include "NppFileStatus.h"        // nppDoesFileExist / nppDoesDirectoryExist
#include "NppMiniJson.h"          // the serialize() JSON writer (Tier-4 nlohmann stand-in)
#include "NppScintillaEditView.h"
#include "Parameters.h"           // NppParameters + NppGUI
#include "menuCmdID.h"            // IDM_VIEW_FUNC_LIST

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppEditorView.h"
#import "NppViewManager.h"

// functionListPanel.cpp:56 — the preferences popup's single item id.
enum { kFlPreferencesInitialSortId = 1 };

// TreeView.cpp:47-58 + NppConstants.h:411 — the control is created with
// WS_BORDER and TVS_LINESATROOT|HASLINES|HASBUTTONS|SHOWSELALWAYS, and every
// row is g_treeviewIcoSize + g_treeviewItemPadding * 2 tall (16 + 1 + 1).
// The Win32 indent unit of a lined tree view is 19px.
static const CGFloat kFlIconSize  = 16;
static const CGFloat kFlRowHeight = 18;
static const CGFloat kFlIndent    = 19;

// functionListPanel.cpp:799-801 (editWidth 100 / editWidthSep 105 /
// editHeight 20), :813 (iconSize 16), :1003 + :1012 (the 4pt gap between the
// toolbar band and the tree) and :1008 (the tree's top = band bottom + the
// gap). The band's own height is the toolbar control's intrinsic height for
// 16pt flat buttons (TB_SETBUTTONSIZE(iconSizeDyn) + the themed padding),
// measured off the Windows reference at 100% scaling; the button pitch comes
// from the same capture (icon centres at 117 / 139.5 / 162.5 pt).
static const CGFloat kFlEditWidth     = 100;
static const CGFloat kFlEditHeight    = 20;
static const CGFloat kFlEditSeparator = 105;
static const CGFloat kFlToolbarHeight = 24;
static const CGFloat kFlTreeGap       = 4;
static const CGFloat kFlButtonPitch   = 22.5;

// NppConstants.h:33-34 — BCKGRD_COLOR RGB(255,102,102) / TXT_COLOR white, the
// WM_CTLCOLOREDIT not-found palette (:784-789). COLORREF is 0x00BBGGRR.
static const COLORREF kFlBckgrdColor = 0x006666FF;
static const COLORREF kFlTxtColor    = 0x00FFFFFF;

// DockingDlgInterface's dialog background: the COLOR_3DFACE dialog grey the
// toolbar band shows through TBSTYLE_TRANSPARENT (:804).
static NSColor *NppFlDialogFaceColor(void)
{
	return [NSColor colorWithSRGBRed:240 / 255.0 green:240 / 255.0 blue:240 / 255.0 alpha:1];
}

static NSColor *NppFlColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h), so the low byte is red — the same
	// decode the Phase-18 popup renderer uses (NppColourPopup.mm:16).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1];
}

static NSString *NppFlStr(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str() ?: ""];
}

static std::wstring NppFlW(NSString *s)
{
	return s == nil ? std::wstring() : string2wstring(std::string(s.UTF8String ?: ""));
}

// Common.cpp:607-619 — the reference converts a parse result with
// MultiByteToWideChar(c_str(), -1, ...), so the string ends at the first NUL.
// The parser hands out the fixed 1024-byte Scintilla buffer (functionParser.cpp
// :420 and :495 — `auto foundData = std::string(1024, '\0')`), so that
// terminator is what trims a label to the matched name. The port's UTF-8
// string2wstring has no -1 convention, so the stop is made explicit here
// (Tier-2, docs/PLATFORM_MAPPING.md).
static std::wstring NppFlParsed(const std::string &s)
{
	return string2wstring(std::string(s.c_str()));
}

// Common.h:107 _wtoi — the leading integer of a string (blanks, an optional
// sign, then digits; anything else stops the scan). The reference stores each
// item's position as a *string* in the tree lParam and reads it back through
// _wtoi, so the root's full-path lParam decodes as 0 and the "-1" invalid
// marker as -1, exactly like on Windows.
static NSInteger NppFlWtoi(NSString *str)
{
	if (str == nil)
		return 0;

	const char *s = str.UTF8String;
	if (s == nullptr)
		return 0;

	while (*s == ' ' || *s == '\t')
		++s;

	const bool negative = (*s == '-');
	if (*s == '+' || *s == '-')
		++s;

	long long value = 0;
	while (*s >= '0' && *s <= '9')
		value = value * 10 + (*s++ - '0');

	return negative ? -value : value;
}

// categorySortFunc (:192-193) assigns the _wtoi result to size_t before
// comparing, so the "-1" marker sorts last, not first. Same cast.
static size_t NppFlWtoiUnsigned(NSString *str)
{
	return static_cast<size_t>(static_cast<intptr_t>(NppFlWtoi(str)));
}

// lstrcmp (searchSubItemByName :308, and the tree's default TVM_SORTCHILDREN
// comparison) — an ordinal comparison over the UTF-16 code units, the same
// units Windows' wide strings are made of.
static NSComparisonResult NppFlLstrcmp(NSString *a, NSString *b)
{
	const NSUInteger na = a.length, nb = b.length;
	const NSUInteger n = std::min(na, nb);

	for (NSUInteger i = 0; i < n; ++i)
	{
		const unichar ca = [a characterAtIndex:i];
		const unichar cb = [b characterAtIndex:i];
		if (ca != cb)
			return ca < cb ? NSOrderedAscending : NSOrderedDescending;
	}

	if (na == nb)
		return NSOrderedSame;
	return na < nb ? NSOrderedAscending : NSOrderedDescending;
}

#pragma mark - Tree model (the Win32 HTREEITEM equivalent)

// The interface lives in the header (the panel's root/selection accessors hand
// these out); the implementation of the TreeView.h:57-77 walk is below.

@implementation NppFuncListTreeNode

- (instancetype)init
{
	self = [super init];
	if (self)
		_children = [NSMutableArray array];
	return self;
}

- (nullable NppFuncListTreeNode *)childFrom    // TreeView_GetChild
{
	return _children.firstObject;
}

- (nullable NppFuncListTreeNode *)nextSibling  // TreeView_GetNextSibling
{
	NppFuncListTreeNode *p = _parent;
	if (p == nil)
		return nil;
	const NSUInteger i = [p.children indexOfObjectIdenticalTo:self];
	return (i == NSNotFound || i + 1 >= p.children.count) ? nil : p.children[i + 1];
}

@end

#pragma mark - Widgets

// The flat toolbar button (BTNS_BUTTON / BTNS_CHECK inside the
// TBSTYLE_FLAT|TBSTYLE_TRANSPARENT toolbar, :804). At rest it draws nothing;
// hover and pressed/checked get the themed BUTTON fills, the same palette the
// main toolbar band uses (NppToolbarView.mm:105-108).
@interface NppFlBarButton : NSButton
@property (nonatomic) BOOL checked;
@end

@implementation NppFlBarButton
{
	NSTrackingArea *_trackArea;
	BOOL _hot;
	BOOL _pressed;
}

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		self.title = @"";
		self.bordered = NO;
		self.imagePosition = NSImageOnly;
	}
	return self;
}

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	if (_trackArea != nil)
		[self removeTrackingArea:_trackArea];
	_trackArea = [[NSTrackingArea alloc] initWithRect:self.bounds
	                                          options:(NSTrackingMouseEnteredAndExited |
	                                                   NSTrackingActiveInKeyWindow)
	                                            owner:self
	                                         userInfo:nil];
	[self addTrackingArea:_trackArea];
}

- (void)mouseEntered:(NSEvent *)event { _hot = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event  { _hot = NO;  [self setNeedsDisplay:YES]; }

- (void)setChecked:(BOOL)checked { _checked = checked; [self setNeedsDisplay:YES]; }

- (void)drawRect:(NSRect)dirtyRect
{
	if (_hot || _pressed || _checked)
	{
		const BOOL down = _pressed || _checked;
		const NSRect r = NSInsetRect(self.bounds, 0.5, 0.5);
		// The themed BUTTON hot (light) and pressed/checked (sunken) states.
		NSColor *fill = down
			? [NSColor colorWithSRGBRed:217 / 255.0 green:217 / 255.0 blue:217 / 255.0 alpha:1]
			: [NSColor colorWithSRGBRed:230 / 255.0 green:230 / 255.0 blue:230 / 255.0 alpha:1];
		NSColor *border = down
			? [NSColor colorWithSRGBRed:166 / 255.0 green:166 / 255.0 blue:166 / 255.0 alpha:1]
			: [NSColor colorWithSRGBRed:194 / 255.0 green:194 / 255.0 blue:194 / 255.0 alpha:1];
		[fill setFill];
		NSRectFill(r);
		[border setStroke];
		NSBezierPath *b = [NSBezierPath bezierPathWithRect:r];
		b.lineWidth = 1;
		[b stroke];
	}

	if (self.image != nil)
	{
		const NSSize sz = self.image.size;
		[self.image drawInRect:NSMakeRect((self.bounds.size.width - sz.width) / 2.0,
		                                  (self.bounds.size.height - sz.height) / 2.0,
		                                  sz.width, sz.height)
		            fromRect:NSZeroRect
		           operation:NSCompositingOperationSourceOver
		            fraction:1.0];
	}
}

- (void)mouseDown:(NSEvent *)event
{
	_pressed = YES;
	[self setNeedsDisplay:YES];
	[super mouseDown:event];
	_pressed = NO;
	[self setNeedsDisplay:YES];
}

@end

// The search edit (funclstSearchEditProc :667-692). WM_CHAR VK_ESCAPE clears
// the field (:679-683), VK_TAB forwards VK_TAB to the dialog (:686), which the
// WM_COMMAND branch turns into SetFocus on the visible tree (:953-959).
@interface NppFlSearchField : NSTextField
@property (nonatomic, copy, nullable) void (^keyHandler)(NSEvent *event, BOOL *handled);
// WM_CTLCOLOREDIT's not-found brush (functionListPanel.cpp:786-789). While it
// is set the field paints its own client area: the square bezel always fills
// its interior with the control colour, so the error colour never reaches the
// screen through -setBackgroundColor: (Tier-2, docs/PLATFORM_MAPPING.md).
@property (nonatomic, strong, nullable) NSColor *errorFill;
@end

@implementation NppFlSearchField

- (void)setErrorFill:(NSColor *)errorFill
{
	_errorFill = errorFill;
	[(NSTextFieldCell *)self.cell setDrawsBackground:errorFill == nil];   // the fill is ours now
	[self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect
{
	if (_errorFill == nil)
	{
		[super drawRect:dirtyRect];
		return;
	}

	// The reference swaps the edit's brush for the error colour and keeps the
	// WS_EX_CLIENTEDGE frame (:786-789); drawInteriorWithFrame: replays the
	// text pass — in TXT_COLOR — on top of that fill.
	[_errorFill set];
	NSRectFill(self.bounds);
	[[NSColor tertiaryLabelColor] set];
	NSFrameRectWithWidth(NSInsetRect(self.bounds, 0.5, 0.5), 1.0);
	[self.cell drawInteriorWithFrame:NSInsetRect(self.bounds, 2.0, 1.0) inView:self];
}

- (void)keyDown:(NSEvent *)event
{
	BOOL handled = NO;
	if (self.keyHandler != nil)
		self.keyHandler(event, &handled);
	if (!handled)
		[super keyDown:event];
}

@end

// The tree view. Key handling is the TVN_KEYDOWN branch of notified()
// (:569-595), which the panel owns; the subclass only offers the hook.
@interface NppFlOutlineView : NSOutlineView
@property (nonatomic, copy, nullable) BOOL (^keyHandler)(NSEvent *event);
@end

@implementation NppFlOutlineView

- (void)keyDown:(NSEvent *)event
{
	if (self.keyHandler != nil && self.keyHandler(event))
		return;                 // the reference's DWLP_MSGRESULT 1 (no beep)
	[super keyDown:event];
}

@end

// IDD_FUNCLIST_PANEL's client area. Flipped so the WM_SIZE arithmetic of
// :999-1019 reads the same way as the Windows code.
@protocol NppFlLayoutOwner <NSObject>
- (void)layoutPanelContent:(NSView *)content;
@end

@interface NppFlPanelContentView : NSView
@property (nonatomic, weak) id<NppFlLayoutOwner> layoutOwner;
@end

@implementation NppFlPanelContentView

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	// The dialog background behind the tree gap (:804 TBSTYLE_TRANSPARENT
	// leaves the band transparent over this grey).
	[NppFlDialogFaceColor() setFill];
	NSRectFill(self.bounds);
}

- (void)layout
{
	[super layout];
	[self.layoutOwner layoutPanelContent:self];
}

@end

#pragma mark - The panel

@interface NppFunctionListPanel () <NSOutlineViewDataSource, NSOutlineViewDelegate,
                                    NSTextFieldDelegate, NppFlLayoutOwner>
// IsWindowVisible(_hSelf) — the panel's client page is visible exactly while
// it is the container's active, unhidden page inside a visible container.
- (BOOL)isVisible;
@property (nonatomic, readwrite) BOOL showingSearchResult;   // _pTreeView (:80)
@property (nonatomic, readwrite) BOOL parserReady;

@property (nonatomic, strong) NppFlPanelContentView *content;
@property (nonatomic, strong) NSView *toolbarBand;
@property (nonatomic, strong) NppFlSearchField *searchEdit;
@property (nonatomic, strong) NppFlBarButton *sortButton;
@property (nonatomic, strong) NppFlBarButton *reloadButton;
@property (nonatomic, strong) NppFlBarButton *prefsButton;
@property (nonatomic, strong) NSScrollView *mainScroll;
@property (nonatomic, strong) NSScrollView *auxScroll;
@property (nonatomic, strong) NppFlOutlineView *treeView;             // _treeView
@property (nonatomic, strong) NppFlOutlineView *treeViewSearchResult; // _treeViewSearchResult
@property (nonatomic, strong, nullable) NppFuncListTreeNode *flMainRoot;
@property (nonatomic, strong, nullable) NppFuncListTreeNode *flAuxRoot;
@property (nonatomic, strong) NSArray<NSImage *> *treeImages;         // the image list
@property (nonatomic, strong, nullable) NSMenu *preferencesMenu;      // _hPreferencesMenu
@property (nonatomic) COLORREF bgColor;
@property (nonatomic) COLORREF fgColor;

// The _treeView / _treeViewSearchResult display(true/false) pair.
- (void)showSearchResultTree:(BOOL)show;
- (void)refreshOutline:(NSOutlineView *)ov;
- (void)updateSearchEditNotFoundColour;
- (void)searchFuncAndSwitchView;
- (void)handleSearchFieldKey:(NSEvent *)event handled:(BOOL *)handled;

// WM_INITDIALOG's widget builders + the model/tree helpers (declared so the
// earlier members can call them).
- (void)buildInterface;
- (NppFlBarButton *)makeBarButton:(NSString *)imageName action:(SEL)action toolTip:(NSString *)tip;
- (NppFlOutlineView *)makeTreeView:(NSScrollView **)outScroll;
- (void)installSearchFieldKeys;
- (void)initPreferencesMenu;
- (void)setSearchEditText:(NSString *)text;
- (void)sortCurrentTreeAlphabetically:(BOOL)alphabetical;
- (BOOL)openSelectionInTree:(NSOutlineView *)treeView;
- (void)buildAuxTreeWithText:(NSString *)text2search;
- (NSString *)currentFileName;
- (void)refreshEditView;
- (void)addEntry:(const std::wstring &)nodeName displayText:(const std::wstring &)displayText pos:(size_t)pos;
- (NppFuncListTreeNode *)addItem:(NSString *)itemName toParent:(nullable NppFuncListTreeNode *)parent
					   imageIndex:(NSInteger)iImage lParam:(nullable NSString *)lParam;
- (nullable NppFuncListTreeNode *)searchSubItemByName:(NSString *)itemName
                                            inParent:(nullable NppFuncListTreeNode *)parent;
- (void)sortNode:(nullable NppFuncListTreeNode *)node recursive:(BOOL)isRecusive;
- (void)customSortNode:(nullable NppFuncListTreeNode *)node recursive:(BOOL)isRecursive;
- (void)searchLeafAndBuildTree:(NppFuncListTreeNode *)tree2Build text:(NSString *)text2Search
		   imageIndex:(NSInteger)index2Search fromSearch:(nullable NppFuncListTreeNode *)tree2Search;
- (BOOL)retrieveFoldingStateTo:(NppTreeStateNode &)treeState2Construct
                          node:(nullable NppFuncListTreeNode *)treeviewNode;
- (BOOL)restoreFoldingStateFrom:(const NppTreeStateNode &)treeState2Compare
                           node:(nullable NppFuncListTreeNode *)treeviewNode
                        outline:(NSOutlineView *)ov;
- (void)addInStateArray:(const NppTreeStateNode &)tree2Update search:(const wchar_t *)searchText
               isSorted:(bool)isSorted;
- (nullable NppFlTreeParams *)getFromStateArray:(const std::wstring &)fullFilePath;
- (void)expandItem:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov;
- (void)foldItem:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov;
- (void)toggleExpandCollapse:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov;
- (void)selectItem:(nullable NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov;
- (nullable NppFuncListTreeNode *)selectionOfOutline:(NSOutlineView *)ov;
- (void)reexpand:(nullable NppFuncListTreeNode *)node outline:(NSOutlineView *)ov;
- (nullable NppFuncListTreeNode *)rootOfOutline:(NSOutlineView *)outlineView;
- (NppFlOutlineView *)pTreeView;
@end

@implementation NppFunctionListPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_findLine = -1;
		_findEndLine = -1;
		_findItem = nil;
		_isClosed = NO;               // DockingDlgInterface.h:117 (the class
		                              // default; the dispatcher creates the
		                              // panel lazily, which is the reference's
		                              // null _pFuncList check)
		_showingSearchResult = NO;
		_bgColor = 0x00FFFFFF;        // launchFunctionList :8012-8016 feeds the
		_fgColor = 0x00000000;        // editor's default colours on first show
		[self buildInterface];        // WM_INITDIALOG (:792-913)
		[self initPreferencesMenu];   // :794
		[self initParser];            // init() (:463-504)
	}
	return self;
}

// WM_INITDIALOG (:792-913) — the toolbar band (the 105pt separator that holds
// the search edit, then sort/reload/preferences), the two tree views and the
// initial display state (:907 _treeView.display()).
- (void)buildInterface
{
	_content = [[NppFlPanelContentView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];
	_content.layoutOwner = self;

	// The toolbar control (:804-874).
	_toolbarBand = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, kFlToolbarHeight)];
	_toolbarBand.wantsLayer = YES;
	_toolbarBand.layer.backgroundColor = NppFlDialogFaceColor().CGColor;
	[_content addSubview:_toolbarBand];

	// The search edit (:882-898): WS_EX_CLIENTEDGE -> the square-bezel
	// NSTextField at (2,2), 100x20, a child of the toolbar band.
	_searchEdit = [[NppFlSearchField alloc] initWithFrame:NSMakeRect(2, 2, kFlEditWidth, kFlEditHeight)];
	_searchEdit.font = [NSFont systemFontOfSize:11];   // the default GUI font (:889-898)
	_searchEdit.bezeled = YES;
	_searchEdit.bezelStyle = NSTextFieldSquareBezel;
	_searchEdit.drawsBackground = YES;
	_searchEdit.backgroundColor = [NSColor whiteColor];
	_searchEdit.textColor = [NSColor textColor];
	_searchEdit.focusRingType = NSFocusRingTypeNone;
	_searchEdit.cell.usesSingleLineMode = YES;
	_searchEdit.cell.wraps = NO;
	_searchEdit.cell.scrollable = YES;
	_searchEdit.delegate = self;
	[_toolbarBand addSubview:_searchEdit];
	[self installSearchFieldKeys];

	// The three buttons (:851-867): IDC_SORTBUTTON_FUNCLIST (BTNS_CHECK),
	// IDC_RELOADBUTTON_FUNCLIST and IDC_PREFERENCEBUTTON_FUNCLIST.
	_sortButton = [self makeBarButton:@"funclist-sort" action:@selector(sortButtonClicked:)
	                            toolTip:@"Sort"];
	_reloadButton = [self makeBarButton:@"funclist-reload" action:@selector(reloadButtonClicked:)
	                            toolTip:@"Reload"];
	_prefsButton = [self makeBarButton:@"funclist-prefs" action:@selector(preferenceButtonClicked:)
	                           toolTip:@"Preferences"];
	[_toolbarBand addSubview:_sortButton];
	[_toolbarBand addSubview:_reloadButton];
	[_toolbarBand addSubview:_prefsButton];

	NSScrollView *mainScroll = nil;
	NSScrollView *auxScroll = nil;
	_treeView = [self makeTreeView:&mainScroll];
	_treeViewSearchResult = [self makeTreeView:&auxScroll];
	_mainScroll = mainScroll;
	_auxScroll = auxScroll;
	[_content addSubview:mainScroll];
	[_content addSubview:auxScroll];

	auxScroll.hidden = YES;   // only _treeView.display() at :907 — the scroll
	                          // view is the Win32 tree control, so it is the
	                          // view that hides (_treeViewSearchResult stays
	                          // visible inside it)
	[self setTVImageList];                // :902 — both trees get the image list
	[_content layoutSubtreeIfNeeded];
}

- (NppFlBarButton *)makeBarButton:(NSString *)imageName
                           action:(SEL)action
                          toolTip:(NSString *)tip
{
	NppFlBarButton *b = [[NppFlBarButton alloc]
		initWithFrame:NSMakeRect(0, (kFlToolbarHeight - kFlIconSize) / 2.0,
		                         kFlIconSize + 6, kFlIconSize)];
	// _iconListVector.at(NppDarkMode::isEnabled() ? 1 : 0) — the panel toolbar's
	// two-entry set (functionListPanel.cpp:919). nppPanelToolbarArt() is that
	// choice (Phase 55).
	b.image = [NSImage imageNamed:nppPanelToolbarArt(imageName)];
	b.imageScaling = NSImageScaleNone;
	b.target = self;
	b.action = action;
	b.toolTip = tip;                      // TTN_GETDISPINFO (:535-551)
	return b;
}

// TreeView::init (:37-69) — the bordered, scrollable tree with 16px images on
// 18pt rows. Tier-3: NSOutlineView draws the modern disclosure triangle in
// place of the Win32 +/- boxes and has no TVS_HASLINES connector lines.
- (NppFlOutlineView *)makeTreeView:(NSScrollView **)outScroll
{
	NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)];
	scroll.hasVerticalScroller = YES;
	scroll.hasHorizontalScroller = YES;
	scroll.borderType = NSBezelBorder;    // WS_BORDER (TreeView.cpp:47-58)
	scroll.autohidesScrollers = YES;

	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"functionList"];
	col.resizingMask = NSTableColumnUserResizingMask;
	col.minWidth = 40;

	NppFlOutlineView *ov = [[NppFlOutlineView alloc] initWithFrame:scroll.bounds];
	ov.headerView = nil;
	ov.rowSizeStyle = NSTableViewRowSizeStyleCustom;
	ov.rowHeight = kFlRowHeight;
	ov.intercellSpacing = NSMakeSize(0, 0);
	ov.indentationPerLevel = kFlIndent;
	ov.dataSource = self;
	ov.delegate = self;
	ov.allowsMultipleSelection = NO;
	ov.allowsEmptySelection = YES;
	ov.gridStyleMask = NSTableViewGridNone;
	ov.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;  // TVS_SHOWSELALWAYS
	ov.focusRingType = NSFocusRingTypeNone;
	ov.autoresizesOutlineColumn = NO;
	ov.backgroundColor = NppFlColorFrom(_bgColor);
	[ov addTableColumn:col];
	ov.outlineTableColumn = col;
	ov.target = self;
	ov.doubleAction = @selector(treeDoubleClicked:);   // NM_DBLCLK (:558-563)

	// TVN_KEYDOWN (:569-595).
	__weak NppFunctionListPanel *self_ = self;
	__weak NppFlOutlineView *weakOv = ov;
	ov.keyHandler = ^BOOL(NSEvent *event) {
		return [self_ handleTreeKey:event forOutline:weakOv];
	};

	scroll.documentView = ov;
	*outScroll = scroll;
	return ov;
}

// WM_SIZE (:999-1019) — the band spans the width, the two trees share the rect
// below it (band bottom + 4pt).
- (void)layoutPanelContent:(NSView *)content
{
	const CGFloat width = content.bounds.size.width;
	const CGFloat height = content.bounds.size.height;

	_toolbarBand.frame = NSMakeRect(0, 0, width, kFlToolbarHeight);

	// The separator is editWidthSep wide (tbButtons[0].iBitmap = editWidthSep,
	// :846), then the 16pt buttons on their measured pitch.
	_searchEdit.frame = NSMakeRect(2, 2, kFlEditWidth, kFlEditHeight);
	NSUInteger i = 0;
	for (NppFlBarButton *b in @[ _sortButton, _reloadButton, _prefsButton ])
	{
		b.frame = NSMakeRect(kFlEditSeparator + i * kFlButtonPitch,
		                     (kFlToolbarHeight - kFlIconSize) / 2.0,
		                     kFlIconSize + 6, kFlIconSize);
		++i;
	}

	const CGFloat treeHeight = MAX(0.0, height - kFlToolbarHeight - kFlTreeGap);
	const NSRect treeRect = NSMakeRect(0, kFlToolbarHeight + kFlTreeGap, width, treeHeight);
	_mainScroll.frame = treeRect;
	_auxScroll.frame = treeRect;
}

// init (:463-504) — the two rule directories. Tier-3: the CopyFile that seeds
// <userPath>\functionList on Windows copies a *directory* and therefore always
// fails there too, so both branches end in the same
// init(userPath, installPath) call — the manager's own fallback
// (NppFunctionParser.cpp:24-37) is the real mechanism. The port ships the
// rules in the bundle's Resources (nppAppDefaults()._nppPath, AppDelegate
// :460-468) and never copies them into the user directory, matching the
// Phase-40 autoCompletion precedent. localConf (_isLocal) is the Tier-4 seam:
// the port has no local-mode switch.
- (void)initParser
{
	std::wstring funcListXmlPath = nppAppDefaults()._userPath;
	pathAppend(funcListXmlPath, L"functionList");

	std::wstring funcListDefaultXmlPath = nppAppDefaults()._nppPath;
	pathAppend(funcListDefaultXmlPath, L"functionList");

	_parserReady = _funcParserMgr.init(funcListXmlPath, funcListDefaultXmlPath, &_pEditView);
}

#pragma mark - NppDockablePanel (launchFunctionList, Notepad_plus.cpp:7976-8020)

- (NSView *)panelContentView  { return _content; }
- (NSString *)panelName { return FL_PANELTITLE; }        // FL_PANELTITLE (:31) / PanelTitle
- (NSInteger)panelDlgID { return IDM_VIEW_FUNC_LIST; }   // data.dlgID (:8008)
- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSUInteger)panelUMask
{
	// data.uMask (:7991) — default to the right container, a tab icon and the
	// panel's own colours.
	return DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"funclist-panel"); }   // IDR_FUNC_LIST_ICO*

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window (an arbitrary
	// per-dialog size, DockingManager.cpp:590-593). The native equivalent is a
	// modest centred panel, like the other dockable panels here.
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 240, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:602-605) — SendMessage(_hParent, WM_COMMAND, IDM_VIEW_FUNC_LIST).
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_VIEW_FUNC_LIST];
	return YES;
}

// DMN_SWITCHIN (:598-601) — the client became the container's visible page,
// which is what the reference's reload-on-switch does.
- (void)panelSwitchedIn { [self reload]; }

#pragma mark - Colours (launchFunctionList :8012-8016)

- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_treeView.backgroundColor = NppFlColorFrom(bgColour);
	_treeViewSearchResult.backgroundColor = NppFlColorFrom(bgColour);
}

- (void)setForegroundColor:(COLORREF)fgColour
{
	// NppDarkMode.cpp:3187 (TreeView_SetTextColor) — the tree's text follows
	// the editor's default foreground.
	_fgColor = fgColour;
	[_treeView reloadData];
	[_treeViewSearchResult reloadData];
}

// setTVImageList (:714-732) — the std/dark/light root-node-leaf triplets and
// TreeView::getImageIds' chooser (TreeView.cpp:379-407, the classic gate of
// setImageList at :326-336). IDI_FUNCLIST_ROOT/_DM/_ROOT2 are aliases of
// IDI_PROJECT_FILE/_DM/_FILE2 (resource.h:313-323, "using same file"), which is
// why the port's funclist-root* assets came from project_file*.ico.
// refreshDarkMode: below re-runs this on every NPPM_INTERNAL_REFRESHDARKMODE.
- (void)setTVImageList
{
	_treeImages = @[
		nppTreeViewImage(@"funclist-root"),
		nppTreeViewImage(@"funclist-node"),
		nppTreeViewImage(@"funclist-leaf"),
	];
}

// NPPM_INTERNAL_REFRESHDARKMODE (:915-931) — the image triplet plus the
// tree's own text colour, which setSyntaxHiliting keeps from the theme.
- (void)refreshDarkMode
{
	[self setTVImageList];
	[_treeView reloadData];
	[_treeViewSearchResult reloadData];
}

#pragma mark - Tree data source / delegate

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(nullable id)item
{
	if (item == nil)
		return [self rootOfOutline:outlineView] != nil ? 1 : 0;
	return [(NppFuncListTreeNode *)item children].count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(nullable id)item
{
	if (item == nil)
		return [self rootOfOutline:outlineView];
	return [(NppFuncListTreeNode *)item children][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item
{
	return [(NppFuncListTreeNode *)item children].count > 0;
}

- (nullable id)outlineView:(NSOutlineView *)outlineView
	objectForTableColumn:(nullable NSTableColumn *)tableColumn
					item:(id)item
{
	// The view-based delegate below answers the row (TVM_GETITEM's TVIF_TEXT
	// would be the string here).
	return nil;
}

- (NSTableCellView *)outlineView:(NSOutlineView *)outlineView
			 viewForTableColumn:(nullable NSTableColumn *)tableColumn
							item:(id)item
{
	NppFuncListTreeNode *node = (NppFuncListTreeNode *)item;

	NSTableCellView *cell = [outlineView makeViewWithIdentifier:@"flCell" owner:self];
	if (cell == nil)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 200, kFlRowHeight)];
		cell.identifier = @"flCell";

		NSTextField *tf = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 200, kFlRowHeight)];
		tf.bordered = NO;
		tf.drawsBackground = NO;
		tf.editable = NO;
		tf.selectable = NO;
		tf.font = [NSFont systemFontOfSize:11];
		tf.lineBreakMode = NSLineBreakByClipping;   // the tree scrolls horizontally
		tf.cell.usesSingleLineMode = YES;
		tf.translatesAutoresizingMaskIntoConstraints = NO;
		cell.textField = tf;
		[cell addSubview:tf];

		NSImageView *iv = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, kFlIconSize, kFlIconSize)];
		iv.imageScaling = NSImageScaleNone;
		iv.translatesAutoresizingMaskIntoConstraints = NO;
		cell.imageView = iv;
		[cell addSubview:iv];

		// The reference's SysTreeView32 draws the 16x16 image-list icon and the
		// label as one unit: the text starts a couple of pixels after the icon
		// and the icon slot is reserved for every item, image or not. An
		// NSTableCellView only places its subviews when they are given to Auto
		// Layout, so pin them here — unconstrained both land on the cell origin
		// and the icon covers the label's first glyph.
		[NSLayoutConstraint activateConstraints:@[
			[iv.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor],
			[iv.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
			[iv.widthAnchor constraintEqualToConstant:kFlIconSize],
			[iv.heightAnchor constraintEqualToConstant:kFlIconSize],
			[tf.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:2],
			[tf.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
			[tf.trailingAnchor constraintLessThanOrEqualToAnchor:cell.trailingAnchor],
		]];
	}

	// TVIF_IMAGE — the image-list index.
	cell.imageView.image = ((NSUInteger)node.imageIndex < _treeImages.count)
		? _treeImages[(NSUInteger)node.imageIndex] : nil;

	// TVIF_TEXT + the item's foreground colour.
	cell.textField.stringValue = node.displayName ?: @"";
	cell.textField.textColor = NppFlColorFrom(_fgColor);
	return cell;
}

// TVIS_EXPANDED — the model mirrors the control's expansion so
// retrieveFoldingStateTo can read it (:775-805).
- (void)outlineView:(NSOutlineView *)outlineView didExpandItem:(id)item
{
	[(NppFuncListTreeNode *)item setIsExpanded:YES];
}

- (void)outlineView:(NSOutlineView *)outlineView didCollapseItem:(id)item
{
	[(NppFuncListTreeNode *)item setIsExpanded:NO];
}

- (NppFuncListTreeNode *)rootOfOutline:(NSOutlineView *)outlineView
{
	return outlineView == (NSOutlineView *)_treeViewSearchResult ? _flAuxRoot : _flMainRoot;
}

- (NppFlOutlineView *)pTreeView
{
	// _pTreeView (:80) — the operations run on the visible tree.
	return _showingSearchResult ? _treeViewSearchResult : _treeView;
}

#pragma mark - Item operations (the TreeView wrapper)

// TreeView::addItem (:220-242) — TVI_LAST under hParentItem. The port's tree
// has exactly one root, so a nil parent means "the root's children".
- (NppFuncListTreeNode *)addItem:(NSString *)itemName
						toParent:(nullable NppFuncListTreeNode *)parent
					   imageIndex:(NSInteger)iImage
						 lParam:(nullable NSString *)lParam
{
	NppFuncListTreeNode *item = [[NppFuncListTreeNode alloc] init];
	item.displayName = itemName;
	item.imageIndex = iImage;        // TVIF_IMAGE + TVIF_SELECTEDIMAGE
	item.lParamStr = lParam;         // TVIF_PARAM
	item.parent = parent;
	if (parent != nil)
		[parent.children addObject:item];
	return item;
}

// TreeView::searchSubItemByName (:291-318) — lstrcmp over the children of
// hParentItem (the roots when it is NULL).
- (nullable NppFuncListTreeNode *)searchSubItemByName:(NSString *)itemName
											 inParent:(nullable NppFuncListTreeNode *)parent
{
	NppFuncListTreeNode *item = parent != nil ? [parent childFrom] : _flMainRoot;
	while (item != nil)
	{
		if (NppFlLstrcmp(itemName, item.displayName) == NSOrderedSame)
			return item;
		item = [item nextSibling];
	}
	return nil;
}

// TreeView::removeAllItems (:258-268).
- (void)removeAllEntries
{
	_flMainRoot = nil;
	[_treeView reloadData];
}

// TreeView::expand (:79-81) / fold (:83-85) / toggleExpandCollapse (:98-100).
- (void)expandItem:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov
{
	[item setIsExpanded:YES];
	[ov expandItem:item expandChildren:NO];
}

- (void)foldItem:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov
{
	[item setIsExpanded:NO];
	[ov collapseItem:item collapseChildren:YES];
}

- (void)toggleExpandCollapse:(NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov
{
	if (item.isExpanded)
		[self foldItem:item inOutline:ov];
	else
		[self expandItem:item inOutline:ov];
}

// TreeView::selectItem (:63-65) — TreeView_SelectItem selects and scrolls the
// item into view. A child of a collapsed branch has no row on macOS (Windows
// keeps the item hidden too), so only visible rows are selected.
- (void)selectItem:(nullable NppFuncListTreeNode *)item inOutline:(NSOutlineView *)ov
{
	if (item == nil)
		return;
	const NSInteger row = [ov rowForItem:item];
	if (row < 0)
		return;
	[ov selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[ov scrollRowToVisible:row];
}

- (nullable NppFuncListTreeNode *)selectionOfOutline:(NSOutlineView *)ov
{
	return (NppFuncListTreeNode *)[ov itemAtRow:[ov selectedRow]];   // TreeView_GetSelection
}

- (nullable NppFuncListTreeNode *)selection
{
	return [self selectionOfOutline:[self pTreeView]];
}

// The two orders over the model, applied with std::stable_sort so equal
// siblings keep their insertion order (the Win32 control's own sort is
// unstable, and its callbacks treat equal items as "not greater").
- (void)sortChildrenOf:(NppFuncListTreeNode *)node
                    by:(NSComparisonResult (^)(NppFuncListTreeNode *, NppFuncListTreeNode *))cmp
{
	NSMutableArray<NppFuncListTreeNode *> *kids = node.children;
	const NSUInteger n = kids.count;
	if (n < 2)
		return;

	std::vector<NppFuncListTreeNode *> v;
	v.reserve(n);
	for (NSUInteger i = 0; i < n; ++i)
		v.push_back(kids[i]);

	std::stable_sort(v.begin(), v.end(), [&](NppFuncListTreeNode *a, NppFuncListTreeNode *b) {
		return cmp(a, b) == NSOrderedAscending;
	});

	[kids removeAllObjects];
	for (NSUInteger i = 0; i < n; ++i)
		[kids addObject:v[i]];
}

// _pTreeView->sort(...) / _pTreeView->customSorting(...) — the reorder plus
// the row refresh the common control performs by itself (Tier-3: sorting the
// model means telling NSOutlineView about the new order).
- (void)sortCurrentTreeAlphabetically:(BOOL)alphabetical
{
	NSOutlineView *ov = [self pTreeView];
	NppFuncListTreeNode *root = [self rootOfOutline:ov];

	if (alphabetical)
		[self sortNode:root recursive:YES];
	else
		[self customSortNode:root recursive:YES];

	[self refreshOutline:ov];
}

// TreeView::sort (:834-842) — TVM_SORTCHILDREN with the control's default
// comparison: lstrcmp over the item text.
- (void)sortNode:(nullable NppFuncListTreeNode *)node recursive:(BOOL)isRecusive
{
	if (node == nil)
		return;

	[self sortChildrenOf:node by:^NSComparisonResult(NppFuncListTreeNode *a, NppFuncListTreeNode *b) {
		return NppFlLstrcmp(a.displayName, b.displayName);
	}];

	if (!isRecusive)
		return;
	for (NppFuncListTreeNode *child in node.children)
		[self sortNode:child recursive:isRecusive];
}

// TreeView::customSorting (:845-858) with categorySortFunc (:187-198) — the
// lParam positions, ascending.
- (void)customSortNode:(nullable NppFuncListTreeNode *)node recursive:(BOOL)isRecursive
{
	if (node == nil)
		return;

	[self sortChildrenOf:node by:^NSComparisonResult(NppFuncListTreeNode *a, NppFuncListTreeNode *b) {
		const size_t pos1 = NppFlWtoiUnsigned(a.lParamStr);
		const size_t pos2 = NppFlWtoiUnsigned(b.lParamStr);
		if (pos1 == pos2)
			return NSOrderedSame;
		return pos1 < pos2 ? NSOrderedAscending : NSOrderedDescending;
	}];

	if (!isRecursive)
		return;
	for (NppFuncListTreeNode *child in node.children)
		[self customSortNode:child recursive:isRecursive];
}

// TreeView::searchLeafAndBuildTree (:727-772) + searchLeafRecusivelyAndBuildTree
// (:735-772) — copy every item whose image index is index2Search and whose
// label contains the upper-cased text into the aux tree (:756-760 copies text,
// image and lParam).
- (void)searchLeafAndBuildTree:(NppFuncListTreeNode *)tree2Build
						  text:(NSString *)text2Search
					 imageIndex:(NSInteger)index2Search
					fromSearch:(nullable NppFuncListTreeNode *)tree2Search
{
	if (tree2Search == nil)
		return;

	if (tree2Search.imageIndex == index2Search)
	{
		const std::wstring itemNameUpperCase = stringToUpper(NppFlW(tree2Search.displayName));
		const std::wstring text2SearchUpperCase = stringToUpper(NppFlW(text2Search));

		if (itemNameUpperCase.find(text2SearchUpperCase) != std::wstring::npos)
			[self addItem:tree2Search.displayName toParent:tree2Build
				imageIndex:tree2Search.imageIndex lParam:tree2Search.lParamStr];
	}

	for (NppFuncListTreeNode *child in tree2Search.children)
		[self searchLeafAndBuildTree:tree2Build text:text2Search imageIndex:index2Search
						  fromSearch:child];
}

// TreeView::retrieveFoldingStateTo (:775-805) — label, expanded/selected, the
// lParam text as _extraData and the children, depth-first.
- (BOOL)retrieveFoldingStateTo:(NppTreeStateNode &)treeState2Construct
						  node:(nullable NppFuncListTreeNode *)treeviewNode
{
	if (treeviewNode == nil)
		return false;

	treeState2Construct._label = NppFlW(treeviewNode.displayName);
	treeState2Construct._isExpanded = treeviewNode.isExpanded;
	treeState2Construct._isSelected = treeviewNode.isSelected;

	if (treeviewNode.lParamStr != nil)
		treeState2Construct._extraData = NppFlW(treeviewNode.lParamStr);

	for (NppFuncListTreeNode *child in treeviewNode.children)
	{
		treeState2Construct._children.push_back(NppTreeStateNode());
		[self retrieveFoldingStateTo:treeState2Construct._children.back() node:child];
	}
	return true;
}

// TreeView::restoreFoldingStateFrom (:807-832).
- (BOOL)restoreFoldingStateFrom:(const NppTreeStateNode &)treeState2Compare
						   node:(nullable NppFuncListTreeNode *)treeviewNode
						outline:(NSOutlineView *)ov
{
	if (treeviewNode == nil)
		return false;

	if (treeState2Compare._isExpanded)
		[self expandItem:treeviewNode inOutline:ov];
	else
		[self foldItem:treeviewNode inOutline:ov];

	if (treeState2Compare._isSelected)
		[self selectItem:treeviewNode inOutline:ov];

	size_t i = 0;
	bool isOk = true;
	for (NppFuncListTreeNode *child in treeviewNode.children)
	{
		if (i >= treeState2Compare._children.size())
			return false;
		isOk = [self restoreFoldingStateFrom:treeState2Compare._children.at(i) node:child outline:ov];
		if (!isOk)
			break;
		++i;
	}
	return isOk;
}

#pragma mark - addInStateArray / getFromStateArray (:115-147)

- (void)addInStateArray:(const NppTreeStateNode &)tree2Update
				 search:(const wchar_t *)searchText
			   isSorted:(bool)isSorted
{
	bool found = false;
	for (size_t i = 0, len = _treeParams.size(); i < len; ++i)
	{
		if (_treeParams[i]._treeState._extraData == tree2Update._extraData)
		{
			_treeParams[i]._searchParameters._text2Find = searchText;
			_treeParams[i]._searchParameters._doSort = isSorted;
			_treeParams[i]._treeState = tree2Update;
			found = true;
		}
	}

	if (!found)
	{
		NppFlTreeParams params;
		params._treeState = tree2Update;
		params._searchParameters._text2Find = searchText;
		params._searchParameters._doSort = isSorted;
		_treeParams.push_back(params);
	}
}

- (nullable NppFlTreeParams *)getFromStateArray:(const std::wstring &)fullFilePath
{
	for (size_t i = 0, len = _treeParams.size(); i < len; ++i)
	{
		if (_treeParams[i]._treeState._extraData == fullFilePath)
			return &_treeParams[i];
	}
	return nullptr;
}

#pragma mark - Functionalities

// Notepad_plus::_pEditView — the reference hands the parser manager the address
// of that live pointer; the port snapshots the active view's seam into
// _pEditView (whose address init() received) before every use.
- (void)refreshEditView
{
	_pEditView = [_viewManager.editView nppEngine];
}

// addEntry (:81-108) — the node row (created once per name) and the leaf.
- (void)addEntry:(const std::wstring &)nodeName
	 displayText:(const std::wstring &)displayText
			 pos:(size_t)pos
{
	NppFuncListTreeNode *itemParent = nil;
	const std::wstring posStr = std::to_wstring(pos);

	NppFuncListTreeNode *root = _flMainRoot;

	if (!nodeName.empty())
	{
		itemParent = [self searchSubItemByName:NppFlStr(nodeName) inParent:root];
		if (itemParent == nil)
			itemParent = [self addItem:NppFlStr(nodeName) toParent:root
							 imageIndex:INDEX_NODE lParam:NppFlStr(posStr)];
	}
	else
		itemParent = root;

	[self addItem:NppFlStr(displayText) toParent:itemParent imageIndex:INDEX_LEAF
		   lParam:NppFlStr(posStr)];
}

// reload (:273-372).
- (void)reload
{
	// :275-280 read the vertical scroll position — inert on Windows as well:
	// TreeView::init (TreeView.cpp:47-58) never passes WS_VSCROLL, so
	// isScrollBarOn is always 0 and the Get/SetScrollInfo pair never runs.

	// clean up (:282-296)
	_findLine = -1;
	_findEndLine = -1;
	NppTreeStateNode currentTree;
	const bool isOK = [self retrieveFoldingStateTo:currentTree node:_flMainRoot];
	if (isOK)
	{
		const std::wstring text2Search = NppFlW(_searchEdit.stringValue);
		const bool isSorted = [self shouldSort];
		[self addInStateArray:currentTree search:text2Search.c_str() isSorted:isSorted];
	}
	[self removeAllEntries];
	[self setSearchEditText:@""];      // WM_SETTEXT (:295) — EN_CHANGE follows
	[self setSort:NO];

	_foundFuncInfos.clear();

	[self refreshEditView];
	Buffer *currentBuf = _pEditView != nullptr ? _pEditView->getCurrentBuffer() : nullptr;
	if (currentBuf == nullptr)
		return;

	const wchar_t *fn = currentBuf->getFileName();
	LangType langID = currentBuf->getLangType();
	if (langID == L_JS_EMBEDDED)
		langID = L_JAVASCRIPT;

	const wchar_t *udln = nullptr;
	if (langID == L_USER)
		udln = currentBuf->getUserDefineLangName();

	// shlwapi PathFindExtension (:312) -> the port's POSIX path helper.
	const std::wstring fnString = fn != nullptr ? std::wstring(fn) : std::wstring();
	const wchar_t *ext = nppPathFindExtension(fnString);

	const bool parsedOK = _funcParserMgr.parse(_foundFuncInfos, AssociationInfo(-1, langID, ext, udln));
	if (parsedOK)
	{
		// The root row: the file name, INDEX_ROOT, lParam "-1" (:317-321).
		_flMainRoot = [[NppFuncListTreeNode alloc] init];
		_flMainRoot.displayName = NppFlStr(fnString);
		_flMainRoot.imageIndex = INDEX_ROOT;
		_flMainRoot.lParamStr = @"-1";
	}

	// Tier-2: the reference converts the parsed bytes with the document
	// codepage (:324-329); the port's documents are always SC_CP_UTF8.
	for (const auto &foundFuncInfo : _foundFuncInfos)
		[self addEntry:NppFlParsed(foundFuncInfo._data2)
		   displayText:NppFlParsed(foundFuncInfo._data)
				  pos:static_cast<size_t>(foundFuncInfo._pos)];

	[_treeView reloadData];

	NppFuncListTreeNode *root = _flMainRoot;
	if (root != nil)
	{
		// The root's lParam becomes the full file path — the key of the
		// folding-state table (:331-342).
		const std::wstring fullFilePath = currentBuf->getFullPathName();
		root.lParamStr = NppFlStr(fullFilePath);

		NppFlTreeParams *previousParams = [self getFromStateArray:fullFilePath];
		if (previousParams == nullptr)
		{
			[self setSearchEditText:@""];         // :346
			[self setSort:NppParameters::getInstance().getNppGUI()._shouldSortFunctionList ? YES : NO];
			[self sortOrUnsort];
			[self expandItem:root inOutline:_treeView];
		}
		else
		{
			[self setSearchEditText:NppFlStr(previousParams->_searchParameters._text2Find)];   // :353

			const bool isSort = previousParams->_searchParameters._doSort;
			[self setSort:isSort ? YES : NO];
			if (isSort)
				[self sortCurrentTreeAlphabetically:YES];   // :358

			[self restoreFoldingStateFrom:previousParams->_treeState
									node:root
								  outline:_treeView];
		}
	}

	// invalidate the editor rect (:364-365) — WM_CTLCOLOREDIT runs on every
	// paint of the edit, so the port recomputes the not-found palette here.
	[self updateSearchEditNotFoundColour];
}

// Tier-3: Windows' SetWindowText on the edit control fires EN_CHANGE, which
// the reference's WM_COMMAND branch turns into searchFuncAndSwitchView
// (:942-951). -[NSTextField setStringValue:] is silent on macOS, so the
// notification is replayed at the same points.
- (void)setSearchEditText:(NSString *)text
{
	_searchEdit.stringValue = text ?: @"";
	[self searchFuncAndSwitchView];
}

// markEntry (:400-418) — the caret line's function, highlighted in the tree.
- (void)markEntry
{
	[self refreshEditView];
	if (_pEditView == nullptr)
		return;

	const NSInteger lineNr = static_cast<NSInteger>(_pEditView->getCurrentLineNumber());
	if (_findLine != -1 && _findEndLine != -1 && lineNr >= _findLine && lineNr < _findEndLine)
		return;
	_findLine = -1;
	_findEndLine = -1;
	[self findMarkEntry:_flMainRoot line:lineNr];
	[self selectItem:_findLine != -1 ? _findItem : _flMainRoot inOutline:_treeView];
}

// findMarkEntry (:420-461) — the deepest-first walk that remembers the leaf
// with the greatest line still at or above the caret line. Two reference
// quirks kept verbatim: the item is read through _treeViewSearchResult's
// window while _treeView is walked (:435 — the two controls share the item
// layout, so the port's shared model reads the same lParam), and _findEndLine
// only ever takes a value below the initial -1 (:454), so the range cache in
// markEntry never fires.
- (void)findMarkEntry:(nullable NppFuncListTreeNode *)htItem line:(NSInteger)line
{
	for (NppFuncListTreeNode *item = htItem; item != nil; item = [item nextSibling])
	{
		NppFuncListTreeNode *cItem = [item childFrom];
		if (cItem != nil)
		{
			[self findMarkEntry:cItem line:line];
		}
		else
		{
			if (item.lParamStr == nil)
				continue;

			const int pos = (int)NppFlWtoi(item.lParamStr);
			if (pos != -1)
			{
				const NSInteger sci_line = static_cast<NSInteger>(_pEditView->execute(SCI_LINEFROMPOSITION, pos));
				if (line >= sci_line)
				{
					if (sci_line > _findLine || _findLine == -1)
					{
						_findLine = sci_line;
						_findItem = item;
					}
				}
				else
				{
					if (sci_line < _findEndLine)
						_findEndLine = sci_line;
				}
			}
		}
	}
}

// openSelection (:506-531) — jump to the selected leaf's position and centre
// it. NO = the root or a node (the caller toggles expansion instead).
- (BOOL)openSelection
{
	return [self openSelectionInTree:[self pTreeView]];
}

- (BOOL)openSelectionInTree:(NSOutlineView *)treeView
{
	NppFuncListTreeNode *item = [self selectionOfOutline:treeView];
	if (item == nil)
		return false;

	if (item.imageIndex == INDEX_ROOT || item.imageIndex == INDEX_NODE)
		return false;

	if (item.lParamStr == nil)
		return false;

	const int pos = (int)NppFlWtoi(item.lParamStr);
	if (pos == -1)
		return false;

	[self refreshEditView];
	if (_pEditView == nullptr)
		return false;

	const auto sci_line = _pEditView->execute(SCI_LINEFROMPOSITION, pos);
	_pEditView->execute(SCI_ENSUREVISIBLE, sci_line);
	_pEditView->scrollPosToCenter(static_cast<size_t>(pos));
	return YES;
}

// The sort / reload / preferences buttons + the menu item (:962-989).
- (void)sortButtonClicked:(id)sender    { [self sortOrUnsort]; }
- (void)reloadButtonClicked:(id)sender  { [self reload]; }
- (void)preferenceButtonClicked:(id)sender { [self showPreferencesMenu]; }

// sortOrUnsort (:149-185).
- (void)sortOrUnsort
{
	if ([self shouldSort])
	{
		[self sortCurrentTreeAlphabetically:YES];   // :153
		return;
	}

	NSString * const text2search = _searchEdit.stringValue;   // :156-157

	if (text2search.length == 0)   // main view (:159-162)
	{
		[self sortCurrentTreeAlphabetically:NO];
		return;
	}

	// aux view (:163-183) — note the reference reloads first, which clears the
	// search edit and the sort flag; the stale local text still filters.
	[self reload];

	if (_flMainRoot == nil)
		return;

	[self buildAuxTreeWithText:text2search];
}

- (void)buildAuxTreeWithText:(NSString *)text2search
{
	// :170-182 (and the identical :624-636) — a fresh aux tree, the leaves that
	// match, then the two display() calls that swap _pTreeView.
	_flAuxRoot = [[NppFuncListTreeNode alloc] init];
	_flAuxRoot.displayName = [self currentFileName];
	_flAuxRoot.imageIndex = INDEX_ROOT;
	_flAuxRoot.lParamStr = @"-1";
	[self searchLeafAndBuildTree:_flAuxRoot text:text2search imageIndex:INDEX_LEAF
					  fromSearch:_flMainRoot];
	// :631-634 — the two display() calls, then the root is expanded. The port
	// shows the scroll view first so the rows it reloads land in a view that
	// is on screen (a hidden NSView is not drawn, and unhiding it does not
	// redraw the exposed rect on its own).
	[self showSearchResultTree:YES];
	[_treeViewSearchResult reloadData];
	[self expandItem:_flAuxRoot inOutline:_treeViewSearchResult];
}

- (NSString *)currentFileName
{
	[self refreshEditView];
	Buffer *buf = _pEditView != nullptr ? _pEditView->getCurrentBuffer() : nullptr;
	return buf != nullptr ? NppFlStr(std::wstring(buf->getFileName())) : @"";
}

// searchFuncAndSwitchView (:608-647) — EN_CHANGE on the search field.
- (void)searchFuncAndSwitchView
{
	NSString * const text2search = _searchEdit.stringValue;   // :610-611

	if (text2search.length == 0)
	{
		// :613-618 — back to the main tree.
		[self showSearchResultTree:NO];
	}
	else
	{
		if (_flMainRoot == nil)   // :621-622
			return;

		[self buildAuxTreeWithText:text2search];

		// invalidate the editor rect (:638-639)
		[self updateSearchEditNotFoundColour];
	}

	// restore selected sorting (:642-646)
	[self sortCurrentTreeAlphabetically:[self shouldSort] ? YES : NO];

	[self updateSearchEditNotFoundColour];
}

// The _treeView / _treeViewSearchResult display(true/false) pair (:615-617,
// :633-636) — the two trees share the rect, one is hidden. The Win32 tree
// control *is* its scrolled window, so display() maps to the scroll view
// (hiding only the document view would leave the other scroll view's
// background painted over it).
- (void)showSearchResultTree:(BOOL)show
{
	_showingSearchResult = show;
	_auxScroll.hidden = !show;
	_mainScroll.hidden = show;
	[_content layoutSubtreeIfNeeded];
	// NSView does not redraw the rect a hidden view vacates (a Win32 window
	// does on its own), so the newly visible tree is invalidated explicitly.
	[show ? _auxScroll : _mainScroll setNeedsDisplay:YES];
}

// A sort reordered the model's children; reload the rows and re-apply the
// expansion the model still carries (NSOutlineView's rows are rebuilt).
- (void)refreshOutline:(NSOutlineView *)ov
{
	[ov reloadData];
	[self reexpand:[self rootOfOutline:ov] outline:ov];
}

- (void)reexpand:(nullable NppFuncListTreeNode *)node outline:(NSOutlineView *)ov
{
	if (node == nil)
		return;
	if (node.isExpanded)
		[ov expandItem:node expandChildren:NO];
	for (NppFuncListTreeNode *child in node.children)
		[self reexpand:child outline:ov];
}

// WM_CTLCOLOREDIT (:738-790) — the red background while the filter finds
// nothing (the port has no WM_CTLCOLOREDIT, so the field's own colours carry
// the state; NppDarkMode::onCtlColorError's variant joins Phase 55).
- (void)updateSearchEditNotFoundColour
{
	bool textFound = false;
	if (_searchEdit.stringValue.length == 0)
		textFound = true;             // no text, use the default colour

	if (!textFound)
	{
		if (_flAuxRoot != nil)
		{
			if (_flAuxRoot.children.count > 0)
				textFound = true;     // children on root found, the default colour
		}
		else
			textFound = true;         // no root (no parser), the default colour
	}

	if (textFound)
	{
		_searchEdit.errorFill = nil;
		_searchEdit.backgroundColor = [NSColor whiteColor];
		_searchEdit.textColor = [NSColor textColor];
	}
	else
	{
		_searchEdit.errorFill = NppFlColorFrom(kFlBckgrdColor);
		_searchEdit.backgroundColor = NppFlColorFrom(kFlBckgrdColor);
		_searchEdit.textColor = NppFlColorFrom(kFlTxtColor);
	}
}

// shouldSort / setSort (:694-712) — TBSTATE_CHECKED on the sort button.
- (BOOL)shouldSort { return _sortButton.checked; }
- (void)setSort:(BOOL)isEnabled { _sortButton.checked = isEnabled; }

// initPreferencesMenu (:374-384) — the single "Sort functions (A to Z) by
// default" item (FL_PREFERENCE_INITIALSORT), checked from the config flag.
- (void)initPreferencesMenu
{
	_preferencesMenu = [[NSMenu alloc] initWithTitle:@""];
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Sort functions (A to Z) by default"
	                                             action:@selector(togglePreferenceSort:)
	                                      keyEquivalent:@""];
	item.target = self;
	item.tag = kFlPreferencesInitialSortId;
	item.state = NppParameters::getInstance().getNppGUI()._shouldSortFunctionList
		? NSControlStateValueOn : NSControlStateValueOff;
	[_preferencesMenu addItem:item];
}

// showPreferencesMenu (:386-398) — TrackPopupMenu at the button's bottom-left.
- (void)showPreferencesMenu
{
	if (_preferencesMenu == nil)
		[self initPreferencesMenu];

	const NSPoint under = [_prefsButton convertPoint:NSMakePoint(0, _prefsButton.bounds.size.height)
	                                         toView:nil];
	[_preferencesMenu popUpMenuPositioningItem:nil atLocation:under inView:_prefsButton];
}

// FL_PREFERENCES_INITIALSORT_ID (:982-988).
- (void)togglePreferenceSort:(id)sender
{
	bool &shouldSortFunctionList = NppParameters::getInstance().getNppGUI()._shouldSortFunctionList;
	shouldSortFunctionList = !shouldSortFunctionList;
	_preferencesMenu.itemArray.firstObject.state =
		shouldSortFunctionList ? NSControlStateValueOn : NSControlStateValueOff;
}

- (BOOL)preferenceSortChecked
{
	return _preferencesMenu.itemArray.firstObject.state == NSControlStateValueOn;
}

#pragma mark - Keys and mouse (notified(), :533-606)

- (BOOL)handleTreeKey:(NSEvent *)event forOutline:(NppFlOutlineView *)ov
{
	const unichar c = event.charactersIgnoringModifiers.length > 0
		? [event.charactersIgnoringModifiers characterAtIndex:0] : 0;

	if (c == 0x0D)   // TVN_KEYDOWN VK_RETURN (:573-582)
	{
		if (![self openSelectionInTree:ov])
		{
			NppFuncListTreeNode *hItem = [self selectionOfOutline:ov];
			if (hItem != nil)
				[self toggleExpandCollapse:hItem inOutline:ov];
			return YES;                       // the beep is removed either way
		}
		[_viewManager.editView grabFocus];    // SCEN_SETFOCUS (:581)
		return YES;
	}

	if (c == 0x09)   // VK_TAB (:583-587) -> SetFocus(_hSearchEdit)
	{
		[_searchEdit.window makeFirstResponder:_searchEdit];
		return YES;
	}

	if (c == 0x1B)   // VK_ESCAPE (:588-593)
	{
		// WM_SETTEXT "" (:590) — fires EN_CHANGE on Windows, so the filter runs
		// here too (see setSearchEditText:).
		[self setSearchEditText:@""];
		[_viewManager.editView grabFocus];
		return YES;
	}

	return NO;
}

- (void)treeDoubleClicked:(id)sender        // NM_DBLCLK (:558-563)
{
	[self openSelectionInTree:[self pTreeView]];
	[_viewManager.editView grabFocus];
}

// EN_CHANGE on IDC_SEARCHFIELD_FUNCLIST (:942-951).
- (void)controlTextDidChange:(NSNotification *)notification
{
	[self searchFuncAndSwitchView];
}

// funclstSearchEditProc's WM_CHAR pair (:677-689) + the dialog's VK_TAB
// command that focuses the visible tree (:953-959).
- (void)installSearchFieldKeys
{
	__weak NppFunctionListPanel *self_ = self;
	_searchEdit.keyHandler = ^void(NSEvent *event, BOOL *handled) {
		[self_ handleSearchFieldKey:event handled:handled];
	};
}

- (void)handleSearchFieldKey:(NSEvent *)event handled:(BOOL *)handled
{
	const unichar c = event.charactersIgnoringModifiers.length > 0
		? [event.charactersIgnoringModifiers characterAtIndex:0] : 0;

	if (c == 0x1B)   // Escape clears the field (:681 — WM_SETTEXT, so EN_CHANGE
	                 // runs the filter) and swallows the key
	{
		[self setSearchEditText:@""];
		*handled = YES;
	}
	else if (c == 0x09)   // Tab focuses the visible tree
	{
		[_searchEdit.window makeFirstResponder:[self pTreeView]];
		*handled = YES;
	}
}

#pragma mark - Display / focus (DockingDlgInterface)

- (void)display:(BOOL)willBeShown
{
	// DockingDlgInterface::display (:77-79) — NPPM_DMMSHOW / NPPM_DMMHIDE. The
	// registration (NPPM_DMMREGASDCKDLG) is the dispatcher's one-time launch
	// step, so this only flips the container's page. Showing runs the reload
	// through DMN_SWITCHIN (panelSwitchedIn above), exactly like
	// viewDockedWidget -> selectTab on Windows.
	[_docking showDockablePanel:self visible:willBeShown];
}

- (void)display { [self display:YES]; }

// IsWindowVisible(_hSelf) — the client page shows only as the container's
// active, unhidden page inside a visible container.
- (BOOL)isVisible
{
	NSWindow *w = _content.window;
	return w != nil && [w isVisible] && ![_content isHiddenOrHasHiddenAncestor];
}

- (void)grabFocus
{
	[_content.window makeFirstResponder:[self pTreeView]];
}

#pragma mark - serialize (:200-271)

- (BOOL)serialize
{
	return [self serializeTo:std::wstring()];
}

- (BOOL)serializeTo:(const std::wstring &)outputFilename
{
	[self refreshEditView];
	Buffer *currentBuf = _pEditView != nullptr ? _pEditView->getCurrentBuffer() : nullptr;
	if (currentBuf == nullptr)
		return false;

	const wchar_t *fileNameLabel = currentBuf->getFileName();

	std::wstring fname2write;
	if (outputFilename.empty())
	{
		// No output name: derive it from the current file (:206-224).
		const wchar_t *fullFilePath = currentBuf->getFullPathName();

		const bool exportFunctionList = NppParameters::getInstance().doFunctionListExport();
		if (exportFunctionList && nppDoesFileExist(fullFilePath))
		{
			fname2write = fullFilePath;
			fname2write += L".result";
			fname2write += L".json";
		}
		else
			return false;
	}
	else
	{
		fname2write = outputFilename;
	}

	// The document shape (root / nodes[] / leaves[]) goes through the port's
	// nlohmann-format writer (NppMiniJson.h — Tier-4, no vendored JSON
	// library): the key order, the 4-space indent and the escaping match
	// `file << j` byte for byte. Tier-2: the reference converts the labels
	// with WcharMbcsConvertor/CP_ACP (:233), the port writes the UTF-8 bytes
	// its documents always hold.
	const char *rootLabel = "root";
	const char *nodesLabel = "nodes";
	const char *leavesLabel = "leaves";
	const char *nameLabel = "name";

	NppJsonValue j = NppJsonValue::object();
	j[rootLabel] = fileNameLabel != nullptr
		? std::string(wstring2string(std::wstring(fileNameLabel))) : std::string();

	for (const auto &info : _foundFuncInfos)
	{
		// :236/:241 — `.c_str()` again: the JSON labels are the matched names,
		// not the 1024-byte buffer the parser returns.
		const std::string leafName = info._data.c_str();

		if (!info._data2.empty())   // node
		{
			bool isFound = false;
			const std::string nodeName = info._data2.c_str();

			for (auto &i : j[nodesLabel].arrayRef())
			{
				if (nodeName == i[nameLabel].stringRef())
				{
					i[leavesLabel].push_back(NppJsonValue(leafName));
					isFound = true;
					break;
				}
			}

			if (!isFound)
			{
				NppJsonValue aNode = NppJsonValue::object();
				aNode[leavesLabel] = NppJsonValue::array();
				aNode[nameLabel] = NppJsonValue(nodeName);
				aNode[leavesLabel].push_back(NppJsonValue(leafName));
				j[nodesLabel].push_back(aNode);
			}
		}
		else   // leaf
		{
			j[leavesLabel].push_back(NppJsonValue(leafName));
		}
	}

	const std::string json_text = nppJsonDump(j);
	const std::string path = wstring2string(fname2write);

	FILE *f = fopen(path.c_str(), "wb");
	if (f == nullptr)
		return false;
	fwrite(json_text.data(), 1, json_text.size(), f);
	fclose(f);
	return true;
}

#pragma mark - Self-test seams

- (NSInteger)foundInfoCount { return (NSInteger)_foundFuncInfos.size(); }
- (NppFuncListTreeNode *)mainRoot { return _flMainRoot; }
- (NppFuncListTreeNode *)auxRoot { return _flAuxRoot; }

- (NSString *)searchText { return _searchEdit.stringValue ?: @""; }
- (void)setSearchText:(NSString *)text { [self setSearchEditText:text]; }

- (BOOL)searchFieldIsNotFound
{
	return [_searchEdit.backgroundColor isEqual:NppFlColorFrom(kFlBckgrdColor)];
}

@end
