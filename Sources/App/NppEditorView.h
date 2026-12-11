// NppEditorView.h — Notepad++ editor view: the macOS equivalent of the Windows
// class `ScintillaEditView` (PowerEditor/src/ScintillaComponent/ScintillaEditView.h).
//
// Windows: `ScintillaEditView : public Window` wraps the Scintilla HWND and
// exposes the typed API every other Notepad++ module calls (`execute()`,
// selection helpers, undo helpers, input policy). The Scintilla *engine* is the
// same on both platforms; only the wrapper mechanism differs.
//
// macOS: `NppEditorView : ScintillaView` (the vendored Scintilla 5.6.9 Cocoa
// frontend). Method names mirror the Windows class for 1:1 traceability of the
// later phases that port its call sites (Buffer, Finder, NppCommands, status
// bar …). Port tier 4 (wrapper recreation) + tier 2 (portable method bodies
// copied from ScintillaEditView.cpp, line references in comments).
//
// Phase 6 covered: message dispatch, text get/insert/replace, undo/redo incl.
// batch grouping, the selection API, the C0 control-character input filter,
// and the notification bridge.
// Phase 7 adds: the 1:1 editor configuration — `configureEditor` (Windows
// init() static config), `applyScintillaViewParams` (Notepad_plus::configView
// static sequence), margins, fold markers, caret/selection/margin colours via
// `performGlobalStyles`, EOL/whitespace/wrap-symbol display, and the style
// application helpers (`setStyle:`/`setSpecialStyle:`).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#import "ScintillaView.h"   // vendored Cocoa frontend (Vendor/scintilla/cocoa)
#import "Scintilla.h"       // SCI_/SCN_/SC_ constants (vendored 5.6.9)

#include "NppConstants.h"            // folderStyle, lineWrapMethod (NppCore)
#include "NppGlobalStyles.h"         // NppStyle, NppStyleArray (NppCore)

struct Lang;                         // NppAppDefaults.h (setTabSettings:)
#include "NppScintillaViewParams.h"  // ScintillaViewParams (NppCore)
#include "Parameters.h"              // ColumnEditorParam (NppCore, Phase 30)
#include "Buffer.h"                  // Buffer/BufferID/FileManager + the abstract
                                     // ScintillaEditView seam (NppCore, Phase 9)

NS_ASSUME_NONNULL_BEGIN

// ---- Notepad++ editor constants (Windows ScintillaEditView.h, verbatim) ----
// NB_FOLDER_STATE + the MARK_BOOKMARK/MARK_HIDELINESBEGIN/MARK_HIDELINESEND
// marker slots moved to NppCore/include/NppScintillaEditView.h (Phase 24 —
// session bookmarks need them on the core side); they stay visible here via
// Buffer.h → the seam header. :239-240 — indicator slots reserved by Notepad++.
#define URL_INDIC 8 // Windows: #define URL_INDIC 8 (resource.h:484 note)
inline constexpr int FINDDLG_HIGHLIGHT_INDIC = 30;

// ---- Column-mode machinery (Windows ScintillaEditView.h — Phase 30) --------

// ScintillaEditView.h:194-212 ColumnModeInfo — one block of a rectangular /
// multi-selection, verbatim (order = the Scintilla selection index; the
// virtual-space counts feed the "beyond the line end" column math).
struct NppColumnModeInfo {
	intptr_t _selLpos = 0;
	intptr_t _selRpos = 0;
	intptr_t _order = -1; // 0 based index
	bool _isDirectionL2R = true;
	intptr_t _nbVirtualAnchorSpc = 0;
	intptr_t _nbVirtualCaretSpc = 0;

	NppColumnModeInfo() = default;
	NppColumnModeInfo(intptr_t lPos, intptr_t rPos, intptr_t order, bool isL2R = true,
	                  intptr_t vAnchorNbSpc = 0, intptr_t vCaretNbSpc = 0)
		: _selLpos(lPos), _selRpos(rPos), _order(order), _isDirectionL2R(isL2R),
		  _nbVirtualAnchorSpc(vAnchorNbSpc), _nbVirtualCaretSpc(vCaretNbSpc)
	{}

	bool isValid() const {
		return (_order >= 0 && _selLpos >= 0 && _selRpos >= 0 && _selLpos <= _selRpos);
	}
};

// ScintillaEditView.h:215-229 — the two vector sorters, verbatim.
struct NppSortInSelectOrder {
	bool operator() (const NppColumnModeInfo & l, const NppColumnModeInfo & r) {
		return (l._order < r._order);
	}
};

struct NppSortInPositionOrder {
	bool operator() (const NppColumnModeInfo & l, const NppColumnModeInfo & r) {
		return (l._selLpos < r._selLpos);
	}
};

typedef std::vector<NppColumnModeInfo> NppColumnModeInfos;

// ScintillaEditView.cpp:331 getNbDigits — verbatim.
size_t nppGetNbDigits(size_t aNum, size_t base);

