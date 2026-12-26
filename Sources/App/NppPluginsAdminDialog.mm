// NppPluginsAdminDialog.mm — see NppPluginsAdminDialog.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppPluginsAdminDialog.h"
#import "NppPluginBridge.h"	// Phase 112 — the install road and the Installed tab provenance
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import <Cocoa/Cocoa.h>
#include <dirent.h>
#include <sys/stat.h>

#include <algorithm>	// std::search (findStrNoCase)
#include <string>
#include <vector>
#include <wctype.h>		// towupper (the same case fold the reference uses)

#include "NppAppDefaults.h"
#include "NppCommon.h"
#include "NppFileStatus.h"
#include "NppPluginList.h"
#include "NppPluginsManager.h"
#include "NppUpdater.h"		// Phase 71 — the staged wingup trio (pluginsAdmin.cpp:367-376)
#include "Parameters.h"
#include "NppCommandDispatcher.h"
#include "NppDarkModeSupport.h"
#include "menuCmdID.h"	// IDM_FILE_EXIT (the exit gup used to follow)

namespace
{
	// pluginsAdmin.rc: IDD_PLUGINSADMIN_DLG DIALOGEX 0, 0, 500, 265.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 500 * kDLU;
	constexpr CGFloat kDlgH = 265 * kDLU;

	// create()'s two margins (pluginsAdmin.cpp:173-174): SM_CXEDGE and
	// _dpiManager.scale(13), i.e. one window edge and 13 px at 100 % scaling.
	constexpr CGFloat kMargeX = 1;
	constexpr CGFloat kMargeY = 13;
	constexpr CGFloat kScrollWidth = 15;	// SM_CXVSCROLL

	// create()'s column widths (:198-199): scale(100) and twice that.
	constexpr CGFloat kColVersion = 100;
	constexpr CGFloat kColPlugin = 200;

	// The reference's MAX_PATH guard in loadFromPluginInfos (:1051).
	constexpr size_t kMaxPath = 260;

	// pluginsAdmin.cpp:1004 — the fallback description of a plugin the index does
	// not know (the reference's doubled period included).
	const wchar_t *kUnknownPluginDescription =
		L"Information is not available for outdated or unregistered plugins..";

	NSString *W(const std::wstring &w)
	{
		return [NSString stringWithUTF8String:wstring2string(w).c_str()];
	}

	// GetModuleFileName(NULL) (pluginsAdmin.cpp:310/:408) — the running
	// application's own path, which the staged wingup command line names so
	// the helper can relaunch it. Tier-2: the bundle's MacOS binary (the same
	// counterpart the Debug Info dialog's binary-path line uses,
	// AboutDlg.cpp:326-329).
	std::wstring nppExecutablePath()
	{
		return string2wstring(std::string([[NSBundle mainBundle] executablePath].UTF8String ?: ""));
	}

	std::wstring NS2W(NSString *s)
	{
		return s ? string2wstring(std::string([s UTF8String])) : std::wstring();
	}

	// PathRemoveExtension (loadFromPluginInfos:1063-1065) on the package's file
	// name — the index's folder-name key.
	std::wstring cutExtension(const std::wstring &name)
	{
		const size_t dot = name.find_last_of(L'.');
		return dot == std::wstring::npos ? name : name.substr(0, dot);
	}

	// The five tab titles (create():158-162). The reference never renames them:
	// changeTabName (:538-548) has no caller, so the counts never appear and the
	// window title stays the .rc CAPTION.
	NSString *const kTabTitles[5] = {
		@"Available", @"Updates", @"Installed", @"Incompatible", @"Deactivated"
	};

	// pluginsAdmin.cpp:231 — the repository the link control opens.
	NSString *const kRepositoryURL = @"https://github.com/notepad-plus-plus/nppPluginList";
}

// The dialog's content view, in the reference's top-down dialog-unit layout
// (the house pattern: NppWindowsDialog.mm, NppUserDefineDialog.mm).
@interface NppPluginsAdminFlippedView : NSView
@end
@implementation NppPluginsAdminFlippedView
- (BOOL)isFlipped { return YES; }
@end

// The description panel (IDC_PLUGINADM_EDIT: ES_MULTILINE | ES_AUTOVSCROLL |
// ES_READONLY | WS_VSCROLL).
@interface NppPluginsAdminDescView : NSTextView
@end
@implementation NppPluginsAdminDescView
- (BOOL)isEditable { return NO; }
@end

@interface NppPluginsAdminDialog () <NSTableViewDataSource, NSTableViewDelegate, NSTabViewDelegate>
{
	NppCommandDispatcher *_dispatcher;

	NSWindow *_window;
	NSTabView *_tabView;
	NSTextField *_searchLabel;
	NSTextField *_searchEdit;
	NSTableView *_list;
	NSScrollView *_listScroll;
	NSTableColumn *_nameColumn;
	NSTableColumn *_versionColumn;
	NSTextView *_descEdit;
	NSTextField *_versionStatic;
	NSTextField *_versionNumberStatic;
	NSButton *_repoLink;
	NSButton *_nextButton;
	NSButton *_installButton;
	NSButton *_updateButton;
	NSButton *_removeButton;
	NSButton *_deactivateButton;
	NSButton *_activateButton;
	NSButton *_closeButton;

	NppPluginViewList *_lists[5];

	std::wstring _pluginListFullPath;	// the ctor's _pluginListFullPath (:272-280)
	std::wstring _pluginListVersion;	// loadFromJson's verStr, shown at :227-228

	BOOL _created;
	BOOL _centered;
	NSInteger _currentTab;
	BOOL _syncingSelection;
	BOOL _syncingTab;
	NSColor *_styleFg;		// create()'s getCurrentDefaultFgColor (:195)
	NSColor *_styleBg;		// create()'s getCurrentDefaultBgColor (:196)
}
@end

@implementation NppPluginsAdminDialog

- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher
{
	self = [super init];
	if (!self)
		return nil;
	_dispatcher = dispatcher;
	_currentTab = 0;

	for (int i = 0; i < 5; ++i)
		_lists[i] = new NppPluginViewList();

	// PluginsAdminDlg::PluginsAdminDlg (:263-281). The reference's other half
	// derives the gup.exe path; the port has no updater, so only the plugin-list
	// path is computed. Tier-3: the reference reads the JSON out of
	// nppPluginList.dll's resource in release builds and out of
	// nppPluginList.json in debug ones; the port has the JSON form only.
	_pluginListFullPath = nppAppDefaults()._pluginConfigDir;
	pathAppend(_pluginListFullPath, L"nppPluginList.json");

	return self;
}

- (void)dealloc
{
	for (int i = 0; i < 5; ++i)
		delete _lists[i];
}

// ---- the reference's create() (:147-234) -----------------------------------

