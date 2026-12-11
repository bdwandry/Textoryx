// NppPluginsAdminDialog.h — port of PluginsAdminDlg
// (WinControls/PluginsAdmin/pluginsAdmin.{h,cpp} + pluginsAdmin.rc): the
// "Plugins Admin" dialog (Settings menu, IDM_SETTING_PLUGINADM,
// NppCommands.cpp:3481-3490). Five tabs — Available / Updates / Installed /
// Incompatible / Deactivated — each a two-column checkbox list (Plugin,
// Version), a Search field with Next, the selected plugin's description, the
// plugin-list version, the repository link and the per-tab Install / Update /
// Deactivate / Activate / Remove buttons.
//
// The data model is the port-side core (NppPluginList.h): the nppPluginList
// index, the installed scan, the compatibility gate's rejects and the
// <root>/disabled scan. What this file owns is the reference's dialog: the
// .rc layout, the tab/list/button visibility of switchDialog (:1282-1440), the
// case-insensitive wrap-around search (:102-145, :1237-1280) and the
// selection → description panel rule (describe() everywhere except the
// Incompatible tab, which shows the bare _description — :1341-1344, :1603).
//
// The reference's install / update / remove / deactivate / activate buttons all
// end in gup.exe (WinControls/PluginsAdmin/pluginsAdmin.cpp:290-458): Notepad++
// writes the updater's command line into the config, posts IDM_FILE_EXIT, and
// the updater does the file work and relaunches. gup is a Win32 binary that
// downloads zips from GitHub, checks Notepad++'s Authenticode signature on both
// itself and nppPluginList.dll, and needs elevation under Program Files. Its
// macOS equivalent is not a translation, so the port maps the four operations
// as follows (docs/PLATFORM_MAPPING.md):
//
//   * Deactivate / Activate — the file work gup would have done (move the
//     package between <root> and <root>/disabled) is done in-process, after the
//     same ExitToUpdatePlugins confirmation, then the app quits and relaunches
//     itself (Tier-2: posix_spawn of the bundle replaces the updater).
//   * Remove — same, from the Deactivated tab's own folder.
//   * Install / Update — downloading and running third-party machine code is
//     not something this port does on a user's behalf (and the signature chain
//     that authorises it on Windows has no macOS counterpart). The two buttons
//     stay visible in the reference's positions, disabled, and the plugin's
//     release page is what the repository link already offers. Documented as
//     the one deliberate deviation of this phase.
//
// Win32 → Cocoa mapping:
//   * StaticDialog (WS_POPUP|WS_CAPTION|WS_SYSMENU, goToCenter) -> a
//     non-resizable titled NSWindow, centred on first show (modeless, like the
//     reference's doDialog — never a modal loop).
//   * five stacked SysListView32s, one visible per tab -> one NSTableView
//     re-bound to the current tab's model (the same observable behaviour:
//     exactly one list on screen, its own selection and checks).
//   * LVS_EX_CHECKBOXES -> a checkbox whose title is the Plugin column's text.
//   * ShowWindow / EnableWindow per button -> setHidden: / setEnabled:.
//   * SetDlgItemText(IDC_PLUGINADM_EDIT, ...) -> the read-only NSTextView.
//   * NppDarkMode::autoSubclassAndThemeChildControls + the current default
//     style colours -> the same fg/bg, applied to the table and the panel.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppCommandDispatcher;
class NppPluginViewList;	// NppPluginList.h — the five list models

NS_ASSUME_NONNULL_BEGIN

// pluginsAdminRes.h — the five command buttons, named by the reference's own
// control ids so a test can say which control it means. IDC_PLUGINADM_REMOVE is
// one button shared by the Installed / Incompatible / Deactivated tabs.
typedef NS_ENUM(NSInteger, NppPluginAdminButton) {
	NppPluginAdminButtonInstall = 5503,		// IDC_PLUGINADM_INSTALL
	NppPluginAdminButtonUpdate = 5504,		// IDC_PLUGINADM_UPDATE
	NppPluginAdminButtonRemove = 5505,		// IDC_PLUGINADM_REMOVE
	NppPluginAdminButtonNext = 5508,			// IDC_PLUGINADM_RESEARCH_NEXT
	NppPluginAdminButtonDeactivate = 5512,	// IDC_PLUGINADM_DEACTIVATE
	NppPluginAdminButtonActivate = 5513,		// IDC_PLUGINADM_ACTIVATE
};

// pluginsAdmin.h:140 — the five tabs, in the order the reference inserts them
// (pluginsAdmin.cpp:158-168).
typedef NS_ENUM(NSInteger, NppPluginAdminList) {
	NppPluginAdminListAvailable = 0,
	NppPluginAdminListUpdates = 1,
	NppPluginAdminListInstalled = 2,
	NppPluginAdminListIncompatible = 3,
	NppPluginAdminListDisabled = 4,
};

@interface NppPluginsAdminDialog : NSObject <NSWindowDelegate>

