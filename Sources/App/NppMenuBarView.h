// NppMenuBarView.h — the Windows-style **in-window** menu bar (locked design
// decision, Phase 0): the macOS counterpart of the Win32 menu bar attached to
// Notepad_plus_Window via ::SetMenu (the IDR_M30_MENU resource,
// PowerEditor/src/Notepad_plus.rc:443+). Windows draws the menu bar inside
// the window under the title bar; macOS apps put menus in the system menu
// bar, which cannot reproduce Notepad++'s 13-menu layout, item order or
// enablement — so the bar is recreated here as a plain NSView strip whose
// titles pop up NSMenus positioned like Windows dropdowns.
//
// Windows interaction mapped:
//   * click a title -> TrackPopupMenu of that submenu  -> NSMenu
//     popUpMenuPositioningItem:atLocation:inView: (modal tracking loop).
//   * hold + slide along the bar opens the neighbouring menus -> a local
//     event monitor watches the pointer during the modal loop; hovering
//     another title cancels the open menu and opens the hovered one.
//   * the pressed title stays highlighted while its menu is open -> active
//     title highlight (Windows: system-highlight block behind the label).
//
// Mnemonics: every label's access-key underline is drawn from the generated
// .rc table (NppMenuMnemonics.h), matching the reference. Alt-key *activation*
// is not ported — macOS has no Alt-mnemonic convention for custom views
// (documented platform delta); every command keeps its Windows accelerator
// (translated to the ⌘ family) on the item.
//
// Right shortcuts: the reference menu bar carries three right-aligned items
// after "?" (Notepad_plus.rc: MENUITEM "＋" IDM_FILE_NEW, POPUP "▼" with the
// open-documents drop list, MENUITEM "✕" IDM_FILE_CLOSE; "Hide right
// shortcuts" preference = NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class NppMenuBarView;

@protocol NppMenuBarViewDelegate <NSObject>
// The dropdown for a top-level title (menu index = rc MENUINDEX order).
// Return nil or an empty menu while that menu's phase has not arrived —
// the bar then shows no popup (Windows shows its built menu).
- (nullable NSMenu *)menuBarView:(NppMenuBarView *)menuBar menuForIndex:(NSUInteger)index;
@optional
// "＋"/"✕" right shortcuts (IDM_FILE_NEW / IDM_FILE_CLOSE) — the reference
// wires them straight to the command (WM_COMMAND of the menu item).
- (void)menuBarView:(NppMenuBarView *)menuBar didInvokeCommand:(NSInteger)cmdID;
// "▼": the open-documents drop list (WindowsDlg.cpp:1339 port — the
// "Recent Window" placeholder replaced by the doc items, dirty '*', check
// on the active tab).
- (nullable NSMenu *)dropListMenuForMenuBarView:(NppMenuBarView *)menuBar;
@end

@interface NppMenuBarView : NSView

// NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS (NppBigSwitch.cpp:4447-4470) — Preferences
// ▸ General's "Hide right shortcuts ＋ ▼ ✕". The reference RemoveMenu's the three
// items by title from the main menu, so they neither draw nor respond; the bar
// drops their rects the same way. Un-hiding needs a restart (the page's
// "Need2Restart2ShowMenuShortcuts" box, preferenceDlg.cpp:899-906), which is why
// nothing here ever passes NO after the first YES in a session.
- (void)setRightShortcutsHidden:(BOOL)hidden;
@property (nonatomic, readonly) BOOL rightShortcutsHidden;

// Phase 79 — the strings -drawRect: painted, in item order: the titles, then the
// right shortcuts that are drawn (so the list is 13 + 3, or 13 when they are hidden).
// The qa/phase79 dump puts this next to the titles the Accessibility API vends, which
// is the drift check: the two answers come from different code paths in the view.
// Empty means the bar has not drawn since the last invalidate.
@property (nonatomic, readonly) NSArray<NSString *> *drawnItemTitles;

// Phase 90 — the titles carrying a system-highlight box right now: the active
// (mouse) title or the focused (keyboard) one. -drawRect: paints exactly this set
// (it asks this method, so the picture and the answer a harness reads cannot
// drift apart), and the reference is only ever in ONE of the two states at a time
// — a menu bar is either being clicked or being driven by the keyboard — which is
// what makes the COUNT a claim. Phase 90's defect was a click leaving one title
// active and a different one focused, so the bar drew two boxes at once and the
// stray one (File, always File) outlived the dropdown.
//
// The second property is the same value recorded for every title the tracking loop
// opened, for the last tracking session. It exists because that loop is modal: a
// harness that clicks a title cannot run a line of code while the dropdown is up,
// and "exactly one box, on the title I clicked" is a claim about the OPEN state.
// The list is cleared when a session starts, so it holds that session and nothing
// older. Titles only — the right shortcuts ＋ ▼ ✕ are a separate pair of states.
@property (nonatomic, readonly) NSArray<NSNumber *> *highlightedTitleIndexes;
@property (nonatomic, readonly) NSArray<NSArray<NSNumber *> *> *highlightedTitleIndexesWhileOpen;

