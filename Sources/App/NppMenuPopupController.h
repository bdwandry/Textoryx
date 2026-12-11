// NppMenuPopupController.h — Windows-style owner-drawn dropdown menus
// (Phase 18, user decision 2026-11-20 "Pixel Perfect").
//
// Native NSMenu popups are macOS-styled (rounded panel, ⌘ glyphs, macOS
// metrics) and cannot be fully restyled, so every in-app dropdown — menu
// bar, toolbar dropdown/chevron, status-bar part popups, tab context menu —
// is drawn by this controller instead: flat dark background, square corners,
// Windows hover band, ✓/● check marks, › submenu arrows, dimmed disabled
// items, Ctrl+… accelerator column, Windows column metrics. The live NSMenu
// stays the single data source (items, tags, key equivalents, validate-
// MenuItem: enablement, images), so command routing is unchanged.
//
// Tracking model: TrackPopupMenu semantics — a modal loop (polling event
// loop, the NppDockGripper precedent) that owns the whole menu tree (a stack
// of popup windows), submenu open/close delays (SM_SUBMENUSHOWDELAY),
// keyboard navigation (arrows/Enter/Esc/type-ahead) and menu-bar slide-along
// (Left/Right or hover onto a neighbour title).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NppMenuPopupResult) {
	NppMenuPopupClosed = 0,   // normal dismissal (item executed, Esc, click outside)
	NppMenuPopupSlide,        // menu-bar mode: move to another top-level title
};

@interface NppMenuPopupController : NSObject

// Show `menu` with its top-left corner at `topLeft` (screen coordinates,
// y-up NS convention — the point is the TOP-left of the popup) and run the
// modal tracking loop. Blocks until dismissed (like popUpMenuPositioningItem:).
//
// menuBarTitleRects: screen-space NSRect values of the menu-bar titles
// (non-nil enables slide-along + Left/Right title switching);
// activeTitleIndex: the currently highlighted title index.
// slideOut: receives the title index to slide to when returning Slide.
+ (NppMenuPopupResult)trackMenu:(NSMenu *)menu
                     atScreenTop:(NSPoint)topLeft
                    parentWindow:(nullable NSWindow *)parentWindow
              menuBarTitleRects:(nullable NSArray<NSValue *> *)menuBarTitleRects
               activeTitleIndex:(NSInteger)activeTitleIndex
                    slideToTitle:(nullable NSInteger *)slideOut;

// Convenience: context-menu style — anchored at the current mouse location
// (the TrackPopupMenu-at-cursor equivalent).
+ (void)trackContextMenu:(NSMenu *)menu inWindow:(nullable NSWindow *)parentWindow;

// The shared menu palette (single tuning point for the whole renderer;
// Windows LIGHT menu values measured from the reference, 96 dpi — the
// factory scheme; the dark scheme arrives with the Phase-55 theme):
//   strip/dropdown #FFFFFF, border/separator #A6A6A6, text/accelerator
//   #000000, disabled #808080, selection band #4F94F3 with white text.
+ (NSColor *)colorBackground;
+ (NSColor *)colorBorder;
+ (NSColor *)colorText;
+ (NSColor *)colorAccelerator;
+ (NSColor *)colorDisabled;
+ (NSColor *)colorHoverBand;
+ (NSColor *)colorSeparator;
+ (NSColor *)colorGlyph;
+ (NSColor *)colorGlyphDisabled;
// Menu-bar active title: the Windows system-highlight box (blue, white text).
+ (NSColor *)colorTitleBox;
+ (NSColor *)colorTitleBoxText;

// The menu font both the strip and the dropdowns share (NONCLIENTMETRICS
// lfMenuFont equivalent — Segoe UI 9pt = 12 px em at 96 dpi (measured from
// the reference); the port renders it in SF 12pt (documented font delta).
+ (NSFont *)menuFont;

// Format an NSMenuItem key equivalent the way Windows menus print it
// ("Ctrl+Shift+S", "Alt+F4"); "" when none.
+ (NSString *)windowsAcceleratorForItem:(NSMenuItem *)item;

// QA seam (self-test): the row model of a live menu WITHOUT showing it —
// per visible row @{title, separator, enabled, submenu, accel, checked,
// mnemonic}.
+ (NSArray<NSDictionary *> *)describeMenu:(NSMenu *)menu;

// Mnemonic (access-key) underline data for the owner-drawn chrome. The
// dispatcher associates the index from the generated .rc table
// (NppMenuMnemonics.h) when it builds each item; -1 = no underline.
void NppMenuItemSetMnemonic(NSMenuItem *item, NSInteger index);
NSInteger NppMenuItemMnemonic(NSMenuItem *item);

// title attributed with the Windows single-character mnemonic underline
// (index = NppMenuItemMnemonic / nppMenuMnemonicIndexForPopupTitle; -1 =
// plain). Shared by the dropdown renderer and the menu-bar strip.
+ (NSAttributedString *)mnemonicString:(NSString *)title
                                 index:(NSInteger)index
                                  font:(NSFont *)font
                                 color:(NSColor *)color;

@end

NS_ASSUME_NONNULL_END
