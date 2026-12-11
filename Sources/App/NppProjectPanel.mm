// NppProjectPanel.mm — see NppProjectPanel.h. Every routine carries its Windows
// anchor: ProjectPanel.cpp line numbers, plus WinControls/TreeView/TreeView.cpp
// for the operations the reference delegates to the common control, and
// ProjectPanel.rc for the FileRelocalizer dialog's layout.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppProjectPanel.h"

#import <Cocoa/Cocoa.h>
#import "NppDarkModeSupport.h"   // nppTreeViewImage (Phase 55)

#import <QuartzCore/QuartzCore.h>  // CATransaction flush (menu tracking is modal)
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>  // UTType — the workspaceExt filter
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <string>
#include <vector>

#include "NppCommon.h"          // string2wstring / wstring2string / pathAppend /
                                // pathRemoveFileSpec / nppPathFindFileName / matchInList
#include "NppDocking.h"         // DWS_* flags
#include "NppFileStatus.h"      // nppDoesFileExist
#include "NppXml.h"             // the .nppProject document (loadFile / saveFileProject)
#include "Parameters.h"         // NppParameters + NppGUI::_definedWorkspaceExt
#include "menuCmdID.h"          // IDM_VIEW_PROJECT_PANEL_1

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppViewManager.h"

// TreeView.cpp:47-58 + NppConstants.h:411 (g_treeviewIcoSize = 16) — the same
// 16px-icon / 18pt-row / 19pt-indent geometry the Folder as Workspace tree uses
// (both are plain SysTreeView32 with TVS_LINESATROOT|HASLINES|HASBUTTONS).
static const CGFloat kProjIconSize  = 16;
static const CGFloat kProjRowHeight = 18;
static const CGFloat kProjIndent    = 19;

// ProjectPanel.cpp:169-171 (WM_SIZE) — the tree's top is the toolbar band's
// bottom + 2, and the band's own height is the toolbar control's intrinsic
// height. The band holds text buttons (TBSTYLE_LIST, I_IMAGENONE, the 8pt
// dialog font), so the Windows autosize gives the text height plus the flat
// button padding — 20pt at 100% scaling, the metric the port draws.
static const CGFloat kProjToolbarHeight = 20;
static const CGFloat kProjTreeGap       = 2;
static const CGFloat kProjButtonGap     = 2;

// DockingDlgInterface's dialog background: the COLOR_3DFACE dialog grey the
// toolbar band shows through TBSTYLE_TRANSPARENT (ProjectPanel.cpp:100).
static NSColor *NppProjDialogFaceColor(void)
{
	return [NSColor colorWithSRGBRed:240 / 255.0 green:240 / 255.0 blue:240 / 255.0 alpha:1];
}

static NSColor *NppProjColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h) — the same decode the Folder as
	// Workspace panel uses (NppFolderAsWorkspacePanel.mm:60).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1];
}

static NSString *NppProjStr(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str() ?: ""];
}

static std::wstring NppProjW(NSString *s)
{
	return s == nil ? std::wstring() : string2wstring(std::string(s.UTF8String ?: ""));
}

// shlwapi PathIsRelativeW (ProjectPanel.cpp:635) — Windows: no drive, no UNC
// and no leading separator means relative. Tier-2: on POSIX the same test is
// "does not start with /" (docs/PLATFORM_MAPPING.md, POSIX paths).
static bool nppProjPathIsRelative(const std::wstring &path)
{
	return path.empty() || path[0] != L'/';
}

// ProjectPanel.cpp:48-57 (enum TvIndex) → the panel's seven node icons, in the
// image-list order setTVImageList builds (:63-82). nppTreeViewImage() applies
// TreeView::getImageIds' std/_DM/_2 choice to each name (Phase 55).
static NSArray<NSString *> *NppProjTreeImageNames(void)
{
	return @[ @"proj-root-clean", @"proj-root-dirty", @"proj-project",
	         @"proj-folder-open", @"proj-folder-close", @"proj-file",
	         @"proj-file-invalid" ];
}

#pragma mark - The tree node (the HTREEITEM + its TVITEM)

@implementation NppProjTreeNode

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_children = [NSMutableArray array];
		_imageIndex = PRJ_INDEX_CLOSED_NODE;
		_hasPath = NO;
	}
	return self;
}

// TreeView::getChildFrom (TreeView.h:57) — TVI_CHILD + TVGN_FIRST_CHILD.
- (nullable NppProjTreeNode *)childFrom
{
	return _children.count > 0 ? _children[0] : nil;
}

// TreeView::getNextSibling (TreeView.h:72).
- (nullable NppProjTreeNode *)nextSibling
{
	if (self.parent == nil)
		return nil;
	const NSUInteger i = [self.parent.children indexOfObjectIdenticalTo:self];
	if (i == NSNotFound || i + 1 >= self.parent.children.count)
		return nil;
	return self.parent.children[i + 1];
}

// TreeView::getPrevSibling (TreeView.h:75).
- (nullable NppProjTreeNode *)prevSibling
{
	if (self.parent == nil)
		return nil;
	const NSUInteger i = [self.parent.children indexOfObjectIdenticalTo:self];
	if (i == NSNotFound || i == 0)
		return nil;
	return self.parent.children[i - 1];
}

// TreeView::isDescendant (TreeView.cpp:573-586) — verbatim, including the two
// early-outs (a null target and the tree root are never descendants).
- (BOOL)isDescendantOf:(NppProjTreeNode *)other
{
	if (self == nil || other == nil)
		return false;
	if (self.parent == nil)          // TreeView_GetRoot(_hSelf) == targetItem
		return false;
	if (self.parent == other)        // getParent(targetItem) == draggedItem
		return true;
	return [self.parent isDescendantOf:other];
}

@end

#pragma mark - The toolbar band's text buttons (TBSTYLE_LIST)

// The two I_IMAGENONE text buttons of the toolbar control (ProjectPanel.cpp:
// 96-127) — a flat Windows toolbar button with a text label only: no border at
// rest, the blue-ish hover frame and the pressed frame while the pointer is on
// it (NppDarkMode::autoSubclassAndThemeChildControls themes the control).
@interface NppProjBarButton : NSView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, weak) id target;
@property (nonatomic) SEL action;
@property (nonatomic) BOOL hovered;
@property (nonatomic) BOOL pressed;
@end

@implementation NppProjBarButton

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
		self.wantsLayer = YES;
	return self;
}

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	if (self.pressed || self.hovered)
	{
		const NSRect r = NSInsetRect(self.bounds, 1, 1);
		const NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:r xRadius:3 yRadius:3];
		[(self.pressed ? [NSColor selectedContentBackgroundColor]
		               : [NSColor unemphasizedSelectedContentBackgroundColor]) setFill];
		[p fill];
		[[NSColor separatorColor] setStroke];
		p.lineWidth = 1;
		[p stroke];
	}

	NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:11],
	                         NSForegroundColorAttributeName: [NSColor labelColor] };
	const NSSize sz = [self.title sizeWithAttributes:attrs];
	[self.title drawAtPoint:NSMakePoint((self.bounds.size.width - sz.width) / 2.0,
	                                    (self.bounds.size.height - sz.height) / 2.0)
	             withAttributes:attrs];
}

- (void)updateTrackingAreas
{
	[super updateTrackingAreas];
	for (NSTrackingArea *ta in self.trackingAreas)
		[self removeTrackingArea:ta];
	[self addTrackingArea:[[NSTrackingArea alloc]
		initWithRect:self.bounds
		     options:(NSTrackingMouseEnteredAndExited |
	                  NSTrackingActiveAlways)
		       owner:self
		     userInfo:nil]];
}

- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event  { self.hovered = NO; self.pressed = NO; [self setNeedsDisplay:YES]; }

- (void)mouseDown:(NSEvent *)event
{
	self.pressed = YES;
	[self setNeedsDisplay:YES];
	if (self.target != nil && self.action != NULL)
		[NSApp sendAction:self.action to:self.target from:self];
}

- (void)mouseUp:(NSEvent *)event
{
	self.pressed = NO;
	[self setNeedsDisplay:YES];
}

@end

#pragma mark - The panel's client area (IDD_PROJECTPANEL)

@protocol NppProjLayoutOwner <NSObject>
- (void)layoutPanelContent:(NSView *)content;
@end

// IDD_PROJECTPANEL's client area. Flipped so the WM_SIZE arithmetic of
// ProjectPanel.cpp:169-181 reads the same way as the Windows code.
@interface NppProjPanelContentView : NSView
@property (nonatomic, weak) id<NppProjLayoutOwner> layoutOwner;
@end

@implementation NppProjPanelContentView

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	// The dialog background behind the tree gap (the toolbar band is
	// TBSTYLE_TRANSPARENT over the same grey).
	[NppProjDialogFaceColor() setFill];
	NSRectFill(dirtyRect);
}

- (void)layout
{
	[super layout];
	[self.layoutOwner layoutPanelContent:self];
}

@end

#pragma mark - The tree view (ID_PROJECTTREEVIEW)

@protocol NppProjTreeMenuOwner <NSObject>
// The menu showContextMenu picks for the row's node type (after selecting the
// row — the reference's TreeView_SelectItem at :877). -1 (no item under the
// pointer) pops nothing: ProjectPanel::showContextMenu only tracks when the
// hit-test hits an item (:875).
- (nullable NSMenu *)projMenuForRow:(NSInteger)row;
@end

@interface NppProjOutlineView : NSOutlineView
@property (nonatomic, copy, nullable) BOOL (^keyHandler)(NSEvent *event);
@property (nonatomic, weak, nullable) id<NppProjTreeMenuOwner> menuOwner;
@end

@implementation NppProjOutlineView

- (void)keyDown:(NSEvent *)event
{
	if (self.keyHandler != nil && self.keyHandler(event))
		return;                 // the reference's DWLP_MSGRESULT 1 (no beep)
	[super keyDown:event];
}

