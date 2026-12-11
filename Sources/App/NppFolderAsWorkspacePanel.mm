// NppFolderAsWorkspacePanel.mm — see NppFolderAsWorkspacePanel.h. Every routine
// carries its Windows anchor: fileBrowser.cpp line numbers, plus
// WinControls/TreeView/TreeView.cpp for the operations the reference delegates
// to the common control.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppFolderAsWorkspacePanel.h"

#import <Cocoa/Cocoa.h>
#import "NppDarkModeSupport.h"   // nppTreeViewImage (Phase 55)

#import <QuartzCore/QuartzCore.h>  // CATransaction flush (menu tracking is modal)
#include <dirent.h>
#include <limits.h>          // PATH_MAX (the watcher's realpath comparison)
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <functional>
#include <string>
#include <vector>

#include "Buffer.h"             // Buffer / FileManager (getCurrentBuffer target)
#include "NppCommon.h"          // string2wstring / wstring2string / pathAppend / matchInList
#include "NppDocking.h"         // DWS_* flags
#include "NppFileStatus.h"      // nppDoesFileExist / nppDoesDirectoryExist
#include "Parameters.h"         // NppParameters + NppGUI
#include "menuCmdID.h"          // IDM_VIEW_FILEBROWSER

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppEditorView.h"
#import "NppFindDialog.h"
#import "NppViewManager.h"

// TreeView.cpp:47-58 + NppConstants.h:411 — the control is created with
// WS_BORDER and TVS_LINESATROOT|HASLINES|HASBUTTONS|SHOWSELALWAYS, and every
// row is g_treeviewIcoSize + g_treeviewItemPadding * 2 tall (16 + 1 + 1).
// The Win32 indent unit of a lined tree view is 19px.
static const CGFloat kFavIconSize  = 16;
static const CGFloat kFavRowHeight = 18;
static const CGFloat kFavIndent    = 19;

// fileBrowser.cpp:164 (iconSize 16), :291 (extraValue = scale(4), the 4pt gap
// between the toolbar band and the tree) and :296 (the tree's top = band bottom
// + the gap). The band's own height is the toolbar control's intrinsic height
// for 16pt flat buttons, measured off the Windows reference at 100% scaling
// (the same value the Function List band uses).
static const CGFloat kFavToolbarHeight = 24;
static const CGFloat kFavTreeGap       = 4;
static const CGFloat kFavButtonPitch   = 22.5;

// DockingDlgInterface's dialog background: the COLOR_3DFACE dialog grey the
// toolbar band shows through TBSTYLE_TRANSPARENT (fileBrowser.cpp:157).
static NSColor *NppFavDialogFaceColor(void)
{
	return [NSColor colorWithSRGBRed:240 / 255.0 green:240 / 255.0 blue:240 / 255.0 alpha:1];
}

static NSColor *NppFavColorFrom(COLORREF c)
{
	// COLORREF is 0x00BBGGRR (NppColors.h), so the low byte is red — the same
	// decode the Function List panel uses (NppFunctionListPanel.mm:68).
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1];
}

static NSString *NppFavStr(const std::wstring &w)
{
	return [NSString stringWithUTF8String:wstring2string(w).c_str() ?: ""];
}

static std::wstring NppFavW(NSString *s)
{
	return s == nil ? std::wstring() : string2wstring(std::string(s.UTF8String ?: ""));
}

// fileBrowser.cpp:95-109 — split. The Windows path separator is '\\'; the port
// works on '/' (Tier-2, docs/PLATFORM_MAPPING.md: POSIX paths), so every
// separator the reference passes as '\\' is '/' here. The trailing-empty
// element the reference's loop appends (it scans len + 1 and stops on '\0') is
// reproduced verbatim.
static std::vector<std::wstring> nppFavSplit(const std::wstring &s, wchar_t sep)
{
	std::vector<std::wstring> parts;
	const size_t len = s.length();
	size_t begin = 0;
	for (size_t i = 0; i < len + 1; ++i)
	{
		if (s[i] == sep || s[i] == L'\0')
		{
			parts.push_back(s.substr(begin, i - begin));
			begin = i + 1;
		}
	}
	return parts;
}

// fileBrowser.cpp:111-129 isRelatedRootFolder — verbatim ('/' separator).
static bool nppIsRelatedRootFolder(const std::wstring &relatedRoot, const std::wstring &subFolder)
{
	if (relatedRoot.empty())
		return false;
	if (subFolder.empty())
		return false;

	size_t pos = subFolder.find(relatedRoot);
	if (pos != 0)   // pos == 0 is the necessary condition, but not enough
		return false;

	std::vector<std::wstring> relatedRootArray = nppFavSplit(relatedRoot, L'/');
	std::vector<std::wstring> subFolderArray = nppFavSplit(subFolder, L'/');

	size_t index2Compare = relatedRootArray.size() - 1;

	return relatedRootArray[index2Compare] == subFolderArray[index2Compare];
}

// lstrcmpi (fileBrowser.cpp:1656) — a case-insensitive ordinal compare. The
// port folds both sides with towlower before a code-unit compare, the same
// mapping the Function List sort uses (NppCommon stringToUpper's idiom).
static int nppLstrcmpi(const std::wstring &a, const std::wstring &b)
{
	const size_t n = std::min(a.size(), b.size());
	for (size_t i = 0; i < n; ++i)
	{
		wchar_t ca = a[i], cb = b[i];
		if (ca >= L'A' && ca <= L'Z') ca += 32;
		if (cb >= L'A' && cb <= L'Z') cb += 32;
		if (ca != cb)
			return ca < cb ? -1 : 1;
	}
	if (a.size() == b.size())
		return 0;
	return a.size() < b.size() ? -1 : 1;
}

// FSEvents reports resolved paths — a watch on /var/folders/… answers with
// /private/var/folders/… (the same rule that makes /tmp a symlink). Both sides
// of the root comparison go through realpath() so the relative part is computed
// from the same spelling; a path the file system no longer reports (the deleted
// half of a rename) resolves through its parent instead, and a total miss falls
// back to the reported text.
static std::wstring nppFavResolved(const std::wstring &path)
{
	const std::string u8 = wstring2string(path);
	char buf[PATH_MAX];
	if (::realpath(u8.c_str(), buf) != nullptr)
		return string2wstring(std::string(buf));

	const std::wstring parent = path.substr(0, path.find_last_of(L'/'));
	const std::wstring leaf = path.substr(path.find_last_of(L'/') + 1);
	char parentBuf[PATH_MAX];
	if (!parent.empty() && ::realpath(wstring2string(parent).c_str(), parentBuf) != nullptr)
		return string2wstring(std::string(parentBuf)) + L"/" + leaf;
	return path;
}

// doesPathExist (Common.cpp:2256) minus the network-timeout thread (Tier-4,
// the same mapping the dispatcher's nppDoesPathExist uses, NppCommandDispatch-
// er.mm:10712): a plain stat() on the path.
static bool nppFavDoesPathExist(const std::wstring &path)
{
	if (path.empty())
		return false;
	struct stat st{};
	return ::stat(wstring2string(path).c_str(), &st) == 0;
}

// fileBrowser.cpp:130-147 — the 5-icon tree image list. The reference ships a
// standard / dark / light triplet (setTVImageList's stdIds/darkIds/lightIds)
// and TreeView::getImageIds (TreeView.cpp:379-407) picks by the active
// tree-view style; nppTreeViewImage() is that chooser (Phase 55).
static NSArray<NSString *> *NppFavTreeImageNames(void)
{
	return @[ @"fav-root-open", @"fav-root-close",
	          @"fav-folder-open", @"fav-folder-close", @"fav-file" ];
}

#pragma mark - The model (fileBrowser.h:48-88 FileInfo / FolderInfo)

// The transient structure getDirectoryStructure builds, then
// createFolderItemsFromDirStruct walks into tree nodes. Kept as plain C++ so
// the recursion reads like the reference.
struct FavFileInfo
{
	std::wstring _name;
	explicit FavFileInfo(const std::wstring &name) : _name(name) {}
};

struct FavFolderInfo
{
	std::vector<FavFolderInfo> _subFolders;
	std::vector<FavFileInfo>   _files;
	std::wstring _name;
	FavFolderInfo *_parent = nullptr;
	std::wstring _rootPath;   // set only for the root; empty for a normal folder

	FavFolderInfo(const std::wstring &name, FavFolderInfo *parent) : _name(name), _parent(parent) {}
	void setRootPath(const std::wstring &rp) { _rootPath = rp; }
	void addFile(const std::wstring &fn) { _files.push_back(FavFileInfo(fn)); }
	void addSubFolder(FavFolderInfo sub) { _subFolders.push_back(sub); }
};

// fileBrowser.h:194-200 — FileBrowser::FilesToChange, the watcher-change group
// getFilesFromParam builds. Kept at file scope so the group/apply members can
// pass it by reference.
struct NppFavFilesToChange
{
	std::wstring _commonPath;   // rootPath + _linarWithoutLastPathElement
	std::wstring _rootPath;
	std::vector<std::wstring> _linarWithoutLastPathElement;
	std::vector<std::wstring> _files;   // file/folder names
};

#pragma mark - Widgets

// The flat toolbar button (BTNS_BUTTON inside the TBSTYLE_FLAT|TBSTYLE_TRANS-
// PARENT toolbar, fileBrowser.cpp:157). At rest it draws nothing; hover and
// pressed get the themed BUTTON fills, the same palette the Function List band
// uses (NppFunctionListPanel.mm:197).
@interface NppFavBarButton : NSButton
@end

@implementation NppFavBarButton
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

