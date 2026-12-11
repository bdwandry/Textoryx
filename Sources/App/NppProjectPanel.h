// NppProjectPanel.h — macOS counterpart of the Project Panel
// (PowerEditor/src/WinControls/ProjectPanel/ProjectPanel.{h,cpp} 174 + 1,482
// lines + ProjectPanel.rc + the WinControls/TreeView/TreeView.{h,cpp} 154 +
// 858 lines it drives).
//
// The Windows original is DockingDlgInterface(IDD_PROJECTPANEL) — a 142×324
// frameless dialog whose client area is a two-button text toolbar ("Workspace"
// / "Edit", TBSTYLE_FLAT | TBSTYLE_LIST, I_IMAGENONE) over one SysTreeView32
// (ID_PROJECTTREEVIEW, TVS_EDITLABELS | TVN_GETINFOTIP | drag & drop) with a
// 7-icon image list (clean/dirty workspace root, project, folder open/closed,
// file, invalid file). The tree holds ONE visible root ("Workspace"); projects
// hang under it, folders and files under the projects. A workspace is a file
// on disk (<NotepadPlus><Project name><Folder><File name="relative"/>…) that
// openWorkSpace/writeWorkSpace load and save; _isDirty flips the root icon and
// drives the save-prompt boxes. Three instances exist (Project Panel 1/2/3),
// each with its own workspace file path, persisted per-instance in config.xml's
// <ProjectPanels> chapter. This port reproduces that 1:1
// (docs/PLATFORM_MAPPING.md, Phase 48):
//
//   * DockingDlgInterface + the launchProjectPanel DockedWidgetData block
//     -> the NppDockablePanel protocol on NppDockingManager
//     (DWS_DF_CONT_LEFT | DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID
//     IDM_VIEW_PROJECT_PANEL_N, the tab icon IDR_PROJECTPANEL_ICO*, title
//     ProjectManager/PanelTitle + " " + (panelID + 1));
//   * the SysTreeView32 -> one view-based NSOutlineView with ONE visible root
//     item (no synthetic hidden root — unlike the Folder as Workspace tree
//     this is a single-root tree, so the workspace node is the outline's own
//     root item and TreeView_GetParent semantics map straight through);
//   * the HTREEITEM + its std::wstring* lParam -> one NppProjTreeNode object
//     (item identity + payload merged; a file node carries its full path, the
//     reference's non-null tvItem.lParam, and getNodeType reads it exactly the
//     way the reference does — image first, then lParam);
//   * the TVN_ITEMEXPANDED open/close icon swap -> the node's imageIndex flips
//     between the open/closed folder icon (folders only — the reference's
//     TVN_ITEMEXPANDED branch at :805-823 is folder-gated);
//   * the in-place label editor (TreeView_EditLabel + TVN_ENDLABELEDIT) -> an
//     inline NSTextField over the row, committing through the verbatim
//     ENDLABELEDIT logic (root refused; file: rfind the old label in the full
//     path, replace it, re-check existence for the leaf/invalid icon);
//   * the drag & drop (TVN_BEGINDRAG + the canNotDragOut/canNotDropIn lists)
//     -> NSOutlineView item dragging with the reference's canBeDropped gate
//     verbatim (root/project never leave their place; leaf and invalid-leaf
//     accept nothing; a node never lands on itself, the root, its own
//     descendant or its own parent); the drop is the reference's
//     copy-subtree-then-remove-original (moveTreeViewItem), and it sets the
//     workspace dirty exactly like the WM_LBUTTONUP tail (:165-169);
//   * the 4 popup menus (initPopupMenus, TrackPopupMenu) -> 4 NSMenus (work-
//     space / project / folder / file), dispatched by popupMenuCmd; the two
//     toolbar buttons pop the workspace menu and the selected node's menu;
//   * the CustomFileDialog / getFolderName hops -> the shared NSOpenPanel /
//     NSSavePanel helpers on the dispatcher (the Phase-47 mapping), with the
//     workspaceExt filter from setFileExtFilter;
//   * FileRelocalizerDlg (IDD_FILERELOCALIZER_DIALOG, the "Change file full
//     path name" modal) -> NppProjectRelocalizerPanel, the same 350×45-DLU
//     layout at DLU×1.5 (the NppColumnEditorDialog precedent).
//
// Tier-3 deltas (documented where they occur in the .mm): NSOutlineView draws
// the modern disclosure triangle in place of the Win32 +/- boxes and the
// TVS_HASLINES connector lines; the drag image is the native one instead of
// TVM_CREATEDRAGIMAGE; the tooltip is the native NSToolTip mechanism
// (TVN_GETINFOTIP — the workspace file path on the root, the file's full path
// on a leaf, none on project/folder); the menu shortcut hints ("Remove\tDEL",
// "Move Up\tCtrl+Up") render through keyEquivalentDisplay as display-only text
// (the reference's \t is accelerator text; the keys are handled by the tree's
// own TVN_KEYDOWN, never by menu bindings). The UNC network-path warning gate
// (buildTreeFrom :587-617) is Tier-4: macOS paths are never UNC, and the
// NetworkPathWarningBox + serverWhiteList chapter is the Preferences phase's.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <string>
#include <vector>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // COLORREF-free Win32 aliases
#include "NppColors.h"      // COLORREF

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppProjOutlineView;
@class NppProjTreeNode;
@class NppViewManager;

