// NppDocumentMapPanel.mm — the Document Map panel (see the header for the
// Windows source map). Every method below carries the documentMap.cpp line
// numbers it ports; the reference's quirks are kept verbatim, including the
// `display(false)` that still SHOWS the overlay (documentMap.h:110-113 passes
// no argument to _vzDlg.display()), the WM_SIZE that refuses to resize a
// wrapped map (so a wrapped map keeps the width wrapMap computed instead of
// snapping to the panel), the `scrollMap()` that scrolls the map to the
// editor's top position and then to its bottom one in two separate GOTOPOS
// calls, the unguarded `zoomRatio[_displayZoom + 10]` index, the DOCUMENTMAP_
// MOUSECLICKED that scrolls the EDITOR (never the map) and the NM_DBLCLK case
// that does nothing at all in a switch that already returns TRUE for every
// notification code.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDocumentMapPanel.h"
#import "NppDarkModeSupport.h"   // nppPanelIcon (Phase 55)

#include <cmath>
#include <vector>

#include "Scintilla.h"

#include "Buffer.h"                    // getCurrentBuffer / getDocument / getLangType
#include "NppAppDefaults.h"            // MapPosition
#include "NppCommon.h"                 // wstring2string
#include "NppConstants.h"              // MODEVENTMASK_OFF
#include "NppDocking.h"                // DM_NOFOCUSWHILECLICKINGCAPTION
#include "NppScintillaViewParams.h"    // ScintillaViewParams
#include "Parameters.h"                // NppParameters

#import "menuCmdID.h"                  // IDM_VIEW_DOC_MAP

#import "NppCommandDispatcher.h"
#import "NppDockingManager.h"
#import "NppEditorView.h"              // nppSharedSvp — the NppParameters::getSVP seam
#import "NppViewManager.h"

// ---------------------------------------------------------------------------
// The overlay's colours (ViewZoneDlg's two class statics)
// ---------------------------------------------------------------------------

// documentMap.cpp:494-495 — RGB(0xFF, 0x80, 0x00) and RGB(0xFF, 0xFF, 0xFF).
// COLORREF is 0x00BBGGRR (NppColors.h), so the focus colour's low byte is the
// red component: 0x000080FF.
static COLORREF sZoneFocus = 0x000080FF;   // RGB(0xFF, 0x80, 0x00)
static COLORREF sZoneFrost = 0x00FFFFFF;   // RGB(0xFF, 0xFF, 0xFF)

// COLORREF (0x00BBGGRR) -> NSColor, the decode every docked panel uses
// (NppDocListPanel.mm:73-80).
static NSColor *NppDmColorFrom(COLORREF c)
{
	return [NSColor colorWithSRGBRed:(c & 0xFF) / 255.0
	                           green:((c >> 8) & 0xFF) / 255.0
	                            blue:((c >> 16) & 0xFF) / 255.0
	                           alpha:1.0];
}

// ---------------------------------------------------------------------------
// documentMap.cpp:152-192 — the zoomRatio table, verbatim (the comment above
// it in the reference is the table's own documentation: map zoom -10 through
// editor zoom 20, i.e. index = zoom + 10).
// ---------------------------------------------------------------------------
static constexpr double zoomRatio[]{ 1, 1, 1, 1, 1.5, 2, 2.5, 2.5, 3.5, 3.5,
4, 4.5, 5, 5, 5.5, 6, 6.5, 7, 7, 7.5, 8, 8.5, 8.5, 9.5, 9.5, 10, 10.5, 11, 11, 11.5, 12 };

// ---------------------------------------------------------------------------
// NppDmContentView — the panel's client area
// ---------------------------------------------------------------------------
// Flipped so the panel's subview frames are the reference's MoveWindow
// coordinates (y measured from the client's top), which is what WM_SIZE's
// `MoveWindow(_pMapView, 0, 0, LOWORD(lParam), HIWORD(lParam))` means.
@interface NppDmContentView : NSView
@end

@implementation NppDmContentView
- (BOOL)isFlipped { return YES; }
@end

// ---------------------------------------------------------------------------
// NppViewZoneView — ViewZoneDlg + IDC_VIEWZONECANVAS
// ---------------------------------------------------------------------------
@implementation NppViewZoneView

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		_higherY = 0;      // ViewZoneDlg() : _higherY(0), _lowerY(0)
		_lowerY = 0;
		_zoneAlpha = kNppViewZoneAlpha;
	}
	return self;
}

// The reference's canvas is an SS_OWNERDRAW **static**: it draws, it receives
// the mouse (the dialog's WM_LBUTTONDOWN/WM_MOUSEMOVE/WM_MOUSEWHEEL handlers
// run for it — measured on the Windows reference: a click in the map scrolls
// the editor), and it never takes the keyboard focus, because a static is not
// in a dialog's tab chain. The same non-focusability keeps the four
// CanvasProc keys (VK_UP/DOWN/PRIOR/NEXT) as unreachable here as they are
// there, where the subclass is installed but never receives a WM_KEYDOWN.
- (BOOL)acceptsFirstResponder { return NO; }

