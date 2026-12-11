// NppEditorView.mm — see NppEditorView.h for scope and Windows references.
// Method bodies marked "Windows:" are ported from
// PowerEditor/src/ScintillaComponent/ScintillaEditView.{h,cpp} (GPL-3.0,
// copyright their authors); algorithm and constants kept identical.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppEditorView.h"
#import "NppUserDefineDialog.h"   // +currentContainer (setUserLexerName fallback, Phase 39)

#include <cinttypes>               // PRIuPTR (userDefine.udlName pointer numerics, Phase 39)
#include <algorithm>
#include <array>
#include <cassert>
#include <cstdlib>
#include <cstring>
#include <cwctype>
#include <memory>
#include <random>
#include <vector>

#include "SciLexer.h"       // SCE_* per-lexer style ids (defineDocType, Phase 36)
#import "ILexer.h"          // Scintilla::ILexer5 (needed before Lexilla.h)
#import "Lexilla.h"         // Lexilla::CreateLexer (Vendor/lexilla — setLexerFromLangID)

#include "NppColors.h"      // COLORREF + named colours (NppCore)
#include "NppCommon.h"      // nbDigitsFromNbLines (NppCore)
#include "NppLocaleCompat.h" // MSVC locale trio used by Sorters.h → POSIX
#include "Sorters.h"        // ISorter + line sorters (NppCore, byte-identical vendored)
#include "NppGlobalStyles.h"
#include "Parameters.h"    // NppParameters::getGlobalOverrideStyle (live Global override — Phase 38)

#import "NppRgbaIcons.h"    // byte-identical marker bitmaps (bookmark/hide-lines)
#include "NppAppDefaults.h" // nppGetLangFromID/setTabSettings + makeStyle seam (Phase 36)
#include "NppDarkMode.h"    // isEnabled — the editor border's dark branch (Phase 55)
#include "NppLangNames.h"   // nppLangNameInfoArray — _lexerID/_langName (setLexerFromLangID)
#import "NppPluginMessages.h" // Phase 64 — the WM_NOTIFY → plugin relay (NppBigSwitch.cpp:2479)

static NSString *const kNppEditorNotificationName = @"NppEditorNotification";
static NSString *const kNppEditorFocusNotificationName = @"NppEditorFocusNotification";
// Phase 72 — WM_CONTEXTMENU on an edit view (see +nppEditorContextMenuItemNotification).
static NSString *const kNppEditorContextMenuItemNotificationName = @"NppEditorContextMenuItemNotification";
// The notification's userInfo key for the NSEvent that carried the click
// (the reference's WM_CONTEXTMENU lParam — the point the popup pops up at).
NSString *const NppEditorContextMenuItemEventKey = @"NppEditorContextMenuItemEventKey";

// ---------------------------------------------------------------------------
// Editor configuration data sources (Phase 7)
// ---------------------------------------------------------------------------

// Windows reads these through the NppParameters singleton. Phase 7 used a
// factory-default instance because config.xml's <GUIConfig name=
// "ScintillaPrimaryView"> chapter had no reader yet; Phase 52 moves the state
// to its reference home (NppParameters::_svp, Parameters.h:1827), so the
// chapter loader (feedScintillaParam), the Preferences ▸ Margins/Border/Edge
// page and every editor-configuration consumer here share one instance — the
// same one, not a copy. (Declared public in NppEditorView.h.)
ScintillaViewParams & nppSharedSvp()
{
	return NppParameters::getInstance().svp(); // NppParameters::getSVP()'s twin
}

static const ScintillaViewParams& nppSvp()
{
	return nppSharedSvp();
}

// Windows ScintillaEditView.cpp:89-95 — class static
// ScintillaEditView::_markersArray[][NB_FOLDER_STATE], verbatim. Row
// FOLDER_TYPE holds the marker *slots*; the other rows are the marker *types*
// drawn for each of the 7 fold states, per folder style.
static const int kNppMarkersArray[][NB_FOLDER_STATE] = {
  {SC_MARKNUM_FOLDEROPEN, SC_MARKNUM_FOLDER, SC_MARKNUM_FOLDERSUB, SC_MARKNUM_FOLDERTAIL, SC_MARKNUM_FOLDEREND,        SC_MARKNUM_FOLDEROPENMID,     SC_MARKNUM_FOLDERMIDTAIL},
  {SC_MARK_MINUS,         SC_MARK_PLUS,      SC_MARK_EMPTY,        SC_MARK_EMPTY,         SC_MARK_EMPTY,               SC_MARK_EMPTY,                SC_MARK_EMPTY},
  {SC_MARK_ARROWDOWN,     SC_MARK_ARROW,     SC_MARK_EMPTY,        SC_MARK_EMPTY,         SC_MARK_EMPTY,               SC_MARK_EMPTY,                SC_MARK_EMPTY},
  {SC_MARK_CIRCLEMINUS,   SC_MARK_CIRCLEPLUS,SC_MARK_VLINE,        SC_MARK_LCORNERCURVE,  SC_MARK_CIRCLEPLUSCONNECTED, SC_MARK_CIRCLEMINUSCONNECTED, SC_MARK_TCORNERCURVE},
  {SC_MARK_BOXMINUS,      SC_MARK_BOXPLUS,   SC_MARK_VLINE,        SC_MARK_LCORNER,       SC_MARK_BOXPLUSCONNECTED,    SC_MARK_BOXMINUSCONNECTED,    SC_MARK_TCORNER}
};

// ---------------------------------------------------------------------------
// Non-printing / control-character representation tables — copied VERBATIM from
// ScintillaEditView.cpp:208-330 (Windows reference). Inputs for
// setNpcAndCcUniEOL below (SCI_SETREPRESENTATION* per character).
// ---------------------------------------------------------------------------

// ScintillaEditView.cpp:206 — class static, verbatim (the "hidden"
// representation showCcUniEol(false) paints over control characters).
static constexpr char g_ZWSP[] = "\xE2\x80\x8B";

static constexpr std::array<std::array<const char*, 3>, 64> g_ccUniEolChars{ {
	// C0
	{"\x00", "NUL", "U+0000"},               // U+0000 : Null
	{"\x01", "SOH", "U+0001"},               // U+0001 : Start of Heading
	{"\x02", "STX", "U+0002"},               // U+0002 : Start of Text
	{"\x03", "ETX", "U+0003"},               // U+0003 : End of Text
	{"\x04", "EOT", "U+0004"},               // U+0004 : End of Transmission
	{"\x05", "ENQ", "U+0005"},               // U+0005 : Enquiry
	{"\x06", "ACK", "U+0006"},               // U+0006 : Acknowledge
	{"\a", "BEL", "U+0007"},                 // U+0007 : Bell
	{"\b", "BS", "U+0008"},                  // U+0008 : Backspace
	{"\v", "VT", "U+000B"},                  // U+000B : Line Tabulation
	{"\f", "FF", "U+000C"},                  // U+000C : Form Feed
	{"\x0E", "SO", "U+000E"},                // U+000E : Shift Out
	{"\x0F", "SI", "U+000F"},                // U+000F : Shift In
	{"\x10", "DLE", "U+0010"},               // U+0010 : Data Link Escape
	{"\x11", "DC1", "U+0011"},               // U+0011 : Device Control One
	{"\x12", "DC2", "U+0012"},               // U+0012 : Device Control Two
	{"\x13", "DC3", "U+0013"},               // U+0013 : Device Control Three
	{"\x14", "DC4", "U+0014"},               // U+0014 : Device Control Four
	{"\x15", "NAK", "U+0015"},               // U+0015 : Negative Acknowledge
	{"\x16", "SYN", "U+0016"},               // U+0016 : Synchronous Idle
	{"\x17", "ETB", "U+0017"},               // U+0017 : End of Transmission Block
	{"\x18", "CAN", "U+0018"},               // U+0018 : Cancel
	{"\x19", "EM", "U+0019"},                // U+0019 : End of Medium
	{"\x1A", "SUB", "U+001A"},               // U+001A : Substitute
	{"\x1B", "ESC", "U+001B"},               // U+001B : Escape
	{"\x1C", "FS", "U+001C"},                // U+001C : Information Separator Four
	{"\x1D", "GS", "U+001D"},                // U+001D : Information Separator Three
	{"\x1E", "RS", "U+001E"},                // U+001E : Information Separator Two
	{"\x1F", "US", "U+001F"},                // U+001F : Information Separator One
	{"\x7F", "DEL", "U+007F"},               // U+007F : Delete
	// C1
	{"\xC2\x80", "PAD", "U+0080"},           // U+0080 : Padding Character
	{"\xC2\x81", "HOP", "U+0081"},           // U+0081 : High Octet Preset
	{"\xC2\x82", "BPH", "U+0082"},           // U+0082 : Break Permitted Here
	{"\xC2\x83", "NBH", "U+0083"},           // U+0083 : No Break Here
	{"\xC2\x84", "IND", "U+0084"},           // U+0084 : Index
	//{"\xC2\x85", "NEL", "U+0085"},          // U+0085 : Next Line
	{"\xC2\x86", "SSA", "U+0086"},           // U+0086 : Start of Selected Area
	{"\xC2\x87", "ESA", "U+0087"},           // U+0087 : End of Selected Area
	{"\xC2\x88", "HTS", "U+0088"},           // U+0088 : Character (Horizontal) Tabulation Set
	{"\xC2\x89", "HTJ", "U+0089"},           // U+0089 : Character (Horizontal) Tabulation With Justification
	{"\xC2\x8A", "VTS", "U+008A"},           // U+008A : Vertical (Line) Tabulation Set
	{"\xC2\x8B", "PLD", "U+008B"},           // U+008B : Partial Line Forward (Down)
	{"\xC2\x8C", "PLU", "U+008C"},           // U+008C : Partial Line Backward (Up)
	{"\xC2\x8D", "RI", "U+008D"},            // U+008D : Reverse Line Feed (Index)
	{"\xC2\x8E", "SS2", "U+008E"},           // U+008E : Single-Shift Two
	{"\xC2\x8F", "SS3", "U+008F"},           // U+008F : Single-Shift Three
	{"\xC2\x90", "DCS", "U+0090"},           // U+0090 : Device Control String
	{"\xC2\x91", "PU1", "U+0091"},           // U+0091 : Private Use One
	{"\xC2\x92", "PU2", "U+0092"},           // U+0092 : Private Use Two
	{"\xC2\x93", "STS", "U+0093"},           // U+0093 : Set Transmit State
	{"\xC2\x94", "CCH", "U+0094"},           // U+0094 : Cancel Character
	{"\xC2\x95", "MW", "U+0095"},            // U+0095 : Message Waiting
	{"\xC2\x96", "SPA", "U+0096"},           // U+0096 : Start of Protected Area
	{"\xC2\x97", "EPA", "U+0097"},           // U+0097 : End of Protected Area
	{"\xC2\x98", "SOS", "U+0098"},           // U+0098 : Start of String
	{"\xC2\x99", "SGCI", "U+0099"},          // U+0099 : Single Graphic Character Introducer
	{"\xC2\x9A", "SCI", "U+009A"},           // U+009A : Single Character Introducer
	{"\xC2\x9B", "CSI", "U+009B"},           // U+009B : Control Sequence Introducer
	{"\xC2\x9C", "ST", "U+009C"},            // U+009C : String Terminator
	{"\xC2\x9D", "OSC", "U+009D"},           // U+009D : Operating System Command
	{"\xC2\x9E", "PM", "U+009E"},            // U+009E : Private Message
	{"\xC2\x9F", "APC", "U+009F"},           // U+009F : Application Program Command
	// Unicode EOL
	{"\xC2\x85", "NEL", "U+0085"},           // U+0085 : Next Line
	{"\xE2\x80\xA8", "LS", "U+2028"},        // U+2028 : Line Separator
	{"\xE2\x80\xA9", "PS", "U+2029"}         // U+2029 : Paragraph Separator
} };

static constexpr std::array<std::array<const char*, 3>, 49> g_nonPrintingChars{ {
	{"\xC2\xA0", "NBSP", "U+00A0"},          // U+00A0 : no-break space
	{"\xC2\xAD", "SHY", "U+00AD"},           // U+00AD : soft hyphen
	{"\xD8\x9C", "ALM", "U+061C"},           // U+061C : arabic letter mark
	{"\xDC\x8F", "SAM", "U+070F"},           // U+070F : syriac abbreviation mark
	{"\xE1\x9A\x80", "OSPM", "U+1680"},      // U+1680 : ogham space mark
	{"\xE1\xA0\x8E", "MVS", "U+180E"},       // U+180E : mongolian vowel separator
	{"\xE2\x80\x80", "NQSP", "U+2000"},      // U+2000 : en quad
	{"\xE2\x80\x81", "MQSP", "U+2001"},      // U+2001 : em quad
	{"\xE2\x80\x82", "ENSP", "U+2002"},      // U+2002 : en space
	{"\xE2\x80\x83", "EMSP", "U+2003"},      // U+2003 : em space
	{"\xE2\x80\x84", "3/MSP", "U+2004"},     // U+2004 : three-per-em space
	{"\xE2\x80\x85", "4/MSP", "U+2005"},     // U+2005 : four-per-em space
	{"\xE2\x80\x86", "6/MSP", "U+2006"},     // U+2006 : six-per-em space
	{"\xE2\x80\x87", "FSP", "U+2007"},       // U+2007 : figure space
	{"\xE2\x80\x88", "PSP", "U+2008"},       // U+2008 : punctuation space
	{"\xE2\x80\x89", "THSP", "U+2009"},      // U+2009 : thin space
	{"\xE2\x80\x8A", "HSP", "U+200A"},       // U+200A : hair space
	{"\xE2\x80\x8B", "ZWSP", "U+200B"},      // U+200B : zero-width space
	{"\xE2\x80\x8C", "ZWNJ", "U+200C"},      // U+200C : zero-width non-joiner
	{"\xE2\x80\x8D", "ZWJ", "U+200D"},       // U+200D : zero-width joiner
	{"\xE2\x80\x8E", "LRM", "U+200E"},       // U+200E : left-to-right mark
	{"\xE2\x80\x8F", "RLM", "U+200F"},       // U+200F : right-to-left mark
	{"\xE2\x80\xAA", "LRE", "U+202A"},       // U+202A : left-to-right embedding
	{"\xE2\x80\xAB", "RLE", "U+202B"},       // U+202B : right-to-left embedding
	{"\xE2\x80\xAC", "PDF", "U+202C"},       // U+202C : pop directional formatting
	{"\xE2\x80\xAD", "LRO", "U+202D"},       // U+202D : left-to-right override
	{"\xE2\x80\xAE", "RLO", "U+202E"},       // U+202E : right-to-left override
	{"\xE2\x80\xAF", "NNBSP", "U+202F"},     // U+202F : narrow no-break space
	{"\xE2\x81\x9F", "MMSP", "U+205F"},      // U+205F : medium mathematical space
	{"\xE2\x81\xA0", "WJ", "U+2060"},        // U+2060 : word joiner
	{"\xE2\x81\xA1", "(FA)", "U+2061"},      // U+2061 : function application
	{"\xE2\x81\xA2", "(IT)", "U+2062"},      // U+2062 : invisible times
	{"\xE2\x81\xA3", "(IS)", "U+2063"},      // U+2063 : invisible separator
	{"\xE2\x81\xA4", "(IP)", "U+2064"},      // U+2064 : invisible plus
	{"\xE2\x81\xA6", "LRI", "U+2066"},       // U+2066 : left-to-right isolate
	{"\xE2\x81\xA7", "RLI", "U+2067"},       // U+2067 : right-to-left isolate
	{"\xE2\x81\xA8", "FSI", "U+2068"},       // U+2068 : first strong isolate
	{"\xE2\x81\xA9", "PDI", "U+2069"},       // U+2069 : pop directional isolate
	{"\xE2\x81\xAA", "ISS", "U+206A"},       // U+206A : inhibit symmetric swapping
	{"\xE2\x81\xAB", "ASS", "U+206B"},       // U+206B : activate symmetric swapping
	{"\xE2\x81\xAC", "IAFS", "U+206C"},      // U+206C : inhibit arabic form shaping
	{"\xE2\x81\xAD", "AAFS", "U+206D"},      // U+206D : activate arabic form shaping
	{"\xE2\x81\xAE", "NADS", "U+206E"},      // U+206E : national digit shapes
	{"\xE2\x81\xAF", "NODS", "U+206F"},      // U+206F : nominal digit shapes
	{"\xE3\x80\x80", "IDSP", "U+3000"},      // U+3000 : ideographic space
	{"\xEF\xBB\xBF", "ZWNBSP", "U+FEFF"},    // U+FEFF : zero-width no-break space
	{"\xEF\xBF\xB9", "IAA", "U+FFF9"},       // U+FFF9 : interlinear annotation anchor
	{"\xEF\xBF\xBA", "IAS", "U+FFFA"},       // U+FFFA : interlinear annotation separator
	{"\xEF\xBF\xBB", "IAT", "U+FFFB"}        // U+FFFB : interlinear annotation terminator
} };


// The vendored Cocoa frontend declares SCIContentView's `owner` property in a
// class extension inside ScintillaView.mm (accessors exist at runtime via
// @synthesize). Re-declare it here so ported subclasses can reach the owning
// ScintillaView — no vendored file is modified (byte-identical rule).
@interface SCIContentView (NppPortAccess)
@property (nonatomic, weak) ScintillaView *owner;
// NSUndoManager target-protocol + responder actions implemented in
// ScintillaView.mm's SCIContentView (@implementation): undo:/redo:/cut:/
// copy:/paste:/selectAll:/deleteBackward:/canUndo/canRedo/
// validateUserInterfaceItem:. Declared here for typed access from the port.
- (BOOL)canUndo;
- (BOOL)canRedo;
@end

// ---------------------------------------------------------------------------
// NppEditorContentView — Notepad++ input policy on the actual key target.
//
// The Cocoa frontend routes keyboard input through the inner SCIContentView
// (the first responder), not the outer ScintillaView. The frontend documents
// `+[ScintillaView contentViewClass]` as the subclassing point for exactly
// this. Windows equivalent: ScintillaEditView subclasses the Scintilla window
// procedure itself (wndProc) — same position in the input chain.
// ---------------------------------------------------------------------------
@interface NppEditorContentView : SCIContentView
@property (nonatomic) BOOL noInputC0;
// svp._rightClickKeepsSelection (Preferences ▸ Editing 1, Phase 54) — see
// the rightMouseDown: port below. Factory default false, like the field.
@property (nonatomic) BOOL rightClickKeepsSelection;
@end

@implementation NppEditorContentView

- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
	{
		// Windows Parameters.h:936 — `bool _npcNoInputC0 = true;`
		_noInputC0 = YES;
	}
	return self;
}

// Windows: ScintillaEditView::wndProc case WM_CHAR (ScintillaEditView.cpp:680):
//   // prevent "control characters" from being entered in text
//   // (don't need to be concerned about Tab or CR or LF etc here)
//   if (_npcNoInputC0 && (wParam <= 31 || wParam == 127)) return 0;
//
// macOS path mapping (documented Tier-3 port):
//   • Typed keys → SCIContentView keyDown: → ScintillaCocoa KeyboardInput.
//     Control-modifier combos surface as C0 chars in NSEvent.characters →
//     filtered here (the WM_CHAR analogue: nothing reaches the engine).
//     Navigation keys (arrows/home/…) carry private-use characters (>= 0xF700),
//     never C0, so they pass through untouched.
//   • IME-composed / interpreted text → NSTextInputClient
//     insertText:replacementRange: → filtered there, but Tab/CR/LF are let
//     through: composition commits legitimately end with newline, matching
//     the Windows comment that those keys "are not a concern here".
//   • Paste is NOT filtered — on Windows WM_PASTE bypasses WM_CHAR too.
- (void)keyDown:(NSEvent *)theEvent
{
	if (self.noInputC0 &&
		(theEvent.modifierFlags & NSEventModifierFlagControl) != 0)
	{
		NSString *chars = theEvent.characters;
		bool allControl = chars.length > 0;
		for (NSUInteger i = 0; i < chars.length && allControl; ++i)
		{
			const unichar c = [chars characterAtIndex:i];
			if (c > 31 && c != 127)
				allControl = false;
		}
		if (allControl)
			return; // Windows: return 0 — swallow the C0 before the engine
	}
	[super keyDown:theEvent];
}

- (void)insertText:(id)aString replacementRange:(NSRange)replacementRange
{
	if (self.noInputC0 && [aString isKindOfClass:[NSString class]])
	{
		NSString *s = (NSString *)aString;
		NSMutableString *clean = [NSMutableString stringWithCapacity:s.length];
		for (NSUInteger i = 0; i < s.length; ++i)
		{
			const unichar c = [s characterAtIndex:i];
			if ((c <= 31 || c == 127) && c != '\t' && c != '\r' && c != '\n')
				continue; // Windows: return 0 (drop the control character)
			[clean appendFormat:@"%C", c];
		}
		if (clean.length != s.length)
			aString = clean;
	}
	[super insertText:aString replacementRange:replacementRange];
}

// Preferences ▸ Editing 1 "Keep selection when right-click outside of
// selection" (Phase 54) — the two-layer Windows pair this reproduces:
//   1. ScintillaEditView::wndProc WM_RBUTTONDOWN (ScintillaEditView.cpp:842-
//      857): with the flag ON, the message is swallowed when the click is in
//      the editing area (clickX >= marginX), so Scintilla never moves the
//      caret; margin clicks still pass (the x test).
//   2. the Windows Scintilla default WM_RBUTTONDOWN (cwin/Scintilla.cxx):
//      with a selection live, it collapses to the click position
//      (SCI_SETSEL of SCI_POSITIONFROMPOINTCLOSE); without one, nothing.
// The Cocoa text view has no such default (right-click never moves the
// caret, and margin clicks hit SCIMarginView before ever reaching this
// view — the x test comes free), so the checked state is native behavior
// and the unchecked state — the factory default — needs the collapse
// re-implemented here. Tier-3 mapping (docs/PLATFORM_MAPPING.md).
//
// Phase 72 adds the second half of the Windows pair: with a custom
// contextMenu.xml the Scintilla window has been told to show no popup at
// all (SCI_USEPOPUP/SC_POPUP_NEVER, Notepad_plus.cpp:714-717), so
// WM_CONTEXTMENU travels up to the main window, which builds the popup
// from the user's file (NppBigSwitch.cpp:2174-2215). Cocoa: the same hop
// is the notification below — posted after the collapse (the reference's
// WM_RBUTTONDOWN likewise runs before WM_CONTEXTMENU), and the dispatcher
// answers it as the main window does. Without a custom file nothing is
// posted and Scintilla's own popup answers, as on Windows.
- (void)rightMouseDown:(NSEvent *)theEvent
{
	NppEditorView *ev = [self.owner isKindOfClass:[NppEditorView class]]
	                  ? (NppEditorView *)self.owner : nil;
	if (ev && !self.rightClickKeepsSelection && [ev hasSelection])
	{
		const NSPoint p = [self convertPoint:theEvent.locationInWindow fromView:nil];
		const sptr_t pos = [ev execute:SCI_POSITIONFROMPOINTCLOSE
		                       withW:(uptr_t)lround(p.x)
		                      withL:(sptr_t)lround(p.y)];
		[ev execute:SCI_SETSEL withW:(uptr_t)pos withL:pos];
	}

	if (ev && NppParameters::getInstance().hasCustomContextMenu())
	{
		[NSNotificationCenter.defaultCenter postNotificationName:kNppEditorContextMenuItemNotificationName
		                                                  object:ev
		                                                userInfo:@{ NppEditorContextMenuItemEventKey: theEvent }];
		return;
	}
	[super rightMouseDown:theEvent];
}

// Windows: the view owning the keyboard focus is Notepad_plus's active view
// — its notification dispatch calls switchEditViewTo() for notifications
// arriving from the other Scintilla window (NppNotification.cpp:155-157
// etc.). Cocoa: the inner SCIContentView is the window's first responder,
// so hook it here and re-broadcast at the owning NppEditorView level for
// the view manager (NppViewManager).
- (BOOL)becomeFirstResponder
{
	const BOOL ok = [super becomeFirstResponder];
	if (ok)
	{
		for (NSView *v = self.superview; v; v = v.superview)
		{
			if ([v isKindOfClass:[NppEditorView class]])
			{
				[NSNotificationCenter.defaultCenter postNotificationName:kNppEditorFocusNotificationName
																  object:v];
				break;
			}
		}
	}
	return ok;
}

@end

// ---------------------------------------------------------------------------
// NppEditorView
// ---------------------------------------------------------------------------

// The Phase-42 calltip bookkeeping the C++ adapter drives (the text record
// behind -lastCallTipText).
@interface NppEditorView ()
- (void)noteCallTipText:(NSString *)text;
@end

// C++ adapter implementing the NppCore abstract view seam
// (NppCore/include/NppScintillaEditView.h) on top of this view — the macOS
// counterpart of Windows handing out `ScintillaEditView*` to FileManager and
// Buffer::_referees. execute() forwards to the same engine message dispatch
// Windows' LRESULT execute() performs; isVisible() ports
// WinControls/Window.h:85 IsWindowVisible (an un-windowed view — the scratch
// editor — is not visible, like Windows' hidden scratchTilla).
class NppEditorViewEngine final : public ScintillaEditView
{
public:
	explicit NppEditorViewEngine(NppEditorView *view) : _view(view) {}

	sptr_t execute(int Msg, uptr_t wParam = 0, sptr_t lParam = 0) const override
	{
		return [_view execute:(unsigned int)Msg withW:wParam withL:lParam];
	}

	bool isVisible() const override
	{
		// Windows: Window::isVisible() (WinControls/Window.h:85
		// IsWindowVisible). A view is invisible when it has no window (the
		// scratch editor), its window is ordered out, or it sits under a
		// hidden ancestor (the sub pane before the split — Windows keeps
		// _subEditView/_subDocTab hidden inside the hidden _docSplitter).
		NSWindow *w = [_view window];
		return w != nil && [w isVisible] && ![_view isHiddenOrHasHiddenAncestor];
	}

	// ScintillaEditView::getCurrentBuffer — the App-side buffer switch
	// (Phase 26: the Replace-All-in-Opened-Documents loop parks each buffer
	// document on the scratch view, Notepad_plus.cpp:1321).
	Buffer * getCurrentBuffer() const override
	{
		return [_view getCurrentBuffer];
	}

	// ScintillaEditView.h:651 setCurrentBuffer — the same switch (the loop
	// sets the scratch view's current buffer before processing each one).
	void setCurrentBuffer(Buffer * buf2set) override
	{
		[_view setCurrentBuffer:buf2set];
	}

	// Buffer::setHideLineChanged fan-out (Buffer.cpp:781) — forward to the
	// view's ScintillaEditView.cpp:4249 port.
	void notifyHidelineMarkers(Buffer *buf, bool isHide, size_t location, bool del) override
	{
		[_view notifyHidelineMarkers:buf isHide:(BOOL)isHide location:location del:(BOOL)del];
	}

	// Lexilla::CreateLexer — Lexilla is linked at the App target only, so
	// FileManager's SCI_SETILEXER lexer installs route through here
	// (NppScintillaEditView.h seam note).
	void* createLexer(const char *lexerNameID) override
	{
		return (void *)CreateLexer(lexerNameID);
	}

	// ScintillaEditView.cpp:2981-2984 — showCallTip, the seam's virtual hook.
	// The reference's body is the single SCI_CALLTIPSHOW (the base does it);
	// the override adds the two macOS-side jobs:
	//   * Tier-3 window bookkeeping — the Win32 calltip is a WS_POPUP owned by
	//     the main window (ScintillaWin::CreateCallTipWindow, ScintillaWin.cxx:3178-3184,
	//     passes MainHWND() as the parent), so the owner keeps it above itself
	//     and it moves and vanishes with the window and never floats over other
	//     applications. ScintillaCocoa instead creates a free-floating panel at
	//     NSModalPanelWindowLevel + 1 (ScintillaCocoa.mm:1195-1216), which we
	//     turn into a child window of the editor's window at the parent's
	//     level — the same three properties.
	//   * the self-test/QA seam — Scintilla keeps the calltip string to itself
	//     (no getter), so the text is recorded where it passes through.
	void showCallTip(size_t startPos, const std::string& def) const override
	{
		ScintillaEditView::showCallTip(startPos, def);
		[_view noteCallTipText:@(def.c_str())];
		[_view attachCallTipWindow];
	}

private:
	NppEditorView *__unsafe_unretained _view; // owned by the view (unique_ptr ivar)
};

@implementation NppEditorView
{
	std::unique_ptr<NppEditorViewEngine> _engine;       // -nppEngine singleton
	NSString *_lastCallTipText;                         // Phase 42 — the last SCI_CALLTIPSHOW text (self-test seam)
	Buffer *_currentBuffer;                             // ScintillaEditView.h:717
	BufferID _currentBufferID;                          // ScintillaEditView.h:716
	BOOL _isTextDirectionRTL;                           // ScintillaEditView.cpp:4536 (WS_EX_LAYOUTRTL state)
	BOOL _isMainEditZone;                               // ScintillaEditView.h:710 (ctor param, default false)
	BOOL _positionRestoreNeeded;                        // ScintillaEditView.h:722 (default false)
	uint32_t _restorePositionRetryCount;                // ScintillaEditView.h:723 (default 0)
	BOOL _wrapRestoreNeeded;                            // ScintillaEditView.h:721 (:679/:680 accessors)
	intptr_t _beginSelectPosition;                      // ScintillaEditView.h:725 (Begin/End Select state, -1 = idle)
	intptr_t _beginSelectKind;                          // ScintillaEditView.h:726 (:334/:335 accessors — 0 none, 1 stream, 2 column)
}

// ScintillaEditView.h:725 — _beginSelectPosition starts at -1 ("idle").
- (instancetype)initWithFrame:(NSRect)frameRect
{
	self = [super initWithFrame:frameRect];
	if (self)
		_beginSelectPosition = -1;
	return self;
}

// The frontend creates the inner content view via +contentViewClass during
// -initWithFrame:; return our subclass so the Notepad++ input policy
// (C0 filter) is installed on the real key target.
+ (Class)contentViewClass
{
	return [NppEditorContentView class];
}

// Inner SCIContentView (first responder, key input target). Public for later
// phases (cursor/dark-mode work) and the Phase-6 self-test.
- (SCIContentView *)editorContentView
{
	NSView *doc = self.scrollView.documentView;
	return [doc isKindOfClass:[SCIContentView class]] ? (SCIContentView *)doc : nil;
}

// Windows: the Scintilla window is a single rectangle that owns every click in
// it — WM_RBUTTONDOWN/WM_CONTEXTMENU arrive wherever the pointer was, and a
// click right of the text puts the caret at the nearest position past the EOL
// (ScintillaEditView.cpp:503 subclasses the whole control's procedure).
//
// macOS (Tier-3): the frontend sizes the content view to the document's own
// extent — ScintillaCocoa.mm:2033 `docWidth = Wrapping() ? clipRect.size.width
// : scrollWidth` — so with word wrap off and lines shorter than the view, the
// content view stops short of the right edge and the NSClipView behind it takes
// the clicks there. Measured on a document whose only line is "hello": the view
// answered a click over those characters and nothing else in the window, and
// the status bar's Ln/Col never moved for a click further right — so the
// edit-zone popup this phase routes (NppBigSwitch.cpp:2174-2215) stayed hidden
// in the area the reference shows it in. Handing the clip view's own hits to the
// content view puts the click back where Scintilla can answer it, which is the
// reference's behaviour; the scrollers and the margin view are siblings of the
// clip view, so their hits are untouched, and a wrapped document (whose content
// view already fills the view) never reaches this branch.
- (NSView *)hitTest:(NSPoint)point
{
	NSView *hit = [super hitTest:point];
	if (hit && hit.class == [NSClipView class])
	{
		SCIContentView *content = [self editorContentView];
		if (content)
			return content;
	}
	return hit;
}