- (void)drawRect:(NSRect)dirtyRect
{
	if (_hot || _pressed)
	{
		const BOOL down = _pressed;
		const NSRect r = NSInsetRect(self.bounds, 0.5, 0.5);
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

// The tree view. Key handling is the TVN_KEYDOWN branch of notified()
// (fileBrowser.cpp:677-716) and the context menu is WM_CONTEXTMENU (:304-307 →
// showContextMenu :799-818), both of which the panel owns; the subclass only
// offers the hooks.
@protocol NppFavTreeMenuOwner <NSObject>
// The menu showContextMenu picks for the row's node type (after selecting the
// row, the reference's TreeView_SelectItem at :802). -1 is the empty-space
// row (the global menu).
- (nullable NSMenu *)favMenuForRow:(NSInteger)row;
@end

@interface NppFavOutlineView : NSOutlineView
@property (nonatomic, copy, nullable) BOOL (^keyHandler)(NSEvent *event);
@property (nonatomic, weak, nullable) id<NppFavTreeMenuOwner> menuOwner;
@end

@implementation NppFavOutlineView

- (void)keyDown:(NSEvent *)event
{
	if (self.keyHandler != nil && self.keyHandler(event))
		return;                 // the reference's DWLP_MSGRESULT 1 (no beep)
	[super keyDown:event];
}

// Tier-3: AppKit asks the view for the menu on right-click / Control-click and
// places it at the cursor — the native shape of TrackPopupMenu's screen rect.
- (NSMenu *)menuForEvent:(NSEvent *)event
{
	if (self.menuOwner == nil)
		return nil;
	const NSInteger row = [self rowAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
	return [self.menuOwner favMenuForRow:row];
}

@end

// IDD_FILEBROWSER's client area. Flipped so the WM_SIZE arithmetic of
// fileBrowser.cpp:287-302 reads the same way as the Windows code.
@protocol NppFavLayoutOwner <NSObject>
- (void)layoutPanelContent:(NSView *)content;
@end

@interface NppFavPanelContentView : NSView
@property (nonatomic, weak) id<NppFavLayoutOwner> layoutOwner;
@end

@implementation NppFavPanelContentView

- (BOOL)isFlipped { return YES; }

- (void)drawRect:(NSRect)dirtyRect
{
	// The dialog background behind the tree gap (:157 TBSTYLE_TRANSPARENT
	// leaves the band transparent over this grey).
	[NppFavDialogFaceColor() setFill];
	NSRectFill(self.bounds);
}

- (void)layout
{
	[super layout];
	[self.layoutOwner layoutPanelContent:self];
}

@end

#pragma mark - NppFavTreeNode

@implementation NppFavTreeNode

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_displayName = @"";
		_children = [NSMutableArray array];
	}
	return self;
}

- (NppFavTreeNode *)childFrom
{
	return _children.count > 0 ? _children.firstObject : nil;
}

- (NppFavTreeNode *)nextSibling
{
	// TreeView_GetNextSibling — for a visible root the chain runs over the
	// hidden root's children (TVI_ROOT), while its _parent stays nil exactly
	// like TreeView_GetParent's NULL for a root-level item.
	NSMutableArray<NppFavTreeNode *> *siblings = _parent != nil ? _parent.children : _ownerRoot.children;
	if (siblings == nil)
		return nil;
	const NSUInteger i = [siblings indexOfObjectIdenticalTo:self];
	if (i == NSNotFound || i + 1 >= siblings.count)
		return nil;
	return siblings[i + 1];
}

@end

#pragma mark - NppFolderUpdater (fileBrowser.h:94-111 FolderUpdater)

// Tier-2: the Windows FolderUpdater thread runs a CReadDirectoryChanges
// completion port over the root (recursive, FILE_NOTIFY_CHANGE_CREATION|
// DIR_NAME|FILE_NAME) and SendMessage's FB_ADDFILE/FB_RMFILE/FB_RNFILE batches
// back to the panel. The native equivalent is one recursive FSEventStream per
// root; every changed absolute path is folded into the reference's
// "root//relpath" composite (the separator ReadDirectoryChanges leaves between
// the watched root and the relative path) and handed to the panel on the main
// queue, where the verbatim getFilesFromParam + addToTree/deleteFromTree run.
//
// FSEvents coalesces and reports only the changed path, never an old/new
// rename pair, so a change is applied as remove-then-add on that path: the
// reference's own guards make that equivalent — deleteFromTree drops the node
// only when the disk path is gone (fileBrowser.cpp:1451-1456), and addToTree
// adds it only when the disk path exists and the node is absent
// (:1312-1329). A rename therefore removes the vanished old name and adds the
// new one on the next runloop pass, matching the reference's paired
// FB_RNFILE outcome.
// The FSEvents trampoline (defined below, with the __bridge bridge back to the
// updater). Declared here so -startWatcher can name it.
static void NppFavFsCallback(ConstFSEventStreamRef streamRef, void *info, size_t numEvents,
                             void *eventPaths, const FSEventStreamEventFlags eventFlags[],
                             const FSEventStreamEventId eventIds[]);

@implementation NppFolderUpdater
{
	std::wstring _rootPath;
	__weak NppFolderAsWorkspacePanel *_panel;
	FSEventStreamRef _stream;
}

- (instancetype)initWithRootPath:(const std::wstring &)rootPath
                           panel:(NppFolderAsWorkspacePanel *)panel
{
	self = [super init];
	if (self)
	{
		_rootPath = rootPath;
		_panel = panel;
	}
	return self;
}

- (std::wstring)rootPath { return _rootPath; }

- (void)startWatcher
{
	if (_stream != nullptr)
		return;

	const std::string rootU8 = wstring2string(_rootPath);
	CFStringRef root = CFStringCreateWithCString(nullptr, rootU8.c_str(), kCFStringEncodingUTF8);
	const void *paths[] = { root };

	CFArrayRef pathsToWatch = CFArrayCreate(nullptr, paths, 1, &kCFTypeArrayCallBacks);
	CFRelease(root);

	// kFSEventStreamCreateFlagFileEvents reports files (not just enclosing
	// directories); kFSEventStreamCreateFlagNoDefer fires promptly. Recursive
	// watching is FSEvents' default for a directory path.
	FSEventStreamContext ctx = { 0, (__bridge void *)self, nullptr, nullptr, nullptr };
	_stream = FSEventStreamCreate(nullptr, &NppFavFsCallback, &ctx, pathsToWatch,
	                              kFSEventStreamEventIdSinceNow, 0.5,
	                              kFSEventStreamCreateFlagFileEvents);
	CFRelease(pathsToWatch);

	if (_stream == nullptr)
		return;

	FSEventStreamSetDispatchQueue(_stream, dispatch_get_main_queue());
	FSEventStreamStart(_stream);
}

- (void)stopWatcher
{
	if (_stream == nullptr)
		return;
	FSEventStreamStop(_stream);
	FSEventStreamInvalidate(_stream);
	FSEventStreamRelease(_stream);
	_stream = nullptr;
}

- (void)handlePaths:(const std::vector<std::wstring> &)changedPaths
{
	NppFolderAsWorkspacePanel *panel = _panel;
	if (panel == nil)
		return;
	// The panel folds the absolute paths into the "root//relpath" composites and
	// runs the reference's FB_ADDFILE/FB_RMFILE passes.
	[panel applyWatcherRoot:_rootPath paths:changedPaths];
}

@end

static void NppFavFsCallback(ConstFSEventStreamRef streamRef, void *info, size_t numEvents,
                             void *eventPaths, const FSEventStreamEventFlags eventFlags[],
                             const FSEventStreamEventId eventIds[])
{
	(void)streamRef; (void)eventFlags; (void)eventIds;
	NppFolderUpdater *updater = (__bridge NppFolderUpdater *)info;
	if (updater == nil)
		return;

	char **paths = reinterpret_cast<char **>(eventPaths);
	std::vector<std::wstring> changed;
	changed.reserve(numEvents);
	for (size_t i = 0; i < numEvents; ++i)
		changed.push_back(string2wstring(std::string(paths[i])));
	[updater handlePaths:changed];
}

#pragma mark - The panel

@interface NppFolderAsWorkspacePanel () <NSOutlineViewDataSource, NSOutlineViewDelegate,
                                         NppFavLayoutOwner, NppFavTreeMenuOwner>
@property (nonatomic, strong) NppFavPanelContentView *content;
@property (nonatomic, strong) NSView *toolbarBand;
@property (nonatomic, strong) NppFavBarButton *locateButton;
@property (nonatomic, strong) NppFavBarButton *foldButton;
@property (nonatomic, strong) NppFavBarButton *expandButton;
@property (nonatomic, strong) NSScrollView *mainScroll;
@property (nonatomic, strong) NppFavOutlineView *treeView;   // _treeView
@property (nonatomic, strong, nullable) NppFavTreeNode *favRoot;   // the synthetic root
@property (nonatomic, strong) NSArray<NSImage *> *treeImages;       // the image list
@property (nonatomic, strong, nullable) NSMenu *globalMenu;         // _hGlobalMenu
@property (nonatomic, strong, nullable) NSMenu *rootMenu;           // _hRootMenu
@property (nonatomic, strong, nullable) NSMenu *folderMenu;         // _hFolderMenu
@property (nonatomic, strong, nullable) NSMenu *fileMenu;           // _hFileMenu
@property (nonatomic) COLORREF bgColor;
@property (nonatomic) COLORREF fgColor;

// The tree-node model helpers (declared so earlier members call them).
- (void)buildInterface;
- (void)initPopupMenus;
- (NppFavBarButton *)makeBarButton:(NSString *)imageName action:(SEL)action toolTip:(NSString *)tip;
- (NppFavOutlineView *)makeTreeView:(NSScrollView **)outScroll;

// TreeView item ops (the TreeView wrapper).
- (NppFavTreeNode *)addItem:(NSString *)itemName
                  toParent:(nullable NppFavTreeNode *)parent
                 imageIndex:(NSInteger)iImage
                   rootPath:(const std::wstring &)rootPath
                      label:(const std::wstring &)label
                   isFolder:(BOOL)isFolder;
- (void)removeItem:(NppFavTreeNode *)item;
- (void)expandItem:(NppFavTreeNode *)item;
- (void)foldItem:(NppFavTreeNode *)item;
- (void)toggleExpandCollapse:(NppFavTreeNode *)item;
- (void)selectItem:(nullable NppFavTreeNode *)item;
- (nullable NppFavTreeNode *)getRoot;             // TreeView::getRoot (first visible root)
- (void)customSorting:(nullable NppFavTreeNode *)node recursive:(BOOL)isRecursive;
- (void)refreshOutline;
- (void)reexpand:(nullable NppFavTreeNode *)node;

// The build + watcher structure ops.
- (void)getDirectoryStructure:(const std::wstring &)dir
                     patterns:(const std::vector<std::wstring> &)patterns
               folderStructure:(FavFolderInfo &)directoryStructure
                    isRecursive:(BOOL)isRecursive
                   isInHiddenDir:(BOOL)isInHiddenDir;
- (NppFavTreeNode *)createFolderItemsFromDirStruct:(nullable NppFavTreeNode *)hParentItem
                                    folderStructure:(const FavFolderInfo &)directoryStructure;
- (nullable NppFavTreeNode *)getRootFromFullPath:(const std::wstring &)rootPath;
- (nullable NppFavTreeNode *)findChildNodeFromName:(NppFavTreeNode *)parent label:(const std::wstring &)label;
- (nullable NppFavTreeNode *)findInTree:(const std::wstring &)rootPath
                                   node:(nullable NppFavTreeNode *)node
                         linarPathArray:(std::vector<std::wstring>)linarPathArray;

// The popup-menu actions.
- (void)openSelectFile;
- (nullable NSMenu *)menuForNode:(nullable NppFavTreeNode *)node;
- (void)menuCmd:(id)sender;
@end

@implementation NppFolderAsWorkspacePanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;                 // DockingDlgInterface.h:117 (the class
		                                // default; the dispatcher creates the
		                                // panel lazily, which is the reference's
		                                // null _pFileBrowser check)
		_sortingDataCount = 0;
		_favRoot = [[NppFavTreeNode alloc] init];   // the synthetic root that
		                                // owns the visible roots (the multi-root
		                                // outline's hidden item)
		_bgColor = 0x00FFFFFF;          // launchFileBrowser :7797-7798 feeds the
		_fgColor = 0x00000000;          // editor's default colours on first show
		[self buildInterface];          // WM_INITDIALOG (:153-250)
		[self initPopupMenus];          // initPopupMenus (:408-456)
	}
	return self;
}