// ScintillaEditView.h:93-189 variedFormatNumber2String — verbatim (the
// binary digit loop, the octal/hex stream formats, then the leading
// none/zero/space fill). Returns NULL on the reference's guards, hence the
// _Null_unspecified pointer annotations (the template is generic over
// char/wchar_t, so the assume-nonnull region cannot type it).
template<typename T>
T *_Null_unspecified nppVariedFormatNumber2String(T *_Null_unspecified str, size_t strLen,
                                size_t number, size_t base,
                                bool useUpper, size_t nbDigits,
                                ColumnEditorParam::leadingChoice lead)
{
	if (nbDigits == 0 || nbDigits >= strLen) return NULL;

	//
	// Reset the output string
	//
	memset(str, 0, sizeof(T) * strLen);

	//
	// Form number string according its base
	//
	std::string numberStr;

	if (base == 2)
	{
		std::string tmpStr;
		size_t aNum = number;
		do
		{
			tmpStr += aNum % 2 ? "1" : "0";
			aNum = aNum / 2;

		} while (aNum != 0);

		size_t i = 0;
		size_t j = tmpStr.length() - 1;
		for (; i < tmpStr.length(); ++i, --j)
		{
			numberStr += tmpStr[j];
		}
	}
	else if (base == 8)
	{
		std::stringstream stream;
		stream << std::oct << number;
		numberStr = stream.str();
	}
	else if (base == 16)
	{
		std::stringstream stream;
		if (useUpper)
			stream << std::uppercase;
		stream << std::hex << number;
		numberStr = stream.str();
	}
	else //if (base == 10)
	{
		numberStr = std::to_string(number);
	}

	size_t numberStrLen = numberStr.length();
	size_t noneUsedZoneLen = nbDigits - numberStrLen;

	size_t nbStart = 0;
	size_t nbEnd = 0;

	size_t noneUsedStart = 0;
	size_t noneUsedEnd = 0;

	T noUsedSymbol = ' ';

	//
	// Determine leading zero/space or none
	//
	using enum ColumnEditorParam::leadingChoice;
	if (lead == spaceLeading)
	{
		noneUsedStart = 0;
		noneUsedEnd = nbStart = noneUsedZoneLen;
		nbEnd = nbDigits;
	}
	else if (lead == zeroLeading)
	{
		noUsedSymbol = '0';

		noneUsedStart = 0;
		noneUsedEnd = nbStart = noneUsedZoneLen;
		nbEnd = nbDigits;
	}
	else //if (lead != noneLeading)
	{
		nbStart = 0;
		nbEnd = noneUsedStart = numberStrLen;
		noneUsedEnd = nbDigits;
	}

	//
	// Fill str with the correct position
	//
	size_t i = 0;
	for (size_t k = nbStart; k < nbEnd; ++k)
		str[k] = numberStr[i++];

	size_t j = 0;
	for (j = noneUsedStart; j < noneUsedEnd; ++j)
		str[j] = noUsedSymbol;

	return str;
}

// Margin indices — Windows ScintillaEditView.cpp:70-73 (_SC_MARGE_* statics).
enum NppMarginNumber {
	NppMarginLineNumber    = 0, // _SC_MARGE_LINENUMBER
	NppMarginSymbol        = 1, // _SC_MARGE_SYMBOL     (bookmark / hide-lines)
	NppMarginChangeHistory = 2, // _SC_MARGE_CHANGEHISTORY
	NppMarginFolder        = 3, // _SC_MARGE_FOLDER
};

// NppParameters::getSVP() — the live ScintillaViewParams block, i.e.
// NppParameters::_svp (Parameters.h:1827). Since Phase 52 it is the reference's
// own member: config.xml's <GUIConfig name="ScintillaPrimaryView"> chapter
// feeds it (feedScintillaParam), Preferences ▸ Margins/Border/Edge mutates it,
// and the views (configure/apply) plus the dual-view manager (IDM_VIEW_ZOOM_SYNC
// toggles _zoomSync on it, NppCommands.cpp:2786) read it — one instance.
ScintillaViewParams & nppSharedSvp();

@interface NppEditorView : ScintillaView

// ---- Core message dispatch -------------------------------------------------
// Windows: ScintillaEditView::execute(UINT Msg, WPARAM=0, LPARAM=0) const
// (same try/catch → -1 guard semantics as the Windows inline method).
- (sptr_t)execute:(unsigned int)msg;
- (sptr_t)execute:(unsigned int)msg withW:(uptr_t)wParam;
- (sptr_t)execute:(unsigned int)msg withW:(uptr_t)wParam withL:(sptr_t)lParam;

// ---- Document text ---------------------------------------------------------
// Windows: getCurrentDocLen() / SetText / getGenericTextAsString /
//          insertGenericTextFrom / replaceSelWith.
- (size_t)getCurrentDocLen;
- (NSString *)getText;
- (void)setText:(NSString *)text;
- (void)appendText:(NSString *)text;
- (void)insertText:(NSString *)text atPosition:(NSInteger)position; // -1 == current pos
- (void)replaceSelWith:(NSString *)replaceText;

// ScintillaEditView.h:313 addGenericText (ScintillaEditView.cpp:2925-2931) —
// SCI_ADDTEXT with the UTF-8 byte length. Same visible effect as
// insertText:atPosition:-1 (SCI_INSERTTEXT), but the *macro chain* records the
// message id, and Notepad_plus::command()'s date/time tail (NppCommands.cpp
// :4631-4647, Phase 43) only recognizes the SCI_REPLACESEL + SCI_ADDTEXT pair
// it is meant to drop — so the inserters that the reference builds out of
// replaceSelSimple + addGenericText must use this one.
- (void)addGenericText:(NSString *)text;

