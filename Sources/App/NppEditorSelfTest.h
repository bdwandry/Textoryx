// NppEditorSelfTest.h — runtime verification of NppEditorView (Phase 6).
//
// Exercises the *ported* wrapper methods on a scratch (off-screen) editor:
// text API, undo/redo incl. batch grouping, the selection API, the C0 input
// filter, and the notification bridge. Windows has no equivalent unit test —
// this guards the port on every launch, mirroring NppCore::selfTest().
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <Foundation/Foundation.h>

@interface NppEditorSelfTestResult : NSObject
{
@public
	int passed;
	int failed;
	NSMutableArray<NSString *> *failures;
}
- (BOOL)allPassed;
@end

// Full API test on a scratch editor instance (does not touch the main window).
NppEditorSelfTestResult *NppEditorSelfTest(void);

// Phase 7: verify the 1:1 editor configuration (configureEditor +
// applyScintillaViewParams: margins, fold, markers, caret, colours) on a
// scratch editor instance.
NppEditorSelfTestResult *NppEditorConfigSelfTest(void);