- (void)createControls
{
	if (_created)
		return;
	_created = YES;

	// WS_POPUP | WS_CAPTION | WS_SYSMENU — no WS_THICKFRAME, so the window is
	// not resizable.
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Plugins Admin"];		// CAPTION (rc:25)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppPluginsAdminFlippedView *content =
		[[NppPluginsAdminFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// _tab.init + insertAtEnd × 5 (:156-168), reSizeTo(the client rect with its
	// bottom moved to the description panel's bottom + margeY) (:154-177). The
	// reference's tab control sits behind the search row and the list, which are
	// its siblings; the port keeps the same order, so the tab view is the
	// background and the controls below are added on top of it.
	_tabView = [[NSTabView alloc] initWithFrame:
		NSMakeRect(0, 0, kDlgW, 250.5 + 90 + kMargeY)];
	[_tabView setDelegate:self];
	for (int i = 0; i < 5; ++i)
	{
		NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:kTabTitles[i]];
		[item setLabel:kTabTitles[i]];
		[item setView:[[NppPluginsAdminFlippedView alloc] initWithFrame:NSZeroRect]];
		[_tabView addTabViewItem:item];
	}
	[content addSubview:_tabView];

	// The list (initListView × 5, :202-221). One table, re-bound per tab: the
	// reference shows exactly one of its five lists at a time.
	//
	// listRect (:180-188) — the description panel's box grown by one edge on the
	// left, by a scroll bar plus one edge on the right, and by margeY above and
	// below, from just under the search row to just above the panel. The
	// reference's right edge lands past the client area (its list is a child of
	// the tab control, whose own client rect is inset); the port clamps to the
	// dialog, which is where the reference's list ends up on screen.
	const NSRect descRect = NSMakeRect(8 * kDLU, 167 * kDLU, 484 * kDLU, 60 * kDLU);
	const NSRect searchRect = NSMakeRect(69 * kDLU, 19 * kDLU, 150 * kDLU, 12 * kDLU);
	CGFloat listLeft = descRect.origin.x - kMargeX;
	CGFloat listRight = descRect.origin.x + descRect.size.width + kScrollWidth + kMargeX;
	if (listRight > kDlgW - kMargeX)
		listRight = kDlgW - kMargeX;
	const NSRect listRect = NSMakeRect(listLeft, searchRect.origin.y + searchRect.size.height + kMargeY,
	                                   listRight - listLeft,
	                                   descRect.origin.y - kMargeY - (searchRect.origin.y + searchRect.size.height + kMargeY));

	_listScroll = [[NSScrollView alloc] initWithFrame:listRect];
	[_listScroll setBorderType:NSBezelBorder];
	[_listScroll setHasVerticalScroller:YES];
	[_listScroll setHasHorizontalScroller:NO];
	[_listScroll setAutohidesScrollers:NO];

	_list = [[NSTableView alloc] initWithFrame:listRect];
	[_list setStyle:NSTableViewStylePlain];
	[_list setAllowsMultipleSelection:NO];		// LVS_SINGLESEL
	[_list setAllowsEmptySelection:YES];
	[_list setAllowsColumnResizing:YES];
	[_list setColumnAutoresizingStyle:NSTableViewNoColumnAutoresizing];
	[_list setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleRegular];
											// LVS_EX_FULLROWSELECT
	[_list setUsesAlternatingRowBackgroundColors:NO];
	[_list setRowSizeStyle:NSTableViewRowSizeStyleSmall];
	[_list setDataSource:self];
	[_list setDelegate:self];

	// The two columns, named by the localization defaults (create():192-204 —
	// "Plugin" and "Version", which changeColumnName would swap for the
	// localized strings the port does not load yet).
	_nameColumn = [[NSTableColumn alloc] initWithIdentifier:@"plugin"];
	_nameColumn.width = kColPlugin;			// szColName = szColVer * 2
	_nameColumn.title = @"Plugin";
	_nameColumn.resizingMask = NSTableColumnUserResizingMask;
	[_list addTableColumn:_nameColumn];

	_versionColumn = [[NSTableColumn alloc] initWithIdentifier:@"version"];
	_versionColumn.width = kColVersion;		// szColVer = scale(100)
	_versionColumn.title = @"Version";
	_versionColumn.resizingMask = NSTableColumnUserResizingMask;
	[_list addTableColumn:_versionColumn];

	[_listScroll setDocumentView:_list];
	[content addSubview:_listScroll];

	// Search: + the edit + Next (:1536-1538 wires Next to searchInPlugins).
	_searchLabel = [self staticAt:NSMakeRect(16 * kDLU, 20 * kDLU, 50 * kDLU, 8 * kDLU)
		                    title:@"Search:" align:NSTextAlignmentRight];
	_searchEdit = [[NSTextField alloc] initWithFrame:searchRect];
	[_searchEdit setPlaceholderString:@""];
	[content addSubview:_searchEdit];

	_nextButton = [self buttonAt:NSMakeRect(222 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                       title:@"Next" action:@selector(searchNextClicked)];

	// The four command buttons. Install / Update / Remove share the .rc's x = 432
	// column and Deactivate / Activate share x = 368, because switchDialog shows
	// one of each pair at a time (:1370-1401).
	_installButton = [self buttonAt:NSMakeRect(432 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                          title:@"Install" action:@selector(installClicked)];
	_updateButton = [self buttonAt:NSMakeRect(432 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                          title:@"Update" action:@selector(updateClicked)];
	_removeButton = [self buttonAt:NSMakeRect(432 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                          title:@"Remove" action:@selector(removeClicked)];
	_deactivateButton = [self buttonAt:NSMakeRect(368 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                              title:@"Deactivate" action:@selector(deactivateClicked)];
	_activateButton = [self buttonAt:NSMakeRect(368 * kDLU, 18 * kDLU, 60 * kDLU, 14 * kDLU)
	                              title:@"Activate" action:@selector(activateClicked)];

	// The description panel (IDC_PLUGINADM_EDIT, rc:36).
	NSScrollView *descScroll = [[NSScrollView alloc] initWithFrame:descRect];
	[descScroll setBorderType:NSBezelBorder];
	[descScroll setHasVerticalScroller:YES];		// WS_VSCROLL
	[descScroll setHasHorizontalScroller:NO];
	_descEdit = [[NppPluginsAdminDescView alloc] initWithFrame:
		NSMakeRect(0, 0, descRect.size.width, descRect.size.height)];
	[_descEdit setEditable:NO];
	[_descEdit setRichText:NO];
	[_descEdit setVerticallyResizable:YES];
	[_descEdit setHorizontallyResizable:NO];
	[_descEdit setAutoresizingMask:NSViewNotSizable];
	[_descEdit setTextContainerInset:NSMakeSize(2, 2)];
	[((NSTextView *)_descEdit).textContainer setWidthTracksTextView:YES];
	[descScroll setDocumentView:_descEdit];
	[content addSubview:descScroll];

	// The plugin-list version + the repository link (rc:37-39, create():227-231).
	_versionStatic = [self staticAt:NSMakeRect(348 * kDLU, 234 * kDLU, 120 * kDLU, 8 * kDLU)
	                          title:@"Plugin list version:" align:NSTextAlignmentRight];
	_versionNumberStatic = [self staticAt:NSMakeRect(467 * kDLU, 234 * kDLU, 22 * kDLU, 8 * kDLU)
	                                title:@"" align:NSTextAlignmentRight];
	[_versionNumberStatic setStringValue:W(_pluginListVersion)];

	// SysLink (_repoLink, create():230-231) — the URL as clickable link text.
	// Tier-2: an attributed string with the link colour and underline is the
	// AppKit rendering of the same thing; NSWorkspace opens it (below).
	_repoLink = [[NSButton alloc] initWithFrame:
		NSMakeRect(369 * kDLU, 247 * kDLU, 120 * kDLU, 14 * kDLU)];
	[_repoLink setButtonType:NSButtonTypeMomentaryChange];
	[_repoLink setBezelStyle:NSBezelStyleInline];
	{
		NSDictionary *linkAttrs = @{
			NSForegroundColorAttributeName: [NSColor linkColor],
			NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle),
			NSFontAttributeName: [NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
		};
		[_repoLink setAttributedTitle:[[NSAttributedString alloc]
			initWithString:kRepositoryURL attributes:linkAttrs]];
	}
	[_repoLink setTarget:self];
	[_repoLink setAction:@selector(openRepositoryLink)];
	// Not a Tab stop, because the reference's is not one: IDC_PLUGINLIST_ADDR is an RTEXT
	// (pluginsAdmin.rc:38) and URLCtrl::create only adds SS_NOTIFY to it (URLCtrl.cpp:33),
	// which makes it clickable without putting it in the dialog's tab order. Same reasoning
	// and same measurement as NppUserDefineDialog's -linkButton:inPage:frame:.
	[_repoLink setRefusesFirstResponder:YES];
	[content addSubview:_repoLink];

	// Close (IDCANCEL, rc:40).
	_closeButton = [self buttonAt:NSMakeRect(220 * kDLU, 245 * kDLU, 60 * kDLU, 14 * kDLU)
	                        title:@"Close" action:@selector(closeClicked)];
	_closeButton.keyEquivalent = @"\033";

	[self applyStyleColours];

	// switchDialog(0) (:223) — the reference's create() ends on the Available tab.
	[self switchDialog:0];

	// goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) (:233).
	if (!_centered)
	{
		_centered = YES;
		[_window center];
	}
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title action:(SEL)action
{
	NSButton *b = [[NSButton alloc] initWithFrame:frame];
	[b setTitle:title];
	[b setBezelStyle:NSBezelStyleRounded];
	[b setTarget:self];
	[b setAction:action];
	[[_window contentView] addSubview:b];
	return b;
}

- (NSTextField *)staticAt:(NSRect)frame title:(NSString *)title align:(NSTextAlignment)align
{
	NSTextField *t = [[NSTextField alloc] initWithFrame:frame];
	[t setBezeled:NO];
	[t setDrawsBackground:NO];
	[t setEditable:NO];
	[t setSelectable:NO];
	[t setAlignment:align];
	[t setStringValue:title];
	[[_window contentView] addSubview:t];
	return t;
}

// create()'s ListView_SetBkColor / SetTextColor pair (:195-196, :207-209) — the
// current default style's colours, the same pair the function-list and document-
// list panels use. NSTableView has no text colour of its own (Win32's list view
// paints its own rows), so the colours are recorded here and applied to the
// cells the table asks for, and to the description panel directly.
- (void)applyStyleColours
{
	const COLORREF fg = NppParameters::getInstance().getCurrentDefaultFgColor();
	const COLORREF bg = NppParameters::getInstance().getCurrentDefaultBgColor();
	_styleFg = (fg == 0) ? nil : nppDarkModeNSColor(fg);
	_styleBg = (bg == 0) ? nil : nppDarkModeNSColor(bg);
	if (!_styleFg && !_styleBg)
		return;			// the styler has not run yet — stay on the system colours

	[_list setBackgroundColor:_styleBg ?: [NSColor controlBackgroundColor]];
	[_list setGridColor:_styleBg ?: [NSColor controlBackgroundColor]];
	[_descEdit setBackgroundColor:_styleBg ?: [NSColor textBackgroundColor]];
	if (_styleFg)
		[_descEdit setTextColor:_styleFg];
}

// ---- doDialog / showWindow -------------------------------------------------

- (BOOL)isCreated
{
	return _created;
}

- (BOOL)isWindowVisible
{
	return _window != nil && [_window isVisible];
}

// doDialog (pluginsAdmin.h:150-158) — create on first use, then display. The
// first-time updateList() is the caller's (NppCommands.cpp:3483-3489).
- (void)doDialog
{
	[self createControls];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
}

- (void)showWindow
{
	[self createControls];
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
}

- (void)closeClicked
{
	[_window orderOut:nil];
}

- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[_window orderOut:nil];
	return NO;
}

// ---- initFromJson (:787-873) -----------------------------------------------

- (BOOL)initFromJson
{
	std::vector<NppPluginUpdateInfo*> records;
	std::wstring verStr;
	if (!nppPluginListLoadFromFile(_pluginListFullPath, records, verStr))
		return false;

	// loadFromJson(_availableList._list, _pluginListVersion, j) (:872) — the
	// records land in the model without rows; initAvailablePluginsViewFromList
	// is what turns the compatible ones into rows.
	for (NppPluginUpdateInfo* pi : records)
		_lists[NppPluginAdminListAvailable]->addRecordFromIndex(pi);
	_pluginListVersion = verStr;

	if (_created)
		[_versionNumberStatic setStringValue:W(_pluginListVersion)];
	return true;
}

- (NSString *)pluginListVersionText
{
	return W(_pluginListVersion);
}

- (NSString *)repositoryURL
{
	return kRepositoryURL;
}

- (void)openRepositoryLink
{
	// ShellExecute on the SysLink's URL. Tier-2: NSWorkspace (the same mapping
	// AppDelegate.mm:18286-18301 documents).
	[[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:kRepositoryURL]];
}

// ---- updateList (:875-890) -------------------------------------------------

- (BOOL)updateList
{
	[self initAvailablePluginsViewFromList];
	[self initIncompatiblePluginList];
	[self loadFromPluginInfos];
	[self initDisabledPluginList];

	if (_created)
	{
		[_list reloadData];
		[self switchDialog:_currentTab];
	}
	return true;
}

// The Notepad++ side of every compatibility test (:895-899). Tier-3: the
// reference reads its own file-version resource; the port reads the version
// string it publishes for itself.
- (NppVersion)nppVersion
{
	NppVersion nppVer;
	nppVer.setVersionFromString(nppAppDefaults()._nppVersionString);
	return nppVer;
}

// :893-919 — one row per index record this Notepad++ can load.
- (BOOL)initAvailablePluginsViewFromList
{
	const NppVersion nppVer = [self nppVersion];
	NppPluginViewList *available = _lists[NppPluginAdminListAvailable];

	for (NppPluginUpdateInfo *i : available->records())
	{
		const bool isCompatible = nppVer.isCompatibleTo(i->_nppCompatibleVersions.first,
		                                                i->_nppCompatibleVersions.second);
		if (isCompatible)
			available->addRowForRecord(i);
	}
	return YES;
}

// :922-943 — the loader already filtered these out; every record gets a row.
- (BOOL)initIncompatiblePluginList
{
	NppPluginViewList *incompatible = _lists[NppPluginAdminListIncompatible];
	for (NppPluginUpdateInfo *i : incompatible->records())
		incompatible->addRowForRecord(i);
	return YES;
}

// :1043-1105 — the loaded plugins become the Installed list, leave the Available
// list, and join the Updates list when their on-disk version is older than the
// index's.
- (BOOL)loadFromPluginInfos
{
	NppPluginsManager *manager = _dispatcher ? [_dispatcher pluginsManager] : nullptr;
	if (!manager)
		return NO;

	NppPluginViewList *available = _lists[NppPluginAdminListAvailable];
	NppPluginViewList *installed = _lists[NppPluginAdminListInstalled];
	NppPluginViewList *updates = _lists[NppPluginAdminListUpdates];
	NppPluginViewList *incompatible = _lists[NppPluginAdminListIncompatible];

	// Search from loaded plugins, if loaded plugins are in the available list,
	// add them into installed plugins list, and hide them from the available list
	for (const LoadedDllInfo &i : manager->loadedDlls())
	{
		if (i._fileName.length() >= kMaxPath)
			continue;

		// user file name (without ext. to find whole info in available list
		const std::wstring fnNoExt = cutExtension(i._fileName);

		int listIndex;
		NppPluginUpdateInfo *foundInfo = available->findPluginInfoFromFolderName(fnNoExt, listIndex);
		if (!foundInfo)
		{
			installed->pushBack(new NppPluginUpdateInfo(i._fullFilePath, i._fileName));
		}
		else
		{
			// Add new updated info to installed list
			NppPluginUpdateInfo *pui = new NppPluginUpdateInfo(*foundInfo);
			pui->_fullFilePath = i._fullFilePath;
			pui->_version.setVersionFrom(i._fullFilePath);
			installed->pushBack(pui);

			// Hide it from the available list
			available->hideFromListIndex(listIndex);

			// if the installed plugin version is smaller than the one on the available list,
			// put it in the update list as well.
			if (pui->_version < foundInfo->_version)
				updates->pushBack(new NppPluginUpdateInfo(*foundInfo));
		}
	}

	// Search from unloaded incompatible plugins
	for (size_t j = 0, nb = incompatible->nbItem(); j < nb; j++)
	{
		const NppPluginUpdateInfo *incompatiblePluginInfo = incompatible->getPluginInfoFromUiIndex(j);
		int listIndex;
		NppPluginUpdateInfo *foundInfoOfAvailable =
			available->findPluginInfoFromFolderName(incompatiblePluginInfo->_folderName, listIndex);

		if (foundInfoOfAvailable)
		{
			// if the incompatible plugin version is smaller than the one on the available list, put it in the update list
			if (foundInfoOfAvailable->_version > incompatiblePluginInfo->_version)
			{
				// Hide it from the available list
				available->hideFromListIndex(listIndex);

				updates->pushBack(new NppPluginUpdateInfo(*foundInfoOfAvailable));
			}
		}
	}

	// Phase 112 — provenance: a bridged plugin is not a native bundle, so the
	// manager never lists it. Its row is added here from the bridge's own
	// registration, marked on the display name, so the Installed tab shows
	// what is installed and of which kind — the marker is the claim.
	for (NSDictionary *b in [NppPluginBridge.shared installedBridged])
	{
		std::wstring nm = string2wstring(std::string(((NSString *)b[@"name"]).UTF8String ?: "?"));
		std::wstring path = string2wstring(std::string(((NSString *)b[@"path"]).UTF8String ?: ""));
		installed->pushBack(new NppPluginUpdateInfo(path, nm + L" [bridged]"));
	}

	return YES;
}

// :960-1041 — one entry per folder of <root>/disabled. The reference's
// plugins\disabled\Name\Name.dll becomes the port's
// <root>/disabled/Name.bundle (Tier-2, and the layout the Phase-63 loader's
// disablePluginPackage writes).
- (BOOL)initDisabledPluginList
{
	std::wstring disabledRootDir = nppAppDefaults()._pluginRootDir;
	pathAppend(disabledRootDir, L"disabled");

	if (!nppDoesDirectoryExist(disabledRootDir.c_str()))
		return YES;		// nothing has been deactivated yet - not an error

	const std::string disabledUtf8 = wstring2string(disabledRootDir);
	DIR *d = opendir(disabledUtf8.c_str());
	if (!d)
		return YES;

	NppPluginViewList *available = _lists[NppPluginAdminListAvailable];
	NppPluginViewList *installed = _lists[NppPluginAdminListInstalled];
	NppPluginViewList *disabled = _lists[NppPluginAdminListDisabled];
	NppPluginViewList *updates = _lists[NppPluginAdminListUpdates];

	std::vector<std::wstring> entries;
	while (const dirent *ent = readdir(d))
	{
		const std::wstring name = string2wstring(std::string(ent->d_name));
		if (name == L"." || name == L"..")
			continue;

		std::wstring full = disabledRootDir;
		pathAppend(full, name);
		struct stat st{};
		if (stat(wstring2string(full).c_str(), &st) != 0 || !S_ISDIR(st.st_mode))
			continue;
		entries.push_back(name);
	}
	closedir(d);

	for (const std::wstring &entry : entries)
	{
		// The index's key is the plugin's own name; the package's is that name
		// plus the bundle suffix.
		const std::wstring folderName = cutExtension(entry);

		NppPluginUpdateInfo *pui = nullptr;

		int availListIndex = 0;
		NppPluginUpdateInfo *foundInAvailable = available->findPluginInfoFromFolderName(folderName, availListIndex);

		if (foundInAvailable)
		{
			// reuse the descriptive metadata already loaded from nppPluginList
			pui = new NppPluginUpdateInfo(*foundInAvailable);

			// a deactivated plugin is still, in a broader sense, "installed" -
			// don't also offer it for install on the Available tab
			available->hideFromListIndex(availListIndex);
		}
		else
		{
			pui = new NppPluginUpdateInfo();
			pui->_displayName = folderName;
			pui->_description = kUnknownPluginDescription;
		}
		pui->_folderName = folderName;

		std::wstring packagePath = disabledRootDir;
		pathAppend(packagePath, entry);

		if (nppDoesDirectoryExist(packagePath.c_str()))
		{
			pui->_fullFilePath = packagePath;
			pui->_version.setVersionFrom(packagePath);

			// same mechanism as the Installed tab: if the on-disk version is older
			// than the one in the plugin list, surface it on the Updates tab too
			// but only if this plugin has no active (loaded) copy in _installedList.
			int installedListIndex = 0;
			bool hasActiveInstalledCopy =
				(installed->findPluginInfoFromFolderName(folderName, installedListIndex) != nullptr);

			if (!hasActiveInstalledCopy && foundInAvailable &&
			    pui->_version < foundInAvailable->_version)
			{
				updates->pushBack(new NppPluginUpdateInfo(*foundInAvailable));
			}
		}
		// else: no package found on disk (unusual) - keep the entry anyway so the
		// user can still see it and Activate/Remove it from the UI

		disabled->pushBack(pui);
	}

	return YES;
}

// ---- switchDialog (:1282-1440) ---------------------------------------------

- (void)switchDialog:(NSInteger)indexToSwitch
{
	if (indexToSwitch < 0 || indexToSwitch > 4)
		return;
	_currentTab = indexToSwitch;

	if (_created)
	{
		_syncingTab = YES;
		if ([_tabView indexOfTabViewItem:[_tabView selectedTabViewItem]] != indexToSwitch)
			[_tabView selectTabViewItemAtIndex:indexToSwitch];
		_syncingTab = NO;

		[_list reloadData];
		// The freshly shown list has no selection — the reference's ListView is
		// per-tab and a tab switch never carries one over, which is why the
		// description panel below goes empty (:1368 with an empty desc).
		[_list selectRowIndexes:[NSIndexSet indexSet] byExtendingSelection:NO];

		// The description panel keeps the row the reference would have had
		// selected when the tab appeared (:1296-1355).
		[_descEdit setString:@""];
	}

	const NSInteger tab = indexToSwitch;
	const bool showAvailable = tab == NppPluginAdminListAvailable;
	const bool showUpdate = tab == NppPluginAdminListUpdates;
	const bool showInstalled = tab == NppPluginAdminListInstalled;
	const bool showIncompatibile = tab == NppPluginAdminListIncompatible;
	const bool showDisabled = tab == NppPluginAdminListDisabled;

	const bool hasChecked = _lists[tab]->getCheckedIndexes().size() > 0;

	// Install: only the Available tab, and only enabled with a tick (:1376-1382).
	// PORT DEVIATION — see the header: the port does not download and run
	// third-party machine code, so Install and Update stay visible but inert.
	[_installButton setHidden:!showAvailable];
	[_installButton setEnabled:NO];

	[_updateButton setHidden:!showUpdate];
	[_updateButton setEnabled:NO];

	// IDC_PLUGINADM_REMOVE is shared by 3 tabs: Installed, Incompatible, Disabled
	const bool showRemove = showInstalled || showIncompatibile || showDisabled;
	[_removeButton setHidden:!showRemove];
	[_removeButton setEnabled:showRemove && hasChecked];

	// Installed tab drives two buttons at once: Remove and Deactivate
	[_deactivateButton setHidden:!showInstalled];
	[_deactivateButton setEnabled:showInstalled && hasChecked];

	// Disabled tab drives two buttons at once: Activate and Remove
	[_activateButton setHidden:!showDisabled];
	[_activateButton setEnabled:showDisabled && hasChecked];
}

- (NSInteger)currentTab
{
	return _currentTab;
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)tabViewItem
{
	// TCN_SELCHANGE (:1573-1581) — the user clicked a tab. switchDialog drives the
	// same selection when it is the caller that moved the tab, so ignore the
	// notification that follows.
	if (_syncingTab)
		return;
	[self switchDialog:[tabView indexOfTabViewItem:tabViewItem]];
	// The page changed, so the controls on screen did: the five list views are one per
	// tab and only the selected one is shown (pluginsAdmin.cpp:202-222, initListView per
	// list), and the tab view re-points the relay AppKit owns inside itself. Same reason
	// as NppUserDefineDialog's -tabView:didSelectTabViewItem:.
	NppInstallDialogKeyLoop(_window);
}

// ---- the table (the five SysListView32s) -----------------------------------

- (NppPluginViewList *)listForTab:(NSInteger)tab
{
	return (tab >= 0 && tab <= 4) ? _lists[tab] : nullptr;
}

- (NSInteger)rowCountForTab:(NSInteger)tab
{
	NppPluginViewList *l = [self listForTab:tab];
	return l ? static_cast<NSInteger>(l->nbItem()) : 0;
}

- (NSInteger)recordCountForTab:(NSInteger)tab
{
	NppPluginViewList *l = [self listForTab:tab];
	return l ? static_cast<NSInteger>(l->nbRecord()) : 0;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return [self rowCountForTab:_currentTab];
}

- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column tab:(NSInteger)tab
{
	NppPluginViewList *l = [self listForTab:tab];
	if (!l)
		return @"";
	const NppPluginUpdateInfo *pi = l->getPluginInfoFromUiIndex(static_cast<size_t>(row));
	if (!pi)
		return @"";
	// addLine's two values (pushBack :591-599) — the display name and the
	// version's own toString() form.
	return column == 0 ? W(pi->_displayName) : W(pi->_version.toString());
}

- (NSTableCellView *)tableView:(NSTableView *)tableView
	   viewForTableColumn:(NSTableColumn *)tableColumn
		      row:(NSInteger)row
{
	const bool isName = [tableColumn isEqual:_nameColumn];

	if (!isName)
	{
		NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, tableColumn.width, tableView.rowHeight)];
		NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(2, 0, cell.frame.size.width - 4, cell.frame.size.height)];
		[field setBezeled:NO];
		[field setDrawsBackground:NO];
		[field setEditable:NO];
		[field setSelectable:NO];
		[field setStringValue:[self textAtRow:row column:1 tab:_currentTab]];
		if (_styleFg)
			[field setTextColor:_styleFg];	// ListView_SetTextColor (:209)
		[cell addSubview:field];
		cell.textField = field;
		return cell;
	}

	// LVS_EX_CHECKBOXES — the check box lives in the first column, in front of
	// the item's own text.
	NppPluginViewList *l = [self listForTab:_currentTab];
	NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, tableColumn.width, tableView.rowHeight)];
	NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, cell.frame.size.width - 4, cell.frame.size.height)];
	[box setButtonType:NSButtonTypeSwitch];
	[box setTitle:[self textAtRow:row column:0 tab:_currentTab]];
	[box setState:(l && l->isChecked(static_cast<size_t>(row))) ? NSControlStateValueOn : NSControlStateValueOff];
	[box setTarget:self];
	[box setAction:@selector(rowCheckboxClicked:)];
	[box setTag:row];
	[cell addSubview:box];
	[cell setObjectValue:@([box state] == NSControlStateValueOn)];
	return cell;
}

