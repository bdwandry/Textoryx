// NppPrinter.mm — verbatim port of ScintillaComponent/Printer.cpp (see the
// header for the Tier map). Line citations in comments are Printer.cpp lines
// unless stated otherwise.
#import "NppPrinter.h"

#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>

#include "NppConstants.h"      // FONTSTYLE_BOLD/FONTSTYLE_ITALIC
#include "NppInternalVars.h"   // expandNppEnvironmentStrs
#include "NppEditorVarProvider.h"	// the $(...) answers (:270-321)
#include "Buffer.h"            // getFullPathName
#import "NppEditorView.h"

// ---------------------------------------------------------------------------
// The wide/NSString pair (the same static-helper pattern the dispatcher and
// the other App .mm files use; wchar_t is UTF-32 here).
// ---------------------------------------------------------------------------

static NSString *NppNSStringFromW(const wchar_t *w, size_t len)
{
	if (!w || len == 0)
		return @"";
	NSData *d = [NSData dataWithBytes:w length:len * sizeof(wchar_t)];
	return [[NSString alloc] initWithData:d encoding:NSUTF32LittleEndianStringEncoding] ?: @"";
}

static NSString *NppNSStringFromW(const std::wstring &w)
{
	return NppNSStringFromW(w.c_str(), w.size());
}

static std::wstring NppWFromNSString(NSString *s)
{
	if (s.length == 0)
		return std::wstring();
	NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
	std::wstring out(d.length / sizeof(wchar_t), L'\0');
	std::memcpy(out.data(), d.bytes, d.length);
	return out;
}

// ---------------------------------------------------------------------------
// Printer.cpp:24-30 — replaceStr, verbatim (the first occurrence only, which
// is why a header field carrying two $(CURRENT_PRINTING_PAGE) shows the page
// number in the first one and the literal token in the second).
// ---------------------------------------------------------------------------

void NppReplaceStr(std::wstring &str, const std::wstring &str2BeReplaced,
                   const std::wstring &replacement)
{
	size_t pos = str.find(str2BeReplaced);

	if (pos != str.npos)
		str.replace(pos, str2BeReplaced.length(), replacement);
}

// The MulDiv seam (winbase.h): round(a*b/c) — the reference uses it for the
// mm->device-unit margins (:107-110) and the point->device-unit font height
// (:138/:158, which the 72 dpi space makes the point size itself).
static inline int NppMulDiv(int number, int numerator, int denominator)
{
	return static_cast<int>((2 * number * numerator + denominator) / (2 * denominator));
}

// ---------------------------------------------------------------------------
// The band font (Printer.cpp:133-147/153-166).
// ---------------------------------------------------------------------------

static NSString *NppBandFaceName(NSString *faceName)
{
	// :136/:156 — the empty name defaults to Arial; Tier-2: Arial is not on
	// macOS and Helvetica is its metric-compatible twin.
	NSString *name = faceName.length ? faceName : @"Arial";
	if ([name caseInsensitiveCompare:@"Arial"] == NSOrderedSame)
		name = @"Helvetica";
	return name;
}

static CTFontRef NppCreateBandFont(NSString *faceName, int pointSize, int styleBits)
{
	// CreateFont(MulDiv(fontSize, dpi, 72), ..., fontWeight, isFontItalic, ...)
	// (:138-147/:158-166) — the 72 dpi space makes the height the point size.
	CTFontSymbolicTraits traits = 0;
	if (styleBits & FONTSTYLE_BOLD)   // :134/:154
		traits |= kCTFontBoldTrait;
	if (styleBits & FONTSTYLE_ITALIC) // :135/:155
		traits |= kCTFontItalicTrait;

	CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)NppBandFaceName(faceName),
	                                      pointSize, NULL);
	if (traits)
	{
		const CTFontRef styled = CTFontCreateCopyWithSymbolicTraits(font, 0, NULL, traits, traits);
		if (styled)
		{
			CFRelease(font);
			font = styled;
		}
	}
	return font;
}

NppPrintFontMetrics NppPrintFontMetricsFor(NSString *faceName, int pointSize, int styleBits)
{
	// The SelectObject + GetTextMetrics + tmHeight + tmExternalLeading block
	// (:149-151/:168-170). Tier-2: ascent + descent + leading of the same face
	// at the same size is the CoreText line pitch.
	NppPrintFontMetrics m{};
	const CTFontRef font = NppCreateBandFont(faceName, pointSize, styleBits);
	m.ascent = CTFontGetAscent(font);
	m.descent = CTFontGetDescent(font);
	m.leading = CTFontGetLeading(font);
	m.lineHeight = static_cast<int>(std::lround(m.ascent + m.descent + m.leading));
	CFRelease(font);
	return m;
}

// ---------------------------------------------------------------------------
// The frPrint/rc block (Printer.cpp:75-234), pure.
// ---------------------------------------------------------------------------