// ---- Undo / Redo -----------------------------------------------------------
// The Cocoa frontend implements the `undo:`/`redo:` responder actions and
// `canUndo`/`canRedo` on its inner SCIContentView (first responder,
// NSUndoManager target) plus `validateUserInterfaceItem:` — the macOS
// mechanism equivalent to Windows Notepad_plus::checkUndoState(). The wrapper
// forwards canUndo/canRedo so app logic can query the same state.
- (BOOL)canUndo;
- (BOOL)canRedo;
// Windows: IDM_EDIT_UNDO → execute(WM_UNDO), IDM_EDIT_REDO → execute(SCI_REDO)
// (NppCommands.cpp:477/486); SCI_EMPTYUNDOBUFFER / SCI_SETUNDOCOLLECTION;
// SCI_BEGINUNDOACTION/SCI_ENDUNDOACTION batch grouping (ScintillaEditView.cpp
// :3532/:3581 etc.).
//
// The Cocoa frontend already supplies the responder actions `undo:`/`redo:`
// and `canUndo`/`canRedo` + `validateUserInterfaceItem:` — the macOS mechanism
// equivalent to Windows `Notepad_plus::checkUndoState()`
// (enableCommand(IDM_EDIT_UNDO, SCI_CANUNDO…)). Reuse those; the methods below
// are the plain entry points for app logic.
- (void)performUndo;
- (void)performRedo;
- (void)emptyUndoBuffer;
- (void)setUndoCollection:(BOOL)collectFlag;
- (void)beginUndoAction;
- (void)endUndoAction;

// ---- Selection -------------------------------------------------------------
// Windows: getSelection()/hasSelection()/getSelectedTextToWChar()/
// expandWordSelection()/getWordRange()/getUnicodeSelectedLength()/
// getSelectionLinesRange()/getSelectedCharsAndLinesCount().
// Positions are Scintilla byte positions (document code page is UTF-8).
- (Sci_CharacterRangeFull)getSelection;
- (BOOL)hasSelection;
- (void)setSelectionStart:(NSInteger)startPos end:(NSInteger)endPos;
- (void)selectAllText;
// Port of getSelectedTextToWChar(bool expand, Sci_Position* selCharNumber).
- (NSString *)getSelectedTextToNSString:(BOOL)expand
                          selCharNumber:(nullable NSInteger *)selCharNumber;
- (BOOL)expandWordSelection;
- (std::pair<size_t, size_t>)getWordRange;
- (size_t)getUnicodeSelectedLength;
- (std::pair<size_t, size_t>)getSelectionLinesRange:(NSInteger)selectionNumber; // -1 == main
- (std::pair<size_t, size_t>)getSelectedCharsAndLinesCount;
- (std::pair<size_t, size_t>)getSelectedCharsAndLinesCountWithMaxSelections:(long long)maxSelectionsForLineCount;

// Phase 29 — raw byte accessors for the Paste Special binary commands and
// the Find Characters in Range byte scan (see .mm). selectedBytes is the
// selection's exact document bytes (invalid UTF-8 kept); documentBytes the
// whole document; addBytes: SCI_ADDTEXT of a byte buffer.
- (NSData *)selectedBytes;
- (NSData *)documentBytes;
- (void)addBytes:(const char *)bytes length:(size_t)len;

// ---- Input policy ----------------------------------------------------------
// Windows: WM_CHAR filter in ScintillaEditView::wndProc —
//   "prevent 'control characters' from being entered in text"
//    if (_npcNoInputC0 && (wParam <= 31 || wParam == 127)) return 0;
// Default from Parameters.h:936 `bool _npcNoInputC0 = true;` (the Preferences
// toggle itself arrives in Phase 43). Implemented on the inner
// NppEditorContentView — the view that actually receives keys — mirroring how
// the Windows code subclasses the Scintilla window procedure. See .mm.
@property (nonatomic) BOOL noInputC0;

// svp._rightClickKeepsSelection (Preferences ▸ Editing 1, Phase 54) — the
// right-click/caret-collapse policy on the inner content view (see the
// rightMouseDown: port in the .mm). Factory default NO.
@property (nonatomic) BOOL rightClickKeepsSelection;

// The inner SCIContentView: first responder and key-input target. Exposed for
// later phases (cursors Phase 18, dark mode Phase 55) and the Phase-6 test.
- (SCIContentView *)editorContentView;

// WinControls/Window.h:97 grabFocus — ::SetFocus(_hSelf). Cocoa: the inner
// SCIContentView is the window's key-input first responder (used by the
// dual-view switch, Notepad_plus::switchEditViewTo).
- (void)grabFocus;

// macOS Edit-menu "Delete" (forward delete) — Cocoa responder necessity,
// mapped to SCI_CLEAR (see .mm). Windows: the key goes straight to Scintilla.
- (void)delete:(id)sender;

// ---- Editor configuration (Phase 7) ----------------------------------------
// The 1:1 port of the Windows editor configuration. Startup call order mirrors
// the Windows code path:
//   configureEditor          ← ScintillaEditView::init() static block
//                              (ScintillaEditView.cpp:395-478)
//   applyScintillaViewParams ← Notepad_plus::configView() static sequence
//                              (Notepad_plus.cpp:353-460); internally runs
//                              applyGlobalEditorStyles + performGlobalStyles,
//                              as Windows runs defineDocType + 
//                              performGlobalStyles there.
- (void)configureEditor;
- (void)applyScintillaViewParams;
// The "All the global styles should put here" tail of defineDocType
// (ScintillaEditView.cpp:2158-2178: STYLE_DEFAULT + SCI_STYLECLEARALL +
// INDENTGUIDE/BRACELIGHT/BRACEBAD/LINENUMBER). Phase 36 replaces the call
// inside applyScintillaViewParams with the full defineDocType(langType).
- (void)applyGlobalEditorStyles;

// ScintillaEditView.h:71-80 — the setLexer() keyword-list mask, verbatim.
enum {
	LIST_NONE = 0,
	LIST_0 = 1,   LIST_1 = 2,   LIST_2 = 4,
	LIST_3 = 8,   LIST_4 = 16,  LIST_5 = 32,
	LIST_6 = 64,  LIST_7 = 128, LIST_8 = 256,
};