- (void)applyCheckButtonEnablePass
{
	// LVN_ITEMCHANGED's state-image branch (:1624-1646). The reference enables
	// the TWO buttons its tab names — the left and the right one by physical
	// position — and nothing else, so the tab decides which those are (:1593-1619:
	// Available → Install, Updates → Update, Installed → Deactivate + Remove,
	// Deactivated → Activate + Remove, Incompatible → the shared Remove).
	NppPluginViewList *l = [self listForTab:_currentTab];
	const BOOL showButton = l && l->getCheckedIndexes().size() > 0;

	NSButton *left = nil;
	NSButton *right = nil;
	switch (_currentTab)
	{
		case NppPluginAdminListAvailable:	left = _installButton; break;
		case NppPluginAdminListUpdates:		left = _updateButton; break;
		case NppPluginAdminListInstalled:	left = _deactivateButton; right = _removeButton; break;
		case NppPluginAdminListDisabled:	left = _activateButton;  right = _removeButton; break;
		default:							left = _removeButton; break;	// Incompatible
	}

	// Install and Update stay inert whatever the tick says — the port does not
	// download and run third-party code (the phase's one documented deviation,
	// see the header).
	if (left && left != _installButton && left != _updateButton)
		[left setEnabled:showButton];
	if (right)
		[right setEnabled:showButton];
}

