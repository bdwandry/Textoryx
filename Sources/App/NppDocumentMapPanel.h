// NppDocumentMapPanel.h — macOS counterpart of the Document Map panel
// (PowerEditor/src/WinControls/DocumentMap/documentMap.{h,cpp} — 160 + 659
// lines, i.e. the DocumentMap docking dialog *and* the ViewZoneDlg overlay it
// owns) + the Notepad_plus side that drives it (launchDocMap,
// Notepad_plus.cpp:7922-7975, the IDM_VIEW_DOC_MAP toggle,
// NppCommands.cpp:1249-1270, and the ~15 _pDocMap-> hops listed below).
//
// The Windows original is DockingDlgInterface(IDD_DOCUMENTMAP) — a 142x324
// dialog with NO controls in its .rc. Its whole client area is filled by a
// second Scintilla window (documentMap.cpp:372-373: NPPM_CREATESCINTILLAHANDLE
// + NPPM_INTERNAL_GETSCINTEDTVIEW) that is pointed at the **current document**
// (reloadMap's SCI_SETDOCPOINTER, :61-62) and styled down to a thumbnail:
// zoom -10, no scroll bars, no margins, no indent guides, modification events
// off (:374-394). On top of it sits ViewZoneDlg — a borderless child window
// that covers the Scintilla area, is 50/256 opaque (NppParameters::
// setTransparent, :386), owner-draws the whole area in the "Document map"
// style's background colour and the [_higherY, _lowerY] band in its foreground
// colour (:518-531), and is the map's only input surface: its mouse press/drag
// posts DOCUMENTMAP_MOUSECLICKED, which scrolls the *editor* by the distance
// between the click and the band's centre (:469-480), and its wheel posts
// DOCUMENTMAP_MOUSEWHEEL, which the editor view re-injects as its own
// WM_MOUSEWHEEL (:482-486, ScintillaEditView.cpp:556-559).
//
// So the map is not a list of items at all — it is the document itself, shown
// twice, with the visible window of the editor marked on the second copy. This
// port reproduces that 1:1 (docs/PLATFORM_MAPPING.md, Phase 50):
//
//   * DockingDlgInterface + the launchDocMap DockedWidgetData block -> the
//     NppDockablePanel protocol on NppDockingManager (DWS_DF_CONT_RIGHT |
//     DWS_ICONTAB | DWS_USEOWNDARKMODE, dlgID IDM_VIEW_DOC_MAP, the tab icon
//     IDR_DOCMAP_ICO*, title DocumentMap/PanelTitle = "Document Map",
//     pszAddInfo = DM_NOFOCUSWHILECLICKINGCAPTION);
//   * the panel's second Scintilla window -> a second NppEditorView (the port's
//     ScintillaEditView) added to the panel's content view and pointed at the
//     same Document with SCI_SETDOCPOINTER, exactly like the reference's
//     NPPM_CREATESCINTILLAHANDLE instance;
//   * its WM_NOTIFY being swallowed -> NppEditorView.swallowsNotifications
//     (DocumentMap::run_dlgProc answers TRUE for every notification code,
//     :419-459, so Notepad_plus::notify() never sees one from the map);
//   * ViewZoneDlg + IDC_VIEWZONECANVAS -> NppViewZoneView, a flipped overlay
//     subview above the map view whose frame is the map's client rect (doMove,
//     :330-337), drawn in two non-overlapping fills (see the .mm for why that
//     is the same picture as FillRect-then-FillRect on a 50/256 window);
//   * DOCUMENTMAP_SCROLL / _MOUSECLICKED / _MOUSEWHEEL -> the panel's
//     -documentMapScrollWithDirection:mode:, -documentMapMouseClickedAtY: and
//     -documentMapMouseWheel: (the three internal WM_USER messages of
//     documentMap.cpp:39-40 + NppConstants.h:132);
//   * the ~15 Notepad_plus-side hops (fold on a margin click, foldAll, the wrap
//     toggle, the language + RTL + theme changes, SCN_PAINTED, the buffer
//     switch, the view switch, WM_SIZE, the tab hover) -> the
//     NppCommandDispatcher (DocumentMap) category.
//
// Tier-3/4 deltas, each documented where it occurs in the .mm: the overlay is
// a subview instead of a layered child window (so WM_MOVING's doMove reposition
// is unnecessary — a subview cannot be left behind by a window move), the two
// per-window DPI readings of wrapMap are one identity case on a single-scale
// display, and NppDarkMode::setBorder + the panel's own-dark-mode colours are
// the Phase-55 seam.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppDockingContainerView.h"

#include "NppBaseTypes.h"   // Win32 aliases
#include "NppColors.h"      // COLORREF

@class NppCommandDispatcher;
@class NppDockingManager;
@class NppEditorView;
@class NppViewManager;
class Buffer;
struct MapPosition;

// documentMap.h:31 — DM_PANELTITLE, the caption / tab title.
#define DM_PANELTITLE  @"Document Map"