// ProjectPanel.h:32-57 — the panel strings (PM_*), verbatim. The
// NativeLangSpeaker overrides (getProjectPanelLangMenuStr /
// getAttrNameStr("ProjectManager", …)) join the localization phase (58); these
// are the compiled-in defaults the reference falls back to.
#define PM_PROJECTPANELTITLE       @"Project Panel"
#define PM_WORKSPACEROOTNAME       @"Workspace"
#define PM_NEWFOLDERNAME           @"Folder Name"
#define PM_NEWPROJECTNAME          @"Project Name"

#define PM_NEWWORKSPACE            @"New Workspace"
#define PM_OPENWORKSPACE           @"Open Workspace"
#define PM_RELOADWORKSPACE         @"Reload Workspace"
#define PM_SAVEWORKSPACE           @"Save"
#define PM_SAVEASWORKSPACE         @"Save As..."
#define PM_SAVEACOPYASWORKSPACE    @"Save a Copy As..."
#define PM_NEWPROJECTWORKSPACE     @"Add New Project"
#define PM_FINDINFILESWORKSPACE    @"Find in Projects..."

#define PM_EDITRENAME              @"Rename"
#define PM_EDITNEWFOLDER           @"Add Folder"
#define PM_EDITADDFILES            @"Add Files..."
#define PM_EDITADDFILESRECUSIVELY  @"Add Files from Directory..."
#define PM_EDITREMOVE              @"Remove\tDEL"    // verbatim (the "\tDEL" is
                                                     // the Win32 accel column)
#define PM_EDITMODIFYFILE          @"Modify File Path"

#define PM_WORKSPACEMENUENTRY      @"Workspace"       // the toolbar button titles
#define PM_EDITMENUENTRY           @"Edit"            // (:105-106, TBSTYLE_LIST)

#define PM_MOVEUPENTRY             @"Move Up\tCtrl+Up"     // verbatim, incl. the
#define PM_MOVEDOWNENTRY           @"Move Down\tCtrl+Down" // accel column text