// Full defineDocType port (ScintillaEditView.cpp:1753-2191): the global-
// styles head (STYLE_DEFAULT + SCI_STYLECLEARALL), the 10 setSpecialIndicator
// find/tag defaults, the per-language lexer switch (the complex installers +
// the simple setLexer() one-liners of ScintillaEditView.h) with the keyword
// pipeline (makeStyle seam → concatToBuildKeywordList → the langs.model.xml
// table), the global-styles tail, setTabSettings(Lang) and the per-language
// indent-guide mode. bufferUpdated(BufferChangeLanguage) and activateBuffer
// run it, exactly where Windows runs defineDocType.
- (void)defineDocType:(LangType)langType;

// ScintillaEditView::styleChange (:2324-2332, Phase 39) — the UDL style
// popup's live preview: save the top document line, re-run defineDocType +
// restyle, restore the top line. The styler dialog calls it after every
// color/font change while the affected buffer is L_USER.
- (void)styleChange;

// ScintillaEditView.h:738 — the keyword-list installer behind every simple
// lexer one-liner (setLexerFromLangID + makeStyle + the LIST_* keyword
// sets). Public for setSearchResultLexer's setLexer(L_SEARCHRESULT,
// LIST_NONE) path (Finder::setFinderStyle, FindReplaceDlg.cpp:6338).
- (void)setLexer:(LangType)langType whichList:(int)whichList;

// ScintillaEditView.cpp:1583 — the per-language styler table application
// (nppGetLexerStylerByName seam → setStyle: per entry + the styler-side
// keywords into keywordArray[], when non-null).
- (void)makeStyle:(LangType)langType keywordArray:(const char* _Nullable * _Nullable)keywordArray;

// ScintillaEditView.h:663/1119 — verbatim statics (fold-margin visibility +
// the Python-like indent-guide lexer set).
+ (BOOL)isNeededFolderMargin:(LangType)typeDoc;
+ (BOOL)isPythonStyleIndentation:(LangType)typeDoc;

// ScintillaEditView.cpp:1649-1657 setWordChars (+ the restoreDefault/
// addCustom halves, :1608/:1612, and the _defaultCharList capture of
// init():510-522). activateBuffer runs it right after defineDocType
// (ScintillaEditView.cpp:2378) — the per-view word-characters follow the
// GUI mode (default list vs. default + customWordChars).
- (void)setWordChars;

// Windows ScintillaEditView::setTabSettings (ScintillaEditView.cpp:4440) —
// the per-language tab overrides (Lang::setTabInfo of the langs.model.xml
// tabSettings attribute) with the NppGUI defaults as fallback. Runs at the
// defineDocType tail (:2180).
- (void)setTabSettings:(Lang *)lang;
// Windows ScintillaEditView.cpp:3177 — element colours, fold/marker colours,
// change-history colours, whitespace/EOL colours from the global style table.
- (void)performGlobalStyles;

// Style application — Windows setStyle()/setSpecialStyle()
// (ScintillaEditView.cpp:866-944/900-944).
- (void)setStyle:(const NppStyle &)styleToSet;
- (void)setSpecialStyle:(const NppStyle &)styleToSet;
// Windows ScintillaEditView.h:697 — setElementColour(element, color|0xFF000000).
- (void)setElementColour:(NSInteger)element color:(uint32_t)color;

// Margins — Windows showMargin()/updateLineNumbersMargin()/
// updateLineNumberWidth() (ScintillaEditView.h:564, .cpp:3045/3585).
- (void)showMargin:(NppMarginNumber)whichMargin shown:(BOOL)willBeShown;
// ScintillaEditView.h:385-387 — hasMarginShown, verbatim. NppBigSwitch.cpp:4174-
// 4194 (NPPM_INTERNAL_LINENUMBER / NPPM_INTERNAL_SYMBOLMARGIN) reads it to turn
// the message into a *toggle*, which is what Preferences ▸
// Margins/Border/Edge posts.
- (BOOL)hasMarginShown:(NppMarginNumber)whichMargin;
// ScintillaEditView.cpp:3067 — 9pt change-history margin (Windows DPI scale 1).
- (void)showChangeHistoryMargin:(BOOL)willBeShown;
- (void)updateLineNumbersMargin:(BOOL)forcedToHide;
- (void)updateLineNumberWidth;

// Preferences ▸ Margins/Border/Edge runtime effects (Phase 52) — the per-view
// halves of the three main-window messages that touch Scintilla directly. The
// NppBigSwitch handlers they mirror send to both views; the dispatcher does that
// half (see NppCommandDispatcher's Phase-52 seam).
// NppBigSwitch.cpp:3891-3949 (NPPM_INTERNAL_EDGEMULTISETSIZE).
- (void)applyEdgeMultiSetSize;
// NppBigSwitch.cpp:4075-4092 (NPPM_INTERNAL_UPDATETEXTZONEPADDING), the
// not-in-distraction-free branch: the port has no distraction-free view yet
// (IDM_VIEW_DISTRACTIONFREE is the Phase-45 stub), so this is the only branch.
- (void)updateTextZonePadding;
// NppBigSwitch.cpp:3632-3669 (NPPM_INTERNAL_ENABLECHANGEHISTORY), the SCI_*
// part. The handler's stopActionUntilNextSession static and its enableCommand
// trio stay with the dispatcher, which owns the menu.
- (void)applyChangeHistoryState;

// Fold markers — Windows setMakerStyle()/defineMarker()/getFoldColor()
// (ScintillaEditView.h:392/1137, .cpp:4649).
- (void)setMakerStyle:(folderStyle)style;
- (void)defineMarker:(int)marker type:(int)markerType
				fore:(uint32_t)fore back:(uint32_t)back foreActive:(uint32_t)foreActive;