// WinControls/Window.h:97 grabFocus (::SetFocus(_hSelf)) — the Cocoa key
// target is the inner SCIContentView (ScintillaView.mm:811).
- (void)grabFocus
{
	SCIContentView *cv = [self editorContentView];
	if (cv)
		[[self window] makeFirstResponder:cv];
}

- (BOOL)noInputC0
{
	NppEditorContentView *cv = (NppEditorContentView *)[self editorContentView];
	return cv ? cv.noInputC0 : YES;
}

- (void)setNoInputC0:(BOOL)noInputC0
{
	((NppEditorContentView *)[self editorContentView]).noInputC0 = noInputC0;
}

- (BOOL)rightClickKeepsSelection
{
	NppEditorContentView *cv = (NppEditorContentView *)[self editorContentView];
	return cv ? cv.rightClickKeepsSelection : NO;
}

- (void)setRightClickKeepsSelection:(BOOL)rightClickKeepsSelection
{
	((NppEditorContentView *)[self editorContentView]).rightClickKeepsSelection = rightClickKeepsSelection;
}

#pragma mark - Core message dispatch

// Windows ScintillaEditView.h:276 — execute() guards the Scintilla call and
// returns -1 on failure; mirror that contract (ObjC exceptions for bad
// messages must not crash the app either).
- (sptr_t)execute:(unsigned int)msg withW:(uptr_t)wParam withL:(sptr_t)lParam
{
	@try
	{
		return [self message:msg wParam:wParam lParam:lParam];
	}
	@catch (NSException *exception)
	{
		return -1;
	}
}

- (sptr_t)execute:(unsigned int)msg withW:(uptr_t)wParam
{
	return [self execute:msg withW:wParam withL:0];
}

- (sptr_t)execute:(unsigned int)msg
{
	return [self execute:msg withW:0 withL:0];
}

#pragma mark - Document text

// Windows ScintillaEditView.h — getCurrentDocLen():
//   return size_t(execute(SCI_GETLENGTH));
- (size_t)getCurrentDocLen
{
	return (size_t)[self execute:SCI_GETLENGTH];
}

- (NSString *)getText
{
	const size_t len = [self getCurrentDocLen];
	std::vector<char> buf(len + 1, '\0');
	[self execute:SCI_GETTEXT withW:len withL:(sptr_t)buf.data()];
	// Windows getGenericTextAsString() converts from the doc code page via
	// WcharMbcsConvertor; the macOS port always uses SC_CP_UTF8, so a direct
	// UTF-8 decode is the identical conversion (length excludes the NUL, so
	// embedded NUL bytes survive just like on Windows).
	return [[NSString alloc] initWithBytes:buf.data() length:len encoding:NSUTF8StringEncoding] ?: @"";
}

// Windows: execute(SCI_SETTEXT, 0, (LPARAM)text) — the frontend's setString:
// is the same SCI_SETTEXT call.
- (void)setText:(NSString *)text
{
	[self setString:text];
}

- (void)appendText:(NSString *)text
{
	const char *utf8 = text.UTF8String ?: "";
	[self execute:SCI_APPENDTEXT withW:(uptr_t)strlen(utf8) withL:(sptr_t)utf8];
}

// Windows ScintillaEditView — insertGenericTextFrom(position, text):
//   execute(SCI_INSERTTEXT, position, (LPARAM)text);
- (void)insertText:(NSString *)text atPosition:(NSInteger)position
{
	const char *utf8 = text.UTF8String ?: "";
	[self execute:SCI_INSERTTEXT withW:(uptr_t)position withL:(sptr_t)utf8];
}

// Windows ScintillaEditView.h — replaceSelWith(replaceText):
//   execute(SCI_REPLACESEL, 0, (LPARAM)replaceText);
- (void)replaceSelWith:(NSString *)replaceText
{
	const char *utf8 = replaceText.UTF8String ?: "";
	[self execute:SCI_REPLACESEL withW:0 withL:(sptr_t)utf8];
}

// Windows ScintillaEditView.cpp:2925-2931 — addGenericText:
//   execute(SCI_ADDTEXT, strlen(text2AppendA), (LPARAM)text2AppendA);
// (the codepage conversion is the port's always-UTF-8 document, see the
// header note on why ADDTEXT rather than INSERTTEXT matters to the macro chain
// — Phase 43).
- (void)addGenericText:(NSString *)text
{
	const char *utf8 = text.UTF8String ?: "";
	[self execute:SCI_ADDTEXT withW:(uptr_t)strlen(utf8) withL:(sptr_t)utf8];
}

#pragma mark - Undo / Redo

// The frontend's `canUndo`/`canRedo` live on the inner SCIContentView (the
// NSUndoManager target and first responder). Expose them on the wrapper by
// forwarding — same values the responder chain uses for menu validation
// (the macOS equivalent of Windows checkUndoState():
// enableCommand(IDM_EDIT_UNDO, execute(SCI_CANUNDO)…, MENU|TOOLBAR)).
- (BOOL)canUndo
{
	return [[self editorContentView] canUndo];
}

- (BOOL)canRedo
{
	return [[self editorContentView] canRedo];
}

// Windows: IDM_EDIT_UNDO → execute(WM_UNDO); the Win32 WM_UNDO maps to
// SCI_UNDO inside Scintilla — call the engine message directly (same stack).
- (void)performUndo
{
	[self execute:SCI_UNDO];
}

// Windows: IDM_EDIT_REDO → execute(SCI_REDO) (NppCommands.cpp:486).
- (void)performRedo
{
	[self execute:SCI_REDO];
}

- (void)emptyUndoBuffer
{
	[self execute:SCI_EMPTYUNDOBUFFER];
}

- (void)setUndoCollection:(BOOL)collectFlag
{
	[self execute:SCI_SETUNDOCOLLECTION withW:collectFlag ? 1 : 0];
}

// Windows batch-undo grouping, e.g. ScintillaEditView.cpp:3532/3581:
//   execute(SCI_BEGINUNDOACTION); …multiple edits…; execute(SCI_ENDUNDOACTION);
- (void)beginUndoAction
{
	[self execute:SCI_BEGINUNDOACTION];
}

- (void)endUndoAction
{
	[self execute:SCI_ENDUNDOACTION];
}

#pragma mark - Selection

// Windows ScintillaEditView.h:341 getSelection():
//   Sci_CharacterRangeFull crange; crange.cpMin = execute(SCI_GETSELECTIONSTART);
//   crange.cpMax = execute(SCI_GETSELECTIONEND); return crange;
- (Sci_CharacterRangeFull)getSelection
{
	Sci_CharacterRangeFull crange{};
	crange.cpMin = [self execute:SCI_GETSELECTIONSTART];
	crange.cpMax = [self execute:SCI_GETSELECTIONEND];
	return crange;
}

// Windows ScintillaEditView.h:661 —
//   bool hasSelection() const { return !execute(SCI_GETSELECTIONEMPTY); }
- (BOOL)hasSelection
{
	return [self execute:SCI_GETSELECTIONEMPTY] == 0;
}

- (void)setSelectionStart:(NSInteger)startPos end:(NSInteger)endPos
{
	// Same order as Windows call sites (SETSELECTIONSTART then SETSELECTIONEND
	// keeps anchor/caret semantics identical for shift-less selection).
	[self execute:SCI_SETSELECTIONSTART withW:(uptr_t)startPos];
	[self execute:SCI_SETSELECTIONEND withW:(uptr_t)endPos];
}

- (void)selectAllText
{
	[self execute:SCI_SELECTALL];
}

// Windows ScintillaEditView.cpp:2865 getSelectedTextToWChar():
//   expand empty selection to word; SCI_COUNTCHARACTERS for the char count;
//   SCI_GETSELTEXT for the bytes; convert from doc code page.
// macOS: doc code page is always SC_CP_UTF8 → UTF-8 decode == the same
// conversion WcharMbcsConvertor::char2wchar performs for UTF-8.
- (NSString *)getSelectedTextToNSString:(BOOL)expand
                          selCharNumber:(nullable NSInteger *)selCharNumber
{
	Sci_CharacterRangeFull range = [self getSelection];
	if (range.cpMax == range.cpMin && expand)
	{
		[self expandWordSelection];
		range = [self getSelection];
	}

	const NSInteger selNum = [self execute:SCI_COUNTCHARACTERS
									 withW:(uptr_t)range.cpMin
									 withL:(sptr_t)range.cpMax];
	if (selCharNumber)
		*selCharNumber = selNum;

	if (selNum == 0)
		return @"";

	// SCI_GETSELTEXT returns the needed bytes including the terminating NUL on
	// Win32; the Cocoa frontend's return convention differs, so the port uses
	// the selection's own byte length (cpMax-cpMin) — the same value, and
	// unambiguous. Buffer gets +1 for the NUL like the Windows code.
	const NSInteger neededByte = range.cpMax - range.cpMin;
	std::vector<char> txtA((size_t)neededByte + 1, '\0');
	[self execute:SCI_GETSELTEXT withW:0 withL:(sptr_t)txtA.data()];

	return [[NSString alloc] initWithBytes:txtA.data()
									length:(NSUInteger)neededByte
								  encoding:NSUTF8StringEncoding] ?: @"";
}

// Phase 29 — raw byte variants for the Paste Special binary commands
// (NppCommands.cpp:555-636) and the Find Characters in Range scan
// (FindCharsInRange.cpp:174-175): the reference reads CF_TEXT bytes straight
// out of the document, so the port reads the bytes, not a decoded string.
// SCI_GETSELTEXT's return value is the exact byte count (core convention —
// Editor.cxx:6446-6458, no NUL counted; the old Win32 "+1" note in
// getSelectedTextToNSString above is that frontend's, not this core's), so
// the same call drives both the size probe and the copy — byte-exact,
// invalid-UTF-8 and rectangular-join (\r\n) semantics included.
- (NSData *)selectedBytes
{
	const sptr_t len = [self execute:SCI_GETSELTEXT];
	if (len <= 0)
		return [NSData data];

	std::vector<char> buf((size_t)len + 1, '\0');
	[self execute:SCI_GETSELTEXT withW:0 withL:(sptr_t)buf.data()];
	return [NSData dataWithBytes:buf.data() length:(NSUInteger)len];
}

// Whole-document bytes (the reference's getText(content, 0, totalSize)).
- (NSData *)documentBytes
{
	const size_t len = [self getCurrentDocLen];
	std::vector<char> buf(len + 1, '\0');
	[self execute:SCI_GETTEXT withW:len withL:(sptr_t)buf.data()];
	return [NSData dataWithBytes:buf.data() length:len];
}

// SCI_ADDTEXT with an explicit byte buffer (the reference's
// execute(SCI_ADDTEXT, safeLen, lpchar) — Scintilla accepts raw bytes and
// keeps invalid UTF-8 sequences as-is, same as Windows).
- (void)addBytes:(const char *)bytes length:(size_t)len
{
	if (!bytes || len == 0)
		return;
	[self execute:SCI_ADDTEXT withW:(uptr_t)len withL:(sptr_t)bytes];
}

// Windows ScintillaEditView.cpp:3895 getWordRange():
//   caretPos = SCI_GETCURRENTPOS; startPos = SCI_WORDSTARTPOSITION(caret,true);
//   endPos = SCI_WORDENDPOSITION(caret,true); return {start,end};
- (std::pair<size_t, size_t>)getWordRange
{
	const size_t caretPos = (size_t)[self execute:SCI_GETCURRENTPOS];
	const size_t startPos = (size_t)[self execute:SCI_WORDSTARTPOSITION withW:(uptr_t)caretPos withL:1];
	const size_t endPos   = (size_t)[self execute:SCI_WORDENDPOSITION   withW:(uptr_t)caretPos withL:1];
	return std::pair<size_t, size_t>(startPos, endPos);
}

// Windows ScintillaEditView.cpp:3903 expandWordSelection():
//   range = getWordRange(); if (start != end) { SETSELECTIONSTART/END; true }
- (BOOL)expandWordSelection
{
	const std::pair<size_t, size_t> wordRange = [self getWordRange];
	if (wordRange.first != wordRange.second)
	{
		[self execute:SCI_SETSELECTIONSTART withW:(uptr_t)wordRange.first];
		[self execute:SCI_SETSELECTIONEND   withW:(uptr_t)wordRange.second];
		return YES;
	}
	return NO;
}

// Windows ScintillaEditView.cpp:4727 getUnicodeSelectedLength():
//   sum over all selections of SCI_COUNTCHARACTERS(start_n, end_n).
- (size_t)getUnicodeSelectedLength
{
	size_t length = 0;
	const size_t nbSelections = (size_t)[self execute:SCI_GETSELECTIONS];

	for (size_t s = 0; s < nbSelections; ++s)
	{
		const size_t start = (size_t)[self execute:SCI_GETSELECTIONNSTART withW:s];
		const size_t end   = (size_t)[self execute:SCI_GETSELECTIONNEND   withW:s];
		length += (size_t)[self execute:SCI_COUNTCHARACTERS withW:(uptr_t)start withL:(sptr_t)end];
	}

	return length;
}

// Windows ScintillaEditView.cpp:3648 getSelectionLinesRange():
//   line1/line2 = SCI_LINEFROMPOSITION(sel start/end); if the selection ends
//   exactly at line2's start, line2 is not really touched → --line2.
- (std::pair<size_t, size_t>)getSelectionLinesRange:(NSInteger)selectionNumber
{
	const size_t nbSelections = (size_t)[self execute:SCI_GETSELECTIONS];

	size_t start_pos, end_pos;

	if (selectionNumber < 0 || (size_t)selectionNumber >= nbSelections)
	{
		start_pos = (size_t)[self execute:SCI_GETSELECTIONSTART];
		end_pos   = (size_t)[self execute:SCI_GETSELECTIONEND];
	}
	else
	{
		start_pos = (size_t)[self execute:SCI_GETSELECTIONNSTART withW:(uptr_t)selectionNumber];
		end_pos   = (size_t)[self execute:SCI_GETSELECTIONNEND   withW:(uptr_t)selectionNumber];
	}

	size_t line1 = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)start_pos];
	size_t line2 = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)end_pos];

	if (line1 != line2 &&
		(size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)line2] == end_pos)
	{
		// if the end of the selection includes the line-ending,
		// then don't include the following line in the range
		--line2;
	}

	return std::pair<size_t, size_t>(line1, line2);
}

// Windows ScintillaEditView.cpp:4680 getSelectedCharsAndLinesCount():
//   {chars, lines} for the status bar (Phase 16 consumer).
- (std::pair<size_t, size_t>)getSelectedCharsAndLinesCount
{
	return [self getSelectedCharsAndLinesCountWithMaxSelections:-1];
}

- (std::pair<size_t, size_t>)getSelectedCharsAndLinesCountWithMaxSelections:(long long)maxSelectionsForLineCount
{
	std::pair<size_t, size_t> selectedCharsAndLines(0, 0);

	selectedCharsAndLines.first = [self getUnicodeSelectedLength];

	const size_t nbSelections = (size_t)[self execute:SCI_GETSELECTIONS];

	if (nbSelections == 1)
	{
		const std::pair<size_t, size_t> lineRange = [self getSelectionLinesRange:-1];
		selectedCharsAndLines.second = lineRange.second - lineRange.first + 1;
	}
	else if ([self execute:SCI_SELECTIONISRECTANGLE])
	{
		selectedCharsAndLines.second = nbSelections;
	}
	else if (maxSelectionsForLineCount == -1 ||
			 nbSelections <= (size_t)maxSelectionsForLineCount)
	{
		// selections are obtained from Scintilla in the order the user created
		// them, not lowest-to-highest; reorder touched lines low-to-high so no
		// line is counted twice (verbatim Windows comment, ScintillaEditView.cpp)
		std::vector<std::pair<size_t, size_t>> v;
		for (size_t s = 0; s < nbSelections; ++s)
			v.push_back([self getSelectionLinesRange:(NSInteger)s]);

		std::sort(v.begin(), v.end());
		intptr_t previousSecondLine = -1;
		for (const auto& lineRange : v)
		{
			selectedCharsAndLines.second += lineRange.second - lineRange.first;
			if (lineRange.first != (size_t)previousSecondLine)
				++selectedCharsAndLines.second;
			previousSecondLine = (intptr_t)lineRange.second;
		}
	}

	return selectedCharsAndLines;
}

#pragma mark - Input policy (C0 control-character filter)

// macOS Edit-menu "Delete" (forward delete) — a Cocoa responder-chain
// necessity. Windows sends forward-delete straight into Scintilla's key
// handling; on macOS map the action to SCI_CLEAR (delete selection; no-op
// when empty, like the Windows key on an empty selection).
- (void)delete:(id)sender
{
#pragma unused(sender)
	[self execute:SCI_CLEAR];
}

// NOTE: the C0 control-character filter (Windows WM_CHAR port) lives in
// NppEditorContentView at the top of this file — that is the view that
// actually receives key events, mirroring how the Windows code subclasses
// the Scintilla window procedure itself.

// ScintillaEditView::_defaultCharList (static, .cpp:75) — the stock
// Scintilla word-characters, captured once in configureEditor (init(),
// .cpp:510-522) before any language overrides them; the setWordChars pair
// of activateBuffer (ScintillaEditView.cpp:2378) restores/appends them.
static std::string s_defaultCharList;

#pragma mark - Editor configuration (Phase 7)

// Windows ScintillaEditView::init() — the static configuration block that
// runs right after the Scintilla window is created (ScintillaEditView.cpp:
// 395-478). Windows-only parts and their macOS status:
//   • Scintilla_RegisterClasses / CreateWindowEx / SCI_GETDIRECTFUNCTION
//     (.cpp:352-394) → the Cocoa frontend does the equivalent inside
//     -initWithFrame: (Phase 2).
//   • SCI_SETTECHNOLOGY DirectWrite selection (.cpp:481-496) → Win32-only
//     renderer choice; the Cocoa frontend is CoreGraphics-native: skipped.
//   • SetWindowSubclass wndProc subclass (.cpp:503) → NppEditorContentView
//     installed via +contentViewClass (Phase 6).
//   • _defaultCharList capture via SCI_GETWORDCHARS (.cpp:505-517) → the
//     static s_defaultCharList at the end of this method (Phase 36 — the
//     setWordChars pair of activateBuffer; Find's word handling rides the
//     same Scintilla state).
//   • _codepage = currentSystemCodepage() (.cpp:501) → the port always uses
//     SC_CP_UTF8 (documented platform mapping).
- (void)configureEditor
{
	// .cpp:396 — style whole document on idle (lexer stability for big docs)
	[self execute:SCI_SETIDLESTYLING withW:SC_IDLESTYLING_ALL];

	// .cpp:397-399 — fold margin: mask of the 7 fold markers + show it
	[self execute:SCI_SETMARGINMASKN withW:NppMarginFolder withL:SC_MASK_FOLDERS];
	[self showMargin:NppMarginFolder shown:YES];

	// .cpp:401-402 — symbol margin: bookmark + hide-lines markers
	[self execute:SCI_SETMARGINMASKN withW:NppMarginSymbol
			withL:(1 << MARK_BOOKMARK) | (1 << MARK_HIDELINESBEGIN) | (1 << MARK_HIDELINESEND)];

	// .cpp:404-406 — change-history margin mask (4 history states)
	[self execute:SCI_SETMARGINMASKN withW:NppMarginChangeHistory
			withL:(1 << SC_MARKNUM_HISTORY_REVERTED_TO_ORIGIN) | (1 << SC_MARKNUM_HISTORY_SAVED) |
			      (1 << SC_MARKNUM_HISTORY_MODIFIED) | (1 << SC_MARKNUM_HISTORY_REVERTED_TO_MODIFIED)];

	// .cpp:408-412 — history "modified" marker colour (orange)
	[self execute:SCI_MARKERSETBACK withW:SC_MARKNUM_HISTORY_MODIFIED withL:RGB(255, 128, 0)];

	// .cpp:414 — bookmark marker alpha
	[self execute:SCI_MARKERSETALPHA withW:MARK_BOOKMARK withL:70];

	// .cpp:416-418 — hidden-lines fold element colour (green + full alpha)
	const COLORREF hiddenLinesGreen = RGB(0x77, 0xCC, 0x77);
	[self setElementColour:SC_ELEMENT_HIDDEN_LINE color:hiddenLinesGreen | 0xFF000000];

	// .cpp:420-436 — RGBA marker bitmaps. Windows picks the 18px variants
	// when the window DPI is >= 150% (DPIManagerV2::scale(100, …) >= 150);
	// macOS logical points are DPI-independent (Retina renders the same 14pt
	// bitmap at native pixel density), so the 14px variants are always the
	// correct choice — documented Tier-3 mapping of the DPI branch.
	[self execute:SCI_RGBAIMAGESETWIDTH withW:14];
	[self execute:SCI_RGBAIMAGESETHEIGHT withW:14];
	[self execute:SCI_MARKERDEFINERGBAIMAGE withW:MARK_BOOKMARK
			withL:(sptr_t)(uintptr_t)bookmark14];
	[self execute:SCI_MARKERDEFINERGBAIMAGE withW:MARK_HIDELINESBEGIN
			withL:(sptr_t)(uintptr_t)hidelines_begin14];
	[self execute:SCI_MARKERDEFINERGBAIMAGE withW:MARK_HIDELINESEND
			withL:(sptr_t)(uintptr_t)hidelines_end14];

	// .cpp:438-439 — mouse-sensitive margins (SCN_MARGINCLICK → marginClick,
	// whose fold/bookmark handling arrives with the fold/bookmark phases)
	[self execute:SCI_SETMARGINSENSITIVEN withW:NppMarginFolder withL:1];
	[self execute:SCI_SETMARGINSENSITIVEN withW:NppMarginSymbol withL:1];

	// .cpp:441-443
	[self execute:SCI_SETFOLDFLAGS withW:SC_FOLDFLAG_LINEAFTER_CONTRACTED];
	[self execute:SCI_SETSCROLLWIDTHTRACKING withW:1];
	[self execute:SCI_SETSCROLLWIDTH withW:1]; //default empty document: override default width of 2000

	// .cpp:445-477 — smart highlighting / find marks / tag match indicators:
	// Windows issues INDICSETSTYLE(INDIC_ROUNDBOX) + INDICSETALPHA(100) +
	// INDICSETUNDER(true) per id; the same id list, same three calls.
	static const int kSmartHiliteIndicators[] = {
		SCE_UNIVERSAL_FOUND_STYLE_SMART, SCE_UNIVERSAL_FOUND_STYLE, SCE_UNIVERSAL_FOUND_STYLE_INC,
		SCE_UNIVERSAL_TAGMATCH,          SCE_UNIVERSAL_TAGATTR,
		SCE_UNIVERSAL_FOUND_STYLE_EXT1,  SCE_UNIVERSAL_FOUND_STYLE_EXT2,
		SCE_UNIVERSAL_FOUND_STYLE_EXT3,  SCE_UNIVERSAL_FOUND_STYLE_EXT4,
		SCE_UNIVERSAL_FOUND_STYLE_EXT5,
		FINDDLG_HIGHLIGHT_INDIC,
	};
	for (const int indic : kSmartHiliteIndicators)
	{
		[self execute:SCI_INDICSETSTYLE withW:indic withL:INDIC_ROUNDBOX];
		[self execute:SCI_INDICSETALPHA withW:indic withL:100];
		[self execute:SCI_INDICSETUNDER withW:indic withL:1];
	}

	// .cpp:530-531 — modification event mask from parameters. Windows default
	// (_sintillaModEventMask, Parameters.h:2010):
	[self setModEventMask:SC_MOD_DELETETEXT | SC_MOD_INSERTTEXT | SC_PERFORMED_UNDO |
	                      SC_PERFORMED_REDO | SC_MOD_CHANGEINDICATOR];

	// .cpp:510-522 — capture the stock Scintilla word-characters once
	// (static: shared by both views, like the Windows class member). Must
	// run before any language lexer or setWordChars changes them.
	if (s_defaultCharList.empty())
	{
		const sptr_t defaultCharListLen = [self execute:SCI_GETWORDCHARS];
		if (defaultCharListLen > 0)
		{
			std::vector<char> defaultCharList(defaultCharListLen + 1, '\0');
			[self execute:SCI_GETWORDCHARS withW:0 withL:(sptr_t)(uintptr_t)defaultCharList.data()];
			s_defaultCharList = defaultCharList.data();
		}
	}
}

// Windows helper (ScintillaEditView.cpp:4649) — verbatim; note the fg/bg
// swap for the "Fold" style is intentional in the original code.
static void nppGetFoldColor(COLORREF& fgColor, COLORREF& bgColor, COLORREF& activeFgColor)
{
	const NppStyleArray& stylers = nppGlobalStylerArray();

	const NppStyle * pStyle = stylers.findByName("Fold");
	if (pStyle)
	{
		fgColor = pStyle->_bgColor;
		bgColor = pStyle->_fgColor;
	}

	pStyle = stylers.findByName("Fold active");
	if (pStyle)
	{
		activeFgColor = pStyle->_fgColor;
	}
}

// Windows ScintillaEditView.h:392 setMakerStyle — verbatim.
- (void)setMakerStyle:(folderStyle)style
{
	bool display;
	if (style == FOLDER_STYLE_NONE)
	{
		style = FOLDER_STYLE_BOX;
		display = false;
	}
	else
	{
		display = true;
	}

	COLORREF foldfgColor = white, foldbgColor = grey, activeFoldFgColor = red;
	nppGetFoldColor(foldfgColor, foldbgColor, activeFoldFgColor);

	for (int i = 0 ; i < NB_FOLDER_STATE ; ++i)
		[self defineMarker:kNppMarkersArray[FOLDER_TYPE][i]
		              type:kNppMarkersArray[style][i]
		              fore:foldfgColor back:foldbgColor foreActive:activeFoldFgColor];

	[self showMargin:NppMarginFolder shown:display ? YES : NO];
}

// Windows ScintillaEditView.h:1137 defineMarker — verbatim.
- (void)defineMarker:(int)marker type:(int)markerType
				fore:(uint32_t)fore back:(uint32_t)back foreActive:(uint32_t)foreActive
{
	[self execute:SCI_MARKERDEFINE withW:marker withL:markerType];
	[self execute:SCI_MARKERSETFORE withW:marker withL:fore];
	[self execute:SCI_MARKERSETBACK withW:marker withL:back];
	[self execute:SCI_MARKERSETBACKSELECTED withW:marker withL:foreActive];
}

// Windows ScintillaEditView.cpp:3045 showMargin — verbatim. The Windows
// DPIManagerV2::scale(16|14|3, dpi) calls use scale factor 1 on macOS
// (logical points), documented Tier-3 mapping.
- (void)showMargin:(NppMarginNumber)whichMargin shown:(BOOL)willBeShown
{
	if (whichMargin == NppMarginLineNumber)
	{
		bool forcedToHide = !willBeShown;
		[self updateLineNumbersMargin:forcedToHide ? YES : NO];
	}
	else
	{
		int width = 0;
		if (whichMargin == NppMarginSymbol)
			width = 16;
		else if (whichMargin == NppMarginFolder)
			width = 14;
		else
			width = 3;

		[self execute:SCI_SETMARGINWIDTHN withW:whichMargin withL:willBeShown ? width : 0];
	}
}

// Windows ScintillaEditView.cpp:3067 showChangeHistoryMargin — verbatim;
// DPIManagerV2::scale(9, dpi) is 9pt on macOS (logical points, Tier-3 as the
// showMargin widths above).
- (void)showChangeHistoryMargin:(BOOL)willBeShown
{
	const int width = 9;
	[self execute:SCI_SETMARGINWIDTHN withW:NppMarginChangeHistory withL:willBeShown ? width : 0];
}

// Windows ScintillaEditView.h:564 updateLineNumbersMargin — verbatim.
- (void)updateLineNumbersMargin:(BOOL)forcedToHide
{
	const ScintillaViewParams& svp = nppSvp();
	if (forcedToHide)
	{
		[self execute:SCI_SETMARGINWIDTHN withW:NppMarginLineNumber withL:0];
	}
	else if (svp._lineNumberMarginShow)
	{
		[self updateLineNumberWidth];
	}
	else
	{
		[self execute:SCI_SETMARGINWIDTHN withW:NppMarginLineNumber withL:0];
	}
}

// Windows ScintillaEditView.cpp:3585 updateLineNumberWidth — verbatim
// (dynamic width: sized to the widest *visible* line number, min 3 digits;
// static width: doc line count, min 4 digits).
- (void)updateLineNumberWidth
{
	const ScintillaViewParams& svp = nppSvp();
	if (svp._lineNumberMarginShow)
	{
		const sptr_t linesVisible = [self execute:SCI_LINESONSCREEN];
		if (linesVisible)
		{
			int nbDigits = 0;

			if (svp._lineNumberMarginDynamicWidth)
			{
				const sptr_t firstVisibleLineVis = [self execute:SCI_GETFIRSTVISIBLELINE];
				const sptr_t lastVisibleLineVis = linesVisible + firstVisibleLineVis + 1;
				const sptr_t lastVisibleLineDoc = [self execute:SCI_DOCLINEFROMVISIBLE
														withW:(uptr_t)lastVisibleLineVis];

				nbDigits = nbDigitsFromNbLines((size_t)lastVisibleLineDoc);
				nbDigits = nbDigits < 3 ? 3 : nbDigits;
			}
			else
			{
				const sptr_t nbLines = [self execute:SCI_GETLINECOUNT];
				nbDigits = nbDigitsFromNbLines((size_t)nbLines);
				nbDigits = nbDigits < 4 ? 4 : nbDigits;
			}

			const sptr_t pixelWidth = 8 + nbDigits *
				[self execute:SCI_TEXTWIDTH withW:STYLE_LINENUMBER withL:(sptr_t)(uintptr_t)"8"];
			[self execute:SCI_SETMARGINWIDTHN withW:NppMarginLineNumber withL:pixelWidth];
		}
	}
}

// ScintillaEditView.h:385-387 — hasMarginShown, verbatim.
- (BOOL)hasMarginShown:(NppMarginNumber)whichMargin
{
	return ([self execute:SCI_GETMARGINWIDTHN withW:whichMargin withL:0] != 0);
}

// NppBigSwitch.cpp:3891-3949 — NPPM_INTERNAL_EDGEMULTISETSIZE, the per-view half
// (the reference's handler runs the same body on _mainEditView and _subEditView).
// The "Edge colour" styler lookup reads the live global styler table, the same
// one the Windows handler reads through nppParam.getMiscStylerArray().
- (void)applyEdgeMultiSetSize
{
	[self execute:SCI_MULTIEDGECLEARALL];

	ScintillaViewParams &svp = nppSharedSvp();

	COLORREF multiEdgeColor = liteGrey;
	const NppStyle* pStyle = nppGlobalStylerArray().findByName("Edge colour");
	if (pStyle)
	{
		multiEdgeColor = pStyle->_fgColor;
	}

	const size_t twoPower13 = 8192;
	size_t nbColAdded = 0;
	for (auto i : svp._edgeMultiColumnPos)
	{
		// it's absurd to set columns beyond 8000, even it's a long line.
		// So let's ignore all the number greater than 2^13
		if (i > twoPower13)
			continue;

		[self execute:SCI_MULTIEDGEADDLINE withW:(uptr_t)i withL:(sptr_t)multiEdgeColor];

		++nbColAdded;
	}

	int mode;
	switch (nbColAdded)
	{
		case 0:
		{
			mode = EDGE_NONE;
			break;
		}
		case 1:
		{
			if (svp._isEdgeBgMode)
			{
				mode = EDGE_BACKGROUND;
				[self execute:SCI_SETEDGECOLUMN withW:(uptr_t)svp._edgeMultiColumnPos[0]];
			}
			else
			{
				mode = EDGE_MULTILINE;
			}
			break;
		}
		default:
			mode = EDGE_MULTILINE;
	}

	[self execute:SCI_SETEDGEMODE withW:mode];
}