// The Windows dialog is a layered window at 50/256 alpha, so every pixel of
// its surface reaches the screen blended once. drawPreviewZone fills the whole
// rect with _frost and then the band with _focus, and FillRect replaces (not
// blends) what it covers, so the picture is "each pixel is either frost or
// focus, blended at 50/256". Two fills that never overlap reproduce that
// exactly without a layered surface: frost above the band, frost below it,
// focus inside it. (A single frost fill plus a blended focus fill would tint
// the band twice, which is not what the reference shows.)
- (BOOL)isFlipped { return YES; }   // the band's y values are y-down

- (NSColor *)frostColor
{
	return [NppDmColorFrom(sZoneFrost) colorWithAlphaComponent:self.zoneAlpha];
}

- (NSColor *)focusColor
{
	return [NppDmColorFrom(sZoneFocus) colorWithAlphaComponent:self.zoneAlpha];
}

// drawPreviewZone (:518-531) — the WM_DRAWITEM body.
- (void)drawRect:(NSRect)dirtyRect
{
	const NSRect rc = self.bounds;

	// The band, clamped to the canvas the way a clipped FillRect is.
	NSInteger top = self.higherY;
	NSInteger bottom = self.lowerY;
	if (bottom > top)
	{
		if (top < 0)
			top = 0;
		if (bottom > (NSInteger)rc.size.height)
			bottom = (NSInteger)rc.size.height;
	}
	const BOOL hasBand = bottom > top;

	// ::SetDCBrushColor(_frost) + FillRect(rc) — the whole canvas, in two
	// pieces around the band.
	[[self frostColor] setFill];
	if (hasBand)
	{
		if (top > 0)
			NSRectFill(NSMakeRect(rc.origin.x, rc.origin.y, rc.size.width, top));
		if ((CGFloat)bottom < rc.size.height)
			NSRectFill(NSMakeRect(rc.origin.x, bottom, rc.size.width, rc.size.height - (CGFloat)bottom));
	}
	else
	{
		NSRectFill(rc);
	}

	// ::SetDCBrushColor(_focus) + FillRect({top = _higherY, bottom = _lowerY}).
	if (hasBand)
	{
		[[self focusColor] setFill];
		NSRectFill(NSMakeRect(rc.origin.x, top, rc.size.width, (CGFloat)(bottom - top)));
	}
}

// drawZone (:56-61) — store the band and InvalidateRect(_viewZoneCanvas, NULL,
// TRUE).
- (void)drawZone:(NSInteger)hY lowerY:(NSInteger)lY
{
	_higherY = hY;
	_lowerY = lY;
	[self setNeedsDisplay:YES];
}

// getViewerHeight (:63-65) / getCurrentCenterPosY (:67-69).
- (NSInteger)viewerHeight
{
	return _lowerY - _higherY;
}

- (NSInteger)currentCenterPosY
{
	return (_lowerY - _higherY) / 2 + _higherY;
}

// setColour (:497-516) — the two class statics, the `default: return;` kept.
+ (void)setColour:(COLORREF)colour2Set forIndex:(NppViewZoneColourIndex)i
{
	switch (i)
	{
		case NppViewZoneColourFocus:
			sZoneFocus = colour2Set;
			break;
		case NppViewZoneColourFrost:
			sZoneFrost = colour2Set;
			break;
		default:
			return;
	}
}

+ (COLORREF)focusColour { return sZoneFocus; }
+ (COLORREF)frostColour { return sZoneFrost; }

// WM_LBUTTONDOWN (:558-562) — SendMessage(_hParent, DOCUMENTMAP_MOUSECLICKED,
// wParam, lParam). HIWORD(lParam) is the y in the dialog's client area, which
// in this flipped view is the converted point's y as-is.
- (void)mouseDown:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	if ([self.zoneTarget respondsToSelector:@selector(documentMapMouseClickedAtY:)])
		[self.zoneTarget documentMapMouseClickedAtY:(NSInteger)p.y];
}

// WM_MOUSEMOVE with MK_LBUTTON (:564-569) — a drag does the same thing, which
// is what makes the overlay a scroll thumb.
- (void)mouseDragged:(NSEvent *)event
{
	const NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
	if ([self.zoneTarget respondsToSelector:@selector(documentMapMouseClickedAtY:)])
		[self.zoneTarget documentMapMouseClickedAtY:(NSInteger)p.y];
}

// WM_MOUSEWHEEL (:588-593) — "Have to perform the scroll first, because the
// first/last line do not get updated until after the scroll has been parsed",
// then SendMessage(_hParent, DOCUMENTMAP_MOUSEWHEEL, ...).
- (void)scrollWheel:(NSEvent *)event
{
	if ([self.zoneTarget respondsToSelector:@selector(documentMapMouseWheel:)])
		[self.zoneTarget documentMapMouseWheel:event];
}

// CanvasProc's WM_KEYDOWN (:620-653) — the four keys, sent to
// GetParent(GetParent(canvas)) == the panel. Kept verbatim; unreachable in
// practice for the reason acceptsFirstResponder: gives.
- (void)keyDown:(NSEvent *)event
{
	switch (event.keyCode)
	{
		case 126:   // VK_UP
			[self.zoneTarget documentMapScrollWithDirection:kNppMoveUp mode:NppMoveModePerLine];
			break;
		case 125:   // VK_DOWN
			[self.zoneTarget documentMapScrollWithDirection:kNppMoveDown mode:NppMoveModePerLine];
			break;
		case 116:   // VK_PRIOR
			[self.zoneTarget documentMapScrollWithDirection:kNppMoveUp mode:NppMoveModePerPage];
			break;
		case 121:   // VK_NEXT
			[self.zoneTarget documentMapScrollWithDirection:kNppMoveDown mode:NppMoveModePerPage];
			break;
		default:
			break;
	}
}

