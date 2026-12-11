// NppPrinter.h — the print engine (Phase 59).
//
// Windows sources: ScintillaComponent/Printer.h (the Printer class) and
// ScintillaComponent/Printer.cpp:1-523 (doPrint), driven from
// Notepad_plus::filePrint (Notepad_plus.cpp:2576-2585). The engine math — the
// margin rects, the header/footer bands, the page-number pipeline, the form
// feed page break and the SCI_FORMATRANGEFULL loop — is verbatim; the Win32
// print machinery is mapped to NSPrintOperation per docs/PLATFORM_MAPPING.md:
//
//   PrintDlg(PRINTDLG)        -> NSPrintPanel (+ a "Selection" accessory view)
//                                or the PD_RETURNDEFAULT no-panel shortcut
//   StartDoc/StartPage/EndPage-> NSPrintOperation + NppPrintPageView pages
//   the printer DC            -> the page's CGContext at 72 pt/inch space
//                                (Tier-2: dpi = 72, DPtoLP = identity,
//                                physical margins = 0 — CUPS clips)
//   ExtTextOut + TA_BOTTOM/…  -> CTLineDraw with the text matrix (1,-1) the
//                                vendored SurfaceImpl uses for its flipped
//                                views (PlatCocoa.mm/QuartzTextLayout.h:66)
//
// The reference formats and draws each page in one loop; macOS needs the page
// count before NSPrintOperation renders, so the loop runs as two passes over
// the reference's own code: a measurement pass (SCI_FORMATRANGEFULL with
// draw = 0 into a scratch context — exactly the reference's dead-code
// doPrint(false) variant, Printer.cpp:339-340) that records every page's
// character range, then the render pass (draw = 1, per page) that draws the
// same ranges. The FF scan, the PD_PAGENUMS break and the return value are
// identical in both.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

#include <string>
#include <vector>

#include "Scintilla.h"    // Sci_CharacterRangeFull, Sci_Rectangle
#include "NppDocking.h"   // NppDockRect (the port's RECT stand-in)
#include "Parameters.h"   // PrintSettings

@class NppEditorView;

// wingdlgs.h — the PD_* bits Printer.cpp reads, verbatim values.
enum NppPrintDlgFlags : uint32_t {
	NppPD_ALLPAGES         = 0x00000000, // :40
	NppPD_SELECTION        = 0x00000001, // :59, :202
	NppPD_PAGENUMS         = 0x00000002, // :336, :503
	NppPD_NOSELECTION      = 0x00000004, // :59
	NppPD_RETURNDC         = 0x00000100, // :40
	NppPD_RETURNDEFAULT    = 0x00000400, // :64, :202
	NppPD_USEDEVMODECOPIES = 0x00040000, // :40
};

// The GetTextMetrics seam (Printer.cpp:150-151/168-170): the reference asks
// the printer DC for the selected font's tmHeight + tmExternalLeading, which
// is the line pitch the band math runs on. Tier-2 mapping: the CoreText
// ascent + descent + leading of the same face at the same point size (the
// 72 dpi space makes CreateFont's MulDiv(fontSize, dpi, 72) the point size).
struct NppPrintFontMetrics {
	int lineHeight;   // tmHeight + tmExternalLeading
	CGFloat ascent;   // tmAscent (the TA_TOP anchor offset)
	CGFloat descent;  // tmDescent (the TA_BOTTOM anchor offset)
	CGFloat leading;  // tmExternalLeading (part of lineHeight)
};

// The font face/size/style triple of Printer.cpp:133-147/153-166 (the
// FONTSTYLE_BOLD/ITALIC bits of NppConstants.h:210-211 in styleBits; the
// empty-name L"Arial" default of :136/:156 — Tier-2: Arial maps to Helvetica,
// the metric-compatible face on macOS).
NS_ASSUME_NONNULL_BEGIN

NppPrintFontMetrics NppPrintFontMetricsFor(NSString *faceName,
                                           int pointSize,
                                           int styleBits);

