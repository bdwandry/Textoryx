// NppStatusBarView.h — the macOS counterpart of the Windows main-window
// status bar (PowerEditor/src/WinControls/StatusBar/StatusBar.cpp + the
// SB_SETTEXT/adjustParts call sites in Notepad_plus.cpp:508-514 /
// NppBigSwitch.cpp:822). Win32 STATUSCLASSNAME is a themed multi-part
// control; macOS has no analogue, so the strip is a flat owner-drawn NSView
// reproducing the Windows look and behaviour 1:1 (documented Tier-3 mapping
// in PLATFORM_MAPPING.md):
//
//   * 6 parts in the Notepad_plus_msgs.h:185-190 order (DOC_TYPE, DOC_SIZE,
//     CUR_POS, EOF_FORMAT, UNICODE_TYPE, TYPING_MODE);
//   * part widths from Notepad_plus::init (220/260/110/120/45, DOC_TYPE and
//     the size-grip zone take the slack) and StatusBar::adjustParts'
//     right-edge arithmetic (StatusBar.cpp:303-317, clientWidth - 20);
//   * flat #F0F0F0 strip, 1px part dividers (the StatusBarSubclass dark-mode
//     Polyline geometry, StatusBar.cpp:115-119), left-aligned vertically
//     centered text (DrawText DT_SINGLELINE|DT_VCENTER|DT_LEFT);
//   * NM_DBLCLK / NM_RCLICK part reactions (NppNotification.cpp:994-1075)
//     surfaced through the delegate (menus pop up at the cursor, Go To /
//     Summary commands dispatch through the dispatcher).
//
// The dark-mode repaint (StatusBarSubclass WM_ERASEBKGND + WM_PAINT,
// StatusBar.cpp:61-184) landed in Phase 55; the Find-dialog owner-draw variant
// (nbParts == 0, setOwnerDrawText) lands with the Finder dialogs (Phase 25).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// Notepad_plus_msgs.h:185-190 — the STATUSBAR_* part indices (NPPM_SETSTATUSBAR
// keeps the same numbering for plugins, Phase 59+).
enum {
	NppStatusPartDocType     = 0, // language long name ("C++ source file")
	NppStatusPartDocSize     = 1, // "length: N    lines: M"
	NppStatusPartCurPos      = 2, // "Ln: n    Col: n    Pos/Sel: ..."
	NppStatusPartEofFormat   = 3, // "Windows (CR LF)" / "Unix (LF)" / "Macintosh (CR)"
	NppStatusPartUnicodeType = 4, // "UTF-8" / "UTF-8-BOM" / ...
	NppStatusPartTypingMode  = 5, // "INS" / "OVR"
	NppStatusPartCount       = 6, // StatusBar::init(..., 6) (Notepad_plus.cpp:508)
};

@class NppStatusBarView;

// The NppNotification.cpp side of the status-bar NM_* notifications.
@protocol NppStatusBarViewDelegate <NSObject>
// NM_DBLCLK (NppNotification.cpp:994-1029) — double-click on a part; part is
// one of the NppStatusPart* values (never the size-grip zone).
- (void)statusBarView:(NppStatusBarView *)bar doubleClickedPart:(NSInteger)part;
// NM_RCLICK (:1050-1075) — right-click on a part.
- (void)statusBarView:(NppStatusBarView *)bar rightClickedPart:(NSInteger)part;
@end

@interface NppStatusBarView : NSView

- (instancetype)initWithFrame:(NSRect)frameRect NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, weak) id<NppStatusBarViewDelegate> delegate;

// Themed Win32 status bar height with the default GUI font (Segoe UI 9 →
// macOS system 11) — Tier-3 metric, PLATFORM_MAPPING.md.
+ (CGFloat)barHeight;

// StatusBar::setText (StatusBar.cpp:320-333) — nil clears the part.
// Returns NO for out-of-range part ids (the reference's assert path).
- (BOOL)setPartText:(nullable NSString *)text forPart:(NSInteger)part;
- (nullable NSString *)partTextForPart:(NSInteger)part;

// StatusBar::setPartWidth (StatusBar.cpp:275-284).
- (BOOL)setPartWidth:(CGFloat)width forPart:(NSInteger)part;

// StatusBar::adjustParts (StatusBar.cpp:303-317) — recompute the part right
// edges for a client width; runs automatically on resize (Windows: WM_SIZE →
// _statusBar.adjustParts(rc.right), NppBigSwitch.cpp:822).
- (void)adjustPartsWithWidth:(CGFloat)clientWidth;

// The part rect (dividers included) and the hit-test — the SB_GETRECT /
// NM_* dwItemSpec pair. -1 = the right-hand size-grip zone or a miss.
- (NSRect)partRectForPart:(NSInteger)part;
- (NSInteger)partAtPoint:(NSPoint)point;

// ---- Test/QA surface -------------------------------------------------------
// The part right edges computed by adjustParts (the SB_SETPARTS array).
- (CGFloat)partRightEdgeForPart:(NSInteger)part;
// The size-grip reservation (clientWidth - 20, StatusBar.cpp:307).
+ (CGFloat)sizeGripZone;

// ---- Phase 79 accessibility surface ---------------------------------------
// The same two answers the Accessibility API gives an outside client (VoiceOver,
// tools/nppax): the part count and each part's text, which is the element's AXValue
// (a status part is read, not named — see NppChromeAccessibility.h).
- (NSUInteger)accessibleItemCount;
- (nullable NSString *)accessibleValueForItem:(NSUInteger)item;

@end

NS_ASSUME_NONNULL_END