// WM_CONTEXTMENU (:192-218) → showContextMenu (:870-890). Tier-3: AppKit asks
// the view for the menu on right-click / Control-click and places it at the
// cursor — the native shape of TrackPopupMenu's screen rect. The reference
// selects the hit item before tracking (:876-877); the empty-space case
// (tvHitInfo.hItem == NULL) pops nothing (:875).
- (NSMenu *)menuForEvent:(NSEvent *)event
{
	if (self.menuOwner == nil)
		return nil;
	const NSInteger row = [self rowAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
	return [self.menuOwner projMenuForRow:row];
}

@end

#pragma mark - FileRelocalizerDlg (IDD_FILERELOCALIZER_DIALOG)

// ProjectPanel.h:168-183 + ProjectPanel.rc:30-39 — the modal "Change file full
// path name" box: one 336×12-DLU edit over the centered OK/Cancel pair in a
// 350×45-DLU dialog. StaticDialog::myCreateDialogBoxIndirectParam → a titled
// non-resizable NSWindow run with runModalForWindow: (the NppColumnEditorDialog
// mapping); goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) → -[NSWindow center].
@interface NppProjectRelocalizerPanel : NSObject
- (instancetype)initWithFileName:(const std::wstring &)fn;
// FileRelocalizerDlg::doDialog (:1475-1481) — the modal run; 0 = OK, -1 =
// Cancel (the two EndDialog codes).
- (NSInteger)runModal;
- (std::wstring)getFullFilePath;    // ProjectPanel.h:176
@end

@implementation NppProjectRelocalizerPanel
{
	NSWindow *_window;
	NSTextField *_edit;
	std::wstring _fullFilePath;
	NSInteger _result;
}

- (instancetype)initWithFileName:(const std::wstring &)fn
{
	self = [super init];
	if (self)
	{
		_fullFilePath = fn;

		constexpr CGFloat kDLU = 1.5;
		constexpr CGFloat kDlgW = 350 * kDLU;
		constexpr CGFloat kDlgH = 45 * kDLU;

		_window = [[NSWindow alloc]
			initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
			          styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
			            backing:NSBackingStoreBuffered
			              defer:NO];
		[_window setTitle:@"Change file full path name"];   // CAPTION
		[_window setReleasedWhenClosed:NO];
		[_window setRestorable:NO];

		NppProjPanelContentView *content =
			[[NppProjPanelContentView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
		[_window setContentView:content];

		// EDITTEXT IDC_EDIT_FILEFULLPATHNAME (7,7,336,12)
		_edit = [[NSTextField alloc] initWithFrame:NSMakeRect(7 * kDLU, 7 * kDLU, 336 * kDLU, 18)];
		[_edit setStringValue:NppProjStr(fn)];      // WM_INITDIALOG :1384
		[_edit setFont:[NSFont systemFontOfSize:11]];
		[content addSubview:_edit];

		// DEFPUSHBUTTON "OK" (124,25,50,14) / PUSHBUTTON "Cancel" (177,25,50,14)
		NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(124 * kDLU, 23 * kDLU, 50 * kDLU, 21)];
		[ok setTitle:@"OK"];
		[ok setBezelStyle:NSBezelStyleRounded];
		[ok setKeyEquivalent:@"\r"];
		[ok setTarget:self];
		[ok setAction:@selector(okClicked:)];
		[content addSubview:ok];

		NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(177 * kDLU, 23 * kDLU, 50 * kDLU, 21)];
		[cancel setTitle:@"Cancel"];
		[cancel setBezelStyle:NSBezelStyleRounded];
		[cancel setKeyEquivalent:@"\033"];
		[cancel setTarget:self];
		[cancel setAction:@selector(cancelClicked:)];
		[content addSubview:cancel];
	}
	return self;
}

- (void)okClicked:(id)sender
{
	// WM_COMMAND/IDOK (:1437-1446) — read the edit back, EndDialog(0).
	_fullFilePath = NppProjW([_edit stringValue]);
	_result = 0;
	[NSApp stopModalWithCode:0];
}

- (void)cancelClicked:(id)sender
{
	_result = -1;                 // WM_COMMAND/IDCANCEL (:1448-1450)
	[NSApp stopModalWithCode:-1];
}

// The window's close box is the dialog's IDCANCEL (the reference's WS_SYSMENU
// on a DS_MODALFRAME dialog box).
- (BOOL)windowShouldClose:(id)sender
{
	[self cancelClicked:nil];
	return NO;
}

- (NSInteger)runModal
{
	_result = -1;
	[_window center];             // goToCenter (WM_INITDIALOG :1386)
	[_window makeFirstResponder:_edit];
	const NSInteger code = [NSApp runModalForWindow:_window];
	[_window orderOut:nil];
	return code;
}

- (std::wstring)getFullFilePath { return _fullFilePath; }

@end

#pragma mark - The panel

@interface NppProjectPanel () <NSOutlineViewDataSource, NSOutlineViewDelegate,
                               NSTextFieldDelegate, NppProjLayoutOwner,
                               NppProjTreeMenuOwner>
{
	// ProjectPanel.h:119-123 — the remembered "Add Files from Directory..."
	// folder and the workspace file path (the latter is the panel's own copy;
	// config.xml's per-panel row is the dispatcher's).
	std::wstring _workSpaceFilePath;
	std::wstring _selDirOfFilesFromDirDlg;

	// TreeView.h:143-144 — the two drag gate lists, filled in buildInterface
	// from ProjectPanel.cpp:128-133.
	std::vector<int> _canNotDropInList;
	std::vector<int> _canNotDragOutList;

	// A bulk load (openWorkSpace, addFiles, the recursive directory walk) fills
	// the model first and reloads the outline once at the end, instead of the
	// common control's per-item redraw.
	BOOL _suppressReload;

	// TreeView::_draggedItem (TreeView.h:140) + the TVGN_DROPHILITE item the drag last
	// hovered (dropItem re-reads it with TVM_GETNEXTITEM).
	NppProjTreeNode *_draggedNode;
	NppProjTreeNode *_dropTarget;

	// The workspace root node (TreeView::getRoot) — the public -wsRoot seam
	// below reads it.
	NppProjTreeNode *_wsRoot;
}

@property (nonatomic, strong) NppProjPanelContentView *content;
@property (nonatomic, strong) NSView *toolbarBand;
@property (nonatomic, strong) NppProjBarButton *workspaceButton;   // IDB_PROJECT_BTN
@property (nonatomic, strong) NppProjBarButton *editButton;        // IDB_EDIT_BTN
@property (nonatomic, strong) NSScrollView *mainScroll;
@property (nonatomic, strong) NppProjOutlineView *treeView;        // _treeView
@property (nonatomic, strong) NSArray<NSImage *> *treeImages;      // the 7-icon list
@property (nonatomic, strong, nullable) NSMenu *workSpaceMenu;     // _hWorkSpaceMenu
@property (nonatomic, strong, nullable) NSMenu *projectMenu;       // _hProjectMenu
@property (nonatomic, strong, nullable) NSMenu *folderMenu;        // _hFolderMenu
@property (nonatomic, strong, nullable) NSMenu *fileMenu;          // _hFileMenu
@property (nonatomic, strong, nullable) NppProjTreeNode *draggedNode;   // _draggedItem
@property (nonatomic, strong, nullable) NppProjTreeNode *dropTarget;    // TVGN_DROPHILITE
@property (nonatomic, strong, nullable) NSTextField *editField;    // TreeView_EditLabel
@property (nonatomic, strong, nullable) NppProjTreeNode *editNode;
@property (nonatomic) BOOL editCancelled;

// The build helpers (declared so earlier members call them).
- (void)buildInterface;
- (void)initMenus;
- (NppProjBarButton *)makeBarButton:(NSString *)title action:(SEL)action;
- (CGFloat)barButtonWidth:(NSString *)title;
- (NppProjOutlineView *)makeTreeView:(NSScrollView **)outScroll;
- (void)setTVImageList;
- (BOOL)handleTreeKey:(NSEvent *)event forOutline:(NppProjOutlineView *)ov;
- (void)popMenu:(NSMenu *)menu underButton:(NppProjBarButton *)button;

// The TreeView wrapper's item operations.
- (nullable NppProjTreeNode *)getRoot;
- (nullable NppProjTreeNode *)addItem:(NSString *)itemName
                            toParent:(nullable NppProjTreeNode *)parent
                           imageIndex:(NSInteger)iImage
                             fullPath:(const std::wstring &)fullPath
                             hasPath:(BOOL)hasPath;
- (void)removeItem:(NppProjTreeNode *)item;
- (void)removeAllItems;
- (void)expandItem:(NppProjTreeNode *)item;
- (void)toggleExpandCollapse:(NppProjTreeNode *)item;
- (void)selectItem:(nullable NppProjTreeNode *)item;
- (void)renameItem:(NppProjTreeNode *)item to:(NSString *)newName;
- (void)setItemImage:(NppProjTreeNode *)item index:(NSInteger)iImage;
- (void)refreshOutline;
- (void)reexpand:(nullable NppProjTreeNode *)node;
- (void)reloadItem:(nullable NppProjTreeNode *)item;

// The workspace tree's own logic.
- (BOOL)buildTreeFrom:(const NppXml::Element &)projectRoot
            hParentItem:(nullable NppProjTreeNode *)hParentItem;
- (void)buildProjectXml:(NppXml::Element &)root
                 hItem:(NppProjTreeNode *)hItem
              fn2write:(const wchar_t *)fn2write;
- (void)openSelectFile;
- (void)addFiles:(NppProjTreeNode *)hTreeItem;
- (void)addFilesFromDirectory:(NppProjTreeNode *)hTreeItem;
- (void)recursiveAddFilesFrom:(const std::wstring &)folderPath
                    hTreeItem:(NppProjTreeNode *)hTreeItem;
- (nullable NppProjTreeNode *)addFolder:(NppProjTreeNode *)hTreeItem
                            folderName:(NSString *)folderName;
- (void)editLabel:(nullable NppProjTreeNode *)item;
- (void)endLabelEdit:(nullable NSString *)newText cancelled:(BOOL)cancelled;
- (void)setWorkSpaceDirty:(BOOL)isDirty;
- (BOOL)canDropIn:(nullable NppProjTreeNode *)targetItem;
- (BOOL)isParentOf:(NppProjTreeNode *)targetItem dragged:(NppProjTreeNode *)draggedItem;
- (void)moveTreeViewItem:(NppProjTreeNode *)draggedItem toTarget:(NppProjTreeNode *)targetItem;
- (void)dupTree:(NppProjTreeNode *)hTree2Dup hParentItem:(NppProjTreeNode *)hParentItem;
- (nullable NppProjTreeNode *)cloneNode:(NppProjTreeNode *)src;
- (BOOL)swapTreeViewItem:(NppProjTreeNode *)itemGoDown itemGoUp:(NppProjTreeNode *)itemGoUp;
- (std::wstring)getRelativePath:(const std::wstring &)filePath
             workSpaceFileName:(const wchar_t *)workSpaceFileName;
- (std::wstring)getAbsoluteFilePath:(const wchar_t *)relativePath;

// The menu / message-box plumbing.
- (NSInteger)messageBox:(NSString *)text
                  title:(NSString *)title
                  style:(NppProjectAskStyle)style;
- (nullable NSMenu *)menuHandlerForNode:(nullable NppProjTreeNode *)selectedItem;
- (void)menuCmd:(id)sender;
- (NSMenuItem *)projItem:(NSString *)fullTitle cmd:(int)cmdID;
- (void)alignAccelColumn:(NSMenu *)menu;
- (void)setFileExtFilterForPanel:(NSSavePanel *)panel;
- (NSArray<NSString *> *)pickFiles;
- (nullable NSString *)pickFolderFrom:(NSString *)initialDir;
- (nullable NSString *)saveWorkspacePanelWithSeedPath:(const std::wstring &)seedPath;
- (nullable NSString *)openWorkspacePanel;
@end

@implementation NppProjectPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;                 // DockingDlgInterface.h:117 (the class
		                                // default; the dispatcher creates the
		                                // panel lazily, which is the reference's
		                                // `if (*pp[idx] == nullptr)` test)
		_panelID = 0;                   // ProjectPanel::_panelID (h:122)
		_panelTitle = PM_PROJECTPANELTITLE;
		_isDirty = NO;                  // h:120
		_bgColor = 0x00FFFFFF;          // launchProjectPanel :7903-7904 feeds the
		_fgColor = 0x00000000;          // editor's default colours on first show
	}
	return self;
}

// WM_INITDIALOG (:92-143) — the menus, the two-button toolbar band, the tree
// with its 7-icon image list and the drag lists, then the workspace load. The
// dispatcher runs this after setWorkSpaceFilePath:, exactly like the reference's
// new → init → setWorkSpaceFilePath → create order (create is what gets the
// dialog its WM_INITDIALOG).
- (void)initPanel
{
	[self buildInterface];              // :94-135
	[self initMenus];                   // initMenus (:272-362)

	// :137-138 — `if (!openWorkSpace(_workSpaceFilePath.c_str(), true))
	// newWorkSpace();`. The force flag skips the keep-current guard, so a
	// persisted path either loads or the panel starts an empty workspace.
	if (![self openWorkSpace:_workSpaceFilePath force:YES])
		[self newWorkSpace];
}

- (void)buildInterface
{
	_content = [[NppProjPanelContentView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];
	_content.layoutOwner = self;

	// The toolbar control (:96-127) — two text buttons, no images.
	_toolbarBand = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, kProjToolbarHeight)];
	_toolbarBand.wantsLayer = YES;
	_toolbarBand.layer.backgroundColor = NppProjDialogFaceColor().CGColor;
	[_content addSubview:_toolbarBand];

	_workspaceButton = [self makeBarButton:PM_WORKSPACEMENUENTRY
	                                action:@selector(workspaceButtonClicked:)];
	_workspaceButton.toolTip = PM_WORKSPACEMENUENTRY;
	_editButton = [self makeBarButton:PM_EDITMENUENTRY
	                           action:@selector(editButtonClicked:)];
	_editButton.toolTip = PM_EDITMENUENTRY;
	[_toolbarBand addSubview:_workspaceButton];
	[_toolbarBand addSubview:_editButton];

	NSScrollView *scroll = nil;
	_treeView = [self makeTreeView:&scroll];
	_mainScroll = scroll;
	[_content addSubview:scroll];

	[self setTVImageList];              // :131 — the tree gets the image list

	// :128-133 — the two drag gates (TreeView.cpp:694-725). canDropIn keeps a
	// file leaf from taking a drop (it can never contain anything), and
	// canDragOut keeps the workspace root (both icons) and the project nodes
	// from ever being dragged.
	_canNotDropInList = { PRJ_INDEX_LEAF, PRJ_INDEX_LEAF_INVALID };
	_canNotDragOutList = { PRJ_INDEX_CLEAN_ROOT, PRJ_INDEX_DIRTY_ROOT, PRJ_INDEX_PROJECT };

	[_content layoutSubtreeIfNeeded];
}

- (NppProjBarButton *)makeBarButton:(NSString *)title action:(SEL)action
{
	NppProjBarButton *b = [[NppProjBarButton alloc]
		initWithFrame:NSMakeRect(0, 0, [self barButtonWidth:title], kProjToolbarHeight)];
	b.title = title;
	b.target = self;
	b.action = action;
	return b;
}

// TBSTYLE_AUTOSIZE (ProjectPanel.cpp:100) — each button is as wide as its text
// plus the flat-button padding (the control's TB_AUTOSIZE pass at :125).
- (CGFloat)barButtonWidth:(NSString *)title
{
	NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:11] };
	return ceil([title sizeWithAttributes:attrs].width) + 12;
}

