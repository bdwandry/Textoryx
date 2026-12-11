// NppFolderAsWorkspacePanel.h — macOS counterpart of the Folder as Workspace
// panel (PowerEditor/src/WinControls/FileBrowser/fileBrowser.{h,cpp} 220 + 1936
// lines + the WinControls/TreeView/TreeView.{h,cpp} 154 + 858 lines it drives).
//
// The Windows original is DockingDlgInterface(IDD_FILEBROWSER) holding a flat
// toolbar (3 buttons: Locate current file / Fold all / Unfold all) over one
// SysTreeView32 (ID_FILEBROWSERTREEVIEW, TVS_LINESATROOT|HASLINES|HASBUTTONS|
// SHOWSELALWAYS|EDITLABELS|INFOTIP) whose items are heap SortingData4lParam
// records in the TVITEM lParam and whose 5-icon image list is the open/close
// root + open/close folder + file triplet (g_treeviewIcoSize = 16). Each added
// folder is one top-level root; the tree mirrors the disk, kept in sync by a
// per-root ReadDirectoryChanges watcher (FolderUpdater). This port reproduces
// that structure 1:1 (docs/PLATFORM_MAPPING.md, Phase 47):
//
//   * DockingDlgInterface + the launchFileBrowser DockedWidgetData block
//     -> the NppDockablePanel protocol on NppDockingManager
//     (DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
//     IDM_VIEW_FILEBROWSER, the tab icon IDR_FILEBROWSER_ICO*, title
//     FolderAsWorkspace/PanelTitle = "Folder as Workspace");
//   * the SysTreeView32 -> one view-based NSOutlineView in an NSScrollView. It
//     carries MULTIPLE roots, so the data source hangs them under one invisible
//     synthetic root (_favRoot); _treeView.getRoot()/getNextSibling walk the
//     synthetic root's children (the visible roots) exactly like the Win32
//     control's sibling chain;
//   * the HTREEITEM + its SortingData4lParam lParam -> one NppFavTreeNode
//     object (the item identity and the sort payload merged — the reference
//     keeps them apart only because a Win32 item handle is an opaque HWND-
//     relative pointer; the port's node carries displayName (TVITEM text), the
//     _rootPath/_label/_isFolder payload and the image index together);
//   * the TVN_ITEMEXPANDED open/close icon swap -> the node's imageIndex flips
//     between the open/closed root (or folder) icon on expand/collapse;
//   * the 4 popup menus (initPopupMenus, TrackPopupMenu) -> 4 NSMenus (empty
//     space / root / folder / file), dispatched by popupMenuCmd;
//   * the FolderUpdater thread + CReadDirectoryChanges -> one recursive
//     FSEventStream per root (Tier-2: the native recursive file-system
//     notification replaces the ReadDirectoryChanges completion port). The
//     changed absolute paths are folded into the reference's "root//relpath"
//     composite and run through the verbatim getFilesFromParam + addToTree /
//     deleteFromTree, so the anti-flicker guards (add only what exists, remove
//     only what is gone) are identical;
//   * the panel's Locate / Fold-all / Unfold-all toolbar -> the flat button
//     band (the NppFunctionListPanel precedent) over the tree.
//
// Tier-3 deltas (documented where they occur in the .mm): NSOutlineView draws
// the modern disclosure triangle in place of the Win32 +/- boxes and has no
// TVS_HASLINES connector lines; the label is never editable (the reference
// calls makeLabelEditable(false), so TVN_ENDLABELEDIT is a dead path the port
// does not reproduce); the tooltip is the native NSToolTip mechanism
// (TVN_GETINFOTIP — full path for the root and files, none for folders); the
// Cmd/PowerShell-here items open Terminal.app on the directory (Tier-2, the
// same mapping the File > Open CMD/PowerShell here commands already use); and
// the tree drag & drop is inert in the reference (every image index is in both
// the canNotDropIn and canNotDragOut lists), so the port has no drag source or
// destination.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <string>
#include <unordered_set>
#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // COLORREF-free Win32 aliases
#include "NppColors.h"      // COLORREF

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppFavOutlineView;
@class NppFavTreeNode;
@class NppFolderAsWorkspacePanel;   // NppFolderUpdater's weak target
@class NppFolderUpdater;
@class NppViewManager;