NppPrintFrame NppComputePrintFrame(const PrintSettings &printSettings, NSSize pageSize,
                                   NppPrintFontMetrics headerMetrics,
                                   NppPrintFontMetrics footerMetrics)
{
	NppPrintFrame f{};

	// Tier-2 device model: the print context is a 72 pt/inch space, so
	// GetDeviceCaps(LOGPIXELSX/Y) = 72 (:83-84), DPtoLP is the identity
	// (:125-129) and the physical (unprintable) margins are 0 — CoreGraphics
	// hands out the whole paper and CUPS clips what the device cannot print
	// (:92-104).
	f.rectPhysMargins = NppDockRect{};
	f.pageW = pageSize.width;
	f.pageH = pageSize.height;

	// :105-123 — the Preferences ▸ Print margins are millimetres;
	// MulDiv(mm*100, 72, 2540) is the mm->point conversion at 72 dpi.
	if (printSettings.isUserMargePresent())
	{
		f.userMargins.left = NppMulDiv(static_cast<int>(printSettings._marge.left) * 100, 72, 2540);
		f.userMargins.top = NppMulDiv(static_cast<int>(printSettings._marge.top) * 100, 72, 2540);
		f.userMargins.right = NppMulDiv(static_cast<int>(printSettings._marge.right) * 100, 72, 2540);
		f.userMargins.bottom = NppMulDiv(static_cast<int>(printSettings._marge.bottom) * 100, 72, 2540);

		f.rectMargins.left = std::max<long>(f.rectPhysMargins.left, f.userMargins.left);
		f.rectMargins.top = std::max<long>(f.rectPhysMargins.top, f.userMargins.top);
		f.rectMargins.right = std::max<long>(f.rectPhysMargins.right, f.userMargins.right);
		f.rectMargins.bottom = std::max<long>(f.rectPhysMargins.bottom, f.userMargins.bottom);
	}
	else
	{
		f.rectMargins = f.rectPhysMargins;
	}

	f.headerLineHeight = headerMetrics.lineHeight;  // :138-151
	f.footerLineHeight = footerMetrics.lineHeight;  // :158-170

	// :173-175 — printMarge is the FOOTER font's pitch + half of it (the
	// second GetTextMetrics at :173 still reads the footer font).
	f.printMarge = footerMetrics.lineHeight + footerMetrics.lineHeight / 2;

	// :222-229 — note the reference's own formula: rc.right/rc.bottom subtract
	// the LEFT/TOP physical margins, kept verbatim.
	f.rc.left = static_cast<int>(f.rectMargins.left - f.rectPhysMargins.left);
	f.rc.top = static_cast<int>(f.rectMargins.top - f.rectPhysMargins.top);
	f.rc.right = static_cast<int>(f.pageW - f.rectMargins.right - f.rectPhysMargins.left);
	f.rc.bottom = static_cast<int>(f.pageH - f.rectMargins.bottom - f.rectPhysMargins.top);
	f.rcPage.left = 0;
	f.rcPage.top = 0;
	f.rcPage.right = static_cast<int>(f.pageW - f.rectPhysMargins.left - f.rectPhysMargins.right - 1);
	f.rcPage.bottom = static_cast<int>(f.pageH - f.rectPhysMargins.top - f.rectPhysMargins.bottom - 1);

	// :231-234
	f.rc.top += f.printMarge;
	f.rc.bottom -= f.printMarge;
	f.rc.left += f.printMarge;
	f.rc.right -= f.printMarge;

	// :262 / :295 — the header/footer bands cut into the text area.
	if (printSettings.isHeaderPresent())
		f.rc.top += f.headerLineHeight + f.headerLineHeight / 2;
	if (printSettings.isFooterPresent())
		f.rc.bottom -= f.footerLineHeight + f.footerLineHeight / 2;

	return f;
}

// ---------------------------------------------------------------------------
// ExtTextOut seams (:373-374/386-387/398-399/460-461/473-474/484-485).
// ---------------------------------------------------------------------------

// ETO_OPAQUE fills rcw with the SetBkColor white first; ETO_CLIPPED clips to
// rcw. The ink is the SetTextColor black (:353-354/:443-444). The text matrix
// (1,-1) is what the vendored SurfaceImpl uses for its flipped views
// (QuartzTextLayout.h:66), so text stands upright in the y-down page space.
static void NppDrawBandText(CGContextRef ctx, CTFontRef font, NSString *text,
                            CGFloat x, CGFloat baselineY, CGRect rcw,
                            BOOL opaque, BOOL clipped)
{
	if (text.length == 0)
		return;

	if (opaque)
	{
		CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
		CGContextFillRect(ctx, rcw);
	}
	if (clipped)
	{
		CGContextSaveGState(ctx);
		CGContextClipToRect(ctx, rcw);
	}

	CGColorRef black = CGColorCreateGenericRGB(0.0, 0.0, 0.0, 1.0);
	NSDictionary *attrs = @{ (id)kCTFontAttributeName : (__bridge id)font,
	                            (id)kCTForegroundColorAttributeName : (__bridge id)black };
	const CTLineRef line = CTLineCreateWithAttributedString(
		(__bridge CFAttributedStringRef)[[NSAttributedString alloc] initWithString:text attributes:attrs]);
	CGColorRelease(black);

	CGContextSetTextMatrix(ctx, CGAffineTransformMakeScale(1.0, -1.0));
	CGContextSetTextPosition(ctx, x, baselineY);
	CTLineDraw(line, ctx);
	CFRelease(line);

	if (clipped)
		CGContextRestoreGState(ctx);
}

// The GetTextExtentPoint32 seam (:385/:397/:472/:483) — the line's
// typographic bounds (Tier-2).
static CGFloat NppBandTextWidth(CTFontRef font, NSString *text)
{
	NSDictionary *attrs = @{ (id)kCTFontAttributeName : (__bridge id)font };
	const CTLineRef line = CTLineCreateWithAttributedString(
		(__bridge CFAttributedStringRef)[[NSAttributedString alloc] initWithString:text attributes:attrs]);
	const CGFloat width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
	CFRelease(line);
	return width;
}