// TreeView::init (:37-69) — the bordered, scrollable tree with 16px images on
// 18pt rows. Tier-3: NSOutlineView draws the modern disclosure triangle in
// place of the Win32 +/- boxes and has no TVS_HASLINES connector lines
// (the same mapping as the Folder as Workspace tree).
- (NppProjOutlineView *)makeTreeView:(NSScrollView **)outScroll
{
	NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)];
	scroll.hasVerticalScroller = YES;
	scroll.hasHorizontalScroller = YES;
	scroll.borderType = NSBezelBorder;    // WS_BORDER (TreeView.cpp:47-58)
	scroll.autohidesScrollers = YES;

	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"projectPanel"];
	col.resizingMask = NSTableColumnUserResizingMask;
	col.minWidth = 40;

	NppProjOutlineView *ov = [[NppProjOutlineView alloc] initWithFrame:scroll.bounds];
	ov.headerView = nil;
	ov.rowSizeStyle = NSTableViewRowSizeStyleCustom;
	ov.rowHeight = kProjRowHeight;
	ov.intercellSpacing = NSMakeSize(0, 0);
	ov.indentationPerLevel = kProjIndent;
	ov.dataSource = self;
	ov.delegate = self;
	ov.allowsMultipleSelection = NO;      // the reference's tree is single-select
	ov.allowsEmptySelection = YES;
	ov.gridStyleMask = NSTableViewGridNone;
	ov.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;  // TVS_SHOWSELALWAYS
	ov.focusRingType = NSFocusRingTypeNone;
	ov.autoresizesOutlineColumn = NO;
	ov.backgroundColor = NppProjColorFrom(_bgColor);
	[ov addTableColumn:col];
	ov.outlineTableColumn = col;
	ov.target = self;
	ov.doubleAction = @selector(treeDoubleClicked:);   // NM_DBLCLK (:651-655)

	// TVN_KEYDOWN (:769-811) + WM_CONTEXTMENU (:192-218).
	__weak NppProjectPanel *self_ = self;
	__weak NppProjOutlineView *weakOv = ov;
	ov.keyHandler = ^BOOL(NSEvent *event) {
		return [self_ handleTreeKey:event forOutline:weakOv];
	};
	ov.menuOwner = self;

	// TVN_BEGINDRAG (:826-830) + the drop tail (:163-169) — the native drag
	// machinery, gated by the reference's canDragOut / canBeDropped lists.
	[ov registerForDraggedTypes:@[ NSPasteboardTypeString ]];
	// The reference's tree drags with the native drag image (TVM_CREATEDRAGIMAGE
	// + ImageList_BeginDrag, TreeView.cpp:473-493) — the native NSOutlineView
	// drag image is the Tier-3 equivalent. The move is an in-panel reorder, so
	// only a local destination may take it (NSDragOperationNone for anything
	// outside, which the reference has no equivalent of: its drag never leaves
	// the control).
	[ov setDraggingSourceOperationMask:NSDragOperationMove forLocal:YES];
	[ov setDraggingSourceOperationMask:NSDragOperationNone forLocal:NO];

	scroll.documentView = ov;
	*outScroll = scroll;
	return ov;
}

// WM_SIZE (:169-181) — the band spans the width, the tree fills the rect below
// it (band bottom + 2), and the two buttons keep their autosized widths.
- (void)layoutPanelContent:(NSView *)content
{
	const CGFloat width = content.bounds.size.width;
	const CGFloat height = content.bounds.size.height;

	_toolbarBand.frame = NSMakeRect(0, 0, width, kProjToolbarHeight);

	CGFloat x = kProjButtonGap;
	_workspaceButton.frame = NSMakeRect(x, 0, [self barButtonWidth:_workspaceButton.title],
	                                    kProjToolbarHeight);
	x += _workspaceButton.frame.size.width + kProjButtonGap;
	_editButton.frame = NSMakeRect(x, 0, [self barButtonWidth:_editButton.title],
	                               kProjToolbarHeight);

	const CGFloat treeHeight = MAX(0.0, height - kProjToolbarHeight - kProjTreeGap);
	_mainScroll.frame = NSMakeRect(0, kProjToolbarHeight + kProjTreeGap, width, treeHeight);
}

#pragma mark - NppDockablePanel (launchProjectPanel, Notepad_plus.cpp:7871-7920)

- (NSView *)panelContentView  { return _content; }

// data.pszName (:7902) — getPanelTitle(), the "Project Panel N" string the
// dispatcher builds at :7899-7901.
- (NSString *)panelName { return _panelTitle ?: PM_PROJECTPANELTITLE; }

// data.dlgID (:7886) — the IDM_VIEW_PROJECT_PANEL_N command that opens it.
- (NSInteger)panelDlgID { return IDM_VIEW_PROJECT_PANEL_1 + _panelID; }

- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSUInteger)panelUMask
{
	// data.uMask (:7879) — the LEFT container, a tab icon and the panel's own
	// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag; the port
	// resolves it with the appearance switch — the palette drives the dock
	// caption and the panel chrome globally, so no per-panel state is needed).
	return DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"project-panel"); }   // IDR_PROJECTPANEL_ICO*

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window (the IDD_PROJ-
	// ECTPANEL 142×324-DLU frame, DockingManager.cpp:590-593). The native
	// equivalent is the dialog's own size, centred, like the other panels here.
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 213, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:671-677) — SendMessage(_hParent, WM_COMMAND,
// IDM_VIEW_PROJECT_PANEL_1 + _panelID), then DWLP_MSGRESULT = _isClosed ? 0 : 1.
// The command runs first (a synchronous send), so the veto reads the state the
// toggle left behind: a panel the toggle closed is already hidden and the
// container must not hide it a second time, while a toggle that stopped at the
// save prompt (Cancel) leaves _isClosed off and the container's own hide wins —
// the reference's quirk, reproduced verbatim.
- (BOOL)panelShouldClose
{
	[self.dispatcher command:(NSInteger)(IDM_VIEW_PROJECT_PANEL_1 + _panelID)];
	return _isClosed ? NO : YES;
}

#pragma mark - Colours (launchProjectPanel :7903-7907)

// setBackgroundColor (:86-88) — TreeView_SetBkColor.
- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_treeView.backgroundColor = NppProjColorFrom(bgColour);
}

// setForegroundColor (:89-91) — TreeView_SetTextColor.
- (void)setForegroundColor:(COLORREF)fgColor
{
	_fgColor = fgColor;
	[_treeView reloadData];
}

// setTVImageList (:61-84) — the std/dark/light septuplets and
// TreeView::getImageIds' chooser (TreeView.cpp:379-407). nppTreeViewImage() is
// that chooser (Phase 55): getTreeViewStyle() answers classic (the standard
// septuplet, the Windows default of NppDarkMode.cpp:706), dark or light from the
// theme's Default Style background, recomputed on every theme change by
// NppDarkMode::calculateTreeViewStyle().
- (void)setTVImageList
{
	NSMutableArray<NSImage *> *imgs = [NSMutableArray array];
	for (NSString *name in NppProjTreeImageNames())
	{
		NSImage *img = nppTreeViewImage(name);
		[imgs addObject:img ?: [NSImage new]];
	}
	_treeImages = imgs;
}

// NPPM_INTERNAL_REFRESHDARKMODE (:145-159).
- (void)refreshDarkMode
{
	[self setTVImageList];
	[_treeView reloadData];
}

#pragma mark - Tree data source / delegate (the single-root tree)

