// NppTabBarView.h — the document tab bar (Phase 15).
//
// Windows reference: WinControls/TabBar/TabBar.cpp + TabBarPlus (owner-drawn
// TabCtrl, TCS_OWNERDRAWFIXED) and ScintillaComponent/DocTabView.cpp (the
// buffer-aware wrapper: icon state per Buffer, compact labels, tooltips).
// macOS: the Win32 tab control has no Cocoa analogue we can owner-draw to
// the same pixels, so this is a flat NSView that renders the view's
// NppDocTabModel (the membership model ported in Phase 9) exactly like
// TabBarPlus::drawItem paints each tab: inactive tabs #C0C0C0, active tab
// #F0F0F0 with the 4pt top bar (#FAAA3C focused / #FAD296 unfocused, or the
// per-document colour), the 16px status icon (saved/unsaved/read-only/read-
// only-sys/monitoring), the 11pt close and pin buttons (images from
// Resources/tabbar, tools/convert_tab_icons.py) and the hover/push states.
//
// One instance per view (Windows _mainDocTab/_subDocTab): the bar renders
// the model of ITS view (docTabForView:), not the active view's model.
//
// Behaviour 1:1 with TabBarPlus::runProc + NppNotification.cpp: click
// selects (TCN_SELCHANGE), close-button/middle-click closes (TCN_TABDELETE),
// pin click pins (TCN_TABPINNED), drag reorders across the bar (refusing
// the pinned boundary, TabBar.cpp:1911) and drops outside the strip
// (TCN_TABDROPPEDOUTSIDE — the Move/Clone-to-other-view popup), right-click
// selects + shows the tab context menu (NppNotification.cpp:1037), double-
// click on the empty strip creates a new document (TabBar.cpp:1246), the
// wheel scrolls the strip / Ctrl+wheel switches tabs / Shift+wheel moves the
// tab / Ctrl+Shift+wheel jumps to first/last (TabBar.cpp:714).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import <Cocoa/Cocoa.h>

#include "NppColors.h"        // COLORREF (setColour — Phase 38)
#include "NppConstants.h"     // MAIN_VIEW/SUB_VIEW, TAB_ flags
#include "NppDocTabModel.h"   // the membership model this bar renders

NS_ASSUME_NONNULL_BEGIN

// Posted by the NppDocTabModel mutation hook (nppSetDocTabModelChangedHandler
// installed by the app): object = the mutated model (as NSValue pointer).
// The bars reload themselves from it (Windows: the tab control repaints
// synchronously inside every TCM_* call).
FOUNDATION_EXPORT NSNotificationName const NppDocTabModelDidChangeNotification;

// Posted by +[NppTabBarView setColour:forIndex:] (TabBar.cpp:483
// triggerOwnerDrawTabbar — invalidate every live tab control): every bar
// redraws itself. Phase 38 (the Style Configurator's live colour feed).
FOUNDATION_EXPORT NSNotificationName const NppTabBarColoursDidChangeNotification;

// TabBar.h:138 TabBarPlus::tabColourIndex — the five theme-driven colours.
typedef NS_ENUM(NSInteger, NppTabColourIndex) {
	NppTabColourActiveText = 0,
	NppTabColourActiveFocusedTop,
	NppTabColourActiveUnfocusedTop,
	NppTabColourInactiveText,
	NppTabColourInactiveBg,
};

@class NppTabBarView;