- (void)rowCheckboxClicked:(NSButton *)sender
{
	NppPluginViewList *l = [self listForTab:_currentTab];
	if (!l)
		return;
	const NSInteger row = [sender tag];
	l->setChecked(static_cast<size_t>(row), [sender state] == NSControlStateValueOn);
	[self applyCheckButtonEnablePass];
}

- (BOOL)isCheckedAtRow:(NSInteger)row tab:(NSInteger)tab
{
	NppPluginViewList *l = [self listForTab:tab];
	return l ? l->isChecked(static_cast<size_t>(row)) : NO;
}

- (void)setChecked:(BOOL)isChecked atRow:(NSInteger)row tab:(NSInteger)tab
{
	NppPluginViewList *l = [self listForTab:tab];
	if (l)
	{
		l->setChecked(static_cast<size_t>(row), isChecked);
		if (_created && tab == _currentTab)
		{
			// A check change reaches the reference as LVN_ITEMCHANGED, which is
			// also what re-enables the tab's buttons — so the seam does both, the
			// way a click does.
			[_list reloadData];
			[self applyCheckButtonEnablePass];
		}
	}
}

- (NSInteger)selectedRow
{
	// ListView::getSelectedIndex (the search's starting point).
	return _created ? [_list selectedRow] : -1;
}