// The CreatePen(0, 1, 0x00000000) + MoveToEx/LineTo rule (:403-408/:489-495).
// The +0.5 centers the 1 pt stroke on the pixel row the GDI pen covers.
static void NppStrokeBandRule(CGContextRef ctx, CGFloat left, CGFloat right, CGFloat y)
{
	CGContextSaveGState(ctx);
	CGContextSetRGBStrokeColor(ctx, 0, 0, 0, 1);
	CGContextSetLineWidth(ctx, 1.0);
	CGContextMoveToPoint(ctx, left, y + 0.5);
	CGContextAddLineToPoint(ctx, right, y + 0.5);
	CGContextStrokePath(ctx);
	CGContextRestoreGState(ctx);
}

// ---------------------------------------------------------------------------
// The RUNCOMMAND_USER provider (the NppBigSwitch.cpp:1071-1240 handlers) is
// npp::NppEditorVarProvider, shared with the Run dialog since Phase 60
// (Sources/App/NppEditorVarProvider.{h,mm}).
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// The NSPrintPanel accessory: the PrintDlg "Selection" radio (the
// PD_SELECTION/PD_NOSELECTION pair of :59 and the PD_SELECTION gate of :202).
// Tier-4: the native panel has no Selection radio, so the reference's radio
// becomes this checkbox (the same seam Word/Pages use).
// ---------------------------------------------------------------------------

@interface NppPrintSelectionAccessory : NSViewController <NSPrintPanelAccessorizing>
@property (nonatomic, strong) NSButton *selectionCheck;
@property (nonatomic, assign) BOOL selectionEnabled;
@end

@implementation NppPrintSelectionAccessory

- (void)loadView
{
	self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 280, 44)];
	self.selectionCheck = [NSButton checkboxWithTitle:@"Selection" target:self
	                                           action:@selector(selectionChanged:)];
	self.selectionCheck.frame = NSMakeRect(12, 12, 200, 18);
	[self.view addSubview:self.selectionCheck];
}

- (void)viewWillAppear
{
	// PrintDlg only offers the Selection radio when PD_SELECTION is set and
	// PD_NOSELECTION is not (:59) — i.e. only when there IS a selection.
	self.selectionCheck.enabled = self.selectionEnabled;
	if (!self.selectionEnabled)
		self.selectionCheck.state = NSControlStateValueOff;
}

- (void)selectionChanged:(id)sender
{
	// The panel observes localizedSummaryItems for its summary pane.
	[self willChangeValueForKey:@"localizedSummaryItems"];
	[self didChangeValueForKey:@"localizedSummaryItems"];
}

- (NSArray<NSDictionary<NSPrintPanelAccessorySummaryKey, NSString *> *> *)localizedSummaryItems
{
	NSString *state = self.selectionCheck.state == NSControlStateValueOn ? @"Yes" : @"No";
	return @[ @{ NSPrintPanelAccessorySummaryItemNameKey : @"Selection",
	             NSPrintPanelAccessorySummaryItemDescriptionKey : state } ];
}

@end

// ---------------------------------------------------------------------------
// The Printer.h:46-51 member block, as the class extension the page view and
// the engine share.
// ---------------------------------------------------------------------------

@interface NppPrinter ()
{
	NppEditorView *_pSEView;   // notowned: Printer.h:47 _pSEView

	// The _pdlg mirror (Printer.h:46) — Flags plus the fields init sets.
	uint32_t _flags;
	int _nFromPage;
	int _nToPage;
	int _nMinPage;
	int _nMaxPage;
	int _nCopies;

	size_t _startPos;   // Printer.h:48
	size_t _endPos;     // Printer.h:49
	BOOL _isRTL;        // Printer.h:50

	NSSize _pageSize;
	NppPrintFrame _frame;
	NppPrintFontMetrics _headerMetrics;
	NppPrintFontMetrics _footerMetrics;
	CTFontRef _fontHeader;   // owns: the SelectObject pair (:149/:168)
	CTFontRef _fontFooter;   // owns:
	BOOL _headerPresent;
	BOOL _footerPresent;
	NSString *_headerL;
	NSString *_headerM;
	NSString *_headerR;
	NSString *_footerL;
	NSString *_footerM;
	NSString *_footerR;

	std::vector<Sci_CharacterRangeFull> _pages;   // the per-page chrg values
	NSUInteger _measuredPages;
	BOOL _started;
	BOOL _marginHidden;
	BOOL _marginWasShown;
}

// The panel's accessory (nil when PD_RETURNDEFAULT skipped the panel).
@property (nonatomic, strong, nullable) NppPrintSelectionAccessory *accessory;

- (void)applyPanelResultForPageRange:(NSRange)pageRange
							panelRan:(BOOL)panelRan
					  printSelection:(BOOL)printSelection
							pageSize:(NSSize)pageSize;
- (NSUInteger)startPrint;
- (void)finishPrint;
- (void)drawPage:(NSUInteger)pageNum inContext:(CGContextRef)ctx;
@end

// ---------------------------------------------------------------------------
// NppPrintPageView — the StartPage/EndPage carrier.
// ---------------------------------------------------------------------------

@interface NppPrintPageView : NSView
@property (nonatomic, weak) NppPrinter *printer;
@end

@implementation NppPrintPageView

// The GDI page space is top-down, and the vendored Scintilla Cocoa views are
// flipped too (ScintillaView.mm:399-401), which is what makes the FORMATRANGE
// rc values pass straight through.
- (BOOL)isFlipped
{
	return YES;
}