// View display toggles — Windows showIndentGuideLine()/wrap()/setWrapMode()/
// showEOL()/showWSAndTab()/setWhitespaceSize()/showWrapSymbol()/
// setBorderEdge() (ScintillaEditView.h:489-504, .cpp:3479/4620).
- (void)showIndentGuideLine:(BOOL)willBeShown;
- (void)wrap:(BOOL)willBeWrapped;
- (void)setWrapMode:(lineWrapMethod)meth;
- (void)showEOL:(BOOL)willBeShown;
- (void)showWSAndTab:(BOOL)willBeShown;
- (void)setWhitespaceSize;
- (void)showWrapSymbol:(BOOL)willBeShown;
- (void)setBorderEdge:(BOOL)doWithBorderEdge;

// View display state queries — the View-menu check sources (Windows
// ScintillaEditView.h:425 isShownSpaceAndTab / :433 isShownEol / :439
// isShownNpc / :471 isShownCcUniEol (both static — they read the shared
// ScintillaViewParams) / :486 isShownIndentGuide / :497
// isWrapSymbolVisible); staticCheckMenuAndTB (Notepad_plus.cpp:5358) runs
// exactly these for the initial menu checks.
- (BOOL)isShownSpaceAndTab;
- (BOOL)isShownEol;
- (BOOL)isShownNpc;
- (BOOL)isShownCcUniEol;
- (BOOL)isShownIndentGuide;
- (BOOL)isWrapSymbolVisible;
// ScintillaEditView.h:476 showInvisibleChars — the four-branch "All
// Characters" helper (NPC + CcUniEOL + WS/Tab + EOL).
- (void)showInvisibleChars:(BOOL)willBeShown;

// Non-printing representation — Windows setCRLF()/setNpcAndCcUniEOL()
// (ScintillaEditView.cpp:1659/1708). color == -1 → look up the custom colour
// from the global style table (the performGlobalStyles path).
- (void)setCRLF:(long)color;
- (void)setNpcAndCcUniEOL:(long)color;

// ---- Buffer association (Phase 9) --------------------------------------------
// macOS port of the Windows ScintillaEditView buffer membership
// (ScintillaEditView.h:649-651, .cpp:2194/2317/2456/2706): the view's current
// Buffer and the startup path that registers the view's default document as
// one. NppCore talks to this view through the abstract seam
// (NppScintillaEditView.h) via -nppEngine — the same identity Windows passes
// as `ScintillaEditView*`.

// ScintillaEditView.h:252 — ctor parameter (default false; Notepad_plus
// constructs the two edit views with true). Main-zone views get the "new N"
// untitled title from bufferFromDocument; auxiliary views do not.
@property (nonatomic) BOOL isMainEditZone;

// ScintillaEditView.h:649-651 — current buffer accessors.
- (BufferID)getCurrentBufferID;
- (Buffer *)getCurrentBuffer;
- (void)setCurrentBuffer:(Buffer *)buf2set;

// C++ adapter implementing the NppCore abstract seam for this view:
// execute() → -execute:withW:withL:, isVisible() → window visibility (the
// hidden scratch view reports false, like Windows' hidden scratchTilla).
// Lifetime = the view's; pass it wherever NppCore expects a
// ScintillaEditView* (FileManager::init, addBufferReference, referees).
- (ScintillaEditView *)nppEngine;

// ScintillaEditView::attachDefaultDoc (ScintillaEditView.cpp:2194) — run once
// per edit view after FileManager::init: SCI_ADDREFDOCUMENT +
// FileManager::bufferFromDocument + addBufferReference +
// bufferUpdated(BufferChangeMask).
- (BufferID)attachDefaultDoc;

// ScintillaEditView::bufferUpdated (ScintillaEditView.cpp:2456) — sync the
// view to buffer changes; driven by the app host from
// Notepad_plus::notifyBufferChanged's fan-out (Notepad_plus.cpp:6815).
- (void)bufferUpdated:(Buffer *)buffer mask:(int)mask;

// ScintillaEditView::restyleBuffer (ScintillaEditView.cpp:2317).
- (void)restyleBuffer;

// ScintillaEditView::foldAll (ScintillaEditView.cpp:2706); YES = fold_expand.
// Windows' hideMarkedLines(0, true) on expand lands with the fold/hide
// phases (30+).
- (void)foldAll:(BOOL)expand;

// ScintillaEditView::fold (ScintillaEditView.cpp:2654) — toggle one fold
// header to `mode` (fold_expand/fold_collapse). shouldBeNotified posts the
// SCN_FOLDINGSTATECHANGED notification the app layer's docMap fold sync
// consumes (Notepad_plus::notify :666-687, Phase 50), keeping the reference's
// third argument 1:1 at every call site.
- (void)fold:(size_t)line mode:(bool)mode notify:(BOOL)shouldBeNotified;
// ScintillaEditView.h:623 isFolded.
- (BOOL)isFolded:(size_t)line;

// ScintillaEditView.cpp:2587 foldLevel — collapse (mode = fold_collapse) or
// expand (fold_expand) every fold header at the given 0-based level;
// indentation-based lexers (isFoldIndentationBased, .cpp:2509) take the
// foldIndentationBasedLevel path (.cpp:2541) instead.
- (void)foldLevel:(int)level2Collapse expand:(BOOL)mode;
// ScintillaEditView.cpp:2628 foldCurrentPos + :2634 isCurrentLineFolded.
- (void)foldCurrentPos:(BOOL)mode;
- (BOOL)isCurrentLineFolded;