// ProjectPanel_rc.h — the menu/control ids, verbatim values (IDD_PROJECTPANEL
// 3100; the toolbar buttons, the tree id and the FileRelocalizer ids included).
// The panel dispatches them internally, never through -command:.
enum NppProjectMenuCmd {
	// IDD_PROJECTPANEL_MENU (3110)
	kIdmProjectRename           = 3111,
	kIdmProjectNewFolder        = 3112,
	kIdmProjectAddFiles         = 3113,
	kIdmProjectDeleteFolder     = 3114,
	kIdmProjectDeleteFile       = 3115,
	kIdmProjectModifyFilePath   = 3116,
	kIdmProjectAddFilesRec      = 3117,
	kIdmProjectMoveUp           = 3118,
	kIdmProjectMoveDown         = 3119,
	// IDD_PROJECTPANEL_MENUWS (3120)
	kIdmProjectNewProject       = 3121,
	kIdmProjectNewWs            = 3122,
	kIdmProjectOpenWs           = 3123,
	kIdmProjectReloadWs         = 3124,
	kIdmProjectSaveWs           = 3125,
	kIdmProjectSaveAsWs         = 3126,
	kIdmProjectSaveACopyAsWs    = 3127,
	kIdmProjectFindInProjectsWs = 3128,
	// IDD_PROJECTPANEL_CTRL (3130) — the two toolbar buttons (the tree id has
	// no meaning for the outline view).
	kIdbProjectBtn              = 3132,   // IDB_PROJECT_BTN
	kIdbEditBtn                 = 3133,   // IDB_EDIT_BTN
};

// ProjectPanel.cpp:48-57 — the TvIndex image-list order, verbatim values. The
// port prefixes them with PRJ_ because NppFunctionListPanel.h already claims
// INDEX_LEAF as a macro and both headers reach one TU through the dispatcher
// (the Phase-47 FAV_INDEX_ precedent).
enum NppProjItemIdx {
	PRJ_INDEX_CLEAN_ROOT    = 0,
	PRJ_INDEX_DIRTY_ROOT    = 1,
	PRJ_INDEX_PROJECT       = 2,
	PRJ_INDEX_OPEN_NODE     = 3,
	PRJ_INDEX_CLOSED_NODE   = 4,
	PRJ_INDEX_LEAF          = 5,
	PRJ_INDEX_LEAF_INVALID  = 6,
};

// ProjectPanel.h:59-61 — NodeType, verbatim values.
enum NppProjectNodeType {
	nodeType_root    = 0,
	nodeType_project = 1,
	nodeType_folder  = 2,
	nodeType_file    = 3
};

// The ask-box styles the panel's messageBox calls map to (the suite seam
// below answers them without UI).
enum NppProjectAskStyle {
	kProjectAskOk       = 0,   // MB_OK
	kProjectAskYesNo    = 1,   // MB_YESNO
	kProjectAskYesNoCancel = 2,// MB_YESNOCANCEL
	kProjectAskOkError  = 3    // MB_OK | MB_ICONERROR (the answer is ignored)
};

NS_ASSUME_NONNULL_BEGIN

// ProjectPanel.h:114 (TreeView _treeView) + the TVITEM the control keeps — the
// node object is both the item identity (the HTREEITEM) and the payload (the
// std::wstring* lParam a file node carries: its full path). getNodeType reads
// the image first and the payload second, exactly like the reference's
// TVM_GETITEM branch (:841-868).
@interface NppProjTreeNode : NSObject
@property (nonatomic, copy) NSString *displayName;   // TVITEM pszText
@property (nonatomic) NSInteger imageIndex;          // TVITEM iImage / iSelectedImage
@property (nonatomic) std::wstring fullPath;         // TVITEM lParam (files only)
@property (nonatomic) BOOL hasPath;                  // lParam != 0 (a file)
@property (nonatomic, strong) NSMutableArray<NppProjTreeNode *> *children;
@property (nonatomic, weak, nullable) NppProjTreeNode *parent;
@property (nonatomic) BOOL isExpanded;
// TreeView::getChildFrom — the first child (nil when there is none).
- (nullable NppProjTreeNode *)childFrom;
// TreeView::getNextSibling.
- (nullable NppProjTreeNode *)nextSibling;
// TreeView::getPrevSibling (the moveUp leg).
- (nullable NppProjTreeNode *)prevSibling;
// isDescendant (TreeView.cpp:573-586) — is `other` inside this subtree?
- (BOOL)isDescendantOf:(NppProjTreeNode *)other;
@end