// The reference's tree has ONE visible root (the workspace), so the outline's
// invisible root answers exactly one child: _wsRoot. TreeView_GetParent of the
// workspace is NULL, which its `parent` property mirrors.
- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(nullable id)item
{
	if (item == nil)
		return _wsRoot != nil ? 1 : 0;
	return [(NppProjTreeNode *)item children].count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(nullable id)item
{
	if (item == nil)
		return _wsRoot;
	return [(NppProjTreeNode *)item children][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item
{
	return [(NppProjTreeNode *)item children].count > 0;
}

- (NSTableCellView *)outlineView:(NSOutlineView *)outlineView
            viewForTableColumn:(nullable NSTableColumn *)tableColumn
                          item:(id)item
{
	NppProjTreeNode *node = (NppProjTreeNode *)item;

	NSTableCellView *cell = [outlineView makeViewWithIdentifier:@"projCell" owner:self];
	if (cell == nil)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 200, kProjRowHeight)];
		cell.identifier = @"projCell";

		NSTextField *tf = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 200, kProjRowHeight)];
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

		NSImageView *iv = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, kProjIconSize, kProjIconSize)];
		iv.imageScaling = NSImageScaleNone;
		iv.translatesAutoresizingMaskIntoConstraints = NO;
		cell.imageView = iv;
		[cell addSubview:iv];

		[NSLayoutConstraint activateConstraints:@[
			[iv.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor],
			[iv.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
			[iv.widthAnchor constraintEqualToConstant:kProjIconSize],
			[iv.heightAnchor constraintEqualToConstant:kProjIconSize],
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
	cell.textField.textColor = NppProjColorFrom(_fgColor);

	// TVN_GETINFOTIP (:743-759) — the root shows the workspace file path, a
	// file its full path, a project or folder none (their lParam is 0).
	if (node == _wsRoot)
		cell.toolTip = NppProjStr(_workSpaceFilePath);
	else if (node.hasPath)
		cell.toolTip = NppProjStr(node.fullPath);
	else
		cell.toolTip = nil;

	return cell;
}

// TVN_ITEMEXPANDED (:813-829) — the open/close icon swap, folder-gated: the
// reference only touches items whose node type is folder, so the workspace root
// and projects keep their icons when expanded.
- (void)outlineView:(NSOutlineView *)outlineView didExpandItem:(id)item
{
	NppProjTreeNode *node = (NppProjTreeNode *)item;
	node.isExpanded = YES;
	if ([self nodeTypeOf:node] == nodeType_folder)
		[self setItemImage:node index:PRJ_INDEX_OPEN_NODE];
}

- (void)outlineView:(NSOutlineView *)outlineView didCollapseItem:(id)item
{
	NppProjTreeNode *node = (NppProjTreeNode *)item;
	node.isExpanded = NO;
	if ([self nodeTypeOf:node] == nodeType_folder)
		[self setItemImage:node index:PRJ_INDEX_CLOSED_NODE];
}

#pragma mark - Item operations (the TreeView wrapper)

- (nullable NppProjTreeNode *)getRoot { return _wsRoot; }   // TreeView::getRoot

// TreeView::addItem (:220-242) — TVI_LAST under hParentItem. A nil parent is
// the reference's TVI_ROOT: the single workspace root.
- (nullable NppProjTreeNode *)addItem:(NSString *)itemName
                            toParent:(nullable NppProjTreeNode *)parent
                           imageIndex:(NSInteger)iImage
                             fullPath:(const std::wstring &)fullPath
                             hasPath:(BOOL)hasPath
{
	NppProjTreeNode *item = [[NppProjTreeNode alloc] init];
	item.displayName = itemName;
	item.imageIndex = iImage;        // TVIF_IMAGE + TVIF_SELECTEDIMAGE
	item.fullPath = fullPath;        // TVITEM lParam (the file's full path)
	item.hasPath = hasPath;          // lParam != 0
	item.parent = parent;

	if (parent == nil)
		_wsRoot = item;              // TVI_ROOT — the tree's single root
	else
		[parent.children addObject:item];

	[self reloadItem:parent];
	return item;
}

// TreeView::removeItem (:243-257) — cleanSubEntries + TreeView_DeleteItem. The
// port's nodes are ARC-owned, so the payload sweep has no counterpart (Tier-3);
// the reference's _fullPathStrs keeps the strings alive for the panel's
// lifetime, which changes nothing observable.
- (void)removeItem:(NppProjTreeNode *)item
{
	if (item == nil)
		return;
	if (item == _wsRoot)
	{
		_wsRoot = nil;
		[self reloadItem:nil];
		return;
	}
	NppProjTreeNode *parent = item.parent;
	[parent.children removeObjectIdenticalTo:item];
	item.parent = nil;
	[self reloadItem:parent];
}

// TreeView::removeAllItems (:258-267) — TreeView_DeleteAllItems.
- (void)removeAllItems
{
	_wsRoot = nil;
	[self refreshOutline];
}

// TreeView::expand (TreeView.h:79) — TVE_EXPAND. Tier-3: an item without
// children has no disclosure triangle, so expanding it does nothing, exactly
// like the common control.
- (void)expandItem:(NppProjTreeNode *)item
{
	if (item == nil)
		return;
	item.isExpanded = YES;
	[_treeView expandItem:item expandChildren:NO];

	// Tier-3: TVM_EXPAND works on the control's items, which exist the moment
	// they are inserted; NSOutlineView only tracks rows it has laid out, so an
	// expand that arrives while the panel is still being created (openWorkSpace
	// runs from the panel's own build, before the docking registration) has
	// nothing to expand. The model flag is the record then, and refreshOutline's
	// reexpand pass applies it as soon as the rows exist.
	if ([_treeView rowForItem:item] < 0)
		[self refreshOutline];
}

// TreeView::toggleExpandCollapse (TreeView.h:95) — TVE_TOGGLE.
- (void)toggleExpandCollapse:(NppProjTreeNode *)item
{
	if (item == nil)
		return;
	if ([_treeView isItemExpanded:item])
	{
		item.isExpanded = NO;
		[_treeView collapseItem:item];
	}
	else
	{
		item.isExpanded = YES;
		[_treeView expandItem:item expandChildren:NO];
	}
}

// TreeView::selectItem (:63-65) — TreeView_SelectItem.
- (void)selectItem:(nullable NppProjTreeNode *)item
{
	if (item == nil)
	{
		[_treeView deselectAll:nil];
		return;
	}
	// The item has to be on screen to take the selection (the reference's
	// TreeView_SelectItem reveals it, scrolling the parent chain open).
	for (NppProjTreeNode *p = item.parent; p != nil; p = p.parent)
	{
		if (!p.isExpanded)
		{
			p.isExpanded = YES;
			[_treeView expandItem:p expandChildren:NO];
		}
	}
	const NSInteger row = [_treeView rowForItem:item];
	if (row < 0)
		return;
	[_treeView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
}

// TreeView::renameItem (:186-215) — the sibling duplicity probe, then
// TVM_SETITEM. The probe walks the item's sibling list, which for the root (no
// parent) is the root itself (getRoot + no siblings), so renaming the root to
// the name it already has is the reference's no-op.
- (void)renameItem:(NppProjTreeNode *)item to:(NSString *)newName
{
	if (item == nil || newName == nil)
		return;

	for (NppProjTreeNode *sib = item.parent == nil ? _wsRoot : [item.parent childFrom];
	     sib != nil;
	     sib = [sib nextSibling])
	{
		if ([sib.displayName isEqualToString:newName])
			return;          // a duplicity found, interrupting
	}

	item.displayName = newName;
	[self reloadItem:item];
}

// TreeView::setItemImage (:462-468) — TVIF_IMAGE | TVIF_SELECTEDIMAGE.
- (void)setItemImage:(NppProjTreeNode *)item index:(NSInteger)iImage
{
	if (item == nil)
		return;
	item.imageIndex = iImage;
	[self reloadItem:item];
}

- (void)reloadItem:(nullable NppProjTreeNode *)item
{
	if (_suppressReload)
		return;                 // bulk load — refreshOutline runs at the end
	[_treeView reloadItem:item];
}

// A structural change (a subtree moved, items added below a collapsed parent)
// needs the outline to rebuild, like the common control's own redraw.
- (void)refreshOutline
{
	const NSInteger row = [_treeView selectedRow];
	const NppProjTreeNode *sel = row >= 0 ? [_treeView itemAtRow:row] : nil;
	[_treeView reloadData];

	// Tier-3: the Win32 control's expansion lives in the item's TVIS_EXPANDED
	// state, which survives TVM_DELETEITEM/InsertItem and every redraw;
	// NSOutlineView's rows are rebuilt by reloadData, so the port carries the
	// model's isExpanded flags across (the Folder as Workspace panel's reexpand
	// pass, same reason).
	[self reexpand:_wsRoot];

	if (sel != nil)
		[self selectItem:(NppProjTreeNode *)sel];
}

// The reload tail: re-open every branch the model says is open, depth-first
// (parents before children, so the child rows exist when their turn comes).
- (void)reexpand:(nullable NppProjTreeNode *)node
{
	if (node == nil)
		return;
	if (node.isExpanded)
		[_treeView expandItem:node expandChildren:NO];
	for (NppProjTreeNode *child in node.children)
		[self reexpand:child];
}

// getNodeType (:841-868) — verbatim: the image first (root, project), then the
// lParam (no payload = folder, payload = file). A null item answers the way a
// failed TVM_GETITEM does on Windows: iImage 0 = the clean root.
- (NppProjectNodeType)nodeTypeOf:(nullable NppProjTreeNode *)node
{
	if (node == nil)
		return nodeType_root;
	if (node.imageIndex == PRJ_INDEX_CLEAN_ROOT || node.imageIndex == PRJ_INDEX_DIRTY_ROOT)
		return nodeType_root;
	if (node.imageIndex == PRJ_INDEX_PROJECT)
		return nodeType_project;
	if (!node.hasPath)
		return nodeType_folder;
	return nodeType_file;
}

- (nullable NppProjTreeNode *)selection
{
	const NSInteger row = [_treeView selectedRow];
	return row >= 0 ? (NppProjTreeNode *)[_treeView itemAtRow:row] : nil;
}

- (void)selectNode:(nullable NppProjTreeNode *)node
{
	[self selectItem:node];
}

// setWorkSpaceDirty (:834-839) — the flag plus the root's clean/dirty icon.
- (void)setWorkSpaceDirty:(BOOL)isDirty
{
	_isDirty = isDirty;
	[self setItemImage:_wsRoot index:(_isDirty ? PRJ_INDEX_DIRTY_ROOT : PRJ_INDEX_CLEAN_ROOT)];
}

#pragma mark - The move / swap machinery (TreeView.cpp)

// TreeView::canDropIn (:694-708) — the target's image must not be in the
// canNotDropInList (the leaf and invalid-leaf images).
- (BOOL)canDropIn:(nullable NppProjTreeNode *)targetItem
{
	if (targetItem == nil)
		return YES;
	for (int image : _canNotDropInList)
	{
		if (targetItem.imageIndex == image)
			return NO;
	}
	return YES;
}

// TreeView::canDragOut (:710-725) — the root and project images never leave.
- (BOOL)canDragOut:(NppProjTreeNode *)item
{
	if (item == nil)
		return YES;
	for (int image : _canNotDragOutList)
	{
		if (item.imageIndex == image)
			return NO;
	}
	return YES;
}

// TreeView::isParent (:588-591) — getParent(draggedItem) == targetItem.
- (BOOL)isParentOf:(NppProjTreeNode *)targetItem dragged:(NppProjTreeNode *)draggedItem
{
	return draggedItem.parent == targetItem;
}

// TreeView::canBeDropped (:554-571) — verbatim, in the reference's order.
- (BOOL)canBeDropped:(nullable NppProjTreeNode *)draggedItem
             toTarget:(nullable NppProjTreeNode *)targetItem
{
	if (targetItem == nil)
		return NO;
	if (draggedItem == targetItem)
		return NO;
	if (targetItem == _wsRoot)
		return NO;
	if ([targetItem isDescendantOf:draggedItem])
		return NO;
	if ([self isParentOf:targetItem dragged:draggedItem])
		return NO;
	if (![self canDropIn:targetItem])
		return NO;
	return YES;
}

// TreeView::dupTree (:270-289) — the recursive copy of the subtree under
// hParentItem, TVI_LAST at every level.
- (void)dupTree:(NppProjTreeNode *)hTree2Dup hParentItem:(NppProjTreeNode *)hParentItem
{
	for (NppProjTreeNode *hItem = [hTree2Dup childFrom]; hItem != nil; hItem = [hItem nextSibling])
	{
		NppProjTreeNode *clone = [self cloneNode:hItem];
		clone.parent = hParentItem;
		[hParentItem.children addObject:clone];
		[self dupTree:hItem hParentItem:clone];
	}
}

// The TVITEM snapshot the reference's TVM_GETITEM + TVM_INSERTITEM pair carries
// (text, image, lParam) — a node clone with the same payload and no children.
- (nullable NppProjTreeNode *)cloneNode:(NppProjTreeNode *)src
{
	NppProjTreeNode *dst = [[NppProjTreeNode alloc] init];
	dst.displayName = src.displayName;
	dst.imageIndex = src.imageIndex;
	dst.fullPath = src.fullPath;
	dst.hasPath = src.hasPath;
	return dst;
}

// TreeView::moveTreeViewItem (:593-611) — the drop's move: clone the dragged
// subtree under the target, then delete the original (the new items are
// collapsed, as the common control's fresh inserts are).
- (void)moveTreeViewItem:(NppProjTreeNode *)draggedItem toTarget:(NppProjTreeNode *)targetItem
{
	NppProjTreeNode *clone = [self cloneNode:draggedItem];
	clone.parent = targetItem;
	[targetItem.children addObject:clone];
	[self dupTree:draggedItem hParentItem:clone];
	[self removeItem:draggedItem];
	[self refreshOutline];
}

// TreeView::swapTreeViewItem (:629-692) — insert a copy of the upper item at
// the lower one's place, a copy of the lower right after it, delete both
// originals and restore the selection on the copy. The two items must share
// their parent.
- (BOOL)swapTreeViewItem:(NppProjTreeNode *)itemGoDown itemGoUp:(NppProjTreeNode *)itemGoUp
{
	NppProjTreeNode *selectedItem = [self selection];
	const int itemSelected = selectedItem == itemGoDown ? 1
	                         : (selectedItem == itemGoUp ? 2 : 0);

	NppProjTreeNode *parentGoDown = itemGoDown.parent;
	NppProjTreeNode *parentGoUp = itemGoUp.parent;

	if (parentGoUp != parentGoDown)
		return NO;

	NSMutableArray<NppProjTreeNode *> *sibs = parentGoUp != nil ? parentGoUp.children : nil;
	if (sibs == nil)
		return NO;

	// "add 2 new items" — the upper copy (with its whole subtree, dupTree) lands
	// where the lower one was (the reference's hInsertAfter = the lower item's
	// previous sibling, TVI_FIRST when it has none), the lower copy right after
	// it, so the two swap places.
	const NSUInteger idxDown = [sibs indexOfObjectIdenticalTo:itemGoDown];
	if (idxDown == NSNotFound)
		return NO;

	NppProjTreeNode *firstInserted = [self cloneNode:itemGoUp];
	firstInserted.parent = parentGoUp;
	[self dupTree:itemGoUp hParentItem:firstInserted];
	[sibs insertObject:firstInserted atIndex:idxDown];

	NppProjTreeNode *secondInserted = [self cloneNode:itemGoDown];
	secondInserted.parent = parentGoDown;
	[self dupTree:itemGoDown hParentItem:secondInserted];
	[sibs insertObject:secondInserted atIndex:idxDown + 1];

	// "remove 2 old items" (:674-676) — their subtrees stay with them, exactly
	// like TreeView_DeleteItem dropping the original branch.
	[sibs removeObjectIdenticalTo:itemGoUp];
	[sibs removeObjectIdenticalTo:itemGoDown];
	itemGoUp.parent = nil;
	itemGoDown.parent = nil;

	[self refreshOutline];

	// "Restore the selection if needed" (:678-686).
	switch (itemSelected)
	{
		case 1: [self selectItem:secondInserted]; break;
		case 2: [self selectItem:firstInserted]; break;
		default: break;
	}
	return YES;
}

// TreeView::moveDown (:613-619) — swap with the next sibling.
- (BOOL)moveDown:(NppProjTreeNode *)itemToMove
{
	NppProjTreeNode *hItemToUp = [itemToMove nextSibling];
	if (hItemToUp == nil)
		return NO;
	return [self swapTreeViewItem:itemToMove itemGoUp:hItemToUp];
}

// TreeView::moveUp (:621-627) — swap with the previous sibling.
- (BOOL)moveUp:(NppProjTreeNode *)itemToMove
{
	NppProjTreeNode *hItemToDown = [itemToMove prevSibling];
	if (hItemToDown == nil)
		return NO;
	return [self swapTreeViewItem:hItemToDown itemGoUp:itemToMove];
}

#pragma mark - The workspace (ProjectPanel.cpp)

// getRelativePath (:486-498) — the workspace file's folder stripped off the
// front of the file path. Tier-2: the separator the reference tests as '\\' is
// '/' here (docs/PLATFORM_MAPPING.md, POSIX paths).
- (std::wstring)getRelativePath:(const std::wstring &)filePath
             workSpaceFileName:(const wchar_t *)workSpaceFileName
{
	std::wstring wsfn = workSpaceFileName;
	pathRemoveFileSpec(wsfn);                 // PathRemoveFileSpec

	const size_t pos_found = filePath.find(wsfn);
	if (pos_found == std::wstring::npos)
		return filePath;
	const wchar_t *relativeFile = filePath.c_str() + wsfn.length();
	if (relativeFile[0] == L'/')
		++relativeFile;
	return relativeFile;
}

// getAbsoluteFilePath (:632-641) — a relative entry resolves against the
// workspace file's folder.
- (std::wstring)getAbsoluteFilePath:(const wchar_t *)relativePath
{
	if (!nppProjPathIsRelative(relativePath))
		return relativePath;

	std::wstring absolutePath = _workSpaceFilePath;
	pathRemoveFileSpec(absolutePath);
	pathAppend(absolutePath, relativePath);
	return absolutePath;
}

// openWorkSpace (:357-405) — the keep-current guard, the <NotepadPlus><Project>
// load, the root renamed to the file name and the root expanded.
- (BOOL)openWorkSpace:(const std::wstring &)projectFileName force:(BOOL)force
{
	// The reference's `if (!projectFileName) return false;` guards the null
	// pointer; the port's callers hand down the persisted path, whose empty
	// value is the same "nothing to open" case (doesFileExist below refuses it).
	if (projectFileName.empty())
		return NO;

	if (!force && !_workSpaceFilePath.empty())
	{   // Return if it is better to keep the current workspace tree
		if (projectFileName == _workSpaceFilePath)
			return YES;
		if (![self saveWorkspaceRequest])
			return YES;
	}

	if (!nppDoesFileExist(projectFileName.c_str()))
		return NO;

	NppXml::NewDocument xmlDocProject{};
	const bool loadOkay = NppXml::loadFile(&xmlDocProject, projectFileName);
	if (!loadOkay)
		return NO;

	NppXml::Element root = NppXml::firstChildElement(&xmlDocProject, "NotepadPlus");
	if (!root)
		return NO;

	NppXml::Element childNode = NppXml::firstChildElement(root, "Project");
	if (!childNode)
		return NO;

	[self removeAllItems];
	_workSpaceFilePath = projectFileName;

	const std::wstring fileName = nppPathFindFileName(projectFileName);
	_suppressReload = YES;
	NppProjTreeNode *rootItem = [self addItem:NppProjStr(fileName)
	                                 toParent:nil
                                    imageIndex:PRJ_INDEX_CLEAN_ROOT
                                      fullPath:std::wstring()
                                      hasPath:NO];

	for (; childNode; childNode = NppXml::nextSiblingElement(childNode, "Project"))
	{
		const char *itemName = NppXml::attribute(childNode, "name");
		NppProjTreeNode *projectItem = [self addItem:NppProjStr(string2wstring(itemName ? itemName : ""))
		                                    toParent:rootItem
		                                 imageIndex:PRJ_INDEX_PROJECT
		                                    fullPath:std::wstring()
		                                    hasPath:NO];
		[self buildTreeFrom:childNode hParentItem:projectItem];
	}
	_suppressReload = NO;

	[self setWorkSpaceDirty:NO];
	[self expandItem:rootItem];
	[self refreshOutline];

	return YES;
}

- (BOOL)openWorkSpace:(const std::wstring &)projectFileName
{
	return [self openWorkSpace:projectFileName force:NO];
}

// buildTreeFrom (:563-627) — <Folder name> recurses, <File name> becomes a leaf
// whose payload is the resolved full path and whose icon follows doesFileExist.
// The UNC gate (:587-617: isUncPath + serverWhiteList + NetworkPathWarningBox)
// is Tier-4 — macOS paths are never UNC and the server-white-list chapter is
// the Preferences phases' (nppPathIsNetworkPath, NppCommon.h:80, answers false
// for every path), so no file is ever skipped here.
- (BOOL)buildTreeFrom:(const NppXml::Element &)projectRoot
            hParentItem:(nullable NppProjTreeNode *)hParentItem
{
	for (NppXml::Element childNode = NppXml::firstChildElement(projectRoot);
	     childNode;
	     childNode = NppXml::nextSibling(childNode))
	{
		const char *nodeName = NppXml::getName(childNode);
		if (std::strcmp(nodeName, "Folder") == 0)
		{
			const char *itemName = NppXml::attribute(childNode, "name");
			NppProjTreeNode *addedItem = [self addItem:NppProjStr(string2wstring(itemName ? itemName : ""))
			                                  toParent:hParentItem
			                               imageIndex:PRJ_INDEX_CLOSED_NODE
			                                  fullPath:std::wstring()
			                                  hasPath:NO];
			if (NppXml::firstChild(childNode))
			{
				if (![self buildTreeFrom:childNode hParentItem:addedItem])
					return NO;
			}
		}
		else if (std::strcmp(nodeName, "File") == 0)
		{
			const std::wstring strValue = string2wstring(NppXml::attribute(childNode, "name"));
			const std::wstring fullPath = [self getAbsoluteFilePath:strValue.c_str()];

			const std::wstring strValueLabel = nppPathFindFileName(strValue);
			const NSInteger iImage = nppDoesFileExist(fullPath.c_str())
			                       ? PRJ_INDEX_LEAF : PRJ_INDEX_LEAF_INVALID;

			[self addItem:NppProjStr(strValueLabel)
			       toParent:hParentItem
			    imageIndex:iImage
			      fullPath:fullPath
			      hasPath:YES];
		}
	}
	return YES;
}

// newWorkSpace (:407-414) — the "Workspace" root, clean icon, no file path.
- (void)newWorkSpace
{
	[self addItem:PM_WORKSPACEROOTNAME toParent:nil imageIndex:PRJ_INDEX_CLEAN_ROOT
	       fullPath:std::wstring() hasPath:NO];
	[self setWorkSpaceDirty:NO];
	_workSpaceFilePath = L"";
	[self refreshOutline];
}

// saveWorkSpace (:416-430) — Save As when pathless.
- (BOOL)saveWorkSpace
{
	if (_workSpaceFilePath.empty())
		return [self saveWorkSpaceAs:NO];

	if (![self writeWorkSpace])
		return NO;

	[self setWorkSpaceDirty:NO];
	return YES;
}

// writeWorkSpace (:432-484) — <NotepadPlus><Project name>… per project, the
// save error box on failure, the root renamed to the written file's name.
- (BOOL)writeWorkSpace:(nullable const wchar_t *)projectFileName doUpdateGUI:(BOOL)doUpdateGUI
{
	const wchar_t *fn2write = projectFileName ? projectFileName : _workSpaceFilePath.c_str();
	NppXml::NewDocument projDoc{};
	NppXml::Element root = NppXml::createChildElement(projDoc, "NotepadPlus");

	NppProjTreeNode *tvRoot = [self getRoot];
	if (tvRoot == nil)
		return NO;

	for (NppProjTreeNode *tvProj = [tvRoot childFrom]; tvProj != nil; tvProj = [tvProj nextSibling])
	{
		NppXml::Element projRoot = NppXml::createChildElement(root, "Project");
		NppXml::setAttribute(projRoot, "name", wstring2string(NppProjW(tvProj.displayName)));
		[self buildProjectXml:projRoot hItem:tvProj fn2write:fn2write];
	}

	if (!NppXml::saveFileProject(&projDoc, fn2write))
	{
		NSString *title = !_workSpaceFilePath.empty()
			? NppProjStr(nppPathFindFileName(_workSpaceFilePath)) : _panelTitle;
		[self messageBox:@"An error occurred while writing your workspace file.\n"
		                 "Your workspace has not been saved."
		           title:title
		           style:kProjectAskOkError];
		return NO;
	}

	if (doUpdateGUI)
		[self renameItem:tvRoot to:NppProjStr(nppPathFindFileName(fn2write))];

	return YES;
}

- (BOOL)writeWorkSpace
{
	return [self writeWorkSpace:NULL doUpdateGUI:YES];
}

// buildProjectXml (:486-514) — a payload node writes <File name="relative">,
// anything else <Folder name>…</Folder> around its own children.
- (void)buildProjectXml:(NppXml::Element &)root
                  hItem:(NppProjTreeNode *)hItem
               fn2write:(const wchar_t *)fn2write
{
	for (NppProjTreeNode *hItemNode = [hItem childFrom]; hItemNode != nil;
	     hItemNode = [hItemNode nextSibling])
	{
		if (hItemNode.hasPath)
		{
			const std::string newFn = wstring2string(
				[self getRelativePath:hItemNode.fullPath workSpaceFileName:fn2write]);
			NppXml::Element fileLeaf = NppXml::createChildElement(root, "File");
			NppXml::setAttribute(fileLeaf, "name", newFn);
		}
		else
		{
			NppXml::Element folderNode = NppXml::createChildElement(root, "Folder");
			NppXml::setAttribute(folderNode, "name", wstring2string(NppProjW(hItemNode.displayName)));
			[self buildProjectXml:folderNode hItem:hItemNode fn2write:fn2write];
		}
	}
}

// enumWorkSpaceFiles (:516-547) — the Find-in-Projects walk. The patterns match
// the node TEXT (the reference's tvItem.pszText), the full paths come out of
// the payload.
- (BOOL)enumWorkSpaceFiles:(nullable NppProjTreeNode *)tvFrom
                  patterns:(const std::vector<std::wstring> &)patterns
                 fileNames:(std::vector<std::wstring> &)fileNames
{
	NppProjTreeNode *tvRoot = tvFrom != nil ? tvFrom : [self getRoot];
	if (tvRoot == nil)
		return NO;

	for (NppProjTreeNode *tvProj = [tvRoot childFrom]; tvProj != nil; tvProj = [tvProj nextSibling])
	{
		if (tvProj.hasPath)
		{
			const std::wstring text = NppProjW(tvProj.displayName);
			if (matchInList(text.c_str(), patterns))
				fileNames.push_back(tvProj.fullPath);
		}
		else
		{
			if (![self enumWorkSpaceFiles:tvProj patterns:patterns fileNames:fileNames])
				return NO;
		}
	}
	return YES;
}

// checkIfNeedSave (:240-270) — the quit-tail / close-tail prompt. false = the
// flow stops (Cancel, or a save that did not happen).
- (BOOL)checkIfNeedSave
{
	if (_isDirty)
	{
		NSString *title = !_workSpaceFilePath.empty()
			? NppProjStr(nppPathFindFileName(_workSpaceFilePath)) : _panelTitle;
		const NSInteger res = [self messageBox:@"The workspace was modified. Do you want to save it?"
		                                 title:title
		                                 style:kProjectAskYesNoCancel];

		if (res == 1)                 // IDYES
		{
			if (![self saveWorkSpace])
				return NO;
		}
		else if (res == 0)
		{
			// IDNO — don't save so do nothing here
		}
		else
		{
			return NO;                // IDCANCEL
		}
	}
	return YES;
}

// saveWorkspaceRequest (:992-1019) — returns YES to continue, NO to break.
- (BOOL)saveWorkspaceRequest
{
	if (_isDirty)
	{
		const NSInteger res = [self messageBox:
			@"The current workspace was modified. Do you want to save the current project?"
		                             title:@"Open Workspace"
		                             style:kProjectAskYesNoCancel];
		if (res == 1)                 // IDYES
		{
			if (![self saveWorkSpace])
				return NO;
		}
		else if (res == 2)            // IDCANCEL
		{
			return NO;
		}
	}
	return YES;
}

// saveWorkSpaceAs (:1266-1286) — the save dialog; Save a Copy keeps the old
// path and the dirty flag.
- (BOOL)saveWorkSpaceAs:(BOOL)saveCopyAs
{
	NSString *fn = [self saveWorkspacePanelWithSeedPath:_workSpaceFilePath];
	if (fn.length == 0)
		return NO;

	const std::wstring wfn = NppProjW(fn);
	if (![self writeWorkSpace:wfn.c_str() doUpdateGUI:!saveCopyAs])
		return NO;

	if (!saveCopyAs)
	{
		_workSpaceFilePath = wfn;
		[self setWorkSpaceDirty:NO];
	}
	return YES;
}

// setFileExtFilter (:1288-1302) — "Workspace file" + the custom extension, then
// "All types". Tier-3: a Win32 file dialog stacks filters in a combo and
// saveWorkSpaceAs picks index 0 (:1270 setExtIndex(0)); the native panels have
// one allowed-types list, so the custom extension restricts the panel when it
// is defined (index 0's behaviour) and the empty extension leaves it open
// ("All types .*"), which is what the reference shows when nothing is defined.
- (void)setFileExtFilterForPanel:(NSSavePanel *)panel
{
	const std::wstring ext = NppParameters::getInstance().getNppGUI()._definedWorkspaceExt;
	if (ext.empty())
		return;

	std::wstring bare = ext;
	if (bare.front() == L'.')
		bare.erase(0, 1);
	UTType *wsType = [UTType typeWithFilenameExtension:NppProjStr(bare)];
	if (wsType)
	{
		panel.allowedContentTypes = @[ wsType ];
		panel.allowsOtherFileTypes = NO;
	}
}

#pragma mark - The pickers (CustomFileDialog / getFolderName)

// saveWorkSpaceAs's fDlg.doSaveDlg() (:1272) with fDlg.setFolder(getWorkSpace-
// FilePath()) (:1271) — the native save panel seeded with the workspace's own
// folder.
- (nullable NSString *)saveWorkspacePanelWithSeedPath:(const std::wstring &)seedPath
{
	if (self.workspaceSaveHandler != nil)
		return self.workspaceSaveHandler(seedPath.empty() ? @"" : NppProjStr(seedPath));

	NSSavePanel *panel = [NSSavePanel savePanel];
	[panel setTitle:@"Save Workspace"];       // PM_SAVEASWORKSPACE, the dialog title
	[self setFileExtFilterForPanel:panel];
	if (!seedPath.empty())
	{
		std::wstring dir = seedPath;
		pathRemoveFileSpec(dir);
		panel.directoryURL = [NSURL fileURLWithPath:NppProjStr(dir)];
		panel.nameFieldStringValue = NppProjStr(nppPathFindFileName(seedPath));
	}
	if ([panel runModal] != NSModalResponseOK || panel.URL.path.length == 0)
		return nil;
	return panel.URL.path;
}

// IDM_PROJECT_OPENWS's CustomFileDialog::doOpenSingleFileDlg (:1131-1133).
- (nullable NSString *)openWorkspacePanel
{
	if (self.workspaceOpenHandler != nil)
		return self.workspaceOpenHandler();

	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseDirectories:NO];
	[panel setCanChooseFiles:YES];
	[panel setAllowsMultipleSelection:NO];
	[panel setTreatsFilePackagesAsDirectories:YES];
	[self setFileExtFilterForPanel:panel];
	if ([panel runModal] != NSModalResponseOK || panel.URL.path.length == 0)
		return nil;
	return panel.URL.path;
}

// addFiles's doOpenMultiFilesDlg (:1310-1311) — the seam answers for the suite.
- (NSArray<NSString *> *)pickFiles
{
	if (self.filesPickerHandler != nil)
		return self.filesPickerHandler() ?: @[];

	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseDirectories:NO];
	[panel setCanChooseFiles:YES];
	[panel setAllowsMultipleSelection:YES];
	[panel setTreatsFilePackagesAsDirectories:YES];   // "All types .*" (:1309)
	if ([panel runModal] != NSModalResponseOK)
		return @[];
	return panel.URLs ?: @[];
}

// addFilesFromDirectory's getFolderName (:1400-1404, Common.cpp:253) — the
// "Select a folder" chooser, seeded with the remembered directory.
- (nullable NSString *)pickFolderFrom:(NSString *)initialDir
{
	if (self.folderPickerHandler != nil)
		return self.folderPickerHandler(initialDir);

	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseDirectories:YES];
	[panel setCanChooseFiles:NO];
	[panel setAllowsMultipleSelection:NO];
	[panel setCanCreateDirectories:YES];
	[panel setMessage:@"Select a folder"];
	if (initialDir.length > 0)
		panel.directoryURL = [NSURL fileURLWithPath:initialDir];
	if ([panel runModal] != NSModalResponseOK || panel.URL.path.length == 0)
		return nil;
	return panel.URL.path;
}