// Phase 70 — the tray's modeless-dialog list (Notepad_plus.cpp:8688-8714). The
// reference's loop reads getHSelf() behind isCreated() and calls display(false) /
// SW_SHOW on it, so the window is the whole seam: nil until the dialog is built
// (its isCreated()), isVisible() its isVisible(), orderOut: its display(false).
// NppPreferenceDialog.h:850 and NppStyleConfigDialog.h:98 already answered it.
@property (nonatomic, readonly, nullable) NSWindow *window;

- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher;

// doDialog (pluginsAdmin.h:150-158) — create on first use, then display. The
// caller runs NppCommands.cpp:3481-3490's first-time half (updateList).
- (void)doDialog;
// Non-pumping show (suite + QA entry).
- (void)showWindow;
- (BOOL)isWindowVisible;
- (BOOL)isCreated;

// initFromJson (pluginsAdmin.cpp:787-873) — load the index into the Available
// model. The boot calls it before scanning plugins (Notepad_plus.cpp:538-540),
// because the loader's compatibility gate needs the records.
- (BOOL)initFromJson;

// updateList (pluginsAdmin.cpp:875-890) — the four view builders, in the
// reference's order.
- (BOOL)updateList;

// switchDialog (pluginsAdmin.cpp:1282-1440) — show one list, fill the
// description panel, show / hide / enable the buttons.
- (void)switchDialog:(NSInteger)indexToSwitch;
- (NSInteger)currentTab;

// searchInPlugins (pluginsAdmin.cpp:1237-1280) — names first, then
// descriptions, wrapping around the current selection; fewer than two
// characters is a no-op, like the reference's early return.
- (BOOL)searchInPlugins:(BOOL)isNextMode;

// The five buttons (WM_COMMAND :1536-1562).
- (void)installClicked;					// IDC_PLUGINADM_INSTALL
- (void)updateClicked;					// IDC_PLUGINADM_UPDATE
- (void)removeClicked;					// IDC_PLUGINADM_REMOVE (3 tabs share it)
- (void)deactivateClicked;				// IDC_PLUGINADM_DEACTIVATE
- (void)activateClicked;				// IDC_PLUGINADM_ACTIVATE
- (void)closeClicked;					// IDCANCEL

// ---- the reference's list builders, public for the suite -------------------
- (BOOL)initAvailablePluginsViewFromList;	// pluginsAdmin.cpp:893-919
- (BOOL)initIncompatiblePluginList;			// pluginsAdmin.cpp:922-943
- (BOOL)loadFromPluginInfos;				// pluginsAdmin.cpp:1043-1105
- (BOOL)initDisabledPluginList;				// pluginsAdmin.cpp:960-1041

// ---- seams (suite + QA) ----------------------------------------------------
// The five models (pluginsAdmin.h:196-200).
- (NppPluginViewList *)listForTab:(NSInteger)tab;
- (NSInteger)rowCountForTab:(NSInteger)tab;
// The records the index (or a scan) produced, including the ones hidden from the
// view — the reference's _list.size(), as opposed to nbItem()'s row count
// (pluginsAdmin.h:120).
- (NSInteger)recordCountForTab:(NSInteger)tab;
- (NSString *)textAtRow:(NSInteger)row column:(NSInteger)column tab:(NSInteger)tab;
- (BOOL)isCheckedAtRow:(NSInteger)row tab:(NSInteger)tab;
- (void)setChecked:(BOOL)isChecked atRow:(NSInteger)row tab:(NSInteger)tab;
- (NSInteger)selectedRow;
// Deselects every row — the reference's ListView selection reset (the state a
// freshly built list is in, which is what searchFromCurrentSel's "no selection,
// let's search from 0 to the end" branch keys on, :119-127).
- (void)clearSelection;
// PluginViewList::setSelection (pluginsAdmin.h:110) — the row the reference's
// search selects, and the state the description panel follows.
- (void)setSelection:(NSInteger)row;
// The Search field's text (IDC_PLUGINADM_SEARCH_EDIT). The reference's
// searchInPlugins reads it with GetDlgItemText (:1239-1241); this is the seam the
// suite drives it through, since typing into the control is not a suite
// operation.
- (void)setSearchText:(NSString *)text;
- (NSString *)descriptionText;
- (NSString *)pluginListVersionText;		// IDC_PLUGINLIST_VERSIONNUMBER_STATIC
- (NSString *)repositoryURL;				// pluginsAdmin.cpp:231
- (NSString *)windowTitle;
- (BOOL)isButtonVisible:(NppPluginAdminButton)button;
- (BOOL)isButtonEnabled:(NppPluginAdminButton)button;

// The reference's restart. gup.exe performs the operations after Notepad++ has
// exited and then relaunches it (pluginsAdmin.cpp:380-386, :450-454: the command
// line goes into the config, IDM_FILE_EXIT is posted, the launcher runs gup).
// Tier-2: the port does the file work itself, so the host only owes the
// relaunch — the boot installs this block (AppDelegate), which flags the quit
// and applicationWillTerminate: spawns the bundle again.
@property (nonatomic, copy, nullable) void (^relaunchAfterQuitHandler)(void);

@end

NS_ASSUME_NONNULL_END