// documentMap.h:37-40 — enum moveMode { perLine, perPage }.
typedef enum {
	NppMoveModePerLine,
	NppMoveModePerPage,
} NppMoveMode;

// documentMap.h:42-48 — ViewZoneDlg::ViewZoneColorIndex.
typedef enum {
	NppViewZoneColourFocus,
	NppViewZoneColourFrost,
} NppViewZoneColourIndex;

// documentMap.cpp:42-43 — `static constexpr bool moveDown = true;` /
// `moveUp = false;`, the DOCUMENTMAP_SCROLL wParam.
static const BOOL kNppMoveDown = YES;
static const BOOL kNppMoveUp   = NO;

// documentMap.cpp:386 — NppParameters::setTransparent(_vzDlg.getHSelf(), 50),
// "0 <= transparancy < 256". The reference hands 50 to
// SetLayeredWindowAttributes' bAlpha; the overlay's own alpha is that value
// over 256.
static const CGFloat kNppViewZoneAlpha = 50.0 / 256.0;

NS_ASSUME_NONNULL_BEGIN

// ---------------------------------------------------------------------------
// NppViewZoneView — ViewZoneDlg + its IDC_VIEWZONECANVAS static
// ---------------------------------------------------------------------------
// One view does both jobs: the dialog's message handling (mouse press/drag,
// wheel, the canvas subclass' four keys) and the canvas' WM_DRAWITEM body
// (drawPreviewZone). The two Windows windows draw and receive as one surface
// here, and the reference's dialog has exactly one control, which fills it.
@interface NppViewZoneView : NSView
// _hParent — the DocumentMap panel, which owns the three message handlers.
@property (nonatomic, weak) id zoneTarget;
// ViewZoneDlg::_higherY/_lowerY (drawZone, :56-61). Document coordinates of
// the map view, y-down, as SCI_POINTYFROMPOSITION reports them.
@property (nonatomic) NSInteger higherY;
@property (nonatomic) NSInteger lowerY;
// getViewerHeight (:63-65) and getCurrentCenterPosY (:67-69).
- (NSInteger)viewerHeight;
- (NSInteger)currentCenterPosY;
// ViewZoneDlg::setColour (:497-516) — the two class-level colours, fed by
// Notepad_plus::drawDocumentMapColoursFromStylerArray (Notepad_plus.cpp:6780).
+ (void)setColour:(COLORREF)colour2Set forIndex:(NppViewZoneColourIndex)i;
+ (COLORREF)focusColour;
+ (COLORREF)frostColour;
// The reference's SetLayeredWindowAttributes bAlpha, as a component alpha (see
// the .mm for why the port blends per fill instead of layering the surface).
// kNppViewZoneAlpha unless a test restages it.
@property (nonatomic) CGFloat zoneAlpha;
// drawZone (:56-61) — store the band and repaint the canvas.
- (void)drawZone:(NSInteger)hY lowerY:(NSInteger)lY;
// The two fills as the reference paints them (the suite's read of
// drawPreviewZone): the frost colour, the focus colour and the band's range.
- (NSColor *)frostColor;
- (NSColor *)focusColor;
@end

// ---------------------------------------------------------------------------
// NppDocumentMapPanel — DocumentMap
// ---------------------------------------------------------------------------
@interface NppDocumentMapPanel : NSObject <NppDockablePanel>
{
	// DocumentMap::_displayZoom/_displayWidth (documentMap.h:152-153) — the
	// wrap bookkeeping needToRecomputeWith compares against.
	intptr_t _displayZoom;
	intptr_t _displayWidth;

	// DocumentMap::_isTemporarilyShowing (documentMap.h:149, the peek-on-map
	// flag the SCN_PAINTED handler tests at NppNotification.cpp:619).
	BOOL _isTemporarilyShowing;
}

// The panel writes into the editor through the view manager (the reference's
// ScintillaEditView **_ppEditView, documentMap.h:145), docks through the
// docking manager and posts its own toggle command through the dispatcher
// (the DMN_CLOSE hop, documentMap.cpp:423-427).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppDockingManager *docking;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// DockingDlgInterface::_isClosed (setClosed/isClosed, read by
// NppCommands.cpp:1251 to decide whether the menu item opens or closes).
@property (nonatomic) BOOL isClosed;
// IsWindowVisible(_hSelf).
@property (nonatomic, readonly) BOOL isVisible;

// DocumentMap::_pMapView (documentMap.h:146) — the second Scintilla view. It
// is a real editor view: the map is the document, not a picture of it.
@property (nonatomic, readonly) NppEditorView *mapView;
// DocumentMap::_vzDlg (documentMap.h:147) — the overlay.
@property (nonatomic, readonly) NppViewZoneView *viewZone;