- (void)dealloc
{
	// fileBrowser.cpp:72-93 ~FileBrowser — stop every watcher. The port's
	// nodes are ARC-owned, so the _sortingDataArray delete loop has no
	// counterpart (Tier-3: no manual sort-payload heap).
	for (NppFolderUpdater *f : _folderUpdaters)
		[f stopWatcher];
	_folderUpdaters.clear();
}

// WM_INITDIALOG (:153-250) — the toolbar band (Locate / Fold all / Unfold all)
// over the tree view, then the image list (:229 setTVImageList).
- (void)buildInterface
{
	_content = [[NppFavPanelContentView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];
	_content.layoutOwner = self;

	// The toolbar control (:157-224).
	_toolbarBand = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, kFavToolbarHeight)];
	_toolbarBand.wantsLayer = YES;
	_toolbarBand.layer.backgroundColor = NppFavDialogFaceColor().CGColor;
	[_content addSubview:_toolbarBand];

	// The three buttons (:195-211): Locate current file / Fold all / Unfold
	// all, with the FolderAsWorkspace tooltip strings (:215-217).
	_locateButton = [self makeBarButton:@"fav-locate" action:@selector(locateButtonClicked:)
	                          toolTip:@"Locate current file"];
	_foldButton = [self makeBarButton:@"fav-fold-all" action:@selector(foldButtonClicked:)
	                          toolTip:@"Fold all"];
	_expandButton = [self makeBarButton:@"fav-expand-all" action:@selector(expandButtonClicked:)
	                            toolTip:@"Unfold all"];
	[_toolbarBand addSubview:_locateButton];
	[_toolbarBand addSubview:_foldButton];
	[_toolbarBand addSubview:_expandButton];

	NSScrollView *scroll = nil;
	_treeView = [self makeTreeView:&scroll];
	_mainScroll = scroll;
	[_content addSubview:scroll];

	[self setTVImageList];              // :229 — the tree gets the image list
	[_content layoutSubtreeIfNeeded];
}

- (NppFavBarButton *)makeBarButton:(NSString *)imageName
                            action:(SEL)action
                           toolTip:(NSString *)tip
{
	NppFavBarButton *b = [[NppFavBarButton alloc]
		initWithFrame:NSMakeRect(0, (kFavToolbarHeight - kFavIconSize) / 2.0,
		                         kFavIconSize + 6, kFavIconSize)];
	// _iconListVector.at(NppDarkMode::isEnabled() ? 1 : 0) — the panel toolbar's
	// two-entry set (functionListPanel.cpp:919). nppPanelToolbarArt() is that
	// choice (Phase 55).
	b.image = [NSImage imageNamed:nppPanelToolbarArt(imageName)];
	b.imageScaling = NSImageScaleNone;
	b.target = self;
	b.action = action;
	b.toolTip = tip;                    // TTN_GETDISPINFO (:575-592)
	return b;
}

// TreeView::init (:37-69) — the bordered, scrollable tree with 16px images on
// 18pt rows. Tier-3: NSOutlineView draws the modern disclosure triangle in
// place of the Win32 +/- boxes and has no TVS_HASLINES connector lines.
- (NppFavOutlineView *)makeTreeView:(NSScrollView **)outScroll
{
	NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 300)];
	scroll.hasVerticalScroller = YES;
	scroll.hasHorizontalScroller = YES;
	scroll.borderType = NSBezelBorder;    // WS_BORDER (TreeView.cpp:47-58)
	scroll.autohidesScrollers = YES;

	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"fileBrowser"];
	col.resizingMask = NSTableColumnUserResizingMask;
	col.minWidth = 40;

	NppFavOutlineView *ov = [[NppFavOutlineView alloc] initWithFrame:scroll.bounds];
	ov.headerView = nil;
	ov.rowSizeStyle = NSTableViewRowSizeStyleCustom;
	ov.rowHeight = kFavRowHeight;
	ov.intercellSpacing = NSMakeSize(0, 0);
	ov.indentationPerLevel = kFavIndent;
	ov.dataSource = self;
	ov.delegate = self;
	ov.allowsMultipleSelection = NO;
	ov.allowsEmptySelection = YES;
	ov.gridStyleMask = NSTableViewGridNone;
	ov.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;  // TVS_SHOWSELALWAYS
	ov.focusRingType = NSFocusRingTypeNone;
	ov.autoresizesOutlineColumn = NO;
	ov.backgroundColor = NppFavColorFrom(_bgColor);
	[ov addTableColumn:col];
	ov.outlineTableColumn = col;
	ov.target = self;
	ov.doubleAction = @selector(treeDoubleClicked:);   // NM_DBLCLK (:603-607)

	// TVN_KEYDOWN (:677-716) + WM_CONTEXTMENU (:304-307).
	__weak NppFolderAsWorkspacePanel *self_ = self;
	__weak NppFavOutlineView *weakOv = ov;
	ov.keyHandler = ^BOOL(NSEvent *event) {
		return [self_ handleTreeKey:event forOutline:weakOv];
	};
	ov.menuOwner = self;

	scroll.documentView = ov;
	*outScroll = scroll;
	return ov;
}

// WM_SIZE (:287-302) — the band spans the width, the tree fills the rect below
// it (band bottom + 4pt).
- (void)layoutPanelContent:(NSView *)content
{
	const CGFloat width = content.bounds.size.width;
	const CGFloat height = content.bounds.size.height;

	_toolbarBand.frame = NSMakeRect(0, 0, width, kFavToolbarHeight);

	NSUInteger i = 0;
	for (NppFavBarButton *b in @[ _locateButton, _foldButton, _expandButton ])
	{
		b.frame = NSMakeRect(2 + i * kFavButtonPitch,
		                     (kFavToolbarHeight - kFavIconSize) / 2.0,
		                     kFavIconSize + 6, kFavIconSize);
		++i;
	}

	const CGFloat treeHeight = MAX(0.0, height - kFavToolbarHeight - kFavTreeGap);
	_mainScroll.frame = NSMakeRect(0, kFavToolbarHeight + kFavTreeGap, width, treeHeight);
}

- (void)initPanel
{
	// The dispatcher's launch step (the reference's init() call between the
	// new and the docking registration). The interface is built in -init, so
	// this only stands in for that hop; there is no separate dialog to create.
}

#pragma mark - NppDockablePanel (launchFileBrowser, Notepad_plus.cpp:7758-7830)

- (NSView *)panelContentView  { return _content; }
- (NSString *)panelName { return FB_PANELTITLE; }       // FB_PANELTITLE (:30) / PanelTitle
- (NSInteger)panelDlgID { return IDM_VIEW_FILEBROWSER; } // data.dlgID (:7782)
- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSUInteger)panelUMask
{
	// data.uMask (:7773) — the LEFT container, a tab icon and the panel's own
	// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag; the port
	// resolves it with the appearance switch — the palette drives the dock
	// caption and the panel chrome globally, so no per-panel state is needed).
	return DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

- (NSImage *)panelIcon { return nppPanelIcon(@"fav-panel"); }   // IDR_FILEBROWSER_ICO*

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window (an arbitrary
	// per-dialog size, DockingManager.cpp:590-593). The native equivalent is a
	// modest centred panel, like the other dockable panels here.
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 200, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:571-574) — SendMessage(_hParent, WM_COMMAND, IDM_VIEW_FILEBROWSER).
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_VIEW_FILEBROWSER];
	return YES;
}

#pragma mark - Colours (launchFileBrowser :7796-7800)

- (void)setBackgroundColor:(COLORREF)bgColour
{
	_bgColor = bgColour;
	_treeView.backgroundColor = NppFavColorFrom(bgColour);
}

- (void)setForegroundColor:(COLORREF)fgColour
{
	// NppDarkMode.cpp (TreeView_SetTextColor) — the tree's text follows the
	// editor's default foreground.
	_fgColor = fgColour;
	[_treeView reloadData];
}

// setTVImageList (:131-147) — the std/dark/light open/close-root +
// open/close-folder + file quintuplets through TreeView::getImageIds' chooser.
- (void)setTVImageList
{
	NSMutableArray<NSImage *> *imgs = [NSMutableArray array];
	for (NSString *name in NppFavTreeImageNames())
	{
		NSImage *img = nppTreeViewImage(name);
		[imgs addObject:img ?: [NSImage new]];
	}
	_treeImages = imgs;
}