// fileBrowser.h:30 — FB_PANELTITLE, the DockedWidgetData pszName the reference
// reads from the FolderAsWorkspace/PanelTitle attribute.
#define FB_PANELTITLE           @"Folder as Workspace"
// fileBrowser.h:31-41 — the popup-menu defaults (the nativeLang Menu overrides
// join the localization phase; these are what an English-less build shows).
#define FB_ADDROOT              @"Add"
#define FB_REMOVEALLROOTS       @"Remove All"
#define FB_REMOVEROOTFOLDER     @"Remove"
#define FB_COPYPATH             @"Copy path"
#define FB_COPYFILENAME         @"Copy file name"
#define FB_FINDINFILES          @"Find in Files..."
#define FB_EXPLORERHERE         @"Explorer here"
#define FB_CMDHERE              @"CMD here"
#define FB_POWERSHELLHERE       @"PowerShell here"
#define FB_OPENINNPP            @"Open"
#define FB_SHELLEXECUTE         @"Run by system"

// fileBrowser_rc.h:24-35 — the IDM_FILEBROWSER_* ids (IDD_FILEBROWSER_MENU =
// 3510). Kept verbatim so the popup-menu command switch reads like the
// reference; the panel dispatches them internally, never through -command:.
enum NppFileBrowserMenuCmd {
	kIdmFileBrowserRemoveRootFolder = 3511,
	kIdmFileBrowserRemoveAllRoots   = 3512,
	kIdmFileBrowserAddRoot          = 3513,
	kIdmFileBrowserShellExecute     = 3514,
	kIdmFileBrowserOpenInNpp        = 3515,
	kIdmFileBrowserCopyPath         = 3516,
	kIdmFileBrowserFindInFiles      = 3517,
	kIdmFileBrowserExplorerHere     = 3518,
	kIdmFileBrowserCmdHere          = 3519,
	kIdmFileBrowserCopyFileName     = 3520,
	kIdmFileBrowserPowerShellHere   = 3521,
};

// fileBrowser.cpp:51-58 — the 5 image-list indices (OPEN_ROOT, CLOSE_ROOT,
// OPEN_NODE, CLOSE_NODE, LEAF). The port prefixes them with FAV_: the
// Function List header already claims INDEX_LEAF as a macro
// (NppFunctionListPanel.h:73, functionListPanel.cpp:54) and both headers reach
// the same translation unit through NppCommandDispatcher.mm.
enum NppFavItemIdx {
	FAV_INDEX_OPEN_ROOT  = 0,
	FAV_INDEX_CLOSE_ROOT = 1,
	FAV_INDEX_OPEN_NODE  = 2,
	FAV_INDEX_CLOSE_NODE = 3,
	FAV_INDEX_LEAF       = 4,
};

// fileBrowser.cpp:64-69 — the toolbar button commands (Locate / Fold all /
// Unfold all).
enum NppFbCmd {
	FB_CMD_AIMFILE,
	FB_CMD_FOLDALL,
	FB_CMD_EXPANDALL
};

// fileBrowser.h:90-92 — BrowserNodeType, verbatim values.
enum NppBrowserNodeType {
	browserNodeType_root   = 0,
	browserNodeType_folder = 2,
	browserNodeType_file   = 3
};

NS_ASSUME_NONNULL_BEGIN