#pragma mark - Opening a file (openSelectFile, :643-668)

// NM_DBLCLK (:651-655) / the TVN_KEYDOWN VK_RETURN branch (:781-787).
- (void)openSelectFile
{
	NppProjTreeNode *hItem = [self selection];
	if (hItem == nil)
		return;

	const NppProjectNodeType nType = [self nodeTypeOf:hItem];
	if (nType == nodeType_file && hItem.hasPath)
	{
		if (nppDoesFileExist(hItem.fullPath.c_str()))
		{
			// PostMessage(_hParent, NPPM_DOOPEN, 0, fn) — the dispatcher's
			// doOpen plays that message (NppBigSwitch.cpp:1091).
			[self.dispatcher doOpen:hItem.fullPath];
			[self setItemImage:hItem index:PRJ_INDEX_LEAF];
		}
		else
		{
			[self setItemImage:hItem index:PRJ_INDEX_LEAF_INVALID];
		}
	}
}

- (void)treeDoubleClicked:(id)sender
{
	[self openSelectFile];
}

#pragma mark - The in-place label editor (TreeView_EditLabel + TVN_ENDLABELEDIT)

// TreeView_EditLabel — the native counterpart is an NSTextField over the row.
// The reference's edit on a hidden item (a collapsed parent) never opens, so
// the same call on an off-screen row does nothing here either.
- (void)editLabel:(nullable NppProjTreeNode *)item
{
	[self endLabelEdit:nil cancelled:YES];      // any edit already open is dropped
	if (item == nil)
		return;

	// The reference's TVM_EDITLABEL targets the control's item, so the panel
	// knows which item is being edited from that call on: the ENDLABELEDIT hop
	// reads it back. Tier-3: NSOutlineView needs a ROW for the field editor,
	// which a just-inserted item (addFolder/openWorkSpace insert and ask in the
	// same breath) or a panel that is not on screen yet does not have — the
	// refresh below gives it one when the rows exist, and when they do not the
	// model still records the edit, exactly like the control that has its item
	// but is not visible yet.
	_editCancelled = NO;
	_editNode = item;

	NSInteger row = [_treeView rowForItem:item];
	if (row < 0)
	{
		[self refreshOutline];
		row = [_treeView rowForItem:item];
	}
	if (row < 0)
		return;

	// The outline column is the tree's only column, so its index is 0.
	NSRect r = [_treeView frameOfCellAtColumn:0 row:row];
	if (r.size.width <= 0)
		return;

	// The editor goes into the scroll view's clip view, not into the outline view:
	// the outline hands out (and re-inserts) row views as it redraws, and a
	// subview of the outline itself ends up behind them — the Win32 in-place edit
	// is a child of the tree control that always covers its item's label.
	NSView *parent = _treeView.enclosingScrollView.contentView != nil
	               ? (NSView *)_treeView.enclosingScrollView.contentView
	               : (NSView *)_treeView;
	const NSRect local = [_treeView convertRect:r toView:parent];

	_editField = [[NSTextField alloc] initWithFrame:NSMakeRect(local.origin.x - 1, local.origin.y,
	                                                           local.size.width + 4, local.size.height)];
	_editField.stringValue = item.displayName ?: @"";
	_editField.font = [NSFont systemFontOfSize:11];
	_editField.delegate = self;
	_editField.focusRingType = NSFocusRingTypeNone;
	[parent addSubview:_editField];
	[_treeView.window makeFirstResponder:_editField];

	// The reference's TVM_EDITLABEL hands the label over with the text selected.
	// -selectText: cannot do that here: it runs -endEditingFor: first, which
	// closes the edit session that makeFirstResponder: has just opened (and the
	// ENDLABELEDIT hop would fire with the unchanged text), so the selection goes
	// straight to the field editor makeFirstResponder: installed.
	NSText *editor = [_editField currentEditor];
	if ([editor isKindOfClass:[NSTextView class]])
		[(NSTextView *)editor setSelectedRange:NSMakeRange(0, _editField.stringValue.length)];
}