// ---- Margin clicks (Phase 33, SCN_MARGINCLICK dispatch) --------------------
// ScintillaEditView.cpp:3086 marginClick — the fold-margin click handler the
// reference runs from NppNotification.cpp:163 (the reference sets
// SCI_SETAUTOMATICFOLD to SHOW|CHANGE only, so the Scintilla core never folds
// on click itself and always sends SCN_MARGINCLICK for the folder margin):
// plain click toggles one header, Shift expands all children, Ctrl toggles
// the whole subtree (ScintillaEditView.cpp:3125 expand, verbatim — its
// hideMarkedLines(0, true) tail re-applies the hidden sections on expand).
- (void)marginClick:(intptr_t)position modifiers:(int)modifiers;
// ScintillaEditView.cpp:3125 expand — recursive subtree expand/collapse over
// the fold headers; `line` advances past the walked subtree like the
// reference's size_t& parameter.
- (void)expand:(size_t *)line doExpand:(bool)doExpand force:(bool)force
	 visLevels:(intptr_t)visLevels level:(intptr_t)level;

// ---- Hide Lines (Phase 13, View menu) --------------------------------------
// ScintillaEditView.cpp:4130 hideLines — the Alt+H command: bracket the
// selection with MARK_HIDELINESBEGIN/END markers (merging adjacent hidden
// sections like Windows) then Buffer::setHideLineChanged(true, startMarker).
- (void)hideLines;
// ScintillaEditView.cpp:4236/4333 hideMarkedLines()/showHiddenLines() — the
// marker-driven visibility walk (fold-header skip included).
- (void)hideMarkedLines:(size_t)searchStart toEndOfDoc:(BOOL)toEndOfDoc;
- (void)showHiddenLines:(size_t)searchStart toEndOfDoc:(BOOL)toEndOfDoc doDelete:(BOOL)doDelete;
// ScintillaEditView.cpp:4249 notifyHidelineMarkers — the Buffer::
// setHideLineChanged referee callback (only for the view's current buffer).
- (void)notifyHidelineMarkers:(Buffer *)buf isHide:(BOOL)isHide location:(size_t)location del:(BOOL)del;
// ScintillaEditView.cpp:4404 restoreHiddenLines — re-apply every hidden
// section after a document switch / fold pass (activateBuffer tail).
- (void)restoreHiddenLines;
// ScintillaEditView.cpp:4221 hidelineMarkerClicked — a symbol-margin click
// that lands on a MARK_HIDELINESBEGIN/END marker re-shows that hidden section
// (through Buffer::setHideLineChanged) instead of toggling a bookmark; YES =
// the click was consumed by the hide-lines machinery.
- (BOOL)hidelineMarkerClicked:(intptr_t)lineNumber;

// Text direction — ScintillaEditView.cpp:4536 isTextDirectionRTL / :4542
// changeTextDirection. Windows flips WS_EX_LAYOUTRTL on the Scintilla HWND
// and swaps the caret-movement command keys (SCI_ASSIGNCMDKEY). The port
// keeps the command-key swap verbatim (pure Scintilla, honoured by the
// Cocoa frontend key map — RTL navigation is 1:1) and tracks the direction
// in a view flag; the WS_EX_LAYOUTRTL pixel mirror has no Cocoa Scintilla
// frontend equivalent — documented visual delta (PLATFORM_MAPPING).
- (BOOL)isTextDirectionRTL;
- (void)changeTextDirection:(BOOL)isRTL;

// ---- Document switching (Phase 10) -------------------------------------------
// ScintillaEditView::activateBuffer (ScintillaEditView.cpp:2346) — swap the
// view to another buffer: save the outgoing position + fold states, swap
// _currentBufferID/_currentBuffer, SCI_SETDOCPOINTER between mod-event-mask
// guards, re-apply styles, restore fold states + position + hidden lines +
// CRLF + change-history flag. `force` = the Windows forceApplyHilite.
- (void)activateBuffer:(BufferID)buffer force:(BOOL)force;

// ScintillaEditView.cpp:2210/2238/2267 — per-view caret/selection/scroll
// memory, stored in the Buffer's per-referee Position slots.
- (void)saveCurrentPos;
- (void)restoreCurrentPosPreStep;
// Runs on every SCN_PAINTED (Windows NppNotification.cpp:583) — finishes the
// scroll when wrapping delayed the restore.
- (void)restoreCurrentPosPostStep;
// ScintillaEditView.h:679 — performPostReload / wrap-restore plumbing.
- (BOOL)isWrapRestoreNeeded;
- (void)setWrapRestoreNeeded:(BOOL)isWrapRestoreNeeded;
- (void)setPositionRestoreNeeded:(BOOL)needed;

// ScintillaEditView.cpp:2414/2432 — fold-state capture/apply around a
// document switch (SCI_CONTRACTEDFOLDNEXT walk).
- (void)getCurrentFoldStates:(std::vector<size_t> &)lineStateVector;
- (void)syncFoldStateWith:(const std::vector<size_t> &)lineStateVectorNew;

// ScintillaEditView.h:444 maintainStateForNpc — re-assert the non-printing
// representation after a document switch (SCI_CLEARALLREPRESENTATIONS path
// when NPC is off, the Windows factory default).
- (void)maintainStateForNpc;
// ScintillaEditView.cpp:3399/3434 showNpc()/showCcUniEol(). The second form
// carries the Windows default parameter isSearchResult (only Finder::
// setFinderStyleForNpc, FindReplaceDlg.cpp:6381, passes true): the search
// result view keeps its own EOL representation state, so the CLEARALL tail
// must not re-run setCRLF there.
- (void)showNpc:(BOOL)willBeShown;
- (void)showCcUniEol:(BOOL)willBeShown;
- (void)showNpc:(BOOL)willBeShown isSearchResult:(BOOL)isSearchResult;
- (void)showCcUniEol:(BOOL)willBeShown isSearchResult:(BOOL)isSearchResult;