// NppBigSwitch.cpp:4075-4092 — NPPM_INTERNAL_UPDATETEXTZONEPADDING, the
// per-view half. The handler's distraction-free branch is unreachable on the
// port (no _beforeSpecialView._isDistractionFree yet — IDM_VIEW_DISTRACTIONFREE
// is still the Phase-45 stub), so the plain-padding branch is the only one.
- (void)updateTextZonePadding
{
	const ScintillaViewParams& svp = nppSvp();
	[self execute:SCI_SETMARGINLEFT withW:0 withL:svp._paddingLeft];
	[self execute:SCI_SETMARGINRIGHT withW:0 withL:svp._paddingRight];
}

// NppBigSwitch.cpp:3632-3669 — NPPM_INTERNAL_ENABLECHANGEHISTORY, the SCI_*
// part (the flag is derived from _svp exactly like the handler does). The
// handler's function-static stopActionUntilNextSession and its three
// enableCommand calls belong to the main window and live in the dispatcher.
- (void)applyChangeHistoryState
{
	const ScintillaViewParams& svp = nppSvp();

	int enabledCHFlag = SC_CHANGE_HISTORY_DISABLED;
	if (svp._isChangeHistoryMarginEnabled || svp._isChangeHistoryIndicatorEnabled)
	{
		enabledCHFlag = SC_CHANGE_HISTORY_ENABLED;

		if (svp._isChangeHistoryMarginEnabled)
			enabledCHFlag |= SC_CHANGE_HISTORY_MARKERS;

		if (svp._isChangeHistoryIndicatorEnabled)
			enabledCHFlag |= SC_CHANGE_HISTORY_INDICATORS;
	}

	[self execute:SCI_SETCHANGEHISTORY withW:(uptr_t)enabledCHFlag];
	[self showChangeHistoryMargin:svp._isChangeHistoryMarginEnabled ? YES : NO];
	// Windows redraw() (InvalidateRect + UpdateWindow) — the port's Tier-3
	// equivalent, as everywhere else here.
	self.scrollView.documentView.needsDisplay = YES;
}

// Windows ScintillaEditView.cpp:3479 showIndentGuideLine — verbatim. The
// Windows version picks LOOKFORWARD for python-like documents via
// _currentBuffer->getLangType(); buffers arrive in Phase 8, and until then
// the active document is the default L_TEXT, for which
// isPythonStyleIndentation() (ScintillaEditView.h:663) is false.
- (void)showIndentGuideLine:(BOOL)willBeShown
{
	const bool isPythonStyleIndentationLText = false; // isPythonStyleIndentation(L_TEXT)
	const int docIndentMode = isPythonStyleIndentationLText ? SC_IV_LOOKFORWARD : SC_IV_LOOKBOTH;
	[self execute:SCI_SETINDENTATIONGUIDES withW:willBeShown ? docIndentMode : SC_IV_NONE];
}

// Windows ScintillaEditView.h:489 wrap — verbatim (bool → SCI_SETWRAPMODE
// 1/0; 1 == SC_WRAP_SPACE, the value Windows uses).
- (void)wrap:(BOOL)willBeWrapped
{
	[self execute:SCI_SETWRAPMODE withW:willBeWrapped ? 1 : 0];
}

// Windows ScintillaEditView.h:415 setWrapMode — verbatim.
- (void)setWrapMode:(lineWrapMethod)meth
{
	int mode = (meth == LINEWRAP_ALIGNED) ? SC_WRAPINDENT_SAME :
			(meth == LINEWRAP_INDENT) ? SC_WRAPINDENT_INDENT : SC_WRAPINDENT_FIXED;
	[self execute:SCI_SETWRAPINDENTMODE withW:mode];
}

// NppBigSwitch.cpp:1977-2003 (NPPM_INTERNAL_SETCARETWIDTH) — verbatim.
- (void)applyCaretWidthStyle:(NSInteger)caretWidth
{
	if (caretWidth < 4)
	{
		[self execute:SCI_SETCARETSTYLE withW:CARETSTYLE_LINE];
		[self execute:SCI_SETCARETWIDTH withW:(uptr_t)caretWidth];
	}
	else if (caretWidth == 4)
	{
		[self execute:SCI_SETCARETWIDTH withW:1];
		[self execute:SCI_SETCARETSTYLE withW:CARETSTYLE_BLOCK];
	}
	else // caretWidth == 5
	{
		[self execute:SCI_SETCARETWIDTH withW:1];
		[self execute:SCI_SETCARETSTYLE withW:CARETSTYLE_BLOCK | CARETSTYLE_BLOCK_AFTER];
	}
}

// Windows ScintillaEditView.h:429 showEOL — verbatim.
- (void)showEOL:(BOOL)willBeShown
{
	[self execute:SCI_SETVIEWEOL withW:willBeShown ? 1 : 0];
}

// Windows ScintillaEditView.h:420 showWSAndTab — verbatim.
- (void)showWSAndTab:(BOOL)willBeShown
{
	[self execute:SCI_SETVIEWWS withW:willBeShown ? SCWS_VISIBLEALWAYS : SCWS_INVISIBLE];
	[self setWhitespaceSize];
}

// Windows ScintillaEditView.cpp:3387 setWhitespaceSize — verbatim with the
// DPI scale at 1x (macOS logical points).
- (void)setWhitespaceSize
{
	if ([self execute:SCI_GETVIEWWS] != 0) // Windows isShownSpaceAndTab()
	{
		const int zoom = (int)[self execute:SCI_GETZOOM] / 2;
		const int zoomSize = std::max<int>(3, 2 + zoom);           // DPIManagerV2::scale(2, dpi) → 2
		const int whitespaceSize = std::max<int>(2, (zoomSize + 1) / 2);

		[self execute:SCI_SETWHITESPACESIZE withW:whitespaceSize withL:0];
	}
}

// Windows ScintillaEditView.h:501 showWrapSymbol — verbatim.
- (void)showWrapSymbol:(BOOL)willBeShown
{
	[self execute:SCI_SETWRAPVISUALFLAGSLOCATION withW:SC_WRAPVISUALFLAGLOC_DEFAULT];
	[self execute:SCI_SETWRAPVISUALFLAGS withW:willBeShown ? SC_WRAPVISUALFLAG_END : SC_WRAPVISUALFLAG_NONE];
}

// Windows ScintillaEditView.h:426 isShownSpaceAndTab — verbatim.
- (BOOL)isShownSpaceAndTab
{
	return ([self execute:SCI_GETVIEWWS] != 0) ? YES : NO;
}

// Windows ScintillaEditView.h:434 isShownEol — verbatim.
- (BOOL)isShownEol
{
	return ([self execute:SCI_GETVIEWEOL] != 0) ? YES : NO;
}

// Windows ScintillaEditView.h:439 isShownNpc — static (shared svp state).
- (BOOL)isShownNpc
{
	return nppSvp()._npcShow ? YES : NO;
}

// Windows ScintillaEditView.h:471 isShownCcUniEol — static (shared svp state).
- (BOOL)isShownCcUniEol
{
	return nppSvp()._ccUniEolShow ? YES : NO;
}

// Windows ScintillaEditView.h:486 isShownIndentGuide — verbatim.
- (BOOL)isShownIndentGuide
{
	return ([self execute:SCI_GETINDENTATIONGUIDES] != 0) ? YES : NO;
}

// Windows ScintillaEditView.h:498 isWrapSymbolVisible — verbatim.
- (BOOL)isWrapSymbolVisible
{
	return ([self execute:SCI_GETWRAPVISUALFLAGS] != 0) ? YES : NO;
}

// Windows ScintillaEditView.h:476 showInvisibleChars — verbatim order
// (NPC + CcUniEol first: both feed the representation state the WS/EOL
// branches re-assert).
- (void)showInvisibleChars:(BOOL)willBeShown
{
	[self showNpc:willBeShown];
	[self showCcUniEol:willBeShown];
	[self showWSAndTab:willBeShown];
	[self showEOL:willBeShown];
}

// Windows ScintillaEditView.cpp:4620-4644 setBorderEdge: the light theme takes
// WS_EX_CLIENTEDGE (the sunken edit frame), the dark theme drops it for
// WS_BORDER — a flat 1px frame — because the themed client edge paints white.
// Tier-3 mapping: NSBezelBorder for the client edge, NSLineBorder for
// WS_BORDER, NSNoBorder for neither.
- (void)setBorderEdge:(BOOL)doWithBorderEdge
{
	if (NppDarkMode::isEnabled())
		self.scrollView.borderType = doWithBorderEdge ? NSLineBorder : NSNoBorder;
	else
		self.scrollView.borderType = doWithBorderEdge ? NSBezelBorder : NSNoBorder;
}

// Windows ScintillaEditView.cpp:1659 setCRLF — verbatim with one documented
// adaptation: Windows passes wchar_t* L"\x0d"/L"\x0a" as the representation
// key; the engine reads the parameter as a NUL-terminated UTF-8 string and
// the UTF-16LE bytes of those two characters are 0D 00 / 0A 00 — a C-string
// read stops at the 00 and yields exactly "\x0d"/"\x0a". The UTF-8 literals
// below are the same key, portable form.
- (void)setCRLF:(long)color
{
	const ScintillaViewParams& svp = nppSvp();

	COLORREF eolCustomColor = liteGrey;

	if (color == -1)
	{
		const NppStyle* pStyle = nppGlobalStylerArray().findByName("EOL custom color");
		if (pStyle)
		{
			eolCustomColor = pStyle->_fgColor;
		}
	}
	else
	{
		eolCustomColor = static_cast<COLORREF>(color);
	}

	ScintillaViewParams::crlfMode eolMode = svp._eolMode;
	long appearance = SC_REPRESENTATION_BLOB;

	if (eolMode == ScintillaViewParams::crlfMode::plainText)
		appearance = SC_REPRESENTATION_PLAIN;
	else if (eolMode == ScintillaViewParams::crlfMode::plainTextCustomColor)
		appearance = SC_REPRESENTATION_PLAIN | SC_REPRESENTATION_COLOUR;
	else if (eolMode == ScintillaViewParams::crlfMode::roundedRectangleText)
		appearance = SC_REPRESENTATION_BLOB;
	else if (eolMode == ScintillaViewParams::crlfMode::roundedRectangleTextCustomColor)
		appearance = SC_REPRESENTATION_BLOB | SC_REPRESENTATION_COLOUR;

	const char* cr = "\x0d";
	const char* lf = "\x0a";

	const long alphaEolCustomColor = eolCustomColor | 0xFF000000; // Windows: "add alpha color to make DirectWrite mode work"

	[self execute:SCI_SETREPRESENTATIONCOLOUR withW:(uptr_t)(uintptr_t)cr withL:alphaEolCustomColor];
	[self execute:SCI_SETREPRESENTATIONCOLOUR withW:(uptr_t)(uintptr_t)lf withL:alphaEolCustomColor];

	[self execute:SCI_SETREPRESENTATIONAPPEARANCE withW:(uptr_t)(uintptr_t)cr withL:appearance];
	[self execute:SCI_SETREPRESENTATIONAPPEARANCE withW:(uptr_t)(uintptr_t)lf withL:appearance];

	// Windows redraw() (InvalidateRect+UpdateWindow) → Cocoa display mark.
	self.scrollView.documentView.needsDisplay = YES;
}

// Windows ScintillaEditView.cpp:1708 setNpcAndCcUniEOL — verbatim (the
// g_nonPrintingChars / g_ccUniEolChars tables above are the same UTF-8
// tables; g_npcStyleName = "Non-printing characters custom color",
// NppConstants.h:405).
- (void)setNpcAndCcUniEOL:(long)color
{
	const ScintillaViewParams& svp = nppSvp();

	COLORREF npcCustomColor = liteGrey;

	if (color == -1)
	{
		const NppStyle* pStyle = nppGlobalStylerArray().findByName("Non-printing characters custom color");
		if (pStyle)
		{
			npcCustomColor = pStyle->_fgColor;
		}
	}
	else
	{
		npcCustomColor = static_cast<COLORREF>(color);
	}

	const long appearance = svp._npcCustomColor ? SC_REPRESENTATION_BLOB | SC_REPRESENTATION_COLOUR : SC_REPRESENTATION_BLOB;
	const long alphaNpcCustomColor = npcCustomColor | 0xFF000000; // Windows DirectWrite alpha comment applies

	if (svp._npcShow)
	{
		for (const auto& invChar : g_nonPrintingChars)
		{
			[self execute:SCI_SETREPRESENTATIONCOLOUR withW:(uptr_t)(uintptr_t)invChar.at(0) withL:alphaNpcCustomColor];
			[self execute:SCI_SETREPRESENTATIONAPPEARANCE withW:(uptr_t)(uintptr_t)invChar.at(0) withL:appearance];
		}
	}

	if (svp._ccUniEolShow && svp._npcIncludeCcUniEol)
	{
		for (const auto& invChar : g_ccUniEolChars)
		{
			[self execute:SCI_SETREPRESENTATIONCOLOUR withW:(uptr_t)(uintptr_t)invChar.at(0) withL:alphaNpcCustomColor];
			[self execute:SCI_SETREPRESENTATIONAPPEARANCE withW:(uptr_t)(uintptr_t)invChar.at(0) withL:appearance];
		}
	}

	self.scrollView.documentView.needsDisplay = YES;
}

// Windows ScintillaEditView.h:697 setElementColour — verbatim.
- (void)setElementColour:(NSInteger)element color:(uint32_t)color
{
	[self execute:SCI_SETELEMENTCOLOUR withW:element withL:(sptr_t)(color | 0xFF000000)];
}

// Windows ScintillaEditView.cpp:900 setStyle — GlobalOverride block verbatim
// (the override table entry exists but every toggle is false by default, so
// the pass-through path is taken; the Phase-43 Preferences UI can enable it,
// same as Windows). Parameter is by value, like Windows ("NOT by reference
// (style edited)").
- (void)setStyle:(const NppStyle &)styleIn
{
	NppStyle styleToSet = styleIn;

	const NppGlobalOverride& go = NppParameters::getInstance().getGlobalOverrideStyle();

	if (go.isEnable())
	{
		const NppStyle * pStyle = nppGlobalStylerArray().findByName("Global override");
		if (pStyle)
		{
			if (go.enableFg)
			{
				if (pStyle->_colorStyle & COLORSTYLE_FOREGROUND)
				{
					styleToSet._colorStyle |= COLORSTYLE_FOREGROUND;
					styleToSet._fgColor = pStyle->_fgColor;
				}
				else
				{
					if (styleToSet._styleID == STYLE_DEFAULT) //if global is set to transparent, use default style color
						styleToSet._colorStyle |= COLORSTYLE_FOREGROUND;
					else
						styleToSet._colorStyle &= ~COLORSTYLE_FOREGROUND;
				}
			}

			if (go.enableBg)
			{
				if (pStyle->_colorStyle & COLORSTYLE_BACKGROUND)
				{
					styleToSet._colorStyle |= COLORSTYLE_BACKGROUND;
					styleToSet._bgColor = pStyle->_bgColor;
				}
				else
				{
					if (styleToSet._styleID == STYLE_DEFAULT) //if global is set to transparent, use default style color
						styleToSet._colorStyle |= COLORSTYLE_BACKGROUND;
					else
						styleToSet._colorStyle &= ~COLORSTYLE_BACKGROUND;
				}
			}

			if (go.enableFont && !pStyle->_fontName.empty())
				styleToSet._fontName = pStyle->_fontName;
			if (go.enableFontSize && (pStyle->_fontSize > 0))
				styleToSet._fontSize = pStyle->_fontSize;

			if (pStyle->_fontStyle != STYLE_NOT_USED)
			{
				if (go.enableBold)
				{
					if (pStyle->_fontStyle & FONTSTYLE_BOLD)
						styleToSet._fontStyle |= FONTSTYLE_BOLD;
					else
						styleToSet._fontStyle &= ~FONTSTYLE_BOLD;
				}
				if (go.enableItalic)
				{
					if (pStyle->_fontStyle & FONTSTYLE_ITALIC)
						styleToSet._fontStyle |= FONTSTYLE_ITALIC;
					else
						styleToSet._fontStyle &= ~FONTSTYLE_ITALIC;
				}
				if (go.enableUnderLine)
				{
					if (pStyle->_fontStyle & FONTSTYLE_UNDERLINE)
						styleToSet._fontStyle |= FONTSTYLE_UNDERLINE;
					else
						styleToSet._fontStyle &= ~FONTSTYLE_UNDERLINE;
				}
			}
		}
	}
	[self setSpecialStyle:styleToSet];
}

// Windows ScintillaEditView.cpp:866 setSpecialStyle — verbatim. The Windows
// isInFontList() (cached EnumFontFamiliesEx result) maps to NSFont lookup;
// DEFAULT_FONT_NAME "Courier New" (ScintillaEditView.cpp:864) ships with
// macOS too, so the fallback keeps the Windows look.
- (void)setSpecialStyle:(const NppStyle &)styleToSet
{
	const int styleID = styleToSet._styleID;
	if (styleToSet._colorStyle & COLORSTYLE_FOREGROUND)
		[self execute:SCI_STYLESETFORE withW:styleID withL:styleToSet._fgColor];

	if (styleToSet._colorStyle & COLORSTYLE_BACKGROUND)
		[self execute:SCI_STYLESETBACK withW:styleID withL:styleToSet._bgColor];

	if (!styleToSet._fontName.empty())
	{
		NSString *fontName = [NSString stringWithUTF8String:styleToSet._fontName.c_str()];
		if ([NSFont fontWithName:fontName size:10] == nil)
		{
			[self setStringProperty:SCI_STYLESETFONT parameter:styleID value:@"Courier New"];
		}
		else
		{
			[self setStringProperty:SCI_STYLESETFONT parameter:styleID value:fontName];
		}
	}
	const int fontStyle = styleToSet._fontStyle;
	if (fontStyle != STYLE_NOT_USED)
	{
		[self execute:SCI_STYLESETBOLD      withW:styleID withL:fontStyle & FONTSTYLE_BOLD];
		[self execute:SCI_STYLESETITALIC    withW:styleID withL:fontStyle & FONTSTYLE_ITALIC];
		[self execute:SCI_STYLESETUNDERLINE withW:styleID withL:fontStyle & FONTSTYLE_UNDERLINE];
	}

	if (styleToSet._fontSize > 0)
		[self execute:SCI_STYLESETSIZE withW:styleID withL:styleToSet._fontSize];
}

// Windows ScintillaEditView.cpp:3177 performGlobalStyles — full port. The
// style lookups read the live global style table (nppGlobalStylerArray ==
// NppParameters::_widgetStyleArray, fed by the Phase-37 stylers.xml chapter
// — the same array the Windows loader feeds from stylers.model.xml + the
// user file). Windows-only side: the
// NPPM_INTERNAL_EDGEMULTISETSIZE re-send (its default path — clear +
// EDGE_NONE — is ported inside applyScintillaViewParams).
- (void)performGlobalStyles
{
	const ScintillaViewParams& svp = nppSvp();
	const NppStyleArray& stylers = nppGlobalStylerArray();
	const NppStyle* pStyle = nullptr;

	// .cpp:3184-3191 — current line background
	if (svp._currentLineHiliteMode != LINEHILITE_NONE)
	{
		pStyle = stylers.findByName("Current line background colour");
		if (pStyle)
		{
			[self setElementColour:SC_ELEMENT_CARET_LINE_BACK color:pStyle->_bgColor];
		}
	}

	// .cpp:3193 — caret line frame (only in FRAME hilite mode)
	[self execute:SCI_SETCARETLINEFRAME
			withW:(svp._currentLineHiliteMode == LINEHILITE_FRAME) ? svp._currentLineFrameWidth : 0];

	// .cpp:3195-3215 — selection colours
	COLORREF selectColorBack = grey;
	COLORREF selectColorFore = black;
	pStyle = stylers.findByName("Selected text colour");
	if (pStyle)
	{
		selectColorBack = pStyle->_bgColor;
		selectColorFore = pStyle->_fgColor;
	}
	[self setElementColour:SC_ELEMENT_SELECTION_BACK color:selectColorBack];
	[self setElementColour:SC_ELEMENT_SELECTION_INACTIVE_BACK color:selectColorBack];

	COLORREF selectMultiSelectColorBack = liteGrey;
	pStyle = stylers.findByName("Multi-selected text color");
	if (pStyle)
	{
		selectMultiSelectColorBack = pStyle->_bgColor;
	}
	[self setElementColour:SC_ELEMENT_SELECTION_ADDITIONAL_BACK color:selectMultiSelectColorBack];

	if (svp._selectedTextForegroundSingleColor)
	{
		[self setElementColour:SC_ELEMENT_SELECTION_TEXT color:selectColorFore];
		[self setElementColour:SC_ELEMENT_SELECTION_INACTIVE_TEXT color:selectColorFore];
		[self setElementColour:SC_ELEMENT_SELECTION_ADDITIONAL_TEXT color:selectColorFore];
	}

	// .cpp:3224-3240 — caret + multi-edit caret colours
	COLORREF caretColor = black;
	pStyle = stylers.findByName("Caret colour");
	if (pStyle)
	{
		caretColor = pStyle->_fgColor;
	}
	[self setElementColour:SC_ELEMENT_CARET color:caretColor];

	COLORREF multiEditCaretColor = darkGrey;
	pStyle = stylers.findByName("Multi-edit carets color");

	if (pStyle)
		multiEditCaretColor = pStyle->_fgColor;

	[self setElementColour:SC_ELEMENT_CARET_ADDITIONAL color:multiEditCaretColor];

	// .cpp:3242-3249 — edge colour
	COLORREF edgeColor = liteGrey;
	pStyle = stylers.findByName("Edge colour");
	if (pStyle)
	{
		edgeColor = pStyle->_fgColor;
	}
	[self execute:SCI_SETEDGECOLOUR withW:edgeColor];

	// .cpp:3252-3262 — fold margin colours
	COLORREF foldMarginColor = grey;
	COLORREF foldMarginHiColor = white;
	pStyle = stylers.findByName("Fold margin");
	if (pStyle)
	{
		foldMarginHiColor = pStyle->_fgColor;
		foldMarginColor = pStyle->_bgColor;
	}
	[self execute:SCI_SETFOLDMARGINCOLOUR withW:1 withL:foldMarginColor];
	[self execute:SCI_SETFOLDMARGINHICOLOUR withW:1 withL:foldMarginHiColor];

	// .cpp:3264-3279 — bookmark (symbol) margin colour
	COLORREF bookmarkMarginColor = veryLiteGrey;
	pStyle = stylers.findByName("Bookmark margin");
	if (!pStyle)
	{
		pStyle = stylers.findByName("Line number margin"); // "Line number margin" is used only for getting the bg color for _SC_MARGE_SYMBOL.
		if (pStyle)                                              // "Line number margin" has its own style (styleID="33") for setting its bg & fg color
		{
			bookmarkMarginColor = pStyle->_bgColor;
		}
	}
	else
	{
		bookmarkMarginColor = pStyle->_bgColor;
	}
	[self execute:SCI_SETMARGINTYPEN withW:NppMarginSymbol withL:SC_MARGIN_COLOUR];
	[self execute:SCI_SETMARGINBACKN withW:NppMarginSymbol withL:bookmarkMarginColor];

	// .cpp:3281-3297 — change-history margin colour
	COLORREF changeHistoryMarginColor = veryLiteGrey;
	pStyle = stylers.findByName("Change History margin");
	if (!pStyle)
	{
		pStyle = stylers.findByName("Line number margin");
		if (pStyle)
		{
			changeHistoryMarginColor = pStyle->_bgColor;
		}
	}
	else
	{
		changeHistoryMarginColor = pStyle->_bgColor;
	}
	[self execute:SCI_SETMARGINTYPEN withW:NppMarginChangeHistory withL:SC_MARGIN_COLOUR];
	[self execute:SCI_SETMARGINBACKN withW:NppMarginChangeHistory withL:changeHistoryMarginColor];

	// .cpp:3299-3348 — change-history markers + insertion/deletion indicators
	// (4 states; Windows repeats the same block per state — same table here).
	struct HistoryState {
		const char* name;
		int marker;
		int indicInserted;
		int indicDeleted;
		COLORREF fallback;
	};
	static const HistoryState historyStates[] = {
		{ "Change History modified",        SC_MARKNUM_HISTORY_MODIFIED,
		  INDICATOR_HISTORY_MODIFIED_INSERTION,             INDICATOR_HISTORY_MODIFIED_DELETION,             orange },
		{ "Change History revert modified", SC_MARKNUM_HISTORY_REVERTED_TO_MODIFIED,
		  INDICATOR_HISTORY_REVERTED_TO_MODIFIED_INSERTION, INDICATOR_HISTORY_REVERTED_TO_MODIFIED_DELETION, yellowGreen },
		{ "Change History revert origin",   SC_MARKNUM_HISTORY_REVERTED_TO_ORIGIN,
		  INDICATOR_HISTORY_REVERTED_TO_ORIGIN_INSERTION,   INDICATOR_HISTORY_REVERTED_TO_ORIGIN_DELETION,   darkCyan },
		{ "Change History saved",           SC_MARKNUM_HISTORY_SAVED,
		  INDICATOR_HISTORY_SAVED_INSERTION,                INDICATOR_HISTORY_SAVED_DELETION,                midGreen },
	};
	for (const HistoryState& h : historyStates)
	{
		COLORREF changeFgColor = h.fallback;
		COLORREF changeBgColor = h.fallback;
		pStyle = stylers.findByName(h.name);
		if (pStyle)
		{
			changeFgColor = pStyle->_fgColor;
			changeBgColor = pStyle->_bgColor;
		}
		[self execute:SCI_MARKERSETFORE withW:h.marker withL:changeFgColor];
		[self execute:SCI_MARKERSETBACK withW:h.marker withL:changeBgColor];
		[self execute:SCI_INDICSETFORE withW:h.indicInserted withL:changeFgColor];
		[self execute:SCI_INDICSETFORE withW:h.indicDeleted withL:changeFgColor];
	}

	// .cpp:3346-3352 — URL hovered indicator
	COLORREF urlHoveredFG = grey;
	pStyle = stylers.findByName("URL hovered");
	if (pStyle)
	{
		urlHoveredFG = pStyle->_fgColor;
	}
	[self execute:SCI_INDICSETHOVERFORE withW:URL_INDIC withL:urlHoveredFG];

	// .cpp:3354-3360 — fold marker definitions for the configured style
	COLORREF foldfgColor = white, foldbgColor = grey, activeFoldFgColor = red;
	nppGetFoldColor(foldfgColor, foldbgColor, activeFoldFgColor);

	for (int j = 0 ; j < NB_FOLDER_STATE ; ++j)
		[self defineMarker:kNppMarkersArray[FOLDER_TYPE][j]
		              type:kNppMarkersArray[svp._folderStyle][j]
		              fore:foldfgColor back:foldbgColor foreActive:activeFoldFgColor];

	[self execute:SCI_MARKERENABLEHIGHLIGHT withW:1];

	// .cpp:3362-3368 — white space symbol colour
	COLORREF wsSymbolFgColor = black;
	pStyle = stylers.findByName("White space symbol");
	if (pStyle)
	{
		wsSymbolFgColor = pStyle->_fgColor;
	}
	[self execute:SCI_SETWHITESPACEFORE withW:1 withL:wsSymbolFgColor];

	// .cpp:3370-3383 — EOL + non-printing custom colours (the -1 argument
	// re-runs the same style lookups inside setCRLF/setNpcAndCcUniEOL that
	// Windows performs inline here — identical result, one code path).
	[self setCRLF:-1];
	[self setNpcAndCcUniEOL:-1];
}

// Windows Notepad_plus::configView() (Notepad_plus.cpp:353-460) — the static
// startup configuration sequence for one edit view. The Windows function
// applies each step to _mainEditView and _subEditView; the sub view arrives
// with the dual-view phases (8-10). The ::SendMessage(NPPM_INTERNAL_*) steps
// are ported inline at their Windows positions.
- (void)applyScintillaViewParams
{
	const ScintillaViewParams& svp = nppSvp();

	// Notepad_plus.cpp:354-357 — line number + bookmark (symbol) margins
	[self showMargin:NppMarginLineNumber shown:svp._lineNumberMarginShow];
	[self showMargin:NppMarginSymbol shown:svp._bookMarkMarginShow];

	// :359-360 — indent guides
	[self showIndentGuideLine:svp._indentGuideLineShow];

	// :362 — NPPM_INTERNAL_SETCARETWIDTH (NppBigSwitch.cpp:1977-2003), the
	// three-way branch on nppGUI._caretWidth, verbatim: 0-3 = line caret of
	// that width, 4 = Block, 5 = Block + Block After. The factory width 1
	// reproduces the earlier hardcoded LINE + width 1.
	[self applyCaretWidthStyle:NppParameters::getInstance().getNppGUI()._caretWidth];
	// :363 — NPPM_INTERNAL_SETCARETBLINKRATE (NppBigSwitch.cpp:2127-2133) →
	// SCI_SETCARETPERIOD. Phase 54 correction of the Phase-7 note: the
	// vendored Cocoa frontend honors it — Editor::CaretSetPeriod
	// (Editor.cxx:1491) drives the caret FineTicker the blink state machine
	// runs on (ScintillaCocoa.mm TickFor → Editor::TickFor), and period 0
	// ("never blink", the slider's slowest stop) leaves the caret steadily
	// drawn, exactly like the Windows build.
	[self execute:SCI_SETCARETPERIOD
		withW:(uptr_t)NppParameters::getInstance().getNppGUI()._caretBlinkRate];

	// :371-374 — fold marker style + document-type global styles
	// (defineDocType is Phase 36; its global-styles tail is ported as
	// applyGlobalEditorStyles below)
	[self setMakerStyle:svp._folderStyle];
	[self applyGlobalEditorStyles];

	// :376-377 — line wrap indent mode
	[self setWrapMode:svp._lineWrapMethod];

	// :379-380 — scroll beyond last line
	[self execute:SCI_SETENDATLASTLINE withW:svp._scrollBeyondLastLine ? 0 : 1];

	// :382-385 — SCI_SETFONTQUALITY when _doSmoothFont. Phase 54 correction of
	// the Phase-7 note: the vendored Cocoa frontend honors it — the message
	// sets vs.extraFontFlag (Editor.cxx:7124) and ScintillaCocoa's SyncPaint/
	// PaintMargin feed that flag into CGContextSetAllowsFontSmoothing
	// (ScintillaCocoa.mm:1879-1884/1910-1915). Factory default is off, so the
	// startup sequence only sends it when the config carries it, exactly like
	// the reference.
	if (svp._doSmoothFont)
		[self execute:SCI_SETFONTQUALITY withW:SC_EFF_QUALITY_LCD_OPTIMIZED];

	// :387 — border edge (WS_EX_CLIENTEDGE → NSScrollView bezel)
	[self setBorderEdge:svp._showBorderEdge];

	// :391-392 — highlight current line even when unfocused
	[self execute:SCI_SETCARETLINEVISIBLEALWAYS withW:1];

	// :394-395 — word wrap
	[self wrap:svp._doWrap];

	// :397 — NPPM_INTERNAL_EDGEMULTISETSIZE (NppBigSwitch.cpp:3891), now that the
	// ScintillaPrimaryView chapter can carry edge columns (Phase 52): the same
	// body the message runs, so a config.xml with edge columns shows them at
	// startup. With the factory (or empty) list it is still CLEARALL + EDGE_NONE.
	[self applyEdgeMultiSetSize];

	// :399-405 — show EOL / whitespace+tab / wrapped-line symbol
	[self showEOL:svp._eolShow];
	[self showWSAndTab:svp._whiteSpaceShow];
	[self showWrapSymbol:svp._wrapSymbolShow];

	// :408-409 — global styles (element colours etc.)
	[self performGlobalStyles];

	// :411-413 — zoom (zoom2/zoomSync belong to the second view, Phase 10)
	[self execute:SCI_SETZOOM withW:svp._zoom];

	// :417-418 — NPPM_INTERNAL_SETMULTISELECTION (NppBigSwitch.cpp:2119)
	[self execute:SCI_SETMULTIPLESELECTION withW:svp._multiSelection ? 1 : 0];

	// :420-421 — backspace/delete operate on all multiple selections
	[self execute:SCI_SETADDITIONALSELECTIONTYPING withW:1];

	// :423-428 — virtual space
	int virtualSpaceOptions = SCVS_RECTANGULARSELECTION;
	if (svp._virtualSpace)
		virtualSpaceOptions |= SCVS_USERACCESSIBLE | SCVS_NOWRAPLINESTART;

	[self execute:SCI_SETVIRTUALSPACEOPTIONS withW:virtualSpaceOptions];

	// :430-435 — paste into each multi-selection + autocompletion in each
	[self execute:SCI_SETMULTIPASTE withW:SC_MULTIPASTE_EACH];
	[self execute:SCI_AUTOCSETMULTI withW:SC_MULTIAUTOC_EACH];

	// :437-438 — stream selection → column (block) selection with Alt/Option
	[self execute:SCI_SETMOUSESELECTIONRECTANGULARSWITCH withW:1];

	// :442-443 — let Scintilla handle fold show/change (SCN_MARGINCLICK-free
	// folding on click)
	[self execute:SCI_SETAUTOMATICFOLD withW:SC_AUTOMATICFOLD_SHOW | SC_AUTOMATICFOLD_CHANGE];

	// :445-448 — editor edge padding (Preferences "Left and right padding")
	[self execute:SCI_SETMARGINLEFT withW:0 withL:svp._paddingLeft];
	[self execute:SCI_SETMARGINRIGHT withW:0 withL:svp._paddingRight];

	// :450-452 — improvement of switching into wrapped long line documents
	[self execute:SCI_STYLESETCHECKMONOSPACED withW:STYLE_DEFAULT withL:1];

	// :454-455 — restore the previous selection for each undo/redo op
	[self execute:SCI_SETUNDOSELECTIONHISTORY
			withW:SC_UNDO_SELECTION_HISTORY_ENABLED | SC_UNDO_SELECTION_HISTORY_SCROLL];

	// NPPM-adjacent (ScintillaEditView.cpp:684 WM_CHAR): the C0-input filter
	// reads svp._npcNoInputC0 live on Windows; the port's filter lives on the
	// content view (NppEditorContentView), so the value is pushed here at
	// startup and by the Editing 2 page on every change — same effective
	// state (documented adaptation). Same for the right-click policy
	// (ScintillaEditView.cpp:844 WM_RBUTTONDOWN, Phase 54).
	self.noInputC0 = svp._npcNoInputC0 ? YES : NO;
	self.rightClickKeepsSelection = svp._rightClickKeepsSelection ? YES : NO;
}