// NPPM_INTERNAL_REFRESHDARKMODE (:252-267).
- (void)refreshDarkMode
{
	[self setTVImageList];
	[_treeView reloadData];
}

#pragma mark - Tree data source / delegate (multi-root)

// The NSOutlineView carries MULTIPLE roots, so the data source hangs them
// under one synthetic root (_favRoot): item == nil answers the synthetic root,
// whose children are the visible roots. The reference's _treeView.getRoot() /
// getNextSibling walk the visible roots — the synthetic root's children here.
- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(nullable id)item
{
	if (item == nil)
		return _favRoot != nil ? (NSInteger)_favRoot.children.count : 0;
	return [(NppFavTreeNode *)item children].count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(nullable id)item
{
	if (item == nil)
		return _favRoot.children[(NSUInteger)index];
	return [(NppFavTreeNode *)item children][(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item
{
	return [(NppFavTreeNode *)item children].count > 0;
}

- (nullable id)outlineView:(NSOutlineView *)outlineView
    objectForTableColumn:(nullable NSTableColumn *)tableColumn
                    item:(id)item
{
	// The view-based delegate below answers the row.
	return nil;
}

- (NSTableCellView *)outlineView:(NSOutlineView *)outlineView
            viewForTableColumn:(nullable NSTableColumn *)tableColumn
                          item:(id)item
{
	NppFavTreeNode *node = (NppFavTreeNode *)item;

	NSTableCellView *cell = [outlineView makeViewWithIdentifier:@"favCell" owner:self];
	if (cell == nil)
	{
		cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 200, kFavRowHeight)];
		cell.identifier = @"favCell";

		NSTextField *tf = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 200, kFavRowHeight)];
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

		NSImageView *iv = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, kFavIconSize, kFavIconSize)];
		iv.imageScaling = NSImageScaleNone;
		iv.translatesAutoresizingMaskIntoConstraints = NO;
		cell.imageView = iv;
		[cell addSubview:iv];

		[NSLayoutConstraint activateConstraints:@[
			[iv.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor],
			[iv.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
			[iv.widthAnchor constraintEqualToConstant:kFavIconSize],
			[iv.heightAnchor constraintEqualToConstant:kFavIconSize],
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
	cell.textField.textColor = NppFavColorFrom(_fgColor);

	// TVS_INFOTIP / TVN_GETINFOTIP (:653-671) — the root shows its raw root
	// path, a file its full path, a folder none.
	switch ([self nodeTypeOf:node])
	{
		case browserNodeType_root:
			cell.toolTip = NppFavStr(node.rootPath);
			break;
		case browserNodeType_file:
			cell.toolTip = NppFavStr([self nodePathOf:node]);
			break;
		default:
			cell.toolTip = nil;
			break;
	}
	return cell;
}

// TVN_ITEMEXPANDED (:718-747) — the open/close icon swap, mirrored onto the
// model's expansion so getExpandedPathsFromFaW can read it.
- (void)outlineView:(NSOutlineView *)outlineView didExpandItem:(id)item
{
	NppFavTreeNode *node = (NppFavTreeNode *)item;
	node.isExpanded = YES;
	[self swapExpandImage:node expanded:YES];
}

- (void)outlineView:(NSOutlineView *)outlineView didCollapseItem:(id)item
{
	NppFavTreeNode *node = (NppFavTreeNode *)item;
	node.isExpanded = NO;
	[self swapExpandImage:node expanded:NO];
}

- (void)swapExpandImage:(NppFavTreeNode *)node expanded:(BOOL)expanded
{
	// The reference swaps CLOSE_NODE↔OPEN_NODE for folders and CLOSE_ROOT↔
	// OPEN_ROOT for roots (fileBrowser.cpp:724-745).
	if (node.imageIndex == FAV_INDEX_CLOSE_ROOT || node.imageIndex == FAV_INDEX_OPEN_ROOT)
		node.imageIndex = expanded ? FAV_INDEX_OPEN_ROOT : FAV_INDEX_CLOSE_ROOT;
	else if (node.imageIndex == FAV_INDEX_CLOSE_NODE || node.imageIndex == FAV_INDEX_OPEN_NODE)
		node.imageIndex = expanded ? FAV_INDEX_OPEN_NODE : FAV_INDEX_CLOSE_NODE;
	[_treeView reloadItem:node];
}

#pragma mark - Item operations (the TreeView wrapper)

// TreeView::addItem (:220-242) — TVI_LAST under hParentItem. The synthetic
// root owns the visible roots, so a nil parent means "a visible root" (the
// reference's TVI_ROOT).
- (NppFavTreeNode *)addItem:(NSString *)itemName
                  toParent:(nullable NppFavTreeNode *)parent
                 imageIndex:(NSInteger)iImage
                   rootPath:(const std::wstring &)rootPath
                      label:(const std::wstring &)label
                   isFolder:(BOOL)isFolder
{
	NppFavTreeNode *item = [[NppFavTreeNode alloc] init];
	item.displayName = itemName;
	item.imageIndex = iImage;        // TVIF_IMAGE + TVIF_SELECTEDIMAGE
	item.rootPath = rootPath;        // SortingData4lParam._rootPath
	item.label = label;              // SortingData4lParam._label
	item.isFolder = isFolder;
	item.parent = parent;
	++_sortingDataCount;             // the _sortingDataArray push
	if (parent != nil)
		[parent.children addObject:item];
	else
	{
		item.ownerRoot = _favRoot;   // the hidden root owns the sibling chain
		[_favRoot.children addObject:item];
	}
	return item;
}

// TreeView::removeItem (:243-256) — cleanSubEntries + TVM_DELETEITEM. The
// port's nodes are ARC-owned; dropping the parent's reference frees the
// subtree. The sort-payload count is decremented for every removed node so the
// self-test seam tracks the live count.
- (void)removeItem:(NppFavTreeNode *)item
{
	// cleanSubEntries (TreeView.cpp:247) — the reference deletes the child items
	// bottom-up before the parent; the port mirrors the walk to keep the
	// sort-payload count honest.
	std::function<void(NppFavTreeNode *)> countSubtree = [&](NppFavTreeNode *n) {
		--_sortingDataCount;
		for (NppFavTreeNode *c in n.children)
			countSubtree(c);
	};
	countSubtree(item);

	NppFavTreeNode *parent = item.parent;
	NSMutableArray *siblings = parent != nil ? parent.children : _favRoot.children;
	[siblings removeObjectIdenticalTo:item];
	item.parent = nil;

	[self refreshOutline];
}

// TreeView::expand (:79-81) / fold (:83-85) / toggleExpandCollapse (:98-100).
- (void)expandItem:(NppFavTreeNode *)item
{
	// A leaf never carries the expanded state: TVM_EXPAND leaves TVIS_EXPANDED
	// clear on an item without children, and getExpandedPathsFromFaW reads that
	// state back (fileBrowser.cpp:1585), so the port only folds it onto rows the
	// control can actually expand.
	if (item.children.count == 0)
		return;
	item.isExpanded = YES;
	[_treeView expandItem:item expandChildren:NO];
}

- (void)foldItem:(NppFavTreeNode *)item
{
	item.isExpanded = NO;
	[_treeView collapseItem:item collapseChildren:YES];
}

- (void)toggleExpandCollapse:(NppFavTreeNode *)item
{
	if (item.isExpanded)
		[self foldItem:item];
	else
		[self expandItem:item];
}

// TreeView::selectItem (:63-65) — TreeView_SelectItem selects and scrolls the
// item into view, revealing it first: Windows expands a collapsed ancestor so
// the item becomes visible (that is what makes the Locate button work on a
// folded tree). The port walks the same ancestor chain — NSOutlineView only
// selects rows that exist.
- (void)selectItem:(nullable NppFavTreeNode *)item
{
	if (item == nil)
		return;
	NSMutableArray<NppFavTreeNode *> *chain = [NSMutableArray array];
	for (NppFavTreeNode *p = item.parent; p != nil; p = p.parent)
		[chain insertObject:p atIndex:0];
	for (NppFavTreeNode *p in chain)
		[self expandItem:p];

	const NSInteger row = [_treeView rowForItem:item];
	if (row < 0)
		return;
	[_treeView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[_treeView scrollRowToVisible:row];
}

- (nullable NppFavTreeNode *)selection
{
	return (NppFavTreeNode *)[_treeView itemAtRow:[_treeView selectedRow]];   // TreeView_GetSelection
}

// TreeView::getRoot (:283-289) — the first visible root.
- (nullable NppFavTreeNode *)getRoot
{
	return _favRoot.children.count > 0 ? _favRoot.children.firstObject : nil;
}

// A sort reordered the model's children; reload the rows and re-apply the
// expansion the model still carries (NSOutlineView's rows are rebuilt).
- (void)refreshOutline
{
	// Tier-3: the Win32 control keeps its selection through TVM_EXPAND and the
	// sort re-insert; NSOutlineView's reloadData drops it, so the port carries
	// it across (getSelectedItemPath, the Locate button and the Save Session
	// embed all read it back after a rebuild).
	NppFavTreeNode *selected = [self selection];
	[_treeView reloadData];
	for (NppFavTreeNode *root in _favRoot.children)
		[self reexpand:root];
	if (selected != nil)
	{
		const NSInteger row = [_treeView rowForItem:selected];
		if (row >= 0)
			[_treeView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	}
}

- (void)reexpand:(nullable NppFavTreeNode *)node
{
	if (node == nil)
		return;
	if (node.isExpanded)
		[_treeView expandItem:node expandChildren:NO];
	for (NppFavTreeNode *child in node.children)
		[self reexpand:child];
}

// TreeView::customSorting (:845-858) with categorySortFunc (:1643-1657) —
// folders before files, then lstrcmpi over the label. The reorder runs on the
// model with std::stable_sort (the Win32 control's own sort is unstable and
// treats equal items as "not greater"), then the rows are rebuilt.
- (void)customSorting:(nullable NppFavTreeNode *)node recursive:(BOOL)isRecursive
{
	if (node == nil)
		return;

	NSMutableArray<NppFavTreeNode *> *kids = node.children;
	const NSUInteger n = kids.count;
	if (n >= 2)
	{
		std::vector<NppFavTreeNode *> v;
		v.reserve(n);
		for (NSUInteger i = 0; i < n; ++i)
			v.push_back(kids[i]);
		std::stable_sort(v.begin(), v.end(), [](NppFavTreeNode *a, NppFavTreeNode *b) {
			if (a.isFolder && !b.isFolder)
				return true;     // -1 (folder first)
			if (!a.isFolder && b.isFolder)
				return false;    // +1
			return nppLstrcmpi(a.label, b.label) < 0;
		});
		[kids removeAllObjects];
		for (NSUInteger i = 0; i < n; ++i)
			[kids addObject:v[i]];
	}

	if (isRecursive)
		for (NppFavTreeNode *child in node.children)
			[self customSorting:child recursive:isRecursive];
}

#pragma mark - Structure ops (fileBrowser.cpp)

// getDirectoryStructure (:1001-1053) — the recursive "*.*" scan. Tier-2: the
// Win32 FindFirstFile reparse-point / hidden-directory tests map to the POSIX
// lstat: a symlink (S_ISLNK) is the reparse point, and a directory whose name
// starts with '.' is the hidden directory (the macOS hidden-file convention —
// the port never sets FILE_ATTRIBUTE_HIDDEN, so the dot prefix is the only
// hidden signal, and the reference's isInHiddenDir is always false because the
// top-level flag never flips).
- (void)getDirectoryStructure:(const std::wstring &)dir
                     patterns:(const std::vector<std::wstring> &)patterns
               folderStructure:(FavFolderInfo &)directoryStructure
                    isRecursive:(BOOL)isRecursive
                   isInHiddenDir:(BOOL)isInHiddenDir
{
	if (directoryStructure._parent == nullptr)   // Root!
		directoryStructure.setRootPath(dir);

	const std::string dirU8 = wstring2string(dir);
	DIR *d = ::opendir(dirU8.c_str());
	if (d == nullptr)
		return;

	const bool allowSymlink = NppParameters::getInstance().getNppGUI()._isFawSymlinkAllowed;

	while (dirent *ent = ::readdir(d))
	{
		const std::string name = ent->d_name;
		if (name == "." || name == "..")
			continue;

		const std::wstring wname = string2wstring(name);
		const std::wstring childPath = dir + L"/" + wname;
		const std::string childU8 = wstring2string(childPath);

		struct stat lst{};
		if (::lstat(childU8.c_str(), &lst) != 0)
			continue;

		// fileBrowser.cpp:1017 — ignore symlinks/junctions unless allowed.
		if (S_ISLNK(lst.st_mode) && !allowSymlink)
			continue;

		// The reference reads FILE_ATTRIBUTE_DIRECTORY off the find-data record,
		// which follows the reparse point — a link to a directory is a directory
		// row there. The port resolves the target with stat() for the same
		// reading; a dangling link stays a file row (its find-data carries no
		// directory attribute either).
		bool isDir = S_ISDIR(lst.st_mode);
		if (S_ISLNK(lst.st_mode))
		{
			struct stat resolved{};
			isDir = (::stat(childU8.c_str(), &resolved) == 0 && S_ISDIR(resolved.st_mode));
		}

		if (isDir)
		{
			// :1022 — skip hidden directories (the dot-name convention).
			const bool hidden = !wname.empty() && wname[0] == L'.';
			if (!isInHiddenDir && hidden)
			{
				// do nothing
			}
			else if (isRecursive)
			{
				FavFolderInfo sub(wname, &directoryStructure);
				[self getDirectoryStructure:childPath patterns:patterns
				             folderStructure:sub isRecursive:isRecursive isInHiddenDir:isInHiddenDir];
				directoryStructure.addSubFolder(sub);
			}
		}
		else
		{
			if (matchInList(wname.c_str(), patterns))
				directoryStructure.addFile(wname);
		}
	}
	::closedir(d);
}

// createFolderItemsFromDirStruct (:1130-1170) — the root node takes the close-
// root icon + the full root path in its payload; folders take close-node,
// files the leaf icon; every node is created folded.
- (NppFavTreeNode *)createFolderItemsFromDirStruct:(nullable NppFavTreeNode *)hParentItem
                                    folderStructure:(const FavFolderInfo &)directoryStructure
{
	NppFavTreeNode *hFolderItem = nil;
	if (directoryStructure._parent == nullptr && hParentItem == nullptr)
	{
		std::wstring rootPath = directoryStructure._rootPath;
		if (!rootPath.empty() && rootPath.back() == L'/')
			rootPath.pop_back();

		hFolderItem = [self addItem:NppFavStr(directoryStructure._name)
		                  toParent:nil
		                 imageIndex:FAV_INDEX_CLOSE_ROOT
		                   rootPath:rootPath
		                      label:L""
		                   isFolder:YES];
	}
	else
	{
		hFolderItem = [self addItem:NppFavStr(directoryStructure._name)
		                  toParent:hParentItem
		                 imageIndex:FAV_INDEX_CLOSE_NODE
		                   rootPath:L""
		                      label:directoryStructure._name
		                   isFolder:YES];
	}

	for (const FavFolderInfo &folder : directoryStructure._subFolders)
		[self createFolderItemsFromDirStruct:hFolderItem folderStructure:folder];

	for (const FavFileInfo &file : directoryStructure._files)
		[self addItem:NppFavStr(file._name)
		              toParent:hFolderItem
		             imageIndex:FAV_INDEX_LEAF
		               rootPath:L""
		                  label:file._name
		               isFolder:NO];

	// :1167 _treeView.fold(hParentItem) — the new subtree is created folded.
	// (The root has no parent; the synthetic root is never a real node.)
	if (hParentItem != nil)
		[self foldItem:hParentItem];

	return hFolderItem;
}

// getRootFromFullPath (:1172-1189) — the visible root whose payload _rootPath
// equals rootPath.
- (nullable NppFavTreeNode *)getRootFromFullPath:(const std::wstring &)rootPath
{
	for (NppFavTreeNode *node = [self getRoot]; node != nil; node = [node nextSibling])
	{
		if (!node.rootPath.empty() && rootPath == node.rootPath)
			return node;
	}
	return nil;
}

// findChildNodeFromName (:1191-1211) — the child whose display text equals
// label (exact compare, verbatim).
- (nullable NppFavTreeNode *)findChildNodeFromName:(NppFavTreeNode *)parent label:(const std::wstring &)label
{
	for (NppFavTreeNode *node = [parent childFrom]; node != nil; node = [node nextSibling])
	{
		if (NppFavStr(label) == node.displayName)
			return node;
	}
	return nil;
}

// findInTree (:1394-1435) — descend the linear path array from the root.
- (nullable NppFavTreeNode *)findInTree:(const std::wstring &)rootPath
                                   node:(nullable NppFavTreeNode *)node
                         linarPathArray:(std::vector<std::wstring>)linarPathArray
{
	if (node == nil)   // it's a root. Search the right root with rootPath
	{
		if ((node = [self getRootFromFullPath:rootPath]) == nullptr)
			return nil;
	}

	if (linarPathArray.empty())   // nothing to search, return node
		return node;
	else if (linarPathArray.size() == 1)
		return [self findChildNodeFromName:node label:linarPathArray[0]];
	else
	{
		for (NppFavTreeNode *child = [node childFrom]; child != nil; child = [child nextSibling])
		{
			if (NppFavStr(linarPathArray[0]) == child.displayName)
			{
				linarPathArray.erase(linarPathArray.begin());
				return [self findInTree:rootPath node:child linarPathArray:linarPathArray];
			}
		}
		return nil;
	}
}

// getNodeType (:758-780) — a file is the leaf image, a root carries a non-empty
// _rootPath, anything else is a folder.
- (NppBrowserNodeType)nodeTypeOf:(NppFavTreeNode *)node
{
	if (node == nil)
		return browserNodeType_folder;
	if (node.imageIndex == FAV_INDEX_LEAF)
		return browserNodeType_file;
	if (!node.rootPath.empty())
		return browserNodeType_root;
	return browserNodeType_folder;
}

// getNodePath (:514-546) — walk up to the root, replacing the root's display
// name with its full _rootPath, joined with '/' (Tier-2: POSIX separator).
- (std::wstring)nodePathOf:(nullable NppFavTreeNode *)node
{
	if (node == nil)
		return std::wstring();

	std::vector<std::wstring> parts;
	NppFavTreeNode *parent = node;
	for (; parent != nil;)
	{
		std::wstring name = NppFavW(parent.displayName);

		NppFavTreeNode *temp = parent.parent;
		if (temp == nil)
			name = parent.rootPath;   // the synthetic root's child = a visible root
		parent = temp;
		parts.push_back(name);
	}

	std::wstring fullPath;
	for (int i = (int)parts.size() - 1; i >= 0; --i)
	{
		fullPath += parts[i];
		if (i != 0)
			fullPath += L"/";
	}
	return fullPath;
}

#pragma mark - addRootFolder (fileBrowser.cpp:1055-1128)

- (void)addRootFolder:(std::wstring)rootFolderPath
{
	[self addRootFolder:rootFolderPath expandedPaths:nullptr];
}

- (void)addRootFolder:(std::wstring)rootFolderPath
      expandedPaths:(nullable std::unordered_set<std::wstring> *)pExpandedPaths
{
	if (!nppDoesDirectoryExist(rootFolderPath.c_str()))
		return;

	// make sure there's no trailing '/' at the end
	if (!rootFolderPath.empty() && rootFolderPath.back() == L'/')
		rootFolderPath = rootFolderPath.substr(0, rootFolderPath.length() - 1);

	// The dedup + sub/super-folder guards over the existing watchers.
	for (NppFolderUpdater *f : _folderUpdaters)
	{
		const std::wstring existing = [f rootPath];
		if (existing == rootFolderPath)
			return;
		else
		{
			if (nppIsRelatedRootFolder(existing, rootFolderPath))
			{
				// The new root is inside an existing one: just select it.
				std::wstring pathSuffix = rootFolderPath.substr(existing.size() + 1,
				                                                 rootFolderPath.size() - existing.size());
				std::vector<std::wstring> linarPathArray = nppFavSplit(pathSuffix, L'/');
				NppFavTreeNode *foundItem = [self findInTree:existing node:nil linarPathArray:linarPathArray];
				if (foundItem != nil)
					[self selectItem:foundItem];
				return;
			}

			if (nppIsRelatedRootFolder(rootFolderPath, existing))
			{
				// The new root is a parent of an existing one: refuse with the
				// FolderAsWorspaceSubfolderExists box (the reference's
				// misspelled key, verbatim). Tier-2: NativeLangSpeaker's
				// messageBox maps to the dispatcher's modal NSAlert.
				[self.dispatcher messageBoxSubfolderExists:rootFolderPath];
				return;
			}
		}
	}

	std::vector<std::wstring> patterns2Match;
	patterns2Match.push_back(L"*.*");

	// PathFindFileName (:1102) — the last path element, the root's display
	// label.
	const std::wstring rootLabel = NppFavW(NppFavStr(rootFolderPath).lastPathComponent);

	FavFolderInfo directoryStructure(rootLabel, nullptr);
	[self getDirectoryStructure:rootFolderPath patterns:patterns2Match
	             folderStructure:directoryStructure isRecursive:true isInHiddenDir:false];

	NppFavTreeNode *hRootItem = [self createFolderItemsFromDirStruct:nil folderStructure:directoryStructure];
	// :1112 the recursive category sort (needed for case-insensitive storages).
	[self customSorting:hRootItem recursive:YES];

	if (pExpandedPaths != nullptr)
		[self applyExpandState:hRootItem expandedPaths:pExpandedPaths];

	// :1126-1127 spawn the watcher for this root.
	NppFolderUpdater *updater = [[NppFolderUpdater alloc] initWithRootPath:rootFolderPath panel:self];
	_folderUpdaters.push_back(updater);
	[updater startWatcher];

	[self refreshOutline];
}

// applyExpandState (:1609-1641) — expand the nodes whose full path is in the
// set, erasing each as it is found so the walk stops early.
- (void)applyExpandState:(NppFavTreeNode *)rootHItem
           expandedPaths:(std::unordered_set<std::wstring> *)pExpandedPaths
{
	if (rootHItem == nil || pExpandedPaths == nullptr || pExpandedPaths->empty())
		return;

	std::function<void(NppFavTreeNode *)> walkAndExpand = [&](NppFavTreeNode *hItem) {
		if (hItem == nil || pExpandedPaths->empty())
			return;
		std::wstring path = [self nodePathOf:hItem];
		auto it = pExpandedPaths->find(path);
		if (it != pExpandedPaths->end())
		{
			[self expandItem:hItem];
			pExpandedPaths->erase(it);
		}
		if (pExpandedPaths->empty())
			return;
		for (NppFavTreeNode *child = [hItem childFrom]; child != nil; child = [child nextSibling])
			walkAndExpand(child);
	};
	walkAndExpand(rootHItem);
}

// getExpandedPathsFromFaW (:1576-1607) — every expanded node's full path.
- (std::vector<std::wstring>)getExpandedPathsFromFaW
{
	std::vector<std::wstring> expandedList;
	std::function<void(NppFavTreeNode *)> walk = [&](NppFavTreeNode *hItem) {
		while (hItem != nil)
		{
			if (hItem.isExpanded)
			{
				std::wstring path = [self nodePathOf:hItem];
				if (!path.empty())
					expandedList.push_back(path);
			}
			if ([hItem childFrom] != nil)
				walk([hItem childFrom]);
			hItem = [hItem nextSibling];
		}
	};
	walk([self getRoot]);
	return expandedList;
}

#pragma mark - Roots / selection / expansion (fileBrowser.cpp)

// getRoots (:1213-1230) — the visible roots' full paths, tree order.
- (std::vector<std::wstring>)getRoots
{
	std::vector<std::wstring> roots;
	for (NppFavTreeNode *node = [self getRoot]; node != nil; node = [node nextSibling])
		roots.push_back(node.rootPath);
	return roots;
}

// getSelectedItemPath (:1232-1241).
- (std::wstring)getSelectedItemPath
{
	std::wstring itemPath;
	NppFavTreeNode *node = [self selection];
	if (node != nil)
		itemPath = [self nodePathOf:node];
	return itemPath;
}

// selectItemFromPath (:458-495) — find the node under the matching root and
// select it (the reference's grabFocus is the panel's, not the tree's, so the
// port selects and reveals without stealing focus here).
- (BOOL)selectItemFromPath:(const std::wstring &)itemPath
{
	if (itemPath.empty())
		return NO;

	const size_t itemPathLen = itemPath.size();

	for (NppFolderUpdater *f : _folderUpdaters)
	{
		const std::wstring rootPath = [f rootPath];
		if (nppIsRelatedRootFolder(rootPath, itemPath))
		{
			const size_t rootPathLen = rootPath.size();
			if (rootPathLen > itemPathLen)   // It should never happen
				return NO;

			std::vector<std::wstring> linarPathArray;
			if (rootPathLen != itemPathLen)
			{
				std::wstring pathSuffix = itemPath.substr(rootPathLen + 1, itemPathLen - rootPathLen);
				linarPathArray = nppFavSplit(pathSuffix, L'/');
			}
			NppFavTreeNode *foundItem = [self findInTree:rootPath node:nil linarPathArray:linarPathArray];
			if (foundItem != nil)
			{
				[self selectItem:foundItem];
				return YES;
			}
		}
	}
	return NO;
}

// deleteAllFromTree (fileBrowser.h:153-155) — the Remove All command.
- (void)deleteAllFromTree
{
	[self popupMenuCmd:kIdmFileBrowserRemoveAllRoots];
}

#pragma mark - Toolbar commands (fileBrowser.cpp:313-329)

// FB_CMD_AIMFILE → selectCurrentEditingFile (:497-504). The reference reads
// NPPM_GETFULLCURRENTPATH; the port reads the active buffer's full path.
- (void)selectCurrentEditingFile
{
	Buffer *buf = [_viewManager.editView getCurrentBuffer];
	const wchar_t *fullPath = buf != nullptr ? buf->getFullPathName() : L"";
	std::wstring currentDocPath = (fullPath != nullptr) ? std::wstring(fullPath) : std::wstring();
	[self selectItemFromPath:currentDocPath];
}

// FB_CMD_FOLDALL → _treeView.foldAll (:319-323). TreeView::foldAll folds every
// root's subtree (TreeView.cpp foldExpandAll).
- (void)foldAll
{
	for (NppFavTreeNode *root in _favRoot.children)
	{
		// foldExpandRecursively folds the children first, then the node; the
		// roots are folded too (the reference's foldAll(null) folds everything).
		for (NppFavTreeNode *child = [root childFrom]; child != nil; child = [child nextSibling])
			[self foldSubtree:child];
		[self foldItem:root];
	}
	[self refreshOutline];
}

- (void)foldSubtree:(NppFavTreeNode *)node
{
	for (NppFavTreeNode *child = [node childFrom]; child != nil; child = [child nextSibling])
		[self foldSubtree:child];
	[self foldItem:node];
}

// FB_CMD_EXPANDALL → _treeView.expandAll (:325-329).
- (void)expandAll
{
	for (NppFavTreeNode *root in _favRoot.children)
		[self expandSubtree:root];
	[self refreshOutline];
}

- (void)expandSubtree:(NppFavTreeNode *)node
{
	[self expandItem:node];
	for (NppFavTreeNode *child = [node childFrom]; child != nil; child = [child nextSibling])
		[self expandSubtree:child];
}

#pragma mark - The popup menu commands (fileBrowser.cpp:820-997)

- (void)popupMenuCmd:(int)cmdID
{
	NppFavTreeNode *selectedNode = [self selection];

	switch (cmdID)
	{
		case kIdmFileBrowserRemoveRootFolder:
		{
			if (selectedNode == nil) return;
			if (selectedNode.parent != nil || selectedNode.rootPath.empty())
				return;   // root only (the reference checks getParent + lParam)

			for (size_t i = 0; i < _folderUpdaters.size(); ++i)
			{
				if ([_folderUpdaters[i] rootPath] == selectedNode.rootPath)
				{
					[_folderUpdaters[i] stopWatcher];
					_folderUpdaters.erase(_folderUpdaters.begin() + i);
					[self removeItem:selectedNode];
					break;
				}
			}
			break;
		}

		case kIdmFileBrowserExplorerHere:
		{
			if (selectedNode == nil) return;
			std::wstring selPath = [self nodePathOf:selectedNode];
			if (nppFavDoesPathExist(selPath))
				[self.dispatcher revealPathInFinder:selPath];
			break;
		}

		case kIdmFileBrowserCmdHere:
		case kIdmFileBrowserPowerShellHere:
		{
			if (selectedNode == nil) return;
			if ([self nodeTypeOf:selectedNode] == browserNodeType_file)
				selectedNode = selectedNode.parent;   // the file's parent directory
			std::wstring path = [self nodePathOf:selectedNode];
			if (nppFavDoesPathExist(path))
			{
				if (cmdID == kIdmFileBrowserCmdHere)
					[self.dispatcher openShellInDirectory:path];
				else
					[self.dispatcher openPowerShellInDirectory:path];
			}
			break;
		}

		case kIdmFileBrowserCopyPath:
		{
			if (selectedNode == nil) return;
			std::wstring path = [self nodePathOf:selectedNode];
			[[NSPasteboard generalPasteboard] clearContents];
			[[NSPasteboard generalPasteboard] setString:NppFavStr(path)
			                                   forType:NSPasteboardTypeString];
			break;
		}

		case kIdmFileBrowserCopyFileName:
		{
			if (selectedNode == nil) return;
			// getNodeName (:548-551) — the display text.
			[[NSPasteboard generalPasteboard] clearContents];
			[[NSPasteboard generalPasteboard] setString:selectedNode.displayName
			                                   forType:NSPasteboardTypeString];
			break;
		}

		case kIdmFileBrowserFindInFiles:
		{
			if (selectedNode == nil) return;
			std::wstring path = [self nodePathOf:selectedNode];
			[self.dispatcher findInFilesInDirectory:path];
			break;
		}

		case kIdmFileBrowserOpenInNpp:
		{
			[self openSelectFile];
			break;
		}

		case kIdmFileBrowserRemoveAllRoots:
		{
			for (int i = (int)_folderUpdaters.size() - 1; i >= 0; --i)
			{
				[_folderUpdaters[i] stopWatcher];
				NppFavTreeNode *root = [self getRootFromFullPath:[_folderUpdaters[i] rootPath]];
				if (root != nil)
					[self removeItem:root];
				_folderUpdaters.erase(_folderUpdaters.begin() + i);
			}
			break;
		}

		case kIdmFileBrowserAddRoot:
		{
			// folderBrowser (fileBrowser.cpp:971 → Common.cpp:226) — the
			// dispatcher's directory chooser (the Tier-3 native panel).
			std::wstring folderPath = [self.dispatcher
				folderBrowserWithTitle:@"Select a folder to add in Folder as Workspace panel"];
			if (!folderPath.empty())
				[self addRootFolder:folderPath];
			break;
		}

		case kIdmFileBrowserShellExecute:
		{
			if (selectedNode == nil) return;
			std::wstring path = [self nodePathOf:selectedNode];
			// ShellExecuteEx "open" (fileBrowser.cpp:986-992) → NSWorkspace
			// openURL (the File > Open Default Viewer Tier-2 mapping).
			if (nppFavDoesPathExist(path))
				[NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:NppFavStr(path)]];
			break;
		}
	}
}

// openSelectFile (:553-566) — the selected node's path, opened in the current
// view when it is a file (a folder/root double-click is the native toggle).
- (void)openSelectFile
{
	NppFavTreeNode *selectedNode = [self selection];
	if (selectedNode == nil)
		return;

	std::wstring path = [self nodePathOf:selectedNode];
	if (!nppDoesFileExist(path.c_str()))
		return;

	[self.dispatcher doOpen:path];
}

#pragma mark - The watcher path (fileBrowser.cpp:345-400 FB_ADDFILE/FB_RMFILE)

// getFilesFromParam (:1243-1298) — group the "root//relpath" composites by
// their common parent directory. The port's separator is "//" (the reference's
// "\\\\"), the path split is '/' (its '\\').
- (std::vector<NppFavFilesToChange>)groupFilesFromComposites:(const std::vector<std::wstring> &)filesToChange
{
	std::vector<NppFavFilesToChange> groupedFiles;
	const std::wstring separator = L"//";
	const size_t separatorLength = separator.length();

	for (size_t i = 0; i < filesToChange.size(); i++)
	{
		const size_t sepPos = filesToChange[i].find(separator);
		if (sepPos == std::wstring::npos)
			continue;

		const std::wstring pathSuffix = filesToChange[i].substr(sepPos + separatorLength);
		std::vector<std::wstring> linarPathArray = nppFavSplit(pathSuffix, L'/');
		if (linarPathArray.empty())
			continue;

		const std::wstring lastElement = linarPathArray.back();
		linarPathArray.pop_back();

		const std::wstring rootPath = filesToChange[i].substr(0, sepPos);

		std::wstring commonPath = rootPath;
		for (const std::wstring &element : linarPathArray)
		{
			commonPath.append(L"/");
			commonPath.append(element);
		}
		commonPath.append(L"/");

		const auto it = std::find_if(groupedFiles.begin(), groupedFiles.end(),
			[&commonPath](const NppFavFilesToChange &group) { return group._commonPath == commonPath; });

		if (it == groupedFiles.end())
		{
			NppFavFilesToChange group;
			group._commonPath = commonPath;
			group._rootPath = rootPath;
			group._linarWithoutLastPathElement = linarPathArray;
			group._files.push_back(lastElement);
			groupedFiles.push_back(group);
		}
		else
		{
			it->_files.push_back(lastElement);
		}
	}
	return groupedFiles;
}

// addToTree (:1300-1375) — add the group's files under the located node, then
// re-sort that node non-recursively.
- (void)addToTreeGroup:(NppFavFilesToChange &)group node:(nullable NppFavTreeNode *)node
{
	if (node == nil)   // it's a root. Search the right root with rootPath
	{
		if ((node = [self getRootFromFullPath:group._rootPath]) == nullptr)
			return;
	}

	if (group._linarWithoutLastPathElement.size() == 0)
	{
		// Items to add should exist on the disk.
		group._files.erase(std::remove_if(group._files.begin(), group._files.end(),
			[&group](const std::wstring &file) {
				return !nppFavDoesPathExist(group._commonPath + file);
			}),
			group._files.end());
		if (group._files.empty())
			return;

		[self removeNamesAlreadyInNode:node labels:group._files];
		if (group._files.empty())
			return;

		for (std::wstring &file : group._files)
		{
			if (nppDoesDirectoryExist((group._commonPath + file).c_str()))
				[self addItem:NppFavStr(file) toParent:node imageIndex:FAV_INDEX_CLOSE_NODE
				             rootPath:L"" label:file isFolder:YES];
			else
				[self addItem:NppFavStr(file) toParent:node imageIndex:FAV_INDEX_LEAF
				             rootPath:L"" label:file isFolder:NO];
		}
		[self customSorting:node recursive:NO];
		[self refreshOutline];
	}
	else
	{
		for (NppFavTreeNode *child = [node childFrom]; child != nil; child = [child nextSibling])
		{
			if (NppFavStr(group._linarWithoutLastPathElement[0]) == child.displayName)
			{
				group._linarWithoutLastPathElement.erase(group._linarWithoutLastPathElement.begin());
				[self addToTreeGroup:group node:child];
				return;
			}
		}
	}
}

// findInTree(group) (:1437-1489) — the nodes whose names match the group's
// files, after dropping the ones that still exist on disk (the anti-flicker
// guard).
- (std::vector<NppFavTreeNode *>)findInTreeGroup:(NppFavFilesToChange &)group node:(nullable NppFavTreeNode *)node
{
	if (node == nil)
	{
		if ((node = [self getRootFromFullPath:group._rootPath]) == nullptr)
			return {};
	}

	if (group._linarWithoutLastPathElement.empty())
	{
		group._files.erase(std::remove_if(group._files.begin(), group._files.end(),
			[&group](const std::wstring &file) {
				return nppFavDoesPathExist(group._commonPath + file);
			}),
			group._files.end());
		if (group._files.empty())
			return {};
		return [self findChildNodesFromNames:node labels:group._files];
	}
	else
	{
		for (NppFavTreeNode *child = [node childFrom]; child != nil; child = [child nextSibling])
		{
			if (NppFavStr(group._linarWithoutLastPathElement[0]) == child.displayName)
			{
				group._linarWithoutLastPathElement.erase(group._linarWithoutLastPathElement.begin());
				return [self findInTreeGroup:group node:child];
			}
		}
		return {};
	}
}

// findChildNodesFromNames (:1491-1516).
- (std::vector<NppFavTreeNode *>)findChildNodesFromNames:(NppFavTreeNode *)parent
                                                  labels:(std::vector<std::wstring> &)labels
{
	std::vector<NppFavTreeNode *> itemNodes;
	for (NppFavTreeNode *child = [parent childFrom]; child != nil && !labels.empty(); child = [child nextSibling])
	{
		auto it = std::find(labels.begin(), labels.end(), NppFavW(child.displayName));
		if (it != labels.end())
		{
			labels.erase(it);
			itemNodes.push_back(child);
		}
	}
	return itemNodes;
}

// removeNamesAlreadyInNode (:1518-1540).
- (void)removeNamesAlreadyInNode:(NppFavTreeNode *)parent labels:(std::vector<std::wstring> &)labels
{
	for (NppFavTreeNode *child = [parent childFrom]; child != nil && !labels.empty(); child = [child nextSibling])
	{
		auto it = std::find(labels.begin(), labels.end(), NppFavW(child.displayName));
		if (it != labels.end())
			labels.erase(it);
	}
}

// deleteFromTree (:1377-1392).
- (void)deleteFromTreeGroup:(NppFavFilesToChange &)group
{
	std::vector<NppFavTreeNode *> foundItems = [self findInTreeGroup:group node:nil];
	for (NppFavTreeNode *item : foundItems)
		[self removeItem:item];
}

// The watcher entry point — the composite the reference's watcher thread
// builds for each changed path ("root" + the separator ReadDirectoryChanges
// leaves + the relative path). FSEvents reports the absolute changed path; the
// relative part is the path under the watched root (empty when the root itself
// changed). The composites drive the verbatim add + delete passes.
- (void)applyWatcherRoot:(const std::wstring &)rootPath paths:(const std::vector<std::wstring> &)changedPaths
{
	// The composite keeps the panel's own root spelling (getFilesFromParam
	// (:1259) reads it back as the tree's root path); only the prefix test is
	// done on the resolved spellings, because FSEvents answers with /private/…
	// for a watch created on /var/… (see nppFavResolved).
	const std::wstring resolvedRoot = nppFavResolved(rootPath);

	std::vector<std::wstring> composites;
	for (const std::wstring &abs : changedPaths)
	{
		// The changed path must be under the watched root; the relative part
		// is what follows the root's trailing '/'. A change reported on the
		// root itself (rel empty) has no child node to add or drop.
		const std::wstring resolvedAbs = nppFavResolved(abs);
		if (resolvedAbs.size() <= resolvedRoot.size() ||
		    resolvedAbs.compare(0, resolvedRoot.size(), resolvedRoot) != 0 ||
		    resolvedAbs[resolvedRoot.size()] != L'/')
			continue;
		const std::wstring rel = resolvedAbs.substr(resolvedRoot.size() + 1);
		if (rel.empty())
			continue;
		// composite = root + "//" + rel — the "//" is the root/rel boundary
		// groupFilesFromComposites splits on (the reference's ReadDirectory-
		// Changes separator pair).
		composites.push_back(rootPath + L"//" + rel);
	}
	if (composites.empty())
		return;

	// The reference runs the remove pass for gone paths and the add pass for
	// present ones (the paired rename case). The guards make both passes
	// idempotent, so apply delete-then-add on every composite.
	std::vector<NppFavFilesToChange> delGroups = [self groupFilesFromComposites:composites];
	for (NppFavFilesToChange &g : delGroups)
		[self deleteFromTreeGroup:g];

	std::vector<NppFavFilesToChange> addGroups = [self groupFilesFromComposites:composites];
	for (NppFavFilesToChange &g : addGroups)
		[self addToTreeGroup:g node:nil];
}

#pragma mark - Keys and mouse (notified(), fileBrowser.cpp:593-756)

// TVN_KEYDOWN (:677-716) — VK_RETURN opens a file / toggles a folder or root;
// VK_DELETE removes a root.
- (BOOL)handleTreeKey:(NSEvent *)event forOutline:(NppFavOutlineView *)ov
{
	const unichar c = event.charactersIgnoringModifiers.length > 0
		? [event.charactersIgnoringModifiers characterAtIndex:0] : 0;

	if (c == 0x0D)   // VK_RETURN
	{
		NppFavTreeNode *hItem = (NppFavTreeNode *)[ov itemAtRow:[ov selectedRow]];
		if ([self nodeTypeOf:hItem] == browserNodeType_file)
			[self openSelectFile];
		else if (hItem != nil)
			[self toggleExpandCollapse:hItem];
		return YES;   // the beep is removed either way (DWLP_MSGRESULT 1)
	}

	if (c == 0x7F || c == 0x08)   // VK_DELETE (Forward Delete / Backspace)
	{
		NppFavTreeNode *hItem = (NppFavTreeNode *)[ov itemAtRow:[ov selectedRow]];
		if ([self nodeTypeOf:hItem] == browserNodeType_root)
			[self popupMenuCmd:kIdmFileBrowserRemoveRootFolder];
		return YES;
	}

	return NO;
}

// NM_DBLCLK (:603-607) → openSelectFile (a folder double-click is the native
// disclosure toggle, which the reference's tree also does).
- (void)treeDoubleClicked:(id)sender
{
	[self openSelectFile];
}

// WM_CONTEXTMENU (:304-307) → showContextMenu (:799-818). The reference's first
// act is TreeView_SelectItem on the hit item (:800-803) — a right-click on an
// unselected row moves the selection there, and the empty-space click leaves it
// alone; the menu then follows the node type (:805-817).
- (NSMenu *)favMenuForRow:(NSInteger)row
{
	NppFavTreeNode *node = row >= 0 ? (NppFavTreeNode *)[_treeView itemAtRow:row] : nil;
	if (node != nil)
		[self selectItem:node];
	return [self menuForNode:node];
}

- (NSMenu *)menuForNode:(nullable NppFavTreeNode *)node
{
	// The four TrackPopupMenu branches (:805-817).
	switch ([self nodeTypeOf:node])
	{
		case browserNodeType_root:   return _rootMenu;
		case browserNodeType_folder: return _folderMenu;
		case browserNodeType_file:   return _fileMenu;
		default:                     return _globalMenu;
	}
}

// The QA seam: pop the same menu over the tree (Tier-3 stand-in for the
// reference's TrackPopupMenu at the cursor).
- (void)trackContextMenuForNode:(nullable NppFavTreeNode *)node
{
	NSMenu *menu = [self menuForNode:node];
	if (menu == nil || _treeView == nil)
		return;
	// The menu tracks modally, so the tree has to be on screen before it starts
	// (the reference draws the tree through WM_PAINT, then calls TrackPopupMenu
	// from the message handler — the same order). The outline view is
	// layer-backed, so the pending rows need an explicit Core Animation commit:
	// the run loop turn that would normally flush it never arrives while the
	// menu tracks.
	[_treeView layoutSubtreeIfNeeded];
	[_treeView displayIfNeeded];
	[CATransaction flush];
	[menu popUpMenuPositioningItem:nil
	                     atLocation:NSMakeRect(_treeView.bounds.origin.x + 8,
	                                           _treeView.bounds.origin.y + 8, 0, 0).origin
	                         inView:_treeView];
}

#pragma mark - The four popup menus (initPopupMenus, fileBrowser.cpp:408-456)

// The reference builds the menus with InsertMenu(MF_BYCOMMAND, 0, ...) — an
// append at index 0 onto an empty menu, which yields insertion order. The
// separators are static_cast<UINT>(-1) items.
- (NSMenuItem *)favItem:(NSString *)title cmd:(int)cmdID
{
	NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:title
	                                            action:@selector(menuCmd:)
	                                     keyEquivalent:@""];
	it.target = self;
	it.tag = cmdID;
	return it;
}

- (void)initPopupMenus
{
	// _hGlobalMenu (:424-426).
	_globalMenu = [[NSMenu alloc] initWithTitle:@""];
	[_globalMenu addItem:[self favItem:FB_ADDROOT cmd:kIdmFileBrowserAddRoot]];
	[_globalMenu addItem:[self favItem:FB_REMOVEALLROOTS cmd:kIdmFileBrowserRemoveAllRoots]];

	// _hRootMenu (:428-436).
	_rootMenu = [[NSMenu alloc] initWithTitle:@""];
	[_rootMenu addItem:[self favItem:FB_REMOVEROOTFOLDER cmd:kIdmFileBrowserRemoveRootFolder]];
	[_rootMenu addItem:[NSMenuItem separatorItem]];
	[_rootMenu addItem:[self favItem:FB_COPYPATH cmd:kIdmFileBrowserCopyPath]];
	[_rootMenu addItem:[self favItem:FB_FINDINFILES cmd:kIdmFileBrowserFindInFiles]];
	[_rootMenu addItem:[NSMenuItem separatorItem]];
	[_rootMenu addItem:[self favItem:FB_EXPLORERHERE cmd:kIdmFileBrowserExplorerHere]];
	[_rootMenu addItem:[self favItem:FB_CMDHERE cmd:kIdmFileBrowserCmdHere]];
	[_rootMenu addItem:[self favItem:FB_POWERSHELLHERE cmd:kIdmFileBrowserPowerShellHere]];

	// _hFolderMenu (:438-444).
	_folderMenu = [[NSMenu alloc] initWithTitle:@""];
	[_folderMenu addItem:[self favItem:FB_COPYPATH cmd:kIdmFileBrowserCopyPath]];
	[_folderMenu addItem:[self favItem:FB_FINDINFILES cmd:kIdmFileBrowserFindInFiles]];
	[_folderMenu addItem:[NSMenuItem separatorItem]];
	[_folderMenu addItem:[self favItem:FB_EXPLORERHERE cmd:kIdmFileBrowserExplorerHere]];
	[_folderMenu addItem:[self favItem:FB_CMDHERE cmd:kIdmFileBrowserCmdHere]];
	[_folderMenu addItem:[self favItem:FB_POWERSHELLHERE cmd:kIdmFileBrowserPowerShellHere]];

	// _hFileMenu (:446-455).
	_fileMenu = [[NSMenu alloc] initWithTitle:@""];
	[_fileMenu addItem:[self favItem:FB_OPENINNPP cmd:kIdmFileBrowserOpenInNpp]];
	[_fileMenu addItem:[NSMenuItem separatorItem]];
	[_fileMenu addItem:[self favItem:FB_COPYPATH cmd:kIdmFileBrowserCopyPath]];
	[_fileMenu addItem:[self favItem:FB_COPYFILENAME cmd:kIdmFileBrowserCopyFileName]];
	[_fileMenu addItem:[self favItem:FB_SHELLEXECUTE cmd:kIdmFileBrowserShellExecute]];
	[_fileMenu addItem:[NSMenuItem separatorItem]];
	[_fileMenu addItem:[self favItem:FB_EXPLORERHERE cmd:kIdmFileBrowserExplorerHere]];
	[_fileMenu addItem:[self favItem:FB_CMDHERE cmd:kIdmFileBrowserCmdHere]];
	[_fileMenu addItem:[self favItem:FB_POWERSHELLHERE cmd:kIdmFileBrowserPowerShellHere]];
}

- (void)menuCmd:(id)sender
{
	[self popupMenuCmd:(int)[(NSMenuItem *)sender tag]];
}

#pragma mark - Toolbar buttons (fileBrowser.cpp:313-329)

- (void)locateButtonClicked:(id)sender { [self selectCurrentEditingFile]; }
- (void)foldButtonClicked:(id)sender   { [self foldAll]; }
- (void)expandButtonClicked:(id)sender { [self expandAll]; }

#pragma mark - Display / focus (DockingDlgInterface)

- (void)display:(BOOL)willBeShown
{
	// DockingDlgInterface::display (:77-79) — NPPM_DMMSHOW / NPPM_DMMHIDE. The
	// registration (NPPM_DMMREGASDCKDLG) is the dispatcher's one-time launch
	// step, so this only flips the container's page.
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

#pragma mark - Self-test seams

- (NSArray<NppFavTreeNode *> *)rootNodes
{
	return _favRoot.children;
}

- (NSInteger)nbRoots
{
	return _favRoot != nil ? (NSInteger)_favRoot.children.count : 0;
}

- (NSUInteger)watcherCount
{
	return _folderUpdaters.size();
}

- (nullable NppFavTreeNode *)findNodeAtPath:(const std::wstring &)path
{
	if (path.empty())
		return nil;
	// Match the node whose full path equals `path` under any root.
	for (NppFavTreeNode *root in _favRoot.children)
	{
		if ([self nodePathOf:root] == path)
			return root;
		std::function<NppFavTreeNode *(NppFavTreeNode *)> walk = [&](NppFavTreeNode *n) -> NppFavTreeNode * {
			for (NppFavTreeNode *c in n.children)
			{
				if ([self nodePathOf:c] == path)
					return c;
				NppFavTreeNode *deep = walk(c);
				if (deep != nil)
					return deep;
			}
			return nil;
		};
		NppFavTreeNode *found = walk(root);
		if (found != nil)
			return found;
	}
	return nil;
}

@end