@end

// ---------------------------------------------------------------------------
// NppDocumentMapPanel — DocumentMap
// ---------------------------------------------------------------------------
@interface NppDocumentMapPanel ()
{
	NppDmContentView *_content;
	NppEditorView *_mapView;      // DocumentMap::_pMapView
	NppViewZoneView *_vzView;     // DocumentMap::_vzDlg
}
@end

@implementation NppDocumentMapPanel

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_isClosed = NO;         // DockingDlgInterface.h:117 (the class default;
		                          // the dispatcher creates the panel lazily,
		                          // which is the reference's null _pDocMap check)
		_displayZoom = -1;      // documentMap.h:152-153
		_displayWidth = 0;
		_isTemporarilyShowing = NO;   // documentMap.h:149

		// Tier-2 repaint hop (see repaintMapView): the map is a second view of a
		// document it never edits, and the Cocoa port only invalidates the view
		// that made a change — so the changes the EDITOR makes are forwarded here
		// as the Windows build's per-view InvalidateRect would make them.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(editorViewNotification:)
		                                           name:[NppEditorView nppEditorNotification]
		                                         object:nil];
	}
	return self;
}

// DocumentMap::repaintMapView — Tier-2 for Scintilla's Win32 multi-view
// invalidation. On Windows every view of a document invalidates itself when that
// document changes (Document::NotifyModified reaches each registered Editor, and
// each answers with its own InvalidateRect), and the panel's ShowWindow and
// MoveWindow(_, TRUE) repaint the map's window on top of that. The Cocoa port
// hands a document notification to the view that made the change only, and the
// map keeps its modification mask switched off exactly like the reference
// (documentMap.cpp:377), so a view that never types would keep the pixels it had
// at its first paint forever. Asking for the repaint by hand gives the same
// picture: the map is the document, and the document just changed.
- (void)repaintMapView
{
	if (_mapView == nil)
		return;
	[_mapView.editorContentView setNeedsDisplay:YES];
	[_mapView setNeedsDisplay:YES];
}

// The SCN codes that mean "the text, the styles or the window of the document
// the map shows moved" — the ones the Windows build answers with a repaint of
// every view of that document.
- (void)editorViewNotification:(NSNotification *)note
{
	switch ([note.userInfo[@"code"] intValue])
	{
		case SCN_MODIFIED:
		case SCN_STYLENEEDED:
		case SCN_UPDATEUI:
			[self repaintMapView];
			break;
		default:
			break;
	}
}

// Notepad_plus::launchDocMap's init(hInst, getHSelf(), &pEditView) (:7939) —
// the CreateDialogIndirect hop whose WM_INITDIALOG (documentMap.cpp:370-399)
// runs.
- (void)initPanel
{
	[self buildInterface];
}