@interface NppProjectPanel : NSObject <NppDockablePanel>
{
	COLORREF _bgColor;   // launchProjectPanel :7903-7906 (editor defaults)
	COLORREF _fgColor;
}

// The dispatcher is the DMN_CLOSE -> IDM_VIEW_PROJECT_PANEL_1 + panelID hop
// (ProjectPanel.cpp:673-677), the NPPM_DOOPEN target (openSelectFile :657), the
// Find-in-Projects hop (:1175-1179) and the host of the picker helpers.
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// ProjectPanel::_panelID (init's third argument, :70-73) — 0/1/2. The
// DMN_CLOSE command id and the Find-in-Projects bitmask read it.
@property (nonatomic) NSInteger panelID;
// ProjectPanel::_panelTitle (setPanelTitle/getPanelTitle, :79-84) — the
// dispatcher builds "Project Panel N" at launch (Notepad_plus.cpp:7899-7901).
@property (nonatomic, copy) NSString *panelTitle;

// DockingDlgInterface::_isClosed — the dispatcher's toggle reads it.
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;

// ProjectPanel::_workSpaceFilePath (setWorkSpaceFilePath/getWorkSpaceFilePath,
// h:91-96) — the reference's `void setWorkSpaceFilePath(const wchar_t*)` /
// `const wchar_t* getWorkSpaceFilePath() const` pair. The dispatcher stores the
// persisted path BEFORE -initPanel (the reference's launch order: new, init,
// setWorkSpaceFilePath, create — and create's WM_INITDIALOG is what reads it).
- (void)setWorkSpaceFilePath:(const wchar_t *)projectFileName;
- (const wchar_t *)getWorkSpaceFilePath;

// ProjectPanel::_isDirty (isDirty(), h:97-99) — setWorkSpaceDirty keeps it and
// the root icon in step (:834-839).
@property (nonatomic, readonly) BOOL isDirty;

// WM_INITDIALOG (:92-143) — build the menus, the two-button toolbar and the
// tree, then `if (!openWorkSpace(_workSpaceFilePath, true)) newWorkSpace();`.
// The dispatcher calls it after wiring viewManager/docking/dispatcher/panelID/
// panelTitle/workSpaceFilePath (the Phase-46 initPanel split — the reference
// news the panel, then init(...), then setWorkSpaceFilePath(...), and only
// create(...) runs the build).
- (void)initPanel;

// ---- the workspace (ProjectPanel.cpp) --------------------------------------
// openWorkSpace (:357-405) — the keep-current guard (saveWorkspaceRequest on a
// different path), the <NotepadPlus><Project> load through buildTreeFrom, the
// root rename to the file name, the root expand. force skips the guard.
- (BOOL)openWorkSpace:(const std::wstring &)projectFileName force:(BOOL)force;
- (BOOL)openWorkSpace:(const std::wstring &)projectFileName;
// newWorkSpace (:407-414) — the "Workspace" root, clean icon, empty path.
- (void)newWorkSpace;
// saveWorkSpace (:416-430) — Save As when pathless, else writeWorkSpace +
// clear dirty.
- (BOOL)saveWorkSpace;
// writeWorkSpace (:432-484) — build <NotepadPlus><Project name>… and write;
// the ProjectPanelSaveError box on failure; the root renames to the file name.
- (BOOL)writeWorkSpace:(nullable const wchar_t *)projectFileName doUpdateGUI:(BOOL)doUpdateGUI;
- (BOOL)writeWorkSpace;
// saveWorkSpaceAs (:1266-1286) — the save dialog (+ workspaceExt filter), the
// saveCopyAs branch keeps the old path and the dirty flag.
- (BOOL)saveWorkSpaceAs:(BOOL)saveCopyAs;
// checkIfNeedSave (:240-270) — the ProjectPanelChanged yes/no/cancel box;
// false = the quit flow must stop (Cancel or a failed save).
- (BOOL)checkIfNeedSave;