- (void)clearSelection
{
	if (_created)
		[_list deselectAll:nil];
}

- (void)setSelection:(NSInteger)row
{
	if (!_created)
		return;
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[_list scrollRowToVisible:row];
}

- (void)setSearchText:(NSString *)text
{
	[_searchEdit setStringValue:text ?: @""];
}

// LVN_ITEMCHANGED's LVIS_SELECTED branch (:1647-1652) — the panel shows the
// selected plugin's describe(), except on the Incompatible tab, which shows the
// bare description.
- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
	if (_syncingSelection)
		return;
	const NSInteger row = [_list selectedRow];
	if (row < 0)
		return;

	NppPluginViewList *l = [self listForTab:_currentTab];
	const NppPluginUpdateInfo *pi = l ? l->getPluginInfoFromUiIndex(static_cast<size_t>(row)) : nullptr;
	if (!pi)
		return;

	const std::wstring desc = _currentTab == NppPluginAdminListIncompatible
		? pi->_description : pi->describe();
	[_descEdit setString:[self descriptionTextFor:desc]];
}

// Tier-1: the reference's texts are built with "\r\n" (a Win32 edit's line
// break); an NSTextView would draw the pair as two, so the panel receives the
// single break. The model keeps the reference's bytes.
- (NSString *)descriptionTextFor:(const std::wstring &)text
{
	return [W(text) stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
}

- (NSString *)descriptionText
{
	return [_descEdit string] ?: @"";
}

// ---- searchInPlugins (:1237-1280) ------------------------------------------

// findStrNoCase (:92-100) — the case-insensitive substring test, towupper per
// character, verbatim.
static bool findStrNoCase(const std::wstring &strHaystack, const std::wstring &strNeedle)
{
	if (strNeedle.empty())
		return true;
	auto it = std::search(
		strHaystack.begin(), strHaystack.end(),
		strNeedle.begin(), strNeedle.end(),
		[](wchar_t ch1, wchar_t ch2) { return towupper(ch1) == towupper(ch2); }
	);
	return (it != strHaystack.end());
}

// isFoundInListFromIndex (:102-112) — one row, in one of its two parts.
static bool isFoundInListFromIndex(const NppPluginViewList &inWhichList, NSInteger index,
                                   const std::wstring &str2search, bool inWhichPart)
{
	const NppPluginUpdateInfo *pi = inWhichList.getPluginInfoFromUiIndex(static_cast<size_t>(index));
	if (!pi)
		return false;
	std::wstring searchIn;
	if (inWhichPart == false)	// _inNames
		searchIn = pi->_displayName;
	else				// inDescs
		searchIn = pi->_description;

	return findStrNoCase(searchIn, str2search);
}

// searchFromCurrentSel (:114-145) — from the selection (or from 0), wrapping
// around; isNextMode starts at the row after the selection.
static long searchFromCurrentSel(const NppPluginViewList &inWhichList, const std::wstring &str2search,
                                 bool inWhichPart, bool isNextMode, NSInteger currentIndex)
{
	const NSInteger nbItem = static_cast<NSInteger>(inWhichList.nbItem());
	if (currentIndex == -1)
	{
		// no selection, let's search from 0 to the end
		for (NSInteger i = 0; i < nbItem; ++i)
		{
			if (isFoundInListFromIndex(inWhichList, i, str2search, inWhichPart))
				return static_cast<long>(i);
		}
	}
	else // with selection, let's search from currentIndex
	{
		// from current position to the end
		for (NSInteger i = currentIndex + (isNextMode ? 1 : 0); i < nbItem; ++i)
		{
			if (isFoundInListFromIndex(inWhichList, i, str2search, inWhichPart))
				return static_cast<long>(i);
		}

		// from to beginning to current position
		for (NSInteger i = 0; i < currentIndex + (isNextMode ? 1 : 0); ++i)
		{
			if (isFoundInListFromIndex(inWhichList, i, str2search, inWhichPart))
				return static_cast<long>(i);
		}
	}
	return -1;
}

- (BOOL)searchInPlugins:(BOOL)isNextMode
{
	// The reference reads the field through GetDlgItemText into a 256-wchar
	// buffer (:1239-1241); the port reads the control's string directly, and the
	// two-character minimum is the only rule that survives.
	const std::wstring txt2search = NS2W([_searchEdit stringValue]);
	if (txt2search.length() < 2)
		return NO;

	NppPluginViewList *inWhichList = [self listForTab:_currentTab];
	if (!inWhichList)
		return NO;

	const NSInteger current = [self selectedRow];

	long foundIndex = searchFromCurrentSel(*inWhichList, txt2search, false, isNextMode, current);
	if (foundIndex == -1)
		foundIndex = searchFromCurrentSel(*inWhichList, txt2search, true, isNextMode, current);

	if (foundIndex == -1)
		return NO;

	// setSelection(foundIndex) (:1277)
	_syncingSelection = YES;
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:static_cast<NSUInteger>(foundIndex)]
	    byExtendingSelection:NO];
	[_list scrollRowToVisible:foundIndex];
	_syncingSelection = NO;

	const NppPluginUpdateInfo *pi = inWhichList->getPluginInfoFromUiIndex(static_cast<size_t>(foundIndex));
	const std::wstring desc = _currentTab == NppPluginAdminListIncompatible
		? pi->_description : pi->describe();
	[_descEdit setString:[self descriptionTextFor:desc]];
	return YES;
}