// _isTemporarilyShowing (documentMap.h:137-138) — while the pointer rests on
// another tab, the map shows THAT buffer, and the editor's own scroll updates
// must not overwrite it (NppNotification.cpp:619).
@property (nonatomic, readonly) BOOL isTemporarilyShowing;
- (void)setTemporarilyShowing:(BOOL)tempShowing;

// launchDocMap's init(hInst, hParent, &pEditView) (:7939) — the dialog-creation
// hop, i.e. WM_INITDIALOG (:370-399): create the map view, style it down,
// reloadMap, create the overlay at 50/256 alpha, setSyntaxHiliting, hide the
// four margins. The dispatcher calls it right after wiring
// viewManager/docking/dispatcher, before registering the panel.
- (void)initPanel;

// ---- the map itself (documentMap.cpp) -------------------------------------
// reloadMap (:57-84) — point the map at the active document, copy its buffer,
// fold states and wrapping, then scrollMap.
- (void)reloadMap;
// showInMapTemporarily (:86-107) — the peek-on-map: show another buffer in the
// map, using the fold states and the scroll position the *hovered* tab's view
// left in its buffer.
- (void)showInMapTemporarily:(Buffer *)buf2show fromEditView:(NppEditorView *)fromEditView;
// wrapMap (:194-239) — resize the map to editZoneWidth / zoomRatio[zoom + 10]
// so one map pixel is one editor pixel, sync the wrap indent mode and the
// padding, then doMove. The optional argument is the reference's default
// `const ScintillaEditView *editView = nullptr`.
- (void)wrapMap;
- (void)wrapMapInView:(nullable NppEditorView *)editView;
// initWrapMap (:131-145) — the opposite: un-wrap the map to the full client
// width and follow the editor's text direction.
- (void)initWrapMap;
// scrollMap (:241-278) — mark the editor's visible window on the map.
- (void)scrollMap;
// scrollMap(bool, moveMode) (:349-358) — scroll the EDITOR by one line / one
// page, then re-mark. The keyboard path of the (unreachable) canvas keys.
- (void)scrollMapWithDirection:(BOOL)direction mode:(NppMoveMode)whichMode;
// scrollMapWith (:280-328) — mark a saved MapPosition instead of the live
// editor, the peek-on-map path.
- (void)scrollMapWith:(const MapPosition &)mapPos;
// doMove (:330-337) — the overlay follows the map's client rect.
- (void)doMove;
// fold/foldAll (:339-347) — keep the map's fold state in step with the editor.
- (void)fold:(size_t)line foldOrNot:(BOOL)foldOrNot;
- (void)foldAll:(BOOL)mode;
// setSyntaxHiliting (:109-114) — re-lex the map for the buffer's language.
- (void)setSyntaxHiliting;
// changeTextDirection (:147-150).
- (void)changeTextDirection:(BOOL)isRTL;
// redraw (:360-364) — SCI_COLOURISE + repaint.
- (void)redraw;

// ---- the three internal messages (documentMap.cpp:39-40, NppConstants.h:132)
// DOCUMENTMAP_SCROLL (WM_USER + 4) — :461-467.
- (void)documentMapScrollWithDirection:(BOOL)dir mode:(NppMoveMode)mode;
// DOCUMENTMAP_MOUSECLICKED (WM_USER + 5) — :469-480. `newPosY` is the click's
// y in the overlay's (y-down) coordinates, the reference's HIWORD(lParam).
- (void)documentMapMouseClickedAtY:(NSInteger)newPosY;
// DOCUMENTMAP_MOUSEWHEEL (WM_USER + 3) — :482-486, which re-injects the wheel
// into the editor view; `event` is the wheel event to hand over.
- (void)documentMapMouseWheel:(NSEvent *)event;

// ---- the panel's own windows ----------------------------------------------
// DocumentMap::display (:110-113) — the override that also shows the overlay.
- (void)display:(BOOL)willBeShown;
- (void)display;
// vzDlgDisplay (:121-123) — the overlay alone (the toggle hides both).
- (void)vzDlgDisplay:(BOOL)willBeShown;
- (void)vzDlgDisplay;

// ---- self-test seams ------------------------------------------------------
// needToRecomputeWith (:116-129) — the zoom/width change test, exposed.
- (BOOL)needToRecomputeWith:(nullable NppEditorView *)editView;
// The map view's zoom (SCI_GETZOOM) and width — the two numbers wrapMap drives.
- (intptr_t)mapZoom;
- (CGFloat)mapViewWidth;
// Whether the map currently shows the active buffer's document.
- (BOOL)mapShowsActiveDocument;
// The map's fold state for a line (the panel's fold/foldAll effect).
- (BOOL)mapIsFolded:(size_t)line;
// The overlay's band, as drawZone left it.
- (NSInteger)viewZoneHigherY;
- (NSInteger)viewZoneLowerY;
// The overlay's alpha and whether it is on screen.
- (CGFloat)viewZoneAlpha;
- (BOOL)viewZoneIsVisible;

@end

NS_ASSUME_NONNULL_END