// IsChild(_hSelf, GetFocus()) (NppCommands.cpp:1182) — Tier-3: YES when the
// window's first responder is the panel's own tree (or a subview of it, e.g.
// the inline label editor), i.e. the panel holds the keyboard focus and the
// caller hands it back to the editor before hiding the panel.
- (BOOL)ownsKeyboardFocus;
// enumWorkSpaceFiles (:516-547) — the Find-in-Projects file walk (the filter
// patterns match the node TEXT, the reference's tvItem.pszText, and the full
// paths come out of the file payload).
- (BOOL)enumWorkSpaceFiles:(nullable NppProjTreeNode *)tvFrom
                  patterns:(const std::vector<std::wstring> &)patterns
                 fileNames:(std::vector<std::wstring> &)fileNames;

// ---- the popup / toolbar command (ProjectPanel.cpp:980-1264) ---------------
- (void)popupMenuCmd:(int)cmdID;

// ---- the panel's own windows (Notepad_plus.cpp:7871-7920) ------------------
- (void)display:(BOOL)willBeShown;
- (void)display;
- (void)grabFocus;
- (void)setBackgroundColor:(COLORREF)bgColour;
- (void)setForegroundColor:(COLORREF)fgColor;
// NPPM_INTERNAL_REFRESHDARKMODE (:145-159) — the Phase-55 seam.
- (void)refreshDarkMode;

// ---- self-test seams --------------------------------------------------------
// The workspace root (TreeView::getRoot).
- (nullable NppProjTreeNode *)wsRoot;
// The live projects (the root's children).
- (NSArray<NppProjTreeNode *> *)projectNodes;
// PORT SEAM (Phase-48 suite): the first node whose display text is `name`,
// depth-first from the workspace root (the reference's suite code walks the
// control with TVGN_ROOT/TVGN_CHILD/TVGN_NEXT instead; the port walks the model).
- (nullable NppProjTreeNode *)findNodeNamed:(NSString *)name;
// The node type (getNodeType :841-868).
- (NppProjectNodeType)nodeTypeOf:(nullable NppProjTreeNode *)node;
// The selection (TreeView_GetSelection).
- (nullable NppProjTreeNode *)selection;
- (void)selectNode:(nullable NppProjTreeNode *)node;
// moveUp/moveDown (TreeView.cpp:613-627) — the swap of two adjacent siblings;
// returns YES when a swap happened (and the workspace went dirty, the
// popupMenuCmd :1078-1090 tail).
- (BOOL)moveUp:(NppProjTreeNode *)item;
- (BOOL)moveDown:(NppProjTreeNode *)item;
// The drop gate (TreeView::canBeDropped, TreeView.cpp:554-571) — exposed for
// the suite; the drag delegate applies it verbatim.
- (BOOL)canBeDropped:(nullable NppProjTreeNode *)draggedItem
             toTarget:(nullable NppProjTreeNode *)targetItem;
// The drag-out gate (TreeView::canDragOut — root and project images are in the
// canNotDragOutList, :131-133).
- (BOOL)canDragOut:(NppProjTreeNode *)item;

// The in-place label editor (TreeView_EditLabel :939 + TVN_ENDLABELEDIT
// :694-730). -editLabel: opens it (the reference's TVM_EDITLABEL, which drops
// any edit already open); -commitLabelEdit: is the ENDLABELEDIT hop with the
// typed text — nil is the cancelled edit (pszText == NULL, the name stays).
- (void)editLabel:(nullable NppProjTreeNode *)node;
- (void)commitLabelEdit:(nullable NSString *)newText;
// TreeView::expand (TVM_EXPAND TVE_EXPAND) — the seam the screenshot hook uses
// to show a whole workspace at once (the reference has no expand-all command:
// openWorkSpace expands only the root, :403).
- (void)expandNode:(nullable NppProjTreeNode *)node;