// TVN_ENDLABELEDIT (:702-741) — verbatim. `cancelled` is the null pszText the
// common control sends when the edit is abandoned; the file branch reads the
// SELECTED item's label (the reference's tvItem.hItem = getSelection(), not the
// edited item) and re-checks existence for the leaf/invalid icon.
- (void)endLabelEdit:(nullable NSString *)newText cancelled:(BOOL)cancelled
{
	NppProjTreeNode *item = _editNode;
	_editNode = nil;

	if (_editField != nil)
	{
		[_editField removeFromSuperview];
		_editField = nil;
	}
	if (item == nil)
		return;

	if (cancelled || newText == nil)
		return;
	if ([self nodeTypeOf:item] == nodeType_root)
		return;

	// Processing for only File case
	if (item.hasPath)
	{
		NppProjTreeNode *sel = [self selection];
		const std::wstring oldLabel = sel != nil ? NppProjW(sel.displayName) : std::wstring();
		const size_t len = oldLabel.length();

		// Find the position of old label in File path, replace it with the
		// modified one. The reference edits the std::wstring the item's lParam
		// points at; the payload is a property here, so the edit goes through a
		// local and back into it — writing through the getter would only touch
		// the copy it hands out.
		std::wstring filePath = item.fullPath;
		const size_t found = filePath.rfind(oldLabel);
		if (found != std::wstring::npos)
			filePath.replace(found, len, NppProjW(newText));
		item.fullPath = filePath;

		// Check the validity of modified file path
		if (sel != nil)
		{
			[self setItemImage:sel index:nppDoesFileExist(filePath.c_str())
			                 ? PRJ_INDEX_LEAF : PRJ_INDEX_LEAF_INVALID];
		}
	}

	// For File, Folder and Project — TVM_SETITEM with the notification's item
	item.displayName = newText;
	[self reloadItem:item];
	[self setWorkSpaceDirty:YES];
}

// Escape (the reference's cancelled edit → pszText == NULL).
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector
{
	if (commandSelector == @selector(cancelOperation:))
	{
		_editCancelled = YES;
		[control.window makeFirstResponder:_treeView];
		return YES;
	}
	return NO;                    // Return / focus loss end the edit normally
}

- (void)controlTextDidEndEditing:(NSNotification *)obj
{
	NSString *text = [obj.object isKindOfClass:[NSTextField class]]
	                     ? [(NSTextField *)obj.object stringValue] : nil;
	const BOOL cancelled = _editCancelled;
	_editCancelled = NO;
	[self endLabelEdit:cancelled ? nil : text cancelled:cancelled];
}

#pragma mark - The item adders (addFolder / addFiles / addFilesFromDirectory)

// addFolder (:1022-1032) — the closed folder under the item, the parent opened,
// the new node's label put in edit mode, and a folder parent flipped to its
// open icon.
- (nullable NppProjTreeNode *)addFolder:(NppProjTreeNode *)hTreeItem
                            folderName:(NSString *)folderName
{
	NppProjTreeNode *addedItem = [self addItem:folderName toParent:hTreeItem
	                                imageIndex:PRJ_INDEX_CLOSED_NODE
	                                  fullPath:std::wstring() hasPath:NO];
	[self expandItem:hTreeItem];
	[self editLabel:addedItem];
	if ([self nodeTypeOf:hTreeItem] == nodeType_folder)
		[self setItemImage:hTreeItem index:PRJ_INDEX_OPEN_NODE];
	return addedItem;
}

// addFiles (:1304-1325) — the multi-file picker, one leaf per pick.
- (void)addFiles:(NppProjTreeNode *)hTreeItem
{
	NSArray<NSString *> *fns = [self pickFiles];
	if (fns.count == 0)
		return;

	_suppressReload = YES;
	for (NSString *fn in fns)
	{
		const std::wstring path = NppProjW(fn);
		[self addItem:NppProjStr(nppPathFindFileName(path))
		       toParent:hTreeItem
		    imageIndex:PRJ_INDEX_LEAF
		      fullPath:path
		      hasPath:YES];
	}
	_suppressReload = NO;
	[self expandItem:hTreeItem];
	[self refreshOutline];
	[self setWorkSpaceDirty:YES];
}

// recursiveAddFilesFrom (:1327-1370) — the directory walk: hidden directories
// are ignored, every other one becomes an open folder node and recurses, then
// the plain files become leaves. Tier-2: FindFirstFile/FILE_ATTRIBUTE_HIDDEN
// maps to readdir() plus the leading-dot hidden rule (the Folder as Workspace
// walker's mapping), and '\\' becomes '/'.
- (void)recursiveAddFilesFrom:(const std::wstring &)folderPath
                    hTreeItem:(NppProjTreeNode *)hTreeItem
{
	std::wstring dir = folderPath;
	if (!dir.empty() && dir.back() == L'/')
		dir.pop_back();

	std::vector<std::wstring> dirs;
	std::vector<std::wstring> files;

	const std::string dirU8 = wstring2string(dir);
	if (DIR *d = ::opendir(dirU8.c_str()))
	{
		while (dirent *e = ::readdir(d))
		{
			const std::wstring name = string2wstring(std::string(e->d_name));
			if (name == L"." || name == L"..")
				continue;

			const std::wstring child = dir + L"/" + name;
			struct stat st{};
			if (::stat(wstring2string(child).c_str(), &st) != 0)
				continue;

			if (S_ISDIR(st.st_mode))
			{
				if (name.front() == L'.')      // hidden directories are ignored
					continue;
				dirs.push_back(name);
			}
			else
			{
				files.push_back(name);
			}
		}
		::closedir(d);
	}

	_suppressReload = YES;
	for (const std::wstring &name : dirs)
	{
		std::wstring pathDir = dir + L"/" + name;
		NppProjTreeNode *addedItem = [self addFolder:hTreeItem folderName:NppProjStr(name)];
		[self recursiveAddFilesFrom:pathDir hTreeItem:addedItem];
	}

	for (const std::wstring &name : files)
	{
		const std::wstring pathFile = dir + L"/" + name;
		[self addItem:NppProjStr(name) toParent:hTreeItem imageIndex:PRJ_INDEX_LEAF
		       fullPath:pathFile hasPath:YES];
	}
	_suppressReload = NO;
	[self refreshOutline];
}

// addFilesFromDirectory (:1372-1391) — the folder picker (seeded with the
// remembered directory, else the workspace file's folder), the walk, then the
// remembered directory takes the pick.
- (void)addFilesFromDirectory:(NppProjTreeNode *)hTreeItem
{
	if (_selDirOfFilesFromDirDlg.empty() && !_workSpaceFilePath.empty())
	{
		std::wstring dir = _workSpaceFilePath;
		pathRemoveFileSpec(dir);
		_selDirOfFilesFromDirDlg = dir;
	}

	NSString *dirPath = [self pickFolderFrom:_selDirOfFilesFromDirDlg.empty()
	                                       ? @"" : NppProjStr(_selDirOfFilesFromDirDlg)];

	if (dirPath.length > 0)
	{
		[self recursiveAddFilesFrom:NppProjW(dirPath) hTreeItem:hTreeItem];
		[self expandItem:hTreeItem];
		[self refreshOutline];
		[self setWorkSpaceDirty:YES];
		_selDirOfFilesFromDirDlg = NppProjW(dirPath);
	}
}

#pragma mark - The popup / toolbar command (popupMenuCmd, :1080-1264)