// WM_INITDIALOG (:370-399), in the reference's exact order.
- (void)buildInterface
{
	// The IDD_DOCUMENTMAP client area (142x324 dialog units; docked, the
	// container owns the size). Flipped: see NppDmContentView.
	_content = [[NppDmContentView alloc] initWithFrame:NSMakeRect(0, 0, 200, 400)];

	// :372-373 — NPPM_CREATESCINTILLAHANDLE(0, _hSelf) +
	// NPPM_INTERNAL_GETSCINTEDTVIEW. On Windows the first creates a bare
	// Scintilla window as a child of the panel (ScintillaCtrls.cpp:21-28 news a
	// ScintillaEditView and returns its HWND — NOTepad_plus's configureEditor
	// never runs on it), the second hands back the wrapper. One NppEditorView is
	// both, and it is a real editor view: the map is the document, not a picture
	// of it.
	_mapView = [[NppEditorView alloc] initWithFrame:_content.bounds];
	// documentMap.cpp:419-459 — every WM_NOTIFY the map sends dies in the
	// panel's dialog proc, so Notepad_plus::notify() must not see it (otherwise
	// the map's SCN_PAINTED drives the two-view sync and re-shows a margin the
	// map switched off).
	_mapView.swallowsNotifications = YES;
	[_content addSubview:_mapView];

	// :374-377 — zoom -10, no scroll bars, modification events off.
	[_mapView execute:SCI_SETZOOM withW:(uptr_t)(sptr_t)-10];
	[_mapView execute:SCI_SETVSCROLLBAR withW:0];
	[_mapView execute:SCI_SETHSCROLLBAR withW:0];
	[_mapView execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_OFF];

	// :379-380 — no indent guides, then the window is shown.
	[_mapView showIndentGuideLine:NO];
	[_mapView display];

	// :382 — reloadMap() (before the overlay exists: scrollMap's drawZone is
	// then a no-op on a canvas-less dialog, and the overlay's first paint below
	// picks the band up).
	[self reloadMap];

	// :384-387 — _vzDlg.init(_hInst, _hSelf) + doDialog() +
	// setTransparent(_vzDlg.getHSelf(), 50) + BringWindowToTop. The Windows
	// dialog is IDD_VIEWZONE (Win10+) — a WS_CHILD with one SS_OWNERDRAW static
	// that WM_SIZE stretches over the client; here the static and the dialog are
	// one view. Tier-2 for the transparency: the reference makes the whole
	// surface 50/256 opaque with SetLayeredWindowAttributes, and
	// drawPreviewZone fills it with two opaque, non-overlapping paints, so
	// blending each fill at 50/256 as it is drawn gives the same picture pixel
	// for pixel — without needing a layered surface inside the docked container
	// (see the Phase-49 note on layer-backed views there).
	_vzView = [[NppViewZoneView alloc] initWithFrame:_mapView.frame];
	_vzView.zoneTarget = self;
	[_content addSubview:_vzView positioned:NSWindowAbove relativeTo:_mapView];
	[self doMove];

	// :389 — setSyntaxHiliting(); :391-394 — the four margins off.
	[self setSyntaxHiliting];
	[_mapView showMargin:NppMarginLineNumber shown:NO];
	[_mapView showMargin:NppMarginSymbol shown:NO];
	[_mapView showMargin:NppMarginChangeHistory shown:NO];
	[_mapView showMargin:NppMarginFolder shown:NO];

	// NppDarkMode::setBorder — the map's permanent 1px frame (see above).
	_mapView.scrollView.borderType = NSLineBorder;

	// :396 — NppDarkMode::setBorder(_hwndScintilla) (NppDarkMode.cpp:4442-4462).
	// The helper is a plain WS_BORDER toggle: it is called with the default
	// border=true and no isEnabled() guard, so the map ALWAYS wears a 1px frame
	// whatever the theme. Tier-3 mapping (the helper itself stays a Tier-4 drop,
	// it only mutates Win32 window styles): the scroll view's line border, the
	// same NSLineBorder the editor's dark WS_BORDER branch uses
	// (-[NppEditorView setBorderEdge:]). The panel's DWS_USEOWNDARKMODE flag is
	// the reference's own "this panel paints its own dark colours" hint for the
	// docking caption; the port's dock caption follows the palette globally
	// (NppDockingContainerView), so the flag needs no extra state.

	// WM_SIZE (:401-417) — the panel's client area drives the map's size and the
	// overlay's position. Windows posts WM_SIZE to the panel after every
	// container layout pass; the frame-change notification is that hop.
	[_content setPostsFrameChangedNotifications:YES];
	[NSNotificationCenter.defaultCenter addObserver:self
		selector:@selector(clientAreaChanged:)
		name:NSViewFrameDidChangeNotification object:_content];
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// WM_SIZE (:401-417). Note the `if (!_pMapView->isWrap())`: a wrapped map keeps
// the width wrapMap computed, so a resize must NOT stretch it — only the
// overlay follows.
- (void)clientAreaChanged:(NSNotification *)note
{
	if (_mapView == nil)
		return;

	if (_vzView != nil)
	{
		if (![_mapView isWrap])
		{
			_mapView.frame = NSMakeRect(0, 0, _content.bounds.size.width, _content.bounds.size.height);
		}
		[self doMove];
	}
}

// doMove (:330-337) — GetClientRect(_hwndScintilla) + MapWindowPoints into the
// parent + MoveWindow(_vzDlg). Cocoa: the overlay's frame is the map view's
// frame in the shared (flipped) superview, i.e. the map's client rect.
//
// Tier-3: on Windows the overlay is a separate window, so the main window's
// WM_MOVING (NppBigSwitch.cpp:858-865) has to move it along. A subview moves
// with its superview, so that hop needs no port — the panel's doMove stays for
// the two places that really change the geometry (WM_SIZE above,
// DMN_FLOATDROPPED and wrapMap).
- (void)doMove
{
	if (_vzView == nil || _mapView == nil)
		return;
	_vzView.frame = _mapView.frame;
	// MoveWindow's last argument is TRUE (:336) — the map repaints with its frame.
	[self repaintMapView];
}

// reloadMap (:57-84) — hand the map the active document and sync it.
- (void)reloadMap
{
	NppEditorView *editView = [self.viewManager editView];
	if (_mapView == nil || editView == nil)
		return;

	// :61-62 — SCI_SETDOCPOINTER of the editor's current document. Two views on
	// one Document: the map is a second window on the same text, so typing in
	// the editor appears in the map with no work at all.
	const Document currentDoc = (Document)[editView execute:SCI_GETDOCPOINTER];
	[_mapView execute:SCI_SETDOCPOINTER withW:0 withL:(sptr_t)(uintptr_t)currentDoc];

	// :68-69 — the buffer.
	[_mapView setCurrentBuffer:[editView getCurrentBuffer]];

	// :72-74 — the fold states, copied from the editor.
	std::vector<size_t> lineStateVector;
	[editView getCurrentFoldStates:lineStateVector];
	[_mapView syncFoldStateWith:lineStateVector];

	// :77-80 — wrapping, only when the editor's zoom or text-zone width changed.
	if ([editView isWrap] && [self needToRecomputeWith:nil])
		[self wrapMapInView:nil];

	// :82
	[self scrollMap];

	// the document pointer changed, so the map's pixels are the old document's
	[self repaintMapView];
}

// showInMapTemporarily (:86-107) — the peek-on-map.
- (void)showInMapTemporarily:(Buffer *)buf2show fromEditView:(NppEditorView *)fromEditView
{
	if (_mapView == nil || fromEditView == nil)
		return;

	[_mapView execute:SCI_SETDOCPOINTER withW:0
	                withL:(sptr_t)(uintptr_t)buf2show->getDocument()];
	[_mapView setCurrentBuffer:buf2show];

	// :94-95 — the fold states the hovered buffer's own view left behind. The
	// identifier is the *real* edit view (a buffer reference), never the map
	// view, which is not one — getHeaderLineState would throw.
	const std::vector<size_t> &lineStateVector =
		buf2show->getHeaderLineState([fromEditView nppEngine]);
	[_mapView syncFoldStateWith:lineStateVector];

	// :98-101 — wrapping, measured against the hovered view, not the active one.
	if ([fromEditView isWrap] && [self needToRecomputeWith:fromEditView])
		[self wrapMapInView:fromEditView];

	// :103-105 — the scroll position the buffer's MapPosition remembers.
	const MapPosition mp = buf2show->getMapPosition();
	if (mp.isValid())
		[self scrollMapWith:mp];

	// :106 — the map now shows another buffer's document, which the map itself
	// never edited (Tier-2 repaint, see repaintMapView).
	[self repaintMapView];
}

// needToRecomputeWith (:116-129) — the two cached numbers.
- (BOOL)needToRecomputeWith:(NppEditorView *)editView
{
	NppEditorView *pEditView = editView ? editView : [self.viewManager editView];
	if (pEditView == nil)
		return NO;

	const intptr_t currentZoom = [pEditView execute:SCI_GETZOOM];
	if (_displayZoom != currentZoom)
		return YES;

	const NSInteger currentTextZoneWidth = [pEditView getTextZoneWidth];
	if (_displayWidth != currentTextZoneWidth)
		return YES;

	return NO;
}

// initWrapMap (:131-145) — the un-wrapped state: the map fills the client, and
// it reads the editor's text direction.
- (void)initWrapMap
{
	NppEditorView *editView = [self.viewManager editView];
	if (_mapView == nil || editView == nil)
		return;

	const NSRect rect = _content.bounds;   // getClientRect (:135-136)
	_mapView.frame = NSMakeRect(0, 0, rect.size.width, rect.size.height);
	[_mapView wrap:NO];
	// :139 — _pMapView->redraw(true): SCI_COLOURISE + InvalidateRect.
	[_mapView execute:SCI_COLOURISE withW:0 withL:(sptr_t)-1];
	[_mapView setNeedsDisplay:YES];

	// :141-143 — follow the editor's RTL state, only when it differs.
	const BOOL isRTL = [editView isTextDirectionRTL];
	if ([_mapView isTextDirectionRTL] != isRTL)
		[_mapView changeTextDirection:isRTL];
}

// changeTextDirection (:147-150).
- (void)changeTextDirection:(BOOL)isRTL
{
	[_mapView changeTextDirection:isRTL];
}

// wrapMap (:194-239) — make one map pixel be one editor pixel, so a line that
// wraps in the editor wraps at the same place in the map.
- (void)wrapMap
{
	[self wrapMapInView:nil];
}

- (void)wrapMapInView:(NppEditorView *)editView
{
	NppEditorView *pEditView = editView ? editView : [self.viewManager editView];
	if (pEditView == nil)
		return;

	const NSRect rect = _content.bounds;   // getClientRect (:197-198)

	if ([pEditView isWrap])
	{
		// :202 — the editor's text zone (client width minus the four margins).
		const NSInteger editZoneWidth = [pEditView getTextZoneWidth];

		// :205-207 — update the wrap bookkeeping, then read the table. No bounds
		// check, exactly as written: Scintilla clamps SCI_GETZOOM to
		// -10..20 (ZoomText), which is the table's 30 entries.
		_displayWidth = editZoneWidth;
		_displayZoom = [pEditView execute:SCI_GETZOOM];
		const double zr = zoomRatio[_displayZoom + 10];

		// :210 — docMapWidth = ezw / zoomRatio.
		double docMapWidth = (double)editZoneWidth / zr;

		// :212-219 — the per-monitor-DPI correction. Tier-4: macOS has no
		// per-window DPI (the port's one scale factor is the reference's
		// GetDpiForWindow on every window), so `dpi != dpiEdit` is never true
		// and the correction is the identity it is on a single-monitor Windows.
		_mapView.frame = NSMakeRect(0, 0, (NSInteger)docMapWidth, rect.size.height);
		[_mapView wrap:YES];

		// :225 — sync the wrapping indent mode.
		[_mapView execute:SCI_SETWRAPINDENTMODE
		            withW:(uptr_t)[pEditView execute:SCI_GETWRAPINDENTMODE]];

		// :227-235 — the editor's view padding, scaled down by the same ratio.
		const ScintillaViewParams &svp = nppSharedSvp();
		if (svp._paddingLeft || svp._paddingRight)
		{
			const intptr_t paddingMapLeft = (intptr_t)((double)svp._paddingLeft /
			                                           ((double)editZoneWidth / docMapWidth));
			const intptr_t paddingMapRight = (intptr_t)((double)svp._paddingRight /
			                                            ((double)editZoneWidth / docMapWidth));
			[_mapView execute:SCI_SETMARGINLEFT withW:0 withL:paddingMapLeft];
			[_mapView execute:SCI_SETMARGINRIGHT withW:0 withL:paddingMapRight];
		}
	}

	// :238 — doMove() runs on BOTH paths.
	[self doMove];
}

// scrollMap (:241-278) — mark the editor's visible window on the map.
- (void)scrollMap
{
	NppEditorView *editView = [self.viewManager editView];
	if (_mapView == nil || editView == nil)
		return;

	// :246-249 — the first and last visible character positions of the editor.
	const NSRect rcEditView = editView.bounds;
	const intptr_t higherPos = [editView execute:SCI_POSITIONFROMPOINT
	                                         withW:0 withL:0];
	const intptr_t lowerPos = [editView execute:SCI_POSITIONFROMPOINT
	                                        withW:(uptr_t)(NSInteger)rcEditView.size.width
	                                        withL:(sptr_t)(NSInteger)rcEditView.size.height];

	// :252-253 — two GOTOPOSts, the second one is what brings the bottom into
	// view. Kept as two calls.
	[_mapView execute:SCI_GOTOPOS withW:(uptr_t)higherPos];
	[_mapView execute:SCI_GOTOPOS withW:(uptr_t)lowerPos];

	// :256-258 — the band's top.
	const intptr_t higherY = [_mapView execute:SCI_POINTYFROMPOSITION
	                                       withW:0 withL:(sptr_t)higherPos];

	// :261-271 — its bottom: either the editor's window height scaled to the
	// map's line height, or where the last visible position really ends once the
	// map has wrapped it its own way.
	intptr_t lowerY = 0;
	const intptr_t lineHeightMapView = [_mapView execute:SCI_TEXTHEIGHT withW:0];
	if (![editView isWrap])
	{
		const intptr_t lineHeightEditView = [editView execute:SCI_TEXTHEIGHT withW:0];
		lowerY = higherY + lineHeightMapView * (intptr_t)rcEditView.size.height
		                                / lineHeightEditView;
	}
	else
	{
		lowerY = [_mapView execute:SCI_POINTYFROMPOSITION withW:0
		                      withL:(sptr_t)lowerPos] + lineHeightMapView;
	}

	// :276 — the overlay.
	[_vzView drawZone:higherY lowerY:lowerY];

	// the two GOTOPOS above scroll the map's own window; on Windows that is a
	// scroll of the Scintilla window and repaints it, here the view has to be
	// asked (Tier-2, see repaintMapView).
	[self repaintMapView];
}

// scrollMapWith (:280-328) — the same band, from a saved MapPosition.
- (void)scrollMapWith:(const MapPosition &)mapPos
{
	if (_mapView == nil)
		return;

	// :285-288 — what the map itself currently shows.
	const intptr_t firstVisibleDisplayLineMap = [_mapView execute:SCI_GETFIRSTVISIBLELINE];
	const intptr_t firstVisibleDocLineMap =
		[_mapView execute:SCI_DOCLINEFROMVISIBLE withW:(uptr_t)firstVisibleDisplayLineMap];
	const intptr_t nbLineMap =
		[_mapView execute:SCI_LINESONSCREEN withW:(uptr_t)firstVisibleDocLineMap];
	const intptr_t lastVisibleDocLineMap =
		[_mapView execute:SCI_DOCLINEFROMVISIBLE
		            withW:(uptr_t)(firstVisibleDisplayLineMap + nbLineMap)];

	// :290-299 — scroll so the whole zone is on screen.
	intptr_t mapLineToScroll = 0;
	if (lastVisibleDocLineMap < mapPos._lastVisibleDocLine)
		mapLineToScroll = mapPos._lastVisibleDocLine;
	else
		mapLineToScroll = mapPos._firstVisibleDocLine;
	[_mapView execute:SCI_GOTOLINE withW:(uptr_t)mapLineToScroll];

	// :301-321 — the band.
	intptr_t higherY = 0;
	intptr_t lowerY = 0;
	if (!mapPos._isWrap)
	{
		const intptr_t higherPos =
			[_mapView execute:SCI_POSITIONFROMLINE withW:(uptr_t)mapPos._firstVisibleDocLine];
		const intptr_t lowerPos =
			[_mapView execute:SCI_POSITIONFROMLINE withW:(uptr_t)mapPos._lastVisibleDocLine];
		higherY = [_mapView execute:SCI_POINTYFROMPOSITION withW:0 withL:(sptr_t)higherPos];
		lowerY = [_mapView execute:SCI_POINTYFROMPOSITION withW:0 withL:(sptr_t)lowerPos];
		if (lowerY == 0)
		{
			const intptr_t lineHeight =
				[_mapView execute:SCI_TEXTHEIGHT withW:(uptr_t)mapPos._firstVisibleDocLine];
			lowerY = mapPos._nbLine * lineHeight + mapPos._firstVisibleDocLine;
		}
	}
	else
	{
		higherY = [_mapView execute:SCI_POINTYFROMPOSITION withW:0
		                        withL:(sptr_t)mapPos._higherPos];
		const intptr_t lineHeight =
			[_mapView execute:SCI_TEXTHEIGHT withW:(uptr_t)mapPos._firstVisibleDocLine];
		lowerY = mapPos._nbLine * lineHeight + higherY;
	}

	[_vzView drawZone:higherY lowerY:lowerY];
}

// scrollMap(bool, moveMode) (:349-358) — scroll the EDITOR, then re-mark.
- (void)scrollMapWithDirection:(BOOL)direction mode:(NppMoveMode)whichMode
{
	NppEditorView *editView = [self.viewManager editView];
	if (editView == nil)
		return;

	const intptr_t firstVisibleDisplayLine = [editView execute:SCI_GETFIRSTVISIBLELINE];
	const intptr_t nbLine =
		[editView execute:SCI_LINESONSCREEN withW:(uptr_t)firstVisibleDisplayLine];
	const intptr_t nbLine2go = (whichMode == NppMoveModePerLine) ? 1 : nbLine;
	[editView execute:SCI_LINESCROLL withW:0
	                withL:(sptr_t)(direction == kNppMoveDown ? nbLine2go : -nbLine2go)];

	[self scrollMap];
}

// DOCUMENTMAP_SCROLL (WM_USER + 4) — run_dlgProc :461-467.
- (void)documentMapScrollWithDirection:(BOOL)dir mode:(NppMoveMode)mode
{
	// :464 — `moveMode mode = (lParam == 0) ? perLine : perPage;`
	[self scrollMapWithDirection:dir mode:mode];
}

// DOCUMENTMAP_MOUSECLICKED (WM_USER + 5) — run_dlgProc :469-480. The click
// scrolls the EDITOR, never the map: the band is dragged along the document by
// moving the editor's window, and scrollMap() then re-marks where it landed.
- (void)documentMapMouseClickedAtY:(NSInteger)newPosY
{
	NppEditorView *editView = [self.viewManager editView];
	if (editView == nil)
		return;

	const NSInteger currentCenterPosY = [_vzView currentCenterPosY];
	const intptr_t pixelPerLine = [_mapView execute:SCI_TEXTHEIGHT withW:0];
	const intptr_t jumpDistance = (intptr_t)newPosY - currentCenterPosY;
	const intptr_t nbLine2jump = jumpDistance / pixelPerLine;
	[editView execute:SCI_LINESCROLL withW:0 withL:(sptr_t)nbLine2jump];

	[self scrollMap];
}

// DOCUMENTMAP_MOUSEWHEEL (WM_USER + 3) — run_dlgProc :482-486, which re-sends
// the wheel to the editor view's own window; ScintillaEditView.cpp:556-559
// answers it with `DefSubclassProc(hWnd, WM_MOUSEWHEEL, wParam, lParam)`, i.e.
// "the editor got a wheel message", skipping Notepad++'s own WM_MOUSEWHEEL
// case. Tier-2: the port's equivalent is handing the NSEvent to the editor's
// own Scintilla content view, which is the view the wheel reaches when the
// pointer is over the editor. (Both views live in the port's one window, so the
// event's location converts without adjustment.)
- (void)documentMapMouseWheel:(NSEvent *)event
{
	NppEditorView *editView = [self.viewManager editView];
	if (editView == nil || event == nil)
		return;

	SCIContentView *content = [editView editorContentView];
	[content scrollWheel:event];
}

// fold (:339-342) — the map follows one fold toggle (SCN_MARGINCLICK and the
// NppNotification.cpp:684 fold-on-click).
- (void)fold:(size_t)line foldOrNot:(BOOL)foldOrNot
{
	// ScintillaEditView::fold(line, foldOrNot, false) — the third argument is
	// "don't notify", which is what keeps the map's fold from feeding back.
	[_mapView fold:line mode:(bool)foldOrNot notify:NO];
}

// foldAll (:344-347) — View > Fold All / Unfold All.
- (void)foldAll:(BOOL)mode
{
	[_mapView foldAll:mode];
}

// setSyntaxHiliting (:109-114) — re-lex the map for the buffer it shows.
- (void)setSyntaxHiliting
{
	Buffer *buf = [_mapView getCurrentBuffer];
	if (buf == nil)
		return;
	[_mapView defineDocType:buf->getLangType()];
	[_mapView showMargin:NppMarginFolder shown:NO];
}

// redraw (:360-364) — SCI_COLOURISE + DockingDlgInterface::redraw(true).
- (void)redraw
{
	[_mapView execute:SCI_COLOURISE withW:0 withL:(sptr_t)-1];
	[_content setNeedsDisplay:YES];
}

#pragma mark - NppDockablePanel (launchDocMap, Notepad_plus.cpp:7922-7975)

- (NSView *)panelContentView { return _content; }

- (NSInteger)panelDlgID { return IDM_VIEW_DOC_MAP; }   // data.dlgID (:7953)

- (NSString *)panelModuleName { return @"Notepad++::InternalFunction"; }  // NPP_INTERNAL_FUNCTION_STR (NppConstants.h:43)

- (NSString *)panelName { return DM_PANELTITLE; }      // :7956-7963

// data.uMask (:7947) — the RIGHT container, a tab icon and the panel's own
// colours (DWS_USEOWNDARKMODE is the reference's own-dark-mode flag; the port
// resolves it with the appearance switch — the palette drives the dock caption
// and the panel chrome globally, so no per-panel state is needed).
- (NSUInteger)panelUMask
{
	return DWS_DF_CONT_RIGHT | DWS_ICONTAB | DWS_USEOWNDARKMODE;
}

// data.pszAddInfo — DocumentMap::create's override (documentMap.h:95-103) puts
// `id4dockingCont.data()` there, i.e. DM_NOFOCUSWHILECLICKINGCAPTION: clicking
// this panel's caption must not take the keyboard focus away from the editor.
// The only panel that does this.
- (NSString *)panelAddInfo
{
	return [NSString stringWithUTF8String:wstring2string(DM_NOFOCUSWHILECLICKINGCAPTION).c_str()];
}

- (NSImage *)panelIcon { return nppPanelIcon(@"docmap-panel"); }   // :7942 + loadPanelIcon

- (NSRect)panelDefaultFloatRect
{
	// Windows: GetWindowRect of the freshly created panel window — here the
	// IDD_DOCUMENTMAP dialog's 142x324 dialog units, the same modest default the
	// other panels use (DockingManager.cpp:590-593).
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 200, h = 400;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// DMN_CLOSE (:423-427) — SendMessage(_hParent, WM_COMMAND, IDM_VIEW_DOC_MAP).
// The reference answers TRUE unconditionally: the posted toggle is what hides
// it, since the panel is open when the caption's close button is clicked.
- (BOOL)panelShouldClose
{
	[self.dispatcher command:IDM_VIEW_DOC_MAP];
	return YES;
}

// DMN_SWITCHIN (:429-435) — the tab was clicked: the map is on screen again, so
// it has to be brought back to the current document.
- (void)panelSwitchedIn
{
	[self vzDlgDisplay];
	[self reloadMap];
	[self setSyntaxHiliting];
}

// DMN_SWITCHOFF (:437-441) — another panel's tab took the container: the band
// would be lying, so it goes away.
- (void)panelSwitchedOff
{
	[self vzDlgDisplay:NO];
}

// DMN_FLOATDROPPED (:443-448) — the float landed: the overlay follows the new
// geometry and the band is recomputed.
- (void)panelFloatDropped
{
	[self doMove];
	[self scrollMap];
}

// The reference's `case NM_DBLCLK: return TRUE;` (:450-453) is a no-op inside a
// WM_NOTIFY case that already returns TRUE for every code (:459), and the panel
// has no other double-click surface — the overlay owns the mouse. Nothing to
// implement, and nothing to route: NppDockingContainerView's DMN_* set has no
// NM_DBLCLK, because on Windows it never reaches Notepad_plus either.

#pragma mark - Display / focus (DockingDlgInterface + documentMap.h:110-123)

// DocumentMap::display (:110-113) — the override. Note the quirk:
// `_vzDlg.display()` is called with NO argument, so display(false) hides the
// panel and shows the overlay. Harmless on Windows, where the overlay is the
// panel's own child and disappears with it, and equally harmless here, where it
// is a subview of the hidden content view. Kept verbatim.
- (void)display:(BOOL)willBeShown
{
	[_docking showDockablePanel:self visible:willBeShown];
	[self vzDlgDisplay:YES];
}

- (void)display { [self display:YES]; }

// vzDlgDisplay (:121-123) — the overlay alone.
- (void)vzDlgDisplay:(BOOL)willBeShown
{
	[_vzView setHidden:!willBeShown];
}

- (void)vzDlgDisplay { [self vzDlgDisplay:YES]; }

- (BOOL)isVisible
{
	NSWindow *w = _content.window;
	return w != nil && [w isVisible] && ![_content isHiddenOrHasHiddenAncestor];
}

#pragma mark - Self-test seams

- (BOOL)isTemporarilyShowing { return _isTemporarilyShowing; }
- (void)setTemporarilyShowing:(BOOL)tempShowing { _isTemporarilyShowing = tempShowing; }

- (NppEditorView *)mapView { return _mapView; }
- (NppViewZoneView *)viewZone { return _vzView; }

- (intptr_t)mapZoom { return [_mapView execute:SCI_GETZOOM]; }

- (CGFloat)mapViewWidth { return _mapView.frame.size.width; }

- (BOOL)mapShowsActiveDocument
{
	NppEditorView *editView = [self.viewManager editView];
	if (_mapView == nil || editView == nil)
		return NO;
	return [_mapView execute:SCI_GETDOCPOINTER] == [editView execute:SCI_GETDOCPOINTER];
}

- (BOOL)mapIsFolded:(size_t)line { return [_mapView isFolded:line]; }

- (NSInteger)viewZoneHigherY { return _vzView.higherY; }
- (NSInteger)viewZoneLowerY { return _vzView.lowerY; }
- (CGFloat)viewZoneAlpha { return _vzView.zoneAlpha; }
- (BOOL)viewZoneIsVisible
{
	return _vzView != nil && ![_vzView isHiddenOrHasHiddenAncestor];
}

@end