// titles: the top-level menu names with the Windows '&' mnemonics stripped
// (Notepad_plus.rc order: File Edit Search View Encoding Language Settings
// Tools Macro Run Plugins Window ?). The underline positions arrive from the
// generated NppMenuMnemonics table (same rc order).
- (instancetype)initWithTitles:(NSArray<NSString *> *)titles NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithFrame:(NSRect)frameRect NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, weak) id<NppMenuBarViewDelegate> delegate;

// The top-level titles (read-only view for tests/inspection).
@property (nonatomic, copy, readonly) NSArray<NSString *> *titles;

// Phase 61 — changeMenuLang's Entries pass (localization.cpp:397-412) renames
// the top-level menus through ModifyMenu; the port's bar is the menu, so the
// dispatcher's MenuLangTarget calls this instead. The title arrives with the
// Win32 '&' mnemonic still in it (the pack's raw name); the bar consumes it
// the same way initWithTitles' callers do — the mnemonic character is dropped
// and the underline index stays the generated table's (Tier-2 for packs whose
// '&' sits elsewhere; English keeps its position). Bounds-safe: an index past
// the end is ignored, like ModifyMenu on a missing position.
- (void)setTitleAtIndex:(NSUInteger)index title:(NSString *)rawTitle;

// Programmatic open (QA screenshot hook) — runs the same tracking loop.
- (void)openMenuAtIndex:(NSUInteger)index;

// Phase 95 — the title's rect in SCREEN coordinates (Cocoa: bottom-left origin),
// for a harness that must post a real pointer event at it. NSZeroRect for an index
// past the end. The bar's own rects, not a re-derivation: see the implementation.
- (NSRect)titleScreenRectAtIndex:(NSUInteger)index;

// Windows menu bar height (96-dpi bar is 20px; 22 matches the macOS text
// metrics used for the labels).
+ (CGFloat)barHeight;

// ---------------------------------------------------------------------------
// Phase 79 — accessibility and keyboard navigation
// ---------------------------------------------------------------------------
//
// The reference's menu bar is accessible because Win32 builds it: SetMenu hands
// the system a menu, and the system vends ROLE_SYSTEM_MENUBAR with one
// ROLE_SYSTEM_MENUITEM per title, named by the title with its '&' consumed. The
// port's bar is drawn, so it has to answer the same questions itself — and the
// answer must be the string it draws, not a paraphrase (see
// NppChromeAccessibility.h for the four chrome surfaces this covers).
//
// Keyboard: Windows reaches the menu bar with Alt (mnemonics) or F10, and macOS
// has its own single convention for the same intent — "Move focus to the menu
// bar", Ctrl+F2. Mnemonics are not ported (macOS has no Alt-mnemonic convention
// for custom views, and ⌥-letter *types* a character in the editor, so a global
// Alt-mnemonic would corrupt typing: the delta documented in this file's header
// since Phase 72). Ctrl+F2 is therefore the port's equivalent route, and once the
// bar is focused the navigation is Windows' own: Left/Right between titles
// (wrapping at both ends, as Windows wraps), Down or Return opens, Up or Escape
// gives focus back to whatever had it. The bar installs the Ctrl+F2 monitor for
// its own window; there is no system menu bar in this application to steal it.

// The item the keyboard focus is on, or NSNotFound when the bar is not focused.
// Items are the titles in draw order, then the drawn right shortcuts ＋ ▼ ✕ —
// the same set the reference's menu bar exposes as items.
@property (nonatomic, readonly) NSInteger focusedItemIndex;

// Focuses the bar (what Ctrl+F2 does). NO when the bar has no window to focus.
- (BOOL)focusFromKeyboard;

// The two Windows arrow moves, wrapping at both ends. Return the new index.
- (NSInteger)focusPreviousItem;
- (NSInteger)focusNextItem;

// Down / Return: opens the focused item (a title's dropdown, or the ▼ list).
// YES when something opened.
- (BOOL)openFocusedItem;

// Escape: hands first responder back to whoever had it before the bar was
// focused (the editor, normally) and clears the focus drawing.
- (void)releaseFocus;

// The accessible surface, readable without an AX client so the suite can assert
// the same numbers tools/nppax reads back from outside the process.
- (NSUInteger)accessibleItemCount;
- (nullable NSString *)accessibleLabelForItem:(NSUInteger)item;

@end

// Phase 61 — Win32 mnemonic consumption shared by the menu bar and the command
// dispatcher's changeMenuLang pass: "&&" is a literal '&', a single '&' marks
// the access key and is dropped from the drawn text. The reference's ModifyMenu
// stores the raw name and the system draws the underline; both port consumers
// draw the underline from the generated index table instead, so only the '&'
// characters themselves are consumed here.
FOUNDATION_EXPORT NSString *NppConsumeMenuMnemonics(NSString *rawTitle);

NS_ASSUME_NONNULL_END