- (void)popupMenuCmd:(int)cmdID
{
	// get selected item handle (:1082-1085)
	NppProjTreeNode *hTreeItem = [self selection];
	if (hTreeItem == nil)
		return;

	switch (cmdID)
	{
		// Toolbar menu buttons (:1089-1113) — the Workspace button pops the
		// workspace menu, the Edit button the selected node's menu (nothing for
		// the workspace root: hMenu stays NULL).
		case kIdbProjectBtn:
		{
			[self popMenu:_workSpaceMenu underButton:_workspaceButton];
		}
		break;

		case kIdbEditBtn:
		{
			NSMenu *hMenu = nil;
			const NppProjectNodeType nodeType = [self nodeTypeOf:hTreeItem];
			if (nodeType == nodeType_project)
				hMenu = _projectMenu;
			else if (nodeType == nodeType_folder)
				hMenu = _folderMenu;
			else if (nodeType == nodeType_file)
				hMenu = _fileMenu;
			if (hMenu != nil)
				[self popMenu:hMenu underButton:_editButton];
		}
		break;

		// Toolbar menu commands (:1115-1263)
		case kIdmProjectNewProject:
		{
			NppProjTreeNode *root = [self getRoot];
			NppProjTreeNode *addedItem = [self addItem:PM_NEWPROJECTNAME toParent:root
			                                imageIndex:PRJ_INDEX_PROJECT
			                                  fullPath:std::wstring() hasPath:NO];
			[self setWorkSpaceDirty:YES];
			[self expandItem:hTreeItem];
			[self refreshOutline];
			[self editLabel:addedItem];
		}
		break;

		case kIdmProjectNewWs:
		{
			if (_isDirty)
			{
				const NSInteger res = [self messageBox:
					@"The current workspace was modified. Do you want to save the current project?"
				                                 title:@"New Workspace"
				                                 style:kProjectAskYesNoCancel];
				if (res == 1)             // IDYES
				{
					if (![self saveWorkSpace])
						return;
				}
				else if (res == 2)        // IDCANCEL
				{
					return;
				}
			}
			[self removeAllItems];
			[self newWorkSpace];
		}
		break;

		case kIdmProjectRename:
			[self editLabel:hTreeItem];
		break;

		case kIdmProjectNewFolder:
		{
			[self addFolder:hTreeItem folderName:PM_NEWFOLDERNAME];
			[self setWorkSpaceDirty:YES];
		}
		break;

		case kIdmProjectMoveDown:
		{
			if ([self moveDown:hTreeItem])
				[self setWorkSpaceDirty:YES];
		}
		break;

		case kIdmProjectMoveUp:
		{
			if ([self moveUp:hTreeItem])
				[self setWorkSpaceDirty:YES];
		}
		break;

		case kIdmProjectAddFiles:
		{
			[self addFiles:hTreeItem];
			if ([self nodeTypeOf:hTreeItem] == nodeType_folder)
				[self setItemImage:hTreeItem index:PRJ_INDEX_OPEN_NODE];
		}
		break;

		case kIdmProjectAddFilesRec:
		{
			[self addFilesFromDirectory:hTreeItem];
			if ([self nodeTypeOf:hTreeItem] == nodeType_folder)
				[self setItemImage:hTreeItem index:PRJ_INDEX_OPEN_NODE];
		}
		break;

		case kIdmProjectOpenWs:
		{
			if (![self saveWorkspaceRequest])
				break;

			NSString *fn = [self openWorkspacePanel];
			if (fn.length > 0)
			{
				if (![self openWorkSpace:NppProjW(fn) force:YES])
				{
					[self messageBox:@"The workspace could not be opened.\r"
					                 "It seems the file to open is not a valid project file."
					           title:@"Open Workspace"
					           style:kProjectAskOk];
					return;
				}
			}
		}
		break;

		case kIdmProjectReloadWs:
		{
			if (_isDirty)
			{
				const NSInteger res = [self messageBox:
					@"The current workspace was modified. Reloading will discard all modifications.\r"
					@"Do you want to continue?"
				                             title:@"Reload Workspace"
				                             style:kProjectAskYesNo];
				if (res == 0)             // IDNO
					return;
			}

			if (nppDoesFileExist(_workSpaceFilePath.c_str()))
				[self openWorkSpace:_workSpaceFilePath force:YES];
			else
				[self messageBox:@"Cannot find the file to reload."
				           title:@"Reload Workspace"
				           style:kProjectAskOk];
		}
		break;

		case kIdmProjectSaveWs:
			[self saveWorkSpace];
		break;

		case kIdmProjectSaveACopyAsWs:
		case kIdmProjectSaveAsWs:
		{
			[self saveWorkSpaceAs:cmdID == kIdmProjectSaveACopyAsWs];
		}
		break;

		case kIdmProjectFindInProjectsWs:
			// SendMessage(_hParent, NPPM_INTERNAL_FINDINPROJECTS, 1 << _panelID)
			// (:1216) → NppBigSwitch.cpp:548-559's handler.
			[self.dispatcher findInProjectsWithMask:(1 << _panelID)];
		break;

		case kIdmProjectDeleteFolder:
		{
			NppProjTreeNode *parent = hTreeItem.parent;

			if ([hTreeItem childFrom] != nil)
			{
				const NSInteger res = [self messageBox:
					@"All the sub-items will be removed.\r"
					@"Are you sure you want to remove this folder from the project?"
				                             title:@"Remove folder from project"
				                             style:kProjectAskYesNo];
				if (res == 1)             // IDYES
				{
					[self removeItem:hTreeItem];
					[self setWorkSpaceDirty:YES];
				}
			}
			else
			{
				[self removeItem:hTreeItem];
				[self setWorkSpaceDirty:YES];
			}

			// The parent's icon closes — outside both branches, like the
			// reference (:1200-1203, so it runs even when the box answers No).
			if ([self nodeTypeOf:parent] == nodeType_folder)
				[self setItemImage:parent index:PRJ_INDEX_CLOSED_NODE];
		}
		break;

		case kIdmProjectDeleteFile:
		{
			NppProjTreeNode *parent = hTreeItem.parent;

			const NSInteger res = [self messageBox:
				@"Are you sure you want to remove this file from the project?"
				                             title:@"Remove file from project"
				                             style:kProjectAskYesNo];
			if (res == 1)                 // IDYES
			{
				[self removeItem:hTreeItem];
				[self setWorkSpaceDirty:YES];
				if ([self nodeTypeOf:parent] == nodeType_folder)
					[self setItemImage:parent index:PRJ_INDEX_CLOSED_NODE];
			}
		}
		break;

		case kIdmProjectModifyFilePath:
		{
			if (!hTreeItem.hasPath)
				return;

			// FileRelocalizerDlg::doDialog (:1475-1481) — 0 = OK, -1 = Cancel.
			// PORT SEAM: relocalizerHandler answers the dialog for the suite.
			std::wstring newValue;
			BOOL accepted = NO;
			if (self.relocalizerHandler != nil)
			{
				NSString *v = self.relocalizerHandler(NppProjStr(hTreeItem.fullPath));
				if (v != nil)
				{
					newValue = NppProjW(v);
					accepted = YES;
				}
			}
			else
			{
				NppProjectRelocalizerPanel *dlg =
					[[NppProjectRelocalizerPanel alloc] initWithFileName:hTreeItem.fullPath];
				if ([dlg runModal] == 0)
				{
					newValue = [dlg getFullFilePath];
					accepted = YES;
				}
			}

			if (accepted)
			{
				if (hTreeItem.fullPath == newValue)
					return;

				hTreeItem.fullPath = newValue;
				hTreeItem.displayName = NppProjStr(nppPathFindFileName(newValue));
				[self setItemImage:hTreeItem index:nppDoesFileExist(newValue.c_str())
				                 ? PRJ_INDEX_LEAF : PRJ_INDEX_LEAF_INVALID];
				[self setWorkSpaceDirty:YES];
			}
		}
		break;
	}
}

// getMenuDisplayPoint (:1005-1015) + TrackPopupMenu — Tier-3: the native menu
// pops under the button's lower-left corner, the reference's screen point.
- (void)popMenu:(NSMenu *)menu underButton:(NppProjBarButton *)button
{
	if (menu == nil || button == nil)
		return;
	[menu popUpMenuPositioningItem:nil
	                     atLocation:NSMakePoint(0, button.bounds.size.height)
	                         inView:button];
}

#pragma mark - The four popup menus (initMenus, :272-362)

// The reference builds the menus with InsertMenu(MF_BYCOMMAND, 0, ...) — an
// append at index 0 onto an empty menu, which yields insertion order. The
// separators are static_cast<UINT>(-1) items. The "\tDEL" / "\tCtrl+Up" tails
// the compiled-in strings carry are the Win32 menu's accelerator column: display
// text only (the keys are handled by the tree's own TVN_KEYDOWN, never by a menu
// binding), so they become the attributed title's tab column below.
- (NSMenuItem *)projItem:(NSString *)fullTitle cmd:(int)cmdID
{
	const NSRange tab = [fullTitle rangeOfString:@"\t"];
	NSString *label = tab.location == NSNotFound
		? fullTitle : [fullTitle substringToIndex:tab.location];
	NSString *accel = tab.location == NSNotFound
		? @"" : [fullTitle substringFromIndex:tab.location + 1];

	NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:label
	                                            action:@selector(menuCmd:)
	                                     keyEquivalent:@""];
	it.target = self;
	it.tag = cmdID;
	it.representedObject = accel;
	return it;
}

// The accelerator column: Win32 right-aligns the "\t" part in a column that
// starts after the widest label of the menu. NSTextTab cannot do that for a
// plain title, so the items get an attributed title with one right tab stop at
// the measured column.
- (void)alignAccelColumn:(NSMenu *)menu
{
	const NSFont *font = [NSFont menuFontOfSize:0];
	NSDictionary *attrs = @{ NSFontAttributeName: font };

	// Win32 puts the accelerator text after the widest item text of the whole
	// menu (the tab column is the menu's, not the accels'), so the label column
	// is measured over every entry and the accel column over the few that have
	// one.
	CGFloat labelWidth = 0;
	CGFloat accelWidth = 0;
	for (NSMenuItem *it in menu.itemArray)
	{
		if (it.isSeparatorItem)
			continue;
		labelWidth = MAX(labelWidth, [it.title sizeWithAttributes:attrs].width);

		NSString *accel = (NSString *)it.representedObject;
		if (![accel isKindOfClass:[NSString class]] || accel.length == 0)
			continue;
		accelWidth = MAX(accelWidth, [accel sizeWithAttributes:attrs].width);
	}
	if (accelWidth == 0)
		return;

	const CGFloat stop = labelWidth + 24;     // the Win32 gap between the columns
	NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
	[ps setTabStops:@[ [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentRight
	                                                    location:stop
	                                                     options:@{}] ]];

	for (NSMenuItem *it in menu.itemArray)
	{
		NSString *accel = (NSString *)it.representedObject;
		if (it.isSeparatorItem || ![accel isKindOfClass:[NSString class]] || accel.length == 0)
			continue;
		it.attributedTitle = [[NSAttributedString alloc]
			initWithString:[NSString stringWithFormat:@"%@\t%@", it.title, accel]
		              attributes:@{ NSFontAttributeName: font,
		                            NSParagraphStyleAttributeName: ps }];
	}
}

- (void)initMenus
{
	// _hWorkSpaceMenu (:276-295)
	_workSpaceMenu = [[NSMenu alloc] initWithTitle:@""];
	[_workSpaceMenu addItem:[self projItem:PM_NEWWORKSPACE cmd:kIdmProjectNewWs]];
	[_workSpaceMenu addItem:[self projItem:PM_OPENWORKSPACE cmd:kIdmProjectOpenWs]];
	[_workSpaceMenu addItem:[self projItem:PM_RELOADWORKSPACE cmd:kIdmProjectReloadWs]];
	[_workSpaceMenu addItem:[self projItem:PM_SAVEWORKSPACE cmd:kIdmProjectSaveWs]];
	[_workSpaceMenu addItem:[self projItem:PM_SAVEASWORKSPACE cmd:kIdmProjectSaveAsWs]];
	[_workSpaceMenu addItem:[self projItem:PM_SAVEACOPYASWORKSPACE cmd:kIdmProjectSaveACopyAsWs]];
	[_workSpaceMenu addItem:[NSMenuItem separatorItem]];
	[_workSpaceMenu addItem:[self projItem:PM_NEWPROJECTWORKSPACE cmd:kIdmProjectNewProject]];
	[_workSpaceMenu addItem:[NSMenuItem separatorItem]];
	[_workSpaceMenu addItem:[self projItem:PM_FINDINFILESWORKSPACE cmd:kIdmProjectFindInProjectsWs]];

	// _hProjectMenu (:305-313)
	_projectMenu = [[NSMenu alloc] initWithTitle:@""];
	[_projectMenu addItem:[self projItem:PM_MOVEUPENTRY cmd:kIdmProjectMoveUp]];
	[_projectMenu addItem:[self projItem:PM_MOVEDOWNENTRY cmd:kIdmProjectMoveDown]];
	[_projectMenu addItem:[NSMenuItem separatorItem]];
	[_projectMenu addItem:[self projItem:PM_EDITRENAME cmd:kIdmProjectRename]];
	[_projectMenu addItem:[self projItem:PM_EDITNEWFOLDER cmd:kIdmProjectNewFolder]];
	[_projectMenu addItem:[self projItem:PM_EDITADDFILES cmd:kIdmProjectAddFiles]];
	[_projectMenu addItem:[self projItem:PM_EDITADDFILESRECUSIVELY cmd:kIdmProjectAddFilesRec]];
	[_projectMenu addItem:[self projItem:PM_EDITREMOVE cmd:kIdmProjectDeleteFolder]];

	// _hFolderMenu (:323-331) — the same eight entries as the project menu.
	_folderMenu = [[NSMenu alloc] initWithTitle:@""];
	[_folderMenu addItem:[self projItem:PM_MOVEUPENTRY cmd:kIdmProjectMoveUp]];
	[_folderMenu addItem:[self projItem:PM_MOVEDOWNENTRY cmd:kIdmProjectMoveDown]];
	[_folderMenu addItem:[NSMenuItem separatorItem]];
	[_folderMenu addItem:[self projItem:PM_EDITRENAME cmd:kIdmProjectRename]];
	[_folderMenu addItem:[self projItem:PM_EDITNEWFOLDER cmd:kIdmProjectNewFolder]];
	[_folderMenu addItem:[self projItem:PM_EDITADDFILES cmd:kIdmProjectAddFiles]];
	[_folderMenu addItem:[self projItem:PM_EDITADDFILESRECUSIVELY cmd:kIdmProjectAddFilesRec]];
	[_folderMenu addItem:[self projItem:PM_EDITREMOVE cmd:kIdmProjectDeleteFolder]];

	// _hFileMenu (:340-348) — Move Up / Move Down / Rename / Remove / Modify.
	_fileMenu = [[NSMenu alloc] initWithTitle:@""];
	[_fileMenu addItem:[self projItem:PM_MOVEUPENTRY cmd:kIdmProjectMoveUp]];
	[_fileMenu addItem:[self projItem:PM_MOVEDOWNENTRY cmd:kIdmProjectMoveDown]];
	[_fileMenu addItem:[NSMenuItem separatorItem]];
	[_fileMenu addItem:[self projItem:PM_EDITRENAME cmd:kIdmProjectRename]];
	[_fileMenu addItem:[self projItem:PM_EDITREMOVE cmd:kIdmProjectDeleteFile]];
	[_fileMenu addItem:[self projItem:PM_EDITMODIFYFILE cmd:kIdmProjectModifyFilePath]];

	[self alignAccelColumn:_workSpaceMenu];
	[self alignAccelColumn:_projectMenu];
	[self alignAccelColumn:_folderMenu];
	[self alignAccelColumn:_fileMenu];
}