// The PrintDlg-result seam: the operation has run its panel (or skipped it
// for PD_RETURNDEFAULT), so the page-range radio and the Selection checkbox
// are final here — the moment the reference's StartDoc just ran.
- (BOOL)knowsPageRange:(NSRangePointer)range
{
	NppPrinter *p = _printer;
	if (p == nil)
	{
		*range = NSMakeRange(1, 0);
		return YES;
	}

	const NSPrintOperation *op = NSPrintOperation.currentOperation;
	[p applyPanelResultForPageRange:op.pageRange
	                       panelRan:(p.accessory != nil)
	                 printSelection:(p.accessory.selectionCheck.state == NSControlStateValueOn)
	                       pageSize:op.printInfo.paperSize];

	// The StartDoc..loop-start block, including the measurement loop.
	const NSUInteger n = [p startPrint];
	*range = NSMakeRange(1, n);
	return YES;
}

- (NSRect)rectForPage:(NSInteger)page
{
	return self.bounds;
}

- (void)drawRect:(NSRect)dirtyRect
{
	// The one-based page currently being drawn (NSPrintOperation.h:128-130 —
	// the SDK exposes no NSPageInfo here).
	[self.printer drawPage:NSPrintOperation.currentOperation.currentPage
	             inContext:NSGraphicsContext.currentContext.CGContext];
}

@end

// ---------------------------------------------------------------------------
// NppPrinter — Printer.h:31-51.
// ---------------------------------------------------------------------------

@implementation NppPrinter

- (instancetype)init
{
	self = [super init];
	if (self)
	{
		_fontHeader = nullptr;
		_fontFooter = nullptr;
		// The reference learns the paper size from the printer DC inside
		// StartDoc. doPrint overwrites this from NSPrintInfo, but the seams
		// that skip the print operation (measurePagesInto:, the QA renderers
		// before their explicit pageSize:) need a stand-in, and a zero page
		// would give a degenerate rc that formats nothing. US Letter is the
		// reference's own default paper (Printer.cpp never queries anything
		// else on a US install).
		_pageSize = NSMakeSize(612, 792);
	}
	return self;
}

- (void)dealloc
{
	if (_fontHeader)
		CFRelease(_fontHeader);
	if (_fontFooter)
		CFRelease(_fontFooter);
}

// Printer::init (Printer.cpp:32-67) — verbatim.
- (void)initForEditView:(NppEditorView *)pSEView
             showDialog:(BOOL)showDialog
               startPos:(size_t)startPos
                 endPos:(size_t)endPos
                  isRTL:(BOOL)isRTL
{
	_pSEView = pSEView;
	_startPos = startPos;
	_endPos = endPos;
	// :40-47 — the PRINTDLG field block (hDC/hDevMode/hooks all stay 0: the
	// port has no DC handle store, NSPrintOperation owns the context).
	_flags = NppPD_USEDEVMODECOPIES | NppPD_ALLPAGES | NppPD_RETURNDC;
	_nFromPage = 1;
	_nToPage = 1;
	_nMinPage = 1;
	_nMaxPage = 0xffff;   // "We do not know how many pages in the document
	                      // until the printer is selected" (:44-45)
	_nCopies = 1;

	// :59 — See if a range has been selected
	_flags |= (startPos != endPos) ? NppPD_SELECTION : NppPD_NOSELECTION;

	// :61-65 — "Don't display dialog box, just use the default printer and
	// options"
	if (!showDialog)
		_flags |= NppPD_RETURNDEFAULT;

	_isRTL = isRTL;
}

// Printer.h:37-42 — `if (!::PrintDlg(&_pdlg)) return 0; return doPrint(true);`
// Tier-4: NSPrintOperation drives the NSPrintPanel; a cancelled panel answers
// 0 exactly like PrintDlg returning 0. PD_RETURNDEFAULT skips the panel and
// prints straight to the default printer with the shared NSPrintInfo.
- (NSUInteger)doPrint
{
	// The StartDoc seam (:177-184): the document name is the buffer's full
	// path (the reference's lpszDocName), which the operation carries as the
	// job title (and as the suggested "Save as PDF" name).
	Buffer *pBuf = [_pSEView getCurrentBuffer];
	const std::wstring docName = pBuf != nullptr ? pBuf->getFullPathName() : std::wstring();

	NSPrintInfo *printInfo = [NSPrintInfo.sharedPrintInfo mutableCopy];
	_pageSize = printInfo.paperSize;

	NppPrintPageView *pageView = [[NppPrintPageView alloc]
		initWithFrame:NSMakeRect(0, 0, _pageSize.width, _pageSize.height)];
	pageView.printer = self;

	NSPrintOperation *op = [NSPrintOperation printOperationWithView:pageView printInfo:printInfo];
	if (op == nil)
	{
		// The StartDoc < 0 branch (:184-193): NativeLangSpeaker's
		// "PrintError" box — its empty default title resolves to the
		// speaker's common-error "Error" (localization.cpp:1517-1520).
		[self showPrintErrorBox];
		return 0;
	}
	op.jobTitle = NppNSStringFromW(docName);

	const BOOL showDialog = (_flags & NppPD_RETURNDEFAULT) == 0;
	op.showsPrintPanel = showDialog;
	if (showDialog)
	{
		// A freshly created panel carries the Copies field (the
		// PD_USEDEVMODECOPIES seam) and the page-range radio (the
		// PD_PAGENUMS seam), and no preview — the Windows PrintDlg's
		// control set. The reference's Selection radio joins it as the
		// accessory checkbox.
		op.printPanel = [NSPrintPanel printPanel];
		NppPrintSelectionAccessory *acc = [[NppPrintSelectionAccessory alloc] init];
		acc.selectionEnabled = (_flags & NppPD_SELECTION) != 0;
		[op.printPanel addAccessoryController:acc];
		self.accessory = acc;
	}

	// Synchronous, application-modal — the PrintDlg..EndDoc block of the
	// reference. Cancel answers NO, exactly like PrintDlg's 0.
	const BOOL ok = [op runOperation];

	// The EndDoc/DeleteDC/DeleteObject tail (:507-518) — only for a print that
	// actually started (a cancelled panel never reached StartDoc).
	[self finishPrint];
	self.accessory = nil;

	// :520 — pageNum - 1, the page count the loop processed.
	return ok ? _measuredPages : 0;
}