// fileBrowser.h:113-119 + the TVITEM the SysTreeView32 keeps — the node object
// is both the item identity (the HTREEITEM) and the sort payload (the
// SortingData4lParam in lParam). _rootPath is set only for the roots (the
// full folder path); _label is the name the category sort compares (empty for
// the roots, which the reference sorts by their _rootPath's last element via
// the name shown). The outline data source walks children/parent.
@interface NppFavTreeNode : NSObject
@property (nonatomic, copy) NSString *displayName;   // TVITEM pszText
@property (nonatomic) NSInteger imageIndex;          // TVITEM iImage / iSelectedImage
@property (nonatomic) std::wstring rootPath;   // SortingData4lParam._rootPath
@property (nonatomic) std::wstring label;       // SortingData4lParam._label
@property (nonatomic) BOOL isFolder;                 // SortingData4lParam._isFolder
@property (nonatomic, strong) NSMutableArray<NppFavTreeNode *> *children;
@property (nonatomic, weak, nullable) NppFavTreeNode *parent;
// The synthetic root, set on the visible roots only. TreeView_GetParent returns
// NULL for a root-level item, so a visible root's _parent stays nil; the
// sibling chain still runs through TVI_ROOT, and this is that hidden parent.
@property (nonatomic, weak, nullable) NppFavTreeNode *ownerRoot;
@property (nonatomic) BOOL isExpanded;
@property (nonatomic) BOOL isSelected;
// TreeView::getChildFrom — the first child (nil when there is none).
- (nullable NppFavTreeNode *)childFrom;
// TreeView::getNextSibling — the next child of this node's parent.
- (nullable NppFavTreeNode *)nextSibling;
@end

// fileBrowser.h:94-111 — FolderUpdater. The Windows version spawns a thread on
// a CReadDirectoryChanges completion port; the port holds one recursive
// FSEventStream per root and folds every changed path into the reference's
// "root//relpath" composite, then posts it back to the panel on the main queue
// (the reference's FB_ADDFILE / FB_RMFILE / FB_RNFILE SendMessage pair).
@interface NppFolderUpdater : NSObject
// FolderUpdater::_rootPath — the watched root (addRootFolder's guards and the
// composite builder read it, fileBrowser.cpp:1063/1259).
- (std::wstring)rootPath;
// panel: — the target of the FB_ADDFILE/FB_RMFILE hop (the panel's
// -applyWatcherRoot:paths:). Weak: the panel owns the updater.
- (instancetype)initWithRootPath:(const std::wstring &)rootPath
                           panel:(nullable NppFolderAsWorkspacePanel *)panel NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (void)startWatcher;
- (void)stopWatcher;
@end

@interface NppFolderAsWorkspacePanel : NSObject <NppDockablePanel>
{
	// fileBrowser.h:176 — the per-root watchers (the _folderUpdaters vector).
	std::vector<NppFolderUpdater *> _folderUpdaters;

	// fileBrowser.h:180 — the SortingData4lParam ownership list. The port's
	// nodes own themselves (ARC), so this list only tracks the live count for
	// the self-test seam; it is kept so the destructor story matches.
	NSUInteger _sortingDataCount;

	COLORREF _bgColor;   // launchFileBrowser :7797
	COLORREF _fgColor;   // :7798
}

// Notepad_plus::_pFileBrowser side: the panel docks through the docking
// manager; the dispatcher is the DMN_CLOSE -> IDM_VIEW_FILEBROWSER hop
// (fileBrowser.cpp:573) and the host of the editor-side hops the popup menu
// and the Locate button need (doOpen, the current document path, the Find in
// Files dialog, the shell reveal).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1229 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;

// WM_INITDIALOG (:153-250) — build the toolbar band, the 4 popup menus, the
// tree and its image list. The dispatcher calls it right after setting
// viewManager/docking/dispatcher, before registering the panel (the reference
// news the panel, inits it one call later, then registers).
- (void)initPanel;