// Windows ScintillaEditView::defineDocType head (ScintillaEditView.cpp:
// 1753-1760) — the STYLE_DEFAULT override (transparency forced to ALL) +
// SCI_STYLECLEARALL. The boot path (applyScintillaViewParams, before any
// buffer is attached) and defineDocType both run it, exactly like the
// Windows boot defineDocType call (Notepad_plus.cpp:372-373).
- (void)applyGlobalStylesHead
{
	const NppStyleArray& stylers = nppGlobalStylerArray();

	const NppStyle* pStyle = stylers.findByID(STYLE_DEFAULT);
	if (pStyle)
	{
		NppStyle defaultStyle = *pStyle;
		defaultStyle._colorStyle = COLORSTYLE_ALL; //override transparency (Windows defineDocType:1757)
		[self setStyle:defaultStyle];
	}

	[self execute:SCI_STYLECLEARALL];
}

// Windows ScintillaEditView::defineDocType tail (ScintillaEditView.cpp:
// 2158-2178, "All the global styles should put here") — the four widget
// styles re-applied after every per-language install so the lexer styles
// never override them.
- (void)applyGlobalStylesTail
{
	const NppStyleArray& stylers = nppGlobalStylerArray();

	for (const int styleID : { STYLE_INDENTGUIDE, STYLE_BRACELIGHT, STYLE_BRACEBAD })
	{
		const NppStyle* pStyle = stylers.findByID(styleID);
		if (pStyle)
		{
			[self setStyle:*pStyle];
		}
	}

	const NppStyle* pStyle = stylers.findByID(STYLE_LINENUMBER);
	if (pStyle)
	{
		[self setSpecialStyle:*pStyle];
	}
}

// The boot-time global styles (the head + tail of defineDocType — the
// per-language middle needs a buffer, the boot sequence runs this before
// attachDefaultDoc; the full defineDocType then runs on every attach).
- (void)applyGlobalEditorStyles
{
	[self applyGlobalStylesHead];
	[self applyGlobalStylesTail];
}

#pragma mark - Buffer association (Phase 9)

// ScintillaEditView.h:649-651 — verbatim accessors.
- (BufferID)getCurrentBufferID
{
	return _currentBufferID;
}

- (Buffer *)getCurrentBuffer
{
	return _currentBuffer;
}

- (void)setCurrentBuffer:(Buffer *)buf2set
{
	_currentBuffer = buf2set;
}

// The C++ seam adapter (see NppEditorViewEngine above).
- (ScintillaEditView *)nppEngine
{
	if (!_engine)
		_engine = std::make_unique<NppEditorViewEngine>(self);
	return _engine.get();
}

// ScintillaEditView::attachDefaultDoc (ScintillaEditView.cpp:2194) — verbatim.
- (BufferID)attachDefaultDoc
{
	// get the doc pointer attached (by default) on the view Scintilla
	Document doc = (Document)[self execute:SCI_GETDOCPOINTER withW:0 withL:0];
	[self execute:SCI_ADDREFDOCUMENT withW:0 withL:(sptr_t)doc];
	BufferID id = MainFileManager.bufferFromDocument(doc, _isMainEditZone);
	Buffer *buf = MainFileManager.getBufferByID(id);

	MainFileManager.addBufferReference(id, [self nppEngine]);	//add a reference. Notepad only shows the buffer in tabbar

	_currentBufferID = id;
	_currentBuffer = buf;
	[self bufferUpdated:buf mask:BufferChangeMask];	//make sure everything is in sync with the buffer, since no reference exists

	return id;
}

// ScintillaEditView::bufferUpdated (ScintillaEditView.cpp:2456) — verbatim
// structure; the defineDocType call maps to the full Phase-36 port below.
- (void)bufferUpdated:(Buffer *)buffer mask:(int)mask
{
	//actually only care about language and lexing etc
	if (buffer == _currentBuffer)
	{
		if (mask & BufferChangeLanguage)
		{
			[self defineDocType:buffer->getLangType()];
			[self foldAll:YES];	// foldAll(fold_expand)
		}

		if (mask & BufferChangeLexing)
		{
			if (buffer->getNeedsLexing())
			{
				[self restyleBuffer];	//sets to false, this will apply to any other view as well
			}	//else nothing, otherwise infinite loop
		}

		if (mask & BufferChangeFormat)
		{
			[self execute:SCI_SETEOLMODE withW:(uptr_t)_currentBuffer->getEolFormat()];
		}

		if (mask & BufferChangeReadonly)
		{
			[self execute:SCI_SETREADONLY withW:(uptr_t)_currentBuffer->isReadOnly()];
		}

		if (mask & BufferChangeUnicode)
		{
			// Windows: uni8Bit → CP_ACP (or the view's CJK _codepage when
			// isCJK()), any unicode mode → SC_CP_UTF8. The macOS system
			// codepage is UTF-8 (nppIsCurrentSystemCodepageUTF8 — the same
			// adaptation that greys IDM_FORMAT_ANSI), so the CP_ACP branch
			// resolves to SC_CP_UTF8 too: buffer bytes in uni8Bit ARE UTF-8,
			// and the clipboard/codepage conversions must treat them as such.
			// (Scintilla's raw code page 0 would run the copy/paste
			// conversion as Latin-1 and double-encode non-ASCII — the CONV2
			// uni8Bit clipboard round trip proves it.) The CJK branch needs
			// NativeLangSpeaker (Phase 61 — seam default non-CJK).
			[self execute:SCI_SETCODEPAGE withW:(uptr_t)SC_CP_UTF8];
		}
	}
}

// ScintillaEditView::restyleBuffer (ScintillaEditView.cpp:2317) — verbatim.
- (void)restyleBuffer
{
	[self execute:SCI_CLEARDOCUMENTSTYLE];
	[self execute:SCI_COLOURISE withW:0 withL:-1];
	_currentBuffer->setNeedsLexing(false);
}

// ScintillaEditView::foldAll (ScintillaEditView.cpp:2706) — verbatim.
- (void)foldAll:(BOOL)expand
{
	[self execute:SCI_FOLDALL
			withW:(uptr_t)((expand ? SC_FOLDACTION_EXPAND : SC_FOLDACTION_CONTRACT) | SC_FOLDACTION_CONTRACT_EVERY_LEVEL)
			withL:0];

	if (expand)
	{
		[self hideMarkedLines:0 toEndOfDoc:YES];
		[self execute:SCI_SCROLLCARET];
	}
}

// ScintillaEditView::fold (ScintillaEditView.cpp:2654) — verbatim.
// shouldBeNotified's SCN_FOLDINGSTATECHANGED WM_NOTIFY feeds the document
// map (Notepad_plus::notify :666-687 — the Phase-50 fold sync below), so the
// flag is threaded exactly like the reference's third argument.
- (void)fold:(size_t)line mode:(bool)mode notify:(BOOL)shouldBeNotified
{
	auto endStyled = [self execute:SCI_GETENDSTYLED];
	auto len = [self execute:SCI_GETTEXTLENGTH];

	if (endStyled < len)
		[self execute:SCI_COLOURISE withW:0 withL:-1];

	// (Windows comment: the COLOURISE guard matters for programmatic fold
	// restore on session load — first load per document only.)

	intptr_t headerLine;
	auto level = [self execute:SCI_GETFOLDLEVEL withW:(uptr_t)line];

	if (level & SC_FOLDLEVELHEADERFLAG)
		headerLine = (intptr_t)line;
	else
	{
		headerLine = [self execute:SCI_GETFOLDPARENT withW:(uptr_t)line];
		if (headerLine == -1)
			return;
	}

	if ([self isFolded:(size_t)headerLine] != (BOOL)mode)
	{
		[self execute:SCI_TOGGLEFOLD withW:(uptr_t)headerLine];

		if (shouldBeNotified)
		{
			// ScintillaEditView.cpp:2693-2702 — the synthetic WM_NOTIFY:
			//
			//	SCNotification scnN{};
			//	scnN.nmhdr.code      = SCN_FOLDINGSTATECHANGED;
			//	scnN.nmhdr.hwndFrom  = _hSelf;
			//	scnN.nmhdr.idFrom    = 0;
			//	scnN.line            = headerLine;
			//	scnN.foldLevelNow    = isFolded(headerLine) ? 1 : 0;
			//	SendMessage(_hParent, WM_NOTIFY, 0, &scnN);
			//
			// Notepad_plus::notify's SCN_FOLDINGSTATECHANGED case
			// (NppNotification.cpp:666-687) reads only nmhdr.hwndFrom (it must
			// be one of the two real edit views) and line — foldLevelNow is
			// never read, the case re-queries isFolded() instead. So the port
			// carries the header line under "line" (the app layer's real SCN_*
			// feed has no such key, because no other notification it consumes
			// uses the field) and lets the observer resolve the sender from the
			// notification's object, which is this view.
			[NSNotificationCenter.defaultCenter postNotificationName:kNppEditorNotificationName
			                                                  object:self
			                                                userInfo:@{ @"code" : @(SCN_FOLDINGSTATECHANGED),
			                                                         @"line" : @(headerLine) }];
		}
	}
}

// ScintillaEditView.h:623 isFolded — inline, verbatim.
- (BOOL)isFolded:(size_t)line
{
	return ([self execute:SCI_GETFOLDEXPANDED withW:(uptr_t)line] != 0);
}

// ScintillaEditView.cpp:2509 isFoldIndentationBased — verbatim.
static BOOL nppIsFoldIndentationBased(ScintillaEditView *exec)
{
	const intptr_t lexer = exec->execute(SCI_GETLEXER, 0, 0);
	// search IndentAmount in scintilla\lexers folder
	return lexer == SCLEX_PYTHON
		|| lexer == SCLEX_COFFEESCRIPT
		|| lexer == SCLEX_HASKELL
		|| lexer == SCLEX_NIMROD
		|| lexer == SCLEX_VB
		|| lexer == SCLEX_YAML;
}

// ScintillaEditView.cpp:2541 foldIndentationBasedLevel — verbatim. The
// WM_SETREDRAW batching maps to Cocoa's needsDisplay (documented Tier-3).
static void nppFoldIndentationBasedLevel(ScintillaEditView *exec, NppEditorView *view, int level2Collapse, bool mode)
{
	// FoldLevelStack (ScintillaEditView.cpp:2524) — verbatim.
	static constexpr int MAX_FOLD_COLLAPSE_LEVEL = 8; // ScintillaEditView.cpp:62
	struct FoldLevelStack {
		int levelCount = 0;
		intptr_t levelStack[MAX_FOLD_COLLAPSE_LEVEL]{};
		void push(intptr_t level) {
			while (levelCount != 0 && level <= levelStack[levelCount - 1])
				--levelCount;
			levelStack[levelCount++] = level;
		}
	};

	FoldLevelStack levelStack;
	++level2Collapse; // 1-based level number

	const intptr_t maxLine = exec->execute(SCI_GETLINECOUNT, 0, 0);
	intptr_t line = 0;

	while (line < maxLine)
	{
		intptr_t level = exec->execute(SCI_GETFOLDLEVEL, (uptr_t)line, 0);
		if (level & SC_FOLDLEVELHEADERFLAG)
		{
			level &= SC_FOLDLEVELNUMBERMASK;
			levelStack.push(level);
			if (level2Collapse == levelStack.levelCount)
			{
				if ([view isFolded:(size_t)line] != (BOOL)mode)
					[view fold:(size_t)line mode:mode notify:NO];
				// skip all children lines, required to avoid buffer overrun.
				line = exec->execute(SCI_GETLASTCHILD, (uptr_t)line, -1);
			}
		}
		++line;
	}

	if (mode == fold_expand)
		[view hideMarkedLines:0 toEndOfDoc:YES];
}

// ScintillaEditView.cpp:2587 foldLevel — verbatim (WM_SETREDRAW batching →
// needsDisplay, documented Tier-3).
- (void)foldLevel:(int)level2Collapse expand:(BOOL)mode
{
	static constexpr int MAX_FOLD_LINES_MORE_THAN = 99; // ScintillaEditView.cpp:63

	if (nppIsFoldIndentationBased([self nppEngine]))
	{
		nppFoldIndentationBasedLevel([self nppEngine], self, level2Collapse, mode);
		return;
	}

	intptr_t maxLine = [self execute:SCI_GETLINECOUNT];

	if (maxLine > MAX_FOLD_LINES_MORE_THAN)
		; // Windows WM_SETREDRAW FALSE — Cocoa coalesces invalidation itself.

	for (int line = 0; line < maxLine; ++line)
	{
		intptr_t level = [self execute:SCI_GETFOLDLEVEL withW:(uptr_t)line];
		if (level & SC_FOLDLEVELHEADERFLAG)
		{
			level -= SC_FOLDLEVELBASE;
			if (level2Collapse == (level & SC_FOLDLEVELNUMBERMASK))
				if ([self isFolded:(size_t)line] != (BOOL)mode)
					[self fold:(size_t)line mode:mode notify:NO];
		}
	}

	if (maxLine > MAX_FOLD_LINES_MORE_THAN)
	{
		[self execute:SCI_SCROLLCARET];
		self.scrollView.documentView.needsDisplay = YES; // Windows InvalidateRect
	}

	if (mode == fold_expand)
		[self hideMarkedLines:0 toEndOfDoc:YES];
}

// ScintillaEditView.cpp:2628 foldCurrentPos — verbatim.
- (void)foldCurrentPos:(BOOL)mode
{
	auto currentLine = [self getCurrentLineNumber];
	[self fold:(size_t)currentLine mode:mode notify:NO];
}

// ScintillaEditView.cpp:2634 isCurrentLineFolded — verbatim.
- (BOOL)isCurrentLineFolded
{
	auto currentLine = [self getCurrentLineNumber];
	return [self isFolded:(size_t)currentLine];
}

// ---------------------------------------------------------------------------
// Margin clicks (Phase 33) — the fold-margin half of the SCN_MARGINCLICK
// dispatch (NppNotification.cpp:150-177 → AppDelegate
// editorScintillaNotification:); the symbol-margin half (bookmark toggle /
// hide-lines re-show) lives in hidelineMarkerClicked: + the dispatcher's
// bookmarkToggle:.
// ---------------------------------------------------------------------------

// ScintillaEditView.cpp:3086 marginClick — verbatim.
- (void)marginClick:(intptr_t)position modifiers:(int)modifiers
{
	size_t lineClick = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)position];
	intptr_t levelClick = [self execute:SCI_GETFOLDLEVEL withW:(uptr_t)lineClick];
	if (levelClick & SC_FOLDLEVELHEADERFLAG)
	{
		if (modifiers & SCMOD_SHIFT)
		{
			// Ensure all children visible
			[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)lineClick withL:1];
			[self expand:&lineClick doExpand:true force:true visLevels:100 level:levelClick];
		}
		else if (modifiers & SCMOD_CTRL)
		{
			if ([self isFolded:lineClick])
			{
				// Contract this line and all children
				[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)lineClick withL:0];
				[self expand:&lineClick doExpand:false force:true visLevels:0 level:levelClick];
			}
			else
			{
				// Expand this line and all children
				[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)lineClick withL:1];
				[self expand:&lineClick doExpand:true force:true visLevels:100 level:levelClick];
			}
		}
		else
		{
			// Toggle this line
			bool mode = [self isFolded:lineClick];
			[self fold:lineClick mode:!mode notify:YES];

			if (!mode == fold_expand) // after toggling
				[self hideMarkedLines:lineClick toEndOfDoc:YES];
		}
	}
}

// ScintillaEditView.cpp:3125 expand — verbatim (the reference's size_t&
// line parameter becomes the `line` pointer; the recursive calls keep the
// level = -1 default).
- (void)expand:(size_t *)line doExpand:(bool)doExpand force:(bool)force
	 visLevels:(intptr_t)visLevels level:(intptr_t)level
{
	size_t lineMaxSubord = (size_t)[self execute:SCI_GETLASTCHILD withW:(uptr_t)*line
			withL:level & SC_FOLDLEVELNUMBERMASK];
	++*line;
	while (*line <= lineMaxSubord)
	{
		if (force)
		{
			[self execute:((visLevels > 0) ? SCI_SHOWLINES : SCI_HIDELINES)
					withW:(uptr_t)*line withL:(sptr_t)*line];
		}
		else
		{
			if (doExpand)
				[self execute:SCI_SHOWLINES withW:(uptr_t)*line withL:(sptr_t)*line];
		}

		intptr_t levelLine = level;
		if (levelLine == -1)
			levelLine = [self execute:SCI_GETFOLDLEVEL withW:(uptr_t)*line];

		if (levelLine & SC_FOLDLEVELHEADERFLAG)
		{
			if (force)
			{
				if (visLevels > 1)
					[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)*line withL:1];
				else
					[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)*line withL:0];
				[self expand:line doExpand:doExpand force:force visLevels:visLevels - 1 level:-1];
			}
			else
			{
				if (doExpand)
				{
					if (![self isFolded:*line])
						[self execute:SCI_SETFOLDEXPANDED withW:(uptr_t)*line withL:1];

					[self expand:line doExpand:true force:force visLevels:visLevels - 1 level:-1];
				}
				else
					[self expand:line doExpand:false force:force visLevels:visLevels - 1 level:-1];
			}
		}
		else
			++*line;
	}

	if (doExpand)
		[self hideMarkedLines:0 toEndOfDoc:YES];
}

// ---------------------------------------------------------------------------
// Hide Lines (Phase 13) — ScintillaEditView.cpp:4130-4420 ported verbatim;
// MARK_HIDELINESBEGIN/END (19/18) and the marker bitmaps landed in Phase 9.
// ---------------------------------------------------------------------------

// ScintillaEditView.cpp:4130 hideLines — verbatim (the removeMarker lambda
// + merge walk).
- (void)hideLines
{
	size_t startLine = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)[self execute:SCI_GETSELECTIONSTART]];
	size_t endLine = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)[self execute:SCI_GETSELECTIONEND]];

	// perform range check: cannot hide very first and very last lines
	size_t nbLines = (size_t)[self execute:SCI_GETLINECOUNT];
	if (nbLines < 3)
		return;	//cannot possibly hide anything

	if (!startLine)
		++startLine;

	if (endLine == (nbLines-1))
		--endLine;

	if (startLine > endLine)
		return;	//tried to hide line at edge

	int scope = 0;
	bool recentMarkerWasOpen = false;

	// Windows captures `this` in the removeMarker lambda; the ObjC++ method
	// captures `self` (the same object identity the lambda's execute: calls
	// dispatch on).
	auto removeMarker = [self, &scope, &recentMarkerWasOpen](size_t line, int markerMask)
	{
		auto state = (int)([self execute:SCI_MARKERGET withW:(uptr_t)line] & markerMask);
		bool closePresent = (state & (1 << MARK_HIDELINESEND)) != 0;
		bool openPresent = (state & (1 << MARK_HIDELINESBEGIN)) != 0;

		if (closePresent)
		{
			[self execute:SCI_MARKERDELETE withW:(uptr_t)line withL:MARK_HIDELINESEND];
			recentMarkerWasOpen = false;
			--scope;
		}

		if (openPresent)
		{
			[self execute:SCI_MARKERDELETE withW:(uptr_t)line withL:MARK_HIDELINESBEGIN];
			recentMarkerWasOpen = true;
			++scope;
		}
	};

	size_t startMarker = startLine - 1;
	size_t endMarker = endLine + 1;

	// Previous markers must be removed in the selected region:
	removeMarker(startMarker, 1 << MARK_HIDELINESBEGIN);

	for (size_t i = startLine; i <= endLine; ++i)
		removeMarker(i, (1 << MARK_HIDELINESBEGIN) | (1 << MARK_HIDELINESEND));

	removeMarker(endMarker, 1 << MARK_HIDELINESEND);

	// When hiding lines just below/above other hidden lines, merge them
	// into one hidden section:
	if (scope == 0 && recentMarkerWasOpen)
	{
		while (scope == 0 && static_cast<intptr_t>(startMarker) >= 0)
			removeMarker(--startMarker, 1 << MARK_HIDELINESBEGIN);

		while (scope != 0 && endMarker < nbLines)
			removeMarker(++endMarker, 1 << MARK_HIDELINESEND);
	}
	else
	{
		while (scope < 0 && static_cast<intptr_t>(startMarker) >= 0)
			removeMarker(--startMarker, 1 << MARK_HIDELINESBEGIN);

		while (scope > 0 && endMarker < nbLines)
			removeMarker(++endMarker, 1 << MARK_HIDELINESEND);
	}

	[self execute:SCI_MARKERADD withW:(uptr_t)startMarker withL:MARK_HIDELINESBEGIN];
	[self execute:SCI_MARKERADD withW:(uptr_t)endMarker withL:MARK_HIDELINESEND];

	_currentBuffer->setHideLineChanged(true, startMarker);
}

// ScintillaEditView.cpp:4221 hidelineMarkerClicked — verbatim.
- (BOOL)hidelineMarkerClicked:(intptr_t)lineNumber
{
	auto state = [self execute:SCI_MARKERGET withW:(uptr_t)lineNumber];
	bool openPresent = (state & (1 << MARK_HIDELINESBEGIN)) != 0;
	bool closePresent = (state & (1 << MARK_HIDELINESEND)) != 0;

	if (!openPresent && !closePresent)
		return false;

	// Special function on buffer. First call show with location of opening
	// marker. Then remove the marker manually
	if (openPresent)
	{
		closePresent = false; // when there are two overlapping markers, always open the lower section
		_currentBuffer->setHideLineChanged(false, (size_t)lineNumber);
	}

	if (closePresent)
	{
		openPresent = false;
		intptr_t i = lineNumber - 1;
		for (; i >= 0 && !openPresent; i--)
		{
			state = [self execute:SCI_MARKERGET withW:(uptr_t)i];
			openPresent = (state & (1 << MARK_HIDELINESBEGIN)) != 0;
		}

		if (openPresent)
		{
			_currentBuffer->setHideLineChanged(false, (size_t)(i + 1));
		}
		else // problem -> only close but no open: let's remove the erroneous close marker
		{
			[self execute:SCI_MARKERDELETE withW:(uptr_t)lineNumber withL:MARK_HIDELINESEND];
		}
	}

	return true;
}

// ScintillaEditView.cpp:4236 hideMarkedLines — verbatim.
- (void)hideMarkedLines:(size_t)searchStart toEndOfDoc:(BOOL)toEndOfDoc
{
	size_t maxLines = (size_t)[self execute:SCI_GETLINECOUNT];

	auto startHiding = searchStart;
	bool isInSection = false;

	for (auto i = searchStart; i < maxLines; ++i)
	{
		auto state = (int)[self execute:SCI_MARKERGET withW:(uptr_t)i];
		if (((state & (1 << MARK_HIDELINESEND)) != 0))
		{
			if (isInSection)
			{
				[self execute:SCI_HIDELINES withW:(uptr_t)startHiding withL:(sptr_t)(i-1)];
				if (!toEndOfDoc)
					return;	//done, only single section requested
			}	//otherwise keep going
			isInSection = false;
		}

		if ((state & (1 << MARK_HIDELINESBEGIN)) != 0)
		{
			isInSection = true;
			startHiding = i+1;
		}
	}
}

// ScintillaEditView.cpp:4333 showHiddenLines — verbatim.
- (void)showHiddenLines:(size_t)searchStart toEndOfDoc:(BOOL)toEndOfDoc doDelete:(BOOL)doDelete
{
	size_t maxLines = (size_t)[self execute:SCI_GETLINECOUNT];

	auto startShowing = searchStart;
	bool isInSection = false;
	for (auto i = searchStart; i < maxLines; ++i)
	{
		auto state = (int)[self execute:SCI_MARKERGET withW:(uptr_t)i];
		if ((state & (1 << MARK_HIDELINESBEGIN)) != 0 && !isInSection)
		{
			isInSection = true;
			if (doDelete)
				[self execute:SCI_MARKERDELETE withW:(uptr_t)i withL:MARK_HIDELINESBEGIN];
			else
				startShowing = i + 1;
		}
		else if ((state & (1 << MARK_HIDELINESEND)) != 0)
		{
			if (doDelete)
			{
				[self execute:SCI_MARKERDELETE withW:(uptr_t)i withL:MARK_HIDELINESEND];
				if (!toEndOfDoc)
					return;	//done, only single section requested
				isInSection = false;
			}
			else if (isInSection)
			{
				if (startShowing >= i)
				{	//because of fold skipping, we passed the close tag.
					if (!toEndOfDoc)
						return;
					else
					{
						isInSection = false; // assume we passed the close tag
						continue;
					}
				}

				[self execute:SCI_SHOWLINES withW:(uptr_t)startShowing withL:(sptr_t)(i-1)];

				if (!toEndOfDoc)
					return;	//done, only single section requested
				isInSection = false;
			}
		}

		auto levelLine = [self execute:SCI_GETFOLDLEVEL withW:(uptr_t)i];
		if (levelLine & SC_FOLDLEVELHEADERFLAG)
		{	//fold section. Don't show lines if fold is closed
			if (isInSection && ![self isFolded:(size_t)i])
				[self execute:SCI_SHOWLINES withW:(uptr_t)startShowing withL:(sptr_t)i];
		}
	}
}

// ScintillaEditView.cpp:4249 notifyHidelineMarkers — verbatim.
- (void)notifyHidelineMarkers:(Buffer *)buf isHide:(BOOL)isHide location:(size_t)location del:(BOOL)del
{
	if (buf != _currentBuffer)	//if not visible buffer, don't do anything
		return;

	if (isHide)
		[self hideMarkedLines:location toEndOfDoc:NO];
	else
		[self showHiddenLines:location toEndOfDoc:NO doDelete:(BOOL)del];
}

// ScintillaEditView.cpp:4404 restoreHiddenLines — verbatim.
- (void)restoreHiddenLines
{
	int line = 0;

	while (line != -1)
	{
		int lineBegin = (int)[self execute:SCI_MARKERNEXT withW:(uptr_t)line withL:(1 << MARK_HIDELINESBEGIN)];
		int lineEnd = (int)[self execute:SCI_MARKERNEXT withW:(uptr_t)line withL:(1 << MARK_HIDELINESEND)];

		if (lineBegin != -1 && lineEnd != -1 && lineBegin != lineEnd)
		{
			[self execute:SCI_HIDELINES withW:(uptr_t)(lineBegin + 1) withL:(sptr_t)(lineEnd - 1)];

			// Check if the end mark & the begin mark are on the same line
			lineBegin = (int)[self execute:SCI_MARKERNEXT withW:(uptr_t)lineEnd withL:(1 << MARK_HIDELINESBEGIN)];
			lineEnd = (int)[self execute:SCI_MARKERNEXT withW:(uptr_t)lineEnd withL:(1 << MARK_HIDELINESEND)];

			line = lineEnd + ((lineBegin == lineEnd) ? 0 : 1);
		}
		else if (lineBegin != -1 && lineEnd != -1 && lineBegin == lineEnd)
		{	// The end mark & the begin mark are on the same line
			lineEnd = (int)[self execute:SCI_MARKERNEXT withW:(uptr_t)(line + 1) withL:(1 << MARK_HIDELINESEND)];

			if (lineEnd != -1)
				[self execute:SCI_HIDELINES withW:(uptr_t)(lineBegin + 1) withL:(sptr_t)(lineEnd - 1)];

			line = lineEnd;
		}
		else // one of (or both) lineBegin & lineEnd cannot be found - let's get out here
			line = -1;
	}
}

// ScintillaEditView.cpp:4536 isTextDirectionRTL — Windows reads the
// WS_EX_LAYOUTRTL extended window style. The vendored Cocoa Scintilla
// frontend has no window-mirror style and no SCI_SETLAYOUTRTL, so the port
// tracks the direction in an ivar (the state the caret-key swap acts on)
// and documents the visual mirror as a platform delta (PLATFORM_MAPPING).
- (BOOL)isTextDirectionRTL
{
	return _isTextDirectionRTL;
}