// The reference's dead doPrint(false) variant (Printer.h:43 — the only
// caller passes true; Printer.cpp:339-340 is its printPage = false branch):
// the measurement-only loop, kept as the port's seam.
- (NSUInteger)measurePagesInto:(std::vector<Sci_CharacterRangeFull> *)ranges
{
	const NSUInteger n = [self startPrint];
	*ranges = _pages;
	[self finishPrint];
	return n;
}

// ---------------------------------------------------------------------------
// The QA renderers — the same layout/bands/FORMATRANGE the render pass makes,
// straight into caller-owned offscreen contexts. They never touch a printer.
// ---------------------------------------------------------------------------

- (NSUInteger)renderPDFToPath:(NSString *)path pageSize:(NSSize)pageSize
{
	// The panel-less all-pages configuration: no PD_PAGENUMS, no PD_SELECTION.
	_flags &= ~(NppPD_PAGENUMS | NppPD_SELECTION);
	_pageSize = pageSize;
	const NSUInteger n = [self startPrint];

	CGRect mediaBox = CGRectMake(0, 0, pageSize.width, pageSize.height);
	const CFURLRef url = (__bridge CFURLRef)[NSURL fileURLWithPath:path];
	const CGContextRef pdf = CGPDFContextCreateWithURL(url, &mediaBox, NULL);
	if (pdf)
	{
		for (NSUInteger i = 1; i <= n; ++i)
		{
			CGPDFContextBeginPage(pdf, NULL);
			CGContextSaveGState(pdf);
			// The flipped print view gives the y-down page space natively;
			// the y-up PDF context needs the explicit flip.
			CGContextTranslateCTM(pdf, 0, pageSize.height);
			CGContextScaleCTM(pdf, 1.0, -1.0);
			[self drawPage:i inContext:pdf];
			CGContextRestoreGState(pdf);
			CGPDFContextEndPage(pdf);
		}
		CFRelease(pdf);
	}

	[self finishPrint];
	return n;
}

- (NSUInteger)renderPNGsToDir:(NSString *)dir pageSize:(NSSize)pageSize
{
	_flags &= ~(NppPD_PAGENUMS | NppPD_SELECTION);
	_pageSize = pageSize;
	const NSUInteger n = [self startPrint];

	const size_t w = static_cast<size_t>(std::lround(pageSize.width));
	const size_t h = static_cast<size_t>(std::lround(pageSize.height));
	const CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();

	for (NSUInteger i = 1; i <= n; ++i)
	{
		const CGContextRef bmp = CGBitmapContextCreate(NULL, w, h, 8, 0, cs,
		                                               kCGImageAlphaPremultipliedLast);
		if (bmp)
		{
			// Same story as the PDF: the bitmap context is y-up (a rect at
			// user y = 0 lands in the PNG's bottom row), so the page space
			// needs the explicit flip.
			CGContextSaveGState(bmp);
			CGContextTranslateCTM(bmp, 0, h);
			CGContextScaleCTM(bmp, 1.0, -1.0);
			[self drawPage:i inContext:bmp];
			CGContextRestoreGState(bmp);

			const CGImageRef image = CGBitmapContextCreateImage(bmp);
			if (image)
			{
				NSString *file = [NSString stringWithFormat:@"%@/page-%03lu.png",
				                        dir, static_cast<unsigned long>(i)];
				CFURLRef url = (__bridge CFURLRef)[NSURL fileURLWithPath:file];
				const CGImageDestinationRef dst = CGImageDestinationCreateWithURL(
					url, CFSTR("public.png"), 1, NULL);
				if (dst)
				{
					CGImageDestinationAddImage(dst, image, NULL);
					CGImageDestinationFinalize(dst);
					CFRelease(dst);
				}
				CFRelease(image);
			}
			CGContextRelease(bmp);
		}
	}

	CGColorSpaceRelease(cs);
	[self finishPrint];
	return n;
}

// ---------------------------------------------------------------------------
// The engine.
// ---------------------------------------------------------------------------

- (void)applyPanelResultForPageRange:(NSRange)pageRange
							panelRan:(BOOL)panelRan
					  printSelection:(BOOL)printSelection
							 pageSize:(NSSize)pageSize
{
	// The PrintDlg result bits: the page-range radio answers PD_PAGENUMS with
	// the chosen nFromPage/nToPage (:336-337, :503), and the Selection radio
	// decides whether PD_SELECTION survives the :202 gate. Without a panel
	// (PD_RETURNDEFAULT) neither bit moves — the reference keeps the init
	// flags exactly as they were.
	if (pageRange.location != NSNotFound)
	{
		_flags |= NppPD_PAGENUMS;
		_nFromPage = static_cast<int>(pageRange.location);
		_nToPage = static_cast<int>(pageRange.location + pageRange.length - 1);
	}
	if (panelRan)
	{
		if (printSelection)
			_flags |= NppPD_SELECTION;
		else
			_flags &= ~NppPD_SELECTION;
	}

	_pageSize = pageSize;
}

