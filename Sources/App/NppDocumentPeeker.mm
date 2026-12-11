// NppDocumentPeeker.mm — the Document Peeker popup (see the header for the
// Windows source map). Every method below carries the documentSnapshot.cpp line
// numbers it ports; the reference's quirks are kept verbatim, including the
// popup being sized from the *peeker's own* line height in
// saveCurrentSnapshot (so the remembered height is the thumbnail's, not the
// editor's), the width being derived as a ratio of the editor's own
// width/height rather than taken from it, the 512 KB `canScroll()` cutoff that
// makes a large document open the popup at its very first line, and the fact
// that a popup is never torn down — it is a member object of Notepad_plus and
// simply hides between hovers.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDocumentPeeker.h"

#import <objc/runtime.h>

#include "Scintilla.h"

#include "Buffer.h"
#include "NppAppDefaults.h"          // MapPosition
#include "NppConstants.h"            // MODEVENTMASK_OFF
#include "NppScintillaViewParams.h"  // ScintillaViewParams

#import "NppEditorView.h"             // nppSharedSvp — the NppParameters::getSVP seam

// The IDD_DOCUMENTSNAPSHOT dialog's 140x140 dialog units (documentSnapshot.rc),
// i.e. the popup's size before scrollSnapshotWith resizes it to the remembered
// MapPosition. The port's fixed metric mapping reads dialog units as points.
static const CGFloat kPeekerWidth = 140;
static const CGFloat kPeekerHeight = 140;

// goTo's `p.y + 10` — the gap between the tab and the popup, in the same units
// as the screen coordinates it is added to.
static const CGFloat kPeekerTabGap = 10;

// ---------------------------------------------------------------------------
// NppPeekerContentView — the popup's client area
// ---------------------------------------------------------------------------
// WS_BORDER is the 1 pt frame, and WS_DISABLED means the window can never take
// the keyboard: the popup is a picture. Both live here, because on macOS the
// frame is drawn by the content view (a borderless window has none) and the
// refusal is the view's, not the window's.
@interface NppPeekerContentView : NSView
@end

@implementation NppPeekerContentView
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return NO; }   // WS_DISABLED
- (BOOL)becomeFirstResponder { return NO; }

- (void)drawRect:(NSRect)dirtyRect
{
	// WS_BORDER's static edge. Drawn last so it sits over the map view's own
	// edge pixels, which is what a window frame does to its client area.
	[NSColor.separatorColor setStroke];
	const NSRect r = NSInsetRect(self.bounds, 0.5, 0.5);
	[NSBezierPath strokeRect:r];
}
@end

// ---------------------------------------------------------------------------
// NppDocumentPeeker
// ---------------------------------------------------------------------------
@implementation NppDocumentPeeker

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		// DocumentPeeker() = default (documentSnapshot.h:31): no view, no
		// window, and _rc is an unset RECT until StaticDialog's WM_INITDIALOG
		// fills it. Notepad_plus.cpp:816's init(hInst, hwnd) only records the
		// parent, which this port's window-owning class does not need.
		_peekerView = nil;
		_isCreated = NO;
		_rc = NSZeroRect;

		// Tier-2 repaint hop, the same one the Document Map needs (see
		// NppDocumentMapPanel's repaintMapView): the popup shows a document it
		// never edits, and the Cocoa port only invalidates the view that made the
		// change, so the edits the real editor makes never reach it.
		[NSNotificationCenter.defaultCenter addObserver:self
		                                       selector:@selector(editorViewNotification:)
		                                           name:[NppEditorView nppEditorNotification]
		                                         object:nil];
	}
	return self;
}

- (void)dealloc
{
	[NSNotificationCenter.defaultCenter removeObserver:self];
}

// DocumentPeeker::repaintPeekerView — the popup's stand-in for the Windows
// build's per-view InvalidateRect. Only worth doing while the window is up.
- (void)repaintPeekerView
{
	if (_peekerView == nil || [self window] == nil)
		return;
	[_peekerView.editorContentView setNeedsDisplay:YES];
	[_peekerView setNeedsDisplay:YES];
}

- (void)editorViewNotification:(NSNotification *)note
{
	switch ([note.userInfo[@"code"] intValue])
	{
		case SCN_MODIFIED:
		case SCN_STYLENEEDED:
		case SCN_UPDATEUI:
			[self repaintPeekerView];
			break;
		default:
			break;
	}
}