// The Notepad_plus-side reactions (NppNotification.cpp TCN_* handlers).
@protocol NppTabBarViewDelegate <NSObject>
// TCN_SELCHANGE (NppNotification.cpp:920) — the bar's view becomes active
// and the tab's buffer activates. `changed` = the selection actually moved
// (Windows fires TCN_SELCHANGE only then; any click still switches the
// active view, NM_CLICK :966).
- (void)tabBar:(NppTabBarView *)bar clickedTab:(int)index selectionChanged:(BOOL)changed;
// TCN_TABDELETE (:869) — close-button click, middle-click or double-click
// (TAB_DBCLK2CLOSE) on the tab.
- (void)tabBar:(NppTabBarView *)bar didCloseTab:(int)index;
// TCN_TABPINNED (:890) — pin-button click.
- (void)tabBar:(NppTabBarView *)bar didTogglePinTab:(int)index;
// WM_LBUTTONDBLCLK on the empty strip (TabBar.cpp:1246) — IDM_FILE_NEW.
- (void)tabBarDidRequestNewDocument:(NppTabBarView *)bar;
// NM_RCLICK (:1037) — the tab context menu at the cursor (screen coords).
- (void)tabBar:(NppTabBarView *)bar wantContextMenuForTab:(int)index
 atScreenPoint:(NSPoint)screenPoint;
// TCN_TABDROPPEDOUTSIDE (:779) — a dragged tab released outside the strip
// (screen coords; control held = clone semantics, VK_LCONTROL).
- (void)tabBar:(NppTabBarView *)bar didDropTab:(int)index
 atScreenPoint:(NSPoint)screenPoint controlHeld:(BOOL)ctrl;
@optional
// NPPM_INTERNAL_DOCORDERCHANGED — TabBarPlus::exchangeTabItemData posts it
// (TabBar.cpp:1938) after the data rotation, before the setActiveTab tail.
// The Document List's updateTabOrder (and the plugin notify) hang on it
// (Phase 46).
- (void)tabBarDidReorderTabs:(NppTabBarView *)bar;
// Phase 19 — file URLs dropped on the strip (Windows: WM_DROPFILES resolved
// onto the tab control → dropFiles with the bar's view as target).
- (void)tabBar:(NppTabBarView *)bar droppedURLs:(NSArray<NSURL *> *)urls;
// TCN_MOUSEHOVERING / TCN_MOUSEHOVERSWITCHING (:691) — the two document-peek
// preferences (docPeekOnTab / docPeekOnMap, Phase 50): the popup on the hovered
// tab and/or the hovered buffer inside the Document Map.
- (void)tabBar:(NppTabBarView *)bar didHoverTab:(int)index;
// TCN_MOUSELEAVING (:760) — undo both peeks.
- (void)tabBarDidLeaveTabs:(NppTabBarView *)bar;
@end

@interface NppTabBarView : NSView

// model: the FIXED membership model of `viewIndex` (docTabForView:) — the
// pointer stays stable across view switches, like _mainDocTab/_subDocTab.
- (instancetype)initWithModel:(NppDocTabModel *)model
                    viewIndex:(int)viewIndex NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, weak) id<NppTabBarViewDelegate> delegate;
@property (nonatomic, readonly) NppDocTabModel *model;
@property (nonatomic, readonly) int viewIndex;

// Strip height (Tier-3: the Windows single-row tab control measures ~24px
// at 100% DPI — 16px icons + padding; see docs/PLATFORM_MAPPING.md).
// Phase 53: this is the live one-row cross size — 24 pt with TAB_REDUCE,
// 27 pt without (g_TabHeight / g_TabHeightLarge + control edge).
+ (CGFloat)barHeight;

// Phase 53 — the Look && feel geometry flags (TAB_VERTICAL / TAB_MULTILINE)
// and the bar's total cross size: the rows' heights (horizontal) or the
// columns' widths (vertical) — the tabsHight NppViewManager deducts from
// the editor pane (TabBar::reSizeTo:229-245).
- (BOOL)isVerticalMode;
- (BOOL)isMultiLineMode;
- (CGFloat)totalCrossSize;

// Re-derive the row/column model (+ repaint) and re-measure the natural
// widths — the geometry/width passes the NPPM_INTERNAL_* tab-bar messages
// trigger through the AppDelegate seams (Phase 53).
- (void)relayout;
- (void)rebuildWidths;

// NppParameters::getIndividualTabColor(idx, darkMode=false, saturated) —
// the per-document tab colour (light theme). Used by the bar's top bar and
// the "Apply Color to Tab" menu swatches. nil when idx is out of range
// (-1 = no individual colour).
+ (nullable NSColor *)individualTabColorForIndex:(NSInteger)idx saturated:(BOOL)saturated;