// The GetLocalTime + GetDateFormat/GetTimeFormat block (:254-258).
// Tier-2: LOCALE_USER_DEFAULT is the user's locale; DATE_SHORTDATE/
// DATE_LONGDATE are the short/long date styles; TIME_NOSECONDS is the short
// time (macOS' short time carries no seconds, matching the flag). The
// reference's 64-wchar_t buffers become a 63-character clamp.
static NSString *NppLocaleDateStyle(NSDateFormatterStyle style)
{
	NSDateFormatter *f = [[NSDateFormatter alloc] init];
	f.locale = NSLocale.currentLocale;
	f.dateStyle = style;
	f.timeStyle = NSDateFormatterNoStyle;
	NSString *s = [f stringFromDate:NSDate.date];
	return s.length > 63 ? [s substringToIndex:63] : s;
}

static NSString *NppLocaleTimeNoSeconds(void)
{
	NSDateFormatter *f = [[NSDateFormatter alloc] init];
	f.locale = NSLocale.currentLocale;
	f.dateStyle = NSDateFormatterNoStyle;
	f.timeStyle = NSDateFormatterShortStyle;
	NSString *s = [f stringFromDate:NSDate.date];
	return s.length > 63 ? [s substringToIndex:63] : s;
}

// The header/footer pipeline (:236-323): the three date variables first
// (replaceStr, first occurrence each), then expandNppEnvironmentStrs into the
// 256-wide headerL/M/R buffers.
- (void)buildBandsWithSettings:(const PrintSettings &)ps
{
	const npp::NppEditorVarProvider provider(_pSEView);

	const std::wstring shortDate = NppWFromNSString(NppLocaleDateStyle(NSDateFormatterShortStyle));
	const std::wstring longDate = NppWFromNSString(NppLocaleDateStyle(NSDateFormatterLongStyle));
	const std::wstring time = NppWFromNSString(NppLocaleTimeNoSeconds());

	// :245-247 — the three tokens.
	const std::wstring shortDateVar = L"$(SHORT_DATE)";
	const std::wstring longDateVar = L"$(LONG_DATE)";
	const std::wstring timeVar = L"$(TIME)";

	auto expandField = [&](const std::wstring &raw) -> NSString * {
		if (raw.empty())
			return @"";   // :265 — the != L"" gate leaves the buffer empty
		std::wstring s = raw;
		NppReplaceStr(s, shortDateVar, shortDate);   // :267-269
		NppReplaceStr(s, longDateVar, longDate);
		NppReplaceStr(s, timeVar, time);
		const int headerSize = 256;   // :236
		wchar_t out[headerSize] = L"";
		npp::expandNppEnvironmentStrs(s.c_str(), out, headerSize, provider);
		return NppNSStringFromW(out, wcslen(out));
	};

	// :260-291 — the header half.
	_headerPresent = ps.isHeaderPresent();
	if (_headerPresent)
	{
		_headerL = expandField(ps._headerLeft);
		_headerM = expandField(ps._headerMiddle);
		_headerR = expandField(ps._headerRight);
	}

	// :293-323 — the footer half.
	_footerPresent = ps.isFooterPresent();
	if (_footerPresent)
	{
		_footerL = expandField(ps._footerLeft);
		_footerM = expandField(ps._footerMiddle);
		_footerR = expandField(ps._footerRight);
	}
}

