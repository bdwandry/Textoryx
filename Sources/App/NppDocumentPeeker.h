// NppDocumentPeeker.h — macOS counterpart of the Document Peeker popup
// (PowerEditor/src/WinControls/DocumentMap/documentSnapshot.{h,cpp} — 49 + 207
// lines + documentSnapshot.rc's IDD_DOCUMENTSNAPSHOT) and of the Notepad_plus
// side that drives it: the `_documentPeeker` member (Notepad_plus.h:367), its
// init at Notepad_plus.cpp:816, the TCN_MOUSEHOVERING/TCN_MOUSEHOVERSWITCHING
// show (NppNotification.cpp:691-728), the TCN_MOUSELEAVING hide (:758-767), the
// TCN_SELCHANGE "remember where the document was, then hide" pair (:920-946)
// and the two MISC preferences that gate all of it (docPeekOnTab /
// docPeekOnMap, Parameters.cpp:7026-7027 + :8159-8160).
//
// The Windows original is a StaticDialog whose whole body is one more Scintilla
// window: IDD_DOCUMENTSNAPSHOT is a 140x140 WS_POPUP | WS_BORDER | WS_DISABLED
// window with WS_EX_NOACTIVATE and no controls, and WM_INITDIALOG
// (documentSnapshot.cpp:38-52) creates a Scintilla child on it at zoom -10,
// without scroll bars, indent guides or modification events. Pointing it at
// another buffer's document (syncDisplay's SCI_SETDOCPOINTER) is the whole
// trick: hovering a tab shows that document's text, scrolled to where that
// document's own view has it, in a small popup that cannot take focus and
// cannot be clicked.
//
// The peek position is the same MapPosition the Document Map uses, and the two
// features share it: saveCurrentSnapshot writes one into the buffer on every
// tab change, and scrollSnapshotWith reads it back when a popup or a map needs
// to reproduce that view. Buffer::getMapPosition/setMapPosition are already the
// port's (NppCore/include/Buffer.h:455-456), so the two panels agree about
// where a document was, exactly as they do on Windows.
//
// This port reproduces that 1:1 (docs/PLATFORM_MAPPING.md, Phase 50):
//   * StaticDialog + IDD_DOCUMENTSNAPSHOT -> a borderless, non-activating,
//     key-window-refusing NSPanel with a 1 pt frame (WS_BORDER) and a
//     WS_DISABLED-equivalent never-first-responder content view;
//   * SetWindowPos(HWND_TOP, p.x, p.y + 10, ..., SWP_SHOWWINDOW |
//     SWP_NOACTIVATE) (goTo, :69-72) -> orderFrontRegardless: at the flipped
//     screen point (see goTo: for the y direction);
//   * the Scintilla child -> a third NppEditorView with
//     swallowsNotifications (the popup's dialog proc has no WM_NOTIFY case and
//     DefWindowProc does not forward one, so its notifications die there too);
//   * _rc, which StaticDialog fills with GetWindowRect at WM_INITDIALOG and
//     scrollSnapshotWith then resizes, -> the panel's screen rect.
//
// Tier-3 deltas, documented where they occur: the popup is one AppKit window
// instead of a Win32 popup plus a child window, and the 140x140 dialog-unit
// default size is the 140x140 point size the port's fixed metric mapping gives.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

@class NppEditorView;
class Buffer;
struct MapPosition;

NS_ASSUME_NONNULL_BEGIN

@interface NppDocumentPeeker : NSObject
{
	// DocumentPeeker::_pPeekerView (documentSnapshot.h:48) — the popup's own
	// Scintilla view, created by its WM_INITDIALOG (:40-41).
	NppEditorView *_peekerView;

	// StaticDialog::_rc — GetWindowRect of the window right after it was created
	// (StaticDialog.cpp:550), then resized by scrollSnapshotWith. Cocoa screen
	// coordinates (y-up); only its size and the fact that its origin is the
	// window's are read, which is what the reference's
	// `_rc.bottom != _rc.top + mapPos._height` pair of tests really asks.
	NSRect _rc;

	BOOL _isCreated;   // isCreated() — the window is made on the first doDialog
}

// DocumentPeeker::doDialog (:57-67) — create the window if this is the first
// hover, sync it to `pBuf`, then move it to the screen point `p` (the AppKit
// screen point of the hovered tab's bottom-left, the reference's ClientToScreen
// result before its +10).
- (void)doDialogAt:(NSPoint)p buf:(Buffer *)pBuf fromEditView:(NppEditorView *)scintSource;

// DocumentPeeker::syncDisplay (:75-107) — point the view at the buffer, copy
// that buffer's fold states and remembered view, then lex it.
- (void)syncDisplay:(Buffer *)buf fromEditView:(NppEditorView *)scintSource;

// DocumentPeeker::scrollSnapshotWith (:110-164) — resize the popup to the
// remembered geometry, wrap it the way the document was wrapped, pad it and
// scroll it to the remembered first visible line.
- (void)scrollSnapshotWith:(const MapPosition &)mapPos textZoneWidth:(NSInteger)textZoneWidth;

// DocumentPeeker::saveCurrentSnapshot (:166-207) — remember where `editView`
// shows its document, in that document's own buffer. Called on every tab change
// (NppNotification.cpp:935), which is what makes a later hover land on the same
// lines.
- (void)saveCurrentSnapshot:(NppEditorView *)editView;

// DockingDlgInterface/StaticDialog::display (:h) — ShowWindow.
- (void)display:(BOOL)toShow;
- (void)display;

// isCreated() — the window exists.
@property (nonatomic, readonly) BOOL isCreated;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;
// The popup's own view (the reference's _pPeekerView), for the suite.
@property (nonatomic, readonly, nullable) NppEditorView *peekerView;
// The popup's screen rect (_rc).
@property (nonatomic, readonly) NSRect rect;

// goTo (:69-72) — the placement, exposed so the suite can assert the +10 and
// the size without driving a hover.
- (void)goTo:(NSPoint)p;

@end

NS_ASSUME_NONNULL_END