- (void)searchNextClicked
{
	// IDC_PLUGINADM_RESEARCH_NEXT (:1536-1538).
	[self searchInPlugins:YES];
}

// ---- the five buttons (:1536-1562) -----------------------------------------

- (void)installClicked
{
	// Phase 112 — the road the owner commissioned. The reference hands the
	// checked rows to gup.exe (pluginsAdmin.cpp:460-468); the port's list
	// carries a selection, so the selected Available row is the row installed —
	// a documented Tier-2 adaptation. The road itself lives in the bridge:
	// download, SHA-256 pin (trust on first use, enforced thereafter), extract
	// into the sandbox, register, spawn live. The button is no longer inert.
	NppPluginUpdateInfo *info =
	    _created ? _lists[NppPluginAdminListAvailable]->getPluginInfoFromUiIndex([self selectedRow])
	             : nullptr;
	if (!info)
	{
		NSLog(@"p112: install pressed with no row selected");
		return;
	}
	// The catalog fields are wstring; the road takes UTF-8 NSStrings. The
	// narrowing is exact for what these fields carry (package names, URLs and
	// version digits are ASCII), and the pin compares the bytes it records.
	NSString *name = [NSString stringWithUTF8String:
	                  std::string(info->_folderName.begin(), info->_folderName.end()).c_str()];
	NSString *repo = [NSString stringWithUTF8String:
	                  std::string(info->_repository.begin(), info->_repository.end()).c_str()];
	NSString *ver = [NSString stringWithUTF8String:
	                 std::string(info->_version.toString().begin(),
	                             info->_version.toString().end()).c_str()];
	__weak NppPluginsAdminDialog *weakSelf = self;
	[NppPluginBridge.shared installCatalogName:name repository:repo version:ver
	                                completion:^(NSString *status) {
		dispatch_async(dispatch_get_main_queue(), ^{
			NSLog(@"p112: install completion name=%s status=%s",
			      name.UTF8String, status.UTF8String);
			if ([status isEqualToString:@"ok"])
				[weakSelf loadFromPluginInfos];
		});
	}];
}