// The panel's outline view + the toolbar buttons (public for the QA hook).
@property (nonatomic, strong, readonly) NppProjOutlineView *treeView;
@property (nonatomic, strong, readonly) NSView *toolbarBand;

// The two halves of the tree's drag session, public for the suite (the panel is
// its own outline view's delegate). -pasteboardWriterForItem: is TVN_BEGINDRAG
// (TreeView::beginDrag, TreeView.cpp:473-493: canDragOut refuses the item, the
// accepted one becomes _draggedItem); -outlineView:acceptDrop:item:childIndex:
// is the WM_LBUTTONUP tail (ProjectPanel.cpp:163-167 → TreeView::dropItem,
// :523-552: the gate, moveTreeViewItem, the dirty flag, then the caret on the
// target). The suite passes a nil dragging info — only the drop position half
// of it is ever read, and the item argument stands for it.
- (nullable id)pasteboardWriterForItem:(id)item;
- (BOOL)outlineView:(NSOutlineView *)outlineView acceptDrop:(nullable id<NSDraggingInfo>)info
               item:(nullable id)item childIndex:(NSInteger)childIndex;

// The QA seam: show the menu the reference's WM_CONTEXTMENU handler
// (:192-218 → showContextMenu :870-890) picks for `node`'s type (workspace /
// project / folder / file). Unlike the Folder as Workspace tree there is no
// empty-space menu — showContextMenu pops only when the hit-test hits an item.
- (void)trackContextMenuForNode:(nullable NppProjTreeNode *)node;

// ---- PORT SEAMS (Phase-48 suite) --------------------------------------------
// Every messageBox the panel raises funnels through here; with the handler set
// the box is NOT shown and the handler's answer drives the verbatim branch
// (kProjectAskOk ignores the answer; the yes/no boxes expect 1 = Yes / 0 = No;
// the yes/no/cancel boxes 2 = Cancel / 1 = Yes / 0 = No). style mirrors
// MB_OK / MB_YESNO / MB_YESNOCANCEL.
@property (nonatomic, copy, nullable) NSInteger (^askHandler)(NSString *text, NSString *title, NppProjectAskStyle style);
// The "Add Files..." multi-file picker (:1304-1325) — the handler returns the
// chosen paths (nil = cancel) instead of the NSOpenPanel.
@property (nonatomic, copy, nullable) NSArray<NSString *> *(^filesPickerHandler)(void);
// The "Add Files from Directory..." folder picker (:1384-1406, getFolderName
// with the _selDirOfFilesFromDirDlg seed) — the handler returns the chosen
// directory (nil = cancel) instead of the NSOpenPanel.
@property (nonatomic, copy, nullable) NSString *(^folderPickerHandler)(NSString *initialDir);
// The FileRelocalizerDlg (:1408-1482) — the handler returns the new full path,
// or nil for Cancel (the reference's EndDialog(-1)).
@property (nonatomic, copy, nullable) NSString *(^relocalizerHandler)(NSString *initialPath);
// The Open Workspace picker (:1131-1133, CustomFileDialog::doOpenSingleFileDlg)
// — the handler returns the chosen file (nil = cancel) instead of the panel.
@property (nonatomic, copy, nullable) NSString *(^workspaceOpenHandler)(void);
// The Save Workspace As picker (:1266-1286, CustomFileDialog::doSaveDlg, seeded
// with the current workspace path) — the handler returns the chosen file (nil =
// cancel) instead of the panel.
@property (nonatomic, copy, nullable) NSString *(^workspaceSaveHandler)(NSString *seedPath);

@end

NS_ASSUME_NONNULL_END