// NppBigSwitch.cpp:1977-2003 (NPPM_INTERNAL_SETCARETWIDTH) — the three-way
// _caretWidth branch: 0-3 = line caret of that width, 4 = Block, 5 = Block +
// Block After (width reset to 1 in both block cases).
- (void)applyCaretWidthStyle:(NSInteger)caretWidth;

// ScintillaEditView.h:493 isWrap() / :523 scroll().
- (BOOL)isWrap;
- (void)scrollColumn:(NSInteger)column line:(NSInteger)line;
// ScintillaEditView.cpp:4667-4679 getTextZoneWidth() — the client width minus
// the four margins' widths, i.e. the zone the text (and therefore a wrapped
// line) actually occupies. DocumentMap::wrapMap needs it to size the map
// (documentMap.cpp:202-210), DocumentPeeker::scrollSnapshotWith to scale its
// padding (documentSnapshot.cpp:144-148).
- (NSInteger)getTextZoneWidth;

// ---- Edit-command helpers (Phase 12) ---------------------------------------
// The ScintillaEditView methods the Edit/Search menu commands call
// (NppCommands.cpp bodies). Names mirror the Windows class.
// Windows ScintillaEditView.h:506/510 — line of the caret / last line index.
- (intptr_t)getCurrentLineNumber;
- (intptr_t)lastZeroBasedLineNumber;
// ScintillaEditView.h:546-548 — column of the caret (Scintilla column units).
- (intptr_t)getCurrentColumnNumber;
// ScintillaEditView.cpp — EOL string of the current SCI_GETEOLMODE.
- (std::wstring)getEOLString;
// ScintillaEditView.cpp:2986/3014 getLine()/getGenericTextAsString() — the
// document code page here is always SC_CP_UTF8, so the conversion is the
// UTF-8 decode (same as the Windows WcharMbcsConvertor path for CP_UTF8).
- (std::wstring)getLine:(size_t)lineNumber;
- (std::wstring)getGenericTextAsString:(size_t)startPos end:(size_t)endPos;
// ScintillaEditView.h — replaceTarget(str, start, end):
//   execute(SCI_SETTARGETRANGE, start, end); execute(SCI_REPLACETARGET, len, str)
- (void)replaceTarget:(const std::wstring &)replaceText from:(size_t)startPos to:(size_t)endPos;
// ScintillaEditView.cpp setLineIndent() — set indentation preserving the
// caret/selection offsets (single- and multi-selection paths).
- (void)setLineIndent:(size_t)line indent:(size_t)indent;
// ScintillaEditView.cpp beginOrEndSelect() + ScintillaEditView.h:333
// beginEndSelectedIsStarted() — "Begin/End Select" state machine.
- (void)beginOrEndSelect:(BOOL)isColumnMode;
- (BOOL)beginEndSelectedIsStarted;
// ScintillaEditView.h:334-335 — which item started the select (the menu
// check marks: Begin/End Select vs its Column Mode twin).
- (void)setBeginSelectKind:(NSInteger)kind;
- (NSInteger)beginSelectKind;
// ScintillaEditView.cpp:4459/4478 — Insert Blank Line Above/Below Current.
- (void)insertNewLineAboveCurrentLine;
- (void)insertNewLineBelowCurrentLine;
// ScintillaEditView.cpp — Move Up/Down Current Line (SCI_MOVESELECTEDLINESUP/DOWN).
- (void)currentLinesUp;
- (void)currentLinesDown;
// ScintillaEditView.h:592-613 — case conversion of the selection (see .mm for
// the single- vs multi-selection paths).
- (void)convertSelectedTextToUpperCase;
- (void)convertSelectedTextToLowerCase;
- (void)convertSelectedTextToNewerCase:(TextCase)caseToConvert;
// ScintillaEditView.cpp:3916/3627/3944/3989 — the Column Editor's selection
// machinery (Phase 30): per-selection block scan, multi-selection restore
// and the two columnReplace engines (text / number series).
- (NppColumnModeInfos)getColumnModeSelectInfo;
- (void)setMultiSelections:(const NppColumnModeInfos &)cmi;
- (void)columnReplace:(NppColumnModeInfos &)cmi text:(const char *)str;
- (void)columnReplace:(NppColumnModeInfos &)cmi initial:(size_t)initial
	             incr:(size_t)incr repeat:(size_t)repeat
	             format:(NumBase)format
	             lead:(ColumnEditorParam::leadingChoice)lead;
// ScintillaEditView.h:637 — clear one indicator over the whole document.
- (void)clearIndicator:(NSInteger)indicatorNumber;
// ScintillaEditView.cpp:2802-2814 getVisibleStartAndEndPosition (Phase 58,
// the addHotSpot scan window). Tier-2: getClientRect -> the view's own
// bounds (the Cocoa Scintilla front-end speaks points, top-left origin,
// exactly like the Windows client rect the reference queries).
- (void)getVisibleStartAndEndPosition:(intptr_t *)startPos endPos:(intptr_t *)endPos;
// ScintillaEditView.cpp:4091-4105 getIndicatorRange (Phase 58: the
// SCN_DOUBLECLICK URL branch + IDM_EDIT_COPY_LINK).
- (BOOL)getIndicatorRange:(NSInteger)indicatorNumber
                     from:(size_t *)from
                       to:(size_t *)to
                      cur:(size_t *)cur;