- (void)updateClicked
{
	// updatePlugins() (:470-478) — the same, with gup's "-unzipTo -clean".
}

// removePlugins (:480-518) — the Installed, Incompatible and Deactivated tabs
// share the button, and the Deactivated tab's packages live in a second root.
- (void)removeClicked
{
	// Phase 112 — the Remove road for bridged rows: kill the stub, drop the
	// registration and the pin, delete the sandbox directory. Native rows keep
	// the reference's road below untouched.
	if (_currentTab == NppPluginAdminListInstalled)
	{
		NppPluginUpdateInfo *info =
		    _created ? _lists[NppPluginAdminListInstalled]->getPluginInfoFromUiIndex([self selectedRow])
		             : nullptr;
		if (info && info->_fullFilePath.find(L"bridge-installed") != std::wstring::npos)
		{
			std::wstring path = info->_fullFilePath;
			size_t pos = path.find(L"bridge-installed/");
			std::wstring rest = pos == std::wstring::npos
			                  ? L"" : path.substr(pos + 18);
			size_t slash = rest.find(L'/');
			std::wstring nm = slash == std::wstring::npos ? rest : rest.substr(0, slash);
			[NppPluginBridge.shared removeInstalled:
			    [NSString stringWithUTF8String:
			      std::string(nm.begin(), nm.end()).c_str()]];
			[self loadFromPluginInfos];
			return;
		}
	}

	NppPluginViewList *pList = nullptr;
	std::wstring customRoot;
	switch (_currentTab)
	{
		case NppPluginAdminListInstalled:
			pList = _lists[NppPluginAdminListInstalled];
			break;

		case NppPluginAdminListIncompatible:
			pList = _lists[NppPluginAdminListIncompatible];
			break;

		case NppPluginAdminListDisabled:
			pList = _lists[NppPluginAdminListDisabled];
			customRoot = nppAppDefaults()._pluginRootDir;
			pathAppend(customRoot, L"disabled");
			break;

		default:
			return;
	}

	const std::vector<NppPluginUpdateInfo*> puis = pList->getCheckedInfos();
	if (puis.empty())
		return;

	// exitToInstallRemovePlugins (:290-388) ends in gup "-clean", which deletes
	// the plugin folders after Notepad++ has exited, then restarts it.
	//
	// Phase 71 gives the port the reference's own road when the helper is
	// present: build the same "-clean" command line (:300-352), stage the
	// wingup trio (:367-376) and post IDM_FILE_EXIT — the quit tail
	// (NppBigSwitch.cpp:3081-3089, ported into quitSessionTail) then launches
	// the helper, which does the deletion and the restart. Tier-2 fallback:
	// with no helper shipped (the default install), the reference cannot reach
	// this state at all — its Plugins Admin refuses to list without gup
	// (:801) — so the port does the deletion itself through the Finder Trash
	// (the Phase-23 mapping of SHFileOperation FO_DELETE) and relaunches.
	if (![self confirmExitToContinue])
		return;

	const nppupdater::Paths updaterPaths =
		nppupdater::pathsFrom(nppAppDefaults()._nppPath);
	if (updaterPaths.exists)
	{
		// The reference's updaterParams, verbatim (opStr + "<nppExe>" +
		// "<pluginRoot>" + one quoted folder each). GetModuleFileName(NULL)
		// is the port's own executable (Tier-2: the bundle's MacOS binary).
		const std::wstring pluginRoot =
			customRoot.empty() ? nppAppDefaults()._pluginRootDir : customRoot;
		std::wstring updaterParams = L"-clean ";	// pa_remove (opStr, :303)
		updaterParams += L"\"";
		updaterParams += nppExecutablePath();
		updaterParams += L"\" ";
		updaterParams += L"\"";
		updaterParams += pluginRoot;
		updaterParams += L"\"";
		for (NppPluginUpdateInfo *pui : puis)
		{
			std::wstring folderName = pui->_folderName;
			if (folderName.empty())
			{
				auto lastindex = pui->_displayName.find_last_of(L".");
				folderName = lastindex != std::wstring::npos
					? pui->_displayName.substr(0, lastindex) : pui->_displayName;
			}
			updaterParams += L" \"";
			// The on-disk package name: the reference's folders are the bare
			// names (gup deletes <pluginRoot>\<folderName>); the port's
			// packages are <folderName>.bundle directories (Phase 65), and
			// the helper must be given the name the folder actually has.
			updaterParams += folderName + L".bundle";
			updaterParams += L"\"";
		}

		NppParameters& nppParam = NppParameters::getInstance();
		nppParam.setWingupFullPath(updaterPaths.fullPath);	// "makes trigger ready" (reference comment)
		nppParam.setWingupParams(updaterParams);
		nppParam.setWingupDir(updaterPaths.dir);

		[_dispatcher command:IDM_FILE_EXIT];	// the helper does the rest (relaunch included)
		return;
	}

	for (NppPluginUpdateInfo *pui : puis)
	{
		const std::wstring path = pui->_fullFilePath.empty()
			? [self packagePathFor:pui customRoot:customRoot] : pui->_fullFilePath;
		if (!path.empty())
			nppTrashFile(path.c_str());
	}

	[self exitAndRelaunch];
}