// The reference's StartDoc..EndDoc bracket minus the page drawing (:177-505):
// the fonts, the layout, the bands, the margin hide, the print colour mode
// and the measurement loop. Returns the page count (pageNum - 1, :520).
- (NSUInteger)startPrint
{
	const PrintSettings &ps = NppParameters::getInstance().getNppGUI()._printSettings;   // :73

	// The font pair (:133-170) — the metrics first (the GetTextMetrics seam),
	// then the CTFonts the bands draw with.
	const int headerSize1 = ps._headerFontSize ? ps._headerFontSize : 9;   // :133
	const int footerSize1 = ps._footerFontSize ? ps._footerFontSize : 9;   // :153
	_headerMetrics = NppPrintFontMetricsFor(NppNSStringFromW(ps._headerFontName),
	                                        headerSize1, ps._headerFontStyle);
	_footerMetrics = NppPrintFontMetricsFor(NppNSStringFromW(ps._footerFontName),
	                                        footerSize1, ps._footerFontStyle);
	if (_fontHeader)
		CFRelease(_fontHeader);
	if (_fontFooter)
		CFRelease(_fontFooter);
	_fontHeader = NppCreateBandFont(NppNSStringFromW(ps._headerFontName), headerSize1, ps._headerFontStyle);
	_fontFooter = NppCreateBandFont(NppNSStringFromW(ps._footerFontName), footerSize1, ps._footerFontStyle);

	_frame = NppComputePrintFrame(ps, _pageSize, _headerMetrics, _footerMetrics);

	[self buildBandsWithSettings:ps];

	// :326-328 — hide the line-number margin unless the setting prints it;
	// :507-508 restores it (in -finishPrint).
	_marginWasShown = [_pSEView hasMarginShown:NppMarginLineNumber];
	if (!ps._printLineNumber)
	{
		[_pSEView showMargin:NppMarginLineNumber shown:NO];
		_marginHidden = YES;
	}

	// :333 — "setting mode once is enough"
	[_pSEView execute:SCI_SETPRINTCOLOURMODE withW:static_cast<uptr_t>(ps._printOption)];

	_started = YES;

	// :196-198 — By default, we will print all the document
	size_t lengthPrinted = 0;
	size_t lengthDoc = static_cast<size_t>([_pSEView getCurrentDocLen]);
	size_t lengthDocMax = lengthDoc;

	// :200-217 — In the case that the print dialog was launched and that
	// there's a range of selection.
	if ((_flags & NppPD_RETURNDEFAULT) == 0 && (_flags & NppPD_SELECTION))
	{
		if (_startPos > _endPos)
		{
			lengthPrinted = _endPos;
			lengthDoc = _startPos;
		}
		else
		{
			lengthPrinted = _startPos;
			lengthDoc = _endPos;
		}

		if (lengthDoc > lengthDocMax)
			lengthDoc = lengthDocMax;
	}

	// The measurement loop (:334-505 with printPage = false, :339-340). The
	// reference draws with the printer DC; the port measures into a scratch
	// context — the same 72 pt space, so the metrics are identical, and draw
	// = 0 draws nothing anyway.
	_pages.clear();
	const CGColorSpaceRef scratchCs = CGColorSpaceCreateDeviceRGB();
	const CGContextRef scratch = CGBitmapContextCreate(NULL, 1, 1, 8, 0, scratchCs,
	                                                   kCGImageAlphaPremultipliedLast);
	CGColorSpaceRelease(scratchCs);
	if (!scratch)
	{
		_measuredPages = 0;
		return 0;
	}

	int pageNum = 1;   // :330
	while (lengthPrinted < lengthDoc)
	{
		Sci_CharacterRangeFull chrg;
		chrg.cpMin = static_cast<Sci_Position>(lengthPrinted);   // :412
		chrg.cpMax = static_cast<Sci_Position>(lengthDoc);       // :413

		// :414-427 — the form feed page break.
		Sci_Position foundFormFeed = -1;
		if (ps._printFormFeedPageBreak)
		{
			Sci_TextToFindFull ttf;
			ttf.chrg = chrg;
			ttf.lpstrText = "\f";   // null terminated formfeed
			foundFormFeed = static_cast<Sci_Position>(
				[_pSEView execute:SCI_FINDTEXTFULL withW:SCFIND_NONE
				            withL:reinterpret_cast<sptr_t>(&ttf)]);
			if (foundFormFeed > 0)
				chrg.cpMax = foundFormFeed - 1;   // stop the page just before the FF
			else if (foundFormFeed == 0)
				chrg.cpMax = 0;   // FF first character: cannot stop before 0
		}

		_pages.push_back(chrg);

		const size_t printedBefore = static_cast<size_t>(chrg.cpMin);

		// Sci_RangeToFormatFull mirror of NPP_RangeToFormat (Printer.h:23-29)
		// — hdc = hdcTarget, exactly like :220-221.
		Sci_RangeToFormatFull fr;
		fr.hdc = scratch;
		fr.hdcTarget = scratch;
		fr.rc = _frame.rc;
		fr.rcPage = _frame.rcPage;
		fr.chrg = chrg;
		// :430 — actually send this page to Scintilla's print-page formatter.
		lengthPrinted = static_cast<size_t>(
			[_pSEView execute:SCI_FORMATRANGEFULL withW:0 withL:reinterpret_cast<sptr_t>(&fr)]);

		// :432-435 — make sure the next page starts after the FF.
		if ((foundFormFeed != -1) && (static_cast<Sci_Position>(lengthPrinted) <= foundFormFeed))
			lengthPrinted = static_cast<size_t>(foundFormFeed) + 1;

		// Loop safety: FORMATRANGE that advanced nothing (a page rect too
		// small for a single character) would spin the reference's loop too;
		// the port stops the job instead of hanging.
		if (lengthPrinted <= printedBefore)
			break;

		++pageNum;   // :501

		// :503-504
		if ((_flags & NppPD_PAGENUMS) && (pageNum > _nToPage))
			break;
	}

	CGContextRelease(scratch);

	_measuredPages = static_cast<NSUInteger>(pageNum) - 1;   // :520
	return _measuredPages;
}

// The :507-511 tail.
- (void)finishPrint
{
	if (!_started)
		return;

	if (_marginHidden)
	{
		[_pSEView showMargin:NppMarginLineNumber shown:_marginWasShown];   // :507-508
		_marginHidden = NO;
	}

	[_pSEView execute:SCI_FORMATRANGEFULL withW:0 withL:0];   // :510 — the print-state reset
	_started = NO;
}

// :368-371/381-383/393-395/456-458/469-471/481-483 — the page-number
// substitution (replaceStr: the first occurrence only).
static NSString *NppSubstitutePage(NSString *field, NSInteger pageNum)
{
	const NSRange r = [field rangeOfString:@"$(CURRENT_PRINTING_PAGE)"];   // :331
	if (r.location == NSNotFound)
		return field;
	// wsprintf(pageString, L"%0d", pageNum) (:342-343)
	return [field stringByReplacingCharactersInRange:r
	                                      withString:[NSString stringWithFormat:@"%ld", static_cast<long>(pageNum)]];
}