// ScintillaEditView.cpp — Copy Styled Text (Search > Copy Styled Text).
- (void)markedTextToClipboard:(NSInteger)indiStyle doAll:(BOOL)doAll;
// ScintillaEditView.cpp — Remove Duplicate Lines (anywhere, keeps order).
- (void)removeAnyDuplicateLines;
// ScintillaEditView.cpp:4500 — sort the given line range with pSort
// (Sorters.h, vendored byte-identical). Throws size_t(lineIndex) on numeric
// parse failure, like the Windows body (the caller shows the SortingError box).
- (void)sortLines:(size_t)fromLine toLine:(size_t)toLine sorter:(class ISorter *)pSort;

// Windows Notepad_plus::str2Clipboard (NppIO) — write a wide string as
// clipboard text. NSPasteboard is the native equivalent of
// OpenClipboard/EmptyClipboard/SetClipboardData(CF_UNICODETEXT).
void nppStr2Clipboard(const std::wstring & wstr);

// ---- Notification bridge ---------------------------------------------------
// Windows: Scintilla WM_NOTIFY → Notepad_plus::notify()/notifyXXX() dispatch.
// macOS: every SCNotification is re-broadcast as an NSNotification named
// +nppEditorNotification, object = the view, userInfo:
//   @"code" (NSNumber, SCN_* id), @"position", @"modifiers",
//   @"text" (NSString — scn->text payload of the text-carrying notifications,
//   e.g. SCN_URIDROPPED's dropped file URI).
// Subscribers arrive with their phases: Buffer dirty tracking (8/9), status
// bar (16), Find highlight (25+) …
// Phase 64 — before the broadcast, the struct also goes to the plugin
// notification list (NppBigSwitch.cpp:2479 relays every WM_NOTIFY), so a plugin
// hooked on SCN_MODIFIED/SCN_UPDATEUI/… sees the same struct here it reads on
// Windows (docs/PLUGIN_API.md §7.6).
+ (NSNotificationName)nppEditorNotification;
// Phase 58 — the synthetic SCN_PAINTED with wParam == LINKTRIGGERED
// (ScintillaEditView.cpp:692-704 WM_KEYUP VK_PRIOR/VK_NEXT +
// GoToLineDlg.cpp:126-131): re-scan the view's hotspots on the next paint.
+ (void)notifyLinkTriggeredForView:(NppEditorView *)view;
// Windows: the view that owns the keyboard focus is Notepad_plus's active
// view (NppNotification.cpp:155-157 etc. call switchEditViewTo() when a
// notification arrives from the other Scintilla window). macOS equivalent:
// the inner SCIContentView posts this when it becomes first responder
// (becomeFirstResponder override); the view manager switches on it.
// object = the NppEditorView that gained focus.
+ (NSNotificationName)nppEditorFocusNotification;
// Phase 72 — WM_CONTEXTMENU whose wParam is one of the two edit views
// (NppBigSwitch.cpp:2174-2215). Windows: with a custom contextMenu.xml the
// Scintilla child window has been told to show no popup of its own
// (SCI_USEPOPUP/SC_POPUP_NEVER, Notepad_plus.cpp:714-717), so the message
// reaches the main window, which switches to that view, builds the popup from
// the user's file (ContextMenu::create, plus the "Copy link" swap when the
// caret sits on a URL with no selection) and displays it at the cursor.
// Cocoa: the inner content view asks for the same hop when it declines to
// forward the click to Scintilla's popup — object = the NppEditorView the
// click landed in, userInfo = { NppEditorContextMenuItemEventKey: the
// NSEvent }. -[NppCommandDispatcher editZoneContextMenuRequested:] answers it.
+ (NSNotificationName)nppEditorContextMenuItemNotification;
// The userInfo key of the NSEvent above (the reference's WM_CONTEXTMENU lParam:
// the point the popup is displayed at).
FOUNDATION_EXPORT NSString *const NppEditorContextMenuItemEventKey;
// Windows: execute(SCI_SETMODEVENTMASK, …) (e.g. MODEVENTMASK_OFF = 0).
- (void)setModEventMask:(NSInteger)mask;
// Phase 50 — the "notifications die here" flag. Windows: a Scintilla window
// sends its WM_NOTIFY to its own parent, and DocumentMap::run_dlgProc
// (documentMap.cpp:419-459) answers **every** notification code with TRUE
// without ever forwarding to the main window, so Notepad_plus::notify() never
// sees a notification from the Document Map's view (nor from the Document
// Peeker's, whose dialog proc returns FALSE but which is a child of the main
// window — see NppDocumentMapPanel.mm). The port's equivalent of "the parent
// ate the WM_NOTIFY" is: keep Scintilla's own front-end handling (that is
// Scintilla's own code, which runs before WM_NOTIFY is sent on Windows) and
// skip the +nppEditorNotification broadcast, which is the Notepad_plus::notify()
// hop. Without it the map's SCN_PAINTED would drive the app-level handlers —
// doSynScroll between the two real views and updateLineNumberWidth re-showing
// margin 0 on a view whose margins are switched off.
@property (nonatomic) BOOL swallowsNotifications;

// ---- CallTips (Phase 42) ---------------------------------------------------
// The last calltip text FunctionCallTip handed to SCI_CALLTIPSHOW (Scintilla
// keeps no getter for its CallTip::val) — the self-test/QA seam for the
// parameter list, the "N of M" overload prefix and the description line.
- (nullable NSString *)lastCallTipText;
- (void)clearLastCallTip;
// The panel window Scintilla drew the live calltip in (nil when none is on
// screen) — ScintillaCocoa creates it itself (ScintillaCocoa.mm:1195-1216),
// so the App finds it through its CallTipView content.
- (nullable NSWindow *)callTipWindow;
// Keep that panel attached to the editor's window (the Win32 calltip is a
// child of the editor — see the implementation).
- (void)attachCallTipWindow;

@end

NS_ASSUME_NONNULL_END
