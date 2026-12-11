// NppProgressPanel.h — macOS counterpart of the FindReplaceDlg::Progress
// popup (ScintillaComponent/FindReplaceDlg.h:639, .cpp:6958-7420, Phase 28).
//
// The Windows original runs a borderless WS_POPUP|WS_CAPTION window on a
// SECOND thread (Progress::threadFunc) while the search loop blocks the main
// thread; the loop pushes setInfo/setPercent cross-thread and polls
// isCancelled() (an event handle the Cancel button resets). The Tier-3
// macOS equivalent keeps the search loop on the main thread (same as the
// reference — results are written straight into the Finder view) and pumps
// an NSModalSession from the loop: the panel stays responsive (Cancel
// works), every other window is blocked, matching the reference's frozen
// main window + live progress window.
//
// Layout (Progress::_szClient 565x95 + setCtrlsPos): path text (full width,
// 18), "Hits:" label + value (centered pair, 18), determinate bar (10),
// Cancel button (80x25 centered). The header is the window caption.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include <string>

NS_ASSUME_NONNULL_BEGIN

@interface NppProgressPanel : NSObject

// Progress::open(hCallerWnd, header) — show the window centered over the
// caller (or screen-centered) and start the modal session the caller pumps.
// A null/empty header falls back to "Operation progress..." (cDefaultHeader).
- (void)openWithHeader:(const wchar_t *)header parent:(nullable NSWindow *)parent;

// Progress::close — end the modal session, order out.
- (void)close;

// Progress::isCancelled — false while no window is up (or before Cancel).
- (BOOL)isCancelled;

// Progress::setPercent — bar position + path + running hits, then pump.
- (void)setPercent:(int)percent fileName:(const wchar_t *)fileName hits:(int)nbHitsSoFar;

// Progress::setInfo — path text (+ hits when nbHitsSoFar >= 0), then pump.
- (void)setInfo:(const wchar_t *)info hits:(int)nbHitsSoFar;

// Pump the modal session without touching the labels (the 20 Hz-throttled
// discover loop calls setInfo only when due but still needs event flow).
- (void)processEvents;

@end

NS_ASSUME_NONNULL_END