- (void)menuCmd:(id)sender
{
	[self popupMenuCmd:(int)[(NSMenuItem *)sender tag]];
}

// getMenuHandler (:945-961) — the node type picks the menu.
- (nullable NSMenu *)menuHandlerForNode:(nullable NppProjTreeNode *)selectedItem
{
	switch ([self nodeTypeOf:selectedItem])
	{
		case nodeType_root:    return _workSpaceMenu;
		case nodeType_project: return _projectMenu;
		case nodeType_folder:  return _folderMenu;
		default:               return _fileMenu;
	}
}

// showContextMenu (:870-890) — the hit item is selected first, then its menu
// tracks at the cursor. The menu is returned to the outline view's
// menuForEvent:, which places it there (Tier-3).
- (nullable NSMenu *)projMenuForRow:(NSInteger)row
{
	NppProjTreeNode *node = row >= 0 ? (NppProjTreeNode *)[_treeView itemAtRow:row] : nil;
	if (node == nil)
		return nil;                 // tvHitInfo.hItem == NULL — nothing pops
	[self selectItem:node];
	return [self menuHandlerForNode:node];
}

// The QA seam: the menu showContextMenu picks for `node`'s type, popped over
// the tree. The tree has to be on screen before the modal tracking starts (the
// reference draws the tree through WM_PAINT, then calls TrackPopupMenu from the
// message handler — the same order), and the layer-backed outline view needs an
// explicit Core Animation commit because the run loop turn that would flush it
// never arrives while the menu tracks.
- (void)trackContextMenuForNode:(nullable NppProjTreeNode *)node
{
	NSMenu *menu = [self menuHandlerForNode:node];
	if (menu == nil || _treeView == nil)
		return;
	[_treeView layoutSubtreeIfNeeded];
	[_treeView displayIfNeeded];
	[CATransaction flush];
	[menu popUpMenuPositioningItem:nil
	                     atLocation:NSMakeRect(_treeView.bounds.origin.x + 8,
	                                           _treeView.bounds.origin.y + 8, 0, 0).origin
	                         inView:_treeView];
}

#pragma mark - Toolbar buttons (popupMenuCmd's IDB_* branches)

- (void)workspaceButtonClicked:(id)sender { [self popupMenuCmd:kIdbProjectBtn]; }
- (void)editButtonClicked:(id)sender      { [self popupMenuCmd:kIdbEditBtn]; }

#pragma mark - TVN_KEYDOWN (:769-811)

- (BOOL)handleTreeKey:(NSEvent *)event forOutline:(NppProjOutlineView *)ov
{
	const NSString *chars = [event characters];
	const unichar c = chars.length > 0 ? [chars characterAtIndex:0] : 0;
	const NSUInteger key = [event keyCode];
	NppProjTreeNode *hItem = [self selection];

	// VK_DELETE (:773-783) — Mac keyboards: the Delete key is Backspace (0x08)
	// and fn+Delete / the forward-delete key gives 0x7F; both are the reference's
	// VK_DELETE (the Folder as Workspace tree's mapping).
	if (c == 0x7F || c == 0x08)
	{
		const NppProjectNodeType nType = [self nodeTypeOf:hItem];
		if (nType == nodeType_project || nType == nodeType_folder)
			[self popupMenuCmd:kIdmProjectDeleteFolder];
		else if (nType == nodeType_file)
			[self popupMenuCmd:kIdmProjectDeleteFile];
		return YES;
	}

	if (c == 0x0D || c == 0x03)     // VK_RETURN (:784-791)
	{
		if ([self nodeTypeOf:hItem] == nodeType_file)
			[self openSelectFile];
		else
			[self toggleExpandCollapse:hItem];
		return YES;                 // NM_RETURN's DWLP_MSGRESULT 1 (:660-662)
	}

	const BOOL ctrl = ([event modifierFlags] & NSEventModifierFlagControl) != 0;
	if (key == 126 && ctrl)         // VK_UP + VK_CONTROL (:792-797)
	{
		[self popupMenuCmd:kIdmProjectMoveUp];
		return YES;
	}
	if (key == 125 && ctrl)         // VK_DOWN + VK_CONTROL (:798-803)
	{
		[self popupMenuCmd:kIdmProjectMoveDown];
		return YES;
	}
	if (key == 120)                 // VK_F2 (:804-805)
	{
		[self popupMenuCmd:kIdmProjectRename];
		return YES;
	}

	return NO;
}

#pragma mark - Drag & drop (TVN_BEGINDRAG + the drop tail)

// TreeView::beginDrag (TreeView.cpp:473-493) refuses to start when canDragOut
// says no, so the root and the project nodes never become drag sources.
- (nullable id)pasteboardWriterForItem:(id)item
{
	NppProjTreeNode *node = (NppProjTreeNode *)item;
	if (![self canDragOut:node])
		return nil;
	_draggedNode = node;                    // _draggedItem

	// The payload only has to carry the drag; the drop reads _draggedNode (the
	// reference's drag is in-process state too — TreeView::_draggedItem).
	NSPasteboardItem *pb = [[NSPasteboardItem alloc] init];
	[pb setString:@"npp-project-panel-node" forType:NSPasteboardTypeString];
	return pb;
}

// TreeView::dragItem (:495-521) — the drop hilite is the item under the cursor
// (TVM_HITTEST → TVGN_DROPHILITE), never a gap between rows, so an off-item
// proposal re-tests the row the pointer is on (:508-517) and a proposal with no
// item under the cursor is refused (TVGN_DROPHILITE is never sent, so
// dropItem's TVM_GETNEXTITEM(TVGN_DROPHILITE) would answer NULL anyway).
- (NSDragOperation)outlineView:(NSOutlineView *)outlineView
                  validateDrop:(id<NSDraggingInfo>)info
                  proposedItem:(nullable id)item
            proposedChildIndex:(NSInteger)index
{
	NppProjTreeNode *dragged = _draggedNode;
	if (dragged == nil)
		return NSDragOperationNone;

	NppProjTreeNode *target = item;
	if (index != NSOutlineViewDropOnItemIndex)
	{
		const NSPoint p = [outlineView convertPoint:[info draggingLocation] fromView:nil];
		const NSInteger row = [outlineView rowAtPoint:p];
		target = row >= 0 ? (NppProjTreeNode *)[outlineView itemAtRow:row] : nil;
		if (target == nil)
			return NSDragOperationNone;
	}

	if (![self canBeDropped:dragged toTarget:target])
		return NSDragOperationNone;

	// setDropItem:dropChildIndex: is the native TVGN_DROPHILITE (the drop
	// always lands ON the item, like the reference's hParent = targetItem in
	// moveTreeViewItem).
	_dropTarget = target;
	[outlineView setDropItem:target dropChildIndex:NSOutlineViewDropOnItemIndex];
	return NSDragOperationMove;
}

// TreeView::dropItem (TreeView.cpp:523-552) — moveTreeViewItem when canBeDropped
// allows it (that answer is the result the WM_LBUTTONUP tail tests,
// ProjectPanel.cpp:163-167, so only a real move marks the workspace dirty);
// the caret then goes to the target either way (:546, outside the gate).
- (BOOL)outlineView:(NSOutlineView *)outlineView
         acceptDrop:(id<NSDraggingInfo>)info
               item:(nullable id)item
         childIndex:(NSInteger)index
{
	NppProjTreeNode *dragged = _draggedNode;
	NppProjTreeNode *target = item != nil ? (NppProjTreeNode *)item : _dropTarget;
	_draggedNode = nil;
	_dropTarget = nil;

	if (dragged == nil || target == nil)
		return NO;

	const BOOL isItemMoved = [self canBeDropped:dragged toTarget:target];
	if (isItemMoved)
	{
		[self moveTreeViewItem:dragged toTarget:target];
		[self setWorkSpaceDirty:YES];
	}
	[self selectItem:target];
	return isItemMoved;
}

- (void)outlineView:(NSOutlineView *)outlineView didEndDraggingItem:(id)item
{
	_draggedNode = nil;
	_dropTarget = nil;
}

#pragma mark - The message boxes (NativeLangSpeaker::messageBox)

// The panel's nine message boxes are the ProjectPanel* tags (english.xml:
// 1576-1588, whose bodies are the compiled-in defaults the reference falls back
// to; the localization hop joins Phase 61). The $STR_REPLACE$ title of the
// first two is the caller's substitution (localization.cpp:1509).
- (NSInteger)messageBox:(NSString *)text
                  title:(NSString *)title
                  style:(NppProjectAskStyle)style
{
	if (self.askHandler != nil)
		return self.askHandler(text, title ?: @"", style);

	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = title ?: @"";
	alert.informativeText = text;
	if (style == kProjectAskOkError)
		alert.alertStyle = NSAlertStyleCritical;      // MB_ICONERROR

	switch (style)
	{
		case kProjectAskYesNo:                        // MB_YESNO
			[alert addButtonWithTitle:@"Yes"];
			[alert addButtonWithTitle:@"No"];
			return [alert runModal] == NSAlertFirstButtonReturn ? 1 : 0;

		case kProjectAskYesNoCancel:                  // MB_YESNOCANCEL
			[alert addButtonWithTitle:@"Yes"];
			[alert addButtonWithTitle:@"No"];
			[alert addButtonWithTitle:@"Cancel"];
			switch ([alert runModal])
			{
				case NSAlertFirstButtonReturn:  return 1;   // IDYES
				case NSAlertSecondButtonReturn: return 0;   // IDNO
				default:                        return 2;   // IDCANCEL
			}

		default:                                      // MB_OK
			[alert addButtonWithTitle:@"OK"];
			[alert runModal];
			return 1;
	}
}

#pragma mark - Display / focus (DockingDlgInterface)

// DockingDlgInterface::display (:77-79) — NPPM_DMMSHOW / NPPM_DMMHIDE. The
// registration (NPPM_DMMREGASDCKDLG) is the dispatcher's one-time launch step,
// so this only flips the container's page.
- (void)display:(BOOL)willBeShown
{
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
	[_content.window makeFirstResponder:_treeView];
}

// IsChild(_hSelf, GetFocus()) — the Cocoa counterpart is the window's first
// responder living inside the panel's client area (the tree, its header, or the
// transient label editor the panel installs in the row).
- (BOOL)ownsKeyboardFocus
{
	NSWindow *w = _content.window;
	if (w == nil)
		return NO;
	NSResponder *fr = w.firstResponder;
	if (![fr isKindOfClass:[NSView class]])
		return NO;
	return [(NSView *)fr isDescendantOf:_content];
}

#pragma mark - Self-test seams

- (nullable NppProjTreeNode *)wsRoot { return _wsRoot; }

- (NSArray<NppProjTreeNode *> *)projectNodes
{
	return _wsRoot != nil ? _wsRoot.children : @[];
}

// Depth-first search over the model (the suite's TVGN_ROOT/TVGN_CHILD walk).
- (nullable NppProjTreeNode *)findNodeNamed:(NSString *)name
{
	NSMutableArray<NppProjTreeNode *> *stack = [NSMutableArray array];
	if (_wsRoot != nil)
		[stack addObject:_wsRoot];

	while (stack.count > 0)
	{
		NppProjTreeNode *n = stack.lastObject;
		[stack removeLastObject];
		if ([n.displayName isEqualToString:name])
			return n;
		for (NppProjTreeNode *c in [n.children reverseObjectEnumerator])
			[stack addObject:c];
	}
	return nil;
}

// The TVN_ENDLABELEDIT hop without the field editor (nil = cancelled).
- (void)commitLabelEdit:(nullable NSString *)newText
{
	[self endLabelEdit:newText cancelled:newText == nil];
}

// TreeView::expand — the public seam of the internal expandItem: (TVM_EXPAND).
- (void)expandNode:(nullable NppProjTreeNode *)node
{
	if (node != nil)
		[self expandItem:node];
}

// setWorkSpaceFilePath / getWorkSpaceFilePath (ProjectPanel.h:91-96). The
// dispatcher stores the persisted path BEFORE -initPanel (the reference's
// launch order: new, init, setWorkSpaceFilePath, create).
- (void)setWorkSpaceFilePath:(const wchar_t *)projectFileName
{
	_workSpaceFilePath = projectFileName;
}

- (const wchar_t *)getWorkSpaceFilePath { return _workSpaceFilePath.c_str(); }

- (void)dealloc
{
	// The panel's own dialog / menu handles have no counterpart (ARC), and the
	// tree's payload strings live inside the nodes.
	[self endLabelEdit:nil cancelled:YES];
}

@end