// ScintillaEditView.cpp:4542 changeTextDirection — the caret-movement
// command-key swap runs verbatim (pure Scintilla, honoured by the Cocoa
// frontend key map, so RTL navigation direction is 1:1). The WS_EX_LAYOUTRTL
// window-mirror flip has no Cocoa frontend equivalent (no RTL text drawing),
// a documented visual delta; the DirectWrite-incompatibility guard is a
// Windows-only branch (no Cocoa text engine counterpart), so it is skipped.
- (void)changeTextDirection:(BOOL)isRTL
{
	if ([self isTextDirectionRTL] == (BOOL)isRTL)
		return;

	_isTextDirectionRTL = isRTL ? YES : NO;

	if (isRTL)
	{
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT withL:SCI_CHARLEFT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + (SCMOD_SHIFT << 16) withL:SCI_CHARLEFTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + ((SCMOD_SHIFT + SCMOD_ALT) << 16) withL:SCI_CHARLEFTRECTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + (SCMOD_CTRL << 16) withL:SCI_WORDLEFT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + ((SCMOD_SHIFT + SCMOD_CTRL) << 16) withL:SCI_WORDLEFTEXTEND];

		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT withL:SCI_CHARRIGHT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + (SCMOD_SHIFT << 16) withL:SCI_CHARRIGHTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + ((SCMOD_SHIFT + SCMOD_ALT) << 16) withL:SCI_CHARRIGHTRECTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + (SCMOD_CTRL << 16) withL:SCI_WORDRIGHT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + ((SCMOD_SHIFT + SCMOD_CTRL) << 16) withL:SCI_WORDRIGHTEXTEND];
	}
	else
	{
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT withL:SCI_CHARRIGHT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + (SCMOD_SHIFT << 16) withL:SCI_CHARRIGHTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + ((SCMOD_SHIFT + SCMOD_ALT) << 16) withL:SCI_CHARRIGHTRECTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + (SCMOD_CTRL << 16) withL:SCI_WORDRIGHT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_RIGHT + ((SCMOD_SHIFT + SCMOD_CTRL) << 16) withL:SCI_WORDRIGHTEXTEND];

		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT withL:SCI_CHARLEFT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + (SCMOD_SHIFT << 16) withL:SCI_CHARLEFTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + ((SCMOD_SHIFT + SCMOD_ALT) << 16) withL:SCI_CHARLEFTRECTEXTEND];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + (SCMOD_CTRL << 16) withL:SCI_WORDLEFT];
		[self execute:SCI_ASSIGNCMDKEY withW:SCK_LEFT + ((SCMOD_SHIFT + SCMOD_CTRL) << 16) withL:SCI_WORDLEFTEXTEND];
	}

	// ScintillaEditView.cpp:4599-4600 — the direction is a per-buffer state
	// (the activateBuffer: tail re-applies it on every buffer switch, and
	// the session RTL attribute round-trips through it). The reference
	// calls getCurrentBuffer() unguarded; the null check covers the scratch
	// view (documented adaptation).
	Buffer *buf = [self getCurrentBuffer];
	if (buf)
		buf->setRTL(isRTL ? true : false);
}

// ---- Phase 36 — the full defineDocType port --------------------------------
// (ScintillaEditView.cpp:1753-2191 + the lexer-install helpers of
// ScintillaEditView.h/.cpp.)

// The LIST_* keyword-list mask moved to NppEditorView.h (Phase 37 — the
// finder's setSearchResultLexer path).

// SCI_SETPROPERTY(name, value) — the reference's
// execute(SCI_SETPROPERTY, (WPARAM)"name", (LPARAM)"value") idiom. The
// property names/values are ASCII (lexer settings), so UTF8String is exact.
- (void)setLexerProperty:(NSString*)name value:(NSString*)value
{
	[self execute:SCI_SETPROPERTY withW:(uptr_t)(uintptr_t)[name UTF8String]
		                    withL:(sptr_t)(uintptr_t)[value UTF8String]];
}

// ScintillaEditView.h:738 — inline setSpecialIndicator: the find/tag
// indicator foreground.
- (void)setSpecialIndicator:(const NppStyle&)styleToSet
{
	[self execute:SCI_INDICSETFORE withW:styleToSet._styleID withL:styleToSet._bgColor];
}

// ScintillaEditView::setLexerFromLangID (ScintillaEditView.cpp:2335) —
// verbatim: CreateLexer(_langNameInfoArray[langID]._lexerID) → SCI_SETILEXER.
// The port's name table (NppLangNames.h) carries the same _lexerID column.
- (BOOL)setLexerFromLangID:(LangType)langID
{
	if (langID >= L_EXTERNAL)
		return NO;

	const char* lexerNameID = nppLangNameInfoArray[langID]._lexerID;
	Scintilla::ILexer5* lexer = CreateLexer(lexerNameID);
	[self setReferenceProperty:SCI_SETILEXER parameter:0 value:lexer];
	return YES;
}

// ScintillaEditView::concatToBuildKeywordList (:3618) — verbatim: the
// styler-table keywords (empty while the makeStyle seam has no entry) plus
// the langs.model.xml table keywords of the same class.
static const char* concatToBuildKeywordList(std::string& kwl, LangType langType, int keywordIndex)
{
	kwl += " ";
	const char* defKwl_generic = NppParameters::getInstance().getWordList(langType, keywordIndex);
	kwl += defKwl_generic ? defKwl_generic : "";

	return kwl.c_str();
}

// ScintillaEditView::setKeywords (:1505) — verbatim.
- (void)setKeywords:(LangType)langType keywords:(const char*)keywords index:(int)index
{
	std::string wordList = (keywords) ? keywords : "";
	[self setStringProperty:SCI_SETKEYWORDS parameter:index
		value:@(concatToBuildKeywordList(wordList, langType, index))];
}

// ScintillaEditView::populateSubStyleKeywords (:1511) — verbatim, including
// the `& 0xFF` on the ALLOCATESUBSTYLES result (the reference's quirk).
- (void)populateSubStyleKeywords:(LangType)langType baseStyleID:(int)baseStyleID
	numSubStyles:(int)numSubStyles firstLangIndex:(int)firstLangIndex kwArray:(const char**)pKwArray
{
	int firstID = (int)([self execute:SCI_ALLOCATESUBSTYLES withW:baseStyleID
		                        withL:numSubStyles] & 0xFF);

	if (pKwArray && (firstID >= 0))
	{
		for (int i = 0; i < numSubStyles; i++)
		{
			int ss = firstLangIndex + i;
			int styleID = firstID + i;
			std::string userWords = pKwArray[ss] ? pKwArray[ss] : "";
			[self setStringProperty:SCI_SETIDENTIFIERS parameter:styleID
				value:@(concatToBuildKeywordList(userWords, langType, ss))];
		}
	}
}

// ScintillaEditView::makeStyle (:1583) — verbatim. The styler-table lookup
// runs through the nppGetLexerStylerByName seam (live since Phase 37: the
// LexerStylerArray parsed from the user stylers.xml) — a null styler is the
// reference's "styler not fed" path: no styles applied, pKwArray stays
// empty, keywords come from the langs table alone.
- (void)makeStyle:(LangType)langType keywordArray:(const char**)keywordArray
{
	const NppStyleArray* pStyler = nppGetLexerStylerByName(nppLangNameInfoArray[langType]._langName);
	if (pStyler)
	{
		for (const NppStyle& style : *pStyler)
		{
			[self setStyle:style];
			if (keywordArray)
			{
				if ((style._keywordClass != STYLE_NOT_USED) && (!style._keywords.empty()))
					keywordArray[style._keywordClass] = style._keywords.c_str();
			}
		}
	}
}

// ScintillaEditView::setLexer (:1527) — verbatim.
- (void)setLexer:(LangType)langType whichList:(int)whichList
{
	[self setLexer:langType whichList:whichList baseStyleID:STYLE_NOT_USED numSubStyles:0];
}

- (void)setLexer:(LangType)langType whichList:(int)whichList
	baseStyleID:(int)baseStyleID numSubStyles:(int)numSubStyles
{
	[self setLexerFromLangID:langType];

	const char* pKwArray[NB_LIST]{};

	[self makeStyle:langType keywordArray:pKwArray];

	if (whichList & LIST_0)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_INSTR] index:LANG_INDEX_INSTR];
	if (whichList & LIST_1)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_INSTR2] index:LANG_INDEX_INSTR2];
	if (whichList & LIST_2)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE] index:LANG_INDEX_TYPE];
	if (whichList & LIST_3)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE2] index:LANG_INDEX_TYPE2];
	if (whichList & LIST_4)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE3] index:LANG_INDEX_TYPE3];
	if (whichList & LIST_5)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE4] index:LANG_INDEX_TYPE4];
	if (whichList & LIST_6)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE5] index:LANG_INDEX_TYPE5];
	if (whichList & LIST_7)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE6] index:LANG_INDEX_TYPE6];
	if (whichList & LIST_8)
		[self setKeywords:langType keywords:pKwArray[LANG_INDEX_TYPE7] index:LANG_INDEX_TYPE7];

	if (baseStyleID != STYLE_NOT_USED)
		[self populateSubStyleKeywords:langType baseStyleID:baseStyleID numSubStyles:numSubStyles
			firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];
	[self setLexerProperty:@"fold.comment" value:@"1"];
}

// ScintillaEditView::setCppLexer (:1245) — verbatim. The cpp-family lexers
// (C/C++/Java/RC/C#/Flash/Swift/Go) share it; GOLANG flips on the backquoted
// strings, non-RC gets the doxygen word list (langs table L_CPP type2).
- (void)setCppLexer:(LangType)langType
{
	[self setLexerFromLangID:L_CPP];

	if (langType == L_GOLANG)
		[self setLexerProperty:@"lexer.cpp.backquoted.strings" value:@"1"];

	if (langType != L_RC)
	{
		const char* doxygenKeyWords = NppParameters::getInstance().getWordList(L_CPP, LANG_INDEX_TYPE2);
		if (doxygenKeyWords)
			[self setStringProperty:SCI_SETKEYWORDS parameter:2 value:@(doxygenKeyWords)];
	}

	const char* pKwArray[NB_LIST]{};
	[self makeStyle:langType keywordArray:pKwArray];

	std::string keywordListInstruction = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
	std::string keywordListType = pKwArray[LANG_INDEX_TYPE] ? pKwArray[LANG_INDEX_TYPE] : "";
	std::string keywordListGlobalclass = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";

	const char* cppInstrs = concatToBuildKeywordList(keywordListInstruction, langType, LANG_INDEX_INSTR);
	const char* cppTypes = concatToBuildKeywordList(keywordListType, langType, LANG_INDEX_TYPE);
	const char* cppGlobalclass = concatToBuildKeywordList(keywordListGlobalclass, langType, LANG_INDEX_INSTR2);

	[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(cppInstrs)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:1 value:@(cppTypes)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:3 value:@(cppGlobalclass)];

	[self populateSubStyleKeywords:langType baseStyleID:SCE_C_IDENTIFIER numSubStyles:8
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];

	[self setLexerProperty:@"fold.comment" value:@"1"];
	[self setLexerProperty:@"fold.cpp.comment.explicit" value:@"0"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];

	// Disable track preprocessor to avoid incorrect detection.
	// In the most of cases, the symbols are defined outside of file.
	[self setLexerProperty:@"lexer.cpp.track.preprocessor" value:@"0"];
}

// ScintillaEditView::setJsLexer (:1292) — verbatim. Since Phase 37 the
// parsed table carries the "javascript.js" LexerType (stylers.model.xml:984),
// so the factory "modern" branch is the live path; the retro-compatibility
// branch stays verbatim for user files that lack the entry (the reference's
// own upgrade path from pre-7.6 stylers.xml).
- (void)setJsLexer
{
	const char* doxygenKeyWords = NppParameters::getInstance().getWordList(L_CPP, LANG_INDEX_TYPE2);

	[self setLexerFromLangID:L_JAVASCRIPT];
	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_JAVASCRIPT keywordArray:pKwArray];

	if (doxygenKeyWords)
		[self setStringProperty:SCI_SETKEYWORDS parameter:2 value:@(doxygenKeyWords)];

	// The modern branch needs the "javascript.js" styler — live since
	// Phase 37 (the parsed table ships that LexerType in the model).
	const NppStyleArray* pNewStyler = nppGetLexerStylerByName(nppLangNameInfoArray[L_JAVASCRIPT]._langName);
	if (pNewStyler)
	{
		for (const NppStyle& style : *pNewStyler)
			[self setStyle:style];

		std::string keywordListInstruction = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
		std::string keywordListType = pKwArray[LANG_INDEX_TYPE] ? pKwArray[LANG_INDEX_TYPE] : "";
		std::string keywordListInstruction2 = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";

		const char* jsInstrs = concatToBuildKeywordList(keywordListInstruction, L_JAVASCRIPT, LANG_INDEX_INSTR);
		const char* jsTypes = concatToBuildKeywordList(keywordListType, L_JAVASCRIPT, LANG_INDEX_TYPE);
		const char* jsInstrs2 = concatToBuildKeywordList(keywordListInstruction2, L_JAVASCRIPT, LANG_INDEX_INSTR2);

		[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(jsInstrs)];
		[self setStringProperty:SCI_SETKEYWORDS parameter:1 value:@(jsTypes)];
		[self setStringProperty:SCI_SETKEYWORDS parameter:3 value:@(jsInstrs2)];

		[self populateSubStyleKeywords:L_JAVASCRIPT baseStyleID:SCE_C_IDENTIFIER numSubStyles:8
			firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];
	}
	else // New js styler is not available, we use the old styling for the sake of retro-compatibility
	{
		// The old-branch styler is "javascript" (the embedded one) — live
		// since Phase 37 too; the SCE_HJ_* → SCE_C_* style remap
		// (:1334-1359) runs over the parsed table.
		const NppStyleArray* pOldStyler =
			nppGetLexerStylerByName(nppLangNameInfoArray[L_JS_EMBEDDED]._langName);
		if (pOldStyler)
		{
			for (NppStyle style : *pOldStyler) //not by reference, but copy
			{
				int cppID = style._styleID;

				switch (style._styleID)
				{
					case SCE_HJ_DEFAULT: cppID = SCE_C_DEFAULT; break;
					case SCE_HJ_WORD: cppID = SCE_C_IDENTIFIER; break;
					case SCE_HJ_SYMBOLS: cppID = SCE_C_OPERATOR; break;
					case SCE_HJ_COMMENT: cppID = SCE_C_COMMENT; break;
					case SCE_HJ_COMMENTLINE: cppID = SCE_C_COMMENTLINE; break;
					case SCE_HJ_COMMENTDOC: cppID = SCE_C_COMMENTDOC; break;
					case SCE_HJ_NUMBER: cppID = SCE_C_NUMBER; break;
					case SCE_HJ_KEYWORD: cppID = SCE_C_WORD; break;
					case SCE_HJ_DOUBLESTRING: cppID = SCE_C_STRING; break;
					case SCE_HJ_SINGLESTRING: cppID = SCE_C_CHARACTER; break;
					case SCE_HJ_REGEX: cppID = SCE_C_REGEX; break;
				}
				style._styleID = cppID;
				[self setStyle:style];
			}
		}
		[self execute:SCI_STYLESETEOLFILLED withW:SCE_C_DEFAULT withL:1];
		[self execute:SCI_STYLESETEOLFILLED withW:SCE_C_COMMENTLINE withL:1];
		[self execute:SCI_STYLESETEOLFILLED withW:SCE_C_COMMENT withL:1];
		[self execute:SCI_STYLESETEOLFILLED withW:SCE_C_COMMENTDOC withL:1];

		[self makeStyle:L_JS_EMBEDDED keywordArray:pKwArray];

		std::string keywordListInstruction = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

		const char* jsEmbeddedInstrs = concatToBuildKeywordList(keywordListInstruction, L_JS_EMBEDDED, LANG_INDEX_INSTR);
		[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(jsEmbeddedInstrs)];
	}

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];

	[self setLexerProperty:@"fold.comment" value:@"1"];
	[self setLexerProperty:@"fold.cpp.comment.explicit" value:@"0"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];

	// Disable track preprocessor to avoid incorrect detection.
	// In the most of cases, the symbols are defined outside of file.
	[self setLexerProperty:@"lexer.cpp.track.preprocessor" value:@"0"];
	// The double set below is the reference's (:1381-1382) — the second wins.
	[self setLexerProperty:@"lexer.cpp.backquoted.strings" value:@"1"];
	[self setLexerProperty:@"lexer.cpp.backquoted.strings" value:@"2"];
}

// ScintillaEditView::setTclLexer (:1385) — verbatim, the 9 keyword lists
// (SCI_SETKEYWORDS order: 0/1/2/3 = KW/iTCL/KW/CMD as in the reference).
- (void)setTclLexer
{
	[self setLexerFromLangID:L_TCL];

	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_TCL keywordArray:pKwArray];

	std::string keywordList_TCL_KW = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
	std::string keywordList_TK_KW = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";
	std::string keywordList_iTCL_KW = pKwArray[LANG_INDEX_TYPE] ? pKwArray[LANG_INDEX_TYPE] : "";
	std::string keywordList_TK_CMD = pKwArray[LANG_INDEX_TYPE2] ? pKwArray[LANG_INDEX_TYPE2] : "";
	std::string keywordList_EXPAND = pKwArray[LANG_INDEX_TYPE3] ? pKwArray[LANG_INDEX_TYPE3] : "";
	std::string keywordList_USER1 = pKwArray[LANG_INDEX_TYPE4] ? pKwArray[LANG_INDEX_TYPE4] : "";
	std::string keywordList_USER2 = pKwArray[LANG_INDEX_TYPE5] ? pKwArray[LANG_INDEX_TYPE5] : "";
	std::string keywordList_USER3 = pKwArray[LANG_INDEX_TYPE6] ? pKwArray[LANG_INDEX_TYPE6] : "";
	std::string keywordList_USER4 = pKwArray[LANG_INDEX_TYPE7] ? pKwArray[LANG_INDEX_TYPE7] : "";

	const char* kw_TCL_KW = concatToBuildKeywordList(keywordList_TCL_KW, L_TCL, LANG_INDEX_INSTR);
	const char* kw_TK_KW = concatToBuildKeywordList(keywordList_TK_KW, L_TCL, LANG_INDEX_INSTR2);
	const char* kw_iTCL_KW = concatToBuildKeywordList(keywordList_iTCL_KW, L_TCL, LANG_INDEX_TYPE);
	const char* kw_TK_CMD = concatToBuildKeywordList(keywordList_TK_CMD, L_TCL, LANG_INDEX_TYPE2);
	const char* kw_EXPAND = concatToBuildKeywordList(keywordList_EXPAND, L_TCL, LANG_INDEX_TYPE3);
	const char* kw_USER1 = concatToBuildKeywordList(keywordList_USER1, L_TCL, LANG_INDEX_TYPE4);
	const char* kw_USER2 = concatToBuildKeywordList(keywordList_USER2, L_TCL, LANG_INDEX_TYPE5);
	const char* kw_USER3 = concatToBuildKeywordList(keywordList_USER3, L_TCL, LANG_INDEX_TYPE6);
	const char* kw_USER4 = concatToBuildKeywordList(keywordList_USER4, L_TCL, LANG_INDEX_TYPE7);

	[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(kw_TCL_KW)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:1 value:@(kw_iTCL_KW)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:2 value:@(kw_TK_KW)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:3 value:@(kw_TK_CMD)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:4 value:@(kw_EXPAND)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:5 value:@(kw_USER1)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:6 value:@(kw_USER2)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:7 value:@(kw_USER3)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:8 value:@(kw_USER4)];
}

// ScintillaEditView::setObjCLexer (:1434) — verbatim.
- (void)setObjCLexer:(LangType)langType
{
	[self setLexerFromLangID:L_OBJC];

	const char* pKwArray[NB_LIST]{};

	[self makeStyle:langType keywordArray:pKwArray];

	std::string objcInstr1Kwl = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
	const char* objcInstrs = concatToBuildKeywordList(objcInstr1Kwl, langType, LANG_INDEX_INSTR);

	std::string objcInstr2Kwl = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";
	const char* objCDirective = concatToBuildKeywordList(objcInstr2Kwl, langType, LANG_INDEX_INSTR2);

	std::string objcTypeKwl = pKwArray[LANG_INDEX_TYPE] ? pKwArray[LANG_INDEX_TYPE] : "";
	const char* objcTypes = concatToBuildKeywordList(objcTypeKwl, langType, LANG_INDEX_TYPE);

	std::string objcType2Kwl = pKwArray[LANG_INDEX_TYPE2] ? pKwArray[LANG_INDEX_TYPE2] : "";
	const char* objCQualifier = concatToBuildKeywordList(objcType2Kwl, langType, LANG_INDEX_TYPE2);

	const char* doxygenKeyWords = NppParameters::getInstance().getWordList(L_CPP, LANG_INDEX_TYPE2);

	[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(objcInstrs)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:1 value:@(objcTypes)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:2 value:@(doxygenKeyWords ? doxygenKeyWords : "")];
	[self setStringProperty:SCI_SETKEYWORDS parameter:3 value:@(objCDirective)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:4 value:@(objCQualifier)];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];

	[self setLexerProperty:@"fold.comment" value:@"1"];
	[self setLexerProperty:@"fold.cpp.comment.explicit" value:@"0"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];
}

// ScintillaEditView::setXmlLexer (:974) — verbatim. L_XML gets the
// DOCTYPE-keyword + attribute-substyle treatment; the hypertext family
// (HTML/PHP/ASP/JSP) chains the four embedded installers.
- (void)setXmlLexer:(LangType)type
{
	if (type == L_XML)
	{
		const char* pKwArray[NB_LIST]{};

		[self setLexerFromLangID:L_XML];
		[self makeStyle:type keywordArray:pKwArray];

		// DOCTYPE command keywords
		std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

		[self setStringProperty:SCI_SETKEYWORDS parameter:5
			value:@(concatToBuildKeywordList(keywordList, L_XML, LANG_INDEX_INSTR))];

		// the XML portion of the lexer only allows substyles for attributes, not for tags
		// (since it treats all tags the same), so allocate all 8 substyles to attributes
		[self populateSubStyleKeywords:type baseStyleID:SCE_H_ATTRIBUTE numSubStyles:8
			firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

		[self setLexerProperty:@"lexer.xml.allow.scripts" value:@"0"];
	}
	else if ((type == L_HTML) || (type == L_PHP) || (type == L_ASP) || (type == L_JSP))
	{
		[self setLexerFromLangID:L_HTML];

		[self setHTMLLexer];
		[self setEmbeddedJSLexer];
		[self setEmbeddedPhpLexer];
		[self setEmbeddedAspLexer];
	}
	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];
	[self setLexerProperty:@"fold.html" value:@"1"];
	// This allow to fold comment strem in php/javascript code
	[self setLexerProperty:@"fold.hypertext.comment" value:@"1"];
}

// ScintillaEditView::setHTMLLexer (:1009) — verbatim.
- (void)setHTMLLexer
{
	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_HTML keywordArray:pKwArray];

	// Tag keywords
	std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

	[self setStringProperty:SCI_SETKEYWORDS parameter:0
		value:@(concatToBuildKeywordList(keywordList, L_HTML, LANG_INDEX_INSTR))];

	// DOCTYPE command keywords
	std::string keywordList2 = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";

	[self setStringProperty:SCI_SETKEYWORDS parameter:5
		value:@(concatToBuildKeywordList(keywordList2, L_HTML, LANG_INDEX_INSTR2))];

	// HTML allows substyle lists for both tags and attributes, so allocate four of each
	[self populateSubStyleKeywords:L_HTML baseStyleID:SCE_H_TAG numSubStyles:4
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];
	[self populateSubStyleKeywords:L_HTML baseStyleID:SCE_H_ATTRIBUTE numSubStyles:4
		firstLangIndex:LANG_INDEX_SUBSTYLE5 kwArray:pKwArray];
}

// ScintillaEditView::setEmbeddedJSLexer (:1030) — verbatim.
- (void)setEmbeddedJSLexer
{
	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_JS_EMBEDDED keywordArray:pKwArray];

	std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

	[self setStringProperty:SCI_SETKEYWORDS parameter:1
		value:@(concatToBuildKeywordList(keywordList, L_JS_EMBEDDED, LANG_INDEX_INSTR))];
	[self populateSubStyleKeywords:L_JS_EMBEDDED baseStyleID:SCE_HJ_WORD numSubStyles:8
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HJ_DEFAULT withL:1];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HJ_COMMENT withL:1];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HJ_COMMENTDOC withL:1];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HJ_TEMPLATELITERAL withL:1];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HJA_TEMPLATELITERAL withL:1];
}

// ScintillaEditView::setJsonLexer (:1046) — verbatim.
- (void)setJsonLexer:(BOOL)isJson5
{
	[self setLexerFromLangID:isJson5 ? L_JSON5 : L_JSON];

	const char* pKwArray[NB_LIST]{};

	[self makeStyle:L_JSON keywordArray:pKwArray];

	std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
	std::string keywordList2 = pKwArray[LANG_INDEX_INSTR2] ? pKwArray[LANG_INDEX_INSTR2] : "";

	[self setStringProperty:SCI_SETKEYWORDS parameter:0
		value:@(concatToBuildKeywordList(keywordList, L_JSON, LANG_INDEX_INSTR))];
	[self setStringProperty:SCI_SETKEYWORDS parameter:1
		value:@(concatToBuildKeywordList(keywordList2, L_JSON, LANG_INDEX_INSTR2))];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];

	[self setLexerProperty:@"lexer.json.escape.sequence" value:@"1"];

	if (isJson5)
		[self setLexerProperty:@"lexer.json.allow.comments" value:@"1"];
}

// ScintillaEditView::setEmbeddedPhpLexer (:1069) — verbatim.
- (void)setEmbeddedPhpLexer
{
	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_PHP keywordArray:pKwArray];

	std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

	[self setStringProperty:SCI_SETKEYWORDS parameter:4
		value:@(concatToBuildKeywordList(keywordList, L_PHP, LANG_INDEX_INSTR))];
	[self populateSubStyleKeywords:L_PHP baseStyleID:SCE_HPHP_WORD numSubStyles:8
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HPHP_DEFAULT withL:1];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HPHP_COMMENT withL:1];
}

// ScintillaEditView::setEmbeddedAspLexer (:1083) — verbatim (the VB keyword
// class feeds SCI_SETKEYWORDS 2, the reference's own langType mix :1091).
- (void)setEmbeddedAspLexer
{
	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_ASP keywordArray:pKwArray];

	std::string keywordList = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";

	[self setLexerProperty:@"asp.default.language" value:@"2"];

	[self setStringProperty:SCI_SETKEYWORDS parameter:2
		value:@(concatToBuildKeywordList(keywordList, L_VB, LANG_INDEX_INSTR))];

	[self populateSubStyleKeywords:L_ASP baseStyleID:SCE_HB_WORD numSubStyles:8
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

	[self execute:SCI_STYLESETEOLFILLED withW:SCE_HBA_DEFAULT withL:1];
}

// ScintillaEditView::setUserLexer (:1099-1216) — Phase 39 real: install the
// "user" lexer, then feed it the UserLangContainer (global flags, prefix
// keywords, the setLexerMapper keyword lists, the quote-strip loop for the
// rest, forcePureLC/decimalSeparator, the pointer-numeric udlName/
// currentBufferID ids and the per-style nesting props + setStyle).
// Verbatim, including the "userDefine.prefixKeywords0" name+25 itoa trick
// and the max_char keyword-strip buffer. Tier notes:
//   * The reference's `_userDefineDlg._pCurrentUserLang` fallback (null
//     userLangName = "style the dialog's preview") goes through the
//     dialog's +currentContainer (nullptr while the dialog is closed —
//     same as the reference's unset _pCurrentUserLang before first show).
//   * udlName/currentBufferID ship the pointer numeric values exactly like
//     the reference; LexUser only stores them as map keys (identical
//     pointers on macOS 64-bit, harmless numerics otherwise).
- (void)setUserLexerName:(const wchar_t*)userLangName
{
	int setKeywordsCounter = 0;
	[self setLexerFromLangID:L_USER];

	const UserLangContainer* userLangContainer = userLangName
		? NppParameters::getInstance().getULCFromName(userLangName)
		: [NppUserDefineDialog currentContainer];

	if (!userLangContainer)
		return;

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"userDefine.isCaseIgnored" value:(userLangContainer->_isCaseIgnored ? @"1" : @"0")];
	[self setLexerProperty:@"userDefine.allowFoldOfComments" value:(userLangContainer->_allowFoldOfComments ? @"1" : @"0")];
	[self setLexerProperty:@"userDefine.foldCompact" value:(userLangContainer->_foldCompact ? @"1" : @"0")];

	char name[] = "userDefine.prefixKeywords0";
	for (int i = 0 ; i < SCE_USER_TOTAL_KEYWORD_GROUPS ; ++i)
	{
		// itoa(i+1, name+25, 10) — the port's own snprintf (itoa is
		// Windows-only; single-digit here, identical buffer content).
		snprintf(name + 25, 2, "%d", i + 1);
		[self setLexerProperty:@(name) value:(userLangContainer->_isPrefix[i] ? @"1" : @"0")];
	}

	std::vector<char> temp(max_char);
	for (int i = 0 ; i < SCE_USER_KWLIST_TOTAL ; ++i)
	{
		const char* keyWords_char = userLangContainer->_keywordLists[i].c_str();

		if (globalMappper().setLexerMapper.find(i) != globalMappper().setLexerMapper.end())
		{
			[self setLexerProperty:@(globalMappper().setLexerMapper[i].c_str()) value:@(keyWords_char)];
		}
		else // OPERATORS2, FOLDERS_IN_CODE2, FOLDERS_IN_COMMENT, KEYWORDS1-8
		{
			bool inDoubleQuote = false;
			bool inSingleQuote = false;
			bool nonWSFound = false;
			int index = 0;
			for (size_t j = 0, len = strlen(keyWords_char); j < len && index < (max_char - 1); ++j)
			{
				if (!inSingleQuote && keyWords_char[j] == '"')
				{
					inDoubleQuote = !inDoubleQuote;
					continue;
				}

				if (!inDoubleQuote && keyWords_char[j] == '\'')
				{
					inSingleQuote = !inSingleQuote;
					continue;
				}

				if (keyWords_char[j] == '\\' && (keyWords_char[j+1] == '"' || keyWords_char[j+1] == '\'' || keyWords_char[j+1] == '\\'))
				{
					++j;
					temp[index++] = keyWords_char[j];
					continue;
				}

				if (inDoubleQuote || inSingleQuote)
				{
					if (keyWords_char[j] > ' ')		// copy non-whitespace unconditionally
					{
						temp[index++] = keyWords_char[j];
						if (nonWSFound == false)
							nonWSFound = true;
					}
					else if (nonWSFound == true && keyWords_char[j-1] != '"' && keyWords_char[j+1] != '"' && keyWords_char[j+1] > ' ')
					{
						temp[index++] = inDoubleQuote ? '\v' : '\b';
					}
					else
						continue;
				}
				else
				{
					temp[index++] = keyWords_char[j];
				}
			}
			temp[index++] = 0;
			// SCI_SETKEYWORDS with the raw stripped bytes (the reference's
			// LPARAM pointer idiom — setStringProperty's NSString hop would
			// reject the reference's byte-level \\v/\\b remnant of multibyte
			// sequences, so the raw pointer rides here like on Windows).
			[self execute:SCI_SETKEYWORDS withW:static_cast<uptr_t>(setKeywordsCounter++)
			            withL:static_cast<sptr_t>(reinterpret_cast<uintptr_t>(temp.data()))];
		}
	}

	char intBuffer[32];

	snprintf(intBuffer, sizeof(intBuffer), "%d", userLangContainer->_forcePureLC);
	[self setLexerProperty:@"userDefine.forcePureLC" value:@(intBuffer)];

	snprintf(intBuffer, sizeof(intBuffer), "%d", userLangContainer->_decimalSeparator);
	[self setLexerProperty:@"userDefine.decimalSeparator" value:@(intBuffer)];

	// at the end (position SCE_USER_KWLIST_TOTAL) send id values
	snprintf(intBuffer, sizeof(intBuffer), "%" PRIuPTR, reinterpret_cast<uintptr_t>(userLangContainer->getName())); // use numeric value of wchar_t pointer
	[self setLexerProperty:@"userDefine.udlName" value:@(intBuffer)];

	snprintf(intBuffer, sizeof(intBuffer), "%" PRIuPTR, reinterpret_cast<uintptr_t>([self getCurrentBufferID])); // use numeric value of BufferID pointer
	[self setLexerProperty:@"userDefine.currentBufferID" value:@(intBuffer)];

	for (const NppStyle& style : userLangContainer->_styles)
	{
		if (style._styleID == STYLE_NOT_USED)
			continue;

		char nestingBuffer[32];
		snprintf(nestingBuffer, sizeof(nestingBuffer), "userDefine.nesting.%02d", style._styleID);
		snprintf(intBuffer, sizeof(intBuffer), "%d", style._nesting);
		[self setLexerProperty:@(nestingBuffer) value:@(intBuffer)];

		[self setStyle:style];
	}
}