// ---- the roots (fileBrowser.cpp) ------------------------------------------
// addRootFolder (:1055-1128) — the dedup + sub/super-folder guards, the
// "*.*" structure scan, the tree build, the recursive category sort, the
// optional expansion restore and the watcher spawn.
- (void)addRootFolder:(std::wstring)rootFolderPath
      expandedPaths:(nullable std::unordered_set<std::wstring> *)pExpandedPaths;
- (void)addRootFolder:(std::wstring)rootFolderPath;
// getRoots (:1213-1230) — the roots' full paths, tree order.
- (std::vector<std::wstring>)getRoots;
// getSelectedItemPath (:1232-1241) — the selected node's full path.
- (std::wstring)getSelectedItemPath;
// getExpandedPathsFromFaW (:1576-1607) — every expanded node's full path.
- (std::vector<std::wstring>)getExpandedPathsFromFaW;
// selectItemFromPath (:458-495) — select (and reveal) the node at a path.
- (BOOL)selectItemFromPath:(const std::wstring &)itemPath;
// deleteAllFromTree (fileBrowser.h:153-155) — the Remove All menu command.
- (void)deleteAllFromTree;

// ---- the toolbar commands (fileBrowser.cpp:313-329) -----------------------
- (void)selectCurrentEditingFile;   // FB_CMD_AIMFILE (:497-504)
- (void)foldAll;                    // FB_CMD_FOLDALL (:319-323)
- (void)expandAll;                  // FB_CMD_EXPANDALL (:325-329)

// ---- the popup menu command (fileBrowser.cpp:820-997) ---------------------
- (void)popupMenuCmd:(int)cmdID;

// ---- the panel's own windows (Notepad_plus.cpp:7758-7830) -----------------
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColor;
// NPPM_INTERNAL_REFRESHDARKMODE (:252-267) — the Phase-55 seam.
- (void)refreshDarkMode;

// ---- self-test seams ------------------------------------------------------
// The live root nodes (the synthetic root's children).
- (NSArray<NppFavTreeNode *> *)rootNodes;
// The node at a full path (findInTree), nil when absent. Public for the suite.
- (nullable NppFavTreeNode *)findNodeAtPath:(const std::wstring &)path;
// The node type (getNodeType, fileBrowser.cpp:758-780).
- (NppBrowserNodeType)nodeTypeOf:(NppFavTreeNode *)node;
// The watcher count (_folderUpdaters.size()).
- (NSUInteger)watcherCount;
// The synthetic root's children count == the root count.
- (NSInteger)nbRoots;
// The full path of a node (getNodePath, fileBrowser.cpp:514-546).
- (std::wstring)nodePathOf:(nullable NppFavTreeNode *)node;
// The selection (TreeView_GetSelection).
- (nullable NppFavTreeNode *)selection;

// The panel's outline view + the toolbar buttons (public for the QA hook).
@property (nonatomic, strong, readonly) NppFavOutlineView *treeView;
@property (nonatomic, strong, readonly) NSView *toolbarBand;

// The QA seam: show the context menu the reference's WM_CONTEXTMENU handler
// (fileBrowser.cpp:304-307 → showContextMenu, :799-818) picks for `node`
// (browserNodeType_root / _folder / _file, or the empty-space menu when node is
// nil). Tier-3: NSMenu pops up over the tree instead of TrackPopupMenu's screen
// rectangle.
- (void)trackContextMenuForNode:(nullable NppFavTreeNode *)node;

// The watcher hop (the reference's FB_ADDFILE / FB_RMFILE / FB_RNFILE
// SendMessage target, fileBrowser.cpp:345-400). NppFolderUpdater calls it on
// the main queue with the changed absolute paths of one root; the panel folds
// them into the reference's "root//relpath" composites and runs the verbatim
// getFilesFromParam + deleteFromTree + addToTree passes.
- (void)applyWatcherRoot:(const std::wstring &)rootPath
                   paths:(const std::vector<std::wstring> &)changedPaths;

@end

NS_ASSUME_NONNULL_END