// The header band (:349-409). TA_BOTTOM ExtTextOut(x, y) puts the text's
// cell bottom at y, so the baseline is y - descent; the vendored
// SurfaceImpl's text matrix (1,-1) keeps the glyphs upright in the
// page view's flipped space.
- (void)drawHeaderForPage:(NSUInteger)pageNum inContext:(CGContextRef)ctx
{
	const double hl = _frame.headerLineHeight;

	// :357-359 — rcw = {rc.left, rc.top - hl - hl/2, rc.right, top + hl},
	// i.e. the band whose bottom edge is rc.top - hl/2.
	const CGRect rcw = CGRectMake(_frame.rc.left, _frame.rc.top - hl - hl / 2.0,
	                              _frame.rc.right - _frame.rc.left, hl);
	const CGFloat yBottom = _frame.rc.top - hl / 2.0;   // the ExtTextOut y (:373/386/398)
	const CGFloat baseline = yBottom - _headerMetrics.descent;

	// :365-375 — the left part, ETO_OPAQUE (no clip).
	if (_headerL.length != 0)
		NppDrawBandText(ctx, _fontHeader, NppSubstitutePage(_headerL, pageNum),
		                _frame.rc.left + 5, baseline, rcw, YES, NO);

	// :377-388 — the middle part, centered, ETO_CLIPPED.
	if (_headerM.length != 0)
	{
		NSString *t = NppSubstitutePage(_headerM, pageNum);
		const CGFloat w = NppBandTextWidth(_fontHeader, t);
		NppDrawBandText(ctx, _fontHeader, t,
		                (_frame.rc.right - _frame.rc.left) / 2.0 + _frame.rc.left - w / 2.0,
		                baseline, rcw, NO, YES);
	}

	// :389-400 — the right part, flush right, ETO_CLIPPED.
	if (_headerR.length != 0)
	{
		NSString *t = NppSubstitutePage(_headerR, pageNum);
		const CGFloat w = NppBandTextWidth(_fontHeader, t);
		NppDrawBandText(ctx, _fontHeader, t, _frame.rc.right - w, baseline, rcw, NO, YES);
	}

	// :403-408 — the rule at rc.top - hl/4.
	NppStrokeBandRule(ctx, _frame.rc.left, _frame.rc.right, _frame.rc.top - hl / 4.0);
}

// The footer band (:439-496) — TA_TOP, so the baseline is y + ascent.
- (void)drawFooterForPage:(NSUInteger)pageNum inContext:(CGContextRef)ctx
{
	const double fl = _frame.footerLineHeight;

	// :447-448 — rcw = {rc.left, rc.bottom + fl/2, rc.right, rc.bottom + fl + fl/2}.
	const CGRect rcw = CGRectMake(_frame.rc.left, _frame.rc.bottom + fl / 2.0,
	                              _frame.rc.right - _frame.rc.left, fl);
	const CGFloat yTop = _frame.rc.bottom + fl / 2.0;   // the ExtTextOut y (:460/473/484)
	const CGFloat baseline = yTop + _footerMetrics.ascent;

	// :452-462 — the left part, ETO_OPAQUE.
	if (_footerL.length != 0)
		NppDrawBandText(ctx, _fontFooter, NppSubstitutePage(_footerL, pageNum),
		                _frame.rc.left + 5, baseline, rcw, YES, NO);

	// :464-475 — the middle part, centered, ETO_CLIPPED.
	if (_footerM.length != 0)
	{
		NSString *t = NppSubstitutePage(_footerM, pageNum);
		const CGFloat w = NppBandTextWidth(_fontFooter, t);
		NppDrawBandText(ctx, _fontFooter, t,
		                (_frame.rc.right - _frame.rc.left) / 2.0 + _frame.rc.left - w / 2.0,
		                baseline, rcw, NO, YES);
	}

	// :477-486 — the right part, flush right, ETO_CLIPPED.
	if (_footerR.length != 0)
	{
		NSString *t = NppSubstitutePage(_footerR, pageNum);
		const CGFloat w = NppBandTextWidth(_fontFooter, t);
		NppDrawBandText(ctx, _fontFooter, t, _frame.rc.right - w, baseline, rcw, NO, YES);
	}

	// :492-493 — the rule at rc.bottom + fl/4.
	NppStrokeBandRule(ctx, _frame.rc.left, _frame.rc.right, _frame.rc.bottom + fl / 4.0);
}

// One page of the render pass: the reference's StartPage..EndPage body
// (:345-499) — header band, FORMATRANGE, footer band.
- (void)drawPage:(NSUInteger)pageNum inContext:(CGContextRef)ctx
{
	if (pageNum == 0 || pageNum > _pages.size())
		return;

	// A GDI page starts white; the NSPrintOperation page is white natively,
	// but the QA bitmap/PDF contexts need the explicit fill.
	CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
	CGContextFillRect(ctx, CGRectMake(0, 0, _pageSize.width, _pageSize.height));

	if (_headerPresent)
		[self drawHeaderForPage:pageNum inContext:ctx];

	// :412-430 with printPage = true — the same chrg the measurement pass
	// recorded, drawn into the page context.
	Sci_RangeToFormatFull fr;
	fr.hdc = ctx;
	fr.hdcTarget = ctx;
	fr.rc = _frame.rc;
	fr.rcPage = _frame.rcPage;
	fr.chrg = _pages[pageNum - 1];
	[_pSEView execute:SCI_FORMATRANGEFULL withW:1 withL:reinterpret_cast<sptr_t>(&fr)];

	if (_footerPresent)
		[self drawFooterForPage:pageNum inContext:ctx];
}

- (void)showPrintErrorBox
{
	// :184-193 — the "PrintError" box; the empty default title becomes the
	// speaker's "Error" (localization.cpp:1517-1520).
	if (self.messageBoxHandler)
	{
		self.messageBoxHandler(@"Cannot start printer document.", @"Error");
		return;
	}
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = @"Error";
	alert.informativeText = @"Cannot start printer document.";
	[alert addButtonWithTitle:@"OK"];
	[alert runModal];
}

@end