// The frPrint/rc computation of Printer.cpp:75-234, factored out as a pure
// function so the suite can check the arithmetic. pageSize is the
// PHYSICALWIDTH/HEIGHT seam (NSPrintInfo paperSize in points); the dpi is the
// fixed 72 of the Tier-2 mapping, so MulDiv(mm*100, dpi, 2540) is the mm→pt
// conversion of the Preferences ▸ Print margins.
struct NppPrintFrame {
	NppDockRect rectPhysMargins; // :92-104 — zero on the port (CUPS clips)
	NppDockRect userMargins;     // :107-110 — the mm margins in points
	NppDockRect rectMargins;     // :112-123 — max(phys, user)
	double pageW, pageH;         // ptPage after DPtoLP (:129)
	int headerLineHeight;        // :138-151
	int footerLineHeight;        // :158-170
	int printMarge;              // :173-175 — footer pitch + pitch/2
	Sci_Rectangle rc;            // :222-234 + the header/footer band insets
	Sci_Rectangle rcPage;        // :226-229
};

NppPrintFrame NppComputePrintFrame(const PrintSettings &printSettings,
                                   NSSize pageSize,
                                   NppPrintFontMetrics headerMetrics,
                                   NppPrintFontMetrics footerMetrics);

// Printer.cpp:24-30 — replaceStr, verbatim, exposed for the suite: it replaces
// the FIRST occurrence only, so a header field carrying two
// $(CURRENT_PRINTING_PAGE) tokens shows the page number in the first one and
// the literal token in the second.
void NppReplaceStr(std::wstring &str, const std::wstring &str2BeReplaced,
                   const std::wstring &replacement);

@interface NppPrinter : NSObject

// The NativeLangSpeaker::messageBox("PrintError", ...) seam of
// Printer.cpp:184-193 — the reference's empty default title falls to the
// speaker's common-error "Error" (localization.cpp:1517-1520). Unset, the box
// is a plain NSAlert; the suite installs a handler to stay modal-free.
@property (nonatomic, copy, nullable) void (^messageBoxHandler)(NSString *text, NSString *title);

// Printer::init (Printer.cpp:32-67) — verbatim, including the
// PD_SELECTION/PD_NOSELECTION pick from the selection and the PD_RETURNDEFAULT
// shortcut of showDialog == false. startPos/endPos are the SCI_GETSELECTION-
// START/END pair of Notepad_plus.cpp:2578-2581; isRTL is the
// _nativeLangSpeaker.isRTL() argument (Tier-4: the RTL language pack is
// Phase 61 — the port's speaker always answers false, as the reference's
// English speaker does).
- (void)initForEditView:(NppEditorView *)pSEView
             showDialog:(BOOL)showDialog
               startPos:(size_t)startPos
                 endPos:(size_t)endPos
                  isRTL:(BOOL)isRTL;

// Printer.h:37-42 doPrint() — the PrintDlg seam (NSPrintPanel + the
// "Selection" accessory, or the PD_RETURNDEFAULT no-panel run), then
// doPrint(true). Cancel answers 0, a completed print the page count
// (pageNum - 1, Printer.cpp:520).
- (NSUInteger)doPrint;

// The reference's unreachable doPrint(false) variant (Printer.h:43 — the only
// caller passes true): the measurement-only loop, verbatim. It runs the
// reference's loop with printPage = false (Printer.cpp:339-340), so no page
// is ever drawn, and records the per-page chrg values. The port's real print
// runs this as its first pass, and the suite uses it as the seam.
- (NSUInteger)measurePagesInto:(std::vector<Sci_CharacterRangeFull> *)ranges;

// Offscreen renderers for QA — the same layout, bands and FORMATRANGE calls
// the NSPrintOperation render pass makes, into a caller-owned context space.
// They never touch a printer. The PDF renderer writes one page per measured
// page; the PNG renderer writes page-<n>.png under dir. Both return the page
// count.
- (NSUInteger)renderPDFToPath:(NSString *)path pageSize:(NSSize)pageSize;
- (NSUInteger)renderPNGsToDir:(NSString *)dir pageSize:(NSSize)pageSize;

@end

NS_ASSUME_NONNULL_END