// The package path of a record whose _fullFilePath the scan never filled — the
// reference derives the same path from the folder name when it builds gup's
// command line (:322-337).
- (std::wstring)packagePathFor:(const NppPluginUpdateInfo *)pui customRoot:(const std::wstring &)customRoot
{
	std::wstring root = customRoot.empty() ? nppAppDefaults()._pluginRootDir : customRoot;
	std::wstring name = pui->_folderName;
	if (name.empty())
		name = cutExtension(pui->_displayName);
	pathAppend(root, name + L".bundle");
	return root;
}

// enableOrDisablePlugins (:520-536) + exitToDeactivateActivatePlugins
// (:390-458). The reference writes gup's "-moveFolder" command line and posts
// IDM_FILE_EXIT; gup does the move and restarts Notepad++. Tier-2: the port
// moves the packages itself — the same two roots, the same folder names — after
// the same confirmation, then quits and relaunches.
- (void)deactivateClicked
{
	[self moveCheckedFrom:_lists[NppPluginAdminListInstalled]
		     fromDisabled:false];
}

- (void)activateClicked
{
	[self moveCheckedFrom:_lists[NppPluginAdminListDisabled]
		     fromDisabled:true];
}

- (void)moveCheckedFrom:(NppPluginViewList *)pList fromDisabled:(BOOL)fromDisabled
{
	if (!pList)
		return;

	const std::vector<NppPluginUpdateInfo*> puis = pList->getCheckedInfos();
	if (puis.empty())
		return;

	const std::wstring pluginsRootDir = nppAppDefaults()._pluginRootDir;
	std::wstring disabledRootDir = pluginsRootDir;
	pathAppend(disabledRootDir, L"disabled");

	const std::wstring srcRoot = fromDisabled ? disabledRootDir : pluginsRootDir;
	const std::wstring destRoot = fromDisabled ? pluginsRootDir : disabledRootDir;

	if (![self confirmExitToContinue])
		return;

	// destination folder must exist before the move happens (:446-448)
	if (!nppDoesDirectoryExist(destRoot.c_str()))
		::mkdir(wstring2string(destRoot).c_str(), 0755);

	// Phase 71 — the reference's road when the helper is present: build the
	// same "-moveFolder" command line (:407-434), stage the trio (:450-452)
	// and post IDM_FILE_EXIT; the quit tail launches the helper, which does
	// the moves and the restart. The rename below is the no-helper fallback
	// (the reference has no such state — see the remove road's comment).
	const nppupdater::Paths updaterPaths =
		nppupdater::pathsFrom(nppAppDefaults()._nppPath);
	if (updaterPaths.exists)
	{
		std::wstring updaterParams = L"-moveFolder ";	// :407
		updaterParams += L"\"";
		updaterParams += nppExecutablePath();
		updaterParams += L"\" ";
		updaterParams += L"\"";
		updaterParams += srcRoot;
		updaterParams += L"\" ";
		updaterParams += L"\"";
		updaterParams += destRoot;
		updaterParams += L"\"";
		for (NppPluginUpdateInfo *pui : puis)
		{
			std::wstring folderName = pui->_folderName;
			if (folderName.empty())
			{
				auto lastindex = pui->_displayName.find_last_of(L".");
				folderName = lastindex != std::wstring::npos
					? pui->_displayName.substr(0, lastindex) : pui->_displayName;
			}
			updaterParams += L" \"";
			updaterParams += folderName + L".bundle";	// the on-disk package name
			updaterParams += L"\"";
		}

		NppParameters& nppParam = NppParameters::getInstance();
		nppParam.setWingupFullPath(updaterPaths.fullPath);
		nppParam.setWingupParams(updaterParams);
		nppParam.setWingupDir(updaterPaths.dir);

		[_dispatcher command:IDM_FILE_EXIT];
		return;
	}

	for (NppPluginUpdateInfo *pui : puis)
	{
		std::wstring folderName = pui->_folderName;
		if (folderName.empty())
			folderName = cutExtension(pui->_displayName);

		std::wstring src = srcRoot;
		pathAppend(src, folderName + L".bundle");
		if (!nppDoesDirectoryExist(src.c_str()))
			continue;

		std::wstring dest = destRoot;
		pathAppend(dest, folderName + L".bundle");
		::rename(wstring2string(src).c_str(), wstring2string(dest).c_str());
	}

	[self exitAndRelaunch];
}

// The reference's "ExitToUpdatePlugins" box (:438-442), text verbatim.
- (BOOL)confirmExitToContinue
{
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:@"Textoryx is about to exit"];
	[alert setInformativeText:@"If you click YES, you will quit Textoryx to continue the operations.\n"
	                         "Textoryx will be restarted after all the operations are terminated.\n"
	                         "Continue?"];
	[alert addButtonWithTitle:@"Yes"];
	[alert addButtonWithTitle:@"No"];
	return [alert runModal] == NSAlertFirstButtonReturn;
}

// IDM_FILE_EXIT, then the relaunch gup would have performed (:450-454).
- (void)exitAndRelaunch
{
	if (_relaunchAfterQuitHandler)
		_relaunchAfterQuitHandler();
	[_dispatcher command:IDM_FILE_EXIT];
}

// ---- the seams -------------------------------------------------------------

- (NSButton *)buttonForTag:(NppPluginAdminButton)button
{
	switch (button)
	{
		case NppPluginAdminButtonInstall: return _installButton;
		case NppPluginAdminButtonUpdate: return _updateButton;
		case NppPluginAdminButtonRemove: return _removeButton;
		case NppPluginAdminButtonDeactivate: return _deactivateButton;
		case NppPluginAdminButtonActivate: return _activateButton;
		case NppPluginAdminButtonNext: return _nextButton;
	}
	return nil;
}

- (BOOL)isButtonVisible:(NppPluginAdminButton)button
{
	NSButton *b = [self buttonForTag:button];
	return b && ![b isHidden];
}

- (BOOL)isButtonEnabled:(NppPluginAdminButton)button
{
	NSButton *b = [self buttonForTag:button];
	return b && [b isEnabled];
}

- (NSString *)windowTitle
{
	return [_window title] ?: @"";
}

@end