// TabBar.cpp:461 TabBarPlus::setColour — the five theme colours (the boot
// drawTabbarColoursFromStylerArray feed and the Style Configurator's live
// edits, WordStyleDlg.cpp:544/571). The DPIManagerV2* parameter is dropped
// (Tier-2: no per-monitor DPI); the triggerOwnerDrawTabbar tail is the
// NppTabBarColoursDidChangeNotification post.
+ (void)setColour:(COLORREF)colour forIndex:(NppTabColourIndex)index;

// Notepad_plus.cpp:6705 drawTabbarColoursFromStylerArray — the global-style
// tab colours of the CURRENT theme (boot :478 and every
// WM_UPDATESCINTILLAS, NppBigSwitch.cpp:2617).
+ (void)drawTabbarColoursFromStylerArray;

// DocTabView::bufferUpdated (:180) — icon state from dirty/read-only/
// monitoring, label from the compact filename.
- (void)bufferUpdated:(const Buffer *)buffer mask:(int)mask;

// The 4pt top bar of the active tab paints the focused (#FAAA3C) or
// unfocused (#FAD296) colour depending on whether this bar's view is the
// active view (NPPM_INTERNAL_ISFOCUSEDTAB, NppBigSwitch.cpp:3561). The app
// keeps this in sync on every view switch.
@property (nonatomic, assign) BOOL focusedBar;

// Full reload from the model (NppDocTabModelDidChangeNotification).
- (void)reloadFromModel;

// ---- Test surface -----------------------------------------------------------
- (NSInteger)tabCount;
- (NSInteger)selectedIndex;
- (NSInteger)tabIndexAtPoint:(NSPoint)viewPoint;      // TCM_HITTEST
- (NSRect)tabRectAtIndex:(NSInteger)index;            // TCM_GETITEMRECT
- (BOOL)closeButtonHitForTab:(NSInteger)index;        // _closeButtonZone
- (BOOL)pinButtonHitForTab:(NSInteger)index;          // _pinButtonZone
- (CGFloat)scrollOffset;
- (BOOL)showsScrollArrows;
// Drive the delegate exactly like the corresponding mouse click would.
- (BOOL)performCloseClickForTab:(NSInteger)index;
- (BOOL)performPinClickForTab:(NSInteger)index;
- (BOOL)performSelectTab:(NSInteger)index;
// Drag-reorder through the model (TabBarPlus::exchangeItemData path).
- (BOOL)dragTabFrom:(NSInteger)fromIndex toIndex:(NSInteger)toIndex;
// The tab's rendered label (compact filename) and status icon asset name
// (saved/unsaved/readonly/readonly-sys/monitoring) — the bufferUpdated look.
- (NSString *)labelForTab:(NSInteger)index;
- (nullable NSString *)statusIconNameForTab:(NSInteger)index;
// The wheel behaviours (TabBar.cpp:714): returns YES when handled.
- (void)wheelNextOrPrevTab:(BOOL)next;                 // Ctrl+wheel
- (void)wheelMoveCurrentTab:(BOOL)forward;             // Shift+wheel
- (void)wheelFirstOrLastTab:(BOOL)last;                // Ctrl+Shift+wheel
- (void)wheelScrollBy:(CGFloat)dx;                     // plain wheel
// Tab colour (Buffer::getDocColorId) as the bar paints it.
- (nullable NSColor *)individualTabColorAtIndex:(NSInteger)index saturated:(BOOL)saturated;

// ---- Phase 79 accessibility surface ---------------------------------------
// The same two answers the Accessibility API gives an outside client (VoiceOver,
// tools/nppax), readable in-process so the suite and the outside read check the
// same numbers from opposite sides. See NppChromeAccessibility.h.
- (NSUInteger)accessibleItemCount;
- (nullable NSString *)accessibleTitleForItem:(NSUInteger)item;
@end

NS_ASSUME_NONNULL_END