// ScintillaEditView::styleChange (:2324-2332) — verbatim: the UDL style
// editor's live preview restyle that keeps the top document line stable.
- (void)styleChange
{
	// SCI_CLEARDOCUMENTSTYLE resets wrapped line heights: keep the same document line on top
	const intptr_t firstVisibleDocLine = static_cast<intptr_t>([self execute:SCI_DOCLINEFROMVISIBLE withW:[self execute:SCI_GETFIRSTVISIBLELINE]]);

	Buffer *curBuf = [self getCurrentBuffer];
	[self defineDocType:curBuf ? curBuf->getLangType() : L_TEXT];

	// restyleBuffer (:2317-2322) — the port's own inline (SCI_CLEARDOCUMENTSTYLE
	// + SCI_COLOURISE, the Phase-19 restyle idiom).
	[self execute:SCI_CLEARDOCUMENTSTYLE];
	[self execute:SCI_COLOURISE withW:0 withL:-1];

	[self execute:SCI_SETFIRSTVISIBLELINE withW:[self execute:SCI_VISIBLEFROMDOCLINE withW:static_cast<uptr_t>(firstVisibleDocLine)]];
}

// ScintillaEditView::setTypeScriptLexer (:1470) — verbatim.
- (void)setTypeScriptLexer
{
	const char* doxygenKeyWords = NppParameters::getInstance().getWordList(L_CPP, LANG_INDEX_TYPE2);
	[self setLexerFromLangID:L_TYPESCRIPT];

	if (doxygenKeyWords)
		[self setStringProperty:SCI_SETKEYWORDS parameter:2 value:@(doxygenKeyWords)];

	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_TYPESCRIPT keywordArray:pKwArray];

	std::string keywordListInstruction = pKwArray[LANG_INDEX_INSTR] ? pKwArray[LANG_INDEX_INSTR] : "";
	const char* tsInstructions = concatToBuildKeywordList(keywordListInstruction, L_TYPESCRIPT, LANG_INDEX_INSTR);

	std::string keywordListType = pKwArray[LANG_INDEX_TYPE] ? pKwArray[LANG_INDEX_TYPE] : "";
	const char* tsTypes = concatToBuildKeywordList(keywordListType, L_TYPESCRIPT, LANG_INDEX_TYPE);

	[self setStringProperty:SCI_SETKEYWORDS parameter:0 value:@(tsInstructions)];
	[self setStringProperty:SCI_SETKEYWORDS parameter:1 value:@(tsTypes)];

	[self populateSubStyleKeywords:L_TYPESCRIPT baseStyleID:SCE_C_IDENTIFIER numSubStyles:8
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];

	[self setLexerProperty:@"fold.comment" value:@"1"];
	[self setLexerProperty:@"fold.cpp.comment.explicit" value:@"0"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];

	[self setLexerProperty:@"lexer.cpp.track.preprocessor" value:@"0"];
	[self setLexerProperty:@"lexer.cpp.backquoted.strings" value:@"1"];
}

// ---- The simple lexers (ScintillaEditView.h:758-1105 header inlines) ------
// Same names, same bodies, same LIST masks + extra properties/word-chars.

- (void)setCssLexer        { [self setLexer:L_CSS whichList:(LIST_0 | LIST_1 | LIST_4 | LIST_6)]; }
- (void)setLuaLexer        { [self setLexer:L_LUA whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6 | LIST_7)
	                       baseStyleID:SCE_LUA_IDENTIFIER numSubStyles:4]; }
- (void)setMakefileLexer   { [self setLexer:L_MAKEFILE whichList:LIST_NONE]; }

- (void)setPropsLexer:(BOOL)isPropsButNotIni
{
	LangType L_id = isPropsButNotIni ? L_PROPS : L_INI;
	[self setLexer:L_id whichList:LIST_NONE];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_PROPS_SECTION withL:1];
}

- (void)setSqlLexer
{
	const bool kbBackSlash = NppParameters::getInstance().getNppGUI()._backSlashIsEscapeCharacterForSql;
	[self setLexer:L_SQL whichList:(LIST_0 | LIST_1 | LIST_4)];
	[self setLexerProperty:@"sql.backslash.escapes" value:@(kbBackSlash ? "1" : "0")];
}

- (void)setMSSqlLexer      { [self setLexer:L_MSSQL whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)]; }

// ScintillaEditView::setBashLexer (header :788) — verbatim.
- (void)setBashLexer
{
	[self setLexerFromLangID:L_BASH];

	const char* pKwArray[NB_LIST]{};
	[self makeStyle:L_BASH keywordArray:pKwArray];

	[self setKeywords:L_BASH keywords:pKwArray[LANG_INDEX_INSTR] index:LANG_INDEX_INSTR];

	[self populateSubStyleKeywords:L_BASH baseStyleID:SCE_SH_IDENTIFIER numSubStyles:4
		firstLangIndex:LANG_INDEX_SUBSTYLE1 kwArray:pKwArray];
	[self populateSubStyleKeywords:L_BASH baseStyleID:SCE_SH_SCALAR numSubStyles:4
		firstLangIndex:LANG_INDEX_SUBSTYLE5 kwArray:pKwArray];

	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];
	[self setLexerProperty:@"fold.comment" value:@"1"];
}

- (void)setVBLexer         { [self setLexer:L_VB whichList:LIST_0]; }
- (void)setPascalLexer     { [self setLexer:L_PASCAL whichList:LIST_0];
	                       [self setLexerProperty:@"fold.preprocessor" value:@"1"]; }
- (void)setPerlLexer       { [self setLexer:L_PERL whichList:LIST_0]; }

- (void)setPythonLexer
{
	[self setLexer:L_PYTHON whichList:(LIST_0 | LIST_1) baseStyleID:SCE_P_IDENTIFIER numSubStyles:0];
	[self setLexerProperty:@"fold.quotes.python" value:@"1"];
	[self setLexerProperty:@"lexer.python.decorator.attributes" value:@"1"];
	[self setLexerProperty:@"lexer.python.identifier.attributes" value:@"1"];
}

- (void)setGDScriptLexer
{
	[self setLexer:L_GDSCRIPT whichList:(LIST_0 | LIST_1) baseStyleID:SCE_GD_IDENTIFIER numSubStyles:0];
	[self setLexerProperty:@"lexer.gdscript.keywords2.no.sub.identifiers" value:@"1"];
	[self setLexerProperty:@"lexer.gdscript.whinge.level" value:@"1"];
}

- (void)setBatchLexer      { [self setLexer:L_BATCH whichList:LIST_0]; }

- (void)setTeXLexer
{
	for (int i = 0 ; i < 4 ; ++i)
		[self setStringProperty:SCI_SETKEYWORDS parameter:i value:@""];
	[self setLexer:L_TEX whichList:LIST_NONE];
}