- (BOOL)isCreated { return _isCreated; }

- (BOOL)isVisible
{
	return _isCreated && [[self window] isVisible];
}

- (NppEditorView *)peekerView { return _peekerView; }
- (NSRect)rect { return _rc; }

// The popup window. Windows makes it on the first doDialog's
// `if (!isCreated()) create(IDD_DOCUMENTSNAPSHOT)` (:59-62); the same laziness
// here, because the reference's popup exists from the first hover only, and a
// hover never happens with docPeekOnTab off (the default). The window is kept on
// an associated object rather than an ivar so the header stays free of AppKit
// window types.
static const void *kPeekerWindowKey = &kPeekerWindowKey;

- (NSWindow *)window
{
	return objc_getAssociatedObject(self, kPeekerWindowKey);
}

- (void)createWindow
{
	// WS_POPUP | WS_BORDER | WS_SYSMENU | WS_DISABLED + WS_EX_NOACTIVATE, from a
	// dialog template with no controls. AppKit: a borderless non-activating
	// panel (no title bar exists in the template's WS_POPUP-without-caption
	// shape, and the border is the content view's), which refuses key status, so
	// the editor keeps the keyboard while the popup is on screen.
	NSPanel *panel = [[NSPanel alloc]
		initWithContentRect:NSMakeRect(0, 0, kPeekerWidth, kPeekerHeight)
		          styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
		            backing:NSBackingStoreBuffered
		              defer:NO];
	panel.releasedWhenClosed = NO;
	panel.hidesOnDeactivate = NO;
	panel.hasShadow = YES;

	NppPeekerContentView *content = [[NppPeekerContentView alloc]
		initWithFrame:NSMakeRect(0, 0, kPeekerWidth, kPeekerHeight)];
	panel.contentView = content;

	// WM_INITDIALOG (:38-52) — NPPM_CREATESCINTILLAHANDLE +
	// NPPM_INTERNAL_GETSCINTEDTVIEW, then the same style-down the map gets.
	_peekerView = [[NppEditorView alloc]
		initWithFrame:NSMakeRect(0, 0, kPeekerWidth, kPeekerHeight)];
	// The popup's dialog proc has no WM_NOTIFY case and its DefWindowProc does
	// not forward one to the main window (documentSnapshot.cpp:34-55 returns
	// FALSE for everything else), so Notepad_plus::notify() never sees a
	// notification from this view either.
	_peekerView.swallowsNotifications = YES;
	[_peekerView execute:SCI_SETZOOM withW:(uptr_t)(sptr_t)-10];
	[_peekerView execute:SCI_SETVSCROLLBAR withW:0];
	[_peekerView execute:SCI_SETHSCROLLBAR withW:0];
	[_peekerView execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_OFF];
	[_peekerView showIndentGuideLine:NO];

	// :49 — MoveWindow(_pPeekerView, 0, 0, _rc.right - _rc.left,
	// _rc.bottom - _rc.top). _rc is the just-created window's rect, so this is
	// "the view fills the client area".
	_peekerView.frame = content.bounds;
	[content addSubview:_peekerView];

	// :50 — _pPeekerView->display().
	[_peekerView display];

	// StaticDialog::dlgProc's WM_INITDIALOG GetWindowRect (StaticDialog.cpp:550)
	// — the rect every later size test compares against.
	_rc = NSMakeRect(0, 0, kPeekerWidth, kPeekerHeight);

	objc_setAssociatedObject(self, kPeekerWindowKey, panel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	_isCreated = YES;
}

// doDialog (:57-67).
- (void)doDialogAt:(NSPoint)p buf:(Buffer *)pBuf fromEditView:(NppEditorView *)scintSource
{
	if (!_isCreated)
		[self createWindow];

	[self syncDisplay:pBuf fromEditView:scintSource];

	// :66 — goTo(p), after the sync: the popup is sized by the sync (through
	// scrollSnapshotWith) and placed by goTo, which uses the same _rc.
	[self goTo:p];
}

// goTo (:69-72) — SetWindowPos(_hSelf, HWND_TOP, p.x, p.y + 10, w, h,
// SWP_SHOWWINDOW | SWP_NOACTIVATE).
//
// Tier-2 for the y direction: Windows screen coordinates grow downwards and
// SetWindowPos places a window's TOP-left, so `p.y + 10` hangs the popup 10 px
// below the tab. AppKit screen coordinates grow upwards and an NSWindow's frame
// origin is its BOTTOM-left, so the same picture is `p.y - 10 - height`. `p` is
// the AppKit screen point of the tab's bottom edge (the reference's
// TabCtrl_GetItemRect().bottom, which is that same visual edge).
- (void)goTo:(NSPoint)p
{
	NSWindow *panel = [self window];
	if (panel == nil)
		return;

	const CGFloat w = _rc.size.width;
	const CGFloat h = _rc.size.height;
	[panel setFrame:NSMakeRect(p.x, p.y - kPeekerTabGap - h, w, h) display:YES];
	[panel orderFrontRegardless];
	// SWP_SHOWWINDOW repaints the window and MoveWindow's bRepaint above the
	// view: the popup shows a document it never edits, so nothing else would
	// (Tier-2, see repaintPeekerView).
	[self repaintPeekerView];
}

// syncDisplay (:75-107).
- (void)syncDisplay:(Buffer *)buf fromEditView:(NppEditorView *)scintSource
{
	if (_peekerView == nil || buf == nullptr || scintSource == nil)
		return;

	// :79-80 — the popup shows that buffer's document.
	[_peekerView execute:SCI_SETDOCPOINTER withW:0
	                   withL:(sptr_t)(uintptr_t)buf->getDocument()];
	[_peekerView setCurrentBuffer:buf];

	// :85-86 — the fold states the hovered buffer's own view left behind. The
	// identifier is a real edit view (a buffer reference), never this popup's.
	const std::vector<size_t> &lineStateVector =
		buf->getHeaderLineState([scintSource nppEngine]);
	[_peekerView syncFoldStateWith:lineStateVector];

	// :91-95 — reproduce the remembered view, but only when it is worth it:
	// isValid() means a snapshot was ever taken, and canScroll() gives up past
	// 512 KB "for the performance issue" (the popup then shows the document's
	// first lines, which is the reference's behaviour, not a gap).
	const MapPosition mp = buf->getMapPosition();
	if (mp.isValid() && mp.canScroll())
		[self scrollSnapshotWith:mp textZoneWidth:[scintSource getTextZoneWidth]];

	// :97-103 — lex it, and hide every margin.
	[_peekerView defineDocType:buf->getLangType()];
	[_peekerView showMargin:NppMarginFolder shown:NO];
	[_peekerView showMargin:NppMarginLineNumber shown:NO];
	[_peekerView showMargin:NppMarginSymbol shown:NO];
	[_peekerView showMargin:NppMarginChangeHistory shown:NO];

	// :105 — no caret in a picture.
	[_peekerView execute:SCI_SETCARETSTYLE withW:(uptr_t)CARETSTYLE_INVISIBLE];
}

// scrollSnapshotWith (:110-164).
- (void)scrollSnapshotWith:(const MapPosition &)mapPos textZoneWidth:(NSInteger)textZoneWidth
{
	if (_peekerView == nil)
		return;

	BOOL hasBeenChanged = NO;

	// :116-129 — grow the popup to the remembered geometry. The reference's two
	// tests are "the current height/width is not the wanted one", written out of
	// the RECT fields; _rc is the window's rect here, so the size test is the
	// same question.
	if (mapPos._height != -1 && _rc.size.height != (CGFloat)mapPos._height)
	{
		_rc.size.height = (CGFloat)mapPos._height;
		hasBeenChanged = YES;
	}
	if (mapPos._width != -1 && _rc.size.width != (CGFloat)mapPos._width)
	{
		_rc.size.width = (CGFloat)mapPos._width;
		hasBeenChanged = YES;
	}
	if (hasBeenChanged)
	{
		_peekerView.frame = NSMakeRect(0, 0, _rc.size.width, _rc.size.height);
		// MoveWindow's bRepaint = TRUE (:128) — the resized view has to paint the
		// area the new size uncovered, and AppKit only does that on its own for
		// views with an autoresizing mask.
		[_peekerView setNeedsDisplay:YES];
		[_peekerView.superview setNeedsDisplay:YES];
	}

	// :135-136 — wrap it the way the document was wrapped.
	[_peekerView wrap:mapPos._isWrap ? YES : NO];
	[_peekerView execute:SCI_SETWRAPINDENTMODE withW:(uptr_t)mapPos._wrapIndentMode];

	// :141-149 — the editor's view padding, scaled into the popup's width.
	const ScintillaViewParams &svp = nppSharedSvp();
	if (svp._paddingLeft || svp._paddingRight)
	{
		const NSInteger docPeekerWidth = [_peekerView getTextZoneWidth];
		const NSInteger paddingMapLeft = (NSInteger)((double)svp._paddingLeft /
		                                             ((double)textZoneWidth / (double)docPeekerWidth));
		const NSInteger paddingMapRight = (NSInteger)((double)svp._paddingRight /
		                                              ((double)textZoneWidth / (double)docPeekerWidth));
		[_peekerView execute:SCI_SETMARGINLEFT withW:0 withL:paddingMapLeft];
		[_peekerView execute:SCI_SETMARGINRIGHT withW:0 withL:paddingMapRight];
	}

	// :154 — SCI_HOMEDISPLAY: undo any horizontal scroll first...
	[_peekerView execute:SCI_HOMEDISPLAY];
	// :161 — ...then scroll down to the remembered first visible display line.
	// SCI_LINESCROLL is relative, and after HOMEDISPLAY the first visible line
	// is 0, so the relative amount lands exactly on it.
	[_peekerView execute:SCI_LINESCROLL withW:0 withL:(sptr_t)mapPos._firstVisibleDisplayLine];
}

// saveCurrentSnapshot (:166-207) — remember where the editor shows this
// document. Runs on every tab change (NppNotification.cpp:935), before the
// switch, so the numbers are the outgoing document's.
- (void)saveCurrentSnapshot:(NppEditorView *)editView
{
	if (_peekerView == nil || editView == nil)
		return;

	Buffer *buffer = [editView getCurrentBuffer];
	if (buffer == nullptr)
		return;

	MapPosition mapPos = buffer->getMapPosition();

	// :174-177 — the visible line range, in display and in document lines.
	mapPos._firstVisibleDisplayLine = [editView execute:SCI_GETFIRSTVISIBLELINE];
	mapPos._firstVisibleDocLine =
		[editView execute:SCI_DOCLINEFROMVISIBLE withW:(uptr_t)mapPos._firstVisibleDisplayLine];
	mapPos._nbLine =
		[editView execute:SCI_LINESONSCREEN withW:(uptr_t)mapPos._firstVisibleDisplayLine];
	mapPos._lastVisibleDocLine =
		[editView execute:SCI_DOCLINEFROMVISIBLE
		            withW:(uptr_t)(mapPos._firstVisibleDisplayLine + mapPos._nbLine)];

	// :179-180 — the height is the POPUP's line height (the thumbnail's own
	// scale), which is what makes the popup show the same number of lines.
	const intptr_t lineHeight =
		[_peekerView execute:SCI_TEXTHEIGHT withW:(uptr_t)mapPos._firstVisibleDocLine];
	mapPos._height = mapPos._nbLine * lineHeight;

	// :183-192 — the width is the editor's aspect ratio applied to that height.
	const NSRect editorRect = editView.bounds;
	intptr_t marginWidths = 0;
	for (int m = 0; m < 4; ++m)
	{
		marginWidths += [editView execute:SCI_GETMARGINWIDTHN withW:(uptr_t)m];
	}
	const double editViewWidth = (double)editorRect.size.width - (double)marginWidths;
	const double editViewHeight = (double)editorRect.size.height;
	mapPos._width = (intptr_t)((editViewWidth / editViewHeight) * (double)mapPos._height);

	// :194-199 — the wrap state, and the top position when wrapped (that is the
	// only case where the visible window does not start at a line boundary).
	mapPos._wrapIndentMode = [editView execute:SCI_GETWRAPINDENTMODE];
	mapPos._isWrap = [editView isWrap] ? true : false;
	if ([editView isWrap])
	{
		mapPos._higherPos = [editView execute:SCI_POSITIONFROMPOINT withW:0 withL:0];
	}

	// :202 — the 512 KB cutoff lives in canScroll(), fed by this number.
	mapPos._KByteInDoc = (intptr_t)([editView getCurrentDocLen] / 1024);

	// :205 — into the buffer, where the Document Map reads the same fields.
	buffer->setMapPosition(mapPos);
}

#pragma mark - Display

- (void)display:(BOOL)toShow
{
	NSWindow *panel = [self window];
	if (panel == nil)
		return;
	if (toShow)
		[panel orderFrontRegardless];
	else
		[panel orderOut:nil];
}

- (void)display { [self display:YES]; }

@end
