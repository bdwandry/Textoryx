// NppToolbarView.h — the macOS counterpart of the Windows standard toolbar
// (PowerEditor/src/WinControls/ToolBar/ToolBar.cpp + the toolBarIcons[]
// table at Notepad_plus.cpp:110-184). Notepad++'s toolbar is a flat
// TBSTYLE_FLAT toolbar inside a ReBar band (RBBS_NOGRIPPER | RBBS_USECHEVRON,
// ToolBar.cpp:714); macOS has no ReBar, so the strip is a plain NSView band
// (documented Tier-3 mapping in PLATFORM_MAPPING.md) reproducing the
// Windows look and behaviour 1:1:
//
//   * 32 command buttons + 9 separators in the exact toolBarIcons[] order;
//   * icon sets = toolBarStatusType (ToolBar.h:35): TB_STANDARD (classic
//     16px bitmaps — the light-mode factory default, Parameters.h:720),
//     TB_SMALL/TB_LARGE (light "regular" ICOs), TB_SMALL2/TB_LARGE2
//     (light "filled" ICOs); icon PNGs converted by
//     tools/convert_toolbar_icons.py from the reference repo;
//   * flat hot/pressed/checked drawing (Windows themed BUTTON hot/pressed
//     glyphs), system-dimmed disabled icons, explicit _dis icons for the
//     ICO sets (the IDI_*_DISABLE_ICON columns of the table);
//   * tooltips = the menu label of the same command id — Windows
//     getNameStrFromCmd (shortcut.cpp:455) literally reads the main menu
//     string via GetMenuString, so the port queries the dispatcher's menus;
//   * IDM_VIEW_ALL_CHARACTERS is a BTNS_DROPDOWN button (ToolBar.cpp:304):
//     left-click toggles, the ⏷ arrow half and right-click open the
//     Show-Symbol menu (NppBigSwitch.cpp:2359 TBN_DROPDOWN / NM_RCLICK);
//   * window too narrow → clipped buttons collapse behind a chevron whose
//     popup lists the hidden commands (ToolBar::doPopup, ToolBar.cpp:655);
//   * enablement/check = the TOOLBAR branch of enableCommand (checkDocState/
//     checkClipboard/checkUndoState/checkMacroState/checkSyncState) —
//     refreshed through the dispatcher's commandState: API.
//
// Plugin toolbar buttons (registerDynBtn, ToolBar.cpp:597) land with the
// plugin API (Phase 59+); the hidden-buttons configuration from
// toolbarButtons.xml (initHideButtonsConf, ToolBar.cpp:106) with the
// Preferences dialog (Phase 51+).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// ToolBar.h:35 toolBarStatusType — same order (the value is persisted as an
// int in config.xml on Windows, Phase 21).
typedef NS_ENUM(NSInteger, NppToolbarStatusType)
{
	NppTB_SMALL    = 0,
	NppTB_LARGE    = 1,
	NppTB_SMALL2   = 2,
	NppTB_LARGE2   = 3,
	NppTB_STANDARD = 4,
};

// Posted when the strip height changes (setIconSet:) so the shell re-stacks
// menu bar / toolbar / document area (Windows: NppBigSwitch.cpp:821 moves
// and resizes _rebarTop after ToolBar::reset).
FOUNDATION_EXPORT NSNotificationName const NppToolbarHeightDidChangeNotification;

@class NppCommandDispatcher;

// NSMenuItemValidation: validates the Show-Symbol / chevron popups (the
// protocol declaration also silences the deprecated NSObject category).
@interface NppToolbarView : NSView <NSMenuItemValidation>

- (instancetype)initWithDispatcher:(NppCommandDispatcher *)dispatcher NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, weak, readonly) NppCommandDispatcher *dispatcher;

// ToolBar::_state (ToolBar.h:116). The launch value is the CURRENT theme's
// stored default: NppDarkMode::getToolbarIconInfo() resolves the AdvOptions pair
// (Parameters.h:685-691), whose factory defaults are TB_STANDARD for light and
// TB_SMALL for dark. The ivar's own initializer is the light one.
@property (nonatomic, readonly) NppToolbarStatusType iconSet;

// ToolBar::reduce/enlarge/reduceToSet2/enlargeToSet2/setToBmpIcons
// (ToolBar.cpp:400-443) — one setter for the five states.
- (void)setIconSet:(NppToolbarStatusType)set;

// The ToolBar::reset() of a forced NPPM_INTERNAL_TOOLBAR* re-apply
// (NppBigSwitch.cpp:4224-4266) — rebuild the icons from the live
// _tbIconInfo without changing the set (the colourization/mono path).
- (void)rebuildIcons;

// Strip height: Windows ToolBar::getHeight (ToolBar.cpp:392) = button
// height + band padding; 16px-icon sets → 26pt, 32px sets → 42pt (Tier-3
// metric, PLATFORM_MAPPING).
+ (CGFloat)barHeightForIconSet:(NppToolbarStatusType)set;

// The full toolBarIcons[] sequence: 41 entries, NSNumber cmdID, 0 =
// separator (the {0, IDI_SEPARATOR_ICON, ...} rows).
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *buttonCommandIDs;

// Re-run the enable+check pass over every button (the TOOLBAR branch of
// enableCommand + TB_CHECKBUTTON from checkDocState / checkClipboard /
// checkUndoState / checkMacroState / checkSyncState).
- (void)refreshState;

// ---- Test/QA surface -------------------------------------------------------
// Enabled/checked state of one command button after the last refreshState.
- (BOOL)isCommandEnabled:(NSInteger)cmdID;
- (BOOL)isCommandChecked:(NSInteger)cmdID;
// Simulate a click: dispatch through the dispatcher like a real press
// (enabled buttons only). Returns whether the click fired.
- (BOOL)performClickForCommand:(NSInteger)cmdID;
// Current icon image of a command button (nil for separators/unknown ids).
- (nullable NSImage *)iconImageForCommand:(NSInteger)cmdID;
// Number of command buttons currently laid out (clipping + chevron), and
// whether the chevron is showing (ToolBar::doPopup precondition).
@property (nonatomic, readonly) NSUInteger visibleButtonCount;
@property (nonatomic, readonly) BOOL chevronVisible;
// Entries (buttons + separators) currently collapsed behind the chevron.
@property (nonatomic, readonly) NSUInteger hiddenEntryCount;
// The Show-Symbol dropdown menu of the All-Characters button
// (NppBigSwitch.cpp:2359 TBN_DROPDOWN item list).
- (NSMenu *)showSymbolMenu;
// The chevron popup: hidden buttons as menu items (ToolBar::doPopup).
- (NSMenu *)hiddenButtonsMenu;
// Tooltip text of a command button — the menu label of the same command id
// (getNameStrFromCmd's GetMenuString equivalent).
- (nullable NSString *)tooltipForCommand:(NSInteger)cmdID;

@end

NS_ASSUME_NONNULL_END