- (void)setNsisLexer       { [self setLexer:L_NSIS whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }
- (void)setFortranLexer    { [self setLexer:L_FORTRAN whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setFortran77Lexer  { [self setLexer:L_FORTRAN_77 whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setLispLexer       { [self setLexer:L_LISP whichList:(LIST_0 | LIST_1)]; }
- (void)setSchemeLexer     { [self setLexer:L_SCHEME whichList:(LIST_0 | LIST_1)]; }

- (void)setAsmLexer
{
	[self setLexer:L_ASM whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6 | LIST_7)];
	[self setLexerProperty:@"fold.asm.syntax.based" value:@"1"];
	[self setLexerProperty:@"fold.asm.comment.multiline" value:@"1"];
	[self setLexerProperty:@"fold.asm.comment.explicit" value:@"1"];
}

- (void)setDiffLexer       { [self setLexer:L_DIFF whichList:LIST_NONE]; }
- (void)setPostscriptLexer { [self setLexer:L_PS whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

- (void)setRubyLexer       { [self setLexer:L_RUBY whichList:LIST_0];
	                       [self execute:SCI_STYLESETEOLFILLED withW:SCE_RB_POD withL:1]; }

- (void)setSmalltalkLexer  { [self setLexer:L_SMALLTALK whichList:LIST_0]; }
- (void)setVhdlLexer       { [self setLexer:L_VHDL whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)]; }
- (void)setKixLexer        { [self setLexer:L_KIX whichList:(LIST_0 | LIST_1 | LIST_2)]; }

- (void)setAutoItLexer     { [self setLexer:L_AU3 whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)];
	                       [self setLexerProperty:@"fold.preprocessor" value:@"1"]; }

- (void)setCamlLexer       { [self setLexer:L_CAML whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setAdaLexer        { [self setLexer:L_ADA whichList:LIST_0]; }

- (void)setVerilogLexer    { [self setLexer:L_VERILOG whichList:(LIST_0 | LIST_1)];
	                       [self setLexerProperty:@"fold.preprocessor" value:@"1"]; }

- (void)setMatlabLexer     { [self setLexer:L_MATLAB whichList:LIST_0]; }
- (void)setHaskellLexer    { [self setLexer:L_HASKELL whichList:LIST_0]; }
- (void)setInnoLexer       { [self setLexer:L_INNO whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)]; }
- (void)setCmakeLexer      { [self setLexer:L_CMAKE whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setYamlLexer       { [self setLexer:L_YAML whichList:LIST_0]; }
- (void)setCobolLexer      { [self setLexer:L_COBOL whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setGui4CliLexer    { [self setLexer:L_GUI4CLI whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4)]; }
- (void)setDLexer          { [self setLexer:L_D whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)]; }
- (void)setPowerShellLexer { [self setLexer:L_POWERSHELL whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)]; }

- (void)setRLexer          { [self setLexer:L_R whichList:(LIST_0 | LIST_1 | LIST_2)];
	                       [self setLexerProperty:@"lexer.r.escape.sequence" value:@"1"]; }

- (void)setCoffeeScriptLexer { [self setLexer:L_COFFEESCRIPT whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

// ScintillaEditView.h:948 — the BaanC lexer carries its own word chars.
- (void)setBaanCLexer
{
	[self setLexer:L_BAANC whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6 | LIST_7 | LIST_8)];
	[self setLexerProperty:@"lexer.baan.styling.within.preprocessor" value:@"1"];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$:"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];
	[self setLexerProperty:@"fold.baan.syntax.based" value:@"1"];
	[self setLexerProperty:@"fold.baan.keywords.based" value:@"1"];
	[self setLexerProperty:@"fold.baan.sections" value:@"1"];
	[self setLexerProperty:@"fold.baan.inner.level" value:@"1"];
	[self execute:SCI_STYLESETEOLFILLED withW:SCE_BAAN_STRINGEOL withL:1];
}

- (void)setSrecLexer       { [self setLexer:L_SREC whichList:LIST_NONE]; }
- (void)setIHexLexer       { [self setLexer:L_IHEX whichList:LIST_NONE]; }
- (void)setTEHexLexer      { [self setLexer:L_TEHEX whichList:LIST_NONE]; }
- (void)setAsn1Lexer       { [self setLexer:L_ASN1 whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

- (void)setAVSLexer
{
	[self setLexer:L_AVS whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_#"];
}

- (void)setBlitzBasicLexer { [self setLexer:L_BLITZBASIC whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }
- (void)setPureBasicLexer  { [self setLexer:L_PUREBASIC whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }
- (void)setFreeBasicLexer  { [self setLexer:L_FREEBASIC whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

- (void)setCsoundLexer     { [self setLexer:L_CSOUND whichList:(LIST_0 | LIST_1 | LIST_2)];
	                       [self execute:SCI_STYLESETEOLFILLED withW:SCE_CSOUND_STRINGEOL withL:1]; }

- (void)setErlangLexer     { [self setLexer:L_ERLANG whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)]; }
- (void)setESCRIPTLexer    { [self setLexer:L_ESCRIPT whichList:(LIST_0 | LIST_1 | LIST_2)]; }

- (void)setForthLexer
{
	[self setLexer:L_FORTH whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789%-"];
}

- (void)setLatexLexer      { [self setLexer:L_LATEX whichList:LIST_NONE]; }
- (void)setMMIXALLexer     { [self setLexer:L_MMIXAL whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setNimrodLexer     { [self setLexer:L_NIM whichList:LIST_0]; }

- (void)setNncrontabLexer
{
	[self setLexer:L_NNCRONTAB whichList:(LIST_0 | LIST_1 | LIST_2)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789%-"];
}

- (void)setOScriptLexer
{
	[self setLexer:L_OSCRIPT whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$"];
}

- (void)setREBOLLexer
{
	[self setLexer:L_REBOL whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789?!.'+-*&|=_~"];
}

- (void)setRegistryLexer   { [self setLexer:L_REGISTRY whichList:LIST_NONE]; }

- (void)setRustLexer
{
	[self setLexer:L_RUST whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)];
	[self setStringProperty:SCI_SETWORDCHARS parameter:0
		value:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_#"];
}

- (void)setSpiceLexer      { [self setLexer:L_SPICE whichList:(LIST_0 | LIST_1 | LIST_2)]; }
- (void)setTxt2tagsLexer   { [self setLexer:L_TXT2TAGS whichList:LIST_NONE]; }
- (void)setVisualPrologLexer { [self setLexer:L_VISUALPROLOG whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }
- (void)setHollywoodLexer  { [self setLexer:L_HOLLYWOOD whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

- (void)setRakuLexer
{
	[self setLexer:L_RAKU whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5 | LIST_6)];
	[self setLexerProperty:@"fold.raku.comment.multiline" value:@"1"];
	[self setLexerProperty:@"fold.raku.comment.pod" value:@"1"];
}

- (void)setTomlLexer       { [self setLexer:L_TOML whichList:LIST_0]; }
- (void)setSasLexer        { [self setLexer:L_SAS whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3)]; }

- (void)setSTTXTLexer
{
	[self setLexer:L_STTXT whichList:(LIST_0 | LIST_1 | LIST_2 | LIST_3 | LIST_4 | LIST_5)];
	[self setLexerProperty:@"fold" value:@"1"];
	[self setLexerProperty:@"fold.compact" value:@"0"];
	[self setLexerProperty:@"fold.comment" value:@"1"];
	[self setLexerProperty:@"fold.preprocessor" value:@"1"];
}

- (void)setErrorListLexer
{
	[self setLexer:L_ERRORLIST whichList:LIST_NONE];
	bool doShowEscapeChars = [self isShownCcUniEol];	// decide based on the ControlCharacter+UnicodeEOL flag
	[self execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ withL:doShowEscapeChars];
	[self execute:SCI_STYLESETVISIBLE withW:SCE_ERR_ESCSEQ_UNKNOWN withL:doShowEscapeChars];
	[self setLexerProperty:@"lexer.errorlist.value.separate" value:@"0"];
	[self setLexerProperty:@"lexer.errorlist.escape.sequences" value:@"1"];
}

- (void)setEscSeqLexer
{
	[self setLexer:L_ESCSEQ whichList:LIST_NONE];
	bool doShowEscapeChars = [self isShownCcUniEol];	// decide based on the ControlCharacter+UnicodeEOL flag
	[self execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_IDENTIFIER withL:doShowEscapeChars];
	[self execute:SCI_STYLESETVISIBLE withW:SCE_ESCSEQ_UNKNOWN withL:doShowEscapeChars];
	[self setLexerProperty:@"lexer.escseq.colour.text" value:@"1"];
}

// ScintillaEditView.h:663/1119 — verbatim statics.
+ (BOOL)isPythonStyleIndentation:(LangType)typeDoc
{
	return (typeDoc == L_PYTHON || typeDoc == L_COFFEESCRIPT || typeDoc == L_HASKELL ||
		typeDoc == L_C || typeDoc == L_CPP || typeDoc == L_OBJC || typeDoc == L_CS || typeDoc == L_JAVA ||
		typeDoc == L_PHP || typeDoc == L_JS_EMBEDDED || typeDoc == L_JAVASCRIPT || typeDoc == L_MAKEFILE ||
		typeDoc == L_ASN1 || typeDoc == L_GDSCRIPT);
}

+ (BOOL)isNeededFolderMargin:(LangType)typeDoc
{
	switch (typeDoc)
	{
		case L_ASCII:
		case L_BATCH:
		case L_TEXT:
		case L_MAKEFILE:
		case L_HASKELL:
		case L_SMALLTALK:
		case L_KIX:
		case L_ADA:
			return NO;
		default:
			return YES;
	}
}

// ScintillaEditView::setTabSettings (ScintillaEditView.cpp:4440) — verbatim.
- (void)setTabSettings:(Lang *)lang
{
	if (lang && lang->_tabSize != -1 && lang->_tabSize != 0)
	{
		[self execute:SCI_SETTABWIDTH withW:lang->_tabSize];
		[self execute:SCI_SETUSETABS withW:!lang->_isTabReplacedBySpace];
		[self execute:SCI_SETBACKSPACEUNINDENTS withW:lang->_isBackspaceUnindent];
	}
	else
	{
		const NppGUI& nppgui = NppParameters::getInstance().getNppGUI();
		[self execute:SCI_SETTABWIDTH withW:(nppgui._tabSize > 0 ? nppgui._tabSize : 4)];
		[self execute:SCI_SETUSETABS withW:!nppgui._tabReplacedBySpace];
		[self execute:SCI_SETBACKSPACEUNINDENTS withW:nppgui._backspaceUnindent];
	}
}

// ScintillaEditView::restoreDefaultWordChars / addCustomWordChars /
// setWordChars (:1608-1657) — verbatim. NOTE: the stock list contains the
// bytes 0x80-0xFF (Scintilla's default word class covers every non-ASCII
// byte — CharClassify.cxx SetDefaultCharClasses), so it is NOT valid UTF-8:
// it must reach SCI_SETWORDCHARS as raw bytes (the reference's char*
// direct), never through an NSString conversion (that yields nil, and
// SCI_SETWORDCHARS with lParam 0 first resets all classes to non-word —
// clearing the word characters entirely).
- (void)restoreDefaultWordChars
{
	[self execute:SCI_SETWORDCHARS withW:0 withL:(sptr_t)(uintptr_t)s_defaultCharList.c_str()];
}

- (void)addCustomWordChars
{
	NppParameters& nppParam = NppParameters::getInstance();
	const NppGUI& nppGUI = nppParam.getNppGUI();

	if (nppGUI._customWordChars.empty())
		return;

	std::string chars2addStr;
	for (size_t i = 0; i < nppGUI._customWordChars.length(); ++i)
	{
		bool found = false;
		char char2check = nppGUI._customWordChars[i];
		for (size_t j = 0; j < s_defaultCharList.length(); ++j)
		{
			char wordChar = s_defaultCharList[j];
			if (char2check == wordChar)
			{
				found = true;
				break;
			}
		}
		if (!found)
		{
			chars2addStr.push_back(char2check);
		}
	}

	if (!chars2addStr.empty())
	{
		std::string newCharList = s_defaultCharList;
		newCharList += chars2addStr;
		// Raw bytes again (the default part carries 0x80-0xFF).
		[self execute:SCI_SETWORDCHARS withW:0 withL:(sptr_t)(uintptr_t)newCharList.c_str()];
	}
}

- (void)setWordChars
{
	const NppGUI& nppGUI = NppParameters::getInstance().getNppGUI();
	if (nppGUI._isWordCharDefault)
		[self restoreDefaultWordChars];
	else
		[self addCustomWordChars];
}

// ScintillaEditView::defineDocType (ScintillaEditView.cpp:1753-2191) — full
// port: the global-styles head, the 10 find/tag indicator defaults, the
// per-language lexer switch, the global-styles tail, setTabSettings and the
// per-language indent-guide mode.
//
// Tier-4 delta (documented): the reference's isCJK() SCI_SETCODEPAGE block
// (:1822-1831) has no effect in the port — macOS has no ANSI code pages, the
// document code page is always SC_CP_UTF8 (see the configureEditor note),
// and the port's buffer model never carries uni8Bit + a CJK system locale.
// The external-lexer branch of the default case is the plugins-phase seam
// (the external table is always empty — the reference's fresh-install state).
- (void)defineDocType:(LangType)typeDoc
{
	const NppStyleArray& stylers = nppGlobalStylerArray();

	// .cpp:1754-1760 — the head.
	[self applyGlobalStylesHead];

	// .cpp:1762-1819 — the setSpecialIndicator defaults (the user's
	// GlobalStyles overrides win when present — the factory model has none
	// of these ids, so the built-in colours are the boot state).
	NppStyle defaultIndicatorStyle;
	const NppStyle* pStyle;

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE;
	defaultIndicatorStyle._bgColor = red;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_SMART;
	defaultIndicatorStyle._bgColor = liteGreen;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_INC;
	defaultIndicatorStyle._bgColor = blue;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];
	[self execute:SCI_INDICSETFORE withW:FINDDLG_HIGHLIGHT_INDIC
		withL:(pStyle ? *pStyle : defaultIndicatorStyle)._bgColor]; // same colour

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_TAGMATCH;
	defaultIndicatorStyle._bgColor = RGB(0x80, 0x00, 0xFF);
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_TAGATTR;
	defaultIndicatorStyle._bgColor = yellow;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT1;
	defaultIndicatorStyle._bgColor = cyan;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT2;
	defaultIndicatorStyle._bgColor = orange;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT3;
	defaultIndicatorStyle._bgColor = yellow;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT4;
	defaultIndicatorStyle._bgColor = purple;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	defaultIndicatorStyle._styleID = SCE_UNIVERSAL_FOUND_STYLE_EXT5;
	defaultIndicatorStyle._bgColor = darkGreen;
	pStyle = stylers.findByID(defaultIndicatorStyle._styleID);
	[self setSpecialIndicator:(pStyle ? *pStyle : defaultIndicatorStyle)];

	// .cpp:1822-1831 — the CJK code-page block: Tier-4 no-op (UTF-8 policy).

	const ScintillaViewParams& svp = nppSvp();
	if (svp._folderStyle != FOLDER_STYLE_NONE)
		[self showMargin:NppMarginFolder shown:([NppEditorView isNeededFolderMargin:typeDoc] ? YES : NO)];

	// .cpp:1838-2159 — the per-language switch.
	switch (typeDoc)
	{
		case L_C :
		case L_CPP :
		case L_JAVA :
		case L_RC :
		case L_CS :
		case L_FLASH :
		case L_SWIFT:
		case L_GOLANG:
			[self setCppLexer:typeDoc]; break;

		case L_JS_EMBEDDED:
		case L_JAVASCRIPT:
			[self setJsLexer]; break;

		case L_TCL :
			[self setTclLexer]; break;

		case L_OBJC :
			[self setObjCLexer:typeDoc]; break;

		case L_PHP :
		case L_ASP :
		case L_JSP :
		case L_HTML :
		case L_XML :
			[self setXmlLexer:typeDoc]; break;

		case L_JSON:
			[self setJsonLexer:NO]; break;
		case L_JSON5:
			[self setJsonLexer:YES]; break;

		case L_CSS :
			[self setCssLexer]; break;

		case L_LUA :
			[self setLuaLexer]; break;

		case L_MAKEFILE :
			[self setMakefileLexer]; break;

		case L_INI :
			[self setPropsLexer:NO]; break;

		case L_USER: {
			const wchar_t* langExt = _currentBuffer->getUserDefineLangName();
			if (langExt[0])
				[self setUserLexerName:langExt];
			else
				[self setUserLexerName:nullptr];
			break; }

		case L_ASCII :
		{
			// .cpp:1894-1931 — the ASCII-art (nfo) special: the "nfo"
			// styler (live since Phase 37 — stylers.model.xml:1150 "DOS
			// Style") can override the Lucida Console default; then CP437
			// buffers reload.
			const NppStyleArray* pStyler = nppGetLexerStylerByName(L"nfo");

			NppStyle nfoStyle;
			nfoStyle._styleID = STYLE_DEFAULT;

			// Use Lucida Console as default font for ASCII Art, to have the best display effect
			nfoStyle._fontName = "Lucida Console";
			nfoStyle._fontSize = 10;

			if (pStyler)
			{
				const NppStyle* pDefStyle = pStyler->findByName("DEFAULT");
				if (pDefStyle)
				{
					nfoStyle._bgColor = pDefStyle->_bgColor;
					nfoStyle._fgColor = pDefStyle->_fgColor;

					// But if user changes it in stylers.xml or in theme's stylers XML file manually,
					// let it be overrided.
					if (!pDefStyle->_fontName.empty())
					{
						nfoStyle._fontName = pDefStyle->_fontName;

						if (pDefStyle->_fontSize != STYLE_NOT_USED)
							nfoStyle._fontSize = pDefStyle->_fontSize;

						if (pDefStyle->_fontStyle != STYLE_NOT_USED)
							nfoStyle._fontStyle = pDefStyle->_fontStyle;
					}
					nfoStyle._colorStyle = pDefStyle->_colorStyle;
				}
			}
			[self setSpecialStyle:nfoStyle];
			[self execute:SCI_STYLECLEARALL];

			Buffer* buf = MainFileManager.getBufferByID(_currentBufferID);

			if (buf->getEncoding() == NPP_CP_DOS_437 && !buf->isDirty())
			{
				MainFileManager.reloadBuffer(buf->getID());
			}
		}
		break;

		case L_SQL :
			[self setSqlLexer]; break;

		case L_MSSQL :
			[self setMSSqlLexer]; break;

		case L_VB :
			[self setVBLexer]; break;

		case L_PASCAL :
			[self setPascalLexer]; break;

		case L_PERL :
			[self setPerlLexer]; break;

		case L_PYTHON :
			[self setPythonLexer]; break;

		case L_BATCH :
			[self setBatchLexer]; break;

		case L_TEX :
			[self setTeXLexer]; break;

		case L_NSIS :
			[self setNsisLexer]; break;

		case L_BASH :
			[self setBashLexer]; break;

		case L_FORTRAN :
			[self setFortranLexer]; break;

		case L_FORTRAN_77 :
			[self setFortran77Lexer]; break;

		case L_LISP :
			[self setLispLexer]; break;

		case L_SCHEME :
			[self setSchemeLexer]; break;

		case L_ASM :
			[self setAsmLexer]; break;

		case L_DIFF :
			[self setDiffLexer]; break;

		case L_PROPS :
			[self setPropsLexer:YES]; break;

		case L_PS :
			[self setPostscriptLexer]; break;

		case L_RUBY :
			[self setRubyLexer]; break;

		case L_SMALLTALK :
			[self setSmalltalkLexer]; break;

		case L_VHDL :
			[self setVhdlLexer]; break;

		case L_KIX :
			[self setKixLexer]; break;

		case L_CAML :
			[self setCamlLexer]; break;

		case L_ADA :
			[self setAdaLexer]; break;

		case L_VERILOG :
			[self setVerilogLexer]; break;

		case L_AU3 :
			[self setAutoItLexer]; break;

		case L_MATLAB :
			[self setMatlabLexer]; break;

		case L_HASKELL :
			[self setHaskellLexer]; break;

		case L_INNO :
			[self setInnoLexer]; break;

		case L_CMAKE :
			[self setCmakeLexer]; break;

		case L_YAML :
			[self setYamlLexer]; break;

		case L_COBOL :
			[self setCobolLexer]; break;

		case L_GUI4CLI :
			[self setGui4CliLexer]; break;

		case L_D :
			[self setDLexer]; break;

		case L_POWERSHELL :
			[self setPowerShellLexer]; break;

		case L_R :
			[self setRLexer]; break;

		case L_COFFEESCRIPT:
			[self setCoffeeScriptLexer]; break;

		case L_BAANC:
			[self setBaanCLexer]; break;

		case L_SREC :
			[self setSrecLexer]; break;

		case L_IHEX :
			[self setIHexLexer]; break;

		case L_TEHEX :
			[self setTEHexLexer]; break;

		case L_ASN1 :
			[self setAsn1Lexer]; break;

		case L_AVS :
			[self setAVSLexer]; break;

		case L_BLITZBASIC :
			[self setBlitzBasicLexer]; break;

		case L_PUREBASIC :
			[self setPureBasicLexer]; break;

		case L_FREEBASIC :
			[self setFreeBasicLexer]; break;

		case L_CSOUND :
			[self setCsoundLexer]; break;

		case L_ERLANG :
			[self setErlangLexer]; break;

		case L_ESCRIPT :
			[self setESCRIPTLexer]; break;

		case L_FORTH :
			[self setForthLexer]; break;

		case L_LATEX :
			[self setLatexLexer]; break;

		case L_MMIXAL :
			[self setMMIXALLexer]; break;

		case L_NIM :
			[self setNimrodLexer]; break;

		case L_NNCRONTAB :
			[self setNncrontabLexer]; break;

		case L_OSCRIPT :
			[self setOScriptLexer]; break;

		case L_REBOL :
			[self setREBOLLexer]; break;

		case L_REGISTRY :
			[self setRegistryLexer]; break;

		case L_RUST :
			[self setRustLexer]; break;

		case L_SPICE :
			[self setSpiceLexer]; break;

		case L_TXT2TAGS :
			[self setTxt2tagsLexer]; break;

		case L_VISUALPROLOG:
			[self setVisualPrologLexer]; break;

		case L_TYPESCRIPT:
			[self setTypeScriptLexer]; break;

		case L_GDSCRIPT:
			[self setGDScriptLexer]; break;

		case L_HOLLYWOOD:
			[self setHollywoodLexer]; break;

		case L_RAKU:
			[self setRakuLexer]; break;

		case L_TOML:
			[self setTomlLexer]; break;

		case L_SAS:
			[self setSasLexer]; break;

		case L_ERRORLIST:
			[self setErrorListLexer]; break;

		case L_ESCSEQ:
			[self setEscSeqLexer]; break;

		case L_STTXT:
			[self setSTTXTLexer]; break;

		case L_TEXT :
		default :
			// The external-lexer branch (setExternalLexer, :1213) is the
			// plugins-phase seam: getNbExternalLang() is 0 until then, so
			// the reference's fresh-install path (null lexer) is what runs.
			if (typeDoc >= L_EXTERNAL && typeDoc < L_EXTERNAL + NB_MAX_EXTERNAL_LANG)
				; // setExternalLexer(typeDoc) — plugins phase
			else
				[self setLexerFromLangID:L_TEXT];
			break;

	}

	// .cpp:2160-2178 — "All the global styles should put here".
	[self applyGlobalStylesTail];

	// .cpp:2180 — the per-language tabSettings override (langs.model.xml).
	[self setTabSettings:nppGetLangFromID(typeDoc)];

	// .cpp:2182-2190 — the indent-guide mode follows the lexer family.
	if (svp._indentGuideLineShow)
	{
		const sptr_t currentIndentMode = [self execute:SCI_GETINDENTATIONGUIDES];
		// Python like indentation, excludes lexers (Nim, VB, YAML, etc.)
		// that includes trailing empty or whitespace only lines in folding block.
		const int docIndentMode = [NppEditorView isPythonStyleIndentation:typeDoc] ? SC_IV_LOOKFORWARD : SC_IV_LOOKBOTH;
		if (currentIndentMode != docIndentMode)
			[self execute:SCI_SETINDENTATIONGUIDES withW:docIndentMode];
	}
}

// ScintillaEditView::activateBuffer (ScintillaEditView.cpp:2346) — verbatim
// structure.
- (void)activateBuffer:(BufferID)buffer force:(BOOL)force
{
	if (buffer == BUFFER_INVALID) return;
	if (!force && buffer == _currentBuffer) return;

	Buffer * newBuf = MainFileManager.getBufferByID(buffer);

	// before activating another document, we get the current position
	// from the Scintilla view then save it to the current document
	[self saveCurrentPos];

	// get foldStateInfo of current doc
	std::vector<size_t> lineStateVector;
	[self getCurrentFoldStates:lineStateVector];

	// put the state into the future ex buffer
	_currentBuffer->setHeaderLineState(lineStateVector, [self nppEngine]);

	_currentBufferID = buffer;	//the magical switch happens here
	_currentBuffer = newBuf;

	unsigned long MODEVENTMASK_ON = nppScintillaModEventMask();

	// change the doc, this operation will decrease
	// the ref count of old current doc and increase the one of the new doc. FileManager should manage the rest
	// Note that the actual reference in
	// the Buffer itself is NOT decreased, Notepad_plus does that if necessary
	[self execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_OFF];
	[self execute:SCI_SETDOCPOINTER withW:0 withL:(sptr_t)(uintptr_t)_currentBuffer->getDocument()];
	[self execute:SCI_SETMODEVENTMASK withW:(uptr_t)MODEVENTMASK_ON];

	[self defineDocType:_currentBuffer->getLangType()];

	// ScintillaEditView.cpp:2378 — the word-characters follow the GUI mode
	// on every buffer switch.
	[self setWordChars];
	[self maintainStateForNpc];

	// Everything should be updated, but the language
	[self bufferUpdated:_currentBuffer mask:(BufferChangeMask & ~BufferChangeLanguage)];

	// restore the collapsed info
	const std::vector<size_t> & lineStateVectorNew = newBuf->getHeaderLineState([self nppEngine]);
	[self syncFoldStateWith:lineStateVectorNew];

	[self restoreCurrentPosPreStep];
	[self restoreHiddenLines];	// ScintillaEditView.cpp:2389 — hide-lines walk
	[self setCRLF:-1];

	const ScintillaViewParams& svp = nppSvp();

	int enabledCHFlag = SC_CHANGE_HISTORY_DISABLED;
	if (svp._isChangeHistoryMarginEnabled || svp._isChangeHistoryIndicatorEnabled)
	{
		enabledCHFlag = SC_CHANGE_HISTORY_ENABLED;

		if (svp._isChangeHistoryMarginEnabled)
			enabledCHFlag |= SC_CHANGE_HISTORY_MARKERS;

		if (svp._isChangeHistoryIndicatorEnabled)
			enabledCHFlag |= SC_CHANGE_HISTORY_INDICATORS;
	}
	[self execute:SCI_SETCHANGEHISTORY withW:(uptr_t)enabledCHFlag];

	// Windows applies the flag through the NPPM_INTERNAL_ENABLECHANGEHISTORY
	// handler (NppBigSwitch.cpp:3652-3660, sent unconditionally at startup —
	// Notepad_plus_Window.cpp:343), which pairs SETCHANGEHISTORY with
	// showChangeHistoryMargin(_isChangeHistoryMarginEnabled). Without the
	// margin width the modified-line marker (SC_MARKNUM_HISTORY_MODIFIED,
	// orange) falls into Scintilla's maskInLine fallback and paints a
	// full-width background band instead of a bar in the 9px margin.
	[self showChangeHistoryMargin:svp._isChangeHistoryMarginEnabled ? YES : NO];

	// ScintillaEditView.cpp:2408-2409 — per-buffer RTL direction sync.
	if ([self isTextDirectionRTL] != (BOOL)newBuf->isRTL())
		[self changeTextDirection:newBuf->isRTL() ? YES : NO];

	return;	//all done
}

// ScintillaEditView::saveCurrentPos (ScintillaEditView.cpp:2210) — verbatim.
- (void)saveCurrentPos
{
	//Save data so, that the current topline becomes visible again after restoring.
	size_t displayedLine = (size_t)[self execute:SCI_GETFIRSTVISIBLELINE];
	size_t docLine = (size_t)[self execute:SCI_DOCLINEFROMVISIBLE withW:(uptr_t)displayedLine];		//linenumber of the line displayed in the top
	size_t offset = displayedLine - (size_t)[self execute:SCI_VISIBLEFROMDOCLINE withW:(uptr_t)docLine];	//use this to calc offset of wrap. If no wrap this should be zero
	size_t wrapCount = (size_t)[self execute:SCI_WRAPCOUNT withW:(uptr_t)docLine];

	Buffer * buf = MainFileManager.getBufferByID(_currentBufferID);

	Position pos;
	// the correct visible line number
	pos._firstVisibleLine = docLine;
	pos._startPos = (size_t)[self execute:SCI_GETANCHOR];
	pos._endPos = (size_t)[self execute:SCI_GETCURRENTPOS];
	pos._xOffset = (size_t)[self execute:SCI_GETXOFFSET];
	pos._selMode = (size_t)[self execute:SCI_GETSELECTIONMODE];
	pos._scrollWidth = (size_t)[self execute:SCI_GETSCROLLWIDTH];
	pos._offset = offset;
	pos._wrapCount = wrapCount;

	buf->setPosition(pos, [self nppEngine]);
}

// ScintillaEditView::restoreCurrentPosPreStep (ScintillaEditView.cpp:2238) —
// verbatim.
- (void)restoreCurrentPosPreStep
{
	Buffer * buf = MainFileManager.getBufferByID(_currentBufferID);
	const Position & pos = buf->getPosition([self nppEngine]);

	[self execute:SCI_SETSELECTIONMODE withW:(uptr_t)pos._selMode];	//enable
	[self execute:SCI_SETANCHOR withW:(uptr_t)pos._startPos];
	[self execute:SCI_SETCURRENTPOS withW:(uptr_t)pos._endPos];
	[self execute:SCI_CANCEL];							//disable
	if (![self isWrap]) //only offset if not wrapping, otherwise the offset isn't needed at all
	{
		[self execute:SCI_SETSCROLLWIDTH withW:(uptr_t)pos._scrollWidth];
		[self execute:SCI_SETXOFFSET withW:(uptr_t)pos._xOffset];
	}
	[self execute:SCI_CHOOSECARETX]; // choose current x position
	intptr_t lineToShow = [self execute:SCI_VISIBLEFROMDOCLINE withW:(uptr_t)pos._firstVisibleLine];
	[self execute:SCI_SETFIRSTVISIBLELINE withW:(uptr_t)lineToShow];
	if ([self isWrap])
	{
		// Enable flag 'positionRestoreNeeded' so that function restoreCurrentPosPostStep get called
		// once scintilla send SCN_PAINTED notification
		_positionRestoreNeeded = YES;
	}
	_restorePositionRetryCount = 0;
}

// ScintillaEditView::restoreCurrentPosPostStep (ScintillaEditView.cpp:2267) —
// verbatim; runs from the SCN_PAINTED bridge (Windows NppNotification.cpp:583
// calls it on both views per paint; our per-view bridge covers each view).
- (void)restoreCurrentPosPostStep
{
	if (!_positionRestoreNeeded)
		return;

	Buffer * buf = MainFileManager.getBufferByID(_currentBufferID);
	const Position & pos = buf->getPosition([self nppEngine]);

	++_restorePositionRetryCount;

	// Scintilla can send several SCN_PAINTED notifications before the buffer is ready to be displayed.
	// this post step function is therefore iterated several times in a maximum of 8 iterations.
	// 8 is an arbitrary number. 2 is a minimum. Maximum value is unknown.
	if (_restorePositionRetryCount > 8)
	{
		// Abort the position restoring  process. Buffer topology may have changed
		_positionRestoreNeeded = NO;
		return;
	}

	intptr_t displayedLine = [self execute:SCI_GETFIRSTVISIBLELINE];
	intptr_t docLine = [self execute:SCI_DOCLINEFROMVISIBLE withW:(uptr_t)displayedLine];		//linenumber of the line displayed in the

	// check docLine must equals saved position
	if (docLine != (intptr_t)pos._firstVisibleLine)
	{
		// Scintilla has paint the buffer but the position is not correct.
		intptr_t lineToShow = [self execute:SCI_VISIBLEFROMDOCLINE withW:(uptr_t)pos._firstVisibleLine];
		[self execute:SCI_SETFIRSTVISIBLELINE withW:(uptr_t)lineToShow];
	}
	else if (pos._offset > 0)
	{
		// don't scroll anything if the wrap count is different than the saved one.
		// Buffer update may be in progress (in case wrap is enabled)
		intptr_t wrapCount = [self execute:SCI_WRAPCOUNT withW:(uptr_t)docLine];
		if (wrapCount == (intptr_t)pos._wrapCount)
		{
			[self scrollColumn:0 line:(NSInteger)pos._offset];
			_positionRestoreNeeded = NO;
		}
	}
	else
	{
		// Buffer position is correct, and there is no scroll to apply
		_positionRestoreNeeded = NO;
	}
}

// ScintillaEditView.h:679-680 + the private _positionRestoreNeeded setter
// used by Notepad_plus::performPostReload.
- (BOOL)isWrapRestoreNeeded             { return _wrapRestoreNeeded; }
- (void)setWrapRestoreNeeded:(BOOL)f    { _wrapRestoreNeeded = f; }
- (void)setPositionRestoreNeeded:(BOOL)needed { _positionRestoreNeeded = needed; }

// ScintillaEditView.cpp:2414 getCurrentFoldStates — verbatim (the
// SCI_CONTRACTEDFOLDNEXT walk Windows notes is 10-50% faster than per-line).
- (void)getCurrentFoldStates:(std::vector<size_t> &)lineStateVector
{
	size_t contractedFoldHeaderLine = 0;

	do {
		contractedFoldHeaderLine = (size_t)[self execute:SCI_CONTRACTEDFOLDNEXT withW:(uptr_t)contractedFoldHeaderLine];
		if (static_cast<intptr_t>(contractedFoldHeaderLine) != -1)
		{
			//-- Store contracted line
			lineStateVector.push_back(contractedFoldHeaderLine);
			//-- Start next search with next line
			++contractedFoldHeaderLine;
		}
	} while (static_cast<intptr_t>(contractedFoldHeaderLine) != -1);
}

// ScintillaEditView.cpp:2432 syncFoldStateWith — fold every saved header
// line. Windows wraps the loop in WM_SETREDRAW FALSE/TRUE when more than
// MAX_FOLD_LINES_MORE_THAN lines change; Cocoa coalesces display invalidation
// by itself, so the batch is a single needsDisplay + SCI_SCROLLCARET
// (documented Tier-3 mapping).
- (void)syncFoldStateWith:(const std::vector<size_t> &)lineStateVectorNew
{
	static constexpr int MAX_FOLD_LINES_MORE_THAN = 99; // ScintillaEditView.cpp:63

	size_t nbLineState = lineStateVectorNew.size();

	if (nbLineState > 0)
	{
		for (size_t i = 0; i < nbLineState; ++i)
		{
			auto line = lineStateVectorNew.at(i);
			[self fold:line mode:fold_collapse notify:NO];
		}

		if (nbLineState > MAX_FOLD_LINES_MORE_THAN)
		{
			[self execute:SCI_SCROLLCARET];
			self.scrollView.documentView.needsDisplay = YES; // Windows InvalidateRect
		}
	}
}

// ScintillaEditView.h:444 maintainStateForNpc — verbatim branches.
- (void)maintainStateForNpc
{
	const auto& svp = nppSvp();
	const bool isNpcShown = svp._npcShow;
	const bool isShownCcUniEol = svp._ccUniEolShow;

	if (isNpcShown && isShownCcUniEol)
	{
		[self showNpc:YES];
		[self showCcUniEol:YES];

		if (svp._eolMode != svp.roundedRectangleText)
		{
			[self setCRLF:-1];
		}
	}
	else if (!isNpcShown && isShownCcUniEol)
	{
		[self showNpc:NO];
	}
	else
	{
		[self showCcUniEol:NO];
	}
}

// ScintillaEditView.cpp:3399 showNpc — verbatim (the g_nonPrintingChars
// table is the ported copy above; isSearchResult's default false).
- (void)showNpc:(BOOL)willBeShown
{
	[self showNpc:willBeShown isSearchResult:NO];
}

// Windows ScintillaEditView.cpp:3399 showNpc(willBeShown, isSearchResult).
- (void)showNpc:(BOOL)willBeShown isSearchResult:(BOOL)isSearchResult
{
	const auto& svp = nppSvp();

	if (willBeShown)
	{
		const auto& mode = static_cast<size_t>(svp._npcMode);
		for (const auto& invChar : g_nonPrintingChars)
		{
			[self execute:SCI_SETREPRESENTATION
					withW:(uptr_t)(uintptr_t)invChar.at(0)
					withL:(sptr_t)(uintptr_t)invChar.at(mode)];
		}

		if (svp._npcCustomColor)
		{
			[self setNpcAndCcUniEOL:-1];
		}

		// in some case npc representation is not redrawn correctly on first line
		// therefore use of showEOL(isShownEol()) instead of redraw()
		[self showEOL:(svp._eolShow ? YES : NO)];
	}
	else
	{
		[self execute:SCI_CLEARALLREPRESENTATIONS];

		// SCI_CLEARALLREPRESENTATIONS will also reset CRLF and CcUniEOL
		if (!isSearchResult && svp._eolMode != ScintillaViewParams::crlfMode::roundedRectangleText)
		{
			[self setCRLF:-1];
		}

		[self showCcUniEol:(svp._ccUniEolShow ? YES : NO)];
	}
}

// ScintillaEditView.cpp:3434 showCcUniEol(willBeShown, isSearchResult).
- (void)showCcUniEol:(BOOL)willBeShown
{
	[self showCcUniEol:willBeShown isSearchResult:NO];
}

- (void)showCcUniEol:(BOOL)willBeShown isSearchResult:(BOOL)isSearchResult
{
	const auto& svp = nppSvp();

	if (willBeShown)
	{
		const auto& mode = static_cast<size_t>(svp._npcIncludeCcUniEol ? svp._npcMode : ScintillaViewParams::npcMode::abbreviation);
		for (const auto& invChar : g_ccUniEolChars)
		{
			[self execute:SCI_SETREPRESENTATION
					withW:(uptr_t)(uintptr_t)invChar.at(0)
					withL:(sptr_t)(uintptr_t)invChar.at(mode)];
		}

		if (svp._npcIncludeCcUniEol && svp._npcCustomColor)
		{
			[self setNpcAndCcUniEOL:-1];
		}
	}
	else
	{
		[self execute:SCI_CLEARALLREPRESENTATIONS];

		for (const auto& invChar : g_ccUniEolChars)
		{
			[self execute:SCI_SETREPRESENTATION
					withW:(uptr_t)(uintptr_t)invChar.at(0)
					withL:(sptr_t)(uintptr_t)g_ZWSP];
			[self execute:SCI_SETREPRESENTATIONAPPEARANCE
					withW:(uptr_t)(uintptr_t)invChar.at(0)
					withL:SC_REPRESENTATION_PLAIN];
		}

		// SCI_CLEARALLREPRESENTATIONS will also reset CRLF and NPC
		if (!isSearchResult && svp._eolMode != ScintillaViewParams::crlfMode::roundedRectangleText)
		{
			[self setCRLF:-1];
		}

		if (svp._npcShow)
		{
			[self showNpc:YES];
			return; // showEOL(isShownEol()) already in showNpc()
		}
	}

	// in some case C0, C1 and  Unicode EOL representations are not redrawn correctly on first line
	// therefore use of showEOL(isShownEol()) instead of redraw()
	[self showEOL:(svp._eolShow ? YES : NO)];
}

// ScintillaEditView.h:493 isWrap / :523 scroll — inline, verbatim.
- (BOOL)isWrap
{
	return ([self execute:SCI_GETWRAPMODE] == SC_WRAP_WORD);
}

- (void)scrollColumn:(NSInteger)column line:(NSInteger)line
{
	[self execute:SCI_LINESCROLL withW:(uptr_t)column withL:(sptr_t)line];
}

#pragma mark - Edit-command helpers (Phase 12)

// Windows: nppStr2Clipboard — the NSPasteboard equivalent of
// OpenClipboard/EmptyClipboard/SetClipboardData(CF_UNICODETEXT)/CloseClipboard.
void nppStr2Clipboard(const std::wstring & wstr)
{
	const std::string utf8 = wstring2string(wstr);
	NSString *s = [[NSString alloc] initWithBytes:utf8.data()
	                                       length:utf8.size()
	                                     encoding:NSUTF8StringEncoding] ?: @"";
	NSPasteboard *pb = NSPasteboard.generalPasteboard;
	[pb clearContents];
	[pb setString:s forType:NSPasteboardTypeString];
}

// ScintillaEditView.h:506/510 — verbatim.
- (intptr_t)getCurrentLineNumber
{
	return [self execute:SCI_LINEFROMPOSITION withW:(uptr_t)[self execute:SCI_GETCURRENTPOS]];
}

// ScintillaEditView.h:546-548 — verbatim (column of the caret, Scintilla
// column units; the Phase-16 status bar CUR_POS part).
- (intptr_t)getCurrentColumnNumber
{
	return [self execute:SCI_GETCOLUMN withW:(uptr_t)[self execute:SCI_GETCURRENTPOS]];
}

- (intptr_t)lastZeroBasedLineNumber
{
	const uptr_t endPos = (uptr_t)[self execute:SCI_GETLENGTH];
	return [self execute:SCI_LINEFROMPOSITION withW:endPos];
}

// ScintillaEditView.cpp getEOLString() — verbatim.
- (std::wstring)getEOLString
{
	const intptr_t eol_mode = [self execute:SCI_GETEOLMODE];
	if (eol_mode == SC_EOL_CRLF)
		return L"\r\n";
	else if (eol_mode == SC_EOL_LF)
		return L"\n";
	else
		return L"\r";
}

// ScintillaEditView.cpp:3014 getGenericText(char*, …) — SETTARGETRANGE +
// GETTARGETTEXT; the code-page conversion is the UTF-8 decode (documented
// seam, same as getText above). Windows getGenericTextAsString(:2970) wraps
// it into a wstring — same here (NUL-terminated read, length excludes NUL).
- (std::wstring)getGenericTextAsString:(size_t)startPos end:(size_t)endPos
{
	assert(endPos > startPos);
	const size_t bufSize = endPos - startPos + 1;
	std::vector<char> buf(bufSize, '\0');
	[self execute:SCI_SETTARGETRANGE withW:(uptr_t)startPos withL:(sptr_t)endPos];
	[self execute:SCI_GETTARGETTEXT withW:0 withL:(sptr_t)buf.data()];
	return string2wstring(std::string(buf.data()));
}

// ScintillaEditView.cpp:2986 getLine(lineNumber) — line INCLUDING its EOL
// (SCI_LINELENGTH counts it), as on Windows.
- (std::wstring)getLine:(size_t)lineNumber
{
	const size_t lineLen = (size_t)[self execute:SCI_LINELENGTH withW:(uptr_t)lineNumber];
	if (lineLen == 0)
		return std::wstring();
	const size_t lineBegin = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)lineNumber];
	return [self getGenericTextAsString:lineBegin end:lineBegin + lineLen];
}

// ScintillaEditView.cpp:2802-2814 getVisibleStartAndEndPosition — verbatim.
// Tier-2: getClientRect(rcEditView) -> the view's own bounds (the Cocoa
// Scintilla front-end interprets SCI_POSITIONFROMPOINT in the view's
// top-left point space, the same frame the Windows client rect feeds).
- (void)getVisibleStartAndEndPosition:(intptr_t *)startPos endPos:(intptr_t *)endPos
{
	assert(startPos != NULL && endPos != NULL);
	// Get the position of the 1st and last showing chars from the edit view
	const NSRect rcEditView = self.bounds;
	const sptr_t pos = [self execute:SCI_POSITIONFROMPOINT withW:(uptr_t)0 withL:0];
	const sptr_t line = [self execute:SCI_LINEFROMPOSITION withW:(uptr_t)pos];
	*startPos = [self execute:SCI_POSITIONFROMLINE withW:(uptr_t)line];
	const sptr_t pos2 = [self execute:SCI_POSITIONFROMPOINT
	                            withW:(uptr_t)NSWidth(rcEditView)
	                              withL:(sptr_t)NSHeight(rcEditView)];
	const sptr_t line2 = [self execute:SCI_LINEFROMPOSITION withW:(uptr_t)pos2];
	*endPos = [self execute:SCI_GETLINEENDPOSITION withW:(uptr_t)line2];
}

// ScintillaEditView.cpp:4091-4105 getIndicatorRange — verbatim.
- (BOOL)getIndicatorRange:(NSInteger)indicatorNumber
                     from:(size_t *)from
                       to:(size_t *)to
                      cur:(size_t *)cur
{
	const size_t curPos = (size_t)[self execute:SCI_GETCURRENTPOS];
	const size_t indicMsk = (size_t)[self execute:SCI_INDICATORALLONFOR withW:(uptr_t)curPos];
	if (!(indicMsk & (1u << indicatorNumber)))
		return NO;
	const size_t startPos = (size_t)[self execute:SCI_INDICATORSTART withW:(uptr_t)indicatorNumber withL:(sptr_t)curPos];
	const size_t endPos = (size_t)[self execute:SCI_INDICATOREND withW:(uptr_t)indicatorNumber withL:(sptr_t)curPos];
	if ((curPos < startPos) || (curPos > endPos))
		return NO;
	if (from) *from = startPos;
	if (to) *to = endPos;
	if (cur) *cur = curPos;
	return YES;
}

// ScintillaEditView.cpp:692-704 (WM_KEYUP VK_PRIOR/VK_NEXT — "find
// hotspots") + GoToLineDlg.cpp:126-131 — the reference posts a synthetic
// SCN_PAINTED with wParam == LINKTRIGGERED (NppBigSwitch.cpp:2476-2477
// forwards the wParam into the SCN_PAINTED case). Tier-2: the port's
// notification bridge carries the same shape with a userInfo flag.
+ (void)notifyLinkTriggeredForView:(NppEditorView *)view
{
	// ScintillaEditView.cpp:692-704 — on Windows this is a real WM_NOTIFY to the
	// main window, and the main window's tail relays it to the plugins with the
	// LINKTRIGGERED stamp (NppBigSwitch.cpp:2476-2477). The hot-spot re-scan
	// itself keeps riding the NSNotification below.
	NppPluginsNotifyLinkTriggered((__bridge void *)view);

	[NSNotificationCenter.defaultCenter
		postNotificationName:NppEditorView.nppEditorNotification
		              object:view
		            userInfo:@{ @"code": @(SCN_PAINTED),
		                        @"linkTriggered": @YES }];
}

// ScintillaEditView.cpp:692-704 — PageUp/PageDown release re-scans the
// hotspots even when the scroll did not move (document edge). The vendored
// SCIContentView consumes keyDown: but implements no keyUp:, so the event
// reaches this view through the responder chain — the WM_KEYUP equivalent.
- (void)keyUp:(NSEvent *)event
{
	// VK_PRIOR = 33 / VK_NEXT = 34 (winuser.h); the Mac page keys' keyCodes.
	if (event.keyCode == 116 || event.keyCode == 121)
		[NppEditorView notifyLinkTriggeredForView:self];
	[super keyUp:event];
}

// ScintillaEditView.h — replaceTarget(str, start, end), verbatim.
- (void)replaceTarget:(const std::wstring &)replaceText from:(size_t)startPos to:(size_t)endPos
{
	const std::string utf8 = wstring2string(replaceText);
	[self execute:SCI_SETTARGETRANGE withW:(uptr_t)startPos withL:(sptr_t)endPos];
	[self execute:SCI_REPLACETARGET withW:(uptr_t)utf8.size() withL:(sptr_t)utf8.c_str()];
}

// ScintillaEditView.cpp setLineIndent() — verbatim (both branches).
- (void)setLineIndent:(size_t)line indent:(size_t)indent
{
	const size_t nbSelections = (size_t)[self execute:SCI_GETSELECTIONS];

	if (nbSelections == 1)
	{
		Sci_CharacterRangeFull crange = [self getSelection];
		const int64_t posBefore = [self execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)line];
		[self execute:SCI_SETLINEINDENTATION withW:(uptr_t)line withL:(sptr_t)indent];
		const int64_t posAfter = [self execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)line];
		const long long posDifference = posAfter - posBefore;
		if (posAfter > posBefore)
		{
			// Move selection on
			if (crange.cpMin >= posBefore)
				crange.cpMin += static_cast<Sci_Position>(posDifference);
			if (crange.cpMax >= posBefore)
				crange.cpMax += static_cast<Sci_Position>(posDifference);
		}
		else if (posAfter < posBefore)
		{
			// Move selection back
			if (crange.cpMin >= posAfter)
			{
				if (crange.cpMin >= posBefore)
					crange.cpMin += static_cast<Sci_Position>(posDifference);
				else
					crange.cpMin = static_cast<Sci_Position>(posAfter);
			}

			if (crange.cpMax >= posAfter)
			{
				if (crange.cpMax >= posBefore)
					crange.cpMax += static_cast<Sci_Position>(posDifference);
				else
					crange.cpMax = static_cast<Sci_Position>(posAfter);
			}
		}
		[self execute:SCI_SETSEL withW:(uptr_t)crange.cpMin withL:(sptr_t)crange.cpMax];
	}
	else
	{
		[self execute:SCI_BEGINUNDOACTION];
		for (size_t i = 0; i < nbSelections; ++i)
		{
			int64_t posStart = [self execute:SCI_GETSELECTIONNSTART withW:(uptr_t)i];
			int64_t posEnd = [self execute:SCI_GETSELECTIONNEND withW:(uptr_t)i];

			const size_t l = (size_t)[self execute:SCI_LINEFROMPOSITION withW:(uptr_t)posStart];

			const int64_t posBefore = [self execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)l];
			[self execute:SCI_SETLINEINDENTATION withW:(uptr_t)l withL:(sptr_t)indent];
			const int64_t posAfter = [self execute:SCI_GETLINEINDENTPOSITION withW:(uptr_t)l];

			const long long posDifference = posAfter - posBefore;
			if (posAfter > posBefore)
			{
				// Move selection on
				if (posStart >= posBefore)
					posStart += static_cast<Sci_Position>(posDifference);
				if (posEnd >= posBefore)
					posEnd += static_cast<Sci_Position>(posDifference);
			}
			else if (posAfter < posBefore)
			{
				// Move selection back
				if (posStart >= posAfter)
				{
					if (posStart >= posBefore)
						posStart += static_cast<Sci_Position>(posDifference);
					else
						posStart = static_cast<Sci_Position>(posAfter);
				}
				if (posEnd >= posAfter)
				{
					if (posEnd >= posBefore)
						posEnd += static_cast<Sci_Position>(posDifference);
					else
						posEnd = static_cast<Sci_Position>(posAfter);
				}
			}
			[self execute:SCI_SETSELECTIONNSTART withW:(uptr_t)i withL:(sptr_t)posStart];
			[self execute:SCI_SETSELECTIONNEND withW:(uptr_t)i withL:(sptr_t)posEnd];
		}
		[self execute:SCI_ENDUNDOACTION];
	}
}

// ScintillaEditView.cpp beginOrEndSelect() — verbatim. _beginSelectPosition
// mirrors the Windows member (ScintillaEditView.h, initial -1).
- (void)beginOrEndSelect:(BOOL)isColumnMode
{
	const sptr_t currPos = [self execute:SCI_GETCURRENTPOS];

	if (_beginSelectPosition == -1)
	{
		_beginSelectPosition = currPos;
		_beginSelectKind = isColumnMode ? 2 : 1;
	}
	else
	{
		[self execute:SCI_CHANGESELECTIONMODE
	              withW:(uptr_t)(isColumnMode ? SC_SEL_RECTANGLE : SC_SEL_STREAM)];
		[self execute:(isColumnMode ? SCI_SETANCHOR : SCI_SETSEL)
	              withW:(uptr_t)_beginSelectPosition
	              withL:(sptr_t)currPos];
		_beginSelectPosition = -1;
		_beginSelectKind = 0;
	}
}

// ScintillaEditView.h:333 — verbatim.
- (BOOL)beginEndSelectedIsStarted
{
	return _beginSelectPosition != -1;
}

// ScintillaEditView.h:334-335 — verbatim accessors (menu check state).
- (void)setBeginSelectKind:(NSInteger)kind
{
	_beginSelectKind = kind;
}

- (NSInteger)beginSelectKind
{
	return _beginSelectKind;
}

// ScintillaEditView.cpp:4459 insertNewLineAboveCurrentLine() — verbatim.
- (void)insertNewLineAboveCurrentLine
{
	const std::wstring newline = [self getEOLString];
	const std::string eol8 = wstring2string(newline);
	const intptr_t current_line = [self getCurrentLineNumber];
	if (current_line == 0)
	{
		// Special handling if caret is at first line.
		[self execute:SCI_INSERTTEXT withW:0 withL:(sptr_t)eol8.c_str()];
	}
	else
	{
		const size_t eol_length = newline.length();
		const size_t position = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)current_line] - eol_length;
		[self execute:SCI_INSERTTEXT withW:(uptr_t)position withL:(sptr_t)eol8.c_str()];
	}
	[self execute:SCI_SETEMPTYSELECTION withW:(uptr_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)current_line]];
}

// ScintillaEditView.cpp:4478 insertNewLineBelowCurrentLine() — verbatim.
- (void)insertNewLineBelowCurrentLine
{
	const std::wstring newline = [self getEOLString];
	const std::string eol8 = wstring2string(newline);
	const intptr_t line_count = [self execute:SCI_GETLINECOUNT];
	const intptr_t current_line = [self getCurrentLineNumber];
	if (current_line == line_count - 1)
	{
		// Special handling if caret is at last line.
		[self execute:SCI_APPENDTEXT withW:(uptr_t)eol8.size() withL:(sptr_t)eol8.c_str()];
	}
	else
	{
		const size_t eol_length = newline.length();
		const size_t position = eol_length
			+ (size_t)[self execute:SCI_GETLINEENDPOSITION withW:(uptr_t)current_line];
		[self execute:SCI_INSERTTEXT withW:(uptr_t)position withL:(sptr_t)eol8.c_str()];
	}
	[self execute:SCI_SETEMPTYSELECTION withW:(uptr_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)(current_line + 1)]];
}

// ScintillaEditView.cpp currentLinesUp()/currentLinesDown() — verbatim.
- (void)currentLinesUp
{
	[self execute:SCI_MOVESELECTEDLINESUP];
}

- (void)currentLinesDown
{
	[self execute:SCI_MOVESELECTEDLINESDOWN];

	// Ensure the selection is within view
	[self execute:SCI_SCROLLRANGE
	           withW:(uptr_t)[self execute:SCI_GETSELECTIONEND]
	           withL:(sptr_t)[self execute:SCI_GETSELECTIONSTART]];
}

// ScintillaEditView.cpp:344 isCharSingleQuote — verbatim.
static bool nppIsCharSingleQuote(wchar_t c)
{
	if (c == L'\'' || c == L'\u2019' || c == L'\u2018') return true;
	else return false;
}

// ScintillaEditView.cpp changeCase() — verbatim logic; the Win32 single-char
// helpers map to the C locale-independent wide-char equivalents:
// CharUpperW/CharLowerW → towupper/towlower, IsCharAlphaW → iswalpha,
// IsCharAlphaNumericW → iswalnum, IsCharLowerW → iswlower (documented
// Tier-3 mechanism mapping; both operate on single code points — the port's
// wchar_t is UTF-32, Windows' UTF-16, identical for the BMP cases these
// helpers were used with in Notepad++).
- (void)changeCase:(wchar_t *)strWToConvert nbChars:(int)nbChars caseToConvert:(TextCase)caseToConvert
{
	if (strWToConvert == nullptr || nbChars == 0)
		return;

	switch (caseToConvert)
	{
		case UPPERCASE:
		{
			for (int i = 0; i < nbChars; ++i)
				strWToConvert[i] = wchar_t(towupper(strWToConvert[i]));
			break;
		}
		case LOWERCASE:
		{
			for (int i = 0; i < nbChars; ++i)
				strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
			break;
		}
		case PROPERCASE_FORCE:
		case PROPERCASE_BLEND:
		{
			for (int i = 0; i < nbChars; ++i)
			{
				if (iswalpha(strWToConvert[i]))
				{
					// Exception for single quote and smart single quote
					if ((i < 2) ? false :
						(nppIsCharSingleQuote(strWToConvert[i - 1]) && iswalnum(strWToConvert[i - 2])))
					{
						if (caseToConvert == PROPERCASE_FORCE)
							strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
					}
					else if ((i < 1) ? true : !iswalnum(strWToConvert[i - 1]))
						strWToConvert[i] = wchar_t(towupper(strWToConvert[i]));
					else if (caseToConvert == PROPERCASE_FORCE)
						strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
				}
			}
			break;
		}
		case SENTENCECASE_FORCE:
		case SENTENCECASE_BLEND:
		{
			bool isNewSentence = true;
			bool wasEolR = false;
			bool wasEolN = false;
			for (int i = 0; i < nbChars; ++i)
			{
				if (iswalpha(strWToConvert[i]))
				{
					if (isNewSentence)
					{
						strWToConvert[i] = wchar_t(towupper(strWToConvert[i]));
						isNewSentence = false;
					}
					else if (caseToConvert == SENTENCECASE_FORCE)
					{
						strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
					}
					wasEolR = false;
					wasEolN = false;
					// An exception
					if (strWToConvert[i] == L'i' &&
						((i < 1) ? false : (::iswspace(strWToConvert[i - 1]) || strWToConvert[i - 1] == L'(' || strWToConvert[i - 1] == L'"')) &&
						((i + 1 == nbChars) ? false : (::iswspace(strWToConvert[i + 1]) || strWToConvert[i + 1] == L'\'')))
					{
						strWToConvert[i] = L'I';
					}
				}
				else if (strWToConvert[i] == L'.' || strWToConvert[i] == L'!' || strWToConvert[i] == L'?')
				{
					if ((i + 1 == nbChars) ? true : iswalnum(strWToConvert[i + 1]))
						isNewSentence = false;
					else
						isNewSentence = true;
				}
				else if (strWToConvert[i] == L'\r')
				{
					if (wasEolR)
						isNewSentence = true;
					else
						wasEolR = true;
				}
				else if (strWToConvert[i] == L'\n')
				{
					if (wasEolN)
						isNewSentence = true;
					else
						wasEolN = true;
				}
			}
			break;
		}
		case INVERTCASE:
		{
			for (int i = 0; i < nbChars; ++i)
			{
				if (iswlower(strWToConvert[i]))
					strWToConvert[i] = wchar_t(towupper(strWToConvert[i]));
				else
					strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
			}
			break;
		}
		case RANDOMCASE:
		{
			for (int i = 0; i < nbChars; ++i)
			{
				if (iswalpha(strWToConvert[i]))
				{
					if (std::rand() & true)
						strWToConvert[i] = wchar_t(towupper(strWToConvert[i]));
					else
						strWToConvert[i] = wchar_t(towlower(strWToConvert[i]));
				}
			}
			break;
		}
	}
}

// ScintillaEditView.cpp:3693 caseConvertRange() — same shape; the Win32
// MultiByteToWideChar/WideCharToMultiByte pair over the document code page
// becomes the UTF-8 ↔ UTF-32 bridge (the port's code page is always
// SC_CP_UTF8 — the identical conversion, see getText above).
- (intptr_t)caseConvertRange:(intptr_t)start end:(intptr_t)end caseToConvert:(TextCase)caseToConvert
{
	if (end <= start)
		return 0;

	std::wstring wideStr = [self getGenericTextAsString:(size_t)start end:(size_t)end];

	if (!wideStr.empty())
	{
		[self changeCase:wideStr.data() nbChars:(int)wideStr.size() caseToConvert:caseToConvert];

		const std::string mbStr = wstring2string(wideStr);

		[self execute:SCI_SETTARGETRANGE withW:(uptr_t)start withL:(sptr_t)end];
		[self execute:SCI_REPLACETARGET withW:(uptr_t)mbStr.size() withL:(sptr_t)mbStr.c_str()];

		return (start + (intptr_t)mbStr.size()) - end;
	}

	return 0;
}

// ScintillaEditView.cpp:3849 convertSelectedTextTo() — single-selection path
// verbatim. Windows runs the custom engine for multi-selection too (column
// blocks); the port's multi-selection path converts each selection with the
// same engine, walking back-to-front so the earlier positions never shift —
// the effect of Windows' sizedelta fixup (documented equivalence; the
// ColumnModeInfos machinery arrives with the column-editor phase).
- (void)convertSelectedTextTo:(TextCase)caseToConvert
{
	if ([self execute:SCI_GETSELECTIONS] > 1)
	{
		[self execute:SCI_BEGINUNDOACTION];

		const intptr_t nb = [self execute:SCI_GETSELECTIONS];
		for (intptr_t i = nb - 1; i >= 0; --i)
		{
			const intptr_t lpos = [self execute:SCI_GETSELECTIONNSTART withW:(uptr_t)i];
			const intptr_t rpos = [self execute:SCI_GETSELECTIONNEND withW:(uptr_t)i];
			[self caseConvertRange:lpos end:rpos caseToConvert:caseToConvert];
		}

		[self execute:SCI_ENDUNDOACTION];
		return;
	}

	const size_t selectionStart = (size_t)[self execute:SCI_GETSELECTIONSTART];
	const size_t selectionEnd = (size_t)[self execute:SCI_GETSELECTIONEND];

	if (selectionStart < selectionEnd)
	{
		const intptr_t delta = [self caseConvertRange:(intptr_t)selectionStart
		                                          end:(intptr_t)selectionEnd
	                                    caseToConvert:caseToConvert];
		[self execute:SCI_SETSEL withW:(uptr_t)selectionStart withL:(sptr_t)(selectionEnd + (size_t)delta)];
	}
}

// ScintillaEditView.h:592-613 — the single-selection shortcut is the pure
// Scintilla message (SCI_UPPERCASE/SCI_LOWERCASE handle every selection
// natively in Scintilla 5.x); the multi-selection branch of the Windows
// wrapper exists for older engines — mapping it to the same message is
// behaviour-identical (documented).
- (void)convertSelectedTextToUpperCase
{
	[self execute:SCI_UPPERCASE];
}

- (void)convertSelectedTextToLowerCase
{
	[self execute:SCI_LOWERCASE];
}

- (void)convertSelectedTextToNewerCase:(TextCase)caseToConvert
{
	[self convertSelectedTextTo:caseToConvert];
}

// ---- Column-mode machinery (Windows ScintillaEditView.cpp — Phase 30) ------

// ScintillaEditView.cpp:331 getNbDigits() — verbatim.
size_t nppGetNbDigits(size_t aNum, size_t base)
{
	size_t nbDigits = 0;

	do
	{
		++nbDigits;
		aNum /= base;
	} while (aNum != 0);

	return nbDigits;
}

// ScintillaEditView.cpp:3916 getColumnModeSelectInfo() — verbatim: one
// NppColumnModeInfo per Scintilla selection (column mode is a run of
// selections, one per line), direction normalized L2R/R2L with the virtual
// space counts carried through.
- (NppColumnModeInfos)getColumnModeSelectInfo
{
	NppColumnModeInfos columnModeInfos;
	if ([self execute:SCI_GETSELECTIONS] > 1) // Multi-Selection || Column mode
	{
		const intptr_t nbSel = [self execute:SCI_GETSELECTIONS];

		for (int i = 0 ; i < nbSel ; ++i)
		{
			const intptr_t absPosSelStartPerLine = [self execute:SCI_GETSELECTIONNANCHOR withW:(uptr_t)i];
			const intptr_t absPosSelEndPerLine = [self execute:SCI_GETSELECTIONNCARET withW:(uptr_t)i];
			const intptr_t nbVirtualAnchorSpc = [self execute:SCI_GETSELECTIONNANCHORVIRTUALSPACE withW:(uptr_t)i];
			const intptr_t nbVirtualCaretSpc = [self execute:SCI_GETSELECTIONNCARETVIRTUALSPACE withW:(uptr_t)i];

			if (absPosSelStartPerLine == absPosSelEndPerLine && [self execute:SCI_SELECTIONISRECTANGLE])
			{
				const bool isDirL2R = nbVirtualAnchorSpc < nbVirtualCaretSpc;
				columnModeInfos.push_back(NppColumnModeInfo(absPosSelStartPerLine, absPosSelEndPerLine, i, isDirL2R, nbVirtualAnchorSpc, nbVirtualCaretSpc));
			}
			else if (absPosSelStartPerLine > absPosSelEndPerLine) // is R2L
				columnModeInfos.push_back(NppColumnModeInfo(absPosSelEndPerLine, absPosSelStartPerLine, i, false, nbVirtualAnchorSpc, nbVirtualCaretSpc));
			else
				columnModeInfos.push_back(NppColumnModeInfo(absPosSelStartPerLine, absPosSelEndPerLine, i, true, nbVirtualAnchorSpc, nbVirtualCaretSpc));
		}
	}
	return columnModeInfos;
}

// ScintillaEditView.cpp:3627 setMultiSelections() — verbatim (restores the
// per-selection anchors/carets after a position-sorted columnReplace, plus
// the virtual-space counts when they survived).
- (void)setMultiSelections:(const NppColumnModeInfos &)cmi
{
	for (size_t i = 0, len = cmi.size(); i < len ; ++i)
	{
		if (cmi[i].isValid())
		{
			const intptr_t selStart = cmi[i]._isDirectionL2R ? cmi[i]._selLpos : cmi[i]._selRpos;
			const intptr_t selEnd = cmi[i]._isDirectionL2R ? cmi[i]._selRpos : cmi[i]._selLpos;
			[self execute:SCI_SETSELECTIONNSTART withW:(uptr_t)i withL:selStart];
			[self execute:SCI_SETSELECTIONNEND withW:(uptr_t)i withL:selEnd];
		}

		if (cmi[i]._nbVirtualAnchorSpc)
			[self execute:SCI_SETSELECTIONNANCHORVIRTUALSPACE withW:(uptr_t)i withL:cmi[i]._nbVirtualAnchorSpc];
		if (cmi[i]._nbVirtualCaretSpc)
			[self execute:SCI_SETSELECTIONNCARETVIRTUALSPACE withW:(uptr_t)i withL:cmi[i]._nbVirtualCaretSpc];
	}
}

// ScintillaEditView.cpp:3944 columnReplace(cmi, str) — verbatim: the blocks
// arrive position-sorted, so totalDiff tracks the cumulative length change;
// virtual space is materialized as spaces first (the reference's
// _nbVirtualAnchorSpc/_nbVirtualCaretSpc bookkeeping, including its use of
// the anchor count for the _selLpos shift and totalDiff, kept as-is).
- (void)columnReplace:(NppColumnModeInfos &)cmi text:(const char *)str
{
	intptr_t totalDiff = 0;
	for (size_t i = 0, len = cmi.size(); i < len ; ++i)
	{
		if (cmi[i].isValid())
		{
			const intptr_t len2beReplace = cmi[i]._selRpos - cmi[i]._selLpos;
			const intptr_t diff = std::strlen(str) - len2beReplace;

			cmi[i]._selLpos += totalDiff;
			cmi[i]._selRpos += totalDiff;
			const bool hasVirtualSpc = cmi[i]._nbVirtualAnchorSpc > 0;

			if (hasVirtualSpc) // if virtual space is present, then insert space
			{
				for (intptr_t j = 0, k = cmi[i]._selLpos; j < cmi[i]._nbVirtualCaretSpc ; ++j, ++k)
				{
					[self execute:SCI_INSERTTEXT withW:(uptr_t)k withL:(sptr_t)" "];
				}
				cmi[i]._selLpos += cmi[i]._nbVirtualAnchorSpc;
				cmi[i]._selRpos += cmi[i]._nbVirtualCaretSpc;
			}

			[self execute:SCI_SETTARGETRANGE withW:(uptr_t)cmi[i]._selLpos withL:cmi[i]._selRpos];

			[self execute:SCI_REPLACETARGET withW:(uptr_t)-1 withL:(sptr_t)str];

			if (hasVirtualSpc)
			{
				totalDiff += cmi[i]._nbVirtualAnchorSpc + (intptr_t)std::strlen(str);

				// Now there's no more virtual space
				cmi[i]._nbVirtualAnchorSpc = 0;
				cmi[i]._nbVirtualCaretSpc = 0;
			}
			else
			{
				totalDiff += diff;
			}
			cmi[i]._selRpos += diff;
		}
	}
}

// ScintillaEditView.cpp:3989 columnReplace(cmi, initial, incr, repeat, ...) —
// verbatim: the number series (repeat copies of each value), the shared
// digit width kib = max(digits(initial), digits(last)), then the same
// totalDiff/virtual-space walk with the formatted number per block. The
// reference's assert(repeat > 0) is a debug-only guard; the dialog already
// coerces 0 to 1 (columnEditor.cpp:306).
- (void)columnReplace:(NppColumnModeInfos &)cmi initial:(size_t)initial
	             incr:(size_t)incr repeat:(size_t)repeat
	             format:(NumBase)format
	             lead:(ColumnEditorParam::leadingChoice)lead
{
	// If there is no column mode info available, no need to do anything
	// (the reference's double-check comment: "a message can be shown to
	// user ... select column properly or something similar").
	if (cmi.size() == 0)
		return;

	using enum NumBase;
	bool useUppercase = false;
	int base = 10;
	if (format == BASE_16)
		base = 16;
	else if (format == BASE_08)
		base = 8;
	else if (format == BASE_02)
		base = 2;
	else if (format == BASE_16_UPPERCASE)
	{
		base = 16;
		useUppercase = true;
	}

	static constexpr int stringSize = 512;
	char str[stringSize];

	// Compute the numbers to be placed at each column.
	std::vector<size_t> numbers;

	size_t curNumber = initial;
	const size_t kiMaxSize = cmi.size();
	while (numbers.size() < kiMaxSize)
	{
		for (size_t i = 0; i < repeat; i++)
		{
			numbers.push_back(curNumber);
			if (numbers.size() >= kiMaxSize)
			{
				break;
			}
		}
		curNumber += incr;
	}

	const size_t kibEnd = nppGetNbDigits(*numbers.rbegin(), base);
	const size_t kibInit = nppGetNbDigits(initial, base);
	const size_t kib = std::max<size_t>(kibInit, kibEnd);

	intptr_t totalDiff = 0;
	const size_t len = cmi.size();
	for (size_t i = 0 ; i < len ; i++)
	{
		if (cmi[i].isValid())
		{
			const intptr_t len2beReplaced = cmi[i]._selRpos - cmi[i]._selLpos;
			const intptr_t diff = kib - len2beReplaced;

			cmi[i]._selLpos += totalDiff;
			cmi[i]._selRpos += totalDiff;

			nppVariedFormatNumber2String<char>(str, stringSize, numbers.at(i), base, useUppercase, kib, lead);

			const intptr_t va = (cmi[i]._nbVirtualAnchorSpc > cmi[i]._nbVirtualCaretSpc) ? cmi[i]._nbVirtualCaretSpc : cmi[i]._nbVirtualAnchorSpc;
			const intptr_t vc = (cmi[i]._nbVirtualAnchorSpc > cmi[i]._nbVirtualCaretSpc) ? cmi[i]._nbVirtualAnchorSpc : cmi[i]._nbVirtualCaretSpc;
			const bool hasVirtualSpc = va > 0;
			if (hasVirtualSpc) // if virtual space is present, then insert space
			{
				for (intptr_t j = 0, k = cmi[i]._selLpos; j < vc ; ++j, ++k)
				{
					[self execute:SCI_INSERTTEXT withW:(uptr_t)k withL:(sptr_t)" "];
				}
				cmi[i]._selLpos += va;
				cmi[i]._selRpos += vc;
			}
			[self execute:SCI_SETTARGETRANGE withW:(uptr_t)cmi[i]._selLpos withL:cmi[i]._selRpos];
			[self execute:SCI_REPLACETARGET withW:(uptr_t)-1 withL:(sptr_t)str];

			if (hasVirtualSpc)
			{
				totalDiff += va + (intptr_t)std::strlen(str);
				// Now there's no more virtual space
				cmi[i]._nbVirtualAnchorSpc = 0;
				cmi[i]._nbVirtualCaretSpc = 0;
			}
			else
			{
				totalDiff += diff;
			}
			cmi[i]._selRpos += diff;
		}
	}
}

// ScintillaEditView.h:637 clearIndicator() — verbatim.
- (void)clearIndicator:(NSInteger)indicatorNumber
{
	const size_t docStart = 0;
	const size_t docEnd = [self getCurrentDocLen];
	[self execute:SCI_SETINDICATORCURRENT withW:(uptr_t)indicatorNumber];
	[self execute:SCI_INDICATORCLEARRANGE withW:(uptr_t)docStart withL:(sptr_t)(docEnd - docStart)];
}

// ScintillaEditView.cpp markedTextToClipboard() — verbatim (the trailing
// str2Clipboard maps to nppStr2Clipboard).
- (void)markedTextToClipboard:(NSInteger)indiStyle doAll:(BOOL)doAll
{
	NSInteger styleIndicators[] =
	{
		SCE_UNIVERSAL_FOUND_STYLE_EXT1,
		SCE_UNIVERSAL_FOUND_STYLE_EXT2,
		SCE_UNIVERSAL_FOUND_STYLE_EXT3,
		SCE_UNIVERSAL_FOUND_STYLE_EXT4,
		SCE_UNIVERSAL_FOUND_STYLE_EXT5,
		-1  // end signifier
	};

	if (!doAll)
	{
		styleIndicators[0] = indiStyle;
		styleIndicators[1] = -1;
	}

	// vector of pairs: starting position of styled text, and styled text
	std::vector<std::pair<size_t, std::wstring>> styledVect;

	const std::wstring cr = L"\r";
	const std::wstring lf = L"\n";

	bool textContainsLineEndingChar = false;

	for (int si = 0; styleIndicators[si] != -1; ++si)
	{
		size_t pos = (size_t)[self execute:SCI_INDICATOREND withW:(uptr_t)styleIndicators[si] withL:0];
		if (pos > 0)
		{
			bool atEndOfIndic = [self execute:SCI_INDICATORVALUEAT withW:(uptr_t)styleIndicators[si] withL:0] != 0;
			size_t prevPos = pos;
			if (atEndOfIndic) prevPos = 0;

			do
			{
				if (atEndOfIndic)
				{
					std::wstring styledText = [self getGenericTextAsString:prevPos end:pos];
					if (!textContainsLineEndingChar)
					{
						if (styledText.find(cr) != std::wstring::npos ||
						    styledText.find(lf) != std::wstring::npos)
						{
							textContainsLineEndingChar = true;
						}
					}
					styledVect.push_back(std::make_pair(prevPos, styledText));
				}
				atEndOfIndic = !atEndOfIndic;
				prevPos = pos;
				pos = (size_t)[self execute:SCI_INDICATOREND withW:(uptr_t)styleIndicators[si] withL:(sptr_t)pos];
			} while (pos != prevPos);
		}
	}

	if (styledVect.size() > 0)
	{
		if (doAll)
		{
			// sort by starting position of styled text
			std::sort(styledVect.begin(), styledVect.end());
		}

		const std::wstring delim =
			(textContainsLineEndingChar && styledVect.size() > 1) ?
			L"\r\n----\r\n" : L"\r\n";

		std::wstring joined;
		for (const auto & item : styledVect)
		{
			joined += delim + item.second;
		}
		joined = joined.substr(delim.length());
		if (styledVect.size() > 1)
		{
			joined += L"\r\n";
		}

		nppStr2Clipboard(joined);
	}
}

// ScintillaEditView.cpp removeAnyDuplicateLines() — verbatim.
- (void)removeAnyDuplicateLines
{
	size_t fromLine = 0, toLine = 0;

	const size_t selStart = (size_t)[self execute:SCI_GETSELECTIONSTART];
	const size_t selEnd = (size_t)[self execute:SCI_GETSELECTIONEND];
	const bool hasLineSelection = selStart != selEnd;

	if (hasLineSelection)
	{
		const std::pair<size_t, size_t> lineRange = [self getSelectionLinesRange:-1];
		// One single line selection is not allowed.
		if (lineRange.first == lineRange.second)
		{
			return;
		}
		fromLine = lineRange.first;
		toLine = lineRange.second;
	}
	else
	{
		// No selection.
		fromLine = 0;
		toLine = (size_t)[self execute:SCI_GETLINECOUNT] - 1;
	}

	if (fromLine >= toLine)
	{
		return;
	}

	const size_t startPos = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)fromLine];
	const size_t endPos = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)toLine]
		+ (size_t)[self execute:SCI_LINELENGTH withW:(uptr_t)toLine];
	const std::wstring text = [self getGenericTextAsString:startPos end:endPos];
	std::vector<std::wstring> linesVect;
	stringSplit(text, [self getEOLString], linesVect);
	const size_t lineCount = (size_t)[self execute:SCI_GETLINECOUNT];

	const bool doingEntireDocument = toLine == lineCount - 1;
	if (!doingEntireDocument)
	{
		if (linesVect.rbegin()->empty())
		{
			linesVect.pop_back();
		}
	}

	size_t origSize = linesVect.size();
	size_t newSize = vecRemoveDuplicates(linesVect);
	if (origSize != newSize)
	{
		std::wstring joined;
		stringJoin(linesVect, [self getEOLString], joined);
		if (!doingEntireDocument)
		{
			joined += [self getEOLString];
		}
		if (text != joined)
		{
			[self replaceTarget:joined from:startPos to:endPos];
		}
	}
}

// ScintillaEditView.cpp:4500 sortLines() — verbatim (ISorter from the
// byte-identical vendored Sorters.h; throws size_t(lineIndex) on numeric
// parse failure, NppCommands.cpp:1034 catches it with the SortingError box).
- (void)sortLines:(size_t)fromLine toLine:(size_t)toLine sorter:(ISorter *)pSort
{
	if (fromLine >= toLine)
	{
		return;
	}

	const size_t startPos = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)fromLine];
	const size_t endPos = (size_t)[self execute:SCI_POSITIONFROMLINE withW:(uptr_t)toLine]
		+ (size_t)[self execute:SCI_LINELENGTH withW:(uptr_t)toLine];
	const std::wstring text = [self getGenericTextAsString:startPos end:endPos];
	std::vector<std::wstring> splitText;
	stringSplit(text, [self getEOLString], splitText);
	const size_t lineCount = (size_t)[self execute:SCI_GETLINECOUNT];
	const bool sortEntireDocument = toLine == lineCount - 1;
	if (!sortEntireDocument)
	{
		if (splitText.rbegin()->empty())
		{
			splitText.pop_back();
		}
	}
	assert(toLine - fromLine + 1 == splitText.size());
	pSort->sort(splitText);
	std::wstring joined;
	stringJoin(splitText, [self getEOLString], joined);

	if (text != joined)
	{
		[self replaceTarget:joined from:startPos to:endPos];
	}
}

// WinControls/Window.h:74 getClientRect (::GetClientRect(_hSelf, &rc)) — the
// client area's width. Cocoa: the view's own bounds (the port's fixed
// metric mapping makes 1 pt the reference's 1 px at 100% scaling).
- (NSInteger)getTextZoneWidth
{
	// ScintillaEditView.cpp:4667-4679 — client width minus the four margins.
	intptr_t marginWidths = 0;
	for (int m = 0; m < 4; ++m)
	{
		marginWidths += [self execute:SCI_GETMARGINWIDTHN withW:(uptr_t)m];
	}
	return (NSInteger)(self.bounds.size.width - marginWidths);
}

#pragma mark - Notification bridge

+ (NSNotificationName)nppEditorNotification
{
	return kNppEditorNotificationName;
}

+ (NSNotificationName)nppEditorFocusNotification
{
	return kNppEditorFocusNotificationName;
}

+ (NSNotificationName)nppEditorContextMenuItemNotification
{
	return kNppEditorContextMenuItemNotificationName;
}

- (void)setModEventMask:(NSInteger)mask
{
	[self execute:SCI_SETMODEVENTMASK withW:(uptr_t)mask];
}

#pragma mark - CallTips (Phase 42)

// The seam's record of the text FunctionCallTip just handed to SCI_CALLTIPSHOW
// (NppEditorViewEngine::showCallTip). Scintilla's CallTip::val has no getter,
// so this is the port's observation point for the parameter list, the
// "N of M" overload prefix and the description line.
- (void)noteCallTipText:(NSString *)text
{
	_lastCallTipText = [text copy];
}

- (NSString *)lastCallTipText
{
	return _lastCallTipText;
}

- (void)clearLastCallTip
{
	_lastCallTipText = nil;
}

// ScintillaCocoa creates the calltip panel itself and keeps no handle to it
// outside its own CallTip struct (ScintillaCocoa.mm:1195-1216), so the port
// finds it by its content view class — the only CallTipView on screen is the
// live calltip.
- (NSWindow *)callTipWindow
{
	static Class callTipViewClass = nil;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ callTipViewClass = NSClassFromString(@"CallTipView"); });
	if (!callTipViewClass)
		return nil;

	for (NSWindow *w in NSApp.windows)
	{
		if (![w isVisible])
			continue;
		for (NSView *v in w.contentView.subviews)
		{
			if ([v isKindOfClass:callTipViewClass])
				return w;
		}
	}
	return nil;
}

// Tier-3 mapping (docs/PLATFORM_MAPPING.md, Phase 42): the Win32 calltip is a
// WS_POPUP owned by the main window (ScintillaWin::CreateCallTipWindow,
// ScintillaWin.cxx:3178-3184, passes MainHWND()), so the owner keeps it above
// itself, it moves and vanishes with the window and it never covers another
// application's window. ScintillaCocoa's panel is free-floating at
// NSModalPanelWindowLevel + 1 — attaching it as a child at the parent's level
// reproduces all three (and the reference's own WM_SIZE/WM_MOVE handler
// cancels the calltip anyway, NppBigSwitch.cpp:838-842 / :850-854, so no
// repositioning is ever needed).
- (void)attachCallTipWindow
{
	NSWindow *parent = [self window];
	NSWindow *tip = [self callTipWindow];
	if (!parent || !tip || tip == parent)
		return;

	if (tip.parentWindow != parent)
		[parent addChildWindow:tip ordered:NSWindowAbove];
	if (tip.level != parent.level)
		tip.level = parent.level;
}

// Windows: Scintilla WM_NOTIFY → Notepad_plus::notify() (NppNotification.cpp)
// dispatches on nmhdr.code. macOS: the vendored Cocoa frontend calls
// -notification: for every SCNotification; we forward to super (frontend
// delegate + built-in behaviour) and re-broadcast to the app layer.
- (void)notification:(SCNotification *)scn
{
	[super notification:scn];

	// Phase 50 — DocumentMap::run_dlgProc's `case WM_NOTIFY: … return TRUE;`
	// (documentMap.cpp:419-459) eats every notification the map's view sends,
	// so none of them reaches Notepad_plus::notify(). Everything below this
	// guard is that app-level hop (the SCN_PAINTED handlers are
	// NppNotification.cpp:540/583, the broadcast is the dispatch), so a
	// swallowing view stops here. Scintilla's own front-end handling has already
	// run above — on Windows it happens inside the Scintilla window proc, before
	// WM_NOTIFY is ever sent.
	if (self.swallowsNotifications)
		return;

	// Windows NppNotification.cpp:540/600 — the SCN_PAINTED handler calls
	// notifyView->updateLineNumberWidth() (dynamic line-number margin width
	// tracks scroll/resize/fold changes). Ported here, inside the per-view
	// notification bridge, so every editor behaves like its Windows view
	// regardless of app-layer wiring. The full SCN_* dispatch moves to the
	// ported Notepad_plus::notify() with the buffer phases.
	if (scn->nmhdr.code == SCN_PAINTED)
	{
		[self updateLineNumberWidth];
		// Windows NppNotification.cpp:583-584 — restoreCurrentPosPostStep
		// runs on every paint (completes a wrapped-position restore, no-op
		// otherwise).
		[self restoreCurrentPosPostStep];
	}

	// scn->text carries the payload of the text-carrying notifications
	// (SCN_URIDROPPED's uri …) — Windows reads it off the WM_NOTIFY struct.
	// It is NOT NUL-terminated/valid UTF-8 for every notification
	// (SCN_MODIFIED points into the document bytes), and
	// stringWithUTF8String: returns nil for invalid UTF-8 — a nil in the
	// userInfo dictionary would throw an ObjC exception right through the
	// notifying Scintilla call, whose catch-all turns it into
	// SC_STATUS_FAILURE. Coalesce to @"".
	NSString *textStr = scn->text ? [NSString stringWithUTF8String:scn->text] : nil;

	// NppBigSwitch.cpp:2468-2481 — the WM_NOTIFY tail. The reference handles the
	// notification codes it cares about FIRST (processNotification: the dirty-flag
	// bookkeeping NppNotification.cpp:68-69, the status bar :499-502, the Function
	// List and auto-completion :504-507, the macro recorder, the calltips) and
	// hands the SCNotification to the plugin broadcast only AFTER that, then to
	// Notepad_plus::notify(). So a plugin's reaction is the last word: an
	// NPPM_SETSTATUSBAR from an SCN_UPDATEUI handler lands on top of what the host
	// just wrote, which is what plugins that show caret or selection information in
	// the bar rely on.
	//
	// The port's code-specific handling is the app-level hop below, so the relay
	// goes after it — plugins see SCN_MODIFIED, SCN_UPDATEUI, SCN_SAVEPOINTREACHED
	// … exactly as they do on Windows, reading the real struct (position,
	// modificationType, ch, text), and after the host's own pass over the same
	// document state. The Document Map's swallowsNotifications guard above stops
	// its notifications from reaching either hop, matching its
	// `case WM_NOTIFY: return TRUE;`.
	// The app-level hop's payload — every field the reference reads off the
	// WM_NOTIFY struct, carried as a dictionary because the port's code-specific
	// handling lives in the app-level subscribers rather than in one big switch.
	NSDictionary *hop = @{
		@"code"            : @(scn->nmhdr.code),
		@"position"        : @(scn->position),
		@"modifiers"       : @(scn->modifiers),
		// Phase 24 — SCN_MODIFIED's change mask, read by
		// the snapshot-mode backup bookkeeping
		// (NppNotification.cpp:73 setModifiedStatus).
		@"modType"         : @(scn->modificationType),
		// Phase 33 — SCN_MARGINCLICK/SCN_MARGINRIGHTCLICK's
		// margin index (NppNotification.cpp:162/187).
		@"margin"          : @(scn->margin),
		// Phase 40 — SCN_CHARADDED's character (UTF-32 code
		// point on the UTF-8 document, Editor::NotifyChar)
		// and SCN_AUTOCSELECTION's completion method
		// (NppNotification.cpp:221/645/652).
		@"ch"              : @(scn->ch),
		@"completionMethod": @(scn->listCompletionMethod),
		// Phase 43 — SCN_MACRORECORD's recorded message triple
		// (NppNotification.cpp:567-573). lParam is a pointer for
		// the text-carrying messages: posting is synchronous, so
		// the observer reads (and copies) it before the
		// notification returns, exactly like the Windows
		// WM_NOTIFY's LPARAM. Unused by every other code.
		@"sciMessage"      : @(scn->message),
		@"sciWParam"       : @(scn->wParam),
		@"sciLParam"       : @(scn->lParam),
		@"text"            : textStr ? textStr : @""
	};

	[NSNotificationCenter.defaultCenter postNotificationName:kNppEditorNotificationName
	                                                  object:self
	                                                userInfo:hop];

	// The plugin broadcast — after the host's hop, see the comment above.
	NppPluginsNotifyScintilla(scn);
}

@end
